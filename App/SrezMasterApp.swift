import SwiftUI

@main
struct SrezMasterApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = MasterSession()

    var body: some Scene {
        WindowGroup {
            Group {
                switch session.state {
                case .opening:
                    ProgressView("Открываем кабинет…")
                case .signedOut:
                    SignInView(session: session)
                case .locked:
                    lockedView
                case .signedIn:
                    TabView {
                        Tab("Расписание", systemImage: "calendar") {
                            ScheduleView(session: session)
                        }
                        Tab("Клиенты", systemImage: "person.2") {
                            ClientsView(session: session)
                        }
                        Tab("Ещё", systemImage: "ellipsis.circle") {
                            MasterMoreView(session: session)
                        }
                    }
                }
            }
            .overlay {
                if session.state == .signedIn && scenePhase != .active {
                    Rectangle()
                        .fill(.background)
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                }
            }
            .task {
                if session.state == .opening { await session.unlock() }
            }
        }
    }

    private var lockedView: some View {
        ContentUnavailableView {
            Label("Кабинет заблокирован", systemImage: "lock")
        } description: {
            Text(session.message ?? "Используйте Face ID, Touch ID или код-пароль iPhone.")
        } actions: {
            Button("Открыть кабинет") {
                Task { await session.unlock() }
            }
            .buttonStyle(.borderedProminent)
            Button("Выйти из аккаунта", role: .destructive) {
                session.signOut()
            }
        }
    }
}

private struct SignInView: View {
    let session: MasterSession
    @State private var login = ""
    @State private var password = ""
    @State private var remember = true
    @FocusState private var focusedField: Field?

    private enum Field {
        case login, password
    }

    private var canSignIn: Bool {
        !login.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !password.isEmpty && !session.isSigningIn
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Телефон или логин", text: $login)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .login)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .password }
                    SecureField("Пароль", text: $password)
                        .textContentType(.password)
                        .focused($focusedField, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(signIn)
                } header: {
                    Text("Вход для мастера")
                }
                .disabled(session.isSigningIn)

                Section {
                    Toggle("Запомнить вход", isOn: $remember)
                        .disabled(session.isSigningIn)
                } footer: {
                    Text("Сохранённую сессию можно открыть через Face ID, Touch ID или код-пароль iPhone.")
                }

                Section {
                    Button(action: signIn) {
                        if session.isSigningIn {
                            ProgressView("Входим…")
                        } else {
                            Text("Войти")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(!canSignIn)
                }

                if let message = session.message {
                    Section {
                        Label(message, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Кабинет «Срез»")
        }
    }

    private func signIn() {
        guard canSignIn else { return }
        focusedField = nil
        Task {
            await session.signIn(login: login, password: password, remember: remember)
            password = ""
        }
    }
}
