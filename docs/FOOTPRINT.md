# Footprint

## Method

`make measure` asks the kernel for two numbers:

- **Memory** is the physical footprint, which Activity Monitor calls Memory. It counts compressed memory and leaves out what is shared with other apps.
- **CPU** is the time spent over 30 seconds, as a share of one core. The time of the `ps` that Tare starts is not included, and adds about 0.2%.

```bash
make measure
```

```bash
scripts/measure.sh "Activity Monitor"
```

Keep the window visible, leave the pointer out of it, and let it settle for ten seconds. Moving around in the app costs more, as it does in any app. Using every page for a while brings the memory to about 65 MB.

## Results

MacBook Pro with M1 Pro and 16 GB, macOS 27.0.1, about 700 processes, December 2026. Both apps showed a list of processes. Tare updated every 2 seconds, and Activity Monitor at its default pace, which is slower.

| | Memory | CPU |
| --- | ---: | ---: |
| Tare | 50 MB | 1.5–2.0% |
| Tare, covered or minimized | 50 MB | 0.0% |
| Tare Menu Bar | 16 MB | 0.4% |
| Activity Monitor | 209 MB | 3.2–3.4% |
| `sysmond`, which works for Activity Monitor | private | 0.9% |
| An empty window with a toolbar and a sidebar | 18 MB | 0.0% |

The app takes 3.1 MB on disk.

macOS also starts a few services of its own for an app with a window. Tare counts those as part of itself in the corner of the window, which is why that number is higher than the one above.

## What made the difference

| Change | Effect |
| --- | --- |
| Quit when the window closes, and make the menu bar item an app of its own | Everything, when it matters most |
| Stop sampling while nobody can see the window | 1.5–2% → 0% |
| Move the few rows that changed place instead of reloading the list | 4.0% → 1.7% |
| Redraw the menu bar item only when a reading has visibly changed, from a bitmap | 2.3% → 0.4% |
| Do without `IOReport`, which other tools use for power per core | 59 ms less to start |
| Read per-app network use only on the page that shows it | No cost elsewhere |
| Keep icons at the size they are shown | 4 KB each, instead of every size up to 1,024 pixels |

## What is left

Most of the remaining 50 MB belongs to AppKit: the backing stores of the window, the toolbar and the views of the visible rows. A look at every allocation found nothing large that is Tare's own.
