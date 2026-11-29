local addonName, AM = ...

AM.Windows = {}

-- Detect whether live container item buttons are protected in this client.
-- If they are, they cannot be moved by insecure code during combat, so sort
-- layouts are pre-computed out of combat and applied through a secure handler.
local LIVE_BTN_PROTECTED = false
do
    local ok, probe = pcall(CreateFrame, "ItemButton", nil, UIParent, "ContainerFrameItemButtonTemplate")
    if ok and probe then
        LIVE_BTN_PROTECTED = probe.IsProtected and probe:IsProtected() and true or false
        probe:Hide()
    else
        LIVE_BTN_PROTECTED = true
    end
end

local function AM_InLockdown()
    return LIVE_BTN_PROTECTED and InCombatLockdown and InCombatLockdown()
end

local SORT_MODES = { "default", "rarity", "value", "name", "trash" }

-- Restricted snippet run by the secure sort buttons (works in combat).
local SECURE_SORT_SNIPPET = [=[
    local h = self:GetFrameRef("am_handler")
    if not h then return end
    local mode = self:GetAttribute("am_sortmode") or "default"
    local cur = h:GetAttribute("cursort") or "default"
    if mode ~= "default" and cur == mode then mode = "default" end
    h:SetAttribute("cursort", mode)
    local layout = h:GetAttribute("layout-" .. mode)
    if not layout then return end
    for idx, x, y in string.gmatch(layout, "(%d+):(%-?%d+):(%-?%d+)") do
        local b = h:GetFrameRef("b" .. idx)
        if b then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", h, "TOPLEFT", tonumber(x), tonumber(y))
        end
    end
]=]

local function CreateIconButton(parent, name, iconTexture, tooltip, point, relativeTo, relativePoint, x, y, onClick, template)
    local btn = CreateFrame("Button", name, parent, template)
    btn:SetSize(24, 24)
    btn:SetPoint(point, relativeTo, relativePoint, x, y)
    btn:SetNormalTexture(iconTexture)
    btn:SetPushedTexture(iconTexture)
    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    
    if btn:GetNormalTexture() then btn:GetNormalTexture():SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    if btn:GetPushedTexture() then btn:GetPushedTexture():SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(tooltip)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function(self) GameTooltip:Hide() end)
    if onClick then
        if template then
            -- Secure templates own OnClick; run our insecure logic after the secure snippet
            btn:HookScript("OnClick", onClick)
        else
            btn:SetScript("OnClick", onClick)
        end
    end
    return btn
end

local function AM_FormatGold(money)
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(money)
    end
    local gold = math.floor(money / 10000)
    local silver = math.floor((money % 10000) / 100)
    local copper = money % 100
    return string.format("%dg %ds %dc", gold, silver, copper)
end

function AM:GetLiveBankBags()
    local mainBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
    local tab1 = (Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1) or 6
    
    local mainSlots = (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(mainBankID)) or 0
    local tab1Slots = (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(tab1)) or 0
    
    local primaryBank = mainBankID
    if tab1Slots > 0 and mainSlots > 0 then
        local mainHasItems = false
        for s = 1, mainSlots do
            if C_Container.GetContainerItemLink(mainBankID, s) then
                mainHasItems = true
                break
            end
        end
        local tab1HasItems = false
        for s = 1, tab1Slots do
            if C_Container.GetContainerItemLink(tab1, s) then
                tab1HasItems = true
                break
            end
        end
        if tab1HasItems and not mainHasItems then
            primaryBank = tab1
        elseif mainHasItems and not tab1HasItems then
            primaryBank = mainBankID
        elseif tab1Slots > mainSlots then
            primaryBank = tab1
        else
            primaryBank = mainBankID
        end
    elseif tab1Slots > 0 then
        primaryBank = tab1
    else
        primaryBank = mainBankID
    end
    
    local bankBags = { primaryBank }
    
    local startBag = 6
    if primaryBank == 6 then startBag = 7 end
    local endBag = startBag + (NUM_BANKBAGSLOTS or 7) - 1
    
    for b = startBag, endBag do
        local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(b)
        if n and n > 0 then
            local invID = ContainerIDToInventoryID and ContainerIDToInventoryID(b)
            local hasEquippedBag = invID and GetInventoryItemLink and (GetInventoryItemLink("player", invID) ~= nil)
            local hasItems = false
            for s = 1, n do
                if C_Container.GetContainerItemLink(b, s) then
                    hasItems = true
                    break
                end
            end
            if hasEquippedBag or hasItems then
                table.insert(bankBags, b)
            end
        end
    end
    
    return bankBags
end

function AM:SellTrashItems()
    if AM.isSellingTrash then return end
    
    local sellQueue = {}

    for bag = 0, NUM_BAG_SLOTS do
        local slots = C_Container.GetContainerNumSlots(bag)
        if slots then
            for slot = 1, slots do
                local itemID = C_Container.GetContainerItemID(bag, slot)
                if itemID then
                    local _, _, rarity, _, _, _, _, _, _, _, sellPrice
                    if C_Item and C_Item.GetItemInfo then
                        _, _, rarity, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(itemID)
                    else
                        _, _, rarity, _, _, _, _, _, _, _, sellPrice = GetItemInfo(itemID)
                    end
                    if (rarity == 0 or (AM.DB and AM.DB.IsTrash and AM.DB:IsTrash(AM.DB.GetFullPlayerName and AM.DB:GetFullPlayerName() or "", bag, slot, itemID))) and (sellPrice and sellPrice > 0) then
                        local info = C_Container.GetContainerItemInfo(bag, slot)
                        if info and not info.isLocked then
                            table.insert(sellQueue, {bag = bag, slot = slot, itemID = itemID, price = sellPrice, count = info.stackCount})
                        end
                    end
                end
            end
        end
    end

    if #sellQueue == 0 then return end
    
    AM.isSellingTrash = true
    local totalSold = 0
    local soldItems = 0

    if not AM.sellFrame then
        AM.sellFrame = CreateFrame("Frame")
    end

    local lastTick = 0
    AM.sellFrame:SetScript("OnUpdate", function(self, elapsed)
        lastTick = lastTick + elapsed
        -- Wait 0.1s between each sale to avoid server throttling
        if lastTick < 0.1 then return end
        lastTick = 0

        -- Stop if merchant window was closed (give it a grace period for the first tick)
        if not MerchantFrame or not MerchantFrame:IsShown() then
            AM.isSellingTrash = false
            self:SetScript("OnUpdate", nil)
            return
        end
        
        local item = table.remove(sellQueue, 1)
        if not item then
            AM.isSellingTrash = false
            self:SetScript("OnUpdate", nil)
            if soldItems > 0 then
                print(string.format("|cffffff00AltManager|r: Sold %d trash items for %s", soldItems, AM_FormatGold(totalSold)))
            end
            return
        end

        local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
        if info and not info.isLocked and info.itemID == item.itemID then
            totalSold = totalSold + (item.price * item.count)
            soldItems = soldItems + 1
            C_Container.UseContainerItem(item.bag, item.slot)
        end
    end)
end

-- { [itemID] = true (opens without unlock) or false (locked container, opens once unlocked) }
local OPENABLE_CONTAINERS = {
    [5335]   = true,  -- A Sack of Coins
    [5523]   = true,  -- Small Barnacled Clam
    [5524]   = true,  -- Thick-shelled Clam
    [5738]   = true,  -- Covert Ops Pack
    [5758]   = false, -- Mithril Lockbox
    [5759]   = false, -- Thorium Lockbox
    [5760]   = false, -- Eternium Lockbox
    [5857]   = true,  -- Gnome Prize Box
    [5858]   = true,  -- Goblin Prize Box
    [6307]   = true,  -- Message in a Bottle
    [6351]   = true,  -- Dented Crate
    [6352]   = true,  -- Waterlogged Crate
    [6353]   = true,  -- Small Chest
    [6354]   = false, -- Small Locked Chest
    [6355]   = false, -- Sturdy Locked Chest
    [6356]   = true,  -- Battered Chest
    [6357]   = true,  -- Sealed Crate
    [6643]   = true,  -- Bloated Brilliant Smallfish
    [6644]   = true,  -- Bloated Mackerel
    [6645]   = true,  -- Bloated Mud Snapper
    [6646]   = true,  -- Bloated Albacore
    [6647]   = true,  -- Bloated Bristle Whisker Catfish
    [6715]   = true,  -- Ruined Jumper Cables
    [6755]   = true,  -- A Small Container of Gems
    [6827]   = true,  -- Box of Supplies
    [7190]   = true,  -- Scorched Rocket Boots
    [7209]   = false, -- Tazan's Satchel
    [7868]   = false, -- Thieven' Kit
    [7870]   = true,  -- Thaumaturgy Vessel Lockbox
    [7973]   = true,  -- Big-mouth Clam
    [8049]   = true,  -- Gnarlpine Necklace
    [8366]   = true,  -- Bloated Mithril Head Trout
    [8484]   = true,  -- Gadgetzan Water Co. Care Package
    [8502]   = true,  -- Bronze Lotterybox
    [8503]   = true,  -- Heavy Bronze Lotterybox
    [8504]   = true,  -- Iron Lotterybox
    [8505]   = true,  -- Heavy Iron Lotterybox
    [8506]   = true,  -- Mithril Lotterybox
    [8507]   = true,  -- Heavy Mithril Lotterybox
    [8647]   = true,  -- Egg Crate
    [9265]   = true,  -- Cuergo's Hidden Treasure
    [9276]   = true,  -- Pirate's Footlocker
    [9363]   = true,  -- Sparklematic-Wrapped Box
    [9529]   = true,  -- Internal Warrior Equipment Kit L25
    [9532]   = true,  -- Internal Warrior Equipment Kit L30
    [9537]   = true,  -- Neatly Wrapped Box
    [9539]   = true,  -- Box of Rations
    [9540]   = true,  -- Box of Spells
    [9541]   = true,  -- Box of Goodies
    [10456]  = true,  -- A Bulging Coin Purse
    [10479]  = true,  -- Kovic's Trading Satchel
    [10569]  = true,  -- Hoard of the Black Dragonflight
    [10595]  = true,  -- Kum'isha's Junk
    [10695]  = true,  -- Box of Empty Vials
    [10752]  = true,  -- Emerald Encrusted Chest
    [10773]  = true,  -- Hakkari Urn
    [10834]  = true,  -- Felhound Tracker Kit
    [11024]  = true,  -- Evergreen Herb Casing
    [11107]  = true,  -- A Small Pack
    [11442]  = true,  -- Stormwind Deputy Kit
    [11568]  = true,  -- Torwa's Pouch
    [11617]  = true,  -- Eridan's Supplies
    [11883]  = true,  -- A Dingy Fanny Pack
    [11887]  = true,  -- Cenarion Circle Cache
    [11912]  = true,  -- Package of Empty Ooze Containers
    [11937]  = true,  -- Fat Sack of Coins
    [11938]  = true,  -- Sack of Gems
    [11955]  = true,  -- Bag of Empty Ooze Containers
    [11966]  = true,  -- Small Sack of Coins
    [12033]  = false, -- Thaurissan Family Jewels
    [12122]  = true,  -- Kum'isha's Junk
    [12339]  = true,  -- Vaelan's Gift
    [12849]  = true,  -- Demon Kissed Sack
    [13247]  = true,  -- Quartermaster Zigris' Footlocker
    [13874]  = true,  -- Heavy Crate
    [13875]  = false, -- Ironbound Locked Chest
    [13881]  = true,  -- Bloated Redgill
    [13891]  = true,  -- Bloated Whitescale Salmon
    [13918]  = false, -- Reinforced Locked Chest
    [15102]  = true,  -- Un'Goro Tested Sample
    [15103]  = true,  -- Corrupt Tested Sample
    [15699]  = true,  -- Small Brown-wrapped Package
    [15874]  = true,  -- Soft-shelled Clam
    [15876]  = true,  -- Nathanos' Chest
    [15902]  = true,  -- A Crazy Grab Bag
    [16783]  = true,  -- Bundle of Reports
    [16882]  = false, -- Battered Junkbox
    [16883]  = false, -- Worn Junkbox
    [16884]  = false, -- Sturdy Junkbox
    [16885]  = false, -- Heavy Junkbox
    [17685]  = true,  -- Smokywood Pastures Sampler
    [17726]  = true,  -- Smokywood Pastures Special Gift
    [17727]  = true,  -- Smokywood Pastures Gift Pack
    [17962]  = true,  -- Blue Sack of Gems
    [17963]  = true,  -- Green Sack of Gems
    [17964]  = true,  -- Gray Sack of Gems
    [17965]  = true,  -- Yellow Sack of Gems
    [17969]  = true,  -- Red Sack of Gems
    [18636]  = true,  -- Ruined Jumper Cables XL
    [18804]  = true,  -- Lord Grayson's Satchel
    [19035]  = true,  -- Lard's Special Picnic Basket
    [19150]  = true,  -- Sentinel Basic Care Package
    [19151]  = true,  -- Sentinel Standard Care Package
    [19152]  = true,  -- Sentinel Advanced Care Package
    [19153]  = true,  -- Outrider Advanced Care Package
    [19154]  = true,  -- Outrider Basic Care Package
    [19155]  = true,  -- Outrider Standard Care Package
    [19296]  = true,  -- Greater Darkmoon Prize
    [19297]  = true,  -- Lesser Darkmoon Prize
    [19298]  = true,  -- Minor Darkmoon Prize
    [19422]  = true,  -- Darkmoon Faire Fortune
    [19425]  = true,  -- Mysterious Lockbox
    [20228]  = true,  -- Defiler's Advanced Care Package
    [20229]  = true,  -- Defiler's Basic Care Package
    [20230]  = true,  -- Defiler's Standard Care Package
    [20231]  = true,  -- Arathor Advanced Care Package
    [20233]  = true,  -- Arathor Basic Care Package
    [20236]  = true,  -- Arathor Standard Care Package
    [20367]  = true,  -- Hunting Gear
    [20393]  = true,  -- Treat Bag
    [20469]  = true,  -- Decoded True Believer Clippings
    [20601]  = true,  -- Sack of Spoils
    [20602]  = true,  -- Chest of Spoils
    [20603]  = true,  -- Bag of Spoils
    [20708]  = true,  -- Tightly Sealed Trunk
    [20766]  = true,  -- Slimy Bag
    [20767]  = true,  -- Scum Covered Bag
    [20768]  = true,  -- Oozing Bag
    [20805]  = true,  -- Followup Logistics Assignment
    [20808]  = true,  -- Combat Assignment
    [20809]  = true,  -- Tactical Assignment
    [21042]  = true,  -- Narain's Special Kit
    [21113]  = true,  -- Watertight Trunk
    [21131]  = true,  -- Followup Combat Assignment
    [21132]  = true,  -- Logistics Assignment
    [21133]  = true,  -- Followup Tactical Assignment
    [21150]  = true,  -- Iron Bound Trunk
    [21156]  = true,  -- Scarab Bag
    [21162]  = true,  -- Bloated Oily Blackmouth
    [21163]  = true,  -- Bloated Firefin Snapper
    [21164]  = true,  -- Bloated Rockscale Cod
    [21191]  = true,  -- Carefully Wrapped Present
    [21216]  = true,  -- Smokywood Pastures Extra-Special Gift
    [21228]  = true,  -- Mithril Bound Trunk
    [21243]  = true,  -- Bloated Glossy Mightfish
    [21266]  = true,  -- Logistics Assignment
    [21270]  = true,  -- Gently Shaken Gift
    [21271]  = true,  -- Gently Shaken Gift
    [21310]  = true,  -- Gaily Wrapped Present
    [21315]  = true,  -- Smokywood Satchel
    [21327]  = true,  -- Ticking Present
    [21363]  = true,  -- Festive Gift
    [21386]  = true,  -- Followup Logistics Assignment
    [21509]  = true,  -- Ahn'Qiraj War Effort Supplies
    [21510]  = true,  -- Ahn'Qiraj War Effort Supplies
    [21511]  = true,  -- Ahn'Qiraj War Effort Supplies
    [21512]  = true,  -- Ahn'Qiraj War Effort Supplies
    [21513]  = true,  -- Ahn'Qiraj War Effort Supplies
    [21528]  = true,  -- Colossal Bag of Loot
    [21640]  = true,  -- Lunar Festival Fireworks Pack
    [21740]  = true,  -- Small Rocket Recipes
    [21741]  = true,  -- Cluster Rocket Recipes
    [21746]  = true,  -- Lucky Red Envelope
    [21812]  = true,  -- Box of Chocolates
    [21975]  = true,  -- Pledge of Adoration: Stormwind
    [21979]  = true,  -- Gift of Adoration: Darnassus
    [21980]  = true,  -- Gift of Adoration: Ironforge
    [21981]  = true,  -- Gift of Adoration: Stormwind
    [22137]  = true,  -- Ysida's Satchel
    [22152]  = true,  -- Anthion's Pouch
    [22154]  = true,  -- Pledge of Adoration: Ironforge
    [22155]  = true,  -- Pledge of Adoration: Darnassus
    [22156]  = true,  -- Pledge of Adoration: Orgrimmar
    [22157]  = true,  -- Pledge of Adoration: Undercity
    [22158]  = true,  -- Pledge of Adoration: Thunder Bluff
    [22159]  = true,  -- Pledge of Friendship: Darnassus
    [22160]  = true,  -- Pledge of Friendship: Ironforge
    [22161]  = true,  -- Pledge of Friendship: Orgrimmar
    [22162]  = true,  -- Pledge of Friendship: Thunder Bluff
    [22163]  = true,  -- Pledge of Friendship: Undercity
    [22164]  = true,  -- Gift of Adoration: Orgrimmar
    [22165]  = true,  -- Gift of Adoration: Thunder Bluff
    [22166]  = true,  -- Gift of Adoration: Undercity
    [22167]  = true,  -- Gift of Friendship: Darnassus
    [22168]  = true,  -- Gift of Friendship: Ironforge
    [22169]  = true,  -- Gift of Friendship: Orgrimmar
    [22170]  = true,  -- Gift of Friendship: Stormwind
    [22171]  = true,  -- Gift of Friendship: Thunder Bluff
    [22172]  = true,  -- Gift of Friendship: Undercity
    [22178]  = true,  -- Pledge of Friendship: Stormwind
    [22320]  = true,  -- Mux's Quality Goods
    [22568]  = true,  -- Sealed Craftsman's Writ
    [22648]  = true,  -- Hive'Ashi Dossier
    [22649]  = true,  -- Hive'Regal Dossier
    [22650]  = true,  -- Hive'Zora Dossier
    [22746]  = true,  -- Buccaneer's Uniform
    [23022]  = true,  -- Curmudgeon's Payoff
    [23224]  = true,  -- Summer Gift Package
    [24477]  = true,  -- Jaggal Clam
    [34743]  = true,  -- Large Borean Clam
    [45909]  = true,  -- Abyssal Clam
    [61202]  = true,  -- Soft-Shelled Clam
    [81655]  = true,  -- Darksoil Clam
    [4632]   = false, -- Ornate Bronze Lockbox
    [4633]   = false, -- Heavy Bronze Lockbox
    [4634]   = false, -- Iron Lockbox
    [4636]   = false, -- Strong Iron Lockbox
    [4637]   = false, -- Steel Lockbox
    [4638]   = false, -- Reinforced Steel Lockbox
    [189419] = true,  -- Fire Resist Plate Gear
    [189420] = true,  -- Fire Resist Plate Gear
    [189421] = true,  -- Fire Resist Leather Gear
    [189426] = true,  -- Raid Consumables
    [189427] = true,  -- More Raid Consumables
    [191656] = true,  -- Death's Essence
    [243299] = true,  -- Big Bag o' Gold
    [249900] = true,  -- Regurgitated Seed Pod
    [270257] = true,  -- Captain Sander's Locker
    [271994] = true,  -- Undermine Satchel
    [272151] = true,  -- Damaged Undermine Supply Crate
    [273318] = true,  -- Pack of Journeyman Supplies
    [273319] = true,  -- Pack of Apprentice Supplies
    [273320] = true,  -- Pack of Expert Supplies
    [273321] = true,  -- Pack of Artisan Supplies
    [274974] = true,  -- Message in a Bottle
    [276278] = true,  -- Handful of Coins
    [276279] = true,  -- Small Bag of Coins
    [276280] = true,  -- Hefty Sack of Coins
    [276785] = true,  -- Danitha's Satchel
    [277534] = true,  -- Arena Spoils
    [277651] = true,  -- Bundle of Scrolls
    [280567] = true,  -- Small Sack of Gems
    [280943] = true,  -- Tome of Tremayne Family Blacksmithing Techniques
    [281680] = true,  -- Customer Service Care Package
    [284271] = true,  -- Emergency Cache
    [284583] = true,  -- Coin Pouch
    [284584] = true,  -- Coin Pouch
    [284585] = true,  -- Coin Pouch
    [284586] = true,  -- Coin Pouch
    [285168] = true,  -- Theramore Basic Care Package
    [285169] = true,  -- Theramore Standard Care Package
    [285170] = true,  -- Theramore Advanced Care Package
    [285171] = true,  -- Darkspear Basic Care Package
    [285172] = true,  -- Darkspear Standard Care Package
    [285173] = true,  -- Darkspear Advanced Care Package
    [285366] = true,  -- Whirleygig's Supply Stash
    [286210] = true,  -- A Winter Veil Gift
}

