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
    "black-001": "eab5518fab8789c366219d209b84415d6d5215214ebf3f24bbc90a01d04f55ae",
    "black-002": "db2630c959505276cc584d3f63ab63315bed8c888f8d743b2a921971371a2ffd",
    "black-003": "db662e4373db125fda7ad32608b7e473b0e717111098def3024ae19410b3c910",
    "black-004": "072856bb36232c055114ee298fb99cb27a8f72f159bc6eaeae2395c7f05afc2d",
    "gray-001": "cdded43b6af4fe6b0db0dccb3a58a8edde459d10e63e97c16e85432465f975ec",
    "gray-002": "f6fd40a2e0c56f20184ad1a53a1818baf586e397dea20857fac130cab73082cb",
    "gray-003": "f30e35737733749c4134b970fd1803fc759bd3b1547e614b62b93a4605159b65",
    "gray-004": "77b371a2ad7081d39d01445526871ece464d62cf622e891654d6a0de559d6b68",
    "brown-001": "97d54ec5e9d052ac3a0b0d441363a7f0c256967e7217f580a4871a87782d8e0f",
    "brown-002": "c3a40310368d80a12aa3e8f9b88c671622c24d6b3846077dd91151dbe87f4a9f",
    "brown-003": "bc19f2af8e62f0410a5be99a3aac44f57fb92d67ef2f34d3c5a8a3c7e6c5fc75",
    "brown-004": "edd2ea3443bf9b4bdbb982e5aedf1b7517e0910d86b2a780ff6d5e2ae7a2d57a",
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

  static func document(originalURL: URL, deltaURL: URL, page: String, appearance: String) -> CGPDFDocument? {
    guard let expectedHash = expected["\(appearance)-\(page)"] ?? (appearance == "emerald" ? expected[page] : nil) else { return nil }
    let cacheKey = "\(appearance)-\(page)" as NSString
    if let cached = cache.object(forKey: cacheKey) {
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
    cache.setObject(output as NSData, forKey: cacheKey, cost: output.count)
    return document
  }
}
