(module asl-http/tests/wsProtocolTest
  :x [testParseFrameHeaderShort testParseFrameHeaderMedium testParseFrameHeaderExtended testControlFrames testPayloadMasking testRfcMasking testRealMaskKeyFromFrame testFrameLengths testAcceptKey testHandshake testFrameBuilders runTests]
  :i [(asl-http/wsProtocol :a ws) (asl-crypto/hmac :a hmac)])

fn testParseFrameHeaderShort -> Bool
  (let [(frame (ws/parseFrameHeader 129 133 0 0))]
    (assert (ws/isFinalFrame frame) "FIN bit must be set for non-fragmented frame")
    (assert (= frame.opcode 1) "Opcode must be 1 for text frame")
    (assert frame.masked "Frame must be masked")
    (assert (= frame.payloadLength 5) "Payload length 5 must decode correctly")
    (refute (ws/isControlFrame frame) "Text frame must not be control frame")
    true)

fn testParseFrameHeaderMedium -> Bool
  (let [(frame (ws/parseFrameHeader 130 126 1 0))]
    (assert (ws/isFinalFrame frame) "FIN bit must be set")
    (assert (= frame.opcode 2) "Opcode must be 2 for binary frame")
    (refute frame.masked "Frame must not be masked")
    (assert (= frame.payloadLength 256) "16-bit payload length 256 must decode correctly")
    (refute (ws/isControlFrame frame) "Binary frame must not be control frame")
    true)

fn testParseFrameHeaderExtended -> Bool
  (let [(frame (ws/parseFrameHeader 129 127 1 0))]
    (assert (= frame.payloadLength 65536) "64-bit payload length must decode correctly")
    (refute (ws/isControlFrame frame) "Extended text frame must not be control frame")
    true)

fn testControlFrames -> Bool
  (let [(ping (ws/parseFrameHeader 137 128 0 0))
        (pong (ws/parseFrameHeader 138 0 0 0))
        (close (ws/parseFrameHeader 136 0 0 0))]
    (assert (ws/isControlFrame ping) "Ping frame must be identified as control frame")
    (assert (ws/isControlFrame pong) "Pong frame must be identified as control frame")
    (assert (ws/isControlFrame close) "Close frame must be identified as control frame")
    (assert (= ping.opcode 9) "Ping opcode must be 9")
    (assert (= pong.opcode 10) "Pong opcode must be 10")
    (assert (= close.opcode 8) "Close opcode must be 8")
    (refute (= ping.opcode 1) "Ping opcode must not equal text opcode 1")
    true)

fn unwrap bytesRes: (Result Bytes String) -> Bytes
  (match bytesRes ((ok b) b) ((err _) (bytesAlloc 0)))

fn hx text: String -> Bytes
  (unwrap (hmac/hexToBytes text))

fn testPayloadMasking -> Bool
  (do
    (assert (= (match (ws/unmaskPayload "7f9f4d5158" "37fa213d") ((ok p) p) ((err e) e)) "48656c6c6f") "RFC 6455 5.7: masked Hello unmasks to 48656c6c6f")
    (assert (= (match (ws/unmaskPayload "48656c6c6f" "37fa213d") ((ok p) p) ((err e) e)) "7f9f4d5158") "masking is its own inverse")
    (assert (= (match (ws/unmaskPayload "00" "00000000") ((ok p) p) ((err e) e)) "00") "zero key is identity")
    (assert (= (match (ws/unmaskPayload "0000000000" "01020304") ((ok p) p) ((err e) e)) "0102030401") "key octet i mod 4 wraps on the fifth octet")
    (assert (err? (ws/unmaskPayload "00" "0102")) "a 2-octet key is refused")
    (assert (err? (ws/unmaskPayload "zz" "01020304")) "non-hex payload is refused")
    true)

