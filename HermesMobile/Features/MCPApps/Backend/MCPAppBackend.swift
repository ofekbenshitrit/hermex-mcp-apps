import Foundation

protocol MCPAppBackend: AnyObject, Sendable {
    func readResource(_ uri: MCPAppResourceURI) async throws -> MCPAppUIResource
    func callTool(name: String, arguments: JSONValue?) async throws -> JSONValue
    func appCallableToolNames() async -> Set<String>
    func attachment(matching toolCall: ToolCall) async -> MCPAppAttachment?
}

extension MCPAppBackend {
    func attachment(matching toolCall: ToolCall) async -> MCPAppAttachment? {
        MCPAppAttachmentReader.attachment(in: toolCall)
    }
}

enum MCPAppBackendError: Error, Equatable, Sendable {
    case unknownResource
    case unknownTool
}
