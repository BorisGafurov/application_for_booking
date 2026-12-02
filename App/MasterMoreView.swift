import SwiftUI

struct MasterMoreView: View {
    let session: MasterSession

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    ReviewsView(session: session)
                } label: {
                    Label("Отзывы", systemImage: "star.bubble")
                }
                NavigationLink {
                    BroadcastView(session: session)
                } label: {
                    Label("Рассылка", systemImage: "megaphone")
                }
                NavigationLink {
                    BotStatusView(session: session)
                } label: {
                    Label("Боты и статус", systemImage: "network")
                }
                NavigationLink {
                    TrafficReportView(session: session)
                } label: {
                    Label("Статистика", systemImage: "chart.xyaxis.line")
                }
                NavigationLink {
                    ExpenseReportView(session: session)
                } label: {
                    Label("Расходы", systemImage: "wallet.bifold")
                }
            }
            .navigationTitle("Ещё")
        }
    }
}

private struct BotStatusView: View {
    let session: MasterSession

    @State private var audience: BroadcastAudience?
    @State private var checkedAt: Date?
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        List {
            Section("Сайт и кабинет") {
                if loading {
                    ProgressView("Проверяем API…")
                } else if let error {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                    Button("Повторить проверку") { Task { await load() } }
                } else if let checkedAt {
                    Label("API кабинета отвечает", systemImage: "checkmark.circle")
                    LabeledContent("Проверено", value: checkedAt.formatted(.dateTime.hour().minute()))
                }
            }
            Section {
                ForEach(BroadcastChannel.messengers) { channel in
                    if let audience {
                        LabeledContent(channel.title, value: "Получателей: \(audience.count(for: channel))")
                    } else {
                        Text(channel.title)
                    }
                }
            } header: {
                Text("Каналы записи")
            } footer: {
                Text("Сайт и боты используют общую базу записей. Число получателей показывает аудиторию, доступность отдельных ботов сейчас не проверяется сервером.")
            }
        }
        .navigationTitle("Боты и статус")
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            let result = try await session.authenticated { api, token in try await api.broadcastOverview(token: token) }
            try Task.checkCancellation()
            audience = result.audience
            checkedAt = Date()
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}
