import Combine
import Foundation

public enum FoVStatus: Equatable, Sendable {
    case connecting
    case disconnected
    case connected
    case applying(BrioFoV)
    case failed(String)

    public var message: String {
        switch self {
        case .connecting:
            "Looking for camera…"
        case .disconnected:
            "Connect one supported BRIO."
        case .connected:
            "Connected"
        case let .applying(fov):
            "Applying \(fov.label)…"
        case let .failed(message):
            message
        }
    }
}

@MainActor
public final class FoVController: ObservableObject {
    @Published public private(set) var device: USBDeviceIdentity?
    @Published public private(set) var selectedFoV: BrioFoV?
    @Published public private(set) var status: FoVStatus = .connecting

    public var controlsEnabled: Bool {
        device != nil && status == .connected
    }

    private let transport: any FoVTransport
    private let pollingInterval: Duration
    private var monitoringTask: Task<Void, Never>?
    private var isApplying = false

    public init(
        transport: any FoVTransport,
        pollingInterval: Duration = .seconds(1)
    ) {
        self.transport = transport
        self.pollingInterval = pollingInterval
    }

    public func startMonitoring() {
        guard monitoringTask == nil else { return }
        monitoringTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                guard let self else { return }
                try? await Task.sleep(for: self.pollingInterval)
            }
        }
    }

    public func stopMonitoring() {
        monitoringTask?.cancel()
        monitoringTask = nil
    }

    public func refresh() async {
        guard !isApplying else { return }
        if device == nil { status = .connecting }

        do {
            let discoveredDevice = try await transport.connectedDevice()
            let current = try await transport.readFoV()
            device = discoveredDevice
            selectedFoV = current
            status = .connected
        } catch {
            present(error)
        }
    }

    public func apply(_ fov: BrioFoV) async {
        guard controlsEnabled, fov != selectedFoV else { return }
        isApplying = true
        status = .applying(fov)
        defer { isApplying = false }

        do {
            try await transport.setFoV(fov)
            let verified = try await transport.readFoV()
            guard verified == fov else {
                throw FoVControlError.verificationFailed(expected: fov, actual: verified)
            }
            selectedFoV = verified
            status = .connected
        } catch {
            present(error, retainDevice: true)
        }
    }

    private func present(_ error: Error, retainDevice: Bool = false) {
        if case FoVControlError.noDevice = error {
            device = nil
            selectedFoV = nil
            status = .disconnected
            return
        }

        if !retainDevice {
            device = nil
            selectedFoV = nil
        }
        status = .failed(error.localizedDescription)
    }
}
