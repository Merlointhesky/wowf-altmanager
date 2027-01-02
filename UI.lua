local addonName, AM = ...

AM.UI = {}
AM.UI.activeTab = "CHARACTERS"

local THEME = {
    bg          = { 0.17, 0.13, 0.09, 0.96 },
    headerBg    = { 0.24, 0.16, 0.09, 1.00 },
    footerBg    = { 0.21, 0.14, 0.08, 1.00 },
    rowEven     = { 0.27, 0.21, 0.14, 0.74 },
    rowOdd      = { 0.21, 0.16, 0.11, 0.62 },
    rowHover    = { 0.36, 0.27, 0.17, 0.88 },
    border      = { 0.46, 0.34, 0.20, 1.00 },
    rowBorder   = { 0.38, 0.28, 0.17, 0.75 },
    accent      = { 0.90, 0.70, 0.22, 1.00 },
    redBtn      = { 0.54, 0.10, 0.10, 0.95 },
    redBtnHover = { 0.72, 0.15, 0.15, 1.00 },
    ready       = { 0.25, 0.85, 0.42, 1.00 },
    onCd        = { 0.98, 0.62, 0.18, 1.00 },
    muted       = { 0.78, 0.70, 0.56, 1.00 },
}

local function ApplyBackdrop(f, bgColor, borderColor)
    if not f or not f.SetBackdrop then return end
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        tile = false,
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    local bg = bgColor or THEME.bg
    local bd = borderColor or THEME.border
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4] or 1)
end

local function FormatCooldownRemaining(rem)
    if not rem or rem <= 0 then
        return "Ready"
    end
    local days = math.floor(rem / 86400)
    local hours = math.floor((rem % 86400) / 3600)
    local mins = math.floor((rem % 3600) / 60)
    if days > 0 then
        return string.format("%dd %dh", days, hours)
    elseif hours > 0 then
        return string.format("%dh %dm", hours, mins)
    else
        return string.format("%dm", math.max(1, mins))
    end
end

local function FormatAvailableAt(expiresAt)
    if not expiresAt or expiresAt <= 0 then return "Now" end
    return date("%a %m/%d at %H:%M", expiresAt)
end

local function FormatGold(money)
    money = tonumber(money) or 0
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(money)
    elseif GetCoinTextureString then
        return GetCoinTextureString(money)
    end
    
    local gold = math.floor(money / 10000)
    local silver = math.floor((money % 10000) / 100)
    local copper = money % 100
    
    local str = ""
    if gold > 0 then
        str = str .. gold .. " |TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t "
    end
    if silver > 0 then
        str = str .. silver .. " |TInterface\\MoneyFrame\\UI-SilverIcon:12:12:2:0|t "
    end
    if copper > 0 or money == 0 then
        str = str .. copper .. " |TInterface\\MoneyFrame\\UI-CopperIcon:12:12:2:0|t"
    end
    
    return str
end

-- 1. Minimap Button
local minimapButton = CreateFrame("Button", "AltManagerMinimapButton", Minimap)
minimapButton:SetSize(32, 32)
minimapButton:SetFrameStrata("MEDIUM")
minimapButton:SetFrameLevel(8)
minimapButton:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 0, 0) -- default position
local icon = minimapButton:CreateTexture(nil, "BACKGROUND")
icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
icon:SetSize(20, 20)
icon:SetPoint("TOPLEFT", 6, -5)

local overlay = minimapButton:CreateTexture(nil, "OVERLAY")
overlay:SetSize(53, 53)
overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
overlay:SetPoint("TOPLEFT", 0, 0)

minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

minimapButton:SetScript("OnClick", function()
    AM.UI:ToggleMainFrame()
end)
minimapButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Alt Manager")
    GameTooltip:AddLine("Click to toggle the interface.", 1, 1, 1)
    GameTooltip:Show()
end)
minimapButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

minimapButton:SetMovable(true)
minimapButton:RegisterForDrag("LeftButton")
minimapButton:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function(self)
        local xpos, ypos = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        local cx, cy = Minimap:GetCenter()
        local dx, dy = (xpos / scale) - cx, (ypos / scale) - cy
        
        local angle = math.atan2(dy, dx)
        local radius = (Minimap:GetWidth() / 2) + (self:GetWidth() / 3)
        
        self:ClearAllPoints()
        self:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end)
end)
minimapButton:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    if type(AltManagerDB) == "table" then
        local xpos, ypos = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        local cx, cy = Minimap:GetCenter()
        local dx, dy = (xpos / scale) - cx, (ypos / scale) - cy
        AltManagerDB.minimapAngle = math.atan2(dy, dx)
    end
end)

function AM.UI:LoadMinimapPosition()
    if type(AltManagerDB) == "table" and AltManagerDB.minimapAngle then
        local angle = AltManagerDB.minimapAngle
        local radius = (Minimap:GetWidth() / 2) + (minimapButton:GetWidth() / 3)
        minimapButton:ClearAllPoints()
        minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end
end

-- 2. Main Interface Frame (Modern Dark Slate)
AM.UI.MainFrame = CreateFrame("Frame", "AltManagerMainFrame", UIParent, "BackdropTemplate")
local frame = AM.UI.MainFrame
frame:SetSize(920, 470)
frame:SetPoint("CENTER")
frame:Hide()
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
ApplyBackdrop(frame, THEME.bg, THEME.border)

-- Hide Item Viewer when Main Frame is hidden
frame:SetScript("OnHide", function()
    if AM.UI.ItemViewer then
        AM.UI.ItemViewer:Hide()
    end
end)

-- Header Bar
frame.header = CreateFrame("Frame", nil, frame, "BackdropTemplate")
frame.header:SetHeight(34)
frame.header:SetPoint("TOPLEFT", 1, -1)
frame.header:SetPoint("TOPRIGHT", -1, -1)
ApplyBackdrop(frame.header, THEME.headerBg, THEME.border)

frame.headerIcon = frame.header:CreateTexture(nil, "ARTWORK")
frame.headerIcon:SetSize(18, 18)
frame.headerIcon:SetPoint("LEFT", 12, 0)
frame.headerIcon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
frame.headerIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

frame.title = frame.header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
frame.title:SetPoint("LEFT", frame.headerIcon, "RIGHT", 8, 0)
frame.title:SetText("Forever Alt Manager")
frame.title:SetTextColor(0.98, 0.86, 0.52)

frame.closeBtn = CreateFrame("Button", nil, frame.header, "BackdropTemplate")
frame.closeBtn:SetSize(22, 22)
frame.closeBtn:SetPoint("RIGHT", -8, 0)
ApplyBackdrop(frame.closeBtn, THEME.redBtn, THEME.border)
frame.closeBtn.text = frame.closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
frame.closeBtn.text:SetPoint("CENTER", 0, 1)
frame.closeBtn.text:SetText("×")
frame.closeBtn.text:SetTextColor(1, 0.92, 0.75)
frame.closeBtn:SetScript("OnEnter", function(self)
    self:SetBackdropColor(THEME.redBtnHover[1], THEME.redBtnHover[2], THEME.redBtnHover[3], 1)
    self.text:SetTextColor(1, 1, 1)
end)
frame.closeBtn:SetScript("OnLeave", function(self)
    self:SetBackdropColor(THEME.redBtn[1], THEME.redBtn[2], THEME.redBtn[3], THEME.redBtn[4])
    self.text:SetTextColor(1, 0.92, 0.75)
end)
frame.closeBtn:SetScript("OnClick", function() frame:Hide() end)

-- Register for Escape Key closure
tinsert(UISpecialFrames, "AltManagerMainFrame")

-- Sub-header Tab Bar
frame.tabBar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
frame.tabBar:SetHeight(30)
frame.tabBar:SetPoint("TOPLEFT", frame.header, "BOTTOMLEFT", 0, 1)
frame.tabBar:SetPoint("TOPRIGHT", frame.header, "BOTTOMRIGHT", 0, 1)
ApplyBackdrop(frame.tabBar, { 0.19, 0.13, 0.08, 1.0 }, THEME.border)

local function CreateModernTab(parent, text, tabKey)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetSize(120, 28)
    tab.tabKey = tabKey

    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.bg:SetColorTexture(0, 0, 0, 0)

    tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tab.label:SetPoint("CENTER", 0, 1)
    tab.label:SetText(text)

    tab.underline = tab:CreateTexture(nil, "OVERLAY")
    tab.underline:SetHeight(2)
    tab.underline:SetPoint("BOTTOMLEFT", 6, 0)
    tab.underline:SetPoint("BOTTOMRIGHT", -6, 0)
    tab.underline:SetColorTexture(THEME.accent[1], THEME.accent[2], THEME.accent[3], 1)
    tab.underline:Hide()

    tab:SetScript("OnEnter", function(self)
        if AM.UI.activeTab ~= self.tabKey then
            self.bg:SetColorTexture(1, 1, 1, 0.04)
            self.label:SetTextColor(0.92, 0.94, 0.98)
        end
    end)
    tab:SetScript("OnLeave", function(self)
        if AM.UI.activeTab ~= self.tabKey then
            self.bg:SetColorTexture(0, 0, 0, 0)
            self.label:SetTextColor(THEME.muted[1], THEME.muted[2], THEME.muted[3])
        end
    end)
    tab:SetScript("OnClick", function(self)
        AM.UI:SetActiveTab(self.tabKey)
    end)
    return tab
end

frame.tabCharacters = CreateModernTab(frame.tabBar, "Characters", "CHARACTERS")
frame.tabCharacters:SetPoint("LEFT", 10, 0)

frame.tabCooldowns = CreateModernTab(frame.tabBar, "Cooldowns", "COOLDOWNS")
frame.tabCooldowns:SetPoint("LEFT", frame.tabCharacters, "RIGHT", 4, 0)

