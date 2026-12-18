# Multiplayer setup for a friend

> **Unofficial personal scripts.** This is not VODKA and not FasterMP, and it isn't affiliated with either. It's a setup for one person I play with. If you're looking for VODKA, go to [skuza-oss/vodka](https://github.com/skuza-oss/vodka). For FasterMP, go to [fastermp.app](https://fastermp.app).

Play FasterMP multiplayer with a separate copy of VODKA. Your single-player VODKA and your story save stay exactly as they are.

## Setup (once)

1. **Install VODKA** the normal way: download `VODKA-Setup.exe` from the [VODKA releases](https://github.com/skuza-oss/vodka/releases/latest) and run it.
2. **Open VODKA.** On the **Play** page choose your game folder. Under **Runtimes** install the recommended files. On **PC Setup** click **Apply all recommended**.
3. **Play single player once** until you are in the game, then quit. This fills the shader cache that multiplayer will share.
4. **Close VODKA.** Press the Windows key, type `powershell`, press Enter, paste this line and press Enter:

   ```powershell
   irm https://raw.githubusercontent.com/Doodoocaca/friend-mp-setup/main/install.ps1 | iex
   ```

   When it says **Done!** you can close the window.

## Playing

You now have two icons on your desktop:

| Icon | What it is |
| --- | --- |
| **VODKA** | Single player. Your story save. No mods. |
| **VODKA Multiplayer** | FasterMP. Its own saves. Updates FasterMP every time you start it. |

- Single player works as before: open VODKA and press **Play**.
- For multiplayer, use the **VODKA Multiplayer** icon. It starts the game by itself, and when you quit the game its launcher window closes by itself too.
- Only one of them can be open at a time. Close single-player VODKA before you start multiplayer.
- In multiplayer, press **F8** to open the server browser.
- If the multiplayer launcher ever asks to import saves, choose **No**.

## If something is wrong

Close VODKA and paste the setup line from step 4 again. It repairs the multiplayer copy and never deletes saves.

## What the setup changes

- It copies the VODKA program to `%LOCALAPPDATA%\VODKA-Multiplayer`. It does not copy your saves.
- The copy keeps its saves in `%LOCALAPPDATA%\VODKA-Multiplayer\data`.
- The copy shares the shader cache with single player, so it doesn't take another ~20 GB.
- FasterMP goes only into the copy's `mods` folder. If FasterMP was in your single-player mods folder, the setup moves it out to `mods-moved-by-multiplayer-setup`.
- It adds the **VODKA Multiplayer** desktop shortcut.

To remove multiplayer: delete the `VODKA-Multiplayer` folder and the shortcut.
