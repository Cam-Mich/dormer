# How Dormer works

Notes for anyone who wants to change Dormer. To install and use it, see the [README](README.md).

## Build and test

You need Apple's Command Line Tools, but not Xcode.

```sh
swift build        # build everything
scripts/test.sh    # run the tests
DORMER_ROOT=/tmp/spaces .build/debug/dormer-cli create Trial --steam   # full setup in a throwaway folder
```

| Folder | What it does |
|---|---|
| `Sources/DormerCore` | Finds and creates spaces, reads Steam's library, starts programs |
| `Sources/Dormer` | The Mac app (SwiftUI) |
| `Sources/dormer-cli` | A small command-line version for testing |

To redraw the README's pictures, run `DORMER_SHOTS=/some/folder .build/debug/Dormer`.

## Where things are stored

Sikarugir Creator uses these folders too.

- `~/Applications/Sikarugir`: spaces, including installed games
- `~/Library/Application Support/Sikarugir`: downloaded parts

## Choices that aren't obvious from the code

- **Nothing from other projects is included.** Dormer downloads the engine, template and setup scripts from their own projects and checks each against a fixed fingerprint in `Components.swift`. To move to a newer version, change the address and fingerprint there, then test a full setup.
- **The engine is 10.0, not 11.0**, because [Steam's window has been reported as solid black on 11.0](https://github.com/Sikarugir-App/Sikarugir/issues/303).
- **New spaces are set up without Sikarugir's launcher**, which [hangs while any other space is open](https://github.com/Sikarugir-App/Sikarugir/issues/322).
- **Programs are started through small `.bat` files** passed to Sikarugir's launcher, so they get its graphics settings whether or not the space is already open.
- **The engine depends on Rosetta**, which Apple plans to scale back after macOS 27.

Know of a lasting problem with a program? Add it to `KnownIssues.swift` with a link, and it appears in that program's right-click menu.

## Sharing builds

Dormer isn't notarized by Apple, so macOS blocks a copy that you send to someone. They can allow it in **System Settings > Privacy & Security** by clicking **Open Anyway**.

Don't share finished spaces. They contain Apple software that can't be redistributed, along with your own files.

## Credits

Built on [Sikarugir](https://github.com/Sikarugir-App/Sikarugir), [Wine](https://www.winehq.org), [winetricks](https://github.com/Winetricks/winetricks), [DXMT](https://github.com/3Shain/dxmt), [DXVK](https://github.com/doitsujin/dxvk) and Apple's Game Porting Toolkit. Each has its own license.
