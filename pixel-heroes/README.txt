Pixel Heroes Auto Farm — v1.1.0

Inject:
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/pixel-heroes/loader.lua", true))()

Every load starts PAUSED, including after server transfer. Press START FARMING
when ready. Right Ctrl toggles the panel. Drag the title to move it. Unload
removes the controller. STOP FARMING pauses automation.

Selections save automatically to PixelHeroesFarm.settings.json in the executor
workspace. The running flag is never saved/restored. Older enabled=true files
are migrated automatically. The footer reports save success or failure.

Cards: Damage, Survival, Crowd, First, or Manual selection. Crowd prioritizes
Multishot and Piercing Rounds when offered. It does not grant upgrades or make
bullets hit every enemy. BossRush uses its own pad; act/difficulty apply to
Solo/Infinite. Locked acts remain locked.

Teleport loading needs executor reinjection and working queue_on_teleport.
The GUI may reload on transfer, but farming stays off until Start is pressed.
For file-based loading, put PixelHeroesFarm.lua in the executor workspace:
getgenv().PixelHeroesFarmSource = readfile("PixelHeroesFarm.lua")
loadstring(getgenv().PixelHeroesFarmSource)()

Verified live: compilation, GUI layout, startup paused, local selection saves,
selection restoration, and migration of an old enabled=true file.
