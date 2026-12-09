import Foundation

struct TrafficReport: Decodable {
    let ok: Bool
    let periodDays: Int
    let summary: Summary
    let sources: [TrafficSource]
    let devices: [Device]
    let dailyTrend: [Day]

    struct Summary: Decodable {
        let totalVisits: Int
        let uniqueVisitors: Int
        let bookStarts: Int
        let bookSuccesses: Int
        let conversionRate: Double
    }

    struct Device: Decodable, Identifiable {
        let device: String
        let count: Int
        var id: String { device }
    }

    struct Day: Decodable, Identifiable {
        let day: String
        let visits: Int
        let bookings: Int
        var id: String { day }
    }
}

struct TrafficSource: Decodable, Identifiable {
    let slug: String
    let title: String
    let description: String?
    let isActive: Bool
    let visits: Int
    let uniqueVisits: Int
    let starts: Int
    let bookings: Int
    let conversionRate: Double
    let lastVisitAt: String?

    var id: String { slug }
    var url: URL { URL(string: "https://srezforma.ru")!.appending(path: "go/\(slug)") }
}

struct TrafficSourceWrite: Encodable {
    let slug: String
    let title: String
    let description: String

    static func normalizeSlug(_ input: String) -> String {
        let allowed = "abcdefghijklmnopqrstuvwxyz0123456789_-"
        return String(input.lowercased().filter { allowed.contains($0) }.prefix(64))
    }
}

struct ExpenseReport: Decodable {
    let ok: Bool
    let month: String
    let iphoneSms: IphoneSmsStatus?
    let expenses: [ExpenseRecord]
    let categoriesSummary: [String: Decimal]
    let predefinedCategories: [String]
    let summary: Summary

    struct Summary: Decodable {
        let revenue: Decimal
        let appointmentCount: Int
        let manualExpenses: Decimal
        let totalExpenses: Decimal?
        let netProfit: Decimal?
        let profitMargin: Int?
        let expenseCount: Int
    }
}

struct ExpenseRecord: Decodable, Identifiable {
    let id: Appointment.ID
    let category: String
    let amount: Decimal
    let description: String
    let expenseDate: String
}

struct ExpenseWrite: Encodable {
    let id: Appointment.ID?
    let category: String
    let amount: Decimal
    let description: String
    let expenseDate: String
}

struct IphoneSmsStatus: Decodable {
    let active: Bool
    let configured: Bool
    let pending: Int?
    let needsReview: Int?
    let lastTestStatus: String?

    var testStatusTitle: String? {
        switch lastTestStatus {
        case "pending": "Ожидает запуска команды"
        case "claimed": "iPhone забрал тестовое СМС"
        case "completed": "iPhone подтвердил отправку"
        case "expired": "Срок ожидания истёк"
        default: nil
        }
    }
}

enum ReportFormat {
    static func money(_ value: Decimal?) -> String {
        value?.formatted(.currency(code: "RUB")) ?? "—"
    }

    static func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(0...1)))
    }

    static func parseAmount(_ input: String) -> Decimal? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard value.wholeMatch(of: /[0-9]+(?:\.[0-9]{1,2})?/) != nil else { return nil }
        return Decimal(string: value, locale: Locale(identifier: "en_US_POSIX"))
    }
}
