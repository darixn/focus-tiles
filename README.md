# Focus Tiles

A free, open source macOS menu bar app that launches your apps and puts every window back
where it belongs. Built with a 32:9 ultrawide in mind, and works on a laptop panel too.

**Website:** https://darixn.github.io/focus-tiles/

## Features

- **Layouts:** capture the windows on screen, then restore them in one click or with a shortcut
- **Desktops:** switching layouts hides the other layouts' apps
- **Monitors:** a separate arrangement for each monitor setup
- **Editor:** drag and resize tiles, with presets
- **Snapping:** halves, thirds, quarters and more, by shortcut or by dragging
- **Focus:** dim other windows, run timed sessions, pick a layout from a macOS Focus
- **App rules:** send an app's new windows to the same spot
- **Import and export:** one validated JSON file

## Build and install

You need macOS 14 or later, the Swift toolchain and a code signing certificate. A free
"Apple Development" certificate works. Building the Focus Filter also needs full Xcode.

```sh
scripts/install.sh
open ~/Applications/"Focus Tiles.app"
```

Grant Accessibility permission when asked; the app needs it to move windows.

## Privacy

No network calls, telemetry or auto-updater, and no third-party dependencies. Public macOS
APIs only. Window titles are never stored or logged.

## Development

```sh
swift test
```

See [CLAUDE.md](CLAUDE.md) for the architecture and constraints.

## License

[MIT](LICENSE)
