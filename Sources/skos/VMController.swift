import Foundation
import Virtualization
import SkosCore

/// DRAFT: builds and runs the VM. Never compiled. Verify every API name against Apple's docs.
/// Disk order matters: first disk = base image (read-only), second = overlay (read-write).
@MainActor
final class VMController: NSObject, ObservableObject, VZVirtualMachineDelegate {
    @Published var machine: VZVirtualMachine?
    @Published var statusText = "Stopped"
    @Published var isRunning = false

    func start(imageID: String, profile: String) {
        do {
            let base = SkosPaths.baseImage(id: imageID)
            guard FileManager.default.fileExists(atPath: base.path) else {
                statusText = "Base image not found. Run the first-run download (Phase 4)."
                return
            }
            let template = SkosPaths.baseDir(id: imageID).appendingPathComponent("overlay-template.img")
            let paths = try ProfileManager.ensureProfile(name: profile, template: template)
            let config = try makeConfiguration(base: base, overlay: paths.overlay, efiVars: paths.efiVars)
            try config.validate()

            let vm = VZVirtualMachine(configuration: config)
            vm.delegate = self
            machine = vm
            statusText = "Starting…"
            vm.start { [weak self] result in
                Task { @MainActor in
                    switch result {
                    case .success: self?.isRunning = true; self?.statusText = "Running"
                    case .failure(let e): self?.statusText = "Could not start: \(e.localizedDescription)"
                    }
                }
            }
        } catch {
            statusText = "Error: \(error.localizedDescription)"
        }
    }

    func requestStop() {
        // Polite shutdown request to the guest; add "Force stop" (vm.stop) in Phase 5.
        try? machine?.requestStop()
    }

    private func makeConfiguration(base: URL, overlay: URL, efiVars: URL) throws -> VZVirtualMachineConfiguration {
        let c = VZVirtualMachineConfiguration()

        // CPU and memory: half the Mac, clamped to what Apple allows.
        let cores = ProcessInfo.processInfo.processorCount
        c.cpuCount = min(max(cores / 2, VZVirtualMachineConfiguration.minimumAllowedCPUCount),
                         VZVirtualMachineConfiguration.maximumAllowedCPUCount)
        let mib: UInt64 = 1024 * 1024
        let wanted = max(ProcessInfo.processInfo.physicalMemory / 3, 4 * 1024 * 1024 * 1024)
        // Virtualization.framework requires memorySize to be a multiple of 1 MiB.
        let aligned = (wanted / mib) * mib
        c.memorySize = min(max(aligned, VZVirtualMachineConfiguration.minimumAllowedMemorySize),
                           VZVirtualMachineConfiguration.maximumAllowedMemorySize)

        // Boot: UEFI
        c.platform = VZGenericPlatformConfiguration()
        let boot = VZEFIBootLoader()
        if FileManager.default.fileExists(atPath: efiVars.path) {
            boot.variableStore = VZEFIVariableStore(url: efiVars)
        } else {
            boot.variableStore = try VZEFIVariableStore(creatingVariableStoreAt: efiVars)
        }
        c.bootLoader = boot

        // Disks: base READ-ONLY, then overlay READ-WRITE.
        let baseAtt = try VZDiskImageStorageDeviceAttachment(url: base, readOnly: true)
        let overlayAtt = try VZDiskImageStorageDeviceAttachment(url: overlay, readOnly: false)
        c.storageDevices = [VZVirtioBlockDeviceConfiguration(attachment: baseAtt),
                            VZVirtioBlockDeviceConfiguration(attachment: overlayAtt)]

        // Network (NAT)
        let net = VZVirtioNetworkDeviceConfiguration()
        net.attachment = VZNATNetworkDeviceAttachment()
        c.networkDevices = [net]

        // Display
        let gpu = VZVirtioGraphicsDeviceConfiguration()
        gpu.scanouts = [VZVirtioGraphicsScanoutConfiguration(widthInPixels: 1920, heightInPixels: 1200)]
        c.graphicsDevices = [gpu]

        // Keyboard and mouse
        c.keyboards = [VZUSBKeyboardConfiguration()]
        c.pointingDevices = [VZUSBScreenCoordinatePointingDeviceConfiguration()]

        // Sound (output only; input needs microphone permission)
        let sound = VZVirtioSoundDeviceConfiguration()
        let out = VZVirtioSoundDeviceOutputStreamConfiguration()
        out.sink = VZHostAudioOutputStreamSink()
        sound.streams = [out]
        c.audioDevices = [sound]

        // Housekeeping devices
        c.entropyDevices = [VZVirtioEntropyDeviceConfiguration()]
        c.memoryBalloonDevices = [VZVirtioTraditionalMemoryBalloonDeviceConfiguration()]

        // Clipboard sharing through the SPICE agent (guest needs spice-vdagent)
        let spice = VZVirtioConsoleDeviceConfiguration()
        let port = VZVirtioConsolePortConfiguration()
        port.name = VZSpiceAgentPortAttachment.spiceAgentPortName
        port.attachment = VZSpiceAgentPortAttachment()
        spice.ports[0] = port
        c.consoleDevices = [spice]

        // Shared folder (virtiofs tag "macshare"); TODO Phase 5: let the user choose the folder.
        let shareDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("skos Shared")
        try? FileManager.default.createDirectory(at: shareDir, withIntermediateDirectories: true)
        let fs = VZVirtioFileSystemDeviceConfiguration(tag: "macshare")
        fs.share = VZSingleDirectoryShare(directory: VZSharedDirectory(url: shareDir, readOnly: false))
        c.directorySharingDevices = [fs]

        return c
    }

    // MARK: VZVirtualMachineDelegate
    nonisolated func guestDidStop(_ virtualMachine: VZVirtualMachine) {
        Task { @MainActor in self.isRunning = false; self.statusText = "Stopped" }
    }
    nonisolated func virtualMachine(_ virtualMachine: VZVirtualMachine, didStopWithError error: Error) {
        Task { @MainActor in self.isRunning = false; self.statusText = "Stopped with error: \(error.localizedDescription)" }
    }
}