-- Column Header Strip
frame.colHeader = CreateFrame("Frame", nil, frame)
frame.colHeader:SetHeight(22)
frame.colHeader:SetPoint("TOPLEFT", frame.tabBar, "BOTTOMLEFT", 10, -4)
frame.colHeader:SetPoint("TOPRIGHT", frame.tabBar, "BOTTOMRIGHT", -28, -4)

local function MakeColLabel(text, point, relX, justify)
    local fs = frame.colHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint(point, relX, 0)
    fs:SetText(text)
    fs:SetTextColor(THEME.muted[1], THEME.muted[2], THEME.muted[3])
    if justify then fs:SetJustifyH(justify) end
    return fs
end

frame.colChar   = MakeColLabel("CHARACTER", "LEFT", 10)
frame.colStore  = MakeColLabel("STORAGE", "LEFT", 215)
frame.colProf   = MakeColLabel("PROFESSIONS", "LEFT", 330)
frame.colGold   = MakeColLabel("GOLD", "RIGHT", -62, "RIGHT")
frame.colCDs    = MakeColLabel("COOLDOWNS & AVAILABILITY", "LEFT", 215)
frame.colCDs:Hide()

-- Footer Bar
frame.footer = CreateFrame("Frame", nil, frame, "BackdropTemplate")
frame.footer:SetHeight(34)
frame.footer:SetPoint("BOTTOMLEFT", 1, 1)
frame.footer:SetPoint("BOTTOMRIGHT", -1, 1)
ApplyBackdrop(frame.footer, THEME.footerBg, THEME.border)

-- Total Gold Footer
frame.totalGoldText = frame.footer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
frame.totalGoldText:SetPoint("LEFT", 14, 0)
frame.totalGoldText:SetText("Account Wealth:")
frame.totalGoldText:SetTextColor(0.82, 0.84, 0.90)

frame.totalGoldValue = frame.footer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
frame.totalGoldValue:SetPoint("LEFT", frame.totalGoldText, "RIGHT", 6, 0)
frame.totalGoldValue:SetText("0")

-- Show Ignored Checkbox
frame.showIgnoredCheck = CreateFrame("CheckButton", "AltManagerShowIgnoredCheck", frame.footer, "UICheckButtonTemplate")
frame.showIgnoredCheck:SetSize(20, 20)
frame.showIgnoredCheck:SetPoint("RIGHT", -95, 0)
frame.showIgnoredCheck.text = frame.showIgnoredCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
frame.showIgnoredCheck.text:SetPoint("LEFT", frame.showIgnoredCheck, "RIGHT", 2, 0)
frame.showIgnoredCheck.text:SetText("Show Ignored")
frame.showIgnoredCheck.text:SetTextColor(0.78, 0.80, 0.86)
frame.showIgnoredCheck:SetChecked(false)
frame.showIgnoredCheck:SetScript("OnClick", function(self)
    AM.UI.showIgnored = self:GetChecked()
    AM.UI:RefreshData()
end)

-- Global Item Search Box across Alts
frame.searchBox = CreateFrame("EditBox", "AltManagerMainSearchBox", frame.footer, "SearchBoxTemplate")
frame.searchBox:SetSize(160, 20)
frame.searchBox:SetPoint("RIGHT", frame.showIgnoredCheck, "LEFT", -16, 0)
frame.searchBox:SetScript("OnTextChanged", function(self)
    if SearchBoxTemplate_OnTextChanged then
        SearchBoxTemplate_OnTextChanged(self)
    end
    local query = self:GetText()
    query = query and string.match(query, "^%s*(.-)%s*$") or ""
    if query ~= "" then
        AM.UI:ShowSearchResults(query)
    elseif AM.UI.ItemViewer and AM.UI.ItemViewer:IsShown() and AM.UI.ItemViewer.mode == "SEARCH" then
        AM.UI.ItemViewer:Hide()
    end
end)

frame.searchLabel = frame.footer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
frame.searchLabel:SetPoint("RIGHT", frame.searchBox, "LEFT", -8, 0)
frame.searchLabel:SetText("Search Alts:")
frame.searchLabel:SetTextColor(0.78, 0.80, 0.86)

-- Container for character/cooldown rows
frame.scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
frame.scrollFrame:SetPoint("TOPLEFT", 10, -90)
frame.scrollFrame:SetPoint("BOTTOMRIGHT", -28, 38)
frame.scrollChild = CreateFrame("Frame")
frame.scrollChild:SetSize(880, 1)
frame.scrollFrame:SetScrollChild(frame.scrollChild)

-- Periodic refresh for Cooldowns tab
local cdRefreshElapsed = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    if AM.UI.activeTab ~= "COOLDOWNS" then return end
    cdRefreshElapsed = cdRefreshElapsed + elapsed
    if cdRefreshElapsed >= 10 then
        cdRefreshElapsed = 0
        AM.UI:RefreshData()
    end
end)

-- 3. Item Viewer Sub-Frame (Matching Dark Slate)
AM.UI.ItemViewer = CreateFrame("Frame", "AltManagerItemViewer", frame, "BackdropTemplate")
local viewer = AM.UI.ItemViewer
viewer:SetSize(410, 470)
viewer:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6, 0)
viewer:Hide()
ApplyBackdrop(viewer, THEME.bg, THEME.border)

viewer.header = CreateFrame("Frame", nil, viewer, "BackdropTemplate")
viewer.header:SetHeight(34)
viewer.header:SetPoint("TOPLEFT", 1, -1)
viewer.header:SetPoint("TOPRIGHT", -1, -1)
ApplyBackdrop(viewer.header, THEME.headerBg, THEME.border)

viewer.title = viewer.header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
viewer.title:SetPoint("LEFT", 12, 0)
viewer.title:SetTextColor(0.98, 0.86, 0.52)

viewer.closeBtn = CreateFrame("Button", nil, viewer.header, "BackdropTemplate")
viewer.closeBtn:SetSize(22, 22)
viewer.closeBtn:SetPoint("RIGHT", -8, 0)
ApplyBackdrop(viewer.closeBtn, THEME.redBtn, THEME.border)
viewer.closeBtn.text = viewer.closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
viewer.closeBtn.text:SetPoint("CENTER", 0, 1)
viewer.closeBtn.text:SetText("×")
viewer.closeBtn.text:SetTextColor(1, 0.92, 0.75)
viewer.closeBtn:SetScript("OnEnter", function(self)
    self:SetBackdropColor(THEME.redBtnHover[1], THEME.redBtnHover[2], THEME.redBtnHover[3], 1)
end)
viewer.closeBtn:SetScript("OnLeave", function(self)
    self:SetBackdropColor(THEME.redBtn[1], THEME.redBtn[2], THEME.redBtn[3], THEME.redBtn[4])
end)
viewer.closeBtn:SetScript("OnClick", function() viewer:Hide() end)

viewer.scrollFrame = CreateFrame("ScrollFrame", nil, viewer, "UIPanelScrollFrameTemplate")
viewer.scrollFrame:SetPoint("TOPLEFT", 10, -40)
viewer.scrollFrame:SetPoint("BOTTOMRIGHT", -28, 10)
viewer.scrollChild = CreateFrame("Frame")
viewer.scrollChild:SetSize(360, 1)
viewer.scrollFrame:SetScrollChild(viewer.scrollChild)

viewer.sortBtn = CreateFrame("Button", nil, viewer.header, "UIPanelButtonTemplate")
viewer.sortBtn:SetSize(90, 22)
viewer.sortBtn:SetPoint("RIGHT", viewer.closeBtn, "LEFT", -8, 0)
viewer.sortBtn:SetText("Sort: Rarity")
viewer.sortMode = "RARITY"
viewer.sortBtn:Hide()

viewer.sortBtn:SetScript("OnClick", function()
    if viewer.sortMode == "RARITY" then
        viewer.sortMode = "NAME"
        viewer.sortBtn:SetText("Sort: A-Z")
    elseif viewer.sortMode == "NAME" then
        viewer.sortMode = "LEVEL"
        viewer.sortBtn:SetText("Sort: Level")
    else
        viewer.sortMode = "RARITY"
        viewer.sortBtn:SetText("Sort: Rarity")
    end
    if viewer.activeChar and viewer.activeProf then
        AM.UI:ShowRecipes(viewer.activeChar, viewer.activeProf)
    end
end)

local itemButtons = {}

function AM.UI:ClearViewer()
    for _, btn in ipairs(itemButtons) do
        btn:Hide()
        btn:SetScript("OnClick", nil)
    end
    if AM.UI.recipeRows then
        for _, row in ipairs(AM.UI.recipeRows) do
            row:Hide()
        end
    end
    if AM.UI.auctionRows then
        for _, row in ipairs(AM.UI.auctionRows) do
            row:Hide()
        end
    end
    if AM.UI.searchRows then
        for _, row in ipairs(AM.UI.searchRows) do
            row:Hide()
        end
    end
end

