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

    private static let counterHTML = """
    <!doctype html><html><body><button id="increment">Increment</button><p id="count"></p></body></html>
    """
}
