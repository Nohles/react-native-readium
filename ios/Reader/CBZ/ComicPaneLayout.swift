import CoreGraphics

/// All coordinates are local to the reader. The Duo status rail can make the
/// safe rectangle asymmetric around the physical hinge.
struct ComicPaneLayout {
  let frame: CGRect
  let gap: CGFloat
  let tabletopTop: CGFloat?

  init(safe: CGRect, division: CGRect?, paired: Bool, requestedGap: CGFloat) {
    guard let fold = division, safe.contains(CGPoint(x: fold.midX, y: fold.midY)) else {
      frame = safe
      gap = requestedGap
      tabletopTop = nil
      return
    }
    if fold.width > fold.height {
      frame = CGRect(x: safe.minX, y: safe.minY, width: safe.width,
                     height: max(1, fold.minY - safe.minY))
      gap = requestedGap
      tabletopTop = fold.maxY
      return
    }
    tabletopTop = nil
    if paired {
      let half = min(fold.midX - safe.minX, safe.maxX - fold.midX)
      frame = CGRect(x: fold.midX - half, y: safe.minY, width: half * 2, height: safe.height)
      gap = max(requestedGap, fold.width)
    } else {
      // Place a cover or a stored wide scan wholly on the larger side.
      let left = fold.minX - safe.minX
      let right = safe.maxX - fold.maxX
      frame = CGRect(x: left >= right ? safe.minX : fold.maxX, y: safe.minY,
                     width: max(left, right, 1), height: safe.height)
      gap = requestedGap
    }
  }
}
