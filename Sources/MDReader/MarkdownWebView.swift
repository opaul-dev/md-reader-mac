import SwiftUI
import WebKit

/// Shows the rendered markdown. Rendering happens in the page (marked.js +
/// highlight.js, bundled offline); Swift sends the text in and gets headings back.
struct MarkdownWebView: NSViewRepresentable {
    @ObservedObject var model: ReaderModel
    let renderToken: Int
    let zoom: Double

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controller.add(WeakMessageHandler(context.coordinator), name: "bridge")
        config.userContentController = controller
        config.preferences.isElementFullscreenEnabled = false

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground") // let the page paint its own (dark-mode aware) background
        webView.allowsMagnification = true
        webView.pageZoom = zoom
        model.webView = webView
        context.coordinator.webView = webView

        if let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
            // Read access to "/" so relative images next to the .md file can load.
            webView.loadFileURL(index, allowingReadAccessTo: URL(fileURLWithPath: "/"))
        } else {
            webView.loadHTMLString("<p style='font:14px -apple-system'>Missing web resources. Rebuild the app with build.sh.</p>", baseURL: nil)
        }
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if webView.pageZoom != zoom { webView.pageZoom = zoom }
        context.coordinator.model = model
        model.webView = webView
        if context.coordinator.renderedToken != renderToken {
            context.coordinator.render()
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var model: ReaderModel
        weak var webView: WKWebView?
        var isReady = false
        var renderedToken = -1

        init(model: ReaderModel) { self.model = model }

        func render() {
            guard isReady, let webView else { return }
            renderedToken = model.renderToken
            let payload: [String: Any] = [
                "markdown": model.text,
                "docURL": model.fileURL?.absoluteString ?? "",
                "preserveScroll": model.preserveScroll,
                "anchor": model.pendingAnchor ?? "",
            ]
            model.pendingAnchor = nil
            guard let data = try? JSONSerialization.data(withJSONObject: payload),
                  let json = String(data: data, encoding: .utf8) else { return }
            webView.evaluateJavaScript("reader.render(\(json))")
        }

        // Messages from the page.
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            let bodyData = try? JSONSerialization.data(withJSONObject: body)
            do {
                switch type {
                case "ready":
                    isReady = true
                    render()
                case "headings":
                    if let bodyData, let p = try? JSONDecoder().decode(HeadingsPayload.self, from: bodyData) {
                        model.headings = p.items
                    }
                case "active":
                    let id = body["id"] as? String
                    if model.activeHeadingID != id { model.activeHeadingID = id }
                case "link":
                    if let href = body["href"] as? String, let url = URL(string: href) {
                        model.handleLink(url, newWindow: (body["newWindow"] as? Bool) ?? false)
                    }
                case "copy":
                    if let text = body["text"] as? String {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                default:
                    break
                }
            }
        }

        // Only the bundled page may load in the view; every other navigation goes through handleLink.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { return decisionHandler(.cancel) }
            if url.isFileURL, url.path.hasPrefix(Bundle.main.bundlePath) {
                decisionHandler(.allow)
            } else if url.scheme == "about" {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
                if navigationAction.navigationType == .linkActivated {
                    model.handleLink(url, newWindow: navigationAction.modifierFlags.contains(.command))
                }
            }
        }
    }
}

struct HeadingsPayload: Decodable { let items: [Heading] }

/// Breaks the retain cycle WKUserContentController -> handler.
final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        target?.userContentController(c, didReceive: m)
    }
}
