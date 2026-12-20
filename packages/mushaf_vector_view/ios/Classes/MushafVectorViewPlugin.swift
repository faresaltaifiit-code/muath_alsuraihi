import Flutter
import UIKit
import CoreGraphics
import QuartzCore

public final class MushafVectorViewPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    registrar.register(VectorPageFactory(registrar: registrar), withId: "mushaf_vector_view/page")
    PagePictures.register(with: registrar)
    let storage = FlutterMethodChannel(name: "mushaf_vector_view/storage", binaryMessenger: registrar.messenger())
    storage.setMethodCallHandler { call, result in
      guard call.method == "excludeDownloadsFromBackup" else {
        result(FlutterMethodNotImplemented); return
      }
      do {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("mushaf-original-v1", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: nil)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        result(nil)
      } catch {
        result(FlutterError(code: "mushaf_storage", message: "Cannot prepare offline storage", details: nil))
      }
    }
  }
}

/// Draws whole pages to pixels, away from the main thread. Flutter shows them
/// as pictures, so turning a page does not move an iOS view. Same contract as
/// MushafVectorViewPlugin.kt.
private final class PagePictures {
  private static let maxPixels = 12_000_000
  private let registrar: FlutterPluginRegistrar
  private let queue = OperationQueue()
  private let lock = NSLock()
  /// The newest request of each page view. Older ones are skipped.
  private var latest: [Int: Int] = [:]

  private init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
    queue.name = "mushaf.pages"
    queue.maxConcurrentOperationCount = 1
    queue.qualityOfService = .userInitiated
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let pages = PagePictures(registrar: registrar)
    // A picture has millions of bytes. They never pass through the main thread.
    let name = "mushaf_vector_view/render"
    let messenger = registrar.messenger()
    let channel: FlutterMethodChannel
    if let background = messenger.makeBackgroundTaskQueue?() {
      channel = FlutterMethodChannel(
        name: name, binaryMessenger: messenger,
        codec: FlutterStandardMethodCodec.sharedInstance(), taskQueue: background)
    } else {
      channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    }
    channel.setMethodCallHandler { call, result in pages.handle(call, result: result) }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "release" {
      if let view = (call.arguments as? NSNumber)?.intValue {
        lock.lock()
        latest[view] = nil
        lock.unlock()
      }
      result(nil)
      return
    }
    guard call.method == "render" else { result(FlutterMethodNotImplemented); return }
    guard let values = call.arguments as? [String: Any],
          let view = (values["view"] as? NSNumber)?.intValue,
          let revision = (values["revision"] as? NSNumber)?.intValue
    else {
      result(FlutterError(code: "render_failed", message: "Invalid request", details: nil))
      return
    }
    lock.lock()
    latest[view] = revision
    lock.unlock()
    let work = BlockOperation { [self] in
      lock.lock()
      let wanted = latest[view] == revision
      lock.unlock()
      // A page that was turned away is not drawn at all.
      guard wanted else { result(nil); return }
      let reply: Any = autoreleasepool { self.draw(values) }
      result(reply)
    }
    // The page in view is drawn before the nearby ones.
    let visible = (values["visible"] as? NSNumber)?.boolValue ?? false
    work.queuePriority = visible ? .veryHigh : .normal
    queue.addOperation(work)
  }

  private func bundled(_ asset: String) -> URL? {
    return Bundle.main.url(forResource: registrar.lookupKey(forAsset: asset), withExtension: nil)
  }

  private func draw(_ values: [String: Any]) -> Any {
    let failed = FlutterError(code: "render_failed", message: "The page could not be drawn", details: nil)
    guard let asset = values["asset"] as? String,
          let width = (values["width"] as? NSNumber)?.intValue,
          let height = (values["height"] as? NSNumber)?.intValue,
          width > 0, height > 0, width * height <= PagePictures.maxPixels
    else { return failed }
    let page = URL(fileURLWithPath: asset).deletingPathExtension().lastPathComponent
    let strict = (values["strictRemoteFiles"] as? NSNumber)?.boolValue ?? false
    let requested = values["appearance"] as? String ?? "daytime"
    let localOriginal = (values["localOriginalPath"] as? String).map { URL(fileURLWithPath: $0) }
    let localAppearance = (values["localAppearancePath"] as? String).map { URL(fileURLWithPath: $0) }

    var document: CGPDFDocument?
    var shown = "daytime"
    if let original = localOriginal ?? (strict ? nil : bundled(asset)) {
      if requested != "daytime",
         let delta = strict ? localAppearance : bundled(asset.replacingOccurrences(of: ".aiz", with: ".\(requested).mud")) {
        document = MushafEmeraldDelta.document(originalURL: original, deltaURL: delta, page: page, appearance: requested)
        if document != nil { shown = requested }
      }
      if document == nil && (requested == "daytime" || !strict) {
        document = MushafEmeraldDelta.originalDocument(url: original, page: page)
      }
    }
    guard let opened = document else {
      return FlutterError(code: "page_unavailable", message: "The page did not pass verification", details: nil)
    }

    let bounds = readingRect(values["readingBounds"])
    let tajweed = (values["tajweed"] as? NSNumber)?.boolValue ?? false
    let source = PageSource(
      document: opened, appearance: shown, readingBounds: bounds, pageID: page,
      lineSpread: bounds == nil ? nil : MushafLineSpread(values["lineCuts"], frame: values["frameSides"]),
      tajweedURL: tajweed ? bundled(asset.replacingOccurrences(of: "mushaf-vector/", with: "mushaf-tajweed/")
        .replacingOccurrences(of: ".aiz", with: ".tjw")) : nil,
      pdfLock: NSLock())
    // One unit is one pixel here, so nothing is scaled afterwards.
    let area = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
    guard let made = source.picture(in: area, screenScale: 1, largest: CGFloat(PagePictures.maxPixels) * 1.01),
          let image = made.image.cgImage,
          let colours = CGColorSpace(name: CGColorSpace.sRGB)
    else { return failed }
    let frame = made.geometry.frame(in: area)
    var pixels = Data(count: width * height * 4)
    let drawn = pixels.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Bool in
      guard let context = CGContext(
        data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: colours,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
      else { return false }
      context.setFillColor(made.paper.cgColor)
      context.fill(area)
      context.interpolationQuality = .none
      // Core Graphics counts from the bottom of the picture.
      context.draw(image, in: CGRect(
        x: frame.minX.rounded(), y: CGFloat(height) - frame.minY.rounded() - CGFloat(image.height),
        width: CGFloat(image.width), height: CGFloat(image.height)))
      return true
    }
    guard drawn else { return failed }
    let reply: [String: Any] = [
      "pixels": FlutterStandardTypedData(bytes: pixels),
      "canvas": [Double(made.geometry.canvas.width), Double(made.geometry.canvas.height)],
    ]
    return reply
  }
}

