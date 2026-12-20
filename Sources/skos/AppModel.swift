import Foundation
import AppKit
import Combine
import SkosCore

@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case checking
        case welcome
        case downloading(InstallProgress)
        case ready
        case starting
        case running
        case error(String)
    }

    @Published var phase: Phase = .checking
    @Published var manifest: BaseImageManifest?
    @Published var confirmReset = false
    let vm = VMController()

    private let profileName = "default"
    private var cancellables = Set<AnyCancellable>()
    private var didBootstrap = false

    init() {
        vm.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        .store(in: &cancellables)

        vm.onStarted = { [weak self] in
            self?.phase = .running
        }
        vm.onStopped = { [weak self] error in
            guard let self else { return }
            if let error {
                self.phase = .error(error)
            } else if self.phase == .running || self.phase == .starting {
                self.phase = .ready
            }
        }
    }

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        if let installed = InstalledImage.find() {
            manifest = installed.manifest
            phase = .ready
        } else {
            phase = .welcome
        }
    }

    func getUbuntu() async {
        phase = .checking
        do {
            let (_, m) = try await Downloader.latestManifest()
            manifest = m
            phase = .downloading(InstallProgress(stage: .fetchingManifest,
                                                 message: "Preparing the download",
                                                 fraction: 0))
            try await Installer.install(manifest: m) { [weak self] progress in
                Task { @MainActor in
                    guard let self else { return }
                    if case .downloading = self.phase {
                        self.phase = .downloading(progress)
                    }
                }
            }
            startVM()
        } catch {
            phase = .error(Self.friendlyMessage(for: error))
        }
    }

    func startVM() {
        guard let m = manifest else {
            phase = .welcome
            return
        }
        phase = .starting
        do {
            try vm.start(imageID: m.id, profile: profileName)
        } catch {
            phase = .error(Self.friendlyMessage(for: error))
        }
    }

    func stopVM() {
        vm.requestStop()
    }

    func forceStopVM() {
        vm.forceStop {}
    }

    func resetSystem() {
        vm.forceStop { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                do {
                    try ProfileManager.resetOverlay(name: self.profileName)
                    if self.manifest != nil {
                        self.phase = .ready
                    }
                } catch {
                    self.phase = .error(Self.friendlyMessage(for: error))
                }
            }
        }
    }

    func openSharedFolder() {
        let dir = SkosPaths.sharedFolder
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    func retry() {
        Task {
            if let installed = InstalledImage.find() {
                manifest = installed.manifest
                startVM()
            } else {
                await getUbuntu()
            }
        }
    }

    static func friendlyMessage(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "There is no internet connection. Check your Wi-Fi and try again."
            case .timedOut:
                return "The download took too long to respond. Check your internet connection and try again."
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "Could not reach GitHub. Check your internet connection and try again."
            case .cancelled:
                return "The download was cancelled."
            default:
                return "Network problem: \(urlError.localizedDescription)"
            }
        }
        if let localized = error as? LocalizedError, let message = localized.errorDescription {
            return message
        }
        return error.localizedDescription
    }
}
