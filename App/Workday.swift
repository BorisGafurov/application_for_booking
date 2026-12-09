import Foundation

struct Workday: Equatable {
    let date: String
    let schedule: WorkSchedule
    let appointments: [Appointment]
    let projectedRevenue: Decimal

    init(date: String, schedule: WorkSchedule, appointments: [Appointment]) {
        self.date = date
        self.schedule = schedule
        self.appointments = appointments
        projectedRevenue = appointments.reduce(0) { sum, appointment in
            switch appointment.status {
            case "confirmed", "completed": sum + appointment.totalPrice
            default: sum
            }
        }
    }
}

struct RecentWorkdays {
    private var values: [Workday] = []

    subscript(date: String) -> Workday? { values.first { $0.date == date } }

    mutating func store(_ day: Workday) {
        values.removeAll { $0.date == day.date }
        values.insert(day, at: 0)
        if values.count > 3 { values.removeLast() }
    }

    mutating func keepOnly(_ date: String) {
        values.removeAll { $0.date != date }
    }
}

struct WorkSchedule: Decodable, Equatable {
    let isWorking: Bool
    let startTime: String
    let endTime: String
}

struct MonthSchedule: Decodable {
    let overrides: [String: WorkSchedule]
    /// ISO weekdays (1 = Monday ... 7 = Sunday) the salon works by default.
    let defaultWorkingWeekdays: [Int]?
}

struct AppointmentCountEntry: Decodable {
    let date: String
    let status: String
}

struct AppointmentDigest {
    var countsByDate: [String: Int] = [:]
    var pending = 0
}

enum AppointmentStatus: String, CaseIterable, Identifiable, Encodable {
    case pending, confirmed, completed, cancelled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pending: "Ожидает"
        case .confirmed: "Подтверждена"
        case .completed: "Завершена"
        case .cancelled: "Отменена"
        }
    }
}

struct Appointment: Decodable, Equatable, Identifiable {
    enum ID: Codable, Hashable {
        case number(Int64)
        case text(String)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Int64.self) {
                self = .number(value)
            } else {
                self = .text(try container.decode(String.self))
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case let .number(value): try container.encode(value)
            case let .text(value): try container.encode(value)
            }
        }

        var queryValue: String {
            switch self {
            case let .number(value): String(value)
            case let .text(value): value
            }
        }
    }

    let id: ID
    let clientName: String
    let phone: String
    let date: String
    let time: String
    let serviceNames: String
    let durationMin: Int
    var status: String
    let platform: String
    let totalPrice: Decimal
    let originalPrice: Decimal?
    let discountAmount: Decimal?
    let notes: String?
    var clientConfirmed: Bool?
    var reminderSent: Bool?
    var reminderChannels: [String]?
    var paymentConfirmed: Bool?
    var paidAt: String?

    var statusName: String {
        AppointmentStatus(rawValue: status)?.title ?? "Неизвестный статус"
    }

    var reminderDescription: String {
        let channels = reminderChannels ?? []
        if !channels.isEmpty {
            return channels.map(Self.platformName).joined(separator: ", ")
        }
        return reminderSent == true ? "Отправлено · канал неизвестен" : "Не отправлено"
    }

    static func platformName(_ platform: String) -> String {
        switch platform {
        case "web": "Сайт"
        case "telegram": "Telegram"
        case "vk": "ВКонтакте"
        case "max": "MAX"
        case "manual": "Вручную"
        case "sms": "СМС"
        case "web_push", "webpush", "push": "Web Push"
        default: platform
        }
    }
}

enum SalonDate {
    static let timeZone = TimeZone(identifier: "Europe/Saratov")!

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        return calendar
    }()

    static func key(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func timeKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour!, parts.minute!)
    }

    static func time(_ value: String, on day: Date) -> Date? {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    static func timestamp(_ value: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value))
            ?? (try? Date.ISO8601FormatStyle().parse(value))
    }

    static func date(_ value: String) -> Date? {
        let parts = value.split(separator: "-")
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]),
              let day = Int(parts[2]) else { return nil }
        let result = calendar.date(from: DateComponents(year: year, month: month, day: day))
        return result.flatMap { key($0) == value ? $0 : nil }
    }
}
