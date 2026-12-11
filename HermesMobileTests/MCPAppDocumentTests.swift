import XCTest
@testable import HermesMobile

final class MCPAppDocumentTests: XCTestCase {
    func testPolicyIsInjectedIntoTheHeadBeforeAppContent() throws {
        let document = MCPAppDocument.build(
            html: "<!doctype html><html><head><title>Counter</title></head><body></body></html>",
            contentSecurityPolicy: "default-src 'none'"
        )
        let policy = try XCTUnwrap(document.range(of: "Content-Security-Policy"))
        let title = try XCTUnwrap(document.range(of: "<title>"))
        XCTAssertLessThan(policy.lowerBound, title.lowerBound)
        XCTAssertTrue(document.contains("content=\"default-src 'none'\""))
    }

    func testDocumentWithoutHeadStillCarriesThePolicy() {
        let document = MCPAppDocument.build(html: "<p>hi</p>", contentSecurityPolicy: "default-src 'none'")
        XCTAssertTrue(document.hasPrefix("<meta http-equiv=\"Content-Security-Policy\""))
        XCTAssertTrue(document.hasSuffix("<p>hi</p>"))
    }

    func testPolicyQuotesCannotEscapeTheAttribute() {
        let document = MCPAppDocument.build(html: "<head></head>", contentSecurityPolicy: "img-src \"evil\"")
        XCTAssertFalse(document.contains("img-src \"evil\""))
        XCTAssertTrue(document.contains("img-src &quot;evil&quot;"))
    }
}