private final class VectorPageFactory: NSObject, FlutterPlatformViewFactory {
  private let registrar: FlutterPluginRegistrar
  init(registrar: FlutterPluginRegistrar) { self.registrar = registrar }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    let asset = (args as? [String: Any])?["asset"] as? String ?? ""
    return VectorPage(
      frame: frame,
      assetKey: registrar.lookupKey(forAsset: asset),
      localOriginalPath: (args as? [String: Any])?["localOriginalPath"] as? String,
      localAppearancePath: (args as? [String: Any])?["localAppearancePath"] as? String,
      strictRemoteFiles: (args as? [String: Any])?["strictRemoteFiles"] as? Bool ?? false,
      deltaKeys: Dictionary(uniqueKeysWithValues: ["emerald", "black", "white", "ivory"].map { appearance in
        (appearance, registrar.lookupKey(forAsset: asset.replacingOccurrences(of: ".aiz", with: ".\(appearance).mud")))
      }),
      initialAppearance: (args as? [String: Any])?["appearance"] as? String ?? "daytime",
      initialBounds: readingRect((args as? [String: Any])?["readingBounds"]),
      lineSpread: MushafLineSpread((args as? [String: Any])?["lineCuts"],
                                   frame: (args as? [String: Any])?["frameSides"]),
      tajweedKey: registrar.lookupKey(forAsset: asset
        .replacingOccurrences(of: "mushaf-vector/", with: "mushaf-tajweed/")
        .replacingOccurrences(of: ".aiz", with: ".tjw")),
      tajweed: (args as? [String: Any])?["tajweed"] as? Bool ?? false,
      expectedSize: viewSize(from: (args as? [String: Any])?["viewSize"]),
      viewId: viewId,
      messenger: registrar.messenger()
    )
  }
}

/// The size the page will have. iOS gives a nearby page no size until it appears.
private func viewSize(from value: Any?) -> CGSize {
  guard let a = value as? [NSNumber], a.count == 2 else { return .zero }
  let width = a[0].doubleValue, height = a[1].doubleValue
  guard width.isFinite, height.isFinite, width > 1, height > 1 else { return .zero }
  return CGSize(width: width, height: height)
}

/// How far the reader had zoomed and moved the page, from its top left corner.
private func zoomTransform(_ value: Any?) -> CGAffineTransform {
  guard let a = value as? [NSNumber], a.count == 3 else { return .identity }
  let v = a.map { CGFloat($0.doubleValue) }
  guard v.allSatisfy({ $0.isFinite }), v[0] > 0 else { return .identity }
  return CGAffineTransform(a: v[0], b: 0, c: 0, d: v[0], tx: v[1], ty: v[2])
}

// Dart carries PDF-space coordinates (bottom-left origin), not UIKit coordinates.
private func readingRect(_ value: Any?) -> CGRect? {
  guard let a = value as? [NSNumber], a.count == 4 else { return nil }
  let v = a.map { $0.doubleValue }
  guard v.allSatisfy({ $0.isFinite }), v[2] > v[0], v[3] > v[1] else { return nil }
  return CGRect(x: v[0], y: v[1], width: v[2] - v[0], height: v[3] - v[1])
}

