import PhotosUI
import SwiftUI

/// Files the user is about to send.
@MainActor
final class SendSelection: ObservableObject {
    struct Preparing: Equatable {
        var done: Int
        var total: Int
    }

    @Published private(set) var files: [OutgoingFile] = []
    @Published private(set) var preparing: Preparing?
    private var folder = FileStore.newFolder(in: FileStore.outgoingRoot)
    private var handedOff = false

    var totalBytes: Int64 { files.reduce(0) { $0 + $1.size } }

    func add(_ new: [OutgoingFile]) {
        files.append(contentsOf: new)
    }

    func addMedia(_ results: [PHPickerResult]) {
        guard !results.isEmpty else { return }
        preparing = Preparing(done: 0, total: results.count)
        let folder = self.folder
        Task {
            let loaded = await PickLoader.load(media: results, into: folder) { done, total in
                self.preparing = Preparing(done: done, total: total)
            }
            self.files.append(contentsOf: loaded)
            self.preparing = nil
        }
    }

    func addDocuments(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        preparing = Preparing(done: 0, total: urls.count)
        let folder = self.folder
        Task.detached(priority: .userInitiated) {
            let loaded = PickLoader.load(documents: urls, into: folder)
            await MainActor.run {
                self.files.append(contentsOf: loaded)
                self.preparing = nil
            }
        }
    }

    func remove(_ file: OutgoingFile) {
        files.removeAll { $0.id == file.id }
        try? FileManager.default.removeItem(at: file.url)
    }

    /// Gives the files to a transfer. They are cleaned up by whoever takes them.
    func handOff() -> [OutgoingFile] {
        handedOff = true
        return files
    }

    /// Deletes copies that were never sent.
    func discardIfUnused() {
        guard !handedOff else { return }
        for file in files { try? FileManager.default.removeItem(at: file.url) }
        files = []
    }
}

struct SendSheet: View {
    var initialFiles: [OutgoingFile] = []

    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @StateObject private var selection = SendSelection()
    @ObservedObject private var peers = PeerService.shared
    @ObservedObject private var wifi = WiFiMonitor.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var showMedia = false
    @State private var showFiles = false
    @State private var turboTarget: PeerDevice?
    @State private var didLoadInitial = false

