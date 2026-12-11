import Foundation

enum MCPAppMethod: String, Sendable, CaseIterable {
    case uiInitialize = "ui/initialize"
    case uiInitialized = "ui/notifications/initialized"
    case uiSizeChanged = "ui/notifications/size-changed"
    case uiOpenLink = "ui/open-link"
    case uiMessage = "ui/message"
    case uiRequestDisplayMode = "ui/request-display-mode"
    case uiUpdateModelContext = "ui/update-model-context"
    case uiToolInput = "ui/notifications/tool-input"
    case uiToolInputPartial = "ui/notifications/tool-input-partial"
    case uiToolResult = "ui/notifications/tool-result"
    case uiToolCancelled = "ui/notifications/tool-cancelled"
    case uiHostContextChanged = "ui/notifications/host-context-changed"
    case uiResourceTeardown = "ui/resource-teardown"
    case toolsCall = "tools/call"
    case resourcesRead = "resources/read"
    case notificationsMessage = "notifications/message"
    case ping
}

enum MCPAppJSONRPCID: Hashable, Codable, Sendable {
    case string(String)
    case number(Int)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            self = .number(number)
        } else {
            self = .string(try container.decode(String.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value): try container.encode(value)
        case let .number(value): try container.encode(value)
        }
    }

    var jsonValue: JSONValue {
        switch self {
        case let .string(value): .string(value)
        case let .number(value): .number(Double(value))
        }
    }
}

enum MCPAppRPCErrorCode: Int, Sendable {
    case parseError = -32700
    case invalidRequest = -32600
    case methodNotFound = -32601
    case invalidParams = -32602
    case denied = -32000
}

enum MCPAppInboundMessage: Equatable, Sendable {
    case request(id: MCPAppJSONRPCID, method: String, params: JSONValue?)
    case notification(method: String, params: JSONValue?)
    case response(id: MCPAppJSONRPCID)
}

enum MCPAppJSONRPCError: Error, Equatable {
    case malformed
}

enum MCPAppJSONRPC {
    private struct Envelope: Decodable {
        let jsonrpc: String?
        let id: MCPAppJSONRPCID?
        let method: String?
        let params: JSONValue?
        let hasResultOrError: Bool

        private enum CodingKeys: String, CodingKey {
            case jsonrpc, id, method, params, result, error
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            jsonrpc = try container.decodeIfPresent(String.self, forKey: .jsonrpc)
            id = try container.decodeIfPresent(MCPAppJSONRPCID.self, forKey: .id)
            method = try container.decodeIfPresent(String.self, forKey: .method)
            params = try container.decodeIfPresent(JSONValue.self, forKey: .params)
            hasResultOrError = container.contains(.result) || container.contains(.error)
        }
    }

    static func parse(_ data: Data) throws -> MCPAppInboundMessage {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.jsonrpc == "2.0"
        else { throw MCPAppJSONRPCError.malformed }

        switch (envelope.id, envelope.method) {
        case let (id?, method?):
            return .request(id: id, method: method, params: envelope.params)
        case let (nil, method?):
            return .notification(method: method, params: envelope.params)
        case let (id?, nil) where envelope.hasResultOrError:
            return .response(id: id)
        default:
            throw MCPAppJSONRPCError.malformed
        }
    }

    static func result(id: MCPAppJSONRPCID, value: JSONValue) -> Data {
        encode([
            "jsonrpc": .string("2.0"),
            "id": id.jsonValue,
            "result": value
        ])
    }

    static func error(id: MCPAppJSONRPCID?, code: MCPAppRPCErrorCode, message: String) -> Data {
        encode([
            "jsonrpc": .string("2.0"),
            "id": id?.jsonValue ?? .null,
            "error": .object([
                "code": .number(Double(code.rawValue)),
                "message": .string(message)
            ])
        ])
    }

    static func notification(_ method: MCPAppMethod, params: JSONValue? = nil) -> Data {
        var object: [String: JSONValue] = [
            "jsonrpc": .string("2.0"),
            "method": .string(method.rawValue)
        ]
        if let params { object["params"] = params }
        return encode(object)
    }

    static func decodeParams<Params: Decodable>(_ type: Params.Type, from params: JSONValue?) -> Params? {
        guard let params, let data = try? JSONEncoder().encode(params) else { return nil }
        return try? JSONDecoder().decode(Params.self, from: data)
    }

    private static func encode(_ object: [String: JSONValue]) -> Data {
        (try? JSONEncoder().encode(JSONValue.object(object))) ?? Data()
    }
}

struct MCPAppToolCallParams: Decodable, Equatable, Sendable {
    let name: String
    let arguments: JSONValue?
}
