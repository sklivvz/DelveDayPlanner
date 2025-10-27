-- Enhanced UI for Delve Day Planner with better formatting and readability
local FRAME_NAME = "DelveDayPlannerFrame"
local delveButtons = {}

local function trim(str)
  if not str then return str end
  return str:match("^%s*(.-)%s*$")
end

local function CreateDelveButton(parent, index)
  local button = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  button:SetSize(720, 100)
  button:SetBackdrop({
    bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 }
  })
  button:SetBackdropColor(0.1, 0.1, 0.1, 0.8)
  button:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)

  -- Delve name (clickable when achievement exists)
  button.nameButton = CreateFrame("Button", nil, button)
  button.nameButton:SetPoint("TOPLEFT", 12, -10)
  button.nameButton:SetSize(520, 28)
  button.nameButton:RegisterForClicks("AnyUp")
  button.nameButton:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  local nameHighlight = button.nameButton:GetHighlightTexture()
  if nameHighlight then nameHighlight:SetAlpha(0.2) end
  button.nameButton:SetScript("OnClick", function(self)
    if not self.achievementID then return end
    if not AchievementFrame then AchievementFrame_LoadUI() end
    if OpenAchievementFrameToAchievement then
      OpenAchievementFrameToAchievement(self.achievementID)
    end
  end)

  button.nameText = button.nameButton:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  button.nameText:SetPoint("LEFT")
  button.nameText:SetPoint("RIGHT")
  button.nameText:SetJustifyH("LEFT")
  button.nameText:SetWordWrap(true)

  -- Tag icon (shows only for Abundant / Overcharged)
  button.tagIcon = button:CreateTexture(nil, "OVERLAY", nil, 5)
  button.tagIcon:SetPoint("TOPRIGHT", -12, -12)
  button.tagIcon:SetSize(32, 32)
  button.tagIcon:SetTexture(6405908)             -- Delves-scenario-treasure-upgrade-icon
  button.tagIcon:SetBlendMode("BLEND")           -- respect alpha channel
  button.tagIcon:SetVertexColor(1, 1, 1, 1)      -- no tinting
  button.tagIcon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  button.tagIcon:Hide()

  function button:SetTagIcon(tag)
    if tag == "Abundant" or tag == "Overcharged" then
      self.tagIcon:Show()
    else
      self.tagIcon:Hide()
    end
end

  -- Story name
  button.storyText = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  button.storyText:SetPoint("TOPLEFT", button.nameButton, "BOTTOMLEFT", 0, -8)
  button.storyText:SetWidth(680)
  button.storyText:SetJustifyH("LEFT")
  button.storyText:SetWordWrap(true)

  -- Status line for progress
  button.statusText = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  button.statusText:SetPoint("TOPLEFT", button.storyText, "BOTTOMLEFT", 0, -6)
  button.statusText:SetWidth(520)
  button.statusText:SetJustifyH("LEFT")
  button.statusText:SetWordWrap(true)

  return button
end

