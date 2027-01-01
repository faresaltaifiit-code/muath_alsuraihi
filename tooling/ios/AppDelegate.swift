import AVFoundation
import Contacts
import ContactsUI
import Flutter
import UIKit
import UserNotifications
import WidgetKit
import CoreLocation
import CoreMotion

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let pendingPrayerNotificationKey = "pending_prayer_notification_payload"
  private var prayerNotificationsChannel: FlutterMethodChannel?
  private var carPlayChannel: FlutterMethodChannel?
  private var channelsConfigured = false
  private var bellPlayer: AVAudioPlayer?
  private var contactPicker: ContactPicker?
  private var clipMaker: ClipMaker?
  private(set) var sharedFlutterEngine: FlutterEngine?
  private var notificationSnapshot: [UNNotificationRequest]?
  private var notificationTransactionIDs = Set<String>()
  private var notificationSnapshotDates: [String: Date] = [:]

  private func nextNotificationDate(_ request: UNNotificationRequest) -> Date? {
    if let trigger = request.trigger as? UNCalendarNotificationTrigger { return trigger.nextTriggerDate() }
    if let trigger = request.trigger as? UNTimeIntervalNotificationTrigger { return trigger.nextTriggerDate() }
    return nil
  }

  private func sameNotification(_ expected: UNNotificationRequest, _ actual: UNNotificationRequest) -> Bool {
    let a = expected.content, b = actual.content
    guard expected.identifier == actual.identifier, a.title == b.title,
          a.subtitle == b.subtitle, a.body == b.body, a.categoryIdentifier == b.categoryIdentifier,
          a.threadIdentifier == b.threadIdentifier, a.badge == b.badge,
          NSDictionary(dictionary: a.userInfo).isEqual(to: b.userInfo),
          (a.sound == nil) == (b.sound == nil), expected.trigger?.repeats == actual.trigger?.repeats else { return false }
    if let left = expected.trigger as? UNCalendarNotificationTrigger,
       let right = actual.trigger as? UNCalendarNotificationTrigger {
      return left.dateComponents == right.dateComponents
    }
    if let left = expected.trigger as? UNTimeIntervalNotificationTrigger,
       let right = actual.trigger as? UNTimeIntervalNotificationTrigger {
      return left.timeInterval == right.timeInterval
    }
    return false
  }
  private var qiblaHeadingHandler: QiblaHeadingHandler?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Required by flutter_local_notifications on iOS so notification taps are
    // delivered to the app delegate (and can open the complete prayer audio).
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    // A single headless engine also serves the phone scene once it connects.
    let engine = FlutterEngine(name: "muath.shared", project: nil, allowHeadlessExecution: true)
    guard engine.run() else { return false }
    sharedFlutterEngine = engine
    GeneratedPluginRegistrant.register(with: engine)
    configureChannels(messenger: engine.binaryMessenger)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    // The launch engine already owns the registered plugins and channels.
    // Keep a fallback for environments that initialize a Flutter engine first.
    if !channelsConfigured {
      GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
      configureChannels(messenger: engineBridge.applicationRegistrar.messenger())
    }
  }

  /// Leaves the audio session as it is: the Tasmee microphone owns it.
  private func ringBell(_ asset: String) {
    if bellPlayer == nil,
       let path = Bundle.main.path(forResource: FlutterDartProject.lookupKey(forAsset: asset), ofType: nil) {
      bellPlayer = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
    }
    bellPlayer?.currentTime = 0
    bellPlayer?.play()
  }

  /// The phone's own list: only the contact that is touched is given to the app,
  /// so there is no permission to ask for.
  private func pickContact(_ result: @escaping FlutterResult) {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
    guard contactPicker == nil,
          var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController else {
      result(FlutterError(code: "no_contacts", message: nil, details: nil))
      return
    }
    while let shown = top.presentedViewController { top = shown }
    let picker = ContactPicker { [weak self] picked in
      self?.contactPicker = nil
      result(picked)
    }
    contactPicker = picker
    let list = CNContactPickerViewController()
    list.delegate = picker
    top.present(list, animated: true)
  }

  private func configureChannels(messenger: FlutterBinaryMessenger) {
    guard !channelsConfigured else { return }
    channelsConfigured = true
    clipMaker = ClipMaker(messenger: messenger)

    // A Tasmee session has no touches, so iOS would lock the phone and end it.
    let screenChannel = FlutterMethodChannel(
      name: "com.faresaltaifi.muath_alsuraihi/screen", binaryMessenger: messenger)
    screenChannel.setMethodCallHandler { [weak self] call, result in
      if call.method == "bell", let asset = call.arguments as? String {
        self?.ringBell(asset)
        result(nil)
        return
      }
      if call.method == "pickContact" {
        self?.pickContact(result)
        return
      }
      guard call.method == "keepAwake", let awake = call.arguments as? Bool else {
        result(FlutterMethodNotImplemented)
        return
      }
      UIApplication.shared.isIdleTimerDisabled = awake
      result(nil)
    }

    let carPlayChannel = FlutterMethodChannel(
      name: "com.faresaltaifi.muath_alsuraihi/carplay", binaryMessenger: messenger)
    self.carPlayChannel = carPlayChannel
    carPlayChannel.setMethodCallHandler { call, result in
      guard call.method == "publishSnapshot", let json = call.arguments,
            JSONSerialization.isValidJSONObject(json),
            let data = try? JSONSerialization.data(withJSONObject: json),
            let snapshot = try? JSONDecoder().decode(CarPlaySnapshot.self, from: data) else {
        result(FlutterError(code: "invalid_carplay_snapshot", message: nil, details: nil))
        return
      }
      result(CarPlayPlaybackBridge.shared.accept(snapshot))
    }
    CarPlayPlaybackBridge.shared.sender = { command, completion in
      guard let data = try? JSONEncoder().encode(command),
            let arguments = try? JSONSerialization.jsonObject(with: data) else {
        completion(false)
        return
      }
      carPlayChannel.invokeMethod("command", arguments: arguments) { response in
        completion(response as? Bool == true)
      }
    }
    CarPlayPlaybackBridge.shared.requestRefresh = {
      carPlayChannel.invokeMethod("refresh", arguments: nil)
    }
    CarPlayPlaybackBridge.shared.cancelPending = {
      carPlayChannel.invokeMethod("cancelPending", arguments: nil)
    }
    CarPlayPlaybackBridge.shared.requestRefresh?()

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
        let keys = ["savePrayerSnapshot": "prayer_widget_snapshot", "saveKhatmaSnapshot": "khatma_widget_snapshot"]
        guard let key = keys[call.method], let snapshot = call.arguments,
              JSONSerialization.isValidJSONObject(snapshot),
              let defaults = UserDefaults(suiteName: "group.com.faresaltaifi.muathalsuraihi.widgets") else {
          result(FlutterError(code: "widget_snapshot_unavailable", message: nil, details: nil))
          return
        }
        do {
          let data = try JSONSerialization.data(withJSONObject: snapshot)
          defaults.set(data, forKey: key)
          if key == "khatma_widget_snapshot" {
            WidgetCenter.shared.reloadTimelines(ofKind: "KhatmaStarWidget")
            result(nil)
            return
          }
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerStarWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerCountdownWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerProgressWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "PrayerTimesWidget")
          WidgetCenter.shared.reloadTimelines(ofKind: "HijriWidget")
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
        if call.method == "getPendingSchedule" {
          UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            let rows: [[String: Any]] = requests.map { request in
              let trigger = request.trigger
              let calendar = trigger as? UNCalendarNotificationTrigger
              let interval = trigger as? UNTimeIntervalNotificationTrigger
              let next = calendar?.nextTriggerDate() ?? interval?.nextTriggerDate()
              var row: [String: Any] = [
                "identifier": request.identifier,
                "title": request.content.title,
                "subtitle": request.content.subtitle,
                "body": request.content.body,
                "category": request.content.categoryIdentifier,
                "thread": request.content.threadIdentifier,
                "triggerType": calendar != nil ? "calendar" : interval != nil ? "interval" : "other",
                "repeats": trigger?.repeats ?? false
              ]
              if let next = next { row["nextMilliseconds"] = Int64(next.timeIntervalSince1970 * 1000) }
              if let payload = request.content.userInfo["payload"] as? String { row["payload"] = payload }
              if let badge = request.content.badge { row["badge"] = badge }
              if let interval = interval { row["intervalSeconds"] = interval.timeInterval }
              if let calendar = calendar {
                let components = calendar.dateComponents
                var values: [String: Int] = [:]
                if let v = components.year { values["year"] = v }
                if let v = components.month { values["month"] = v }
                if let v = components.day { values["day"] = v }
                if let v = components.weekday { values["weekday"] = v }
                if let v = components.hour { values["hour"] = v }
                if let v = components.minute { values["minute"] = v }
                if let v = components.second { values["second"] = v }
                row["components"] = values
                if let zone = components.timeZone { row["timeZone"] = zone.identifier }
              }
              return row
            }
            DispatchQueue.main.async { result(rows) }
          }
          return
        }
        if call.method == "beginNotificationTransaction" {
          guard let owner = self, owner.notificationSnapshot == nil,
                let identifiers = call.arguments as? [String] else {
            result(FlutterError(code: "invalid_transaction", message: nil, details: nil)); return
          }
          let touched = Set(identifiers)
          UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            DispatchQueue.main.async {
              let saved = requests.filter { touched.contains($0.identifier) }
              owner.notificationTransactionIDs = touched
              owner.notificationSnapshot = saved
              owner.notificationSnapshotDates = Dictionary(uniqueKeysWithValues: saved.compactMap { request in
                owner.nextNotificationDate(request).map { (request.identifier, $0) }
              })
              result(nil)
            }
          }
          return
        }
        if call.method == "commitNotificationTransaction" {
          self?.notificationSnapshot = nil
          self?.notificationTransactionIDs = []
          self?.notificationSnapshotDates = [:]
          result(nil)
          return
        }
        if call.method == "rollbackNotificationTransaction" {
          guard let owner = self, let snapshot = owner.notificationSnapshot else {
            result(FlutterError(code: "missing_snapshot", message: nil, details: nil)); return
          }
          let center = UNUserNotificationCenter.current()
          let touched = owner.notificationTransactionIDs
          let now = Date()
          let valid = snapshot.filter { request in
            if request.trigger?.repeats == true { return owner.nextNotificationDate(request) != nil }
            guard let next = owner.notificationSnapshotDates[request.identifier] else { return false }
            return next > now
          }
          let validIDs = Set(valid.map { $0.identifier })
          // Remove only newly introduced or expired touched requests. Re-add
          // the original objects at their existing IDs (no temporary bank).
          center.removePendingNotificationRequests(withIdentifiers: Array(touched.subtracting(validIDs)))
          let group = DispatchGroup()
          let lock = NSLock()
          var restoreFailed = false
          for request in valid {
            group.enter()
            center.add(request) { error in
              if error != nil { lock.lock(); restoreFailed = true; lock.unlock() }
              group.leave()
            }
          }
          group.notify(queue: .main) {
            center.getPendingNotificationRequests { restored in
              let byID = Dictionary(uniqueKeysWithValues: restored.map { ($0.identifier, $0) })
              let current = Date()
              let expected = valid.filter { request in
                request.trigger?.repeats == true || (owner.notificationSnapshotDates[request.identifier] ?? .distantPast) > current
              }
              let validRestore = !restoreFailed && expected.allSatisfy { request in
                guard let found = byID[request.identifier] else { return false }
                return owner.sameNotification(request, found)
              } && !restored.contains { touched.contains($0.identifier) && !validIDs.contains($0.identifier) }
              DispatchQueue.main.async {
                owner.notificationSnapshot = nil
                owner.notificationTransactionIDs = []
                owner.notificationSnapshotDates = [:]
                if validRestore { result(nil) }
                else { result(FlutterError(code: "restore_verification_failed", message: nil, details: nil)) }
              }
            }
          }
          return
        }
        if call.method == "legacyDailyNafila" {
          UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            let indices = requests.compactMap { request -> Int? in
              guard let id = Int(request.identifier), (id == 43000 || id == 43001),
                    let trigger = request.trigger as? UNCalendarNotificationTrigger,
                    trigger.repeats else { return nil }
              return id - 43000
            }
            DispatchQueue.main.async { result(indices) }
          }
          return
        }
        guard call.method == "takePendingNotificationPayload" else {
          result(FlutterMethodNotImplemented)
          return
        }
        // Discard pre-v255 persisted taps: they must not replay on next launch.
        guard let self = self else { result(nil); return }
        UserDefaults.standard.removeObject(forKey: self.pendingPrayerNotificationKey)
        self.nativePrayerDartReady = true
        let event = self.pendingNativePrayerEvent
        self.pendingNativePrayerEvent = nil
        result(event)
      }
      self.prayerNotificationsChannel = prayerNotificationsChannel
    }

  }

  private var nativePrayerDartReady = false
  private var pendingNativePrayerEvent: [String: Any]?

  /// Opens the page of a tapped notification or widget.
  func openPage(payload: String, eventId: String) {
    let event: [String: Any] = ["payload": payload, "eventId": eventId]
    // Store only in this process, never in UserDefaults. The startup pull
    // consumes the event once; subsequent taps use the live bridge.
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      if self.nativePrayerDartReady, let channel = self.prayerNotificationsChannel {
        channel.invokeMethod("notificationTapped", arguments: event)
      } else {
        self.pendingNativePrayerEvent = event
      }
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let payload = response.notification.request.content.userInfo["payload"] as? String
    if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
       let payload = payload,
       (payload == "open_kahf" || payload == "open_azkar_sleep" || payload == "open_reading" || payload == "open_calendar" || payload.hasPrefix("open_azkar_morning|") || payload.hasPrefix("open_azkar_evening|")) {
      let identifier = response.notification.request.identifier
      let delivered = response.notification.date.timeIntervalSince1970
      openPage(payload: payload, eventId: "\(identifier)|\(delivered)")
    }
    super.userNotificationCenter(
      center,
      didReceive: response,
      withCompletionHandler: completionHandler
    )
  }
}

