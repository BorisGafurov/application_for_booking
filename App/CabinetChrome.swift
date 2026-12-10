import SwiftUI

enum CabinetSection: String, CaseIterable, Identifiable {
    case schedule = "Расписание"
    case clients = "Клиенты"
    case broadcast = "Рассылка"
    case reviews = "Отзывы"
    case statistics = "Статистика"
    case expenses = "Расходы"
    case status = "Боты & Статус"

    var id: Self { self }
    var icon: String {
        switch self {
        case .schedule: "calendar"
        case .clients: "person.2"
        case .broadcast: "dot.radiowaves.left.and.right"
        case .reviews: "star"
        case .statistics: "chart.bar.xaxis"
        case .expenses: "wallet.bifold"
        case .status: "sparkles"
        }
    }
}

struct CabinetSiteHeader: View {
    var notificationAction: (() -> Void)?
    @AppStorage("srezAppearance") private var appearance = "system"

    var body: some View {
        HStack(spacing: 8) {
            SrezBrandLogo()
            Text("СРЕЗ").font(.system(size: 16, weight: .heavy)).tracking(0.4)
                .foregroundStyle(SrezStyle.headerInk)
            Spacer()
            Menu {
                Button("Как в системе", systemImage: "circle.lefthalf.filled") { appearance = "system" }
                Button("Светлая", systemImage: "sun.max") { appearance = "light" }
                Button("Тёмная", systemImage: "moon") { appearance = "dark" }
                if let notificationAction {
                    Divider()
                    Button("Уведомления", systemImage: "bell", action: notificationAction)
                }
            } label: {
                Image(systemName: appearance == "light" ? "sun.max" : appearance == "dark" ? "moon" : "circle.lefthalf.filled")
                    .foregroundStyle(SrezStyle.accent)
                    .frame(width: 32, height: 32)
                    .srezPanel(radius: 10, lineWidth: 2)
            }
            .accessibilityLabel(notificationAction == nil ? "Тема оформления" : "Настройки кабинета")

            Link(destination: URL(string: "https://srezforma.ru")!) {
                Label("На главную", systemImage: "arrow.left")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(SrezStyle.selectedInk)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .srezPanel(radius: 12, fill: SrezStyle.accent, border: SrezStyle.canvas, lineWidth: 2)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 64)
        .background(SrezStyle.header)
        .overlay(alignment: .top) { CabinetGarland().frame(height: 13).allowsHitTesting(false) }
        .overlay(alignment: .bottom) { Rectangle().fill(SrezStyle.headerDivider).frame(height: 2) }
    }
}

private struct CabinetGarland: View {
    var body: some View {
        Canvas { context, size in
            let length = min(size.width * 0.9, 672)
            let width = length / 4
            let left = (size.width - length) / 2
            let wire = SrezStyle.adaptive(0x827669, 0x85766A)
            let ivory = SrezStyle.adaptive(0xEAD9C0, 0xFFF0D9)
            for strand in 0..<4 {
                let x = left + CGFloat(strand) * width
                let path = Path { p in
                    p.move(to: CGPoint(x: x, y: 1))
                    p.addQuadCurve(to: CGPoint(x: x + width, y: 1),
                                   control: CGPoint(x: x + width / 2, y: 13))
                }
                context.stroke(path, with: .color(wire), lineWidth: 1)
                let center = strand.isMultiple(of: 2)
                    ? SrezStyle.adaptive(0x528574, 0x9AD3AF)
                    : SrezStyle.adaptive(0xE94E59, 0xFF6770)
                let bulbs: [(CGFloat, CGFloat, Color)] = [
                    (0.23, 4, ivory),
                    (0.50, 6, center),
                    (0.77, 4, ivory),
                ]
                for (offset, top, color) in bulbs {
                    let bulbX = x + (width * offset) - 2
                    let bulb = Path(ellipseIn: CGRect(x: bulbX, y: top, width: 4, height: 6))
                    context.fill(bulb, with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct CabinetDashboard: View {
    let workday: Workday?
    let pending: Int?
    let clients: Int?
    let lock: () -> Void
    let logOut: () -> Void
    let refresh: () -> Void
    let create: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("ПАНЕЛЬ УПРАВЛЕНИЯ МАСТЕРА")
                        .font(.system(size: 20, weight: .heavy))
                        .tracking(-0.45)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Единая база клиентов и синхронизация с Telegram, VK, MAX")
                        .font(.system(size: 11))
                        .lineSpacing(2)
                        .foregroundStyle(SrezStyle.ink.opacity(0.60))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: lock) {
                    Label("Заблокировать", systemImage: "lock")
                        .font(.system(size: 11, weight: .semibold))
                        .fixedSize()
                }
                .buttonStyle(SrezButtonStyle())
                Button(action: logOut) {
                    Image(systemName: "rectangle.portrait.and.arrow.right").foregroundStyle(SrezStyle.danger)
                }
                .buttonStyle(SrezButtonStyle())
                .accessibilityLabel("Выйти из кабинета")
            }

            HStack(spacing: 10) {
                Button(action: refresh) {
                    Image(systemName: "arrow.clockwise").foregroundStyle(SrezStyle.olive)
                        .frame(minWidth: 17)
                }
                .buttonStyle(SrezButtonStyle())
                .accessibilityLabel("Обновить данные расписания")
                Button(action: create) {
                    Label("Записать вручную", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(SrezButtonStyle(primary: true))
                .shadow(color: SrezStyle.accent.opacity(0.32), radius: 9, y: 6)
            }

            Rectangle().fill(SrezStyle.ink.opacity(0.07)).frame(height: 1)
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    metric("Записей на дату", workday.map { $0.appointments.count.formatted() } ?? "—")
                    metric("Выручка", workday.map { $0.projectedRevenue.formatted(.currency(code: "RUB").precision(.fractionLength(0...2))) } ?? "—", color: SrezStyle.accent)
                }
                GridRow {
                    metric("Ожидают ответа", pending?.formatted() ?? "—")
                    metric("Клиентов (послед. 300)", clients?.formatted() ?? "—", color: SrezStyle.positive)
                }
            }
        }
        .padding(16)
        .srezPanel(fill: SrezStyle.canvas, border: SrezStyle.oliveBorder.opacity(0.6), lineWidth: 2)
        .shadow(color: SrezStyle.oliveBorder.opacity(0.22), radius: 12, y: 4)
    }

    private func metric(_ title: String, _ value: String, color: Color = SrezStyle.ink) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 10, weight: .bold))
                .tracking(0.4).foregroundStyle(SrezStyle.olive)
            Text(value).font(.system(size: 18, weight: .black).monospacedDigit()).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(10)
        .srezPanel(radius: 12)
    }
}