function AM.UI:ShowSearchResults(query)
    if not query or query == "" then return end
    viewer:Show()
    viewer.mode = "SEARCH"
    viewer.searchQuery = query
    if viewer.sortBtn then viewer.sortBtn:Hide() end
    viewer.title:SetText("Search: " .. query)
    
    AM.UI:ClearViewer()
    if not AM.UI.searchRows then AM.UI.searchRows = {} end
    local searchRows = AM.UI.searchRows
    
    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    if not AltManagerDB or not AltManagerDB[ruleset] or not AltManagerDB[ruleset][faction] then
        viewer.scrollChild:SetHeight(1)
        return
    end
    
    local lowerQuery = query:lower()
    local aggregated = {}
    
    for charName, charData in pairs(AltManagerDB[ruleset][faction]) do
        if type(charData) == "table" and not charData.isIgnored then
            local seenForChar = {}
            local containers = { "bags", "bank", "profession", "bankProfession", "quiver", "bankQuiver", "mail" }
            for _, cKey in ipairs(containers) do
                if charData[cKey] then
                    for itemID, count in pairs(charData[cKey]) do
                        if count and count > 0 then
                            seenForChar[itemID] = true
                        end
                    end
                end
            end
            if charData.auctions then
                for _, auc in ipairs(charData.auctions) do
                    if auc.itemID and auc.status ~= 1 then
                        seenForChar[auc.itemID] = true
                    end
                end
            end
            
            for itemID in pairs(seenForChar) do
                local total = AM:GetCharacterItemCounts(charData, itemID)
                if total > 0 then
                    if not aggregated[itemID] then
                        aggregated[itemID] = 0
                    end
                    aggregated[itemID] = aggregated[itemID] + total
                end
            end
        end
    end
    
    local matches = {}
    for itemID, totalCount in pairs(aggregated) do
        local name, link, quality, _, _, _, _, _, _, icon
        if C_Item and C_Item.GetItemInfo then
            name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
        elseif GetItemInfo then
            name, link, quality, _, _, _, _, _, _, icon = GetItemInfo(itemID)
        end
        if not name and C_Item and C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
        if not icon and C_Item and C_Item.GetItemInfoInstant then
            local _, _, _, _, ic = C_Item.GetItemInfoInstant(itemID)
            icon = ic
        end
        
        if name and string.find(name:lower(), lowerQuery, 1, true) then
            table.insert(matches, {
                itemID = itemID,
                name = name,
                link = link or ("item:" .. itemID),
                quality = quality or 1,
                icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
                total = totalCount
            })
        end
    end
    
    table.sort(matches, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.name < b.name
    end)
    
    local rowHeight = 26
    local index = 1
    for _, m in ipairs(matches) do
        local row = searchRows[index]
        if not row then
            row = CreateFrame("Button", nil, viewer.scrollChild)
            row:SetSize(viewer:GetWidth() - 20, rowHeight)
            row:RegisterForClicks("AnyUp")
            
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(20, 20)
            row.icon:SetPoint("LEFT", 5, 0)
            
            row.countText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.countText:SetPoint("RIGHT", -25, 0)
            row.countText:SetJustifyH("RIGHT")
            
            row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            row.nameText:SetPoint("RIGHT", row.countText, "LEFT", -6, 0)
            row.nameText:SetJustifyH("LEFT")
            
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            table.insert(searchRows, row)
        end
        
        row.itemID = m.itemID
        row.link = m.link
        row.icon:SetTexture(m.icon)
        row.nameText:SetText(string.find(tostring(m.link), "|h") and m.link or m.name)
        row.countText:SetText("x" .. m.total)
        
        row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Show()
        index = index + 1
    end
    
    viewer.scrollChild:SetHeight(math.max(1, (index - 1) * rowHeight))
end

function AM.UI:ShowItems(charName, storageType)
    viewer:Show()
    viewer.mode = "ITEMS"
    if viewer.sortBtn then viewer.sortBtn:Hide() end
    
    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    local charData = AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][charName]
    if not charData then return end
    
    if storageType == "Mail" and charData.mailMoney and charData.mailMoney > 0 then
        viewer.title:SetText(charName .. "'s Mail (" .. FormatGold(charData.mailMoney) .. ")")
    else
        viewer.title:SetText(charName .. "'s " .. storageType)
    end
    
    local items = {}
    if storageType == "Bags" then
        items = charData.bags or {}
    elseif storageType == "Bank" then
        items = charData.bank or {}
    elseif storageType == "Mail" then
        items = charData.mail or {}
    end

    
    AM.UI:ClearViewer()
    
    local index = 1
    local col = 0
    local row = 0
    local maxCols = 5
    local iconSize = 37
    local padding = 4
    
    -- Helper for getting icon robustly
    local function GetIcon(itemID)
        if C_Item and C_Item.GetItemIconByID then
            return C_Item.GetItemIconByID(itemID)
        end
        return GetItemIcon(itemID)
    end
    
    for itemID, count in pairs(items) do
        local btn = itemButtons[index]
        if not btn then
            btn = CreateFrame("Button", nil, viewer.scrollChild)
            btn:SetSize(iconSize, iconSize)
            
            btn.icon = btn:CreateTexture(nil, "BORDER")
            btn.icon:SetAllPoints()
            
            btn.countText = btn:CreateFontString(nil, "ARTWORK", "NumberFontNormal")
            btn.countText:SetPoint("BOTTOMRIGHT", -2, 2)
            
            btn.border = btn:CreateTexture(nil, "OVERLAY")
            btn.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
            btn.border:SetSize(iconSize * 1.6, iconSize * 1.6)
            btn.border:SetPoint("CENTER", 0, 0)
            
            btn:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
            btn:SetHighlightTexture("Interface\\Buttons\\Button-Hilight-Square", "ADD")
            
            btn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.itemID)
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function(self)
                GameTooltip:Hide()
            end)
            
            table.insert(itemButtons, btn)
        end
        
        btn.itemID = itemID
        btn.icon:SetTexture(GetIcon(itemID) or "Interface\\Icons\\INV_Misc_QuestionMark")
        
        -- Color border based on quality if available
        local quality = nil
        if C_Item and C_Item.GetItemInfo then
            local _, _, q = C_Item.GetItemInfo(itemID)
            quality = q
        end
        
        if quality and quality > 1 then
            local r, g, b = 1, 1, 1
            if C_Item and C_Item.GetItemQualityColor then
                r, g, b = C_Item.GetItemQualityColor(quality)
            end
            btn.border:SetVertexColor(r, g, b)
        else
            btn.border:SetVertexColor(1, 1, 1) -- default white/grey
        end
        
        if count > 1 then
            btn.countText:SetText(count)
        else
            btn.countText:SetText("")
        end
        
        local x = col * (iconSize + padding) + padding
        local y = -(row * (iconSize + padding)) - padding
        btn:SetPoint("TOPLEFT", x, y)
        
        col = col + 1
        if col >= maxCols then
            col = 0
            row = row + 1
        end
        
        btn:Show()
        index = index + 1
    end
    
    local totalRows = math.ceil((index - 1) / maxCols)
    viewer.scrollChild:SetHeight(totalRows * (iconSize + padding) + padding)
end

-- ShowProfessions has been removed as they are now listed in the row directly.

