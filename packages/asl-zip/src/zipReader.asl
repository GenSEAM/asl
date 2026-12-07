(module asl-zip/zipReader
  :x [ZipReadEntry ZipInfo zipEntries zipEntries! zipNames! zipRead! extractEntry]
  :i [(asl-zip/inflate :a inf) (asl-zip/gzipWriter :a gw) (asl-syntax/core/bytesText :a bt)])

(schema ZipReadEntry
  (:f name String)
  (:f data Bytes)
  (:f method Int64)
  (:f crc Int64))

fn lowBits x: Int64 k: Int64 -> Int64
  (- x (<< (>> x k) k))

fn getU16 bs: Bytes off: Int64 -> Int64
  (+ (lowBits (bytesGet bs off) 8) (<< (lowBits (bytesGet bs (+ off 1)) 8) 8))

fn getU32 bs: Bytes off: Int64 -> Int64
  (+ (getU16 bs off) (<< (getU16 bs (+ off 2)) 16))

fn copyRange! dst: Bytes src: Bytes sp: Int64 n: Int64 i: Int64 -> Unit
  (if (>= i n) ()
    (do
      (bytesSet dst i (bytesGet src (+ sp i)))
      (copyRange! dst src sp n (+ i 1))))

fn slice bs: Bytes start: Int64 n: Int64 -> Bytes
  (let [(out (bytesAlloc n))]
    (do
      (copyRange! out bs start n 0)
      out))

fn eocdAt? data: Bytes p: Int64 -> Bool
  (and (= (bytesGet data p) 80)
    (and (= (bytesGet data (+ p 1)) 75)
      (and (= (bytesGet data (+ p 2)) 5)
           (= (bytesGet data (+ p 3)) 6))))

fn findEocd data: Bytes p: Int64 -> Int64
  (if (< p 0) -1
    (if (eocdAt? data p) p (findEocd data (- p 1))))

fn readLocal data: Bytes off: Int64 method: Int64 compSize: Int64 crc: Int64 name: String -> (Result ZipReadEntry String)
  (if (> (+ off 30) (bytesLength data))
    (err "invalid local header")
    (if (!= (getU32 data off) 67324752)
      (err "invalid local header")
      (let [(nameLen (getU16 data (+ off 26)))
            (extraLen (getU16 data (+ off 28)))
            (start (+ off (+ 30 (+ nameLen extraLen))))]
        (if (> (+ start compSize) (bytesLength data))
          (err "truncated entry data")
          (let [(raw (slice data start compSize))]
            (cond
              ((= method 0) (ok (ZipReadEntry :name name :data raw :method 0 :crc crc)))
              ((= method 8)
                (match (inf/inflate! raw)
                  ((err e) (err e))
                  ((ok out) (ok (ZipReadEntry :name name :data out :method 8 :crc crc)))))
              (else (err "unsupported zip method"))))))))

fn parseCentral! data: Bytes p: Int64 count: Int64 i: Int64 acc: (List ZipReadEntry) -> (Result (List ZipReadEntry) String)
  (if (>= i count)
    (ok (listReverse acc))
    (if (> (+ p 46) (bytesLength data))
      (err "invalid central directory")
      (if (!= (getU32 data p) 33639248)
        (err "invalid central directory")
        (let [(nameLen (getU16 data (+ p 28)))
              (extraLen (getU16 data (+ p 30)))
              (commentLen (getU16 data (+ p 32)))
              (method (getU16 data (+ p 10)))
              (crc (getU32 data (+ p 16)))
              (compSize (getU32 data (+ p 20)))
              (localOff (getU32 data (+ p 42)))]
          (if (> (+ (+ p 46) nameLen) (bytesLength data))
            (err "invalid central directory")
            (let [(name (bt/bytesToString (slice data (+ p 46) nameLen)))]
              (match (readLocal data localOff method compSize crc name)
                ((err e) (err e))
                ((ok entry)
                  (parseCentral! data (+ p (+ 46 (+ nameLen (+ extraLen commentLen)))) count (+ i 1) (cons entry acc))))))))))

fn zipEntries! data: Bytes -> (Result (List ZipReadEntry) String)
  (let [(len (bytesLength data))]
    (if (< len 22)
      (err "truncated zip archive")
      (let [(eocd (findEocd data (- len 22)))]
        (if (< eocd 0)
          (err "end of central directory not found")
          (let [(count (getU16 data (+ eocd 10)))
                (cd (getU32 data (+ eocd 16)))]
            (if (= count 65535)
              (err "zip64Required")
              (parseCentral! data cd count 0 (list))))))))

