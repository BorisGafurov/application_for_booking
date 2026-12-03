import Foundation

enum CRMError: LocalizedError {
    case invalidCredentials
    case sessionExpired
    case masterRequired
    case invalidResponse
    case http(status: Int, message: String?)

    var errorDescription: String? {
        switch self {
        case .invalidCredentials: "Проверьте логин и пароль мастера."
        case .sessionExpired: "Срок действия сессии истёк. Войдите снова."
        case .masterRequired: "Войдите с учётной записью мастера."
        case .invalidResponse: "Сервер вернул данные в неожиданном формате."
        case let .http(status, message): message ?? "Ошибка сервера (\(status))."
        }
    }
}

struct CRMAPI: Sendable {
    private struct Credentials: Encodable {
        let login: String
        let password: String
    }

    private struct LoginResponse: Decodable {
        let success: Bool
        let role: String?
        let token: String?
        let error: String?
    }

    private struct ErrorBody: Decodable {
        let error: String?
    }

    private struct Success: Decodable {
        let success: Bool
    }

    private struct OK: Decodable {
        let ok: Bool
    }

    private struct PushDevice: Encodable {
        let installationId: String
        var deviceToken: String? = nil
        var environment: String? = nil
    }

    private struct ExpenseResult: Decodable {
        let ok: Bool
        let expense: ExpenseRecord
    }

    private struct AppointmentResult: Decodable {
        let appointment: Appointment
    }

    private struct ClientResult: Decodable {
        let success: Bool
        let client: MasterClient
    }

    private struct StatusWrite: Encodable {
        let id: Appointment.ID
        let status: AppointmentStatus
    }

    private struct IDWrite: Encodable {
        let id: Appointment.ID
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    private static let liveSession = makeSession(requestTimeout: 20, resourceTimeout: 30)
    private static let liveBroadcastSession = makeSession(requestTimeout: 600, resourceTimeout: 660)

    private static func makeSession(requestTimeout: TimeInterval, resourceTimeout: TimeInterval) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = resourceTimeout
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    private let baseURL: URL
    private let session: URLSession
    private let broadcastSession: URLSession

    init(baseURL: URL = URL(string: "https://srezforma.ru")!, session: URLSession? = nil) {
        self.baseURL = baseURL
        self.session = session ?? Self.liveSession
        self.broadcastSession = session ?? Self.liveBroadcastSession
    }

    func signIn(login: String, password: String) async throws -> String {
        var request = request(path: "api/auth")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Credentials(login: login, password: password))
        let reply: LoginResponse = try await send(request)

        guard reply.success else { throw CRMError.http(status: 200, message: reply.error) }
        guard reply.role == "master" else { throw CRMError.masterRequired }
        guard let token = reply.token, !token.isEmpty else { throw CRMError.invalidResponse }
        return token
    }

    func day(_ date: String, token: String) async throws -> Workday {
        async let appointments: [Appointment] = fetchDayResource("api/crm/appointments", date: date, token: token)
        async let schedule: WorkSchedule = fetchDayResource("api/crm/schedule", date: date, token: token)
        return try await Workday(date: date, schedule: schedule, appointments: appointments)
    }

    func monthSchedule(_ month: String, token: String) async throws -> MonthSchedule {
        try await send(request(
            path: "api/crm/schedule", query: [.init(name: "month", value: month)], token: token
        ))
    }

    func appointmentDigest(token: String) async throws -> AppointmentDigest {
        let entries: [AppointmentCountEntry] = try await send(request(path: "api/crm/appointments", token: token))
        return entries.reduce(into: AppointmentDigest()) { digest, entry in
            if entry.status != AppointmentStatus.cancelled.rawValue {
                digest.countsByDate[entry.date, default: 0] += 1
            }
            if entry.status == AppointmentStatus.pending.rawValue {
                digest.pending += 1
            }
        }
    }

