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
    }

    private static let documentBaseURL = URL(string: "https://mcp-app.invalid/")!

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