fn namesOf entries: (List ZipReadEntry) acc: (List String) -> (List String)
  (if (listEmpty? entries) (listReverse acc)
    (let [(e (optionOr (listHead entries) (ZipReadEntry :name "" :data (bytesAlloc 0) :method 0 :crc 0)))
          (tail (optionOr (listTail entries) (list)))]
      (namesOf tail (cons e.name acc))))

fn zipNames! data: Bytes -> (Result (List String) String)
  (match (zipEntries! data)
    ((err e) (err e))
    ((ok entries) (ok (namesOf entries (list)))))

fn findEntry entries: (List ZipReadEntry) name: String -> (Option Bytes)
  (if (listEmpty? entries) (none)
    (let [(e (optionOr (listHead entries) (ZipReadEntry :name "" :data (bytesAlloc 0) :method 0 :crc 0)))
          (tail (optionOr (listTail entries) (list)))]
      (if (= e.name name) (some e.data) (findEntry tail name))))

fn zipRead! data: Bytes name: String -> (Result Bytes String)
  (match (zipEntries! data)
    ((err e) (err e))
    ((ok entries)
      (match (findEntry entries name)
        ((none) (err (str "entry not found: " name)))
        ((some b) (ok b)))))

fn extractEntry bytes: Bytes info: ZipInfo -> (Result Bytes String)
  (if (> (+ info.offset 30) (bytesLength bytes))
    (err "zipBadLocal")
    (if (!= (getU32 bytes info.offset) 67324752)
      (err "zipBadLocal")
      (let [(nameLen (getU16 bytes (+ info.offset 26)))
            (extraLen (getU16 bytes (+ info.offset 28)))
            (start (+ info.offset (+ 30 (+ nameLen extraLen))))]
        (if (> (+ start info.compSize) (bytesLength bytes))
          (err "zipBadLocal")
          (let [(raw (slice bytes start info.compSize))]
            (match (cond
                     ((= info.method 0) (ok raw))
                     ((= info.method 8) (inf/inflate! raw))
                     (else (err "zipMethodUnsupported")))
              ((err e) (err e))
              ((ok out)
                (if (!= (bytesLength out) info.size)
                  (err "zipSizeMismatch")
                  (if (!= (gw/crc32! out) info.crc)
                    (err "zipCrcMismatch")
                    (ok out))))))))))

(schema ZipInfo
  (:f name String)
  (:f method Int64)
  (:f crc Int64)
  (:f compSize Int64)
  (:f size Int64)
  (:f offset Int64))

fn parseInfo! data: Bytes p: Int64 count: Int64 i: Int64 acc: (List ZipInfo) -> (Result (List ZipInfo) String)
  (if (>= i count)
    (ok (listReverse acc))
    (if (> (+ p 46) (bytesLength data))
      (err "zipTruncated")
      (if (!= (getU32 data p) 33639248)
        (err "zipTruncated")
        (let [(nameLen (getU16 data (+ p 28)))
              (extraLen (getU16 data (+ p 30)))
              (commentLen (getU16 data (+ p 32)))
              (method (getU16 data (+ p 10)))
              (crc (getU32 data (+ p 16)))
              (compSize (getU32 data (+ p 20)))
              (size (getU32 data (+ p 24)))
              (localOff (getU32 data (+ p 42)))]
          (if (> (+ (+ p 46) nameLen) (bytesLength data))
            (err "zipTruncated")
            (let [(name (bt/bytesToString (slice data (+ p 46) nameLen)))]
              (parseInfo! data (+ p (+ 46 (+ nameLen (+ extraLen commentLen)))) count (+ i 1)
                (cons (ZipInfo :name name :method method :crc crc :compSize compSize :size size :offset localOff) acc))))))))

fn zipEntries data: Bytes -> (Result (List ZipInfo) String)
  (let [(len (bytesLength data))]
    (if (< len 22)
      (err "zipTruncated")
      (let [(eocd (findEocd data (- len 22)))]
        (if (< eocd 0)
          (err "zipNoEndRecord")
          (let [(count (getU16 data (+ eocd 10)))
                (cd (getU32 data (+ eocd 16)))]
            (if (= count 65535)
              (err "zip64Required")
              (parseInfo! data cd count 0 (list))))))))
