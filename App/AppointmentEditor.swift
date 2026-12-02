import SwiftUI

struct AppointmentEditor: View {
    let session: MasterSession
    let original: Appointment?
    let onSave: (Appointment) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var time: Date
    @State private var name: String
    @State private var phone: String
    @State private var notes: String
    @State private var serviceID: String
    @State private var duration: Int
    @State private var pricing: AppointmentPricing
    @State private var priceInput = ""
    @State private var saving = false
    @State private var error: String?
    @State private var showsClientPicker = false

    init(session: MasterSession, original: Appointment? = nil, day: Date, startTime: String = "10:00",
         onSave: @escaping (Appointment) -> Void) {
        self.session = session
        self.original = original
        self.onSave = onSave
        let date = original.flatMap { SalonDate.date($0.date) } ?? day
        let service = SalonService.catalog.first { $0.name == original?.serviceNames }
        _date = State(initialValue: date)
        _time = State(initialValue: SalonDate.time(original?.time ?? startTime, on: date) ?? date)
        _name = State(initialValue: original?.clientName ?? "")
        _phone = State(initialValue: original?.phone ?? "")
        _notes = State(initialValue: original?.notes ?? "")
        _serviceID = State(initialValue: service?.id ?? (original == nil ? SalonService.catalog[0].id : ""))
        _duration = State(initialValue: original?.durationMin ?? SalonService.catalog[0].minutes)
        _pricing = State(initialValue: original == nil ? .standard : .original)
    }

    private var service: SalonService? { SalonService.catalog.first { $0.id == serviceID } }
    private var basePrice: Decimal {
        if let original, service == nil || service?.name == original.serviceNames {
            return original.originalPrice ?? original.totalPrice
        }
        return service?.price ?? 0
    }

    private var changedPrice: AppointmentPrice? {
        pricing.calculate(base: basePrice, input: parsedPrice ?? 0)
    }

    private var parsedPrice: Decimal? {
        let value = priceInput.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard value.wholeMatch(of: /[0-9]+(?:\.[0-9]{1,2})?/) != nil else { return nil }
        return Decimal(string: value, locale: Locale(identifier: "en_US_POSIX"))
    }

    private var usesPriceInput: Bool {
        pricing == .percent || pricing == .rubles || pricing == .custom
    }

    private var canSave: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !saving,
              !usesPriceInput || parsedPrice != nil else { return false }
        return phone == original?.phone || (10...11).contains(phone.filter(\.isNumber).count)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Клиент") {
                    TextField("Имя", text: $name)
                        .textContentType(.name)
                    TextField("Телефон", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    Button("Выбрать клиента", systemImage: "person.crop.circle") { showsClientPicker = true }
                }
                Section("Время визита") {
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                    DatePicker("Начало", selection: $time, displayedComponents: .hourAndMinute)
                    Stepper("Длительность: \(duration) мин", value: $duration, in: 15...480, step: 15)
                }
                Section("Услуга и оплата") {
                    Picker("Услуга", selection: $serviceID) {
                        if let original, !SalonService.catalog.contains(where: { $0.name == original.serviceNames }) {
                            Text(original.serviceNames).tag("")
                        }
                        ForEach(SalonService.catalog) { Text($0.name).tag($0.id) }
                    }
                    .onChange(of: serviceID) {
                        if let service {
                            duration = service.minutes
                            pricing = service.name == original?.serviceNames ? .original : .standard
                            priceInput = ""
                        }
                    }
                    Picker("Стоимость", selection: $pricing) {
                        ForEach(AppointmentPricing.allCases.filter { option in
                            option != .original || (original != nil && (service == nil || service?.name == original?.serviceNames))
                        }) {
                            Text($0.title).tag($0)
                        }
                    }
                    if usesPriceInput {
                        TextField(pricing == .percent ? "Процент" : "Сумма в рублях", text: $priceInput)
                            .keyboardType(.decimalPad)
                    }
                    LabeledContent("Итого", value: (changedPrice?.total ?? original?.totalPrice ?? basePrice)
                        .formatted(.currency(code: "RUB")))
                }
                Section("Заметка") {
                    TextField("Заметка", text: $notes, axis: .vertical)
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .environment(\.calendar, SalonDate.calendar)
            .environment(\.timeZone, SalonDate.timeZone)
            .disabled(saving)
            .navigationTitle(original == nil ? "Новая запись" : "Редактирование")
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
        .sheet(isPresented: $showsClientPicker) {
            ClientsView(session: session, search: phone.isEmpty ? name : phone) { client in
                name = client.name
                phone = client.phone
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard canSave else { return }
        let dayKey = SalonDate.key(date)
        if original == nil && dayKey < SalonDate.key(Date()) {
            error = "Нельзя создать запись в прошлом."
            return
        }

        let changes = AppointmentWrite(
            id: original?.id,
            date: dayKey == original?.date ? nil : dayKey,
            time: SalonDate.timeKey(time) == original?.time ? nil : SalonDate.timeKey(time),
            clientName: name == original?.clientName ? nil : name,
            phone: phone == original?.phone ? nil : phone,
            serviceNames: service?.name == original?.serviceNames ? nil : service?.name,
            durationMin: duration == original?.durationMin ? nil : duration,
            notes: notes == (original?.notes ?? "") && original != nil
                ? nil : (original == nil && notes.isEmpty ? "Запись мастера" : notes),
            platform: original == nil ? "manual" : nil,
            price: changedPrice
        )
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                var saved = try await session.authenticated { api, token in
                    try await api.saveAppointment(changes, token: token)
                }
                if let original {
                    saved.clientConfirmed = original.clientConfirmed
                    if saved.date == original.date, saved.time == original.time {
                        saved.reminderSent = original.reminderSent
                        saved.reminderChannels = original.reminderChannels
                    }
                }
                onSave(saved)
                dismiss()
            } catch let error as URLError where original == nil {
                self.error = "Результат сохранения неизвестен. Проверьте расписание перед повтором. \(error.localizedDescription)"
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