/// Supplies true north, or magnetic north marked as such when iOS cannot
/// correct it. Dart then adds the known difference for the place.
private final class QiblaHeadingHandler: NSObject, FlutterStreamHandler, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private let motion = CMMotionManager()
  private var sink: FlutterEventSink?
  /// Carried at the speed of a car, where iOS may give the direction of the
  /// road instead of that of the phone.
  private var carried = false

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    guard CLLocationManager.headingAvailable() else {
      return FlutterError(code: "heading_unavailable", message: "البوصلة غير متوفرة على هذا الجهاز", details: nil)
    }
    sink = events
    // The dial is drawn for the screen, so north is measured from the top of the
    // screen, which stays upright however the phone is tilted.
    manager.headingOrientation = Self.screenOrientation
    manager.delegate = self
    // The page steadies the reading itself, so it gets every one of them.
    manager.headingFilter = kCLHeadingFilterNone
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    // The compass works without the location; Dart then corrects the north.
    manager.startUpdatingLocation()
    manager.startUpdatingHeading()
    carried = false
    if motion.isDeviceMotionAvailable {
      motion.deviceMotionUpdateInterval = 1.0 / 50.0
      motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] reading, _ in
        if let reading = reading { self?.feel(reading) }
      }
    }
    // The bare magnet sensor, from which the page takes away what the phone and
    // its case carry.
    if motion.isDeviceMotionAvailable, motion.isMagnetometerAvailable {
      motion.magnetometerUpdateInterval = 1.0 / 20.0
      motion.startMagnetometerUpdates(to: .main) { [weak self] reading, _ in
        guard let self = self, let reading = reading else { return }
        let field = reading.magneticField
        self.sink?([
          "field": self.onScreen(field.x, field.y, field.z),
          "time": reading.timestamp
        ] as [String: Any])
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    manager.stopUpdatingHeading()
    manager.stopUpdatingLocation()
    motion.stopDeviceMotionUpdates()
    motion.stopMagnetometerUpdates()
    sink = nil
    return nil
  }

  /// The phone feels its own turning. Metal bends the compass, but not this.
  private func feel(_ reading: CMDeviceMotion) {
    let rate = reading.rotationRate, down = reading.gravity
    sink?([
      "rate": onScreen(rate.x, rate.y, rate.z),
      "up": onScreen(-down.x, -down.y, -down.z),
      "time": reading.timestamp
    ] as [String: Any])
  }

  /// From the sides of the phone to those of the screen, which may be turned.
  private func onScreen(_ x: Double, _ y: Double, _ z: Double) -> [Double] {
    switch manager.headingOrientation {
    case .landscapeLeft: return [-y, x, z]
    case .landscapeRight: return [y, -x, z]
    case .portraitUpsideDown: return [-x, -y, z]
    default: return [x, y, z]
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    if let speed = locations.last?.speed { carried = speed > 3 }
  }

  /// The side of the phone that is the top of the screen. The names for left and
  /// right are swapped between a screen and the phone that shows it.
  private static var screenOrientation: CLDeviceOrientation {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.first
    switch scene?.interfaceOrientation {
    case .landscapeLeft: return .landscapeRight
    case .landscapeRight: return .landscapeLeft
    case .portraitUpsideDown: return .portraitUpsideDown
    default: return .portrait
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
    let screen = Self.screenOrientation
    if manager.headingOrientation != screen {
      // This reading was still measured from another side of the phone.
      manager.headingOrientation = screen
      return
    }
    guard heading.headingAccuracy >= 0 else {
      sink?(["ready": false, "accuracy": heading.headingAccuracy])
      return
    }
    let hasTrueNorth = heading.trueHeading >= 0
    sink?([
      "ready": true,
      "heading": hasTrueNorth ? heading.trueHeading : heading.magneticHeading,
      "magnetic": !hasTrueNorth,
      "accuracy": heading.headingAccuracy,
      "time": heading.timestamp.timeIntervalSince1970,
      // It is measured from the top of the phone, however upright that is.
      "top": true,
      "carried": carried
    ] as [String: Any])
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    // A missed fix or brief interference is temporary: the next reading follows.
    let code = (error as? CLError)?.code
    if code == .headingFailure { sink?(["ready": false, "accuracy": -1.0] as [String: Any]) }
  }

  func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}

/// Hands over the one contact that was touched, or nothing.
private final class ContactPicker: NSObject, CNContactPickerDelegate {
  private var done: (([String: String]?) -> Void)?

  init(_ done: @escaping ([String: String]?) -> Void) {
    self.done = done
  }

  private func finish(_ picked: [String: String]?) {
    done?(picked)
    done = nil
  }

  func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
    finish(nil)
  }

  func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
    var picked = ["name": CNContactFormatter.string(from: contact, style: .fullName) ?? ""]
    let mobile = contact.phoneNumbers.first {
      $0.label == CNLabelPhoneNumberMobile || $0.label == CNLabelPhoneNumberiPhone
    } ?? contact.phoneNumbers.first
    if let mobile { picked["phone"] = mobile.value.stringValue }
    finish(picked)
  }
}
