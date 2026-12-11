import SwiftUI
import WebKit

struct MCPAppView: View {
    @State private var controller: MCPAppWebController
    let resourceURI: String
    let toolArguments: JSONValue?
    let toolResult: JSONValue?

    init(backend: any MCPAppBackend, resourceURI: String, toolArguments: JSONValue?, toolResult: JSONValue?) {
        _controller = State(initialValue: MCPAppWebController(backend: backend))
        self.resourceURI = resourceURI
        self.toolArguments = toolArguments
        self.toolResult = toolResult
    }

    var body: some View {
        MCPAppWebRepresentable(webView: controller.webView)
            .task {
                await controller.load(resourceURI: resourceURI, toolArguments: toolArguments, toolResult: toolResult)
            }
            .onDisappear {
                controller.teardown()
            }
    }
}

private struct MCPAppWebRepresentable: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
