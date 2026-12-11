import Foundation

enum MCPAppBridgeAction: Equatable, Sendable {
    case send(Data)
    case callTool(id: MCPAppJSONRPCID, name: String, arguments: JSONValue?)
}

struct MCPAppBridgeConfiguration: Equatable, Sendable {
    let hostInfo: JSONValue
    let hostCapabilities: JSONValue
    let hostContext: JSONValue
    let toolArguments: JSONValue?
    let toolResult: JSONValue?
    let appCallableTools: Set<String>
}

struct MCPAppBridge: Sendable {
    enum Phase: Equatable, Sendable {
        case awaitingInitialize
        case awaitingInitialized
        case ready
        case tornDown
    }

    private(set) var phase: Phase = .awaitingInitialize
    private let configuration: MCPAppBridgeConfiguration

    init(configuration: MCPAppBridgeConfiguration) {
        self.configuration = configuration
    }

    mutating func receive(_ data: Data) -> [MCPAppBridgeAction] {
        guard phase != .tornDown else { return [] }
        let message: MCPAppInboundMessage
        do {
            message = try MCPAppJSONRPC.parse(data)
        } catch {
            return [.send(MCPAppJSONRPC.error(id: nil, code: .invalidRequest, message: "malformed JSON-RPC message"))]
        }
        switch message {
        case let .request(id, method, params):
            return handleRequest(id: id, method: method, params: params)
        case let .notification(method, _):
            return handleNotification(method: method)
        case .response:
            return []
        }
    }

    mutating func teardown() {
        phase = .tornDown
    }

    private mutating func handleRequest(id: MCPAppJSONRPCID, method: String, params: JSONValue?) -> [MCPAppBridgeAction] {
        switch method {
        case MCPAppMethod.uiInitialize.rawValue:
            guard phase == .awaitingInitialize else {
                return [.send(MCPAppJSONRPC.error(id: id, code: .invalidRequest, message: "already initialized"))]
            }
            phase = .awaitingInitialized
            return [.send(MCPAppJSONRPC.result(id: id, value: initializeResult))]
        case MCPAppMethod.toolsCall.rawValue:
            guard phase == .ready else {
                return [.send(MCPAppJSONRPC.error(id: id, code: .invalidRequest, message: "not initialized"))]
            }
            guard let call = MCPAppJSONRPC.decodeParams(MCPAppToolCallParams.self, from: params) else {
                return [.send(MCPAppJSONRPC.error(id: id, code: .invalidParams, message: "tools/call needs a tool name"))]
            }
            guard configuration.appCallableTools.contains(call.name) else {
                return [.send(MCPAppJSONRPC.error(id: id, code: .invalidParams, message: "tool is not callable from the app"))]
            }
            return [.callTool(id: id, name: call.name, arguments: call.arguments)]
        default:
            return [.send(MCPAppJSONRPC.error(id: id, code: .methodNotFound, message: "unsupported method"))]
        }
    }

    private mutating func handleNotification(method: String) -> [MCPAppBridgeAction] {
        guard method == MCPAppMethod.uiInitialized.rawValue, phase == .awaitingInitialized else { return [] }
        phase = .ready
        var actions: [MCPAppBridgeAction] = [
            .send(MCPAppJSONRPC.notification(
                .uiToolInput,
                params: .object(["arguments": configuration.toolArguments ?? .object([:])])
            ))
        ]
        if let toolResult = configuration.toolResult {
            actions.append(.send(MCPAppJSONRPC.notification(.uiToolResult, params: toolResult)))
        }
        return actions
    }

    private var initializeResult: JSONValue {
        .object([
            "protocolVersion": .string(MCPAppProtocol.protocolVersion),
            "hostCapabilities": configuration.hostCapabilities,
            "hostInfo": configuration.hostInfo,
            "hostContext": configuration.hostContext
        ])
    }
}
