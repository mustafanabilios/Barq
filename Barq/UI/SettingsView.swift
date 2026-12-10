import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var center = TransferCenter.shared
    @State private var name = ""
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit(saveName)
                } header: {
                    Text("This iPhone")
                } footer: {
                    Text("Nearby phones see you as “\(name.isEmpty ? String(localized: "iPhone") : name)”.")
                }

                Section {
                    Toggle("Save photos & videos to Photos", isOn: $settings.saveMediaToPhotos)
                    Button("Open received files") { openReceivedFolder() }
                } header: {
                    Text("Receiving")
                } footer: {
                    Text("Other files are saved in Files › On My iPhone › Barq › Received.")
                }

                Section {
                    Toggle("Turbo tips", isOn: $settings.turboHints)
                } header: {
                    Text("Speed")
                } footer: {
                    Text("Before big transfers, Barq suggests disconnecting from Wi‑Fi in Control Center so the direct link gets the whole radio.")
                }

                Section {
                    if settings.trustedDevices.isEmpty {
                        Text("No devices yet")
                            .foregroundStyle(Theme.muted)
                    } else {
                        ForEach(settings.trustedDevices.sorted(by: { $0.value < $1.value }), id: \.key) { entry in
                            Text(entry.value)
                                .swipeActions {
                                    Button("Remove", role: .destructive) { settings.untrust(id: entry.key) }
                                }
                        }
                    }
                } header: {
                    Text("Always accept from")
                } footer: {
                    Text("Transfers from these devices start without asking. Swipe to remove.")
                }

                Section {
                    Button("Clear history", role: .destructive) { confirmClear = true }
                        .disabled(center.history.isEmpty)
                }

                Section {
                    LabeledContent("Version", value: Self.version)
                    Text("Barq has no account, no servers and no analytics. Files go straight from one device to the other over your local network.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        saveName()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .confirmationDialog("Clear all history?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear history", role: .destructive) { center.clearHistory() }
            }
        }
        .onAppear { name = settings.deviceName }
        .onDisappear(perform: saveName)
    }

    private func saveName() {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        if trimmed != settings.deviceName { settings.deviceName = trimmed }
    }

    private func openReceivedFolder() {
        let path = FileStore.receivedFolder.path
        if let url = URL(string: "shareddocuments://" + (path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path)) {
            UIApplication.shared.open(url)
        }
    }

    static var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}

struct OnboardingView: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                BarqMark(size: 68)
                    .padding(.top, 48)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Barq")
                        .font(.system(size: 44, weight: .bold))
                    Text("Send photos, videos and files between phones — directly, at full speed.")
                        .font(.title3)
                        .foregroundStyle(Theme.muted)
                }
                VStack(alignment: .leading, spacing: 18) {
                    feature("bolt.fill", "Direct and fast", "Phone to phone over Wi‑Fi. No internet, no cables.")
                    feature("iphone", "Every iPhone", "From iPhone XR to the newest models.")
                    feature("globe", "Android too", "Any phone with a browser can send and receive.")
                    feature("lock.fill", "Private", "No account and no servers. Files never leave your devices’ link.")
                }
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Your name", text: $name)
                        .font(.body.weight(.medium))
                        .textInputAutocapitalization(.words)
                        .focused($focused)
                        .submitLabel(.done)
                        .padding(16)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Text("Nearby phones will see this name. Next, allow Local Network so phones can find each other.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                Button("Continue") {
                    settings.deviceName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
                    settings.onboarded = true
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.page.ignoresSafeArea())
        .interactiveDismissDisabled()
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
            }
        }
    }
}
