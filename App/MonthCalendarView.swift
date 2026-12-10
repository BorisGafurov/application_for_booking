import SwiftUI

struct MonthCalendarView: View {
    let session: MasterSession
    let selected: Date
    let onSelect: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var month: Date
    @State private var overrides: [String: WorkSchedule] = [:]
    @State private var defaultWorkingWeekdays: [Int] = [2, 6]
    @State private var loadedMonth: String?
    @State private var digest: AppointmentDigest?
    @State private var scheduleError: String?
    @State private var countError: String?
    @State private var scheduleRetry = 0
    @State private var countRetry = 0

    init(session: MasterSession, selected: Date, onSelect: @escaping (Date) -> Void) {
        self.session = session
        self.selected = selected
        self.onSelect = onSelect
        _month = State(initialValue: SalonDate.calendar.dateInterval(of: .month, for: selected)?.start ?? selected)
    }

    private var monthKey: String { String(SalonDate.key(month).prefix(7)) }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        VStack(spacing: 0) {
            SrezSheetHeader(title: "Календарь на месяц", icon: "calendar",
                            subtitle: "Выберите день для перехода к расписанию", dismiss: { dismiss() })
            ScrollView {
                VStack(spacing: 12) {
                    HStack {
                        monthButton(-1, icon: "chevron.left", label: "Предыдущий месяц")
                        Spacer(minLength: 0)
                        VStack(spacing: 3) {
                            Text(month.formatted(Date.FormatStyle(timeZone: SalonDate.timeZone).month(.wide).year()).uppercased())
                                .font(.system(size: 14, weight: .heavy))
                            if !SalonDate.calendar.isDate(month, equalTo: Date(), toGranularity: .month) {
                                Button("Сегодня", systemImage: "calendar.badge.clock") {
                                    month = SalonDate.calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
                                }
                                .font(.caption2.bold())
                                .foregroundStyle(SrezStyle.accent)
                            }
                        }
                        Spacer(minLength: 0)
                        monthButton(1, icon: "chevron.right", label: "Следующий месяц")
                    }
                    .padding(8)
                    .srezPanel(fill: SrezStyle.raised)
                    daysGrid
                    HStack(spacing: 12) {
                        legend("Рабочий день", color: SrezStyle.positive)
                        legend("Выходной", color: SrezStyle.danger)
                        legend("Записи", color: SrezStyle.accent)
                    }
                    .frame(maxWidth: .infinity)
                    if let digest {
                        LabeledContent("Ожидают ответа", value: digest.pending.formatted())
                            .font(.footnote)
                    }
                    if loadedMonth != monthKey && scheduleError == nil {
                        ProgressView("Загружаем график…")
                    }
                    if digest == nil && countError == nil {
                        ProgressView("Загружаем количество записей…")
                    }
                    if let scheduleError {
                        retryButton(scheduleError) { scheduleRetry += 1 }
                    }
                    if let countError {
                        retryButton(countError) { countRetry += 1 }
                    }
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
        }
        .presentationBackground(SrezStyle.card)
        .background(SrezStyle.card)
        .task(id: "\(monthKey)/\(scheduleRetry)") { await loadSchedule(monthKey) }
        .task(id: countRetry) { await loadCounts() }
    }

    private func legend(_ title: String, color: Color) -> some View {
        Label {
            Text(title).font(.caption2.weight(.semibold))
        } icon: {
            Circle().fill(color).frame(width: 6, height: 6)
        }
    }

    private var daysGrid: some View {
        let calendar = SalonDate.calendar
        let weekday = calendar.component(.weekday, from: month)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let days = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        return LazyVGrid(columns: columns, spacing: 5) {
            ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) { name in
                Text(name).font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            ForEach(0..<leading, id: \.self) { _ in Color.clear }
            ForEach(0..<days, id: \.self) { offset in
                if let date = calendar.date(byAdding: .day, value: offset, to: month) {
                    dayButton(date, dayNumber: offset + 1)
                }
            }
        }
    }

    private func dayButton(_ date: Date, dayNumber: Int) -> some View {
        let key = SalonDate.key(date)
        let working = isWorking(date, key: key)
        let count = digest?.countsByDate[key, default: 0]
        let highlighted = SalonDate.calendar.isDate(date, inSameDayAs: selected)
        let today = SalonDate.calendar.isDateInToday(date)
        let dayColor = working.map { $0 ? SrezStyle.positive : SrezStyle.danger } ?? SrezStyle.border
        return Button {
            select(date)
        } label: {
            VStack(spacing: 2) {
                Text(dayNumber, format: .number).font(.system(size: 14, weight: .bold).monospacedDigit())
                if let count, count != 0 {
                    Text(count, format: .number).font(.caption2.monospacedDigit().bold())
                        .padding(.horizontal, 4)
                        .background(SrezStyle.accent.opacity(0.16), in: Capsule())
                } else {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 4))
                        .foregroundStyle(today ? SrezStyle.accent : dayColor)
                        .opacity(working != nil || today ? 1 : 0)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(highlighted ? SrezStyle.accent : SrezStyle.ink)
            .srezPanel(radius: 11,
                       fill: highlighted ? SrezStyle.accent.opacity(0.15) : dayColor.opacity(0.09),
                       border: highlighted ? SrezStyle.accent : dayColor.opacity(0.4),
                       lineWidth: highlighted ? 2 : 1)
        }
        .buttonStyle(SrezPressStyle())
        .accessibilityLabel(date.formatted(Date.FormatStyle(timeZone: SalonDate.timeZone).day().month()))
        .accessibilityValue(accessibilityValue(working: working, count: count))
        .accessibilityAddTraits(highlighted ? .isSelected : [])
    }

    private func isWorking(_ date: Date, key: String) -> Bool? {
        guard loadedMonth == monthKey else { return nil }
        let weekday = SalonDate.calendar.component(.weekday, from: date)
        // Calendar uses 1 = Sunday; the server sends ISO days (1 = Monday).
        let isoWeekday = weekday == 1 ? 7 : weekday - 1
        return overrides[key]?.isWorking ?? defaultWorkingWeekdays.contains(isoWeekday)
    }

    private func accessibilityValue(working: Bool?, count: Int?) -> String {
        var description: [String] = []
        if let working { description.append(working ? "Рабочий день" : "Выходной") }
        if let count { description.append("Записей: \(count)") }
        return description.joined(separator: ", ")
    }

    private func monthButton(_ offset: Int, icon: String, label: String) -> some View {
        Button {
            if let next = SalonDate.calendar.date(byAdding: .month, value: offset, to: month) { month = next }
        } label: {
            Image(systemName: icon).frame(minWidth: 24, minHeight: 36)
        }
        .buttonStyle(SrezButtonStyle())
        .accessibilityLabel(label)
    }

    private func retryButton(_ message: String, action: @escaping () -> Void) -> some View {
        VStack {
            Text(message).foregroundStyle(.secondary)
            Button("Повторить", action: action)
        }
    }

    private func select(_ date: Date) {
        onSelect(date)
        dismiss()
    }

    private func loadSchedule(_ key: String) async {
        scheduleError = nil
        loadedMonth = nil
        do {
            let result = try await session.authenticated { api, token in
                try await api.monthSchedule(key, token: token)
            }
            try Task.checkCancellation()
            guard monthKey == key else { return }
            overrides = result.overrides
            if let days = result.defaultWorkingWeekdays, !days.isEmpty {
                defaultWorkingWeekdays = days
            }
            loadedMonth = key
        } catch {
            guard !Task.isCancelled, monthKey == key else { return }
            scheduleError = error.localizedDescription
        }
    }

    private func loadCounts() async {
        countError = nil
        do {
            let result = try await session.authenticated { api, token in
                try await api.appointmentDigest(token: token)
            }
            try Task.checkCancellation()
            digest = result
        } catch {
            guard !Task.isCancelled else { return }
            countError = error.localizedDescription
        }
    }
}
