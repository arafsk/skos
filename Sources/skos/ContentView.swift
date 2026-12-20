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
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task { await model.bootstrap() }
        .confirmationDialog("Reset system?", isPresented: $model.confirmReset, titleVisibility: .visible) {
            Button("Reset system", role: .destructive) { model.resetSystem() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This erases everything you installed or saved in Ubuntu. The downloaded Ubuntu itself is kept.")
        }
    }

    private var topBar: some View {
        HStack {
            Text(statusLine).font(.callout)
            Spacer()
            if model.phase == .ready {
                Button("Start") { model.startVM() }
            }
            if model.vm.isRunning {
                Button("Stop") { model.stopVM() }
                Button("Force stop") { model.forceStopVM() }
            }
            if model.manifest != nil && (model.phase == .ready || model.phase == .running) {
                Button("Reset system") { model.confirmReset = true }
                Button("Shared folder") { model.openSharedFolder() }
            }
        }
        .padding(8)
    }

    private var statusLine: String {
        switch model.phase {
        case .checking: return "Checking…"
        case .welcome: return "Ubuntu is not installed yet"
        case .downloading(let p): return p.message
        case .ready: return "Ready"
        case .starting: return "Starting your desktop…"
        case .running: return "Running"
        case .error: return "Something went wrong"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .checking:
            VStack(spacing: 12) {
                ProgressView()
                Text("Checking…").font(.title3)
            }
        case .welcome:
            welcomeView
        case .downloading(let progress):
            downloadView(progress)
        case .ready:
            readyView
        case .starting:
            ZStack {
                if let machine = model.vm.machine {
                    VMView(machine: machine)
                }
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Starting your desktop…")
                        .font(.title3)
                        .padding(8)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        case .running:
            if let machine = model.vm.machine {
                VMView(machine: machine)
            } else {
                ProgressView("Starting your desktop…")
            }
        case .error(let message):
            errorView(message)
        }
    }

    private var welcomeView: some View {
        VStack(spacing: 16) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("Ubuntu on your Mac")
                .font(.largeTitle.bold())
            Text("The first time, skos downloads Ubuntu (a few gigabytes).\nAfter that, everything you install and save stays in your own\nprivate disk that grows as you use it.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Get Ubuntu") {
                Task { await model.getUbuntu() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("You need an internet connection for the first download.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(40)
    }

    private func downloadView(_ progress: InstallProgress) -> some View {
        VStack(spacing: 14) {
            Text(progress.message).font(.title2.bold())
            if let fraction = progress.fraction {
                ProgressView(value: fraction)
                    .frame(maxWidth: 420)
                HStack {
                    Text("\(Int((fraction * 100).rounded()))%")
                    if progress.bytesTotal > 0 {
                        Text("(\(ByteCountFormatter.string(fromByteCount: progress.bytesDone, countStyle: .file)) of \(ByteCountFormatter.string(fromByteCount: progress.bytesTotal, countStyle: .file)))")
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .frame(maxWidth: 420)
            }
            Text("Keep this window open. If the download stops, press Retry and it continues where it left off.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
    }

    private var readyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)
            Text("Ubuntu is ready").font(.largeTitle.bold())
            Text("Your changes are saved automatically in a private disk\nthat grows as you use it.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Start Ubuntu") { model.startVM() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(40)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.orange)
            Text("Something went wrong").font(.title.bold())
            Text(message)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
                .foregroundStyle(.secondary)
            Button("Retry") { model.retry() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(40)
    }
}
