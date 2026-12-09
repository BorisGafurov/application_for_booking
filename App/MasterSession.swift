import Foundation
import LocalAuthentication
import Observation
import Security

enum SessionVault {
    enum VaultError: LocalizedError {
        case unavailable
        case unreadable

        var errorDescription: String? {
            switch self {
            case .unavailable: "Не удалось сохранить или удалить сессию в связке ключей."
            case .unreadable: "Не удалось открыть сохранённую сессию."
            }
        }
    }

    enum ReadResult {
        case missing
        case unavailable
        case locked
        case token(String)
    }

    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "ru.srezforma.master",
            kSecAttrAccount as String: "master-session"
        ]
    }

    static func save(_ token: String) throws {
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil
        ) else { throw VaultError.unavailable }

        try remove()
        var attributes = query
        attributes[kSecAttrAccessControl as String] = access
        attributes[kSecValueData as String] = Data(token.utf8)
        guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else {
            throw VaultError.unavailable
        }
    }

    static func read() throws -> ReadResult {
        let context = LAContext()
        context.localizedReason = "Открыть кабинет мастера «Срез»"
        var attributes = query
        attributes[kSecUseAuthenticationContext as String] = context
        attributes[kSecReturnData as String] = true

        var item: CFTypeRef?
        switch SecItemCopyMatching(attributes as CFDictionary, &item) {
        case errSecItemNotFound:
            return .missing
        case errSecMissingEntitlement:
            return .unavailable
        case errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed:
            return .locked
        case errSecSuccess:
            guard let data = item as? Data, let token = String(data: data, encoding: .utf8), !token.isEmpty else {
                throw VaultError.unreadable
            }
            return .token(token)
        default:
            throw VaultError.unreadable
        }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw VaultError.unavailable
        }
    }
}

@MainActor
@Observable
final class MasterSession {
    enum State: Equatable {
        case opening
        case signedOut
        case locked
        case signedIn
    }

    private(set) var state: State = .opening
    private(set) var isSigningIn = false
    var message: String?
    private var token: String?
    private var persisted = false
    let api: CRMAPI

    init(api: CRMAPI = CRMAPI()) {
        self.api = api
    }

    func unlock() async {
        state = .opening
        message = nil
        do {
            let result = try await Task.detached { try SessionVault.read() }.value
            try Task.checkCancellation()
            switch result {
            case .missing:
                persisted = false
                state = .signedOut
            case .unavailable:
                persisted = false
                message = "Связка ключей недоступна. Войдите по логину и паролю."
                state = .signedOut
            case .locked:
                state = .locked
            case let .token(savedToken):
                persisted = true
                token = savedToken
                state = .signedIn
            }
        } catch is CancellationError {
            state = .locked
        } catch {
            message = error.localizedDescription
            state = .locked
        }
    }

    func signIn(login: String, password: String, remember: Bool) async {
        guard state == .signedOut, !isSigningIn else { return }
        isSigningIn = true
        message = nil
        defer { isSigningIn = false }

        do {
            let newToken = try await api.signIn(
                login: login.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            try Task.checkCancellation()
            if remember {
                do {
                    try SessionVault.save(newToken)
                    persisted = true
                } catch {
                    message = "Вход выполнен. Сохранение сессии требует включённого код-пароля устройства и доступа к связке ключей."
                }
            }
            token = newToken
            state = .signedIn
        } catch is CancellationError {
            return
        } catch {
            message = error.localizedDescription
        }
    }

    func loadDay(_ key: String) async throws -> Workday {
        try await authenticated { api, token in try await api.day(key, token: token) }
    }

    func removePushDevice(_ installationId: String) async throws {
        try await authenticated { api, token in
            try await api.removePushDevice(installationId, token: token)
        }
    }

    func authenticated<Value: Sendable>(
        _ operation: (CRMAPI, String) async throws -> Value
    ) async throws -> Value {
        guard let token else { throw CRMError.sessionExpired }
        do {
            return try await operation(api, token)
        } catch let error as CRMError {
            switch error {
            case .sessionExpired, .masterRequired:
                if self.token == token, !Task.isCancelled {
                    signOut()
                    if state == .signedOut { message = error.localizedDescription }
                }
            default:
                break
            }
            throw error
        }
    }

    func lock() {
        token = nil
        state = persisted ? .locked : .signedOut
    }

    func signOut() {
        do {
            if persisted || state == .locked {
                try SessionVault.remove()
            }
            persisted = false
            token = nil
            message = nil
            state = .signedOut
        } catch {
            message = error.localizedDescription
        }
    }
}
