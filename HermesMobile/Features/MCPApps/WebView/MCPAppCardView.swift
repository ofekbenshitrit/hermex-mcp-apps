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
    var rowCount: Int = 0

    @Environment(\.mcpAppBackend) private var backend
    @State private var attachments: [MCPAppAttachment] = []
    @State private var notes: [String] = []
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
            if attachments.isEmpty, let line = diagnosticLine {
                Text(line)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: Self.loadID(backend: resolved, toolCalls: toolCalls)) {
            didResolve = false
            if resolved == nil {
                HermesConnectionLog.logger.error("mcp apps card list missing backend")
            }
            let outcome = await Self.resolve(toolCalls, backend: resolved)
            attachments = outcome.attachments
            notes = outcome.notes
            didResolve = true
        }
    }

    private var diagnosticLine: String? {
        if !notes.isEmpty {
            return "mcp apps: rows=\(toolCalls.count) found=0\n" + notes.joined(separator: "\n")
        }
        if toolCalls.isEmpty, rowCount > 0 {
            return "mcp apps: rows=0 drawn=\(rowCount)"
        }
        return nil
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
    ) async -> (attachments: [MCPAppAttachment], notes: [String]) {
        var found: [MCPAppAttachment] = []
        var notes: [String] = []
        for toolCall in toolCalls {
            guard let backend else {
                notes.append("#\(toolCall.name ?? "tool"): no backend")
                continue
            }
            if let attachment = await backend.attachment(matching: toolCall) {
                found.append(attachment)
                continue
            }
            let note = await backend.diagnosis(for: toolCall)
            if !note.isEmpty {
                notes.append(note)
            }
        }
        return (found, notes)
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
            if let session, !session.hostNote.isEmpty || !session.consoleLines.isEmpty {
                Text([session.hostNote, session.consoleLines.suffix(24).joined(separator: "\n")]
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n"))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
