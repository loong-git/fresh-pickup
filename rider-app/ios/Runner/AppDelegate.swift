import Flutter
import UIKit
import UserNotifications
import CoreLocation

private final class RiderLocationPermissionDelegate: NSObject, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var completion: ((Bool) -> Void)?

  override init() {
    super.init()
    manager.delegate = self
  }

  func requestAlwaysAuthorization(completion: @escaping (Bool) -> Void) {
    self.completion = completion
    if manager.authorizationStatus == .authorizedAlways {
      finish(granted: true)
      return
    }
    manager.requestAlwaysAuthorization()
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
      guard let self else { return }
      self.finish(granted: self.manager.authorizationStatus == .authorizedAlways)
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    finish(granted: manager.authorizationStatus == .authorizedAlways)
  }

  private func finish(granted: Bool) {
    guard let completion else { return }
    self.completion = nil
    completion(granted)
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var permissionChannel: FlutterMethodChannel?
  private let locationPermissionDelegate = RiderLocationPermissionDelegate()
  private var orderNotificationChannel: FlutterEventChannel?
  private var orderNotificationSink: FlutterEventSink?
  private var pendingApnsPayload: [AnyHashable: Any]?
  static var cachedDeviceToken: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    UIApplication.shared.registerForRemoteNotifications()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // MARK: - APNs token delivery
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    let tokenString = deviceToken.map { String(format: "%02x", $0) }.joined()
    AppDelegate.cachedDeviceToken = tokenString
    permissionChannel?.invokeMethod("apnsDeviceToken", arguments: tokenString)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    permissionChannel?.invokeMethod("apnsDeviceTokenFailed", arguments: error.localizedDescription)
  }

  // MARK: - APNs background notification (tapped while app backgrounded/killed)
  override func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
    if let sink = orderNotificationSink {
      forwardApnsPayload(userInfo, to: sink)
    } else {
      pendingApnsPayload = userInfo
    }
    completionHandler(.newData)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "RiderLegalDocuments") else { return }

    orderNotificationChannel = FlutterEventChannel(
      name: "kuaintu_rider/apns_notification",
      binaryMessenger: registrar.messenger()
    )
    orderNotificationChannel?.setStreamHandler(self)

    permissionChannel = FlutterMethodChannel(
      name: "kuaintu_rider/permissions",
      binaryMessenger: registrar.messenger()
    )
    permissionChannel?.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(FlutterMethodNotImplemented); return }
      switch call.method {
      case "openLegalDocument":
        guard let arguments = call.arguments as? [String: Any],
              let value = arguments["url"] as? String,
              let url = URL(string: value),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.port == nil || components.port == 443 else {
          result(FlutterError(code: "invalid_document_url", message: "Only HTTPS legal documents are supported", details: nil))
          return
        }
        DispatchQueue.main.async { UIApplication.shared.open(url, options: [:]) { opened in result(opened) } }
      case "requestNotificationPermission":
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
          DispatchQueue.main.async {
            if let error = error {
              result(FlutterError(code: "notification_permission_error", message: error.localizedDescription, details: nil))
            } else { result(granted) }
          }
        }
      case "requestAlwaysLocationPermission":
        self.locationPermissionDelegate.requestAlwaysAuthorization { granted in
          DispatchQueue.main.async { result(granted) }
        }
      case "showLocalOrderNotification":
        let arguments = call.arguments as? [String: Any]
        let dispatchId = arguments?["dispatchId"] as? String ?? ""
        guard !dispatchId.isEmpty else {
          result(FlutterError(code: "invalid_dispatch_id", message: "dispatchId is required", details: nil))
          return
        }
        let content = UNMutableNotificationContent()
        content.title = "快兔配送 · 新配送订单"
        content.body = "收到新的配送邀请，请解锁后进入订单查看详情"
        content.sound = .default
        content.categoryIdentifier = "RIDER_NEW_ORDER"
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: "rider-order-\(dispatchId)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
          DispatchQueue.main.async {
            if let error = error {
              result(FlutterError(code: "notification_schedule_error", message: error.localizedDescription, details: nil))
            } else { result(true) }
          }
        }
      case "cancelLocalOrderNotification":
        let arguments = call.arguments as? [String: Any]
        let dispatchId = arguments?["dispatchId"] as? String ?? ""
        guard !dispatchId.isEmpty else { result(true); return }
        let identifier = "rider-order-\(dispatchId)"
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
        result(true)
      case "getDeviceToken":
        result(AppDelegate.cachedDeviceToken)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - UNUserNotificationCenterDelegate

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound, .badge])
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let userInfo = response.notification.request.content.userInfo
    if let sink = orderNotificationSink {
      forwardApnsPayload(userInfo, to: sink)
    } else {
      pendingApnsPayload = userInfo
    }
    completionHandler()
  }

  private func forwardApnsPayload(_ userInfo: [AnyHashable: Any], to sink: FlutterEventSink) {
    var dict: [String: Any] = [:]
    if let dispatchId = userInfo["dispatchId"] as? String { dict["dispatchId"] = dispatchId }
    if let orderId    = userInfo["orderId"]    as? String { dict["orderId"]    = orderId }
    if let address    = userInfo["deliveryAddress"] as? String { dict["deliveryAddress"] = address }
    if let storeName  = userInfo["storeName"]  as? String { dict["storeName"]  = storeName }
    if let n = userInfo["expiresAtMillis"] as? NSNumber { dict["expiresAtMillis"] = n.int64Value }
    dict["_source"] = "apns"
    sink(dict)
  }
}

extension AppDelegate: FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    orderNotificationSink = events
    if let pending = pendingApnsPayload {
      pendingApnsPayload = nil
      forwardApnsPayload(pending, to: events)
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    orderNotificationSink = nil
    return nil
  }
}
