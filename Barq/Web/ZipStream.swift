import Foundation

/// Many files as one ZIP that is never written anywhere: it is put together while it is being sent.
///
/// Nothing is compressed (photos and videos already are), so its size is known before the first byte leaves,
/// and any part of it can be asked for again. That lets a browser carry on after a lost connection.
final class ZipStream {
    struct Entry {
        let url: URL
        let name: String
        let size: Int64
    }

    enum Piece {
        case bytes(Data)
        case file(URL, offset: Int64, count: Int64)
    }

    private struct Item {
        let entry: Entry
        let name: Data
        let time: UInt16
        let day: UInt16
        let start: Int64            // where its header begins
        var header: Int64 { Int64(30 + name.count + (big ? 20 : 0)) }
        var big: Bool { entry.size >= 0xFFFF_FFFF }
    }

    let size: Int64
    let count: Int
    /// Changes when the content does, so that a browser never glues two different files together.
    let tag: String
    private let items: [Item]
    private let directoryStart: Int64
    private let directorySize: Int64
    private var sums: [Task<UInt32, Error>] = []

    init(_ entries: [Entry]) {
        var items: [Item] = []
        var used = Set<String>()
        var at: Int64 = 0
        var directory: Int64 = 0
        for entry in entries {
            let name = Data(Self.unique(entry.name, &used).utf8)
            let date = (try? FileManager.default.attributesOfItem(atPath: entry.url.path)[.modificationDate] as? Date) ?? Date()
            let (day, time) = Self.dos(date)
            let item = Item(entry: entry, name: name, time: time, day: day, start: at)
            at += item.header + entry.size
            directory += 46 + Int64(name.count) + Int64(Self.extra(item).count)
            items.append(item)
        }
        self.items = items
        count = items.count
        directoryStart = at
        directorySize = directory
        size = at + directory + Int64(Self.ending(count: items.count, start: at, size: directory).count)
        var hash: UInt64 = 14_695_981_039_346_656_037
        for item in items {
            for byte in item.name + Data("\(item.entry.size)/\(item.day)/\(item.time)".utf8) { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        }
        tag = "\"" + String(hash, radix: 36) + "\""

        // Every file needs a checksum in front of it. Work them out now, while the person is still walking to the computer.
        var previous: Task<UInt32, Error>?
        for entry in entries {
            let before = previous
            let task = Task.detached(priority: .userInitiated) { () throws -> UInt32 in
                _ = try? await before?.value
                return try CRC32.of(entry.url)
            }
            sums.append(task)
            previous = task
        }
    }

    func cancel() { sums.forEach { $0.cancel() } }

    /// The pieces that make up `range`, in order. Waits for a checksum where one is needed.
    func pieces(_ range: ClosedRange<Int64>, _ send: (Piece) async throws -> Void) async throws {
        func cut(_ data: Data, at start: Int64) async throws {
            let from = max(range.lowerBound, start), to = min(range.upperBound + 1, start + Int64(data.count))
            if from < to { try await send(.bytes(data.subdata(in: Int(from - start)..<Int(to - start)))) }
        }
        for (index, item) in items.enumerated() {
            let body = item.start + item.header
            if body + item.entry.size <= range.lowerBound { continue }
            if item.start > range.upperBound { return }
            if body > range.lowerBound { try await cut(header(item, sum: try await sums[index].value), at: item.start) }
            let from = max(range.lowerBound, body), to = min(range.upperBound + 1, body + item.entry.size)
            if from < to { try await send(.file(item.entry.url, offset: from - body, count: to - from)) }
        }
        if range.upperBound >= directoryStart {
            var directory = Data()
            for (index, item) in items.enumerated() { directory.append(Self.record(item, sum: try await sums[index].value)) }
            directory.append(Self.ending(count: count, start: directoryStart, size: directorySize))
            try await cut(directory, at: directoryStart)
        }
    }

    // MARK: Format

    private func header(_ item: Item, sum: UInt32) -> Data {
        var d = Data()
        d.little(UInt32(0x0403_4B50)); d.little(UInt16(item.big ? 45 : 20)); d.little(UInt16(0x0800)); d.little(UInt16(0))
        d.little(item.time); d.little(item.day); d.little(sum)
        let short = item.big ? UInt32.max : UInt32(item.entry.size)
        d.little(short); d.little(short)
        d.little(UInt16(item.name.count)); d.little(UInt16(item.big ? 20 : 0))
        d.append(item.name)
        if item.big { d.little(UInt16(1)); d.little(UInt16(16)); d.little(UInt64(item.entry.size)); d.little(UInt64(item.entry.size)) }
        return d
    }

    private static func extra(_ item: Item) -> Data {
        var values: [UInt64] = []
        if item.big { values += [UInt64(item.entry.size), UInt64(item.entry.size)] }
        if item.start >= 0xFFFF_FFFF { values.append(UInt64(item.start)) }
        guard !values.isEmpty else { return Data() }
        var d = Data()
        d.little(UInt16(1)); d.little(UInt16(values.count * 8))
        values.forEach { d.little($0) }
        return d
    }

    private static func record(_ item: Item, sum: UInt32) -> Data {
        let extra = extra(item)
        let version: UInt16 = extra.isEmpty ? 20 : 45
        var d = Data()
        d.little(UInt32(0x0201_4B50)); d.little(UInt16(3 << 8) | version); d.little(version); d.little(UInt16(0x0800)); d.little(UInt16(0))
        d.little(item.time); d.little(item.day); d.little(sum)
        let short = item.big ? UInt32.max : UInt32(item.entry.size)
        d.little(short); d.little(short)
        d.little(UInt16(item.name.count)); d.little(UInt16(extra.count)); d.little(UInt16(0)); d.little(UInt16(0)); d.little(UInt16(0))
        d.little(UInt32(0o100644) << 16)
        d.little(item.start >= 0xFFFF_FFFF ? UInt32.max : UInt32(item.start))
        d.append(item.name); d.append(extra)
        return d
    }

    private static func ending(count: Int, start: Int64, size: Int64) -> Data {
        var d = Data()
        let big = count >= 0xFFFF || start >= 0xFFFF_FFFF || size >= 0xFFFF_FFFF
        if big {
            d.little(UInt32(0x0606_4B50)); d.little(UInt64(44)); d.little(UInt16(3 << 8 | 45)); d.little(UInt16(45)); d.little(UInt32(0)); d.little(UInt32(0))
            d.little(UInt64(count)); d.little(UInt64(count)); d.little(UInt64(size)); d.little(UInt64(start))
            d.little(UInt32(0x0706_4B50)); d.little(UInt32(0)); d.little(UInt64(start + size)); d.little(UInt32(1))
        }
        let few = UInt16(min(count, 0xFFFF))
        d.little(UInt32(0x0605_4B50)); d.little(UInt16(0)); d.little(UInt16(0)); d.little(few); d.little(few)
        d.little(UInt32(min(size, 0xFFFF_FFFF))); d.little(UInt32(min(start, 0xFFFF_FFFF))); d.little(UInt16(0))
        return d
    }

    private static func dos(_ date: Date) -> (UInt16, UInt16) {
        let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
        let year = min(127, max(0, (c.year ?? 1980) - 1980))
        let day = year << 9 | (c.month ?? 1) << 5 | (c.day ?? 1)
        let time = (c.hour ?? 0) << 11 | (c.minute ?? 0) << 5 | (c.second ?? 0) / 2
        return (UInt16(day), UInt16(time))
    }

    private static func unique(_ name: String, _ used: inout Set<String>) -> String {
        let clean = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_")
        let base = (clean as NSString).deletingPathExtension, ext = (clean as NSString).pathExtension
        var candidate = clean, n = 2
        // Windows sees no difference between IMG.jpg and img.JPG.
        while !used.insert(candidate.lowercased()).inserted {
            candidate = "\(base) (\(n))" + (ext.isEmpty ? "" : ".\(ext)")
            n += 1
        }
        return candidate
    }
}

private extension Data {
    mutating func little<T: FixedWidthInteger>(_ value: T) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }
}

