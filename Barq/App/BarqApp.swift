import SwiftUI
import UIKit

@main
struct BarqApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView().tint(Theme.ink)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FileStore.cleanCaches()
        AndroidLink.forgetOldNetworks()
        DotPipeline.prepare()
        return true
    }
}

enum AppLinks {
    /// The website of all his apps. It speaks English and Arabic.
    private static let site = Bundle.main.preferredLocalizations.first == "ar" ? "https://mnapp.pages.dev/ar/barq" : "https://mnapp.pages.dev/barq"
    static let help = URL(string: site + "/support")!
    static let privacy = URL(string: site + "/privacy")!
    static let review = URL(string: "https://apps.apple.com/app/id6846672956?action=write-review")!
}

/// Which screen is showing. One screen at a time, always one tap from home.
@MainActor
final class Flow: ObservableObject {
    enum Screen: Equatable { case home, sendWhat, move, sendWho, receive, android, linked, web, computer }

    @Published private(set) var screen = Screen.home
    let selection = SendSelection()

    /// What is really on the glass. Every screen says so itself when it appears.
    fileprivate var showing = Screen.home

    func go(_ next: Screen) {
        withAnimation(.snappy(duration: 0.28)) { screen = next }
        guard showing != next else { return }
        Task {
            // SwiftUI now and then forgets to draw the next screen, mostly when Apple's file or photo picker
            // has only just closed. The files were ready, but the person still saw the old screen.
            for _ in 0..<8 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard screen == next, showing != next else { return }
                ConnectionLog.add("screen: \(next) did not appear, drawing again")
                redraw += 1
            }
        }
    }

    /// Goes up when the screens have to be drawn again.
    @Published private(set) var redraw = 0

    func goHome() {
        AndroidLink.shared.disconnect()
        WebShareCenter.shared.stop()
        selection.clear()
        MovePlan.shared.reset()
        go(.home)
    }
}

struct RootView: View {
    @StateObject private var flow = Flow()
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var center = TransferCenter.shared
    @ObservedObject private var android = AndroidLink.shared
    @ObservedObject private var plan = MovePlan.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasAway = false
    @State private var splashing = RootView.startsWithSplash
    @State private var news = false

    var body: some View {
        ZStack {
            Theme.page.ignoresSafeArea()
            if !settings.onboarded, !settings.sawIntro {
                OnboardingView { settings.sawIntro = true }.transition(.opacity)
            } else if !settings.onboarded {
                WelcomeView().transition(.opacity)
            } else {
                screen.transition(.opacity)
                if center.active != nil {
                    TransferView().transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(1)
                }
                if let request = center.incoming {
                    IncomingView(request: request)
                        .onAppear {
                            ConnectionLog.add("receive: the question is on the screen")
                            center.shownQuestion = request.id
                        }
                        .id("\(request.id) \(center.redraw)")
                        .transition(.opacity).zIndex(2)
                }
            }
            if splashing {
                SplashView {
                    splashing = false
                    tellNews()
                }
                .zIndex(3)
            }
        }
        .environmentObject(flow)
        .animation(.snappy(duration: 0.3), value: center.active == nil)
        .animation(.snappy(duration: 0.3), value: center.incoming)
        .animation(.snappy(duration: 0.3), value: settings.onboarded)
        .animation(.snappy(duration: 0.3), value: settings.sawIntro)
        // The first pages are black in every mode, so the clock at the top has to be white.
        .preferredColorScheme(settings.onboarded || settings.sawIntro ? nil : .dark)
        .statusBarHidden(splashing)
        .onChange(of: flow.screen) { _, _ in updateRadio() }
        .onChange(of: center.active == nil) { _, _ in updateRadio() }
        .onChange(of: center.active?.isFinal) { _, _ in updateRadio() }
        .onChange(of: center.active?.delivered) { _, _ in updateRadio() }
        .onChange(of: center.active?.reconnecting) { _, _ in updateRadio() }
        .modifier(ReviewCard())
        .onChange(of: scenePhase) { before, phase in
            updateRadio()
            if phase == .inactive, before == .active {
                center.leaving()
                WebShareCenter.shared.leaving()
            }
            if phase == .background {
                wasAway = true
                BackgroundActivity.shared.left(holding: center.isBusy || android.isActive || WebShareCenter.shared.isInUse)
            }
            if phase == .active {
                WebShareCenter.shared.returned()
                guard wasAway else { return }
                wasAway = false
                // Doors that never closed stay as they are: opening them again would only disturb what is moving.
                let wasStopped = BackgroundActivity.shared.returned()
                if wasStopped || !center.isBusy { PeerService.shared.refresh() }
                if wasStopped, !center.isBusy { android.refresh() }
                if wasStopped { WebShareCenter.shared.refresh() }
            }
        }
        .onChange(of: android.state) { _, state in androidChanged(state) }
        .onAppear {
            updateRadio()
            #if DEBUG
            Demo.apply(to: flow)
            if Demo.name == "news" { news = true }
            AutoTest.run(flow)
            #endif
        }
        .onOpenURL(perform: open)
        .sheet(isPresented: $news) { WhatsNewView() }
        .alert(plan.notice == .needsUpdate ? Text("Update Barq on both phones, then try again.") : Text("Everything is already there"),
               isPresented: Binding(get: { plan.notice != nil }, set: { if !$0 { plan.notice = nil } })) {
            if plan.notice == .nothingNew { Button("Send it all again") { plan.startOver() } }
            Button("OK", role: .cancel) {}
        }
        .alert(Text("This iPhone is full"),
               isPresented: Binding(get: { center.notice != nil }, set: { if !$0 { center.notice = nil } })) {
            Button("OK", role: .cancel) { center.notice = nil }
        } message: {
            Text(center.notice ?? "")
        }
    }

