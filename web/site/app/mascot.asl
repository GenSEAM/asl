(module aslSite/app/mascot
  :x [tailMark leon perch iconSvg easterBackdrop]
  :i [(asl-html/html :a h)])

fn tailPath -> String
  "M 78 82 C 83 72 84 48 81 32 C 77 16 64 8 46 8 C 26 8 13 19 8 36 C 4 52 7 72 18 84 C 28 94 44 95 56 88 C 64 82 68 70 67 58 C 66 44 57 35 44 35 C 32 35 25 44 25 54 C 25 62 31 67 38 67 C 43 67 46 63 46 58 C 46 53 41 52 38 55 C 36 57 34 55 34 52 C 34 46 40 41 46 41 C 53 41 57 48 57 57 C 57 67 50 75 42 76 C 31 77 21 70 17 60 C 14 48 16 36 24 26 C 33 16 46 15 56 19 C 66 24 70 35 70 50 L 70 82 C 70 86 77 86 78 82 Z"

fn tailDefs gradId: String -> h/Node
  (h/el "defs" []
    [(h/el "linearGradient" [(h/id gradId) (h/attr "x1" "15%") (h/attr "y1" "10%") (h/attr "x2" "85%") (h/attr "y2" "90%")]
       [(h/el "stop" [(h/attr "offset" "0%") (h/attr "stop-color" "#ffb8d9")] [])
        (h/el "stop" [(h/attr "offset" "45%") (h/attr "stop-color" "#ff5aa8")] [])
        (h/el "stop" [(h/attr "offset" "100%") (h/attr "stop-color" "#c2185b")] [])])])

fn tailLogoSvg clsName: String gradId: String -> h/Node
  (h/svg [(h/cls clsName) (h/attr "viewBox" "0 0 100 100") (h/attr "aria-hidden" "true") (h/attr "focusable" "false")]
    [(tailDefs gradId)
     (h/path [(h/cls "tail-mark") (h/attr "d" (tailPath)) (h/attr "fill" (str "url(#" gradId ")")) (h/attr "stroke" "#ff8ec4") (h/attr "stroke-width" "1.2") (h/attr "stroke-linejoin" "round")])])

fn tailMark size: String -> h/Node
  (tailLogoSvg (str "cham " size) "tailGrad")
fn shape klass: String d: String -> h/Node
  (h/path [(h/cls klass) (h/attr "d" d)])

fn dot klass: String cx: String cy: String r: String -> h/Node
  (h/circle [(h/cls klass) (h/attr "cx" cx) (h/attr "cy" cy) (h/attr "r" r)])

fn toe cx: String cy: String rx: String ry: String -> h/Node
  (h/ellipse [(h/cls "leon-skin") (h/attr "cx" cx) (h/attr "cy" cy) (h/attr "rx" rx) (h/attr "ry" ry)])

fn vineLeaf x: String y: String rot: String scale: String delay: String -> h/Node
  (h/g [(h/attr "transform" (str "translate(" x " " y ") rotate(" rot ") scale(" scale ")"))]
    [(h/g [(h/cls "vine-leaf") (h/attr "style" (str "animation-delay:-" delay "s"))]
      [(shape "leaf" "M0 0 C6 -10 19 -14 32 -7 C27 3 13 9 0 0 Z")
       (shape "leaf-vein" "M2 0 C12 -2 22 -4 30 -7")])])

fn liana -> (List h/Node)
  [(shape "liana" "M -14 26 C 38 58 70 148 150 150 C 214 152 262 112 336 104 C 380 99 420 86 470 92")
   (shape "liana-hi" "M -10 22 C 40 54 72 142 150 144")
   (shape "tendril" "M 262 118 C 270 132 284 134 286 124 C 287 118 280 117 279 122")
   (shape "tendril" "M 404 92 C 412 104 426 104 426 95 C 426 90 420 90 419 94")
   (shape "tendril" "M 30 52 C 22 66 30 78 38 72")
   (vineLeaf "46" "70" "120" "1" "0")
   (vineLeaf "300" "106" "-30" "1" "2.3")
   (vineLeaf "238" "132" "64" ".8" "4.1")
   (vineLeaf "446" "90" "-48" ".75" "5.6")]