local function IsLockedTooltipText(text)
    if not text or type(text) ~= "string" then return false end
    if AM and AM.IsSecret and AM:IsSecret(text) then return false end
    if LOCKED and text == LOCKED then return true end
    local lower = text:lower()
    return lower == "locked" or lower == "verriegelt" or lower == "verrouillé" or lower == "bloqueado"
end

local function IsOpenableTooltipText(text)
    if not text or type(text) ~= "string" then return false end
    if AM and AM.IsSecret and AM:IsSecret(text) then return false end
    if (ITEM_OPENABLE and string.find(text, ITEM_OPENABLE, 1, true)) or
       (ITEM_OPENABLE_PVP and string.find(text, ITEM_OPENABLE_PVP, 1, true)) then
        return true
    end
    local lower = text:lower()
    return string.find(lower, "right%s*click%s*to%s*open") ~= nil
        or string.find(lower, "rechtsklick zum öffnen") ~= nil
        or string.find(lower, "clic droit pour ouvrir") ~= nil
        or string.find(lower, "haz clic derecho para abrir") ~= nil
end

function AM:IsContainerSlotLocked(bag, slot)
    if not bag or not slot then return false end

    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local data = C_TooltipInfo.GetBagItem(bag, slot)
        if data and data.lines and not (AM and AM.IsSecret and AM:IsSecret(data.lines)) then
            local lineCount = 0
            for _, line in ipairs(data.lines) do
                if line and not (AM and AM.IsSecret and AM:IsSecret(line)) then
                    lineCount = lineCount + 1
                    if IsLockedTooltipText(line.leftText) then
                        return true
                    end
                    if line.args and not (AM and AM.IsSecret and AM:IsSecret(line.args)) then
                        for _, arg in ipairs(line.args) do
                            if type(arg) == "table" and not (AM and AM.IsSecret and AM:IsSecret(arg)) and IsLockedTooltipText(arg.stringVal) then
                                return true
                            end
                        end
                    end
                end
            end
            if lineCount > 0 then
                return false
            end
        end
    end

    local tip = AM.ScanTooltip or (AM.GetScanTooltip and AM.GetScanTooltip())
    if tip and tip.SetBagItem then
        tip:SetOwner(WorldFrame, "ANCHOR_NONE")
        tip:ClearLines()
        local ok = pcall(tip.SetBagItem, tip, bag, slot)
        if ok then
            local numLines = tip:NumLines()
            if numLines and not (AM and AM.IsSecret and AM:IsSecret(numLines)) and numLines > 0 then
                local tipName = tip:GetName() or "AltManagerScanTooltip"
                local isLocked = false
                for i = 1, numLines do
                    local leftFS = _G[tipName .. "TextLeft" .. i]
                    local text = leftFS and leftFS:GetText()
                    if IsLockedTooltipText(text) then
                        isLocked = true
                        break
                    end
                end
                tip:Hide()
                return isLocked
            end
        end
        tip:Hide()
    end

    return false
end

local function SafeGetSlotItemID(bag, slot)
    local itemID
    if C_Container and C_Container.GetContainerItemID then
        itemID = C_Container.GetContainerItemID(bag, slot)
    elseif GetContainerItemID then
        itemID = GetContainerItemID(bag, slot)
    end
    if itemID and not (AM and AM.IsSecret and AM:IsSecret(itemID)) then
        return itemID
    end
    local link
    if C_Container and C_Container.GetContainerItemLink then
        link = C_Container.GetContainerItemLink(bag, slot)
    elseif GetContainerItemLink then
        link = GetContainerItemLink(bag, slot)
    end
    if link and type(link) == "string" and not (AM and AM.IsSecret and AM:IsSecret(link)) then
        return tonumber(string.match(link, "item:(%d+)"))
    end
    return nil
end

function AM:IsOpenableContainer(bag, slot, itemID)
    if not bag or not slot then return false end
    itemID = itemID or SafeGetSlotItemID(bag, slot)
    if not itemID or (AM and AM.IsSecret and AM:IsSecret(itemID)) then return false end

    -- Check required player level
    local reqLevel, equipLoc
    if C_Item and C_Item.GetItemInfo then
        _, _, _, _, reqLevel, _, _, _, equipLoc = C_Item.GetItemInfo(itemID)
    elseif GetItemInfo then
        _, _, _, _, reqLevel, _, _, _, equipLoc = GetItemInfo(itemID)
    end
    if reqLevel and not (AM and AM.IsSecret and AM:IsSecret(reqLevel)) then
        local playerLevel = (UnitLevel and UnitLevel("player")) or 60
        if reqLevel > playerLevel then
            return false
        end
    end

    -- 1. Fast path: Known openable containers & clams table
    local allowed = OPENABLE_CONTAINERS[itemID]
    if allowed == true then
        return true
    elseif allowed == false then
        return not AM:IsContainerSlotLocked(bag, slot)
    end

    -- 2. Dynamic fallback for unknown containers: check C_Container item info hasLoot flag
    local info
    if C_Container and C_Container.GetContainerItemInfo then
        info = C_Container.GetContainerItemInfo(bag, slot)
    end
    if not info or (AM and AM.IsSecret and AM:IsSecret(info)) then
        return false
    end
    if not info.hasLoot or (AM and AM.IsSecret and AM:IsSecret(info.hasLoot)) then
        return false
    end

    -- Equipment and bags are never openable containers
    if equipLoc and not (AM and AM.IsSecret and AM:IsSecret(equipLoc)) and equipLoc ~= "" then
        return false
    end

    -- Do not open items that start a quest
    if AM.DB and AM.DB.ItemStartsQuest and AM.DB:ItemStartsQuest(itemID, nil, bag, slot) then
        return false
    end

    -- Do not open locked containers
    if AM:IsContainerSlotLocked(bag, slot) then
        return false
    end

    return true
end

function AM:GetTotalFreeBagSlots()
    local totalFree = 0
    local numBags = (Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots) or NUM_BAG_SLOTS or 4
    for bag = 0, numBags do
        local free, family
        if C_Container and C_Container.GetContainerNumFreeSlots then
            free, family = C_Container.GetContainerNumFreeSlots(bag)
        elseif GetContainerNumFreeSlots then
            free, family = GetContainerNumFreeSlots(bag)
        end
        if free and not (AM and AM.IsSecret and AM:IsSecret(free)) and (family == nil or family == 0) then
            totalFree = totalFree + free
        end
    end
    return totalFree
end

function AM:FindNextOpenableContainer()
    local numBags = (Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots) or NUM_BAG_SLOTS or 4
    for bag = 0, numBags do
        local slots
        if C_Container and C_Container.GetContainerNumSlots then
            slots = C_Container.GetContainerNumSlots(bag)
        elseif GetContainerNumSlots then
            slots = GetContainerNumSlots(bag)
        end
        if slots and not (AM and AM.IsSecret and AM:IsSecret(slots)) then
            for slot = 1, slots do
                local key = bag .. "_" .. slot
                if not (AM.ignoredOpenSlots and AM.ignoredOpenSlots[key]) then
                    local itemID = SafeGetSlotItemID(bag, slot)
                    if itemID and AM:IsOpenableContainer(bag, slot, itemID) then
                        return bag, slot, itemID
                    end
                end
            end
        end
    end
    return nil, nil, nil
end

function AM:HasOpenableContainers()
    local b = AM:FindNextOpenableContainer()
    return b ~= nil
end

local function IsPlayerCastingSafe()
    if C_Secrets and C_Secrets.ShouldUnitSpellCastingBeSecret and C_Secrets.ShouldUnitSpellCastingBeSecret("player") then
        return true
    end
    if UnitCastingInfo then
        local ok, name = pcall(UnitCastingInfo, "player")
        if ok and name and not (AM and AM.IsSecret and AM:IsSecret(name)) then
            return true
        end
    end
    if UnitChannelInfo then
        local ok, name = pcall(UnitChannelInfo, "player")
        if ok and name and not (AM and AM.IsSecret and AM:IsSecret(name)) then
            return true
        end
    end
    return false
end

local function IsInteractionWindowOpen()
    return (MerchantFrame and MerchantFrame:IsShown())
        or (MailFrame and MailFrame:IsShown())
        or (TradeFrame and TradeFrame:IsShown())
        or (BankFrame and BankFrame:IsShown())
        or (GuildBankFrame and GuildBankFrame:IsShown())
        or (AuctionFrame and AuctionFrame:IsShown())
        or (AuctionHouseFrame and AuctionHouseFrame:IsShown())
        or (GossipFrame and GossipFrame:IsShown())
        or (QuestFrame and QuestFrame:IsShown())
        or (LootFrame and LootFrame:IsShown())
end

function AM:StopAutoOpenContainers()
    AM.isOpeningContainers = false
    if AM.openContainerFrame then
        AM.openContainerFrame:SetScript("OnUpdate", nil)
    end
    AM.ignoredOpenSlots = nil
    AM.pendingContainerOpen = nil
end

