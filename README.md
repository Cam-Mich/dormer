# Dormer

Play Windows Steam games on your Mac.

<img src="docs/library.png" width="560" alt="Dormer's library, showing Counter-Strike 2, Deadlock and Steam">

**You need:**

- A Mac with an M1 chip or newer
- macOS 14.6 or later
- At least 6 GB of free space, plus room for your games

## 1. Install Dormer

You only do this once.

1. Open the **Terminal** app. Paste this line and press Return:

   ```sh
   xcode-select --install
   ```

   Click **Install** in the window that appears, and wait for it to finish. If Terminal says the tools are already installed, go to the next step.

2. Paste these lines into Terminal and press Return:

   ```sh
   git clone https://github.com/Cam-Mich/dormer.git ~/dormer
   cd ~/dormer
   scripts/build-app.sh ~/Applications
   open ~/Applications/Dormer.app
   ```

Dormer opens after a minute or two. From then on, open it like any other app: press Command-Space and type "Dormer".

## 2. Set up Steam

1. If Dormer shows a message at the top, such as "Rosetta isn't installed", follow it first.
2. Click **Set Up Steam** and wait a few minutes.

   <img src="docs/setup.png" width="360" alt="Dormer setting up Steam, with a checklist of steps">

3. Click **Steam** in your library and sign in. The quickest way is to scan the QR code with the Steam app on your phone.
4. If macOS asks for permission, click **Allow**.

## 3. Play a game

1. Install a game in Steam, as you would on a PC.
2. Go back to Dormer. The game is now in your library.
3. Click it to play.

Some stutter is normal the first few times you play a game.

**Not every game works.** Single-player games have the best chance. Online games with strict anti-cheat, such as Call of Duty and Rainbow Six Siege, generally won't run. Before a big download, look the game up on [AppleGamingWiki](https://www.applegamingwiki.com) or [CrossOver's list](https://www.codeweavers.com/compatibility).

## If something goes wrong

| Problem | Try this |
|---|---|
| A game won't start or looks wrong | Change the **Graphics** setting, as shown below |
| Something is frozen | Right-click the game in Dormer, choose **Settings**, then click **Force Quit Everything** |
| Two "wine" icons appear in the Dock | This is normal. Both belong to Steam. |
| Voice chat doesn't work | This is a [known problem](https://github.com/Sikarugir-App/Sikarugir/issues/275) with no fix in Dormer yet |
| Dormer won't build | Install any **Command Line Tools** update in System Settings > General > Software Update, then try again |

**To change the Graphics setting:**

1. Right-click the game in Dormer and choose **Settings**.
2. Pick a different **Graphics** option.
3. Right-click the game again and choose **Quit**, then start it again.

<img src="docs/settings.png" width="400" alt="Dormer's settings, with the Graphics option at the top">

The setting applies to every game in that Steam, so change it back if another game stops working.

## Other Windows programs

Drag a program's installer (`.exe` or `.msi`) onto the Dormer window and follow the steps. Some programs won't work. Altium Designer, for example, needs extra fixes that Dormer doesn't include.

Dormer normally puts each program in its own *space*, a separate copy of Windows, so a problem in one can't break another.

## Before you play online

- **Your account could be at risk.** Game companies generally don't support playing this way. One player [reported Counter-Strike 2 cooldowns](https://github.com/Sikarugir-App/Sikarugir/issues/301). Consider using a separate account.
- **Windows programs can open your files**, including Documents and Desktop. Only install things you trust.

## Update or remove Dormer

**To update,** quit Dormer and paste this into Terminal:

```sh
cd ~/dormer && git pull && scripts/build-app.sh ~/Applications
```

**To remove it,** right-click each space in Dormer's sidebar, choose **Settings**, then **Move to Trash**. This deletes the games inside it too. Then delete `Dormer` from the Applications folder inside your home folder, and the `dormer` folder.

---

Dormer is a simpler front end for [Sikarugir](https://github.com/Sikarugir-App/Sikarugir), which does the hard part. It isn't affiliated with Sikarugir, Valve, Apple or Microsoft. Want to change or improve it? See [How Dormer works](CONTRIBUTING.md).
