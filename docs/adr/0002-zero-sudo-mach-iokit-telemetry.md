# Zero-Sudo Native Mach and IOKit Telemetry

Status: accepted

GlassPulse collects CPU, Memory, GPU, and Power & Temps telemetry directly through Mach (`host_processor_info`, `host_statistics64`) and IOKit (`IOAccelerator`, `AppleSmartBattery`, plus `ProcessInfo.thermalState`) rather than invoking `powermetrics`. Reading `powermetrics` requires root privileges (`sudo`), which would break instant launch and background menu-bar ergonomics.

## Consequences

- The app launches immediately with no password prompts or privileged helper daemons.
- Temperature reflects the battery/chassis sensor (`AppleSmartBattery.Temperature`) paired with macOS thermal state rather than privileged per-core SMC/die readings.
