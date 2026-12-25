import SwiftUI

/// Everything there is, with two switches and one button.
struct MoveView: View {
    @EnvironmentObject private var flow: Flow
    @ObservedObject private var plan = MovePlan.shared
    @ObservedObject private var link = AndroidLink.shared

    var body: some View {
        VStack(spacing: Theme.isSmall ? 12 : 18) {
            ScreenHeader(title: Text("All my photos")) {
                plan.reset()
                flow.go(link.state == .linked ? .linked : .sendWhat)
            }
            switch plan.access {
            case .denied: denied
            case .asking, .some, .all:
                if plan.isReady { choice } else { counting }
            }
        }
        .padding(20)
        .task { await plan.load() }
        // Back from Settings, where the person may have allowed more.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await plan.load() }
        }
    }

    @ViewBuilder
    private var counting: some View {
        Spacer()
        Pulse(size: Theme.size(250)) {
            Image(systemName: "photo.stack").font(.system(size: Theme.size(64), weight: .bold))
        }
        Text("Looking at your photos…").font(.system(size: 24, weight: .bold)).multilineTextAlignment(.center)
        Spacer()
    }

    @ViewBuilder
    private var denied: some View {
        Spacer()
        Hint(symbol: "photo.stack", text: Text("To move them all, Barq has to see your photos. Open Settings and allow all photos."))
        BigButton(title: "Open Settings", symbol: "gear") { openAppSettings() }
        Spacer()
    }

    @ViewBuilder
    private var choice: some View {
        CountTile(count: plan.photos, title: "Photos", symbol: "photo.on.rectangle.angled", isOn: $plan.wantsPhotos)
        CountTile(count: plan.videos, title: "Videos", symbol: "video", isOn: $plan.wantsVideos)
        if plan.count > 0 { Pill(text: plan.summary(android: link.state == .linked)) }
        if plan.access == .some {
            Button { openAppSettings() } label: {
                Hint(symbol: "exclamationmark", text: Text("Barq can only see some of your photos. Tap here to allow all of them."))
            }
            .buttonStyle(PressStyle())
            .foregroundStyle(Theme.ink)
        } else {
            Hint(symbol: "powerplug", text: Text("Plug in both phones, and keep Barq open until it’s done."))
        }
        if plan.hasMovedBefore {
            Button {
                Haptics.tap()
                plan.onlyNew.toggle()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: plan.onlyNew ? "checkmark.circle.fill" : "circle").font(.system(size: 26, weight: .bold))
                    Text("Only what that phone doesn’t have yet").font(.system(size: 17, weight: .semibold))
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityAddTraits(plan.onlyNew ? .isSelected : [])
        }
        BigButton(title: link.state == .linked ? "Send" : "Next") {
            plan.isChosen = true
            if link.state == .linked { plan.start(to: .android) } else { flow.go(.sendWho) }
        }
        .disabled(plan.count == 0)
        .opacity(plan.count == 0 ? 0.3 : 1)
    }
}

/// A big number that can be switched on and off.
private struct CountTile: View {
    let count: Int
    let title: LocalizedStringKey
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            Haptics.tap()
            isOn.toggle()
        } label: {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.system(size: Theme.size(40), weight: .bold)).frame(width: Theme.size(64))
                VStack(alignment: .leading, spacing: 0) {
                    Text(count, format: .number.grouping(.automatic))
                        .font(.system(size: Theme.size(46), weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 34, weight: .bold))
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3))
            .opacity(isOn ? 1 : 0.35)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The way in, under the two big buttons.
struct MovePill: View {
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "photo.stack").font(.system(size: 20, weight: .bold))
                Text("All my photos").font(.system(size: 18, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: Theme.isSmall ? 48 : 56)
            .background(Theme.card, in: Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

/// What a move says in words, under the ring and at the end.
struct MoveWords: View {
    let transfer: ActiveTransfer
    let move: ActiveTransfer.Move

    var body: some View {
        switch transfer.phase {
        case .waiting, .transferring:
            Text("\(move.done.formatted()) of \(move.items.formatted())")
                .font(.system(size: 26, weight: .heavy))
                .monospacedDigit()
        case .done:
            if move.left > 0 {
                if transfer.direction == .received {
                    Hint(symbol: "exclamationmark", text: Text("\(move.left.formatted()) stayed on the other phone."))
                } else if move.inCloud > 0 {
                    Hint(symbol: "icloud", text: Text("\(move.inCloud.formatted()) are only in iCloud, so they stayed."))
                } else {
                    Hint(symbol: "exclamationmark", text: Text("\(move.left.formatted()) couldn’t be read, so they stayed."))
                }
            }
        case .failed:
            if move.done > 0 {
                Hint(symbol: "checkmark", text: Text("\(move.done.formatted()) are already there. Next time only the rest goes."))
            }
        }
    }
}
