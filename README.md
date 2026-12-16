# Waffle Comet Sidewalk

Run this line again to load the latest published version. It executes code from this public repository. Review the source before running.

~~~lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/Animemon.lua", true))()
~~~

The panel starts paused. F8 starts or pauses, Insert shows the panel, F6 toggles farming, and F7 toggles questing. A newer version appears in the header after a periodic check. Reload between encounters. Battle history and move memory stay in your local workspace.

## Rollback

Replace /main/ with a version tag in the raw URL. This example pins the first build.

~~~lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/v8.0.0/Animemon.lua", true))()
~~~

## Version 8.1.0

- **Explore > Nearest Center** walks to a healing Center using the fewest mapped crossings. It pauses inside. The button does not buy travel or request healing.
- **Dex** lists missing species. Open the game's Dex, choose Entries and Caught, and view each page until the total matches. Repeat after reloading. Evolutions share one species. Locations and percentages use grass encounter weights. Availability can vary with story progress.
- **Auto hunt missing species** starts travel and collection. It favors a high share of missing species and fewer crossings. It moves on when the area is complete. Stop the trip from Dex. Only use this if you want to spend orbs. It tries up to three eligible orbs at full HP, never uses Supreme Orbs, keeps all copies and pauses on already-owned rares.
- **Stats** shows active raid time, wins, losses, coins per hour and drops. Rates appear after one active minute. The watchdog rechecks stalled jobs at one and two minutes and pauses at three. F8 controls the master pause.
- Settings use a local per-player JSON file when file access is available. Jobs always start paused. The tracker needs a fresh Caught scan each load.

## Building

Edit the files in src. These are ordered Luau source modules sharing lexical scope in the generated script. The build order lives in build.py. Run `python build.py`, then `python build.py --check`. Commit the generated Animemon.lua alongside the sources. The one-line loader fetches only that file.
