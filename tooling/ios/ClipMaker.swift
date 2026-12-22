import AVFoundation
import Flutter
import UIKit

/// Makes the video of a recitation on the phone itself, with its own encoders.
/// Dart decides what is seen and when; this only draws and packs it:
/// `decode` turns the recording into plain samples, which Dart measures, and
/// `make` joins the pictures, the moving bars and those samples into an MP4.
final class ClipMaker {
  private enum Fault: Error {
    case stopped
    case failed(String)
  }

  private let channel: FlutterMethodChannel
  private let worker = DispatchQueue(label: "com.faresaltaifi.muath_alsuraihi.clip", qos: .userInitiated)
  private let lock = NSLock()
  private var halted = false
  // On the main thread alone: how many clips are being made, and what the
  // screen was told before the first of them.
  private var making = 0
  private var wasAwake = false

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "com.faresaltaifi.muath_alsuraihi/clip", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      let arguments = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "decode": self.run(result) { try self.decode(arguments) }
      case "make": self.make(arguments, result)
      case "stop":
        self.setHalted(true)
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setHalted(_ value: Bool) {
    lock.lock()
    halted = value
    lock.unlock()
  }

  private func checkHalted() throws {
    lock.lock()
    let now = halted
    lock.unlock()
    if now { throw Fault.stopped }
  }

  private func run(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?, then: (() -> Void)? = nil) {
    setHalted(false)
    worker.async {
      var answer: Any?
      do {
        answer = try work()
      } catch Fault.stopped {
        answer = FlutterError(code: "stopped", message: nil, details: nil)
      } catch Fault.failed(let reason) {
        answer = FlutterError(code: "clip_failed", message: reason, details: nil)
      } catch {
        answer = FlutterError(code: "clip_failed", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async {
        then?()
        result(answer)
      }
    }
  }

  private func make(_ arguments: [String: Any], _ result: @escaping FlutterResult) {
    // A phone that locks itself takes the encoder away in the middle.
    if making == 0 { wasAwake = UIApplication.shared.isIdleTimerDisabled }
    making += 1
    UIApplication.shared.isIdleTimerDisabled = true
    run(result, {
      let film = try Film(arguments)
      do {
        try self.write(film)
      } catch {
        try? FileManager.default.removeItem(at: film.target)
        throw error
      }
      return film.target.path
    }, then: {
      self.making -= 1
      if self.making == 0 { UIApplication.shared.isIdleTimerDisabled = self.wasAwake }
    })
  }

  // MARK: - The recording as samples

  private func decode(_ arguments: [String: Any]) throws -> [String: Int] {
    guard let from = arguments["from"] as? String, let to = arguments["to"] as? String else {
      throw Fault.failed("arguments")
    }
    let asset = AVURLAsset(
      url: URL(fileURLWithPath: from), options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    guard let track = asset.tracks(withMediaType: .audio).first else { throw Fault.failed("no sound") }
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ])
    output.alwaysCopiesSampleData = false
    reader.add(output)
    guard FileManager.default.createFile(atPath: to, contents: nil),
          let file = FileHandle(forWritingAtPath: to) else { throw Fault.failed("file") }
    defer { try? file.close() }
    guard reader.startReading() else { throw reader.error ?? Fault.failed("reader") }
    var rate = 0
    var channels = 0
    while let sample = output.copyNextSampleBuffer() {
      do {
        try checkHalted()
      } catch {
        reader.cancelReading()
        throw error
      }
      if rate == 0, let format = CMSampleBufferGetFormatDescription(sample),
         let basic = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee {
        rate = Int(basic.mSampleRate)
        channels = Int(basic.mChannelsPerFrame)
      }
      guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
      let length = CMBlockBufferGetDataLength(block)
      if length == 0 { continue }
      var bytes = Data(count: length)
      let status = bytes.withUnsafeMutableBytes { raw in
        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: raw.baseAddress!)
      }
      guard status == kCMBlockBufferNoErr else { throw Fault.failed("samples \(status)") }
      try file.write(contentsOf: bytes)
    }
    guard reader.status == .completed, rate > 0, channels > 0 else {
      throw reader.error ?? Fault.failed("reader")
    }
    return ["rate": rate, "channels": channels]
  }

  // MARK: - The film

  private struct Film {
    let target: URL
    let sound: Data
    let rate: Int
    let channels: Int
    let base: CGImage
    let pictures: [String]
    let fps: Int
    let frames: Int
    /// For each frame, the picture on it, how much of it and how much of the bars, 0 to 255.
    let shows: [Int32]
    let levels: [UInt8]
    let count: Int
    /// Left, top, width, height, radius; as parts of the width.
    let bars: [CGFloat]
    let ink: Int