    func saveAppointment(_ changes: AppointmentWrite, token: String) async throws -> Appointment {
        let result: AppointmentResult = try await write(
            path: "api/crm/appointments", method: changes.id == nil ? "POST" : "PATCH", body: changes, token: token
        )
        return result.appointment
    }

    func saveSchedule(_ changes: ScheduleWrite, token: String) async throws {
        let result: Success = try await write(path: "api/crm/schedule", method: "POST", body: changes, token: token)
        guard result.success else { throw CRMError.invalidResponse }
    }

    func deleteAppointment(_ id: Appointment.ID, token: String) async throws {
        var request = request(path: "api/crm/appointments", query: [.init(name: "id", value: id.queryValue)], token: token)
        request.httpMethod = "DELETE"
        let result: Success = try await send(request)
        guard result.success else { throw CRMError.invalidResponse }
    }

    func updateStatus(_ id: Appointment.ID, to status: AppointmentStatus, token: String) async throws -> VisitStatusResult {
        let result: VisitStatusResult = try await write(
            path: "api/crm/visit", method: "POST", query: [.init(name: "action", value: "status")],
            body: StatusWrite(id: id, status: status), token: token
        )
        guard result.success else { throw CRMError.invalidResponse }
        return result
    }

    func confirmPayment(_ id: Appointment.ID, token: String) async throws -> VisitPaymentResult {
        let result: VisitPaymentResult = try await write(
            path: "api/crm/visit", method: "POST", query: [.init(name: "action", value: "payment")],
            body: IDWrite(id: id), token: token
        )
        guard result.success, result.appointment.paymentConfirmed else { throw CRMError.invalidResponse }
        return result
    }

    func clients(token: String) async throws -> [MasterClient] {
        try await send(request(path: "api/crm/clients", token: token))
    }

    func saveClient(_ changes: ClientWrite, token: String) async throws -> MasterClient {
        let result: ClientResult = try await write(
            path: "api/crm/clients", method: changes.id == nil ? "POST" : "PATCH", body: changes, token: token
        )
        guard result.success else { throw CRMError.invalidResponse }
        return result.client
    }

    func deleteClient(_ id: String, token: String) async throws {
        var request = request(path: "api/crm/clients", query: [.init(name: "id", value: id)], token: token)
        request.httpMethod = "DELETE"
        let result: Success = try await send(request)
        guard result.success else { throw CRMError.invalidResponse }
    }

    func reviews(rating: Int?, offset: Int, token: String) async throws -> MasterReviewsPage {
        var query: [URLQueryItem] = [.init(name: "limit", value: "50"), .init(name: "offset", value: String(offset))]
        if let rating { query.append(.init(name: "rating", value: String(rating))) }
        let page: MasterReviewsPage = try await send(request(path: "api/crm/reviews", query: query, token: token))
        guard page.success else { throw CRMError.invalidResponse }
        return page
    }

    func broadcastOverview(token: String) async throws -> BroadcastOverview {
        try await send(request(path: "api/crm/broadcast", token: token))
    }

    func sendBroadcast(_ draft: BroadcastDraft, token: String) async throws -> BroadcastResult.Stats {
        let result: BroadcastResult = try await write(
            path: "api/crm/broadcast", method: "POST", body: draft, token: token, using: broadcastSession
        )
        guard result.success else { throw CRMError.invalidResponse }
        return result.stats
    }

    func trafficReport(days: Int, token: String) async throws -> TrafficReport {
        let report: TrafficReport = try await send(request(
            path: "api/crm/stats", query: [.init(name: "days", value: String(days))], token: token
        ))
        guard report.ok else { throw CRMError.invalidResponse }
        return report
    }

    func saveSource(_ source: TrafficSourceWrite, token: String) async throws {
        let result: OK = try await write(path: "api/crm/stats", method: "POST", body: source, token: token)
        guard result.ok else { throw CRMError.invalidResponse }
    }

