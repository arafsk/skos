import SwiftUI
import Virtualization
import SkosCore

struct VMView: NSViewRepresentable {
    let machine: VZVirtualMachine?

    func makeNSView(context: Context) -> VZVirtualMachineView {
        let view = VZVirtualMachineView()
        view.capturesSystemKeys = true
        if #available(macOS 14.0, *) { view.automaticallyReconfiguresDisplay = true }
        return view
    }
    func updateNSView(_ view: VZVirtualMachineView, context: Context) {
        view.virtualMachine = machine
    }
}

struct ContentView: View {
    @StateObject private var vm = VMController()
    // TODO (Phase 4): replace with the real first-run flow (download + choose image).
    private let imageID = "ubuntu-24.04-arm64-desktop"
    private let profileName = "default"

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(vm.statusText).font(.callout)
                Spacer()
                Button("Start") { vm.start(imageID: imageID, profile: profileName) }
                    .disabled(vm.isRunning)
                Button("Stop") { vm.requestStop() }
                    .disabled(!vm.isRunning)
            }
            .padding(8)
            Divider()
            VMView(machine: vm.machine)
        }
    }
}
