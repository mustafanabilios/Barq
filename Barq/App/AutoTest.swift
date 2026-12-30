#if DEBUG
import CryptoKit
import Network
import Photos
import SwiftUI

/// Plays one side of real transfers between two simulated iPhones: `-auto receive` or `-auto send`.
/// scripts/two_phones.sh drives it and reads Documents/auto.log.
@MainActor
enum AutoTest {
    static var role: String? { UserDefaults.standard.string(forKey: "auto") }
    /// Small batches make a move last long enough to disturb it.
    nonisolated static var batchSize: Int? {
        let n = UserDefaults.standard.integer(forKey: "moveBatch")
        return n > 0 ? n : nil
    }
    private static var running = false
    private static let start = Date()

    static func run(_ flow: Flow) {
        guard let role, !running else { return }
        running = true
        AppSettings.shared.onboarded = true
        AppSettings.shared.sawIntro = true
        AppSettings.shared.seenVersion = WhatsNewView.version
        AppSettings.shared.saveMediaToPhotos = UserDefaults.standard.bool(forKey: "photos")
        AppSettings.shared.deviceName = role == "receive" ? "Receiver" : "Sender"
        if role == "move" || role == "copy" || AppSettings.shared.saveMediaToPhotos {
            log("opened, access to photos \(PHPhotoLibrary.authorizationStatus(for: .readWrite).rawValue), to add \(PHPhotoLibrary.authorizationStatus(for: .addOnly).rawValue)")
        }
        Task {
            // What the person reads while the other phone's photo library is busy.
            var said = false
            while role == "move" || role == "receive" {
                let saving = TransferCenter.shared.active?.move != nil && TransferCenter.shared.active?.isSaving == true
                if saving, !said { log("the screen says Saving, advice about Wi-Fi: \(TransferCenter.shared.active?.suggestLeavingWiFi == true)") }
                if said, !saving, TransferCenter.shared.active?.isFinal == false { log("photos are moving again") }
                said = saving
                await pause(0.25)
            }
        }
        Task {
            switch role {
            case "send": await send(flow)
            case "move": await move(flow)
            case "copy": await copy()
            case "web": await web(flow)
            default: await receive(flow)
            }
        }
    }

    private static func log(_ text: String) {
        let url = FileStore.documents.appendingPathComponent("auto.log")
        let line = String(format: "%7.2f ", Date().timeIntervalSince(start)) + text + "\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    private static func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }

    private static func wait(_ seconds: Double, until ready: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if ready() { return true }
            await pause(0.05)
        }
        return ready()
    }

