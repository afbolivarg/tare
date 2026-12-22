# Contributing to Tare

Thank you for your interest. Bug reports, measurements on other Macs and small, focused pull requests are all welcome.

## Set up

You need an Apple silicon Mac and Xcode 26 or later. If `xcode-select -p` prints the Command Line Tools, point it at Xcode or set `DEVELOPER_DIR`:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

```bash
make run
```

There is no Xcode project to generate and there are no dependencies to download. To work in Xcode, open `Package.swift`.

| Command | What it does |
| --- | --- |
| `make app` | Builds `build/Tare.app` |
| `make dmg` | Builds the disk image that a release offers |
| `make run` | Builds it and replaces the copy that is running |
| `make test` | Runs the tests |
| `make lint` | Checks the formatting, as CI does |
| `make format` | Fixes the formatting |
| `make measure` | Weighs the running app over 30 seconds |

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how the parts fit together.

## The budget

Tare exists to be light, so weight is a feature with a budget. A pull request that touches sampling or drawing should say what `make measure` printed before and after. A change that makes Tare noticeably heavier needs a good reason, and "it is convenient" is not one.

Three rules follow from that:

- **Nothing runs unless someone is looking.** A reading belongs behind a `Demand`, and a covered window samples nothing.
- **No third-party dependencies.**
- **AppKit only.** The main window redraws hundreds of values every other second, and AppKit lets us touch only those that changed.

## Style

- `make format` settles formatting.
- Names carry the meaning. Comments say why, not what.
- Text in the app follows Apple's [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines): short, plain and in sentence case, except for titles and menu items.
- A new number needs a way to check it. Say in the pull request what you compared it with, for example `powermetrics`, `nettop` or Activity Monitor.

## Tests

Logic in `TareCore` comes with a test. Tests that read the real Mac may only check what holds on every Mac.

## Pull requests

Keep each one to a single change, and add a line to the *Unreleased* section of [CHANGELOG.md](CHANGELOG.md) if someone who uses Tare would notice it.

## Releases

For maintainers: set the version in `Resources/Tare-Info.plist` and the changelog, commit, and run `make dmg` on that commit. Open the image and try the app, then publish it with the same version. The notes include the checksum that `shasum -a 256 build/Tare.dmg` prints:

```bash
gh release create v1.0.0 build/Tare.dmg --title "Tare 1.0.0" --notes-file notes.md
```

By contributing, you agree that your work is published under the [MIT License](LICENSE). Only send code that you wrote or that has a compatible license, and never code from decompiled software.
