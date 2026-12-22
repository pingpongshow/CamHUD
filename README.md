<div align="center">

# CamHUD

**Live gauges on your action videos, from the data your camera or logger recorded.**

A free, open-source, native Mac app.

[![Download](https://img.shields.io/github/v/release/pingpongshow/CamHUD?label=download&color=ff9f1c)](https://github.com/pingpongshow/CamHUD/releases/latest)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-2ec4ff)
![Swift 6](https://img.shields.io/badge/Swift-6-f05138)
[![MIT licence](https://img.shields.io/badge/licence-MIT-4caf50)](LICENSE)

[Download](#download) · [Quick start](#quick-start) · [Guide](docs/guide.md) · [Gauges](docs/gauges.md) · [Layouts](docs/layouts.md) · [Cameras and files](docs/data-files.md)

![The editor](docs/images/editor.png)

</div>

## What it does

Drop in a clip. CamHUD reads the speed, GPS and sensor data inside it, or in a separate log, and draws gauges that move with your video.

- **103 gauges in 24 styles:** speed, route, maps, laps, heart rate, power, lean, G-force, engine, flight, diving and more
- **24 ready-made layouts** for cycling, motorcycles, cars, drones, flying, sailing, skiing, diving and eFoil
- **Your units:** metric, imperial or nautical, for everything or one gauge at a time
- **Lines up separate logs** by comparing speeds, or by clock
- **Laps and sectors** found from your route
- **Exports** HEVC or H.264 video, or just the gauges on a transparent background for your video editor
- **Private:** no account, no tracking, and your videos stay on your Mac

## Layouts

Shown on black with an invented ride, so the gauges are easy to see. On your video, the black is your footage.

| | |
|:---:|:---:|
| ![Glass cockpit](docs/images/layout-glass-cockpit.png)<br>**Glass cockpit** | ![Aviation](docs/images/layout-aviation.png)<br>**Aviation** |
| ![Cycling](docs/images/layout-cycling.png)<br>**Cycling** | ![Car circuit](docs/images/layout-car-circuit.png)<br>**Car circuit** |
| ![Moto circuit](docs/images/layout-moto-circuit.png)<br>**Moto circuit** | ![eFoil](docs/images/layout-efoil.png)<br>**eFoil** |
| ![Sailing](docs/images/layout-sailing.png)<br>**Sailing** | ![Fullscreen map](docs/images/layout-fullscreen-map.png)<br>**Fullscreen map** |

[See all 24 layouts](docs/layouts.md)

## Styles

Most measurements can be shown in any of these styles.

![All 24 styles](docs/images/all-styles.png)

<details>
<summary><b>Flight instruments</b></summary>

![Aircraft and drone gauges](docs/images/gauges-aircraft-and-drone.png)

</details>

<details>
<summary><b>Vehicle gauges</b></summary>

![Vehicle gauges](docs/images/gauges-vehicle.png)

</details>

[See every gauge and its settings](docs/gauges.md)

## What it reads

| Source | Files |
|---|---|
| **Cameras** | GoPro, Insta360 and DJI video |
| **Watches and bike computers** | FIT, GPX, TCX, KML |
| **Car, bike and boat loggers** | CSV, VBO, NMEA |
| **Aircraft** | IGC, and CSV logs from Garmin G1000 flight decks |
| **Drones** | SRT |
| **Flite eFoil** | A share link from the Flite app |

[Full list, and what each file can show](docs/data-files.md)

## Download

Get **CamHUD.zip** from the [latest release](https://github.com/pingpongshow/CamHUD/releases/latest). You need macOS 15 or later on a Mac with Apple silicon. Unzip it and move CamHUD to your Applications folder.

### Opening it the first time

CamHUD isn't notarised by Apple, so macOS blocks it at first:

1. Open CamHUD. macOS says it can't check the app. Choose **Done**.
2. Open **System Settings > Privacy & Security** and scroll down to the message about CamHUD.
3. Choose **Open Anyway** and confirm.

You only do this once. If you'd rather not, [build it yourself](#build-it-yourself).

## Quick start

1. Open CamHUD and drop in a clip. With no clip to hand, choose **Try the demo ride**.
2. Choose **Layouts** and pick one.
3. Drag gauges to move them, and change them in the panel on the right.
4. Choose **Export**.

## Build it yourself

You need Xcode 16 or later. There are no other packages.

```bash
git clone https://github.com/pingpongshow/CamHUD.git
cd CamHUD
scripts/make-app.sh
open build/CamHUD.app
```

The app also comes with a [command-line version](docs/development.md#command-line).

## Documentation

| Page | What's in it |
|---|---|
| [Guide](docs/guide.md) | How to use everything, shortcuts, privacy, problems |
| [Gauges, styles and settings](docs/gauges.md) | Every gauge, with pictures |
| [Layouts](docs/layouts.md) | Every ready-made layout, with pictures |
| [Cameras and data files](docs/data-files.md) | What it reads, and how to lay out a CSV |
| [Features and how they were checked](docs/FEATURES.md) | What's tested, and what isn't |
| [Building and changing it](docs/development.md) | Code layout, adding gauges, command line |

## Status

This is an early release. It's tested with made clips and files whose correct answers are known. **It hasn't been tested with real camera footage yet.** If a clip doesn't work, please [open an issue](https://github.com/pingpongshow/CamHUD/issues) with the camera model. Clips and logs can contain your location, so don't attach one you wouldn't want public.

> [!WARNING]
> The flight instruments are for video only. Their coloured arcs aren't any aircraft's real limits. Don't use CamHUD for navigation or safety.

## Licence

[MIT](LICENSE). Not affiliated with any camera, watch, avionics or board maker.
