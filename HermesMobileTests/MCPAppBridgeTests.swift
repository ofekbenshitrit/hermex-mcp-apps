import XCTest
@testable import HermesMobile

final class MCPAppBridgeTests: XCTestCase {
    func testInitializeRepliesWithProtocolVersionAndHostContext() throws {
        var bridge = Self.makeBridge()
        let actions = bridge.receive(Self.data(#"{"jsonrpc":"2.0","id":1,"method":"ui/initialize","params":{}}"#))
        let messages = try Self.messages(actions)
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?["id"], .number(1))
        let result = try Self.object(messages.first?["result"])
        XCTAssertEqual(result["protocolVersion"], .string(MCPAppProtocol.protocolVersion))
        XCTAssertNotNil(result["hostContext"])
        XCTAssertEqual(bridge.phase, .awaitingInitialized)
    }

    func testHostSendsNothingUntilTheViewReportsInitialized() throws {
        var bridge = Self.makeBridge(toolResult: Self.toolResult)
        _ = bridge.receive(Self.initializeRequest)
        let actions = bridge.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/size-changed","params":{}}"#))
        XCTAssertEqual(actions, [])
        XCTAssertEqual(bridge.phase, .awaitingInitialized)
    }

    func testInitializedSendsToolInputThenToolResult() throws {
        var bridge = Self.makeBridge(toolArguments: .object(["seed": .number(4)]), toolResult: Self.toolResult)
        _ = bridge.receive(Self.initializeRequest)
        let messages = try Self.messages(bridge.receive(Self.initializedNotification))
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0]["method"], .string("ui/notifications/tool-input"))
        XCTAssertEqual(try Self.object(messages[0]["params"])["arguments"], .object(["seed": .number(4)]))
        XCTAssertEqual(messages[1]["method"], .string("ui/notifications/tool-result"))
        XCTAssertEqual(messages[1]["params"], Self.toolResult)
        XCTAssertEqual(bridge.phase, .ready)
    }

    func testHeightOnlySizeChangeStillResizesTheCard() {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        let actions = bridge.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/size-changed","params":{"height":400}}"#))
        XCTAssertEqual(actions, [.resize(width: 0, height: 400)])
    }

    func testToolCallBeforeInitializedIsRejectedWithoutCallingTheBackend() throws {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        let messages = try Self.messages(bridge.receive(Self.toolCall(id: 2, name: "increment")))
        XCTAssertEqual(messages.first?["id"], .number(2))
        XCTAssertNotNil(messages.first?["error"])
    }

    func testAppCallableToolIsForwardedAsAToolCall() {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        let actions = bridge.receive(Self.toolCall(id: 3, name: "increment"))
        XCTAssertEqual(actions, [.callTool(id: .number(3), name: "increment", arguments: nil)])
    }

    func testToolOutsideTheAppAllowlistIsRefused() throws {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        let actions = bridge.receive(Self.toolCall(id: 4, name: "delete_everything"))
        let messages = try Self.messages(actions)
        XCTAssertEqual(messages.first?["id"], .number(4))
        XCTAssertNotNil(messages.first?["error"])
        XCTAssertFalse(actions.contains(where: { action in
            if case .callTool = action { return true }
            return false
        }))
    }

    func testMalformedMessageGetsAnErrorWithNullID() throws {
        var bridge = Self.makeBridge()
        let messages = try Self.messages(bridge.receive(Self.data("not json")))
        XCTAssertEqual(messages.first?["id"], .null)
        XCTAssertNotNil(messages.first?["error"])
    }

    func testTornDownBridgeAnswersNothing() {
        var bridge = Self.makeBridge()
        bridge.teardown()
        XCTAssertEqual(bridge.receive(Self.initializeRequest), [])
        XCTAssertEqual(bridge.phase, .tornDown)
    }

    func testSizeChangeIsIgnoredBeforeTheViewIsReady() {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        let actions = bridge.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/size-changed","params":{"width":320,"height":140}}"#))
        XCTAssertEqual(actions, [])
    }

    func testSizeChangeAfterReadyIsReportedToTheHost() {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        let actions = bridge.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/size-changed","params":{"width":320,"height":140}}"#))
        XCTAssertEqual(actions, [.resize(width: 320, height: 140)])
    }

    func testHTTPSLinkIsForwardedToTheHost() {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        let actions = bridge.receive(Self.data(#"{"jsonrpc":"2.0","id":5,"method":"ui/open-link","params":{"url":"https://example.com/docs"}}"#))
        XCTAssertEqual(actions, [.openLink(id: .number(5), url: URL(string: "https://example.com/docs")!)])
    }

    func testNonWebLinkIsRefused() throws {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        let actions = bridge.receive(Self.data(#"{"jsonrpc":"2.0","id":6,"method":"ui/open-link","params":{"url":"javascript:alert(1)"}}"#))
        XCTAssertFalse(actions.contains(where: { action in
            if case .openLink = action { return true }
            return false
        }))
        XCTAssertNotNil(try Self.messages(actions).first?["error"])
    }

    func testHostLeavingFullscreenTellsTheView() throws {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        _ = bridge.receive(Self.data(#"{"jsonrpc":"2.0","id":7,"method":"ui/request-display-mode","params":{"mode":"fullscreen"}}"#))
        let action = try XCTUnwrap(bridge.hostDisplayMode(.inline))
        XCTAssertEqual(bridge.displayMode, .inline)
        let messages = try Self.messages([action])
        XCTAssertEqual(messages.first?["method"], .string("ui/notifications/host-context-changed"))
        XCTAssertEqual(try Self.object(messages.first?["params"])["displayMode"], .string("inline"))
    }

    func testFullscreenRequestIsGrantedAndUnknownModeKeepsCurrentMode() throws {
        var bridge = Self.makeBridge()
        _ = bridge.receive(Self.initializeRequest)
        _ = bridge.receive(Self.initializedNotification)
        let granted = try Self.messages(bridge.receive(Self.data(#"{"jsonrpc":"2.0","id":7,"method":"ui/request-display-mode","params":{"mode":"fullscreen"}}"#)))
        XCTAssertEqual(try Self.object(granted.first?["result"])["mode"], .string("fullscreen"))
        XCTAssertEqual(bridge.displayMode, .fullscreen)

        let unknown = try Self.messages(bridge.receive(Self.data(#"{"jsonrpc":"2.0","id":8,"method":"ui/request-display-mode","params":{"mode":"pip"}}"#)))
        XCTAssertEqual(try Self.object(unknown.first?["result"])["mode"], .string("fullscreen"))
    }

    private static let toolResult: JSONValue = .object([
        "content": .array([.object(["type": .string("text"), "text": .string("count is 1")])]),
        "isError": .bool(false)
    ])

    private static let initializeRequest = data(#"{"jsonrpc":"2.0","id":1,"method":"ui/initialize","params":{}}"#)

    private static let initializedNotification = data(#"{"jsonrpc":"2.0","method":"ui/notifications/initialized"}"#)

    private static func toolCall(id: Int, name: String) -> Data {
        data(#"{"jsonrpc":"2.0","id":\#(id),"method":"tools/call","params":{"name":"\#(name)"}}"#)
    }

    private static func makeBridge(toolArguments: JSONValue? = nil, toolResult: JSONValue? = nil) -> MCPAppBridge {
        MCPAppBridge(configuration: MCPAppBridgeConfiguration(
            hostInfo: .object(["name": .string("Hermex")]),
            hostCapabilities: .object(["serverTools": .object([:])]),
            hostContext: .object(["displayMode": .string("inline")]),
            toolArguments: toolArguments,
            toolResult: toolResult,
            appCallableTools: ["increment"]
        ))
    }

    private static func data(_ text: String) -> Data {
        Data(text.utf8)
    }

    private static func messages(_ actions: [MCPAppBridgeAction]) throws -> [[String: JSONValue]] {
        try actions.compactMap { action -> Data? in
            if case let .send(message) = action { return message }
            return nil
        }.map { try object($0) }
    }

    private static func object(_ data: Data) throws -> [String: JSONValue] {
        guard case let .object(fields) = try JSONDecoder().decode(JSONValue.self, from: data) else {
            throw NotAnObject()
        }
        return fields
    }

    private static func object(_ value: JSONValue?) throws -> [String: JSONValue] {
        guard case let .object(fields)? = value else { throw NotAnObject() }
        return fields
    }

    private struct NotAnObject: Error {}
}
