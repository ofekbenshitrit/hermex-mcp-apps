import Foundation

struct MCPAppAttachment: Equatable, Identifiable, Sendable {
    let id: String
    let resourceURI: MCPAppResourceURI
    let toolArguments: JSONValue?
    let toolResult: JSONValue?
}

enum MCPAppAttachmentReader {
    static func attachments(in toolCalls: [ToolCall]) -> [MCPAppAttachment] {
        toolCalls.compactMap(attachment(in:))
    }

    static func attachment(in toolCall: ToolCall) -> MCPAppAttachment? {
        guard let preview = toolCall.preview?.data(using: .utf8),
              let result = try? JSONDecoder().decode(JSONValue.self, from: preview),
              let uri = resourceURI(in: result)
        else { return nil }
        return MCPAppAttachment(
            id: toolCall.id,
            resourceURI: uri,
            toolArguments: toolCall.args.map { .object($0) },
            toolResult: result
        )
    }

    static func resourceURI(in result: JSONValue) -> MCPAppResourceURI? {
        guard case .object(let fields) = result, case .object(let meta) = fields["_meta"] else { return nil }
        if case .object(let ui) = meta["ui"], case .string(let raw) = ui["resourceUri"], let uri = MCPAppResourceURI(raw) {
            return uri
        }
        if case .string(let raw) = meta["ui/resourceUri"] {
            return MCPAppResourceURI(raw)
        }
        return nil
    }
}

enum MCPAppCardMetrics {
    static let minimumHeight = 44.0
    static let maximumHeight = 480.0
    static let fallbackHeight = 160.0

    static func height(for size: MCPAppContentSize?) -> Double {
        guard let size else { return fallbackHeight }
        return min(maximumHeight, max(minimumHeight, size.height))
    }
}
