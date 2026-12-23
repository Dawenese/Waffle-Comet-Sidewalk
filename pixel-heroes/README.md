# Pixel Heroes

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/pixel-heroes/loader.lua", true))()
```

Choose act and difficulty, then press **START FARMING**. Home toggles the panel. **STOP FARMING** pauses automation; **Unload / stop** removes it.

Version 1.2.0 includes a larger, responsive two-column dashboard with clear status, hover accents, and Start/Stop controls. **Every load starts paused**, including after teleport. Selections save automatically to `PixelHeroesFarm.settings.json` in the executor workspace; the running flag is never persisted. Old saved running flags are ignored and removed. The footer reports save success or failure.

Auto-aim selects the nearest enemy anywhere in the visible arena, removing the previous controller's 30-unit target-selection limit. Auto-fire uses the native weapon cadence; actual range and damage still apply. Movement runs after Roblox's default controller so it is not immediately overwritten.

AoE dodge detects rendered circle and lane warnings, acid puddles, boss shots, and shockwave rings. It evaluates escape directions and uses the game's dash with its normal cooldown. This is best-effort avoidance of visible warnings, not guaranteed invulnerability.

The **Crowd** card preference prioritizes Multishot and Piercing Rounds when offered. **Size** prioritizes real size upgrade cards. These only choose from the offered cards: the script does not grant/max all cards, teleport bullets, force 100 projectiles, or implement instant kills. No cosmetic projectile enlargement is included.

Also includes auto-start after pressing Start, portal choices, and repeat-run handling.

Verified live: GUI layout, paused startup, local saves, restored selections, migration of an old `enabled=true` file, auto-start, and paused GUI loading after transfer. The prior combat controller cleared wave 1 and reached boss wave 5 with auto cards active. MCP then disconnected during a return to the hub.

Version 1.2.0 compiles with Luau and passed 15 isolated checks of targeting, warning geometry, escape direction, disabled behavior, and card-menu suspension. Its updated movement, full-view targeting, and AoE dodging still need live validation. Teleport loading requires executor reinjection and working queue support; farming remains paused after loading.

See README.txt for setup details and validation history.
