/// Friendly memory sizes: "812 MB", "3.4 GB", "128 GB".
///
/// Uses binary units (1 GB = 1024³ bytes) with the familiar "MB/GB" labels, the same way
/// macOS reports RAM (a 16 GB Mac has 16 × 1024³ bytes). Pure integer maths with
/// round-half-up, so the same byte count always prints the same text on every platform.
public enum ByteFormatter {
    public static let mebibyte: UInt64 = 1 << 20
    public static let gibibyte: UInt64 = 1 << 30

    /// Picks MB or GB automatically.
    /// - `0` → "0 MB", under half a MB → "< 1 MB"
    /// - under 1000 MB → whole megabytes ("812 MB")
    /// - otherwise gigabytes with one decimal ("3.4 GB"), whole numbers from 100 GB ("128 GB")
    public static func string(fromBytes bytes: UInt64) -> String {
        if bytes == 0 { return "0 MB" }
        let megabytes = roundedQuotient(bytes, mebibyte)
        if megabytes == 0 { return "< 1 MB" }
        if megabytes < 1000 { return "\(megabytes) MB" }
        return gigabytes(fromBytes: bytes)
    }

    /// Always gigabytes: "0.6 GB", "6.2 GB", "128 GB". Used for the big number in the ring.
    public static func gigabytes(fromBytes bytes: UInt64) -> String {
        // bytes × 10 / GiB, computed exactly (GiB isn't divisible by 10, so dividing by
        // `gibibyte / 10` would shift the rounding boundary by a few bytes).
        let tenths = roundedQuotient(bytes, times: 10, over: gibibyte)
        if tenths >= 1000 {
            return "\(roundedQuotient(bytes, gibibyte)) GB"
        }
        return "\(tenths / 10).\(tenths % 10) GB"
    }

    /// `value / divisor`, rounded half up, without overflow.
    static func roundedQuotient(_ value: UInt64, _ divisor: UInt64) -> UInt64 {
        roundedQuotient(value, times: 1, over: divisor)
    }

    /// `value × multiplier / divisor`, rounded half up. Uses a 128-bit intermediate so
    /// it is exact and cannot overflow for any byte count we format.
    static func roundedQuotient(_ value: UInt64, times multiplier: UInt64, over divisor: UInt64) -> UInt64 {
        let product = multiplier.multipliedFullWidth(by: value)
        guard product.high < divisor else { return .max }   // quotient wouldn't fit in 64 bits
        let (quotient, remainder) = divisor.dividingFullWidth(product)
        // remainder >= divisor / 2, written so it can't overflow and handles odd divisors.
        let roundsUp = remainder >= divisor - remainder
        return roundsUp && quotient < .max ? quotient + 1 : quotient
    }
}