    init(_ arguments: [String: Any]) throws {
      guard let to = arguments["to"] as? String,
            let pcm = arguments["pcm"] as? String,
            let rate = arguments["rate"] as? Int,
            let channels = arguments["channels"] as? Int,
            let base = arguments["base"] as? String,
            let pictures = arguments["verses"] as? [String],
            let fps = arguments["fps"] as? Int,
            let frames = arguments["frames"] as? Int, frames > 0,
            let shows = arguments["shows"] as? FlutterStandardTypedData,
            let levels = arguments["levels"] as? FlutterStandardTypedData,
            let bars = arguments["bars"] as? [Double], bars.count == 5,
            let ink = arguments["color"] as? Int
      else { throw Fault.failed("arguments") }
      target = URL(fileURLWithPath: to)
      sound = try Data(contentsOf: URL(fileURLWithPath: pcm), options: .mappedIfSafe)
      self.rate = rate
      self.channels = channels
      self.base = try Film.picture(base)
      self.pictures = pictures
      self.fps = fps
      self.frames = frames
      var numbers = [Int32](repeating: 0, count: shows.data.count / 4)
      _ = numbers.withUnsafeMutableBytes { shows.data.copyBytes(to: $0) }
      self.shows = numbers
      self.levels = [UInt8](levels.data)
      count = self.levels.count / frames
      self.bars = bars.map { CGFloat($0) }
      self.ink = ink
      guard numbers.count == frames * 3, count > 0 else { throw Fault.failed("frames") }
    }

    static func picture(_ path: String) throws -> CGImage {
      guard let image = UIImage(contentsOfFile: path)?.cgImage else { throw Fault.failed("picture") }
      return image
    }
  }

