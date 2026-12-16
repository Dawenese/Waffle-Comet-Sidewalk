-- Store preferences per player. Never persist active jobs, live targets or a running state.
local settings={}
do
  local keys={"assist","emergency","autoLead","trainerSwitch","stopRare","autoCatch","shared","adaptive","watchdog","compact"}
  local file=LP.UserId and ("AnimemonSettings_"..tostring(LP.UserId)..".json")
  function settings.filtered(source)
    local out={schema=1}
    for _,k in ipairs(keys) do if type(source[k])=="boolean" then out[k]=source[k] end end
    if source.zoom==1 or source.zoom==2 or source.zoom==3 then out.zoom=source.zoom end
    local orb=source.orb
    local item=type(orb)=="string" and Data.Items and Data.Items[orb]
    if item and item.kind=="ball" and item.ballRule~="master" and not orb:find("suprem") and not (item.name or ""):lower():find("suprem") then out.orb=orb end
    if type(source.boss)=="string" then out.boss=source.boss end
    if source.level=="Easy" or source.level=="Hard" then out.level=source.level end
    return out
  end
  local previous
  if file and type(isfile)=="function" and type(readfile)=="function" then
    local ok=pcall(function()
      if not isfile(file) then return end
      local saved=game:GetService("HttpService"):JSONDecode(readfile(file))
      assert(saved.schema==1)
      for k,v in pairs(settings.filtered(saved)) do
        if not _G.AnimemonPreferences or prefs[k]==nil then prefs[k]=v end
      end
      if prefs.compact~=nil then prefs.homeSeen=true end
    end)
    if not ok then settings.error="Settings unreadable" file=nil end
  end
  function settings.save()
    if not file or type(writefile)~="function" or type(readfile)~="function" or type(isfile)~="function" then settings.error=settings.error or "Session only" return end
    if settings.writing then return end
    local clean=settings.filtered(prefs)
    local token={}
    for _,k in ipairs(keys) do table.insert(token,tostring(clean[k])) end
    for _,k in ipairs({"zoom","orb","boss","level"}) do table.insert(token,tostring(clean[k])) end
    local key=table.concat(token,"/")
    if key==previous then return end
    settings.writing=true
    local ok=pcall(function() writefile(file,game:GetService("HttpService"):JSONEncode(clean)) end)
    settings.writing=false
    if ok then previous=key settings.error=nil else settings.error="Save failed" end
  end
end
