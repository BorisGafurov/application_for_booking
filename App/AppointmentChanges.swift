import Foundation

struct SalonService: Identifiable {
    let id: String
    let name: String
    let price: Decimal
    let minutes: Int

    // Mirrors the booking catalog in hair_site/api/_booking.js.
    static let catalog = [
        Self(id: "hair", name: "Мужская стрижка", price: 2300, minutes: 75),
        Self(id: "beard", name: "Оформление бороды", price: 700, minutes: 60),
        Self(id: "combo", name: "Стрижка + Борода", price: 3000, minutes: 135)
    ]
}

enum AppointmentPricing: String, CaseIterable, Identifiable {
    case original, standard, percent, rubles, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: "Текущая цена"
        case .standard: "По прайсу"
        case .percent: "Скидка в процентах"
        case .rubles: "Скидка в рублях"
        case .custom: "Своя стоимость"
        }
    }

    func calculate(base: Decimal, input: Decimal) -> AppointmentPrice? {
        switch self {
        case .original:
            return nil
        case .standard:
            return .init(total: base, original: base, discount: 0, type: nil, value: 0)
        case .percent:
            let percentage = min(100, max(0, input))
            var unrounded = base * percentage / 100
            var discount = Decimal()
            NSDecimalRound(&discount, &unrounded, 0, .plain)
            return .init(total: base - discount, original: base, discount: discount, type: "percent", value: percentage)
        case .rubles:
            let discount = min(base, max(0, input))
            return .init(total: base - discount, original: base, discount: discount, type: "rub", value: max(0, input))
        case .custom:
            let total = max(0, input)
            let discount = max(0, base - total)
            return .init(total: total, original: base, discount: discount, type: "rub", value: discount)
        }
    }
}

struct AppointmentPrice {
    let total: Decimal
    let original: Decimal
    let discount: Decimal
    let type: String?
    let value: Decimal
}

struct AppointmentWrite: Encodable {
    var id: Appointment.ID?
    var date: String?
    var time: String?
    var clientName: String?
    var phone: String?
    var serviceNames: String?
    var durationMin: Int?
    var notes: String?
    var platform: String?
    var price: AppointmentPrice?

    static func reschedule(_ id: Appointment.ID, time: String) -> Self {
        Self(id: id, time: time)
    }

    private enum CodingKeys: String, CodingKey {
        case id, date, time, clientName, phone, serviceNames, durationMin, notes, platform
        case totalPrice, originalPrice, discountAmount, discountType, discountValue
    }

    func encode(to encoder: Encoder) throws {
        var data = encoder.container(keyedBy: CodingKeys.self)
        try data.encodeIfPresent(id, forKey: .id)
        try data.encodeIfPresent(date, forKey: .date)
        try data.encodeIfPresent(time, forKey: .time)
        try data.encodeIfPresent(clientName, forKey: .clientName)
        try data.encodeIfPresent(phone, forKey: .phone)
        try data.encodeIfPresent(serviceNames, forKey: .serviceNames)
        try data.encodeIfPresent(durationMin, forKey: .durationMin)
        try data.encodeIfPresent(notes, forKey: .notes)
        try data.encodeIfPresent(platform, forKey: .platform)
        if let price {
            try data.encode(price.total, forKey: .totalPrice)
            try data.encode(price.original, forKey: .originalPrice)
            try data.encode(price.discount, forKey: .discountAmount)
            try data.encode(price.type, forKey: .discountType)
            try data.encode(price.value, forKey: .discountValue)
        }
    }
}

struct ScheduleWrite: Encodable {
    let date: String
    let isWorking: Bool
    let startTime: String
    let endTime: String
}

struct VisitStatusResult: Decodable {
    let success: Bool
    let status: String
    let paymentConfirmed: Bool
    let paidAt: String?
}

struct VisitPaymentResult: Decodable {
    let success: Bool
    let appointment: PaymentState
    let reviewUrl: URL?
    let needsManualReviewLink: Bool

    struct PaymentState: Decodable {
        let paymentConfirmed: Bool
        let paidAt: String?
    }
}
