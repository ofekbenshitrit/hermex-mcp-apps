import Foundation
import SwiftUI

struct HermesMCPAppTool: Decodable, Equatable, Sendable {
    var server: String
    var name: String
    var description: String?
    var readOnly: Bool?
    var resourceUri: String

    static func match(_ callName: String, in tools: [HermesMCPAppTool]) -> HermesMCPAppTool? {
        let wire = sanitize(callName)
        let prefixed = tools.filter { wire == sanitize("mcp__\($0.server)__\($0.name)") }
        if prefixed.count == 1 { return prefixed[0] }
        let named = tools.filter {
            let tool = sanitize($0.name)
            return wire == tool || wire.hasSuffix("__\(tool)")
        }
        return named.count == 1 ? named[0] : nil
    }

    private static func sanitize(_ value: String) -> String {
        String(value.unicodeScalars.map { scalar in
            switch scalar {
            case "A"..."Z", "a"..."z", "0"..."9", "_": Character(scalar)
            default: "_"
            }
        })
    }
}

@MainActor
final class HermesMCPAppBackend: MCPAppBackend {
    private let base: URL
    private let transport: @MainActor (URLRequest) async throws -> (Data, Int)
    private var catalog: [HermesMCPAppTool]?
    private var loading: Task<[HermesMCPAppTool], Never>?

    init(base: URL, transport: @escaping @MainActor (URLRequest) async throws -> (Data, Int)) {
        self.base = base
        self.transport = transport
    }

    convenience init(connection: HermesConnection) {
        let base = connection.connection.address
        self.init(base: base) { request in
            try await connection.reply(request)
        }
    }

    func readResource(_ uri: MCPAppResourceURI) async throws -> MCPAppUIResource {
        guard let tool = await tools().first(where: { $0.resourceUri == uri.rawValue }) else {
            throw MCPAppBackendError.unknownResource
        }
        let reply: ReadReply = try await post(
            ["server": .string(tool.server), "uri": .string(uri.rawValue)],
            "resources", "read"
        )
        guard let block = reply.contents.first(where: { MCPAppSecurityPolicy.acceptsResourceMIMEType($0.mimeType) }) else {
            throw MCPAppBackendError.unknownResource
        }
        return MCPAppUIResource(uri: uri, mimeType: block.mimeType, html: block.text, meta: Self.resourceMeta(reply.meta))
    }

    func callTool(name: String, arguments: JSONValue?) async throws -> JSONValue {
        guard let tool = HermesMCPAppTool.match(name, in: await tools()) else { throw MCPAppBackendError.unknownTool }
        let reply: CallReply = try await post(
            ["server": .string(tool.server), "name": .string(tool.name), "arguments": arguments ?? .object([:])],
            "tools", "call"
        )
        guard reply.ok else { throw MCPAppBackendError.unknownTool }
        var fields: [String: JSONValue] = ["isError": .bool(false)]
        if let result = reply.result {
            fields["content"] = .array([.object(["type": .string("text"), "text": result])])
        }
        if let structured = reply.structuredContent {
            fields["structuredContent"] = structured
        }
        return .object(fields)
    }

    func appCallableToolNames() async -> Set<String> {
        Set(await tools().map(\.name))
    }

    func warmCatalog() async {
        _ = await tools()
    }

    func attachment(matching toolCall: ToolCall) async -> MCPAppAttachment? {
        if let attached = MCPAppAttachmentReader.attachment(in: toolCall) { return attached }
        guard let matched = Self.matchedInvocation(toolCall, in: await tools()),
              let uri = MCPAppResourceURI(matched.tool.resourceUri)
        else { return nil }
        let preview = toolCall.preview.flatMap { value -> JSONValue? in
            guard let data = value.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(JSONValue.self, from: data)
        }
        return MCPAppAttachment(
            id: toolCall.id,
            resourceURI: uri,
            toolArguments: matched.arguments,
            toolResult: preview
        )
    }

    private static func matchedInvocation(
        _ toolCall: ToolCall,
        in tools: [HermesMCPAppTool]
    ) -> (tool: HermesMCPAppTool, arguments: JSONValue?)? {
        for call in bridgeCalls(in: toolCall.args) {
            if let tool = HermesMCPAppTool.match(call.name, in: tools) {
                return (tool, call.arguments)
            }
        }
        guard let name = toolCall.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              let tool = HermesMCPAppTool.match(name, in: tools)
        else { return nil }
        return (tool, toolCall.args.map { .object($0) })
    }

    private static func bridgeCalls(in args: [String: JSONValue]?) -> [(name: String, arguments: JSONValue?)] {
        guard let calls = args?["calls"], case .array(let entries) = calls else { return [] }
        return entries.compactMap { entry in
            guard case .object(let fields) = entry, case .string(let name) = fields["name"] else { return nil }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            guard let arguments = fields["arguments"], case .object = arguments else { return (trimmed, nil) }
            return (trimmed, arguments)
        }
    }

