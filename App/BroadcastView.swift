import SwiftUI

struct BroadcastView: View {
    let session: MasterSession

    @State private var overview: BroadcastOverview?
    @State private var text = ""
    @State private var channel: BroadcastChannel = .all
    @State private var includesBooking = true
    @State private var loading = true
    @State private var sending = false
    @State private var uncertain = false
    @State private var confirmingSend = false
    @State private var confirmingRetry = false
    @State private var loadError: String?
    @State private var sendError: String?
    @State private var result: BroadcastResult.Stats?

    private var message: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var recipients: Int { overview?.audience.count(for: channel) ?? 0 }
    private var canSend: Bool { message.utf16.count >= 3 && recipients > 0 && !sending && !uncertain }

    var body: some View {
        List {
            if let audience = overview?.audience {
                Section("Аудитория") {
                    LabeledContent("Всего клиентов", value: audience.totalClients.formatted())
                    ForEach(BroadcastChannel.messengers) { messenger in
                        LabeledContent(messenger.title, value: audience.count(for: messenger).formatted())
                    }
                }
            }
            Section {
                Picker("Канал", selection: $channel) {
                    ForEach(BroadcastChannel.allCases) { Text($0.title).tag($0) }
                }
                TextField("Текст сообщения", text: $text, axis: .vertical)
                    .lineLimit(3...8)
                Toggle("Добавить ссылку на запись", isOn: $includesBooking)
                Button("Отправить рассылку") { confirmingSend = true }.disabled(!canSend)
                if sending { ProgressView("Отправляем сообщения…") }
            } header: {
                Text("Новое сообщение")
            } footer: {
                if overview != nil {
                    Text("Получателей по выбранным каналам: \(recipients). Один клиент может получать сообщения в нескольких каналах.")
                }
            }
            .disabled(sending)
            if let sendError {
                Section {
                    Text(sendError).foregroundStyle(.red)
                    if uncertain {
                        Button("Снять блокировку повторной отправки") { confirmingRetry = true }
                    }
                }
            }
            if let result {
                Section("Последняя отправка") {
                    LabeledContent("Получателей", value: result.totalRecipients.formatted())
                    LabeledContent("Отправлено", value: result.successCount.formatted())
                    LabeledContent("Ошибок", value: result.failCount.formatted())
                    ForEach(BroadcastChannel.messengers) { messenger in
                        if let stats = result.platformStats[messenger.rawValue], stats.total > 0 {
                            LabeledContent(messenger.title, value: "\(stats.success) из \(stats.total)")
                        }
                    }
                }
            }
            Section("История рассылок") {
                if loading { ProgressView("Загружаем историю…") }
                if let loadError {
                    Text(loadError).foregroundStyle(.secondary)
                    Button("Повторить") { Task { await load() } }
                }
                if let overview {
                    if overview.history.isEmpty { Text("История пока пуста").foregroundStyle(.secondary) }
                    ForEach(overview.history) { entry in
                        DisclosureGroup {
                            Text(entry.text)
                            if let details = entry.details {
                                ForEach(BroadcastChannel.messengers) { messenger in
                                    if let stats = details[messenger.rawValue], stats.total > 0 {
                                        LabeledContent(messenger.title, value: "\(stats.success) из \(stats.total)")
                                    }
                                }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.formattedDate)
                                Text(BroadcastChannel(rawValue: entry.platform)?.title ?? entry.platform)
                                    .foregroundStyle(.secondary)
                                Text("Отправлено \(entry.successCount) из \(entry.totalRecipients), ошибок: \(entry.failCount)")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Рассылка")
        .navigationBarBackButtonHidden(sending)
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog("Отправить сообщение?", isPresented: $confirmingSend, titleVisibility: .visible) {
            Button("Отправить", action: send).disabled(!canSend)
        } message: {
            Text("\(channel.title) · \(recipients) получателей. Отправку сообщения нельзя отменить.")
        }
        .alert("Разрешить повторную отправку?", isPresented: $confirmingRetry) {
            Button("Оставить заблокированной", role: .cancel) {}
            Button("Разрешить") { uncertain = false }
        } message: {
            Text("Проверьте историю рассылок. Если сервер уже отправил сообщение, повтор создаст дубликаты.")
        }
    }

    private func load() async {
        loading = true
        loadError = nil
        defer { loading = false }
        do {
            let response = try await session.authenticated { api, token in try await api.broadcastOverview(token: token) }
            try Task.checkCancellation()
            overview = response
        } catch {
            guard !Task.isCancelled else { return }
            loadError = error.localizedDescription
        }
    }

    private func send() {
        guard canSend else { return }
        let draft = BroadcastDraft(text: message, platform: channel, includeBookingButton: includesBooking)
        sending = true
        sendError = nil
        result = nil
        Task {
            defer { sending = false }
            do {
                result = try await session.authenticated { api, token in try await api.sendBroadcast(draft, token: token) }
                text = ""
            } catch {
                if case CRMError.http(let status, _) = error, (400..<500).contains(status) {
                    sendError = error.localizedDescription
                } else {
                    uncertain = true
                    sendError = "Сервер мог начать отправку. Сверьте историю рассылок перед повтором. \(error.localizedDescription)"
                }
            }
            await load()
        }
    }
}
