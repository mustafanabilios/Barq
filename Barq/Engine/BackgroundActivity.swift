import BackgroundTasks
import Network
import UIKit

/// Keeps files moving after the person leaves Barq or locks the iPhone.
///
/// iOS 26 and later: Apple's continued processing ("the long one"). Barq goes on for as long as the files do, and iOS shows
/// how far it is in the Dynamic Island and on the Lock Screen. It has to be asked for while Barq is still on the screen,
/// under a name that was never used before, and iOS takes it back when nothing moves for about half a minute.
///
/// Every iOS: about 30 seconds after leaving ("the bridge"). All there is before iOS 26, and what is left when iOS takes the long one back.
@MainActor
final class BackgroundActivity: ObservableObject {
    static let shared = BackgroundActivity()

    /// iOS has promised to keep Barq running, so the person may leave.
    @Published private(set) var canLeave = false

    /// Whether this iPhone knows the long one at all.
    static var isSupported: Bool { if #available(iOS 26.0, *) { return true } else { return false } }

    private var running = false
    private var title = ""
    private var subtitle = ""
    private var done: Int64 = 0
    private var total: Int64 = 1
    /// Saving has no bytes to count, but it is work.
    private var extra: Int64 = 0
    private var toldAt = Date.distantPast

    private var long: AnyObject?
    private var asked: String?
    private var askAgainAt = Date.distantPast
    private var tries = 0
    private var bridge: UIBackgroundTaskIdentifier = .invalid
    private var closing: Task<Void, Never>?

    private var isAway = false
    private let clock = AwayClock()
    private var mark = (bytes: Int64(0), at: Date())
    private var speedBefore = 0.0

    private init() {}

    #if DEBUG
    func showDemo() { canLeave = true }
    #endif

    // MARK: The transfer says

    func begin(title: String) {
        closing?.cancel()
        closing = nil
        self.title = title
        if !running {
            running = true
            (done, total, extra) = (0, 1, 0)
            subtitle = String(localized: "Starting…")
            mark = (0, Date())
            if long == nil { (tries, askAgainAt) = (0, .distantPast) }
        }
        if isAway { startBridge() }
        ask()
        tell(now: true)
    }

    func update(done: Int64, total: Int64, subtitle: String, isSaving: Bool = false) {
        guard running else { return }
        if total != self.total { extra = 0 }
        if isSaving, done == self.done { extra += max(1, (Self.reserve(total) - extra) / 500) }
        if done < mark.bytes { mark = (done, Date()) }      // another file
        (self.done, self.total, self.subtitle) = (done, max(1, total), subtitle)
        ask()
        tell()
    }

    /// `quietly`: nothing went wrong, there is just nothing left to do.
    func end(success: Bool, quietly: Bool = false) {
        guard running else { return }
        running = false
        if isAway { ConnectionLog.add("background: \(success ? "finished" : "ended") while away, \(speeds())") }
        if let asked, #available(iOS 26.0, *) { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: asked) }
        asked = nil
        guard long != nil || bridge != .invalid else { return }
        if success { done = total }
        guard isAway else { return close(success: success || quietly) }
        // The last words still have to leave. And whatever comes next from the other side goes on under the same promise,
        // because nobody is here to ask for a new one.
        if success { subtitle = String(localized: "Done!") }
        tell(now: true)
        closing = Task {
            try? await Task.sleep(nanoseconds: success ? 20_000_000_000 : 1_500_000_000)
            guard !Task.isCancelled else { return }
            self.close(success: success || quietly)
        }
    }

    /// Somebody left, and nothing began. iOS will stop Barq now, so the Lock Screen says how to go on.
    func giveUp() {
        guard running else { return }
        running = false
        asked = nil
        if isAway, #available(iOS 26.0, *), let task = long as? BGContinuedProcessingTask {
            task.updateTitle(Self.paused, subtitle: "")
        }
        close(success: true)
    }

