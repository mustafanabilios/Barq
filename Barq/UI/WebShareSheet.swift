import CoreImage.CIFilterBuiltins
import PhotosUI
import SwiftUI

enum QRCode {
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Share with Android (or any phone/computer with a browser) through a QR code.
struct WebShareSheet: View {
    var initialFiles: [OutgoingFile] = []

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var web = WebShareCenter.shared
    @State private var showMedia = false
    @State private var showFiles = false
    @State private var adding = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    qrCard
                    if web.status == .running, web.address == nil { noNetworkCard }
                    stepsCard
                    activityCard
                    uploadsSection
                    offeredSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.page)
            .navigationTitle("Android & Web")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .sheet(isPresented: $showMedia) {
            MediaPicker { results in
                showMedia = false
                guard !results.isEmpty else { return }
                adding = true
                let folder = FileStore.newFolder(in: FileStore.outgoingRoot)
                Task {
                    let files = await PickLoader.load(media: results, into: folder) { _, _ in }
                    web.offer(files)
                    adding = false
                }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showFiles) {
            DocumentPicker { urls in
                showFiles = false
                guard !urls.isEmpty else { return }
                let folder = FileStore.newFolder(in: FileStore.outgoingRoot)
                web.offer(PickLoader.load(documents: urls, into: folder))
            }
            .ignoresSafeArea()
        }
        .alert(
            Text("Allow \(web.pending?.label ?? String(localized: "Browser")) to connect?"),
            isPresented: Binding(get: { web.pending != nil }, set: { _ in })
        ) {
            Button("Allow") { web.resolvePending(allow: true) }
            Button("Don’t Allow", role: .cancel) { web.resolvePending(allow: false) }
        } message: {
            Text("It will be able to send files to this iPhone and save the files you share here.")
        }
        .onAppear {
            web.start()
            if !initialFiles.isEmpty { web.offer(initialFiles) }
        }
        .onDisappear {
            web.stop()
        }
    }

    // MARK: QR

    private var qrCard: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white)
                if let url = web.url, let image = QRCode.image(for: url.absoluteString) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(18)
                } else if case .failed(let message) = web.status {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Color.black)
                        .multilineTextAlignment(.center)
                        .padding()
                } else {
                    ProgressView().tint(.black)
                }
            }
            .frame(width: 236, height: 236)

            if let url = web.url {
                Button {
                    UIPasteboard.general.string = url.absoluteString
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                } label: {
                    HStack(spacing: 6) {
                        Text(displayAddress(url))
                            .font(.system(.footnote, design: .monospaced).weight(.medium))
                            .lineLimit(1)
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.raised, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Text("Scan with the Android camera")
                .font(.headline)
        }
        .frame(maxWidth: .infinity)
        .card()
    }

    private func displayAddress(_ url: URL) -> String {
        var text = url.host ?? ""
        if let port = url.port { text += ":\(port)" }
        return text
    }

    private var noNetworkCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Not connected to a network", systemImage: "wifi.exclamationmark")
                .font(.headline)
            Text("Join the same Wi‑Fi as the other phone, or turn on the Android hotspot and join it from this iPhone. The code appears as soon as you’re connected.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .card()
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How to connect")
                .font(.headline)
            stepRow(1, "Put both phones on the same Wi‑Fi, or turn on the Android hotspot and join it from this iPhone.")
            stepRow(2, "Scan the code with the Android camera and open the link.")
            stepRow(3, "Tap Allow here. Keep Barq open while files move.")
            Label("Fastest: the Android hotspot on 5 GHz. No internet needed.", systemImage: "bolt")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .card()
    }

    private func stepRow(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.inverse)
                .frame(width: 22, height: 22)
                .background(Theme.ink, in: Circle())
            Text(text)
                .font(.subheadline)
            Spacer(minLength: 0)
        }
    }

    // MARK: Activity

    @ViewBuilder
    private var activityCard: some View {
        if !web.clients.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(web.clients) { client in
                    HStack(spacing: 12) {
                        DeviceAvatar(name: client.label, size: 36, filled: true)
                        Text(client.label)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("Connected")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                    }
                }
                if web.receiveSpeed > 1000 || web.sendSpeed > 1000 {
                    HStack(spacing: 16) {
                        if web.receiveSpeed > 1000 {
                            Label(Format.speed(web.receiveSpeed), systemImage: "arrow.down")
                        }
                        if web.sendSpeed > 1000 {
                            Label(Format.speed(web.sendSpeed), systemImage: "arrow.up")
                        }
                    }
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                }
            }
            .card()
        }
    }

    @ViewBuilder
    private var uploadsSection: some View {
        if !web.uploads.isEmpty {
            VStack(spacing: 8) {
                SectionHeader(title: "Received")
                VStack(spacing: 12) {
                    ForEach(Array(web.uploads.reversed())) { upload in
                        VStack(spacing: 6) {
                            FileRow(name: upload.name, size: upload.size, trailing: AnyView(uploadStatus(upload)))
                            if !upload.done {
                                ProgressView(value: upload.size > 0 ? Double(upload.received) / Double(upload.size) : 0)
                                    .tint(Theme.ink)
                            }
                        }
                    }
                }
                .card(padding: 14)
            }
        }
    }

    @ViewBuilder
    private func uploadStatus(_ upload: WebUpload) -> some View {
        if upload.done {
            Image(systemName: upload.savedToPhotos ? "photo" : "checkmark.circle.fill")
                .font(.system(size: 18, weight: .semibold))
        } else {
            Text("\(Int(upload.size > 0 ? Double(upload.received) * 100 / Double(upload.size) : 0))%")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.muted)
        }
    }

    private var offeredSection: some View {
        VStack(spacing: 8) {
            SectionHeader(title: "Shared from this iPhone")
            VStack(alignment: .leading, spacing: 12) {
                if web.offered.isEmpty {
                    Text("Add files and they’ll appear on the other phone, ready to save.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                } else {
                    ForEach(web.offered) { file in
                        FileRow(name: file.name, size: file.size, trailing: AnyView(
                            Button {
                                web.removeOffered(file)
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
                }
                if adding {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Preparing…").font(.subheadline)
                    }
                }
                HStack(spacing: 10) {
                    Button { showMedia = true } label: { Label("Photos", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle(height: 42))
                    Button { showFiles = true } label: { Label("Files", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle(height: 42))
                }
            }
            .card(padding: 14)
        }
    }
}
