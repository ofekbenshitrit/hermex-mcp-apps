import Foundation

enum MCPAppDocument {
    static let messageHandlerName = "mcpApp"

    static func build(html: String, contentSecurityPolicy: String) -> String {
        let meta = "<meta http-equiv=\"Content-Security-Policy\" content=\"\(escapeAttribute(contentSecurityPolicy))\">"
        for pattern in [#"<head[^>]*>"#, #"<!doctype[^>]*>"#] {
            if let range = html.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                return html.replacingCharacters(in: range, with: String(html[range]) + meta)
            }
        }
        return meta + html
    }

    static let bridgeScript = #"""
    (function () {
        window.postMessage = function (message) {
            var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.mcpApp;
            if (handler) { handler.postMessage(JSON.stringify(message)); }
        };
        window.__hermexDeliver = function (json) {
            window.dispatchEvent(new MessageEvent("message", { data: JSON.parse(json), source: window }));
        };
    })();
    """#

    private static func escapeAttribute(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
