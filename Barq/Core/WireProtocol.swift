import Foundation
import Network

/// Barq peer protocol, version 1.
///
/// Control connection (one per transfer):
///   frame = [UInt32 length][UInt8 type][JSON payload], length counts type + payload.
///   sender → offer, receiver → accept | decline, receiver → complete, either side → cancel.
///
/// Data connections (several per transfer, opened after accept):
///   first a control-style `dataHello` frame, then binary records:
///   sender → [0x07][fileIndex u32][offset u64][length u32] followed by `length` bytes
///   sender → [0x0F] when it has nothing left to send
///   receiver → [0x08][fileIndex u32][offset u64] once a segment is on disk
enum FrameType: UInt8 {
    case offer = 1
    case accept = 2
    case decline = 3
    case cancel = 4
    case complete = 5
    case dataHello = 6
}

enum DataRecord {
    static let segment: UInt8 = 0x07
    static let ack: UInt8 = 0x08
    static let end: UInt8 = 0x0F
    static let segmentHeaderSize = 16   // after the type byte
    static let ackSize = 12             // after the type byte
}

struct OfferFile: Codable, Hashable {
    var name: String
    var size: Int64
}

struct OfferMessage: Codable {
    var version: Int
    var sessionID: String
    var senderID: String
    var senderName: String
    var files: [OfferFile]
    var streams: Int

    var totalBytes: Int64 { files.reduce(0) { $0 + $1.size } }
}

struct DeclineMessage: Codable {
    enum Reason: String, Codable { case declined, busy, space }
    var reason: Reason
}

struct DataHelloMessage: Codable {
    var sessionID: String
    var stream: Int
}

struct CompleteMessage: Codable {
    var savedToPhotos: Int
    var savedToFiles: Int
}

struct EmptyMessage: Codable {}

enum Wire {
    static let maxFrame = 4 * 1024 * 1024

    static func frame<T: Encodable>(_ type: FrameType, _ body: T) throws -> Data {
        let payload = try JSONEncoder().encode(body)
        var data = Data(capacity: payload.count + 5)
        data.appendBE(UInt32(payload.count + 1))
        data.append(type.rawValue)
        data.append(payload)
        return data
    }

    static func readFrame(_ conn: NWConnection) async throws -> (FrameType, Data) {
        let header = try await conn.receiveExactly(4)
        let length = Int(header.readBE(UInt32.self, at: 0))
        guard length >= 1, length <= maxFrame else { throw BarqError.protocolError("frame size \(length)") }
        let body = try await conn.receiveExactly(length)
        guard let type = FrameType(rawValue: body[body.startIndex]) else {
            throw BarqError.protocolError("frame type \(body[body.startIndex])")
        }
        return (type, Data(body.dropFirst()))
    }

    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw BarqError.protocolError("bad \(type)")
        }
    }

    static func segmentHeader(fileIndex: Int, offset: Int64, length: Int) -> Data {
        var data = Data(capacity: 17)
        data.append(DataRecord.segment)
        data.appendBE(UInt32(fileIndex))
        data.appendBE(UInt64(offset))
        data.appendBE(UInt32(length))
        return data
    }

    static func ack(fileIndex: Int, offset: Int64) -> Data {
        var data = Data(capacity: 13)
        data.append(DataRecord.ack)
        data.appendBE(UInt32(fileIndex))
        data.appendBE(UInt64(offset))
        return data
    }
}
