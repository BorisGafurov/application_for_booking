import Foundation

struct Workday {
    let date: String
    let schedule: WorkSchedule
    let appointments: [Appointment]
}

struct WorkSchedule: Decodable {
    let isWorking: Bool
    let startTime: String
    let endTime: String
}

struct Appointment: Decodable, Identifiable {
    enum ID: Decodable, Hashable {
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
    }

    let id: ID
    let clientName: String
    let phone: String
    let time: String
    let serviceNames: String
    let durationMin: Int
    let status: String
    let platform: String
    let totalPrice: Decimal
    let originalPrice: Decimal?
    let discountAmount: Decimal?
    let notes: String?
    let clientConfirmed: Bool?
    let reminderSent: Bool?
    let reminderChannels: [String]?
    let paymentConfirmed: Bool?

    var statusName: String {
        switch status {
        case "pending": "Ожидает"
        case "confirmed": "Подтверждена"
        case "completed": "Завершена"
        case "cancelled": "Отменена"
        default: "Неизвестный статус"
        }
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

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    static func key(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}