    /// Says yes to everything. Stays on "Done!" until the app has been left and opened again, as a person would.
    private static func receive(_ flow: Flow) async {
        beat()
        let center = TransferCenter.shared
        flow.go(.receive)
        _ = await wait(10, until: { PeerService.shared.isVisible })
        if AppSettings.shared.saveMediaToPhotos {
            // The simulator rebuilds the thumbnails of its sample photos first, without the video chip it wants for that.
            // Until it is done nobody can save a photo.
            let asked = Date()
            await heart(0)
            log(String(format: "the photo library was busy for %.0f s", Date().timeIntervalSince(asked)))
            await listLibrary()
        }
        log("ready, visible: \(PeerService.shared.isVisible), denied: \(PeerService.shared.localNetworkDenied)")
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                await pause(0.7)
                if center.active?.isFinal == true { center.dismissActive() }
                log("opened again")
            }
        }
        var reported: Date?
        while true {
            if let request = center.incoming {
                log(request.move.map { "asked for a move of \($0.items)" } ?? "asked \(request.files.count) files")
                DotPipeline.isOff = request.files.first?.name.contains("plain") == true
                // A person can only say yes to a question that is on the screen.
                if await wait(5, until: { center.shownQuestion == request.id }) { log("the question is on the screen") } else { log("the question DID NOT APPEAR") }
                await pause(0.4)
                center.answer(accept: true)
            }
            if let active = center.active, active.isFinal, let at = active.finishedAt, at != reported {
                reported = at
                log(active.phase == .done ? "done \(active.fileCount)" : "failed \(active.phase)")
                if active.move != nil {
                    log("connection log:\n" + ConnectionLog.text.suffix(2500))
                    await listLibrary()
                }
            }
            await pause(0.05)
        }
    }

    /// Everything in Photos, one line each, so that both phones can be compared: what Photos says about it, and
    /// a fingerprint of every file it is made of.
    @discardableResult
    private static func listLibrary() async -> [String] {
        var lines: [String] = []
        let result = PHAsset.fetchAssets(with: nil)
        for index in 0..<result.count {
            let asset = result.object(at: index)
            var parts: [String] = []
            for resource in PHAssetResource.assetResources(for: asset) {
                var hash = SHA256()
                let options = PHAssetResourceRequestOptions()
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    PHAssetResourceManager.default().requestData(for: resource, options: options, dataReceivedHandler: { hash.update(data: $0) }) { _ in cont.resume() }
                }
                parts.append("\(resource.type.rawValue):\(resource.originalFilename):" + hash.finalize().prefix(6).map { String(format: "%02x", $0) }.joined())
            }
            let place = asset.location.map { String(format: "%.3f,%.3f", $0.coordinate.latitude, $0.coordinate.longitude) } ?? "-"
            lines.append("\(asset.mediaType.rawValue) \(Int(asset.creationDate?.timeIntervalSince1970 ?? 0)) \(asset.isFavorite ? "fav" : "-") "
                         + "\(asset.mediaSubtypes.contains(.photoLive) ? "live" : "-") \(place) " + parts.sorted().joined(separator: "|"))
        }
        let url = FileStore.documents.appendingPathComponent("library.txt")
        try? lines.sorted().joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        log("library listed, \(lines.count) items")
        return lines
    }

    /// One phone, no link: everything is read from Photos the way a move reads it, and saved the way a move saves it.
    /// Afterwards the library must hold everything exactly twice.
    private static func copy() async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        await heart(3)
        let before = await listLibrary()
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let found = PHAsset.fetchAssets(with: options)
        let source = LibrarySource((0..<found.count).map { found.object(at: $0) }, forAndroid: false, fromCloud: false)
        let began = Date()
        var files = 0
        while let batch = await source.next() {
            let folder = FileStore.newFolder(in: FileStore.incomingRoot)
            var groups: [Int: [Arrived]] = [:]
            for (n, file) in batch.files.enumerated() {
                let url = folder.appendingPathComponent("\(n)." + file.url.pathExtension)
                do { try FileManager.default.copyItem(at: file.url, to: url) } catch { log("copy FAILED \(file.name): \(error)") }
                groups[file.info?.group ?? 1_000_000 + n, default: []].append(Arrived(url: url, name: file.name, info: file.info))
            }
            let result = await FileStore.finalize(groups.sorted { $0.key < $1.key }.map(\.value))
            files += result.photos
            log("batch of \(batch.items): \(batch.files.count) files read, \(result.photos) saved, failed: \(result.failed ?? "none")")
        }
        log(String(format: "copied %d files in %.1f s, %d left behind", files, Date().timeIntervalSince(began), source.left))
        let after = await listLibrary()
        func counts(_ lines: [String]) -> [String: Int] { lines.reduce(into: [:]) { $0[$1, default: 0] += 1 } }
        let now = counts(after), wanted = counts(before).mapValues { $0 * 2 }
        for (line, count) in wanted where now[line, default: 0] != count { log("wanted \(count), have \(now[line, default: 0]): \(line.prefix(260))") }
        for (line, count) in now where wanted[line] == nil { log("not expected, \(count): \(line.prefix(260))") }
        let live = before.filter { $0.contains(" live ") }.count, hearts = before.filter { $0.contains(" fav ") }.count
        log("copy \(now == wanted && !before.isEmpty ? "PASSED" : "FAILED"): \(before.count) photos and videos, \(live) live, \(hearts) with a heart")
    }

    /// Hearts for the newest photos. With 0 the newest keeps what it has: a change that changes nothing.
    private static func heart(_ count: Int) async {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = max(1, count)
        let newest = PHAsset.fetchAssets(with: options)
        try? await PHPhotoLibrary.shared().performChanges {
            newest.enumerateObjects { asset, _, _ in PHAssetChangeRequest(for: asset).isFavorite = count > 0 || asset.isFavorite }
        }
    }

    /// How fast this app may count, read and be woken up, on the screen and away. Shows what iOS holds back.
    nonisolated private static func measure(_ url: URL) {
        func count() -> Double {
            let from = DispatchTime.now().uptimeNanoseconds
            var x: UInt64 = 88172645463325252
            for _ in 0..<20_000_000 { x ^= x << 13; x ^= x >> 7; x ^= x << 17 }
            return x == 0 ? 0 : Double(DispatchTime.now().uptimeNanoseconds - from) / 1e6
        }
        func read() -> Double {
            let fd = open(url.path, O_RDONLY)
            defer { close(fd) }
            _ = fcntl(fd, F_NOCACHE, 1)
            let buffer = UnsafeMutableRawPointer.allocate(byteCount: 4 << 20, alignment: 16384)
            defer { buffer.deallocate() }
            let from = DispatchTime.now().uptimeNanoseconds
            var got = 0
            for part in 0..<8 { got += max(0, pread(fd, buffer, 4 << 20, off_t(Int.random(in: 0..<60) * (4 << 20) + part * 4096))) }
            return Double(got) / 1e6 / (Double(DispatchTime.now().uptimeNanoseconds - from) / 1e9)
        }
        let thread = Thread {
            while true {
                let (c, r) = (count(), read())
                let from = DispatchTime.now().uptimeNanoseconds
                usleep(10_000)
                let nap = Double(DispatchTime.now().uptimeNanoseconds - from) / 1e6
                let line = String(format: "counting %.0f ms, reading %.0f MB/s, 10 ms of sleep take %.0f ms", c, r, nap)
                Task { @MainActor in log(line) }
                Thread.sleep(forTimeInterval: 4)
            }
        }
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// Offers a file to a computer and says yes to it. scripts/leave_test.sh is the computer, and leaves Barq in the middle.
    private static func web(_ flow: Flow) async {
        let web = WebShareCenter.shared
        let url = FileStore.newFolder(in: FileStore.outgoingRoot).appendingPathComponent("film.mov")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        if let handle = try? FileHandle(forWritingTo: url) {
            for block in 0..<max(1, UserDefaults.standard.integer(forKey: "size")) {
                var piece = Data(count: 1_000_000)
                piece.withUnsafeMutableBytes { bytes in for i in stride(from: 0, to: bytes.count, by: 8) { bytes.storeBytes(of: UInt64(block * 1_000_003 + i), toByteOffset: i, as: UInt64.self) } }
                try? handle.write(contentsOf: piece)
            }
            try? handle.close()
        }
        flow.selection.restore([OutgoingFile(url: url)])
        flow.go(.computer)
        guard await wait(20, until: { web.status == .running && web.offered.count == 1 }) else { return log("web FAILED, not running") }
        log("ready \(web.testPort) \(web.testKey) \(web.offered[0].id.uuidString) \(url.path)")
        measure(url)
        var (could, was, printed) = (false, UIApplication.shared.applicationState, 0)
        while true {
            if web.pending != nil {
                web.resolvePending(allow: true)
                log("said yes to the computer")
            }
            if BackgroundActivity.shared.canLeave != could {
                could.toggle()
                log("iOS keeps Barq running: \(could)")
            }
            let now = UIApplication.shared.applicationState
            if now != was { log("app is \(now == .active ? "on the screen" : now == .background ? "away" : "between")"); was = now }
            let lines = ConnectionLog.text.split(separator: "\n").filter { $0.contains("background:") || $0.contains("review:") }
            if lines.count > printed { lines[printed...].forEach { log(String($0)) }; printed = lines.count }
            await pause(0.1)
        }
    }

    /// Moves the whole library each time the script asks for it.
    private static func move(_ flow: Flow) async {
        let center = TransferCenter.shared
        let plan = MovePlan.shared
        let before = (try? String(contentsOf: FileStore.documents.appendingPathComponent("auto.log"), encoding: .utf8)) ?? ""
        let first = before.split(separator: "\n").filter { $0.contains(" move ") && $0.contains("starts") }.count + 1
        await plan.load()
        log("ready: \(plan.photos) photos and \(plan.videos) videos, access \(plan.access)")
        for round in first... {
            let go = FileStore.documents.appendingPathComponent("go\(round)")
            while !FileManager.default.fileExists(atPath: go.path) { await pause(0.1) }
            if round == 1 {
                await heart(3)
            }
            await plan.load()
            await listLibrary()
            log("move \(round) starts, \(plan.count) in the library")
            plan.isChosen = true
            flow.go(.sendWho)
            guard await wait(20, until: { !PeerService.shared.peers.isEmpty }), let peer = PeerService.shared.peers.first else {
                log("move \(round) FAILED, nobody found")
                flow.goHome()
                continue
            }
            let began = Date()
            plan.start(to: .iphone(peer))
            _ = await wait(5, until: { center.active != nil || plan.notice != nil })
            if plan.notice != nil {
                log("move \(round) nothing new")
                plan.notice = nil
                flow.goHome()
                continue
            }
            _ = await wait(150, until: { center.active?.isFinal ?? true })
            let active = center.active
            log("move \(round) " + (active?.phase == .done ? "OK" : "FAILED \(String(describing: active?.phase))")
                + String(format: " %.1f s, %d moved, %d left, %.0f MB, %.0f MB/s", Date().timeIntervalSince(began), active?.move?.done ?? 0,
                         active?.move?.left ?? 0, Double(active?.transferred ?? 0) / 1e6, (active?.averageSpeed ?? 0) / 1e6))
            if active?.phase != .done { log("connection log:\n" + ConnectionLog.text.suffix(2500)) }
            if active?.isFinal == true { center.dismissActive() } else { center.cancelActive() }
            flow.goHome()
        }
    }

    /// Sends a small batch each time the script drops a "go" file in Documents.
    /// A sign of life from the main thread, once a second. If it stays away, the script looks at what the app is stuck in.
    private static func beat() {
        let url = FileStore.documents.appendingPathComponent("beat")
        Task { @MainActor in
            while true {
                try? Data().write(to: url)
                await pause(1)
            }
        }
    }

    private static func send(_ flow: Flow) async {
        beat()
        let center = TransferCenter.shared
        // The script closes the app now and then. Go on with the round after the last one.
        let before = (try? String(contentsOf: FileStore.documents.appendingPathComponent("auto.log"), encoding: .utf8)) ?? ""
        let first = before.split(separator: "\n").filter { $0.contains(" round ") }.count + 1
        log("ready")
        for round in first... {
            let go = FileStore.documents.appendingPathComponent("go\(round)")
            while !FileManager.default.fileExists(atPath: go.path) { await pause(0.1) }
            let folder = FileStore.newFolder(in: FileStore.outgoingRoot)
            var files: [OutgoingFile] = []
            // After the first five rounds: big files, every other time without the moving picture.
            let measuring = round > 5
            DotPipeline.isOff = measuring && round % 2 == 0
            let kind = DotPipeline.isOff ? "plain" : "report"
            let sizes: [Int] = measuring ? [600_000_000] : [30_000_000, 1_200_000, 0, 77]
            for (index, size) in sizes.enumerated() {
                let url = folder.appendingPathComponent("\(kind) \(round)-\(index).pdf")
                FileManager.default.createFile(atPath: url.path, contents: measuring ? nil : Data(repeating: UInt8(round & 255), count: size))
                if measuring, let handle = try? FileHandle(forWritingTo: url) {
                    try? handle.truncate(atOffset: UInt64(size))
                    try? handle.close()
                }
                files.append(OutgoingFile(url: url))
            }
            flow.go(.sendWhat)
            await pause(0.2)
            flow.selection.restore(files)
            flow.go(.sendWho)
            var peer: PeerDevice
            if await wait(8, until: { !PeerService.shared.peers.isEmpty }), let found = PeerService.shared.peers.first {
                peer = found
            } else {
                // Some test machines don't let simulators discover each other. The script then says where the other one listens.
                log("not discovered (denied: \(PeerService.shared.localNetworkDenied)), using the address")
                let port = (try? String(contentsOf: go, encoding: .utf8)).flatMap { UInt16($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                guard let port else {
                    log("round \(round) FAILED nobody is listening")
                    flow.goHome()
                    continue
                }
                peer = PeerDevice(id: "R", name: "Receiver", endpoint: NWEndpointBox(endpoint: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)))
            }
            let began = Date()
            center.send(flow.selection.take(), to: peer)
            _ = await wait(75, until: { center.active?.isFinal ?? true })
            let phase = center.active?.phase
            let took = String(format: "%.1f s", Date().timeIntervalSince(began))
            if phase != .done || ConnectionLog.text.contains("newer address") { log("connection log:\n" + ConnectionLog.text.suffix(1500)) }
            log("round \(round) " + (phase == .done ? "OK " : "FAILED \(String(describing: phase)) ") + took
                + (measuring ? (DotPipeline.isOff ? ", 600 MB without dots" : ", 600 MB with dots") : ""))
            if center.active?.isFinal == true { center.dismissActive() } else { center.cancelActive() }
            flow.goHome()
        }
    }
}
#endif
