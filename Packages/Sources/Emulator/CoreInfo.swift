import CLibretroBridge

/// Static facts reported by the linked libretro core.
public struct CoreInfo: Sendable, Equatable {
    public let apiVersion: UInt32
    public let name: String
    public let version: String
    public let validExtensions: [String]
    /// The core wants a file path (it opens the ZIP itself) rather than a memory buffer.
    public let needsFullPath: Bool

    public static let current: CoreInfo = {
        let raw = lr_get_core_info()
        return CoreInfo(
            apiVersion: UInt32(raw.api_version),
            name: raw.library_name.map { String(cString: $0) } ?? "",
            version: raw.library_version.map { String(cString: $0) } ?? "",
            validExtensions: (raw.valid_extensions.map { String(cString: $0) } ?? "")
                .split(separator: "|").map(String.init),
            needsFullPath: raw.need_fullpath
        )
    }()
}
