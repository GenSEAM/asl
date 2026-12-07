(module asl-http/wsProtocol
  :x [WebSocketFrame parseFrameHeader isControlFrame isFinalFrame unmaskPayload unmaskBytes maskBytes parseFrameBytes wsAcceptKey wsGuid handshakeHeaders buildTextFrame buildPingFrame buildPongFrame buildCloseFrame]
  :i [(asl-http/http11 :a h) (asl-crypto/sha :a sha) (asl-crypto/hmac :a hmac)])

(schema WebSocketFrame
  (:f fin Bool)
  (:f rsv Int64)
  (:f opcode Int64)
  (:f masked Bool)
  (:f payloadLength Int64)
  (:f maskKey String)
  (:f payloadStr String))

fn parseFrameHeader b0: Int64 b1: Int64 b2: Int64 b3: Int64 -> WebSocketFrame
  (let [(fin (>= b0 128))
        (rsv (if (>= b0 192) 3 (if (>= b0 144) 1 0)))
        (opcode (- b0 (if fin 128 0)))
        (masked (>= b1 128))
        (baseLen (- b1 (if masked 128 0)))
        (payLen (if (= baseLen 126) (+ (* b2 256) b3) (if (= baseLen 127) (+ (* b2 65536) b3) baseLen)))
        (maskKey "")]
    (WebSocketFrame
      :fin fin
      :rsv rsv
      :opcode opcode
      :masked masked
      :payloadLength payLen
      :maskKey maskKey
      :payloadStr ""))

fn isControlFrame frame: WebSocketFrame -> Bool
  (let [(op frame.opcode)]
    (or (= op 8) (or (= op 9) (= op 10))))

fn isFinalFrame frame: WebSocketFrame -> Bool
  frame.fin

; (:m :ref WORKSPACE-HTTP-SERVER :do "RFC 6455 section 1.3 GUID that is appended to the client key before hashing")
fn wsGuid -> String
  "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

; (:m :ref WORKSPACE-HTTP-SERVER :do "Sec-WebSocket-Accept per RFC 6455 section 1.3: base64 of SHA-1 over the client key text plus the GUID; the key must be base64 of 16 octets, anything else is an err")
fn wsAcceptKey clientKey: String -> (Result String String)
  (let [(key (stringTrim clientKey))]
    (match (bytesFromBase64 key)
      ((err e) (err (str "ERR_WS_BAD_KEY: " e)))
      ((ok raw)
        (if (!= (bytesLength raw) 16)
          (err "ERR_WS_BAD_KEY: not 16 octets")
          (ok (bytesToBase64 (sha/sha1 (stringToBytes (str key (wsGuid))))))))))

fn headerTokens headers: (List (Pair String String)) name: String -> (List String)
  (map (fn [(t String)] -> String (stringLower (stringTrim t)))
       (stringSplit (optionOr (h/getHeaderFromHeaders (h/makeHeaders headers) name) "") ","))

; (:m :ref WORKSPACE-HTTP-SERVER :do "server side of the opening handshake (RFC 6455 section 4.2.1): GET, Upgrade token websocket, Connection token upgrade, Sec-WebSocket-Version 13 and a valid key give the 101 headers with the computed accept; each missing piece is an err naming it")
fn handshakeHeaders method: String headers: (List (Pair String String)) -> (Result (List (Pair String String)) String)
  (cond
    ((!= method "GET") (err "ERR_WS_HANDSHAKE_METHOD"))
    ((not (listAny? (fn [(t String)] -> Bool (= t "websocket")) (headerTokens headers "Upgrade"))) (err "ERR_WS_HANDSHAKE_UPGRADE"))
    ((not (listAny? (fn [(t String)] -> Bool (= t "upgrade")) (headerTokens headers "Connection"))) (err "ERR_WS_HANDSHAKE_CONNECTION"))
    ((!= (stringTrim (optionOr (h/getHeaderFromHeaders (h/makeHeaders headers) "Sec-WebSocket-Version") "")) "13") (err "ERR_WS_HANDSHAKE_VERSION"))
    (else
      (match (h/getHeaderFromHeaders (h/makeHeaders headers) "Sec-WebSocket-Key")
        ((none) (err "ERR_WS_HANDSHAKE_KEY"))
        ((some k)
          (match (wsAcceptKey k)
            ((err e) (err e))
            ((ok accept) (ok (list (pair "Upgrade" "websocket") (pair "Connection" "Upgrade") (pair "Sec-WebSocket-Accept" accept)))))))))

fn byteAt buf: Bytes i: Int64 -> Int64
  (bytesGet buf i)

fn beLength buf: Bytes i: Int64 count: Int64 acc: Int64 -> Int64
  (if (<= count 0) acc (beLength buf (+ i 1) (- count 1) (+ (* acc 256) (byteAt buf i))))

fn hexRange buf: Bytes i: Int64 count: Int64 -> String
  (if (<= count 0) "" (str (hmac/bytesToHex (bytesSlice1 buf i)) (hexRange buf (+ i 1) (- count 1))))

fn bytesSlice1 buf: Bytes i: Int64 -> Bytes
  (let [(one (bytesAlloc 1))]
    (do (bytesSet one 0 (byteAt buf i)) one))