function AM:StartAutoOpenContainers()
    if AM.isOpeningContainers then return end
    if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    if not AM.DB or not AM.DB.IsAutoOpenContainersEnabled or not AM.DB:IsAutoOpenContainersEnabled() then
        return
    end

    local firstBag = AM:FindNextOpenableContainer()
    if not firstBag then return end

    AM.isOpeningContainers = true
    AM.ignoredOpenSlots = {}
    AM.pendingContainerOpen = nil
    local openedCount = 0
    local retryCount = 0
    local lastBag, lastSlot, lastItemID = nil, nil, nil

    if not AM.openContainerFrame then
        AM.openContainerFrame = CreateFrame("Frame")
        pcall(AM.openContainerFrame.RegisterEvent, AM.openContainerFrame, "LOOT_READY")
        pcall(AM.openContainerFrame.RegisterEvent, AM.openContainerFrame, "LOOT_OPENED")
    end

    AM.openContainerFrame:SetScript("OnEvent", function(self, event)
        if (event == "LOOT_READY" or event == "LOOT_OPENED") and AM.isOpeningContainers then
            if AM.pendingContainerOpen then
                openedCount = openedCount + 1
                retryCount = 0
                AM.pendingContainerOpen = nil
            end
            local numLoot = (GetNumLootItems and GetNumLootItems()) or 0
            if numLoot and not (AM and AM.IsSecret and AM:IsSecret(numLoot)) and numLoot > 0 then
                for i = 1, numLoot do
                    if LootSlot then LootSlot(i) end
                end
            end
        end
    end)

    local elapsedSinceLastOpen = 0.25

    AM.openContainerFrame:SetScript("OnUpdate", function(self, elapsed)
        elapsedSinceLastOpen = elapsedSinceLastOpen + elapsed
        if elapsedSinceLastOpen < 0.3 then return end
        elapsedSinceLastOpen = 0

        if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
            AM:StopAutoOpenContainers()
            return
        end

        if not AM.DB or not AM.DB.IsAutoOpenContainersEnabled or not AM.DB:IsAutoOpenContainersEnabled() then
            AM:StopAutoOpenContainers()
            return
        end

        -- Do not break stealth
        if IsStealthed and IsStealthed() then
            return
        end

        -- If casting or channeling, wait
        if IsPlayerCastingSafe() then
            return
        end

        -- If cursor has item, wait
        if CursorHasItem and CursorHasItem() then
            return
        end

        -- If LootFrame is open from our container open, loot it and wait for it to close
        if LootFrame and LootFrame:IsShown() then
            if AM.pendingContainerOpen then
                openedCount = openedCount + 1
                retryCount = 0
                AM.pendingContainerOpen = nil
            end
            local numLoot = (GetNumLootItems and GetNumLootItems()) or 0
            if numLoot and not (AM and AM.IsSecret and AM:IsSecret(numLoot)) and numLoot > 0 then
                for i = 1, numLoot do
                    if LootSlot then LootSlot(i) end
                end
            end
            return
        end

        -- Never call UseContainerItem while Merchant/Mail/Bank/Auction/Trade/Gossip/Quest is open
        if IsInteractionWindowOpen() then
            return
        end

        local bag, slot, itemID = AM:FindNextOpenableContainer()
        if not bag then
            AM:StopAutoOpenContainers()
            if openedCount > 0 then
                local countStr = (openedCount == 1) and "1 container" or string.format("%d containers", openedCount)
                print(string.format("|cffffff00AltManager|r: Auto-opened %s.", countStr))
            end
            return
        end

        local freeSlots = AM:GetTotalFreeBagSlots()
        if freeSlots <= 0 then
            AM:StopAutoOpenContainers()
            print("|cffffff00AltManager|r: Bags are full. Stopping Auto-Open.")
            return
        end

        local info
        if C_Container and C_Container.GetContainerItemInfo then
            info = C_Container.GetContainerItemInfo(bag, slot)
        end
        if info and not (AM and AM.IsSecret and AM:IsSecret(info)) and info.isLocked and not (AM and AM.IsSecret and AM:IsSecret(info.isLocked)) then
            return -- Wait for server lock to clear
        end

        -- Stuck detection: if same bag/slot is refused 8 times (~2.4s, outlasting any 1.5s GCD), skip it for this pass
        if bag == lastBag and slot == lastSlot and itemID == lastItemID then
            retryCount = retryCount + 1
            if retryCount >= 8 then
                local key = bag .. "_" .. slot
                AM.ignoredOpenSlots[key] = true
                AM.pendingContainerOpen = nil
                retryCount = 0
                return
            end
        else
            lastBag = bag
            lastSlot = slot
            lastItemID = itemID
            retryCount = 0
        end

        AM.pendingContainerOpen = true

        if C_Container and C_Container.UseContainerItem then
            C_Container.UseContainerItem(bag, slot)
        elseif UseContainerItem then
            UseContainerItem(bag, slot)
        end
    end)
end

local EQUIP_LOC_TO_SLOTS = {
    INVTYPE_HEAD = {1},
    INVTYPE_NECK = {2},
    INVTYPE_SHOULDER = {3},
    INVTYPE_BODY = {4},
    INVTYPE_CHEST = {5},
    INVTYPE_ROBE = {5},
    INVTYPE_WAIST = {6},
    INVTYPE_LEGS = {7},
    INVTYPE_FEET = {8},
    INVTYPE_WRIST = {9},
    INVTYPE_HAND = {10},
    INVTYPE_FINGER = {11, 12},
    INVTYPE_TRINKET = {13, 14},
    INVTYPE_CLOAK = {15},
    INVTYPE_WEAPON = {16, 17},
    INVTYPE_SHIELD = {17},
    INVTYPE_2HWEAPON = {16},
    INVTYPE_WEAPONMAINHAND = {16},
    INVTYPE_WEAPONOFFHAND = {17},
    INVTYPE_HOLDABLE = {17},
    INVTYPE_RANGED = {18},
    INVTYPE_THROWN = {18},
    INVTYPE_RANGEDRIGHT = {18},
    INVTYPE_RELIC = {18},
    INVTYPE_TABARD = {19},
}
local scanTooltip = (AM.GetScanTooltip and AM:GetScanTooltip()) or _G["AltManagerScanTooltip"] or CreateFrame("GameTooltip", "AltManagerScanTooltip", UIParent, "GameTooltipTemplate")
scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")

local function IsRedTooltipColor(r, g, b)
    if AM and AM.IsSecret and (AM:IsSecret(r) or AM:IsSecret(g) or AM:IsSecret(b)) then
        return false
    end
    return r and g and b and (r > 0.85 and g < 0.25 and b < 0.25)
end

local function StripColor(str)
    if not str or type(str) ~= "string" then return "" end
    return str:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|c%x%x%x%x%x%x", ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function GetLineText(line)
    if not line then return "" end
    if line.leftText and type(line.leftText) == "string" and line.leftText ~= "" then
        return line.leftText
    end
    if line.args and type(line.args) == "table" then
        for _, arg in ipairs(line.args) do
            if type(arg) == "table" and type(arg.stringVal) == "string" and arg.stringVal ~= "" then
                return arg.stringVal
            end
        end
    end
    return ""
end

local function GetLineRightText(line)
    if not line then return "" end
    if line.rightText and type(line.rightText) == "string" and line.rightText ~= "" then
        return line.rightText
    end
    return ""
end

local function IsEquipRestrictionLine(text, playerLevel, itemReqLevel, isWeaponSubclassCheck)
    if not text or text == "" then return false end
    local clean = StripColor(text)
    if clean == "" then return false end
    local lower = clean:lower()
    
    -- 1. Exclude binding lines (BoE, BoP, Quest, Soulbound, Account-bound)
    if lower:find("bind") or lower:find("bound") or lower:find("gebunden") or lower:find("li[eé]") or lower:find("liga") then
        return false
    end
    if (ITEM_BIND_ON_EQUIP and lower:find(StripColor(ITEM_BIND_ON_EQUIP):lower(), 1, true))
       or (ITEM_BIND_ON_PICKUP and lower:find(StripColor(ITEM_BIND_ON_PICKUP):lower(), 1, true))
       or (ITEM_BIND_ON_USE and lower:find(StripColor(ITEM_BIND_ON_USE):lower(), 1, true))
       or (ITEM_SOULBOUND and lower:find(StripColor(ITEM_SOULBOUND):lower(), 1, true))
       or (ITEM_BIND_TO_ACCOUNT and lower:find(StripColor(ITEM_BIND_TO_ACCOUNT):lower(), 1, true))
       or (ITEM_BIND_TO_BNETACCOUNT and lower:find(StripColor(ITEM_BIND_TO_BNETACCOUNT):lower(), 1, true)) then
        return false
    end

    -- 2. Exclude non-restriction lines
    -- Durability
    if lower:find("durability") or lower:find("haltbarkeit") or lower:find("durabilit") or lower:find("durabilidad") then
        return false
    end
    
    -- Sell price / cost / refund
    if lower:find("sell price") or lower:find("verkaufspreis") or lower:find("prix de vente") or lower:find("precio de venta") or lower:find("refund") or lower:find("r[uü]ckerstattung") then
        return false
    end
    
    -- Stat change comparisons, stats, armor, damage, speed, DPS
    if lower:find("replace this item") or lower:find("stat changes") or lower:find("^[%-%+]%d+")
       or lower:find("^%d+%s+armor") or lower:find("^%d+%s+r[uü]stung") or lower:find("^%d+%s+armure")
       or lower:find("damage") or lower:find("schaden") or lower:find("d[eé]g[aâ]ts")
       or lower:find("speed") or lower:find("tempo") or lower:find("dps") then
        return false
    end

    -- Crafter lines ("<Made by ...>")
    if lower:find("^<") or lower:find("<made by") or lower:find("<hergestellt") or lower:find("<cr[eé][eé]") then
        return false
    end

    -- Unique, charges, use/equip/set effects
    if lower:find("unique") or lower:find("einzigartig") or lower:find("charges") or lower:find("aufladungen")
       or lower:find("^use:") or lower:find("^benutzen:") or lower:find("^utilisation :")
       or lower:find("^equip:") or lower:find("^anlegen:") or lower:find("^chance on hit:") or lower:find("^set:") then
        return false
    end

    -- Armor slots & armor types (when not checking weapon subclass)
    if not isWeaponSubclassCheck then
        if lower == "head" or lower == "neck" or lower == "shoulder" or lower == "back" or lower == "chest" or lower == "shirt" or lower == "tabard" or lower == "wrist" or lower == "hands" or lower == "waist" or lower == "legs" or lower == "feet" or lower == "finger" or lower == "trinket" or lower == "held in off-hand" or lower == "shield" or lower == "relic" or lower == "cloth" or lower == "leather" or lower == "mail" or lower == "plate" or lower == "one-hand" or lower == "two-hand" or lower == "main hand" or lower == "off hand" or lower == "ranged" or lower == "thrown" then
            return false
        end
    end

    -- 3. Level requirement check:
    -- If player meets the item's level requirement (from GetItemInfo or parsed):
    if itemReqLevel and playerLevel and playerLevel >= itemReqLevel then
        if lower:find("level") or lower:find("stufe") or lower:find("niveau") or lower:find("nivel") then
            return false
        end
    end

    local reqLvl = lower:match("requires level (%d+)") or lower:match("ben[oö]tigt stufe (%d+)") or lower:match("niveau requis (%d+)") or lower:match("requiere nivel (%d+)") or lower:match("level (%d+)")
    if reqLvl then
        local num = tonumber(reqLvl)
        if num and playerLevel and playerLevel >= num then
            return false -- Player meets the level requirement!
        end
        return true -- Player is below the required level
    end

    if lower:find("requires level") or lower:find("ben[oö]tigt stufe") or lower:find("niveau requis") then
        if itemReqLevel and playerLevel and playerLevel >= itemReqLevel then
            return false
        end
        return true
    end

    -- 4. Class restriction check: e.g. "Classes: Rogue, Druid"
    if lower:find("^classes:") or lower:find("^classes%s*:") or lower:find("^klassen:") then
        local playerClassLocalized, playerClassEnglish = UnitClass("player")
        local pClass1 = playerClassLocalized and playerClassLocalized:lower()
        local pClass2 = playerClassEnglish and playerClassEnglish:lower()
        if (pClass1 and lower:find(pClass1, 1, true)) or (pClass2 and lower:find(pClass2, 1, true)) then
            return false -- Player's class is allowed!
        end
        return true -- Player's class is not allowed!
    end

    -- 5. Race restriction check: e.g. "Races: Night Elf"
    if lower:find("^races:") or lower:find("^races%s*:") or lower:find("^v[oö]lker:") then
        local playerRaceLocalized, playerRaceEnglish = UnitRace("player")
        local pRace1 = playerRaceLocalized and playerRaceLocalized:lower()
        local pRace2 = playerRaceEnglish and playerRaceEnglish:lower()
        if (pRace1 and lower:find(pRace1, 1, true)) or (pRace2 and lower:find(pRace2, 1, true)) then
            return false -- Player's race is allowed!
        end
        return true -- Player's race is not allowed!
    end

    -- 6. Other "Requires <Profession/Faction/Skill>" restrictions
    if lower:find("^requires%s+") or lower:find("^ben[oö]tigt%s+") or lower:find("^requiert%s+") or lower:find("^requiere%s+") then
        if not (lower:find("level") or lower:find("stufe") or lower:find("niveau") or lower:find("nivel")) then
            return true
        end
    end

    -- 7. Weapon subclass check (on weapon right side: e.g. "Two-Handed Sword", "Bow", "Polearm")
    if isWeaponSubclassCheck then
        return true
    end

    return false
end

local redRestrictionCache = {}
local redRestrictionCacheLevel = nil

local restrictionCacheEventFrame = CreateFrame("Frame")
pcall(restrictionCacheEventFrame.RegisterEvent, restrictionCacheEventFrame, "SKILL_LINES_CHANGED")
pcall(restrictionCacheEventFrame.RegisterEvent, restrictionCacheEventFrame, "SPELLS_CHANGED")
pcall(restrictionCacheEventFrame.RegisterEvent, restrictionCacheEventFrame, "PLAYER_LEVEL_UP")
pcall(restrictionCacheEventFrame.RegisterEvent, restrictionCacheEventFrame, "PLAYER_ENTERING_WORLD")
restrictionCacheEventFrame:SetScript("OnEvent", function()
    redRestrictionCache = {}
end)

local function AM_HasRedEquippableRestriction(itemLink, bag, slot, ignoreRightColor, itemReqLevel)
    local playerLevel = (UnitLevel and UnitLevel("player")) or 0
    if redRestrictionCacheLevel ~= playerLevel then
        redRestrictionCache = {}
        redRestrictionCacheLevel = playerLevel
    end
    local cacheKey = itemLink and (itemLink .. (ignoreRightColor and ":nr" or ""))
    if cacheKey and redRestrictionCache[cacheKey] ~= nil then
        return redRestrictionCache[cacheKey]
    end

    if C_TooltipInfo then
        local data = nil
        if bag and slot and C_TooltipInfo.GetContainerItem then
            data = C_TooltipInfo.GetContainerItem(bag, slot)
        elseif bag and slot and C_TooltipInfo.GetBagItem then
            data = C_TooltipInfo.GetBagItem(bag, slot)
        elseif itemLink and C_TooltipInfo.GetHyperlink then
            data = C_TooltipInfo.GetHyperlink(itemLink)
        end
        if data and data.lines and not (AM and AM.IsSecret and AM:IsSecret(data.lines)) then
            if TooltipUtil and TooltipUtil.SurfaceArgs then
                pcall(TooltipUtil.SurfaceArgs, data)
            end
            for _, line in ipairs(data.lines) do
                if line and not (AM and AM.IsSecret and AM:IsSecret(line)) then
                    local leftText = GetLineText(line)
                    if line.leftColor and IsRedTooltipColor(line.leftColor.r, line.leftColor.g, line.leftColor.b) then
                        if IsEquipRestrictionLine(leftText, playerLevel, itemReqLevel, false) then
                            if cacheKey then redRestrictionCache[cacheKey] = true end
                            return true
                        end
                    end
                    if not ignoreRightColor and line.rightColor and IsRedTooltipColor(line.rightColor.r, line.rightColor.g, line.rightColor.b) then
                        local rightText = GetLineRightText(line)
                        if IsEquipRestrictionLine(rightText, playerLevel, itemReqLevel, true) then
                            if cacheKey then redRestrictionCache[cacheKey] = true end
                            return true
                        end
                    end
                end
            end
            if #data.lines > 1 then
                if cacheKey then redRestrictionCache[cacheKey] = false end
                return false
            end
        end
    end
    
    scanTooltip:ClearLines()
    scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
    local ok = false
    if bag and slot and scanTooltip.SetBagItem then
        ok = pcall(scanTooltip.SetBagItem, scanTooltip, bag, slot)
    elseif itemLink and scanTooltip.SetHyperlink then
        ok = pcall(scanTooltip.SetHyperlink, scanTooltip, itemLink)
    end
    if ok then
        local numLines = scanTooltip:NumLines()
        if numLines and not (AM and AM.IsSecret and AM:IsSecret(numLines)) then
            for i = 2, numLines do
                local leftFS = _G["AltManagerScanTooltipTextLeft" .. i]
                local leftText = leftFS and leftFS:GetText()
                if leftFS and leftFS:IsShown() and leftText and not (AM and AM.IsSecret and AM:IsSecret(leftText)) then
                    local r, g, b = leftFS:GetTextColor()
                    if IsRedTooltipColor(r, g, b) then
                        if IsEquipRestrictionLine(leftText, playerLevel, itemReqLevel, false) then
                            if cacheKey then redRestrictionCache[cacheKey] = true end
                            return true
                        end
                    end
                end
                if not ignoreRightColor then
                    local rightFS = _G["AltManagerScanTooltipTextRight" .. i]
                    local rightText = rightFS and rightFS:GetText()
                    if rightFS and rightFS:IsShown() and rightText and not (AM and AM.IsSecret and AM:IsSecret(rightText)) then
                        local r, g, b = rightFS:GetTextColor()
                        if IsRedTooltipColor(r, g, b) then
                            if IsEquipRestrictionLine(rightText, playerLevel, itemReqLevel, true) then
                                if cacheKey then redRestrictionCache[cacheKey] = true end
                                return true
                            end
                        end
                    end
                end
            end
        end
        if numLines and numLines > 1 and cacheKey then
            redRestrictionCache[cacheKey] = false
        end
    end
    return false