    func deleteSource(_ slug: String, token: String) async throws {
        var request = request(path: "api/crm/stats", query: [.init(name: "slug", value: slug)], token: token)
        request.httpMethod = "DELETE"
        let result: OK = try await send(request)
        guard result.ok else { throw CRMError.invalidResponse }
    }

    func registerPushDevice(_ id: String, deviceToken: String, environment: String, token: String) async throws {
        let result: OK = try await write(path: "api/crm/master-push", method: "POST",
                                         body: PushDevice(installationId: id, deviceToken: deviceToken, environment: environment),
                                         token: token)
        guard result.ok else { throw CRMError.invalidResponse }
    }

    func removePushDevice(_ id: String) async throws {
        let result: OK = try await write(path: "api/crm/master-push", method: "DELETE", body: PushDevice(installationId: id),
                                         token: nil)
        guard result.ok else { throw CRMError.invalidResponse }
    }

    func expenseReport(month: String, token: String) async throws -> ExpenseReport {
        let report: ExpenseReport = try await send(request(
            path: "api/crm/expenses", query: [.init(name: "month", value: month)], token: token
        ))
        guard report.ok else { throw CRMError.invalidResponse }
        return report
    }

    func saveExpense(_ expense: ExpenseWrite, token: String) async throws -> ExpenseRecord {
        let result: ExpenseResult = try await write(
            path: "api/crm/expenses", method: expense.id == nil ? "POST" : "PATCH", body: expense, token: token
        )
        guard result.ok else { throw CRMError.invalidResponse }
        return result.expense
    }

    func deleteExpense(_ id: Appointment.ID, token: String) async throws {
        var request = request(path: "api/crm/expenses", query: [.init(name: "id", value: id.queryValue)], token: token)
        request.httpMethod = "DELETE"
        let result: OK = try await send(request)
        guard result.ok else { throw CRMError.invalidResponse }
    }

    func saveSmsAero(_ settings: SmsAeroSettings, token: String) async throws {
        let result: OK = try await write(path: "api/crm/expenses", method: "POST", body: settings, token: token)
        guard result.ok else { throw CRMError.invalidResponse }
    }

    private func fetchDayResource<Value: Decodable>(
        _ path: String, date: String, token: String
    ) async throws -> Value {
        let request = request(path: path, query: [.init(name: "date", value: date)], token: token)
        return try await send(request)
    }

    private func request(path: String, query: [URLQueryItem] = [], token: String? = nil) -> URLRequest {
        let url = query.isEmpty ? baseURL.appending(path: path) : baseURL.appending(path: path).appending(queryItems: query)
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private func write<Request: Encodable, Response: Decodable>(
        path: String, method: String, query: [URLQueryItem] = [], body: Request, token: String?,
        using alternateSession: URLSession? = nil
    ) async throws -> Response {
        var request = request(path: path, query: query, token: token)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        if let alternateSession {
            request.timeoutInterval = alternateSession.configuration.timeoutIntervalForRequest
        }
        return try await send(request, using: alternateSession)
    }

    private func send<Value: Decodable>(_ request: URLRequest, using alternateSession: URLSession? = nil) async throws -> Value {
        let (data, response) = try await (alternateSession ?? session).data(for: request)
        guard let response = response as? HTTPURLResponse else { throw CRMError.invalidResponse }
        let decoder = JSONDecoder()

        guard (200..<300).contains(response.statusCode) else {
            if request.value(forHTTPHeaderField: "Authorization") != nil {
                switch response.statusCode {
                case 401: throw CRMError.sessionExpired
                case 403: throw CRMError.masterRequired
                default: break
                }
            } else if response.statusCode == 401 {
                throw CRMError.invalidCredentials
            }
            let message = (try? decoder.decode(ErrorBody.self, from: data))?.error
            throw CRMError.http(status: response.statusCode, message: message)
        }

        do {
            return try decoder.decode(Value.self, from: data)
        } catch is DecodingError {
            throw CRMError.invalidResponse
        }
    }
}
