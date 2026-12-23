# Pixel Heroes

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/pixel-heroes/loader.lua", true))()
```

Choose act and difficulty, then press **START FARMING**. Right Ctrl toggles the panel. **STOP FARMING** pauses automation; **Unload / stop** removes it.

Version 1.1.0 includes a larger, responsive two-column dashboard with clear status, hover accents, and Start/Stop controls. **Every load starts paused**, including after teleport. Selections save automatically to `PixelHeroesFarm.settings.json` in the executor workspace; the running flag is never persisted. Old saved running flags are ignored and removed. The footer reports save success or failure.

Includes auto-start after pressing Start, input-based auto-aim and attack, movement, card preferences, portal choices, and repeat-run handling. The **Crowd** card preference prioritizes Multishot and Piercing Rounds when offered. It does not grant upgrades or teleport bullets.

Verified live: compilation, GUI layout, paused startup, local saves, restored selections, and migration of an old `enabled=true` file. Auto-start was previously verified in Act 1 Normal. Combat, teleport loading, and repeat runs remain unverified. Teleport loading requires executor reinjection and working queue support; farming remains paused after loading.

See README.txt for setup details and validation history.
