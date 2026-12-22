# Building and changing RideGauge

You need a Mac with macOS 15 or later and Xcode 16 or later. There are no other packages to install.

## Build

```bash
scripts/make-app.sh
```

This makes `build/RideGauge.app`. It's signed for your own Mac only. On another Mac, right-click it and choose Open the first time.

```bash
swift test
```

## Command line

`ridegauge` does the same work without a window. It's also inside the app, at `Contents/Resources/ridegauge-cli`.

```bash
ridegauge info ride.mp4                                  # what's in a file
ridegauge csv ride.mp4 -o data                           # every stream as CSV
ridegauge gpx ride.mp4 ride.gpx                          # the route
ridegauge burn ride.mp4 out.mp4 --preset Cycling --units imperial
ridegauge burn ride.mp4 overlay.mov --format prores4444
ridegauge render my.ridegauge out.mp4                    # a project made in the app
ridegauge picture my.ridegauge frame.png --at 12.5
ridegauge demo test.mp4 --seconds 60                     # a test clip with known speeds
```

## How it's put together

| Module | Job |
|---|---|
| `TelemetryKit` | Reads files into timed streams. Works out missing measurements, laps and sync. |
| `GaugeKit` | Gauge settings and drawing. A gauge depends only on its settings and the time, so the preview and the export always match. |
| `RenderKit` | Projects, layouts, maps and exporting |
| `RideGaugeApp` | The window |
| `ridegauge` | The command line |
| `TelemetryFixtures` | Makes test clips |

### Adding a measurement

Add a line to `Metric.all`. If readers use other names for it, add them to the list in `CSVReader`. If it can be worked out from other data, add that in `DataSet`.

### Adding a style

Add a case to `GaugeStyle`, its size in `GaugeRenderer.design`, and its drawing in `Styles.swift`. The app finds which settings affect it by drawing it, so the settings panel needs no change.

### Adding a gauge

Add an entry to `GaugeType.all`. If it needs its own drawing, add a case to `GaugeForm` and draw it in `Special.swift`.

### Checking how gauges look

`scripts/collisions.sh` lists any gauge whose text touches other text, leaves the gauge or is too small. Run it after changing how a gauge is drawn. Build first with `swift build --build-tests`.

### Rules worth knowing

- **Draw gauges in `GaugeRenderer.canvas`, not an 8-bit picture.** On macOS 26, drawing several 8-bit pictures at once can paint translucent shapes in the wrong colour, which flickers. `RepeatTests` checks this.
- Stored values are always SI units. They're converted only when shown.
- Projects open even if settings are missing or unknown, so older files keep working.
- Never add real clips or rides to the project. They contain locations.

## Documentation

`scripts/docs.sh` rewrites `gauges.md` and `layouts.md` from the code, and makes the app's Help page from `guide.md`. Pictures of the window come from `scripts/pictures.sh <folder>`, which works even when the screen is off.
