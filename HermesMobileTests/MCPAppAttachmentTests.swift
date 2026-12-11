import XCTest
@testable import HermesMobile

final class MCPAppAttachmentTests: XCTestCase {
    func testToolResultMetaBecomesAnAttachment() {
        let call = ToolCall(
            id: "tool-1",
            name: "show",
            preview: #"{"content":[],"_meta":{"ui":{"resourceUri":"ui://counter/app"}}}"#,
            args: ["seed": .number(1)]
        )
        let attachment = MCPAppAttachmentReader.attachment(in: call)
        XCTAssertEqual(attachment?.id, "tool-1")
        XCTAssertEqual(attachment?.resourceURI.rawValue, "ui://counter/app")
        XCTAssertEqual(attachment?.toolArguments, .object(["seed": .number(1)]))
    }

    func testDeprecatedResourceKeyIsStillRead() {
        let uri = MCPAppAttachmentReader.resourceURI(in: .object([
            "_meta": .object(["ui/resourceUri": .string("ui://legacy/app")])
        ]))
        XCTAssertEqual(uri?.rawValue, "ui://legacy/app")
    }

    func testPlainToolResultStaysAToolRow() {
        let call = ToolCall(id: "tool-2", name: "echo", preview: "hello", args: nil)
        XCTAssertNil(MCPAppAttachmentReader.attachment(in: call))
    }

    func testCardHeightClampsTheViewReport() {
        XCTAssertEqual(MCPAppCardMetrics.height(for: nil), MCPAppCardMetrics.fallbackHeight)
        XCTAssertEqual(MCPAppCardMetrics.height(for: MCPAppContentSize(width: 10, height: 12)), MCPAppCardMetrics.minimumHeight)
        XCTAssertEqual(MCPAppCardMetrics.height(for: MCPAppContentSize(width: 10, height: 900)), MCPAppCardMetrics.maximumHeight)
        XCTAssertEqual(MCPAppCardMetrics.height(for: MCPAppContentSize(width: 10, height: 200)), 200)
    }
}
