import SwiftUI

struct ClientEditor: View {
    let session: MasterSession
    let client: MasterClient?
    let onSave: (MasterClient) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Draft
    @State private var saving = false
    @State private var error: String?

    private struct Draft {
        var firstName: String
        var lastName: String
        var phone: String
        var vk: String
        var telegram: String
        var max: String
        var instagram: String
        var comment: String

        init(_ client: MasterClient?) {
            firstName = client?.firstName ?? ""
            lastName = client?.lastName ?? ""
            phone = client?.phone ?? ""
            vk = client?.vkProfile ?? ""
            telegram = client?.telegramProfile ?? ""
            max = client?.maxUserId ?? ""
            instagram = client?.socialInstagram ?? ""
            comment = client?.comment ?? ""
        }

        func changes(from client: MasterClient?) -> ClientWrite {
            let original = Draft(client)
            func changed(_ value: String, _ previous: String) -> String? {
                let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return client != nil && cleaned == previous ? nil : cleaned
            }

            let changedTelegram = changed(telegram, original.telegram)
            var telegramId: String?
            var username: String?
            if let changedTelegram {
                if changedTelegram.isEmpty {
                    telegramId = ""
                    username = ""
                } else if changedTelegram.allSatisfy(\.isNumber) {
                    telegramId = changedTelegram
                    if client == nil { username = "" }
                } else {
                    username = String(changedTelegram.drop(while: { $0 == "@" }))
                }
            }

            return ClientWrite(
                id: client?.id,
                firstName: changed(firstName, original.firstName),
                lastName: changed(lastName, original.lastName),
                phone: changed(phone, original.phone),
                socialVk: changed(vk, original.vk),
                telegramId: telegramId,
                username: username,
                maxUserId: changed(max, original.max),
                socialInstagram: changed(instagram, original.instagram),
                comment: changed(comment, original.comment)
            )
        }
    }

    init(session: MasterSession, client: MasterClient? = nil, onSave: @escaping (MasterClient) -> Void) {
        self.session = session
        self.client = client
        self.onSave = onSave
        _draft = State(initialValue: Draft(client))
    }

    private var canSave: Bool {
        !saving && (client != nil || [draft.firstName, draft.phone].contains {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        })
    }

    var body: some View {
        SrezEditor(title: client == nil ? "Новый клиент" : "Редактировать клиента",
                   icon: "person",
                   subtitle: client.map { "ID #\($0.id) · Платформа: \($0.platform.uppercased())" }
                       ?? "Добавление клиента в базу CRM",
                   saving: saving, canSave: canSave, error: error, dismiss: { dismiss() }, save: save) {
            SrezEditorFields(title: "Имя и фамилия") {
                TextField("Имя", text: $draft.firstName).textContentType(.givenName).srezField()
                TextField("Фамилия", text: $draft.lastName).textContentType(.familyName).srezField()
            }
            SrezEditorFields(title: "Номер телефона") {
                TextField("Телефон", text: $draft.phone).keyboardType(.phonePad)
                    .textContentType(.telephoneNumber).srezField()
            }
            Divider()
            SrezEditorFields(title: "Мессенджеры и соцсети") {
                socialField("ВКонтакте", text: $draft.vk)
                socialField("Telegram", text: $draft.telegram)
                socialField("MAX ID", text: $draft.max).keyboardType(.numberPad)
                socialField("Instagram", text: $draft.instagram)
            }
            SrezEditorFields(title: "Комментарий") {
                TextField("Комментарий", text: $draft.comment, axis: .vertical)
                    .lineLimit(2...5)
                    .padding(.vertical, 8)
                    .srezField()
            }
        }
    }

    private func socialField(_ name: String, text: Binding<String>) -> some View {
        TextField(name, text: text).autocorrectionDisabled().textInputAutocapitalization(.never).srezField()
    }

    private func save() {
        guard canSave else { return }
        let changes = draft.changes(from: client)
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                var saved = try await session.authenticated { api, token in
                    try await api.saveClient(changes, token: token)
                }
                saved.totalVisits = saved.totalVisits ?? client?.totalVisits
                saved.lastVisitDate = saved.lastVisitDate ?? client?.lastVisitDate
                saved.bonusBalance = saved.bonusBalance ?? client?.bonusBalance
                onSave(saved)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
