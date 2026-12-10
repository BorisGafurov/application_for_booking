import SwiftUI

struct BroadcastView: View {
    let session: MasterSession
    let cabinetOverview: CabinetOverview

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
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                cabinetOverview
                audienceCards
                if let sendError {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(sendError).foregroundStyle(SrezStyle.danger)
                        if uncertain {
                            Button("Снять блокировку повторной отправки") { confirmingRetry = true }
                                .buttonStyle(SrezButtonStyle())
                        }
                    }
                    .padding(12)
                    .srezPanel(border: SrezStyle.danger)
                }
                if let result {
                    VStack(alignment: .leading, spacing: 8) {
                        heading("Последняя отправка", icon: "checkmark.circle")
                        LabeledContent("Получателей", value: result.totalRecipients.formatted())
                        LabeledContent("Отправлено", value: result.successCount.formatted())
                        LabeledContent("Ошибок", value: result.failCount.formatted())
                        ForEach(BroadcastChannel.messengers) { messenger in
                            if let stats = result.platformStats[messenger.rawValue], stats.total > 0 {
                                LabeledContent(messenger.title, value: "\(stats.success) из \(stats.total)")
                            }
                        }
                    }
                    .font(.footnote)
                    .padding(16)
                    .srezPanel(border: SrezStyle.positive)
                }
                composer
                preview
                history
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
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

    private var audienceCards: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(BroadcastChannel.allCases) { messenger in
                VStack(alignment: .leading, spacing: 4) {
                    heading(messenger == .all ? "Всего каналов" : messenger.title, icon: channelIcon(messenger))
                    Text(overview.map { $0.audience.count(for: messenger).formatted() } ?? "—")
                        .font(.system(size: 22, weight: .black).monospacedDigit())
                        .foregroundStyle(channelColor(messenger))
                    Text(messenger == .all ? "клиентов в ботах" : "получателей")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .srezPanel(lineWidth: 2)
            }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                heading("Новая рассылка клиентам", icon: "antenna.radiowaves.left.and.right")
                Button("Обновить данные", systemImage: "arrow.clockwise") { Task { await load() } }
                    .labelStyle(.iconOnly)
                    .buttonStyle(SrezButtonStyle())
                    .disabled(loading)
            }
            Divider()
            Text("КАНАЛ ОТПРАВКИ").font(.caption2.bold()).foregroundStyle(SrezStyle.olive)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                ForEach(BroadcastChannel.allCases) { item in
                    let count = overview?.audience.count(for: item) ?? 0
                    Button {
                        channel = item
                    } label: {
                        Label("\(item.title) (\(count))", systemImage: channelIcon(item))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SrezButtonStyle(primary: channel == item))
                    .accessibilityAddTraits(channel == item ? .isSelected : [])
                }
            }
            TextField("Текст сообщения", text: $text, axis: .vertical)
                .lineLimit(4...8)
                .padding(.vertical, 10)
                .srezField()
            Toggle("Добавить ссылку на запись", isOn: $includesBooking)
                .font(.footnote.weight(.semibold))
                .padding(10)
                .srezPanel(radius: 12, fill: SrezStyle.raised)
            Button {
                confirmingSend = true
            } label: {
                Label("Отправить рассылку (\(recipients) получателей)", systemImage: "paperplane")
                    .frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(SrezButtonStyle(primary: true))
            .disabled(!canSend)
            if sending { ProgressView("Отправляем сообщения…") }
        }
        .disabled(sending)
        .padding(16)
        .srezPanel(radius: 20, lineWidth: 2)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 9) {
            heading("Предпросмотр сообщения", icon: "sparkles")
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Label("Срез | Мужской Парикмахер", systemImage: "scissors.circle.fill").font(.caption.bold())
                Text(message.isEmpty ? "Здесь появится текст вашей рассылки..." : message)
                    .font(.caption)
                    .foregroundStyle(message.isEmpty ? SrezStyle.ink.opacity(0.45) : SrezStyle.ink)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
                if includesBooking {
                    Label("Записаться онлайн", systemImage: "scissors")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .srezPanel(radius: 12)
                }
            }
            .padding(12)
            .srezPanel(fill: SrezStyle.raised)
        }
        .padding(16)
        .srezPanel(radius: 20, lineWidth: 2)
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading("История рассылок", icon: "clock")
            Divider()
            if loading { ProgressView("Загружаем историю…") }
            if let loadError {
                Text(loadError).font(.footnote).foregroundStyle(SrezStyle.danger)
                Button("Повторить") { Task { await load() } }.buttonStyle(SrezButtonStyle())
            }
            if let overview {
                if overview.history.isEmpty { Text("История пока пуста").font(.footnote).foregroundStyle(.secondary) }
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
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.formattedDate).fontWeight(.semibold)
                            Text(BroadcastChannel(rawValue: entry.platform)?.title ?? entry.platform)
                            Text("Отправлено \(entry.successCount) из \(entry.totalRecipients), ошибок: \(entry.failCount)")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                    .padding(10)
                    .srezPanel(radius: 12, fill: SrezStyle.raised)
                }
            }
        }
        .padding(16)
        .srezPanel(radius: 20, lineWidth: 2)
    }

    private func heading(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(0.4)
            Spacer(minLength: 0)
            Image(systemName: icon).foregroundStyle(SrezStyle.accent)
        }
    }

    private func channelIcon(_ channel: BroadcastChannel) -> String {
        switch channel {
        case .all: "person.2"
        case .telegram: "paperplane.fill"
        case .vk: "v.circle.fill"
        case .max: "bubble.left.fill"
        }
    }

    private func channelColor(_ channel: BroadcastChannel) -> Color {
        switch channel {
        case .all: SrezStyle.ink
        case .telegram: SrezStyle.adaptive(0x00668C, 0x38BDF8)
        case .vk: SrezStyle.adaptive(0x005CA8, 0x60A5FA)
        case .max: SrezStyle.adaptive(0x6D309C, 0xC084FC)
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
