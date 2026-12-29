import UserNotifications

/// The "update available" notification. Clicking it opens the update.
enum UpdateNotification {

    private static let identifier = "ioncapture.update-available"

    static func post(version: String) {
        let content = UNMutableNotificationContent()
        content.title = "IonCapture \(version) is available"
        content.body = "Click to see what's new and install it."
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: identifier, content: content, trigger: nil))
    }

    static func remove() {
        UNUserNotificationCenter.current()
            .removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    static func matches(_ response: UNNotificationResponse) -> Bool {
        response.notification.request.identifier == identifier
    }
}
