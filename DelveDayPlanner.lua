local ADDON = ...
local DD = CreateFrame("Frame")
DD:SetScript("OnEvent", function(_, ev, ...) if DD[ev] then DD[ev](DD, ...) end end)
DD:RegisterEvent("PLAYER_LOGIN")

-- caches
DelveDayPlanner = DelveDayPlanner or {}
DelveDayPlannerDB = DelveDayPlannerDB or {}
local DelveMaps = {}
local triedRoots = false
local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local LDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
local ldbObject
local fallbackMinimapButton

-- utils
local function trim(s) return s and s:gsub("^%s+", ""):gsub("%s+$", "") or s end
local function tcount(t) local n=0 for _ in pairs(t) do n=n+1 end return n end

-- achievement lookup
local function searchAchievementByExactName(name, cb)
  if not name or name == "" then if cb then cb(nil) end return end
  local ok = SetAchievementSearchString(name)
  if not ok then C_Timer.After(0.1, function() searchAchievementByExactName(name, cb) end) return end
  for i = 1, GetNumFilteredAchievements() do
    local id, nm = GetAchievementInfo(GetFilteredAchievementID(i))
    if nm and trim(nm) == name then if cb then cb(id) end return end
  end
  if cb then cb(nil) end
end

local function ensureStoryAchievementFor(name, done)
  if DelveDayPlannerDB.StoryAchByDelve[name] ~= nil then if done then done(DelveDayPlannerDB.StoryAchByDelve[name] or nil) end return end
  local guess = string.format("%s Stories", name)
  searchAchievementByExactName(guess, function(id)
    DelveDayPlannerDB.StoryAchByDelve[name] = id or false
    if done then done(id) end
  end)
end

local function isStoryAchievementIncomplete(id)
  local unmetCriteria = {}
  if not id then return nil end
  local _, _, _, completed = GetAchievementInfo(id)
  if completed then return unmetCriteria end
  local n = GetAchievementNumCriteria(id) or 0
  for i = 1, n do
    local critName, _, done = GetAchievementCriteriaInfo(id, i)
    if not done then
      critName = trim(critName)
      table.insert(unmetCriteria, critName ~= "" and critName or string.format("Criteria %d", i))
    end
  end
  return unmetCriteria
end

-- map discovery
local function getMapChildren(id, t) return C_Map.GetMapChildrenInfo(id, t, true) or {} end
local function pushIfDelveMap(id)
  if DelveMaps[id] then return end
  local poi = C_AreaPoiInfo.GetDelvesForMap(id)
  if poi and #poi > 0 then 
    DelveMaps[id] = poi 
  end
end

local function discoverDelveMaps()
  wipe(DelveMaps)
  for _, root in ipairs({946, 947}) do
    for _, cont in ipairs(getMapChildren(root, Enum.UIMapType.Continent)) do
      pushIfDelveMap(cont.mapID)
      for _, zone in ipairs(getMapChildren(cont.mapID, Enum.UIMapType.Zone)) do
        pushIfDelveMap(zone.mapID)
        for _, sub in ipairs(getMapChildren(zone.mapID, Enum.UIMapType.Dungeon)) do
          pushIfDelveMap(sub.mapID)
        end
      end
    end
  end
  triedRoots = true
end

local function bruteDiscoverIfNeeded()
  if next(DelveMaps) then return end
  if not triedRoots then discoverDelveMaps() end
end

-- widget parsing
local function collectWidgetLines(setID)
  local out = {}
  if not setID then return out end
  local ws = C_UIWidgetManager.GetAllWidgetsBySetID(setID) or {}
  for _, w in pairs(ws) do
    if w.widgetType == 8 then
      local v = C_UIWidgetManager.GetTextWithStateWidgetVisualizationInfo(w.widgetID)
      if v and v.text then
        local t = v.text
        t = t:gsub("|n", " ")
        t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        t = t:gsub("WHITE_FONT_COLOR:", ""):gsub("NORMAL_FONT_COLOR:", "")
        t = t:gsub("GREEN_FONT_COLOR:", ""):gsub("YELLOW_FONT_COLOR:", ""):gsub("RED_FONT_COLOR:", "")
        t = trim(t)
        if t and t ~= "" then table.insert(out, t) end
      end
    end
  end
  return out
