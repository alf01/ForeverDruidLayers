local _, addon = ...

-- Groups are the native page-unit indexes of their first button.
local LT, RT, BOTH = 13, 21, 29
local legacyPages = {
    cat = { 2, RT, LT, BOTH },
    bear = { 3, RT, LT, BOTH },
    prowl = { 2, 17, 9, 25 },
    moonkin = { 3, 17, 9, 25 },
}
local upgradeFailed, extrasUpgradeFailed, reloadNotice

local function groupSlots(slots, page, group)
    for _, face in ipairs(addon.faceIndices) do
        local slot = GamepadActionBarBindingUtil.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID(
            page, group + face - 1)
        if not slot or not C_GamepadUI.IsValidGamepadActionStorageSlotIndex(slot) then return false end
        slots[#slots + 1] = slot
    end
    return true
end

local function pageSlots(page, first, second, third)
    local slots = {}
    if groupSlots(slots, page, first) and groupSlots(slots, page, second) and groupSlots(slots, page, third) then
        return slots
    end
end

function addon.ValidStanceSlot(slot)
    return type(slot) == "number" and slot % 1 == 0
        and slot >= C_GamepadUI.GetFirstGamepadActionStorageSlotIndex() + 84
        and C_GamepadUI.IsValidGamepadActionStorageSlotIndex(slot)
end

local function stanceOffset(position)
    local offset = addon.faceIndices[(position - 1) % 4 + 1] - 1
    return position <= 4 and offset + 4 or offset
end

local function stanceStart(db, bank)
    local saved = db.nativeSlots[bank]
    local first = db.stanceStarts[bank]
    for position = 1, 8 do
        local slot = type(saved) == "table" and saved[position]
        if addon.ValidStanceSlot(slot) then
            local observed = slot - stanceOffset(position)
            if first and first ~= observed then return end
            first = observed
        end
    end
    if not addon.ValidStanceSlot(first) or not addon.ValidStanceSlot(first + 7) then return end
    return first
end

function addon.RememberStance(db, bank, first)
    if bank ~= "cat" and bank ~= "bear" then return end
    if not stanceStart(db, bank) then db.stanceStarts[bank] = first end
    if not reloadNotice and not upgradeFailed and not db.bearExtraGroup
        and stanceStart(db, "cat") and stanceStart(db, "bear") then
        reloadNotice = true
        print("FDL: Found the stock Cat and Bear bars. Use /reload to apply the two independent pages.")
    end
end

-- Out-of-combat action editing, using the same cursor operations as the native editor.
-- Each step moves into an empty slot. An occupied pair is swapped via an empty slot.
local function transfer(source, target)
    if GetCursorInfo() or not C_ActionBar.HasAction(source) or C_ActionBar.HasAction(target) then
        return false, true
    end
    pcall(PickupAction, source)
    if GetCursorInfo() and not C_ActionBar.HasAction(source) then
        pcall(PlaceAction, target)
        if not GetCursorInfo() and C_ActionBar.HasAction(target) then return true end
        if GetCursorInfo() and not C_ActionBar.HasAction(target) then
            pcall(PlaceAction, source)
        end
    end
    return false, not GetCursorInfo() and C_ActionBar.HasAction(source) and not C_ActionBar.HasAction(target)
end

local function transferPlan(groups)
    local steps, occupied, scratch = {}, {}
    local function filled(slot)
        if occupied[slot] == nil then occupied[slot] = C_ActionBar.HasAction(slot) == true end
        return occupied[slot]
    end
    local function move(source, target)
        steps[#steps + 1] = { source, target }
        occupied[source], occupied[target] = false, true
    end
    local function swap(a, b)
        if a == b then return true end
        local hasA, hasB = filled(a), filled(b)
        if hasA and hasB then
            if not scratch then
                -- Leave page 1 alone and exclude slots already in the plan.
                local first = C_GamepadUI.GetFirstGamepadActionStorageSlotIndex() + 28
                for slot = first, first + 55 do
                    if occupied[slot] == nil and C_GamepadUI.IsValidGamepadActionStorageSlotIndex(slot)
                        and not C_ActionBar.HasAction(slot) then
                        scratch = slot
                        break
                    end
                end
            end
            if not scratch then return false end
            move(a, scratch)
            move(b, a)
            move(scratch, b)
        elseif hasA then
            move(a, b)
        elseif hasB then
            move(b, a)
        end
        return true
    end

    for _, group in ipairs(groups) do
        for _, slot in ipairs(group) do filled(slot) end
    end
    return filled, swap, steps
end

local function applyPlan(db, steps)
    for i, step in ipairs(steps) do
        local success, intact = transfer(unpack(step))
        if not success then
            for j = i - 1, 1, -1 do
                if not intact then break end
                local source, target = unpack(steps[j])
                intact = transfer(target, source)
            end
            if not intact then db.storageRecoveryRequired = true end
            return false
        end
    end
    return true
end

local function migration(db, slots, cat, bear, prowl)
    local lt, rt = {}, {}
    if not groupSlots(lt, 2, LT) or not groupSlots(rt, 2, RT) then return end
    local filled, swap, steps = transferPlan({ slots.cat, slots.bear, slots.prowl, cat, bear, prowl, lt, rt })
    for _, form in ipairs({ { slots.cat, cat }, { slots.bear, bear } }) do
        for i = 1, 8 do
            if filled(form[1][i]) and not swap(form[1][i], form[2][i]) then return end
        end
    end
    local function count(group)
        local total = 0
        for _, slot in ipairs(group) do
            if filled(slot) then total = total + 1 end
        end
        return total
    end
    local useLT = count(lt) <= count(rt)
    local extra = useLT and lt or rt
    for i = 1, 4 do
        if not swap(slots.bear[8 + i], extra[i]) then return end
    end
    for i = 1, 12 do
        if not swap(slots.prowl[i], prowl[i]) then return end
    end

    if applyPlan(db, steps) then return useLT and LT or RT end
end

local function savedExtraSlots(saved, candidates)
    if type(saved) ~= "table" then return end
    local available = {}
    for _, slot in ipairs(candidates) do available[slot] = true end
    for i = 1, 8 do
        local slot = saved[i]
        if not available[slot] then return end
        available[slot] = nil
    end
    return saved
end

local function moveExtrasToPageThree(db, cat, bear, candidates)
    local sources = {}
    for i = 1, 4 do
        sources[i], sources[4 + i] = cat[8 + i], bear[8 + i]
    end
    -- Reserve the actual destinations, leaving the other slots available as scratch.
    local targets = {}
    for _, occupied in ipairs({ false, true }) do
        for _, slot in ipairs(candidates) do
            if #targets < 8 and (C_ActionBar.HasAction(slot) == true) == occupied then
                targets[#targets + 1] = slot
            end
        end
    end
    if #targets ~= 8 then return end
    local _, swap, steps = transferPlan({ sources, targets })
    for i, source in ipairs(sources) do
        if not swap(source, targets[i]) then return end
    end
    if applyPlan(db, steps) then return targets end
end

local function reportMigrationFailure(db)
    if db.storageRecoveryRequired then
        print("FDL: The move stopped before all actions could be restored. Check your action slots and cursor.")
    else
        print("FDL: The move failed. The previous layout is active.")
    end
end

function addon.PrepareStorage(db, baseStarts)
    if db.storageRecoveryRequired then return end
    if type(db.nativeSlots) ~= "table" then db.nativeSlots = {} end
    if type(db.stanceStarts) ~= "table" then db.stanceStarts = {} end
    local slots = { base = pageSlots(1, unpack(baseStarts)) }
    if not slots.base then return end
    for bank, page in pairs(legacyPages) do
        slots[bank] = pageSlots(unpack(page))
        if not slots[bank] then return end
        local saved = db.nativeSlots[bank]
        if type(saved) == "table" then
            for position = 1, 8 do
                if addon.ValidStanceSlot(saved[position]) then slots[bank][position] = saved[position] end
            end
        end
    end
    local catStart, bearStart = stanceStart(db, "cat"), stanceStart(db, "bear")
    if not catStart or not bearStart or math.abs(catStart - bearStart) < 8 or upgradeFailed then return slots end
    local cat, bear = {}, {}
    for i = 1, 8 do
        cat[i], bear[i] = catStart + stanceOffset(i), bearStart + stanceOffset(i)
    end
    local prowl = pageSlots(3, RT, LT, BOTH)
    if not prowl or not groupSlots(cat, 2, BOTH) then return slots end
    local extra = db.bearExtraGroup
    if extra ~= LT and extra ~= RT then
        -- Allow startup to retry once the player puts down whatever was on the cursor.
        if GetCursorInfo() then return end
        extra = migration(db, slots, cat, bear, prowl)
        if not extra then
            upgradeFailed = true
            reportMigrationFailure(db)
            if db.storageRecoveryRequired then return end
            return slots
        end
        db.stanceStarts.cat, db.stanceStarts.bear = catStart, bearStart
        db.bearExtraGroup = extra
    end
    if not groupSlots(bear, 2, extra) then return end
    slots.cat, slots.bear, slots.prowl, slots.moonkin = cat, bear, prowl, nil
    if extrasUpgradeFailed then return slots end

    local candidates = {}
    for _, group in ipairs({ 9, 17, 25, 1 }) do
        if not groupSlots(candidates, 3, group) then return slots end
    end
    local extras = savedExtraSlots(db.formExtraSlots, candidates)
    if not extras then
        if db.formExtraSlots ~= nil then
            extrasUpgradeFailed = true
            print("FDL: The saved form slots are invalid. Form bar switching is paused.")
            db.storageRecoveryRequired = true
            return
        end
        if GetCursorInfo() then return end
        extras = moveExtrasToPageThree(db, cat, bear, candidates)
        if not extras then
            extrasUpgradeFailed = true
            reportMigrationFailure(db)
            if db.storageRecoveryRequired then return end
            return slots
        end
        db.formExtraSlots = extras
    end
    for i = 1, 4 do
        cat[8 + i], bear[8 + i] = extras[i], extras[4 + i]
    end
    return slots, true
end