fn testRfcMasking -> Bool
  (let [(payload (bytesAlloc 5))
        (key (bytesAlloc 4))]
    (do
      (bytesSet payload 0 72)
      (bytesSet payload 1 101)
      (bytesSet payload 2 108)
      (bytesSet payload 3 108)
      (bytesSet payload 4 111)
      (bytesSet key 0 55)
      (bytesSet key 1 250)
      (bytesSet key 2 33)
      (bytesSet key 3 61)
      (let [(masked (ws/maskBytes payload key))]
        (do
          (assert (= (hmac/bytesToHex masked) "7f9f4d5158") "RFC 6455 5.7: Hello masked with 37fa213d is 7f9f4d5158")
          (assert (= (hmac/bytesToHex (ws/maskBytes masked key)) "48656c6c6f") "masking again returns the original Hello")
          (assert (= (bytesLength (ws/maskBytes (bytesAlloc 0) key)) 0) "an empty payload gives an empty result")
          true))))

fn testRealMaskKeyFromFrame -> Bool
  (match (ws/parseFrameBytes (hx "818537fa213d7f9f4d5158"))
    ((err e) (do (assert false (str "RFC 5.7 masked frame must parse: " e)) false))
    ((ok f)
      (assert f.fin "fin set")
      (assert (= f.opcode 1) "text opcode")
      (assert f.masked "masked bit")
      (assert (= f.payloadLength 5) "length 5")
      (assert (= f.maskKey "37fa213d") "mask key is read from the frame, not fixed")
      (match (ws/parseFrameBytes (hx "8185aabbccdd"))
        ((err e) (do (assert false (str "second key frame: " e)) false))
        ((ok g)
          (assert (= g.maskKey "aabbccdd") "a different frame gives a different key")
          true))))

fn testFrameLengths -> Bool
  (do
    (assert (= (match (ws/parseFrameBytes (hx "810548656c6c6f")) ((ok f) (str f.maskKey "|" (stringFromInt64 f.payloadLength) "|" (if f.masked "m" "u"))) ((err e) e)) "|5|u") "RFC 5.7 unmasked server frame: no key")
    (assert (= (match (ws/parseFrameBytes (hx "827e0100")) ((ok f) f.payloadLength) ((err _) -1)) 256) "16-bit length 256 (RFC 5.7)")
    (assert (= (match (ws/parseFrameBytes (hx "827f0000000000010000")) ((ok f) f.payloadLength) ((err _) -1)) 65536) "64-bit length 65536 (RFC 5.7)")
    (assert (= (match (ws/parseFrameBytes (hx "827f0000000100000000")) ((ok f) f.payloadLength) ((err _) -1)) 4294967296) "64-bit length above 32 bits")
    (assert (err? (ws/parseFrameBytes (hx "827f8000000000000000"))) "64-bit length with the top bit set is refused")
    (assert (= (match (ws/parseFrameBytes (hx "81fe000401020304aabbccdd")) ((ok f) (str f.maskKey "|" (stringFromInt64 f.payloadLength))) ((err e) e)) "01020304|4") "mask key follows the 16-bit length")
    (assert (err? (ws/parseFrameBytes (hx "81"))) "one octet is a short header")
    (assert (err? (ws/parseFrameBytes (hx "8185aabb"))) "masked frame with a short key is a short header")
    (assert (err? (ws/parseFrameBytes (hx "c10548656c6c6f"))) "RSV1 set without an extension is refused")
    (assert (err? (ws/parseFrameBytes (hx "830548656c6c6f"))) "reserved opcode 3 is refused")
    (assert (err? (ws/parseFrameBytes (hx "090548656c6c6f"))) "fragmented control frame is refused")
    (assert (err? (ws/parseFrameBytes (hx "897e007e"))) "control frame over 125 octets is refused")
    true)