end

local function extractStoryFromLines(lines)
  if not lines then return nil end
  local prefix = "Story Variant: |cn"

  local function extract(text)
    if text and text:sub(1, #prefix) == prefix then
      return trim(text:sub(#prefix + 1))
    end
  end

  return extract(lines[2]) or extract(lines[1])
end

local function atlasTag(info)
  local tag = string.lower(info.atlasName or info.textureKit or "")
  local over = tag:find("overcharged") ~= nil
  local abundant = over or tag:find("abundant") ~= nil or tag:find("bountiful") ~= nil
  if over then return "Overcharged" end
  if abundant then return "Abundant" end
  return "Normal"
end

-- today collection
local function collectTodayDelves()
  bruteDiscoverIfNeeded()
  local out, seen = {}, {}
  for uiMapID, poiIDs in pairs(DelveMaps) do
  --  local poiIDs = C_AreaPoiInfo.GetDelvesForMap(uiMapID) or {}
    for _, poiID in ipairs(poiIDs) do
      local info = C_AreaPoiInfo.GetAreaPOIInfo(uiMapID, poiID)
      if info and info.name and not seen[info.name] then
        seen[info.name] = true
        local lines = collectWidgetLines(info.tooltipWidgetSet)
        local story = extractStoryFromLines(lines)
        table.insert(out, {
          name = info.name,
          uiMapID = uiMapID,
          poiID = poiID,
          tag = atlasTag(info),
          story = story,
        })
      end
    end
  end
  return out
end

-- plan with achievements
local function buildPlan(callback)
  DelveDayPlannerDB.StoryAchByDelve = DelveDayPlannerDB.StoryAchByDelve or {}

  local today = collectTodayDelves()
  if #today == 0 then callback({}) return end

  local pending = 0
  for _, d in ipairs(today) do
    if DelveDayPlannerDB.StoryAchByDelve[d.name] == nil then
      pending = pending + 1
      ensureStoryAchievementFor(d.name, function()
        pending = pending - 1
        if pending == 0 then C_Timer.After(0, function() buildPlan(callback) end) end
      end)
    end
  end
  if pending > 0 then return end

  local todo = {}
  for _, d in ipairs(today) do
    if d.name ~= "Ky'veza's Voidrazor Sanctuary" and d.name ~= "Ky’veza's Voidrazor Sanctuary" then
      local ach = DelveDayPlannerDB.StoryAchByDelve[d.name]
      d.achievementID = ach
      d.missing = isStoryAchievementIncomplete(ach)
      table.insert(todo, d)
    end
  end

  table.sort(todo, function(a, b)
    local at = (a.tag=="Overcharged") and 2 or (a.tag=="Abundant" and 1 or 0)
    local bt = (b.tag=="Overcharged") and 2 or (b.tag=="Abundant" and 1 or 0)
    if at ~= bt then return at > bt end
    if a.secondsLeft ~= b.secondsLeft then return a.secondsLeft > b.secondsLeft end
    return a.name < b.name
  end)

  callback(todo)
end

local function ensureMinimapButton()
  if ldbObject or not (LDB and LDBIcon) then return end

  ldbObject = LDB:NewDataObject("DelveDayPlanner", {
    type = "launcher",
    icon = "Interface\\ICONS\\INV_Misc_Map03",
    OnClick = function(_, button)
      if button == "RightButton" then
        if DelveDayPlanner and DelveDayPlanner.RefreshData then
          DelveDayPlanner.RefreshData(function()
            if DelveDayPlanner_Update then DelveDayPlanner_Update() end
          end)
        end
      else
        if DelveDayPlanner_Show then
          local frame = _G["DelveDayPlannerFrame"]
          if frame and frame:IsShown() then
            frame:Hide()
          else
            DelveDayPlanner_Show()
          end
        end
      end
    end,
    OnTooltipShow = function(tt)
      tt:AddLine("Delve Day Planner", 0, 1, 0)
      tt:AddLine("Left-click: Toggle planner", 1, 1, 1)
      tt:AddLine("Right-click: Refresh data", 1, 1, 1)
    end,
  })

  DelveDayPlannerDB.minimap = DelveDayPlannerDB.minimap or {}
  if not LDBIcon:IsRegistered("DelveDayPlanner") then
    LDBIcon:Register("DelveDayPlanner", ldbObject, DelveDayPlannerDB.minimap)
  end

  if fallbackMinimapButton then
    fallbackMinimapButton:Hide()
    fallbackMinimapButton = nil
  end
end

local function ensureFallbackMinimapButton()
  if LDB and LDBIcon then return end
  if fallbackMinimapButton or not Minimap then return end

  fallbackMinimapButton = CreateFrame("Button", "LibDBIcon10_DelveDayPlanner", Minimap)
  fallbackMinimapButton:SetFrameStrata("MEDIUM")
  fallbackMinimapButton:SetSize(32, 32)
  fallbackMinimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  fallbackMinimapButton:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 8, -8)
  fallbackMinimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  local icon = fallbackMinimapButton:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture("Interface\\ICONS\\INV_Misc_Map03")
  icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
  icon:SetPoint("CENTER")
  icon:SetSize(22, 22)
  fallbackMinimapButton.icon = icon

  local border = fallbackMinimapButton:CreateTexture(nil, "ARTWORK")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetAllPoints(fallbackMinimapButton)
  fallbackMinimapButton.border = border

  fallbackMinimapButton:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      if DelveDayPlanner and DelveDayPlanner.RefreshData then
        DelveDayPlanner.RefreshData(function()
          if DelveDayPlanner_Update then DelveDayPlanner_Update() end
        end)
      end
    else
      if DelveDayPlanner_Show then
        local frame = _G["DelveDayPlannerFrame"]
        if frame and frame:IsShown() then
          frame:Hide()
        else
          DelveDayPlanner_Show()
        end
      end
    end
  end)

  fallbackMinimapButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Delve Day Planner", 0, 1, 0)
    GameTooltip:AddLine("Left-click: Toggle planner", 1, 1, 1)
    GameTooltip:AddLine("Right-click: Refresh data", 1, 1, 1)
    GameTooltip:Show()
  end)

  fallbackMinimapButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- public API for UI module
