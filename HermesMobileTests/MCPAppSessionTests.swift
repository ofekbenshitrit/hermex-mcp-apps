import XCTest
@testable import HermesMobile

@MainActor
final class MCPAppSessionTests: XCTestCase {
    func testLoadingKnownResourceReachesReadyWithItsHTML() async {
        let session = Self.makeSession(backend: MockMCPAppBackend())
        await session.load(resourceURI: MockMCPAppBackend.counterURI, toolArguments: nil, toolResult: nil)
        XCTAssertEqual(session.state, .ready)
        XCTAssertNotNil(session.html)
        XCTAssertEqual(session.contentSecurityPolicy?.hasPrefix("default-src 'none'"), true)
    }

    func testUnknownResourceFails() async {
        let session = Self.makeSession(backend: MockMCPAppBackend())
        await session.load(resourceURI: "ui://missing/app", toolArguments: nil, toolResult: nil)
        XCTAssertEqual(session.state, .failed)
        XCTAssertNil(session.html)
    }

    func testMalformedResourceURIFails() async {
        let session = Self.makeSession(backend: MockMCPAppBackend())
        await session.load(resourceURI: "https://example.com/app", toolArguments: nil, toolResult: nil)
        XCTAssertEqual(session.state, .failed)
    }

    func testHandshakeThenTapIncrementsBackendAndRepliesToTheView() async throws {
        let outbox = Outbox()
        let session = Self.makeSession(backend: MockMCPAppBackend(), outbox: outbox)
        await session.load(resourceURI: MockMCPAppBackend.counterURI, toolArguments: nil, toolResult: nil)

        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":1,"method":"ui/initialize","params":{}}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/initialized"}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"increment"}}"#))

        XCTAssertEqual(outbox.messages.count, 3)
        XCTAssertEqual(try Self.object(outbox.messages[0])["id"], .number(1))
        XCTAssertEqual(try Self.object(outbox.messages[1])["method"], .string("ui/notifications/tool-input"))
        XCTAssertEqual(try Self.object(outbox.messages[2])["id"], .number(7))
        let result = try Self.object(try Self.object(outbox.messages[2])["result"])
        XCTAssertEqual(result["isError"], .bool(false))
        XCTAssertEqual(try Self.object(result["structuredContent"])["count"], .number(1))
    }

    func testToolOutsideAllowlistGetsAnErrorAndNoBackendCall() async throws {
        let backend = MockMCPAppBackend()
        let outbox = Outbox()
        let session = Self.makeSession(backend: backend, outbox: outbox)
        await session.load(resourceURI: MockMCPAppBackend.counterURI, toolArguments: nil, toolResult: nil)
        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":1,"method":"ui/initialize","params":{}}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/initialized"}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"reset"}}"#))

        XCTAssertNotNil(try Self.object(outbox.messages.last ?? Data())["error"])
        let count = await backend.count
        XCTAssertEqual(count, 0)
    }

    func testReadyViewOpensAnHTTPSLinkThroughTheHost() async throws {
        let outbox = Outbox()
        let opened = URLRecorder()
        let session = Self.makeSession(backend: MockMCPAppBackend(), outbox: outbox, opened: opened)
        await session.load(resourceURI: MockMCPAppBackend.counterURI, toolArguments: nil, toolResult: nil)
        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":1,"method":"ui/initialize","params":{}}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/initialized"}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":9,"method":"ui/open-link","params":{"url":"https://example.com/docs"}}"#))

        XCTAssertEqual(opened.urls, [URL(string: "https://example.com/docs")!])
        XCTAssertEqual(try Self.object(outbox.messages.last ?? Data())["id"], .number(9))
    }

    func testViewSizeChangeIsExposedToTheHost() async {
        let session = Self.makeSession(backend: MockMCPAppBackend())
        await session.load(resourceURI: MockMCPAppBackend.counterURI, toolArguments: nil, toolResult: nil)
        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":1,"method":"ui/initialize","params":{}}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/initialized"}"#))
        await session.receive(Self.data(#"{"jsonrpc":"2.0","method":"ui/notifications/size-changed","params":{"width":320,"height":140}}"#))

        XCTAssertEqual(session.contentSize, MCPAppContentSize(width: 320, height: 140))
    }

    func testTornDownSessionSendsNothingAfterward() async {
        let outbox = Outbox()
        let session = Self.makeSession(backend: MockMCPAppBackend(), outbox: outbox)
        await session.load(resourceURI: MockMCPAppBackend.counterURI, toolArguments: nil, toolResult: nil)
        session.teardown()
        await session.receive(Self.data(#"{"jsonrpc":"2.0","id":1,"method":"ui/initialize","params":{}}"#))
        XCTAssertEqual(session.state, .tornDown)
        XCTAssertTrue(outbox.messages.isEmpty)
    }

    private static func makeSession(
        backend: any MCPAppBackend,
        outbox: Outbox = Outbox(),
        opened: URLRecorder = URLRecorder()
    ) -> MCPAppSession {
        MCPAppSession(
            backend: backend,
            send: { outbox.messages.append($0) },
            openURL: { opened.urls.append($0) }
        )
    }

    private static func data(_ text: String) -> Data {
        Data(text.utf8)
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

    private final class Outbox {
        var messages: [Data] = []
    }

    private final class URLRecorder {
        var urls: [URL] = []
    }
}
