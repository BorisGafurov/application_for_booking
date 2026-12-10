import SwiftUI
import UIKit

struct ScheduleView: View {
    let session: MasterSession
    let push: MasterPush
    @State private var selectedDate = Date()
    @State private var section: CabinetSection = .schedule
    @State private var pendingCount: Int?
    @State private var clientCount: Int?
    @State private var recentDays = RecentWorkdays()
    @State private var failure: DayFailure?
    @State private var latestRequest: UUID?
    @State private var confirmsSignOut = false
    @State private var sheet: Sheet?

    private enum Sheet: String, Identifiable {
        case month, create, schedule, notifications
        var id: Self { self }
    }

    private struct DayFailure {
        let key: String
        let message: String
    }

    var body: some View {
        let dateKey = SalonDate.key(selectedDate)
        let workday = recentDays[dateKey]

        NavigationStack {
            VStack(spacing: 0) {
                CabinetSiteHeader(notificationAction: push.available ? { sheet = .notifications } : nil)
                if section == .schedule {
                    GeometryReader { proxy in
                        ScrollView {
                            VStack(spacing: 14) {
                                overview(workday)
                                schedule(workday, dateKey: dateKey, timelineHeight: max(390, proxy.size.height - 206))
                            }
                            .padding(.horizontal, 12)
                            .padding(.bottom, 16)
                        }
                        .scrollIndicators(.hidden)
                        .refreshable { await load(dateKey) }
                    }
                } else {
                    sectionContent(overview(workday))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(SrezStyle.canvas.ignoresSafeArea())
            .confirmationDialog("Выйти из кабинета?", isPresented: $confirmsSignOut) {
                Button("Выйти", role: .destructive) { session.signOut() }
            }
            .alert("Сессия", isPresented: Binding(
                get: { session.message != nil },
                set: { if !$0 { session.message = nil } }
            )) {
                Button("ОК") { session.message = nil }
            } message: {
                Text(session.message ?? "")
            }
            .task(id: dateKey) { await load(dateKey) }
            .task { await loadSummary() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                recentDays.keepOnly(dateKey)
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .notifications:
                    MasterPushSettings(push: push, session: session)
                case .month:
                    MonthCalendarView(session: session, selected: selectedDate) { selectedDate = $0 }
                case .create:
                    AppointmentEditor(session: session, day: selectedDate,
                                      startTime: workday?.schedule.startTime ?? "10:00") { saved in
                        if let date = SalonDate.date(saved.date), SalonDate.key(selectedDate) != saved.date {
                            selectedDate = date
                        } else {
                            reload()
                        }
                    }
                case .schedule:
                    if let workday {
                        WorkScheduleEditor(session: session, day: selectedDate, schedule: workday.schedule, onSave: reload)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func sectionContent(_ overview: CabinetOverview) -> some View {
        switch section {
        case .schedule: EmptyView()
        case .clients:
            ClientsView(session: session, overview: overview, onCount: { clientCount = $0 })
        case .broadcast: BroadcastView(session: session, cabinetOverview: overview)
        case .reviews: ReviewsView(session: session, cabinetOverview: overview)
        case .statistics: TrafficReportView(session: session, cabinetOverview: overview)
        case .expenses: ExpenseReportView(session: session, cabinetOverview: overview)
        case .status: BotStatusView(session: session, cabinetOverview: overview)
        }
    }

    private func overview(_ workday: Workday?) -> CabinetOverview {
        let dashboard = CabinetDashboard(workday: workday, pending: pendingCount, clients: clientCount, lock: session.lock,
                         logOut: { confirmsSignOut = true }, refresh: {
            reload()
            Task { await loadSummary() }
        }, create: {
            section = .schedule
            sheet = .create
        })
        return CabinetOverview(dashboard: dashboard, section: $section, clientCount: clientCount)
    }

    private func schedule(_ workday: Workday?, dateKey: String, timelineHeight: CGFloat) -> some View {
        VStack(spacing: 10) {
            CabinetDayStrip(selected: $selectedDate)
            HStack(spacing: 6) {
                Button("Сегодня", systemImage: "arrow.counterclockwise") { selectedDate = Date() }
                    .disabled(SalonDate.calendar.isDateInToday(selectedDate))
                Button("Календарь", systemImage: "calendar") { sheet = .month }
                    .accessibilityLabel("Открыть календарь на месяц")
                Button {
                    if workday != nil {
                        sheet = .schedule
                    } else {
                        reload()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "clock").foregroundStyle(SrezStyle.accent)
                        Text(workday.map { day in
                            day.schedule.isWorking ? "\(day.schedule.startTime)–\(day.schedule.endTime)" : "Выходной"
                        } ?? "Загрузка…")
                        Spacer(minLength: 0)
                        if let workday {
                            Text(workday.schedule.isWorking ? "РАБ." : "ВЫХ.")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(workday.schedule.isWorking ? SrezStyle.positive : SrezStyle.danger)
                        }
                    }
                    .lineLimit(1)
                }
                .accessibilityLabel("Настроить часы работы на этот день")
            }
            .lineLimit(1)
            .padding(.leading, CabinetDayStrip.dateInset)
            .buttonStyle(SrezButtonStyle())

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    primaryStatuses
                    status("Отменена", color: SrezStyle.danger)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) { primaryStatuses }
                    status("Отменена", color: SrezStyle.danger)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let failure, failure.key == dateKey {
                HStack {
                    Label(failure.message, systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(SrezStyle.danger)
                    Spacer()
                    Button("Повторить", action: reload).buttonStyle(SrezButtonStyle())
                }
                .padding(8)
                .srezPanel(border: SrezStyle.danger)
            }

            if let workday {
                DayTimelineView(session: session, date: selectedDate, workday: workday, embedded: true, onUpdate: acceptTimelineDay)
                    .id(dateKey)
                    .frame(height: timelineHeight)
                    .srezPanel(fill: SrezStyle.canvas, lineWidth: 2)
                    .clipShape(.rect(cornerRadius: 16))
            } else if failure?.key != dateKey {
                ProgressView("Загружаем расписание…")
                    .frame(maxWidth: .infinity, minHeight: 130)
                    .srezPanel(fill: SrezStyle.canvas, lineWidth: 2)
            }
        }
    }

    @ViewBuilder
    private var primaryStatuses: some View {
        status("Ожидает", color: .orange)
        status("Подтверждена", color: .cyan)
        status("Завершена", color: SrezStyle.positive)
    }

    private func status(_ title: String, color: Color) -> some View {
        Label {
            Text(title.uppercased()).font(.system(size: 10, weight: .bold)).lineLimit(1)
        } icon: {
            Circle().fill(color).frame(width: 6, height: 6)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .srezPanel(radius: 12, border: SrezStyle.oliveBorder.opacity(0.6))
    }

    private func loadSummary() async {
        async let pending = try? session.authenticated { api, token in try await api.appointmentDigest(token: token).pending }
        async let clients = try? session.authenticated { api, token in try await api.clients(token: token).count }
        let counts = await (pending, clients)
        guard !Task.isCancelled else { return }
        pendingCount = counts.0 ?? pendingCount
        clientCount = counts.1 ?? clientCount
    }

    private func load(_ key: String) async {
        guard SalonDate.key(selectedDate) == key else { return }
        let request = UUID()
        latestRequest = request
        failure = nil
        do {
            let result = try await session.loadDay(key)
            try Task.checkCancellation()
            guard latestRequest == request, SalonDate.key(selectedDate) == key else { return }
            if recentDays[key] != result { recentDays.store(result) }
        } catch {
            guard !Task.isCancelled, latestRequest == request, SalonDate.key(selectedDate) == key else { return }
            failure = DayFailure(key: key, message: error.localizedDescription)
        }
    }

    private func reload() {
        let key = SalonDate.key(selectedDate)
        Task { await load(key) }
    }

    private func acceptTimelineDay(_ newDay: Workday) {
        guard SalonDate.key(selectedDate) == newDay.date else { return }
        latestRequest = nil
        failure = nil
        if recentDays[newDay.date] != newDay { recentDays.store(newDay) }
    }
}
