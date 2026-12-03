import SwiftUI
import UserNotifications

@MainActor
@Observable
final class MasterPush: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private let defaults = UserDefaults.standard
    private let installationKey = "masterPushInstallation"
    private let preferenceKey = "masterPushEnabled"
    private let removalKey = "masterPushPendingRemoval"
    private weak var session: MasterSession?
    private var registeredToken: String?
    private var token: String?
    private var hasRequestedToken = false

    private(set) var enabled = UserDefaults.standard.bool(forKey: "masterPushEnabled")
    private(set) var isWorking = false
    private(set) var status = "Уведомления выключены."

    private var environment: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "SrezAPNsEnvironment") as? String,
              value == "development" || value == "production" else { return nil }
        return value
    }

    var available: Bool { environment != nil }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { await register() }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        hasRequestedToken = false
        if enabled { status = "iPhone не зарегистрировался в APNs. Проверьте подключение и подпись приложения." }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func refresh(session: MasterSession, active: Bool) async {
        guard available else { return }
        self.session = session
        if session.state == .signedOut && enabled { turnOff() }
        await revokeIfNeeded()
        guard active, session.state == .signedIn, enabled else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard enabled, session.state == .signedIn else { return }
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            if let token, token != registeredToken {
                await register()
            } else if !hasRequestedToken {
                requestDeviceToken()
            }
        case .denied, .notDetermined:
            turnOff()
            await revokeIfNeeded()
            status = "Разрешите уведомления для «Кабинета Срез» в настройках iPhone."
        @unknown default:
            break
        }
    }

    func setEnabled(_ value: Bool, session: MasterSession) async {
        guard available, !isWorking else { return }
        self.session = session
        if !value {
            turnOff()
            await revokeIfNeeded()
            return
        }
        guard session.state == .signedIn else { return }
        await revokeIfNeeded()
        guard !defaults.bool(forKey: removalKey) else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            guard allowed, session.state == .signedIn else {
                status = "Разрешите уведомления для «Кабинета Срез» в настройках iPhone."
                return
            }
            enabled = true
            defaults.set(true, forKey: preferenceKey)
            requestDeviceToken()
        } catch {
            status = error.localizedDescription
        }
    }

    private func requestDeviceToken() {
        status = "Подключаем уведомления…"
        hasRequestedToken = true
        UIApplication.shared.registerForRemoteNotifications()
    }

    private var installationID: String {
        if let stored = defaults.string(forKey: installationKey) { return stored }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: installationKey)
        return id
    }

    private func register() async {
        guard !isWorking, let session, session.state == .signedIn, enabled,
              let token, token != registeredToken, let environment else { return }
        isWorking = true
        do {
            try await session.authenticated { api, sessionToken in
                try await api.registerPushDevice(installationID, deviceToken: token, environment: environment, token: sessionToken)
            }
            if enabled {
                registeredToken = token
                status = "Уведомления подключены."
            }
        } catch {
            if enabled, !(error is CancellationError) { status = error.localizedDescription }
        }
        isWorking = false
        await revokeIfNeeded()
    }

    private func turnOff() {
        enabled = false
        defaults.set(false, forKey: preferenceKey)
        if defaults.string(forKey: installationKey) != nil { defaults.set(true, forKey: removalKey) }
        token = nil
        registeredToken = nil
        hasRequestedToken = false
        UIApplication.shared.unregisterForRemoteNotifications()
        status = "Уведомления выключены."
    }

    private func revokeIfNeeded() async {
        guard !isWorking, let session, let id = defaults.string(forKey: installationKey),
              defaults.bool(forKey: removalKey) else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await session.api.removePushDevice(id)
            defaults.removeObject(forKey: removalKey)
        } catch {
            if !(error is CancellationError) {
                status = "Сервер пока недоступен. Отключение повторится при следующем открытии кабинета."
            }
        }
    }
}

struct MasterPushSettings: View {
    let push: MasterPush
    let session: MasterSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            SrezSheetHeader(title: "Уведомления", icon: "bell", dismiss: { dismiss() })
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Уведомления о записях", isOn: Binding(get: { push.enabled }, set: { value in
                    Task { await push.setEnabled(value, session: session) }
                }))
                .disabled(push.isWorking)
                Text(push.status).font(.footnote).foregroundStyle(.secondary)
            }
            .padding(16)
            .srezPanel()
            .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .presentationBackground(SrezStyle.canvas)
        .presentationDetents([.medium])
    }
}
