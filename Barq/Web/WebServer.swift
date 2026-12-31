import Foundation
import Network
import Security

struct WebClient: Identifiable, Equatable {
    let id: String
    let label: String
}

struct WebUpload: Identifiable, Equatable {
    let id: String
    let name: String
    let size: Int64
    var received: Int64
    var done: Bool
    var savedToPhotos: Bool
}

/// What the person at the computer is saving right now.
struct WebDelivery: Equatable {
    var files: Int
    var bytes: Int64
    var sent: Int64
    var done: Bool
    var fraction: Double { bytes == 0 ? (done ? 1 : 0) : min(1, Double(sent) / Double(bytes)) }
}

/// A tiny HTTP/1.1 server so any phone with a browser (Android, another iPhone, a laptop)
/// can send files to this iPhone and fetch files from it over the local network.
///
/// Every request must carry the session key from the QR code (`k`) and a per-browser id (`c`).
/// The first time a browser shows up, the iPhone user is asked to allow it.
final class WebServer {
    struct Snapshot {
        var pending: WebClient?
        var approved: [WebClient]
        var uploads: [WebUpload]
        var uploadedBytes: Int64
        var downloadedBytes: Int64
        var completedDownloads: Int
        /// Files that are leaving at this moment.
        var openDownloads: Int
        /// Arrived, on their way into the photo library.
        var saving: Int
        var delivery: WebDelivery?
        var linkSpeed: Double
        var isComputerTheRouter: Bool
    }

    private final class Upload {
        let id: String
        let name: String
        let size: Int64
        let url: URL
        let received = ByteCounter()
        var done = false
        var finalizing = false
        var failed = false
        var savedToPhotos = false

        init(id: String, name: String, size: Int64, url: URL) {
            self.id = id
            self.name = name
            self.size = size
            self.url = url
        }
    }

    /// One answer to a download, and how far it got.
    private final class Part {
        let from: Int64
        var to: Int64
        init(from: Int64) { (self.from, to) = (from, from) }
    }

    private struct Delivery {
        let files: Int
        let bytes: Int64
        let counterBefore: Int64
        var done = false
        // One download can come in several parts: the browser goes on after a break, and download managers ask for eight at once,
        // the last one first. Only when no byte is missing is it done.
        var tag: String?
        var parts: [Part] = []

        var covered: Int64 {
            var sum: Int64 = 0, end: Int64 = 0
            for part in parts.sorted(by: { $0.from < $1.from }) where part.to > end {
                sum += part.to - max(end, part.from)
                end = part.to
            }
            return sum
        }

        func sent(_ counter: Int64) -> Int64 { done ? bytes : min(bytes, parts.isEmpty ? counter - counterBefore : covered) }
    }

    let token: String
    /// Typed by hand instead of the token. It only leads to the page: the iPhone still has to say yes.
    let code = String(Int.random(in: 1000...9999))
    private var wrongCodes = 0
    private(set) var port: UInt16 = 0

    private let lock = NSLock()
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var offered: [OutgoingFile] = []
    private var approved: [String: WebClient] = [:]
    private var approvedOrder: [String] = []
    private var denied: Set<String> = []
    private var pending: WebClient?
    private var uploads: [String: Upload] = [:]
    private var uploadOrder: [String] = []
    private var completedDownloads = 0
    private let uploadCounter = ByteCounter()
    private let downloadCounter = ByteCounter()
    private let folder: URL
    private let deviceName: String
    private let page: Data
    private var zip: ZipStream?
    private var delivery: Delivery?
    private var linkSpeed: Double = 0
    private var isDirectLink = false
    /// The iPhone joined the hotspot of the computer itself (Windows and Mac give themselves the .1), so there is no router either.
    private var isComputerTheRouter = false
    private var leaving: [ObjectIdentifier: NWConnection] = [:]
    private var isCancelled = false
    private var saving: [Upload] = []
    private var isSaving = false
    /// Barq's own website (the second one is its older address) may ask this iPhone for files too: only a secure page is allowed to save straight into a folder.
    /// It needs the same key and the same yes as every other browser.
    static var trustedOrigins: Set<String> = ["https://mnapp.pages.dev", "https://mustafanabilios.github.io"]
    private static let nothing = Data(count: 1024 * 1024)