struct CabinetOverview: View {
    let dashboard: CabinetDashboard
    @Binding var section: CabinetSection
    let clientCount: Int?

    var body: some View {
        VStack(spacing: 14) {
            dashboard
            CabinetTabs(selection: $section, clientCount: clientCount)
        }
        .padding(.top, 16)
    }
}

struct CabinetTabs: View {
    @Binding var selection: CabinetSection
    let clientCount: Int?

    @State private var leftFade: CGFloat = 0
    @State private var rightFade: CGFloat = 0

    private struct FadeState: Equatable {
        var left: Bool
        var right: Bool
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(CabinetSection.allCases) { section in
                        let active = section == selection
                        Button {
                            selection = section
                        } label: {
                            Label(title(section), systemImage: section.icon)
                                .font(.system(size: 12, weight: .bold))
                                .tracking(0.4)
                                .foregroundStyle(active ? SrezStyle.selectedInk : SrezStyle.ink.opacity(0.7))
                                .padding(.horizontal, 12)
                                .frame(height: 35)
                                .srezPanel(radius: 12, fill: active ? SrezStyle.accent : SrezStyle.card,
                                           border: active ? SrezStyle.canvas : SrezStyle.border, lineWidth: 2)
                        }
                        .buttonStyle(SrezPressStyle())
                        .id(section)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: FadeState.self) { geometry in
                let maxX = max(0, geometry.contentSize.width - geometry.containerSize.width)
                return FadeState(left: geometry.contentOffset.x > 1,
                                 right: geometry.contentOffset.x < maxX - 1)
            } action: { _, state in
                withAnimation(.easeOut(duration: 0.18)) {
                    leftFade = state.left ? 24 : 0
                    rightFade = state.right ? 24 : 0
                }
            }
            .srezEdgeFade(left: leftFade, right: rightFade)
            .onAppear { proxy.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) {
                withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(selection, anchor: .center) }
            }
        }
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(SrezStyle.divider).frame(height: 2) }
    }

    private func title(_ section: CabinetSection) -> String {
        if section == .clients, let clientCount { return "КЛИЕНТЫ (\(clientCount))" }
        return section.rawValue.uppercased()
    }
}

