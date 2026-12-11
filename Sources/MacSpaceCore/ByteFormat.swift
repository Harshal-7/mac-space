import Foundation

/// Sizes in the same style Finder uses ("1.2 GB", "340 MB").
public enum ByteFormat {
    public static func string(_ bytes: Int64) -> String {
        if bytes <= 0 { return "Zero KB" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    public static let megabyte: Int64 = 1_000_000
    public static let gigabyte: Int64 = 1_000_000_000
}
