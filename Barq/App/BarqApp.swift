import SwiftUI
import UIKit

@main
struct BarqApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.ink)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FileStore.cleanCaches()
        BackgroundActivity.registerHandlers()
        return true
    }
}

/// Which sheet the root screen is showing. One at a time, so presentations never collide.
@MainActor
final class Router: ObservableObject {
    enum Sheet: Identifiable {
        case send([OutgoingFile])
        case web([OutgoingFile])
        case settings
        case incoming

        var id: String {
            switch self {
            case .send: return "send"
            case .web: return "web"
            case .settings: return "settings"
            case .incoming: return "incoming"
            }
        }
    }

    @Published var sheet: Sheet? {
        didSet {
            if oldValue != nil && sheet == nil { lastDismissal = Date() }
        }
    }
    @Published var showTransfer = false
    private(set) var lastDismissal = Date.distantPast
}

struct RootView: View {
    @StateObject private var router = Router()
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var center = TransferCenter.shared
    @ObservedObject private var peers = PeerService.shared
    @ObservedObject private var web = WebShareCenter.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        HomeView()
            .environmentObject(router)
            .sheet(item: $router.sheet) { sheet in
                switch sheet {
                case .send(let files):
                    SendSheet(initialFiles: files)
                        .environmentObject(router)
                case .web(let files):
                    WebShareSheet(initialFiles: files)
                case .settings:
                    SettingsView()
                case .incoming:
                    IncomingSheet()
                        .interactiveDismissDisabled()
                }
            }
            .fullScreenCover(isPresented: $router.showTransfer) {
                TransferView()
            }
            .fullScreenCover(isPresented: Binding(get: { !settings.onboarded }, set: { _ in })) {
                OnboardingView()
            }
            .onChange(of: center.incoming) { _, incoming in
                if incoming != nil {
                    router.sheet = .incoming
                } else if case .incoming? = router.sheet {
                    router.sheet = nil
                }
            }
            .onChange(of: center.active != nil) { _, hasActive in
                presentTransfer(hasActive)
            }
            .onChange(of: scenePhase) { _, phase in
                updateAdvertising(phase)
            }
            .onChange(of: settings.onboarded) { _, _ in
                updateAdvertising(scenePhase)
            }
            .onChange(of: settings.deviceName) { _, _ in
                if settings.onboarded, scenePhase == .active { peers.startAdvertising() }
            }
            .onAppear { updateAdvertising(scenePhase) }
            .onOpenURL { url in openIncomingDocument(url) }
            .alert(String(localized: "Couldn’t receive"),
                   isPresented: Binding(get: { center.notice != nil }, set: { if !$0 { center.notice = nil } })) {
                Button("OK", role: .cancel) { center.notice = nil }
            } message: {
                Text(center.notice ?? "")
            }
    }

    private func presentTransfer(_ hasActive: Bool) {
        guard hasActive else {
            router.showTransfer = false
            return
        }
        // A sheet that is still animating away would block the full-screen cover, so wait for it.
        var delay: Double = 0
        if router.sheet != nil {
            router.sheet = nil
            delay = 0.6
        } else {
            let since = Date().timeIntervalSince(router.lastDismissal)
            if since < 0.6 { delay = 0.6 - since }
        }
        if delay == 0 {
            router.showTransfer = true
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if center.active != nil { router.showTransfer = true }
            }
        }
    }

    private func updateAdvertising(_ phase: ScenePhase) {
        guard settings.onboarded else { return }
        switch phase {
        case .active:
            peers.startAdvertising()
            if web.status == .running { web.refreshAddress() }
        case .background:
            // Stay reachable while a transfer is running; otherwise go quiet to save power.
            if !center.isBusy { peers.stopAdvertising() }
        default:
            break
        }
    }

    /// Files shared into Barq from other apps ("Open in Barq").
    private func openIncomingDocument(_ url: URL) {
        guard url.isFileURL else { return }
        let folder = FileStore.newFolder(in: FileStore.outgoingRoot)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let file = try? FileStore.importForSending(url, move: false, into: folder) else { return }
        router.sheet = .send([file])
    }
}