function AM.UI:ShowRecipes(charName, profName)
    local viewer = AM.UI.ItemViewer
    viewer:Show()
    viewer.mode = "RECIPES"
    viewer.activeChar = charName
    viewer.activeProf = profName
    if viewer.sortBtn then viewer.sortBtn:Show() end
    viewer.title:SetText(profName .. " Recipes")
    
    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    local charData = AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][charName]
    if not charData then return end
    
    local recipes = {}
    local profCooldowns = {}
    if charData.professions then
        for _, p in ipairs(charData.professions) do
            if p.name == profName then
                recipes = p.recipes or {}
                profCooldowns = p.cooldowns or {}
                break
            end
        end
    end

    
    local function getQualityFromLink(link)
        if not link then return 1 end
        
        local itemID = string.match(link, "item:(%d+)")
        
        if C_Item and C_Item.GetItemInfo then
            local _, _, q = C_Item.GetItemInfo(link)
            if q then return q end
            if itemID then C_Item.GetItemInfo(itemID) end -- Force cache
        end
        
        local color = string.match(link, "|c(%x+)")
        if not color then return 1 end
        color = string.lower(color)
        
        if string.find(color, "a335ee") then return 4 -- Epic
        elseif string.find(color, "0070dd") then return 3 -- Rare
        elseif string.find(color, "1eff00") then return 2 -- Uncommon
        elseif string.find(color, "ffffff") then return 1 -- Common
        elseif string.find(color, "9d9d9d") then return 0 -- Poor
        elseif string.find(color, "ff8000") then return 5 -- Legendary
        else return 1 end
    end
    
    local function cleanName(n)
        if not n then return "" end
        local s = string.gsub(n, "|c%x%x%x%x%x%x%x%x(.-)|r", "%1")
        s = string.gsub(s, "^%[%s*(.-)%s*%]$", "%1")
        s = string.gsub(s, "^%s*(.-)%s*$", "%1")
        return string.lower(s)
    end
    
    if recipes and #recipes > 0 then
        table.sort(recipes, function(a, b)
            if viewer.sortMode == "RARITY" then
                local qA = getQualityFromLink(a.link)
                local qB = getQualityFromLink(b.link)
                if qA == qB then
                    return cleanName(a.name) < cleanName(b.name)
                end
                return qA > qB
            elseif viewer.sortMode == "LEVEL" then
                local dA = a.difficulty or 1
                local dB = b.difficulty or 1
                if dA == dB then
                    return cleanName(a.name) < cleanName(b.name)
                end
                return dA < dB
            else
                -- Sort by Name
                return cleanName(a.name) < cleanName(b.name)
            end
        end)
    end
    
    AM.UI:ClearViewer()
    if not AM.UI.recipeRows then AM.UI.recipeRows = {} end
    local recipeRows = AM.UI.recipeRows
    
    local rowHeight = 24
    local index = 1
    
    for _, recipe in ipairs(recipes) do
        local row = recipeRows[index]
        if not row then
            row = CreateFrame("Button", nil, viewer.scrollChild)
            row:SetSize(viewer:GetWidth() - 20, rowHeight)
            row:RegisterForClicks("AnyUp")
            
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(18, 18)
            row.icon:SetPoint("LEFT", 5, 0)
            
            row.checkIcon = row:CreateTexture(nil, "ARTWORK")
            row.checkIcon:SetSize(20, 20)
            row.checkIcon:SetPoint("RIGHT", -30, 0)
            row.checkIcon:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            row.checkIcon:Hide()
            
            row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
            row.nameText:SetPoint("RIGHT", row.checkIcon, "LEFT", -5, 0)
            row.nameText:SetJustifyH("LEFT")
            
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            table.insert(recipeRows, row)
        end
        
        row.recipeName = recipe.name
        row.link = recipe.link
        row.reagents = recipe.reagents
        
        row.icon:SetTexture(recipe.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        if recipe.link then
            row.nameText:SetText(recipe.link)
        else
            row.nameText:SetText(recipe.name)
        end
        
        -- Check if craftable
        local canCraft = false
        if recipe.reagents and #recipe.reagents > 0 then
            canCraft = true
            local ruleset = AM.DB:GetRuleset()
            local faction = AM.DB:GetFaction()
            for _, r in ipairs(recipe.reagents) do
                local totalOwned = 0
                if AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and r.itemID then
                    for cName, cData in pairs(AltManagerDB[ruleset][faction]) do
                        if type(cData) == "table" and not cData.isIgnored then
                            local charTotal = AM:GetCharacterItemCounts(cData, r.itemID)
                            totalOwned = totalOwned + charTotal
                        end
                    end
                end
                local reqCount = r.count or 1
                if totalOwned < reqCount then
                    canCraft = false
                    break
                end
            end
        end
        
        if row.checkIcon then
            if canCraft then
                row.checkIcon:Show()
            else
                row.checkIcon:Hide()
            end
        end
        
        row.cooldownInfo = recipe.recipeID and profCooldowns[recipe.recipeID] or nil
        
        row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
        row:Show()
        
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.link then
                GameTooltip:SetHyperlink(self.link)
            else
                GameTooltip:AddLine(self.recipeName, 1, 1, 1)
            end
            
            if self.cooldownInfo then
                local rem = (self.cooldownInfo.expiresAt or 0) - time()
                GameTooltip:AddLine(" ")
                if rem > 0 then
                    local hrs = math.floor(rem / 3600)
                    local mins = math.floor((rem % 3600) / 60)
                    GameTooltip:AddDoubleLine("Cooldown:", string.format("%dh %dm remaining", hrs, mins), 1, 0.82, 0, 1, 0.5, 0)
                else
                    GameTooltip:AddDoubleLine("Cooldown:", "Ready!", 1, 0.82, 0, 0, 1, 0)
                end
            end
            
            if self.reagents and #self.reagents > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Required Materials:")
                for _, r in ipairs(self.reagents) do
                    local totalOwned = 0
                    local locations = {}
                    if AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and r.itemID then
                        for cName, cData in pairs(AltManagerDB[ruleset][faction]) do
                            if type(cData) == "table" and not cData.isIgnored then
                                local charTotal, inBags, inBank, inProf, inQuiv, inMail = AM:GetCharacterItemCounts(cData, r.itemID)
                                local usableTotal = inBags + inBank + inProf + inQuiv + inMail
                                if usableTotal > 0 then
                                    totalOwned = totalOwned + usableTotal
                                    local locStr = {}
                                    if inBags > 0 then table.insert(locStr, "Bags: " .. inBags) end
                                    if inBank > 0 then table.insert(locStr, "Bank: " .. inBank) end
                                    if inProf > 0 then table.insert(locStr, "Prof: " .. inProf) end
                                    if inQuiv > 0 then table.insert(locStr, "Quiver: " .. inQuiv) end
                                    if inMail > 0 then table.insert(locStr, "Mail: " .. inMail) end
                                    table.insert(locations, string.format("  > %s: %s", cName, table.concat(locStr, ", ")))
                                end
                            end
                        end
                    end
                    local reqCount = r.count or 1
                    local rName = r.name or "Unknown"
                    if string.match(rName, "^Item %d+$") and r.itemID then
                        local cachedName = nil
                        if C_Item and C_Item.GetItemInfo then cachedName = C_Item.GetItemInfo(r.itemID) end
                        
                        if cachedName then
                            r.name = cachedName; rName = cachedName
                        else
                            if Item and Item.CreateFromItemID then
                                local itemObj = Item:CreateFromItemID(r.itemID)
                                itemObj:ContinueOnItemLoad(function()
                                    if itemObj:GetItemName() then
                                        r.name = itemObj:GetItemName()
                                        if GameTooltip:GetOwner() == self then
                                            self:GetScript("OnEnter")(self)
                                        end
                                    end
                                end)
                            elseif C_Item and C_Item.RequestLoadItemDataByID then
                                C_Item.RequestLoadItemDataByID(r.itemID)
                            end
                        end
                    end
                    local color = (totalOwned >= reqCount) and "|cFF00FF00" or "|cFFFF0000"
                    GameTooltip:AddLine(string.format("- %s x%d (Owned: %s%d|r)", rName, reqCount, color, totalOwned))
                    for _, loc in ipairs(locations) do
                        GameTooltip:AddLine(loc, 0.7, 0.7, 0.7)
                    end
                end
            end
            GameTooltip:Show()
        end)

        
        row:SetScript("OnLeave", function(self)
            GameTooltip:Hide()
        end)
        

        
        index = index + 1
    end
    
    viewer.scrollChild:SetHeight((index - 1) * rowHeight)
end

function AM.UI:ShowAuctions(charName)
    local viewer = AM.UI.ItemViewer
    viewer:Show()
    viewer.mode = "AUCTIONS"
    viewer.currentChar = charName
    if viewer.sortBtn then viewer.sortBtn:Hide() end
    viewer.title:SetText(charName .. "'s Auctions")
    
    local myName = AM.DB:GetFullPlayerName()
    if (charName == myName or charName == UnitName("player")) then
        if (AuctionFrame and AuctionFrame:IsShown()) or (GetNumAuctionItems and GetNumAuctionItems("owner") > 0) then
            AM.DB:UpdateAuctions()
        end
    end
    
    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    local charData = AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][charName]
    if not charData then return end
    local auctions = charData.auctions or {}

    
    AM.UI:ClearViewer()
    if not AM.UI.auctionRows then AM.UI.auctionRows = {} end
    local auctionRows = AM.UI.auctionRows
    
    local rowHeight = 30
    local index = 1
    
    table.sort(auctions, function(a, b)
        local timeA = a.expires or 0
        local timeB = b.expires or 0
        return timeA < timeB
    end)
    
    local function FormatTimeLeft(expires, status)
        if status == 1 then
            return "|cFF00FF00Sold|r"
        end
        local diff = (expires or 0) - time()
        if diff <= 60 then return "|cFF00FF00Expired / Sold|r" end
        if diff < 3600 then return "Expires in: " .. string.format("%dm", math.floor(diff/60)) end
        if diff < 86400 then return "Expires in: " .. string.format("%dh %dm", math.floor(diff/3600), math.floor((diff%3600)/60)) end
        return "Expires in: " .. string.format("%dd %dh", math.floor(diff/86400), math.floor((diff%86400)/3600))
    end
    
    for _, auc in ipairs(auctions) do
        local row = auctionRows[index]
        if not row then
            row = CreateFrame("Button", nil, viewer.scrollChild)
            row:SetSize(viewer:GetWidth() - 20, rowHeight)
            row:RegisterForClicks("AnyUp")
            
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(24, 24)
            row.icon:SetPoint("LEFT", 5, 0)
            
            row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 5, 5)
            row.nameText:SetPoint("RIGHT", -150, 5)
            row.nameText:SetJustifyH("LEFT")
            
            row.timeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.timeText:SetPoint("LEFT", row.icon, "RIGHT", 5, -8)
            row.timeText:SetPoint("RIGHT", -150, -8)
            row.timeText:SetJustifyH("LEFT")
            
            row.priceText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.priceText:SetPoint("RIGHT", -5, 5)
            row.priceText:SetJustifyH("RIGHT")
            
            row.cutText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.cutText:SetPoint("RIGHT", -5, -8)
            row.cutText:SetJustifyH("RIGHT")
            row.cutText:SetTextColor(0.5, 1, 0.5)
            
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            table.insert(auctionRows, row)
        end
        
        local itemID = auc.itemID
        local link = auc.link
        local itemName = auc.name
        local tex = auc.icon
        
        if not itemID and link then
            if type(link) == "number" then
                itemID = link
            elseif type(link) == "string" then
                local foundID = string.match(link, "item:(%d+)")
                if foundID then itemID = tonumber(foundID) end
            end
        end
        
        -- If itemName is missing or Unknown, check link for item name
        if (not itemName or itemName == "" or itemName == "Unknown Item") and link and link ~= "Unknown Item" then
            if string.find(tostring(link), "|h%[(.-)%]|h") then
                itemName = string.match(tostring(link), "|h%[(.-)%]|h")
            elseif not string.find(tostring(link), "item:") then
                itemName = link
            end
        end
        
        -- If itemID is known, query item details
        if itemID then
            if C_Item and C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(itemID)
            end
            if not tex or tex == "Interface\\Icons\\INV_Misc_QuestionMark" then
                if C_Item and C_Item.GetItemInfoInstant then
                    local _, _, _, _, icon = C_Item.GetItemInfoInstant(itemID)
                    if icon then tex = icon end
                elseif GetItemIcon then
                    local icon = GetItemIcon(itemID)
                    if icon then tex = icon end
                end
            end
            if not itemName or itemName == "" or itemName == "Unknown Item" then
                if C_Item and C_Item.GetItemInfo then
                    local n = C_Item.GetItemInfo(itemID)
                    if n then itemName = n end
                elseif GetItemInfo then
                    local n = GetItemInfo(itemID)
                    if n then itemName = n end
                end
            end
        end
        
        local query = link or itemID or itemName
        if query and (not itemName or itemName == "" or itemName == "Unknown Item" or not tex or tex == "Interface\\Icons\\INV_Misc_QuestionMark") then
            local n, l, q, _, _, _, _, _, _, t = nil
            if C_Item and C_Item.GetItemInfo then
                n, l, q, _, _, _, _, _, _, t = C_Item.GetItemInfo(query)
            elseif GetItemInfo then
                n, l, q, _, _, _, _, _, _, t = GetItemInfo(query)
            end
            if n and (not itemName or itemName == "Unknown Item" or itemName == "") then itemName = n end
            if l and (not link or link == "Unknown Item") then link = l end
            if t and (not tex or tex == "Interface\\Icons\\INV_Misc_QuestionMark") then tex = t end
            if l and not itemID then
                local foundID = string.match(l, "item:(%d+)")
                if foundID then itemID = tonumber(foundID) end
            end
        end
        
        -- Healing in-memory object so database recovers
        if itemName and itemName ~= "Unknown Item" and itemName ~= "" then
            auc.name = itemName
        end
        if itemID and not auc.itemID then
            auc.itemID = itemID
        end
        if link and link ~= "Unknown Item" and (not auc.link or auc.link == "Unknown Item") then
            auc.link = link
        end
        if tex and tex ~= "Interface\\Icons\\INV_Misc_QuestionMark" and not auc.icon then
            auc.icon = tex
        end
        
        if not tex then
            tex = "Interface\\Icons\\INV_Misc_QuestionMark"
        end
        
        if not itemName or itemName == "" then
            if link and string.find(tostring(link), "|h") then
                itemName = link
            elseif link and link ~= "Unknown Item" and not string.find(tostring(link), "item:") then
                itemName = link
            elseif itemID then
                itemName = "Item #" .. itemID
            else
                itemName = "Unknown Item"
            end
        elseif link and string.find(tostring(link), "|h") then
            itemName = link
        end
        
        row.link = link
        row.itemID = itemID
        
        row.icon:SetTexture(tex)
        row.nameText:SetText(itemName .. (auc.count and auc.count > 1 and (" x" .. auc.count) or ""))
        
        row.timeText:SetText(FormatTimeLeft(auc.expires, auc.status))
        row.priceText:SetText(FormatGold(auc.buyout or 0))
        row.cutText:SetText("Net: " .. FormatGold(math.floor((auc.buyout or 0) * 0.95)))
        
        row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
        row:Show()
        
        row:SetScript("OnEnter", function(self)
            if self.link and string.find(tostring(self.link), "|h") then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.link)
                GameTooltip:Show()
            elseif self.itemID then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink("item:" .. self.itemID)
                GameTooltip:Show()
            end
        end)
        
        row:SetScript("OnLeave", function(self)
            GameTooltip:Hide()
        end)
        
        index = index + 1
    end
    
    viewer.scrollChild:SetHeight((index - 1) * rowHeight)
