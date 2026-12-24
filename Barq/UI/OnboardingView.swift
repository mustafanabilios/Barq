import SwiftUI

/// The first time: three reasons to keep Barq, then how it works. White on black, as if the lightning
/// that opened the app were still in the air.
struct OnboardingView: View {
    let done: () -> Void
    @State private var page = 0
    private static let count = 4

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button(action: done) {
                    Text("Skip")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                }
                .opacity(page == Self.count - 1 ? 0 : 1)
            }
            TabView(selection: $page) {
                ForEach(0..<Self.count, id: \.self) { index in
                    content(index).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 9) {
                ForEach(0..<Self.count, id: \.self) { index in
                    Capsule()
                        .fill(Theme.ink.opacity(index == page ? 1 : 0.28))
                        .frame(width: index == page ? 26 : 9, height: 9)
                }
            }
            .animation(.snappy(duration: 0.3), value: page)
            .padding(.vertical, Theme.isSmall ? 12 : 20)
            .accessibilityHidden(true)
            BigButton(title: page == Self.count - 1 ? "Start" : "Next") {
                if page == Self.count - 1 { done() } else { withAnimation(.snappy(duration: 0.4)) { page += 1 } }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Theme.page.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        #if DEBUG
        .onAppear { page = Demo.page ?? 0 }
        #endif
    }

    @ViewBuilder
    private func content(_ index: Int) -> some View {
        let showing = page == index
        switch index {
        case 0:
            OnboardingPage(title: "Big videos. In seconds.", detail: "Files jump straight from phone to phone, in full quality.") {
                TravellingPicture(playing: showing)
            }
        case 1:
            OnboardingPage(title: "Two phones. That’s all.", detail: "It works at home, on the road, anywhere.") {
                NothingNeeded(playing: showing)
            }
        case 2:
            OnboardingPage(title: "iPhone and Android", detail: "Both ways. If the link drops, it carries on by itself.") {
                BothWays(playing: showing)
            }
        default:
            OnboardingPage(title: "This is how", detail: nil) { HowTo(playing: showing) }
        }
    }
}

private struct OnboardingPage<Picture: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey?
    @ViewBuilder let picture: Picture

    var body: some View {
        VStack(spacing: Theme.isSmall ? 10 : 16) {
            picture.frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(title)
                .font(.system(size: Theme.size(40), weight: .heavy))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail)
                    .font(.system(size: Theme.isSmall ? 17 : 20, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 28)
        .foregroundStyle(Theme.ink)
    }
}

// MARK: 1. A picture travels, exactly as it does in a real transfer

private struct TravellingPicture: View {
    let playing: Bool
    @State private var round = 0
    @State private var ready = DotPipeline.shared != nil

    var body: some View {
        GeometryReader { space in
            if playing, ready {
                PictureTrip(sending: round % 2 == 0, size: space.size) { round += 1 }.id(round)
            } else {
                Image(uiImage: Poster.sample.image)
                    .resizable()
                    .aspectRatio(Poster.aspect, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(playing ? 1 : 0)
            }
        }
        .accessibilityHidden(true)
        .task {
            // The very first launch: the drawing may still be getting ready.
            while !ready, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                ready = DotPipeline.shared != nil
            }
        }
    }
}

/// Once: away, or in and back to colour.
private struct PictureTrip: View {
    let sending: Bool
    let size: CGSize
    let done: () -> Void

    @StateObject private var stage = StageModel()
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var spot = PictureSpot()
    @State private var running = false
    @State private var began = Date()
    @State private var struckAt: Date?

    private static let seconds = 1.9

    var body: some View {
        let gap = size.height * 0.24
        let height = max(1, min(size.height - gap - 8, (size.width - 24) / Poster.aspect))
        let place = CGRect(x: (size.width - height * Poster.aspect) / 2, y: gap, width: height * Poster.aspect, height: height)
        ZStack(alignment: .top) {
            DotStage(scene: scene, spot: placed(place), model: stage) { running ? Date().timeIntervalSince(began) / Self.seconds : 0 }
            Strike(sending: sending, start: struckAt).frame(height: gap)
            if !sending {
                Image(uiImage: Poster.sample.image)
                    .resizable()
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .frame(width: place.width, height: place.height)
                    .offset(y: gap)
                    .opacity(stage.revealed ? 1 : 0)
                    .animation(.easeInOut(duration: 0.5).delay(0.5), value: stage.revealed)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .task {
            try? await Task.sleep(nanoseconds: sending ? 900_000_000 : 50_000_000)
            guard !Task.isCancelled else { return }
            if !calm { struckAt = Date() }
            running = true
            began = Date().addingTimeInterval(calm ? 0 : 0.3)
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            struckAt = nil
            if !sending { try? await Task.sleep(nanoseconds: 2_600_000_000) }
            guard !Task.isCancelled else { return }
            done()
        }
    }

    private var scene: DotStage.Scene {
        DotStage.Scene(poster: .sample, top: 0, dark: true, sending: sending, running: running, late: false, done: running, held: false, calm: calm)
    }

    private func placed(_ rect: CGRect) -> PictureSpot {
        spot.rect = rect
        return spot
    }
}

// MARK: 2. Everything other ways ask for, struck out one by one

private struct NothingNeeded: View {
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var struck = 0

    private static let things: [(symbol: String, name: LocalizedStringKey)] = [
        ("cable.connector", "Cable"), ("globe", "Internet"), ("person.crop.circle", "Account"), ("megaphone", "Ads"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.isSmall ? 12 : 22) {
            ForEach(Self.things.indices, id: \.self) { index in
                let gone = index < struck
                HStack(spacing: 18) {
                    Image(systemName: Self.things[index].symbol)
                        .font(.system(size: Theme.size(34), weight: .bold))
                        .frame(width: 52)
                    Text(Self.things[index].name)
                        .font(.system(size: Theme.size(46), weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .overlay {
                    // A small bolt goes through it.
                    Slash()
                        .trim(from: 0, to: gone ? 1 : 0)
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                        .padding(.horizontal, -10)
                        .animation(.easeOut(duration: 0.18), value: gone)
                }
                .opacity(gone ? 0.42 : 1)
                .animation(.easeOut(duration: 0.4).delay(0.12), value: gone)
            }
        }
        .accessibilityHidden(true)
        .task(id: playing) {
            struck = 0
            guard playing else { return }
            if calm { struck = Self.things.count; return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            for index in 1...Self.things.count {
                guard !Task.isCancelled else { return }
                struck = index
                Haptics.strike()
                try? await Task.sleep(nanoseconds: 420_000_000)
            }
        }
    }

    private struct Slash: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY + 5))
                path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.52, y: rect.midY - 9))
                path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.46, y: rect.midY + 9))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY - 5))
            }
        }
    }
}

