import SwiftUI

struct ClientDetailView: View {
    enum Change {
        case updated(MasterClient)
        case deleted(String)
    }

    let session: MasterSession
    let onChange: (Change) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var client: MasterClient
    @State private var showsEdit = false
    @State private var confirmsDelete = false
    @State private var deleting = false
    @State private var error: String?

    init(session: MasterSession, client: MasterClient, onChange: @escaping (Change) -> Void) {
        self.session = session
        self.onChange = onChange
        _client = State(initialValue: client)
    }

    var body: some View {
        List {
            Section("Клиент") {
                if let url = phoneURL {
                    Link(destination: url) { Label(client.phone, systemImage: "phone") }
                }
                LabeledContent("Канал", value: Appointment.platformName(client.platform))
            }
            Section("Визиты и бонусы") {
                LabeledContent("Завершено визитов", value: client.totalVisits?.formatted() ?? "—")
                LabeledContent("Последний визит", value: lastVisit)
                LabeledContent("Бонусный баланс", value: client.bonusBalance?.formatted(.currency(code: "RUB")) ?? "—")
            }
            Section("Мессенджеры и соцсети") {
                contact("ВКонтакте", value: client.vkProfile, url: webURL(client.vkProfile))
                contact("Telegram", value: client.telegramProfile, url: client.username.isEmpty
                        ? nil : profileURL(client.username, host: "t.me"))
                contact("MAX ID", value: client.maxUserId ?? "", url: nil)
                contact("Instagram", value: client.socialInstagram,
                        url: client.socialInstagram.contains("://") ? webURL(client.socialInstagram)
                            : profileURL(client.socialInstagram, host: "instagram.com"))
            }
            if !client.comment.isEmpty {
                Section("Комментарий") { Text(client.comment) }
            }
            if let error {
                Section { Text(error).foregroundStyle(.red) }
            }
            Section {
                Button("Удалить клиента", role: .destructive) { confirmsDelete = true }
            }
        }
        .navigationTitle(client.name)
        .navigationBarTitleDisplayMode(.inline)
        .disabled(deleting)
        .toolbar {
            Button("Изменить") { showsEdit = true }.disabled(deleting)
        }
        .sheet(isPresented: $showsEdit) {
            ClientEditor(session: session, client: client) { saved in
                client = saved
                onChange(.updated(saved))
            }
        }
        .confirmationDialog("Удалить клиента «\(client.name)»?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Удалить клиента", role: .destructive, action: delete)
        }
    }

    private var lastVisit: String {
        guard let value = client.lastVisitDate, let date = SalonDate.date(value) else { return "—" }
        return date.formatted(Date.FormatStyle(date: .abbreviated, timeZone: SalonDate.timeZone))
    }

    private var phoneURL: URL? {
        let digits = client.phone.filter(\.isNumber)
        guard !digits.isEmpty else { return nil }
        let prefix = client.phone.hasPrefix("+") ? "+" : ""
        return URL(string: "tel:\(prefix)\(digits)")
    }

    @ViewBuilder
    private func contact(_ label: String, value: String, url: URL?) -> some View {
        if !value.isEmpty {
            if let url {
                Link(destination: url) { LabeledContent(label, value: value) }
            } else {
                LabeledContent(label, value: value)
            }
        }
    }

    private func webURL(_ value: String) -> URL? {
        guard let url = URL(string: value), ["https", "http"].contains(url.scheme), url.host != nil else { return nil }
        return url
    }

    private func profileURL(_ value: String, host: String) -> URL? {
        let name = value.drop(while: { $0 == "@" })
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || "_.".contains($0) }) else { return nil }
        return URL(string: "https://\(host)/\(name)")
    }

    private func delete() {
        guard !deleting else { return }
        let id = client.id
        deleting = true
        error = nil
        Task {
            defer { deleting = false }
            do {
                try await session.authenticated { api, token in try await api.deleteClient(id, token: token) }
                onChange(.deleted(id))
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
