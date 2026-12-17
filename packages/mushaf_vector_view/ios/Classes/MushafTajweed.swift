import CoreGraphics
import Foundation
import zlib

/// The letters of one page that have a tajweed colour. Only the ink already
/// printed on the page changes its colour: nothing is added to the page.
final class MushafTajweed {
  private let groups: [(colour: Int, path: CGPath)]
  private init(groups: [(colour: Int, path: CGPath)]) { self.groups = groups }

  private static let cache: NSCache<NSString, MushafTajweed> = {
    let value = NSCache<NSString, MushafTajweed>()
    value.countLimit = 8
    return value
  }()

  /// Same order as tooling/mushaf_lines/export.py.
  private static let onLight: [(CGFloat, CGFloat, CGFloat)] = [
    (163, 165, 165), (206, 158, 0), (255, 123, 0), (244, 0, 0),
    (181, 0, 0), (9, 176, 0), (47, 173, 255), (63, 72, 230),
  ]
  private static let onDark: [(CGFloat, CGFloat, CGFloat)] = [
    (124, 138, 132), (232, 190, 60), (255, 152, 66), (255, 106, 96),
    (226, 62, 74), (72, 207, 92), (96, 198, 255), (132, 142, 255),
  ]

  static func load(_ url: URL) -> MushafTajweed? {
    let key = url.lastPathComponent as NSString
    if let ready = cache.object(forKey: key) { return ready }
    guard let file = try? Data(contentsOf: url), let data = inflate(file), let made = parse(data) else { return nil }
    cache.setObject(made, forKey: key)
    return made
  }

  private static func inflate(_ file: Data) -> [UInt8]? {
    guard file.count > 4 else { return nil }
    let bytes = [UInt8](file)
    let size = bytes[0..<4].reduce(0) { ($0 << 8) | Int($1) }
    guard size > 5, size <= 4 * 1024 * 1024 else { return nil }
    var output = [UInt8](repeating: 0, count: size)
    var length = uLongf(size)
    let source = Array(bytes[4...])
    let status = uncompress(&output, &length, source, uLong(source.count))
    guard status == Z_OK, length == uLongf(size) else { return nil }
    return output
  }

  private struct Reader {
    let data: [UInt8]
    var position: Int
    mutating func unsigned() -> Int? {
      var value = 0
      var shift = 0
      while position < data.count && shift < 35 {
        let byte = Int(data[position])
        position += 1
        value |= (byte & 127) << shift
        if byte < 128 { return value }
        shift += 7
      }
      return nil
    }
    mutating func signed() -> CGFloat? {
      guard let value = unsigned() else { return nil }
      return CGFloat(value & 1 == 0 ? value >> 1 : -((value + 1) >> 1))
    }
    mutating func move(_ point: CGPoint) -> CGPoint? {
      guard let x = signed(), let y = signed() else { return nil }
      return CGPoint(x: point.x + x, y: point.y + y)
    }
  }

  private static func parse(_ data: [UInt8]) -> MushafTajweed? {
    guard data.count > 5, Array(data[0..<4]) == Array("TJW1".utf8) else { return nil }
    var reader = Reader(data: data, position: 5)
    // The file counts in steps of 1/25 of a PDF point.
    var unit = CGAffineTransform(scaleX: 0.04, y: 0.04)
    var groups: [(colour: Int, path: CGPath)] = []
    for _ in 0..<Int(data[4]) {
      guard reader.position < data.count else { return nil }
      let colour = Int(data[reader.position])
      reader.position += 1
      guard colour < onLight.count, let count = reader.unsigned() else { return nil }
      let path = CGMutablePath()
      var here = CGPoint.zero
      for _ in 0..<count {
        guard let start = reader.move(here), let pieces = reader.unsigned() else { return nil }
        here = start
        path.move(to: start)
        for _ in 0..<pieces {
          guard let control = reader.move(here), let end = reader.move(control) else { return nil }
          path.addQuadCurve(to: end, control: control)
          here = end
        }
        path.closeSubpath()
      }
      guard let sized = path.copy(using: &unit) else { return nil }
      groups.append((colour: colour, path: sized))
    }
    return reader.position == data.count ? MushafTajweed(groups: groups) : nil
  }

  /// `top` is the height of the PDF page. The context is in PDF space.
  func draw(in context: CGContext, top: CGFloat, dark: Bool) {
    context.saveGState()
    defer { context.restoreGState() }
    context.translateBy(x: 0, y: top)
    context.scaleBy(x: 1, y: -1)
    // Dark ink takes the colour and light paper does not, or the reverse.
    context.setBlendMode(dark ? .darken : .lighten)
    context.setLineWidth(0.3)
    context.setLineJoin(.round)
    for group in groups {
      let value = (dark ? MushafTajweed.onDark : MushafTajweed.onLight)[group.colour]
      guard let colour = CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(),
                                 components: [value.0 / 255, value.1 / 255, value.2 / 255, 1])
      else { continue }
      context.setFillColor(colour)
      context.setStrokeColor(colour)
      context.addPath(group.path)
      context.drawPath(using: .fillStroke)
    }
  }
}
