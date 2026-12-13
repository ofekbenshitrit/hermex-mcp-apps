import Foundation
import UIKit
import WebKit

@MainActor
final class MCPAppWebController: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    private(set) var session: MCPAppSession!
    let webView: WKWebView

    init(backend: any MCPAppBackend) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.userContentController.addUserScript(WKUserScript(
            source: MCPAppDocument.bridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        configuration.userContentController.add(
            WeakScriptMessageHandler(target: self),
            name: MCPAppDocument.messageHandlerName
        )
        webView.navigationDelegate = self
        webView.uiDelegate = self
        session = MCPAppSession(backend: backend, send: { [weak self] message in
            self?.deliver(message)
        }, openURL: { url in
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        })
    }

    func load(resourceURI: String, toolArguments: JSONValue?, toolResult: JSONValue?) async {
        await session.load(resourceURI: resourceURI, toolArguments: toolArguments, toolResult: toolResult)
        guard session.state == .ready, let html = session.html, let policy = session.contentSecurityPolicy else { return }
        webView.loadHTMLString(MCPAppDocument.build(html: html, contentSecurityPolicy: policy), baseURL: Self.documentBaseURL)
        Task { await self.runProbe() }
    }

    private static let documentBaseURL = URL(string: "https://mcp-app.invalid/")!

    private static let probeScript = """
    (function () {
        var canvas = document.querySelector('#cesiumContainer canvas');
        var entries = performance.getEntriesByType('resource').map(function (entry) {
            return entry.name.replace(/\\?.*$/, '') + ' ' + Math.round(entry.duration) + 'ms ' + (entry.transferSize || 0) + 'B';
        });
        var pixels = null;
        if (canvas) {
            try {
                var off = document.createElement('canvas');
                off.width = 8;
                off.height = 8;
                var ctx = off.getContext('2d');
                ctx.drawImage(canvas, 0, 0, 8, 8);
                var data = ctx.getImageData(0, 0, 8, 8).data;
                var middle = (3 * 8 + 3) * 4;
                pixels = [data[middle], data[middle + 1], data[middle + 2]];
            } catch (e) {
                pixels = String(e);
            }
        }
        return JSON.stringify({
            base: document.baseURI,
            doc: [document.documentElement.clientWidth, document.documentElement.clientHeight],
            canvas: canvas ? [canvas.width, canvas.height, canvas.clientWidth, canvas.clientHeight] : null,
            dpr: window.devicePixelRatio,
            pixels: pixels,
            total: performance.getEntriesByType('resource').length,
            resources: entries.slice(0, 20)
        });
    })()
    """

    private func runProbe() async {
        try? await Task.sleep(for: .seconds(6))
        guard let value = try? await webView.evaluateJavaScript(Self.probeScript),
              let text = value as? String
        else {
            session.appendHostNote("probe failed")
            return
        }
        session.appendHostNote("probe " + text)
    }

    func teardown() {
        session.teardown()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: MCPAppDocument.messageHandlerName)
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? String, let data = body.data(using: .utf8) else { return }
        Task { await session.receive(data) }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        let url = navigationAction.request.url
        let isInlineDocument = url?.scheme == "about" || url?.host == Self.documentBaseURL.host
        decisionHandler(isInlineDocument ? .allow : .cancel)
    }

    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.deny)
    }

    private func deliver(_ message: Data) {
        guard let json = String(data: message, encoding: .utf8) else { return }
        webView.callAsyncJavaScript(
            "window.__hermexDeliver(json)",
            arguments: ["json": json],
            in: nil,
            in: .page,
            completionHandler: nil
        )
    }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
