# F75 Sync

Music sync for the AULA F75 keyboard on a Mac, over Bluetooth or the cable.

F75 Sync is a small Mac app with a window and a menu bar icon. It listens to whatever your Mac is playing and lights up the keyboard in time with it.

> Unofficial project. Not affiliated with or endorsed by AULA. Use at your own risk.

## What works

| Keyboard | Bluetooth | USB cable | 2.4 GHz dongle |
|---|---|---|---|
| AULA F75 | Yes | Experimental: one keyboard accepts the colors, but how each effect looks still needs checking | Not yet |

If the keyboard answers over the cable, the app uses that. Otherwise it uses Bluetooth.

It does music sync and shows simple info on the keys. It doesn't remap keys, record macros or change the keyboard's built-in effects.

## Requirements

- An Apple Silicon Mac with macOS 14.4 or later (developed on macOS 27; older versions are untested)
- Xcode or its Command Line Tools, to build the app

## Install

There is no prebuilt download yet. Run these from the project folder:

```sh
./build.sh
open "F75 Sync.app"
```

1. Connect the keyboard over Bluetooth, or plug it in and switch it to wired mode.
2. Allow **system audio recording** when macOS asks.
3. Turn on F75 Sync in **System Settings > Privacy & Security > Input Monitoring**.
4. Quit F75 Sync, reopen it and play some music.

Rebuilding the app can make macOS ask for both permissions again. To avoid that, run `./local-signing.sh` once before building. It creates a signing certificate that exists only on your Mac.

## Effects

Update rates were measured over Bluetooth on one keyboard.

| Effect | What it does | Updates per second |
|---|---|---|
| Bass Pulse | The whole board pulses with the bass | about 29 |
| Color Blend | Bass is red, mids green, treble blue | about 27 |
| Beat Switch | New color on every beat | about 27 |
| Rainbow Bars | Eight bars from bass to treble, each its own color | about 8 |
| Spectrum Bars | Equalizer bars across the keys | about 15 |
| Center Burst | Bass spreads out from the middle | about 9 |
| Jump Game | A little runner that jumps pipes and bumps blocks. Needs no music | about 10 |
| Water Waves | Blue water in the lower half with waves along the surface. Needs no music. Smoothest over the cable | about 8 |

These ten also play by themselves, with no music. Their Bluetooth speed hasn't been measured yet.

| Effect | What it does |
|---|---|
| Snake | Finds its own way to red food, grows, then starts again |
| Brick Duel | Two side paddles hit a ball back and forth through a colored wall |
| Falling Blocks | Shapes drop and stack, and full rows flash and clear |
| Space Battle | A ship shoots down rows of aliens |
| Dot Muncher | Eats a trail of dots with a ghost behind it, then chases the ghost back |
| Aquarium | Colored fish and rising bubbles |
| Heart Monitor | A green pulse line sweeps across |
| Rocket Launch | A countdown on the number keys, then liftoff |
| Campfire | Flickering flames and sparks over a row of logs |
| Thunderstorm | Dark clouds, rain and sudden lightning |

Effects that light individual keys need more Bluetooth packets, so they update more slowly. Over the cable, Spectrum Bars and Center Burst use a different color for each key.

## Info on the keys

The keys can spell out the **time**, **weather temperature**, your **Mac's battery** and **CPU load**, either when the music stops or all the time. There are two styles:

- **Number Keys** lights the keys printed with the answer. For 10:48, F10 glows blue, `4` pink and `8` green. A digit that repeats, as in 10:44, is white. `T`, `B` or `C` in white means temperature, battery or CPU. Best for solid keycaps.
- **Big Digits** draws one large digit at each end of the board, where the outer keys line up. The hour is a blue F-key and the two digits are the minutes.

Lighting the keys all the time uses more keyboard battery and may keep the keyboard from sleeping.

## Privacy

- Audio is analyzed in memory. It is never saved or sent anywhere.
- macOS requires Input Monitoring to open any keyboard. The app reads only the keyboard's reply to "which model are you?" and ignores keystrokes.
- The app goes online only if you turn on Weather and enter a city. It then sends that city name to [Open-Meteo](https://open-meteo.com/) and uses the coordinates it returns to get the temperature. It never asks for your Mac's location.

## Safety

The app sends two commands: a model check and a temporary live color. It contains no code that writes settings or firmware, and it sends colors only after the keyboard identifies itself as an F75. When there is no music and no info to show, it stops sending and the keyboard should return to its own lighting.

## Troubleshooting

The top of the window shows the current status. Closing the window doesn't stop the sync; click the Dock icon to bring it back.

| Status | Try this |
|---|---|
| Needs Input Monitoring permission | Turn it on in System Settings, then reopen the app |
| Keyboard not found | For Bluetooth, switch the keyboard to Bluetooth and press a key. For the cable, plug it into the Mac and switch it to wired mode |
| Waiting for sound | Play something, then check the system audio recording permission |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and the [protocol notes](docs/PROTOCOL.md).

## Credits

The lighting protocol was documented by the [OpenRGB](https://openrgb.org) community, in particular in [issue 5166](https://gitlab.com/CalcProgrammer1/OpenRGB/-/issues/5166). No OpenRGB code is used here. Built with [Claude Code](https://claude.com/claude-code).

Weather data by [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). Its free service is for non-commercial use.

## License

[MIT](LICENSE)