fn testAcceptKey -> Bool
  (do
    (assert (= (match (ws/wsAcceptKey "dGhlIHNhbXBsZSBub25jZQ==") ((ok a) a) ((err e) e)) "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=") "RFC 6455 1.3 example accept value")
    (assert (= (match (ws/wsAcceptKey "x3JJHMbDL1EzLkh9GBhXDw==") ((ok a) a) ((err e) e)) "HSmrc0sMlYUkAGmm5OPpG2HaGWk=") "RFC 6455 4.2.2 sample key 2")
    (assert (err? (ws/wsAcceptKey "not base64!")) "a non-base64 key is refused")
    (assert (err? (ws/wsAcceptKey "dGhlIHNhbXBsZQ==")) "a key that is not 16 octets is refused")
    true)

fn testHandshake -> Bool
  (let [(good (list (pair "Host" "server.example.com") (pair "Upgrade" "websocket") (pair "Connection" "keep-alive, Upgrade") (pair "Sec-WebSocket-Key" "dGhlIHNhbXBsZSBub25jZQ==") (pair "Sec-WebSocket-Version" "13")))]
    (match (ws/handshakeHeaders "GET" good)
      ((err e) (do (assert false (str "RFC handshake must succeed: " e)) false))
      ((ok hdrs)
        (assert (listAny? (fn [(p (Pair String String))] -> Bool (and (= (pairFirst p) "Sec-WebSocket-Accept") (= (pairSecond p) "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="))) hdrs) "101 headers carry the RFC accept value")
        (assert (err? (ws/handshakeHeaders "POST" good)) "POST is refused")
        (assert (err? (ws/handshakeHeaders "GET" (filter (fn [(p (Pair String String))] -> Bool (!= (pairFirst p) "Upgrade")) good))) "missing Upgrade is refused")
        (assert (err? (ws/handshakeHeaders "GET" (filter (fn [(p (Pair String String))] -> Bool (!= (pairFirst p) "Sec-WebSocket-Key")) good))) "missing key is refused")
        (assert (err? (ws/handshakeHeaders "GET" (map (fn [(p (Pair String String))] -> (Pair String String) (if (= (pairFirst p) "Sec-WebSocket-Version") (pair "Sec-WebSocket-Version" "8") p)) good))) "version other than 13 is refused")
        true)))

fn testFrameBuilders -> Bool
  (let [(textFrame (ws/buildTextFrame "{\"event\":\"ping\"}"))
        (pingFrame (ws/buildPingFrame "health-check"))
        (pongFrame (ws/buildPongFrame "health-check"))
        (closeFrame (ws/buildCloseFrame 1000 "normal-closure"))]
    (assert (= textFrame.opcode 1) "Text frame builder must set opcode 1")
    (assert (= pingFrame.opcode 9) "Ping frame builder must set opcode 9")
    (assert (= pongFrame.opcode 10) "Pong frame builder must set opcode 10")
    (assert (= closeFrame.opcode 8) "Close frame builder must set opcode 8")
    (assert (ws/isControlFrame pingFrame) "Ping frame must be control frame")
    (assert (ws/isControlFrame pongFrame) "Pong frame must be control frame")
    (assert (ws/isControlFrame closeFrame) "Close frame must be control frame")
    (refute (ws/isControlFrame textFrame) "Text frame must not be control frame")
    (assert (> (stringLength textFrame.payloadStr) 10) "Text frame payload must be preserved")
    true)

fn runTests -> Bool
  (do
    (assert (testParseFrameHeaderShort) "Short frame header test must pass")
    (assert (testParseFrameHeaderMedium) "Medium frame header test must pass")
    (assert (testParseFrameHeaderExtended) "Extended frame header test must pass")
    (assert (testControlFrames) "Control frames test must pass")
    (assert (testPayloadMasking) "Payload masking test must pass")
    (assert (testRfcMasking) "RFC 6455 masking test must pass")
    (assert (testRealMaskKeyFromFrame) "real mask key")
    (assert (testFrameLengths) "frame lengths and refusals")
    (assert (testAcceptKey) "accept key")
    (assert (testHandshake) "handshake")
    (assert (testFrameBuilders) "Frame builders test must pass")
    true)
