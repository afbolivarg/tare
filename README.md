<div align="center">

<img src="docs/images/icon.png" width="128" alt="Tare's icon, a round scale with its needle at zero">

# Tare

**See what your Mac is doing, without adding to it.**

A native activity monitor for macOS that uses a quarter of the memory of Activity Monitor,<br>and nothing at all once you close it.

[**Download**](https://github.com/afbolivarg/tare/releases/latest/download/Tare.dmg) · [Install](#install) · [Footprint](#footprint) · [Command line](#command-line) · [Contribute](CONTRIBUTING.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/memory-dark.png">
  <img src="docs/images/overview.png" width="800" alt="Tare's window, with tiles for CPU, memory, GPU, energy, disk and network above a list of processes">
</picture>

</div>

*Tare* is the weight of the container, which a scale subtracts to show what is inside. A monitor is part of what it measures, so it should weigh as little as possible. This one shows its own weight in the corner of the window.

## What it shows

- **CPU, memory, GPU, energy, temperature, disk and network**, for the whole Mac and for each app. A browser with forty processes is one row that you can open.
- **Ports** that are open on your Mac, who opened them, and whether other computers can reach them.
- **Details** of any process: parent, user, start time, signature, sandbox, ports and arguments.
- **A year of history**, if you want it, in one file of 327 KB that never grows.
- **A menu bar item**, if you want it, with the readings you choose.

Tare looks at home in light and dark, writes numbers the way your region does, and labels everything for VoiceOver. Its text is in English.

## Nothing in the background

Closing the window quits Tare. There is no helper, no daemon and no login item.

The menu bar item is the one exception. It is off until you turn it on in Settings, where you also decide whether it opens at login. It is what records history, since something has to be running for that.

Tare makes no network connections, and has no accounts, analytics or update checks.

## Footprint

Measured on a MacBook Pro with M1 Pro and macOS 27, with the window visible, about 700 processes and an update every 2 seconds:

| | Memory | CPU, of one core |
| --- | ---: | ---: |
| **Tare**, window open | 50 MB | 2% |
| **Tare**, window covered or minimized | 50 MB | 0% |
| **Tare**, window closed | **0** | **0** |
| Tare's menu bar item, optional | 16 MB | 0.4% |
| Activity Monitor, window open | 209 MB | 3.3%, and 0.9% in `sysmond` |

An empty AppKit window with a toolbar and a sidebar takes 18 MB on the same Mac, which is the floor for an app like this. [docs/FOOTPRINT.md](docs/FOOTPRINT.md) explains the method, what we did about it, and how to repeat it.

## Install

Tare needs a Mac with Apple silicon and macOS 14 or later.

1. Download [**Tare.dmg**](https://github.com/afbolivarg/tare/releases/latest/download/Tare.dmg) and open it.
2. Drag Tare to Applications, and open it from there.
3. macOS says that it could not verify Tare. Choose **Done**, not *Move to Trash*.
4. Go to **System Settings › Privacy & Security**, scroll down to the message about Tare and choose **Open Anyway**. You do this once.

### Why macOS warns you

Apple checks apps whose developers pay for its Developer Program, which costs $99 a year. Tare is free and does not take part, so Apple has not checked it, and macOS says so. The warning does not mean that something was found.

You do not have to take our word for it:

- **Read it.** Everything the app does is in this repository. [SECURITY.md](SECURITY.md) lists what it can touch.
- **Scan it.** Upload `Tare.dmg` to [VirusTotal](https://www.virustotal.com) or use a scanner you trust.
- **Compare it.** `shasum -a 256 ~/Downloads/Tare.dmg` should print the checksum shown on the [release page](https://github.com/afbolivarg/tare/releases/latest).
- **Build it.** An app that you build yourself opens without the warning. It takes a minute and needs Xcode 26 or later:

```bash
git clone https://github.com/afbolivarg/tare.git && cd tare && make app
```

Then move `build/Tare.app` to your Applications folder.

To remove Tare, turn off its menu bar item, and delete the app and `~/Library/Application Support/Tare`.

## Command line

The app contains `tare`, which reads the same numbers in the terminal:

```bash
sudo ln -s /Applications/Tare.app/Contents/Helpers/tare /usr/local/bin/tare
```

```console
$ tare summary
CPU      6.3%
Memory   12.5 GB of 16.0 GB
GPU      19%
Power    11.1 W
Battery  100%
Chip     44°C
Disk     97 KB/s read, 269 KB/s written
Network  1 KB/s down, 1 KB/s up
```

`tare top --by memory` lists the biggest apps, `tare ports` lists open ports, and `tare inspect <pid>` describes a process. Add `--json` to use the output in a script.

## What it cannot do

- **Power and disk use of system processes show a dash.** macOS shares those only with root, and Tare does not install a privileged helper. The memory shown for these processes is resident memory, which differs from Activity Monitor.
- **The kernel is not in the list**, for the same reason.
- **It cannot be in the Mac App Store.** Temperature, power and network use by app come from interfaces that Apple does not document. If a new macOS drops one, that reading disappears and the rest keeps working.
- Fans and temperatures are for reading only. Tare does not control anything.

## How it is made

Swift 6 and AppKit, in one package without dependencies. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) is a short tour, and [CONTRIBUTING.md](CONTRIBUTING.md) gets you started.

The idea came from [Vitals](https://vitalsmac.com), a commercial monitor for the Mac. Tare is independent work, written from scratch without its code or artwork. It is not affiliated with Vitals or with Apple.

## License

[MIT](LICENSE)
