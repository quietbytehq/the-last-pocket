# Microsoft Store (MSIX) build

The Store build is the same Windows x86-64 export as the ZIP download, wrapped
in an MSIX package. Game code is identical; nothing is switched on or off for
the Store.

## How it is built

1. `tools/build-windows.sh` exports the game (shared with the ZIP build).
2. `tools/build-msix.ps1` stages the export with `packaging/msix/AppxManifest.xml`
   and the tile images, indexes the images with `makepri`, and packs with
   `makeappx` from the Windows SDK.
3. `.github/workflows/msix.yml` runs both on `windows-latest` and uploads the
   package as the workflow artifact `TheLastPocket-msix-x64`.

The package is **unsigned on purpose**: Microsoft signs it during Store
certification. No certificate or secret is stored in this repository.

`makeappx` was chosen because it is Microsoft's own packer, ships with the
Windows SDK already present on GitHub's Windows runners, needs no third-party
tool and is fully scriptable. Godot's own UWP/AppX exporter no longer exists in
Godot 4, and the MSIX Packaging Tool is interactive.

## Identity and version

Identity values come from the Partner Center **game** product "Last Pocket"
(Store ID 9NWBK42QG8V3) and must not be edited. An earlier submission as an app
product was rejected under Store policy 10.1.21, which requires games to be
created as game products, so the identity changed in January 2027:

| Field | Value |
| --- | --- |
| Identity Name | `QuietByteHQ.LastPocket` |
| Identity Publisher | `CN=0C2E3B3A-6B61-47C1-BC6A-1B5F1B2C4E2F` |
| DisplayName | `Last Pocket` |
| PublisherDisplayName | `QuietByteHQ` |

The Start-menu and tile name (`uap:VisualElements`) stays `The Last Pocket`,
the title shown in the game.

The package version is the game version plus `.0` (game `0.8.2` becomes
`0.8.2.0`), read from `project.godot` at build time. The version shown in the
game is unchanged.

## Capabilities

| Capability | Why it is declared |
| --- | --- |
| `runFullTrust` | The game is a classic Win32 desktop program (Godot export). |
| `privateNetworkClientServer` | LAN play: one PC hosts and the other joins over UDP on the local network, and both send and receive local discovery broadcasts. |
| `internetClient` | Optional global scoreboard: one outbound HTTPS request to `lastpocket.quietbytehq.uk` when the player chooses to share a qualifying score. |

Nothing else is declared. The game accepts no connections from the internet,
so `internetClientServer` is not used.

## Where saves and settings go

The game writes only to its user-data folder
(`%APPDATA%\godot\app_userdata\QuietByte Billiards`): `settings.cfg`,
`lan.cfg`, `top_ten.json`, `profile\` and `saves\tournament-NN.save`. It writes
nothing beside its executable.

Where that folder really lives depends on what was on the PC first. Windows
only redirects it into the package when the top-level `%APPDATA%\godot` folder
does not already exist. Both cases were observed in CI on Windows 10.0.26100
(runs 51134618746 and 51136529545):

- **No `%APPDATA%\godot` folder yet (a fresh PC).** Windows redirects the data
  into the package:
  `%LOCALAPPDATA%\Packages\QuietByteHQ.LastPocket_<id>\LocalCache\Roaming\godot\app_userdata\QuietByte Billiards`.
  It is kept across launches and updates, and Windows removes it when the game
  is uninstalled.
- **`%APPDATA%\godot` already exists.** That is the case when the ZIP version
  of this game, the Godot editor or another Godot game has run on the PC. The
  Store version then reads and writes the normal
  `%APPDATA%\godot\app_userdata\QuietByte Billiards` folder. Saves from the ZIP
  version carry over, and the data stays behind after an uninstall.

In both cases settings, championship saves and the profile persist across
launches and updates. The redirection only applies when the game is started
as the installed app (Start menu, tile); running the installed `.exe` by its
file path bypasses it.

One difference from the ZIP build: the ZIP lets players drop their own MP3
files into the `audio` folder beside the executable. A Store install is
read-only, so that folder cannot be changed there; the bundled music plays as
normal.

## Updates

The game has no update check in any build. The Store delivers updates.

## What the game sends

- **No analytics, telemetry, advertising or crash reporting.**
- **Global scoreboard (optional).** After a qualifying 8-ball championship
  score the player chooses between sharing it and keeping it local; the choice
  is remembered. Sharing sends the entered name (up to 12 characters), the
  score, the mode and the game version to `lastpocket.quietbytehq.uk`. The
  server sees the sender's IP address like any website and stores only a salted
  hash of it for rate limiting. Shared names and scores are public. Scores are
  self-reported and not verified.
- **Global Top 100 button.** Opens the scoreboard website in the default
  browser; the browser then talks to that site.
- **LAN play.** No account and no server. While hosting, the game announces
  the table on the local network (session name, host nickname, avatar, a small
  thumbnail of the profile picture, game version and port). The two players exchange nicknames, the chosen avatar or the imported
  profile picture (reduced to 256x256), and match data. Both PCs can see each
  other's local IP address. LAN results are not uploaded.

## What CI checks

`tools/test-msix-install.ps1` signs throwaway copies of the package with a
self-signed certificate made on the runner and installs one. It starts two
installed instances inside the package context and plays a short LAN match
between them over loopback, checks that the game data lands in the
package-private folder on a clean profile and that nothing changes in the
install folder, relaunches, then installs a higher version over it and checks
the data is still there. The uploaded artifact itself is never signed.

Not covered by CI: a windowed launch on real graphics hardware, sound, a
controller, two physical PCs, and Store certification itself.
