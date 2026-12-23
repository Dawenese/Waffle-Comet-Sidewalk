Pixel Heroes Auto Farm

1. Put PixelHeroesFarm.lua in your executor workspace under that exact filename.
2. Attach your executor to Roblox and run:
   getgenv().PixelHeroesFarmSource = readfile("PixelHeroesFarm.lua")
   loadstring(getgenv().PixelHeroesFarmSource)()
3. Choose Act, difficulty, and mode. Press START FARMING.

Right Ctrl hides/shows the panel. Drag the header to move it.
STOP FARMING stops automation. Unload removes the GUI and connections.
The controller restores changed input settings when stopped.
Auto cards cycles Damage, Survival, First, and OFF. Damage/Survival are
simple keyword preferences, not an optimized build planner.
BossRush uses its own pad; Act/difficulty apply to Solo/Infinite.
Only modes with a matching hub pad are listed. Locked acts remain locked.
Choices and enabled state are saved to PixelHeroesFarm.settings.json in
the executor workspace. Teleport resume needs executor reinjection and a
working queue_on_teleport. If automatic reinjection is unavailable, attach
and execute the file again after changing servers, or use executor autoexec.

Validation: the initial version compiled, loaded its GUI, and successfully
started Act 1 Normal through the native menu. The executor/MCP connection
dropped on transfer; the GUI did not resume and the character died at wave 1.
The saved version registers its teleport queue earlier and adjusts movement
distance to weapon range. These changes and combat/repeat-run behavior have
not yet been verified in a connected match. No successful farming cycle is
claimed. Reconnect the executor/MCP to continue testing.
