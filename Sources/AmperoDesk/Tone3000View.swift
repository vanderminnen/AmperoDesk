import SwiftUI
import WebKit

/// Tone3000 page: the Tone3000 website inside the app, with a download catcher.
/// Log in and browse on the site as usual. When a NAM model (.nam) or a ZIP
/// downloads, the file goes straight into My Library instead of Downloads.
struct Tone3000View: View {
    @EnvironmentObject var library: ToneLibrary
    @EnvironmentObject var session: Tone3000Session
    @StateObject private var browser = ToneBrowserModel()
    /// 0 = the Tone3000 website in the app, 1 = API library (search inside the app).
    @State private var mode = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Palette.stroke)
            if mode == 0 {
                ToneWebView(browser: browser, library: library)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ToneAPIBrowseView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider().overlay(Palette.stroke)
            statusBar
        }
        .onAppear {
            if browser.url == nil { browser.load("https://www.tone3000.com") }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tone3000")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Text(mode == 0
                         ? "Browse the Tone3000 sound library here. Log in on the page, pick a tone and download it: the NAM model goes into My Library, not into your Downloads folder."
                         : "Search the Tone3000 library from inside the app with the Tone3000 API. Sign in with your publishable key on the Advanced page, Tone3000 card. Press Download NAM to save a model into My Library.")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    modeButton("Website", 0, icon: "globe")
                    modeButton("API library", 1, icon: "magnifyingglass")
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.panel))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                if mode == 0 {
                    Button { browser.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .disabled(!browser.canGoBack)
                    Button { browser.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Button { browser.load("https://www.tone3000.com") } label: { Label("Home", systemImage: "house") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Button {
                        if let url = URL(string: "https://www.tone3000.com") { NSWorkspace.shared.open(url) }
                    } label: { Label("Open in Safari", systemImage: "safari") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: false, compact: true))
                        .help("Open tone3000.com in your normal browser.")
                }
                Button { library.importWithPanel() } label: { Label("Add tone file…", systemImage: "plus.circle") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                    .help("Add a NAM model (.nam) or a ZIP that you downloaded already to My Library.")
            }
            if browser.isLoading {
                ProgressView().progressViewStyle(.linear).tint(Palette.accent)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 10)
    }

    private func modeButton(_ title: String, _ value: Int, icon: String) -> some View {
        Button {
            mode = value
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(mode == value ? Palette.background : Palette.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(mode == value ? Palette.accent : Color.clear))
        }
        .buttonStyle(.plain)
        .help(value == 0 ? "The Tone3000 website inside the app. No key needed: log in on the page." : "Search Tone3000 inside the app with the Tone3000 API. Needs your publishable key and a sign-in from the Advanced page.")
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            Image(systemName: library.status.isEmpty ? "tray.and.arrow.down" : "checkmark.circle.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(library.status.isEmpty ? Palette.muted : Palette.green)
            Text(library.status.isEmpty
                 ? "Files you download from Tone3000 are saved to \(library.folder.path). A downloaded ZIP with NAM models is unpacked for you."
                 : library.status)
                .font(.system(size: 10))
                .foregroundStyle(library.status.isEmpty ? Palette.muted : Palette.text)
                .lineLimit(2)
            Spacer(minLength: 0)
            Text("\(library.tones.count) in My Library")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(Palette.sidebar)
    }
}

/// Holds the one WKWebView and its state for the SwiftUI page.
final class ToneBrowserModel: ObservableObject {
    weak var webView: WKWebView?
    @Published var url: URL?
    @Published var isLoading = false
    @Published var canGoBack = false

    func load(_ text: String) {
        guard let url = URL(string: text) else { return }
        webView?.load(URLRequest(url: url))
    }

    func reload() { webView?.reload() }
    func goBack() { webView?.goBack() }

    func attach(_ view: WKWebView) {
        webView = view
        url = view.url ?? URL(string: "https://www.tone3000.com")
    }
}

/// The WKWebView itself, with the download handling. A download is saved into
/// the tone library folder and then added to My Library.
struct ToneWebView: NSViewRepresentable {
    @ObservedObject var browser: ToneBrowserModel
    let library: ToneLibrary

    func makeCoordinator() -> Coordinator { Coordinator(browser: browser, library: library) }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        context.coordinator.webView = view
        browser.attach(view)
        if let url = URL(string: "https://www.tone3000.com") {
            view.load(URLRequest(url: url))
        }
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        let browser: ToneBrowserModel
        let library: ToneLibrary
        weak var webView: WKWebView?
        /// Where each running download is saved.
        private var destinations: [ObjectIdentifier: (url: URL, sourceURL: String)] = [:]

        init(browser: ToneBrowserModel, library: ToneLibrary) {
            self.browser = browser
            self.library = library
        }

        // MARK: Navigation state

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            browser.isLoading = true
            browser.url = webView.url
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            browser.isLoading = false
            browser.url = webView.url
            browser.canGoBack = webView.canGoBack
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            browser.isLoading = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            browser.isLoading = false
        }

        // Links that ask for a new window (target=_blank) open in this same view.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }

        // MARK: Downloads

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
            } else {
                decisionHandler(.allow)
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.canShowMIMEType {
                decisionHandler(.allow)
            } else {
                decisionHandler(.download)
            }
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                      suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            let dest = library.freeURL(for: suggestedFilename)
            destinations[ObjectIdentifier(download)] = (dest, response.url?.absoluteString ?? "")
            completionHandler(dest)
        }

        func downloadDidFinish(_ download: WKDownload) {
            let info = destinations.removeValue(forKey: ObjectIdentifier(download))
            guard let info else { return }
            let name = info.url.lastPathComponent
            let added = library.addFile(at: info.url, source: "Tone3000", sourceURL: info.sourceURL)
            if added > 0 {
                library.status = "Tone3000: \(name) saved to My Library."
            } else {
                library.status = "Tone3000: \(name) downloaded, but it has no NAM model inside. It is kept in the library folder."
            }
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            destinations.removeValue(forKey: ObjectIdentifier(download))
            library.status = "Download failed: \(error.localizedDescription)"
        }
    }
}
