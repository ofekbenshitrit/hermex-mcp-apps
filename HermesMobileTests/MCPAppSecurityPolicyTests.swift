import XCTest
@testable import HermesMobile

final class MCPAppSecurityPolicyTests: XCTestCase {
    func testCSPKeepsOnlyWellFormedOriginsFromServerDomains() {
        let csp = MCPAppSecurityPolicy.contentSecurityPolicy(for: MCPAppCSPDomains(
            connectDomains: [
                "https://api.example.com",
                "https://evil.example.com; script-src *",
                "http://plain.example.com",
                "https://example.com/path?query=1"
            ]
        ))

        XCTAssertTrue(csp.contains("connect-src 'self' https://api.example.com;"))
        XCTAssertFalse(csp.contains("evil.example.com"))
        XCTAssertFalse(csp.contains("plain.example.com"))
        XCTAssertFalse(csp.contains("script-src *"))
    }

    func testCSPWithoutMetadataDeniesFramesAndExternalResources() {
        let csp = MCPAppSecurityPolicy.contentSecurityPolicy(for: nil)

        XCTAssertTrue(csp.hasPrefix("default-src 'none'"))
        XCTAssertTrue(csp.contains("frame-src 'none'"))
        XCTAssertTrue(csp.contains("base-uri 'self'"))
        XCTAssertTrue(csp.contains("connect-src 'self';"))
    }

    func testCSPAcceptsWildcardResourceDomains() {
        let csp = MCPAppSecurityPolicy.contentSecurityPolicy(for: MCPAppCSPDomains(
            resourceDomains: ["https://*.cdn.example.com"]
        ))

        XCTAssertTrue(csp.contains("img-src 'self' data: blob: https://*.cdn.example.com;"))
    }

    func testCSPAllowsInlineEvaluatedScriptAndBlobWorkers() {
        let csp = MCPAppSecurityPolicy.contentSecurityPolicy(for: nil)

        XCTAssertTrue(csp.contains("script-src 'self' 'unsafe-inline' 'unsafe-eval' blob:;"))
        XCTAssertTrue(csp.contains("worker-src 'self' blob:;"))
    }

    func testAllowAttributeListsOnlyRequestedPermissions() {
        let attribute = MCPAppSecurityPolicy.permissionsAllowAttribute(MCPAppPermissions(
            camera: false, microphone: true, geolocation: false, clipboardWrite: true
        ))

        XCTAssertEqual(attribute, "microphone clipboard-write")
    }

    func testResourceMIMETypeMustBeMCPAppHTML() {
        XCTAssertTrue(MCPAppSecurityPolicy.acceptsResourceMIMEType("text/html;profile=mcp-app"))
        XCTAssertTrue(MCPAppSecurityPolicy.acceptsResourceMIMEType("text/html; profile=mcp-app"))
        XCTAssertFalse(MCPAppSecurityPolicy.acceptsResourceMIMEType("text/html"))
    }

    func testAppMayCallOnlyAppVisibleToolsOnTheSameServer() {
        let appTool = MCPAppToolMeta(resourceURI: nil, visibility: [.app])
        let modelOnlyTool = MCPAppToolMeta(resourceURI: nil, visibility: [.model])

        XCTAssertTrue(MCPAppSecurityPolicy.mayAppCallTool(appTool, toolServerID: "server-a", appServerID: "server-a"))
        XCTAssertFalse(MCPAppSecurityPolicy.mayAppCallTool(appTool, toolServerID: "server-b", appServerID: "server-a"))
        XCTAssertFalse(MCPAppSecurityPolicy.mayAppCallTool(modelOnlyTool, toolServerID: "server-a", appServerID: "server-a"))
    }
}
