import Flutter
import UIKit
import UserNotifications
import WidgetKit
import CoreLocation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let pendingPrayerNotificationKey = "pending_prayer_notification_payload"
  private var prayerNotificationsChannel: FlutterMethodChannel?
  private var qiblaHeadingHandler: QiblaHeadingHandler?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Required by flutter_local_notifications on iOS so notification taps are
    // delivered to the app delegate (and can open the complete prayer audio).
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    let headingHandler = QiblaHeadingHandler()
    let headingChannel = FlutterEventChannel(name: "com.faresaltaifi.muath_alsuraihi/qibla_heading", binaryMessenger: messenger)
    headingChannel.setStreamHandler(headingHandler)
    qiblaHeadingHandler = headingHandler
    do {
      let widgetChannel = FlutterMethodChannel(
        name: "com.faresaltaifi.muath_alsuraihi/prayer_widget",
        binaryMessenger: messenger
      )
      widgetChannel.setMethodCallHandler { call, result in
        guard call.method == "savePrayerSnapshot", let snapshot = call.arguments,
              JSONSerialization.isValidJSONObject(snapshot),
              let defaults = UserDefaults(suiteName: "group.com.faresaltaifi.muathalsuraihi.widgets") else {
          result(FlutterError(code: "widget_snapshot_unavailable", message: nil, details: nil))
          return
        }
        do {
          let data = try JSONSerialization.data(withJSONObject: snapshot)
          defaults.set(data, forKey: "prayer_widget_snapshot")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerCountdownWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerProgressWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerTimesWidget")
          result(nil)
        } catch { result(FlutterError(code: "widget_snapshot_invalid", message: error.localizedDescription, details: nil)) }
      }
      let downloadsChannel = FlutterMethodChannel(
        name: "com.faresaltaifi.muath_alsuraihi/downloads",
        binaryMessenger: messenger
      )
      downloadsChannel.setMethodCallHandler { call, result in
        if call.method == "availableStorage" {
          do {
            let values = try URL(fileURLWithPath: NSHomeDirectory())
              .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            result(values.volumeAvailableCapacityForImportantUsage)
          } catch {
            result(FlutterError(
              code: "available_storage_failed",
              message: error.localizedDescription,
              details: nil
            ))
          }
          return
        }

        guard call.method == "excludeFromBackup",
              let arguments = call.arguments as? [String: Any],
              let path = arguments["path"] as? String else {
          result(FlutterMethodNotImplemented)
          return
        }

        do {
          var fileUrl = URL(fileURLWithPath: path)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try fileUrl.setResourceValues(values)
          result(nil)
        } catch {
          result(FlutterError(
            code: "backup_exclusion_failed",
            message: error.localizedDescription,
            details: nil
          ))
        }
      }

      let prayerNotificationsChannel = FlutterMethodChannel(
        name: "com.faresaltaifi.muath_alsuraihi/prayer_notifications",
        binaryMessenger: messenger
      )
      prayerNotificationsChannel.setMethodCallHandler { [weak self] call, result in
        guard call.method == "takePendingNotificationPayload" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let payload = UserDefaults.standard.string(forKey: self?.pendingPrayerNotificationKey ?? "")
        if let key = self?.pendingPrayerNotificationKey {
          UserDefaults.standard.removeObject(forKey: key)
        }
        result(payload)
      }
      self.prayerNotificationsChannel = prayerNotificationsChannel
    }

  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let payload = response.notification.request.content.userInfo["payload"] as? String
    if payload == "open_adhan" || payload == "open_iqama" || payload == "open_kahf" || payload?.hasPrefix("open_azkar_morning|") == true || payload?.hasPrefix("open_azkar_evening|") == true {
      UserDefaults.standard.set(payload, forKey: pendingPrayerNotificationKey)
      prayerNotificationsChannel?.invokeMethod("notificationTapped", arguments: payload)
    }
    super.userNotificationCenter(
      center,
      didReceive: response,
      withCompletionHandler: completionHandler
    )
  }
}

/// Supplies true north only when Core Location can calculate it reliably.
private final class QiblaHeadingHandler: NSObject, FlutterStreamHandler, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var sink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    guard CLLocationManager.headingAvailable() else {
      return FlutterError(code: "heading_unavailable", message: "البوصلة غير متوفرة على هذا الجهاز", details: nil)
    }
    sink = events
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    manager.delegate = self
    manager.headingFilter = 1
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    manager.startUpdatingLocation()
    manager.startUpdatingHeading()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    manager.stopUpdatingHeading()
    manager.stopUpdatingLocation()
    UIDevice.current.endGeneratingDeviceOrientationNotifications()
    sink = nil
    return nil
  }

  func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
    switch UIDevice.current.orientation {
    case .landscapeLeft: manager.headingOrientation = .landscapeLeft
    case .landscapeRight: manager.headingOrientation = .landscapeRight
    case .portraitUpsideDown: manager.headingOrientation = .portraitUpsideDown
    case .portrait: manager.headingOrientation = .portrait
    default: break
    }
    guard heading.trueHeading >= 0, heading.headingAccuracy >= 0 else {
      sink?(["ready": false, "accuracy": heading.headingAccuracy])
      return
    }
    sink?(["ready": true, "heading": heading.trueHeading, "accuracy": heading.headingAccuracy])
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    sink?(FlutterError(code: "location_failed", message: error.localizedDescription, details: nil))
  }

  func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}
