Pixel Heroes Auto Farm — v1.2.0

Inject:
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/pixel-heroes/loader.lua", true))()

Every load starts PAUSED, including after server transfer. Press START FARMING
when ready. Home toggles the panel. Drag the title to move it. Unload removes
the controller. STOP FARMING pauses automation.

Selections save automatically to PixelHeroesFarm.settings.json in the executor
workspace. The running flag is never saved/restored. Older enabled=true files
are migrated automatically. The footer reports save success or failure.

Targeting: selects the nearest enemy in the visible arena and fires using the
native weapon cadence. Weapon range and damage remain unchanged.
Movement: applies after Roblox's default controller to avoid being overwritten.
AoE dodge: detects visible circle/lane warnings, acid, boss shots, and shockwave
rings; chooses escape directions and uses the normal dash cooldown. Avoidance
is best-effort and does not guarantee survival.

Card preferences: Damage, Survival, Crowd, Size, First, or Manual. Crowd favors
Multishot and Piercing Rounds; Size favors real size upgrades when offered.
No card grants, instant kills, bullet teleporting, forced 100 projectiles, or
cosmetic-only projectile enlargement are included.

BossRush uses its own pad; act/difficulty apply to Solo/Infinite. Locked acts
remain locked. Teleport loading needs executor reinjection and queue support.
The GUI may reload on transfer, but farming stays off until Start is pressed.

Verified live: GUI, startup paused, local saves, restored selections, migration
of old enabled=true settings, auto-start, and paused GUI after transfer. The
prior combat controller reached boss wave 5 with auto cards active.
Version 1.2.0 compiles and passes 15 isolated targeting/dodge geometry checks.
New full-view targeting, movement changes, and AoE dodge need live validation.

File-based loading: place PixelHeroesFarm.lua in the executor workspace:
getgenv().PixelHeroesFarmSource = readfile("PixelHeroesFarm.lua")
loadstring(getgenv().PixelHeroesFarmSource)()
