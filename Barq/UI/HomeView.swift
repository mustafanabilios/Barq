import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var router: Router
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var center = TransferCenter.shared
    @ObservedObject private var peers = PeerService.shared
    @ObservedObject private var wifi = WiFiMonitor.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    readyCard
                    if peers.localNetworkDenied { LocalNetworkWarning() }
                    actions
                    recent
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.page)
            .navigationTitle("Barq")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        router.sheet = .settings
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    .accessibilityLabel(Text("Settings"))
                }
            }
        }
    }

    private var readyCard: some View {
        HStack(spacing: 16) {
            RadarView(size: 84, active: peers.isAdvertising)
            VStack(alignment: .leading, spacing: 6) {
                (peers.isAdvertising ? Text("Ready to receive") : Text("Starting…"))
                    .font(.headline)
                Text("Visible as \(settings.displayName)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Label {
                    wifi.isOnWiFi ? Text("Connected to Wi‑Fi") : Text("Direct link ready")
                } icon: {
                    Image(systemName: wifi.isOnWiFi ? "wifi" : "bolt.horizontal.fill")
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.raised, in: Capsule())
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                Haptics.tap()
                router.sheet = .send([])
            } label: {
                Label("Send", systemImage: "arrow.up")
            }
            .buttonStyle(PrimaryButtonStyle(height: 60))

            Button {
                Haptics.tap()
                router.sheet = .web([])
            } label: {
                Label("Android & Web", systemImage: "globe")
            }
            .buttonStyle(SecondaryButtonStyle(height: 56))
        }
    }

    @ViewBuilder
    private var recent: some View {
        if center.history.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Text("Keep Barq open to receive. Tap Send to share photos, videos and files with a nearby iPhone, or use Android & Web for any other phone.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 24)
            .padding(.horizontal, 12)
        } else {
            VStack(spacing: 8) {
                SectionHeader(title: "Recent")
                    .padding(.top, 8)
                VStack(spacing: 0) {
                    ForEach(Array(center.history.prefix(30).enumerated()), id: \.element.id) { index, record in
                        if index > 0 { Divider().padding(.leading, 56) }
                        HistoryRow(record: record)
                    }
                }
                .card(padding: 14)
            }
        }
    }
}

struct HistoryRow: View {
    let record: TransferRecord

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Theme.raised)
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: record.direction == .sent ? "arrow.up" : "arrow.down")
                        .font(.system(size: 15, weight: .bold))
                )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(record.peerName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if record.channel == .browser {
                        Image(systemName: "globe")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(record.date, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                if !record.succeeded {
                    Text("Incomplete")
                        .font(.caption2.weight(.semibold))
                }
            }
        }
        .padding(.vertical, 8)
    }

    private var detail: String {
        let files = record.fileCount == 1
            ? String(localized: "1 file")
            : String(format: String(localized: "%d files"), record.fileCount)
        var parts = [files, Format.bytes(record.totalBytes)]
        if record.succeeded, record.averageSpeed > 0 { parts.append(Format.speed(record.averageSpeed)) }
        return parts.joined(separator: " · ")
    }
}

struct LocalNetworkWarning: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Local Network is off", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
            Text("Barq needs Local Network access to find nearby phones. Turn it on in Settings › Privacy & Security › Local Network.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(SecondaryButtonStyle(height: 44))
        }
        .card()
    }
}
