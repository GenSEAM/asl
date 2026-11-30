(module asl-utils/strBuf
  :x [StrBuf newBuf append appendChar finish]
  :i [])

(schema StrBuf (:f chunks (List String)))

fn newBuf -> StrBuf
  (StrBuf :chunks (list))

fn append b: StrBuf s: String -> StrBuf
  (with b :chunks (cons s b.chunks))

fn appendChar b: StrBuf c: String -> StrBuf
  (with b :chunks (cons c b.chunks))

fn finish b: StrBuf -> String
  (stringJoin (listReverse b.chunks) "")
