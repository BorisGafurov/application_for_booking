import Charts
import SwiftUI
import UniformTypeIdentifiers

struct TrafficReportView: View {
    let session: MasterSession

    @State private var days = 30
    @State private var report: TrafficReport?
    @State private var failure: String?
    @State private var loading = true
    @State private var latestRequest: UUID?
    @State private var showingSourceEditor = false

    var body: some View {
        List {
            Picker("Период", selection: $days) {
                ForEach([7, 30, 90], id: \.self) { value in Text("\(value) дней").tag(value) }
            }
            .pickerStyle(.segmented)
            if let report, report.periodDays == days {
                Section("Переходы и записи") {
                    LabeledContent("Переходы", value: report.summary.totalVisits.formatted())
                    LabeledContent("Уникальные посетители", value: report.summary.uniqueVisitors.formatted())
                    LabeledContent("Начали запись", value: report.summary.bookStarts.formatted())
                    LabeledContent("Завершили запись", value: report.summary.bookSuccesses.formatted())
                    LabeledContent("Конверсия", value: ReportFormat.percent(report.summary.conversionRate))
                }
                if !report.dailyTrend.isEmpty {
                    Section("Динамика по дням") {
                        Chart(report.dailyTrend) { point in
                            if let date = SalonDate.date(point.day) {
                                LineMark(x: .value("День", date), y: .value("Количество", point.visits))
                                    .foregroundStyle(by: .value("Показатель", "Переходы"))
                                LineMark(x: .value("День", date), y: .value("Количество", point.bookings))
                                    .foregroundStyle(by: .value("Показатель", "Записи"))
                            }
                        }
                        .environment(\.timeZone, SalonDate.timeZone)
                        .frame(minHeight: 180)
                    }
                }
                if !report.devices.isEmpty {
                    Section("Устройства") {
                        ForEach(report.devices) { device in
                            LabeledContent(device.device, value: device.count.formatted())
                        }
                    }
                }
                Section("Источники") {
                    if report.sources.isEmpty { Text("Источников пока нет").foregroundStyle(.secondary) }
                    ForEach(report.sources) { source in
                        NavigationLink {
                            TrafficSourceView(session: session, source: source, onDelete: reload)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(source.title).font(.headline)
                                Text("\(source.visits) переходов · \(source.bookings) записей")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if loading { ProgressView("Загружаем статистику…") }
            if let failure {
                Section {
                    Text(failure).foregroundStyle(.secondary)
                    Button("Повторить", action: reload)
                }
            }
        }
        .navigationTitle("Статистика")
        .toolbar {
            Button("Новая ссылка", systemImage: "plus") { showingSourceEditor = true }
        }
        .task(id: days) { await load(days) }
        .refreshable { await load(days) }
        .sheet(isPresented: $showingSourceEditor) {
            TrafficSourceEditor(session: session, onSave: reload)
        }
    }

    private func reload() {
        let days = days
        Task { await load(days) }
    }

    private func load(_ period: Int) async {
        guard days == period else { return }
        let request = UUID()
        latestRequest = request
        loading = true
        failure = nil
        defer { if latestRequest == request { loading = false } }
        do {
            let result = try await session.authenticated { api, token in try await api.trafficReport(days: period, token: token) }
            try Task.checkCancellation()
            guard latestRequest == request, days == period else { return }
            report = result
        } catch {
            guard !Task.isCancelled, latestRequest == request, days == period else { return }
            failure = error.localizedDescription
        }
    }
}

private struct TrafficSourceView: View {
    let session: MasterSession
    let source: TrafficSource
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showingQR = false
    @State private var confirmsDelete = false
    @State private var deleting = false
    @State private var failure: String?

    var body: some View {
        List {
            Section("Источник") {
                LabeledContent("Метка", value: source.slug)
                if let description = source.description, !description.isEmpty { Text(description) }
                LabeledContent("Статус", value: source.isActive ? "Активен" : "Отключён")
            }
            Section("Результаты") {
                LabeledContent("Переходы", value: source.visits.formatted())
                LabeledContent("Уникальные", value: source.uniqueVisits.formatted())
                LabeledContent("Начали запись", value: source.starts.formatted())
                LabeledContent("Записи", value: source.bookings.formatted())
                LabeledContent("Конверсия", value: ReportFormat.percent(source.conversionRate))
                if let date = source.lastVisitAt.flatMap(SalonDate.timestamp) {
                    LabeledContent("Последнее событие", value: date.formatted(
                        Date.FormatStyle(date: .abbreviated, time: .shortened, timeZone: SalonDate.timeZone)
                    ))
                }
            }
            Section("Ссылка") {
                ShareLink(item: source.url) { Label("Поделиться ссылкой", systemImage: "square.and.arrow.up") }
                Link(destination: source.url) { Label("Проверить переход", systemImage: "arrow.up.right.square") }
                Button("Показать QR-код", systemImage: "qrcode") { showingQR = true }
            }
            if let failure {
                Section { Text(failure).foregroundStyle(.red) }
            }
            if source.slug != "direct" {
                Button("Удалить источник", role: .destructive) { confirmsDelete = true }
            }
        }
        .navigationTitle(source.title)
        .navigationBarTitleDisplayMode(.inline)
        .disabled(deleting)
        .confirmationDialog("Удалить источник и его статистику?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive, action: delete)
        }
        .sheet(isPresented: $showingQR) {
            TrackingQRView(source: source)
        }
    }

    private func delete() {
        guard !deleting else { return }
        deleting = true
        failure = nil
        Task {
            defer { deleting = false }
            do {
                try await session.authenticated { api, token in try await api.deleteSource(source.slug, token: token) }
                onDelete()
                dismiss()
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

private struct TrafficSourceEditor: View {
    let session: MasterSession
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var slug = ""
    @State private var title = ""
    @State private var description = ""
    @State private var saving = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Метка", text: $slug)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: slug) { slug = TrafficSourceWrite.normalizeSlug(slug) }
                    TextField("Название", text: $title).autocorrectionDisabled()
                    TextField("Описание", text: $description, axis: .vertical)
                } footer: {
                    Text("Метка содержит от 2 латинских букв, цифр или символов «-» и «_». Повторная метка обновит существующий источник.")
                }
                if let failure {
                    Section { Text(failure).foregroundStyle(.red) }
                }
            }
            .disabled(saving)
            .navigationTitle("Новая ссылка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена", role: .cancel) { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save).disabled(saving || slug.count < 2)
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard !saving, slug.count >= 2 else { return }
        let draft = TrafficSourceWrite(slug: slug, title: title, description: description)
        saving = true
        failure = nil
        Task {
            defer { saving = false }
            do {
                try await session.authenticated { api, token in try await api.saveSource(draft, token: token) }
                onSave()
                dismiss()
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

private struct TrackingQRView: View {
    struct QRFile: Transferable {
        let png: Data

        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .png) { $0.png }
        }
    }

    let source: TrafficSource

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var qrFile: QRFile?
    @State private var finished = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .frame(maxWidth: 250)
                            .padding(16)
                            .background(.white)
                            .accessibilityLabel("QR-код для «\(source.title)»")
                        if let qrFile {
                            ShareLink(item: qrFile, preview: SharePreview(source.title, image: Image(uiImage: image))) {
                                Label("Поделиться QR-кодом", systemImage: "square.and.arrow.up")
                            }
                        }
                    } else if finished {
                        Text("Не удалось создать QR-код").foregroundStyle(.secondary)
                    } else {
                        ProgressView("Создаём QR-код…")
                    }
                    Text(source.url.absoluteString).textSelection(.enabled)
                }
                .padding()
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("QR-код")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Готово") { dismiss() }
            }
            .task {
                let link = source.url.absoluteString
                let png = await Task.detached { TrackingQRCode.png(for: link) }.value
                guard !Task.isCancelled else { return }
                image = png.flatMap { UIImage(data: $0) }
                qrFile = png.map { QRFile(png: $0) }
                finished = true
            }
        }
    }
}
