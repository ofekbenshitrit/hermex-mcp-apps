import Foundation

actor MockMCPAppBackend: MCPAppBackend {
    static let counterURI = "ui://counter/app"
    static let incrementTool = "increment"

    private(set) var count = 0

    func readResource(_ uri: MCPAppResourceURI) async throws -> MCPAppUIResource {
        guard uri.rawValue == Self.counterURI else { throw MCPAppBackendError.unknownResource }
        return MCPAppUIResource(
            uri: uri,
            mimeType: MCPAppProtocol.htmlMIMEType,
            html: Self.counterHTML,
            meta: MCPAppResourceMeta()
        )
    }

    func callTool(name: String, arguments: JSONValue?) async throws -> JSONValue {
        guard name == Self.incrementTool else { throw MCPAppBackendError.unknownTool }
        count += 1
        return .object([
            "content": .array([.object(["type": .string("text"), "text": .string("count is \(count)")])]),
            "structuredContent": .object(["count": .number(Double(count))]),
            "isError": .bool(false)
        ])
    }

    func appCallableToolNames() async -> Set<String> {
        [Self.incrementTool]
    }

    private static let counterHTML = #"""
    <!doctype html>
    <html>
    <head><meta name="viewport" content="width=device-width, initial-scale=1"></head>
    <body style="font-family: -apple-system; text-align: center; padding-top: 48px;">
    <p id="count" style="font-size: 32px;">count is 0</p>
    <button id="increment" style="font-size: 20px; padding: 12px 24px;">Increment</button>
    <script>
    var nextId = 1;
    var initializeId = nextId++;
    function send(message) { window.parent.postMessage(message, "*"); }
    function render(result) {
        if (result && result.structuredContent) {
            document.getElementById("count").textContent = "count is " + result.structuredContent.count;
        }
    }
    window.addEventListener("message", function (event) {
        var message = event.data;
        if (!message || message.jsonrpc !== "2.0") return;
        if (message.id === initializeId && message.result) {
            send({ jsonrpc: "2.0", method: "ui/notifications/initialized", params: {} });
            return;
        }
        if (message.method === "ui/notifications/tool-result") {
            render(message.params);
            return;
        }
        if (message.id !== undefined && message.result) {
            render(message.result);
        }
    });
    document.getElementById("increment").addEventListener("click", function () {
        send({ jsonrpc: "2.0", id: nextId++, method: "tools/call", params: { name: "increment", arguments: {} } });
    });
    send({
        jsonrpc: "2.0",
        id: initializeId,
        method: "ui/initialize",
        params: { protocolVersion: "2026-01-26", appInfo: { name: "counter", version: "1.0.0" }, appCapabilities: {} }
    });
    </script>
    </body>
    </html>
    """#
}
