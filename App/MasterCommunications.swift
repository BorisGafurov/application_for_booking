import Foundation

struct MasterReviewsPage: Decodable {
    let success: Bool
    let reviews: [MasterReview]
    let stats: ReviewStats
    let limit: Int
}

struct ReviewStats: Decodable {
    let total: Int
    let average: Double
    let five: Int
    let four: Int
    let three: Int
    let two: Int
    let one: Int

    var distribution: [Int] { [five, four, three, two, one] }
}

struct MasterReview: Decodable, Identifiable {
    let id: Appointment.ID
    let appointmentId: Appointment.ID?
    let authorName: String
    let rating: Int
    let comment: String?
    let source: String
    let status: String
    let createdAt: String
    let services: String
    let totalPrice: Decimal
    let appointmentTime: String?
    let platform: String
    let client: ReviewClient
}

struct ReviewClient: Decodable {
    let firstName: String
    let lastName: String
    let phone: String
    let username: String
    let telegramId: Appointment.ID?
    let vkId: Appointment.ID?
    let maxUserId: Appointment.ID?
    let socialVk: String
    let socialInstagram: String
    let socialFacebook: String
    let email: String
}

enum BroadcastChannel: String, CaseIterable, Identifiable, Codable {
    case all, telegram, vk, max

    var id: Self { self }

    var title: String {
        self == .all ? "Все каналы" : Appointment.platformName(rawValue)
    }

    static let messengers: [Self] = [.telegram, .vk, .max]
}

struct BroadcastOverview: Decodable {
    let audience: BroadcastAudience
    let history: [BroadcastLog]
}

struct BroadcastAudience: Decodable {
    let telegramCount: Int
    let vkCount: Int
    let maxCount: Int
    let totalClients: Int
    let totalAllChannels: Int

    func count(for channel: BroadcastChannel) -> Int {
        switch channel {
        case .all: totalAllChannels
        case .telegram: telegramCount
        case .vk: vkCount
        case .max: maxCount
        }
    }
}

struct BroadcastLog: Decodable, Identifiable {
    let id: Appointment.ID
    let text: String
    let platform: String
    let totalRecipients: Int
    let successCount: Int
    let failCount: Int
    let details: [String: BroadcastChannelStats]?
    let formattedDate: String
}

struct BroadcastChannelStats: Decodable {
    let total: Int
    let success: Int
    let failed: Int
}

struct BroadcastDraft: Encodable {
    let text: String
    let platform: BroadcastChannel
    let includeBookingButton: Bool
}

struct BroadcastResult: Decodable {
    let success: Bool
    let stats: Stats

    struct Stats: Decodable {
        let totalRecipients: Int
        let successCount: Int
        let failCount: Int
        let platformStats: [String: BroadcastChannelStats]
    }
}
