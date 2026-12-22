# RideGauge guide

RideGauge draws live gauges on your videos from the data your camera, watch, bike computer or logger recorded.

![The editor](images/editor.png)

## Quick start

1. Drop one or more clips on the window. Clips from one recording are joined in order.
2. If the clip carries data, a basic set of gauges appears. If not, choose **Data > Add file** and pick a log.
3. Choose **Layouts** for a ready-made arrangement, or **+** to add single gauges.
4. Drag gauges into place. Drag a corner to resize.
5. Choose **Export**.

To look around without a clip, choose **Try the demo ride**.

## The window

| Part | What it's for |
|---|---|
| Left | Gauges, front-most first, and your files. Drag to change the order. The eye hides a gauge. |
| Middle | The picture. Below it, the timeline shows your speed, with orange handles for the part to export. |
| Right | Settings, in six tabs: Gauge, Data, Sync, Laps, Project and Export. |

An orange triangle beside a gauge means your data has nothing for it.

## Gauges

![Adding a gauge](images/add-gauge.png)

Choose **+** to see every gauge, drawn with sample data. Faded ones have no data in your files. Click one to add it in a free spot.

Click a gauge to change it. Only settings that affect that gauge are shown.

| Section | What you can change |
|---|---|
| Gauge | Name, measurement, style, and which file it reads |
| Contents | Text, pictures, clock, targets, and how pictures move |
| Values | Unit, lowest and highest, warning level, smoothing, graph length |
| Route and map | Map style, zoom, tilt, line width, colour by speed or another measurement |
| Text and icon | Title, text, label and icon: on or off, size and place. Decimals. |
| Ticks | Numbers, length, thickness and steps |
| Look | Thickness, background, needle, and six colours |
| Position | Place, size, rotation, opacity, corner buttons, lock |
| Timing | When the gauge appears, fade, and which part of the data it uses |

![Styles](images/styles.png)

Any gauge that shows one measurement can use any style. To show a column RideGauge doesn't know, add **Custom data** and choose the column.

Empty number boxes mean automatic. Colours follow the project until you change them; the arrow beside a colour goes back.

### Units

- **All gauges:** choose **Project > Units**, then Metric, Imperial or Nautical. Open **Each measurement** to mix them, such as mph with metres, or to use strict SI units such as m/s.
- **One gauge:** select it and choose **Values > Unit**. This wins over the project's units.

Some layouts set the units too. The flying and sailing ones use knots.

[Every gauge, style and setting](gauges.md), [layouts](layouts.md)

### Moving and lining up

- Gauges snap to the middle, the margins and each other. Hold Command to move freely.
- Press G for thirds and safe areas.
- Option and an arrow key moves a gauge by one pixel. Add Shift for ten.
- Right-click a gauge for order, lock, hide and reset.

### Your own pictures

**Picture** shows an image. **Rotating**, **Scaling**, **Progress**, **Compass**, **Slope**, **Lean angle** and **G-force picture** move an image with your data. PNG and SVG files can be transparent. For a needle of your own, draw it pointing to where the lowest value should be, then set **At lowest** and **At highest** in degrees.

**Video in picture** plays another clip inside a gauge. Set **Starts at** to line it up.

## Data

![Data](images/data.png)

Each file shows what it holds and any problems found. Open **Values at the playhead** to see every number live.

**Clean up** removes poor data:

- **Satellites, DOP and 3D positions** drop inaccurate GPS points.
- **Top speed** ignores impossible jumps.
- **File's speed is in** corrects a log that doesn't state its unit.
- **Sensor axes** fixes a camera mounted sideways or upside down.

**Save GPX** and **Save CSV** write the data to a file. GPX covers the part between In and Out.

[Supported cameras and files](data-files.md)

### Flite eFoil

In the Flite app, set the session's **Share data** to visible and copy its share link. Paste it in **Data**. The ride is downloaded from Flite's own server and saved in `Documents/RideGauge`. You can also add a ride exported as GPX. The **eFoil** layout shows speed, power, battery and temperatures.

## Sync

![Sync](images/sync.png)

Data inside a clip is already lined up. A separate log is matched when you add it, in this order: by comparing speeds, by GPS clock, then by the video's date. The result is shown at the top of its section.

If it isn't right:

- Drag the graph until its peaks meet the reference line's.
- Find a clear moment, such as a stop. Pause on it, then type the matching **Data time at playhead** or **Clock at playhead**.
- Use **Line up** for start to start, end to end, In or Out points, or the same as another file.
- Use the small buttons for steps down to a single frame.

