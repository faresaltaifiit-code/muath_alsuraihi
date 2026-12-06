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
      viewId: viewId,
      messenger: registrar.messenger()
    )
  }
}

private final class VectorPage: NSObject, FlutterPlatformView {
  private let pageView: PDFDrawingView
  private let channel: FlutterMethodChannel
  init(frame: CGRect, assetKey: String, viewId: Int64, messenger: FlutterBinaryMessenger) {
    pageView = PDFDrawingView(frame: frame, assetKey: assetKey)
    channel = FlutterMethodChannel(name: "mushaf_vector_view/page/\(viewId)", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak view = pageView] call, result in
      guard call.method == "setScale" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let scale = call.arguments as? NSNumber, scale.doubleValue.isFinite else {
        result(FlutterError(code: "invalid_scale", message: "Scale must be a finite number", details: nil))
        return
      }
      view?.scheduleScale(CGFloat(scale.doubleValue))
      result(nil)
    }
  }
  func view() -> UIView { pageView }
  deinit { channel.setMethodCallHandler(nil) }
}

private final class PDFDrawingView: UIView {
  override class var layerClass: AnyClass { CATiledLayer.self }
  private let document: CGPDFDocument?
  private let drawingLock = NSLock()
  private var pendingScale: DispatchWorkItem?
  init(frame: CGRect, assetKey: String) {
    if let url = Bundle.main.url(forResource: assetKey, withExtension: nil) {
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
  func scheduleScale(_ scale: CGFloat) {
    pendingScale?.cancel()
    let bounded = min(max(scale, 1), 3)
    let work = DispatchWorkItem { [weak self] in
      guard let self = self else { return }
      let target = (self.window?.screen.scale ?? UIScreen.main.scale) * bounded
      guard abs(self.contentScaleFactor - target) > 0.01 else { return }
      self.contentScaleFactor = target
      self.setNeedsDisplay()
    }
    pendingScale = work
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(180), execute: work)
  }
  deinit { pendingScale?.cancel() }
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
