local addonName, AM = ...

function AM:GetCharacterItemCounts(charData, itemID)
    if not charData or not itemID then return 0, 0, 0, 0, 0, 0 end
    local inBags = (charData.bags and charData.bags[itemID] or 0)
    local inProf = (charData.profession and charData.profession[itemID] or 0) + (charData.bankProfession and charData.bankProfession[itemID] or 0)
    local inQuiv = (charData.quiver and charData.quiver[itemID] or 0) + (charData.bankQuiver and charData.bankQuiver[itemID] or 0)
    local inBank = (charData.bank and charData.bank[itemID] or 0)
    local inMail = (charData.mail and charData.mail[itemID] or 0)
    local inAuc = 0
    if charData.auctions then
        for _, auc in ipairs(charData.auctions) do
            if auc.itemID == itemID and auc.status ~= 1 then
                inAuc = inAuc + (auc.count or 1)
            end
        end
    end
    local total = inBags + inProf + inQuiv + inBank + inMail + inAuc
    return total, inBags, inBank, inProf, inQuiv, inMail, inAuc
end

function AM:GetItemProfessionUsages(itemID)
    if not itemID or not AM.DB then return {} end

    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    if not AltManagerDB or not AltManagerDB[ruleset] or not AltManagerDB[ruleset][faction] then
        return {}
    end

    local usages = {}

    for charName, charData in pairs(AltManagerDB[ruleset][faction]) do
        if type(charData) == "table" and not charData.isIgnored and type(charData.professions) == "table" then
            local profStrings = {}
            local totalMatchedRecipes = 0

            for _, prof in ipairs(charData.professions) do
                if type(prof) == "table" and prof.name and prof.name ~= "" and type(prof.recipes) == "table" then
                    local recipeCount = 0
                    for _, recipe in ipairs(prof.recipes) do
                        if type(recipe) == "table" and type(recipe.reagents) == "table" then
                            local usesItem = false
                            for _, reagent in ipairs(recipe.reagents) do
                                if type(reagent) == "table" then
                                    local rID = reagent.itemID
                                    if not rID and reagent.link and type(reagent.link) == "string" then
                                        rID = tonumber(string.match(reagent.link, "item:(%d+)"))
                                    end
                                    if rID == itemID then
                                        usesItem = true
                                        break
                                    end
                                end
                            end
                            if usesItem then
                                recipeCount = recipeCount + 1
                            end
                        end
                    end

                    if recipeCount > 0 then
                        totalMatchedRecipes = totalMatchedRecipes + recipeCount
                        local label = (recipeCount == 1) and "1 recipe" or (recipeCount .. " recipes")
                        table.insert(profStrings, string.format("%s (%s)", prof.name, label))
                    end
                end
            end

            if #profStrings > 0 then
                table.insert(usages, {
                    name = charName,
                    class = charData.class,
                    totalRecipes = totalMatchedRecipes,
                    detailStr = table.concat(profStrings, ", ")
                })
            end
        end
    end

    table.sort(usages, function(a, b)
        if a.totalRecipes ~= b.totalRecipes then
            return a.totalRecipes > b.totalRecipes
        end
        return a.name < b.name
    end)

    return usages
end

local function AddItemDataToTooltip(tooltip, itemID)
    if not tooltip or not itemID then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if tooltip.AM_InjectedItem == itemID then return end
    
    if not AM.DB then return end
    
    local ruleset = AM.DB:GetRuleset()
    local faction = AM.DB:GetFaction()
    
    if not AltManagerDB or not AltManagerDB[ruleset] or not AltManagerDB[ruleset][faction] then return end
    
    local rows = {}
    local grandTotal = 0
    
    for charName, charData in pairs(AltManagerDB[ruleset][faction]) do
        if type(charData) == "table" and not charData.isIgnored then
            local total, inBags, inBank, inProf, inQuiv, inMail, inAuc = AM:GetCharacterItemCounts(charData, itemID)
            if total > 0 then
                grandTotal = grandTotal + total
                local details = {}
                if inBags > 0 then table.insert(details, "Bags: " .. inBags) end
                if inBank > 0 then table.insert(details, "Bank: " .. inBank) end
                if inProf > 0 then table.insert(details, "Prof: " .. inProf) end
                if inQuiv > 0 then table.insert(details, "Quiver: " .. inQuiv) end
                if inMail > 0 then table.insert(details, "Mail: " .. inMail) end
                if inAuc > 0 then table.insert(details, "AH: " .. inAuc) end
                
                table.insert(rows, {
                    name = charName,
                    class = charData.class,
                    total = total,
                    detailStr = table.concat(details, ", ")
                })
            end
        end
    end
    
    local profUsages = AM:GetItemProfessionUsages(itemID)
    
    if #rows == 0 and #profUsages == 0 then
        return
    end
    
    if #rows > 0 then
        table.sort(rows, function(a, b)
            if a.total ~= b.total then return a.total > b.total end
            return a.name < b.name
        end)
        
        tooltip:AddLine(" ")
        if #rows > 1 then
            tooltip:AddDoubleLine("AltManager:", "Total: " .. grandTotal, 0.2, 0.8, 0.8, 1, 0.82, 0)
        else
            tooltip:AddLine("AltManager:", 0.2, 0.8, 0.8)
        end
        
        for _, r in ipairs(rows) do
            local cr, cg, cb = 0.5, 0.8, 0.2
            local classColor = r.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[r.class]
            if classColor then
                cr, cg, cb = classColor.r, classColor.g, classColor.b
            end
            tooltip:AddDoubleLine(r.name, r.detailStr, cr, cg, cb, 1, 1, 1)
        end
    end
    
    if #profUsages > 0 then
        tooltip:AddLine(" ")
        tooltip:AddLine("Used in Professions:", 0.2, 0.8, 0.8)
        
        for _, u in ipairs(profUsages) do
            local cr, cg, cb = 0.5, 0.8, 0.2
            local classColor = u.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[u.class]
            if classColor then
                cr, cg, cb = classColor.r, classColor.g, classColor.b
            end
            tooltip:AddDoubleLine(u.name, u.detailStr, cr, cg, cb, 1, 0.82, 0)
        end
    end
    
    tooltip.AM_InjectedItem = itemID
end

local function ClearTooltipFlag(tooltip)
    if tooltip then
        tooltip.AM_InjectedItem = nil
    end
end

if GameTooltip then GameTooltip:HookScript("OnTooltipCleared", ClearTooltipFlag) end
if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipCleared", ClearTooltipFlag) end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if data and data.id and not (AM and AM.IsSecret and AM:IsSecret(data.id)) then
            AddItemDataToTooltip(tooltip, data.id)
        end
    end)
else
    -- Fallback for environments without TooltipDataProcessor
    local function OnTooltipSetItem(tooltip)
        local _, link = tooltip:GetItem()
        if link and not (AM and AM.IsSecret and AM:IsSecret(link)) then
            local itemID = tonumber(string.match(link, "item:(%d+)"))
            if itemID then
                AddItemDataToTooltip(tooltip, itemID)
            end
        end
    end
    if GameTooltip then GameTooltip:HookScript("OnTooltipSetItem", OnTooltipSetItem) end
    if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", OnTooltipSetItem) end
end

