import Flutter
import UIKit
import CoreGraphics
import QuartzCore

public final class MushafVectorViewPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    registrar.register(VectorPageFactory(registrar: registrar), withId: "mushaf_vector_view/page")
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
      viewId: viewId,
      messenger: registrar.messenger()
    )
  }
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
  private let channel: FlutterMethodChannel
  init(frame: CGRect, assetKey: String, localOriginalPath: String?, localAppearancePath: String?, strictRemoteFiles: Bool, deltaKeys: [String: String], initialAppearance: String, initialBounds: CGRect?, viewId: Int64, messenger: FlutterBinaryMessenger) {
    pageView = PDFDrawingView(frame: frame, assetKey: assetKey, localOriginalPath: localOriginalPath, localAppearancePath: localAppearancePath, strictRemoteFiles: strictRemoteFiles, deltaKeys: deltaKeys, initialAppearance: initialAppearance, initialBounds: initialBounds)
    channel = FlutterMethodChannel(name: "mushaf_vector_view/page/\(viewId)", binaryMessenger: messenger)
    super.init()
    pageView.onFirstDraw = { [weak channel] in
      DispatchQueue.main.async { channel?.invokeMethod("firstDraw", arguments: nil) }
    }
    channel.setMethodCallHandler { [weak view = pageView] call, result in
      if call.method == "requestFirstDraw" {
        view?.requestFirstDraw()
        result(nil)
        return
      }
      if call.method == "setReadingBounds" {
        view?.setReadingBounds(readingRect(call.arguments))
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
  func view() -> UIView { pageView }
  deinit {
    pageView.cancelPendingLoad()
    channel.setMethodCallHandler(nil)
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
  private static let decodeQueue = DispatchQueue(label: "mushaf.decode", qos: .userInitiated)
  private let requestLock = NSLock()
  private var loadRevision = 0
  private var requestedAppearance: String?
  private var loading = true
  private var readingBounds: CGRect?
  var onFirstDraw: (() -> Void)?
  private var firstDrawSent = false
  private var drawRevision = 0
  init(frame: CGRect, assetKey: String, localOriginalPath: String?, localAppearancePath: String?, strictRemoteFiles: Bool, deltaKeys: [String: String], initialAppearance: String, initialBounds: CGRect?) {
    readingBounds = initialBounds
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
    if changed { setNeedsDisplay() }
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
        completion(result != nil && actual == appearance)
      }
    }
  }
  override func draw(_ rect: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    drawingLock.lock()
    defer { drawingLock.unlock() }
    guard let page = document?.page(at: 1) else {
      let message = (loading ? "جارٍ تحميل الصفحة" : "تعذّر فتح صفحة المصحف") as NSString
      message.draw(in: bounds.insetBy(dx: 16, dy: 16), withAttributes: [.foregroundColor: UIColor.systemRed, .font: UIFont.systemFont(ofSize: 16)])
      return
    }
    // This confirms one tile was drawn, not that the entire page is visible.
    let shouldNotify = !firstDrawSent
    let revision = drawRevision
    if shouldNotify { firstDrawSent = true }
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
    context.saveGState()
    // The source PDF has transparent areas. Fill the page itself according
    // to the document actually opened, including when reconstruction failed.
    let background: UIColor
    switch showingAppearance {
    case "emerald": background = UIColor(red: 13 / 255, green: 33 / 255, blue: 26 / 255, alpha: 1)
    case "black": background = UIColor(white: 8 / 255, alpha: 1)
    case "white": background = UIColor.white
    case "ivory": background = UIColor(red: 229 / 255, green: 211 / 255, blue: 175 / 255, alpha: 1)
    default: background = UIColor(red: 242 / 255, green: 237 / 255, blue: 225 / 255, alpha: 1)
    }
    context.setFillColor(background.cgColor)
    context.fill(bounds)
    context.translateBy(x: 0, y: bounds.height)
    context.scaleBy(x: 1, y: -1)
    // Compose only verified marked pages in text-fit mode. Full mode unchanged.
    if readingBounds != nil, let n = Int(pageID), let layout = Mushaf225Layout.pages[n] {
      drawMushaf225(layout, page: page, context: context, bounds: bounds)
      context.restoreGState()
      return
    }
    // The official per-page ArtBox encloses the printed page; MediaBox also
    // includes large external print margins. Preserve a small safety margin.
    let media = page.getBoxRect(.mediaBox)
    let full = page.getBoxRect(.artBox).insetBy(dx: -2, dy: -2).intersection(media)
    let candidate = readingBounds?.intersection(full) ?? full
    let source = candidate.isNull || candidate.width <= 0 || candidate.height <= 0 ? full : candidate
    guard !source.isNull, source.width > 0, source.height > 0 else {
      context.restoreGState()
      return
    }
    // Fit a common virtual canvas in full-page mode, but clip only to the
    // real original ArtBox. Text-fit geometry and composition are unchanged.
    var canvas = source.size
    if readingBounds == nil, let n = Int(pageID), n > 2 {
      canvas.width = max(canvas.width, 340.0)
      canvas.height = max(canvas.height, 493.0)
    }
    let scale = min(bounds.width / canvas.width, bounds.height / canvas.height)
    let x = (bounds.width - source.width * scale) / 2
    let y = (bounds.height - source.height * scale) / 2
    context.translateBy(x: x, y: y)
    context.scaleBy(x: scale, y: scale)
    context.translateBy(x: -source.minX, y: -source.minY)
    context.clip(to: source)
    context.drawPDFPage(page)
    context.restoreGState()
  }
}
