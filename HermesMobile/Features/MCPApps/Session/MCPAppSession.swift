import Foundation
import Observation

@MainActor
@Observable
final class MCPAppSession {
    enum State: Equatable {
        case loading
        case ready
        case failed
        case tornDown
    }

    private(set) var state: State = .loading
    private(set) var html: String?
    private(set) var contentSecurityPolicy: String?
    private var bridge: MCPAppBridge?
    private let backend: any MCPAppBackend
    private let send: (Data) -> Void

    init(backend: any MCPAppBackend, send: @escaping (Data) -> Void) {
        self.backend = backend
        self.send = send
    }

    func load(resourceURI: String, toolArguments: JSONValue?, toolResult: JSONValue?) async {
        guard let uri = MCPAppResourceURI(resourceURI) else {
            state = .failed
            return
        }
        do {
            let resource = try await backend.readResource(uri)
            let names = await backend.appCallableToolNames()
            guard state != .tornDown else { return }
            guard MCPAppSecurityPolicy.acceptsResourceMIMEType(resource.mimeType) else {
                state = .failed
                return
            }
            html = resource.html
            contentSecurityPolicy = MCPAppSecurityPolicy.contentSecurityPolicy(for: resource.meta.csp)
            bridge = MCPAppBridge(configuration: MCPAppBridgeConfiguration(
                hostInfo: Self.hostInfo,
                hostCapabilities: .object(["serverTools": .object([:])]),
                hostContext: Self.hostContext,
                toolArguments: toolArguments,
                toolResult: toolResult,
                appCallableTools: names
            ))
            state = .ready
        } catch {
            state = .failed
        }
    }

    func receive(_ data: Data) async {
        guard var currentBridge = bridge else { return }
        let actions = currentBridge.receive(data)
        bridge = currentBridge
        for action in actions {
            switch action {
            case let .send(message):
                emit(message)
            case let .callTool(id, name, arguments):
                await callTool(id: id, name: name, arguments: arguments)
            }
        }
    }

    func teardown() {
        bridge?.teardown()
        bridge = nil
        state = .tornDown
    }

    private func callTool(id: MCPAppJSONRPCID, name: String, arguments: JSONValue?) async {
        do {
            let result = try await backend.callTool(name: name, arguments: arguments)
            emit(MCPAppJSONRPC.result(id: id, value: result))
        } catch {
            emit(MCPAppJSONRPC.error(id: id, code: .denied, message: "tool call failed"))
        }
    }

    private func emit(_ message: Data) {
        guard state != .tornDown else { return }
        send(message)
    }

    private static var hostInfo: JSONValue {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return .object(["name": .string("Hermex"), "version": .string(version)])
    }

    private static var hostContext: JSONValue {
        .object([
            "displayMode": .string("inline"),
            "availableDisplayModes": .array([.string("inline")]),
            "platform": .string("mobile"),
            "locale": .string(Locale.current.identifier.replacingOccurrences(of: "_", with: "-")),
            "timeZone": .string(TimeZone.current.identifier)
        ])
    }
}
