(module asl-zip/tests/zipReaderTest
  :x [runTests]
  :i [(asl-zip/zipWriter :a zw) (asl-zip/zipReader :a zr) (asl-zip/gzipWriter :a gw)])

fn copyBytes! dst: Bytes src: Bytes n: Int64 i: Int64 -> Unit
  (if (>= i n) ()
    (do
      (bytesSet dst i (bytesGet src i))
      (copyBytes! dst src n (+ i 1))))

fn cloneBytes src: Bytes -> Bytes
  (let [(out (bytesAlloc (bytesLength src)))]
    (do
      (copyBytes! out src (bytesLength src) 0)
      out))

fn nameIn? names: (List String) n: String -> Bool
  (if (listEmpty? names) false
    (let [(h (optionOr (listHead names) ""))
          (t (optionOr (listTail names) (list)))]
      (if (= h n) true (nameIn? t n))))

fn testRoundTrip! -> Bool
  (let [(stored (stringToBytes "stored bytes"))
        (repeat (stringToBytes "reader data reader data reader data"))
        (archive (zw/zipArchive!
                   (list
                     (zw/ZipEntry :name "stored.txt" :data stored :method 0)
                     (zw/ZipEntry :name "compressed.txt" :data repeat :method 8)
                     (zw/ZipEntry :name "empty.txt" :data (bytesAlloc 0) :method 8)) 6))]
    (match archive
      ((err e) (do (assert false (str "ZIP writer returned error: " e)) false))
      ((ok bytes)
        (do
          (match (zr/zipNames! bytes)
            ((err e) (assert false (str "zipNames! error: " e)))
            ((ok names)
              (do
                (assert (= (listLength names) 3) "zipNames! returns three names")
                (assert (nameIn? names "stored.txt") "names include stored.txt")
                (assert (nameIn? names "compressed.txt") "names include compressed.txt")
                (assert (nameIn? names "empty.txt") "names include empty.txt"))))
          (match (zr/zipRead! bytes "stored.txt")
            ((err e) (assert false (str "zipRead! stored error: " e)))
            ((ok b) (assert (= (bytesSha256 b) (bytesSha256 stored)) "stored entry round-trips")))
          (match (zr/zipRead! bytes "compressed.txt")
            ((err e) (assert false (str "zipRead! compressed error: " e)))
            ((ok b) (do (assert (= (bytesLength b) (bytesLength repeat)) "compressed entry length matches") (assert (= (bytesSha256 b) (bytesSha256 repeat)) "compressed entry round-trips"))))
          (match (zr/zipRead! bytes "empty.txt")
            ((err e) (assert false (str "zipRead! empty error: " e)))
            ((ok b) (assert (= (bytesLength b) 0) "empty entry has zero length")))
          (match (zr/zipRead! bytes "missing.txt")
            ((ok _) (assert false "missing entry must return err"))
            ((err m) (assert (stringContains? m "entry not found") "missing entry error mentions entry not found")))
          (match (zr/zipEntries! bytes)
            ((err e) (assert false (str "zipEntries! error: " e)))
            ((ok entries)
              (let [(e0 (optionOr (listHead entries) (zr/ZipReadEntry :name "" :data (bytesAlloc 0) :method 0 :crc 0)))
                    (rest (optionOr (listTail entries) (list)))
                    (e1 (optionOr (listHead rest) (zr/ZipReadEntry :name "" :data (bytesAlloc 0) :method 0 :crc 0)))]
                (do
                  (assert (= (listLength entries) 3) "zipEntries! returns three entries")
                  (assert (= e0.name "stored.txt") "first entry name")
                  (assert (= e0.method 0) "first entry method stored")
                  (assert (= e0.crc (gw/crc32! stored)) "first entry crc matches")
                  (assert (= e1.name "compressed.txt") "second entry name")
                  (assert (= e1.method 8) "second entry method deflate")
                  (assert (= e1.crc (gw/crc32! repeat)) "second entry crc matches")))))
          true))))

