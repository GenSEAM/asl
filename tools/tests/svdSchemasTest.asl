(module asl-tools/tests/svdSchemasTest
  :x [runTests]
  :i [(asl/tools/svdImport :a svd)])

fn ! fixtureXml -> String
  (match (fileReadString "asl/tools/tests/fixtures/stm32f4Gpio.svd")
    ((err _) "")
    ((ok s) s))

fn expectedRender -> String
  "(:register :peripheral gpioA :name moder :address 0x40020000 :size 32 :fields ())\n(:register :peripheral gpioA :name idr :address 0x40020010 :size 32 :fields ())\n(:register :peripheral gpioA :name odr :address 0x40020014 :size 32 :fields ((:f od5 5 1)))\n(:register :peripheral gpioA :name bsrr :address 0x40020018 :size 32 :fields ())\n(:register :peripheral gpioB :name moder :address 0x40020400 :size 32 :fields ())\n(:register :peripheral gpioB :name idr :address 0x40020410 :size 32 :fields ())\n(:register :peripheral gpioB :name odr :address 0x40020414 :size 32 :fields ((:f od5 5 1)))\n(:register :peripheral gpioB :name bsrr :address 0x40020418 :size 32 :fields ())\n"

fn renderMatches xml: String -> Bool
  (match (svd/parseSvd xml)
    ((ok ps) (= (svd/renderRegisters ps) (expectedRender)))
    ((err _) false))

fn renderTwiceSame xml: String -> Bool
  (match (svd/parseSvd xml)
    ((ok ps) (= (svd/renderRegisters ps) (svd/renderRegisters ps)))
    ((err _) false))

fn noUnderscore xml: String -> Bool
  (match (svd/parseSvd xml)
    ((ok ps) (not (stringContains? (svd/renderRegisters ps) "_")))
    ((err _) false))

fn parseRenderInert -> Bool
  (match (svd/parseSvd (expectedRender))
    ((ok ps) (listEmpty? ps))
    ((err _) false))

fn ! runTests -> Bool
  (let [(xml (fixtureXml))]
    (do
      (assert (renderMatches xml) "render of the fixture equals the pinned expected text")
      (assert (renderTwiceSame xml) "rendering the parsed fixture twice gives the same text")
      (assert (noUnderscore xml) "rendered names contain no underscores")
      (assert (parseRenderInert) "parse(render) is inert: the ASN render is not SVD input")
      true))
