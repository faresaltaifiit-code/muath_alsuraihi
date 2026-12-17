import CoreGraphics
import Foundation

/// Moves the lines of a page apart so that the text fills a tall screen.
/// Letters keep their size and shape: whole lines of the original page are
/// shown a little higher or lower. Same rule as lib/line_spread.dart.
struct MushafLineSpread {
  /// Each cut is a staircase of `x, y` pairs between two lines, in PDF points
  /// from the top left of the page. No cut touches any ink except the upright
  /// sides of the page frame.
  let cuts: [[CGFloat]]
  /// The inner edges of that frame: left, then right. Negative where it is absent.
  let frame: [CGFloat]

  init?(_ value: Any?, frame sides: Any?) {
    guard let rows = value as? [[NSNumber]], !rows.isEmpty else { return nil }
    let cuts = rows.map { $0.map { CGFloat($0.doubleValue) } }
    guard cuts.allSatisfy({ $0.count >= 2 && $0.count % 2 == 0 && $0.allSatisfy { $0.isFinite } })
    else { return nil }
    self.cuts = cuts
    let frame = (sides as? [NSNumber])?.map { CGFloat($0.doubleValue) } ?? []
    self.frame = frame.count == 2 && frame.allSatisfy { $0.isFinite } ? frame : []
  }

  /// The free height, in PDF points, that is shared between the lines.
  func extra(size: CGSize, canvas: CGSize) -> CGFloat {
    let scale = min(size.width / canvas.width, size.height / canvas.height)
    guard scale.isFinite, scale > 0 else { return 0 }
    return max(0, min(size.height / scale - canvas.height - 8, CGFloat(cuts.count) * 10))
  }

  /// One line of the page: where it is drawn at first, and how far it moves.
  struct Band {
    let areas: [CGRect]
    let shift: CGFloat
  }

  private func height(of cut: [CGFloat], at x: CGFloat) -> CGFloat {
    var y = cut[1]
    var i = 2
    while i < cut.count && cut[i] <= x {
      y = cut[i + 1]
      i += 2
    }
    return y
  }

  /// The lines of a page drawn at `origin + point * scale` inside `bounds`.
  /// All edges and moves are whole pixels, so nothing is blurred or doubled.
  func bands(origin: CGPoint, scale: CGFloat, extra: CGFloat, bounds: CGRect, pixels: CGFloat) -> [Band] {
    func snap(_ value: CGFloat) -> CGFloat { return (value * pixels).rounded() / pixels }
    let far = bounds.height + extra * scale + 100
    return (0...cuts.count).map { line in
      let above = line > 0 ? cuts[line - 1] : nil
      let below = line < cuts.count ? cuts[line] : nil
      var steps = Set<CGFloat>()
      for cut in [above, below] {
        guard let cut = cut else { continue }
        for i in stride(from: 2, to: cut.count, by: 2) { steps.insert(cut[i]) }
      }
      let inner = steps.sorted()
      var areas: [CGRect] = []
      for i in 0...inner.count {
        let left = i == 0 ? bounds.minX : snap(origin.x + inner[i - 1] * scale)
        let right = i == inner.count ? bounds.maxX : snap(origin.x + inner[i] * scale)
        let x = i == 0 ? -CGFloat.greatestFiniteMagnitude : inner[i - 1]
        let top = above.map { snap(origin.y + height(of: $0, at: x) * scale) } ?? bounds.minY - far
        let bottom = below.map { snap(origin.y + height(of: $0, at: x) * scale) } ?? bounds.maxY + far
        if right > left && bottom > top {
          areas.append(CGRect(x: left, y: top, width: right - left, height: bottom - top))
        }
      }
      let share = CGFloat(line) / CGFloat(cuts.count) - 0.5
      return Band(areas: areas, shift: snap(extra * share * scale))
    }
  }

  /// A space that opened in the side of the page frame. The thin row of the
  /// page above `row` holds only the frame, and is stretched over `area`.
  struct Gap {
    let area: CGRect
    let row: CGFloat
  }

  func gaps(origin: CGPoint, scale: CGFloat, extra: CGFloat, bounds: CGRect, pixels: CGFloat) -> [Gap] {
    func snap(_ value: CGFloat) -> CGFloat { return (value * pixels).rounded() / pixels }
    var result: [Gap] = []
    for (side, edge) in frame.enumerated() where edge >= 0 {
      let left = side == 0 ? bounds.minX : max(bounds.minX, snap(origin.x + (edge - 0.4) * scale))
      let right = side == 0 ? min(bounds.maxX, snap(origin.x + (edge + 0.4) * scale)) : bounds.maxX
      if right <= left { continue }
      for line in 0..<cuts.count {
        let row = snap(origin.y + height(of: cuts[line], at: edge) * scale)
        let top = row + snap(extra * (CGFloat(line) / CGFloat(cuts.count) - 0.5) * scale)
        let bottom = row + snap(extra * (CGFloat(line + 1) / CGFloat(cuts.count) - 0.5) * scale)
        if bottom > top {
          result.append(Gap(area: CGRect(x: left, y: top, width: right - left, height: bottom - top), row: row))
        }
      }
    }
    return result
  }
}