    private static var paused: String { String(localized: "Barq is paused. Open it to go on.") }

    // MARK: The app says

    /// Barq left the screen. `holding`: somebody is connected, so stay reachable for a moment even if nothing moves yet.
    func left(holding: Bool) {
        guard !isAway else { return }
        isAway = true
        clock.start()
        guard running || holding else { return }
        speedBefore = Double(done - mark.bytes) / max(0.1, Date().timeIntervalSince(mark.at))
        mark = (done, Date())
        ConnectionLog.add("background: left, \(running ? "with a transfer" : "nothing moves"), iOS keeps it running: \(long != nil ? "yes" : asked != nil ? "not yet" : "no")")
        startBridge()
    }

    /// Barq is on the screen again. True if iOS had stopped it meanwhile: then its doors are closed and have to be opened again.
    func returned() -> Bool {
        guard isAway else { return false }
        isAway = false
        let (away, stopped) = clock.stop()
        if running || stopped > 0 {
            ConnectionLog.add(String(format: "background: back after %.0f s, stopped for %.0f s", away, stopped) + (running ? ", " + speeds() : ""))
        }
        mark = (done, Date())
        endBridge()
        if closing != nil {
            closing?.cancel()
            close(success: true)
        }
        if running, long == nil {
            (tries, askAgainAt) = (0, .distantPast)
            ask()
        }
        return stopped > 0
    }

    private func speeds() -> String {
        String(format: "%.1f MB/s away, %.1f before", Double(done - mark.bytes) / max(0.1, Date().timeIntervalSince(mark.at)) / 1e6, speedBefore / 1e6)
    }

    // MARK: The long one

    private nonisolated static var prefix: String { (Bundle.main.bundleIdentifier ?? "com.mustafanabil.barq") + ".transfer." }

