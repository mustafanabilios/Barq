// server <folder> <root>
import Foundation
setvbuf(stdout, nil, _IONBF, 0)
let list = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: CommandLine.arguments[1]), includingPropertiesForKeys: nil).filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { $0.path < $1.path }.map { OutgoingFile(url: $0) }
Task {
    let server = WebServer(deviceName: "Mustafa’s iPhone")
    let port = try await server.start()
    if list.count > 0 { server.setOffered(list) }
    print("URL http://127.0.0.1:\(port) \(server.token) \(server.code)")
    while true {
        if server.snapshot().pending != nil { try await Task.sleep(nanoseconds: 800_000_000); server.resolvePending(allow: true) }
        try await Task.sleep(nanoseconds: 100_000_000)
    }
}
dispatchMain()