end

function AM.UI:SetActiveTab(tabKey, skipRefresh)
    AM.UI.activeTab = tabKey or "CHARACTERS"
    local f = AM.UI.MainFrame
    if not f then return end

    local function StyleTab(tab, isActive)
        if not tab then return end
        if isActive then
            tab.label:SetTextColor(1, 0.92, 0.70)
            tab.bg:SetColorTexture(THEME.redBtn[1], THEME.redBtn[2], THEME.redBtn[3], 0.55)
            tab.underline:Show()
        else
            tab.label:SetTextColor(THEME.muted[1], THEME.muted[2], THEME.muted[3])
            tab.bg:SetColorTexture(0, 0, 0, 0)
            tab.underline:Hide()
        end
    end

    local isChars = (AM.UI.activeTab == "CHARACTERS")
    StyleTab(f.tabCharacters, isChars)
    StyleTab(f.tabCooldowns, not isChars)

    if f.colStore then f.colStore:SetShown(isChars) end
    if f.colProf then f.colProf:SetShown(isChars) end
    if f.colGold then f.colGold:SetShown(isChars) end
    if f.colCDs then f.colCDs:SetShown(not isChars) end

    if not skipRefresh and AM.UI.RefreshData then
        AM.UI:RefreshData()
    end
end

function AM.UI:ToggleMainFrame()
    if AM.UI.MainFrame:IsShown() then
        AM.UI.MainFrame:Hide()
    else
        AM.UI:SetActiveTab(AM.UI.activeTab or "CHARACTERS")
        AM.UI.MainFrame:Show()
    end
end

-- Initialize default tab visuals
AM.UI:SetActiveTab("CHARACTERS", true)

local rows = {}
local cdRows = {}

local function SetupModernRowEvents(row, index)
    row.baseColor = (index % 2 == 0) and THEME.rowEven or THEME.rowOdd
    ApplyBackdrop(row, row.baseColor, THEME.rowBorder)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        self:SetBackdropColor(THEME.rowHover[1], THEME.rowHover[2], THEME.rowHover[3], THEME.rowHover[4])
        self:SetBackdropBorderColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 0.75)
    end)
    row:SetScript("OnLeave", function(self)
        local c = self.baseColor or THEME.rowOdd
        self:SetBackdropColor(c[1], c[2], c[3], c[4])
        self:SetBackdropBorderColor(THEME.rowBorder[1], THEME.rowBorder[2], THEME.rowBorder[3], THEME.rowBorder[4])
    end)
end

local function CreateFramedIconButton(parent, size, texture)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(size, size)
    ApplyBackdrop(btn, { 0.14, 0.10, 0.06, 0.95 }, THEME.border)
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 2, -2)
    btn.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.icon:SetTexture(texture)
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn:SetHighlightTexture("Interface\\Buttons\\Button-Hilight-Square", "ADD")
    return btn
end