local function EnsureFrame()
  local f = _G[FRAME_NAME]
  if f then return f end

  f = CreateFrame("Frame", FRAME_NAME, UIParent, "BasicFrameTemplateWithInset")
  f:SetSize(780, 520)
  f:SetPoint("CENTER")
  f:Hide()
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  f:SetClampedToScreen(true)

  -- Title with enhanced styling
  if f.TitleText then
    f.TitleText:SetText("|cffffd200Delve Day Planner|r")
    f.TitleText:SetTextColor(0, 1, 0, 1)
  end

  -- Subtitle with current date
  f.subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if f.TitleBg then
    f.subtitle:SetPoint("TOPLEFT", f.TitleBg, "BOTTOMLEFT", 12, -6)
  else
    f.subtitle:SetPoint("TOPLEFT", 15, -28)
  end
  f.subtitle:SetWidth(640)
  f.subtitle:SetJustifyH("LEFT")
  f.subtitle:SetText("Today's Delve Recommendations")

  -- Refresh button with better styling
  f.refresh = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.refresh:SetSize(100, 24)
  if f.TitleBg then
    f.refresh:SetPoint("TOPRIGHT", f.TitleBg, "BOTTOMRIGHT", -4, -2)
  else
    f.refresh:SetPoint("TOPRIGHT", -12, -6)
  end
  f.refresh:SetText("Refresh")
  f.refresh:SetScript("OnClick", function()
    if DelveDayPlanner and DelveDayPlanner.RefreshData then
      f.subtitle:SetText("Refreshing...")
      DelveDayPlanner.RefreshData(function() 
        DelveDayPlanner_Update()
        f.subtitle:SetText("Today's Delve Recommendations")
      end)
    end
  end)

  -- Scroll frame for delve list
  f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  if f.TitleBg then
    f.scroll:SetPoint("TOPLEFT", 12, -70)
  else
    f.scroll:SetPoint("TOPLEFT", 12, -50)
  end
  f.scroll:SetPoint("BOTTOMRIGHT", -30, 52)

  f.content = CreateFrame("Frame", nil, f.scroll)
  f.content:SetWidth(720)
  f.content:SetHeight(1)
  f.scroll:SetScrollChild(f.content)

  -- Status text for when no delves found
  f.statusText = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  f.statusText:SetPoint("TOP", f.content, "TOP", 0, -20)
  f.statusText:SetWidth(680)
  f.statusText:SetJustifyH("CENTER")
  f.statusText:SetText("")


  return f
end



local function getTagColor(tag)
  if tag == "Overcharged" then
    return "|cffff6600Overcharged|r", {1, 0.4, 0, 1}
  elseif tag == "Abundant" then
    return "|cff66ff66Abundant|r", {0.4, 1, 0.4, 1}
  else
    return "|cffccccccNormal|r", {0.8, 0.8, 0.8, 1}
  end
end

