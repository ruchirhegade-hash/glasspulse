import Foundation
import GlassPulseCore

@main
struct GlassPulseMain {
    static func main() {
        let provider = LiveTelemetryProvider()
        _ = provider.sample()
        Thread.sleep(forTimeInterval: 0.1)
        let sample = provider.sample()
        let cpuPct = Int(sample.cpu.totalPercent.rounded())
        let memPct = Int(sample.memory.percent.rounded())
        let gpuText = sample.gpu.isAvailable ? "\(Int(sample.gpu.devicePercent.rounded()))%" : "N/A"
        print("GlassPulse telemetry ready — CPU: \(cpuPct)%, Memory: \(memPct)%, GPU: \(gpuText), Thermal: \(sample.power.thermalLevel.label)")
    }
}
