import Foundation
import SwiftUI
import AppKit

/// In-app access to the Tone3000 API (api docs: https://www.tone3000.com/api).
/// Sign-in uses the Tone3000 device flow with the user's publishable key:
/// the user opens tone3000.com/activate, enters the code, and the app gets an
/// access token. Search, tone details and NAM model downloads then work inside
/// the app without the website.
final class Tone3000Session: ObservableObject {
    @Published var clientKey: String {
        didSet { UserDefaults.standard.set(clientKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "tone3000ClientKey") }
    }
    @Published private(set) var accessToken: String?
    @Published private(set) var refreshToken: String?
    @Published var status: String = ""
    @Published var isSigningIn = false
    /// Code the user must enter on tone3000.com/activate.
    @Published var userCode: String?
    @Published var verifyURL: String?

    private var pollTask: Task<Void, Never>?

    init() {
        clientKey = UserDefaults.standard.string(forKey: "tone3000ClientKey") ?? ""
        accessToken = UserDefaults.standard.string(forKey: "tone3000AccessToken")
        refreshToken = UserDefaults.standard.string(forKey: "tone3000RefreshToken")
    }

    var isSignedIn: Bool { accessToken != nil }
    var keyIsSet: Bool { !clientKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func store(access: String?, refresh: String?) {
        accessToken = access
        if let refresh { refreshToken = refresh }
        UserDefaults.standard.set(access, forKey: "tone3000AccessToken")
        UserDefaults.standard.set(refreshToken, forKey: "tone3000RefreshToken")
    }

    func signOut() {
        pollTask?.cancel()
        pollTask = nil
        isSigningIn = false
        userCode = nil
        verifyURL = nil
        store(access: nil, refresh: nil)
        status = "Signed out of Tone3000."
    }

    /// Step 1: ask Tone3000 for a device code and a user code.
    @MainActor
    func startSignIn() {
        let id = clientKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { status = "Add your Tone3000 publishable key first."; return }
        guard !isSigningIn else { return }
        status = "Asking Tone3000 for a sign-in code…"
        isSigningIn = true
        userCode = nil
        verifyURL = nil
        Task {
            do {
                let json = try await Self.postForm("https://www.tone3000.com/api/v1/oauth/device_authorization",
                                                  form: ["client_id": id])
                guard let code = json["device_code"] as? String, let user = json["user_code"] as? String else {
                    await MainActor.run {
                        self.status = "Tone3000 did not return a sign-in code. Check the publishable key."
                        self.isSigningIn = false
                    }
                    return
                }
                let interval = (json["interval"] as? Double) ?? Double(json["interval"] as? Int ?? 5)
                let expires = (json["expires_in"] as? Double) ?? Double(json["expires_in"] as? Int ?? 600)
                await MainActor.run {
                    self.userCode = user
                    self.verifyURL = (json["verification_uri_complete"] as? String) ?? (json["verification_uri"] as? String) ?? "https://www.tone3000.com/activate"
                    self.status = "Open \(self.verifyURL ?? "") and enter code \(user), or just press the button: the page is pre-filled. Waiting for you to approve…"
                }
                self.poll(deviceCode: code, clientID: id, interval: max(interval, 3), expires: expires)
            } catch {
                await MainActor.run {
                    self.status = "Could not reach Tone3000: \(error.localizedDescription)"
                    self.isSigningIn = false
                }
            }
        }
    }

    private func poll(deviceCode: String, clientID: String, interval: Double, expires: Double) {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            let deadline = Date().addingTimeInterval(expires)
            while !Task.isCancelled, Date() < deadline {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                if Task.isCancelled { return }
                do {
                    let (code, json) = try await Self.postFormStatus("https://www.tone3000.com/api/v1/oauth/token",
                        form: ["grant_type": "urn:ietf:params:oauth:grant-type:device_code",
                               "device_code": deviceCode, "client_id": clientID])
                    if code == 200, let token = json["access_token"] as? String {
                        await MainActor.run {
                            self?.store(access: token, refresh: json["refresh_token"] as? String)
                            self?.status = "Signed in to Tone3000. Open the Tone3000 page and choose API library to search."
                            self?.isSigningIn = false
                            self?.userCode = nil
                            self?.verifyURL = nil
                        }
                        return
                    }
                    let error = (json["error"] as? String) ?? ""
                    if error == "access_denied" || error == "expired_token" || error == "invalid_grant" || error == "invalid_client" {
                        let text: String
                        switch error {
                        case "access_denied": text = "You declined the sign-in on Tone3000."
                        case "expired_token": text = "The sign-in code expired. Press Sign in with Tone3000 again."
                        case "invalid_client": text = "Tone3000 does not know this publishable key. Check it in your Tone3000 settings."
                        default: text = "Sign-in failed (\(error))."
                        }
                        await MainActor.run {
                            self?.status = text
                            self?.isSigningIn = false
                            self?.userCode = nil
                            self?.verifyURL = nil
                        }
                        return
                    }
                    // authorization_pending / slow_down: keep waiting
                } catch {
                    // network hiccup: try again on the next tick
                }
            }
            if !Task.isCancelled {
                await MainActor.run {
                    self?.status = "The sign-in code expired. Press Sign in with Tone3000 again."
                    self?.isSigningIn = false
                    self?.userCode = nil
                    self?.verifyURL = nil
                }
            }
        }
    }

