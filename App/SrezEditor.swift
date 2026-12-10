import SwiftUI

struct SrezEditor<Content: View>: View {
    let title: String
    let icon: String
    var subtitle: String?
    var confirmation = "Сохранить"
    let saving: Bool
    let canSave: Bool
    let error: String?
    let dismiss: () -> Void
    let save: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            SrezSheetHeader(title: title, icon: icon, subtitle: subtitle, disabled: saving, dismiss: dismiss)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let error {
                        Label(error, systemImage: "exclamationmark.circle")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(SrezStyle.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .srezPanel(radius: 12, border: SrezStyle.danger.opacity(0.6))
                    }
                    content.disabled(saving)
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            Divider()
            HStack(spacing: 10) {
                Button(action: dismiss) {
                    Label("Отмена", systemImage: "xmark").frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(SrezButtonStyle())
                .disabled(saving)
                Button(action: save) {
                    Group {
                        if saving {
                            ProgressView().tint(.white)
                        } else {
                            Label(confirmation, systemImage: "checkmark")
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(SrezButtonStyle(primary: true))
                .disabled(!canSave || saving)
            }
            .padding(16)
        }
        .background(SrezStyle.card)
        .presentationBackground(SrezStyle.card)
        .interactiveDismissDisabled(saving)
    }
}

struct SrezSheetHeader: View {
    let title: String
    let icon: String
    var subtitle: String?
    var disabled = false
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(SrezStyle.accent)
                    .frame(width: 42, height: 42)
                    .srezPanel(radius: 12, fill: SrezStyle.accent.opacity(0.12), border: SrezStyle.accent.opacity(0.35))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.uppercased())
                        .font(.system(size: 18, weight: .heavy))
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button("Закрыть", systemImage: "xmark", action: dismiss)
                    .labelStyle(.iconOnly)
                    .buttonStyle(SrezButtonStyle())
                    .disabled(disabled)
            }
            .padding(16)
            Divider()
        }
    }
}

struct SrezEditorFields<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(0.55)
                .foregroundStyle(SrezStyle.olive)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}
