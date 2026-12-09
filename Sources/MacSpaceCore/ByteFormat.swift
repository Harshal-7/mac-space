import Foundation

/// Sizes in the same style Finder uses ("1.2 GB", "340 MB").
public enum ByteFormat {
    public static func string(_ bytes: Int64) -> String {
        if bytes <= 0 { return "Zero KB" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Memory sizes count in 1024s, like Activity Monitor ("8 GB" for an 8 GB Mac).
    public static func memory(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .memory)
    }

    public static let megabyte: Int64 = 1_000_000
    public static let gigabyte: Int64 = 1_000_000_000
}
