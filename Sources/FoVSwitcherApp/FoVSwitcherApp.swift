import AppKit
import FoVSwitcherCore
import SwiftUI

private final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct FoVSwitcherApplication: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("FoV Switcher") {
            FoVSwitcherView()
        }
        .defaultSize(width: 360, height: 190)
        .windowResizability(.contentSize)
    }
}

private struct FoVSwitcherView: View {
    @StateObject private var controller = FoVController(transport: IOKitFoVTransport())

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Image(systemName: "video.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text(controller.device?.name ?? "Brio 4K Stream")
                        .font(.headline)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 7, height: 7)
                        Text(controller.status.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                Spacer()

                if case .applying = controller.status {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            HStack(spacing: 0) {
                ForEach(BrioFoV.allCases, id: \.self) { fov in
                    Button {
                        Task { await controller.apply(fov) }
                    } label: {
                        Text(fov.label)
                            .fontWeight(controller.selectedFoV == fov ? .semibold : .regular)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(controller.selectedFoV == fov ? Color.white : Color.primary)
                    .background(controller.selectedFoV == fov ? Color.accentColor : Color.clear)
                    .disabled(!controller.controlsEnabled)
                }
            }
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .opacity(controller.controlsEnabled ? 1 : 0.55)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Field of view")
        }
        .padding(22)
        .frame(width: 360)
        .onAppear { controller.startMonitoring() }
        .onDisappear { controller.stopMonitoring() }
    }

    private var statusColor: Color {
        switch controller.status {
        case .connected:
            .green
        case .applying, .connecting:
            .orange
        case .disconnected, .failed:
            .red
        }
    }
}
