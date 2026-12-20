import Foundation
import MapKit
import Security

// Features merged from other Reloc forks (see docs/FORK-NOTES.md for AGPL attribution):
// - hankinsus/MFi-v3: runtime MFi credential import (Keychain), Wi-Fi mode setting.
// - copymuse/iReloc: in-app update check, Photon as an extra global search source.

// MARK: - Wi-Fi Mode (hankinsus/MFi-v3 idea)

/// How the user wants Wi-Fi handled during location injection. A non-jailbroken
/// app cannot toggle Wi-Fi itself, so this only drives the refresh guidance text:
/// - auto: advise turning Wi-Fi off in Settings only for >15 km jumps.
/// - on: user keeps Wi-Fi on; guidance warns about snap-back and points at proxy rules.
/// - off: user turns Wi-Fi off; guidance asks to confirm it is fully off before refreshing.
public enum WiFiMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto
    case on
    case off

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return L10n.tr("settings.wifi_mode.auto")
        case .on: return L10n.tr("settings.wifi_mode.on")
        case .off: return L10n.tr("settings.wifi_mode.off")
        }
    }

    /// Guidance shown in Settings and appended to the PiP refresh guide.
    public func guidance(isDistant: Bool) -> String {
        switch self {
        case .auto:
            return isDistant
                ? L10n.tr("settings.wifi_mode.guidance.auto_distant")
                : L10n.tr("settings.wifi_mode.guidance.auto_near")
        case .on:
            return L10n.tr("settings.wifi_mode.guidance.on")
        case .off:
            return L10n.tr("settings.wifi_mode.guidance.off")
        }
    }
}

// MARK: - Runtime MFi Credential Import (hankinsus/MFi-v3 idea)

public enum MFiCredentialImportError: LocalizedError, Sendable {
    case certificateSizeInvalid(Int)
    case privateKeySizeInvalid(Int)
    case signerConstructionFailed(String)
    case keychainFailed(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .certificateSizeInvalid(let count):
            return L10n.format("settings.mfi.error.cert_size", count)
        case .privateKeySizeInvalid(let count):
            return L10n.format("settings.mfi.error.key_size", count)
        case .signerConstructionFailed(let detail):
            return L10n.format("settings.mfi.error.signer", detail)
        case .keychainFailed(let status):
            return L10n.format("settings.mfi.error.keychain", Int(status))
        }
    }
}

/// Stores user-imported MFi credentials in the Keychain
/// (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, never synced or backed up
/// to another device). Imported credentials take precedence over any bundled
/// ones and can be removed again from Settings.
public enum MFiCredentialKeychain {
    private static let service = "dev.reloc.ios.mfi"
    private static let certificateAccount = "certificate.p7b"
    private static let privateKeyAccount = "identity.pk8"

    // Real MFi-v3 containers are small (certificate ~1-3 KB, PKCS#8 key ~0.1-0.2 KB);
    // bounds are generous but reject empty files and unrelated large blobs.
    public static let certificateByteRange = 64...1_000_000
    public static let privateKeyByteRange = 32...100_000

    public static var hasImportedCredentials: Bool {
        load(account: certificateAccount) != nil && load(account: privateKeyAccount) != nil
    }

    /// Validates sizes and that a signer can actually be constructed from the
    /// pair before anything is written to the Keychain.
    public static func validate(certificateData: Data, privateKeyData: Data) throws -> RLMFiSigner {
        guard certificateByteRange.contains(certificateData.count) else {
            throw MFiCredentialImportError.certificateSizeInvalid(certificateData.count)
        }
        guard privateKeyByteRange.contains(privateKeyData.count) else {
            throw MFiCredentialImportError.privateKeySizeInvalid(privateKeyData.count)
        }
        do {
            return try RLMFiSigner(certificateData: certificateData, privateKeyData: privateKeyData)
        } catch {
            throw MFiCredentialImportError.signerConstructionFailed(error.localizedDescription)
        }
    }

    @discardableResult
    public static func save(certificateData: Data, privateKeyData: Data) throws -> RLMFiSigner {
        let signer = try validate(certificateData: certificateData, privateKeyData: privateKeyData)
        try store(data: certificateData, account: certificateAccount)
        do {
            try store(data: privateKeyData, account: privateKeyAccount)
        } catch {
            // Roll back so a half-written pair is never picked up.
            delete(account: certificateAccount)
            throw error
        }
        return signer
    }

    public static func loadSigner() -> RLMFiSigner? {
        guard let certData = load(account: certificateAccount),
              let keyData = load(account: privateKeyAccount) else {
            return nil
        }
        return try? RLMFiSigner(certificateData: certData, privateKeyData: keyData)
    }