    init(deviceName: String) {
        var bytes = [UInt8](repeating: 0, count: 12)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        token = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        self.deviceName = deviceName
        folder = FileStore.newFolder(in: FileStore.incomingRoot)
        if let url = Bundle.main.url(forResource: "index", withExtension: "html"),
           let data = try? Data(contentsOf: url) {
            page = data
        } else {
            page = Data("<!doctype html><title>Barq</title><p>Page missing.</p>".utf8)
        }
    }

    // MARK: Lifecycle

    /// Starts listening on the port browsers use by themselves, so the address stays short.
    func start() async throws -> UInt16 {
        for port in [80, 8080] as [UInt16] {
            if let ready = try? await startListener(port: port) { return ready }
        }
        return try await startListener(port: nil)
    }

    /// Starts listening again on the same address if possible, so pages that are already open keep working.
    func reopen() async throws {
        let (old, port) = lock.withLock { (listener, self.port) }
        old?.cancel()
        try? await Task.sleep(nanoseconds: 200_000_000)
        do {
            _ = try await startListener(port: port)
        } catch {
            _ = try await startListener(port: nil)
        }
    }

    private func startListener(port: UInt16?) async throws -> UInt16 {
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.noDelay = true
        let params = NWParameters(tls: nil, tcp: tcp)
        params.allowLocalEndpointReuse = true
        params.serviceClass = .responsiveData       // see NetConfig
        let listener: NWListener
        if let port, let nwPort = NWEndpoint.Port(rawValue: port) {
            listener = try NWListener(using: params, on: nwPort)
        } else {
            listener = try NWListener(using: params)
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        let ready: UInt16 = try await withCheckedThrowingContinuation { cont in
            let once = OnceFlag()
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.fire() { cont.resume(returning: listener.port?.rawValue ?? 0) }
                case .failed(let error):
                    if once.fire() { cont.resume(throwing: error) }
                    listener.cancel()
                case .cancelled:
                    if once.fire() { cont.resume(throwing: BarqError.cancelled) }
                default:
                    break
                }
            }
            listener.start(queue: DispatchQueue(label: "barq.web.listener", qos: .userInitiated))
        }
        lock.withLock {
            self.listener = listener
            self.port = ready
        }
        return ready
    }

    func stop() {
        lock.lock()
        let listener = self.listener
        let open = Array(connections.values)
        self.listener = nil
        connections.removeAll()
        zip?.cancel()
        lock.unlock()
        listener?.cancel()
        open.forEach { $0.cancel() }
        let folder = self.folder
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    // MARK: State shared with the UI

    func setOffered(_ files: [OutgoingFile]) {
        let new = files.count > 1 ? ZipStream(files.map { .init(url: $0.url, name: $0.name, size: $0.size) }) : nil
        lock.withLock {
            zip?.cancel()
            offered = files
            zip = new
            if delivery?.done == true { delivery = nil }
        }
    }

    /// Cable or hotspot: nothing between the iPhone and the computer.
    func setDirectLink(_ on: Bool) { lock.withLock { isDirectLink = on } }

    func resolvePending(allow: Bool) {
        lock.lock()
        if let client = pending {
            if allow {
                approved[client.id] = client
                approvedOrder.append(client.id)
            } else {
                denied.insert(client.id)
            }
        }
        pending = nil
        lock.unlock()
    }

    func snapshot() -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        return Snapshot(
            pending: pending,
            approved: approvedOrder.compactMap { approved[$0] },
            uploads: uploadOrder.compactMap { id in
                guard let u = uploads[id] else { return nil }
                return WebUpload(id: u.id, name: u.name, size: u.size, received: min(u.received.value, u.size),
                                 done: u.done, savedToPhotos: u.savedToPhotos)
            },
            uploadedBytes: uploadCounter.value,
            downloadedBytes: downloadCounter.value,
            completedDownloads: completedDownloads,
            openDownloads: leaving.count,
            saving: saving.count,
            delivery: delivery.map { WebDelivery(files: $0.files, bytes: $0.bytes, sent: $0.sent(downloadCounter.value), done: $0.done) },
            linkSpeed: linkSpeed,
            isComputerTheRouter: isComputerTheRouter
        )
    }

    // MARK: Connections

    private func accept(_ connection: NWConnection) {
        lock.lock(); connections[ObjectIdentifier(connection)] = connection; lock.unlock()
        // The same priority when Barq is not on the screen.
        connection.start(queue: DispatchQueue(label: "barq.web.conn", qos: .userInitiated))
        Task(priority: .userInitiated) {
            let http = HTTPConnection(connection)
            do {
                while let request = try await http.readRequest() {
                    let keepAlive = try await self.route(request, http: http)
                    guard keepAlive, !request.wantsClose, try await http.skipRest() else { break }
                }
            } catch {
                // Client went away or sent garbage: just drop the connection.
            }
            connection.cancel()
            self.lock.withLock { self.connections[ObjectIdentifier(connection)] = nil }
        }
    }

    private enum Access { case ok, pending, denied, badKey }

    private func access(_ request: HTTPRequest) -> Access {
        guard request.query["k"] == token else { return .badKey }
        guard let client = request.query["c"], !client.isEmpty, client.count <= 64 else { return .badKey }
        lock.lock(); defer { lock.unlock() }
        if approved[client] != nil { return .ok }
        if denied.contains(client) { return .denied }
        if pending == nil {
            pending = WebClient(id: client, label: Self.label(from: request.headers["user-agent"] ?? ""))
        }
        return .pending
    }

    /// Returns whether the connection can stay open.
    private func route(_ request: HTTPRequest, http: HTTPConnection) async throws -> Bool {
        let path = request.path
        http.common = []
        if let origin = request.headers["origin"], Self.trustedOrigins.contains(origin) {
            http.common = [("Access-Control-Allow-Origin", origin), ("Vary", "Origin"), ("Access-Control-Expose-Headers", "Content-Range, ETag")]
        }
        if request.method == "OPTIONS" {
            if !http.common.isEmpty {
                http.common += [("Access-Control-Allow-Methods", "GET, PUT, POST"), ("Access-Control-Allow-Headers", "Content-Type, Range"),
                                ("Access-Control-Allow-Private-Network", "true"), ("Access-Control-Max-Age", "3600")]
            }
            try await http.respond(status: 204)
            return true
        }

        if path == "/" || path == "/index.html" {
            guard request.query["k"] == token else {
                try await http.respond(status: 403, headers: [("Content-Type", "text/html; charset=utf-8")],
                                       body: Data(Self.expiredPage.utf8))
                return true
            }
            try await http.respond(status: 200, headers: [("Content-Type", "text/html; charset=utf-8")], body: page)
            return true
        }

        if path.count == 5, Int(path.dropFirst()) != nil {
            let right = lock.withLock { () -> Bool in
                guard wrongCodes < 30 else { return false }
                if path.dropFirst() == code { return true }
                wrongCodes += 1
                return false
            }
            if right {
                try await http.respond(status: 302, headers: [("Location", "/?k=\(token)")])
            } else {
                try await http.respond(status: 403, headers: [("Content-Type", "text/html; charset=utf-8")],
                                       body: Data(Self.expiredPage.utf8))
            }
            return true
        }

        // Barq's website has the four digits, but needs the real key.
        if path == "/api/key" {
            let right = lock.withLock { () -> Bool in
                guard wrongCodes < 30 else { return false }
                if request.query["code"] == code { return true }
                wrongCodes += 1
                return false
            }
            try await http.respondJSON(right ? ["k": token] : ["status": "expired"], status: right ? 200 : 403)
            return true
        }

        if path == "/favicon.ico" {
            try await http.respond(status: 204)
            return true
        }

        guard path.hasPrefix("/api/") else {
            try await http.respond(status: 404)
            return true
        }

        let state = access(request)

        if path == "/api/state" {
            if state == .ok, case .hostPort(let host, _) = http.connection.endpoint {
                let from = "\(host)".prefix { $0 != "%" }
                lock.withLock { isComputerTheRouter = from.hasSuffix(".1") && from != "127.0.0.1" }
            }
            switch state {
            case .badKey:
                try await http.respondJSON(["status": "expired"], status: 403)
            case .denied:
                try await http.respondJSON(["status": "denied"])
            case .pending:
                try await http.respondJSON(["status": "pending", "name": deviceName])
            case .ok:
                let body = lock.withLock { () -> [String: Any] in
                    var body: [String: Any] = ["status": "approved", "name": deviceName, "direct": isDirectLink || isComputerTheRouter]
                    body["files"] = offered.map { ["id": $0.id.uuidString, "name": $0.name, "size": $0.size] as [String: Any] }
                    body["sent"] = delivery?.sent(downloadCounter.value) ?? 0
                    body["delivered"] = delivery?.done ?? false
                    body["saving"] = saving.count
                    body["failed"] = uploads.values.filter(\.failed).count
                    return body
                }
                try await http.respondJSON(body)
            }
            return true
        }

        guard state == .ok else {
            try await http.respondJSON(["status": state == .denied ? "denied" : "pending"], status: 403)
            return true
        }

        let parts = path.split(separator: "/").map(String.init)   // ["api", "upload", id, "done"]

        if request.method == "POST", path == "/api/upload" {
            return try await startUploads(request, http: http)
        }
        if request.method == "PUT", parts.count == 3, parts[1] == "upload" {
            return try await receiveChunk(id: parts[2], request: request, http: http)
        }
        if request.method == "POST", parts.count == 4, parts[1] == "upload", parts[3] == "done" {
            return try await finishUpload(id: parts[2], http: http)
        }
        if request.method == "POST", path == "/api/begin" || path == "/api/finish" || path == "/api/link" {
            return try await hear(path, request, http: http)
        }
        if path == "/api/speed" {
            return try await speedTest(request, http: http)
        }
        if (request.method == "GET" || request.method == "HEAD"), parts.count == 3, parts[1] == "zip" {
            return try await serveZip(request, http: http)
        }
        if (request.method == "GET" || request.method == "HEAD"), parts.count == 3, parts[1] == "file" {
            return try await serveFile(id: parts[2], request: request, http: http)
        }
        try await http.respond(status: 404)
        return true
    }

    // MARK: Uploads (browser → iPhone)

    private func startUploads(_ request: HTTPRequest, http: HTTPConnection) async throws -> Bool {
        let body = try await http.readBodyData(length: request.contentLength)
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let files = json["files"] as? [[String: Any]], !files.isEmpty, files.count <= 5000 else {
            try await http.respondJSON(["error": "bad request"], status: 400)
            return true
        }
        let total = files.reduce(Int64(0)) { $0 + ((($1["size"] as? NSNumber)?.int64Value) ?? 0) }
        if total + 100 * 1024 * 1024 > FileStore.availableSpace() {
            try await http.respondJSON(["error": "space"], status: 413)
            return true
        }
        var ids: [String] = []
        for file in files {
            let name = FileStore.sanitize((file["name"] as? String) ?? "File")
            let size = max(0, ((file["size"] as? NSNumber)?.int64Value) ?? 0)
            let id = UUID().uuidString
            let url = FileStore.uniqueURL(in: folder, name: name)
            try FileStore.preallocate(url, size: size)
            let upload = Upload(id: id, name: name, size: size, url: url)
            lock.withLock {
                uploads[id] = upload
                uploadOrder.append(id)
            }
            ids.append(id)
        }
        try await http.respondJSON(["ids": ids])
        return true
    }

    private func upload(_ id: String) -> Upload? {
        lock.lock(); defer { lock.unlock() }
        return uploads[id]
    }

    private func receiveChunk(id: String, request: HTTPRequest, http: HTTPConnection) async throws -> Bool {
        let length = request.contentLength
        guard let upload = upload(id), !upload.done,
              let offset = Int64(request.query["offset"] ?? ""), offset >= 0,
              offset + Int64(length) <= upload.size else {
            if length > 0 { return false }
            try await http.respondJSON(["error": "bad chunk"], status: 400)
            return true
        }
        let handle = try FileHandle(forWritingTo: upload.url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(offset))
        try await http.readBody(length: length) { chunk in
            try handle.write(contentsOf: chunk)
            upload.received.add(chunk.count)
            self.uploadCounter.add(chunk.count)
        }
        try await http.respondJSON(["ok": true])
        return true
    }

    private func finishUpload(id: String, http: HTTPConnection) async throws -> Bool {
        let (known, start) = lock.withLock { () -> (Bool, Bool) in
            guard let upload = uploads[id] else { return (false, false) }
            if upload.done || upload.finalizing { return (true, false) }
            upload.finalizing = true
            upload.failed = false
            saving.append(upload)
            defer { isSaving = true }
            return (true, !isSaving)
        }
        // Photos is much faster with one change for many items than with one change each, so they are saved behind the
        // browser's back. It sees in the state when all of them are safe.
        if start { Task { await self.saveUploads() } }
        try await http.respondJSON(known ? ["ok": true] : ["error": "unknown"], status: known ? 200 : 404)
        return true
    }

    private func saveUploads() async {
        while true {
            let batch = lock.withLock { () -> [Upload] in
                if saving.isEmpty { isSaving = false }
                return Array(saving.prefix(25))
            }
            if batch.isEmpty { return }
            let result = await FileStore.finalize(batch.map { (url: $0.url, name: $0.name) })
            lock.withLock {
                for upload in batch {
                    upload.finalizing = false
                    upload.failed = result.failed != nil
                    upload.done = result.failed == nil
                    upload.savedToPhotos = result.photos > 0 && FileKind.of(name: upload.name).isMedia
                    if upload.done { upload.received.set(upload.size) }
                }
                saving.removeFirst(batch.count)
            }
        }
    }

    // MARK: Downloads (iPhone → browser)

    private func serveFile(id: String, request: HTTPRequest, http: HTTPConnection) async throws -> Bool {
        let file = lock.withLock { offered.first { $0.id.uuidString == id } }
        guard let file, FileManager.default.fileExists(atPath: file.url.path) else {
            try await http.respond(status: 404)
            return true
        }
        return try await serve(name: file.name, type: "application/octet-stream", size: file.size, tag: "\"\(file.id.uuidString)\"", request, http) { range, sent in
            try await self.pump(file.url, offset: range.lowerBound, count: range.upperBound - range.lowerBound + 1, http, sent)
        }
    }

    private func serveZip(_ request: HTTPRequest, http: HTTPConnection) async throws -> Bool {
        guard let zip = lock.withLock({ zip }) else {
            try await http.respond(status: 404)
            return true
        }
        return try await serve(name: "Barq.zip", type: "application/zip", size: zip.size, tag: zip.tag, request, http) { range, sent in
            try await zip.pieces(range) { piece in
                switch piece {
                case .bytes(let data):
                    try await http.connection.sendData(data)
                    sent(data.count)
                case .file(let url, let offset, let count):
                    try await self.pump(url, offset: offset, count: count, http, sent)
                }
            }
        }
    }

    /// The whole thing or a part of it: a browser asks for a part when it goes on after a lost connection.
    private func serve(name: String, type: String, size: Int64, tag: String, _ request: HTTPRequest, _ http: HTTPConnection,
                       send: (ClosedRange<Int64>, @escaping (Int) -> Void) async throws -> Void) async throws -> Bool {
        // The person pressed Cancel in the page: the browser's own download tries to go on for a while.
        if request.headers["range"] != nil, request.headers["origin"] == nil, lock.withLock({ isCancelled }) {
            try await http.respond(status: 410)
            return true
        }
        var part: ClosedRange<Int64>?
        let same = request.headers["if-range"].map { $0 == tag } ?? true
        if request.headers["range"] != nil, same {
            guard let range = request.range(for: size) else {
                try await http.respond(status: 416, headers: [("Content-Range", "bytes */\(size)")])
                return true
            }
            part = range
        }
        let whole = part ?? 0...max(0, size - 1)
        var headers: [(String, String)] = [
            ("Content-Type", type),
            ("Content-Disposition", Self.contentDisposition(name)),
            ("Accept-Ranges", "bytes"),
            ("ETag", tag),
            ("Content-Length", String(size == 0 ? 0 : whole.upperBound - whole.lowerBound + 1))
        ]
        if let part { headers.append(("Content-Range", "bytes \(part.lowerBound)-\(part.upperBound)/\(size)")) }
        try await http.respond(status: part == nil ? 200 : 206, headers: headers, body: nil)
        guard request.method == "GET" else { return true }
        let line = ObjectIdentifier(http.connection)
        // A page that saves by itself says when it is done. An ordinary download can't, so its bytes are counted.
        let mine = Part(from: whole.lowerBound)
        lock.withLock {
            leaving[line] = http.connection
            guard request.headers["origin"] == nil, let now = delivery, !now.done, now.tag == nil || now.tag == tag else { return }
            delivery?.tag = tag
            delivery?.parts.append(mine)
        }
        defer { lock.withLock { leaving[line] = nil } }
        if size > 0 { try await send(whole) { count in self.lock.withLock { mine.to += Int64(count) } } }
        lock.withLock {
            guard let now = delivery, !now.done, now.parts.contains(where: { $0 === mine }), now.covered >= size else { return }
            delivery?.done = true
            completedDownloads += now.files
        }
        return true
    }

    /// Streams part of a file. The next piece is read while the one before it is still leaving.
    private func pump(_ url: URL, offset: Int64, count: Int64, _ http: HTTPConnection, _ report: (Int) -> Void) async throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(offset))
        var left = count, sent: Int64 = 0
        func read() -> Task<Data?, Error> {
            let want = Int(min(Int64(NetConfig.ioChunk), left))
            left -= Int64(want)
            return Task.detached(priority: .userInitiated) { want == 0 ? nil : try handle.read(upToCount: want) }
        }
        let outbox = Outbox(http.connection)
        var ahead = read()
        while let chunk = try await ahead.value {
            ahead = read()
            do { try await outbox.send(chunk) } catch {
                _ = try? await ahead.value
                throw error
            }
            downloadCounter.add(chunk.count)
            report(chunk.count)
            sent += Int64(chunk.count)
        }
        try await outbox.flush()
        // The file got shorter while it was being sent.
        guard sent == count else { throw BarqError.connectionClosed }
    }

    // MARK: What the page tells the iPhone, and how fast the way between them is

    private func hear(_ path: String, _ request: HTTPRequest, http: HTTPConnection) async throws -> Bool {
        let body = try await http.readBodyData(length: request.contentLength)
        let json = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
        lock.withLock {
            switch path {
            case "/api/begin":
                isCancelled = false
                delivery = Delivery(files: (json["files"] as? NSNumber)?.intValue ?? 1, bytes: max(0, (json["bytes"] as? NSNumber)?.int64Value ?? 0),
                                    counterBefore: downloadCounter.value)
            case "/api/finish":
                guard var now = delivery, !now.done else { return }
                if json["ok"] as? Bool == true {
                    now.done = true
                    completedDownloads += now.files
                    delivery = now
                } else {
                    delivery = nil
                    isCancelled = true
                    leaving.values.forEach { $0.cancel() }
                }
            default:
                linkSpeed = max(0, (json["speed"] as? NSNumber)?.doubleValue ?? 0)
            }
        }
        try await http.respondJSON(["ok": true])
        return true
    }

    /// Bytes that mean nothing, straight from memory, or taken and thrown away.
    private func speedTest(_ request: HTTPRequest, http: HTTPConnection) async throws -> Bool {
        if request.method == "GET" {
            var left = min(4_000_000_000, max(0, Int64(request.query["bytes"] ?? "") ?? 0))
            try await http.respond(status: 200, headers: [("Content-Type", "application/octet-stream"), ("Content-Length", String(left))])
            let outbox = Outbox(http.connection)
            while left > 0 {
                let count = Int(min(left, Int64(Self.nothing.count)))
                try await outbox.send(count == Self.nothing.count ? Self.nothing : Data(count: count))
                left -= Int64(count)
            }
            try await outbox.flush()
        } else {
            try await http.readBody(length: request.contentLength) { _ in }
            try await http.respondJSON(["ok": true])
        }
        return true
    }

    // MARK: Helpers

    static func contentDisposition(_ name: String) -> String {
        let ascii = name.unicodeScalars.map { $0.isASCII && $0 != "\"" && $0 != "\\" && $0.value >= 32 ? String($0) : "_" }.joined()
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let encoded = name.addingPercentEncoding(withAllowedCharacters: allowed) ?? ascii
        return "attachment; filename=\"\(ascii)\"; filename*=UTF-8''\(encoded)"
    }

    static func label(from userAgent: String) -> String {
        if userAgent.contains("Android") { return String(localized: "Android phone") }
        if userAgent.contains("iPhone") { return String(localized: "iPhone browser") }
        if userAgent.contains("iPad") { return String(localized: "iPad browser") }
        // "Windows · Chrome": names, the same in every language.
        let browser = [("Edg/", "Edge"), ("OPR/", "Opera"), ("Firefox/", "Firefox"), ("Chrome/", "Chrome"), ("Safari/", "Safari")].first { userAgent.contains($0.0) }?.1
        for (word, system) in [("Windows", "Windows"), ("Macintosh", "Mac"), ("CrOS", "Chromebook"), ("Linux", "Linux")] where userAgent.contains(word) {
            return [system, browser].compactMap { $0 }.joined(separator: " · ")
        }
        return String(localized: "Browser")
    }

    static let expiredPage = """
    <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>Barq</title><style>body{font-family:-apple-system,Roboto,system-ui,sans-serif;background:#fff;color:#000;
    display:flex;min-height:100vh;align-items:center;justify-content:center;margin:0;text-align:center;padding:24px}
    @media(prefers-color-scheme:dark){body{background:#000;color:#fff}}</style></head>
    <body><div><h2>Barq</h2><p>This link has expired. Scan the QR code on the iPhone again.</p>
    <p dir="rtl">انتهت صلاحية هذا الرابط. امسح رمز QR على الآيفون مرة أخرى.</p></div></body></html>
    """
}