fn testErrors! -> Bool
  (let [(short (bytesAlloc 10))
        (noEocd (bytesAlloc 22))
        (zip64 (bytesAlloc 22))
        (fill (do
                (bytesSet zip64 0 80)
                (bytesSet zip64 1 75)
                (bytesSet zip64 2 5)
                (bytesSet zip64 3 6)
                (bytesSet zip64 10 255)
                (bytesSet zip64 11 255)
                true))]
    (do
      (assert fill "zip64 eocd built")
      (match (zr/zipEntries! short)
        ((ok _) (assert false "truncated archive must err"))
        ((err m) (assert (stringContains? m "truncated") "truncated archive error")))
      (match (zr/zipEntries! noEocd)
        ((ok _) (assert false "missing eocd must err"))
        ((err m) (assert (stringContains? m "end of central directory") "missing eocd error")))
      (match (zr/zipEntries! zip64)
        ((ok _) (assert false "zip64 must err"))
        ((err m) (assert (stringContains? m "zip64") "zip64 error")))
      true))

fn testCorrupt! -> Bool
  (let [(data (stringToBytes "abc"))
        (archive (zw/zipArchive! (list (zw/ZipEntry :name "a.txt" :data data :method 0)) 6))]
    (match archive
      ((err e) (do (assert false (str "writer error: " e)) false))
      ((ok bytes)
        (let [(cd 38)
              (badLocal (cloneBytes bytes))
              (badCd (cloneBytes bytes))
              (badMethod (cloneBytes bytes))
              (badSize (cloneBytes bytes))
              (setup (do
                       (bytesSet badLocal 0 0)
                       (bytesSet badCd cd 0)
                       (bytesSet badMethod (+ cd 10) 12)
                       (bytesSet badSize (+ cd 20) 255)
                       (bytesSet badSize (+ cd 21) 255)
                       (bytesSet badSize (+ cd 22) 255)
                       (bytesSet badSize (+ cd 23) 255)
                       true))]
          (do
            (assert setup "corrupt archives built")
            (match (zr/zipEntries! badLocal)
              ((ok _) (assert false "bad local header must err"))
              ((err m) (assert (stringContains? m "invalid local header") "bad local header error")))
            (match (zr/zipEntries! badCd)
              ((ok _) (assert false "bad central directory must err"))
              ((err m) (assert (stringContains? m "invalid central directory") "bad central directory error")))
            (match (zr/zipEntries! badMethod)
              ((ok _) (assert false "unsupported method must err"))
              ((err m) (assert (stringContains? m "unsupported zip method") "unsupported method error")))
            (match (zr/zipEntries! badSize)
              ((ok _) (assert false "truncated entry data must err"))
              ((err m) (assert (stringContains? m "truncated entry data") "truncated entry data error")))
            true)))))

fn testInfo! -> Bool
  (let [(stored (stringToBytes "stored bytes"))
        (repeat (stringToBytes "reader data reader data reader data"))
        (archive (zw/zipArchive!
                   (list
                     (zw/ZipEntry :name "stored.txt" :data stored :method 0)
                     (zw/ZipEntry :name "compressed.txt" :data repeat :method 8)
                     (zw/ZipEntry :name "empty.txt" :data (bytesAlloc 0) :method 8)) 6))]
    (match archive
      ((err e) (do (assert false (str "ZIP writer returned error: " e)) false))
      ((ok bytes)
        (do
          (match (zr/zipEntries bytes)
            ((err e) (assert false (str "zipEntries error: " e)))
            ((ok infos)
              (let [(i0 (optionOr (listHead infos) (zr/ZipInfo :name "" :method 0 :crc 0 :compSize 0 :size 0 :offset 0)))
                    (rest (optionOr (listTail infos) (list)))
                    (i1 (optionOr (listHead rest) (zr/ZipInfo :name "" :method 0 :crc 0 :compSize 0 :size 0 :offset 0)))]
                (do
                  (assert (= (listLength infos) 3) "zipEntries returns three infos")
                  (assert (= i0.name "stored.txt") "first info name")
                  (assert (= i0.method 0) "first info method stored")
                  (assert (= i0.size (bytesLength stored)) "first info size")
                  (assert (= i0.offset 0) "first info offset zero")
                  (assert (= i1.name "compressed.txt") "second info name")
                  (assert (= i1.method 8) "second info method deflate")
                  (assert (= i1.size (bytesLength repeat)) "second info size")))))
          (match (zr/zipEntries (bytesAlloc 10))
            ((ok _) (assert false "truncated archive must err"))
            ((err m) (assert (stringContains? m "zipTruncated") "truncated archive error")))
          true))))

