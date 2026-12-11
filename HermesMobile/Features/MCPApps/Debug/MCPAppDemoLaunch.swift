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
                MCPAppView(
                    backend: MockMCPAppBackend(),
                    resourceURI: MockMCPAppBackend.counterURI,
                    toolArguments: nil,
                    toolResult: nil
                )
                .navigationTitle("Counter")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
#endif