; (:m :ref WORKSPACE-HTTP-SERVER :do "the whole RFC 6455 section 5.2 frame header from the wire: FIN, RSV, opcode, mask bit, 7, 16 or 64 bit payload length and the real 4-octet mask key as 8 hex digits; a short buffer, reserved bits, a reserved opcode, a fragmented or over-125 control frame and a 64-bit length with the top bit set are each an err")
fn parseFrameBytes buf: Bytes -> (Result WebSocketFrame String)
  (if (< (bytesLength buf) 2)
    (err "ERR_WS_SHORT_HEADER")
    (let [(b0 (byteAt buf 0))
          (b1 (byteAt buf 1))
          (fin (>= b0 128))
          (rsv (mod (/ b0 16) 8))
          (opcode (mod b0 16))
          (masked (>= b1 128))
          (base (mod b1 128))
          (extLen (if (= base 126) 2 (if (= base 127) 8 0)))
          (keyLen (if masked 4 0))
          (need (+ 2 (+ extLen keyLen)))]
      (cond
        ((< (bytesLength buf) need) (err "ERR_WS_SHORT_HEADER"))
        ((!= rsv 0) (err "ERR_WS_RSV_SET"))
        ((or (and (>= opcode 3) (<= opcode 7)) (>= opcode 11)) (err "ERR_WS_BAD_OPCODE"))
        ((and (= base 127) (>= (byteAt buf 2) 128)) (err "ERR_WS_BAD_LENGTH"))
        (else
          (let [(len (if (= extLen 0) base (beLength buf 2 extLen 0)))]
            (if (and (>= opcode 8) (or (not fin) (> len 125)))
              (err "ERR_WS_BAD_CONTROL_FRAME")
              (ok (WebSocketFrame :fin fin :rsv rsv :opcode opcode :masked masked :payloadLength len
                                  :maskKey (if masked (hexRange buf (+ 2 extLen) 4) "") :payloadStr ""))))))))

; (:m :ref WORKSPACE-HTTP-SERVER :do "RFC 6455 section 5.3: octet i of the payload is XORed with octet (i mod 4) of the 4-octet mask key; the same call masks and unmasks; a key that is not 4 octets is an err")
fn unmaskBytes payload: Bytes key: Bytes -> (Result Bytes String)
  (if (!= (bytesLength key) 4)
    (err "ERR_WS_BAD_MASK_KEY")
    (let [(out (bytesAlloc (bytesLength payload)))]
      (do (xorLoop payload key out 0) (ok out))))

fn xorLoop payload: Bytes key: Bytes out: Bytes i: Int64 -> Unit
  (if (>= i (bytesLength payload))
    ()
    (do (bytesSet out i (^ (bytesGet payload i) (bytesGet key (mod i 4)))) (xorLoop payload key out (+ i 1))))

; (:m :ref WORKSPACE-HTTP-SERVER :do "unmaskBytes on hex text: payload and the 8-digit key from the frame header as hex in, the unmasked payload as hex out; a String cannot carry arbitrary octets, so hex is the lossless form")
fn unmaskPayload payload: String maskKey: String -> (Result String String)
  (match (hmac/hexToBytes payload)
    ((err e) (err (str "ERR_WS_BAD_PAYLOAD_HEX: " e)))
    ((ok p)
      (match (hmac/hexToBytes maskKey)
        ((err e) (err (str "ERR_WS_BAD_MASK_KEY: " e)))
        ((ok k)
          (match (unmaskBytes p k)
            ((err e) (err e))
            ((ok out) (ok (hmac/bytesToHex out))))))))

; (:m :ref WORKSPACE-HTTP-SERVER :do "RFC 6455 section 5.3 masking over raw Bytes: octet i of data is XORed with octet (i mod 4) of the 4-octet key; the same call masks and unmasks; a key that is not 4 octets returns data unchanged")
fn maskBytes data: Bytes key: Bytes -> Bytes
  (if (!= (bytesLength key) 4)
    data
    (let [(out (bytesAlloc (bytesLength data)))]
      (do (maskLoop data key out 0) out)))

fn maskLoop data: Bytes key: Bytes out: Bytes i: Int64 -> Unit
  (if (>= i (bytesLength data))
    ()
    (do (bytesSet out i (^ (bytesGet data i) (bytesGet key (mod i 4)))) (maskLoop data key out (+ i 1))))


fn buildTextFrame payload: String -> WebSocketFrame
  (WebSocketFrame
    :fin true
    :rsv 0
    :opcode 1
    :masked false
    :payloadLength (stringLength payload)
    :maskKey ""
    :payloadStr payload)

fn buildPingFrame payload: String -> WebSocketFrame
  (WebSocketFrame
    :fin true
    :rsv 0
    :opcode 9
    :masked false
    :payloadLength (stringLength payload)
    :maskKey ""
    :payloadStr payload)

fn buildPongFrame payload: String -> WebSocketFrame
  (WebSocketFrame
    :fin true
    :rsv 0
    :opcode 10
    :masked false
    :payloadLength (stringLength payload)
    :maskKey ""
    :payloadStr payload)

fn buildCloseFrame statusCode: Int64 reason: String -> WebSocketFrame
  (WebSocketFrame
    :fin true
    :rsv 0
    :opcode 8
    :masked false
    :payloadLength (+ 2 (stringLength reason))
    :maskKey ""
    :payloadStr reason)
