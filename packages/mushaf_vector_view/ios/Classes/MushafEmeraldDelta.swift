import Foundation
import CoreGraphics
import CryptoKit
import zlib

/// Reconstructs only the four bundled experimental pages. Every input and
/// output is checked before Core Graphics is allowed to open the result.
enum MushafEmeraldDelta {
  private static let expected: [String: String] = [
    "001": "2dbc164047de8b3a04648b6cd55dde0132e5ae676d999ed481cba03c13f7bbe7",
    "002": "90805a57e679aea1cda1de1d998bcc8f28aaa3a35c7eff880d10d5e05b0b8a4e",
    "003": "69e189596286f07945fca7660d8738e72d52d82f87761bed530d3c3e97e31f66",
    "004": "04640cff8909b41e4c02825608bb1f0bde9c16f8164f4f684e8d6c5e40d3bec5",
  ]
  private static let cache: NSCache<NSString, NSData> = {
    let value = NSCache<NSString, NSData>()
    value.countLimit = 2
    value.totalCostLimit = 5 * 1024 * 1024
    return value
  }()

  private static func number(_ data: Data, _ offset: Int) -> Int? {
    guard offset >= 0, offset <= data.count - 4 else { return nil }
    return data[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) }
  }

  static func document(originalURL: URL, deltaURL: URL, page: String) -> CGPDFDocument? {
    guard let expectedHash = expected[page] else { return nil }
    if let cached = cache.object(forKey: page as NSString) {
      guard let provider = CGDataProvider(data: (cached as Data) as CFData) else { return nil }
      return CGPDFDocument(provider)
    }
    guard let base = try? Data(contentsOf: originalURL),
          let delta = try? Data(contentsOf: deltaURL), delta.count >= 76,
          delta.prefix(4) == Data("MUD1".utf8),
          let outputSize = number(delta, 4), let patchSize = number(delta, 8),
          outputSize > 0, outputSize <= 4 * 1024 * 1024,
          patchSize > 0, patchSize <= 1024 * 1024,
          Data(SHA256.hash(data: base)) == delta.subdata(in: 12..<44),
          delta.subdata(in: 44..<76).map({ String(format: "%02x", $0) }).joined() == expectedHash
    else { return nil }

    let compressed = delta.dropFirst(76)
    var patch = Data(count: patchSize)
    var decodedLength = uLongf(patchSize)
    let status = patch.withUnsafeMutableBytes { destination in
      compressed.withUnsafeBytes { source in
        uncompress(destination.bindMemory(to: Bytef.self).baseAddress, &decodedLength,
                   source.bindMemory(to: Bytef.self).baseAddress, uLong(compressed.count))
      }
    }
    guard status == Z_OK, decodedLength == uLongf(patchSize) else { return nil }
    var position = 0
    var output = Data()
    output.reserveCapacity(outputSize)
    while position < patch.count {
      let operation = patch[position]; position += 1
      if operation == 0 {
        guard let offset = number(patch, position), let length = number(patch, position + 4),
              length > 0, offset <= base.count, length <= base.count - offset,
              length <= outputSize - output.count else { return nil }
        position += 8
        output.append(base.subdata(in: offset..<(offset + length)))
      } else if operation == 1 {
        guard let length = number(patch, position), length > 0 else { return nil }
        position += 4
        guard position <= patch.count, length <= patch.count - position,
              length <= outputSize - output.count else { return nil }
        output.append(patch.subdata(in: position..<(position + length)))
        position += length
      } else { return nil }
    }
    guard output.count == outputSize,
          SHA256.hash(data: output).map({ String(format: "%02x", $0) }).joined() == expectedHash,
          let provider = CGDataProvider(data: output as CFData),
          let document = CGPDFDocument(provider), document.numberOfPages == 1 else { return nil }
    cache.setObject(output as NSData, forKey: page as NSString, cost: output.count)
    return document
  }
}