function DelveDayPlanner.RefreshData(done)
  buildPlan(function(list)
    DelveDayPlanner.Data = list
    if done then done(list) end
  end)
end

-- slash
SLASH_DELVEDAYPLANNER1 = "/ddp"
SlashCmdList.DELVEDAYPLANNER = function(msg)
  msg = msg and msg:lower() or ""
  if msg == "discover" then
    DelveDayPlannerDB.StoryAchByDelve = {}
    discoverDelveMaps()
    print("|cff00ff00DelveDayPlanner|r Discovered "..tcount(DelveMaps).." maps with delves")
  elseif msg == "" or msg == "ui" then
    if DelveDayPlanner_Show then 
      DelveDayPlanner_Show() 
    else 
      print("|cffff0000DelveDayPlanner|r UI not loaded - try reloading your UI")
    end
  else
    print("|cff00ff00DelveDayPlanner|r Commands:")
    print("  |cffffffff/ddp|r or |cffffffff/ddp ui|r - Open the planner window")
    print("  |cffffffff/ddp discover|r - Refresh the delve map database")
    print("  |cffffffff/ddpui|r - Quick shortcut to open the window")
  end
end

function DD:PLAYER_LOGIN()
  discoverDelveMaps()
  ensureMinimapButton()
  ensureFallbackMinimapButton()
  print("|cff00ff00DelveDayPlanner|r Loaded successfully!")
  print("  Use |cffffffff/ddp|r (or |cffffffff/ddp ui|r) to open the planner window")
end