    // MARK: - HTTP helpers

    private static func postFormStatus(_ url: String, form: [String: String]) async throws -> (Int, [String: Any]) {
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var parts: [String] = []
        for (k, v) in form {
            let e = v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
            parts.append("\(k)=\(e)")
        }
        request.httpBody = Data(parts.joined(separator: "&").utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return (code, json)
    }

    private static func postForm(_ url: String, form: [String: String]) async throws -> [String: Any] {
        try await postFormStatus(url, form: form).1
    }

    /// GET a Tone3000 API path with the user's token. Returns the parsed JSON.
    func get(_ urlString: String) async throws -> Any {
        guard let token = accessToken else { throw Tone3000Error.notSignedIn }
        guard let url = URL(string: urlString) else { throw Tone3000Error.badURL }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw Tone3000Error.notSignedIn }
        guard (200..<300).contains(code) else {
            throw Tone3000Error.server(code, String(data: data.prefix(200), encoding: .utf8) ?? "")
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    /// Download a model file (model_url) with the user's token and save it at `dest`.
    func download(_ urlString: String, to dest: URL) async throws {
        guard let token = accessToken else { throw Tone3000Error.notSignedIn }
        guard let url = URL(string: urlString) else { throw Tone3000Error.badURL }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw Tone3000Error.notSignedIn }
        guard (200..<300).contains(code), !data.isEmpty else { throw Tone3000Error.server(code, "") }
        try data.write(to: dest, options: .atomic)
    }
}

enum Tone3000Error: LocalizedError {
    case notSignedIn, badURL, server(Int, String)
    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Sign in to Tone3000 again on the Advanced page."
        case .badURL: return "Bad Tone3000 link."
        case .server(let code, let body):
            return "Tone3000 answered \(code). \(body.isEmpty ? "" : String(body.prefix(120)))"
        }
    }
}

// MARK: - One tone and its models from the API

struct Tone3000Tone: Identifiable {
    let id: Int
    let title: String
    let author: String
    let gear: String
    let description: String
    let modelsCount: Int
    let downloads: Int
    let url: String
    let format: String

    init?(json: [String: Any]) {
        guard let id = json["id"] as? Int else { return nil }
        self.id = id
        title = (json["title"] as? String) ?? "Untitled"
        author = ((json["user"] as? [String: Any])?["username"] as? String) ?? ""
        gear = (json["gear"] as? String) ?? ""
        description = (json["description"] as? String) ?? ""
        modelsCount = (json["models_count"] as? Int) ?? 0
        downloads = (json["downloads_count"] as? Int) ?? 0
        url = (json["url"] as? String) ?? "https://www.tone3000.com/tones/\(id)"
        format = (json["format"] as? String) ?? ""
    }
}

struct Tone3000Model {
    let id: Int
    let name: String
    let url: String
    let architecture: String

    init?(json: [String: Any]) {
        guard let url = json["model_url"] as? String else { return nil }
        id = (json["id"] as? Int) ?? 0
        name = (json["name"] as? String) ?? "model"
        self.url = url
        architecture = (json["architecture_version"] as? String) ?? ""
    }
}

// MARK: - API browse page (the "API library" side of the Tone3000 page)

