import SwiftUI

struct AppointmentDetailView: View {
    let session: MasterSession
    let onUpdate: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var appointment: Appointment
    @State private var showingEditor = false
    @State private var confirmsDelete = false
    @State private var confirmsCancel = false
    @State private var saving = false
    @State private var error: String?
    @State private var paymentResult: VisitPaymentResult?

    init(session: MasterSession, appointment: Appointment, onUpdate: @escaping () -> Void) {
        self.session = session
        self.onUpdate = onUpdate
        _appointment = State(initialValue: appointment)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SrezReportCard("Запись", icon: "calendar") {
                    LabeledContent("Клиент", value: appointment.clientName)
                    if !appointment.phone.isEmpty {
                        LabeledContent("Телефон", value: appointment.phone)
                    }
                    LabeledContent("Время", value: appointment.time)
                    LabeledContent("Длительность", value: "\(appointment.durationMin) мин")
                    LabeledContent("Услуги", value: appointment.serviceNames)
                    LabeledContent("Статус", value: appointment.statusName)
                    LabeledContent("Источник", value: Appointment.platformName(appointment.platform))
                    Menu("Изменить статус") {
                        ForEach(AppointmentStatus.allCases) { status in
                            if status.rawValue != appointment.status,
                               appointment.status != "cancelled" || status != .completed {
                                Button(status.title) {
                                    if status == .cancelled {
                                        confirmsCancel = true
                                    } else {
                                        updateStatus(status)
                                    }
                                }
                            }
                        }
                    }
                }

                SrezReportCard("Оплата", icon: "rublesign.circle") {
                    LabeledContent("Стоимость", value: appointment.totalPrice.formatted(.currency(code: "RUB")))
                    if let discount = appointment.discountAmount, discount > 0 {
                        if let original = appointment.originalPrice {
                            LabeledContent("До скидки", value: original.formatted(.currency(code: "RUB")))
                        }
                        LabeledContent("Скидка", value: discount.formatted(.currency(code: "RUB")))
                    }
                    LabeledContent("Оплата", value: appointment.paymentConfirmed == true ? "Подтверждена" : "Не подтверждена")
                    if let paidAt = appointment.paidAt.flatMap(SalonDate.timestamp) {
                        LabeledContent("Время оплаты", value: paidAt.formatted(
                            Date.FormatStyle(date: .abbreviated, time: .shortened, timeZone: SalonDate.timeZone)
                        ))
                    }
                    if appointment.status == "completed", appointment.paymentConfirmed != true {
                        Button("Подтвердить оплату", action: confirmPayment)
                    }
                    if let paymentResult, let link = paymentResult.reviewUrl {
                        if paymentResult.needsManualReviewLink {
                            Text("Отправьте клиенту ссылку на отзыв вручную.").foregroundStyle(.secondary)
                        }
                        ShareLink(item: link) { Label("Поделиться ссылкой на отзыв", systemImage: "square.and.arrow.up") }
                    }
                }

                SrezReportCard("Подтверждение визита", icon: "checkmark.circle") {
                    LabeledContent("Клиент", value: appointment.clientConfirmed == true ? "Подтвердил" : "Не подтвердил")
                    LabeledContent("Напоминание", value: appointment.reminderDescription)
                }

                if let notes = appointment.notes, !notes.isEmpty {
                    SrezReportCard("Заметка", icon: "bubble.left") {
                        Text(notes)
                    }
                }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(SrezStyle.danger)
                        .padding(10).srezPanel(border: SrezStyle.danger)
                }
                if saving {
                    ProgressView("Сохраняем…")
                }
                Button("Удалить запись", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    .buttonStyle(SrezButtonStyle())
            }
            .padding(12)
        }
        .scrollIndicators(.hidden)
        .background(SrezStyle.canvas)
        .disabled(saving)
        .navigationTitle("Карточка записи")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Изменить") { showingEditor = true }.disabled(saving)
        }
        .confirmationDialog("Удалить запись?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Удалить запись", role: .destructive, action: deleteAppointment)
        }
        .alert("Отменить запись?", isPresented: $confirmsCancel) {
            Button("Назад", role: .cancel) {}
            Button("Отменить запись", role: .destructive) { updateStatus(.cancelled) }
        }
        .sheet(isPresented: $showingEditor) {
            AppointmentEditor(session: session, original: appointment, day: Date()) { saved in
                let movedToAnotherDay = saved.date != appointment.date
                appointment = saved
                onUpdate()
                if movedToAnotherDay { dismiss() }
            }
        }
    }

    private func updateStatus(_ status: AppointmentStatus) {
        let id = appointment.id
        perform {
            let result = try await session.authenticated { api, token in
                try await api.updateStatus(id, to: status, token: token)
            }
            appointment.status = result.status
            appointment.paymentConfirmed = result.paymentConfirmed
            appointment.paidAt = result.paidAt
            if result.status != "completed" { paymentResult = nil }
        }
    }

    private func confirmPayment() {
        let id = appointment.id
        perform {
            let result = try await session.authenticated { api, token in
                try await api.confirmPayment(id, token: token)
            }
            appointment.paymentConfirmed = result.appointment.paymentConfirmed
            appointment.paidAt = result.appointment.paidAt
            paymentResult = result
        }
    }

    private func deleteAppointment() {
        let id = appointment.id
        perform {
            try await session.authenticated { api, token in
                try await api.deleteAppointment(id, token: token)
            }
            dismiss()
        }
    }

    private func perform(_ operation: @escaping () async throws -> Void) {
        guard !saving else { return }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await operation()
                onUpdate()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