    private func ask() {
        guard #available(iOS 26.0, *) else { return }
        guard running, long == nil, !isAway, Date() >= askAgainAt, UIApplication.shared.applicationState != .background else { return }
        if let asked {
            // It happens that iOS neither says no nor starts it. A new name gets a new chance.
            ConnectionLog.add("background: no answer from iOS")
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: asked)
            self.asked = nil
        }
        guard tries < 3 else { return }
        tries += 1
        askAgainAt = Date().addingTimeInterval(3)
        // Every task needs a name of its own. One that has been used before may never start again.
        let id = Self.prefix + UUID().uuidString
        let isAllowed = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
            MainActor.assumeIsolated { BackgroundActivity.shared.start(task, id) }
        }
        guard isAllowed else {
            tries = 3
            ConnectionLog.add("background: the name is not in Info.plist")
            return
        }
        let request = BGContinuedProcessingTaskRequest(identifier: id, title: title, subtitle: subtitle)
        request.strategy = tries < 3 ? .fail : .queue
        do {
            try BGTaskScheduler.shared.submit(request)
            asked = id
        } catch {
            ConnectionLog.add("background: iOS said no, \((error as NSError).domain) \((error as NSError).code)")
        }
    }

    private func start(_ task: BGTask, _ id: String) {
        guard #available(iOS 26.0, *), let task = task as? BGContinuedProcessingTask else {
            task.setTaskCompleted(success: false)
            return
        }
        if asked == id { asked = nil }
        guard running, long == nil else {
            task.setTaskCompleted(success: true)
            return
        }
        long = task
        canLeave = true
        ConnectionLog.add("background: iOS keeps Barq running")
        task.expirationHandler = {
            DispatchQueue.main.async { MainActor.assumeIsolated { BackgroundActivity.shared.takenBack(task) } }
        }
        tell(now: true)
    }

    /// The person pressed Stop in the Dynamic Island, nothing moved for too long, or iOS needs the power itself. It doesn't say which.
    @available(iOS 26.0, *)
    private func takenBack(_ task: BGContinuedProcessingTask) {
        task.expirationHandler = nil
        guard long === task else {
            task.setTaskCompleted(success: false)
            return
        }
        long = nil
        canLeave = false
        ConnectionLog.add("background: iOS took it back at \(done * 100 / total)%, \(isAway ? "away" : "on the screen")")
        if isAway, running {
            task.updateTitle(Self.paused, subtitle: subtitle)
            endBridge()
            startBridge()
        }
        task.setTaskCompleted(success: !(isAway && running))
        (tries, askAgainAt) = (min(tries, 1), Date().addingTimeInterval(10))
    }

    /// The last hundredth belongs to saving.
    private static func reserve(_ total: Int64) -> Int64 { total / 100 + 1000 }

    private func tell(now: Bool = false) {
        guard #available(iOS 26.0, *), let task = long as? BGContinuedProcessingTask else { return }
        let all = total + Self.reserve(total)
        if task.progress.totalUnitCount != all { task.progress.totalUnitCount = all }
        task.progress.completedUnitCount = running ? min(all - 1, done + extra) : min(all, done == total ? all : done)
        guard now || Date().timeIntervalSince(toldAt) >= 1 else { return }
        toldAt = Date()
        if task.title != title || task.subtitle != subtitle { task.updateTitle(title, subtitle: subtitle) }
    }

    private func close(success: Bool) {
        closing = nil
        if #available(iOS 26.0, *), let task = long as? BGContinuedProcessingTask {
            task.expirationHandler = nil
            task.setTaskCompleted(success: success)
        }
        long = nil
        canLeave = false
        endBridge()
    }

    // MARK: The bridge

    private func startBridge() {
        guard bridge == .invalid else { return }
        bridge = UIApplication.shared.beginBackgroundTask(withName: "Barq transfer") {
            MainActor.assumeIsolated {
                let me = BackgroundActivity.shared
                if me.long == nil { ConnectionLog.add("background: the 30 seconds are over\(me.running ? ", " + me.speeds() : "")") }
                me.endBridge()
            }
        }
    }

    private func endBridge() {
        guard bridge != .invalid else { return }
        UIApplication.shared.endBackgroundTask(bridge)
        bridge = .invalid
    }
}

/// Ticks while Barq is away. A gap between two ticks means that iOS had stopped the app in between.
private final class AwayClock {
    private let lock = NSLock()
    private var timer: DispatchSourceTimer?
    private var (began, last, stopped) = (Date(), Date(), 0.0)

    func start() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "barq.away", qos: .userInteractive))
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.tick() }
        let old = lock.withLock { () -> DispatchSourceTimer? in
            defer { self.timer = timer }
            (began, last, stopped) = (Date(), Date(), 0)
            return self.timer
        }
        old?.cancel()
        timer.resume()
    }

    private func tick() {
        lock.withLock {
            let gap = Date().timeIntervalSince(last)
            // Away from the screen the ticks come late too. Only a long silence means that everything stood still.
            if gap > 5 { stopped += gap }
            last = Date()
        }
    }

    func stop() -> (away: TimeInterval, stopped: TimeInterval) {
        tick()
        return lock.withLock {
            timer?.cancel()
            timer = nil
            return (Date().timeIntervalSince(began), stopped)
        }
    }
}

/// Tells whether the iPhone is joined to a Wi-Fi network (router or hotspot).
/// Used for the Turbo tip: a phone joined to a network splits its radio time between
/// that network and the direct link.
@MainActor
final class WiFiMonitor: ObservableObject {
    static let shared = WiFiMonitor()

    @Published private(set) var isOnWiFi = false

    private let monitor = NWPathMonitor(requiredInterfaceType: .wifi)

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let joined = path.status == .satisfied
                && path.availableInterfaces.contains { $0.type == .wifi && $0.name.hasPrefix("en") }
            Task { @MainActor in self?.isOnWiFi = joined }
        }
        monitor.start(queue: DispatchQueue(label: "barq.wifi"))
    }
}