fn tailCurl -> String
  "M 104 126 C 84 130 68 142 64 158 C 60 176 74 190 90 186 C 104 182 106 166 96 162 C 88 159 82 167 88 173"

fn leonBody -> (List h/Node)
  [(h/g [(h/cls "leon-tail")] [(shape "tail-line" (tailCurl)) (shape "tail-skin" (tailCurl))])
   (shape "leon-skin" "M 108 128 C 113 138 117 143 117 149 C 116 154 109 154 109 149 C 108 143 103 138 99 133 Z")
   (shape "leon-skin" "M 164 124 C 174 130 184 138 188 146 C 190 152 183 155 180 150 C 176 143 168 138 158 134 Z")
   (toe "186" "151" "5.5" "4") (toe "195" "150" "5" "3.8") (toe "113" "151" "5" "3.8") (toe "121" "151.5" "4.6" "3.6")
   (shape "leon-skin" "M 98 118 C 104 94 146 80 184 92 C 198 100 200 126 186 136 C 170 145 128 146 108 138 C 101 134 97 127 98 118 Z")
   (shape "leon-stripe" "M 124 97 C 127 107 127 122 124 132")
   (shape "leon-stripe" "M 146 91 C 150 103 150 122 147 135")
   (shape "leon-stripe" "M 166 90 C 170 102 170 120 168 133")
   (shape "leon-crest" "M 104 104 Q 108 98 113 100 Q 117 94 123 95 Q 128 90 134 91 Q 139 86 146 88 Q 152 84 158 87 Q 164 85 170 89")
   (shape "leon-skin" "M 174 98 C 168 74 176 50 190 41 C 210 46 238 62 253 80 C 263 91 265 103 255 109 C 239 119 212 125 194 121 C 181 117 176 109 174 98 Z")
   (shape "leon-line" "M 190 42 C 194 56 200 66 206 70")
   (h/ellipse [(h/cls "leon-blush") (h/attr "cx" "240") (h/attr "cy" "108") (h/attr "rx" "7") (h/attr "ry" "3.6")])
   (shape "leon-line" "M 232 106 C 240 112 250 111 257 103")
   (dot "leon-nostril" "257" "90" "1.5")
   (dot "leon-skin" "221" "86" "19")
   (h/g [(h/cls "leon-look")]
     [(dot "leon-iris" "223" "86" "12.5") (dot "leon-pupil" "225" "87" "6") (dot "leon-shine" "219" "81" "3.4") (dot "leon-shine" "229" "92" "1.6")])
   (dot "leon-lid" "221" "86" "19.5")]

; (:m :ref SITE-DESIGN :do "one vector scene, one viewBox: the liana and Leon scale together from a phone corner to a wide screen; colours come from theme tokens so both themes recolour him")
fn leon -> h/Node
  (h/svg [(h/cls "leon") (h/attr "viewBox" "0 0 320 210") (h/attr "role" "img") (h/attr "aria-label" "Leon the chameleon, the AgentSlang mascot, sitting on a liana") (h/attr "focusable" "false")]
    [(h/g [(h/cls "leon-sway")] (listAppend (liana) (leonBody)))])

fn perch -> h/Node
  (h/a [(h/href "/") (h/cls "chameleon-perch") (h/id "chameleon-perch") (h/attr "title" "AgentSlang · Leon the chameleon")] [(leon)])

fn eggGroup side: String y: String x: String rot: String shapes: (List h/Node) -> h/Node
  (h/g [(h/cls "egg-item") (h/attr "data-egg" side) (h/attr "transform" (str "translate(" x "," y ") rotate(" rot ")" ))]
    shapes)