// MARK: 3. Dots run both ways between two phones

private struct BothWays: View {
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(paused: !playing || calm)) { context in
            Canvas { canvas, size in
                draw(&canvas, size, calm ? 0.4 : context.date.timeIntervalSinceReferenceDate)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func draw(_ canvas: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        let height = min(size.height * 0.62, size.width * 0.72)
        let width = height * 0.49
        let middle = size.height * 0.52
        let left = CGRect(x: size.width * 0.02, y: middle - height / 2, width: width, height: height)
        let right = CGRect(x: size.width * 0.98 - width, y: middle - height / 2, width: width, height: height)
        let ink = GraphicsContext.Shading.color(Theme.ink)

        for (frame, isPhone) in [(left, true), (right, false)] {
            let corner = width * (isPhone ? 0.2 : 0.13)
            canvas.stroke(Path(roundedRect: frame, cornerRadius: corner, style: .continuous), with: ink, lineWidth: 5)
            if isPhone {
                canvas.fill(Path(roundedRect: CGRect(x: frame.midX - width * 0.16, y: frame.minY + height * 0.045, width: width * 0.32, height: height * 0.045), cornerRadius: height * 0.0225), with: ink)
            } else {
                let radius = width * 0.045
                canvas.fill(Path(ellipseIn: CGRect(x: frame.midX - radius, y: frame.minY + height * 0.05, width: radius * 2, height: radius * 2)), with: ink)
            }
            let name = canvas.resolve(Text(verbatim: isPhone ? "iPhone" : "Android").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.ink))
            canvas.draw(name, at: CGPoint(x: frame.midX, y: frame.maxY + 24))
        }

        // Two streams, one above the other, each with its own wave.
        let from = left.maxX - width * 0.42, to = right.minX + width * 0.42
        for way in 0..<2 {
            var dots = Path()
            for n in 0..<60 {
                let seed = n + way * 100
                let speed = 0.42 + Lightning.random(seed) * 0.16
                var along = (time * speed + Lightning.random(seed + 500)).truncatingRemainder(dividingBy: 1)
                let edge = min(1, min(along, 1 - along) * 6)
                let radius = (1.8 + Lightning.random(seed + 900) * 3.6) * edge
                if way == 1 { along = 1 - along }
                let x = from + (to - from) * along
                let lane = (Lightning.random(seed + 700) - 0.5) * height * 0.11
                let arch = sin(along * .pi) * height * 0.10
                let y = middle + (way == 0 ? -height * 0.13 - arch : height * 0.15 + arch) + lane
                dots.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
            canvas.fill(dots, with: ink)
        }
    }
}

// MARK: 4. How it works

private struct HowTo: View {
    let playing: Bool
    @State private var shown = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.isSmall ? 14 : 24) {
            step(1, "Open Barq on both phones") {
                HStack(spacing: 6) { phone; phone }
            }
            step(2, "One taps Send, the other Receive") {
                HStack(spacing: 6) {
                    tile("arrow.up", filled: true)
                    tile("arrow.down", filled: false)
                }
            }
            step(3, "Tap the person. Done!") {
                Avatar(name: "B", size: 54).overlay(alignment: .bottomTrailing) {
                    Image(systemName: "hand.tap.fill").font(.system(size: 26)).foregroundStyle(Theme.ink)
                        .shadow(color: Theme.page, radius: 0, x: 2, y: 2).offset(x: 12, y: 12)
                }
            }
        }
        .task(id: playing) {
            shown = 0
            guard playing else { return }
            for index in 1...3 {
                try? await Task.sleep(nanoseconds: index == 1 ? 250_000_000 : 350_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(duration: 0.45, bounce: 0.3)) { shown = index }
            }
        }
    }

    private func step<Picture: View>(_ number: Int, _ text: LocalizedStringKey, @ViewBuilder picture: () -> Picture) -> some View {
        HStack(spacing: 18) {
            picture().frame(width: 124, height: Theme.isSmall ? 70 : 92)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: Theme.isSmall ? 19 : 23, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .opacity(shown >= number ? 1 : 0)
        .offset(y: shown >= number ? 0 : 24)
    }

    private var phone: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(Theme.ink, lineWidth: 3)
            .frame(width: 32, height: 60)
            .overlay(BoltShape().fill(Theme.ink).frame(width: 22, height: 22))
    }

    private func tile(_ symbol: String, filled: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 22, weight: .heavy))
            .foregroundStyle(filled ? Theme.inverse : Theme.ink)
            .frame(width: 46, height: 54)
            .background {
                let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
                if filled { shape.fill(Theme.ink) } else { shape.strokeBorder(Theme.ink, lineWidth: 3) }
            }
    }
}
