import Foundation

struct DayTimeline {
    struct Slot: Identifiable {
        let appointment: Appointment
        let start: Int
        let end: Int
        let column: Int

        var id: Appointment.ID { appointment.id }
    }

    let start: Int
    let end: Int
    let workStart: Int
    let workEnd: Int
    let isWorking: Bool
    let slots: [Slot]
    let columnCount: Int

    init(_ workday: Workday) {
        let workStart = Self.minute(workday.schedule.startTime) ?? 600
        let workEnd = Self.minute(workday.schedule.endTime) ?? 1140
        self.workStart = workStart
        self.workEnd = workEnd
        isWorking = workday.schedule.isWorking

        let visits = workday.appointments.compactMap { appointment -> (Appointment, Int)? in
            guard let start = Self.minute(appointment.time) else { return nil }
            return (appointment, start)
        }.sorted { $0.1 < $1.1 }
        let earliest = min(workStart, 600, visits.first?.1 ?? 1440)
        let latest = visits.reduce(min(1440, max(workEnd, 1140) + 60)) { limit, item in
            max(limit, item.1 + item.0.durationMin)
        }
        start = max(0, min(earliest, min(workStart, 600) - 60) / 30 * 30)
        end = min(1440, (latest + 29) / 30 * 30)

        var ends: [Int] = []
        slots = visits.map { appointment, start in
            let end = start + max(15, appointment.durationMin)
            let column = ends.firstIndex { $0 <= start } ?? ends.count
            if column == ends.count {
                ends.append(end)
            } else {
                ends[column] = end
            }
            return Slot(appointment: appointment, start: start, end: end, column: column)
        }
        columnCount = max(1, ends.count)
    }

    func destination(for slot: Slot, changesBy minutes: Double) -> Int? {
        let duration = slot.end - slot.start
        let manual = slot.appointment.platform == "manual"
        if !manual && !isWorking { return nil }

        let minMinute = manual ? start : workStart
        let maxMinute = min(1439, (manual ? end : workEnd) - duration)
        guard maxMinute >= minMinute else { return nil }
        let rounded = Int(((Double(slot.start) + minutes) / 15).rounded()) * 15
        return max(minMinute, min(maxMinute, rounded))
    }

    static func minute(_ value: String) -> Int? {
        let bits = value.split(separator: ":")
        guard bits.count == 2, let hour = Int(bits[0]), let minute = Int(bits[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    static func label(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}
