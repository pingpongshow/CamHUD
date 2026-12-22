# Gauges, styles and settings

This page is written by the program itself (`scripts/docs.sh`), so it always matches what the app does. A setting is listed only when changing it was seen to change that gauge.

Every gauge also has: name, position, size, rotation, opacity, lock, hide, layer order, when it appears, fade in and out, and which data file it uses.

## Styles

Any gauge that shows one measurement can use any of these 24 styles.

![All styles](images/all-styles.png)

| Style | Settings |
|---|---|
| Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Vs time | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Circular | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, colour up to value, tick length, tick thickness, number of steps, thickness, backdrop, needle, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Completion | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, colour up to value, tick length, tick thickness, thickness, backdrop, round ends, horizontal, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Gradient | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, number of steps, thickness, backdrop, round ends, horizontal, lowest, highest, smoothing, text colour, high colour, low colour, background colour, part of the data |
| Positive and negative | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, lowest, highest, smoothing, from lowest value, main colour, text colour, high colour, low colour, background colour, part of the data |
| Value in range | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Compass | title, text and size, text place, unit, label, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, smoothing, from lowest value, reverse, turn, main colour, text colour, high colour, background colour, part of the data |
| Protractor | title, text and size, text place, decimals, unit, label text, ticks, tick numbers, tick length, tick thickness, backdrop, smoothing, from lowest value, main colour, text colour, high colour, background colour, part of the data |
| Tilt | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, reverse, main colour, text colour, high colour, background colour, part of the data |
| Digital | title, text and size, text place, decimals, unit, label, label text, backdrop, warn above, lowest, highest, smoothing, text colour, high colour, low colour, background colour, part of the data |
| On or off | title, text and size, thickness, backdrop, lowest, highest, smoothing, on from, on text, off text, main colour, text colour, background colour |
| Tape | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, number of steps, backdrop, colour follows value, warn above, lowest, highest, smoothing, reverse, main colour, text colour, high colour, background colour, part of the data |
| Ticks dial | title, text and size, text place, decimals, unit, label, label text, tick numbers, tick length, tick thickness, number of steps, backdrop, round ends, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Glowing dial | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, number of steps, thickness, backdrop, warn above, lowest, highest, smoothing, main colour, text colour, high colour, part of the data |
| Needle dial | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, number of steps, thickness, backdrop, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Arc dial | title, text and size, text place, decimals, unit, label, label text, choose icon, ticks, tick numbers, colour up to value, tick length, tick thickness, number of steps, thickness, backdrop, round ends, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Radial dial | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, colour up to value, tick length, tick thickness, number of steps, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Stats | title, text and size, decimals, unit, label, label text, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Design | title, text and size, decimals, unit, label, label text, ticks, tick numbers, number of steps, lowest, highest, smoothing, part of the data |
| Image | title, text and size, text place, decimals, unit, label text, choose icon, lowest, highest, smoothing, text or file, movement, movement start, movement end, main colour, text colour, part of the data |
| Vs distance | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick thickness, number of steps, backdrop, colour follows value, warn above, lowest, highest, smoothing, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Colour | title, text and size, text place, decimals, unit, label, label text, thickness, backdrop, colour follows value, warn above, smoothing, main colour, text colour, high colour, background colour, part of the data |

## Gauges

There are 103, in 10 groups.

### Movement

