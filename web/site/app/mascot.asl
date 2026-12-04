(module aslSite/app/mascot
  :x [tailMark leon iconSvg easterBackdrop leonTail]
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

fn lid cx: String cy: String rx: String ry: String -> h/Node
  (h/ellipse [(h/cls "leon-lid") (h/attr "cx" cx) (h/attr "cy" cy) (h/attr "rx" rx) (h/attr "ry" ry)])

fn fmt x: Float64 -> String
  (let [(scaled (if (>= x 0.0) (+ (* x 100.0) 0.5) (- (* x 100.0) 0.5)))
        (r (optionOr (float64ToInt64 scaled) 0))
        (s (stringFromFloat64 (/ (int64ToFloat64 r) 100.0)))]
    (if (stringEndsWith? s ".0") (optionOr (stringSlice s 0 (- (stringLength s) 2)) s) s))

fn segLength depth: Int64 -> Float64
  (optionOr (listGet [70.0 60.0 55.0 50.0 45.0 40.0 35.0] (- depth 1)) 0.0)

fn segW1 depth: Int64 -> Float64
  (optionOr (listGet [37.0 32.0 26.0 20.0 14.0 9.0 5.0] (- depth 1)) 0.0)

fn segW2 depth: Int64 -> Float64
  (optionOr (listGet [32.0 26.0 20.0 14.0 9.0 5.0 3.0] (- depth 1)) 0.0)

fn tailShape length: Float64 w1: Float64 w2: Float64 -> String
  (str "M 0 " (fmt (- 0.0 w1))
       " C " (fmt (* length 0.4)) " " (fmt (* (- 0.0 (+ w1 w2)) 0.5))
       ", " (fmt (* length 0.7)) " " (fmt (* (- 0.0 w2) 1.05))
       ", " (fmt length) " " (fmt (- 0.0 w2))
       " C " (fmt (+ length (* w2 0.6))) " " (fmt (* (- 0.0 w2) 0.5))
       ", " (fmt (+ length (* w2 0.6))) " " (fmt (* w2 0.5))
       ", " (fmt length) " " (fmt w2)
       " C " (fmt (* length 0.7)) " " (fmt (* w2 1.05))
       ", " (fmt (* length 0.4)) " " (fmt (* (+ w1 w2) 0.5))
       ", 0 " (fmt w1)
       " C " (fmt (* w1 0.55)) " " (fmt (* w1 0.55))
       ", " (fmt (* w1 0.55)) " " (fmt (* (- 0.0 w1) 0.55))
       ", 0 " (fmt (- 0.0 w1))
       " Z")

fn tailFillShape length: Float64 w1: Float64 w2: Float64 -> String
  (str "M -3 " (fmt (- 0.0 w1))
       " C " (fmt (* length 0.4)) " " (fmt (* (- 0.0 (+ w1 w2)) 0.5))
       ", " (fmt (* length 0.7)) " " (fmt (* (- 0.0 w2) 1.05))
       ", " (fmt length) " " (fmt (- 0.0 w2))
       " C " (fmt (+ length (* w2 0.6))) " " (fmt (* (- 0.0 w2) 0.5))
       ", " (fmt (+ length (* w2 0.6))) " " (fmt (* w2 0.5))
       ", " (fmt length) " " (fmt w2)
       " C " (fmt (* length 0.7)) " " (fmt (* w2 1.05))
       ", " (fmt (* length 0.4)) " " (fmt (* (+ w1 w2) 0.5))
       ", -3 " (fmt w1)
       " C " (fmt (+ -3.0 (* w1 0.55))) " " (fmt (* w1 0.55))
       ", " (fmt (+ -3.0 (* w1 0.55))) " " (fmt (* (- 0.0 w1) 0.55))
       ", -3 " (fmt (- 0.0 w1))
       " Z")

fn tailLineShape length: Float64 w1: Float64 w2: Float64 -> String
  (str "M 0 " (fmt (- 0.0 w1))
       " C " (fmt (* length 0.4)) " " (fmt (* (- 0.0 (+ w1 w2)) 0.5))
       ", " (fmt (* length 0.7)) " " (fmt (* (- 0.0 w2) 1.05))
       ", " (fmt length) " " (fmt (- 0.0 w2))
       " C " (fmt (+ length (* w2 0.6))) " " (fmt (* (- 0.0 w2) 0.5))
       ", " (fmt (+ length (* w2 0.6))) " " (fmt (* w2 0.5))
       ", " (fmt length) " " (fmt w2)
       " C " (fmt (* length 0.7)) " " (fmt (* w2 1.05))
       ", " (fmt (* length 0.4)) " " (fmt (* (+ w1 w2) 0.5))
       ", 0 " (fmt w1))

fn tailMarkArc length: Float64 w1: Float64 w2: Float64 -> String
  (str "M " (fmt (* length 0.25)) " " (fmt (* (- 0.0 w1) 0.35))
       " Q " (fmt (* length 0.5)) " " (fmt (* (- 0.0 w1) 0.55))
       " " (fmt (* length 0.75)) " " (fmt (* (- 0.0 w2) 0.35)))

fn tailSegment depth: Int64 -> h/Node
  (let [(length (segLength depth)) (w1 (segW1 depth)) (w2 (segW2 depth))]
    (h/g [(h/cls (str "tail-seg tail-seg-" (stringFromInt64 depth)))]
      (listAppend
        (if (= depth 1)
          [(h/path [(h/cls "tail-shape") (h/attr "d" (tailShape (+ length 4.0) w1 w2)) (h/attr "fill" "#FFD8DF") (h/attr "stroke" "#682044") (h/attr "stroke-width" "5") (h/attr "stroke-linejoin" "round")])]
          [(h/path [(h/cls "tail-fill") (h/attr "d" (tailFillShape (+ length 4.0) w1 w2)) (h/attr "fill" "#FFD8DF") (h/attr "stroke" "none")])
           (h/path [(h/cls "tail-line") (h/attr "d" (tailLineShape (+ length 4.0) w1 w2)) (h/attr "fill" "none") (h/attr "stroke" "#682044") (h/attr "stroke-width" (if (>= depth 6) "4" "5")) (h/attr "stroke-linecap" "round") (h/attr "stroke-linejoin" "round")])])
        (listAppend
          (if (and (>= depth 2) (<= depth 5))
            [(h/path [(h/cls "tail-mark") (h/attr "d" (tailMarkArc length w1 w2)) (h/attr "stroke" "#F49ABB") (h/attr "stroke-width" "3") (h/attr "fill" "none")])]
            [])
          (if (< depth 7)
            [(h/g [(h/attr "transform" (str "translate(" (fmt length) ",0)"))]
               [(tailSegment (+ depth 1))])]
            [])))))

fn leonTail -> h/Node
  (h/svg [(h/cls "leon-tail") (h/attr "viewBox" "0 0 640 640") (h/attr "aria-hidden" "true") (h/attr "focusable" "false")]
    [(h/g [(h/attr "transform" "translate(90,424) rotate(100)")]
       [(h/ellipse [(h/cls "tail-root") (h/attr "cx" "-14") (h/attr "cy" "14") (h/attr "rx" "46") (h/attr "ry" "32") (h/attr "transform" "rotate(-8 -14 14)") (h/attr "fill" "#FFD8DF") (h/attr "stroke" "none")])
        (tailSegment 1)])])

fn leon -> h/Node
  (h/div [(h/cls "leon")]
    [(h/div [(h/cls "leon-swing")]
      [(h/img [(h/cls "leon-art") (h/src "/leon-body.webp") (h/alt "Leon the chameleon, the AgentSlang mascot") (h/attr "width" "640") (h/attr "height" "640")])
       (leonTail)
       (h/svg [(h/cls "leon-lids") (h/attr "viewBox" "0 0 1024 1024") (h/attr "aria-hidden" "true") (h/attr "focusable" "false")]
         [(lid "574" "305" "80" "84")
          (lid "814" "296" "33" "78")
          (h/path [(h/cls "leon-lash") (h/attr "d" "M 512 338 Q 574 392 636 338")])
          (h/path [(h/cls "leon-lash") (h/attr "d" "M 786 330 Q 811 372 836 330")])])])])

fn cyberLeaf tx: String ty: String rot: String -> h/Node
  (h/g [(h/cls "branch-leaf") (h/attr "transform" (str "translate(" tx "," ty ") rotate(" rot ")" ))]
    [(h/path [(h/attr "d" "M 0 0 Q 13 -8 26 0 Q 13 8 0 0")])
     (h/line [(h/attr "x1" "0") (h/attr "y1" "0") (h/attr "x2" "26") (h/attr "y2" "0")])])

fn cornerBranch -> h/Node
  (h/svg [(h/cls "corner-branch-svg") (h/attr "viewBox" "0 0 200 120") (h/attr "aria-hidden" "true") (h/attr "focusable" "false")]
    [(h/path [(h/cls "corner-branch") (h/attr "d" "M 0 14 C 25 24 45 42 65 56 C 90 66 120 70 145 78 C 147 80 148 83 148 86 C 147 83 146 80 145 81 C 120 74 90 69 65 61 C 45 48 25 30 0 22 Z")])
     (cyberLeaf "50" "53" "-28")
     (cyberLeaf "100" "68" "15")
     (cyberLeaf "128" "75" "-20")])

fn cornerVineWide -> h/Node
  (h/svg [(h/cls "corner-vine wide") (h/attr "aria-hidden" "true") (h/attr "focusable" "false")]
    [(h/path [(h/cls "corner-vine-stem") (h/attr "d" "M 30 2200 C 20 1500 33 900 34 500 C 23 300 14 160 10 84 Q 12 80 14 84 C 19 160 29 300 40 500 C 41 900 30 1500 40 2200 Z")])
     (cyberLeaf "32" "1200" "-28")
     (cyberLeaf "35" "900" "24")
     (cyberLeaf "36" "600" "-22")
     (cyberLeaf "28" "350" "28")
     (cyberLeaf "20" "172" "-18")
     (h/path [(h/cls "vine-tendril") (h/attr "d" "M 38 700 C 53 690 58 710 50 720 C 44 728 36 720 40 712")])
     (h/path [(h/cls "vine-tendril") (h/attr "d" "M 24 250 C 12 240 8 258 16 266 C 22 272 30 264 26 256")])])

fn vineLeafSmall tx: String ty: String rot: String -> h/Node
  (h/g [(h/cls "branch-leaf") (h/attr "transform" (str "translate(" tx "," ty ") rotate(" rot ") scale(0.4)"))]
    [(h/path [(h/attr "d" "M 0 0 Q 13 -8 26 0 Q 13 8 0 0")])
     (h/line [(h/attr "x1" "0") (h/attr "y1" "0") (h/attr "x2" "26") (h/attr "y2" "0")])])

fn cornerVineSlim -> h/Node
  (h/svg [(h/cls "corner-vine slim") (h/attr "aria-hidden" "true") (h/attr "focusable" "false")]
    [(h/path [(h/cls "corner-vine-stem") (h/attr "d" "M 8 2200 C 10 1500 6 900 9 500 C 7 300 10 160 10 84 Q 12 80 14 84 C 14 160 13 300 15 500 C 12 900 16 1500 14 2200 Z")])
     (vineLeafSmall "10" "900" "-25")
     (vineLeafSmall "10" "500" "25")
     (vineLeafSmall "10" "250" "-20")])

fn eggGroup side: String y: String x: String rot: String shapes: (List h/Node) -> h/Node
  (h/g [(h/cls "egg-item") (h/attr "data-egg" side) (h/attr "data-y" y) (h/attr "data-x" x) (h/attr "data-r" rot) (h/attr "transform" (str "translate(" x "," y ") rotate(" rot ")" ))]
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
  (listAppend (leftCycle 0) (leftCycle 1560))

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
  (listAppend (rightCycle 0) (rightCycle 1560))

fn easterBackdrop -> h/Node
  (h/div [(h/cls "cosmic-bg") (h/id "easter-layer") (h/attr "aria-hidden" "true")]
    [(cornerVineWide)
     (cornerVineSlim)
     (h/a [(h/href "/") (h/cls "chameleon-perch") (h/id "chameleon-perch") (h/attr "title" "AgentSlang · Leon the chameleon")]
       [(cornerBranch)
        (leon)])
     (h/svg [(h/cls "easter-stream left") (h/attr "viewBox" "0 0 180 1000") (h/attr "preserveAspectRatio" "xMinYMin slice") (h/attr "fill" "none")] (leftEggs))
     (h/svg [(h/cls "easter-stream right") (h/attr "viewBox" "0 0 180 1000") (h/attr "preserveAspectRatio" "xMinYMin slice") (h/attr "fill" "none")] (rightEggs))])

fn iconSvg -> h/Node
  (tailLogoSvg "cham small" "favTailGrad")
