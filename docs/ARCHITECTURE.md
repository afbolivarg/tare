# Architecture

Tare is one Swift package without dependencies. It builds three programs that share two libraries.

```
CTare      C declarations for kernel interfaces that Swift cannot see
  └─ TareCore   everything that measures; no AppKit, covered by tests
       ├─ TareCLI    `tare`, for the terminal
       └─ TareUI     charts, cards and icons
            ├─ TareApp     the window: Tare.app
            └─ TareAgent   the menu bar item, inside Tare.app
```

## Two apps, so that one of them can quit

A window needs toolbars, outline views and their backing stores. A menu bar item needs almost nothing. If both lived in one process, closing the window would leave most of its memory behind.

So the window is an app that quits when it closes, and the menu bar item is a second app inside its bundle, at `Contents/Library/LoginItems`. The menu bar item is off by default. When it is off, closing the window leaves no process behind.

The two never talk to each other directly:

- Settings live in a shared defaults suite. A distributed notification says that something changed.
- The menu bar item opens the window with a `tare://` URL, such as `tare://memory`.
- History is a file that one writes and the other reads.

The menu bar item adds itself to the login items, rather than have the window register it as a helper. For a helper, macOS ties the registration to the exact build when there is no Developer ID certificate, and would refuse to open the next one.

## How a sample is taken

`Heartbeat` owns a timer with a generous tolerance. Each beat asks the `Sampler` for a `Snapshot`, and hands it to the views on the main thread.

`Sampler` is an actor on a serial queue of its own at utility priority, which keeps it on the efficiency cores. It holds the counters from the previous sample, because most readings are rates.

What it reads depends on `Demand`, a set of flags that the visible page provides. Leaving the Network page, for example, tears down the monitor that follows every connection. When the window is covered, minimized or on another space, the heart stops.

## Where the numbers come from

| Reading | Source | Public |
| --- | --- | --- |
| CPU | `host_processor_info` | Yes |
| Memory | `host_statistics64`, `sysctl` | Yes |
| Processes | `sysctl(KERN_PROC_ALL)`, `proc_pid_rusage` | Yes |
| Processes of other users | `/bin/ps`, every 5 seconds | Yes |
| Which app a process works for | `responsibility_get_pid_responsible_for_pid` | No |
| GPU | `IOAccelerator` statistics in the I/O Registry | Undocumented keys |
| Disk | `IOBlockStorageDriver` statistics | Yes |
| Network | `sysctl(NET_RT_IFLIST2)` | Yes |
| Network by process | NetworkStatistics, the framework behind `nettop` | No |
| Temperature | `IOHIDEventSystemClient` | No |
| Total power, fans | System Management Controller | No |
| Battery | `AppleSmartBattery` in the I/O Registry | Undocumented keys |
| Ports | `proc_pidfdinfo` | Yes |

Private interfaces can change with any version of macOS. Each is looked up when it is needed, and a missing one leaves its reading out instead of stopping the app. They are also why Tare cannot be in the Mac App Store.

### What macOS keeps to itself

Only root may read the memory footprint, power and disk use of processes that belong to other users, which includes most of macOS. Tare does not install a privileged helper to get around that. For those processes:

- CPU comes from `ps`.
- Memory is *resident* memory from `ps`, which counts shared pages and differs from what Activity Monitor shows.
- Power and disk use show a dash. Totals for macOS leave them out.

The kernel itself, `kernel_task` in Activity Monitor, is not listed.

## How processes become apps

A browser runs dozens of processes. Every process has another that is *responsible* for it, which is what macOS uses to decide whose name goes in a permission dialog. `Owner` follows that to the outermost app bundle. Anything that belongs to the system is grouped as macOS, and what is left stands for itself.

## Drawing

The window is AppKit, and its charts are shape layers that Core Animation draws on the GPU.

Between samples most rows stay where they are and most numbers stay the same, so the list does not reload. `ListChange` works out the few moves that turn the old order into the new one, rows sort by rounded values so that they do not trade places over noise, and a label is set only if its text changed.

## History

`HistoryFile` is a memory-mapped file of 327 KB: one slot for each minute of a day and one for each hour of a year. The time picks the slot, so there is no index, no cleanup and no growth.
