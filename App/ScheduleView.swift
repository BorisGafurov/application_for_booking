import SwiftUI
import UIKit

struct ScheduleView: View {
    let session: MasterSession
    @State private var selectedDate = Date()
    @State private var recentDays = RecentWorkdays()
    @State private var failure: DayFailure?
    @State private var latestRequest: UUID?
    @State private var confirmsSignOut = false
    @State private var sheet: Sheet?

    private enum Sheet: String, Identifiable {
        case month, create, schedule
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
            List {
                Section {
                    DatePicker("Дата", selection: $selectedDate, displayedComponents: .date)
                        .environment(\.calendar, SalonDate.calendar)
                        .environment(\.timeZone, SalonDate.timeZone)
                    HStack {
                        dayButton(-1, label: "Предыдущий день", icon: "chevron.left")
                        Spacer()
                        Button("Сегодня") { selectedDate = Date() }
                        Spacer()
                        dayButton(1, label: "Следующий день", icon: "chevron.right")
                    }
                    .buttonStyle(.borderless)
                    Button("Календарь месяца", systemImage: "calendar") { sheet = .month }
                }

                if let failure, failure.key == dateKey {
                    Section {
                        Text(failure.message)
                            .foregroundStyle(.secondary)
                        Button("Повторить") {
                            Task { await load(dateKey) }
                        }
                    }
                }

                Section("Выбранный день") {
                    if let workday {
                        LabeledContent("Записей", value: workday.appointments.count.formatted())
                        LabeledContent("Выручка по записям", value: ReportFormat.money(workday.projectedRevenue))
                    } else {
                        LabeledContent("Записей", value: "—")
                        LabeledContent("Выручка по записям", value: "—")
                    }
                }
                Section("График") {
                    if let workday {
                        if workday.schedule.isWorking {
                            Label(
                                "\(workday.schedule.startTime)–\(workday.schedule.endTime)",
                                systemImage: "clock"
                            )
                        } else {
                            Label("Выходной", systemImage: "moon")
                        }
                        Button("Изменить график", systemImage: "clock.badge.checkmark") { sheet = .schedule }
                        NavigationLink {
                            DayTimelineView(session: session, date: selectedDate, workday: workday, onUpdate: acceptTimelineDay)
                        } label: {
                            Label("Временная сетка", systemImage: "calendar.day.timeline.left")
                        }
                    } else {
                        Label("Часы работы недоступны", systemImage: "clock").foregroundStyle(.secondary)
                    }
                }
                Section("Записи") {
                    if let workday {
                        if workday.appointments.isEmpty {
                            Text("На этот день записей нет")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(workday.appointments) { appointment in
                            NavigationLink {
                                AppointmentDetailView(session: session, appointment: appointment, onUpdate: reload)
                            } label: {
                                appointmentRow(appointment)
                            }
                        }
                    } else if failure?.key != dateKey {
                        ProgressView("Загружаем расписание…")
                    }
                }
            }
            .navigationTitle("Расписание")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Новая запись", systemImage: "plus") { sheet = .create }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Кабинет", systemImage: "person.crop.circle") {
                        Button("Заблокировать", systemImage: "lock") { session.lock() }
                        Button("Выйти", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            confirmsSignOut = true
                        }
                    }
                }
            }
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
            .refreshable { await load(dateKey) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                recentDays.keepOnly(dateKey)
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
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

    private func dayButton(_ offset: Int, label: String, icon: String) -> some View {
        Button {
            if let date = SalonDate.calendar.date(byAdding: .day, value: offset, to: selectedDate) {
                selectedDate = date
            }
        } label: {
            Image(systemName: icon)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(label)
    }

    private func appointmentRow(_ appointment: Appointment) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(appointment.time)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(.tint)
            Text(appointment.clientName)
                .font(.headline)
            Text(appointment.serviceNames)
            Text(appointment.statusName)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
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
