import Foundation

@main
struct BookingContract {
    static func main() throws {
        try dragSendsOnlyTheNewTime()
        try explicitPriceChangeClearsTheDiscount()
        try timelineShowsOverlapsAndRespectsWorkHours()
        recentDaysKeepOnlyThreeSnapshots()
        print("Booking contract checks passed.")
    }

    private static func recentDaysKeepOnlyThreeSnapshots() {
        var cache = RecentWorkdays()
        let schedule = WorkSchedule(isWorking: true, startTime: "10:00", endTime: "19:00")
        for day in 1...4 {
            cache.store(Workday(date: "2026-12-0\(day)", schedule: schedule, appointments: []))
        }
        precondition(cache["2026-12-01"] == nil)
        precondition(cache["2026-12-02"]?.date == "2026-12-02")
        cache.keepOnly("2026-12-04")
        precondition(cache["2026-12-02"] == nil && cache["2026-12-03"] == nil)
        precondition(cache["2026-12-04"]?.date == "2026-12-04")
    }

    private static func dragSendsOnlyTheNewTime() throws {
        let payload = AppointmentWrite.reschedule(.number(42), time: "11:15")
        let data = try JSONEncoder().encode(payload)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        precondition(Set(object.keys) == ["id", "time"], "Dragging a booking must not overwrite services, duration, or discounts.")
        precondition(object["id"] as? Int == 42 && object["time"] as? String == "11:15")
    }

    private static func explicitPriceChangeClearsTheDiscount() throws {
        let price = AppointmentPricing.standard.calculate(base: 2300, input: 0)
        let payload = AppointmentWrite(id: .number(42), price: price)
        let data = try JSONEncoder().encode(payload)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        precondition(object["totalPrice"] as? Int == 2300 && object["discountAmount"] as? Int == 0)
        precondition(object["discountType"] is NSNull, "Resetting a discount requires explicit null.")
    }

    private static func timelineShowsOverlapsAndRespectsWorkHours() throws {
        let json = """
        [
          {"id":1,"date":"2026-12-02","clientName":"Тест","phone":"","time":"08:10","serviceNames":"Услуга","durationMin":75,"status":"confirmed","platform":"manual","totalPrice":2300},
          {"id":2,"date":"2026-12-02","clientName":"Тест","phone":"","time":"10:00","serviceNames":"Услуга","durationMin":60,"status":"completed","platform":"web","totalPrice":700},
          {"id":3,"date":"2026-12-02","clientName":"Тест","phone":"","time":"10:30","serviceNames":"Услуга","durationMin":60,"status":"cancelled","platform":"telegram","totalPrice":1000}
        ]
        """
        let entries = try JSONDecoder().decode([Appointment].self, from: Data(json.utf8))
        let working = WorkSchedule(isWorking: true, startTime: "10:00", endTime: "19:00")
        let day = Workday(date: "2026-12-02", schedule: working, appointments: entries)
        let timeline = DayTimeline(day)
        precondition(timeline.start == 480 && timeline.slots.count == 3 && timeline.columnCount == 2)
        precondition(timeline.slots[1].column != timeline.slots[2].column)
        precondition(timeline.destination(for: timeline.slots[0], changesBy: 13) == 510)
        precondition(timeline.destination(for: timeline.slots[1], changesBy: -150) == 600)
        precondition(timeline.destination(for: timeline.slots[1], changesBy: 999) == 1080)

        let dayOff = WorkSchedule(isWorking: false, startTime: working.startTime, endTime: working.endTime)
        let closedTimeline = DayTimeline(.init(date: day.date, schedule: dayOff, appointments: day.appointments))
        precondition(closedTimeline.destination(for: closedTimeline.slots[0], changesBy: 30) != nil)
        precondition(closedTimeline.destination(for: closedTimeline.slots[1], changesBy: 30) == nil)
    }
}