local function CreateCharacterRow(index)
    local row = CreateFrame("Frame", nil, AM.UI.MainFrame.scrollChild, "BackdropTemplate")
    row:SetSize(876, 44)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 46)
    SetupModernRowEvents(row, index)

    -- Framed Class Icon
    row.classFrame = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.classFrame:SetSize(26, 26)
    row.classFrame:SetPoint("LEFT", 10, 0)
    ApplyBackdrop(row.classFrame, { 0.05, 0.06, 0.09, 1 }, THEME.border)

    row.classIcon = row.classFrame:CreateTexture(nil, "ARTWORK")
    row.classIcon:SetPoint("TOPLEFT", 2, -2)
    row.classIcon:SetPoint("BOTTOMRIGHT", -2, 2)
    row.classIcon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")

    -- Name & Level Text
    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.nameText:SetPoint("TOPLEFT", row.classFrame, "TOPRIGHT", 8, -1)
    row.nameText:SetWidth(160)
    row.nameText:SetJustifyH("LEFT")
    row.nameText:SetWordWrap(false)

    -- Rest XP Mini Progress Bar + Text
    row.restBarBg = row:CreateTexture(nil, "BACKGROUND")
    row.restBarBg:SetSize(76, 5)
    row.restBarBg:SetPoint("BOTTOMLEFT", row.classFrame, "BOTTOMRIGHT", 8, 2)
    row.restBarBg:SetColorTexture(0.14, 0.16, 0.22, 0.9)

    row.restBarFill = row:CreateTexture(nil, "ARTWORK")
    row.restBarFill:SetSize(1, 5)
    row.restBarFill:SetPoint("LEFT", row.restBarBg, "LEFT", 0, 0)
    row.restBarFill:SetColorTexture(0.32, 0.52, 0.95, 0.95)

    row.restXPText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.restXPText:SetPoint("LEFT", row.restBarBg, "RIGHT", 6, 0)
    row.restXPText:SetJustifyH("LEFT")
    row.restXPText:SetTextColor(0.62, 0.74, 0.98)

    -- Inventory (Bank/Bags) Button
    row.bankBtn = CreateFramedIconButton(row, 26, "Interface\\Icons\\INV_Box_01")
    row.bankBtn:SetPoint("LEFT", 215, 0)
    row.bankBtn:SetScript("OnClick", function()
        if not AM.UI.AltInventoryWindow then
            AM.UI.AltInventoryWindow = AM:CreateInventoryWindow("AltManagerAltInventory", "Inventory", "combined", nil, true)
        end
        AM.UI.AltInventoryWindow.selectedCharacter = row.charName
        AM.UI.AltInventoryWindow.title:SetText("Alt Manager - Inventory (" .. row.charName .. ")")
        AM.UI.AltInventoryWindow:Update()
        AM.UI.AltInventoryWindow:Show()
    end)
    row.bankBtn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Combined Inventory (Bags & Bank)")
        GameTooltip:Show()
    end)
    row.bankBtn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(THEME.border[1], THEME.border[2], THEME.border[3], 1)
        GameTooltip:Hide()
    end)

    -- Mail Button
    row.mailBtn = CreateFramedIconButton(row, 26, "Interface\\Minimap\\Tracking\\Mailbox")
    row.mailBtn:SetPoint("LEFT", 247, 0)
    row.mailBtn:SetScript("OnClick", function() AM.UI:ShowItems(row.charName, "Mail") end)
    row.mailBtn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local ruleset = AM.DB:GetRuleset()
        local faction = AM.DB:GetFaction()
        local charData = AltManagerDB and AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][row.charName]
        if charData and charData.hasNewMail then
            GameTooltip:AddLine("Mailbox (Unread Mail)", 1, 0.82, 0)
        else
            GameTooltip:AddLine("Mailbox", 1, 1, 1)
        end
        if charData and charData.mailMoney and charData.mailMoney > 0 then
            GameTooltip:AddDoubleLine("Pending Gold:", FormatGold(charData.mailMoney), 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:AddLine("Click to view stored mail items", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    row.mailBtn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(THEME.border[1], THEME.border[2], THEME.border[3], 1)
        GameTooltip:Hide()
    end)

    -- Glow for new/cached mail
    row.mailGlow = row.mailBtn:CreateTexture(nil, "OVERLAY")
    row.mailGlow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    row.mailGlow:SetBlendMode("ADD")
    row.mailGlow:SetSize(34, 34)
    row.mailGlow:SetPoint("CENTER", 0, 0)
    row.mailGlow:SetVertexColor(1, 0.85, 0.1, 0.85)
    row.mailGlow:Hide()

    -- Auctions Button
    row.aucBtn = CreateFramedIconButton(row, 26, "Interface\\Icons\\INV_Misc_Coin_02")
    row.aucBtn:SetPoint("LEFT", 279, 0)
    row.aucCount = row.aucBtn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    row.aucCount:SetPoint("BOTTOMRIGHT", -1, 1)
    row.aucCount:SetTextColor(1, 0.9, 0.3)
    row.aucBtn:SetScript("OnClick", function() AM.UI:ShowAuctions(row.charName) end)
    row.aucBtn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local ruleset = AM.DB:GetRuleset()
        local faction = AM.DB:GetFaction()
        local charData = AltManagerDB and AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][row.charName]
        local count = (charData and charData.auctions) and #charData.auctions or 0
        GameTooltip:AddLine("View Auctions (" .. count .. " active)")
        if charData and charData.auctions and #charData.auctions > 0 then
            local totalBuyout = 0
            for _, auc in ipairs(charData.auctions) do
                totalBuyout = totalBuyout + (auc.buyout or 0)
            end
            if totalBuyout > 0 then
                GameTooltip:AddDoubleLine("Total Buyout:", FormatGold(totalBuyout), 1, 0.82, 0, 1, 1, 1)
                GameTooltip:AddDoubleLine("Est. Net (95%):", FormatGold(math.floor(totalBuyout * 0.95)), 0.5, 1, 0.5, 0.5, 1, 0.5)
            end
        end
        GameTooltip:Show()
    end)
    row.aucBtn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(THEME.border[1], THEME.border[2], THEME.border[3], 1)
        GameTooltip:Hide()
    end)

    -- Profession Container (Dynamic)
    row.profContainer = CreateFrame("Frame", nil, row)
    row.profContainer:SetSize(380, 30)
    row.profContainer:SetPoint("LEFT", 330, 0)

    -- Delete Button (vanilla red × icon)
    row.deleteBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    row.deleteBtn:SetSize(20, 20)
    row.deleteBtn:SetPoint("RIGHT", -10, 0)
    ApplyBackdrop(row.deleteBtn, THEME.redBtn, THEME.border)
    row.deleteBtn.icon = row.deleteBtn:CreateTexture(nil, "ARTWORK")
    row.deleteBtn.icon:SetSize(12, 12)
    row.deleteBtn.icon:SetPoint("CENTER")
    row.deleteBtn.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    row.deleteBtn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(THEME.redBtnHover[1], THEME.redBtnHover[2], THEME.redBtnHover[3], 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Delete Character (remove all data)")
        GameTooltip:Show()
    end)
    row.deleteBtn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(THEME.redBtn[1], THEME.redBtn[2], THEME.redBtn[3], THEME.redBtn[4])
        GameTooltip:Hide()
    end)
    row.deleteBtn:SetScript("OnClick", function(self)
        local targetName = row.charName
        if not targetName or targetName == "" then return end
        local dialog = StaticPopup_Show("AM_DELETE_CHARACTER", targetName, nil, targetName)
        if dialog then
            dialog.data = targetName
        end
    end)

    -- Ignore Button (clean Eye icon)
    row.ignoreBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    row.ignoreBtn:SetSize(20, 20)
    row.ignoreBtn:SetPoint("RIGHT", row.deleteBtn, "LEFT", -4, 0)
    ApplyBackdrop(row.ignoreBtn, { 0.24, 0.18, 0.12, 0.9 }, THEME.border)
    row.ignoreBtn.icon = row.ignoreBtn:CreateTexture(nil, "ARTWORK")
    row.ignoreBtn.icon:SetSize(14, 14)
    row.ignoreBtn.icon:SetPoint("CENTER")
    row.ignoreBtn.icon:SetTexture("Interface\\Icons\\Spell_Holy_MindVision")
    row.ignoreBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.ignoreBtn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.36, 0.27, 0.17, 0.95)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local ruleset = AM.DB:GetRuleset()
        local faction = AM.DB:GetFaction()
        local charData = AltManagerDB and AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][row.charName]
        if charData and charData.isIgnored then
            GameTooltip:AddLine("Unignore Character (show again)")
        else
            GameTooltip:AddLine("Ignore Character (hide from list)")
        end
        GameTooltip:Show()
    end)
    row.ignoreBtn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.24, 0.18, 0.12, 0.9)
        GameTooltip:Hide()
    end)
    row.ignoreBtn:SetScript("OnClick", function(self)
        local ruleset = AM.DB:GetRuleset()
        local faction = AM.DB:GetFaction()
        if AltManagerDB and AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][row.charName] then
            local char = AltManagerDB[ruleset][faction][row.charName]
            char.isIgnored = not char.isIgnored
        end
        AM.UI:RefreshData()
    end)

    -- Gold Text
    row.goldText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.goldText:SetPoint("RIGHT", row.ignoreBtn, "LEFT", -10, 0)
    row.goldText:SetWidth(120)
    row.goldText:SetJustifyH("RIGHT")

    return row
end

local function CreateCooldownRow(index)
    local row = CreateFrame("Frame", nil, AM.UI.MainFrame.scrollChild, "BackdropTemplate")
    row:SetSize(876, 48)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 50)
    SetupModernRowEvents(row, index)

    row.classFrame = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.classFrame:SetSize(26, 26)
    row.classFrame:SetPoint("LEFT", 10, 0)
    ApplyBackdrop(row.classFrame, { 0.05, 0.06, 0.09, 1 }, THEME.border)

    row.classIcon = row.classFrame:CreateTexture(nil, "ARTWORK")
    row.classIcon:SetPoint("TOPLEFT", 2, -2)
    row.classIcon:SetPoint("BOTTOMRIGHT", -2, 2)
    row.classIcon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.nameText:SetPoint("LEFT", row.classFrame, "RIGHT", 8, 0)
    row.nameText:SetWidth(160)
    row.nameText:SetJustifyH("LEFT")
    row.nameText:SetWordWrap(false)

    row.cdContainer = CreateFrame("Frame", nil, row)
    row.cdContainer:SetPoint("LEFT", 215, 0)
    row.cdContainer:SetPoint("RIGHT", -10, 0)
    row.cdContainer:SetHeight(40)

    row.emptyText = row.cdContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.emptyText:SetPoint("LEFT", 0, 0)
    row.emptyText:SetText("No tracked cooldowns")
    row.emptyText:SetTextColor(THEME.muted[1], THEME.muted[2], THEME.muted[3])
    row.emptyText:Hide()

    row.cdBadges = {}
    return row
end

-- Confirmation dialogs for ignore and delete actions
StaticPopupDialogs["AM_IGNORE_CHARACTER"] = {
    text = "Ignore %s? This will hide the character from the list and account wealth.",
    button1 = "Ignore",
    button2 = "Cancel",
    OnAccept = function(self, data)
        local targetName = data or (self and self.data)
        if not targetName then return end
        if targetName == AM.DB:GetFullPlayerName() then
            UIErrorsFrame:AddMessage("You cannot ignore your own character.", 1.0, 0.0, 0.0)
            return
        end
        local ruleset = AM.DB:GetRuleset()
        local faction = AM.DB:GetFaction()
        if AltManagerDB and AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] and AltManagerDB[ruleset][faction][targetName] then
            AltManagerDB[ruleset][faction][targetName].isIgnored = true
        end
        AM.UI:RefreshData()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

