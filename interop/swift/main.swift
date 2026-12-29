// Runs the iPhone's real transfer engine on a Mac against the Android's real engine.
//   harness full <javaPort> <sendDir> <root>   pair, send a folder, then receive one back
//   harness send <port> <sendDir> <root>       send only (through a proxy that cuts the link)
//   harness move <port> <sendDir> <root>       send a folder the way a whole photo library goes
//   harness self <sendDir> <root>              iPhone engine to iPhone engine
//   harness awkward <root>                   a sleeping receiver, a lost question, stopping while connecting
//   harness web <folder> <root> [all]          the browser server with the biggest file, or all of them; prints its URL
import Foundation
import Network

let token = "interop-token"
setvbuf(stdout, nil, _IONBF, 0)
UserDefaults.standard.set(false, forKey: "saveMediaToPhotos")
let args = CommandLine.arguments

func say(_ text: String) { print("  [swift] " + text) }

func files(in dir: String) throws -> [OutgoingFile] {
    try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: dir), includingPropertiesForKeys: nil)
        .filter { !$0.lastPathComponent.hasPrefix(".") }
        .sorted { $0.path < $1.path }
        .map { OutgoingFile(url: $0) }
}

let testPicture = String(repeating: "aB3/+", count: 12_000)

func rate(_ bytes: Int64, since start: Date) -> String { String(format: "%.0f MB/s", Double(bytes) / 1e6 / Date().timeIntervalSince(start)) }

func send(_ dir: String, port: UInt16) async throws {
    let list = try files(in: dir)
    let session = SendSession(files: list, to: .android(host: "127.0.0.1", port: port, token: token), senderID: "swift", senderName: "Swift Phone") { testPicture }
    session.onStatus = { status in
        if case .reconnecting(let on) = status { say("sender reconnecting=\(on)") }
    }
    let start = Date()
    let result = try await session.run()
    say("sent \(result.savedToFiles + result.savedToPhotos) files, \(rate(session.totalBytes, since: start))")
}

/// Forty files at a time, as if they came out of a photo library.
final class FolderSource: MoveSource {
    private let all: [OutgoingFile]
    private var index = 0
    init(_ all: [OutgoingFile]) { self.all = all }
    var items: Int { all.count }
    var units: Int64 { all.reduce(0) { $0 + $1.size } }
    var left: Int { 0 }
    func next() async -> MoveBatch? {
        guard index < all.count else { return nil }
        let part = Array(all[index..<min(all.count, index + 40)])
        index += part.count
        try? await Task.sleep(nanoseconds: 30_000_000)
        return MoveBatch(files: part.map { OutgoingFile(url: $0.url, info: PhotoInfo(date: 1_500_000_000.5, role: "photo")) }, ids: part.map(\.name),
                         items: part.count, units: part.reduce(0) { $0 + $1.size }, folder: nil)
    }
}

func move(_ dir: String, port: UInt16) async throws {
    let ledger = MoveLedger(phone: "java")
    let source = FolderSource(try files(in: dir))
    let sender = MoveSender(source, to: .android(host: "127.0.0.1", port: port, token: token), senderID: "swift", senderName: "Swift Phone")
    sender.onSaved = { ledger.add($0) }
    let start = Date()
    let left = try await sender.run()
    let end = sender.snapshot
    let known = MoveLedger(phone: "java")
    guard left == 0, end.fraction == 1, end.items == source.items, end.bytes == source.units, (try files(in: dir)).allSatisfy({ known.has($0.name) }) else {
        throw BarqError.protocolError("move ended with \(end)")
    }
    say("moved \(end.items) files, \(rate(end.bytes, since: start)), all remembered")
}

actor Waiter {
    private var result: Result<Int, Error>?
    func set(_ r: Result<Int, Error>) { result = result ?? r }
    func wait(seconds: Int) async throws -> Int {
        for _ in 0..<(seconds * 20) {
            if let result { return try result.get() }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw BarqError.noRoute
    }
}

func startReceiver(_ waiter: Waiter) async throws -> UInt16 {
    let listener = try NWListener(using: NetConfig.tcpParameters(peerToPeer: false))
    listener.newConnectionHandler = { connection in
        IncomingRouter.handle(connection) { session in
            let start = Date()
            if let picture = session.offer.picture { say(picture == testPicture ? "picture arrived" : "PICTURE BROKEN") }
            session.onEvent = { event in
                switch event {
                case .reconnecting(let on): say("receiver reconnecting=\(on)")
                case .finished where session.offer.move?.last == false: break
                case .finished(_, let count):
                    say("received \(count) files, \(rate(session.totalBytes, since: start))")
                    Task { await waiter.set(.success(count)) }
                case .failed(let error): Task { await waiter.set(.failure(error)) }
                }
            }
            await session.accept()
        }
    }
    return try await withCheckedThrowingContinuation { cont in
        let once = OnceFlag()
        listener.stateUpdateHandler = { state in
            if case .ready = state, once.fire() { cont.resume(returning: listener.port!.rawValue) }
            if case .failed(let error) = state, once.fire() { cont.resume(throwing: error) }
        }
        listener.start(queue: DispatchQueue(label: "test.listener"))
    }
}

/// Counts what arrives and can misbehave on the first connections.
final class Receiver {
    enum Mood { case fine, asleep, forgetful }
    private let lock = NSLock()
    private var mood: Mood
    private(set) var offers = 0
    private var listener: NWListener?
    init(_ mood: Mood) { self.mood = mood }

    func start(port: UInt16) async throws {
        let params = NetConfig.tcpParameters(peerToPeer: false)
        params.allowLocalEndpointReuse = true
        let listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: port)!)
        listener.newConnectionHandler = { connection in
            let asleep = self.lock.withLock { () -> Bool in
                guard self.mood == .asleep else { return false }
                self.mood = .fine
                return true
            }
            if asleep { connection.start(queue: .global()); return }      // accepted, but nobody reads it
            IncomingRouter.handle(connection) { session in
                let forget = self.lock.withLock { () -> Bool in
                    self.offers += 1
                    defer { self.mood = .fine }
                    return self.mood == .forgetful
                }
                if forget {
                    // As if the app had been closed and opened again while the question was showing.
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    SessionRegistry.shared.remove(session.offer.sessionID)
                    connection.cancel()
                } else {
                    await session.accept()
                }
            }
        }
        listener.start(queue: DispatchQueue(label: "test.receiver"))
        self.listener = listener
        try await Task.sleep(nanoseconds: 300_000_000)
    }

    func stop() { listener?.cancel() }
}

