import SwiftUI

struct SrezBrandLogo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var angle = 0.0
    @State private var lastSpin: ContinuousClock.Instant?
    @State private var lastTap: ContinuousClock.Instant?

    private struct Cycle: Equatable {
        let running: Bool
        let lastTap: ContinuousClock.Instant?
    }

    var body: some View {
        Button {
            guard !reduceMotion else { return }
            lastTap = .now
            spin()
        } label: {
            if reduceMotion {
                Image("BrandEmblem").resizable().scaledToFit()
            } else {
                BladeArtwork(angle: angle)
            }
        }
        .frame(width: 38, height: 38)
        .contentShape(.rect)
        .buttonStyle(SrezPressStyle())
        .accessibilityLabel("Фирменный знак «Срез»")
        .accessibilityHint(reduceMotion ? "" : "Повернуть лезвие")
        .disabled(reduceMotion)
        .task(id: Cycle(running: scenePhase == .active && !reduceMotion, lastTap: lastTap)) {
            guard scenePhase == .active, !reduceMotion else { return }
            do {
                try await Task.sleep(for: lastSpin == nil ? .milliseconds(450) : .milliseconds(1500))
                while !Task.isCancelled {
                    spin()
                    try await Task.sleep(for: .milliseconds(1500))
                }
            } catch {}
        }
    }

    private func spin() {
        let now = ContinuousClock.now
        if let lastSpin, lastSpin.duration(to: now) < .milliseconds(620) { return }
        lastSpin = now
        withAnimation(.timingCurve(0.34, 1.35, 0.64, 1, duration: 0.62)) { angle += 180 }
    }
}

private nonisolated struct BladeArtwork: View, Animatable {
    var angle: Double

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let phase = (angle.truncatingRemainder(dividingBy: 180) + 180).truncatingRemainder(dividingBy: 180)
        let opacity = min(1, min(phase, 180 - phase) / 15)
        ZStack {
            emblem
            if opacity > 0 {
                Canvas { context, size in
                    let scale = size.width / 512
                    let blade = BladeShape().path(in: CGRect(origin: .zero, size: size))
                    let stroke = blade.strokedPath(.init(lineWidth: 7 * scale))
                    let repair = blade.union(stroke)
                    context.drawLayer { layer in
                        layer.clip(to: repair)
                        let texture = GraphicsContext.Shading.tiledImage(
                            Image("BrandEmblem"),
                            sourceRect: CGRect(x: 323.0 / 512, y: 257.0 / 512, width: 86.0 / 512, height: 86.0 / 512),
                            scale: scale
                        )
                        layer.fill(repair, with: texture)
                        let column = Path(CGRect(x: 249 * scale, y: 135 * scale, width: 22 * scale, height: 243 * scale))
                        layer.fill(column, with: .linearGradient(
                            Gradient(colors: [.init(red: 0.22, green: 0.22, blue: 0.18),
                                              .init(red: 0.91, green: 0.90, blue: 0.86),
                                              .init(red: 0.38, green: 0.37, blue: 0.31)]),
                            startPoint: CGPoint(x: 249 * scale, y: 0), endPoint: CGPoint(x: 271 * scale, y: 0)
                        ))
                    }
                }
                .opacity(opacity)
                emblem.clipShape(BladeShape()).rotationEffect(.degrees(angle)).opacity(opacity)
            }
        }
        .shadow(color: SrezStyle.olive.opacity(0.5), radius: 6, y: 2)
        .accessibilityHidden(true)
    }

    private var emblem: some View {
        Image("BrandEmblem").resizable().scaledToFit()
    }
}

private struct BladeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let path = Path { p in
            p.move(to: CGPoint(x: 83, y: 449))
            p.addCurve(to: CGPoint(x: 185, y: 277), control1: CGPoint(x: 106, y: 393), control2: CGPoint(x: 139, y: 329))
            p.addCurve(to: CGPoint(x: 303, y: 173), control1: CGPoint(x: 220, y: 235), control2: CGPoint(x: 257, y: 205))
            p.addCurve(to: CGPoint(x: 429, y: 63), control1: CGPoint(x: 357, y: 135), control2: CGPoint(x: 399, y: 101))
            p.addCurve(to: CGPoint(x: 334, y: 179), control1: CGPoint(x: 413, y: 99), control2: CGPoint(x: 377, y: 140))
            p.addCurve(to: CGPoint(x: 213, y: 279), control1: CGPoint(x: 289, y: 220), control2: CGPoint(x: 250, y: 247))
            p.addCurve(to: CGPoint(x: 83, y: 449), control1: CGPoint(x: 157, y: 327), control2: CGPoint(x: 110, y: 400))
            p.closeSubpath()
            p.move(to: CGPoint(x: 83, y: 449))
            p.addCurve(to: CGPoint(x: 210, y: 318), control1: CGPoint(x: 110, y: 402), control2: CGPoint(x: 157, y: 358))
            p.addCurve(to: CGPoint(x: 338, y: 206), control1: CGPoint(x: 258, y: 282), control2: CGPoint(x: 299, y: 246))
            p.addCurve(to: CGPoint(x: 429, y: 63), control1: CGPoint(x: 377, y: 166), control2: CGPoint(x: 409, y: 110))
            p.addCurve(to: CGPoint(x: 351, y: 211), control1: CGPoint(x: 412, y: 117), control2: CGPoint(x: 387, y: 162))
            p.addCurve(to: CGPoint(x: 219, y: 331), control1: CGPoint(x: 311, y: 263), control2: CGPoint(x: 267, y: 297))
            p.addCurve(to: CGPoint(x: 83, y: 449), control1: CGPoint(x: 162, y: 369), control2: CGPoint(x: 111, y: 410))
            p.closeSubpath()
        }
        return path.applying(.init(scaleX: rect.width / 512, y: rect.height / 512))
    }
}
