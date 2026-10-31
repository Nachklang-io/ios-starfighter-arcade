import Foundation

/// Reads the central directory of a ZIP archive: file names, sizes and CRC-32
/// as stored in the archive. Nothing is decompressed or modified.
public struct ZipDirectory: Sendable {
    public struct Entry: Sendable, Equatable {
        public let name: String
        public let crc32: UInt32
        public let uncompressedSize: UInt32
    }

    public enum ReadError: Error, Equatable {
        case notAZip
        case truncated
        case zip64Unsupported
    }

    public let entries: [Entry]

    public init(contentsOf url: URL) throws {
        try self.init(data: Data(contentsOf: url, options: .mappedIfSafe))
    }

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        let eocd = try Self.findEndOfCentralDirectory(bytes)
        let count = Int(bytes.u16(at: eocd + 10))
        let size = bytes.u32(at: eocd + 12)
        let offset = bytes.u32(at: eocd + 16)
        guard size != .max, offset != .max, count != Int(UInt16.max) else { throw ReadError.zip64Unsupported }

        var entries: [Entry] = []
        entries.reserveCapacity(count)
        var p = Int(offset)
        for _ in 0..<count {
            guard p + 46 <= bytes.count, bytes.u32(at: p) == 0x0201_4B50 else { throw ReadError.truncated }
            let crc = bytes.u32(at: p + 16)
            let uncompressed = bytes.u32(at: p + 24)
            let nameLength = Int(bytes.u16(at: p + 28))
            let extraLength = Int(bytes.u16(at: p + 30))
            let commentLength = Int(bytes.u16(at: p + 32))
            let nameEnd = p + 46 + nameLength
            guard nameEnd <= bytes.count else { throw ReadError.truncated }
            let name = String(decoding: bytes[(p + 46)..<nameEnd], as: UTF8.self)
            entries.append(Entry(name: name, crc32: crc, uncompressedSize: uncompressed))
            p = nameEnd + extraLength + commentLength
        }
        self.entries = entries
    }

    /// The EOCD record sits at the end, followed by an optional comment of up to 64 KiB
    /// (e.g. TorrentZip writes one), so it is searched backwards.
    private static func findEndOfCentralDirectory(_ bytes: [UInt8]) throws -> Int {
        guard bytes.count >= 22 else { throw ReadError.notAZip }
        let lowest = max(0, bytes.count - 22 - Int(UInt16.max))
        var p = bytes.count - 22
        while p >= lowest {
            if bytes.u32(at: p) == 0x0605_4B50 { return p }
            p -= 1
        }
        throw ReadError.notAZip
    }
}

private extension [UInt8] {
    func u16(at i: Int) -> UInt16 { UInt16(self[i]) | UInt16(self[i + 1]) << 8 }
    func u32(at i: Int) -> UInt32 {
        UInt32(self[i]) | UInt32(self[i + 1]) << 8 | UInt32(self[i + 2]) << 16 | UInt32(self[i + 3]) << 24
    }
}
