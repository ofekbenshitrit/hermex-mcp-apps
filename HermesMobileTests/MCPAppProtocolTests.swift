import XCTest
@testable import HermesMobile

final class MCPAppProtocolTests: XCTestCase {
    func testResourceURIAcceptsOnlyUIScheme() {
        XCTAssertNotNil(MCPAppResourceURI("ui://weather-server/dashboard"))
        XCTAssertNil(MCPAppResourceURI("https://weather-server/dashboard"))
        XCTAssertNil(MCPAppResourceURI("ui://"))
    }

    func testToolMetaDefaultsToModelAndAppVisibility() throws {
        let meta = try JSONDecoder().decode(MCPAppToolMeta.self, from: Data(#"{"resourceUri":"ui://a/b"}"#.utf8))

        XCTAssertEqual(meta.resourceURI, MCPAppResourceURI("ui://a/b"))
        XCTAssertTrue(meta.allows(.model))
        XCTAssertTrue(meta.allows(.app))
    }

    func testToolMetaDropsUnknownVisibilityValues() throws {
        let meta = try JSONDecoder().decode(
            MCPAppToolMeta.self,
            from: Data(#"{"resourceUri":"ui://a/b","visibility":["app","bogus"]}"#.utf8)
        )

        XCTAssertFalse(meta.allows(.model))
        XCTAssertTrue(meta.allows(.app))
    }

    func testPermissionKeysArePresenceFlags() throws {
        let permissions = try JSONDecoder().decode(MCPAppPermissions.self, from: Data(#"{"microphone":{}}"#.utf8))

        XCTAssertTrue(permissions.microphone)
        XCTAssertFalse(permissions.camera)
    }

    func testResourceMetaIgnoresMalformedFieldsAndKeepsCSP() throws {
        let meta = try JSONDecoder().decode(
            MCPAppResourceMeta.self,
            from: Data(#"{"csp":{"connectDomains":["https://api.example.com"]},"prefersBorder":"yes"}"#.utf8)
        )

        XCTAssertEqual(meta.csp?.connectDomains, ["https://api.example.com"])
        XCTAssertNil(meta.prefersBorder)
    }

    func testParseClassifiesRequestNotificationAndResponse() throws {
        let request = try MCPAppJSONRPC.parse(Data(#"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"add"}}"#.utf8))
        let notification = try MCPAppJSONRPC.parse(Data(#"{"jsonrpc":"2.0","method":"ui/notifications/initialized"}"#.utf8))
        let response = try MCPAppJSONRPC.parse(Data(#"{"jsonrpc":"2.0","id":"abc","result":null}"#.utf8))

        XCTAssertEqual(request, .request(id: .number(7), method: "tools/call", params: .object(["name": .string("add")])))
        XCTAssertEqual(notification, .notification(method: "ui/notifications/initialized", params: nil))
        XCTAssertEqual(response, .response(id: .string("abc")))
    }

    func testParseRejectsMalformedEnvelopes() {
        XCTAssertThrowsError(try MCPAppJSONRPC.parse(Data(#"{"jsonrpc":"1.0","id":1,"method":"ping"}"#.utf8)))
        XCTAssertThrowsError(try MCPAppJSONRPC.parse(Data(#"{"jsonrpc":"2.0","id":{},"method":"ping"}"#.utf8)))
        XCTAssertThrowsError(try MCPAppJSONRPC.parse(Data(#"{"jsonrpc":"2.0"}"#.utf8)))
    }

    func testErrorResponseKeepsRequestID() throws {
        let data = MCPAppJSONRPC.error(id: .number(9), code: .methodNotFound, message: "Unknown method")

        XCTAssertEqual(try MCPAppJSONRPC.parse(data), .response(id: .number(9)))
    }

    func testToolCallParamsDecodeFromInboundParams() throws {
        let params = try XCTUnwrap(MCPAppJSONRPC.decodeParams(
            MCPAppToolCallParams.self,
            from: .object(["name": .string("add"), "arguments": .object(["a": .number(1)])])
        ))

        XCTAssertEqual(params.name, "add")
        XCTAssertEqual(params.arguments, .object(["a": .number(1)]))
    }
}
