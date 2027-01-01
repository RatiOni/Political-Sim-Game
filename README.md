# State of the Republic

A single-player political sandbox. You take charge of a fragile state that has
just left a collapsing union in 1993, and govern it, or oppose whoever does,
over a twelve-year campaign. A law has to get through parties, money,
ministries and regions before it changes anyone's life, and losing office does
not end the game.

This is an early playtest build. Ardenia is the country you play; earlier
builds used it as the game's working title.

## Play the playtest

1. Open the [Releases](../../releases) page and download the latest
   `State-of-the-Republic-<version>-win64.zip`.
2. Extract the whole ZIP, then run `State of the Republic.exe`. Nothing needs
   installing.
3. The build is not signed, so Windows may say "Windows protected your PC".
   Choose **More info**, then **Run anyway**, only if you downloaded the ZIP
   from the Releases page of this repository.

Needs Windows 10 or 11 and a window of at least 1280 x 720.

Saves and logs are kept in `%APPDATA%\Godot\app_userdata\Ardenia — Ministerial Wire`
(paste that into the Explorer address bar). The folder keeps the game's earlier
name, so campaigns from older builds still load. Deleting or replacing the game
folder does not remove them. The game sends nothing over the network.

## Build from source

The game is written in GDScript for [Godot 4.7.2](https://godotengine.org/).

- Open `godot/project.godot` in the Godot 4.7.2 editor and press Play.
- Tests: `bash godot/tools/run_tests.sh`, with `GODOT` set to your Godot
  console executable. A run ends with `NATIVE TESTS: N passed, 0 failed`.