private final class VectorPage: NSObject, FlutterPlatformView {
  private let pageView: PDFDrawingView
  private let container: PageContainerView
  private let channel: FlutterMethodChannel
  init(frame: CGRect, assetKey: String, localOriginalPath: String?, localAppearancePath: String?, strictRemoteFiles: Bool, deltaKeys: [String: String], initialAppearance: String, initialBounds: CGRect?, lineSpread: MushafLineSpread?, tajweedKey: String, tajweed: Bool, expectedSize: CGSize, viewId: Int64, messenger: FlutterBinaryMessenger) {
    pageView = PDFDrawingView(frame: frame, assetKey: assetKey, localOriginalPath: localOriginalPath, localAppearancePath: localAppearancePath, strictRemoteFiles: strictRemoteFiles, deltaKeys: deltaKeys, initialAppearance: initialAppearance, initialBounds: initialBounds, lineSpread: lineSpread, tajweedKey: tajweedKey, tajweed: tajweed)
    container = PageContainerView(frame: frame, drawing: pageView, expectedSize: expectedSize)
    channel = FlutterMethodChannel(name: "mushaf_vector_view/page/\(viewId)", binaryMessenger: messenger)
    super.init()
    pageView.onFirstDraw = { [weak channel] in
      DispatchQueue.main.async { channel?.invokeMethod("firstDraw", arguments: nil) }
    }
    channel.setMethodCallHandler { [weak view = pageView, weak page = container] call, result in
      if call.method == "requestFirstDraw" {
        view?.requestFirstDraw()
        result(nil)
        return
      }
      if call.method == "prepareLook" {
        let values = call.arguments as? [String: Any]
        guard let page = page else { result(nil); return }
        page.prepareLook(
          bounds: readingRect(values?["readingBounds"]),
          size: viewSize(from: values?["viewSize"]),
          zoom: zoomTransform(values?["zoom"])
        ) { result(nil) }
        return
      }
      if call.method == "setReadingBounds" {
        view?.setReadingBounds(readingRect(call.arguments))
        result(nil)
        return
      }
      if call.method == "setTajweed" {
        view?.setTajweed(call.arguments as? Bool ?? false)
        result(nil)
        return
      }
      if call.method == "setAppearance" {
        guard let appearance = call.arguments as? String, ["daytime", "emerald", "black", "white", "ivory"].contains(appearance) else {
          result(FlutterError(code: "invalid_appearance", message: "Unknown appearance", details: nil))
          return
        }
        guard let view = view else { result(false); return }
        view.setAppearance(appearance) { success in result(success) }
        return
      }
      result(FlutterMethodNotImplemented)
    }
  }
  func view() -> UIView { container }
  deinit {
    pageView.cancelPendingLoad()
    channel.setMethodCallHandler(nil)
  }
}

/// Where the page sits inside the view. The same for the tiles and the picture.
private struct PageGeometry {
  /// The size that is fitted inside the view.
  let canvas: CGSize
  /// The printed part, centred in the canvas.
  let content: CGSize
  /// Height added between the lines, in PDF points, for one size of the view.
  var extra: CGFloat = 0
  /// The size of the view this was drawn for, when the panel fills all of it.
  var filled: CGSize?

  func scale(in bounds: CGRect) -> CGFloat {
    return min(bounds.width / canvas.width, bounds.height / canvas.height)
  }

  func frame(in bounds: CGRect) -> CGRect {
    let factor = scale(in: bounds)
    if let filled = filled {
      // Until another size is drawn, the page already sits where it will be.
      let zoom = factor / scale(in: CGRect(origin: .zero, size: filled))
      let size = CGSize(width: filled.width * zoom, height: filled.height * zoom)
      return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }
    let width = content.width * factor
    let height = (content.height + extra) * factor
    return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
  }
}

/// One finished picture of the printed page, without the space around it.
private final class PagePicture {
  let image: UIImage
  let geometry: PageGeometry
  let width: CGFloat
  let paper: UIColor
  init(image: UIImage, geometry: PageGeometry, width: CGFloat, paper: UIColor) {
    self.paper = paper
    self.image = image
    self.geometry = geometry
    self.width = width
  }
}

/// Everything needed to draw a page, taken at one moment.
private struct PageSource {
  let document: CGPDFDocument
  let appearance: String
  let readingBounds: CGRect?
  let pageID: String
  /// Null where the lines keep their printed places.
  let lineSpread: MushafLineSpread?
  /// The tajweed colours, when the reader wants them.
  let tajweedURL: URL?
  /// A PDF document must not be drawn by two threads at the same time.
  let pdfLock: NSLock

  /// Enough for every pixel of a phone in portrait, about 14 MB for one page.
  static let usualPixels: CGFloat = 3_500_000

