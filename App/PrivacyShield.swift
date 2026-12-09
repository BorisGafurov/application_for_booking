import SwiftUI
import UIKit

/// Covers the whole window while the app is not active.
///
/// The in-hierarchy rectangle in `SrezMasterApp` cannot cover a presented
/// `.sheet`, so the app-switcher snapshot showed the sheet contents. This view
/// installs the shield directly on the key window, above every presentation.
struct PrivacyShield: UIViewControllerRepresentable {
    let isVisible: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.setVisible(isVisible)
    }

    final class Controller: UIViewController {
        private let shield = UIView()

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
            shield.backgroundColor = UIColor(SrezStyle.canvas)
            shield.isAccessibilityElement = false
            shield.isHidden = true
        }

        func setVisible(_ visible: Bool) {
            guard let window = view.window ?? Self.keyWindow else { return }
            if visible {
                if shield.superview !== window {
                    shield.removeFromSuperview()
                    shield.translatesAutoresizingMaskIntoConstraints = false
                    window.addSubview(shield)
                    NSLayoutConstraint.activate([
                        shield.leadingAnchor.constraint(equalTo: window.leadingAnchor),
                        shield.trailingAnchor.constraint(equalTo: window.trailingAnchor),
                        shield.topAnchor.constraint(equalTo: window.topAnchor),
                        shield.bottomAnchor.constraint(equalTo: window.bottomAnchor),
                    ])
                }
                window.bringSubviewToFront(shield)
                shield.isHidden = false
            } else {
                shield.isHidden = true
                shield.removeFromSuperview()
            }
        }

        private static var keyWindow: UIWindow? {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)
        }
    }
}
