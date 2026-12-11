#if DEBUG
import SwiftUI

enum MCPAppDemoLaunch {
    static let launchArgument = "-hermexMCPAppCounterDemo"

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    struct Root: View {
        var body: some View {
            NavigationStack {
                MCPAppCardView(backend: MockMCPAppBackend(), attachment: MCPAppDemoLaunch.counter)
                    .navigationTitle("Counter")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private static var counter: MCPAppAttachment {
        MCPAppAttachment(
            id: "demo",
            resourceURI: MCPAppResourceURI(counterURI)!,
            toolArguments: nil,
            toolResult: nil
        )
    }

    private static let counterURI = MockMCPAppBackend.counterURI
}

private struct MCPAppDemoRoot: ViewModifier {
    func body(content: Content) -> some View {
        if MCPAppDemoLaunch.isRequested {
            MCPAppDemoLaunch.Root()
        } else {
            content
        }
    }
}

extension View {
    func mcpAppDemoRoot() -> some View {
        modifier(MCPAppDemoRoot())
    }
}
#endif