  func picture(in bounds: CGRect, screenScale: CGFloat, largest: CGFloat = PageSource.usualPixels) -> PagePicture? {
    pdfLock.lock()
    defer { pdfLock.unlock() }
    guard let page = document.page(at: 1),
          let printed = PDFDrawingView.geometry(page: page, pageID: pageID, readingBounds: readingBounds)
    else { return nil }
    var geometry = printed
    geometry.extra = lineSpread?.extra(size: bounds.size, canvas: printed.canvas) ?? 0
    if PDFDrawingView.hasPanel(pageID: pageID, readingBounds: readingBounds) { geometry.filled = bounds.size }
    let frame = geometry.frame(in: bounds)
    guard frame.width > 1, frame.height > 1 else { return nil }
    let format = UIGraphicsImageRendererFormat()
    format.opaque = true
    // The page has ordinary colours. Wide colour would double its memory.
    format.preferredRange = .standard
    format.scale = min(screenScale, (largest / (frame.width * frame.height)).squareRoot())
    let renderer = UIGraphicsImageRenderer(size: frame.size, format: format)
    var image = renderer.image { output in
      output.cgContext.translateBy(x: -frame.minX, y: -frame.minY)
      PDFDrawingView.drawPrinted(page: page, geometry: printed, source: self, context: output.cgContext, bounds: bounds)
    }
    if geometry.extra > 0, let spread = lineSpread,
       let origin = PDFDrawingView.origin(page: page, geometry: printed, source: self, bounds: bounds) {
      // The page was drawn once. Its lines are now copied to their new places.
      let area = CGRect(origin: .zero, size: frame.size)
      let corner = CGPoint(x: origin.x - frame.minX, y: origin.y - frame.minY)
      let gaps = spread.gaps(origin: corner, scale: printed.scale(in: bounds), extra: geometry.extra,
                             bounds: area, pixels: format.scale)
      let bands = spread.bands(
        origin: corner,
        scale: printed.scale(in: bounds), extra: geometry.extra, bounds: area, pixels: format.scale)
      let whole = image
      image = renderer.image { output in
        let context = output.cgContext
        context.setFillColor(PDFDrawingView.paper(appearance).cgColor)
        context.fill(area)
        for band in bands {
          let areas = band.areas.map { $0.intersection(area) }.filter { !$0.isNull && !$0.isEmpty }
          if areas.isEmpty { continue }
          context.saveGState()
          context.translateBy(x: 0, y: band.shift)
          context.clip(to: areas)
          whole.draw(at: .zero)
          context.restoreGState()
        }
        context.interpolationQuality = .none
        for gap in gaps {
          let left = (gap.area.minX * format.scale).rounded()
          let right = (gap.area.maxX * format.scale).rounded()
          let row = CGRect(x: left, y: (gap.row * format.scale).rounded() - 1, width: right - left, height: 1)
          guard let strip = whole.cgImage?.cropping(to: row) else { continue }
          UIImage(cgImage: strip).draw(in: gap.area)
        }
      }
    }
    return PagePicture(image: image, geometry: geometry, width: frame.width, paper: PDFDrawingView.paper(appearance))
  }
}

/// Shows a page only as a whole. iOS clears all tiles when the view changes
/// size, and draws them again one by one. A finished picture lies under them,
/// and the tiles stay hidden until that picture shows the same look. Nearby
/// pages have their picture ready before they appear.
private final class PageContainerView: UIView {
  private static let pictures: NSCache<NSString, PagePicture> = {
    let cache = NSCache<NSString, PagePicture>()
    cache.totalCostLimit = 96 * 1024 * 1024
    return cache
  }()
  /// The page in view never waits for the nearby ones.
  private static let visibleQueue = DispatchQueue(label: "mushaf.picture.visible", qos: .userInteractive)
  private static let nearbyQueue = DispatchQueue(label: "mushaf.picture.nearby", qos: .userInitiated)
  private let drawing: PDFDrawingView
  private let backdrop = UIImageView()
  private var picture: PagePicture?
  private var shownKey: String?
  private var shownLook: String?
  private var pendingKey: String?
  private var pendingIsVisible = false
  /// A look without a picture falls back to the tiles alone.
  private var failedKey: String?
  private let expectedSize: CGSize
  /// The earlier look, fading out above the new one.
  private var leaving: UIView?
  private var leavingZoom = CGAffineTransform.identity

  init(frame: CGRect, drawing: PDFDrawingView, expectedSize: CGSize) {
    self.drawing = drawing
    self.expectedSize = expectedSize
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    isUserInteractionEnabled = false
    backdrop.contentMode = .scaleToFill
    addSubview(backdrop)
    addSubview(drawing)
    drawing.onContentChange = { [weak self] in self?.refresh() }
    refresh()
  }
  required init?(coder: NSCoder) { return nil }

  override func layoutSubviews() {
    super.layoutSubviews()
    if drawing.frame != bounds { drawing.frame = bounds }
    refresh()
  }

  private var hasSize: Bool { bounds.width > 1 && bounds.height > 1 }
  private var area: CGRect { hasSize ? bounds : CGRect(origin: .zero, size: expectedSize) }

  /// The look of the page and, where its lines move apart, how far they move.
  private func currentKey(in area: CGRect) -> String {
    return drawing.contentKey + drawing.spreadKey(size: area.size)
  }

  /// Tiles of a look that is not complete yet are never shown.
  private func updateTiles() {
    let key = currentKey(in: area)
    let hide = shownKey != key && failedKey != key && !drawing.hasFailed
    if drawing.isHidden != hide { drawing.isHidden = hide }
  }

