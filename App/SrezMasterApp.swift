import SwiftUI

@main
struct SrezMasterApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("srezAppearance") private var appearance = "system"
    @UIApplicationDelegateAdaptor(MasterPush.self) private var push
    @State private var session = MasterSession()
    @State private var startupFinished = false
    @State private var backgroundedAt: Date?
    /// A quick app switch keeps the session; a longer absence requires Face ID.
    private let backgroundGrace: TimeInterval = 30

    private struct PushState: Equatable {
        let session: MasterSession.State
        let active: Bool
    }

    private var showStartup: Bool { !startupFinished && !reduceMotion }

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                SrezStyle.canvas.ignoresSafeArea()
                Group {
                    switch session.state {
                    case .opening:
                        ProgressView("Открываем кабинет…")
                    case .signedOut:
                        SignInView(session: session)
                    case .locked:
                        lockedView
                    case .signedIn:
                        ScheduleView(session: session, push: push)
                    }
                }
                .accessibilityHidden(showStartup)
                if session.state == .signedIn && scenePhase != .active {
                    Rectangle().fill(SrezStyle.canvas).ignoresSafeArea().accessibilityHidden(true)
                }
                if showStartup {
                    SrezStartup { startupFinished = true }
                        .zIndex(1)
                }
            }
            .overlay {
                PrivacyShield(isVisible: session.state == .signedIn && scenePhase != .active)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(SrezStyle.ink)
            .scrollIndicators(.hidden)
            .tint(SrezStyle.accent)
            .preferredColorScheme(colorScheme)
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    backgroundedAt = Date()
                case .active:
                    if session.state == .signedIn,
                       let backgroundedAt,
                       Date().timeIntervalSince(backgroundedAt) > backgroundGrace {
                        session.lock()
                    }
                    backgroundedAt = nil
                default:
                    break
                }
            }
            .task(id: showStartup) {
                if !showStartup && session.state == .opening { await session.unlock() }
            }
            .task(id: PushState(session: session.state, active: scenePhase == .active)) {
                await push.refresh(session: session, active: scenePhase == .active)
            }
        }
    }

    private var lockedView: some View {
        VStack(spacing: 0) {
            CabinetSiteHeader()
            Spacer()
            VStack(spacing: 14) {
                BrandAuthTitle("Кабинет заблокирован", icon: "lock.shield",
                               subtitle: session.message ?? "Используйте Face ID, Touch ID или код-пароль iPhone.")
                Button("Открыть кабинет") { Task { await session.unlock() } }
                    .buttonStyle(SrezButtonStyle(primary: true))
                Button("Выйти из аккаунта", role: .destructive) { session.signOut() }
                    .buttonStyle(SrezPressStyle())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SrezStyle.danger)
            }
            .frame(maxWidth: 420)
            .padding(20)
            .srezPanel(fill: SrezStyle.card, border: SrezStyle.oliveBorder.opacity(0.6), lineWidth: 2)
            .padding(.horizontal, 16)
            Spacer()
        }
    }
}

private struct BrandAuthTitle: View {
    let title: String
    let icon: String
    let subtitle: String

    init(_ title: String, icon: String, subtitle: String) {
        self.title = title
        self.icon = icon
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(SrezStyle.accent)
                .frame(width: 44, height: 44)
                .srezPanel(radius: 16, fill: SrezStyle.accent.opacity(0.15),
                           border: SrezStyle.accent.opacity(0.5), lineWidth: 2)
            Text(title.uppercased())
                .font(.system(size: 18, weight: .heavy)).tracking(-0.3)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(SrezStyle.ink.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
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
        VStack(spacing: 0) {
            CabinetSiteHeader()
            GeometryReader { proxy in
              ScrollView {
                VStack(spacing: 16) {
                    Label("SREZ ID", systemImage: "lock")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(SrezStyle.olive)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    BrandAuthTitle("Личный кабинет", icon: "key", subtitle: "Вход для мастера")
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            fieldLabel("Телефон или логин")
                            TextField("+7 (999) 000-00-00 или логин", text: $login)
                                .accessibilityLabel("Телефон или логин")
                                .textContentType(.username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .focused($focusedField, equals: .login)
                                .submitLabel(.next)
                                .onSubmit { focusedField = .password }
                                .srezField()
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            fieldLabel("Пароль")
                            SecureField("Пароль", text: $password)
                                .textContentType(.password)
                                .focused($focusedField, equals: .password)
                                .submitLabel(.go)
                                .onSubmit(signIn)
                                .srezField()
                        }
                        Toggle("Запомнить вход", isOn: $remember)
                            .font(.system(size: 12, weight: .semibold))
                        if let message = session.message {
                            Label(message, systemImage: "exclamationmark.circle")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(SrezStyle.danger)
                        }
                    }
                    .disabled(session.isSigningIn)

                    Button(action: signIn) {
                        Group {
                            if session.isSigningIn { ProgressView().tint(.white) }
                            else { Label("Войти", systemImage: "arrow.right") }
                        }
                        .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(SrezButtonStyle(primary: true))
                    .disabled(!canSignIn)
                }
                .padding(20)
                .frame(maxWidth: 420)
                .srezPanel(radius: 24, fill: SrezStyle.card, border: SrezStyle.accent.opacity(0.5), lineWidth: 2)
                .shadow(color: SrezStyle.oliveBorder.opacity(0.20), radius: 12, y: 4)
                .padding(.horizontal, 16)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
              }
              .scrollIndicators(.hidden)
              .scrollDismissesKeyboard(.interactively)
            }
        }
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(SrezStyle.ink.opacity(0.7))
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