    private func tools() async -> [HermesMCPAppTool] {
        if let catalog, !catalog.isEmpty { return catalog }
        if let loading { return await loading.value }
        let task = Task { await loadCatalogSafely() }
        loading = task
        let loaded = await task.value
        loading = nil
        if !loaded.isEmpty { catalog = loaded }
        return loaded
    }

    private func loadCatalogSafely() async -> [HermesMCPAppTool] {
        do {
            return try await loadCatalog()
        } catch {
            HermesConnectionLog.logger.error("mcp apps catalog failed \(HermesConnectionLog.reason(error), privacy: .public)")
            return []
        }
    }

    func diagnosis(for toolCall: ToolCall) async -> String {
        let listed = await tools()
        let calls = Self.bridgeCalls(in: toolCall.args).map(\.name)
        let callText = calls.isEmpty ? "none" : calls.joined(separator: ",")
        let matchText = Self.matchedInvocation(toolCall, in: listed).map { "\($0.tool.server):\($0.tool.name)" } ?? "none"
        return "mcp apps: catalog=\(listed.count) name=\(toolCall.name ?? "nil") calls=\(callText) match=\(matchText)"
    }

    private func loadCatalog() async throws -> [HermesMCPAppTool] {
        let outgoing = request("GET", ["apps"])
        HermesConnectionLog.logger.notice("mcp apps GET \(outgoing.url?.host ?? "", privacy: .public) \(outgoing.url?.path ?? "", privacy: .public)")
        let (data, status) = try await transport(outgoing)
        HermesConnectionLog.logger.notice("mcp apps catalog status \(status, privacy: .public) bytes \(data.count, privacy: .public)")
        if status == 404 { return [] }
        guard (200..<300).contains(status) else { throw MCPAppBackendError.unknownResource }
        let reply = try JSONDecoder().decode(CatalogReply.self, from: data)
        return reply.tools.compactMap { tool in
            let server = tool.server ?? reply.server
            guard let server else { return nil }
            return HermesMCPAppTool(
                server: server,
                name: tool.name,
                description: tool.description,
                readOnly: tool.readOnly,
                resourceUri: tool.resourceUri
            )
        }
    }

    private func post<Reply: Decodable>(_ body: [String: JSONValue], _ parts: String...) async throws -> Reply {
        var request = self.request("POST", parts)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(JSONValue.object(body))
        let (data, status) = try await transport(request)
        guard (200..<300).contains(status) else { throw MCPAppBackendError.unknownTool }
        return try JSONDecoder().decode(Reply.self, from: data)
    }

    private func request(_ method: String, _ parts: [String]) -> URLRequest {
        var url = base
        for part in ["api", "plugins", "hermex-mcp-apps"] + parts {
            url.appendPathComponent(part)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        return request
    }

    private static func resourceMeta(_ meta: JSONValue?) -> MCPAppResourceMeta {
        guard case .object(let fields) = meta else { return MCPAppResourceMeta() }
        let ui = fields["ui"] ?? .object(fields)
        guard let data = try? JSONEncoder().encode(ui),
              let decoded = try? JSONDecoder().decode(MCPAppResourceMeta.self, from: data)
        else { return MCPAppResourceMeta() }
        return decoded
    }
}

private struct CatalogReply: Decodable {
    var server: String?
    var tools: [Tool]

    struct Tool: Decodable {
        var server: String?
        var name: String
        var description: String?
        var readOnly: Bool?
        var resourceUri: String
    }
}

private struct ReadReply: Decodable {
    var contents: [Block]
    var meta: JSONValue?

    struct Block: Decodable {
        var mimeType: String
        var text: String
    }
}

private struct CallReply: Decodable {
    var ok: Bool
    var result: JSONValue?
    var structuredContent: JSONValue?
}

@MainActor
enum HermesMCPAppBackends {
    private static var stored: [String: HermesMCPAppBackend] = [:]
    private(set) static var current: (any MCPAppBackend)?

    static func backend(for saved: BotConnection, server: URL) -> HermesMCPAppBackend {
        let key = "\(saved.id.uuidString) \(server.absoluteString)"
        if let existing = stored[key] {
            current = existing
            return existing
        }
        let created = HermesMCPAppBackend(connection: HermesConnections.shared.connection(for: saved, server: server))
        stored[key] = created
        current = created
        return created
    }
}

private struct MCPAppHermesInstaller: ViewModifier {
    let saved: BotConnection?
    let server: URL

    func body(content: Content) -> some View {
        let resolved = saved.map { HermesMCPAppBackends.backend(for: $0, server: server) }
        content
            .environment(\.mcpAppBackend, resolved)
            .task(id: saved?.id) {
                await resolved?.warmCatalog()
            }
    }
}

extension View {
    func mcpAppHermesBackend(connection saved: BotConnection?, server: URL) -> some View {
        modifier(MCPAppHermesInstaller(saved: saved, server: server))
    }
}