StaticPopupDialogs["AM_DELETE_CHARACTER"] = {
    text = "Delete %s? This will permanently remove all saved data for this character.",
    button1 = "Delete",
    button2 = "Cancel",
    OnAccept = function(self, data)
        local targetName = data or (self and self.data)
        if not targetName then return end
        local myName = AM.DB:GetFullPlayerName()
        if targetName == myName then
            UIErrorsFrame:AddMessage("You cannot delete the character you are currently playing.", 1, 0, 0)
            return
        end
        local ruleset = AM.DB:GetRuleset()
        local faction = AM.DB:GetFaction()
        if AltManagerDB and AltManagerDB[ruleset] and AltManagerDB[ruleset][faction] then
            AltManagerDB[ruleset][faction][targetName] = nil
        end
        if AM.DB.data and AM.DB.data[ruleset] and AM.DB.data[ruleset][faction] then
            AM.DB.data[ruleset][faction][targetName] = nil
        end
        if AM.UI.AltInventoryWindow and AM.UI.AltInventoryWindow.selectedCharacter == targetName then
            AM.UI.AltInventoryWindow:Hide()
        end
        if AM.UI.ItemViewer and AM.UI.ItemViewer:IsShown() then
            AM.UI.ItemViewer:Hide()
        end
        AM.UI:RefreshData()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

function AM.UI:RefreshData()
    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    
    if not AltManagerDB or not AltManagerDB[ruleset] or not AltManagerDB[ruleset][faction] then return end
    
    local chars = AltManagerDB[ruleset][faction]
    local myName = AM.DB:GetFullPlayerName()
    
    -- Hide all existing rows initially
    for _, row in ipairs(rows) do
        row:Hide()
    end
    for _, row in ipairs(cdRows) do
        row:Hide()
    end
    
    local charNames = {}
    for charName in pairs(chars) do
        table.insert(charNames, charName)
    end
    
    -- Sort by Level (Highest First)
    table.sort(charNames, function(a, b)
        local lvlA = chars[a].level or 0
        local lvlB = chars[b].level or 0
        if lvlA == lvlB then return a < b end
        return lvlA > lvlB
    end)
    
    local index = 1
    local totalGold = 0
    local isCooldownsTab = (AM.UI.activeTab == "COOLDOWNS")
    local now = time()
    
    for _, charName in ipairs(charNames) do
        local charData = chars[charName]
        local isCurrentPlayer = (charName == myName)
        local isIgnored = charData.isIgnored and not isCurrentPlayer
        local money = charData.money or 0

        if not isIgnored then
            totalGold = totalGold + money
        end

        if not isIgnored or AM.UI.showIgnored then
            local classColor = charData.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[charData.class]
            local ignoredSuffix = isIgnored and " |cffff5555[Ignored]|r" or ""
            local formattedName
            if classColor then
                formattedName = string.format("|cff%02x%02x%02x%s|r |cff8c92a4(Lv %d)|r%s", classColor.r*255, classColor.g*255, classColor.b*255, charName, charData.level or 0, ignoredSuffix)
            else
                formattedName = string.format("%s |cff8c92a4(Lv %d)|r%s", charName, charData.level or 0, ignoredSuffix)
            end

            if isCooldownsTab then
                local row = cdRows[index]
                if not row then
                    row = CreateCooldownRow(index)
                    table.insert(cdRows, row)
                end

                row.charName = charName
                row:SetPoint("TOPLEFT", 0, -(index - 1) * 50)
                row.baseColor = (index % 2 == 0) and THEME.rowEven or THEME.rowOdd
                row:SetBackdropColor(row.baseColor[1], row.baseColor[2], row.baseColor[3], row.baseColor[4])
                row:SetAlpha(isIgnored and 0.5 or 1.0)
                row.nameText:SetText(formattedName)

                if charData.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[charData.class] then
                    row.classIcon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[charData.class]))
                    row.classIcon:Show()
                else
                    row.classIcon:Hide()
                end

                for _, badge in ipairs(row.cdBadges) do
                    badge:Hide()
                end

                local cds = AM.DB:GetCharacterCooldowns(charName)
                if #cds == 0 then
                    row.emptyText:Show()
                else
                    row.emptyText:Hide()
                    local curX = 0
                    local badgeWidth = 102
                    local badgeGap = 6
                    for i, cd in ipairs(cds) do
                        local badge = row.cdBadges[i]
                        if not badge then
                            badge = CreateFrame("Frame", nil, row.cdContainer, "BackdropTemplate")
                            badge:SetSize(badgeWidth, 34)
                            ApplyBackdrop(badge, { 0.15, 0.11, 0.07, 0.92 }, THEME.border)

                            badge.iconFrame = CreateFrame("Frame", nil, badge, "BackdropTemplate")
                            badge.iconFrame:SetSize(24, 24)
                            badge.iconFrame:SetPoint("LEFT", 5, 0)
                            ApplyBackdrop(badge.iconFrame, { 0, 0, 0, 1 }, THEME.border)

                            badge.icon = badge.iconFrame:CreateTexture(nil, "ARTWORK")
                            badge.icon:SetPoint("TOPLEFT", 2, -2)
                            badge.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                            badge.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

                            badge.titleText = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                            badge.titleText:SetPoint("TOPLEFT", badge.iconFrame, "TOPRIGHT", 6, -1)
                            badge.titleText:SetPoint("RIGHT", -4, 0)
                            badge.titleText:SetJustifyH("LEFT")
                            badge.titleText:SetWordWrap(false)

                            badge.timerText = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                            badge.timerText:SetPoint("BOTTOMLEFT", badge.iconFrame, "BOTTOMRIGHT", 6, 1)
                            badge.timerText:SetPoint("RIGHT", -4, 0)
                            badge.timerText:SetJustifyH("LEFT")
                            badge.timerText:SetWordWrap(false)

                            badge:EnableMouse(true)
                            badge:SetScript("OnEnter", function(self)
                                local d = self.cdData
                                if not d then return end
                                self:SetBackdropBorderColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 1)
                                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                                GameTooltip:AddLine(d.name or "Cooldown", 1, 1, 1)
                                if d.source then
                                    GameTooltip:AddLine(d.source, 0.45, 0.72, 1.0)
                                end
                                GameTooltip:AddLine(" ")
                                local rem = (d.expiresAt or 0) - time()
                                if rem > 0 then
                                    GameTooltip:AddDoubleLine("Remaining:", FormatCooldownRemaining(rem), 0.75, 0.78, 0.85, THEME.onCd[1], THEME.onCd[2], THEME.onCd[3])
                                    GameTooltip:AddDoubleLine("Available:", FormatAvailableAt(d.expiresAt), 0.75, 0.78, 0.85, 1, 1, 1)
                                else
                                    GameTooltip:AddDoubleLine("Status:", "Ready now!", 0.75, 0.78, 0.85, THEME.ready[1], THEME.ready[2], THEME.ready[3])
                                end
                                GameTooltip:Show()
                            end)
                            badge:SetScript("OnLeave", function(self)
                                local c = self.statusBorder or THEME.border
                                self:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
                                GameTooltip:Hide()
                            end)

                            row.cdBadges[i] = badge
                        end

                        badge.cdData = cd
                        badge.icon:SetTexture(cd.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

                        local shortName = cd.name or "Cooldown"
                        shortName = string.gsub(shortName, "^Transmute:%s*", "")
                        badge.titleText:SetText(shortName)

                        local rem = (cd.expiresAt or 0) - now
                        if rem > 0 then
                            badge.statusBorder = { THEME.onCd[1], THEME.onCd[2], THEME.onCd[3], 0.65 }
                            badge:SetBackdropBorderColor(THEME.onCd[1], THEME.onCd[2], THEME.onCd[3], 0.65)
                            badge.iconFrame:SetBackdropBorderColor(THEME.onCd[1], THEME.onCd[2], THEME.onCd[3], 0.9)
                            badge.icon:SetDesaturated(true)
                            badge.icon:SetVertexColor(0.8, 0.8, 0.8)
                            badge.timerText:SetText(FormatCooldownRemaining(rem))
                            badge.timerText:SetTextColor(THEME.onCd[1], THEME.onCd[2], THEME.onCd[3])
                        else
                            badge.statusBorder = { THEME.ready[1], THEME.ready[2], THEME.ready[3], 0.55 }
                            badge:SetBackdropBorderColor(THEME.ready[1], THEME.ready[2], THEME.ready[3], 0.55)
                            badge.iconFrame:SetBackdropBorderColor(THEME.ready[1], THEME.ready[2], THEME.ready[3], 0.9)
                            badge.icon:SetDesaturated(false)
                            badge.icon:SetVertexColor(1, 1, 1)
                            badge.timerText:SetText("Ready")
                            badge.timerText:SetTextColor(THEME.ready[1], THEME.ready[2], THEME.ready[3])
                        end

                        badge:ClearAllPoints()
                        badge:SetPoint("LEFT", row.cdContainer, "LEFT", curX, 0)
                        curX = curX + badgeWidth + badgeGap
                        if curX <= 665 then
                            badge:Show()
                        else
                            badge:Hide()
                        end
                    end
                end

                row:Show()
                index = index + 1
            else
                local row = rows[index]
                if not row then
                    row = CreateCharacterRow(index)
                    table.insert(rows, row)
                end

                row.charName = charName
                row:SetPoint("TOPLEFT", 0, -(index - 1) * 46)
                row.baseColor = (index % 2 == 0) and THEME.rowEven or THEME.rowOdd
                row:SetBackdropColor(row.baseColor[1], row.baseColor[2], row.baseColor[3], row.baseColor[4])
                row:SetAlpha(isIgnored and 0.5 or 1.0)

                if isCurrentPlayer then
                    row.deleteBtn:Hide()
                    row.ignoreBtn:Hide()
                else
                    row.deleteBtn:Show()
                    row.ignoreBtn:Show()
                end

                row.nameText:SetText(formattedName)

                if charData.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[charData.class] then
                    row.classIcon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[charData.class]))
                    row.classIcon:Show()
                else
                    row.classIcon:Hide()
                end

                local restXP = AM.DB:GetRealtimeRestXP(charName)
                if restXP > 0 then
                    local maxXP = charData.maxXP or 1
                    if maxXP < 1 then maxXP = 1 end
                    local bars = math.min(30, (restXP / maxXP) * 20)
                    local pct = math.min(1, restXP / (maxXP * 1.5))
                    row.restBarBg:Show()
                    row.restBarFill:SetWidth(math.max(2, math.floor(76 * pct)))
                    row.restBarFill:Show()
                    row.restXPText:SetText(string.format("%.1f Bars", bars))
                else
                    row.restBarBg:Hide()
                    row.restBarFill:Hide()
                    row.restXPText:SetText("")
                end

                if not row.profButtons then row.profButtons = {} end
                for _, pb in ipairs(row.profButtons) do pb:Hide() end

                local currentX = 0
                if charData.professions and #charData.professions > 0 then
                    for i = #charData.professions, 1, -1 do
                        local p = charData.professions[i]
                        if not p.name or p.name == "" then
                            table.remove(charData.professions, i)
                        end
                    end

                    for i, prof in ipairs(charData.professions) do
                        local pBtn = row.profButtons[i]
                        if not pBtn then
                            pBtn = CreateFramedIconButton(row.profContainer, 22, "Interface\\Icons\\INV_Misc_QuestionMark")

                            pBtn.cdDot = pBtn:CreateTexture(nil, "OVERLAY")
                            pBtn.cdDot:SetSize(8, 8)
                            pBtn.cdDot:SetPoint("TOPRIGHT", 2, 2)
                            pBtn.cdDot:SetTexture("Interface\\FriendsFrame\\StatusIcon-Online")
                            pBtn.cdDot:Hide()

                            pBtn.rankText = pBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                            pBtn.rankText:SetPoint("LEFT", pBtn, "RIGHT", 4, 0)
                            pBtn.rankText:SetTextColor(0.80, 0.84, 0.90)

                            pBtn:SetScript("OnEnter", function(self)
                                self:SetBackdropBorderColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 1)
                                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                                GameTooltip:AddLine(self.profName, 1, 1, 1)
                                GameTooltip:AddLine("Level: " .. self.profRank .. " / " .. self.profMax, 1, 0.82, 0)
                                if self.profCooldowns and next(self.profCooldowns) then
                                    GameTooltip:AddLine(" ")
                                    GameTooltip:AddLine("Tracked Cooldowns:", 0.2, 0.8, 0.8)
                                    local tNow = time()
                                    for _, cd in pairs(self.profCooldowns) do
                                        local rem = (cd.expiresAt or 0) - tNow
                                        if rem > 0 then
                                            GameTooltip:AddDoubleLine(cd.name or "Cooldown", FormatCooldownRemaining(rem), 1, 1, 1, 1, 0.5, 0)
                                        else
                                            GameTooltip:AddDoubleLine(cd.name or "Cooldown", "Ready!", 1, 1, 1, 0, 1, 0)
                                        end
                                    end
                                end
                                GameTooltip:AddLine("<Click to view recipes>", 0, 1, 0)
                                GameTooltip:Show()
                            end)
                            pBtn:SetScript("OnLeave", function(self)
                                self:SetBackdropBorderColor(THEME.border[1], THEME.border[2], THEME.border[3], 1)
                                GameTooltip:Hide()
                            end)

                            row.profButtons[i] = pBtn
                        end

                        pBtn.profName = prof.name
                        pBtn.profRank = prof.rank
                        pBtn.profMax = prof.maxRank
                        pBtn.profCooldowns = prof.cooldowns

                        if pBtn.cdDot then
                            local hasTracked = false
                            local anyReady = false
                            if prof.cooldowns then
                                for _, cd in pairs(prof.cooldowns) do
                                    hasTracked = true
                                    if (cd.expiresAt or 0) <= now then
                                        anyReady = true
                                    end
                                end
                            end
                            if hasTracked then
                                if anyReady then
                                    pBtn.cdDot:SetTexture("Interface\\FriendsFrame\\StatusIcon-Online")
                                else
                                    pBtn.cdDot:SetTexture("Interface\\FriendsFrame\\StatusIcon-Away")
                                end
                                pBtn.cdDot:Show()
                            else
                                pBtn.cdDot:Hide()
                            end
                        end

                        pBtn:SetScript("OnClick", function(self)
                            AM.UI:ShowRecipes(row.charName, self.profName)
                        end)

                        pBtn.icon:SetTexture(prof.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
                        pBtn.rankText:SetText(prof.rank)

                        pBtn:SetPoint("LEFT", row.profContainer, "LEFT", currentX, 0)
                        currentX = currentX + 22 + pBtn.rankText:GetStringWidth() + 12

                        pBtn:Show()
                    end
                end

                local aucCount = (charData.auctions) and #charData.auctions or 0
                if aucCount > 0 then
                    row.aucCount:SetText(aucCount)
                    row.aucBtn:Show()
                else
                    row.aucBtn:Hide()
                end

                local hasMail = false
                local hasNewMail = false
                if charData.hasNewMail then hasNewMail = true end
                if charData.mail then
                    for _, v in pairs(charData.mail) do
                        if v > 0 then
                            hasMail = true
                            break
                        end
                    end
                end
                if charData.mailCount and charData.mailCount > 0 then hasMail = true end
                if charData.mailMoney and charData.mailMoney > 0 then hasMail = true end
                if charData.auctions then
                    for _, auc in ipairs(charData.auctions) do
                        if auc.expires and now >= (auc.expires + 3600) then
                            local deliveryTime = auc.expires + 3600
                            if not charData.lastMailCheck or charData.lastMailCheck < deliveryTime then
                                hasMail = true
                                hasNewMail = true
                                break
                            end
                        end
                    end
                end
                if hasNewMail then hasMail = true end

                row.mailBtn:SetShown(hasMail)
                row.mailGlow:SetShown(hasNewMail)
                row.goldText:SetText(FormatGold(money))

                row:Show()
                index = index + 1
            end
        end
    end
    
    local pitch = isCooldownsTab and 50 or 46
    AM.UI.MainFrame.scrollChild:SetHeight(math.max(1, (index - 1) * pitch))
    AM.UI.MainFrame.totalGoldValue:SetText(FormatGold(totalGold))
end

SLASH_ALTMANAGER1 = "/altmanager"
SLASH_ALTMANAGER2 = "/am"
SLASH_ALTMANAGER3 = "/foreveraltmanager"
SLASH_ALTMANAGER4 = "/fam"
SlashCmdList["ALTMANAGER"] = function(msg)
    msg = msg and string.gsub(msg, "^%s*(.-)%s*$", "%1") or ""
    local cmd, arg = strsplit(" ", msg, 2)
    cmd = cmd and cmd:lower() or ""
    if cmd == "cols" or cmd == "columns" or cmd == "width" then
        local num = tonumber(arg)
        if num then
            num = math.max(8, math.min(20, num))
            if AM.DB and AM.DB.SetBagColumns then
                AM.DB:SetBagColumns(num)
            end
            if AM.BagUI and AM.BagUI.SetColumns then
                AM.BagUI:SetColumns(num, true, true)
            end
            print(string.format("|cffffff00AltManager|r: Bag columns set to %d.", num))
        else
            local cur = (AM.DB and AM.DB.GetBagColumns and AM.DB:GetBagColumns()) or 10
            print(string.format("|cffffff00AltManager|r: Current bag columns: %d. Usage: /am cols <8-20>", cur))
        end
    else
        AM.UI:ToggleMainFrame()
    end
end

-- Money Frame Injection for Alt Wealth Tracking
function AM.UI:PopulateWealthTooltip(tooltip)
    if not tooltip then return end
    tooltip:AddLine("AltManager Wealth", 1, 0.82, 0)
    
    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    if not AltManagerDB or not AltManagerDB[ruleset] or not AltManagerDB[ruleset][faction] then return end
    
    local totalGold = 0
    local totalMailGold = 0
    local totalAuctionGold = 0
    local chars = {}
    for cName, cData in pairs(AltManagerDB[ruleset][faction]) do
        if type(cData) == "table" and not cData.isIgnored then
            local m = cData.money or 0
            table.insert(chars, {name = cName, class = cData.class, money = m})
            totalGold = totalGold + m
            totalMailGold = totalMailGold + (cData.mailMoney or 0)
            if cData.auctions then
                for _, auc in ipairs(cData.auctions) do
                    totalAuctionGold = totalAuctionGold + (auc.buyout or 0)
                end
            end
        end
    end
    table.sort(chars, function(a, b) return a.money > b.money end)
    
    for _, c in ipairs(chars) do
        if c.money > 0 then
            local cr, cg, cb = 1, 1, 1
            local classColor = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
            if classColor then cr, cg, cb = classColor.r, classColor.g, classColor.b end
            tooltip:AddDoubleLine(c.name, FormatGold(c.money), cr, cg, cb, 1, 1, 1)
        end
    end
    
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine("Total Character Gold:", FormatGold(totalGold), 0, 1, 0, 0, 1, 0)
    if totalMailGold > 0 then
        tooltip:AddDoubleLine("Pending Mail Gold:", FormatGold(totalMailGold), 1, 0.82, 0, 1, 1, 1)
    end
    if totalAuctionGold > 0 then
        tooltip:AddDoubleLine("Active Auctions (Buyout):", FormatGold(totalAuctionGold), 0.7, 0.7, 0.7, 1, 1, 1)
    end
end

local function InjectMoneyTooltip(frame)
    if not frame then return end
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    AM.UI:PopulateWealthTooltip(GameTooltip)
    GameTooltip:Show()
end


local function HookFrameAndChildren(f)
    if not f or f.AM_Hooked then return end
    f:EnableMouse(true)
    if f:GetScript("OnEnter") then
        f:HookScript("OnEnter", InjectMoneyTooltip)
    else
        f:SetScript("OnEnter", InjectMoneyTooltip)
    end
    if f:GetScript("OnLeave") then
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    else
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    f.AM_Hooked = true
end

local function HookMoneyFrames()
    local framesToHook = {}
    if ContainerFrame1MoneyFrame then table.insert(framesToHook, ContainerFrame1MoneyFrame) end
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.MoneyFrame then table.insert(framesToHook, ContainerFrameCombinedBags.MoneyFrame) end
    if CharacterFrameMoneyFrame then table.insert(framesToHook, CharacterFrameMoneyFrame) end
    
    for _, f in ipairs(framesToHook) do
        HookFrameAndChildren(f)
        for _, child in ipairs({f:GetChildren()}) do
            HookFrameAndChildren(child)
        end
    end
end

-- Hook bags when they are opened
if OpenAllBags then hooksecurefunc("OpenAllBags", HookMoneyFrames) end
if ToggleAllBags then hooksecurefunc("ToggleAllBags", HookMoneyFrames) end
if ToggleBackpack then hooksecurefunc("ToggleBackpack", HookMoneyFrames) end
if OpenBackpack then hooksecurefunc("OpenBackpack", HookMoneyFrames) end

-- Try to hook them right away too
C_Timer.After(1, HookMoneyFrames)