  /// Draws another fit into the store, so it can replace this one at once.
  func prepareLook(bounds: CGRect?, size: CGSize, zoom: CGAffineTransform, done: @escaping () -> Void) {
    let look = drawing.contentKey(readingBounds: bounds)
    let key = look + drawing.spreadKey(readingBounds: bounds, size: size)
    // Only another look fades. The same look in another size changes at once.
    leavingZoom = look == shownLook ? .identity : zoom
    guard size.width > 1, size.height > 1,
          PageContainerView.pictures.object(forKey: key as NSString) == nil,
          let source = drawing.pageSource(readingBounds: bounds)
    else { done(); return }
    let screenScale = UIScreen.main.scale
    PageContainerView.visibleQueue.async {
      let made = source.picture(in: CGRect(origin: .zero, size: size), screenScale: screenScale)
      DispatchQueue.main.async {
        if let made = made { PageContainerView.store(made, key: key) }
        done()
      }
    }
  }

  private static func store(_ made: PagePicture, key: String) {
    let pixels = made.image.size.width * made.image.size.height * made.image.scale * made.image.scale
    pictures.setObject(made, forKey: key as NSString, cost: Int(pixels) * 4)
  }

  /// Keeps the earlier look exactly where it was, and lets it fade away.
  private func fadeOutCurrent() {
    leaving?.removeFromSuperview()
    leaving = nil
    defer { leavingZoom = .identity }
    guard hasSize, window != nil, let old = picture, backdrop.frame.width > 1 else { return }
    let cover = UIView(frame: bounds)
    cover.backgroundColor = old.paper
    cover.isUserInteractionEnabled = false
    cover.clipsToBounds = true
    let image = UIImageView(image: old.image)
    image.contentMode = .scaleToFill
    image.frame = backdrop.frame.applying(leavingZoom)
    cover.addSubview(image)
    addSubview(cover)
    leaving = cover
    UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut], animations: {
      cover.alpha = 0
    }, completion: { [weak self] _ in
      cover.removeFromSuperview()
      if self?.leaving === cover { self?.leaving = nil }
    })
  }

  private func show(_ next: PagePicture, key: String?) {
    let look = drawing.contentKey
    if key != nil, let shown = shownLook, shown != look { fadeOutCurrent() }
    if picture !== next {
      picture = next
      backdrop.image = next.image
    }
    if let key = key {
      shownKey = key
      shownLook = look
    }
    guard hasSize else { return }
    let target = next.geometry.frame(in: bounds)
    if backdrop.frame != target { backdrop.frame = target }
  }

  private func refresh() {
    defer { updateTiles() }
    let area = self.area
    guard area.width > 1, area.height > 1 else { return }
    let key = currentKey(in: area)
    if let ready = PageContainerView.pictures.object(forKey: key as NSString) {
      show(ready, key: key)
      // Good enough unless the page became clearly larger, as in landscape.
      if ready.geometry.frame(in: area).width <= ready.width * 1.25 { return }
    } else if let current = picture {
      // Keep the earlier look until the new one is ready.
      show(current, key: nil)
    }
    let isVisible = hasSize && window != nil
    // A nearby page that comes into view moves ahead of the others.
    guard pendingKey != key || (isVisible && !pendingIsVisible),
          let source = drawing.pageSource() else { return }
    pendingKey = key
    pendingIsVisible = isVisible
    let screenScale = UIScreen.main.scale
    let queue = isVisible ? PageContainerView.visibleQueue : PageContainerView.nearbyQueue
    queue.async { [weak self] in
      // A page that was turned away is not drawn at all.
      guard self != nil else { return }
      let made = source.picture(in: area, screenScale: screenScale)
      DispatchQueue.main.async {
        self?.finish(made, key: key)
      }
    }
  }

  private func finish(_ made: PagePicture?, key: String) {
    if pendingKey == key { pendingKey = nil }
    defer { updateTiles() }
    guard let made = made else {
      failedKey = key
      return
    }
    PageContainerView.store(made, key: key)
    if currentKey(in: area) == key { show(made, key: key) }
  }
}

private final class InstantMushafTiledLayer: CATiledLayer {
  override class func fadeDuration() -> CFTimeInterval { 0 }
}

