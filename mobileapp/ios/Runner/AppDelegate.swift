import Flutter
import UIKit
import FirebaseAuth
import FirebaseCore
import FirebaseMessaging
import PushKit
import flutter_callkit_incoming

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PKPushRegistryDelegate {
  private var callKitEngine: FlutterEngine?
  private var voipRegistry: PKPushRegistry?
  private var voipToken: String?

  // A VoIP push can launch the app in the background with no screen, so no Flutter engine yet.
  // Only then start a tiny engine (Dart `callKitHeadless`, does nothing) so the CallKit plugin exists.
  // A plugin can't attach to an engine that isn't running (that crashed on launch). The real
  // engine later re-attaches to the same shared plugin and sees accepted calls via activeCalls().
  private func callKitPlugin() -> SwiftFlutterCallkitIncomingPlugin? {
    if let plugin = SwiftFlutterCallkitIncomingPlugin.sharedInstance { return plugin }
    let engine = FlutterEngine(name: "callkit")
    engine.run(withEntrypoint: "callKitHeadless")
    if let registrar = engine.registrar(forPlugin: "FlutterCallkitIncomingPlugin") {
      SwiftFlutterCallkitIncomingPlugin.register(with: registrar)
    }
    callKitEngine = engine
    return SwiftFlutterCallkitIncomingPlugin.sharedInstance
  }
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Configure Firebase
    FirebaseApp.configure()

    // Register for remote notifications
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
      let authOptions: UNAuthorizationOptions = [.alert, .badge, .sound]
      UNUserNotificationCenter.current().requestAuthorization(
        options: authOptions,
        completionHandler: { _, _ in }
      )
    } else {
      let settings: UIUserNotificationSettings =
        UIUserNotificationSettings(types: [.alert, .badge, .sound], categories: nil)
      application.registerUserNotificationSettings(settings)
    }
    application.registerForRemoteNotifications()

    // Set Firebase Messaging delegate
    Messaging.messaging().delegate = self

    let registry = PKPushRegistry(queue: .main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    voipRegistry = registry

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // UIScene lifecycle (required on iOS 27+): the engine is created by the scene, so plugins register here
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The VoIP token may have arrived before the plugin existed
    if let token = voipToken { SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP(token) }

    // Call/chat screens: keep the screen on; on voice calls the ear turns the screen off.
    // Called from Dart via CallService.setScreenMode.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AstromateCallScreen") {
      FlutterMethodChannel(name: "astromate/call_screen", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          let args = call.arguments as? [String: Any]
          UIApplication.shared.isIdleTimerDisabled = args?["awake"] as? Bool ?? false
          UIDevice.current.isProximityMonitoringEnabled = args?["proximity"] as? Bool ?? false
          result(nil)
        }
    }
  }

  // Handle APNS token registration
  override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Foundation.Data) {
    Messaging.messaging().apnsToken = deviceToken
    Auth.auth().setAPNSToken(deviceToken, type: .unknown) // lets phone login verify silently instead of opening a web page
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  // Firebase phone login sends a silent push to check the app (FirebaseAppDelegateProxyEnabled is off, so pass it on)
  override func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                            fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
    if Auth.auth().canHandleNotification(userInfo) {
      completionHandler(.noData)
      return
    }
    super.application(application, didReceiveRemoteNotification: userInfo, fetchCompletionHandler: completionHandler)
  }
}

// MARK: - MessagingDelegate
extension AppDelegate: MessagingDelegate {
  func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
    print("FCM Token: \(fcmToken ?? "nil")")
    let dataDict: [String: String] = ["token": fcmToken ?? ""]
    NotificationCenter.default.post(
      name: Notification.Name("FCMToken"),
      object: nil,
      userInfo: dataDict
    )
  }
}

// MARK: - PushKit (VoIP): ring with the native call screen even when the app is closed
extension AppDelegate {
  func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
    let token = credentials.token.map { String(format: "%02x", $0) }.joined()
    voipToken = token
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP(token)
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    voipToken = ""
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP("")
  }

  // Apple rule: every VoIP push must report a call to CallKit, or iOS kills the app and stops
  // delivering VoIP pushes. So even "call_missed" reports the call, then ends it at once.
  func pushRegistry(_ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload,
                    for type: PKPushType, completion: @escaping () -> Void) {
    guard type == .voIP, let plugin = callKitPlugin() else { return completion() }
    let p = payload.dictionaryPayload
    let str = { (k: String) in p[k] as? String ?? "" }
    let isVideo = str("call_type") == "video"
    let data = flutter_callkit_incoming.Data(id: str("uuid").isEmpty ? UUID().uuidString : str("uuid"),
                                            nameCaller: str("caller_name").isEmpty ? "Astromate" : str("caller_name"),
                                            handle: str("caller_id"), type: isVideo ? 1 : 0)
    data.appName = "Astromate"
    data.duration = 45000
    data.supportsVideo = true
    data.iconName = "CallKitLogo"
    data.maximumCallGroups = 1
    data.maximumCallsPerCallGroup = 1
    data.missedNotificationSubtitle = "Missed call"
    data.isShowCallback = false
    // Same keys the Dart side reads from a CallKit accept (see NotificationService._handleCallKitAccept)
    var extra: [String: Any] = ["type": "incoming_call"]
    for k in ["session_id", "caller_id", "caller_name", "caller_type", "call_type", "rate_per_minute", "booking_id", "booking_service"] { extra[k] = str(k) }
    if let json = str("astrologer").data(using: .utf8),
       let astro = try? JSONSerialization.jsonObject(with: json) { extra["astrologer"] = astro }
    data.extra = extra as NSDictionary

    if str("type") == "call_missed" {
      data.isShowMissedCallNotification = false // the regular push already says "Missed call"
      plugin.showCallkitIncoming(data, fromPushKit: true) {
        plugin.endCall(data)
        completion()
      }
    } else {
      plugin.showCallkitIncoming(data, fromPushKit: true) { completion() }
    }
  }
}
