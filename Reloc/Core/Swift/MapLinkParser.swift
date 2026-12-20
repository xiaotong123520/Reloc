import Foundation

/// Parses coordinates out of shared map links (Apple / Google / Amap / Baidu)
/// and `geo:` URIs, so a link pasted into search selects the point directly.
/// Idea borrowed from the hankinsus/MFi-v3 fork's map-link paste support;
/// implementation written for this codebase (AGPL-3.0, same as upstream).
public enum MapLinkParser {
    public enum CoordinateSystem { case wgs84, gcj02, bd09 }
    public struct Result { public let lat: Double; public let lon: Double; public let system: CoordinateSystem }

    public static func parse(_ input: String) -> Result? {
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = raw.lowercased()
        guard lower.contains("http") || lower.contains("maps") || lower.hasPrefix("geo:") else { return nil }
        let decoded = raw.removingPercentEncoding ?? raw

        // geo:lat,lon
        if lower.hasPrefix("geo:") {
            let body = String(decoded.dropFirst(4)).split(separator: "?").first.map(String.init) ?? ""
            if let p = pair(body) { return Result(lat: p.0, lon: p.1, system: .wgs84) }
        }
        // Google: /@lat,lon and !3dlat!4dlon
        if let m = firstMatch(#"@(-?\d+\.\d+),(-?\d+\.\d+)"#, in: decoded) {
            return valid(m.0, m.1, .wgs84)
        }
        if let m = firstMatch(#"!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)"#, in: decoded) {
            return valid(m.0, m.1, .wgs84)
        }
        // Query parameters
        let isAmap = lower.contains("amap.com")
        let isBaidu = lower.contains("baidu.com")
        for key in ["ll", "coordinate", "center", "q", "query", "latlng", "destination", "daddr"] {
            if let v = queryValue(key, in: decoded), let p = pair(v) {
                return valid(p.0, p.1, isBaidu ? .bd09 : (isAmap ? .gcj02 : .wgs84))
            }
        }
        // Amap marker: position=lon,lat (GCJ-02, reversed order)
        if isAmap, let v = queryValue("position", in: decoded), let p = pair(v) {
            return valid(p.1, p.0, .gcj02)
        }
        // Separate lat/lon params
        if let la = queryValue("lat", in: decoded).flatMap(Double.init),
           let lo = (queryValue("lon", in: decoded) ?? queryValue("lng", in: decoded)).flatMap(Double.init) {
            return valid(la, lo, isBaidu ? .bd09 : (isAmap ? .gcj02 : .wgs84))
        }
        return nil
    }

    /// BD-09 -> GCJ-02 (standard inverse offset).
    public static func bd09ToGCJ02(lat: Double, lon: Double) -> (lat: Double, lon: Double) {
        let x = lon - 0.0065, y = lat - 0.006
        let z = (x * x + y * y).squareRoot() - 0.00002 * sin(y * .pi * 3000 / 180)
        let theta = atan2(y, x) - 0.000003 * cos(x * .pi * 3000 / 180)
        return (z * sin(theta), z * cos(theta))
    }

    private static func valid(_ lat: Double, _ lon: Double, _ s: CoordinateSystem) -> Result? {
        guard lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon),
              !(lat == 0 && lon == 0) else { return nil }
        return Result(lat: lat, lon: lon, system: s)
    }
    private static func pair(_ s: String) -> (Double, Double)? {
        let parts = s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, let a = Double(parts[0]), let b = Double(parts[1]) else { return nil }
        return (a, b)
    }
    private static func queryValue(_ key: String, in s: String) -> String? {
        guard let r = s.range(of: "[?&]\(key)=", options: .regularExpression) else { return nil }
        let rest = s[r.upperBound...]
        let end = rest.firstIndex(where: { $0 == "&" || $0 == "#" }) ?? rest.endIndex
        return String(rest[..<end]).replacingOccurrences(of: "+", with: " ")
    }
    private static func firstMatch(_ pattern: String, in s: String) -> (Double, Double)? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              m.numberOfRanges == 3,
              let r1 = Range(m.range(at: 1), in: s), let r2 = Range(m.range(at: 2), in: s),
              let a = Double(s[r1]), let b = Double(s[r2]) else { return nil }
        return (a, b)
    }
}
