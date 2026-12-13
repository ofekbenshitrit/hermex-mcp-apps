import Foundation

enum MCPAppSecurityPolicy {
    static func acceptsResourceMIMEType(_ mimeType: String) -> Bool {
        normalizedMIMEType(mimeType) == MCPAppProtocol.htmlMIMEType
    }

    static func mayAppCallTool(_ meta: MCPAppToolMeta, toolServerID: String, appServerID: String) -> Bool {
        toolServerID == appServerID && meta.allows(.app)
    }

    static func contentSecurityPolicy(for csp: MCPAppCSPDomains?) -> String {
        let resource = sanitizedOrigins(csp?.resourceDomains)
        let connect = sanitizedOrigins(csp?.connectDomains)
        let frame = sanitizedOrigins(csp?.frameDomains)
        let base = sanitizedOrigins(csp?.baseUriDomains)
        return [
            "default-src 'none'",
            directive("script-src", ["'self'", "'unsafe-inline'", "'unsafe-eval'", "blob:"] + resource),
            directive("style-src", ["'self'", "'unsafe-inline'"] + resource),
            directive("connect-src", ["'self'"] + connect),
            directive("img-src", ["'self'", "data:", "blob:"] + resource),
            directive("font-src", ["'self'"] + resource),
            directive("media-src", ["'self'", "data:", "blob:"] + resource),
            directive("worker-src", ["'self'", "blob:"] + resource),
            directive("frame-src", frame.isEmpty ? ["'none'"] : frame),
            "object-src 'none'",
            directive("base-uri", base.isEmpty ? ["'self'"] : base)
        ].joined(separator: "; ")
    }

    static func permissionsAllowAttribute(_ permissions: MCPAppPermissions?) -> String {
        guard let permissions else { return "" }
        return [
            permissions.camera ? "camera" : nil,
            permissions.microphone ? "microphone" : nil,
            permissions.geolocation ? "geolocation" : nil,
            permissions.clipboardWrite ? "clipboard-write" : nil
        ]
        .compactMap { $0 }
        .joined(separator: " ")
    }

    static func sanitizedOrigins(_ origins: [String]?) -> [String] {
        (origins ?? []).compactMap(sanitizedOrigin)
    }

    static func sanitizedOrigin(_ origin: String) -> String? {
        let trimmed = origin.trimmingCharacters(in: .whitespaces)
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              ["https", "wss"].contains(scheme),
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.path.isEmpty || components.path == "/",
              let host = components.host, isSafeHost(host)
        else { return nil }
        let port = components.port.map { ":\($0)" } ?? ""
        return "\(scheme)://\(host)\(port)"
    }

    private static func directive(_ name: String, _ sources: [String]) -> String {
        ([name] + sources).joined(separator: " ")
    }

    private static func normalizedMIMEType(_ mimeType: String) -> String {
        mimeType.lowercased().filter { !$0.isWhitespace }
    }

    private static func isSafeHost(_ host: String) -> Bool {
        let name = host.hasPrefix("*.") ? String(host.dropFirst(2)) : host
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        return !labels.isEmpty && labels.allSatisfy { label in
            !label.isEmpty && label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }
}