    public static func remove() {
        delete(account: certificateAccount)
        delete(account: privateKeyAccount)
    }

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private static func store(data: Data, account: String) throws {
        delete(account: account)
        var query = baseQuery(account: account)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw MFiCredentialImportError.keychainFailed(status)
        }
    }

    private static func load(account: String) -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    private static func delete(account: String) {
        SecItemDelete(baseQuery(account: account) as CFDictionary)
    }
}

// MARK: - In-App Update Check (copymuse/iReloc idea)

public struct RelocReleaseInfo: Equatable, Sendable {
    public let tagName: String
    public let version: String
    public let name: String
    public let htmlURL: URL
    public let publishedAt: Date?
}

public enum UpdateCheckResult: Equatable, Sendable {
    case upToDate(currentVersion: String, latest: RelocReleaseInfo)
    case updateAvailable(currentVersion: String, latest: RelocReleaseInfo)
    /// Repository has no published release yet (GitHub API 404).
    case noRelease(currentVersion: String)
    case failed(String)
}

/// Manual update check against the GitHub Releases API of this fork.
/// No automatic/background checking; only runs when the user taps the button.
public enum UpdateChecker {
    public static let repositoryOwner = "xiaotong123520"
    public static let repositoryName = "Reloc"

    public static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    public static var currentBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    public static func checkForUpdates() async -> UpdateCheckResult {
        let current = currentVersion
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "api.github.com"
        comps.path = "/repos/\(repositoryOwner)/\(repositoryName)/releases/latest"
        guard let url = comps.url else {
            return .failed(L10n.tr("settings.update.error.invalid_url"))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10.0
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Reloc/\(current) (iOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                return .failed(L10n.tr("settings.update.error.network"))
            }
            if http.statusCode == 404 {
                return .noRelease(currentVersion: current)
            }
            guard (200...299).contains(http.statusCode) else {
                return .failed(L10n.format("settings.update.error.http", http.statusCode))
            }
            guard let release = parseRelease(data: data) else {
                return .failed(L10n.tr("settings.update.error.parse"))
            }
            if compareVersions(release.version, current) == .orderedDescending {
                return .updateAvailable(currentVersion: current, latest: release)
            }
            return .upToDate(currentVersion: current, latest: release)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    public static func parseRelease(data: Data) -> RelocReleaseInfo? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String,
              let html = obj["html_url"] as? String,
              let htmlURL = URL(string: html) else {
            return nil
        }
        let version = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
        let name = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        var publishedAt: Date?
        if let raw = obj["published_at"] as? String {
            let formatter = ISO8601DateFormatter()
            publishedAt = formatter.date(from: raw)
        }
        return RelocReleaseInfo(
            tagName: tag,
            version: version,
            name: (name?.isEmpty == false) ? name! : tag,
            htmlURL: htmlURL,
            publishedAt: publishedAt
        )
    }

    /// Numeric dotted-version comparison ("1.10.0" > "1.9.9"); non-numeric
    /// suffixes on a component are ignored ("1.1.0-beta" compares as 1.1.0).
    public static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        func parts(_ v: String) -> [Int] {
            v.split(separator: ".").map { component in
                Int(component.prefix(while: { $0.isNumber })) ?? 0
            }
        }
        let a = parts(lhs)
        let b = parts(rhs)
        for i in 0..<max(a.count, b.count) {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv {
                return av < bv ? .orderedAscending : .orderedDescending
            }
        }
        return .orderedSame
    }
}

// MARK: - Photon Global Search Source (copymuse/iReloc idea)

