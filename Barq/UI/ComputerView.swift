import SwiftUI

/// A computer needs no app: it opens a page that lives on this iPhone.
struct ComputerView: View {
    @EnvironmentObject private var flow: Flow
    @ObservedObject var selection: SendSelection
    @ObservedObject private var web = WebShareCenter.shared
    @ObservedObject private var background = BackgroundActivity.shared
    @ObservedObject private var review = ReviewMoment.shared

    var body: some View {
        VStack(spacing: 16) {
            ScreenHeader(title: Text("Computer")) { flow.goHome() }
            ScrollView {
                VStack(spacing: 18) {
                    if !web.clients.isEmpty {
                        connected
                    } else if web.status == .running, web.address == nil {
                        Hint(symbol: "wifi", text: Text("Put the iPhone and the computer on the same Wi‑Fi, or turn on Personal Hotspot."))
                    } else {
                        address
                    }
                    if fraction != nil { LeaveHint() }
                    ReviewNote()
                    if review.step == nil { way }
                    uploads
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            if !web.clients.isEmpty {
                BigButton(title: "Send something else", symbol: "plus", filled: false) { flow.go(.sendWhat) }
            }
        }
        .padding(20)
        .alert(Text("Connect to \(visitor)?"), isPresented: Binding(get: { web.pending != nil }, set: { _ in })) {
            Button("Yes") { web.resolvePending(allow: true) }
            Button("No", role: .cancel) { web.resolvePending(allow: false) }
        }
        .onChange(of: review.isDue) { _, due in if due { review.screenIsDone() } }
        .onDisappear { review.leave() }
        .onAppear {
            #if DEBUG
            if Demo.isOn { return }
            #endif
            web.start()
            let files = selection.take()
            if !files.isEmpty { web.offer(files) }
        }
    }

    private var visitor: String { web.pending?.label ?? "" }
    private var computer: String { web.clients.last?.label ?? "" }

    /// Step one: the short address, as big as it fits.
    private var address: some View {
        VStack(spacing: 14) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: Theme.size(74), weight: .semibold))
                .padding(.vertical, 6)
                .accessibilityHidden(true)
            Text("On the computer, open the browser and type")
                .font(.system(size: 22, weight: .bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 6) {
                typed(web.typedName ?? web.typedAddress ?? "…", size: 34)
                // The name doesn't get through every router. The number always does.
                if web.typedName != nil, let number = web.typedAddress { typed(number, size: 19).foregroundStyle(Theme.muted) }
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
    }

    private func typed(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
    }

    /// Step two: what the computer is doing.
    private var connected: some View {
        VStack(spacing: 14) {
            ZStack {
                ProgressRing(fraction: fraction ?? (web.delivery?.done == true ? 1 : 0), lineWidth: 18)
                VStack(spacing: 4) {
                    if let fraction {
                        Text(verbatim: "\(Int(fraction * 100))%").font(.system(size: 52, weight: .heavy)).monospacedDigit()
                        Text(Format.speed(max(web.receiveSpeed, web.sendSpeed))).font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.muted)
                    } else if web.delivery?.done == true {
                        Image(systemName: "checkmark").font(.system(size: 70, weight: .heavy))
                    } else {
                        Image(systemName: "laptopcomputer").font(.system(size: 60, weight: .semibold))
                    }
                }
            }
            .frame(width: Theme.size(230), height: Theme.size(230))
            Text(verbatim: computer).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.muted)
            message
                .font(.system(size: 24, weight: .heavy))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var message: Text {
        if let delivery = web.delivery { return delivery.done ? Text("Done!") : Text(Format.bytes(delivery.sent) + " / " + Format.bytes(delivery.bytes)) }
        if web.uploadFraction != nil { return Text("Receiving from \(computer)") }
        return web.offered.isEmpty ? Text("On the computer, drop the files into the page") : Text("Now click Save on the computer")
    }

    /// Between 0 and 1 while something moves.
    private var fraction: Double? {
        if let delivery = web.delivery, !delivery.done { return delivery.fraction }
        return web.uploadFraction
    }

    @ViewBuilder
    private var way: some View {
        if web.linkSpeed > 0 { Pill(text: Format.speed(web.linkSpeed), symbol: "bolt.fill") }
        if fraction != nil, background.canLeave {
            // One piece of advice at a time, and the way can't be changed now.
        } else if web.isDirectLink {
            Hint(symbol: "cable.connector", text: Text("Connected directly, without a router. The fastest way."))
        } else if web.status == .running {
            VStack(alignment: .leading, spacing: 8) {
                Hint(symbol: "cable.connector", text: Text("The fastest way is the cable"))
                Text("Turn on Personal Hotspot in Settings, then connect the iPhone to the computer with its cable. The address changes by itself.")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }
        }
    }

    private var uploads: some View {
        VStack(spacing: 14) {
            ForEach(web.uploads.suffix(30).reversed()) { upload in
                HStack(spacing: 12) {
                    Image(systemName: upload.done ? "checkmark" : "arrow.down")
                        .font(.system(size: 17, weight: .bold)).frame(width: 40, height: 40).background(Theme.card, in: Circle())
                    Text(verbatim: upload.name).font(.system(size: 17, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(Format.bytes(upload.size)).font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
        }
    }
}

/// The two other ways, at the bottom of Send and Receive. Small, because most people send from iPhone to iPhone.
struct OtherDevices: View {
    @EnvironmentObject private var flow: Flow
    var computer = true

    var body: some View {
        VStack(spacing: 12) {
            if computer { Text("Other phone or computer").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.muted) }
            HStack(spacing: 12) {
                BigButton(title: "Android", symbol: "qrcode.viewfinder", filled: false) { flow.go(.android) }
                if computer { BigButton(title: "Computer", symbol: "laptopcomputer", filled: false) { flow.go(.computer) } }
            }
        }
    }
}
