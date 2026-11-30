(module cfHandler :x [handleFetch] :i [(asl-json/json :a j)])

(schema Response (:f status Int64) (:f headers (Map String String)) (:f body String))

fn ! d1Exec binding: String sql: String params: j/Json -> (Result j/Json String)
  (foreign "js" "asl:cloudflare" "d1Exec" "str str json -> json")

fn ! envGet name: String -> (Result String String)
  (foreign "js" "asl:cloudflare" "envGet" "str -> str")

fn cors -> (Map String String)
  (mapSet (mapSet (mapEmpty) "Access-Control-Allow-Origin" "*") "Access-Control-Allow-Methods" "POST, OPTIONS")

fn reply status: Int64 body: String -> Response
  (Response :status status :headers (cors) :body body)

fn field obj: j/Json key: String -> String
  (match (j/jsonGet obj key) ((some (j/jstr s)) s) (_ ""))

fn emailOk? e: String -> Bool
  (and (stringContains? e "@") (stringContains? e "."))

fn ! save email: String name: String -> Response
  (match (d1Exec "DB" "INSERT INTO leads (email, name) VALUES (?, ?)" (j/jarr (list (j/jstr email) (j/jstr name))))
    ((ok _) (reply 201 "{\"ok\":true}"))
    ((err e) (reply 500 (str "{\"ok\":false,\"error\":" (j/jsonEmit (j/jstr e)) "}"))))

fn ! handleFetch req: String -> Response
  (match (j/jsonParse req)
    ((err e) (reply 400 "{\"ok\":false}"))
    ((ok r)
      (let [(method (field r "method")) (path (field r "path"))]
        (cond
          ((= method "OPTIONS") (reply 204 ""))
          ((= path "/api/site") (match (envGet "SITE") ((ok v) (reply 200 v)) ((err e) (reply 500 e))))
          ((= path "/api/leads")
            (match (j/jsonParse (field r "body"))
              ((err e) (reply 400 "{\"ok\":false,\"error\":\"bad json\"}"))
              ((ok b) (if (emailOk? (field b "email")) (save (field b "email") (field b "name")) (reply 400 "{\"ok\":false,\"error\":\"invalid email\"}")))))
          (else (reply 404 "{\"ok\":false}"))))))
