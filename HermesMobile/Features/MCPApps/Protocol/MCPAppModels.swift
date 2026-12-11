import Foundation

enum MCPAppProtocol {
    static let extensionID = "io.modelcontextprotocol/ui"
    static let protocolVersion = "2026-01-26"
    static let htmlMIMEType = "text/html;profile=mcp-app"
    static let uriScheme = "ui"
}

struct MCPAppResourceURI: Hashable, Sendable {
    let rawValue: String

    init?(_ rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == MCPAppProtocol.uriScheme,
              let host = components.host, !host.isEmpty
        else { return nil }
        self.rawValue = trimmed
    }
}

enum MCPAppVisibility: String, Codable, Sendable, CaseIterable {
    case model
    case app
}

enum MCPAppDisplayMode: String, Codable, Sendable, CaseIterable {
    case inline
    case fullscreen
    case pip
}

struct MCPAppCSPDomains: Codable, Equatable, Sendable {
    var connectDomains: [String]?
    var resourceDomains: [String]?
    var frameDomains: [String]?
    var baseUriDomains: [String]?
}

struct MCPAppPermissions: Codable, Equatable, Sendable {
    var camera: Bool
    var microphone: Bool
    var geolocation: Bool
    var clipboardWrite: Bool

    static let none = MCPAppPermissions(camera: false, microphone: false, geolocation: false, clipboardWrite: false)

    init(camera: Bool, microphone: Bool, geolocation: Bool, clipboardWrite: Bool) {
        self.camera = camera
        self.microphone = microphone
        self.geolocation = geolocation
        self.clipboardWrite = clipboardWrite
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        camera = container.contains(.camera)
        microphone = container.contains(.microphone)
        geolocation = container.contains(.geolocation)
        clipboardWrite = container.contains(.clipboardWrite)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if camera { try container.encode(EmptyObject(), forKey: .camera) }
        if microphone { try container.encode(EmptyObject(), forKey: .microphone) }
        if geolocation { try container.encode(EmptyObject(), forKey: .geolocation) }
        if clipboardWrite { try container.encode(EmptyObject(), forKey: .clipboardWrite) }
    }

    private enum CodingKeys: String, CodingKey {
        case camera, microphone, geolocation, clipboardWrite
    }

    private struct EmptyObject: Codable {}
}

struct MCPAppResourceMeta: Decodable, Equatable, Sendable {
    var csp: MCPAppCSPDomains?
    var permissions: MCPAppPermissions?
    var prefersBorder: Bool?
    var domain: String?

    init(csp: MCPAppCSPDomains? = nil, permissions: MCPAppPermissions? = nil, prefersBorder: Bool? = nil, domain: String? = nil) {
        self.csp = csp
        self.permissions = permissions
        self.prefersBorder = prefersBorder
        self.domain = domain
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        csp = try? container.decodeIfPresent(MCPAppCSPDomains.self, forKey: .csp)
        permissions = try? container.decodeIfPresent(MCPAppPermissions.self, forKey: .permissions)
        prefersBorder = try? container.decodeIfPresent(Bool.self, forKey: .prefersBorder)
        domain = try? container.decodeIfPresent(String.self, forKey: .domain)
    }

    private enum CodingKeys: String, CodingKey {
        case csp, permissions, prefersBorder, domain
    }
}

struct MCPAppToolMeta: Decodable, Equatable, Sendable {
    var resourceURI: MCPAppResourceURI?
    var visibility: [MCPAppVisibility]

    static let defaultVisibility: [MCPAppVisibility] = [.model, .app]

    init(resourceURI: MCPAppResourceURI?, visibility: [MCPAppVisibility]? = nil) {
        self.resourceURI = resourceURI
        self.visibility = visibility ?? Self.defaultVisibility
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawURI = try? container.decodeIfPresent(String.self, forKey: .resourceUri)
        resourceURI = rawURI.flatMap(MCPAppResourceURI.init)
        let rawVisibility = try? container.decodeIfPresent([String].self, forKey: .visibility)
        visibility = rawVisibility.map { $0.compactMap(MCPAppVisibility.init(rawValue:)) } ?? Self.defaultVisibility
    }

    func allows(_ audience: MCPAppVisibility) -> Bool {
        visibility.contains(audience)
    }

    private enum CodingKeys: String, CodingKey {
        case resourceUri, visibility
    }
}

struct MCPAppUIResource: Equatable, Sendable {
    let uri: MCPAppResourceURI
    let mimeType: String
    let html: String
    let meta: MCPAppResourceMeta
}