end

local function AM_CanPlayerWearArmor(subclassID, equipLoc)
    -- Exempt cosmetic/misc armor types like rings/trinkets/cloaks/necks/shirts/tabards/frills
    if equipLoc == "INVTYPE_CLOAK" or equipLoc == "INVTYPE_FINGER" or equipLoc == "INVTYPE_TRINKET" or equipLoc == "INVTYPE_NECK" or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" or equipLoc == "INVTYPE_HOLDABLE" then
        return true
    end
    if not subclassID or subclassID == 0 or subclassID == 5 then -- 0: Misc, 5: Cosmetic
        return true
    end

    local class = (UnitClassBase and UnitClassBase("player")) or (select(2, UnitClass("player")))
    local level = (UnitLevel and UnitLevel("player")) or 1

    -- Cloth (1): All classes can wear cloth
    if subclassID == 1 then
        return true
    end

    -- Leather (2): Wearable by all except Mage, Priest, Warlock
    if subclassID == 2 then
        if class == "MAGE" or class == "PRIEST" or class == "WARLOCK" then
            return false
        end
        return true
    end

    -- Mail (3):
    -- Warrior, Paladin, Death Knight, Evoker can wear Mail at all levels.
    -- Hunter, Shaman can wear Mail starting at level 40.
    if subclassID == 3 then
        if class == "WARRIOR" or class == "PALADIN" or class == "DEATHKNIGHT" or class == "EVOKER" then
            return true
        elseif (class == "HUNTER" or class == "SHAMAN") then
            return (level >= 40) or (IsSpellKnown and (IsSpellKnown(8737) or false))
        else
            return false
        end
    end

    -- Plate (4):
    -- Warrior, Paladin can wear Plate starting at level 40.
    -- Death Knight can wear Plate.
    if subclassID == 4 then
        if class == "WARRIOR" or class == "PALADIN" then
            return (level >= 40) or (IsSpellKnown and (IsSpellKnown(750) or false))
        elseif class == "DEATHKNIGHT" then
            return true
        else
            return false
        end
    end

    -- Shield (6):
    if subclassID == 6 then
        return class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN"
    end

    -- Relics (7=Libram, 8=Idol, 9=Totem, 10=Sigil, 11=Relic)
    if subclassID == 7 then return class == "PALADIN" end
    if subclassID == 8 then return class == "DRUID" end
    if subclassID == 9 then return class == "SHAMAN" end
    if subclassID == 10 then return class == "DEATHKNIGHT" end
    if subclassID == 11 then
        return class == "PALADIN" or class == "DRUID" or class == "SHAMAN" or class == "DEATHKNIGHT"
    end

    return true
end

local function AM_GetPlayerExpectedArmorType()
    local class = UnitClassBase and UnitClassBase("player")
    local level = UnitLevel and UnitLevel("player") or 1
    if class == "WARRIOR" or class == "PALADIN" then
        return (level >= 40) and 4 or 3
    elseif class == "HUNTER" or class == "SHAMAN" then
        return (level >= 40) and 3 or 2
    elseif class == "ROGUE" or class == "DRUID" or class == "MONK" or class == "DEMONHUNTER" then
        return 2
    elseif class == "DEATHKNIGHT" then
        return 4
    elseif class == "EVOKER" then
        return 3
    elseif class == "MAGE" or class == "PRIEST" or class == "WARLOCK" then
        return 1
    end
    return -1
end

local function AM_GetEquippedItemLevel(equipLoc, itemClassID, itemSubclassID)
    local slots = EQUIP_LOC_TO_SLOTS[equipLoc]
    if not slots then return nil end
    
    local lowestILvl = 99999
    local lowestRarity = 999
    local equippedArmorType = -1
    local has2H = false
    local mainHandILvl, mainHandRarity = nil, nil
    
    -- Check if player can dual wield (Spell ID 1181 is Dual Wield in most WoW versions, or check for offhand weapon capability)
    local canDualWield = IsSpellKnown and (IsSpellKnown(1181) or IsSpellKnown(674)) 
    if not canDualWield and (equipLoc == "INVTYPE_WEAPON") then
        -- If they can't dual wield, a generic 1H weapon only belongs in the Main Hand (Slot 16)
        slots = {16}
    end
    
    if equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND" or equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE" then
        local mhLink = GetInventoryItemLink("player", 16)
        if mhLink then
            local mhEquipLoc, ilvl, rarity
            if C_Item and C_Item.GetItemInfo then
                _, _, rarity, ilvl, _, _, _, _, mhEquipLoc = C_Item.GetItemInfo(mhLink)
            elseif GetItemInfo then
                _, _, rarity, ilvl, _, _, _, _, mhEquipLoc = GetItemInfo(mhLink)
            end
            if mhEquipLoc == "INVTYPE_2HWEAPON" then
                has2H = true
                mainHandILvl = ilvl
                mainHandRarity = rarity
            end
        end
    end
    
    -- When evaluating a 2H weapon against 1H + Offhand, use the highest of MH/OH so a 2H must beat both
    if equipLoc == "INVTYPE_2HWEAPON" then
        local mhLink = GetInventoryItemLink("player", 16)
        local ohLink = GetInventoryItemLink("player", 17)
        if mhLink and ohLink then
            local mhIlvl, mhRarity, ohIlvl, ohRarity
            if C_Item and C_Item.GetItemInfo then
                _, _, mhRarity, mhIlvl = C_Item.GetItemInfo(mhLink)
                _, _, ohRarity, ohIlvl = C_Item.GetItemInfo(ohLink)
            elseif GetItemInfo then
                _, _, mhRarity, mhIlvl = GetItemInfo(mhLink)
                _, _, ohRarity, ohIlvl = GetItemInfo(ohLink)
            end
            local maxHandIlvl = math.max(mhIlvl or 0, ohIlvl or 0)
            local maxHandRarity = math.max(mhRarity or 0, ohRarity or 0)
            if maxHandIlvl > 0 then
                return maxHandIlvl, maxHandRarity, -1
            end
        end
    end
    
    for _, slot in ipairs(slots) do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local ilvl, rarity, _, _, _, _, _, _, _, classID, subclassID
            if C_Item and C_Item.GetItemInfo then
                _, _, rarity, ilvl, _, _, _, _, _, _, _, classID, subclassID = C_Item.GetItemInfo(link)
            elseif GetItemInfo then
                _, _, rarity, ilvl, _, _, _, _, _, _, _, classID, subclassID = GetItemInfo(link)
            end
            
            if ilvl and ilvl < lowestILvl then
                lowestILvl = ilvl
                lowestRarity = rarity or 0
                -- Store armor subclass (1=Cloth, 2=Leather, 3=Mail, 4=Plate)
                if classID == 4 then
                    equippedArmorType = subclassID
                end
            end
        else
            if slot == 17 and has2H then
                if mainHandILvl and mainHandILvl < lowestILvl then
                    lowestILvl = mainHandILvl
                    lowestRarity = mainHandRarity or 0
                end
            else
                -- Slot is empty, return 0 so anything usable is an upgrade
                return 0, 0, -1
            end
        end
    end
    
    if lowestILvl == 99999 then return 0, 0, -1 end
    return lowestILvl, lowestRarity, equippedArmorType
end


local autoActionsFrame = CreateFrame("Frame")
local AUTO_OPEN_TRIGGER_EVENTS = {
    "MERCHANT_SHOW",
    "MERCHANT_CLOSED",
    "MAIL_CLOSED",
    "BANKFRAME_CLOSED",
    "TRADE_CLOSED",
    "GOSSIP_CLOSED",
    "QUEST_FINISHED",
    "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "BAG_UPDATE_DELAYED",
    "BAG_NEW_ITEMS_UPDATED",
    "LOOT_CLOSED",
    "CHAT_MSG_LOOT",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_ENTERING_WORLD",
    "GET_ITEM_INFO_RECEIVED",
}
for _, ev in ipairs(AUTO_OPEN_TRIGGER_EVENTS) do
    pcall(autoActionsFrame.RegisterEvent, autoActionsFrame, ev)
end

