import XCTest
@testable import HermesMobile

@MainActor
final class HermesMCPAppBackendTests: XCTestCase {
    func testPrefixedNameWinsWhenTwoServersShareATool() {
        let tools = [
            HermesMCPAppTool(server: "mail", name: "increment", description: nil, readOnly: false, resourceUri: "ui://counter/app"),
            HermesMCPAppTool(server: "docs", name: "increment", description: nil, readOnly: true, resourceUri: "ui://docs/app")
        ]
        XCTAssertEqual(HermesMCPAppTool.match("mcp__mail__increment", in: tools)?.resourceUri, "ui://counter/app")
        XCTAssertNil(HermesMCPAppTool.match("increment", in: tools))
    }

    func testWireNameMatchesHyphenatedMCPToolNames() {
        let tools = [
            HermesMCPAppTool(server: "map", name: "show-map", description: nil, readOnly: nil, resourceUri: "ui://cesium-map/mcp-app.html")
        ]
        XCTAssertEqual(HermesMCPAppTool.match("mcp__map__show_map", in: tools)?.resourceUri, "ui://cesium-map/mcp-app.html")
    }

    func testBridgeToolCallUsesTheNestedWireName() async {
        let backend = HermesMCPAppBackend(base: URL(string: "https://hermes.example")!) { _ in
            let body = Data(#"{"tools":[{"server":"map","name":"show-map","resourceUri":"ui://cesium-map/mcp-app.html"}]}"#.utf8)
            return (body, 200)
        }
        let call = ToolCall(
            name: "Map · show map",
            preview: "globe",
            args: [
                "calls": .array([
                    .object([
                        "name": .string("mcp__map__show_map"),
                        "arguments": .object(["west": .number(34.2675), "label": .string("ישראל")])
                    ])
                ])
            ],
            isCompleted: true
        )
        let attachment = await backend.attachment(matching: call)
        XCTAssertEqual(attachment?.resourceURI.rawValue, "ui://cesium-map/mcp-app.html")
        XCTAssertEqual(attachment?.toolArguments, .object(["west": .number(34.2675), "label": .string("ישראל")]))
    }

    func testAttachmentUsesTheCatalogWhenThePreviewHasNoUIMeta() async {
        let backend = HermesMCPAppBackend(base: URL(string: "https://hermes.example")!) { request in
            XCTAssertEqual(request.url?.path, "/api/plugins/hermex-mcp-apps/apps")
            let body = Data(#"{"tools":[{"server":"mail","name":"increment","resourceUri":"ui://counter/app"}]}"#.utf8)
            return (body, 200)
        }
        let call = ToolCall(name: "mcp__mail__increment", preview: "count is 1", args: ["by": .number(1)], isCompleted: true)
        let attachment = await backend.attachment(matching: call)
        XCTAssertEqual(attachment?.resourceURI.rawValue, "ui://counter/app")
        XCTAssertEqual(attachment?.toolArguments, .object(["by": .number(1)]))
    }

    func testMissingPluginYieldsNoAttachment() async {
        let backend = HermesMCPAppBackend(base: URL(string: "https://hermes.example")!) { _ in
            (Data(#"{}"#.utf8), 404)
        }
        let call = ToolCall(name: "increment", preview: "hello", args: nil, isCompleted: true)
        let attachment = await backend.attachment(matching: call)
        XCTAssertNil(attachment)
    }

    func testEmptyCatalogIsNotSticky() async {
        var calls = 0
        let backend = HermesMCPAppBackend(base: URL(string: "https://hermes.example")!) { _ in
            calls += 1
            if calls == 1 {
                return (Data(#"{"tools":[]}"#.utf8), 200)
            }
            let body = Data(#"{"tools":[{"server":"map","name":"show-map","resourceUri":"ui://cesium-map/mcp-app.html"}]}"#.utf8)
            return (body, 200)
        }
        let call = ToolCall(name: "mcp__map__show_map", preview: "globe", args: nil, isCompleted: true)
        let missed = await backend.attachment(matching: call)
        XCTAssertNil(missed)
        let attachment = await backend.attachment(matching: call)
        XCTAssertEqual(attachment?.resourceURI.rawValue, "ui://cesium-map/mcp-app.html")
        XCTAssertEqual(calls, 2)
    }

    func testDiagnosisNamesTheWireCallItSaw() async {
        let backend = HermesMCPAppBackend(base: URL(string: "https://hermes.example")!) { _ in
            let body = Data(#"{"tools":[{"server":"map","name":"show-map","resourceUri":"ui://cesium-map/mcp-app.html"}]}"#.utf8)
            return (body, 200)
        }
        let call = ToolCall(
            name: "Map · show map",
            preview: nil,
            args: ["calls": .array([.object(["name": .string("mcp__map__show_map"), "arguments": .object([:])])])],
            isCompleted: true
        )
        let note = await backend.diagnosis(for: call)
        XCTAssertTrue(note.contains("catalog=1"))
        XCTAssertTrue(note.contains("calls=mcp__map__show_map"))
        XCTAssertTrue(note.contains("match=map:show-map"))
    }

    func testReadAndCallUseTheMatchedServer() async throws {
        let backend = HermesMCPAppBackend(base: URL(string: "https://hermes.example")!) { request in
            if request.httpMethod == "GET" {
                let body = Data(#"{"tools":[{"server":"mail","name":"increment","resourceUri":"ui://counter/app"}]}"#.utf8)
                return (body, 200)
            }
            if request.url?.path.hasSuffix("/resources/read") == true {
                let body = Data(#"{"contents":[{"mimeType":"text/html;profile=mcp-app","text":"<p>count</p>"}],"meta":{"ui":{"csp":{"connectDomains":["https://cdn.example"]}}}}"#.utf8)
                return (body, 200)
            }
            let body = Data(#"{"ok":true,"result":"count is 1","structuredContent":{"count":1}}"#.utf8)
            return (body, 200)
        }
        let resource = try await backend.readResource(MCPAppResourceURI("ui://counter/app")!)
        XCTAssertEqual(resource.html, "<p>count</p>")
        XCTAssertEqual(resource.mimeType, MCPAppProtocol.htmlMIMEType)
        XCTAssertEqual(resource.meta.csp?.connectDomains, ["https://cdn.example"])
        let result = try await backend.callTool(name: "increment", arguments: .object([:]))
        guard case .object(let fields) = result, case .object(let structured) = fields["structuredContent"] else {
            return XCTFail("missing structured content")
        }
        XCTAssertEqual(structured["count"], .number(1))
        let names = await backend.appCallableToolNames()
        XCTAssertEqual(names, ["increment"])
    }
}
