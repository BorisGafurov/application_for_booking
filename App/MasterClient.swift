import Foundation

struct MasterClient: Decodable, Identifiable {
    let id: String
    let name: String
    let firstName: String
    let lastName: String
    let phone: String
    let vkId: String?
    let socialVk: String
    let telegramId: String?
    let username: String
    let maxUserId: String?
    let socialInstagram: String
    let platform: String
    let notes: String
    let comment: String
    var totalVisits: Int?
    var lastVisitDate: String?
    var bonusBalance: Decimal?

    var vkProfile: String { socialVk.isEmpty ? vkId.map { "https://vk.com/id\($0)" } ?? "" : socialVk }
    var telegramProfile: String { username.isEmpty ? telegramId ?? "" : "@\(username)" }

    static func matches(_ client: Self, search: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty || client.name.localizedStandardContains(query) ||
            (!client.username.isEmpty && "@\(client.username)".localizedStandardContains(query)) { return true }

        let digits = query.filter(\.isNumber)
        guard !digits.isEmpty, query.allSatisfy({ $0.isNumber || "+()- .".contains($0) }) else { return false }
        let phoneDigits = client.phone.filter(\.isNumber)
        if digits.count == 11, digits.first == "7" || digits.first == "8" {
            return phoneDigits.suffix(10) == digits.suffix(10)
        }
        return phoneDigits.contains(digits)
    }
}

struct ClientWrite: Encodable {
    var id: String?
    var firstName: String?
    var lastName: String?
    var phone: String?
    var socialVk: String?
    var telegramId: String?
    var username: String?
    var maxUserId: String?
    var socialInstagram: String?
    var comment: String?
}
