import SwiftUI

/// Full-screen progress for the current iPhone-to-iPhone transfer.
struct TransferView: View {
    @ObservedObject private var center = TransferCenter.shared
    @ObservedObject private var wifi = WiFiMonitor.shared
    @State private var confirmCancel = false

    var body: some View {
        VStack(spacing: 0) {
            if let transfer = center.active {
                header(transfer)
                Spacer(minLength: 20)
                content(transfer)
                Spacer(minLength: 20)
                footer(transfer)
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
        .background(Theme.page.ignoresSafeArea())
        .confirmationDialog("Stop this transfer?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Stop transfer", role: .destructive) { center.cancelActive() }
            Button("Keep going", role: .cancel) {}
        }
    }

    // MARK: Header

    private func header(_ transfer: ActiveTransfer) -> some View {
        HStack(spacing: 12) {
            DeviceAvatar(name: transfer.peerName, size: 44, filled: true)
            VStack(alignment: .leading, spacing: 2) {
                (transfer.direction == .sent ? Text("Sending to") : Text("Receiving from"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .textCase(.uppercase)
                Text(transfer.peerName)
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
            }
            Spacer()
        }
    }

    // MARK: Body

    @ViewBuilder
    private func content(_ transfer: ActiveTransfer) -> some View {
        switch transfer.phase {
        case .waiting:
            VStack(spacing: 22) {
                RadarView(size: 180)
                Text("Waiting for \(transfer.peerName) to accept…")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(summary(transfer))
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        case .transferring:
            VStack(spacing: 28) {
                ZStack {
                    ProgressRing(fraction: transfer.fraction, lineWidth: 12)
                    VStack(spacing: 4) {
                        Text("\(Int(transfer.fraction * 100))%")
                            .font(.system(size: 56, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(Format.speed(transfer.speed))
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.muted)
                    }
                }
                .frame(width: 250, height: 250)

                HStack(spacing: 0) {
                    stat(Format.bytes(transfer.transferred), caption: "of \(Format.bytes(transfer.totalBytes))")
                    Divider().frame(height: 36)
                    stat(transfer.eta.map(Format.duration) ?? "—", caption: "left")
                    Divider().frame(height: 36)
                    stat("\(transfer.fileCount)", caption: transfer.fileCount == 1 ? "file" : "files")
                }
                .card(padding: 14)

                if transfer.wasOnWiFi, wifi.isOnWiFi, transfer.direction == .sent || transfer.totalBytes > 500_000_000 {
                    Label("Tip: disconnect Wi‑Fi in Control Center for more speed.", systemImage: "bolt")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
        case .done:
            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 88))
                    .symbolEffect(.bounce, value: transfer.phase == .done)
                Text("Done")
                    .font(.largeTitle.weight(.bold))
                Text(doneSummary(transfer))
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                if transfer.direction == .received {
                    VStack(spacing: 6) {
                        if transfer.savedToPhotos > 0 {
                            Label(transfer.savedToPhotos == 1 ? String(localized: "1 saved to Photos") : String(format: String(localized: "%d saved to Photos"), transfer.savedToPhotos), systemImage: "photo")
                        }
                        if transfer.savedToFiles > 0 {
                            Label(transfer.savedToFiles == 1 ? String(localized: "1 saved to Files") : String(format: String(localized: "%d saved to Files"), transfer.savedToFiles), systemImage: "folder")
                        }
                    }
                    .font(.subheadline.weight(.medium))
                }
                if transfer.wasOnWiFi, !wifi.isOnWiFi {
                    Label("Reconnect Wi‑Fi from Control Center when you’re ready.", systemImage: "wifi")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)
                }
            }
        case .failed(let message):
            VStack(spacing: 18) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 80))
                Text("Transfer stopped")
                    .font(.title2.weight(.bold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: Footer

    @ViewBuilder
    private func footer(_ transfer: ActiveTransfer) -> some View {
        switch transfer.phase {
        case .waiting:
            Button("Cancel") { center.cancelActive() }
                .buttonStyle(SecondaryButtonStyle())
        case .transferring:
            Button("Cancel") { confirmCancel = true }
                .buttonStyle(SecondaryButtonStyle())
        case .done:
            VStack(spacing: 10) {
                if transfer.direction == .received, transfer.savedToFiles > 0 {
                    Button {
                        openReceivedFolder()
                    } label: {
                        Label("Show in Files", systemImage: "folder")
                    }
                    .buttonStyle(SecondaryButtonStyle(height: 50))
                }
                if transfer.direction == .received, transfer.savedToPhotos > 0 {
                    Button {
                        if let url = URL(string: "photos-redirect://") { UIApplication.shared.open(url) }
                    } label: {
                        Label("Open Photos", systemImage: "photo")
                    }
                    .buttonStyle(SecondaryButtonStyle(height: 50))
                }
                Button("Done") { center.dismissActive() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        case .failed:
            Button("Close") { center.dismissActive() }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    // MARK: Helpers

    private func stat(_ value: String, caption: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func summary(_ transfer: ActiveTransfer) -> String {
        let files = transfer.fileCount == 1 ? String(localized: "1 file") : String(format: String(localized: "%d files"), transfer.fileCount)
        return "\(files) · \(Format.bytes(transfer.totalBytes))"
    }

    private func doneSummary(_ transfer: ActiveTransfer) -> String {
        var text = summary(transfer)
        if transfer.averageSpeed > 0 {
            text += " · " + String(format: String(localized: "avg %@"), Format.speed(transfer.averageSpeed))
        }
        return text
    }

    private func openReceivedFolder() {
        let path = FileStore.receivedFolder.path
        if let url = URL(string: "shareddocuments://" + (path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path)) {
            UIApplication.shared.open(url)
        }
    }
}

/// Shown when another iPhone wants to send something.
struct IncomingSheet: View {
    @ObservedObject private var center = TransferCenter.shared
    @ObservedObject private var wifi = WiFiMonitor.shared
    @State private var alwaysAccept = false

    var body: some View {
        if let request = center.incoming {
            VStack(spacing: 20) {
                DeviceAvatar(name: request.senderName, size: 72, filled: true)
                    .padding(.top, 32)
                VStack(spacing: 6) {
                    Text(request.senderName)
                        .font(.title2.weight(.bold))
                        .lineLimit(1)
                    Text(subtitle(request))
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }

                VStack(spacing: 10) {
                    ForEach(Array(request.files.prefix(5).enumerated()), id: \.offset) { _, file in
                        FileRow(name: file.name, size: file.size)
                    }
                    if request.files.count > 5 {
                        Text("+ \(request.files.count - 5) more")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .card(padding: 14)

                Toggle(isOn: $alwaysAccept) {
                    Text("Always accept from \(request.senderName)")
                        .font(.subheadline.weight(.medium))
                }
                .tint(Theme.ink)
                .padding(.horizontal, 4)

                if wifi.isOnWiFi, request.totalBytes > 500_000_000 {
                    Label("Tip: disconnect Wi‑Fi in Control Center for more speed.", systemImage: "bolt")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }

                Spacer(minLength: 0)

                VStack(spacing: 10) {
                    Button("Accept") { center.acceptIncoming(alwaysAccept: alwaysAccept) }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("Decline") { center.declineIncoming() }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)
            .presentationDetents([.large])
        } else {
            Color.clear
        }
    }

    private func subtitle(_ request: IncomingRequest) -> String {
        let action = request.files.count == 1
            ? String(localized: "wants to send you 1 file")
            : String(format: String(localized: "wants to send you %d files"), request.files.count)
        return "\(action) · \(Format.bytes(request.totalBytes))"
    }
}
