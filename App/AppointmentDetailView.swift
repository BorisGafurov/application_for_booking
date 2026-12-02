import SwiftUI

struct AppointmentDetailView: View {
    let appointment: Appointment

    var body: some View {
        List {
            Section("Запись") {
                LabeledContent("Клиент", value: appointment.clientName)
                if !appointment.phone.isEmpty {
                    LabeledContent("Телефон", value: appointment.phone)
                }
                LabeledContent("Время", value: appointment.time)
                LabeledContent("Длительность", value: "\(appointment.durationMin) мин")
                LabeledContent("Услуги", value: appointment.serviceNames)
                LabeledContent("Статус", value: appointment.statusName)
                LabeledContent("Источник", value: Appointment.platformName(appointment.platform))
            }

            Section("Оплата") {
                LabeledContent("Стоимость", value: appointment.totalPrice.formatted(.currency(code: "RUB")))
                if let discount = appointment.discountAmount, discount > 0 {
                    if let original = appointment.originalPrice {
                        LabeledContent("До скидки", value: original.formatted(.currency(code: "RUB")))
                    }
                    LabeledContent("Скидка", value: discount.formatted(.currency(code: "RUB")))
                }
                LabeledContent("Оплата", value: appointment.paymentConfirmed == true ? "Подтверждена" : "Не подтверждена")
            }

            Section("Подтверждение визита") {
                LabeledContent("Клиент", value: appointment.clientConfirmed == true ? "Подтвердил" : "Не подтвердил")
                LabeledContent("Напоминание", value: appointment.reminderDescription)
            }

            if let notes = appointment.notes, !notes.isEmpty {
                Section("Заметка") {
                    Text(notes)
                }
            }
        }
        .navigationTitle("Карточка записи")
        .navigationBarTitleDisplayMode(.inline)
    }
}
