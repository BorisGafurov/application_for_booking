import SwiftUI

struct BotStatusView: View {
    let session: MasterSession
    let cabinetOverview: CabinetOverview

    @State private var audience: BroadcastAudience?
    @State private var checkedAt: Date?
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                cabinetOverview
                statusCard
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .task { await load() }
        .refreshable { await load() }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(SrezStyle.positive)
                    .frame(width: 40, height: 40)
                    .srezPanel(radius: 12, border: SrezStyle.positive)
                VStack(alignment: .leading, spacing: 4) {
                    Text("ЕДИНАЯ ЭКОСИСТЕМА ЗАПИСИ").font(.system(size: 15, weight: .heavy))
                    Text("Все каналы записи используют общую базу данных PostgreSQL")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            channel("Telegram Bot", detail: "@Gafuroff_bot + TMA", icon: "paperplane.fill", messenger: .telegram)
            channel("ВКонтакте Бот", detail: "Сообщество VK", icon: "v.circle.fill", messenger: .vk)
            channel("MAX Бот", detail: "Мессенджер MAX", icon: "bubble.left.fill", messenger: .max)
            channel("Сайт & Мини-Апп", detail: "Прямой веб-интерфейс", icon: "globe")
            if loading {
                ProgressView("Проверяем API…").font(.caption)
            } else if let error {
                Text(error).font(.caption).foregroundStyle(SrezStyle.danger)
                Button("Повторить проверку") { Task { await load() } }.buttonStyle(SrezButtonStyle())
            } else if let checkedAt {
                Text("API проверено в \(checkedAt.formatted(.dateTime.hour().minute()))")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .srezPanel(lineWidth: 2)
    }

    private func channel(_ title: String, detail: String, icon: String, messenger: BroadcastChannel? = nil) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(messenger == nil ? SrezStyle.accent : SrezStyle.olive)
                .frame(width: 31, height: 31)
                .srezPanel(radius: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption.bold())
                Text(detail).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let messenger, let audience {
                Text("Получателей: \(audience.count(for: messenger))").foregroundStyle(SrezStyle.olive)
            } else if messenger == nil, checkedAt != nil, error == nil {
                Text("API отвечает").foregroundStyle(SrezStyle.positive)
            }
        }
        .font(.caption2.bold())
        .padding(10)
        .srezPanel(fill: SrezStyle.raised)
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
