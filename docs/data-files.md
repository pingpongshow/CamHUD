# Cameras and data files

CamHUD looks inside a file to see what it is, so the name doesn't matter.

## Cameras

| Camera | What's read | Checked with |
|---|---|---|
| GoPro HERO5 and later, MAX, Fusion | GPS, motion sensors, orientation, ISO, shutter, white balance, temperature | Clips made to the published format |
| Insta360 (`.insv`, `.lrv`, and `.mp4` that kept its data) | Motion sensors, GPS from the phone, remote or watch, exposure | Files made to community descriptions of the format |
| DJI drones and action cameras with embedded data | GPS, height, speed, gimbal, camera settings | Files made to community descriptions of the format |
| DJI `.srt` subtitles, separate or inside the video | GPS, height, ISO, shutter, f-number and more | Made files in several layouts |
| Cameras using CAMM, such as some 360 and Android cameras | GPS, motion sensors, orientation | Files made to the published format |

**No real camera footage has been tested yet.** The made files check the arithmetic and the layout, but a real camera can differ. Direction of tilt and roll is the most likely thing to need the sensor axis setting. HERO12 and some later models have no GPS, so they give motion only.

For Insta360, export your reframed video, then add the original `.insv` with **Data > Add file**.

## Logs

| File | From |
|---|---|
| FIT | Sports watches and bike computers |
| GPX, TCX, KML | Phones, watches and mapping sites |
| CSV, TSV | Loggers, ECUs, flight apps, spreadsheets, [Garmin flight decks](#garmin-flight-decks) |
| NMEA | GPS and boat instruments |
| IGC | Glider and paraglider loggers |
| VBO | Track loggers |
| JSON | Flite and other services with a list of timed values |

You can use several files at once. Each gauge picks the first file that has what it needs, or you can choose one.

## CSV files

The first row names the columns. Common names are understood, and units can be in brackets or in a second row:

```
time (s),lat,lon,speed (km/h),heart rate (bpm),oil temp (C)
0.0,46.2000,7.3000,0,92,81
0.1,46.2000,7.3000,1.2,92,81
```

- **Time** can be seconds, milliseconds, a clock time, or a full date and time.
- Commas, semicolons and tabs all work, and so do decimal commas.
- **Units** understood include km/h, mph, knots, m/s, feet, miles, Fahrenheit, psi, kPa, g and more. Without one, metres, metres per second and Celsius are assumed.
- Columns with other names appear under their own name in **Custom data**. Text columns appear in **Dynamic text**.

## Garmin flight decks

CamHUD reads the CSV flight logs that Garmin panels such as the G1000 save to an SD card, in the `data_log` folder. Add the `log_….csv` file in **Data** as it is.

- **Used by the flight gauges:** airspeed, true airspeed, ground speed, altitude, altimeter, vertical speed, pitch, bank, slip, heading, track, wind, outside temperature, engine RPM, oil temperature and pressure, volts and amps.
- **Under their own names in Custom data:** cylinder and exhaust temperatures, manifold pressure, fuel flow, fuel quantity, altimeter setting and the rest, in the log's own units.
- **Local times** are changed to UTC using the offset in the log, so **Sync** can match by clock.
- These logs hold one reading a second. Gauges move smoothly between readings, but quick movements in between aren't recorded.

This was checked with a made file that copies a published G1000 log. Other Garmin panels, such as the G3X Touch, may name their columns differently and haven't been checked. A column that isn't recognised still appears in **Custom data**.

## What's worked out

When a file lacks a measurement, it's worked out where possible:

| Measurement | From |
|---|---|
| Speed, distance, bearing | GPS positions |
| Slope, vertical speed, elevation gain and loss | Altitude and distance |
| Acceleration, G-force | Changes in speed and direction |
| Lean angle (2 wheel) | Speed and how fast you're turning |
| Pace, best values, averages | Speed |
| Distance home, height above start | Position and altitude |
| Course and speed made good | Position, wind or target |
| Zones, power to weight | Your rider settings |

Lean from turning assumes the bike is balanced in the turn. It isn't measured.
