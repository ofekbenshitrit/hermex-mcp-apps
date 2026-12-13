import SwiftUI

private struct MCPAppBackendKey: EnvironmentKey {
    static let defaultValue: (any MCPAppBackend)? = nil
}

extension EnvironmentValues {
    var mcpAppBackend: (any MCPAppBackend)? {
        get { self[MCPAppBackendKey.self] }
        set { self[MCPAppBackendKey.self] = newValue }
    }
}

struct MCPAppCardList: View {
    let toolCalls: [ToolCall]

    @Environment(\.mcpAppBackend) private var backend
    @State private var attachments: [MCPAppAttachment] = []
    @State private var didResolve = false

    private var resolvedBackend: (any MCPAppBackend)? {
        backend ?? HermesMCPAppBackends.current
    }

    var body: some View {
        let resolved = resolvedBackend
        Group {
            if !didResolve, resolved != nil, !toolCalls.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: MCPAppCardMetrics.fallbackHeight)
            }
            if let resolved {
                ForEach(attachments) { attachment in
                    MCPAppCardView(backend: resolved, attachment: attachment)
                }
            }
        }
        .task(id: Self.loadID(backend: resolved, toolCalls: toolCalls)) {
            didResolve = false
            if resolved == nil {
                HermesConnectionLog.logger.error("mcp apps card list missing backend")
            }
            attachments = await Self.resolve(toolCalls, backend: resolved)
            didResolve = true
        }
    }

    static func toolCalls(
        groups: [ToolCallGroup],
        archived: [TranscriptActivity],
        live: [ToolCall]
    ) -> [ToolCall] {
        var calls = groups.flatMap(\.toolCalls)
        for activity in archived {
            guard case .tools(let group) = activity else { continue }
            calls.append(contentsOf: group.toolCalls)
        }
        calls.append(contentsOf: live)
        var seen = Set<String>()
        return calls.filter { seen.insert($0.id).inserted }
    }

    private static func loadID(backend: (any MCPAppBackend)?, toolCalls: [ToolCall]) -> String {
        let backendID = backend.map { String(UInt(bitPattern: ObjectIdentifier($0))) } ?? "off"
        return backendID + "\u{1f}" + toolCalls.map(\.id).joined(separator: "\u{1f}")
    }

    private static func resolve(
        _ toolCalls: [ToolCall],
        backend: (any MCPAppBackend)?
    ) async -> [MCPAppAttachment] {
        guard let backend else { return [] }
        var found: [MCPAppAttachment] = []
        for toolCall in toolCalls {
            if let attachment = await backend.attachment(matching: toolCall) {
                found.append(attachment)
            }
        }
        return found
    }
}

struct MCPAppCardView: View {
    @State private var controller: MCPAppWebController
    @State private var showsFullscreen = false
    private let attachment: MCPAppAttachment

    init(backend: any MCPAppBackend, attachment: MCPAppAttachment) {
        _controller = State(initialValue: MCPAppWebController(backend: backend))
        self.attachment = attachment
    }

    var body: some View {
        let session = controller.session
        VStack(alignment: .leading, spacing: 8) {
            if session?.state == .failed {
                Text("Unavailable")
                    .font(AppFont.body())
                    .foregroundStyle(.secondary)
            } else if let session, !showsFullscreen {
                MCPAppWebRepresentable(webView: controller.webView)
                    .frame(height: MCPAppCardMetrics.height(for: session.contentSize))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            if session?.state == .ready {
                Button {
                    showsFullscreen = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .accessibilityLabel(Text("Expand"))
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $showsFullscreen, onDismiss: {
            controller.session?.hostDisplayMode(.inline)
        }) {
            MCPAppWebRepresentable(webView: controller.webView)
        }
        .onChange(of: session?.displayMode) { _, mode in
            if mode == .fullscreen {
                showsFullscreen = true
            }
        }
        .task {
            await controller.load(
                resourceURI: attachment.resourceURI.rawValue,
                toolArguments: attachment.toolArguments,
                toolResult: attachment.toolResult
            )
        }
        .onDisappear {
            guard !showsFullscreen else { return }
            controller.teardown()
        }
    }
}
