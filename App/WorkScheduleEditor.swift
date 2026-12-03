import SwiftUI

struct WorkScheduleEditor: View {
    let session: MasterSession
    let day: Date
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var working: Bool
    @State private var start: Date
    @State private var end: Date
    @State private var saving = false
    @State private var error: String?

    init(session: MasterSession, day: Date, schedule: WorkSchedule, onSave: @escaping () -> Void) {
        self.session = session
        self.day = day
        self.onSave = onSave
        _working = State(initialValue: schedule.isWorking)
        _start = State(initialValue: SalonDate.time(schedule.startTime, on: day) ?? day)
        _end = State(initialValue: SalonDate.time(schedule.endTime, on: day) ?? day)
    }

    var body: some View {
        SrezEditor(title: "График работы", icon: "clock",
                   subtitle: day.formatted(Date.FormatStyle(date: .long, time: .omitted, timeZone: SalonDate.timeZone)),
                   saving: saving, canSave: true, error: error, dismiss: { dismiss() }, save: save) {
            Toggle("Рабочий день", isOn: $working).srezField()
            if working {
                SrezEditorFields(title: "Рабочие часы") {
                    DatePicker("Начало", selection: $start, displayedComponents: .hourAndMinute).srezField()
                    DatePicker("Конец", selection: $end, displayedComponents: .hourAndMinute).srezField()
                }
            }
        }
        .environment(\.calendar, SalonDate.calendar)
        .environment(\.timeZone, SalonDate.timeZone)
    }

    private func save() {
        guard !saving else { return }
        let startTime = SalonDate.timeKey(start)
        let endTime = SalonDate.timeKey(end)
        guard !working || startTime < endTime else {
            error = "Конец рабочего дня должен быть позже начала."
            return
        }

        let changes = ScheduleWrite(date: SalonDate.key(day), isWorking: working, startTime: startTime, endTime: endTime)
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await session.authenticated { api, token in
                    try await api.saveSchedule(changes, token: token)
                }
                onSave()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
