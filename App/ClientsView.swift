import SwiftUI

struct ClientsView: View {
    let session: MasterSession
    let overview: CabinetOverview?
    let onSelect: ((MasterClient) -> Void)?
    let onCount: ((Int) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var search: String
    @State private var clients: [MasterClient]?
    @State private var loadError: String?
    @State private var showsCreate = false
    @State private var latestRequest: UUID?

    init(session: MasterSession, search: String = "", overview: CabinetOverview? = nil,
         onCount: ((Int) -> Void)? = nil,
         onSelect: ((MasterClient) -> Void)? = nil) {
        self.session = session
        self.overview = overview
        self.onSelect = onSelect
        self.onCount = onCount
        _search = State(initialValue: search)
    }

    private var matchingClients: [MasterClient] {
        (clients ?? []).filter { client in
            (onSelect == nil || !client.phone.isEmpty) && MasterClient.matches(client, search: search)
        }
    }

    var body: some View {
        Group {
            if onSelect == nil {
                content
            } else {
                NavigationStack {
                    content
                        .navigationTitle("Выбрать клиента")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Закрыть") { dismiss() }
                            }
                        }
                }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showsCreate) {
            ClientEditor(session: session) { client in
                updateLocal(client)
                Task { await load() }
            }
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                overview
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(SrezStyle.ink.opacity(0.45))
                    TextField("Поиск по имени или телефону...", text: $search)
                        .autocorrectionDisabled()
                }
                .srezField()
                if onSelect == nil {
                    Button {
                        showsCreate = true
                    } label: {
                        Label("Новый клиент", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(SrezButtonStyle(primary: true))
                }
                if let loadError {
                    HStack {
                        Text(loadError).foregroundStyle(SrezStyle.danger)
                        Button("Повторить") { Task { await load() } }.buttonStyle(SrezButtonStyle())
                    }
                    .font(.footnote)
                }
                if clients == nil && loadError == nil {
                    ProgressView("Загружаем клиентов…")
                } else if let clients {
                    let matches = matchingClients
                    if matches.isEmpty {
                        ContentUnavailableView(clients.isEmpty ? "Список клиентов пуст" : "Клиенты не найдены",
                                               systemImage: "person.2")
                            .srezPanel()
                    }
                    ForEach(matches) { client in
                        if let onSelect {
                            Button {
                                onSelect(client)
                                dismiss()
                            } label: {
                                row(client)
                            }
                            .buttonStyle(SrezPressStyle())
                        } else {
                            NavigationLink {
                                ClientDetailView(session: session, client: client, onChange: applyChange)
                                    .toolbar(.visible, for: .navigationBar)
                            } label: {
                                row(client)
                            }
                            .buttonStyle(SrezPressStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(SrezStyle.canvas)
        .refreshable { await load() }
    }

    private func row(_ client: MasterClient) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(client.name).font(.system(size: 16, weight: .heavy))
                    Label(client.phone.isEmpty ? "Телефон не указан" : client.phone, systemImage: "phone")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(SrezStyle.olive)
                }
                Spacer()
                Text(Appointment.platformName(client.platform))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(SrezStyle.olive)
                    .padding(5)
                    .srezPanel(radius: 6, fill: SrezStyle.raised)
            }
            if onSelect == nil {
                Rectangle().fill(SrezStyle.divider.opacity(0.7)).frame(height: 1)
                HStack(spacing: 6) {
                    metric("Визитов", client.totalVisits?.formatted() ?? "—")
                    metric("Крайний", client.lastVisitDate ?? "—")
                    metric("Бонусы", ReportFormat.money(client.bonusBalance), accent: true)
                }
                if !client.notes.isEmpty {
                    Label(client.notes, systemImage: "bubble.left")
                        .font(.system(size: 11))
                        .foregroundStyle(SrezStyle.ink.opacity(0.67))
                }
            }
        }
        .padding(12)
        .srezPanel(fill: SrezStyle.canvas, lineWidth: 2)
    }

    private func metric(_ title: String, _ value: String, accent: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(title.uppercased()).font(.system(size: 9, weight: .semibold)).foregroundStyle(SrezStyle.ink.opacity(0.55))
            Text(value).font(.system(size: 11, weight: .bold)).foregroundStyle(accent ? SrezStyle.accent : SrezStyle.ink)
        }
        .frame(maxWidth: .infinity, minHeight: 43)
        .srezPanel(radius: 12, fill: SrezStyle.card)
    }

    private func applyChange(_ change: ClientDetailView.Change) {
        latestRequest = nil
        switch change {
        case let .updated(client):
            updateLocal(client)
        case let .deleted(id):
            clients?.removeAll { $0.id == id }
            if let clients { onCount?(clients.count) }
        }
    }

    private func updateLocal(_ client: MasterClient) {
        if let index = clients?.firstIndex(where: { $0.id == client.id }) {
            clients?[index] = client
        } else if clients == nil {
            clients = [client]
        } else {
            clients?.insert(client, at: 0)
        }
    }

    private func load() async {
        let request = UUID()
        latestRequest = request
        loadError = nil
        do {
            let result = try await session.authenticated { api, token in try await api.clients(token: token) }
            try Task.checkCancellation()
            guard latestRequest == request else { return }
            clients = result
            onCount?(result.count)
        } catch {
            guard !Task.isCancelled, latestRequest == request else { return }
            loadError = error.localizedDescription
        }
    }
}
