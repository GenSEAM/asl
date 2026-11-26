(module asl-utils/lruCache
  :x [LruCache newLru lruGet lruPut lruKeys lruSize]
  :i [])

(schema LruCache (:f capacity Int64) (:f entries (List (Pair String String))))

fn newLru cap: Int64 -> LruCache
  (LruCache :capacity (if (< cap 0) 0 cap) :entries (list))

fn removeKey entries: (List (Pair String String)) k: String -> (List (Pair String String))
  (filter (fn [(p (Pair String String))] -> Bool (not (= (pairFirst p) k))) entries)

fn findValue entries: (List (Pair String String)) k: String -> (Option String)
  (match (listHead (filter (fn [(p (Pair String String))] -> Bool (= (pairFirst p) k)) entries))
    ((none) (none))
    ((some p) (some (pairSecond p))))

fn dropLast xs: (List (Pair String String)) -> (List (Pair String String))
  (listReverse (listDrop (listReverse xs) 1))

fn trim entries: (List (Pair String String)) cap: Int64 -> (List (Pair String String))
  (if (> (listLength entries) cap)
    (trim (dropLast entries) cap)
    entries)

fn lruGet c: LruCache k: String -> (Pair (Option String) LruCache)
  (match (findValue c.entries k)
    ((none) (pair (none) c))
    ((some v) (pair (some v) (with c :entries (cons (pair k v) (removeKey c.entries k))))))

fn lruPut c: LruCache k: String v: String -> LruCache
  (with c :entries (trim (cons (pair k v) (removeKey c.entries k)) c.capacity))

fn lruKeys c: LruCache -> (List String)
  (map (fn [(p (Pair String String))] -> String (pairFirst p)) c.entries)

fn lruSize c: LruCache -> Int64
  (listLength c.entries)