  private func write(_ film: Film) throws {
    let width = 1080, height = 1920
    try? FileManager.default.removeItem(at: film.target)
    let writer = try AVAssetWriter(outputURL: film.target, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    let seen: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 700_000,
        AVVideoMaxKeyFrameIntervalKey: film.fps * 4,
        AVVideoExpectedSourceFrameRateKey: film.fps,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
      ],
    ]
    let heard: [String: Any] = [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVSampleRateKey: film.rate,
      AVNumberOfChannelsKey: film.channels,
      AVEncoderBitRateKey: (film.rate >= 44100 ? 64_000 : 32_000) * film.channels,
    ]
    // Asked first: settings it does not know end the app rather than throw.
    guard writer.canApply(outputSettings: seen, forMediaType: .video),
          writer.canApply(outputSettings: heard, forMediaType: .audio) else { throw Fault.failed("settings") }
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: seen)
    let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: heard)
    video.expectsMediaDataInRealTime = false
    audio.expectsMediaDataInRealTime = false
    let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
      kCVPixelBufferCGImageCompatibilityKey as String: true,
      kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
    ])
    guard writer.canAdd(video), writer.canAdd(audio) else { throw Fault.failed("inputs") }
    writer.add(video)
    writer.add(audio)
    guard writer.startWriting() else { throw writer.error ?? Fault.failed("writer") }
    writer.startSession(atSourceTime: .zero)
    do {
      let sound = try Sound(film)
      let canvas = try Canvas(film, width: width, height: height)
      // The writer wants the two side by side: whichever is ready is fed.
      func wait(until ready: () -> Bool) throws {
        while !ready() {
          try checkHalted()
          guard writer.status == .writing else { throw writer.error ?? Fault.failed("writer") }
          if try !sound.feed(audio, writer) { Thread.sleep(forTimeInterval: 0.002) }
        }
      }
      var told = 0
      for frame in 0..<film.frames {
        try checkHalted()
        try wait { video.isReadyForMoreMediaData }
        try autoreleasepool {
          guard let pool = frames.pixelBufferPool else { throw writer.error ?? Fault.failed("pool") }
          var made: CVPixelBuffer?
          CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
          guard let buffer = made else { throw Fault.failed("buffer") }
          try canvas.draw(frame, on: buffer)
          let time = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(film.fps))
          guard frames.append(buffer, withPresentationTime: time) else {
            throw writer.error ?? Fault.failed("frame")
          }
        }
        let percent = (frame + 1) * 100 / film.frames
        if percent != told {
          told = percent
          DispatchQueue.main.async { [channel] in channel.invokeMethod("progress", arguments: percent) }
        }
      }
      video.markAsFinished()
      try wait { sound.finished }
      writer.endSession(atSourceTime: CMTime(value: CMTimeValue(film.frames), timescale: CMTimeScale(film.fps)))
      let done = DispatchSemaphore(value: 0)
      writer.finishWriting { done.signal() }
      done.wait()
      guard writer.status == .completed else { throw writer.error ?? Fault.failed("writer") }
      try checkHalted()
    } catch {
      if writer.status == .writing { writer.cancelWriting() }
      throw error
    }
  }

  /// The samples, handed over a piece at a time.
  private final class Sound {
    private let data: Data
    private let rate: Int
    private let frameSize: Int
    private let format: CMAudioFormatDescription
    private var at = 0
    private(set) var finished = false

    init(_ film: Film) throws {
      data = film.sound
      rate = film.rate
      frameSize = film.channels * 2
      var basic = AudioStreamBasicDescription(
        mSampleRate: Double(film.rate), mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
        mBytesPerPacket: UInt32(frameSize), mFramesPerPacket: 1, mBytesPerFrame: UInt32(frameSize),
        mChannelsPerFrame: UInt32(film.channels), mBitsPerChannel: 16, mReserved: 0)
      var made: CMAudioFormatDescription?
      CMAudioFormatDescriptionCreate(
        allocator: nil, asbd: &basic, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
        extensions: nil, formatDescriptionOut: &made)
      guard let described = made else { throw Fault.failed("sound format") }
      format = described
    }

    /// Whether there was anything to give, and room for it.
    func feed(_ input: AVAssetWriterInput, _ writer: AVAssetWriter) throws -> Bool {
      guard !finished, input.isReadyForMoreMediaData else { return false }
      let count = min(8192, data.count / frameSize - at)
      guard count > 0 else {
        input.markAsFinished()
        finished = true
        return true
      }
      let length = count * frameSize
      var made: CMBlockBuffer?
      CMBlockBufferCreateWithMemoryBlock(
        allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: nil, customBlockSource: nil,
        offsetToData: 0, dataLength: length, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &made)
      guard let block = made else { throw Fault.failed("sound block") }
      let start = data.startIndex + at * frameSize
      let piece = data.subdata(in: start..<(start + length))
      let copied = piece.withUnsafeBytes { raw in
        CMBlockBufferReplaceDataBytes(
          with: raw.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: length)
      }
      guard copied == kCMBlockBufferNoErr else { throw Fault.failed("sound copy \(copied)") }
      var sample: CMSampleBuffer?
      CMAudioSampleBufferCreateReadyWithPacketDescriptions(
        allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: count,
        presentationTimeStamp: CMTime(value: CMTimeValue(at), timescale: CMTimeScale(rate)),
        packetDescriptions: nil, sampleBufferOut: &sample)
      guard let ready = sample, input.append(ready) else { throw writer.error ?? Fault.failed("sound") }
      at += count
      return true
    }
  }

  /// Draws a frame: the picture, which seldom changes, is kept ready and only
  /// the bars are drawn anew.
  private final class Canvas {
    private let film: Film
    private let width: Int
    private let height: Int
    private let still: CGContext
    private let ink: CGColor
    private var shown: (verse: Int32, alpha: Int32) = (-1, -1)
    private var picture: (verse: Int32, image: CGImage)?

    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let layout =
      CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    init(_ film: Film, width: Int, height: Int) throws {
      self.film = film
      self.width = width
      self.height = height
      guard let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: Canvas.space, bitmapInfo: Canvas.layout) else { throw Fault.failed("canvas") }
      still = context
      let part = { (shift: Int) in CGFloat((film.ink >> shift) & 255) / 255 }
      ink = CGColor(colorSpace: Canvas.space, components: [part(16), part(8), part(0), 1])!
    }

    func draw(_ frame: Int, on buffer: CVPixelBuffer) throws {
      let verse = film.shows[frame * 3], alpha = film.shows[frame * 3 + 1]
      if verse != shown.verse || alpha != shown.alpha {
        guard film.pictures.indices.contains(Int(verse)) else { throw Fault.failed("verse") }
        if picture?.verse != verse {
          picture = (verse, try Film.picture(film.pictures[Int(verse)]))
        }
        let all = CGRect(x: 0, y: 0, width: width, height: height)
        still.setAlpha(1)
        still.draw(film.base, in: all)
        if alpha > 0, let image = picture?.image {
          still.setAlpha(CGFloat(alpha) / 255)
          still.draw(image, in: all)
        }
        shown = (verse, alpha)
      }
      CVPixelBufferLockBaseAddress(buffer, [])
      defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
      guard let to = CVPixelBufferGetBaseAddress(buffer), let from = still.data else {
        throw Fault.failed("memory")
      }
      let row = CVPixelBufferGetBytesPerRow(buffer)
      for line in 0..<height {
        memcpy(to + line * row, from + line * still.bytesPerRow, width * 4)
      }
      let presence = film.shows[frame * 3 + 2]
      guard presence > 0 else { return }
      guard let context = CGContext(
        data: to, width: width, height: height, bitsPerComponent: 8, bytesPerRow: row,
        space: Canvas.space, bitmapInfo: Canvas.layout) else { throw Fault.failed("canvas") }
      let unit = CGFloat(width)
      let left = film.bars[0] * unit, tall = film.bars[3] * unit, radius = film.bars[4] * unit
      let gap = film.bars[2] * unit / CGFloat(film.count)
      // Core Graphics counts from the bottom.
      let middle = CGFloat(height) - film.bars[1] * unit - tall / 2
      for i in 0..<film.count {
        let level = CGFloat(film.levels[frame * film.count + i]) / 255
        let half = max(radius, level * tall / 2)
        let x = left + (CGFloat(i) + 0.5) * gap
        context.addPath(CGPath(
          roundedRect: CGRect(x: x - radius, y: middle - half, width: radius * 2, height: half * 2),
          cornerWidth: radius, cornerHeight: radius, transform: nil))
      }
      context.setFillColor(ink)
      context.setAlpha(CGFloat(presence) / 255)
      context.fillPath()
    }
  }
}
