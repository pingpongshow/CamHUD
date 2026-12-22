# RideGauge

Puts the GPS speed recorded inside GoPro clips onto the video as a live gauge. For macOS 14 or later.

**Early stage.** It reads GoPro data, exports it as CSV and draws one speed gauge from the command line. It has been tested with generated clips, not yet with real camera footage.

## Build

```bash
swift build -c release
```

## Use

```bash
.build/release/ridegauge info clip.mp4
.build/release/ridegauge csv clip.mp4 -o data
.build/release/ridegauge burn clip.mp4 result.mp4 --unit mph
```

Run `ridegauge help` for all options. No clip to hand? `ridegauge demo test.mp4` makes one with known speeds.

## Layout

| Module | Purpose |
|---|---|
| `TelemetryKit` | Reads files into timed data streams |
| `GaugeKit` | Draws gauges |
| `RenderKit` | Combines video and gauges, and exports |
| `TelemetryFixtures` | Generates test clips |

## Tests

```bash
swift test
```

Licence: MIT. Not affiliated with GoPro.