![Movement](images/gauges-movement.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Speedometer | Arc dial | title, text and size, text place, decimals, unit, label, label text, choose icon, ticks, tick numbers, colour up to value, tick length, tick thickness, number of steps, thickness, backdrop, round ends, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Speedometer (3D) | Arc dial | title, text and size, text place, decimals, unit, label, label text, choose icon, ticks, tick numbers, colour up to value, tick length, tick thickness, number of steps, thickness, backdrop, round ends, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Distance | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Pace | Mini | title, text and size, text place, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Altitude | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Height above start | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Altitude vs distance | Vs distance | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick thickness, number of steps, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Slope | Tilt | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, reverse, main colour, text colour, high colour, background colour, part of the data |
| Elevation gain | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Elevation loss | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Vertical speed | Positive and negative | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, lowest, highest, smoothing, from lowest value, text colour, high colour, background colour, part of the data |
| Acceleration (GPS) | Its own design | title, text and size, text place, decimals, tick numbers, thickness, backdrop, colour follows value, warn above, highest, smoothing, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Longitudinal acceleration (GPS) | Positive and negative | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, lowest, highest, smoothing, from lowest value, text colour, high colour, background colour, part of the data |
| Lateral acceleration (GPS) | Positive and negative | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, lowest, highest, smoothing, from lowest value, main colour, text colour, high colour, low colour, background colour, part of the data |
| Acceleration (speed-based) | Positive and negative | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, lowest, highest, smoothing, from lowest value, text colour, high colour, background colour, part of the data |
| Accelerometer | Its own design | title, text and size, text place, decimals, unit, tick numbers, thickness, backdrop, colour follows value, warn above, highest, smoothing, from lowest value, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Accelerometer total | Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Accelerometer X | Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Accelerometer Y | Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Accelerometer Z | Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Gyroscope X | Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Gyroscope Y | Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Gyroscope Z | Scope | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, graph length, line width, marker size, main colour, route colour, text colour, high colour, background colour, part of the data |
| Lean angle | Tilt | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, reverse, main colour, text colour, high colour, background colour, part of the data |
| Lean angle (2 wheel) | Tilt | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, reverse, main colour, text colour, high colour, background colour, part of the data |
| Pitch angle | Tilt | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, reverse, main colour, text colour, high colour, background colour, part of the data |
| Orientation | Its own design | title, text and size, backdrop, turn, main colour, text colour, background colour, part of the data |
| Distance home | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |

### Maps and direction

![Maps and direction](images/gauges-maps-and-direction.png)

| Gauge | Starts as | Settings |
|---|---|---|
| GPS path | Its own design | title, label, colour up to value, line width, marker size, colour line by data, map, margin, route ahead, turn, main colour, route colour, background colour, part of the data |
| Dynamic map | Its own design | title, label, thickness, backdrop, line width, marker size, colour line by data, map, map opacity, square frame, turn with travel, distance shown, tilt, route ahead, turn, main colour, route colour, text colour, high colour, background colour, part of the data |
| GPS path and compass | Its own design | title, label, colour up to value, backdrop, line width, marker size, colour line by data, map, margin, route ahead, turn, main colour, route colour, text colour, high colour, background colour, part of the data |
| Bearing | Compass | title, text and size, text place, unit, label, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, smoothing, from lowest value, reverse, turn, main colour, text colour, high colour, background colour, part of the data |
| Heading | Compass | title, text and size, text place, unit, label, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, smoothing, from lowest value, reverse, turn, main colour, text colour, high colour, background colour, part of the data |
| Heading and bearing | Its own design | title, text and size, backdrop, main colour, route colour, text colour, high colour, background colour, part of the data |
| Course made good | Compass | title, text and size, text place, unit, label, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, smoothing, from lowest value, reverse, turn, main colour, text colour, high colour, background colour, part of the data |
| Velocity made good | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Coordinates | Its own design | title, text and size, text place, decimals, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour |

### Time and laps

![Time and laps](images/gauges-time-and-laps.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Time and date | Its own design | title, text and size, text place, label, backdrop, what it shows, clock source, format, alignment, text colour, background colour |
| Stopwatch | Its own design | title, text and size, text place, decimals, backdrop, smoothing, what it shows, clock source, format, alignment, text colour, background colour, part of the data |
| Lap timer | Its own design | title, text and size, text place, backdrop, rows, main colour, text colour, low colour, background colour, part of the data |
| Sector times | Its own design | title, backdrop, main colour, text colour, background colour, part of the data |
| Corner speeds | Its own design | title, decimals, unit, backdrop, smoothing, rows, main colour, text colour, background colour, part of the data |
| Zero to speed | Its own design | title, text and size, text place, unit, label, backdrop, smoothing, target, text colour, background colour, part of the data |
| Distance timer | Its own design | title, text and size, text place, decimals, unit, label, backdrop, smoothing, target, text colour, low colour, background colour |
| Timecode | Its own design | title, text and size, text place, backdrop, text colour, background colour |

### Body

![Body](images/gauges-body.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Heart rate | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Heart rate zones | Its own design | title, text and size, decimals, label, icon, choose icon, ticks, thickness, backdrop, smoothing, from lowest value, text colour, background colour, part of the data |
| Cadence | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Power | Arc dial | title, text and size, text place, decimals, unit, label, label text, choose icon, ticks, tick numbers, colour up to value, tick length, tick thickness, number of steps, thickness, backdrop, round ends, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Power zones | Its own design | title, text and size, decimals, unit, label, icon, choose icon, ticks, thickness, backdrop, smoothing, text colour, background colour, part of the data |
| Power to body weight | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Thermometer | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |

### Vehicle

![Vehicle](images/gauges-vehicle.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Dashboard | Its own design | title, text and size, text place, decimals, unit, label, thickness, backdrop, warn above, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Engine RPM | Needle dial | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, number of steps, thickness, backdrop, warn above, lowest, highest, smoothing, from lowest value, main colour, text colour, high colour, background colour, part of the data |
| Gear | Colour | title, text and size, text place, decimals, label, label text, thickness, backdrop, colour follows value, warn above, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Gears (bike) | Its own design | title, text and size, text place, decimals, label, backdrop, smoothing, main colour, route colour, text colour, background colour, part of the data |
| Throttle | Completion | title, text and size, text place, decimals, label, label text, ticks, tick numbers, colour up to value, tick length, tick thickness, thickness, backdrop, round ends, horizontal, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Brake | Completion | title, text and size, text place, decimals, label, label text, ticks, tick numbers, colour up to value, tick length, tick thickness, thickness, backdrop, round ends, horizontal, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Brake pressure | Completion | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, colour up to value, tick length, tick thickness, thickness, backdrop, round ends, horizontal, colour follows value, warn above, lowest, highest, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Brake light | On or off | title, text and size, thickness, backdrop, lowest, highest, smoothing, on from, on text, off text, main colour, text colour, background colour |
| Steering wheel | Image | title, text and size, text place, decimals, unit, label text, lowest, highest, smoothing, from lowest value, text or file, movement, movement start, movement end, main colour, text colour, part of the data |
| Oil temperature and pressure | Its own design | title, text and size, label, thickness, backdrop, main colour, route colour, text colour, high colour, background colour, part of the data |
| Coolant temperature and pressure | Its own design | title, text and size, label, thickness, backdrop, main colour, route colour, text colour, high colour, background colour, part of the data |
| Fuel level | Gradient | title, text and size, text place, decimals, label, label text, ticks, tick numbers, tick length, tick thickness, number of steps, thickness, backdrop, round ends, horizontal, lowest, highest, smoothing, from lowest value, text colour, high colour, low colour, background colour, part of the data |
| Battery | Completion | title, text and size, text place, decimals, label, label text, ticks, tick numbers, colour up to value, tick length, tick thickness, thickness, backdrop, round ends, horizontal, colour follows value, warn above, lowest, highest, smoothing, from lowest value, main colour, text colour, high colour, background colour, part of the data |
| Battery volts | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Current | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, main colour, text colour, background colour, part of the data |
| Motor temperature | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Controller temperature | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Battery temperature | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |

### Aircraft and drone

![Aircraft and drone](images/gauges-aircraft-and-drone.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Airspeed indicator | Its own design | title, text and size, decimals, unit, label, highest, smoothing, from lowest value, main colour, text colour, part of the data |
| Altimeter | Its own design | title, decimals, unit, label, smoothing, from lowest value, main colour, text colour, part of the data |
| Attitude indicator | Its own design | title, square frame, main colour, part of the data |
| Head-up horizon | Its own design | title, ticks, tick numbers, thickness, main colour, text colour, part of the data |
| Heading indicator | Its own design | title, text and size, main colour, part of the data |
| Turn coordinator | Its own design | title, part of the data |
| Vertical speed indicator | Its own design | title, text and size, decimals, unit, label, highest, smoothing, from lowest value, main colour, text colour, part of the data |
| Gimbal pitch | Tilt | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, reverse, main colour, text colour, high colour, background colour, part of the data |
| Gimbal heading | Compass | title, text and size, text place, unit, label, ticks, tick numbers, tick length, tick thickness, thickness, backdrop, reverse, turn, main colour, text colour, high colour, background colour, part of the data |
| Thumbsticks | Its own design | title, backdrop, marker size, main colour, text colour, background colour, part of the data |

### Water and wind

![Water and wind](images/gauges-water-and-wind.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Depth | Tape | title, text and size, text place, decimals, unit, label, label text, ticks, tick numbers, tick length, tick thickness, number of steps, backdrop, colour follows value, warn above, lowest, highest, smoothing, from lowest value, reverse, main colour, text colour, high colour, background colour, part of the data |
| Dive speed | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Wind speed | Mini | title, text and size, text place, decimals, unit, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Wind direction and speed | Its own design | title, text and size, text place, decimals, label, backdrop, smoothing, main colour, text colour, high colour, background colour, part of the data |
| Wind and course | Its own design | title, text and size, backdrop, main colour, route colour, text colour, high colour, low colour, background colour, part of the data |

### Camera

![Camera](images/gauges-camera.png)

| Gauge | Starts as | Settings |
|---|---|---|
| ISO | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Shutter speed | Mini | title, text and size, text place, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| White balance | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| F-number | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |
| Focal length | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |

### Text and pictures

![Text and pictures](images/gauges-text-and-pictures.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Title | Its own design | title, text and size, text or file, alignment, text colour, background colour |
| Dynamic text | Its own design | title, text and size, text or file, text colour, background colour |
| Watermark | Its own design | title, text and size, text or file, alignment, text colour, background colour |
| Picture | Its own design | title, text or file |
| Video in picture | Its own design | title, thickness, round ends, square frame, text or file, start time, shape, text colour |
| Rotating picture | Image | title, text and size, text place, decimals, unit, label text, choose icon, lowest, highest, smoothing, text or file, movement, movement start, movement end, main colour, text colour, part of the data |
| Scaling picture | Image | title, text and size, text place, decimals, unit, label text, highest, smoothing, text or file, movement, movement start, main colour, text colour, part of the data |
| Progress picture | Image | title, text and size, text place, decimals, unit, label text, choose icon, horizontal, lowest, highest, smoothing, text or file, movement, main colour, text colour, part of the data |
| Compass picture | Image | title, text and size, text place, decimals, unit, label text, choose icon, lowest, highest, smoothing, from lowest value, text or file, movement, movement start, movement end, main colour, text colour, part of the data |
| Slope picture | Image | title, text and size, text place, decimals, unit, label text, choose icon, lowest, highest, smoothing, from lowest value, text or file, movement, movement start, movement end, main colour, text colour, part of the data |
| Lean angle picture | Image | title, text and size, text place, decimals, unit, label text, choose icon, lowest, highest, smoothing, from lowest value, text or file, movement, movement start, movement end, main colour, text colour, part of the data |
| G-force picture | Image | title, text and size, text place, decimals, unit, label text, choose icon, lowest, highest, smoothing, from lowest value, text or file, movement, main colour, text colour, part of the data |

### Custom

![Custom](images/gauges-custom.png)

| Gauge | Starts as | Settings |
|---|---|---|
| Custom data | Mini | title, text and size, text place, decimals, label, label text, icon, choose icon, backdrop, smoothing, from lowest value, main colour, text colour, background colour, part of the data |

## Measurements

Each can be shown by any one-measurement gauge, with these units.

| Measurement | Units |
|---|---|
| Speed | km/h, mph, kn, m/s, ft/s |
| Speed (3D) | km/h, mph, kn, m/s, ft/s |
| Altitude | m, ft |
| Height above start | m, ft |
| Distance | km, mi, NM, m, ft, yd |
| Heart rate | bpm |
| Slope | %, ° |
| Cadence | rpm, rpm x1000 |
| Pace | min/km, min/mi, min/500m |
| Power | W, kW, hp |
| Vertical speed | m/s, ft/min, m/min, km/h |
| Temperature | °C, °F, K |
| Elevation gain | m, ft |
| Elevation loss | m, ft |
| Bearing | °, rad |
| Course made good | °, rad |
| Heading | °, rad |
| Pitch angle | °, rad |
| Lean angle | °, rad |
| Accelerometer X | g, m/s², ft/s² |
| Accelerometer Y | g, m/s², ft/s² |
| Accelerometer Z | g, m/s², ft/s² |
| Total acceleration | g, m/s², ft/s² |
| Rotation X | °/s, rad/s, rpm |
| Rotation Y | °/s, rad/s, rpm |
| Rotation Z | °/s, rad/s, rpm |
| Longitudinal acceleration (GPS) | g, m/s², ft/s² |
| Lateral acceleration (GPS) | g, m/s², ft/s² |
| Acceleration (GPS) | g, m/s², ft/s² |
| Acceleration (speed-based) | g, m/s², ft/s² |
| Lean angle (2 wheel) | °, rad |
| Turn rate | °/s, rad/s, rpm |
| Slip or skid | g, m/s², ft/s² |
| Distance home | km, mi, NM, m, ft, yd |
| Battery | % |
| Battery volts | V |
| Current | A |
| Gear | none |
| Front gear | none |
| Rear gear | none |
| Engine RPM | rpm, rpm x1000 |
| Throttle | % |
| Brake | % |
| Brake pressure | bar, psi, kPa, hPa, inHg |
| Steering wheel | °, rad |
| Airspeed | km/h, mph, kn, m/s, ft/s |
| True airspeed | km/h, mph, kn, m/s, ft/s |
| Altimeter | m, ft |
| Wind speed | km/h, mph, kn, m/s, ft/s |
| Wind direction | °, rad |
| Velocity made good | km/h, mph, kn, m/s, ft/s |
| Gimbal pitch | °, rad |
| Gimbal heading | °, rad |
| Gimbal roll | °, rad |
| Stick throttle | none |
| Stick rudder | none |
| Stick elevator | none |
| Stick aileron | none |
| Oil temperature | °C, °F, K |
| Oil pressure | bar, psi, kPa, hPa, inHg |
| Coolant temperature | °C, °F, K |
| Coolant pressure | bar, psi, kPa, hPa, inHg |
| Fuel level | % |
| Depth | m, ft |
| Dive speed | m/s, ft/min, m/min, km/h |
| Power to body weight | W/kg |
| ISO | none |
| Shutter speed | s |
| White balance | K |
| F-number | none |
| Focal length | mm |
| Motor temperature | °C, °F, K |
| Controller temperature | °C, °F, K |
| Battery temperature | °C, °F, K |
| Satellites | none |