struct CabinetDayStrip: View {
    @Binding var selected: Date
    @State private var position = ScrollPosition()

    /// Leading inset of the date cards: the arrow width plus the HStack gap.
    /// `ScheduleView` uses it to line the action buttons up with the dates.
    static let dateInset: CGFloat = 40
    private static let arrowWidth: CGFloat = 36

    private let months = ["ЯНВ", "ФЕВ", "МАР", "АПР", "МАЙ", "ИЮН", "ИЮЛ", "АВГ", "СЕН", "ОКТ", "НОЯ", "ДЕК"]
    private let weekdays = ["ВС", "ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ"]

    var body: some View {
        HStack(spacing: 4) {
            arrow(-1, "Предыдущий день")
            GeometryReader { geometry in
                let selectedKey = SalonDate.key(selected)
                let start = SalonDate.calendar.dateInterval(of: .month, for: selected)?.start ?? selected
                let spacing: CGFloat = 6
                let width = max(1, (geometry.size.width - spacing * 2) / 3)
                ScrollView(.horizontal) {
                    HStack(spacing: spacing) {
                        ForEach(-14..<45, id: \.self) { offset in
                            if let day = SalonDate.calendar.date(byAdding: .day, value: offset, to: start) {
                                cell(day: day, selected: selectedKey)
                                    .frame(width: width)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollPosition($position)
                .onChange(of: geometry.size.width, initial: true) { alignSelection(step: width + spacing) }
                .onChange(of: selectedKey) { alignSelection(step: width + spacing) }
            }
            .frame(height: 74)
            .srezPanel(radius: 12, fill: .clear)
            arrow(1, "Следующий день")
        }
    }

    private func alignSelection(step: CGFloat) {
        let day = SalonDate.calendar.component(.day, from: selected)
        let previousIndex = day + 12
        position.scrollTo(x: CGFloat(previousIndex) * step)
    }

    private func arrow(_ shift: Int, _ name: String) -> some View {
        Button {
            if let next = SalonDate.calendar.date(byAdding: .day, value: shift, to: selected) { selected = next }
        } label: {
            Image(systemName: shift < 0 ? "chevron.left" : "chevron.right")
        }
        .buttonStyle(SrezButtonStyle())
        .frame(width: Self.arrowWidth)
        .accessibilityLabel(name)
    }

    private func cell(day: Date, selected key: String) -> some View {
        let calendar = SalonDate.calendar
        let active = SalonDate.key(day) == key
        let offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: day).day
        let shortLabel: String = switch offset {
        case -1: "ВЧЕРА"
        case 0: "СЕГОДНЯ"
        case 1: "ЗАВТРА"
        default: weekdays[calendar.component(.weekday, from: day) - 1]
        }
        return Button { selected = day } label: {
            VStack(spacing: 0) {
                Text(shortLabel).font(.system(size: 10, weight: .bold)).tracking(0.4)
                    .foregroundStyle(active ? SrezStyle.accent : SrezStyle.ink.opacity(0.5))
                Text(calendar.component(.day, from: day).formatted())
                    .font(.system(size: 22, weight: .black).monospacedDigit())
                Text(months[calendar.component(.month, from: day) - 1])
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(SrezStyle.ink.opacity(0.52))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .srezPanel(radius: 12, fill: active ? SrezStyle.accent.opacity(0.11) : SrezStyle.card.opacity(0.6),
                       border: active ? SrezStyle.accent : SrezStyle.border.opacity(0.8), lineWidth: 2)
        }
        .buttonStyle(SrezPressStyle())
        .padding(.vertical, 4)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
