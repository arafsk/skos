import SwiftUI

@main
struct SkosApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("skos") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 960, minHeight: 600)
        }
        .commands {
            CommandMenu("Machine") {
                Button("Start") { model.startVM() }
                Button("Stop") { model.stopVM() }
                Button("Force Stop") { model.forceStopVM() }
                Divider()
                Button("Reset System…") { model.confirmReset = true }
                Button("Open Shared Folder") { model.openSharedFolder() }
            }
        }
    }
}
