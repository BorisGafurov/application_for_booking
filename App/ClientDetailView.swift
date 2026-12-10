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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SrezReportCard("Клиент", icon: "person") {
                    if let url = ContactURL.phone(client.phone) {
                        Link(destination: url) { Label(client.phone, systemImage: "phone") }
                    }
                    LabeledContent("Канал", value: Appointment.platformName(client.platform))
                }
                SrezReportCard("Визиты и бонусы", icon: "sparkles") {
                    LabeledContent("Завершено визитов", value: client.totalVisits?.formatted() ?? "—")
                    LabeledContent("Последний визит", value: lastVisit)
                    LabeledContent("Бонусный баланс", value: client.bonusBalance?.formatted(.currency(code: "RUB")) ?? "—")
                }
                SrezReportCard("Мессенджеры и соцсети", icon: "bubble.left.and.bubble.right") {
                    contact("ВКонтакте", value: client.vkProfile, url: ContactURL.web(client.vkProfile))
                    contact("Telegram", value: client.telegramProfile, url: client.username.isEmpty
                            ? nil : ContactURL.profile(client.username, host: "t.me"))
                    contact("MAX ID", value: client.maxUserId ?? "", url: nil)
                    contact("Instagram", value: client.socialInstagram,
                            url: client.socialInstagram.contains("://") ? ContactURL.web(client.socialInstagram)
                                : ContactURL.profile(client.socialInstagram, host: "instagram.com"))
                }
                if !client.comment.isEmpty {
                    SrezReportCard("Комментарий", icon: "text.bubble") { Text(client.comment) }
                }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(SrezStyle.danger)
                        .padding(10).srezPanel(border: SrezStyle.danger)
                }
                Button("Удалить клиента", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    .buttonStyle(SrezButtonStyle())
            }
            .padding(12)
        }
        .scrollIndicators(.hidden)
        .background(SrezStyle.canvas)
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