struct ToneAPIBrowseView: View {
    @EnvironmentObject var session: Tone3000Session
    @EnvironmentObject var library: ToneLibrary
    @State private var query = ""
    @State private var page = 1
    @State private var tones: [Tone3000Tone] = []
    @State private var isLoading = false
    @State private var message = ""
    @State private var downloadingTone: Int?
    @State private var lastQuery = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !session.isSignedIn {
                    signInCard
                } else {
                    searchBar
                    if !message.isEmpty {
                        Text(message)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if tones.isEmpty && !isLoading {
                        if message.isEmpty {
                            Text("Search the Tone3000 library above, or press Search with an empty box to see what is trending.")
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    ForEach(tones) { tone in
                        toneRow(tone)
                    }
                    if !tones.isEmpty {
                        HStack(spacing: 10) {
                            Button("Previous page") { load(page: page - 1) }
                                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                                .disabled(page <= 1 || isLoading)
                            Text("Page \(page)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Palette.muted)
                            Button("Next page") { load(page: page + 1) }
                                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                                .disabled(tones.count < 25 || isLoading)
                            if isLoading { ProgressView().controlSize(.small) }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .onAppear {
            if session.isSignedIn && tones.isEmpty { load(page: 1) }
        }
    }

    private var signInCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("API LIBRARY · NOT SIGNED IN")
                .font(.system(size: 11, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(Palette.text)
            Text(session.keyIsSet
                 ? "Your publishable key is saved, but you are not signed in. Open Advanced, Tone3000 card, and press Sign in with Tone3000. Enter the code on the Tone3000 page, then come back here."
                 : "The API library searches Tone3000 from inside the app. It needs your Tone3000 publishable key (client ID). Get it at tone3000.com/settings, open Advanced, Tone3000 card, paste the key there and press Sign in with Tone3000. Until then, use the Website side of this page: it needs no key.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            if session.keyIsSet && !session.isSigningIn {
                Button("Sign in now") { session.startSignIn() }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.muted)
            TextField("Search tones, for example Marshall, clean, fuzz", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Palette.text)
                .onSubmit { load(page: 1) }
            Button("Search") { load(page: 1) }
                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                .disabled(isLoading)
            if isLoading { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    private func toneRow(_ tone: Tone3000Tone) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tone.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.text)
                    Text(subtitle(tone))
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                    if !tone.description.isEmpty {
                        Text(cleanText(tone.description))
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.text.opacity(0.85))
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    Button {
                        downloadTone(tone)
                    } label: {
                        Label(downloadingTone == tone.id ? "Downloading…" : "Download NAM", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                    .disabled(downloadingTone != nil || tone.modelsCount == 0)
                    .help(tone.modelsCount == 0 ? "This tone has no NAM model in the Tone3000 API." : "Download the NAM model into My Library.")
                    Button {
                        if let url = URL(string: tone.url) { NSWorkspace.shared.open(url) }
                    } label: { Label("Tone page", systemImage: "safari") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    private func subtitle(_ tone: Tone3000Tone) -> String {
        var parts: [String] = []
        if !tone.author.isEmpty { parts.append("by \(tone.author)") }
        if !tone.gear.isEmpty { parts.append(tone.gear) }
        parts.append("\(tone.modelsCount) model\(tone.modelsCount == 1 ? "" : "s")")
        parts.append("\(tone.downloads) downloads")
        if !tone.format.isEmpty { parts.append(tone.format.uppercased()) }
        return parts.joined(separator: " · ")
    }

    private func cleanText(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func load(page newPage: Int) {
        guard session.isSignedIn, !isLoading, newPage >= 1 else { return }
        let q = query.trimmingCharacters(in: .whitespaces)
        lastQuery = q
        isLoading = true
        message = ""
        var comps = URLComponents(string: "https://www.tone3000.com/api/v1/tones/search")!
        var items = [
            URLQueryItem(name: "page", value: String(newPage)),
            URLQueryItem(name: "page_size", value: "25"),
            URLQueryItem(name: "format", value: "nam"),
            URLQueryItem(name: "architecture", value: "2"),
        ]
        if !q.isEmpty {
            items.append(URLQueryItem(name: "query", value: q))
        } else {
            items.append(URLQueryItem(name: "sort", value: "trending"))
        }
        comps.queryItems = items
        Task {
            do {
                let json = try await session.get(comps.url!.absoluteString)
                var list: [Tone3000Tone] = []
                if let dict = json as? [String: Any] {
                    let raw = (dict["data"] as? [[String: Any]]) ?? (dict["tones"] as? [[String: Any]]) ?? []
                    list = raw.compactMap { Tone3000Tone(json: $0) }
                } else if let arr = json as? [[String: Any]] {
                    list = arr.compactMap { Tone3000Tone(json: $0) }
                }
                await MainActor.run {
                    tones = list
                    page = newPage
                    isLoading = false
                    if list.isEmpty {
                        message = q.isEmpty ? "Tone3000 returned no tones." : "No NAM tones found for “\(q)”."
                    }
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    message = "Search failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func downloadTone(_ tone: Tone3000Tone) {
        guard downloadingTone == nil else { return }
        downloadingTone = tone.id
        message = "Looking up the NAM models of “\(tone.title)”…"
        Task {
            do {
                let json = try await session.get("https://www.tone3000.com/api/v1/models?tone_id=\(tone.id)")
                var models: [Tone3000Model] = []
                if let dict = json as? [String: Any], let raw = dict["data"] as? [[String: Any]] {
                    models = raw.compactMap { Tone3000Model(json: $0) }
                } else if let arr = json as? [[String: Any]] {
                    models = arr.compactMap { Tone3000Model(json: $0) }
                }
                // The Stomp uses the newer NAM architecture (A2) when available.
                let pick = models.first { $0.architecture != "1" } ?? models.first
                guard let model = pick else {
                    await MainActor.run {
                        downloadingTone = nil
                        message = "“\(tone.title)” has no NAM model to download."
                    }
                    return
                }
                let safeName = model.name.replacingOccurrences(of: "/", with: "-")
                let fileName = safeName.lowercased().hasSuffix(".nam") ? safeName : safeName + ".nam"
                let dest = library.freeURL(for: fileName)
                try await session.download(model.url, to: dest)
                let added = library.addFile(at: dest, source: "Tone3000 (API)", sourceURL: tone.url)
                await MainActor.run {
                    downloadingTone = nil
                    if added > 0 {
                        message = "Saved “\(tone.title)” (\(model.name)) to My Library."
                        library.status = "Tone3000 API: \(tone.title) saved to My Library."
                    } else {
                        message = "The file arrived but could not be added to My Library."
                    }
                }
            } catch {
                await MainActor.run {
                    downloadingTone = nil
                    message = "Download failed: \(error.localizedDescription)"
                }
            }
        }
    }
}
