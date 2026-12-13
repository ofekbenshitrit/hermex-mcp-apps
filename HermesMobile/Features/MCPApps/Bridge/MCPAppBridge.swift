import Foundation

enum MCPAppBridgeAction: Equatable, Sendable {
    case send(Data)
    case callTool(id: MCPAppJSONRPCID, name: String, arguments: JSONValue?)
    case openLink(id: MCPAppJSONRPCID, url: URL)
    case resize(width: Double, height: Double)
    case console(String)
}

struct MCPAppBridgeConfiguration: Equatable, Sendable {
    let hostInfo: JSONValue
    let hostCapabilities: JSONValue
    let hostContext: JSONValue
    let toolArguments: JSONValue?
    let toolResult: JSONValue?
    let appCallableTools: Set<String>
}

private struct MCPAppOpenLinkParams: Decodable, Equatable, Sendable {
    let url: String
}

private struct MCPAppDisplayModeParams: Decodable, Equatable, Sendable {
    let mode: String
}

private struct MCPAppSizeParams: Decodable, Equatable, Sendable {
    let width: Double?
    let height: Double?
}

struct MCPAppBridge: Sendable {
    enum Phase: Equatable, Sendable {
        case awaitingInitialize
        case awaitingInitialized
        case ready
        case tornDown
    }

    static let supportedDisplayModes: Set<MCPAppDisplayMode> = [.inline, .fullscreen]
    static let consoleMethod = "host/console"

    private(set) var phase: Phase = .awaitingInitialize
    private(set) var displayMode: MCPAppDisplayMode = .inline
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
        case let .notification(method, params):
            return handleNotification(method: method, params: params)
        case .response:
            return []
        }
    }

    mutating func teardown() {
        phase = .tornDown
    }

    mutating func hostDisplayMode(_ mode: MCPAppDisplayMode) -> MCPAppBridgeAction? {
        guard phase == .ready, Self.supportedDisplayModes.contains(mode), mode != displayMode else { return nil }
        displayMode = mode
        return .send(MCPAppJSONRPC.notification(
            .uiHostContextChanged,
            params: .object(["displayMode": .string(mode.rawValue)])
        ))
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
        case MCPAppMethod.uiOpenLink.rawValue:
            guard phase == .ready else {
                return [.send(MCPAppJSONRPC.error(id: id, code: .invalidRequest, message: "not initialized"))]
            }
            guard let link = MCPAppJSONRPC.decodeParams(MCPAppOpenLinkParams.self, from: params),
                  let url = URL(string: link.url),
                  let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  url.host != nil
            else {
                return [.send(MCPAppJSONRPC.error(id: id, code: .denied, message: "Invalid URL"))]
            }
            return [.openLink(id: id, url: url)]
        case MCPAppMethod.uiRequestDisplayMode.rawValue:
            guard phase == .ready else {
                return [.send(MCPAppJSONRPC.error(id: id, code: .invalidRequest, message: "not initialized"))]
            }
            if let request = MCPAppJSONRPC.decodeParams(MCPAppDisplayModeParams.self, from: params),
               let mode = MCPAppDisplayMode(rawValue: request.mode),
               Self.supportedDisplayModes.contains(mode) {
                displayMode = mode
            }
            return [.send(MCPAppJSONRPC.result(id: id, value: .object(["mode": .string(displayMode.rawValue)])))]
        default:
            return [.send(MCPAppJSONRPC.error(id: id, code: .methodNotFound, message: "unsupported method"))]
        }
    }

    private mutating func handleNotification(method: String, params: JSONValue?) -> [MCPAppBridgeAction] {
        if method == MCPAppBridge.consoleMethod,
           case .object(let fields)? = params,
           case .string(let text)? = fields["text"] {
            return [.console(text)]
        }
        if method == MCPAppMethod.uiInitialized.rawValue, phase == .awaitingInitialized {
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
        if method == MCPAppMethod.uiSizeChanged.rawValue, phase == .ready,
           let size = MCPAppJSONRPC.decodeParams(MCPAppSizeParams.self, from: params),
           let height = size.height {
            return [.resize(width: size.width ?? 0, height: height)]
        }
        return []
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
