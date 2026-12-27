// swiftc ios/Reader/CBZ/{ComicPaneLayout,ComicSpreadLayout}.swift tests/comic-fold/main.swift -o /tmp/comic-fold && /tmp/comic-fold
import CoreGraphics

let safe = CGRect(x: 0, y: 12, width: 760, height: 692)
let fold = CGRect(x: 390, y: 0, width: 24, height: 720)
let flat = ComicPaneLayout(safe: safe, division: nil, paired: true, requestedGap: 4)
precondition(flat.frame == safe && flat.gap == 4 && flat.tabletopTop == nil)
let book = ComicPaneLayout(safe: safe, division: fold, paired: true, requestedGap: 4)
precondition(book.gap == 24 && book.frame.midX == fold.midX)
precondition(book.frame.maxX == safe.maxX && book.frame.minX >= safe.minX)
let cover = ComicPaneLayout(safe: safe, division: fold, paired: false, requestedGap: 0)
precondition(cover.frame.maxX == fold.minX && cover.frame.minX == safe.minX)
let railLeft = safe.offsetBy(dx: 60, dy: 0)
let wide = ComicPaneLayout(safe: railLeft, division: fold, paired: false, requestedGap: 0)
precondition(wide.frame.minX == fold.maxX && wide.frame.maxX == railLeft.maxX)
let table = ComicPaneLayout(safe: safe, division: CGRect(x: 0, y: 330, width: 820, height: 40),
                            paired: false, requestedGap: 0)
precondition(table.frame.maxY == 330 && table.tabletopTop == 370)
let groups = ComicSpreadLayout(standalone: [false, false, false, true, false, false],
                               coverAlone: true, shift: false,
                               hints: ["alone", "pair", "pair", "alone", "pair", "pair"])
precondition(groups.spreads.map { $0[0] } == [0, 1, 3, 4])
precondition(groups.spread(containing: 2) == [1, 2])
precondition(groups.nextSpreadStart(from: 1) == 3)
print("Comic fold checks passed")