    @ViewBuilder
    private var screen: some View {
        let now = flow.screen
        Group {
            switch now {
            case .home: HomeView()
            case .sendWhat: SendWhatView(selection: flow.selection)
            case .move: MoveView()
            case .sendWho: SendWhoView(selection: flow.selection)
            case .receive: ReceiveView()
            case .android: AndroidView()
            case .linked: LinkedView(selection: flow.selection)
            case .web: WebShareView(selection: flow.selection)
            case .computer: ComputerView(selection: flow.selection)
            }
        }
        .onAppear {
            ConnectionLog.add("screen: \(now)")
            flow.showing = now
        }
        // A new number makes it a new view, so that it cannot be forgotten twice.
        .id("\(now) \(flow.redraw)")
    }

    /// Turns Apple's direct link on only where two iPhones need it. It slows every other kind of Wi-Fi.
    private func updateRadio() {
        UIApplication.shared.isIdleTimerDisabled = flow.screen != .home || center.active != nil
        #if DEBUG
        if Demo.isOn { return }
        #endif
        let peers = PeerService.shared
        if let active = center.active, !active.isAndroid, !active.isFinal || active.direction == .sent {
            // A receiver must stay reachable so the sender can come back after a drop. A sender keeps looking
            // until the other iPhone has answered, because the address it knows may be an old one. The same when the
            // link is lost: an iPhone whose app was away for a moment comes back under a new address.
            let looking = active.phase == .waiting ? !active.delivered : active.reconnecting
            peers.set(active.direction == .received ? .receive : looking ? .send : .off)
        } else if scenePhase == .background || android.isActive {
            peers.set(.off)
        } else {
            switch flow.screen {
            case .receive: peers.set(.receive)
            case .sendWho: peers.set(.send)
            default: peers.set(.off)
            }
        }
    }

    private func androidChanged(_ state: AndroidLink.State) {
        updateRadio()
        if case .failed = state { center.androidIsGone() }
        switch state {
        case .linked where flow.screen == .android:
            flow.go(.linked)
            let files = flow.selection.take()
            if !files.isEmpty { center.sendToAndroid(files) } else if plan.isChosen { plan.start(to: .android) }
        case .failed where flow.screen == .linked, .blocked where flow.screen == .linked:
            flow.go(.android)
        case .idle where flow.screen == .linked && center.active == nil:
            flow.go(.home)
        default:
            break
        }
    }

    /// The first time after an update, once the splash is over and nobody is in a hurry.
    private func tellNews() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        guard settings.onboarded, settings.seenVersion != version else { return }
        settings.seenVersion = version
        guard version == WhatsNewView.version, flow.screen == .home, center.active == nil, center.incoming == nil else { return }
        Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            if flow.screen == .home, center.active == nil { news = true }
        }
    }

    private static var startsWithSplash: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "nosplash") || AutoTest.role != nil { return false }
        if Demo.isOn { return Demo.name?.hasPrefix("splash") == true }
        #endif
        return true
    }

    private func open(_ url: URL) {
        // Somebody tapped a file or a code: straight to it.
        splashing = false
        if let code = AndroidCode(url.absoluteString) {
            flow.go(.android)
            android.connect(code)
            return
        }
        // barq://computer comes from the App Store event and from the website.
        if url.scheme?.lowercased() == "barq", url.host()?.lowercased() == "computer" {
            guard !center.isBusy, center.incoming == nil, flow.screen != .computer else { return }
            news = false
            center.dismissActive()
            if flow.screen != .home { flow.goHome() }
            flow.go(.computer)
            return
        }
        // A file shared into Barq from another app.
        guard url.isFileURL, !center.isBusy else { return }
        center.dismissActive()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        flow.selection.clear()
        if flow.selection.addShared(url) { flow.go(.sendWho) }
    }
}
