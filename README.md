# RideGauge

Live gauges on your action videos, from the data your camera or logger recorded. A free, native Mac app.

![The editor](docs/images/editor.png)

- **103 gauges in 24 styles**: speed, route, maps, laps, heart rate, power, lean, G-force, engine, flight, diving and more
- **24 ready-made layouts** for cycling, moto, cars, drones, flying, sailing, snow, diving and eFoil
- **Reads** GoPro, Insta360 and DJI video, and FIT, GPX, TCX, KML, CSV, NMEA, IGC, VBO, SRT and JSON
- **Lines up** separate logs by comparing speeds, or by clock
- **Exports** HEVC, H.264, or gauges on a transparent background for your editor
- **Private**: no account and no tracking

![Styles](docs/images/all-styles.png)

## Get started

You need macOS 15 or later and Xcode 16 or later.

```bash
scripts/make-app.sh
open build/RideGauge.app
```

No clip to hand? Choose **Try the demo ride**.

## Documentation

- [Guide](docs/guide.md): how to use everything, shortcuts, privacy, problems
- [Gauges, styles and settings](docs/gauges.md)
- [Layouts](docs/layouts.md)
- [Cameras and data files](docs/data-files.md)
- [Features and how they were checked](docs/FEATURES.md)
- [Building and changing it](docs/development.md)

## Status

Tested with made clips and files whose correct answers are known. **It hasn't been tested with real camera footage yet.** See [what was checked](docs/FEATURES.md).

The flight instruments are for looks. Their coloured arcs aren't any aircraft's real limits. Don't use RideGauge for navigation or safety.

MIT licence. Not affiliated with any camera, watch or board maker.