fn testExtract! -> Bool
  (let [(stored (stringToBytes "stored bytes"))
        (repeat (stringToBytes "reader data reader data reader data reader data "))
        (archive (zw/zipArchive!
                   (list
                     (zw/ZipEntry :name "stored.txt" :data stored :method 0)
                     (zw/ZipEntry :name "compressed.txt" :data repeat :method 8)
                     (zw/ZipEntry :name "empty.txt" :data (bytesAlloc 0) :method 8)) 6))]
    (match archive
      ((err e) (do (assert false (str "ZIP writer returned error: " e)) false))
      ((ok bytes)
        (do
          (match (zr/zipEntries bytes)
            ((err e) (assert false (str "zipEntries error: " e)))
            ((ok infos)
              (let [(i0 (optionOr (listHead infos) (zr/ZipInfo :name "" :method 0 :crc 0 :compSize 0 :size 0 :offset 0)))
                    (rest (optionOr (listTail infos) (list)))
                    (i1 (optionOr (listHead rest) (zr/ZipInfo :name "" :method 0 :crc 0 :compSize 0 :size 0 :offset 0)))
                    (rest2 (optionOr (listTail rest) (list)))
                    (i2 (optionOr (listHead rest2) (zr/ZipInfo :name "" :method 0 :crc 0 :compSize 0 :size 0 :offset 0)))]
                (do
                  (match (zr/extractEntry bytes i0)
                    ((err e) (assert false (str "extract stored error: " e)))
                    ((ok b) (assert (= (bytesSha256 b) (bytesSha256 stored)) "extract stored sha")))
                  (match (zr/extractEntry bytes i1)
                    ((err e) (assert false (str "extract compressed error: " e)))
                    ((ok b) (assert (= (bytesSha256 b) (bytesSha256 repeat)) "extract compressed sha")))
                  (match (zr/extractEntry bytes i2)
                    ((err e) (assert false (str "extract empty error: " e)))
                    ((ok b) (assert (= (bytesLength b) 0) "extract empty length")))
                  (let [(bad (cloneBytes bytes))
                        (dataOff (+ i0.offset (+ 30 (bytesLength (stringToBytes i0.name)))))]
                    (do
                      (bytesSet bad dataOff (if (= (bytesGet bad dataOff) 0) 1 0))
                      (match (zr/extractEntry bad i0)
                        ((ok _) (assert false "corrupt crc must err"))
                        ((err m) (assert (= m "zipCrcMismatch") "corrupt crc error")))))
                  (match (zr/extractEntry bytes (zr/ZipInfo :name "x" :method 0 :crc 0 :compSize 0 :size 0 :offset 3))
                    ((ok _) (assert false "bad local offset must err"))
                    ((err m) (assert (= m "zipBadLocal") "bad local offset error")))))))
          true))))

fn ! runTests -> Bool
  (do
    (assert (testRoundTrip!) "round trip")
    (assert (testErrors!) "error cases")
    (assert (testCorrupt!) "corrupt archives")
    (assert (testInfo!) "info listing")
    (assert (testExtract!) "extract entries")
    true)
