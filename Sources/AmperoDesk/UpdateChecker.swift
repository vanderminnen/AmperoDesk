import Foundation
import SwiftUI

/// Checks GitHub for a newer release of Ampero Desk.
/// Reads the latest release of vanderminnen/AmperoDesk, or a feed URL set by the user.
final class UpdateChecker: ObservableObject {
    struct Release {
        let version: String
        let pageURL: URL?
        let downloadURL: URL?
        let notes: String
    }

    enum State {
        case idle
        case checking
        case upToDate(String)
        case available(Release)
        case failed(String)
    }

    static let repo = "vanderminnen/AmperoDesk"
    static let tokenKey = "updateToken"

    @Published var state: State = .idle

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }

    /// Optional GitHub token. Only needed while the repository is private.
    var token: String {
        get { UserDefaults.standard.string(forKey: Self.tokenKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Self.tokenKey) }
    }

    var feedURL: URL {
        URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!
    }

    func check() {
        if case .checking = state { return }
        state = .checking
        var request = URLRequest(url: feedURL)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AmperoDesk/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let token = self.token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let current = currentVersion
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            let result = Self.parse(data: data, response: response as? HTTPURLResponse, error: error, current: current)
            DispatchQueue.main.async { self?.state = result }
        }.resume()
    }

    private static func parse(data: Data?, response: HTTPURLResponse?, error: Error?, current: String) -> State {
        if let error {
            return .failed("Could not reach GitHub: \(error.localizedDescription)")
        }
        let status = response?.statusCode ?? 0
        if status == 401 || status == 403 {
            return .failed("GitHub refused the request (code \(status)). Add a GitHub token below if the repository is private.")
        }
        if status == 404 {
            return .failed("GitHub has no release for this app yet. A private repository also answers like this until a token is added.")
        }
        guard status == 200, let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failed("GitHub sent an answer the app could not read (code \(status)).")
        }
        let tag = (json["tag_name"] as? String) ?? (json["version"] as? String) ?? ""
        let version = cleanVersion(tag)
        guard !version.isEmpty else {
            return .failed("The GitHub release has no version number.")
        }
        let notes = (json["body"] as? String) ?? (json["notes"] as? String) ?? ""
        let page = URL(string: (json["html_url"] as? String) ?? (json["url"] as? String) ?? "")
        var download: URL?
        if let assets = json["assets"] as? [[String: Any]] {
            let urls = assets.compactMap { $0["browser_download_url"] as? String }.compactMap { URL(string: $0) }
            download = urls.first { $0.pathExtension.lowercased() == "dmg" } ?? urls.first
        }
        if download == nil, let direct = json["download_url"] as? String {
            download = URL(string: direct)
        }
        if isNewer(version, than: current) {
            return .available(Release(version: version, pageURL: page, downloadURL: download, notes: notes))
        }
        return .upToDate("Ampero Desk \(current) is the newest version.")
    }

    private static func cleanVersion(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        return s
    }

    /// True when `remote` is newer than `current`. Compares dot-separated numbers.
    static func isNewer(_ remote: String, than current: String) -> Bool {
        let a = cleanVersion(remote).split(separator: ".").map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
        let b = cleanVersion(current).split(separator: ".").map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
        let n = max(a.count, b.count)
        for i in 0..<n {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