func awkward() async throws {
    let port = NetConfig.peerPort
    let file = FileStore.testRoot!.appendingPathComponent("small.bin")
    try Data(repeating: 7, count: 9_000_000).write(to: file)
    func send() -> SendSession {
        SendSession(files: [OutgoingFile(url: file)], to: .android(host: "127.0.0.1", port: port, token: token), senderID: "swift", senderName: "Swift")
    }
    func expect(_ name: String, within seconds: Double, _ body: () async throws -> Void) async throws {
        let start = Date()
        try await body()
        let took = Date().timeIntervalSince(start)
        say(String(format: "%@: %.1f s", name, took))
        guard took <= seconds else { throw BarqError.protocolError("\(name) took too long") }
    }
    let sleepy = Receiver(.asleep)
    try await sleepy.start(port: port)
    try await expect("receiver was asleep", within: 8) { _ = try await send().run() }
    try await expect("ten in a row", within: 10) { for _ in 0..<10 { _ = try await send().run() } }
    sleepy.stop()
    let forgetful = Receiver(.forgetful)
    try await forgetful.start(port: port)
    try await expect("same port again, question got lost", within: 8) { _ = try await send().run() }
    guard forgetful.offers == 2 else { throw BarqError.protocolError("offers \(forgetful.offers)") }
    forgetful.stop()
    try await Task.sleep(nanoseconds: 300_000_000)
    // Stopped before the other phone was reachable: it must never be asked.
    let late = Receiver(.fine)
    let stopped = send()
    let running = Task { try await stopped.run() }
    try await Task.sleep(nanoseconds: 500_000_000)
    stopped.cancel()
    try await late.start(port: port)
    try await Task.sleep(nanoseconds: 2_500_000_000)
    if case .success = await running.result { throw BarqError.protocolError("a stopped transfer went through") }
    guard late.offers == 0 else { throw BarqError.protocolError("a stopped transfer still asked") }
    say("stopping while connecting: nobody was asked")
}

func run() async throws {
    FileStore.testRoot = URL(fileURLWithPath: args[1] == "web" ? args[3] : args[args.count - 1])
    FileStore.prepare()
    switch args[1] {
    case "full":
        let javaPort = UInt16(args[2])!
        let waiter = Waiter()
        let port = try await startReceiver(waiter)
        let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: javaPort)!, using: NetConfig.tcpParameters(peerToPeer: false))
        try await connection.startAndWait(queue: DispatchQueue(label: "test.link"))
        let link = ControlLink(connection)
        try await link.send(.hello, HelloMessage(version: NetConfig.protocolVersion, token: token, id: "swift", name: "هاتف Swift", port: Int(port)))
        let (type, body) = try await link.read()
        guard type == .helloOK else { throw BarqError.protocolError("\(type)") }
        say("paired with \(try Wire.decode(HelloReply.self, body).name)")
        link.startHeartbeat()
        Task { while (try? await link.read()) != nil {} }
        try await send(args[3], port: javaPort)
        _ = try await waiter.wait(seconds: 90)
        try await Task.sleep(nanoseconds: 500_000_000)
    case "send":
        try await send(args[3], port: UInt16(args[2])!)
    case "move":
        try await move(args[3], port: UInt16(args[2])!)
    case "self":
        let waiter = Waiter()
        let port = try await startReceiver(waiter)
        try await send(args[2], port: port)
        _ = try await waiter.wait(seconds: 5)
    case "awkward":
        try await awkward()
    case "receive":
        let waiter = Waiter()
        print("PORT \(try await startReceiver(waiter))")
        _ = try await waiter.wait(seconds: 90)
        try await Task.sleep(nanoseconds: 1_500_000_000)
    case "web":
        let server = WebServer(deviceName: "Test")
        let port = try await server.start()
        print("URL http://127.0.0.1:\(port)/ \(server.token)")
        let offered = try files(in: args[2])
        if args.count > 4, args[4] == "all" {
            server.setOffered(offered)
        } else if let file = offered.max(by: { $0.size < $1.size }) {
            server.setOffered([file])
            print("FILE \(file.id.uuidString)")
        }
        for _ in 0..<(args.count > 4 ? 6000 : 600) {
            if server.snapshot().pending != nil { server.resolvePending(allow: true) }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
    default:
        throw BarqError.protocolError("mode")
    }
}

Task {
    do { try await run(); exit(0) } catch { say("FAILED \(error)"); exit(1) }
}
dispatchMain()
