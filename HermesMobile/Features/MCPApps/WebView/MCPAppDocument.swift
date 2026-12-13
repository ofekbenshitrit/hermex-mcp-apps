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
        var forward = function (level, args) {
            try {
                var parts = Array.prototype.map.call(args, function (value) {
                    if (typeof value === "string") { return value; }
                    try { return JSON.stringify(value); } catch (e) { return String(value); }
                });
                window.postMessage({ jsonrpc: "2.0", method: "host/console", params: { level: level, text: parts.join(" ") } });
            } catch (e) {}
        };
        ["log", "info", "warn", "error"].forEach(function (level) {
            var original = console[level];
            if (!original) { return; }
            console[level] = function () {
                forward(level, arguments);
                original.apply(console, arguments);
            };
        });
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