private final class PDFDrawingView: UIView {
  override class var layerClass: AnyClass { InstantMushafTiledLayer.self }
  private let originalURL: URL?
  private let deltaURLs: [String: URL]
  private let strictRemoteFiles: Bool
  private let pageID: String
  private var document: CGPDFDocument?
  private var showingAppearance = "daytime"
  private let drawingLock = NSLock()
  /// Read on the main thread, before the first tile is drawn.
  private static let screenScale = UIScreen.main.scale
  private let pdfLock = NSLock()
  /// Called on the main thread when the page, colours or fit have changed.
  var onContentChange: (() -> Void)?
  private static let decodeQueue = DispatchQueue(label: "mushaf.decode", qos: .userInitiated)
  private let requestLock = NSLock()
  private var loadRevision = 0
  private var requestedAppearance: String?
  private var loading = true
  private var readingBounds: CGRect?
  private let lineSpread: MushafLineSpread?
  private let tajweedURL: URL?
  private var tajweed: Bool
  var onFirstDraw: (() -> Void)?
  private var firstDrawSent = false
  private var drawRevision = 0
  init(frame: CGRect, assetKey: String, localOriginalPath: String?, localAppearancePath: String?, strictRemoteFiles: Bool, deltaKeys: [String: String], initialAppearance: String, initialBounds: CGRect?, lineSpread: MushafLineSpread?, tajweedKey: String, tajweed: Bool) {
    readingBounds = initialBounds
    self.lineSpread = lineSpread
    self.tajweed = tajweed
    tajweedURL = Bundle.main.url(forResource: tajweedKey, withExtension: nil)
    self.strictRemoteFiles = strictRemoteFiles

    let localURL = localOriginalPath.map { URL(fileURLWithPath: $0) }
    originalURL = strictRemoteFiles
      ? localURL
      : (localURL ?? Bundle.main.url(forResource: assetKey, withExtension: nil))

    if strictRemoteFiles {
      if let path = localAppearancePath, initialAppearance != "daytime" {
        deltaURLs = [initialAppearance: URL(fileURLWithPath: path)]
      } else {
        deltaURLs = [:]
      }
    } else {
      deltaURLs = deltaKeys.compactMapValues {
        Bundle.main.url(forResource: $0, withExtension: nil)
      }
    }
    pageID = URL(fileURLWithPath: assetKey).deletingPathExtension().lastPathComponent
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    isUserInteractionEnabled = false
    contentMode = .redraw
    _ = PDFDrawingView.screenScale
    if let tiles = layer as? CATiledLayer {
      tiles.tileSize = CGSize(width: 512, height: 512)
      tiles.levelsOfDetail = 1
      tiles.levelsOfDetailBias = 3
    }
    let initial = ["daytime", "emerald", "black", "white", "ivory"].contains(initialAppearance) ? initialAppearance : "daytime"
    setAppearance(initial) { _ in }
  }
  required init?(coder: NSCoder) { return nil }
  func requestFirstDraw() {
    drawingLock.lock()
    firstDrawSent = false
    drawRevision += 1
    drawingLock.unlock()
    setNeedsDisplay()
  }
  func setReadingBounds(_ rect: CGRect?) {
    drawingLock.lock()
    let changed = readingBounds != rect
    readingBounds = rect
    if changed { firstDrawSent = false; drawRevision += 1 }
    drawingLock.unlock()
    if changed {
      setNeedsDisplay()
      onContentChange?()
    }
  }
  func setTajweed(_ value: Bool) {
    drawingLock.lock()
    let changed = tajweed != value
    tajweed = value
    if changed { firstDrawSent = false; drawRevision += 1 }
    drawingLock.unlock()
    if changed {
      setNeedsDisplay()
      onContentChange?()
    }
  }

  /// Names how far the lines move apart in a view of this size. Empty when
  /// they stay in their printed places, whatever the size is.
  func spreadKey(size: CGSize) -> String {
    drawingLock.lock()
    let rect = readingBounds
    drawingLock.unlock()
    return spreadKey(readingBounds: rect, size: size)
  }

  func spreadKey(readingBounds: CGRect?, size: CGSize) -> String {
    if PDFDrawingView.hasPanel(pageID: pageID, readingBounds: readingBounds) {
      return "|panel \(Int(size.width.rounded()))x\(Int(size.height.rounded()))"
    }
    guard let rect = readingBounds, let spread = lineSpread, size.width > 1, size.height > 1 else { return "" }
    let extra = spread.extra(size: size, canvas: rect.size)
    return extra > 0 ? "|\(Int((extra * 8).rounded())),\(Int(size.width.rounded()))" : ""
  }

  private func isCurrentLoad(_ revision: Int) -> Bool {
    requestLock.lock()
    defer { requestLock.unlock() }
    return loadRevision == revision
  }

  func cancelPendingLoad() {
    requestLock.lock()
    loadRevision += 1
    requestLock.unlock()
  }

  func setAppearance(_ appearance: String, completion: @escaping (Bool) -> Void) {
    // Flutter invokes this on the main thread. The decode queue does not touch UIKit.
    if requestedAppearance == appearance {
      drawingLock.lock()
      let alreadyLoaded = document != nil && showingAppearance == appearance
      drawingLock.unlock()
      if alreadyLoaded { completion(true); return }
    }
    requestedAppearance = appearance
    requestLock.lock()
    loadRevision += 1
    let revision = loadRevision
    requestLock.unlock()
    let source = originalURL
    let delta = deltaURLs[appearance]
    let strict = strictRemoteFiles
    let page = pageID
    drawingLock.lock()
    loading = true
    firstDrawSent = false
    drawRevision += 1
    drawingLock.unlock()
    Self.decodeQueue.async { [weak self] in
      guard self?.isCurrentLoad(revision) == true else {
        DispatchQueue.main.async { completion(false) }
        return
      }
      let transformed = source.flatMap { url -> CGPDFDocument? in
        guard appearance != "daytime", let delta = delta else { return nil }
        return MushafEmeraldDelta.document(originalURL: url, deltaURL: delta, page: page, appearance: appearance)
      }
      let result: CGPDFDocument?
      if strict && appearance != "daytime" {
        result = transformed
      } else {
        result = transformed ?? source.flatMap {
          MushafEmeraldDelta.originalDocument(url: $0, page: page)
        }
      }
      let actual = transformed == nil ? "daytime" : appearance
      DispatchQueue.main.async { [weak self] in
        guard let self = self, self.isCurrentLoad(revision) else { completion(false); return }
        self.drawingLock.lock()
        self.document = result
        self.showingAppearance = actual
        self.loading = false
        self.drawingLock.unlock()
        self.setNeedsDisplay()
        self.onContentChange?()
        completion(result != nil && actual == appearance)
      }
    }
  }
  /// Names the look of this page. Before it is decoded, the look asked for.
  var contentKey: String {
    drawingLock.lock()
    let rect = readingBounds
    drawingLock.unlock()
    return contentKey(readingBounds: rect)
  }