function DelveDayPlanner_Update()
  local f = EnsureFrame()
  local data = (DelveDayPlanner and DelveDayPlanner.Data) or {}
  
  -- Clear existing buttons
  for _, btn in ipairs(delveButtons) do
    btn:Hide()
  end
  
  if #data == 0 then
    f.statusText:SetText("|cffff6666No delves found for today|r\n\n|cffccccccTry using /ddp discover to refresh the delve database|r")
    f.statusText:Show()
    f.content:SetHeight(100)
    return
  end
  
  f.statusText:Hide()
  
  -- Prepare ordering buckets
  local groups = { {}, {}, {}, {} }
  for _, d in ipairs(data) do
    if not d.achievementID then
      -- skip entries lacking achievement info
    else
    local rawMissing = type(d.missing) == "table" and d.missing or nil
    local cleanedMissing = nil
    if rawMissing then
      cleanedMissing = {}
      for _, label in ipairs(rawMissing) do
        local clean = trim(label)
        if clean and clean ~= "" then table.insert(cleanedMissing, clean) end
      end
      if #cleanedMissing == 0 then cleanedMissing = nil end
    end

    local hasMissing = cleanedMissing and #cleanedMissing > 0
    local storyName = trim(d.story or "")
    local storyLower = (storyName ~= "") and storyName:lower() or nil
    local variantMissing = false
    if hasMissing and storyLower then
      for _, label in ipairs(cleanedMissing) do
        if trim(label):lower() == storyLower then
          variantMissing = true
          break
        end
      end
    end

      local category
      if variantMissing then
        category = 1
      elseif d.tag == "Abundant" then
        category = 2
      elseif hasMissing then
        category = 3
      else
        category = 4
      end

      d._uiMissingList = cleanedMissing
      d._uiHasMissing = hasMissing
      d._uiVariantMissing = variantMissing
      d._uiCategory = category
      d._uiStoryName = storyName ~= "" and storyName or "N/A"

      table.insert(groups[category], d)
    end
  end

  local ordered = {}
  for cat = 1, 4 do
    for _, entry in ipairs(groups[cat]) do
      table.insert(ordered, entry)
    end
  end

  local offset = 0
  local spacing = 12
  for index, d in ipairs(ordered) do
    if not delveButtons[index] then
      delveButtons[index] = CreateDelveButton(f.content, index)
    end

    local btn = delveButtons[index]
    btn:Show()
    btn:SetPoint("TOPLEFT", 0, -offset)

    local missingList = d._uiMissingList
    local hasMissing = d._uiHasMissing
    local variantMissing = d._uiVariantMissing

    -- Name styling and click-through to achievement
    local nameColor
    if variantMissing then
      nameColor = "|cffffd200"
    elseif not hasMissing and d.tag == "Abundant" then
      nameColor = "|cffffffff"
    elseif not hasMissing and d.tag == "Normal" then
      nameColor = "|cffaaaaaa"
    elseif hasMissing then
      nameColor = "|cffffcc00"
    else
      nameColor = "|cff66ff66"
    end
    btn.nameText:SetText(nameColor .. d.name .. "|r")
    btn.nameButton.achievementID = d.achievementID
    if d.achievementID then
      btn.nameButton:EnableMouse(true)
    else
      btn.nameButton:EnableMouse(false)
    end

    -- Tag label and border
    local tagText, borderColor = getTagColor(d.tag)
    btn:SetTagIcon(d.tag)
    local r, g, b, a = borderColor[1], borderColor[2], borderColor[3], borderColor[4]
    if variantMissing then
      r, g, b = 1, 0.78, 0.2
    elseif not hasMissing and d.tag == "Normal" then
      r, g, b = 0.5, 0.5, 0.5
    end
    btn:SetBackdropBorderColor(r, g, b, a)

    -- Story variant progress
    local progressText = variantMissing and "|cffff6666(0/1)|r" or "|cff66ff66(1/1)|r"
    btn.storyText:SetText("|cff99ccffCurrent Variant: |cffffffff" .. (d._uiStoryName or "N/A") .. "|r " .. progressText)

    -- Status line for achievement progress
    local statusLine
    if d.achievementID then
      local _, _, _, completed, month, day, year = GetAchievementInfo(d.achievementID)
      if completed and not hasMissing then
        local dateStr = "Unknown"
        if month and month > 0 and day and day > 0 and year and year > 0 then
          local fullYear = year
          if fullYear < 100 then fullYear = 2000 + fullYear end
          dateStr = string.format("%02d/%02d/%04d", day, month, fullYear)
        end
  statusLine = string.format("|cffffffffAll Variants Completed on %s|r", dateStr)
      else
        local displayList = {}
        if missingList and #missingList > 0 then
          for _, label in ipairs(missingList) do table.insert(displayList, label) end
        else
          table.insert(displayList, "Unknown")
        end
        local grey = "|cff9d9d9d"
        local greyList = grey .. table.concat(displayList, "|r, " .. grey) .. "|r"
        statusLine = "|cffffffffMissing Variants: |r" .. greyList
      end
    else
      statusLine = "|cffff6666No achievement data available|r"
    end
    btn.statusText:SetText(statusLine)

  local nameHeight = btn.nameText:GetStringHeight()
  btn.nameButton:SetHeight(math.max(nameHeight + 8, 28))
    local storyHeight = btn.storyText:GetStringHeight()
    local statusHeight = btn.statusText:GetStringHeight()

    local leftHeight = 18 + nameHeight + 18 + storyHeight + 6 + statusHeight
    local height = math.max(leftHeight, 90)

    btn:SetHeight(height)
    offset = offset + height + spacing
  end
  
  -- Set content height for scrolling
  local contentHeight = math.max(offset, 400)
  f.content:SetHeight(contentHeight)
end

function DelveDayPlanner_Show()
  local f = EnsureFrame()
  if DelveDayPlanner and DelveDayPlanner.RefreshData then
    DelveDayPlanner.RefreshData(function()
      DelveDayPlanner_Update()
      f:Show()
    end)
  else
    f:Show()
  end
end

-- slash helper
SLASH_DELVEDAYPLANNERUI1 = "/ddpui"
SlashCmdList.DELVEDAYPLANNERUI = function() DelveDayPlanner_Show() end
