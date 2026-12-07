import Flutter
import UIKit
import CoreGraphics
import QuartzCore

public final class MushafVectorViewPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    registrar.register(VectorPageFactory(registrar: registrar), withId: "mushaf_vector_view/page")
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
      deltaKeys: Dictionary(uniqueKeysWithValues: ["emerald", "black", "gray", "brown"].map { appearance in
        (appearance, registrar.lookupKey(forAsset: asset.replacingOccurrences(of: ".ai", with: ".\(appearance).mud")))
      }),
      viewId: viewId,
      messenger: registrar.messenger()
    )
  }
}

private final class VectorPage: NSObject, FlutterPlatformView {
  private let pageView: PDFDrawingView
  private let channel: FlutterMethodChannel
  init(frame: CGRect, assetKey: String, deltaKeys: [String: String], viewId: Int64, messenger: FlutterBinaryMessenger) {
    pageView = PDFDrawingView(frame: frame, assetKey: assetKey, deltaKeys: deltaKeys)
    channel = FlutterMethodChannel(name: "mushaf_vector_view/page/\(viewId)", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak view = pageView] call, result in
      if call.method == "setAppearance" {
        guard let appearance = call.arguments as? String, ["daytime", "emerald", "black", "gray", "brown"].contains(appearance) else {
          result(FlutterError(code: "invalid_appearance", message: "Unknown appearance", details: nil))
          return
        }
        result(view?.setAppearance(appearance) ?? false)
        return
      }
      result(FlutterMethodNotImplemented)
    }
  }
  func view() -> UIView { pageView }
  deinit { channel.setMethodCallHandler(nil) }
}

private final class InstantMushafTiledLayer: CATiledLayer {
  override class func fadeDuration() -> CFTimeInterval { 0 }
}

private final class PDFDrawingView: UIView {
  override class var layerClass: AnyClass { InstantMushafTiledLayer.self }
  private let originalURL: URL?
  private let deltaURLs: [String: URL]
  private let pageID: String
  private var document: CGPDFDocument?
  private var showingAppearance = "daytime"
  private let drawingLock = NSLock()
  init(frame: CGRect, assetKey: String, deltaKeys: [String: String]) {
    let sourceURL = Bundle.main.url(forResource: assetKey, withExtension: nil)
    originalURL = sourceURL
    deltaURLs = deltaKeys.compactMapValues { Bundle.main.url(forResource: $0, withExtension: nil) }
    pageID = URL(fileURLWithPath: assetKey).deletingPathExtension().lastPathComponent
    if let url = sourceURL {
      document = CGPDFDocument(url as CFURL)
    } else {
      document = nil
    }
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
  }
  required init?(coder: NSCoder) { return nil }
  func setAppearance(_ appearance: String) -> Bool {
    let original = originalURL.flatMap { CGPDFDocument($0 as CFURL) }
    let transformed: CGPDFDocument?
    if appearance != "daytime", let originalURL = originalURL, let deltaURL = deltaURLs[appearance] {
      transformed = MushafEmeraldDelta.document(originalURL: originalURL, deltaURL: deltaURL, page: pageID, appearance: appearance)
    } else {
      transformed = nil
    }
    drawingLock.lock()
    document = transformed ?? original
    showingAppearance = transformed == nil ? "daytime" : appearance
    drawingLock.unlock()
    setNeedsDisplay()
    return appearance == "daytime" || transformed != nil
  }
  override func draw(_ rect: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    drawingLock.lock()
    defer { drawingLock.unlock() }
    guard let page = document?.page(at: 1) else {
      let message = "تعذّر فتح صفحة المصحف" as NSString
      message.draw(in: bounds.insetBy(dx: 16, dy: 16), withAttributes: [.foregroundColor: UIColor.systemRed, .font: UIFont.systemFont(ofSize: 16)])
      return
    }
    context.saveGState()
    // The source PDF has transparent areas. Fill the page itself according
    // to the document actually opened, including when reconstruction failed.
    let background: UIColor
    switch showingAppearance {
    case "emerald": background = UIColor(red: 13 / 255, green: 33 / 255, blue: 26 / 255, alpha: 1)
    case "black": background = UIColor(white: 8 / 255, alpha: 1)
    case "gray": background = UIColor(red: 34 / 255, green: 38 / 255, blue: 36 / 255, alpha: 1)
    case "brown": background = UIColor(red: 41 / 255, green: 34 / 255, blue: 25 / 255, alpha: 1)
    default: background = UIColor(red: 242 / 255, green: 237 / 255, blue: 225 / 255, alpha: 1)
    }
    context.setFillColor(background.cgColor)
    context.fill(bounds)
    context.translateBy(x: 0, y: bounds.height)
    context.scaleBy(x: 1, y: -1)
    // The official per-page ArtBox encloses the printed page; MediaBox also
    // includes large external print margins. Preserve a small safety margin.
    let media = page.getBoxRect(.mediaBox)
    let source = page.getBoxRect(.artBox).insetBy(dx: -2, dy: -2).intersection(media)
    guard !source.isNull, source.width > 0, source.height > 0 else {
      context.restoreGState()
      return
    }
    let scale = min(bounds.width / source.width, bounds.height / source.height)
    let x = (bounds.width - source.width * scale) / 2
    let y = (bounds.height - source.height * scale) / 2
    context.translateBy(x: x, y: y)
    context.scaleBy(x: scale, y: scale)
    context.translateBy(x: -source.minX, y: -source.minY)
    context.drawPDFPage(page)
    context.restoreGState()
  }
}
