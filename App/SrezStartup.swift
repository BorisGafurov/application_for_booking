import SwiftUI

struct SrezStartup: View {
    let onFinish: () -> Void

    @State private var dialProgress = 0.0
    @State private var haloOpacity = 0.0
    @State private var haloScale = 0.65
    @State private var emblemOpacity = 0.0
    @State private var emblemAngle = -32.0
    @State private var emblemScale = 0.54
    @State private var glintX = -0.68
    @State private var glintOpacity = 0.0
    @State private var titleVisible = false
    @State private var captionVisible = false
    @State private var ruleVisible = false
    @State private var fading = false

    private static let dialDuration = 1.7
    private static let fadeDuration = 0.5

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width * 0.48, proxy.size.height * 0.42, 212)
            ZStack {
                SrezStyle.canvas
                RadialGradient(colors: [SrezStyle.accent.opacity(0.09), .clear],
                               center: .init(x: 0.5, y: 0.38), startRadius: 0, endRadius: proxy.size.height * 0.45)
                RadialGradient(colors: [SrezStyle.olive.opacity(0.13), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: proxy.size.height * 0.38)
                Image("BrandCover")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .opacity(0.1)

                VStack(spacing: 0) {
                    dial(size).padding(.bottom, 28)
                    Text("СРЕЗ")
                        .font(.system(size: min(max(41.6, proxy.size.width * 0.10), 72), weight: .heavy))
                        .tracking(min(max(41.6, proxy.size.width * 0.10), 72) * 0.16)
                        .foregroundStyle(SrezStyle.ink)
                        .offset(y: titleVisible ? 0 : 12)
                        .opacity(titleVisible ? 1 : 0)
                    Text("МУЖСКОЙ ПАРИКМАХЕР • САРАТОВ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(2.4)
                        .foregroundStyle(SrezStyle.ink.opacity(0.65))
                        .padding(.top, 12)
                        .offset(y: captionVisible ? 0 : 12)
                        .opacity(captionVisible ? 1 : 0)
                    Rectangle().fill(SrezStyle.accent.opacity(0.7))
                        .frame(width: 64, height: 1)
                        .scaleEffect(x: ruleVisible ? 1 : 0.3)
                        .opacity(ruleVisible ? 1 : 0)
                        .padding(.top, 24)
                }
                .offset(y: -8)
            }
        }
        .ignoresSafeArea()
        .opacity(fading ? 0 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Срез — мужской парикмахер, Саратов")
        .task { await play() }
    }

    private func dial(_ size: CGFloat) -> some View {
        let dial = size * 1.24
        let inner = dial * 102 / 120
        let outer = dial * 110 / 120
        let strokeScale = dial / 120
        return ZStack {
            RadialGradient(stops: [
                .init(color: SrezStyle.accent.opacity(0.28), location: 0),
                .init(color: SrezStyle.accent.opacity(0.13), location: 0.52),
                .init(color: .clear, location: 1)
            ], center: .center, startRadius: 0, endRadius: size * 0.92)
            .frame(width: size * 1.84, height: size * 1.84)
            .scaleEffect(haloScale)
            .opacity(haloOpacity)

            Circle().strokeBorder(SrezStyle.accent.opacity(0.3), lineWidth: strokeScale * 0.6)
                .frame(width: outer, height: outer)
            Circle().trim(from: 0, to: dialProgress)
                .stroke(SrezStyle.accent, lineWidth: strokeScale * 1.5)
                .rotationEffect(.degrees(-90))
                .frame(width: outer, height: outer)
            Circle().stroke(SrezStyle.ink.opacity(0.28),
                            style: .init(lineWidth: strokeScale * 0.8, dash: [strokeScale, 3.25 * strokeScale]))
                .frame(width: inner, height: inner)

            arc(trim: 0.125, start: 180, turns: 2, stroke: 1.2 * strokeScale, size: inner)
            arc(trim: 0.125, start: 0, turns: 4, stroke: 0.95 * strokeScale, size: inner)

            Image("BrandEmblem")
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .background(Color(red: 0.078, green: 0.09, blue: 0.063))
                .overlay {
                    RadialGradient(colors: [.white.opacity(0.55), .yellow.opacity(0.14), .clear],
                                   center: .center, startRadius: 0, endRadius: size / 2)
                    .scaleEffect(x: 0.34)
                    .rotationEffect(.degrees(24))
                    .offset(x: size * glintX)
                    .opacity(glintOpacity)
                }
                .clipShape(.circle)
                .rotationEffect(.degrees(emblemAngle))
                .scaleEffect(emblemScale)
                .opacity(emblemOpacity)
        }
        .frame(width: size, height: size)
    }

    private func arc(trim: CGFloat, start: Double, turns: Double, stroke: CGFloat, size: CGFloat) -> some View {
        Circle().trim(from: 0, to: trim)
            .stroke(SrezStyle.ink.opacity(0.62), style: .init(lineWidth: stroke, lineCap: .round))
            .rotationEffect(.degrees(start + 360 * turns * dialProgress))
            .frame(width: size, height: size)
    }

    private func play() async {
        let copy = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.59)
        withAnimation(.linear(duration: Self.dialDuration)) { dialProgress = 1 }
        withAnimation(.timingCurve(0.2, 0.68, 0.24, 1, duration: 0.46).delay(0.14)) {
            emblemOpacity = 1
            emblemAngle = 5
            emblemScale = 1.045
        }
        withAnimation(copy.delay(0.47)) { titleVisible = true }
        withAnimation(copy.delay(0.63)) { captionVisible = true }
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.57).delay(0.77)) { ruleVisible = true }

        do {
            try await Task.sleep(for: .milliseconds(460))
            withAnimation(.easeOut(duration: 0.44)) { haloOpacity = 0.9 }
            withAnimation(.easeOut(duration: 1.2)) { haloScale = 1.08 }
            try await Task.sleep(for: .milliseconds(140))
            withAnimation(.timingCurve(0.2, 0.68, 0.24, 1, duration: 0.33)) {
                emblemAngle = 0
                emblemScale = 1
            }
            try await Task.sleep(for: .milliseconds(150))
            withAnimation(.timingCurve(0.32, 0, 0.26, 1, duration: 0.86)) { glintX = 0.68 }
            withAnimation(.easeOut(duration: 0.39)) { glintOpacity = 1 }
            try await Task.sleep(for: .milliseconds(150))
            withAnimation(.easeOut(duration: 0.76)) { haloOpacity = 0.35 }
            try await Task.sleep(for: .milliseconds(240))
            withAnimation(.easeOut(duration: 0.47)) { glintOpacity = 0 }
            try await Task.sleep(for: .milliseconds(560))
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: Self.fadeDuration)) { fading = true }
            try await Task.sleep(for: .milliseconds(500))
            onFinish()
        } catch {
            return
        }
    }
}
