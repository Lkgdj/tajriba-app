import Flutter
import UIKit
import UserNotifications

final class DropNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .sound, .badge])
    } else {
      completionHandler([.alert, .sound, .badge])
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let notificationDelegate = DropNotificationDelegate()
  private var dropChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = notificationDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DropNativeBridge") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "com.tajriba.drop/native",
      binaryMessenger: registrar.messenger()
    )
    self.dropChannel = channel

    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]

      switch call.method {
      case "requestNotificationPermission":
        UNUserNotificationCenter.current().requestAuthorization(
          options: [.alert, .sound, .badge]
        ) { granted, _ in
          DispatchQueue.main.async {
            result(granted)
          }
        }

      case "scheduleNotification":
        guard
          let id = args?["id"] as? String,
          let title = args?["title"] as? String,
          let body = args?["body"] as? String,
          let delaySeconds = args?["delaySeconds"] as? Double
        else {
          result(false)
          return
        }

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let safeDelay = max(1.0, delaySeconds)
        let trigger = UNTimeIntervalNotificationTrigger(
          timeInterval: safeDelay,
          repeats: false
        )
        let request = UNNotificationRequest(
          identifier: id,
          content: content,
          trigger: trigger
        )
        center.add(request) { error in
          DispatchQueue.main.async {
            result(error == nil)
          }
        }

      case "cancelNotification":
        if let id = args?["id"] as? String {
          UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [id]
          )
        }
        result(true)

      case "openUrl":
        guard
          let urlString = args?["url"] as? String,
          let url = URL(string: urlString)
        else {
          result(false)
          return
        }
        DispatchQueue.main.async {
          UIApplication.shared.open(url, options: [:]) { success in
            result(success)
          }
        }

      case "getDocumentsDir":
        let path = FileManager.default
          .urls(for: .documentDirectory, in: .userDomainMask)
          .first?
          .path
        result(path)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
