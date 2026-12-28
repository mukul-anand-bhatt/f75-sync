# F75 Sync

Music sync for the AULA F75 keyboard on a Mac, over Bluetooth.

F75 Sync is a small Mac app with a window and a menu bar icon. It listens to whatever your Mac is playing and lights up the keyboard in time with it.

> Unofficial project. Not affiliated with or endorsed by AULA. Use at your own risk.

## What works

| Keyboard | Bluetooth | USB cable | 2.4 GHz dongle |
|---|---|---|---|
| AULA F75 | Yes | Not yet | Not yet |

It does music sync only. It doesn't remap keys, record macros or change the keyboard's built-in effects.

## Requirements

- An Apple Silicon Mac with macOS 14.4 or later (developed on macOS 27; older versions are untested)
- Xcode or its Command Line Tools, to build the app

## Install

There is no prebuilt download yet. Run these from the project folder:

```sh
./build.sh
open "F75 Sync.app"
```

1. Connect the keyboard over Bluetooth.
2. Allow **system audio recording** when macOS asks.
3. Turn on F75 Sync in **System Settings > Privacy & Security > Input Monitoring**.
4. Quit F75 Sync, reopen it and play some music.

Rebuilding the app can make macOS ask for both permissions again.

## Effects

Update rates were measured over Bluetooth on one keyboard.

| Effect | What it does | Updates per second |
|---|---|---|
| Bass Pulse | The whole board pulses with the bass | about 29 |
| Color Blend | Bass is red, mids green, treble blue | about 27 |
| Beat Switch | New color on every beat | about 27 |
| Spectrum Bars | Equalizer bars across the keys | about 15 |
| Center Burst | Bass spreads out from the middle | about 9 |

Effects that light individual keys need more Bluetooth packets, so they update more slowly.

## Privacy

- Audio is analyzed in memory. It is never saved or sent anywhere.
- macOS requires Input Monitoring to open any keyboard. The app reads only the keyboard's reply to "which model are you?" and ignores keystrokes.
- The app makes no network connections.

## Safety

The app sends two commands: a model check and a temporary live color. It contains no code that writes settings or firmware, and it sends colors only after the keyboard identifies itself as an F75. When the music stops, it stops sending and the keyboard should return to its own lighting.

## Troubleshooting

The top of the window shows the current status. Closing the window doesn't stop the sync; click the Dock icon to bring it back.

| Status | Try this |
|---|---|
| Needs Input Monitoring permission | Turn it on in System Settings, then reopen the app |
| Keyboard not found on Bluetooth | Unplug the cable, switch the keyboard to Bluetooth and press a key |
| Waiting for sound | Play something, then check the system audio recording permission |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and the [protocol notes](docs/PROTOCOL.md).

## Credits

The lighting protocol was documented by the [OpenRGB](https://openrgb.org) community, in particular in [issue 5166](https://gitlab.com/CalcProgrammer1/OpenRGB/-/issues/5166). No OpenRGB code is used here. Built with [Claude Code](https://claude.com/claude-code).

## License

[MIT](LICENSE)
