# Maintaining (for the host)

Your friend's **VODKA Multiplayer** shortcut runs `play-multiplayer.ps1`. Each start it reads `current.json` from this repo (through the GitHub API, so there's no cache delay) and installs the FasterMP build named there before opening VODKA. Without internet it starts with what he has.

## Picking his FasterMP build

```bash
./publish.sh official
```
He gets the official FasterMP build from https://fastermp.app/download (the script reads `downloads/update.json` and checks the checksums). Builds up to 198 try to update themselves from GitHub, which is gone, so the script is what moves him to a new build.

```bash
./publish.sh custom
```
Uploads `~/Projects/vodka-mp/vodka/mods/sixm.dll` (and `sixm_host.dll` if it's there) as a release of this repo and points him at it. His SixM self-update is switched off (`no-update.txt` in `%LOCALAPPDATA%\larp\mods-data\sixm`), so he stays on that build. Options: `--label p11.197-63`, `--note "text"`, or a different mods folder.

```bash
./publish.sh custom --label older-build
```
Rolls back to an earlier build. Its release stays on GitHub, so this reuses it.

```bash
./publish.sh note "Server is down tonight"
```
Shows him a line when he starts. Use `""` to clear it.

```bash
./publish.sh status
```
Prints current.json.

## Changing the start script

Edit `play-multiplayer.ps1`, raise `$ScriptVersion`, then run `./publish.sh script`. His copy replaces itself at the next start. This only works if the new script parses, so test it on Windows first if you can. Changes to `install.ps1` reach him only when he runs the setup line again.

## How the separation works

- `install.ps1` copies the VODKA program folder of his installed VODKA. It skips `data`, `cache`, `mods`, `launcher-config.json` and `Uninstall.exe`. The copy goes to `%LOCALAPPDATA%\VODKA-Multiplayer`, with `vodka-portable.txt` so the copy keeps its own launcher settings.
- Its `launcher-config.json` starts as a copy of his single-player one, with these paths changed:
  - `paths.dataDir` points to the copy's own `data` folder, so saves are separate. `settings.ini` is copied over once for the same in-game options.
  - `paths.cacheDir` points to the single-player cache, so the cache is shared. Mod settings don't affect VODKA's pipeline-cache key (`LARP_MODS_DIR` and `LARP_NO_MODS` are ignored in `crates/larp-gpu/src/pipeline/manifest.rs`).
  - `paths.larpExe` and `paths.shaderReplace` point to the copy.
  - `paths.modsDir` is empty.
- The copy updates itself through its own launcher, like single player does. They could end up on different VODKA versions. Re-running the setup copies the single-player version again.
- Only one VODKA launcher can be open per Windows user, even across the two installs (`launcher/src-tauri/src/instance.rs`). Opening a second one just brings the open one to the front. So after starting, the script runs a hidden copy of itself (`-Watch`). It waits until the multiplayer `vodka.exe` has run and has been gone for 30 s, then closes the multiplayer launcher window. If the window doesn't close within 15 s, it ends the process, unless a game is running again. Without this, his normal VODKA icon would bring up the leftover multiplayer window. One catch: if the game crashes, the launcher's error screen also closes after 30 s.
- Don't let him use the official SixM Windows launcher. It finds VODKA through the single-player launcher's settings and would install SixM into single player.

## Not tested yet

These scripts were written on Linux and have not run on Windows yet. Test them on Windows, or with him, before relying on them.
