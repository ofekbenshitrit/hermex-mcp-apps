import Foundation

protocol MCPAppBackend: Sendable {
    func readResource(_ uri: MCPAppResourceURI) async throws -> MCPAppUIResource
    func callTool(name: String, arguments: JSONValue?) async throws -> JSONValue
    func appCallableToolNames() async -> Set<String>
}

enum MCPAppBackendError: Error, Equatable, Sendable {
    case unknownResource
    case unknownTool
}