  func contentKey(readingBounds: CGRect?) -> String {
    drawingLock.lock()
    defer { drawingLock.unlock() }
    let appearance = document == nil ? (requestedAppearance ?? "daytime") : showingAppearance
    var fit = "full"
    if let rect = readingBounds { fit = "\(rect.minX),\(rect.minY),\(rect.width),\(rect.height)" }
    return "\(originalURL?.path ?? pageID)|\(appearance)|\(fit)\(tajweed ? "|tajweed" : "")"
  }

  /// The page could not be opened, so its message must be seen.
  var hasFailed: Bool {
    drawingLock.lock()
    defer { drawingLock.unlock() }
    return !loading && document == nil
  }

  func pageSource() -> PageSource? {
    drawingLock.lock()
    let rect = readingBounds
    drawingLock.unlock()
    return pageSource(readingBounds: rect)
  }

  func pageSource(readingBounds: CGRect?) -> PageSource? {
    drawingLock.lock()
    defer { drawingLock.unlock() }
    guard let opened = document else { return nil }
    return PageSource(document: opened, appearance: showingAppearance, readingBounds: readingBounds, pageID: pageID,
                      lineSpread: readingBounds == nil ? nil : lineSpread,
                      tajweedURL: tajweed ? tajweedURL : nil, pdfLock: pdfLock)
  }

  override func draw(_ rect: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    // Only copies are taken under this lock: the main thread also waits for it.
    let current = pageSource()
    drawingLock.lock()
    let isLoading = loading
    let shouldNotify = current != nil && !firstDrawSent
    let revision = drawRevision
    if shouldNotify { firstDrawSent = true }
    drawingLock.unlock()
    guard let source = current else {
      // While it opens, the paper or the earlier picture shows through.
      if !isLoading {
        let message = "تعذّر فتح صفحة المصحف" as NSString
        message.draw(in: bounds.insetBy(dx: 16, dy: 16), withAttributes: [.foregroundColor: UIColor.systemRed, .font: UIFont.systemFont(ofSize: 16)])
      }
      return
    }
    // This confirms one tile was drawn, not that the entire page is visible.
    defer {
      if shouldNotify {
        DispatchQueue.main.async { [weak self] in
          guard let self = self else { return }
          self.drawingLock.lock()
          let current = self.drawRevision == revision && self.document != nil && !self.loading
          self.drawingLock.unlock()
          if current { self.onFirstDraw?() }
        }
      }
    }
    pdfLock.lock()
    defer { pdfLock.unlock() }
    guard let page = source.document.page(at: 1) else { return }
    let geometry = PDFDrawingView.geometry(page: page, pageID: source.pageID, readingBounds: source.readingBounds)
    PDFDrawingView.draw(page: page, geometry: geometry, source: source, context: context, bounds: bounds)
  }

  /// The official per-page ArtBox encloses the printed page; MediaBox also
  /// includes large external print margins. Preserve a small safety margin.
  private static func sourceRect(page: CGPDFPage, readingBounds: CGRect?) -> CGRect? {
    let media = page.getBoxRect(.mediaBox)
    let full = page.getBoxRect(.artBox).insetBy(dx: -2, dy: -2).intersection(media)
    let candidate = readingBounds?.intersection(full) ?? full
    let source = candidate.isNull || candidate.width <= 0 || candidate.height <= 0 ? full : candidate
    guard !source.isNull, source.width > 0, source.height > 0 else { return nil }
    return source
  }

  static func geometry(page: CGPDFPage, pageID: String, readingBounds: CGRect?) -> PageGeometry? {
    guard let source = sourceRect(page: page, readingBounds: readingBounds) else { return nil }
    // Fit a common virtual canvas in full-page mode, but clip only to the
    // real original ArtBox. Text-fit geometry and composition are unchanged.
    var canvas = source.size
    if readingBounds == nil, let n = Int(pageID), n > 2 {
      canvas.width = max(canvas.width, 340.0)
      canvas.height = max(canvas.height, 493.0)
    }
    return PageGeometry(canvas: canvas, content: source.size)
  }

  /// The two opening pages are a title and a circle on a coloured panel, which
  /// goes on to the edges of the view.
  static func hasPanel(pageID: String, readingBounds: CGRect?) -> Bool {
    guard readingBounds != nil, let number = Int(pageID) else { return false }
    return number == 1 || number == 2
  }

  static func paper(_ appearance: String) -> UIColor {
    switch appearance {
    case "emerald": return UIColor(red: 13 / 255, green: 33 / 255, blue: 26 / 255, alpha: 1)
    case "black": return UIColor(white: 8 / 255, alpha: 1)
    case "white": return UIColor.white
    case "ivory": return UIColor(red: 229 / 255, green: 211 / 255, blue: 175 / 255, alpha: 1)
    default: return UIColor(red: 242 / 255, green: 237 / 255, blue: 225 / 255, alpha: 1)
    }
  }

