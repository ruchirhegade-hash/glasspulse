import AppKit
import Foundation
import GlassPulseCore

@main
struct GlassPulseMain {
    static func main() {
        if CommandLine.arguments.contains("--smoke-test") {
            runSmokeTest()
            return
        }

        MainActor.assumeIsolated {
            let application = NSApplication.shared
            application.setActivationPolicy(.accessory)

            let delegate = AppDelegate()
            application.delegate = delegate
            application.run()
        }
    }

    /// Headless CLI verification path: collects one live Telemetry Sample and loads the Deck,
    /// prints a concise one-line summary, and exits 0 without starting the AppKit run loop.
    private static func runSmokeTest() {
        let semaphore = DispatchSemaphore(value: 0)

        Task.detached {
            let engine = TelemetryEngine()
            // Warm up CPU tick baseline so the reported sample includes live delta utilization.
            _ = await engine.pollOnce()
            try? await Task.sleep(for: .milliseconds(120))
            let snapshot = await engine.snapshotOnce()

            let deckStore = DeckStore()
            let deck = deckStore.deck
            let visibleCount = deck.cards.values.filter(\.isVisible).count
            let sample = snapshot.sample

            let cpuPct = Int(sample.cpu.totalPercent.rounded())
            let memPct = Int(sample.memory.percent.rounded())
            let gpuText = sample.gpu.isAvailable
                ? "\(Int(sample.gpu.devicePercent.rounded()))%"
                : "N/A"
            let wattsText = sample.power.systemPowerWatts.map { String(format: "%.1fW", $0) } ?? "--W"
            let tempText = sample.power.temperatureCelsius.map { String(format: "%.1f°C", $0) } ?? "--°C"

            print(
                "GlassPulse smoke-test OK — CPU: \(cpuPct)% (\(sample.cpu.coreCount) cores), "
                    + "Memory: \(memPct)% (\(String(format: "%.1f", sample.memory.usedGB))/"
                    + "\(String(format: "%.1f", sample.memory.totalGB)) GB), "
                    + "GPU: \(gpuText), Power: \(wattsText) / \(tempText) (\(sample.power.thermalLevel.label)), "
                    + "Deck: \(visibleCount)/\(MetricKind.allCases.count) Cards visible, \(deck.spots.count) Spots"
            )
            semaphore.signal()
        }

        semaphore.wait()
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: GlassPulseController?
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)

        let controller = GlassPulseController()
        let menuBarController = MenuBarController(controller: controller)
        self.controller = controller
        self.menuBarController = menuBarController

        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
        menuBarController?.teardown()
        menuBarController = nil
        controller = nil
    }
}
