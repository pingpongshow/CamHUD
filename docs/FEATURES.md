# Features and how they were checked

**Tested** means an automated test compares the result with a known answer. **Seen** means it was looked at in the app or in a finished picture. **Not tested** means it's built but hasn't been tried with the real thing.

## Gauges

| Feature | Checked |
|---|---|
| 103 gauges in 10 groups draw, and move with the data | Tested |
| 24 styles, each with every measurement, missing data and odd limits | Tested |
| Metric, imperial and nautical units, a unit for each measurement, and a unit for one gauge | Tested |
| Every setting changes at least one gauge | Tested |
| Settings shown are only those that affect the gauge | Tested |
| No text touches other text, leaves its gauge or gets too small, for every gauge and style in all three unit systems | Tested |
| Drawing the same moment twice gives the same picture | Tested |
| Colours: whole project, and per gauge | Tested |
| Title, text, label, icon and ticks: show, size, place | Tested |
| Appear and disappear, with fade | Tested |
| Your own pictures and video in gauges | Tested |

## Layouts

| Feature | Checked |
|---|---|
| 24 ready-made layouts; no gauge overlaps another or leaves the picture | Tested |
| Save, open and share your own | Tested |

## Data

| Feature | Checked |
|---|---|
| GoPro | Tested with made clips. Real footage not tested. |
| Insta360, DJI, CAMM | Tested with made files. Real footage not tested. |
| FIT, GPX, TCX, KML, CSV, NMEA, IGC, VBO, SRT | Tested with made files |
| Garmin G1000 flight log | Tested with a made file. A real log, and other panels, not tested. |
| Damaged files give a message, not a crash | Tested |
| Flite share link | Link safety tested. Downloading a real ride not tested. |
| Worked-out measurements on a known circle | Tested |
| Laps, sectors, sprints and distance timers | Tested |

## Sync

| Feature | Checked |
|---|---|
| Automatic match by speed, and by clock | Tested |
| Refuses to guess when there's no clear match | Tested |
| Drag the graph, single frames, start, end, In, Out, clock time, other file | Offset tested; buttons not each tested |
| Time-lapse and slow motion speed | Not tested with a real clip |

## Editor

| Feature | Checked |
|---|---|
| Move, resize, snap, lock, hide, order, duplicate, reset | Tested |
| Undo and redo for everything | Tested |
| Join clips, trim, save, reopen, export | Tested |
| Playback in real time | Seen with a made 720p clip |
| Second preview window, drag and drop, menus and shortcuts | Not tested by hand |

## Export

| Feature | Checked |
|---|---|
| Gauges stay correct from start to end | Tested |
| Joined, trimmed, resized, new frame rate, rotated | Tested |
| HEVC, H.264, transparent ProRes and HEVC, PNG, green screen | Tested |
| Original picture and sound kept | Tested |
| Never replaces a file by accident; cancelling leaves nothing behind | Tested |
| Queue, many clips | Tested |
| Music | Tested, including repeat and fade |
| Apple maps in every style, with tilt | Seen |
| 360 placement | Tested by position; not viewed in a headset |
| HDR video | Not tested. A warning is shown. |
| Timecode track | Tested that it's there; not opened in an editor |
| Speed, 30 s of 4K on an M2 Max | 54 to 104 frames per second, depending on layout |

## Not included

- Weather lookup
- Replacing GPS altitude from an online service
- Reading timecode recorded as sound
- Windows and Linux
- Stitching or reframing 360 video
