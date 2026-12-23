local url = "https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/pixel-heroes/PixelHeroesFarm.lua"
local source = game:HttpGet(url, true)
local run, err = loadstring(source)
assert(run, "Pixel Heroes script failed to compile: " .. tostring(err))
getgenv().PixelHeroesFarmSource = source
if type(writefile) == "function" then
    pcall(writefile, "PixelHeroesFarm.lua", source)
end
run()