/// The checksum ZIP wants. Eight bytes at a time.
enum CRC32 {
    private static let tables: [UInt32] = {
        var t = [UInt32](repeating: 0, count: 8 * 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
            t[i] = c
        }
        for i in 256..<(8 * 256) { t[i] = (t[i - 256] >> 8) ^ t[Int(t[i - 256] & 0xFF)] }
        return t
    }()

    static func update(_ crc: UInt32, _ bytes: UnsafeRawBufferPointer) -> UInt32 {
        guard let base = bytes.baseAddress else { return crc }
        return tables.withUnsafeBufferPointer { t in
            var c = ~crc, i = 0
            let n = bytes.count
            while i + 8 <= n {
                let a = c ^ UInt32(littleEndian: base.loadUnaligned(fromByteOffset: i, as: UInt32.self))
                let b = UInt32(littleEndian: base.loadUnaligned(fromByteOffset: i + 4, as: UInt32.self))
                let high = t[1792 + Int(a & 0xFF)] ^ t[1536 + Int(a >> 8 & 0xFF)] ^ t[1280 + Int(a >> 16 & 0xFF)] ^ t[1024 + Int(a >> 24)]
                let low = t[768 + Int(b & 0xFF)] ^ t[512 + Int(b >> 8 & 0xFF)] ^ t[256 + Int(b >> 16 & 0xFF)] ^ t[Int(b >> 24)]
                c = high ^ low
                i += 8
            }
            while i < n {
                c = t[Int((c ^ UInt32(base.load(fromByteOffset: i, as: UInt8.self))) & 0xFF)] ^ (c >> 8)
                i += 1
            }
            return ~c
        }
    }

    static func of(_ url: URL) throws -> UInt32 {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var crc: UInt32 = 0
        while true {
            try Task.checkCancellation()
            let more = try autoreleasepool { () -> Bool in
                guard let data = try handle.read(upToCount: 2 * 1024 * 1024), !data.isEmpty else { return false }
                crc = data.withUnsafeBytes { update(crc, $0) }
                return true
            }
            if !more { return crc }
        }
    }
}
