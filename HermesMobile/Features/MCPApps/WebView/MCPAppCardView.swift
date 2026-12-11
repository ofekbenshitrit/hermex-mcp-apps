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

    var body: some View {
        if let backend {
            ForEach(MCPAppAttachmentReader.attachments(in: toolCalls)) { attachment in
                MCPAppCardView(backend: backend, attachment: attachment)
            }
        }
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
