import Foundation
import Network

/// Keeps a few pieces on their way into a connection. An app that is not on the screen is woken up late, and a connection that
/// has to wait for it each time stands still meanwhile.
final class Outbox {
    private let connection: NWConnection
    private let room: Int
    private let lock = NSLock()
    private var inside = 0
    private var error: Error?
    private var sleeper: (wake: CheckedContinuation<Void, Error>, most: Int)?

    init(_ connection: NWConnection, room: Int = NetConfig.sendAhead) {
        self.connection = connection
        self.room = room
    }

    /// Returns as soon as there is room for the next piece. One caller at a time.
    func send(_ data: Data) async throws {
        try await wait(until: room - 1)
        lock.withLock { inside += 1 }
        connection.send(content: data, completion: .contentProcessed { self.left($0) })
    }

    /// Returns when everything has gone into the connection.
    func flush() async throws { try await wait(until: 0) }

    private func wait(until most: Int) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let now = lock.withLock { () -> Result<Void, Error>? in
                if let error { return .failure(error) }
                if inside <= most { return .success(()) }
                sleeper = (cont, most)
                return nil
            }
            if let now { cont.resume(with: now) }
        }
    }

    private func left(_ failure: NWError?) {
        let (wake, error) = lock.withLock { () -> (CheckedContinuation<Void, Error>?, Error?) in
            inside -= 1
            if let failure { self.error = self.error ?? failure }
            guard let sleeper, self.error != nil || inside <= sleeper.most else { return (nil, nil) }
            self.sleeper = nil
            return (sleeper.wake, self.error)
        }
        if let error { wake?.resume(throwing: error) } else { wake?.resume() }
    }
}