fn leftCycle offset: Int64 -> (List h/Node)
  [(eggGroup "L" (stringFromInt64 (+ offset 480)) "122" "36"
     [(h/circle [(h/attr "cx" "0") (h/attr "cy" "0") (h/attr "r" "11")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M-9 -6A11 11 0 0 0 9 -6")])
      (h/path [(h/attr "d" "M-7 -7L-38 -24M-9 2L-42 12M8 -6L36 -26M9 3L38 14")])])
   (eggGroup "L" (stringFromInt64 (+ offset 740)) "54" "-18"
     [(h/path [(h/attr "d" "M0 -24L18 -8L10 18L-10 18L-18 -8Z")])
      (h/path [(h/attr "d" "M-10 18L0 26L10 18M-6 -19L-12 -28M6 -19L12 -28")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M-18 -8L0 4L18 -8M0 -24L0 26")])])
   (eggGroup "L" (stringFromInt64 (+ offset 1000)) "118" "15"
     [(h/rect [(h/attr "x" "-32") (h/attr "y" "-13") (h/attr "width" "64") (h/attr "height" "26") (h/attr "rx" "2")])
      (h/circle [(h/attr "cx" "-14") (h/attr "cy" "-2") (h/attr "r" "5")])
      (h/circle [(h/attr "cx" "14") (h/attr "cy" "-2") (h/attr "r" "5")])
      (h/path [(h/attr "d" "M-20 13L-15 7L15 7L20 13")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M-6 -2L6 -2")])])
   (eggGroup "L" (stringFromInt64 (+ offset 1260)) "58" "-32"
     [(h/path [(h/attr "d" "M-12 -18L12 -18L6 0L-6 0Z")])
      (h/path [(h/attr "d" "M-6 0L6 0L18 18L-18 18Z")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M0 -18L0 18M-18 18L-24 26M18 18L24 26M0 18L0 28")])])
   (eggGroup "L" (stringFromInt64 (+ offset 1520)) "128" "26"
     [(h/path [(h/attr "d" "M-18 -20L12 -20L20 -12L20 20L-18 20Z")])
      (h/rect [(h/attr "x" "-10") (h/attr "y" "-20") (h/attr "width" "18") (h/attr "height" "11")])
      (h/rect [(h/attr "x" "-12") (h/attr "y" "4") (h/attr "width" "24") (h/attr "height" "16")])
      (h/circle [(h/cls "egg-dash") (h/attr "cx" "0") (h/attr "cy" "-2") (h/attr "r" "4")])])
   (eggGroup "L" (stringFromInt64 (+ offset 1780)) "56" "22"
     [(h/path [(h/attr "d" "M-13 6L-13 -8A13 13 0 0 1 13 -8L13 6Z")])
      (h/path [(h/attr "d" "M-17 6L17 6M-7 -4L7 -4M0 -10L0 2M-8 6L-8 22M0 6L0 26M8 6L8 22")])
      (h/circle [(h/cls "egg-dash") (h/attr "cx" "0") (h/attr "cy" "-4") (h/attr "r" "8")])])]

fn leftEggs -> (List h/Node)
  (listAppend (listAppend (leftCycle -1560) (leftCycle 0)) (listAppend (leftCycle 1560) (leftCycle 3120)))

fn rightCycle offset: Int64 -> (List h/Node)
  [(eggGroup "R" (stringFromInt64 (+ offset 180)) "118" "16"
     [(h/path [(h/attr "d" "M-10 -16L10 -16L16 -6L12 8L-12 8L-16 -6Z")])
      (h/rect [(h/attr "x" "-14") (h/attr "y" "8") (h/attr "width" "28") (h/attr "height" "8")])
      (h/path [(h/attr "d" "M-12 16L-24 28M-28 28L-18 28M12 16L24 28M18 28L28 28M-5 16L-8 24L8 24L5 16")])
      (h/circle [(h/cls "egg-dash") (h/attr "cx" "0") (h/attr "cy" "-5") (h/attr "r" "5")])])
   (eggGroup "R" (stringFromInt64 (+ offset 440)) "56" "-26"
     [(h/path [(h/attr "d" "M14 4C14 14 2 20 -8 16C-18 12 -22 -2 -16 -12C-10 -20 4 -22 12 -14C18 -8 16 4 8 8C2 10 -4 6 -4 0C-4 -4 0 -6 3 -4")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M14 4L4 -2M8 15L2 4M-6 16L-2 5M-16 6L-4 1M-15 -10L-3 -2M-2 -19L1 -4")])])
   (eggGroup "R" (stringFromInt64 (+ offset 700)) "122" "32"
     [(h/circle [(h/attr "cx" "0") (h/attr "cy" "-14") (h/attr "r" "4")])
      (h/circle [(h/attr "cx" "-12") (h/attr "cy" "10") (h/attr "r" "4")])
      (h/circle [(h/attr "cx" "0") (h/attr "cy" "2") (h/attr "r" "4")])
      (h/circle [(h/attr "cx" "12") (h/attr "cy" "-6") (h/attr "r" "4")])
      (h/circle [(h/attr "cx" "12") (h/attr "cy" "10") (h/attr "r" "4")])
      (h/circle [(h/attr "cx" "-12") (h/attr "cy" "-6") (h/attr "r" "4")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M-18 -18L18 -18L18 18L-18 18Z")])])
   (eggGroup "R" (stringFromInt64 (+ offset 960)) "64" "-18"
     [(h/path [(h/attr "d" "M-14 -10C-12 -19 -2 -22 6 -16C14 -20 22 -12 20 -2C20 8 10 14 2 12L-16 12C-22 12 -24 4 -18 0C-22 -4 -20 -10 -14 -10Z")])
      (h/path [(h/attr "d" "M2 4C6 -2 14 -2 16 4M11 1L13 1")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M-14 4C-8 0 -4 8 2 4")])])
   (eggGroup "R" (stringFromInt64 (+ offset 1220)) "116" "22"
     [(h/circle [(h/attr "cx" "0") (h/attr "cy" "-10") (h/attr "r" "6")])
      (h/path [(h/attr "d" "M0 -4L0 18M-7 0L7 0M0 18C-10 18 -16 11 -16 3M0 18C10 18 16 11 16 3M-16 3L-12 7M16 3L12 7")])
      (h/path [(h/cls "egg-dash") (h/attr "d" "M-16 3C-22 -4 -14 -16 0 -16")])])
   (eggGroup "R" (stringFromInt64 (+ offset 1480)) "54" "-28"
     [(h/rect [(h/attr "x" "-14") (h/attr "y" "-20") (h/attr "width" "28") (h/attr "height" "40") (h/attr "rx" "2")])
      (h/path [(h/attr "d" "M-5 -20A5 5 0 0 0 5 -20M-22 -12L-14 -12M-22 -4L-14 -4M-22 4L-14 4M-22 12L-14 12M14 -12L22 -12M14 -4L22 -4M14 4L22 4M14 12L22 12")])
      (h/rect [(h/cls "egg-dash") (h/attr "x" "-6") (h/attr "y" "-8") (h/attr "width" "12") (h/attr "height" "16")])])]

fn rightEggs -> (List h/Node)
  (listAppend (listAppend (rightCycle -1560) (rightCycle 0)) (listAppend (rightCycle 1560) (rightCycle 3120)))

; (:m :ref SITE-DESIGN :do "four copies of one 1560-unit cycle: the bridge slides each stream by one CSS transform modulo the period, so a scroll repaints nothing and any viewport up to 3120 units tall stays filled")
fn easterBackdrop -> h/Node
  (h/div [(h/cls "cosmic-bg") (h/id "easter-layer") (h/attr "aria-hidden" "true")]
    [(h/svg [(h/cls "easter-stream left") (h/attr "viewBox" "0 0 180 4680") (h/attr "data-period" "1560") (h/attr "fill" "none")] (leftEggs))
     (h/svg [(h/cls "easter-stream right") (h/attr "viewBox" "0 0 180 4680") (h/attr "data-period" "1560") (h/attr "fill" "none")] (rightEggs))])

fn iconSvg -> h/Node
  (tailLogoSvg "cham small" "favTailGrad")