    private static let turboThreshold: Int64 = 500 * 1024 * 1024

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    selectionCard
                    SectionHeader(title: "Send to")
                        .padding(.top, 6)
                    if peers.localNetworkDenied { LocalNetworkWarning() }
                    devicesCard
                    browserRow
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.page)
            .navigationTitle("Send")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showMedia) {
            MediaPicker { results in
                showMedia = false
                selection.addMedia(results)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showFiles) {
            DocumentPicker { urls in
                showFiles = false
                selection.addDocuments(urls)
            }
            .ignoresSafeArea()
        }
        .sheet(item: $turboTarget) { peer in
            TurboSheet(peerName: peer.name) {
                turboTarget = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { start(peer) }
            }
            .presentationDetents([.large])
        }
        .onAppear {
            peers.startBrowsing()
            if !didLoadInitial {
                didLoadInitial = true
                selection.add(initialFiles)
            }
        }
        .onDisappear {
            peers.stopBrowsing()
            selection.discardIfUnused()
        }
    }

    // MARK: Selection

    @ViewBuilder
    private var selectionCard: some View {
        if let preparing = selection.preparing {
            HStack(spacing: 12) {
                ProgressView()
                Text("Preparing \(min(preparing.done + 1, preparing.total)) of \(preparing.total)…")
                    .font(.subheadline.weight(.medium))
                Spacer()
            }
            .card()
        } else if selection.files.isEmpty {
            HStack(spacing: 12) {
                sourceTile(title: "Photos & Videos", symbol: "photo.on.rectangle.angled") { showMedia = true }
                sourceTile(title: "Files", symbol: "folder") { showFiles = true }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(selection.files.count == 1 ? String(localized: "1 item") : String(format: String(localized: "%d items"), selection.files.count))
                        .font(.title3.weight(.bold))
                    Text(Format.bytes(selection.totalBytes))
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                }
                VStack(spacing: 10) {
                    ForEach(selection.files.prefix(4)) { file in
                        FileRow(name: file.name, size: file.size, trailing: AnyView(
                            Button {
                                selection.remove(file)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Theme.muted)
                                    .frame(width: 30, height: 30)
                                    .background(Theme.raised, in: Circle())
                            }
                            .accessibilityLabel(Text("Remove"))
                        ))
                    }
                    if selection.files.count > 4 {
                        Text("+ \(selection.files.count - 4) more")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                HStack(spacing: 10) {
                    Button { showMedia = true } label: { Label("Photos", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle(height: 42))
                    Button { showFiles = true } label: { Label("Files", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle(height: 42))
                }
            }
            .card()
        }
    }

    private func sourceTile(title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .semibold))
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: Devices

    private var canSend: Bool { !selection.files.isEmpty && selection.preparing == nil }

    @ViewBuilder
    private var devicesCard: some View {
        if peers.peers.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Looking for nearby iPhones…")
                        .font(.subheadline.weight(.semibold))
                }
                Text("Open Barq on the other iPhone and keep Wi‑Fi on. You don’t need to be on the same network.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            .card()
        } else {
            VStack(spacing: 0) {
                ForEach(Array(peers.peers.enumerated()), id: \.element.id) { index, peer in
                    if index > 0 { Divider().padding(.leading, 60) }
                    Button {
                        choose(peer)
                    } label: {
                        HStack(spacing: 14) {
                            DeviceAvatar(name: peer.name, size: 46, filled: true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(peer.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                Text("iPhone · Nearby")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(canSend ? Theme.ink : Theme.line)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                }
            }
            .card(padding: 12)
        }
    }

    private var browserRow: some View {
        Button {
            let files = selection.handOff()
            router.sheet = .web(files)
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(Theme.raised)
                    .frame(width: 46, height: 46)
                    .overlay(Image(systemName: "globe").font(.system(size: 20, weight: .semibold)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Android or any browser")
                        .font(.body.weight(.semibold))
                    Text("Share with a QR code")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            .card(padding: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(selection.preparing != nil)
    }

    private func choose(_ peer: PeerDevice) {
        guard canSend else { return }
        Haptics.tap()
        if settings.turboHints, wifi.isOnWiFi, selection.totalBytes >= Self.turboThreshold {
            turboTarget = peer
        } else {
            start(peer)
        }
    }

    private func start(_ peer: PeerDevice) {
        let files = selection.handOff()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            TransferCenter.shared.send(files, to: peer)
        }
    }
}

/// Asks the user to leave their Wi-Fi network (not turn Wi-Fi off) before a big transfer.
struct TurboSheet: View {
    let peerName: String
    let onSend: () -> Void

    @ObservedObject private var wifi = WiFiMonitor.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var sent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Image(systemName: "bolt.circle.fill")
                    .font(.system(size: 38))
                Text("Turbo mode")
                    .font(.title2.weight(.bold))
            }
            .padding(.top, 28)

            Text("This iPhone is connected to a Wi‑Fi network, so its radio is shared between the network and the direct link. Disconnect from the network to send to \(peerName) faster.")
                .font(.body)
                .foregroundStyle(Theme.muted)

            VStack(alignment: .leading, spacing: 14) {
                step(1, "Open Control Center.")
                step(2, "Tap the Wi‑Fi button so it turns gray.")
                Label("Don’t turn Wi‑Fi off in Settings — the direct link needs Wi‑Fi on.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            .card()

            HStack(spacing: 10) {
                Image(systemName: wifi.isOnWiFi ? "wifi" : "checkmark.circle.fill")
                (wifi.isOnWiFi ? Text("Still connected to Wi‑Fi") : Text("Disconnected — full speed"))
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            .animation(.default, value: wifi.isOnWiFi)

            Spacer()

            Button {
                send()
            } label: {
                wifi.isOnWiFi ? Text("Send anyway") : Text("Send at full speed")
            }
            .buttonStyle(PrimaryButtonStyle())

            Button {
                settings.turboHints = false
                send()
            } label: {
                Text("Send, and don’t ask again")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.muted)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 24)
        .onChange(of: wifi.isOnWiFi) { _, onWiFi in
            if !onWiFi {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { send() }
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.inverse)
                .frame(width: 24, height: 24)
                .background(Theme.ink, in: Circle())
            Text(text)
                .font(.subheadline.weight(.medium))
            Spacer(minLength: 0)
        }
    }

    private func send() {
        guard !sent else { return }
        sent = true
        onSend()
    }
}