  /// Where the top left corner of the PDF page lies inside `bounds`.
  static func origin(page: CGPDFPage, geometry: PageGeometry, source: PageSource, bounds: CGRect) -> CGPoint? {
    let top = page.getBoxRect(.mediaBox).maxY
    let scale = geometry.scale(in: bounds)
    guard let printed = sourceRect(page: page, readingBounds: source.readingBounds) else { return nil }
    return CGPoint(x: bounds.midX - printed.width * scale / 2 - printed.minX * scale,
                   y: bounds.midY - printed.height * scale / 2 - (top - printed.maxY) * scale)
  }

  /// Draws the page as the reader sees it: its lines fill the height.
  static func draw(page: CGPDFPage, geometry: PageGeometry?, source: PageSource, context: CGContext, bounds: CGRect) {
    guard let geometry = geometry, let spread = source.lineSpread,
          let corner = origin(page: page, geometry: geometry, source: source, bounds: bounds)
    else {
      drawPrinted(page: page, geometry: geometry, source: source, context: context, bounds: bounds)
      return
    }
    let extra = spread.extra(size: bounds.size, canvas: geometry.canvas)
    guard extra > 0 else {
      drawPrinted(page: page, geometry: geometry, source: source, context: context, bounds: bounds)
      return
    }
    let tile = context.boundingBoxOfClipPath
    context.setFillColor(paper(source.appearance).cgColor)
    context.fill(tile)
    // Same whole pixels as the picture that lies under the tiles.
    let bands = spread.bands(origin: corner, scale: geometry.scale(in: bounds), extra: extra,
                             bounds: bounds, pixels: screenScale)
    for band in bands {
      let areas = band.areas.map { $0.offsetBy(dx: 0, dy: band.shift).intersection(tile) }
        .filter { !$0.isNull && !$0.isEmpty }
      if areas.isEmpty { continue }
      context.saveGState()
      context.clip(to: areas)
      context.translateBy(x: 0, y: band.shift)
      drawPrinted(page: page, geometry: geometry, source: source, context: context, bounds: bounds)
      context.restoreGState()
    }
    for gap in spread.gaps(origin: corner, scale: geometry.scale(in: bounds), extra: extra,
                           bounds: bounds, pixels: screenScale) where gap.area.intersects(tile) {
      let thin: CGFloat = 0.2
      context.saveGState()
      context.clip(to: gap.area)
      context.translateBy(x: 0, y: gap.area.minY)
      context.scaleBy(x: 1, y: gap.area.height / thin)
      context.translateBy(x: 0, y: thin - gap.row)
      drawPrinted(page: page, geometry: geometry, source: source, context: context, bounds: bounds)
      context.restoreGState()
    }
  }

  /// Draws the page with its lines where they were printed.
  /// The caller holds the PDF lock.
  static func drawPrinted(page: CGPDFPage, geometry: PageGeometry?, source: PageSource, context: CGContext, bounds: CGRect) {
    context.saveGState()
    defer { context.restoreGState() }
    // The source PDF has transparent areas. Fill the page itself according
    // to the document actually opened, including when reconstruction failed.
    context.setFillColor(paper(source.appearance).cgColor)
    context.fill(bounds)
    context.translateBy(x: 0, y: bounds.height)
    context.scaleBy(x: 1, y: -1)
    guard let geometry = geometry,
          let printed = sourceRect(page: page, readingBounds: source.readingBounds)
    else { return }
    let scale = geometry.scale(in: bounds)
    let panel = hasPanel(pageID: source.pageID, readingBounds: source.readingBounds)
    if panel {
      // A plain corner of the panel, enlarged over the whole view: the same
      // colour as the page itself, whatever the appearance.
      let art = page.getBoxRect(.artBox)
      context.saveGState()
      context.clip(to: CGRect(origin: .zero, size: bounds.size))
      context.scaleBy(x: bounds.width / 8, y: bounds.height / 8)
      context.translateBy(x: -(art.minX + 10), y: -(art.minY + 10))
      context.drawPDFPage(page)
      context.restoreGState()
    }
    let x = (bounds.width - printed.width * scale) / 2
    let y = (bounds.height - printed.height * scale) / 2
    context.translateBy(x: x, y: y)
    context.scaleBy(x: scale, y: scale)
    context.translateBy(x: -printed.minX, y: -printed.minY)
    context.clip(to: printed)
    // The title and the circle are openings in the panel.
    if panel { context.fill(printed.insetBy(dx: 2, dy: 2)) }
    context.drawPDFPage(page)
    drawTajweed(page: page, source: source, context: context)
  }

  private static func drawTajweed(page: CGPDFPage, source: PageSource, context: CGContext) {
    guard let url = source.tajweedURL, let colours = MushafTajweed.load(url) else { return }
    colours.draw(in: context, top: page.getBoxRect(.mediaBox).maxY,
                 dark: source.appearance == "emerald" || source.appearance == "black")
  }
}
