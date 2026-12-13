import Foundation
import Observation

struct MCPAppContentSize: Equatable, Sendable {
    let width: Double
    let height: Double
}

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
    private(set) var contentSize: MCPAppContentSize?
    private(set) var displayMode: MCPAppDisplayMode = .inline
    private(set) var consoleLines: [String] = []
    private(set) var hostNote: String = ""
    private var bridge: MCPAppBridge?
    private let backend: any MCPAppBackend
    private let send: (Data) -> Void
    private let openURL: (URL) -> Void

    init(backend: any MCPAppBackend, send: @escaping (Data) -> Void, openURL: @escaping (URL) -> Void) {
        self.backend = backend
        self.send = send
        self.openURL = openURL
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
            hostNote = "host csp: \(contentSecurityPolicy ?? "")\nhost domains: connect=\(resource.meta.csp?.connectDomains ?? []) resource=\(resource.meta.csp?.resourceDomains ?? [])"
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
        displayMode = currentBridge.displayMode
        for action in actions {
            switch action {
            case let .send(message):
                emit(message)
            case let .callTool(id, name, arguments):
                await callTool(id: id, name: name, arguments: arguments)
            case let .openLink(id, url):
                openURL(url)
                emit(MCPAppJSONRPC.result(id: id, value: .object([:])))
            case let .resize(width, height):
                contentSize = MCPAppContentSize(width: width, height: height)
            case let .console(text):
                consoleLines.append(text)
                if consoleLines.count > 40 {
                    consoleLines.removeFirst(consoleLines.count - 40)
                }
            }
        }
    }

    func hostDisplayMode(_ mode: MCPAppDisplayMode) {
        guard var currentBridge = bridge else { return }
        guard let action = currentBridge.hostDisplayMode(mode) else { return }
        bridge = currentBridge
        displayMode = currentBridge.displayMode
        if case let .send(message) = action {
            emit(message)
        }
    }

    func teardown() {
        bridge?.teardown()
        bridge = nil
        state = .tornDown
    }

    func appendHostNote(_ text: String) {
        hostNote = hostNote.isEmpty ? text : hostNote + "\n" + text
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
            "availableDisplayModes": .array([.string("inline"), .string("fullscreen")]),
            "platform": .string("mobile"),
            "locale": .string(Locale.current.identifier.replacingOccurrences(of: "_", with: "-")),
            "timeZone": .string(TimeZone.current.identifier)
        ])
    }
}