**Data speed** is for time-lapse and slow motion. **Fit to video** stretches the log over the whole clip.

## Laps

![Laps](images/laps.png)

RideGauge finds a finish line where your route first repeats. To set your own, pause as you cross it and choose **Set at playhead**. Add sector lines the same way. Click a lap to jump to it. **Use best lap only** sets In and Out around your fastest lap.

If laps are missed, make the line wider. If extra laps appear, raise **Shortest lap**.

## Project

![Project](images/project.png)

| Section | What it does |
|---|---|
| Picture | Size, frame rate, and fit or fill. Use this for vertical or square video. |
| Units | Metric, imperial or nautical, or a unit for each measurement. Clock zone. |
| Colours and text | Colour sets, font, shadow and outline for all gauges |
| Picture adjustments | Exposure, contrast, saturation, warmth, highlights, shadows |
| Shaded edges | Strips that help gauges stand out |
| Sound | Clip volume, and music that repeats and fades out |
| Rider and wind | Age, heart rate and power limits, weight, wind and target |
| 360 video | Places gauges on a screen inside a stitched 360 video |
| Custom map | Your own map service |

## Export

![Export](images/export.png)

| Format | Use it for |
|---|---|
| HEVC | Smaller files. Keeps 10-bit colour. |
| H.264 | Older devices and websites |
| Transparent ProRes 4444 | Gauges only, for a video editor. Large files. |
| Transparent HEVC | Gauges only, smaller. Works in Apple's apps. |
| PNG pictures | One transparent picture for each frame |

- **In** and **Out** choose the part to export.
- **Behind gauges** can be green, blue or black for editors without transparency.
- **Mbit/s** at 0 keeps quality close to the original.
- **Gauge updates** draws gauges less often, for a stepped look and faster exports.
- **Timecode track** helps line up clips in an editor. It needs a .mov file.
- **Many clips** uses this layout on many clips, each with its own data.
- Exports wait in line, and you can keep editing while they run.

Sound is copied unchanged unless you change its volume or add music. Your original clips are never changed, and an unfinished export is removed.

**Save picture** saves the frame you see. **Save gauges only** saves it transparent.

## Shortcuts

| Key | Does |
|---|---|
| Space | Play or pause |
| Left, Right | One frame. With Shift, one second. |
| Up, Down | Go to In or Out |
| J, K, L | Play backward, stop, play forward. Press again for faster. |
| I, O | Set In or Out |
| Option and arrows | Move the gauge |
| Delete | Delete the gauge |
| H | Hide or show the gauge |
| G | Guides |
| Command D | Duplicate |
| Command [ and ] | Back or forward one layer. With Shift, all the way. |
| Command Z | Undo. With Shift, redo. |
| Command N, O, S | New, open, save |
| Command E | Export. With Shift, many clips. |
| Command Shift P | Save picture |
| Command 2 | Second preview window, for another screen |

## Projects

A `.ridegauge` file holds your layout and where your files are, not the files. If you move a project, keep its clips in the same folder and they'll be found.

## Privacy

RideGauge has no account, tracking or ads. It uses the internet in three cases only:

- **Apple maps.** When a gauge shows a map, the area around your route is requested from Apple. GPS path starts without a map. Dynamic map starts with one.
- **A custom map**, from the address you enter.
- **A Flite link** you paste.

Exported videos can show where you live. Trim the start and end, or hide the map, before you share them. Saved GPX and CSV files contain your route.

## Problems

| Problem | Try |
|---|---|
| "No telemetry in this clip" | Use the original file. Edited or shared copies usually lose their data. For Insta360, add the original `.insv` beside your exported video. |
| Gauges show `--` | There was no GPS yet. Cameras often need a minute outdoors. |
| Speed jumps about | In **Data > Clean up**, set satellites to 5 and DOP to 5, or add smoothing. |
| Speed is wrong by 3.6 or 2.2 times | Set **File's speed is in**. |
| Time is wrong by whole hours | Set **Clock zone** in Project. |
| Lean angle is wrong | Change the sensor axes, or use **Lean angle (2 wheel)**, which is worked out from GPS. |
| The map is empty | Check your connection. The export says so if a map couldn't be loaded. |
| Files can't be found | Connect the drive, or put the clips beside the project. |
