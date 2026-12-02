import SwiftUI

struct ClientsView: View {
    let session: MasterSession
    let onSelect: ((MasterClient) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var search: String
    @State private var clients: [MasterClient]?
    @State private var loadError: String?
    @State private var showsCreate = false
    @State private var latestRequest: UUID?

    init(session: MasterSession, search: String = "", onSelect: ((MasterClient) -> Void)? = nil) {
        self.session = session
        self.onSelect = onSelect
        _search = State(initialValue: search)
    }

    private var matchingClients: [MasterClient] {
        (clients ?? []).filter { client in
            (onSelect == nil || !client.phone.isEmpty) && MasterClient.matches(client, search: search)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let loadError {
                    Section {
                        Text(loadError).foregroundStyle(.secondary)
                        Button("Повторить") { Task { await load() } }
                    }
                }
                if clients == nil && loadError == nil {
                    ProgressView("Загружаем клиентов…")
                } else if clients != nil {
                    let matches = matchingClients
                    if onSelect == nil, search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Всего клиентов: \(matches.count)").foregroundStyle(.secondary)
                    }
                    if matches.isEmpty {
                        ContentUnavailableView("Клиенты не найдены", systemImage: "person.crop.circle.badge.questionmark")
                    }
                    ForEach(matches) { client in
                        if let onSelect {
                            Button {
                                onSelect(client)
                                dismiss()
                            } label: {
                                row(client)
                            }
                            .buttonStyle(.plain)
                        } else {
                            NavigationLink {
                                ClientDetailView(session: session, client: client, onChange: applyChange)
                            } label: {
                                row(client)
                            }
                        }
                    }
                }
            }
            .navigationTitle(onSelect == nil ? "Клиенты" : "Выбрать клиента")
            .searchable(text: $search, prompt: "Имя, телефон или Telegram")
            .toolbar {
                if onSelect == nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Добавить клиента", systemImage: "plus") { showsCreate = true }
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                }
            }
            .task { await load() }
            .refreshable { await load() }
            .sheet(isPresented: $showsCreate) {
                ClientEditor(session: session) { client in
                    updateLocal(client)
                    Task { await load() }
                }
            }
        }
    }

    private func row(_ client: MasterClient) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(client.name).font(.headline)
            if !client.phone.isEmpty { Text(client.phone).foregroundStyle(.secondary) }
        }
    }

    private func applyChange(_ change: ClientDetailView.Change) {
        latestRequest = nil
        switch change {
        case let .updated(client):
            updateLocal(client)
        case let .deleted(id):
            clients?.removeAll { $0.id == id }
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
        } catch {
            guard !Task.isCancelled, latestRequest == request else { return }
            loadError = error.localizedDescription
        }
    }
}
