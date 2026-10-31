import Foundation

/// Reads the top score out of the `.hi` files mame2003-plus writes (raw RAM ranges listed in
/// vendor/mame2003-plus/metadata/hiscore.dat). Layouts, checked against the file sizes in
/// hiscore.dat and the default high scores shown by each game:
///
/// - galaga   (51 bytes): top score = last 6 bytes (RAM 0x83ED). One decimal digit per byte,
///            least significant first, `0x24` = blank. Default 20000 = `00 00 00 00 02 24`.
/// - galaga3a (171 bytes): top score = first 8 bytes (RAM 0x03ED). ASCII digits, least
///            significant first, `0x20` = blank. Default 50000 = `30 30 30 30 35 20 20 20`.
/// - galaga88 (102 bytes): top score = first 6 bytes (RAM 0x4A0D). Digits of score / 10, most
///            significant FIRST (the game appends a fixed "0"). Default 50000 =
///            `00 00 05 00 00 00`. Opposite order to the other two; found by writing 31200
///            and reading the screen (see HiscoreTests.coreShowsTheScoreWeWrite).
///
/// Arkanoid, Arkanoid 2 and OutRun have no verified layout yet: `supports` is false and the card
/// shows no score rather than a guessed one.
public enum HiscoreDecoder {
    public static func supports(_ game: GameID) -> Bool {
        switch game {
        case .galaga, .galaga3a, .galaga88: true
        case .arkanoid, .arkanoid2, .outrun, .marble: false
        }
    }

    public static func topScore(for game: GameID, data: Data) -> Int? {
        let bytes = [UInt8](data)
        switch game {
        case .galaga:
            guard bytes.count == 51 else { return nil }
            return digits(bytes[45..<51], blank: 0x24, ascii: false)
        case .galaga3a:
            guard bytes.count == 171 else { return nil }
            return digits(bytes[0..<8], blank: 0x20, ascii: true)
        case .galaga88:
            guard bytes.count == 102 else { return nil }
            return digits(bytes[0..<6].reversed()[...], blank: nil, ascii: false).map { $0 * 10 }
        case .arkanoid, .arkanoid2, .outrun, .marble:
            return nil
        }
    }

    /// Inverse of `topScore` for the score bytes only (used to craft test files).
    public static func encodeTopScore(_ score: Int, for game: GameID) -> [UInt8] {
        switch game {
        case .galaga: pad(score, width: 6, blank: 0x24, ascii: false)
        case .galaga3a: pad(score, width: 8, blank: 0x20, ascii: true)
        case .galaga88: pad(score / 10, width: 6, blank: 0, ascii: false).reversed()
        case .arkanoid, .arkanoid2, .outrun, .marble: []
        }
    }

    private static func digits(_ slice: ArraySlice<UInt8>, blank: UInt8?, ascii: Bool) -> Int? {
        var value = 0
        var place = 1
        for byte in slice {
            if byte == blank { break }
            let digit = ascii ? Int(byte) - 0x30 : Int(byte)
            guard (0...9).contains(digit) else { return nil }
            value += digit * place
            place *= 10
        }
        return value
    }

    private static func pad(_ value: Int, width: Int, blank: UInt8, ascii: Bool) -> [UInt8] {
        var out: [UInt8] = []
        var rest = value
        repeat {
            let digit = UInt8(rest % 10)
            out.append(ascii ? digit + 0x30 : digit)
            rest /= 10
        } while rest > 0 && out.count < width
        while out.count < width { out.append(blank) }
        return out
    }
}

/// Where the core keeps hiscores: `<save directory>/mame2003-plus/hi/<shortname>.hi`.
public struct HiscoreStore: Sendable {
    public let saveDirectory: URL

    public init(saveDirectory: URL) {
        self.saveDirectory = saveDirectory
    }

    public func fileURL(for game: GameDescriptor) -> URL { fileURL(for: game.primaryVariant) }

    public func fileURL(for variant: GameVariant) -> URL {
        saveDirectory.appendingPathComponent("mame2003-plus/hi/\(variant.shortname).hi")
    }

    /// Best top score over all ROM sets of the game (clones have the same RAM layout, see
    /// hiscore.dat), or nil if never played / unreadable.
    public func topScore(for game: GameDescriptor) -> Int? {
        game.variants.compactMap { variant in
            (try? Data(contentsOf: fileURL(for: variant))).flatMap { HiscoreDecoder.topScore(for: game.id, data: $0) }
        }.max()
    }

    /// The high score every game starts with (shown on the attract screen of an untouched game).
    public static func factoryScore(for game: GameID) -> Int {
        switch game {
        case .galaga: 20000
        case .galaga3a, .galaga88: 50000
        case .arkanoid, .arkanoid2, .outrun, .marble: 0
        }
    }

    /// Score for display, only if the player has beaten the factory value; the core writes
    /// the file on every exit, so the file alone does not mean a record was set.
    public func formatted(for game: GameDescriptor) -> String? {
        guard let score = topScore(for: game), score > Self.factoryScore(for: game.id) else { return nil }
        return score.formatted(.number.grouping(.never))
    }
}
