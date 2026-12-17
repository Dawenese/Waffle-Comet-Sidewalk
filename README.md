# Waffle Comet Sidewalk

Run this line again to load the latest published version. It executes code from this public repository. Review the source before running.

~~~lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/Animemon.lua", true))()
~~~

The panel starts paused. F8 starts or pauses, Home shows the panel, F6 toggles farming, and F7 toggles questing. A newer version appears in the header after a periodic check. Reload between encounters. Battle history and move memory stay in your local workspace.

## Rollback

Replace /main/ with a version tag in the raw URL. This example pins the first build.

~~~lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/v8.0.0/Animemon.lua", true))()
~~~

## Version 8.2.11

- Six sidebar sections group related controls. Press Home to show or hide the panel.
- In Explore, open Farm area and choose a destination. Areas are sorted by highest wild level. Center transfers are marked with their 5,000-coin cost. Press F6 to start or cancel. Current grass keeps you in place without zone travel.

## Version 8.2.10

- Walking and supported battle buttons work in the background. The PC scan uses an in-game virtual click for Summary and releases the Move selection before reading IVs.
- Route 03 can cross the story trigger on the way to Wisteria Village. Box scans check portraits, show slot progress and rank by perfect IV count, then total IVs.

## Version 8.2.9

- Dex shows your current area, hunt target and local missing species. Starting ordinary Farm clears stale hunt state. Zone Travel can route through Centers for 5,000 coins.
- Background movement waits for Roblox focus. Supported battle buttons can still run directly while unfocused.
- Adds Swamp Demon Box recognition, wild PP conservation, passive adjustments and shared Easy Itachi matchup hints.
- Preview types and EVs for #202–227 help identify forms. Spawn locations remain unconfirmed.

## Version 8.2.8

- Dex Hunter avoids the shared crafting-room loop and uses Shunpo to cross the two Dangai gaps. The route requires the story unlocks. If you enter nighttime Karakura, Dex prioritizes missing Kashimo. Automatic missing-species hunts also catch missing wild species during travel. Manually selected areas and IV hunts keep their limits.
- Dex watches 25 unresolved lines for normal wild sightings during area farming. A matching observation adds an area hint for this game version. It never marks an entry caught.
- For troubleshooting, reproduce the problem and send the latest YYYY-MM-DD-dex.jsonl from the executor workspace under AnimemonBattles_<your user ID>. Dates use UTC. The trace includes map and tile, route attempts, catch attempts, status and periodic progress. Check its contents before sharing. If file access is unavailable, send a screenshot of Activity.

## Version 8.2.7

- HOME replaces Insert for showing and hiding the panel. F8 still starts and pauses automation.
- Dex Hunter avoids the blocked Dangai crossing while the map shows a solid barrier.
- Catch results include the orb, attempt number and target HP when matched to a throw. History loading skips map snapshots and continues past unreadable daily files.

## Version 8.2.6

- Garganta travel selects Urahara’s camp on the camp route when both destination labels match.

- Dex shows wiki leads for Michikatsu, Yoriichi, Rimuru, Tomioka and Enel when no wild route is available. These hints never trigger a trade, purchase or raid.

## Version 8.2.5

- When Patience runs out, collection and rare hunts reuse suitable orbs from the bag. They favor matching bonuses, then Haki, Ninja and ordinary stock. Lightning gets first-turn priority and is saved for last on later turns. A failed throw no longer disqualifies an entire stack. The script checks the selected item and its stock before throwing. Supreme is always excluded.

## Version 8.2.4

- Automatic hunts skip a quest gate after two unsuccessful crossings with dialogue. A fresh hunt retries the gate so newly unlocked areas remain accessible. Cave routing now tries ordinary walking past cleared story events on maps without grass.

## Version 8.2.3

- Dex Hunter can use Center portals to Wisteria and Karakura for disconnected routes or to save more than six hops. **Each confirmed transfer spends 5,000 in-game coins.** Automatic hunts skip Hosu streets, check for stalled movement after 12 seconds, and switch areas after 60 seconds of walking without encounters. Some story paths still require progression.
- Enable **Auto Catch** before starting a hunt to include owned wild Alphas, Shinies and Shiny Alphas during travel and farming. They get orbs only, even at full HP. Patience can repeat until caught or depleted. Supreme Orbs are excluded.
- Battle switches when no damaging attack can connect. In wild battles it can save the last three PP when an equally accurate alternative has repeated one-shot results or a large estimated damage margin. Enemy Intel shows base EV rewards for identified forms. Equipment bonuses are excluded.
- The panel temporarily clears covered team selections. Dex Hunter checks the lane again after Box delivery.

## Version 8.2.2

- **Dex > Auto hunt missing** scans your Caught pages when needed and goes back for skipped entries. Counts group evolutions by species line and exclude unnumbered legacy entries. Some species have no verified wild route.
- **Automatic hunting** can use cave floors, retry known story crossings and switch areas when a route is blocked or after 32 battles without a catch. Trainer fights use battle moves and skip capture.
- **Dex ownership** comes from your current account. Caught includes previously released heroes. The script starts with an empty list each time. Shared logs never set ownership.
- **Dex > Choose area** limits hunting to the selected encounter area. Open the **Missing only** dropdown to select a single-species IV target or a fixed catch count. Target hunts return to a Center after each catch to check for six IVs of 31. Check free storage before starting. All modes keep every catch and choose Send to Box when offered.
- **Stats > Box Organize** groups stored copies by species on demand. **Check Box IVs** reads summaries without moving heroes. Pause and open Box 1 in Move mode at the Center PC first. These tools cover the first eight unlocked Boxes and stop if they cannot verify a page or selection.
- **Store** lists all eligible orbs. Selecting one starts a trip when a vendor is mapped. Open a shop manually for unverified sellers. If a long route is blocked, transfer to a nearby Center and try again. Max accounts for coins and current stock up to 199. Review the total before confirming. Orders use at most 99 per batch. The next batch requires verified coin and stock changes. The shop closes after a completed order.
- Movement keeps the mount active. Farming saves its grass lane for a return after a team wipe. Collection continues through forced send-outs.

## Other features

- **Explore > Nearest Center** walks to a healing Center using the fewest mapped crossings. It pauses inside. The button does not buy travel or request healing.
- **Dex** lists missing species. Open the game's Dex, choose Entries and Caught, and view each page until the total matches. Repeat after reloading. Evolutions share one species. Locations and percentages use grass encounter weights. Availability can vary with story progress.
- **Auto hunt missing species** starts travel and collection. It favors a high share of missing species and fewer crossings. It moves on when the area is complete. Stop the trip from Dex. Only use this if you want to spend orbs. It uses situational orbs and can repeat Patience until caught or depleted, never uses Supreme Orbs, keeps all copies and pauses on already-owned rares.
- **Stats** shows active raid time, wins, losses, coins per hour and drops. Rates appear after one active minute. The watchdog rechecks stalled jobs at one and two minutes and pauses at three. F8 controls the master pause.
- Settings use a local per-player JSON file when file access is available. Jobs always start paused. The tracker needs a fresh Caught scan each load.

## Building

Edit the files in src. These are ordered Luau source modules sharing lexical scope in the generated script. The build order lives in build.py. Run `python build.py`, then `python build.py --check`. Commit the generated Animemon.lua alongside the sources. The one-line loader fetches only that file.
