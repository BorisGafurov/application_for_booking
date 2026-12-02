import SwiftUI

struct ExpenseEditor: View {
    let session: MasterSession
    let expense: ExpenseRecord?
    let categories: [String]
    let onSave: (ExpenseRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var category: String
    @State private var amount: String
    @State private var date: Date
    @State private var description: String
    @State private var saving = false
    @State private var error: String?

    init(session: MasterSession, expense: ExpenseRecord?, month: Date, categories: [String],
         onSave: @escaping (ExpenseRecord) -> Void) {
        self.session = session
        self.expense = expense
        self.categories = categories
        self.onSave = onSave
        let now = Date()
        _category = State(initialValue: expense?.category ?? categories.first ?? "")
        _amount = State(initialValue: expense.map { NSDecimalNumber(decimal: $0.amount).stringValue } ?? "")
        _date = State(initialValue: expense.flatMap { SalonDate.date($0.expenseDate) }
                      ?? (SalonDate.calendar.isDate(now, equalTo: month, toGranularity: .month) ? now : month))
        _description = State(initialValue: expense?.description ?? "")
    }

    private var validAmount: Decimal? {
        let maximum = Decimal(99_999_999) + Decimal(99) / 100
        guard let amount = ReportFormat.parseAmount(amount), amount > 0, amount <= maximum else { return nil }
        return amount
    }

    private var trimmedCategory: String { category.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Расход") {
                    TextField("Категория", text: $category)
                    Menu("Выбрать категорию") {
                        ForEach(categories, id: \.self) { name in Button(name) { category = name } }
                    }
                    TextField("Сумма в рублях", text: $amount).keyboardType(.decimalPad)
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                    TextField("Описание", text: $description, axis: .vertical)
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .environment(\.calendar, SalonDate.calendar)
            .environment(\.timeZone, SalonDate.timeZone)
            .disabled(saving)
            .navigationTitle(expense == nil ? "Добавить расход" : "Изменить расход")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена", role: .cancel) { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save).disabled(saving || validAmount == nil || trimmedCategory.isEmpty)
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard !saving, let validAmount, !trimmedCategory.isEmpty else { return }
        let changes = ExpenseWrite(id: expense?.id, category: trimmedCategory, amount: validAmount,
                                   description: description, expenseDate: SalonDate.key(date))
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                let saved = try await session.authenticated { api, token in try await api.saveExpense(changes, token: token) }
                onSave(saved)
                dismiss()
            } catch let error as URLError where expense == nil {
                self.error = "Результат сохранения неизвестен. Проверьте журнал перед повтором. \(error.localizedDescription)"
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct SmsAeroEditor: View {
    let session: MasterSession
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var key = ""
    @State private var sign: String
    @State private var saving = false
    @State private var error: String?

    init(session: MasterSession, sign: String, onSave: @escaping () -> Void) {
        self.session = session
        self.onSave = onSave
        _sign = State(initialValue: sign)
    }

    private var canSave: Bool {
        !saving && email.contains("@") && !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Подключение") {
                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API-ключ", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Подпись", text: $sign)
                    Link("Настройки API в SMS Aero", destination: URL(string: "https://smsaero.ru/cabinet/settings/api/")!)
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .disabled(saving)
            .navigationTitle("Настройки SMS Aero")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена", role: .cancel) { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save).disabled(!canSave)
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard canSave else { return }
        let settings = SmsAeroSettings(email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                                       apiKey: key.trimmingCharacters(in: .whitespacesAndNewlines), sign: sign)
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await session.authenticated { api, token in try await api.saveSmsAero(settings, token: token) }
                key = ""
                onSave()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
