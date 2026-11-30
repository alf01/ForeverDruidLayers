local _, addon = ...

local owner, db, condition, stanceChecked, pagedBase
local storage = {}
local pageOffsets = {}
local stanceCVar = "GamepadStanceBarOverride"

addon.barNames = { "rightBar", "leftBar", "bottomBar" }
local sides = { "Right", "Right", "Right" }
local baseStarts = { 21, 13, 29 }
local separateProwl = true
addon.faceIndices = { 4, 3, 1, 2 } -- A, B, X, Y on each native right-hand cross.

function addon.Configure(layout, prowl)
    separateProwl = prowl ~= false
    if layout == "rt_lt" or layout == "rt_both" then
        addon.barNames[2], sides[2], baseStarts[2] = "rightBar", "Left", 17
        if layout == "rt_lt" then
            addon.barNames[3], baseStarts[3] = "leftBar", 13
        end
    end
end

function addon.Group(unit, row)
    local bar = unit.actionBars[addon.barNames[row]]
    return bar and bar[sides[row]]
end

local formBanks = { [768] = "cat", [5487] = "bear", [9634] = "bear", [24858] = "moonkin" }

local function buildCondition()
    local clauses = {}
    for index = 1, GetNumShapeshiftForms() do
        local _, _, _, spell = GetShapeshiftFormInfo(index)
        local bank = formBanks[spell]
        if bank == "cat" and separateProwl then
            clauses[#clauses + 1] = ("[form:%d,stealth] prowl"):format(index)
        end
        if bank and storage[bank] then clauses[#clauses + 1] = ("[form:%d] %s"):format(index, bank) end
    end
    clauses[#clauses + 1] = "base"
    return table.concat(clauses, "; ")
end

local function pageAnchor(unit)
    local top = unit.actionBars.topBar
    return top and top.Left and top.Left.ActionButton1
end

-- The unmodified top D-pad carries the native page even after a form has
-- remapped our target buttons, and it can be read from the restricted handler.
local resolveSlot = [[
    local bank, position, pageRef = ...
    local slot = self:GetAttribute(bank..position)
    if slot and bank == "base" and self:GetAttribute("fdl-paged-base") then
        local anchor = self:GetFrameRef(pageRef)
        local id = anchor and anchor:GetID()
        if id then slot = slot + (self:GetAttribute("fdl-offset-"..id) or 0) end
    end
    return slot
]]

-- This state driver runs on our own frame. Native buttons resolve their action
-- from GetID(); their OnAttributeChanged updates the cached action and art.
local switchSlots = [[
    local bank = newstate or SecureCmdOptionParse(self:GetAttribute("fdl-condition"))
    for i = 1, 12 do
        local target = self:GetFrameRef("%s"..i)
        local slot = self:RunAttribute("fdl-slot", bank, i, "%s")
        if slot and target and target:GetID() ~= slot then
            target:SetID(slot)
            target:SetAttribute("fdl-refresh", not target:GetAttribute("fdl-refresh"))
        end
    end
]]

local switchBank = switchSlots:format("circle", "hudPage")
local switchEditorBank = switchSlots:format("editor", "editorPage")
local editorButtons, editorAnchor = {}

function addon.RefreshScreenSlots(isHud, unit)
    if isHud then
        owner:Execute(switchBank)
        return
    end
    local anchor = pageAnchor(unit)
    if not anchor then return end
    if editorAnchor ~= anchor then
        owner:SetFrameRef("editorPage", anchor)
        editorAnchor = anchor
    end
    for row = 1, 3 do
        for face, index in ipairs(addon.faceIndices) do
            local position = (row - 1) * 4 + face
            local button = addon.Group(unit, row)["ActionButton" .. index]
            if editorButtons[position] ~= button then
                owner:SetFrameRef("editor" .. position, button)
                editorButtons[position] = button
            end
        end
    end
    owner:Execute(switchEditorBank)
end

function addon.CurrentBank()
    return condition and storage[SecureCmdOptionParse(condition)]
end

function addon.PageOffset(unit, bank)
    if not pagedBase or bank ~= storage.base then return 0 end
    return pageOffsets[unit:GetCurrentPage()] or 0
end

function addon.LayoutReady()
    return stanceChecked and tonumber(C_CVar.GetCVar(stanceCVar)) == Enum.GamepadStanceBarOverride.None
end

-- Reuse the eight native stance actions where the reserve page was empty.
-- Persist the chosen slots so clearing an action stays an ordinary edit.
function addon.LearnStance()
    if not condition or db.bearExtraGroup or InCombatLockdown()
        or not addon.LayoutReady() or not C_ActionBar.HasBonusActionBar() then return end
    local bank = SecureCmdOptionParse(condition)
    if bank ~= "cat" and bank ~= "bear" and bank ~= "prowl" then return end
    local first = C_GamepadUI.GetFirstGamepadActionBarStorageSlotIndexForActiveStance()
    if not addon.ValidStanceSlot(first) or not addon.ValidStanceSlot(first + 7) then return end
    addon.RememberStance(db, bank == "prowl" and "cat" or bank, first)
    if bank == "prowl" or db.nativeSlots[bank] then return end
    local selected = {}
    for position = 1, 8 do
        local face = addon.faceIndices[(position - 1) % 4 + 1]
        local source = first + face - 1
        if position <= 4 then source = source + 4 end
        if not C_ActionBar.HasAction(storage[bank][position]) and C_ActionBar.HasAction(source) then
            selected[position] = source
            storage[bank][position] = source
            owner:SetAttribute(bank .. position, source)
        end
    end
    db.nativeSlots[bank] = selected
end

function addon.RefreshForms()
    if not owner or InCombatLockdown() then return end
    local locked = Settings.GetValue("lockActionBars") and true or false
    if owner:GetAttribute("fdl-locked") ~= locked then owner:SetAttribute("fdl-locked", locked) end
    local updated = buildCondition()
    if condition ~= updated then
        condition = updated
        owner:SetAttribute("fdl-condition", updated)
        RegisterStateDriver(owner, "fdlform", updated)
    end
end

-- The native option replaces an entire eight-button bar. Manage it only
-- while this druid uses the layout and preserve a subsequent manual change.
function addon.RestoreStance()
    local saved = db or ForeverDruidLayersDB
    if not saved then return end
    local previous = saved.previousStance
    if previous and tonumber(C_CVar.GetCVar(stanceCVar)) == Enum.GamepadStanceBarOverride.None then
        C_CVar.SetCVar(stanceCVar, previous)
    end
    saved.previousStance = nil
    stanceChecked = nil
end

local function useIndependentGroups()
    if stanceChecked then return end
    local previous = C_CVar.GetCVar(stanceCVar)
    local none = Enum.GamepadStanceBarOverride.None
    if not tonumber(previous) then return end
    if tonumber(previous) ~= none then
        db.previousStance = previous
        C_CVar.SetCVar(stanceCVar, none)
    end
    stanceChecked = tonumber(C_CVar.GetCVar(stanceCVar)) == none
end

function addon.Initialize()
    if owner or InCombatLockdown() or not addon.PrepareStorage
        or not GamepadActionBarBindingUtil or not C_GamePad.IsEnabled() then return end
    local hud = GamepadMainActionBarFrame
    if not hud or not hud.PageUnit or not hud.PageUnit.actionBars then return end
    local anchor = pageAnchor(hud.PageUnit)
    if not anchor then return end
    local targets = {}
    for row = 1, 3 do
        local group = addon.Group(hud.PageUnit, row)
        for _, index in ipairs(addon.faceIndices) do
            local button = group and group["ActionButton" .. index]
            if not button or not button.UpdateWithStorageId then return end
            targets[#targets + 1] = button
        end
    end
    if type(ForeverDruidLayersDB) ~= "table" then ForeverDruidLayersDB = {} end
    db = ForeverDruidLayersDB
    local slots, hasPagedBase = addon.PrepareStorage(db, baseStarts)
    if not slots then return end
    storage = slots
    pagedBase = hasPagedBase

    useIndependentGroups()
    if not addon.LayoutReady() then return end
    owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    owner:SetAttribute("fdl-slot", resolveSlot)
    if pagedBase then
        local getSlot = GamepadActionBarBindingUtil.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID
        local first = getSlot(1, 1)
        owner:SetAttribute("fdl-paged-base", true)
        owner:SetFrameRef("hudPage", anchor)
        for page = 2, 3 do
            local id = getSlot(page, 1)
            pageOffsets[page] = id - first
            owner:SetAttribute("fdl-offset-"..id, pageOffsets[page])
        end
    end
    for i, target in ipairs(targets) do
        owner:SetFrameRef("circle" .. i, target)
        for bank, slots in pairs(storage) do owner:SetAttribute(bank .. i, slots[i]) end
        -- Native paging can reset IDs between state-driver updates. Resolve
        -- the current form once more before Blizzard processes a physical down.
        local beforeClick = ([[
            -- A trigger may also emulate the keyboard focus-cast modifier.
            -- The secure dispatcher silently returns for a missing focus.
            local checkFocus = not (IsModifiedClick("FOCUSCAST") and not UnitExists("focus"))
            if self:GetAttribute("checkfocuscast") ~= checkFocus then
                self:SetAttribute("checkfocuscast", checkFocus)
            end
            if down then
                control:SetAttribute("fdl-no-focus", not checkFocus)
                local bank = SecureCmdOptionParse(control:GetAttribute("fdl-condition"))
                local slot = control:RunAttribute("fdl-slot", bank, %d, "hudPage")
                if slot and self:GetID() ~= slot then
                    self:SetID(slot)
                    self:SetAttribute("fdl-refresh", not self:GetAttribute("fdl-refresh"))
                end
                -- The stock locked-bar handler skips this down as a pickup
                -- gesture. Let its matching up activate an ordinary action.
                local onDown = self:GetAttribute("pressAndHoldAction") or
                    not (control:GetAttribute("fdl-locked") and IsModifiedClick("PICKUPACTION"))
                if self:GetAttribute("useOnKeyDown") ~= onDown then
                    self:SetAttribute("useOnKeyDown", onDown)
                end
            end
            control:SetAttribute("fdl-sequence", (control:GetAttribute("fdl-sequence") or 0) + 1)
            control:SetAttribute("fdl-last-slot", self:GetID())
            control:SetAttribute("fdl-last-edge", down and "down" or "up")
        ]]):format(i)
        SecureHandlerWrapScript(target, "PreClick", owner, beforeClick)
    end
    owner:SetAttribute("_onstate-fdlform", switchBank)
    addon.RefreshForms()
    SLASH_FOREVERDRUIDCHECK1 = "/fdlcheck"
    local trace = CreateFrame("Frame")
    local generation = 0
    SlashCmdList.FOREVERDRUIDCHECK = function()
        generation = generation + 1
        local current = generation
        local observations = {}
        trace:SetScript("OnEvent", function(_, event, a, b, spellID)
            if #observations >= 8 then return end
            if event == "UI_ERROR_MESSAGE" then
                if type(b) == "string" and not (issecretvalue and issecretvalue(b)) then
                    observations[#observations + 1] = b
                end
            elseif not (issecretvalue and issecretvalue(spellID)) and type(spellID) == "number" then
                observations[#observations + 1] = event:gsub("UNIT_SPELLCAST_", "") .. " " .. spellID
            end
        end)
        trace:RegisterEvent("UI_ERROR_MESSAGE")
        for _, event in ipairs({"UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
            "UNIT_SPELLCAST_INTERRUPTED"}) do trace:RegisterUnitEvent(event, "player") end
        local before = owner:GetAttribute("fdl-sequence") or 0
        print("FDL: Press and release one button combination within 8 seconds.")
        C_Timer.After(8, function()
            if current ~= generation then return end
            trace:UnregisterAllEvents()
            trace:SetScript("OnEvent", nil)
            local edges = (owner:GetAttribute("fdl-sequence") or 0) - before
            if edges == 0 then print("FDL: The stock button received no input.") return end
            local slot = owner:GetAttribute("fdl-last-slot")
            local kind, id = GetActionInfo(slot)
            local action = "?"
            if not (issecretvalue and (issecretvalue(kind) or issecretvalue(id))) then
                action = (kind == "spell" and C_Spell.GetSpellName(id)) or kind or "empty"
            end
            print(("FDL: Input events: %d. Last event: %s. Slot %d, %s."):format(
                edges, owner:GetAttribute("fdl-last-edge"), slot, action))
            if owner:GetAttribute("fdl-no-focus") then print("FDL: The combination targeted an empty focus.") end
            print("FDL: 8-second result: " .. (#observations > 0 and table.concat(observations, ", ") or "no spell events or errors"))
        end)
    end
end
