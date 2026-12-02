import SwiftUI

struct DayTimelineView: View {
    let session: MasterSession
    let date: Date
    let onUpdate: (Workday) -> Void

    @State private var workday: Workday
    @State private var newSlot: NewSlot?
    @State private var moving = false
    @State private var error: String?
    @State private var latestRequest: UUID?

    private let pointsPerMinute = 1.8
    private let gutter = 58.0

    private struct NewSlot: Identifiable {
        let time: String
        var id: String { time }
    }

    init(session: MasterSession, date: Date, workday: Workday, onUpdate: @escaping (Workday) -> Void) {
        self.session = session
        self.date = date
        self.onUpdate = onUpdate
        _workday = State(initialValue: workday)
    }

    var body: some View {
        let layout = DayTimeline(workday)
        GeometryReader { frame in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Удерживайте карточку и сдвигайте её с шагом 15 минут.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if moving { ProgressView("Переносим запись…") }
                    if let error {
                        Text(error).foregroundStyle(.red)
                        Button("Обновить данные") { Task { await reload() } }
                    }
                    timeGrid(layout, width: max(1, frame.size.width - 32))
                }
                .padding()
            }
            .refreshable { await reload() }
        }
        .navigationTitle("Временная сетка")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $newSlot) { slot in
            AppointmentEditor(session: session, day: date, startTime: slot.time) { _ in
                refreshAfterEdit()
            }
        }
    }

    private func timeGrid(_ layout: DayTimeline, width: CGFloat) -> some View {
        let hours = Array(stride(from: layout.start, to: layout.end, by: 30))
        let timelineWidth = max(0, width - gutter)
        let slotWidth = timelineWidth / CGFloat(layout.columnCount)
        let gridHeight = CGFloat(layout.end - layout.start) * pointsPerMinute

        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.secondary.opacity(0.07))
                .frame(width: timelineWidth, height: gridHeight)
                .offset(x: gutter)
                .accessibilityHidden(true)

            if layout.isWorking, layout.workEnd > layout.workStart {
                Rectangle()
                    .fill(Color.accentColor.opacity(0.08))
                    .frame(width: timelineWidth, height: CGFloat(layout.workEnd - layout.workStart) * pointsPerMinute)
                    .offset(x: gutter, y: position(layout.workStart, in: layout))
                    .accessibilityHidden(true)
            }

            Canvas { context, size in
                var lines = Path()
                for time in hours {
                    let y = position(time, in: layout)
                    lines.move(to: CGPoint(x: gutter, y: y))
                    lines.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(lines, with: .color(.secondary.opacity(0.3)), lineWidth: 0.5)
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)

            ForEach(hours, id: \.self) { minute in
                Text(DayTimeline.label(minute))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .offset(y: position(minute, in: layout))
                    .accessibilityHidden(true)
                Button {
                    newSlot = NewSlot(time: DayTimeline.label(minute))
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(width: timelineWidth, height: 30 * pointsPerMinute)
                .offset(x: gutter, y: position(minute, in: layout))
                .accessibilityLabel("Записать на \(DayTimeline.label(minute))")
                .disabled(moving || workday.date < SalonDate.key(Date()))
            }

            ForEach(layout.slots) { slot in
                TimelineCard(session: session, slot: slot, layout: layout, pointsPerMinute: pointsPerMinute,
                             moving: moving, onUpdate: refreshAfterEdit, onMove: move)
                    .frame(width: max(1, slotWidth - 4),
                           height: max(24, CGFloat(min(slot.end, layout.end) - slot.start) * pointsPerMinute - 2))
                    .offset(x: gutter + CGFloat(slot.column) * slotWidth + 2,
                            y: position(slot.start, in: layout) + 1)
            }
        }
        .frame(width: width, height: gridHeight)
    }

    private func position(_ minute: Int, in layout: DayTimeline) -> CGFloat {
        CGFloat(minute - layout.start) * pointsPerMinute
    }

    private func move(_ appointment: Appointment, to minute: Int) {
        guard !moving else { return }
        let changes = AppointmentWrite.reschedule(appointment.id, time: DayTimeline.label(minute))
        moving = true
        error = nil
        Task {
            defer { moving = false }
            do {
                _ = try await session.authenticated { api, token in try await api.saveAppointment(changes, token: token) }
                await reload()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func refreshAfterEdit() {
        Task { await reload() }
    }

    private func reload() async {
        let request = UUID()
        latestRequest = request
        error = nil
        do {
            let fresh = try await session.loadDay(workday.date)
            try Task.checkCancellation()
            guard latestRequest == request else { return }
            workday = fresh
            onUpdate(fresh)
        } catch {
            guard !Task.isCancelled, latestRequest == request else { return }
            self.error = error.localizedDescription
        }
    }
}

private struct TimelineCard: View {
    let session: MasterSession
    let slot: DayTimeline.Slot
    let layout: DayTimeline
    let pointsPerMinute: Double
    let moving: Bool
    let onUpdate: () -> Void
    let onMove: (Appointment, Int) -> Void

    @GestureState private var drag: Double?

    private var target: Int? {
        drag.flatMap { layout.destination(for: slot, changesBy: $0 / pointsPerMinute) }
    }

    private var color: Color {
        switch slot.appointment.status {
        case "cancelled": .secondary
        case "completed": .green
        case "pending": .orange
        default: .accentColor
        }
    }

    var body: some View {
        NavigationLink {
            AppointmentDetailView(session: session, appointment: slot.appointment, onUpdate: onUpdate)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(DayTimeline.label(target ?? slot.start)).font(.caption2.monospacedDigit().weight(.semibold))
                Text(slot.appointment.clientName).font(.caption.weight(.semibold)).lineLimit(1)
                Text(slot.appointment.serviceNames).font(.caption2).lineLimit(1)
            }
            .foregroundStyle(.primary)
            .padding(4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .background(.background)
            .backgroundStyle(color.opacity(0.15))
            .overlay(alignment: .leading) {
                Rectangle().fill(color).frame(width: 2)
            }
            .clipShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(slot.appointment.time), \(slot.appointment.clientName), \(slot.appointment.statusName)")
        .offset(y: CGFloat((target ?? slot.start) - slot.start) * pointsPerMinute)
        .zIndex(drag == nil ? 0 : 1)
        .simultaneousGesture(dragGesture)
        .disabled(moving)
    }

    private var dragGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.22, maximumDistance: 10)
            .sequenced(before: DragGesture(minimumDistance: 4, coordinateSpace: .global))
            .updating($drag) { phase, state, _ in
                if case let .second(true, value?) = phase { state = value.translation.height }
            }
            .onEnded { phase in
                guard case let .second(true, value?) = phase,
                      let target = layout.destination(for: slot, changesBy: value.translation.height / pointsPerMinute),
                      target != slot.start else { return }
                onMove(slot.appointment, target)
            }
    }
}
