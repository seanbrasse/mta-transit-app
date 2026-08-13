import Foundation

/// Minimal protobuf wire-format reader — just enough to decode GTFS-Realtime
/// feeds without protoc or a generated-code dependency (the sandboxes this
/// package is developed in can't always fetch toolchains). Field numbers are
/// pinned to gtfs-realtime.proto in GtfsRealtime.swift; unknown fields are
/// skipped, so feed additions are harmless.
struct ProtobufReader {
    enum Wire: Int {
        case varint = 0
        case fixed64 = 1
        case lengthDelimited = 2
        case fixed32 = 5
    }

    private let bytes: [UInt8]
    private(set) var index: Int

    init(_ data: Data) {
        self.bytes = [UInt8](data)
        self.index = 0
    }

    init(_ slice: [UInt8]) {
        self.bytes = slice
        self.index = 0
    }

    var isAtEnd: Bool { index >= bytes.count }

    /// Reads the next field key. Returns nil at end of buffer or on a
    /// malformed/unsupported wire type (treated as end — defensive, not strict).
    mutating func nextField() -> (field: Int, wire: Wire)? {
        guard !isAtEnd, let key = try? varint() else { return nil }
        guard let wire = Wire(rawValue: Int(key & 0x7)) else { return nil }
        return (field: Int(key >> 3), wire: wire)
    }

    mutating func varint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
            if shift >= 64 { break }
        }
        throw GtfsRealtimeError.truncated
    }

    mutating func lengthDelimited() throws -> [UInt8] {
        let length = Int(try varint())
        guard length >= 0, index + length <= bytes.count else {
            throw GtfsRealtimeError.truncated
        }
        defer { index += length }
        return Array(bytes[index..<(index + length)])
    }

    mutating func string() throws -> String {
        String(decoding: try lengthDelimited(), as: UTF8.self)
    }

    mutating func skip(_ wire: Wire) throws {
        switch wire {
        case .varint: _ = try varint()
        case .fixed64: index += 8
        case .fixed32: index += 4
        case .lengthDelimited: _ = try lengthDelimited()
        }
        if index > bytes.count { throw GtfsRealtimeError.truncated }
    }
}

public enum GtfsRealtimeError: Error, Equatable {
    case truncated
}
