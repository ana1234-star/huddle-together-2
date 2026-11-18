import Foundation
import os
import UserNotifications
#if os(iOS)
import UIKit

private let pushLog = Logger(subsystem: "Anayeli.huddle-together", category: "push")

/// Delivers the Apple push token and opens the huddle named in a notification.
final class HuddleAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            PushBridge.shared.onToken?(token)
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        pushLog.error("Remote notification registration failed: \(error.localizedDescription, privacy: .public)")
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let huddleID = response.notification.request.content.userInfo["huddle_id"] as? String else { return }
        await MainActor.run {
            PushBridge.shared.onOpen?(huddleID)
        }
    }
}
#endif
