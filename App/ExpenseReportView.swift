import SwiftUI

struct ExpenseReportView: View {
    let session: MasterSession

    @State private var month = SalonDate.calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var report: ExpenseReport?
    @State private var loading = true
    @State private var latestRequest: UUID?
    @State private var showingSmsSettings = false
    @State private var editor: Editor?
    @State private var deleting: ExpenseRecord?
    @State private var removing = false
    @State private var loadError: String?
    @State private var operationError: String?

    private struct Editor: Identifiable {
        let record: ExpenseRecord?
        var id: String { record?.id.queryValue ?? "new" }
    }

    private var monthKey: String { String(SalonDate.key(month).prefix(7)) }
    private var activeReport: ExpenseReport? { report?.month == monthKey ? report : nil }

    var body: some View {
        List {
            Section {
                HStack {
                    monthButton(-1, icon: "chevron.left", label: "Предыдущий месяц")
                    Spacer()
                    Text(month.formatted(Date.FormatStyle(timeZone: SalonDate.timeZone).month(.wide).year()))
                        .font(.headline)
                    Spacer()
                    monthButton(1, icon: "chevron.right", label: "Следующий месяц")
                }
                Button("Текущий месяц") {
                    month = SalonDate.calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
                }
            }
            if let report = activeReport {
                summarySection(report.summary)
                smsSection(report.smsAero)
                categorySection(report)
                recordsSection(report.expenses)
            }
            if loading {
                Section { ProgressView("Загружаем расходы…") }
            }
            if let loadError {
                Section {
                    Text(loadError).foregroundStyle(.secondary)
                    Button("Повторить", action: reload)
                }
            }
            if let operationError {
                Section { Text(operationError).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Расходы")
        .toolbar {
            Button("Добавить расход", systemImage: "plus") { editor = Editor(record: nil) }
                .disabled(removing || activeReport == nil)
        }
        .task(id: monthKey) { await load(monthKey) }
        .refreshable { await load(monthKey) }
        .sheet(item: $editor) { item in
            if let report = activeReport {
                ExpenseEditor(session: session, expense: item.record, month: month, categories: report.predefinedCategories) {
                    saved in
                    let target = String(saved.expenseDate.prefix(7))
                    if target != monthKey, let date = SalonDate.date(saved.expenseDate),
                       let newMonth = SalonDate.calendar.dateInterval(of: .month, for: date)?.start {
                        month = newMonth
                    } else {
                        reload()
                    }
                }
            }
        }
        .sheet(isPresented: $showingSmsSettings) {
            SmsAeroEditor(session: session, sign: activeReport?.smsAero.sign ?? "SMS Aero", onSave: reload)
        }
        .confirmationDialog("Удалить расход?", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { item in
            Button("Удалить", role: .destructive) { remove(item) }
        }
    }

    private func summarySection(_ summary: ExpenseReport.Summary) -> some View {
        Section("За месяц") {
            LabeledContent("Выручка", value: ReportFormat.money(summary.revenue))
            LabeledContent("Подтверждённых и завершённых визитов", value: summary.appointmentCount.formatted())
            LabeledContent("Расходы вручную", value: ReportFormat.money(summary.manualExpenses))
            LabeledContent("Расходы на СМС", value: ReportFormat.money(summary.smsExpenses))
            LabeledContent("Общие расходы", value: ReportFormat.money(summary.totalExpenses))
            LabeledContent("Чистая прибыль", value: ReportFormat.money(summary.netProfit))
            LabeledContent("Маржинальность", value: summary.profitMargin.map { ReportFormat.percent(Double($0)) } ?? "—")
        }
    }

    private func smsSection(_ sms: SmsAeroBalance) -> some View {
        Section {
            LabeledContent("Статус", value: sms.statusTitle)
            LabeledContent("Баланс", value: ReportFormat.money(sms.balance))
            LabeledContent("СМС за месяц", value: sms.monthlyMessageCount?.formatted() ?? "—")
            LabeledContent("Стоимость за месяц", value: ReportFormat.money(sms.monthlyCost))
            if let sign = sms.sign, !sign.isEmpty {
                LabeledContent("Подпись", value: sign)
            }
            if let email = sms.emailMasked, !email.isEmpty {
                LabeledContent("Аккаунт", value: email)
            }
            if let error = sms.error, !error.isEmpty {
                Text(error).foregroundStyle(.secondary)
            }
            Button("Обновить баланс", systemImage: "arrow.clockwise", action: reload).disabled(loading)
            Button(sms.configured ? "Изменить подключение" : "Настроить подключение", systemImage: "gearshape") {
                showingSmsSettings = true
            }
            Link("Пополнить баланс SMS Aero", destination: URL(string: "https://smsaero.ru/cabinet/pay/")!)
        } header: {
            Text("SMS Aero")
        }
    }

    private func categorySection(_ report: ExpenseReport) -> some View {
        let ordered = report.predefinedCategories +
            report.categoriesSummary.keys.filter { !report.predefinedCategories.contains($0) }.sorted()
        return Section("По категориям") {
            ForEach(ordered, id: \.self) { category in
                LabeledContent(category, value: ReportFormat.money(report.categoriesSummary[category] ?? 0))
            }
        }
    }

    private func recordsSection(_ expenses: [ExpenseRecord]) -> some View {
        Section("Журнал расходов") {
            if expenses.isEmpty { Text("Расходов за месяц нет").foregroundStyle(.secondary) }
            ForEach(expenses) { item in
                Button {
                    editor = Editor(record: item)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(item.category, value: ReportFormat.money(item.amount))
                        Text(item.expenseDate).font(.footnote).foregroundStyle(.secondary)
                        if !item.description.isEmpty {
                            Text(item.description).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .swipeActions(allowsFullSwipe: false) {
                    Button("Удалить", role: .destructive) { deleting = item }
                }
                .accessibilityAction(named: Text("Удалить расход")) { deleting = item }
                .disabled(removing)
            }
        }
    }

    private func monthButton(_ offset: Int, icon: String, label: String) -> some View {
        Button {
            if let updated = SalonDate.calendar.date(byAdding: .month, value: offset, to: month) { month = updated }
        } label: {
            Image(systemName: icon).frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }

    private func reload() {
        let key = monthKey
        Task { await load(key) }
    }

    private func load(_ key: String) async {
        guard monthKey == key else { return }
        let request = UUID()
        latestRequest = request
        loading = true
        loadError = nil
        defer { if latestRequest == request { loading = false } }
        do {
            let result = try await session.authenticated { api, token in try await api.expenseReport(month: key, token: token) }
            try Task.checkCancellation()
            guard latestRequest == request, monthKey == key else { return }
            report = result
        } catch {
            guard !Task.isCancelled, latestRequest == request, monthKey == key else { return }
            loadError = error.localizedDescription
        }
    }

    private func remove(_ item: ExpenseRecord) {
        guard !removing else { return }
        removing = true
        operationError = nil
        Task {
            defer { removing = false }
            do {
                try await session.authenticated { api, token in try await api.deleteExpense(item.id, token: token) }
                await load(monthKey)
            } catch {
                operationError = error.localizedDescription
            }
        }
    }
}
