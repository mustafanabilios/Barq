import SwiftUI
import UIKit

/// Black & white design system. Light mode: white page, black ink. Dark mode: the inverse.
enum Theme {
    static let page = Color(uiColor: .systemBackground)
    static let card = Color(uiColor: .secondarySystemBackground)
    static let raised = Color(uiColor: .tertiarySystemBackground)
    static let line = Color(uiColor: .separator)
    static let ink = Color.primary
    static let muted = Color.secondary
    /// The page color, used for text on top of an ink-filled button.
    static let inverse = Color(uiColor: .systemBackground)

    static let corner: CGFloat = 18
}

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, height: height)
    }

    private struct PrimaryButtonBody: View {
        let configuration: ButtonStyle.Configuration
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.inverse)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(Theme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.3)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.ink, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

extension View {
    func card(padding: CGFloat = 18) -> some View { modifier(CardModifier(padding: padding)) }
}

struct SectionHeader: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.muted)
            .textCase(.uppercase)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

/// The app mark: a bolt on an ink square.
struct BarqMark: View {
    var size: CGFloat = 44

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(Theme.ink)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "bolt.fill")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(Theme.inverse)
            )
    }
}

/// Initial-letter avatar for a device.
struct DeviceAvatar: View {
    let name: String
    var size: CGFloat = 44
    var filled = false

    var body: some View {
        Circle()
            .fill(filled ? Theme.ink : Theme.raised)
            .overlay(Circle().strokeBorder(Theme.line, lineWidth: filled ? 0 : 1))
            .frame(width: size, height: size)
            .overlay(
                Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(filled ? Theme.inverse : Theme.ink)
            )
    }
}

/// Concentric rings that slowly pulse: "this phone is visible".
struct RadarView: View {
    var size: CGFloat = 96
    var active = true
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1)
                    .scaleEffect(animate && active ? 1 : 0.35)
                    .opacity(animate && active ? 0 : 0.9)
                    .animation(
                        active ? .easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(index) * 0.8) : .default,
                        value: animate
                    )
            }
            Circle()
                .fill(Theme.ink)
                .frame(width: size * 0.42, height: size * 0.42)
                .overlay(
                    Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                        .font(.system(size: size * 0.17, weight: .semibold))
                        .foregroundStyle(Theme.inverse)
                )
        }
        .frame(width: size, height: size)
        .onAppear { animate = true }
    }
}

/// Monochrome progress ring.
struct ProgressRing: View {
    let fraction: Double
    var lineWidth: CGFloat = 10

    var body: some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, fraction))
                .stroke(Theme.ink, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.25), value: fraction)
        }
    }
}

struct FileRow: View {
    let name: String
    let size: Int64
    var trailing: AnyView? = nil

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.raised)
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: FileKind.of(name: name).symbol)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.ink)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(Format.bytes(size))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}
