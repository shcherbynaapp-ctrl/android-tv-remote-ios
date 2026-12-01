import Foundation

/// Minimal protobuf encoder — just enough for the Android TV Remote v2 protocol.
struct ProtoWriter {
    private(set) var data = Data()

    mutating func varint(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        data.append(UInt8(v))
    }

    mutating func key(_ field: Int, _ wireType: Int) {
        varint(UInt64((field << 3) | wireType))
    }

    mutating func int(_ field: Int, _ value: Int) {
        key(field, 0)
        varint(UInt64(bitPattern: Int64(value)))
    }

    mutating func bytes(_ field: Int, _ value: Data) {
        key(field, 2)
        varint(UInt64(value.count))
        data.append(value)
    }

    mutating func string(_ field: Int, _ value: String) {
        bytes(field, Data(value.utf8))
    }

    mutating func message(_ field: Int, _ build: (inout ProtoWriter) -> Void) {
        var inner = ProtoWriter()
        build(&inner)
        bytes(field, inner.data)
    }

    /// Wraps a payload with its varint length prefix (the framing used on the wire).
    static func frame(_ payload: Data) -> Data {
        var w = ProtoWriter()
        w.varint(UInt64(payload.count))
        var out = w.data
        out.append(payload)
        return out
    }
}

/// Minimal protobuf decoder: collects varint and length-delimited fields by number.
struct ProtoMessage {
    private(set) var varints: [Int: [UInt64]] = [:]
    private(set) var blobs: [Int: [Data]] = [:]

    enum DecodeError: Error { case truncated, badWireType }

    init(_ data: Data) throws {
        let bytes = [UInt8](data)
        var i = 0

        func readVarint() throws -> UInt64 {
            var result: UInt64 = 0
            var shift: UInt64 = 0
            while true {
                guard i < bytes.count else { throw DecodeError.truncated }
                let b = bytes[i]
                i += 1
                if shift < 64 { result |= UInt64(b & 0x7F) << shift }
                if b & 0x80 == 0 { return result }
                shift += 7
            }
        }

        while i < bytes.count {
            let key = try readVarint()
            let field = Int(key >> 3)
            switch Int(key & 7) {
            case 0:
                varints[field, default: []].append(try readVarint())
            case 1:
                guard i + 8 <= bytes.count else { throw DecodeError.truncated }
                i += 8
            case 2:
                let len = Int(try readVarint())
                guard len >= 0, i + len <= bytes.count else { throw DecodeError.truncated }
                blobs[field, default: []].append(Data(bytes[i..<(i + len)]))
                i += len
            case 5:
                guard i + 4 <= bytes.count else { throw DecodeError.truncated }
                i += 4
            default:
                throw DecodeError.badWireType
            }
        }
    }

    func has(_ field: Int) -> Bool { varints[field] != nil || blobs[field] != nil }

    func int(_ field: Int) -> Int? {
        varints[field]?.first.map { Int(truncatingIfNeeded: Int64(bitPattern: $0)) }
    }

    func bool(_ field: Int) -> Bool? { int(field).map { $0 != 0 } }

    func data(_ field: Int) -> Data? { blobs[field]?.first }

    func string(_ field: Int) -> String? { data(field).flatMap { String(data: $0, encoding: .utf8) } }

    func message(_ field: Int) -> ProtoMessage? { data(field).flatMap { try? ProtoMessage($0) } }
}

/// Splits a byte stream into varint-length-prefixed frames.
struct FrameBuffer {
    private var buffer = [UInt8]()

    mutating func append(_ data: Data) { buffer.append(contentsOf: data) }

    mutating func nextFrame() -> Data? {
        var length: UInt64 = 0
        var shift: UInt64 = 0
        var i = 0
        while true {
            guard i < buffer.count else { return nil }
            let b = buffer[i]
            i += 1
            length |= UInt64(b & 0x7F) << shift
            if b & 0x80 == 0 { break }
            shift += 7
            if shift > 35 { buffer.removeAll(); return nil }
        }
        let total = i + Int(length)
        guard buffer.count >= total else { return nil }
        let frame = Data(buffer[i..<total])
        buffer.removeFirst(total)
        return frame
    }
}
