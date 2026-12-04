# 01: SwiftPM Package & Zero-Sudo Telemetry Engine

**What to build:** Initialize the GlassPulse SwiftPM package (`GlassPulseCore` library, `GlassPulse` executable, and `GlassPulseCoreTests` test suite) using the domain vocabulary from `GLOSSARY.md`, and deliver a live, zero-`sudo` telemetry engine that samples CPU, Memory, GPU, and Power & Temps once per second and maintains a 60-sample rolling sparkline history per **Metric Kind**.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] SwiftPM package builds cleanly (`swift build`) and runs tests (`swift test`) on macOS 15 arm64 with zero external dependencies
- [ ] Domain types use `GLOSSARY.md` terms (`MetricKind`, `TelemetrySample`, `CardLayout`, `Spot`, `ScreenPoint`, `Deck`)
- [ ] Live native Mach + IOKit collector reads real CPU utilization (total + user/system + core count), Memory usage (used/total GB + active/wired/compressed + pressure), GPU utilization & GPU memory (`IOAccelerator`), and Power & Temps (battery %, charging/external state, live system Watts, sensor °C, and `ProcessInfo.thermalState`) without `sudo`
- [ ] Rolling history keeps at most 60 recent normalized sparkline values per **Metric Kind** in chronological order
- [ ] TDD tests at the telemetry seam verify CPU tick delta math (first tick, normal load, zero-delta), Memory breakdown & pressure, `IOAccelerator` and `AppleSmartBattery` dictionary parsing (including missing keys), and 60-sample ring-buffer truncation
- [ ] Running a live hardware probe test confirms non-crashing telemetry sampling on the current Apple Silicon Mac
