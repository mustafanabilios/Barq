import SwiftUI

/// What changed, once after every update. Rewritten for each version: a row for everything people will notice,
/// and one row for all the small things together.
struct WhatsNewView: View {
    /// The version these rows are about. The build stops when it isn't the version of the app.
    static let version = "1.3"

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Theme.isSmall ? 14 : 22) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: Theme.size(44), weight: .bold))
                        .foregroundStyle(Theme.inverse)
                        .frame(width: Theme.size(96), height: Theme.size(96))
                        .background(Theme.ink, in: Circle())
                        .padding(.top, 34)
                        .accessibilityHidden(true)
                    VStack(spacing: 10) {
                        Text("What’s New").font(.system(size: Theme.size(40), weight: .heavy)).multilineTextAlignment(.center)
                        Pill(text: "Barq " + Self.version)
                    }
                    .padding(.bottom, 6)
                    row(0, "photo.stack", "All your photos, in one tap", "Got a new phone? Move every photo and video to it, iPhone or Android, with their dates.")
                    row(1, "arrow.clockwise", "It goes on where it stopped", "Stop whenever you like. Next time only what is missing goes.")
                    row(2, "sparkles", "Polishing up the app to the perfect experience", "Lost connections come back faster, and many small fixes.")
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            BigButton(title: "Let’s go") { dismiss() }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
        }
        .background(Theme.page.ignoresSafeArea())
        .onAppear { shown = true }
    }

    private func row(_ index: Int, _ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.inverse)
                .frame(width: 50, height: 50)
                .background(Theme.ink, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 20, weight: .bold))
                Text(detail).font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .opacity(shown || calm ? 1 : 0)
        .offset(y: shown || calm ? 0 : 24)
        .animation(.spring(duration: 0.55, bounce: 0.25).delay(0.12 + Double(index) * 0.09), value: shown)
    }
}
