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
        SrezEditor(title: expense == nil ? "Внести расход" : "Изменить расход", icon: "rublesign.circle",
                   saving: saving, canSave: validAmount != nil && !trimmedCategory.isEmpty,
                   error: error, dismiss: { dismiss() }, save: save) {
            SrezEditorFields(title: "Расход") {
                TextField("Категория", text: $category).srezField()
                if !categories.isEmpty {
                    Menu("Выбрать категорию") {
                        ForEach(categories, id: \.self) { name in Button(name) { category = name } }
                    }
                    .srezField()
                }
                TextField("Сумма в рублях", text: $amount).keyboardType(.decimalPad).srezField()
                DatePicker("Дата", selection: $date, displayedComponents: .date).srezField()
                TextField("Описание", text: $description, axis: .vertical)
                    .lineLimit(2...5).padding(.vertical, 8).srezField()
            }
        }
        .environment(\.calendar, SalonDate.calendar)
        .environment(\.timeZone, SalonDate.timeZone)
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
        SrezEditor(title: "Настройки SMS Aero", icon: "bubble.left.and.text.bubble.right",
                   saving: saving, canSave: canSave, error: error, dismiss: { dismiss() }, save: save) {
            SrezEditorFields(title: "Подключение") {
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .srezField()
                SecureField("API-ключ", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .srezField()
                TextField("Подпись", text: $sign).srezField()
                Link("Настройки API в SMS Aero", destination: URL(string: "https://smsaero.ru/cabinet/settings/api/")!)
                    .buttonStyle(SrezButtonStyle())
            }
        }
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