local function TryTriggerAutoOpen()
    if AM.DB and AM.DB.IsAutoOpenContainersEnabled and AM.DB:IsAutoOpenContainersEnabled() then
        if not ((InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player"))) and not AM.isOpeningContainers then
            if AM:HasOpenableContainers() then
                AM:StartAutoOpenContainers()
            end
        end
    end
end

autoActionsFrame:SetScript("OnEvent", function(self, event)
    if event == "MERCHANT_SHOW" then
        if AM.DB and AM.DB.IsAutoSellTrashEnabled and AM.DB:IsAutoSellTrashEnabled() then
            AM:SellTrashItems()
        end
        if AM.DB and AM.DB.IsAutoRepairEnabled and AM.DB:IsAutoRepairEnabled() and CanMerchantRepair() then
            local cost, canRepair = GetRepairAllCost()
            if canRepair and cost > 0 then
                local money = GetMoney()
                if money >= cost then
                    RepairAllItems()
                    print(string.format("|cffffff00AltManager|r: Repaired all items for %s", AM_FormatGold(cost)))
                else
                    print("|cffffff00AltManager|r: Not enough money to Auto-Repair.")
                end
            end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if C_Timer and C_Timer.After then
            C_Timer.After(2.0, TryTriggerAutoOpen)
        else
            TryTriggerAutoOpen()
        end
    elseif event == "TRADE_CLOSED" then
        TryTriggerAutoOpen()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.6, TryTriggerAutoOpen)
        end
    else
        TryTriggerAutoOpen()
    end
end)

function AM:CreateInventoryWindow(windowName, titleText, storageType, liveSections, hideExtras)
    local win = CreateFrame("Frame", windowName, UIParent, "BasicFrameTemplateWithInset")
    if windowName and UISpecialFrames then
        tinsert(UISpecialFrames, windowName)
    end
    win.hideExtras = hideExtras

    local initW, initH = 460, 400
    if storageType == "bank" or storageType == "combined" then
        initW, initH = 538, 500
    end
    if AM.DB and AM.DB.GetWindowSize then
        initW, initH = AM.DB:GetWindowSize(storageType)
    end
    win:SetSize(initW or 460, initH or 400)
    win:SetPoint("CENTER")
    win:Hide()
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.isResizing and self.FinishSizing then
            self:FinishSizing()
        end
    end)
    win:SetToplevel(true)
    win:SetClampedToScreen(true)

    local BUTTON_SIZE = 37
    local SPACING = 2
    local MIN_COLUMNS = 8
    local MAX_COLUMNS = 20
    local GRID_START_X = 45
    local RIGHT_PADDING = 25
    local TOTAL_WIDTH_MARGIN = GRID_START_X + RIGHT_PADDING -- 70

    local function CalculateTargetWidth(cols)
        return cols * (BUTTON_SIZE + SPACING) + TOTAL_WIDTH_MARGIN
    end

    local function CalculateColumnsFromWidth(width)
        local cols = math.floor((width - TOTAL_WIDTH_MARGIN) / (BUTTON_SIZE + SPACING))
        return math.max(MIN_COLUMNS, math.min(MAX_COLUMNS, cols))
    end
    win.CalculateColumnsFromWidth = CalculateColumnsFromWidth

    win.currentColumns = CalculateColumnsFromWidth(win:GetWidth())

    win:SetResizable(true)
    local minW = 400
    local maxW = CalculateTargetWidth(MAX_COLUMNS) + 50
    local minH = 260
    local maxH = 1400

    if win.SetResizeBounds then
        win:SetResizeBounds(minW, minH, maxW, maxH)
    else
        if win.SetMinResize then win:SetMinResize(minW, minH) end
        if win.SetMaxResize then win:SetMaxResize(maxW, maxH) end
    end

    win.SetColumns = function(self, cols, force, adjustWidth)
        cols = math.max(MIN_COLUMNS, math.min(MAX_COLUMNS, cols))
        if force or self.currentColumns ~= cols then
            self.currentColumns = cols
            if AM.DB and AM.DB.SetColumns then
                AM.DB:SetColumns(self.storageType, cols)
            end
            if adjustWidth and not AM_InLockdown() then
                local newW = CalculateTargetWidth(cols)
                self:SetWidth(newW)
                if AM.DB and AM.DB.SetWindowSize then
                    AM.DB:SetWindowSize(self.storageType, newW, self:GetHeight())
                end
            end
            if not AM_InLockdown() then
                self:Update()
            else
                self.pendingCombatUpdate = true
            end
        end
    end

    win.FinishSizing = function(self)
        if not self.isResizing then return end
        self:StopMovingOrSizing()
        self.isResizing = false
        local curW = self:GetWidth()
        local curH = self:GetHeight()
        local cols = CalculateColumnsFromWidth(curW)
        self.currentColumns = cols

        local neededHeight = self.neededHeight or 260
        if curH < neededHeight and not AM_InLockdown() then
            curH = neededHeight
            self:SetHeight(curH)
        end

        if AM.DB and AM.DB.SetColumns then
            AM.DB:SetColumns(self.storageType, cols)
        end
        if AM.DB and AM.DB.SetWindowSize then
            AM.DB:SetWindowSize(self.storageType, curW, curH)
        end

        if not AM_InLockdown() then
            self:Update()
        end
    end

    win:HookScript("OnSizeChanged", function(self, width, height)
        if self.isResizing and not AM_InLockdown() then
            local cols = CalculateColumnsFromWidth(width)
            if cols ~= self.currentColumns then
                self.currentColumns = cols
                if AM.DB and AM.DB.SetColumns then
                    AM.DB:SetColumns(self.storageType, cols)
                end
                self:Update()
            end
        end
    end)
    
    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.title:SetPoint("TOP", 0, -5)
    win.title:SetText("Alt Manager - " .. titleText .. " (Live)")
    
    win.liveButtons = {}
    win.slotButtons = {}
    win.altButtons = {}
    win.sectionBGs = {}
    win.currentSort = "default"
    win.storageType = storageType
    win.liveSections = liveSections
    win.searchQuery = ""
    win.selectedCharacter = nil
    
    -- Search Box
    local searchBox = CreateFrame("EditBox", windowName.."SearchBox", win, "SearchBoxTemplate")
    searchBox:SetSize(120, 20)
    searchBox:SetPoint("TOPRIGHT", -15, -30)
    searchBox:SetScript("OnTextChanged", function(self)
        SearchBoxTemplate_OnTextChanged(self)
        win.searchQuery = self:GetText():lower()
        win:Update()
    end)
    
    -- LEFT COLUMN ICONS --
    
    if storageType == "bags" then
        local btnBlizz = CreateIconButton(win, windowName.."BlizzUI", "Interface\\Icons\\INV_Misc_Bag_10", "Switch to Blizz UI", "TOPLEFT", win, "TOPLEFT", 10, -30, function()
            win:Hide()
            AM.forceBlizz = true
            if OpenAllBags then
                OpenAllBags()
            elseif ToggleAllBags then
                ToggleAllBags()
            end
        end)
    end
    
    -- Secure sort handler: lets sort buttons re-layout protected item buttons in combat
    local sortHandler = nil
    if LIVE_BTN_PROTECTED then
        sortHandler = CreateFrame("Frame", nil, win, "SecureHandlerBaseTemplate")
        sortHandler:SetAllPoints(win)
        sortHandler:SetAttribute("cursort", "default")
    end
    win.sortHandler = sortHandler
    win.sortLayouts = {}
    win.sortLayoutStrs = {}
    local sortTemplate = sortHandler and "SecureHandlerClickTemplate" or nil
    local function MakeSortSecure(btn, mode)
        if not sortHandler then return end
        btn:SetAttribute("am_sortmode", mode)
        btn:SetFrameRef("am_handler", sortHandler)
        btn:SetAttribute("_onclick", SECURE_SORT_SNIPPET)
    end

    -- Change the active sort; in combat mirror the secure layout so post-combat diffing stays correct
    win.SetSortMode = function(self, mode)
        if mode == "default" then mode = nil end
        self.currentSort = mode
        if self.sortHandler and AM_InLockdown() then
            local layout = self.sortLayouts[mode or "default"]
            if layout then
                for b, pos in pairs(layout) do
                    b.AM_X = pos[1]
                    b.AM_Y = pos[2]
                end
            end
        end
        self:Update()
    end

    -- Sort Buttons in the column
    local btnAuto = CreateIconButton(win, windowName.."SortAuto", "Interface\\Icons\\INV_Pet_Broom", "Auto Sort", "TOPLEFT", win, "TOPLEFT", 10, -60, function(self, button)
        win:SetSortMode(nil)
        if not win.selectedCharacter and C_Container then
            local charDB = AM.DB and AM.DB.GetCurrentCharacterDB and AM.DB:GetCurrentCharacterDB()
            -- 1. Backup and Clear Manual Slot-Based Trash Flags only for the bags being sorted
            -- (globalTrash for stackables is keyed by itemID and survives sorting automatically)
            local trashSlotCounts = {}
            local function BackupAndClearTrash(bagList)
                if not (charDB and charDB.trashSlots) then return end
                for _, b in ipairs(bagList) do
                    local slots = C_Container.GetContainerNumSlots(b)
                    if slots then
                        for s = 1, slots do
                            local key = b .. "_" .. s
                            local trashedID = charDB.trashSlots[key]
                            if trashedID then
                                local iID = C_Container.GetContainerItemID(b, s)
                                if iID == trashedID then
                                    trashSlotCounts[iID] = (trashSlotCounts[iID] or 0) + 1
                                end
                                charDB.trashSlots[key] = nil
                            end
                        end
                    end
                end
            end

            -- Restore manual slot-based trash flags to their new coordinates up to the original count
            local function RestoreTrash(bagList)
                if not charDB then return end
                charDB.trashSlots = charDB.trashSlots or {}
                local remaining = {}
                for id, cnt in pairs(trashSlotCounts) do remaining[id] = cnt end
                for _, b in ipairs(bagList) do
                    local slots = C_Container.GetContainerNumSlots(b)
                    if slots then
                        for s = 1, slots do
                            local iID = C_Container.GetContainerItemID(b, s)
                            if iID and remaining[iID] and remaining[iID] > 0 then
                                local key = b .. "_" .. s
                                if not charDB.trashSlots[key] then
                                    charDB.trashSlots[key] = iID
                                    remaining[iID] = remaining[iID] - 1
                                end
                            end
                        end
                    end
                end
                win:Update()
            end

            local bagsToBackup = {}
            if storageType == "bags" then
                bagsToBackup = {0, 1, 2, 3, 4}
            elseif storageType == "bank" then
                bagsToBackup = AM:GetLiveBankBags()
            elseif storageType == "combined" then
                if button == "RightButton" then
                    bagsToBackup = AM:GetLiveBankBags()
                elseif IsShiftKeyDown and IsShiftKeyDown() then
                    bagsToBackup = {0, 1, 2, 3, 4}
                else
                    bagsToBackup = {0, 1, 2, 3, 4}
                    for _, bb in ipairs(AM:GetLiveBankBags()) do table.insert(bagsToBackup, bb) end
                end
            end
            
            BackupAndClearTrash(bagsToBackup)

            -- Restore trash flags as soon as the server finishes moving items (no fixed delay)
            local function RestoreWhenSettled()
                local checks = 0
                local ticker
                ticker = C_Timer.NewTicker(0.15, function()
                    checks = checks + 1
                    local locked = false
                    for _, b in ipairs(bagsToBackup) do
                        local n = C_Container.GetContainerNumSlots(b) or 0
                        for s = 1, n do
                            local info = C_Container.GetContainerItemInfo(b, s)
                            if info and info.isLocked then locked = true break end
                        end
                        if locked then break end
                    end
                    if (checks >= 2 and not locked) or checks >= 40 then
                        ticker:Cancel()
                        RestoreTrash(bagsToBackup)
                    end
                end)
            end

            -- 2. Sort the bags and call the restoration sequence 
            if storageType == "bags" then
                if C_Container.SortBags then C_Container.SortBags() end
            elseif storageType == "bank" then
                if C_Container.SortBankBags then C_Container.SortBankBags() end
            elseif storageType == "combined" then
                if button == "RightButton" then
                    if C_Container.SortBankBags then C_Container.SortBankBags() end
                elseif IsShiftKeyDown and IsShiftKeyDown() then
                    if C_Container.SortBags then C_Container.SortBags() end
                else
                    if C_Container.SortBankBags then
                        C_Container.SortBankBags()
                    end
                    if C_Container.SortBags then
                        C_Container.SortBags()
                    end
                end
            end
            RestoreWhenSettled()
        end
    end, sortTemplate)
    MakeSortSecure(btnAuto, "default")

    btnAuto:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    
    if storageType == "combined" then
        btnAuto:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Auto Sort", 1, 1, 1)
            GameTooltip:AddLine("Left Click: Sort Both (Bank then Bags)", 1, 0.82, 0)
            GameTooltip:AddLine("Right Click: Sort Bank only", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Shift + Click: Sort Bags only", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
    end
    
    local btnRarity = CreateIconButton(win, windowName.."SortRarity", "Interface\\Icons\\INV_Misc_Gem_Diamond_02", "Sort by Rarity", "TOPLEFT", win, "TOPLEFT", 10, -90, function()
        win:SetSortMode((win.currentSort == "rarity") and nil or "rarity")
    end, sortTemplate)
    MakeSortSecure(btnRarity, "rarity")
    
    local btnValue = CreateIconButton(win, windowName.."SortValue", "Interface\\Icons\\INV_Misc_Coin_02", "Sort by Value", "TOPLEFT", win, "TOPLEFT", 10, -120, function()
        win:SetSortMode((win.currentSort == "value") and nil or "value")
    end, sortTemplate)
    MakeSortSecure(btnValue, "value")
    
    local btnName = CreateIconButton(win, windowName.."SortName", "Interface\\Icons\\INV_Misc_Note_01", "Sort by Name", "TOPLEFT", win, "TOPLEFT", 10, -150, function()
        win:SetSortMode((win.currentSort == "name") and nil or "name")
    end, sortTemplate)
    MakeSortSecure(btnName, "name")
    
    local btnTrashSort = CreateIconButton(win, windowName.."SortTrash", "Interface\\Icons\\INV_Box_03", "Trash Sort", "TOPLEFT", win, "TOPLEFT", 10, -180, function()
        win:SetSortMode((win.currentSort == "trash") and nil or "trash")
    end, sortTemplate)
    MakeSortSecure(btnTrashSort, "trash")
    
    win.btnRarity = btnRarity
    win.btnValue = btnValue
    win.btnName = btnName
    win.btnTrashSort = btnTrashSort
    
    win.activeSortGlow = win:CreateTexture(nil, "OVERLAY")
    win.activeSortGlow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    win.activeSortGlow:SetBlendMode("ADD")
    win.activeSortGlow:SetSize(30, 30)
    win.activeSortGlow:Hide()

    local charBtn = CreateIconButton(win, windowName.."CharSelect", "Interface\\Icons\\Achievement_GuildPerk_Everyones a Hero_rank2", "Alt Bags", "BOTTOMLEFT", win, "BOTTOMLEFT", 10, 15, nil)
    
    local dd = CreateFrame("Frame", nil, win, "BackdropTemplate")
    dd:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    dd:SetBackdropColor(0, 0, 0, 0.95)
    dd:SetPoint("BOTTOMLEFT", charBtn, "BOTTOMRIGHT", 5, 0)
    dd:SetSize(150, 100)
    dd:SetFrameLevel(win:GetFrameLevel() + 10)
    dd:Hide()
    
    charBtn:SetScript("OnClick", function()
        if dd:IsShown() then
            dd:Hide()
        else
            for _, child in ipairs({dd:GetChildren()}) do child:Hide() end
            
            local yOff = -10
            local function AddOption(name, isLive)
                local b = CreateFrame("Button", nil, dd)
                b:SetSize(130, 20)
                b:SetPoint("TOPLEFT", 10, yOff)
                local txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                txt:SetPoint("LEFT")
                txt:SetText(name)
                b:SetFontString(txt)
                b:SetScript("OnClick", function()
                    if isLive then
                        win.selectedCharacter = nil
                        win.title:SetText("Alt Manager - " .. titleText .. " (Live)")
                    else
                        win.selectedCharacter = name
                        win.title:SetText("Alt Manager - " .. titleText .. " (" .. name .. ")")
                    end
                    dd:Hide()
                    win:Update()
                end)
                b:Show()
                yOff = yOff - 20
            end
            
            AddOption("Current Character", true)
            
            if AM.DB and AM.DB.data then
                local ruleset = AM.DB.GetRuleset and AM.DB:GetRuleset()
                local faction = AM.DB.GetFaction and AM.DB:GetFaction()
                if ruleset and faction then
                    local chars = AM.DB.data[ruleset] and AM.DB.data[ruleset][faction]
                    if chars then
                        for charName, charData in pairs(chars) do
                            if charName ~= (AM.DB.GetFullPlayerName and AM.DB:GetFullPlayerName() or "") and not (charData and charData.isIgnored) then
                                AddOption(charName, false)
                            end
                        end
                    end
                end
            end
            
            dd:SetHeight(math.abs(yOff) + 10)
            dd:Show()
        end
    end)
    
    win.moneyText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.moneyText:SetPoint("BOTTOMRIGHT", -22, 15)
    
    if not hideExtras then
        local btnSellTrash = CreateIconButton(win, windowName.."SellTrash", "Interface\\Icons\\Achievement_GuildPerk_CashFlow_Rank2", "Sell Trash (Gray items + Custom Trash)", "RIGHT", win.moneyText, "LEFT", -15, 0, function()
            AM:SellTrashItems()
        end)
        
        local chkAutoSell = CreateFrame("CheckButton", windowName.."AutoSell", win, "UICheckButtonTemplate")
        chkAutoSell:SetSize(24, 24)
        chkAutoSell:SetPoint("RIGHT", btnSellTrash, "LEFT", -5, 0)
        chkAutoSell:SetScript("OnShow", function(self)
            if AM.DB and AM.DB.IsAutoSellTrashEnabled then
                self:SetChecked(AM.DB:IsAutoSellTrashEnabled())
            end
        end)
        chkAutoSell:SetScript("OnClick", function(self)
            if AM.DB and AM.DB.SetAutoSellTrashEnabled then
                AM.DB:SetAutoSellTrashEnabled(self:GetChecked())
            end
        end)
        chkAutoSell:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Auto-Sell Trash")
            GameTooltip:AddLine("Automatically sell gray items and marked trash when visiting a vendor.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        chkAutoSell:SetScript("OnLeave", function(self) GameTooltip:Hide() end)
        
        win.trashTotalText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        win.trashTotalText:SetPoint("RIGHT", chkAutoSell, "LEFT", -5, 0)
        win.trashTotalText:SetTextColor(0.6, 0.6, 0.6)
        
        local chkAutoRepair = CreateFrame("CheckButton", windowName.."AutoRepair", win, "UICheckButtonTemplate")
        chkAutoRepair:SetSize(24, 24)
        chkAutoRepair:SetPoint("RIGHT", win.trashTotalText, "LEFT", -10, 0)
        chkAutoRepair:SetScript("OnShow", function(self)
            if AM.DB and AM.DB.IsAutoRepairEnabled then
                self:SetChecked(AM.DB:IsAutoRepairEnabled())
            end
        end)
        chkAutoRepair:SetScript("OnClick", function(self)
            if AM.DB and AM.DB.SetAutoRepairEnabled then
                AM.DB:SetAutoRepairEnabled(self:GetChecked())
            end
        end)
        chkAutoRepair:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Auto-Repair")
            GameTooltip:AddLine("Automatically repair all your gear when visiting a merchant that can repair.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        chkAutoRepair:SetScript("OnLeave", function(self) GameTooltip:Hide() end)
        
        win.repairTotalText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        win.repairTotalText:SetPoint("RIGHT", chkAutoRepair, "LEFT", -5, 0)
        win.repairTotalText:SetTextColor(0.8, 0.4, 0.4)
        
        local repairText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        repairText:SetPoint("RIGHT", win.repairTotalText, "LEFT", -5, 0)
        repairText:SetText("Repair:")
        repairText:SetTextColor(1, 0.82, 0)

        local chkAutoOpen = CreateFrame("CheckButton", windowName.."AutoOpen", win, "UICheckButtonTemplate")
        chkAutoOpen:SetSize(24, 24)
        chkAutoOpen:SetPoint("RIGHT", repairText, "LEFT", -10, 0)
        chkAutoOpen:SetScript("OnShow", function(self)
            if AM.DB and AM.DB.IsAutoOpenContainersEnabled then
                self:SetChecked(AM.DB:IsAutoOpenContainersEnabled())
            end
        end)
        chkAutoOpen:SetScript("OnClick", function(self)
            if AM.DB and AM.DB.SetAutoOpenContainersEnabled then
                local checked = self:GetChecked()
                AM.DB:SetAutoOpenContainersEnabled(checked)
                if checked and AM.StartAutoOpenContainers then
                    AM:StartAutoOpenContainers()
                elseif not checked and AM.StopAutoOpenContainers then
                    AM:StopAutoOpenContainers()
                end
            end
        end)
        chkAutoOpen:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Auto-Open Containers")
            GameTooltip:AddLine("Automatically open containers, boxes, and clam shells.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        chkAutoOpen:SetScript("OnLeave", function(self) GameTooltip:Hide() end)
        win.chkAutoOpen = chkAutoOpen

        local openText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        openText:SetPoint("RIGHT", chkAutoOpen, "LEFT", -3, 0)
        openText:SetText("Open:")
        openText:SetTextColor(1, 0.82, 0)
        win.openText = openText
    end
    
    local moneyFrame = CreateFrame("Frame", nil, win)
    moneyFrame:SetAllPoints(win.moneyText)
    moneyFrame:EnableMouse(true)
    moneyFrame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if AM.UI and AM.UI.PopulateWealthTooltip then
            AM.UI:PopulateWealthTooltip(GameTooltip)
        end
        GameTooltip:Show()
    end)
    moneyFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local resizeGrip = CreateFrame("Button", windowName.."ResizeGrip", win)
    resizeGrip:SetSize(18, 18)
    resizeGrip:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -3, 3)
    resizeGrip:SetFrameLevel(win:GetFrameLevel() + 15)
    resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeGrip:EnableMouse(true)
    resizeGrip:EnableMouseWheel(true)

    resizeGrip:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and not AM_InLockdown() then
            local left, top = win:GetLeft(), win:GetTop()
            if left and top then
                win:ClearAllPoints()
                win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            end
            win.isResizing = true
            win:StartSizing("BOTTOMRIGHT")
        elseif button == "RightButton" and not AM_InLockdown() then
            local defaultCols = (win.storageType == "combined" and 12 or 10)
            local defaultW = (win.storageType == "combined" and 538 or 460)
            local defaultH = (win.storageType == "combined" and 500 or 400)
            win:SetColumns(defaultCols, true, true)
            win:SetSize(defaultW, defaultH)
            if AM.DB and AM.DB.SetWindowSize then
                AM.DB:SetWindowSize(win.storageType, defaultW, defaultH)
            end
            win:Update()
        end
    end)

    local function StopSizing()
        if win.isResizing and win.FinishSizing then
            win:FinishSizing()
        end
    end

    resizeGrip:SetScript("OnMouseUp", StopSizing)
    win:HookScript("OnMouseUp", StopSizing)

    resizeGrip:SetScript("OnMouseWheel", function(self, delta)
        if AM_InLockdown() then return end
        local cur = win.currentColumns or (win.storageType == "combined" and 12 or 10)
        win:SetColumns(cur + delta, false, true)
        if GameTooltip:GetOwner() == self then
            local onEnter = self:GetScript("OnEnter")
            if onEnter then onEnter(self) end
        end
    end)

    resizeGrip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Resize Bag")
        GameTooltip:AddLine("Drag or scroll to adjust width (tall vs wide).", 1, 1, 1, true)
        GameTooltip:AddLine(string.format("Current width: %d columns", win.currentColumns or 10), 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Scroll wheel: Adjust columns", 0.7, 0.9, 1.0)
        GameTooltip:AddLine("Right-click: Reset to default", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    resizeGrip:SetScript("OnLeave", function(self) GameTooltip:Hide() end)
    win.resizeGrip = resizeGrip

    
    win.bgContainer = CreateFrame("Frame", nil, win)
    win.bgContainer:SetAllPoints()
    win.bgContainer:SetFrameLevel(win:GetFrameLevel() + 2)
    
    win.bagDummies = {}
    local function EnsureBagDummy(parentWin, bag)
        if not parentWin.bagDummies[bag] then
            local dummy = CreateFrame("Frame", nil, parentWin)
            dummy:SetID(bag)
            dummy:SetAllPoints()
            dummy:SetFrameLevel(parentWin:GetFrameLevel() + 5)
            dummy:Show()
            parentWin.bagDummies[bag] = dummy
        end
        return parentWin.bagDummies[bag]
    end
    for b = -2, 12 do
        EnsureBagDummy(win, b)
    end
    if liveSections then
        for _, sec in ipairs(liveSections) do
            for _, bag in ipairs(sec.bags) do
                EnsureBagDummy(win, bag)
            end
        end
    end

    win.GetBagLayoutSignature = function(self)
        if not self.liveSections or not C_Container or not C_Container.GetContainerNumSlots then return "" end
        local parts = {}
        for _, sec in ipairs(self.liveSections) do
            local bagsToScan = (sec.title == "Bank") and AM:GetLiveBankBags() or sec.bags
            for _, bag in ipairs(bagsToScan) do
                local slots = C_Container.GetContainerNumSlots(bag) or 0
                local q = (AM.DB and AM.DB.IsQuiver and AM.DB:IsQuiver(bag)) and "Q" or ""
                local p = (AM.DB and AM.DB.IsProfessionBag and AM.DB:IsProfessionBag(bag)) and "P" or ""
                table.insert(parts, bag .. ":" .. slots .. q .. p)
            end
        end
        local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
        if reagentBag then
            local rSlots = C_Container.GetContainerNumSlots(reagentBag) or 0
            table.insert(parts, "R" .. reagentBag .. ":" .. rSlots)
        end
        return table.concat(parts, ",")
    end
    
    local function SortItemList(items, mode)
        if mode == "default" then mode = nil end
        if mode == "name" then
            table.sort(items, function(a, b)
                if a.isEmpty and b.isEmpty then return false end
                if a.isEmpty ~= b.isEmpty then return not a.isEmpty end
                return a.name < b.name
            end)
        elseif mode == "value" then
            table.sort(items, function(a, b)
                if a.isEmpty and b.isEmpty then return false end
                if a.isEmpty ~= b.isEmpty then return not a.isEmpty end
                if a.value ~= b.value then return a.value > b.value end
                return a.name < b.name
            end)
        elseif mode == "rarity" then
            table.sort(items, function(a, b)
                if a.isEmpty and b.isEmpty then return false end
                if a.isEmpty ~= b.isEmpty then return not a.isEmpty end
                if a.rarity ~= b.rarity then return a.rarity > b.rarity end
                return a.name < b.name
            end)
        elseif mode == "trash" then
            local charName = win.selectedCharacter or (AM.DB and AM.DB.GetFullPlayerName and AM.DB:GetFullPlayerName() or "")
            -- Pre-compute groups once per item instead of inside the comparator
            for _, it in ipairs(items) do
                local id = nil
                if it.link then id = tonumber(string.match(it.link, "item:(%d+)")) end
                if not id and it.isLive and C_Container then id = C_Container.GetContainerItemID(it.bag, it.slot) end
                local isTrash = id and (it.rarity == 0 or (AM.DB and AM.DB.IsTrash and AM.DB:IsTrash(charName, it.bag, it.slot, id)))
                it._grp = isTrash and 3 or (it.isEmpty and 2 or 1)
            end
            table.sort(items, function(a, b)
                if a._grp ~= b._grp then return a._grp < b._grp end
                if a.isEmpty and b.isEmpty then return false end
                return (a.name or "") < (b.name or "")
            end)
        elseif not win.selectedCharacter then
            -- Live default: slot order
        else
            table.sort(items, function(a, b) 
                if a.isEmpty and b.isEmpty then return false end
                if a.isEmpty ~= b.isEmpty then return not a.isEmpty end
                return a.name < b.name 
            end)
        end
    end

    win.Update = function(self)
        local inCombat = AM_InLockdown()
        local needsPostCombatLayout = false
        
        local isPlayerBags = (self.storageType == "bags" and not self.selectedCharacter)
        local allSectionsData = {}
        
        if not self.selectedCharacter then
            local quiverItems = {}
            local profItems = {}
            local profConfig = nil
            for _, sec in ipairs(self.liveSections) do
                if sec.title == "Profession" then
                    profConfig = sec
                end
            end
            
            for _, sec in ipairs(self.liveSections) do
                if sec.title ~= "Profession" then
                    local secItems = {}
                    local bagsToScan = sec.bags
                    if sec.title == "Bank" then
                        bagsToScan = AM:GetLiveBankBags()
                    end
                    for _, bag in ipairs(bagsToScan) do
                        EnsureBagDummy(self, bag)
                        local isQuiv = AM.DB and AM.DB.IsQuiver and AM.DB:IsQuiver(bag)
                        local isProf = AM.DB and AM.DB.IsProfessionBag and AM.DB:IsProfessionBag(bag)
                        local targetList = secItems
                        if isQuiv then
                            targetList = quiverItems
                        elseif isProf then
                            targetList = profItems
                        end
                        
                        local slots = C_Container.GetContainerNumSlots(bag)
                        if slots then
                            for slot = 1, slots do
                                local itemInfo = C_Container.GetContainerItemInfo(bag, slot)
                                local itemLink = C_Container.GetContainerItemLink(bag, slot)
                                
                                local name, rarity, value = "", (itemInfo and itemInfo.quality) or 0, 0
                                if itemLink then
                                    local itemName, _, itemQuality, _, _, _, _, _, _, _, sellPrice
                                    if C_Item and C_Item.GetItemInfo then
                                        itemName, _, itemQuality, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(itemLink)
                                    else
                                        itemName, _, itemQuality, _, _, _, _, _, _, _, sellPrice = GetItemInfo(itemLink)
                                    end
                                    name = itemName or ""
                                    rarity = itemQuality or (itemInfo and itemInfo.quality) or 0
                                    value = sellPrice or 0
                                end
                                
                                table.insert(targetList, {
                                    bag = bag,
                                    slot = slot,
                                    info = itemInfo,
                                    link = itemLink,
                                    name = name,
                                    rarity = rarity,
                                    value = value,
                                    isEmpty = (itemLink == nil and itemInfo == nil),
                                    isLive = true
                                })
                            end
                        end
                    end
                    if #secItems > 0 or sec.alwaysShow then
                        table.insert(allSectionsData, { config = sec, items = secItems })
                    end
                end
            end
            
            local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
            if reagentBag then
                EnsureBagDummy(self, reagentBag)
                local reagentSlots = C_Container.GetContainerNumSlots(reagentBag)
                if reagentSlots and reagentSlots > 0 then
                    for slot = 1, reagentSlots do
                        local itemInfo = C_Container.GetContainerItemInfo(reagentBag, slot)
                        local itemLink = C_Container.GetContainerItemLink(reagentBag, slot)
                        local name, rarity, value = "", (itemInfo and itemInfo.quality) or 0, 0
                        if itemLink then
                            local itemName, _, itemQuality, _, _, _, _, _, _, _, sellPrice
                            if C_Item and C_Item.GetItemInfo then
                                itemName, _, itemQuality, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(itemLink)
                            else
                                itemName, _, itemQuality, _, _, _, _, _, _, _, sellPrice = GetItemInfo(itemLink)
                            end
                            name = itemName or ""
                            rarity = itemQuality or (itemInfo and itemInfo.quality) or 0
                            value = sellPrice or 0
                        end
                        table.insert(profItems, {
                            bag = reagentBag,
                            slot = slot,
                            info = itemInfo,
                            link = itemLink,
                            name = name,
                            rarity = rarity,
                            value = value,
                            isEmpty = (itemLink == nil and itemInfo == nil),
                            isLive = true
                        })
                    end
                end
            end
            
            if #profItems > 0 then
                table.insert(allSectionsData, {
                    config = profConfig or { title = "Profession", r = 0.4, g = 0.85, b = 0.4, a = 0.3 },
                    items = profItems
                })
            end
            
            if #quiverItems > 0 then
                table.insert(allSectionsData, { 
                    config = { title = "Quiver / Pouch", r = 0.4, g = 0.6, b = 1.0, a = 0.3 }, 
                    items = quiverItems 
                })
            end
        else
            local ruleset = AM.DB:GetRuleset()
            local faction = AM.DB:GetFaction()
            local charDB = AM.DB.data[ruleset] and AM.DB.data[ruleset][faction] and AM.DB.data[ruleset][faction][self.selectedCharacter]
            
            if charDB then
                if charDB.profession and charDB.bags and not charDB._profDeduplicated then
                    charDB._profDeduplicated = true
                    for itemID, pCount in pairs(charDB.profession) do
                        if charDB.bags[itemID] then
                            charDB.bags[itemID] = charDB.bags[itemID] - pCount
                            if charDB.bags[itemID] <= 0 then
                                charDB.bags[itemID] = nil
                            end
                        end
                    end
                end
                
                local typesToRead = {}
                if storageType == "combined" then
                    table.insert(typesToRead, "bank")
                    table.insert(typesToRead, "bankProfession")
                    table.insert(typesToRead, "bankQuiver")
                    table.insert(typesToRead, "bags")
                    table.insert(typesToRead, "quiver")
                    table.insert(typesToRead, "profession")
                elseif charDB[storageType] then
                    table.insert(typesToRead, storageType)
                    if storageType == "bags" then
                        table.insert(typesToRead, "quiver")
                        table.insert(typesToRead, "profession")
                    elseif storageType == "bank" then
                        table.insert(typesToRead, "bankProfession")
                        table.insert(typesToRead, "bankQuiver")
                    end
                end

                
                for _, sType in ipairs(typesToRead) do
                    local secItems = {}
                    if charDB[sType] then
                        for itemID, count in pairs(charDB[sType]) do
                            if count > 0 then
                                local itemName, _, itemQuality, _, _, _, _, itemStackCount, _, itemTexture, sellPrice
                                if C_Item and C_Item.GetItemInfo then
                                    itemName, _, itemQuality, _, _, _, _, itemStackCount, _, itemTexture, sellPrice = C_Item.GetItemInfo(itemID)
                                else
                                    itemName, _, itemQuality, _, _, _, _, itemStackCount, _, itemTexture, sellPrice = GetItemInfo(itemID)
                                end
                                
                                itemStackCount = itemStackCount or 1
                                if itemStackCount < 1 then itemStackCount = 1 end
                                
                                local remaining = count
                                while remaining > 0 do
                                    local btnCount = remaining
                                    if btnCount > itemStackCount then btnCount = itemStackCount end
                                    remaining = remaining - btnCount
                                    
                                    table.insert(secItems, {
                                        link = "item:"..itemID,
                                        name = itemName or ("Item #"..itemID),
                                        rarity = itemQuality or 0,
                                        value = sellPrice or 0,
                                        iconFileID = itemTexture or 134400,
                                        count = btnCount,
                                        isEmpty = false,
                                        isLive = false
                                    })
                                end
                            end
                        end
                    end
                    
                    local capacity = 0
                    if sType == "bank" and charDB.bankCapacity then capacity = charDB.bankCapacity
                    elseif sType == "bags" and charDB.bagCapacity then
                        capacity = charDB.bagCapacity
                        if capacity == 56 and (charDB.profCapacity == 4 or charDB.profession) then
                            capacity = 52
                        end
                    elseif sType == "profession" then
                        capacity = charDB.profCapacity or 4
                    elseif sType == "bankProfession" and charDB.bankProfCapacity then
                        capacity = charDB.bankProfCapacity
                    elseif sType == "quiver" and charDB.quiverCapacity then capacity = charDB.quiverCapacity
                    elseif sType == "bankQuiver" and charDB.bankQuiverCapacity then capacity = charDB.bankQuiverCapacity
                    end
                    
                    local emptySlots = capacity - #secItems
                    if emptySlots > 0 then
                        for i = 1, emptySlots do
                            table.insert(secItems, { isEmpty = true, isLive = false })
                        end
                    end
                    
                    if #secItems > 0 then
                        local sTitle = (sType == "bank") and "Cached Bank" 
                            or ((sType == "profession" or sType == "bankProfession") and "Cached Profession" 
                            or ((sType == "quiver" or sType == "bankQuiver") and "Cached Quiver/Pouch" 
                            or ("Cached " .. titleText)))
                            
                        local bgR, bgG, bgB = 0.8, 0.8, 0.8
                        if sType == "bank" then
                            bgR, bgG, bgB = 0.8, 0.8, 0.9
                        elseif sType == "bags" then
                            bgR, bgG, bgB = 1.0, 0.95, 0.5
                        elseif sType == "profession" or sType == "bankProfession" then
                            bgR, bgG, bgB = 0.4, 0.85, 0.4
                        elseif sType == "quiver" or sType == "bankQuiver" then
                            bgR, bgG, bgB = 0.4, 0.6, 1.0
                        end

                        
                        table.insert(allSectionsData, {
                            config = { title = sTitle, r = bgR, g = bgG, b = bgB, a = 0.3, alwaysShow = true },
                            items = secItems
                        })
                    end
                end
            end
        end
        
        for _, secData in ipairs(allSectionsData) do
            local items = secData.items
            
            for _, item in ipairs(items) do
                item.isFiltered = false
                if self.searchQuery ~= "" and not item.isEmpty then
                    if not string.find(item.name:lower(), self.searchQuery, 1, true) then
                        item.isFiltered = true
                    end
                end
            end
            
            SortItemList(items, self.currentSort)
        end
        
        local usedLiveButtons = {}
        for _, b in pairs(self.altButtons) do b:Hide() end
        for _, bg in pairs(self.sectionBGs) do bg:Hide() end
        
        local displayMoney = 0
        if not self.selectedCharacter then
            displayMoney = GetMoney()
        else
            local ruleset = AM.DB and AM.DB.GetRuleset and AM.DB:GetRuleset()
            local faction = AM.DB and AM.DB.GetFaction and AM.DB:GetFaction()
            if ruleset and faction then
                local charDB = AM.DB.data[ruleset] and AM.DB.data[ruleset][faction] and AM.DB.data[ruleset][faction][self.selectedCharacter]
                if charDB then
                    displayMoney = charDB.money or 0
                end
            end
        end
        self.moneyText:SetText(AM_FormatGold(displayMoney))
        
        if not self.hideExtras then
            if not self.selectedCharacter then
                local totalCost = 0
                for slot = 1, 18 do
                    local hasItem, hasCooldown, repairCost = scanTooltip:SetInventoryItem("player", slot)
                    if repairCost and repairCost > 0 then
                        totalCost = totalCost + repairCost
                    end
                end
                if totalCost > 0 then
                    self.repairTotalText:SetText("-" .. AM_FormatGold(totalCost))
                    self.repairTotalText:Show()
                else
                    self.repairTotalText:Hide()
                end
            else
                self.repairTotalText:Hide()
            end
        end
        
        if self.currentSort == "rarity" then
            self.activeSortGlow:SetPoint("CENTER", self.btnRarity, "CENTER", 0, 0)
            self.activeSortGlow:Show()
        elseif self.currentSort == "value" then
            self.activeSortGlow:SetPoint("CENTER", self.btnValue, "CENTER", 0, 0)
            self.activeSortGlow:Show()
        elseif self.currentSort == "name" then
            self.activeSortGlow:SetPoint("CENTER", self.btnName, "CENTER", 0, 0)
            self.activeSortGlow:Show()
        elseif self.currentSort == "trash" then
            self.activeSortGlow:SetPoint("CENTER", self.btnTrashSort, "CENTER", 0, 0)
            self.activeSortGlow:Show()
        else
            self.activeSortGlow:Hide()
        end
        
        if not self.hideExtras then
            local totalTrashValue = 0
            for _, secData in ipairs(allSectionsData) do
                for _, item in ipairs(secData.items) do
                    local itemID = nil
                    if item.link then itemID = tonumber(string.match(item.link, "item:(%d+)")) end
                    if not itemID and item.isLive and C_Container then itemID = C_Container.GetContainerItemID(item.bag, item.slot) end
                    
                    if itemID then
                        local _, _, rarity, _, _, _, _, _, _, _, sellPrice
                        if C_Item and C_Item.GetItemInfo then
                            _, _, rarity, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(itemID)
                        else
                            _, _, rarity, _, _, _, _, _, _, _, sellPrice = GetItemInfo(itemID)
                        end
                        
                        if (rarity == 0 or (AM.DB and AM.DB.IsTrash and AM.DB:IsTrash(self.selectedCharacter or (AM.DB.GetFullPlayerName and AM.DB:GetFullPlayerName() or ""), item.bag, item.slot, itemID))) and (sellPrice and sellPrice > 0) then
                            local count = 1
                            if item.isLive and item.info then count = item.info.stackCount
                            elseif item.count then count = item.count end
                            
                            totalTrashValue = totalTrashValue + (sellPrice * count)
                        end
                    end
                end
            end
            
            if totalTrashValue > 0 then
                self.trashTotalText:SetText("+" .. AM_FormatGold(totalTrashValue))
                self.trashTotalText:Show()
            else
                self.trashTotalText:Hide()
            end
        end
        
        local curW = self:GetWidth() or 460
        if curW <= 0 then curW = 460 end
        local COLUMNS = CalculateColumnsFromWidth(curW)
        self.currentColumns = COLUMNS
        local BUTTON_SIZE = 37
        local SPACING = 2
        
        local btnAltIndex = 1
        local bgIndex = 1
        local yOffset = -60
        
        for _, secData in ipairs(allSectionsData) do
            local startY = yOffset
            secData.startY = startY
            local rows = 0
            
            for i, item in ipairs(secData.items) do
                local btn
                if item.isLive then
                    local slotKey = item.bag .. "_" .. item.slot
                    btn = self.slotButtons[slotKey]
                    if not btn then
                        if inCombat then
                            needsPostCombatLayout = true
                        else
                            local dummy = EnsureBagDummy(self, item.bag)
                            local newIdx = #self.liveButtons + 1
                            btn = CreateFrame("ItemButton", windowName.."LiveBtn"..newIdx, dummy or self, "ContainerFrameItemButtonTemplate")
                            self.slotButtons[slotKey] = btn
                            self.liveButtons[newIdx] = btn
                            btn:SetID(item.slot)
                            btn:SetAttribute("bag", item.bag)
                            btn:SetAttribute("slot", item.slot)
                            btn.AM_Bag = item.bag
                            btn.AM_Slot = item.slot
                            btn.AM_Index = newIdx
                            if self.sortHandler then
                                self.sortHandler:SetFrameRef("b" .. newIdx, btn)
                            end
                        end
                    end
                    
                    if btn then
                        usedLiveButtons[btn] = true
                        if not inCombat then
                            local dummy = EnsureBagDummy(self, item.bag)
                            if dummy and btn:GetParent() ~= dummy then
                                btn:SetParent(dummy)
                            end
                            if btn:GetID() ~= item.slot then
                                btn:SetID(item.slot)
                            end
                            if btn.AM_Bag ~= item.bag then
                                btn:SetAttribute("bag", item.bag)
                                btn.AM_Bag = item.bag
                            end
                            if btn.AM_Slot ~= item.slot then
                                btn:SetAttribute("slot", item.slot)
                                btn.AM_Slot = item.slot
                            end
                        end

                        local isNew = false
                        local seenKey = nil
                        if isPlayerBags and not item.isEmpty then
                            local itemID = (item.info and item.info.itemID) or (C_Container and C_Container.GetContainerItemID and C_Container.GetContainerItemID(item.bag, item.slot)) or (item.link and tonumber(string.match(item.link, "item:(%d+)")))
                            seenKey = AM:GetItemSeenKey(itemID, item.info, item.link)
                            local charDB = AM.DB and AM.DB.GetCurrentCharacterDB and AM.DB:GetCurrentCharacterDB()
                            if seenKey and charDB and charDB.seenItems then
                                if not charDB.seenItemsMigratedV2 then
                                    charDB.seenItems[seenKey] = true
                                elseif not charDB.seenItems[seenKey] then
                                    isNew = true
                                end
                            elseif C_NewItems and C_NewItems.IsNewItem then
                                isNew = C_NewItems.IsNewItem(item.bag, item.slot)
                            end
                        end

                        if not btn.AM_NewItemGlow then
                            btn.AM_NewItemGlow = btn:CreateTexture(nil, "OVERLAY", nil, 6)
                            btn.AM_NewItemGlow:SetPoint("TOPLEFT", -3, 3)
                            btn.AM_NewItemGlow:SetPoint("BOTTOMRIGHT", 3, -3)
                            btn.AM_NewItemGlow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
                            btn.AM_NewItemGlow:SetBlendMode("ADD")
                            btn.AM_NewItemGlow:SetVertexColor(1, 0.85, 0.2, 0.85)
                        end

                        if not btn.AM_NewItemHooked then
                            btn:HookScript("OnEnter", function(self)
                                if self.AM_NewItemGlow and self.AM_NewItemGlow:IsShown() then
                                    self.AM_NewItemGlow:Hide()
                                    if self.NewItemTexture then self.NewItemTexture:Hide() end
                                    if self.newitemglowAnim and self.newitemglowAnim:IsPlaying() then
                                        self.newitemglowAnim:Stop()
                                    end
                                    
                                    if self.AM_SeenKey and type(self.AM_SeenKey) == "string" then
                                        local charDB = AM.DB and AM.DB.GetCurrentCharacterDB and AM.DB:GetCurrentCharacterDB()
                                        if charDB then
                                            charDB.seenItems = charDB.seenItems or {}
                                            charDB.seenItems[self.AM_SeenKey] = true
                                        end
                                    end
                                    
                                    -- Tell the game's cache to unflag this slot
                                    local bID = self:GetParent():GetID()
                                    local sID = self:GetID()
                                    if C_NewItems and C_NewItems.RemoveNewItem then
                                        C_NewItems.RemoveNewItem(bID, sID)
                                    end
                                end
                            end)
                            btn.AM_NewItemHooked = true
                        end
                        
                        if isNew then
                            btn.AM_SeenKey = seenKey or true
                            btn.AM_NewItemGlow:Show()
                            if btn.NewItemTexture then btn.NewItemTexture:Show() end
                            if btn.newitemglowAnim and not btn.newitemglowAnim:IsPlaying() then
                                btn.newitemglowAnim:Play()
                            end
                        else
                            btn.AM_SeenKey = nil
                            btn.AM_NewItemGlow:Hide()
                            if btn.NewItemTexture then btn.NewItemTexture:Hide() end
                            if btn.newitemglowAnim and btn.newitemglowAnim:IsPlaying() then
                                btn.newitemglowAnim:Stop()
                            end
                            if isPlayerBags and C_NewItems and C_NewItems.RemoveNewItem then
                                C_NewItems.RemoveNewItem(item.bag, item.slot)
                            end
                        end
                        if btn.BattlepayItemTexture then btn.BattlepayItemTexture:Hide() end
                        if btn.flash then btn.flash:Hide() end
                        
                        if not btn.AM_TrashHooked then
                            btn:HookScript("OnClick", function(self, button)
                                if button == "RightButton" and IsAltKeyDown() then
                                    local bID = self:GetParent():GetID()
                                    local sID = self:GetID()
                                    local iID = C_Container.GetContainerItemID(bID, sID)
                                    if iID then
                                        local _, _, _, _, _, _, _, _, _, _, sellPrice
                                        if C_Item and C_Item.GetItemInfo then
                                            _, _, _, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(iID)
                                        else
                                            _, _, _, _, _, _, _, _, _, _, sellPrice = GetItemInfo(iID)
                                        end
                                        
                                        if sellPrice and sellPrice > 0 then
                                            if AM.DB and AM.DB.ToggleTrash then
                                                AM.DB:ToggleTrash(bID, sID, iID)
                                            end
                                            win:Update()
                                        else
                                            print("|cffffff00AltManager|r: Cannot mark items with no sell value as trash.")
                                        end
                                    end
                                    return
                                end
                            end)
                            btn.AM_TrashHooked = true
                        end

                        
                        if not btn.AM_CursorHooked then
                            btn:HookScript("OnEnter", function(self)
                                if MerchantFrame and MerchantFrame:IsShown() then
                                    local bID = self:GetParent():GetID()
                                    local sID = self:GetID()
                                    if C_Container and C_Container.ShowContainerSellCursor then
                                        C_Container.ShowContainerSellCursor(bID, sID)
                                    elseif ShowContainerSellCursor then
                                        ShowContainerSellCursor(bID, sID)
                                    end
                                end
                            end)
                            btn.AM_CursorHooked = true
                        end
                        
                        btn.AM_Filtered = item.isFiltered and true or false
                        if item.info then
                            SetItemButtonTexture(btn, item.info.iconFileID)
                            SetItemButtonCount(btn, item.info.stackCount)
                            SetItemButtonQuality(btn, item.info.quality, item.link)
                            SetItemButtonDesaturated(btn, item.info.isLocked or item.isFiltered)
                            if item.isFiltered then btn:SetAlpha(0.2) else btn:SetAlpha(1.0) end
                        else
                            SetItemButtonTexture(btn, nil)
                            SetItemButtonCount(btn, 0)
                            SetItemButtonQuality(btn, nil, nil)
                            SetItemButtonDesaturated(btn, false)
                            btn:SetAlpha(1.0)
                        end
                        
                        local cooldown = btn.Cooldown or (btn:GetName() and _G[btn:GetName() .. "Cooldown"])
                        if cooldown then
                            if item.info and C_Container and C_Container.GetContainerItemCooldown then
                                local start, duration, enable = C_Container.GetContainerItemCooldown(item.bag, item.slot)
                                if CooldownFrame_Set then
                                    CooldownFrame_Set(cooldown, start, duration, enable)
                                elseif CooldownFrame_SetTimer then
                                    CooldownFrame_SetTimer(cooldown, start, duration, enable)
                                end
                            else
                                cooldown:Hide()
                            end
                        end
                        
                        local startsQuest = false
                        if not item.isEmpty then
                            local itemID = (item.info and item.info.itemID) or (item.link and tonumber(string.match(item.link, "item:(%d+)")))
                            if AM.DB and AM.DB.ItemStartsQuest then
                                startsQuest = AM.DB:ItemStartsQuest(itemID, item.link, item.bag, item.slot)
                            end
                        end
                        
                        if btn.IconQuestTexture then
                            if btn.questIcon then btn.questIcon:Hide() end
                            if startsQuest then
                                btn.IconQuestTexture:SetTexture(TEXTURE_ITEM_QUEST_BANG or "Interface\\ContainerFrame\\UI-Icon-QuestBang")
                                btn.IconQuestTexture:Show()
                            else
                                btn.IconQuestTexture:Hide()
                            end
                        else
                            if not btn.questIcon then
                                btn.questIcon = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                                btn.questIcon:SetAllPoints(btn)
                                btn.questIcon:SetTexture(TEXTURE_ITEM_QUEST_BANG or "Interface\\ContainerFrame\\UI-Icon-QuestBang")
                            end
                            if startsQuest then
                                btn.questIcon:Show()
                            else
                                btn.questIcon:Hide()
                            end
                        end
                    end
                else
                    btn = self.altButtons[btnAltIndex]
                    if not btn then
                        btn = CreateFrame("ItemButton", windowName.."AltBtn"..btnAltIndex, self)
                        btn:SetSize(37, 37)
                        
                        btn.icon = btn:CreateTexture(nil, "BORDER")
                        btn.icon:SetAllPoints()
                        
                        btn.countStr = btn:CreateFontString(nil, "ARTWORK", "NumberFontNormal")
                        btn.countStr:SetPoint("BOTTOMRIGHT", -2, 2)
                        
                        btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
                        
                        btn:SetScript("OnEnter", function(b)
                            if b.link then
                                GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
                                GameTooltip:SetHyperlink(b.link)
                                GameTooltip:Show()
                            end
                        end)
                        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
                        self.altButtons[btnAltIndex] = btn
                    end
                    btnAltIndex = btnAltIndex + 1
                    
                    btn:SetParent(self)
                    btn.link = item.link
                    
                    btn.icon:SetTexture(item.iconFileID)
                    if item.count and item.count > 1 then
                        btn.countStr:SetText(tostring(item.count))
                    else
                        btn.countStr:SetText("")
                    end
                    
                    if not btn.questIcon then
                        btn.questIcon = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                        btn.questIcon:SetAllPoints(btn)
                        btn.questIcon:SetTexture(TEXTURE_ITEM_QUEST_BANG or "Interface\\ContainerFrame\\UI-Icon-QuestBang")
                    end
                    
                    local startsQuest = false
                    if not item.isEmpty then
                        local itemID = item.itemID or (item.link and tonumber(string.match(item.link, "item:(%d+)")))
                        if AM.DB and AM.DB.ItemStartsQuest then
                            startsQuest = AM.DB:ItemStartsQuest(itemID, item.link, nil, nil)
                        end
                    end
                    if startsQuest then btn.questIcon:Show() else btn.questIcon:Hide() end
                    
                    if item.isFiltered then
                        btn.icon:SetDesaturated(true)
                        btn:SetAlpha(0.2)
                    else
                        btn.icon:SetDesaturated(false)
                        btn:SetAlpha(1.0)
                    end
                end
                
                local col = (i - 1) % COLUMNS
                local row = math.floor((i - 1) / COLUMNS)
                rows = row + 1
                
                if btn then
                    if not btn.JunkIcon then
                        btn.JunkIcon = btn:CreateTexture(nil, "OVERLAY")
                        btn.JunkIcon:SetTexture("Interface\\BUTTONS\\UI-GroupLoot-Coin-Up")
                        btn.JunkIcon:SetSize(16, 16)
                        btn.JunkIcon:SetPoint("TOPLEFT", 1, -1)
                    end
                    
                    local iID = nil
                    if item.link then
                        iID = tonumber(string.match(item.link, "item:(%d+)"))
                    end
                    
                    local isExplicitTrash = false
                    if iID and AM.DB and AM.DB.IsTrash and AM.DB:IsTrash(win.selectedCharacter or (AM.DB.GetFullPlayerName and AM.DB:GetFullPlayerName() or ""), item.bag, item.slot, iID) then
                        isExplicitTrash = true
                    end
                    
                    if (isExplicitTrash or (item.rarity and item.rarity == 0)) and not item.isEmpty then
                        btn.JunkIcon:Show()
                    else
                        btn.JunkIcon:Hide()
                    end
                    
                    if not btn.UpgradeText then
                        btn.UpgradeText = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
                        btn.UpgradeText:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
                        btn.UpgradeText:SetText("|cff00ff00^|r")
                        local font, size, flags = btn.UpgradeText:GetFont()
                        if font then btn.UpgradeText:SetFont(font, 18, "OUTLINE") end
                    end
                    
                    btn.UpgradeText:Hide()
                    local btnIcon = btn.icon or (btn.GetName and _G[btn:GetName() .. "IconTexture"])
                    if btnIcon then btnIcon:SetVertexColor(1, 1, 1) end
                    
                    if not win.selectedCharacter and item.link then
                        local _, _, _, ilvl, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID
                        if C_Item and C_Item.GetItemInfo then
                            _, _, _, ilvl, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID = C_Item.GetItemInfo(item.link)
                        elseif GetItemInfo then
                            _, _, _, ilvl, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID = GetItemInfo(item.link)
                        end
                        
                        local isUsable = true
                        if reqLevel and reqLevel > UnitLevel("player") then
                            isUsable = false
                        elseif classID == 2 and (subclassID == 14 or subclassID == 20) then
                            isUsable = true
                        elseif classID == 4 then
                            if not AM_CanPlayerWearArmor(subclassID, equipLoc) then
                                isUsable = false
                            elseif AM_HasRedEquippableRestriction(item.link, item.bag, item.slot, true, reqLevel) then
                                isUsable = false
                            end
                        elseif classID == 2 then
                            if AM_HasRedEquippableRestriction(item.link, item.bag, item.slot, false, reqLevel) then
                                isUsable = false
                            end
                        end
                        
                        if not isUsable and btnIcon then
                            btnIcon:SetVertexColor(1, 0.1, 0.1)
                        end
                        
                        if ilvl and equipLoc and EQUIP_LOC_TO_SLOTS[equipLoc] and isUsable then
                            local isProfessionTool = (classID == 2 and (subclassID == 14 or subclassID == 20))
                            if not isProfessionTool then
                                local currentIlvl, currentRarity, equippedArmorType = AM_GetEquippedItemLevel(equipLoc, classID, subclassID)
                                
                                local isUpgrade = false
                                if currentIlvl and ilvl > currentIlvl then
                                    isUpgrade = true
                                    
                                    -- Armor Downgrade Check: Compare against both currently worn armor type and class expected armor proficiency
                                    if classID == 4 then
                                        local expectedArmorType = AM_GetPlayerExpectedArmorType()
                                        local minArmorType = math.max(equippedArmorType or -1, expectedArmorType or -1)
                                        if minArmorType > 0 then
                                            -- Exempt cosmetic/misc armor types like rings/trinkets/cloaks/shields which don't use 1-4 armor progression
                                            if equipLoc ~= "INVTYPE_CLOAK" and equipLoc ~= "INVTYPE_FINGER" and equipLoc ~= "INVTYPE_TRINKET" and equipLoc ~= "INVTYPE_HOLDABLE" and equipLoc ~= "INVTYPE_SHIELD" and equipLoc ~= "INVTYPE_NECK" and equipLoc ~= "INVTYPE_BODY" and equipLoc ~= "INVTYPE_TABARD" then
                                                if subclassID and subclassID >= 1 and subclassID <= 4 and subclassID < minArmorType then
                                                    isUpgrade = false
                                                end
                                            end
                                        end
                                    end
                                    
                                    if isUpgrade and currentRarity and item.rarity < currentRarity then
                                        -- Allow lower rarity ONLY if the ilvl difference is significant (e.g., +10 ilvl)
                                        if (ilvl - currentIlvl) < 10 then
                                            isUpgrade = false
                                        end
                                    end
                                end
                                
                                if isUpgrade then
                                    btn.UpgradeText:Show()
                                end
                            end
                        end
                    end
                    
                    local targetX = 45 + col * (BUTTON_SIZE + SPACING)
                    local targetY = startY - row * (BUTTON_SIZE + SPACING)
                    if item.isLive then
                        if not inCombat then
                            if btn.AM_X ~= targetX or btn.AM_Y ~= targetY then
                                btn:ClearAllPoints()
                                btn:SetPoint("TOPLEFT", self, "TOPLEFT", targetX, targetY)
                                btn.AM_X = targetX
                                btn.AM_Y = targetY
                            end
                            if not btn:IsShown() then
                                btn:Show()
                            end
                        else
                            if btn.AM_X ~= targetX or btn.AM_Y ~= targetY or not btn:IsShown() then
                                needsPostCombatLayout = true
                            end
                        end
                    else
                        btn:ClearAllPoints()
                        btn:SetPoint("TOPLEFT", self, "TOPLEFT", targetX, targetY)
                        btn:Show()
                    end
                end
            end
            
            if rows > 0 then
                local gridWidth = COLUMNS * (BUTTON_SIZE + SPACING) - SPACING
                if rows == 1 and #secData.items < COLUMNS then
                    gridWidth = #secData.items * (BUTTON_SIZE + SPACING) - SPACING
                end
                local gridHeight = rows * (BUTTON_SIZE + SPACING) - SPACING
                
                if not self.sectionBGs[bgIndex] then
                    self.sectionBGs[bgIndex] = self.bgContainer:CreateTexture(nil, "BACKGROUND")
                end
                local bg = self.sectionBGs[bgIndex]
                bg:SetColorTexture(secData.config.r, secData.config.g, secData.config.b, secData.config.a)
                bg:ClearAllPoints()
                bg:SetPoint("TOPLEFT", self, "TOPLEFT", 40, startY + 5)
                bg:SetSize(gridWidth + 10, gridHeight + 10)
                bg:Show()
                
                bgIndex = bgIndex + 1
                yOffset = startY - gridHeight - 20
            end
        end
        
        -- Pre-compute every sort layout so the secure handler can apply them in combat
        if self.sortHandler and not inCombat and not self.selectedCharacter then
            local layouts = {}
            for _, mode in ipairs(SORT_MODES) do
                local parts, map = {}, {}
                for _, secData in ipairs(allSectionsData) do
                    if secData.startY then
                        local copy = {}
                        for i, it in ipairs(secData.items) do copy[i] = it end
                        SortItemList(copy, mode)
                        for i, it in ipairs(copy) do
                            if it.isLive then
                                local b = self.slotButtons[it.bag .. "_" .. it.slot]
                                if b and b.AM_Index then
                                    local x = 45 + ((i - 1) % COLUMNS) * (BUTTON_SIZE + SPACING)
                                    local y = secData.startY - math.floor((i - 1) / COLUMNS) * (BUTTON_SIZE + SPACING)
                                    parts[#parts + 1] = b.AM_Index .. ":" .. x .. ":" .. y
                                    map[b] = { x, y }
                                end
                            end
                        end
                    end
                end
                layouts[mode] = map
                local s = table.concat(parts, ",")
                if self.sortLayoutStrs[mode] ~= s then
                    self.sortLayoutStrs[mode] = s
                    self.sortHandler:SetAttribute("layout-" .. mode, s)
                end
            end
            self.sortLayouts = layouts
            local cur = self.currentSort or "default"
            if self.sortHandler:GetAttribute("cursort") ~= cur then
                self.sortHandler:SetAttribute("cursort", cur)
            end
        end
        
        for _, b in pairs(self.liveButtons) do
            if not usedLiveButtons[b] then
                if not inCombat then
                    if b:IsShown() then b:Hide() end
                else
                    if b:IsShown() then
                        SetItemButtonTexture(b, nil)
                        SetItemButtonCount(b, 0)
                        SetItemButtonQuality(b, nil, nil)
                        SetItemButtonDesaturated(b, false)
                        b:SetAlpha(0)
                        if b.JunkIcon then b.JunkIcon:Hide() end
                        if b.UpgradeText then b.UpgradeText:Hide() end
                        if b.AM_NewItemGlow then b.AM_NewItemGlow:Hide() end
                        if b.IconQuestTexture then b.IconQuestTexture:Hide() end
                        if b.questIcon then b.questIcon:Hide() end
                        needsPostCombatLayout = true
                    end
                end
            end
        end
        
        local minHeight = 260
        local finalHeight = math.abs(yOffset) + 20
        if finalHeight < minHeight then finalHeight = minHeight end
        self.neededHeight = finalHeight

        if not self.isResizing and not inCombat then
            local curH = self:GetHeight()
            if curH < finalHeight then
                self:SetHeight(finalHeight)
                if AM.DB and AM.DB.SetWindowSize then
                    AM.DB:SetWindowSize(self.storageType, self:GetWidth(), finalHeight)
                end
            end
        end
        
        if not inCombat and not self.selectedCharacter and (not self.currentSort or self.currentSort == "default") then
            self.lastLayoutSignature = self:GetBagLayoutSignature()
            self.layoutInitialized = true
        end
        
        if needsPostCombatLayout and not self.pendingCombatUpdate then
            self.pendingCombatUpdate = true
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
    end
    
    local updateTimer = nil
    local function RequestUpdate(delay)
        if not win:IsShown() then return end
        if updateTimer then return end
        updateTimer = C_Timer.NewTimer(delay or 0.05, function()
            updateTimer = nil
            if win:IsShown() then win:Update() end
        end)
    end
    win.RequestUpdate = RequestUpdate

    -- Coalesce bursts of bag events (e.g. during a sort) into one update on the next frame
    local nextFrameQueued = false
    local function RequestNextFrameUpdate()
        if nextFrameQueued then return end
        nextFrameQueued = true
        C_Timer.After(0, function()
            nextFrameQueued = false
            if updateTimer then
                updateTimer:Cancel()
                updateTimer = nil
            end
            if win:IsShown() then win:Update() end
        end)
    end

    win:SetScript("OnEvent", function(self, event, ...)
        if event == "PLAYER_REGEN_ENABLED" then
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            self.pendingCombatUpdate = false
            self:Update()
            return
        end

        if not self:IsShown() then
            if (event == "PLAYER_ENTERING_WORLD" or event == "BAG_UPDATE_DELAYED") and self.storageType == "bags" and not AM_InLockdown() then
                local sig = self:GetBagLayoutSignature()
                if not self.layoutInitialized or self.lastLayoutSignature ~= sig then
                    self:Update()
                end
            end
            return
        end
        if event == "PLAYER_MONEY" then
            if not self.selectedCharacter then
                self.moneyText:SetText(AM_FormatGold(GetMoney()))
            end
            return
        end
        if event == "ITEM_LOCK_CHANGED" then
            -- Lightweight: only refresh the lock tint of the affected slot (sorting fires hundreds of these)
            local bag, slot = ...
            if bag and slot and not self.selectedCharacter then
                local btn = self.slotButtons[bag .. "_" .. slot]
                if btn and C_Container then
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    SetItemButtonDesaturated(btn, (info and info.isLocked) or btn.AM_Filtered)
                end
            end
            return
        end
        if event == "BAG_UPDATE_DELAYED" then
            RequestNextFrameUpdate()
        else
            RequestUpdate(0.05)
        end
    end)
    if storageType == "bags" or storageType == "combined" then
        win:RegisterEvent("BAG_UPDATE")
    end
    if storageType == "bank" or storageType == "combined" then
        win:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
    end
    pcall(win.RegisterEvent, win, "BAG_UPDATE_DELAYED")
    pcall(win.RegisterEvent, win, "ITEM_LOCK_CHANGED")
    pcall(win.RegisterEvent, win, "PLAYER_EQUIPMENT_CHANGED")
    pcall(win.RegisterEvent, win, "PLAYER_ENTERING_WORLD")
    win:RegisterEvent("BAG_UPDATE_COOLDOWN")
    win:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    win:RegisterEvent("PLAYER_MONEY")
    
    win:SetScript("OnShow", function(self)
        if not self.hasLoadedSavedSize and AM.DB and AM.DB.GetWindowSize then
            local savedW, savedH = AM.DB:GetWindowSize(self.storageType)
            if savedW and savedH then
                self:SetSize(savedW, savedH)
                if self.CalculateColumnsFromWidth then
                    self.currentColumns = self.CalculateColumnsFromWidth(savedW)
                end
            end
            self.hasLoadedSavedSize = true
        end
        self:Update()
        if self.storageType == "bags" and AM.DB and AM.DB.IsAutoOpenContainersEnabled and AM.DB:IsAutoOpenContainersEnabled() then
            if not (InCombatLockdown and InCombatLockdown()) then
                AM:StartAutoOpenContainers()
            end
        end
    end)
    win:SetScript("OnHide", function(self)
        if self.isResizing and self.FinishSizing then
            self:FinishSizing()
        end
        local wasAlt = (self.selectedCharacter ~= nil)
        local hadSearch = (self.searchQuery ~= "")
        self.selectedCharacter = nil
        self.searchQuery = ""
        if searchBox and searchBox:GetText() ~= "" then
            searchBox:SetText("")
        end
        if dd and dd:IsShown() then
            dd:Hide()
        end
        if self.title then
            self.title:SetText("Alt Manager - " .. titleText .. " (Live)")
        end
        if (wasAlt or hadSearch) and self.liveSections then
            self:Update()
        end
    end)
    
    table.insert(AM.Windows, win)
    return win
end

local bankBagList = AM:GetLiveBankBags()

AM.BagUI = AM:CreateInventoryWindow("AltManagerBagUI", "Bags", "bags", {
    { title = "Main Bags", bags = {0, 1, 2, 3, 4}, r=1.0, g=0.95, b=0.5, a=0.3, alwaysShow=true },
    { title = "Profession", bags = {5}, r=0.4, g=0.85, b=0.4, a=0.3 },
    { title = "Key Ring", bags = {-2}, r=0.6, g=0.8, b=1.0, a=0.3 }
}, false)

AM.BankUI = AM:CreateInventoryWindow("AltManagerBankUI", "Bank & Bags", "combined", {
    { title = "Bank", bags = bankBagList, r=0.85, g=0.85, b=0.85, a=0.3, alwaysShow=true },
    { title = "Main Bags", bags = {0, 1, 2, 3, 4}, r=1.0, g=0.95, b=0.5, a=0.3, alwaysShow=true },
    { title = "Profession", bags = {5}, r=0.4, g=0.85, b=0.4, a=0.3 },
    { title = "Key Ring", bags = {-2}, r=0.6, g=0.8, b=1.0, a=0.3 }
}, true)

local function AreDefaultBagsOpen()
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then return true end
    if ContainerFrame1 and ContainerFrame1:IsShown() then return true end
    return false
end

local function HideDefaultBags()
    -- Always hide default Blizzard bag frames and reset force flag.
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then
        ContainerFrameCombinedBags:Hide()
    end
    for i = 1, NUM_CONTAINER_FRAMES or 13 do
        local f = _G["ContainerFrame" .. i]
        if f and f:IsShown() then f:Hide() end
    end
end

if hooksecurefunc then
    hooksecurefunc("OpenAllBags", function(frame)
        if AM.forceBlizz then return end
        HideDefaultBags()
        if (BankFrame and BankFrame:IsShown()) or (AM.BankUI and AM.BankUI:IsShown()) then
            if AM.BankUI then AM.BankUI:Show() end
        else
            if AM.BagUI then AM.BagUI:Show() end
        end
    end)
    
    hooksecurefunc("CloseAllBags", function(frame)
        AM.forceBlizz = false -- Reset the flag when bags are closed
        if AM.BagUI and AM.BagUI:IsShown() then AM.BagUI:Hide() end
        if AM.BankUI and AM.BankUI:IsShown() then AM.BankUI:Hide() end
    end)
    
    hooksecurefunc("ToggleAllBags", function()
        if AM.forceBlizz then return end
        HideDefaultBags()
        if (BankFrame and BankFrame:IsShown()) or (AM.BankUI and AM.BankUI:IsShown()) then
            if AM.BankUI:IsShown() then AM.BankUI:Hide() else AM.BankUI:Show() end
        else
            if AM.BagUI:IsShown() then AM.BagUI:Hide() else AM.BagUI:Show() end
        end
    end)
    
    hooksecurefunc("ToggleBackpack", function()
        if AM.forceBlizz then return end
        HideDefaultBags()
        if (BankFrame and BankFrame:IsShown()) or (AM.BankUI and AM.BankUI:IsShown()) then
            if AM.BankUI:IsShown() then AM.BankUI:Hide() else AM.BankUI:Show() end
        else
            if AM.BagUI:IsShown() then AM.BagUI:Hide() else AM.BagUI:Show() end
        end
    end)
    
    hooksecurefunc("ToggleBag", function(id)
        if AM.forceBlizz then return end
        HideDefaultBags()
        if (BankFrame and BankFrame:IsShown()) or (AM.BankUI and AM.BankUI:IsShown()) then
            if AM.BankUI:IsShown() then AM.BankUI:Hide() else AM.BankUI:Show() end
        else
            if AM.BagUI:IsShown() then AM.BagUI:Hide() else AM.BagUI:Show() end
        end
    end)
end

local bankEventFrame = CreateFrame("Frame")
bankEventFrame:RegisterEvent("BANKFRAME_OPENED")
bankEventFrame:RegisterEvent("BANKFRAME_CLOSED")
bankEventFrame:SetScript("OnEvent", function(self, event)
    if event == "BANKFRAME_OPENED" then
        if not AM.forceBlizz then
            if BankFrame and BankFrame:IsShown() then
                BankFrame:Hide()
            end
            HideDefaultBags()
        end
        if AM.BankUI then
            AM.BankUI:Show()
            AM.BankUI:Update()
        end
    elseif event == "BANKFRAME_CLOSED" then
        if AM.BankUI then
            AM.BankUI:Hide()
        end
    end
end)

-- ADDED: Ensure the addon reclaims the bags anytime the Blizzard frames physically hide
local function ResetBlizzUIFlag()
    AM.forceBlizz = false
end

if ContainerFrame1 then
    ContainerFrame1:HookScript("OnHide", ResetBlizzUIFlag)
end

if ContainerFrameCombinedBags then
    ContainerFrameCombinedBags:HookScript("OnHide", ResetBlizzUIFlag)
end