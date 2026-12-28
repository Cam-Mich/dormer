# Dormer

A friendlier way to run Windows games and programs on an Apple silicon Mac.

![Dormer's library, showing Counter-Strike 2, Deadlock and Steam](docs/library.png)

- **One click sets up Steam.** It takes about three minutes after the download, with no Terminal.
- **Your games in one place.** Installed Steam games show up with their artwork and a Play button.
- **Other Windows programs too.** Drop an `.exe` or `.msi` installer onto the window.
- **Problems stay contained.** Each *space* is its own copy of Windows, so breaking one doesn't break the rest.

Dormer is an interface for [Sikarugir](https://github.com/Sikarugir-App/Sikarugir), which does the hard part. It is not affiliated with Sikarugir, Valve, Apple or Microsoft.

## What you need

- A Mac with Apple silicon (M1 or newer) and macOS 14.6 or later
- Rosetta. Dormer tells you how to install it if it's missing.
- About 4 GB per space, plus room for your games

## Install

Dormer isn't notarized by Apple, so the simplest route is to build it yourself. You need Apple's Command Line Tools (`xcode-select --install`), but not Xcode.

```sh
git clone https://github.com/Cam-Mich/dormer.git
cd dormer
scripts/build-app.sh ~/Applications
open ~/Applications/Dormer.app
```

If someone sends you a built copy, macOS will block it the first time. Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**. Only do this for a copy from someone you trust.

## Use

1. Click **Set Up Steam** and wait for it to finish.
2. Open **Steam** from the library and sign in. The QR code in the Steam phone app is the easiest way. If macOS asks for permission, click **Allow**.
3. Install a game in Steam. It appears in Dormer, ready to play.

Expect some stutter the first few times you play a game, while its graphics are prepared for your Mac.

If a game looks wrong or won't start, open the space's **Settings**, try a different **Graphics** option, then quit and reopen the space.

## Good to know

- **Online games can carry a risk.** Game companies generally don't support playing this way, and anti-cheat systems may react to it. One player [reported CS2 cooldowns](https://github.com/Sikarugir-App/Sikarugir/issues/301) with the same engine Dormer uses. Consider using a separate account.
- **Some games won't run at all**, especially those with kernel-level anti-cheat.
- **Not every desktop program works.** Altium Designer, for example, needs extra fixes that Dormer doesn't include.
- **Voice chat may not work.** This is a [known engine bug](https://github.com/Sikarugir-App/Sikarugir/issues/275).
- **Windows programs can see your files.** They can reach folders such as Documents and Desktop, so only install things you trust.
- **This has a shelf life.** The engine depends on Rosetta, which Apple plans to scale back after macOS 27.

## Remove

Open a space's **Settings** and choose **Move to Trash**, then delete Dormer. Everything is stored in two folders, which Sikarugir Creator also uses:

- `~/Applications/Sikarugir`: your spaces, including installed games
- `~/Library/Application Support/Sikarugir`: downloaded parts

## How it works

| Folder | What it does |
|---|---|
| `Sources/DormerCore` | Finds and creates spaces, reads Steam's library, starts programs |
| `Sources/Dormer` | The Mac app (SwiftUI) |
| `Sources/dormer-cli` | A small command-line version for testing |

Dormer downloads the engine, template and setup scripts from their own projects and checks each against a fixed fingerprint in `Components.swift`. To move to a newer version, change the address and fingerprint there, then test a full setup.

A few choices that aren't obvious from the code:

- **The engine is 10.0, not 11.0**, because [Steam's window has been reported as solid black on 11.0](https://github.com/Sikarugir-App/Sikarugir/issues/303).
- **New spaces are set up without Sikarugir's launcher**, which [hangs while any other space is open](https://github.com/Sikarugir-App/Sikarugir/issues/322).
- **Programs are started through small `.bat` files** passed to Sikarugir's launcher, so they get its graphics settings whether or not the space is already open.

```sh
swift build        # build everything
scripts/test.sh    # run the tests
DORMER_ROOT=/tmp/spaces .build/debug/dormer-cli create Trial --steam   # full setup in a throwaway folder
```

Know of a lasting problem with a program? Add it to `KnownIssues.swift` with a link, and it appears in that program's right-click menu.

## Credits

Built on [Sikarugir](https://github.com/Sikarugir-App/Sikarugir), [Wine](https://www.winehq.org), [winetricks](https://github.com/Winetricks/winetricks), [DXMT](https://github.com/3Shain/dxmt), [DXVK](https://github.com/doitsujin/dxvk) and Apple's Game Porting Toolkit. None of them are included in this repository. Each has its own licence, and Apple's does not allow redistribution, so please don't share finished spaces with other people.
