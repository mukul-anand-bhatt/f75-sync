# Contributing

Bug reports, effects and support for more keyboards are welcome.

## Build and test

```sh
./build.sh                                                               # build, then run the self-tests
"F75 Sync.app/Contents/MacOS/F75Sync" --selftest                         # self-tests only, no keyboard needed
"F75 Sync.app/Contents/MacOS/F75Sync" --effect-test "Spectrum Bars"      # 6 seconds on a real keyboard
"F75 Sync.app/Contents/MacOS/F75Sync" --info-test London                 # each kind of info on a real keyboard
```

Play some music during an effect test, and quit the app first.

## Where things are

| File | Job |
|---|---|
| `Sources/Protocol.swift` | Packets and the key map |
| `Sources/Layout.swift` | Where each key physically sits |
| `Sources/Keyboard.swift` | Cable and Bluetooth connection, model check |
| `Sources/AudioTap.swift` | System audio capture |
| `Sources/Analyzer.swift` | Bass, mids, treble and beat detection |
| `Sources/Effects.swift` | Effects |
| `Sources/Info.swift` | Time, weather, battery and CPU on the keys |
| `Sources/Animations.swift`, `Sources/JumpGame.swift`, `Sources/Waves.swift` | Animations that need no music |
| `Sources/Engine.swift` | The main loop |
| `Sources/Window.swift` | Window, live keyboard view and saved choices |
| `Sources/main.swift` | App startup and menu bar icon |

## Rules that protect people's keyboards

- Only add commands that set temporary live colors or read information. No firmware or settings writes.
- Keep the model check. Never send colors to a keyboard that hasn't been identified.
- Add a keyboard only after testing on the real thing. Say which model, connection and macOS version you used.
- Don't commit vendor installers, or images and text taken from them.
- Never read or log keystrokes.