/// Keyless Photon (komoot) geocoder, queried concurrently with Nominatim so
/// global search has two independent OSM-based sources.
public enum PhotonSearchClient {
    public static func search(
        query: String,
        region: MKCoordinateRegion? = nil,
        limit: Int = 6
    ) async -> [PlaceSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var comps = URLComponents(string: "https://photon.komoot.io/api/")
        var items: [URLQueryItem] = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "limit", value: "\(max(1, min(10, limit)))"),
            URLQueryItem(name: "lang", value: photonLanguage),
        ]
        if let region,
           region.center.latitude.isFinite,
           region.center.longitude.isFinite {
            items.append(URLQueryItem(name: "lat", value: String(format: "%.5f", region.center.latitude)))
            items.append(URLQueryItem(name: "lon", value: String(format: "%.5f", region.center.longitude)))
        }
        comps?.queryItems = items
        guard let url = comps?.url else { return [] }

        var req = URLRequest(url: url)
        req.timeoutInterval = 4.0
        req.setValue("Reloc/1.0 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                return []
            }
            return parseResponse(data: data)
        } catch {
            return []
        }
    }

    private static var photonLanguage: String {
        // Photon supports de/en/fr/it only; everything else falls back to English names.
        switch L10n.resolvedLanguageCode {
        case "ja", "ko", "ar", "zh-Hans", "zh-Hant":
            return "en"
        default:
            return "en"
        }
    }

    public static func parseResponse(data: Data) -> [PlaceSearchResult] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = obj["features"] as? [[String: Any]] else {
            return []
        }
        var results: [PlaceSearchResult] = []
        results.reserveCapacity(features.count)
        for (idx, feature) in features.enumerated() {
            guard let geometry = feature["geometry"] as? [String: Any],
                  let coords = geometry["coordinates"] as? [Any],
                  coords.count >= 2,
                  let lon = (coords[0] as? NSNumber)?.doubleValue,
                  let lat = (coords[1] as? NSNumber)?.doubleValue,
                  lat.isFinite, lon.isFinite,
                  (-90.0...90.0).contains(lat),
                  (-180.0...180.0).contains(lon) else {
                continue
            }
            let props = feature["properties"] as? [String: Any] ?? [:]
            func prop(_ key: String) -> String? {
                guard let value = (props[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !value.isEmpty else {
                    return nil
                }
                return value
            }
            let name = prop("name") ?? prop("city") ?? String(format: "%.5f, %.5f", lat, lon)
            var addressParts: [String] = []
            for key in ["street", "district", "city", "state", "country"] {
                if let part = prop(key), part != name, !addressParts.contains(part) {
                    addressParts.append(part)
                }
            }
            let osmID = (props["osm_id"] as? NSNumber)?.stringValue ?? "\(idx)"
            results.append(PlaceSearchResult(
                id: "photon-\(osmID)-\(idx)",
                name: name,
                address: addressParts.isEmpty ? nil : addressParts.joined(separator: ", "),
                latitude: lat,
                longitude: lon,
                isoCountryCode: prop("countrycode")?.uppercased(),
                isPureWGS84: true,
                isOSMResult: true
            ))
        }
        return results
    }
}

/// Merges Nominatim and Photon results, de-duplicating entries that point
/// at (nearly) the same place. Explicit searches query both concurrently;
/// live-typing fallback (`concurrent: false`) tries Photon first and only
/// hits Nominatim when Photon is empty, halving request/parse load.
/// Results are cached briefly so re-typing the same query is free.
public enum GlobalPlaceSearch {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var entries: [String: (Date, [PlaceSearchResult])] = [:]
    }
    private static let cache = CacheBox()

    public static func search(
        query: String,
        region: MKCoordinateRegion? = nil,
        limit: Int = 6,
        concurrent: Bool = true
    ) async -> [PlaceSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        let regionKey = region.map {
            String(format: "%.2f,%.2f", $0.center.latitude, $0.center.longitude)
        } ?? "-"
        let cacheKey = "\(trimmed)|\(regionKey)|\(limit)"
        cache.lock.lock()
        if let (date, cached) = cache.entries[cacheKey],
           Date().timeIntervalSince(date) < 120 {
            cache.lock.unlock()
            return cached
        }
        cache.lock.unlock()

        let merged: [PlaceSearchResult]
        if concurrent {
            async let nominatim = NominatimSearchClient.search(query: query, region: region, limit: limit)
            async let photon = PhotonSearchClient.search(query: query, region: region, limit: limit)
            merged = await nominatim + photon
        } else {
            let photon = await PhotonSearchClient.search(query: query, region: region, limit: limit)
            if Task.isCancelled { return [] }
            merged = photon.isEmpty
                ? await NominatimSearchClient.search(query: query, region: region, limit: limit)
                : photon
        }
        var deduped: [PlaceSearchResult] = []
        for result in merged {
            let isDuplicate = deduped.contains { existing in
                let dLat = abs(existing.latitude - result.latitude)
                let dLon = abs(existing.longitude - result.longitude)
                // ~100 m box: same place from both sources.
                return dLat < 0.001 && dLon < 0.001
                    && existing.name.localizedCaseInsensitiveCompare(result.name) == .orderedSame
            }
            if !isDuplicate {
                deduped.append(result)
            }
            if deduped.count >= max(1, limit) {
                break
            }
        }
        if !Task.isCancelled {
            cache.lock.lock()
            if cache.entries.count > 64 { cache.entries.removeAll() }
            cache.entries[cacheKey] = (Date(), deduped)
            cache.lock.unlock()
        }
        return deduped
    }
}
