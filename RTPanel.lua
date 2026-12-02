local _, addon = ...

local panels = {}
local panelsBySourceGroup = {}
local panelCount = 0
addon.perfSections = addon.perfSections or {}
local axes = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
local styles = {
    Left = { size = 32, grow = 8, x = 34, y = 17, spreadX = 10, spreadY = 6, stockPushX = -17 },
    Right = { size = 30, grow = 8, x = 30, y = 18, spreadX = 8, spreadY = 5, stockPushX = 15, round = true },
}
local groupAxes = {
    leftBar = { -1, 0 }, rightBar = { 1, 0 }, topBar = { 0, 1 }, bottomBar = { 0, -1 },
}
local focusSpeed = 1.3
local circleMask = [[Interface\CharacterFrame\TempPortraitAlphaMask]]

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function actionSlot(source, knownSlot)
    local slot = source:GetID()
    if not secret(slot) and type(slot) == "number"
        and (slot == knownSlot or C_GamepadUI.IsValidGamepadActionStorageSlotIndex(slot)) then
        return slot, slot
    end
    return nil, not secret(slot) and slot or nil
end

local function editableSlot(button)
    if not InCombatLockdown() and button.visible and button:IsVisible() and button.source:IsVisible() then
        -- The form or page may have changed since the previous render.
        return actionSlot(button.source)
    end
end

local function pickupAction(button)
    local slot = editableSlot(button)
    if slot and (not Settings.GetValue("lockActionBars") or IsModifiedClick("PICKUPACTION")) then
        PickupAction(slot, IsAnyIconSelectorPopupFrameShown())
    end
end

local function receiveAction(button)
    local slot = editableSlot(button)
    if slot then
        local cursorType = GetCursorInfo()
        if not secret(cursorType) and cursorType then PlaceAction(slot) end
    end
end

local function atlasLayer(parent, layer, level, atlas, outset)
    local region = parent:CreateTexture(nil, layer, nil, level)
    region:SetAtlas(atlas)
    region:SetPoint("TOPLEFT", -outset, outset)
    region:SetPoint("BOTTOMRIGHT", outset, -outset)
    return region
end

-- The native masks cut off everything outside their own edge. Without that
-- mode a sliver of the icon shows around the frame.
local maskClip = "CLAMPTOBLACKADDITIVE"
local function addIconMask(art, icon, atlas)
    local mask = art:CreateMaskTexture()
    if not pcall(mask.SetAtlas, mask, atlas, false, nil, nil, maskClip, maskClip) then mask:SetAtlas(atlas) end
    mask:SetPoint("TOPLEFT", 3, -3)
    mask:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:AddMaskTexture(mask)
    return mask
end

local function mirrorAtlas(region, source, alpha, useAtlasSize)
    local atlas = source and source:GetAtlas()
    if secret(atlas) or not atlas then
        if region:IsShown() then region:Hide() end
        return
    end
    if region:GetAtlas() ~= atlas then region:SetAtlas(atlas, useAtlasSize) end
    local shown = source:IsShown()
    if region:IsShown() ~= shown then region:SetShown(shown) end
    alpha = alpha or source:GetAlpha()
    if secret(alpha) then
        region:SetAlpha(alpha)
        region.mirroredAlpha = nil
    elseif region.mirroredAlpha ~= alpha then
        region:SetAlpha(alpha)
        region.mirroredAlpha = alpha
    end
end

local function updateCooldown(button, slot)
    local cooldown = button.cooldown
    if not slot then
        cooldown:Clear()
    elseif cooldown.SetCooldownFromDurationObject and C_ActionBar.GetActionCooldownDuration then
        cooldown:SetCooldownFromDurationObject(C_ActionBar.GetActionCooldownDuration(slot))
    else
        local info = C_ActionBar.GetActionCooldown(slot)
        if info and not secret(info) and not secret(info.isActive) and info.isActive
            and not secret(info.startTime) and not secret(info.duration) and not secret(info.modRate) then
            cooldown:SetCooldown(info.startTime, info.duration, info.modRate)
        else
            cooldown:Clear()
        end
    end
end

local function refreshAction(button, slot, refreshDetails)
    local texture = slot and C_ActionBar.GetActionTexture(slot)
    if secret(texture) then texture = nil end
    if button.actionTexture ~= texture then
        button.icon:SetTexture(texture or nil)
        button.actionTexture = texture
    elseif not refreshDetails then
        return
    end
    local count = texture and C_ActionBar.GetActionDisplayCount(slot)
    button.count:SetText(not secret(count) and count or "")
    local usable = texture and C_ActionBar.IsUsableAction(slot)
    button.icon:SetDesaturated(not secret(usable) and usable == false)
    button.slot = slot
end

local actionEvents
local actionRevision, cooldownRevision, stateRevision = 0, 0, 0
-- These change what a native button shows without changing its action.
local stateEvents = {}
for _, event in ipairs({ "ACTIONBAR_UPDATE_STATE", "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT",
    "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL", "PLAYER_TARGET_CHANGED", "PLAYER_SOFT_INTERACT_CHANGED",
    "PLAYER_SOFT_ENEMY_CHANGED", "RAID_TARGET_UPDATE", "PET_ORDER_MOVE_TO_PENDING_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED", "LOOT_CLOSED", "PLAYER_ENTERING_WORLD" }) do
    stateEvents[event] = true
end
local function watchActions()
    if actionEvents then return end
    actionEvents = CreateFrame("Frame")
    for _, event in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES",
        "ACTION_USABLE_CHANGED", "SPELL_UPDATE_ICON", "UPDATE_MACROS", "BAG_UPDATE_DELAYED" }) do
        actionEvents:RegisterEvent(event)
    end
    for event in pairs(stateEvents) do actionEvents:RegisterEvent(event) end
    addon.perfSections[#addon.perfSections + 1] = { "events", actionEvents, "OnEvent" }
    actionEvents:SetScript("OnEvent", function(_, event)
        if stateEvents[event] then
            stateRevision = stateRevision + 1
            return
        end
        if event ~= "ACTIONBAR_UPDATE_COOLDOWN" then actionRevision = actionRevision + 1 end
        if event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES" or event == "ACTIONBAR_SLOT_CHANGED" then
            cooldownRevision = cooldownRevision + 1
        end
    end)
end

local function createButton(parent, owner, source, side, index, special)
    local style = styles[side]
    local axisX, axisY = unpack(axes[index])
    local button = CreateFrame("Button", nil, parent, not special and "SecureActionButtonTemplate" or nil)
    button:SetSize(style.size, style.size)
    button:SetPoint("CENTER", parent, "CENTER", axisX * style.x, axisY * style.y)
    button:EnableMouse(not special)
    if not special then
        button:SetAttribute("useOnKeyDown", false)
        button:SetAttribute("fdl-face", index)
        button:RegisterForClicks("LeftButtonUp")
        button:RegisterForDrag("LeftButton", "RightButton")
        button:SetScript("OnDragStart", pickupAction)
        button:SetScript("OnReceiveDrag", receiveAction)
        owner:SetFrameRef("source"..index, source)
        SecureHandlerWrapScript(button, "PreClick", owner, [[
            local source = control:GetFrameRef("source"..self:GetAttribute("fdl-face"))
            local slot = source:GetID()
            self:SetAttribute("type", source:IsVisible() and slot and slot > 0 and "action" or nil)
            self:SetAttribute("action", slot)
            self:SetAttribute("checkfocuscast", not (IsModifiedClick("FOCUSCAST") and not UnitExists("focus")))
        ]])
    end

    -- Animate the artwork on an unprotected child. The action button and its
    -- hit target stay on the stable group anchor throughout combat.
    local art = CreateFrame("Frame", nil, button)
    art:SetSize(style.size, style.size)
    art:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.art, button.style = art, style
    button.axisX, button.axisY, button.press, button.pressGoal = axisX, axisY, 0, 0
    local shape = style.round and "Circle" or "Square"
    local prefix = "gamepad-actionbar-"..shape:lower().."slot-"
    button.shadow = atlasLayer(art, "BACKGROUND", -2, prefix.."dropshadow", 4)
    button.focusShadow = atlasLayer(art, "BACKGROUND", -1,
        "gamepad-actionbar-focus-bg-"..(style.round and "circ" or "square"), 13)
    button.nativeFocus = source[shape.."ShadowFocus"]
    button.background = art:CreateTexture(nil, "BORDER")
    button.background:SetAllPoints(art)
    local icon = art:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(art)
    local mask = addIconMask(art, icon, shape.."Mask")
    button.icon = icon

    local cooldown = CreateFrame("Cooldown", nil, art, "CooldownFrameTemplate")
    cooldown:SetAllPoints(icon)
    cooldown:SetDrawEdge(false)
    button.cooldown = cooldown
    local foreground = CreateFrame("Frame", nil, art)
    foreground:SetAllPoints()
    foreground:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    button.border = atlasLayer(foreground, "ARTWORK", 0, prefix.."border-normal", 0)
    button.checked = atlasLayer(foreground, "OVERLAY", 0, prefix.."border-selected", 4)
    button.permabound = foreground:CreateTexture(nil, "OVERLAY", nil, 1)
    button.permabound:SetPoint("TOPLEFT", 3, -2)
    button.permabound:SetPoint("BOTTOMRIGHT", -2, 3)
    button.glyph = foreground:CreateTexture(nil, "OVERLAY", nil, 2)
    button.glyph:SetSize(15, 15)
    button.glyph:SetPoint("TOPRIGHT", style.round and 0 or -1, -1)
    local count = foreground:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    count:SetPoint("BOTTOM", art, "BOTTOM", 0, 3)
    button.count = count
    button.highlight = atlasLayer(foreground, "ARTWORK", 1, prefix.."border-pressed", 0)
    local readyFlash = foreground:CreateTexture(nil, "ARTWORK", nil, 1)
    readyFlash:SetAllPoints(icon)
    readyFlash:Hide()
    button.readyFlash = readyFlash
    button.source = source
    if special then
        button.special = true
        button.overlay = art:CreateTexture(nil, "ARTWORK", nil, 1)
        button.overlay:SetAllPoints(icon)
    end
    if style.round then
        cooldown:SetSwipeTexture(circleMask)
    end
    if button.overlay then button.overlay:AddMaskTexture(mask) end
    if not special then
        -- The mouse state of our own button matters only while it is held.
        button:SetScript("OnMouseDown", function(self)
            self.mouseHeld = true
            parent.pressHeld, parent.busy = true, true
        end)
        button:SetScript("OnMouseUp", function(self) self.mouseHeld = false end)
        button:SetScript("OnHide", function(self) self.mouseHeld = false end)
    end
    button:SetScript("OnEnter", function(self)
        if not self.slot or self:GetAlpha() == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetAction(self.slot)
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return button
end

local function approach(value, goal, step)
    if value < goal then return math.min(value + step, goal) end
    return math.max(value - step, goal)
end

local function pressTarget(button)
    return (button.source:GetButtonState() == "PUSHED"
        or button.mouseHeld and button:GetButtonState() == "PUSHED") and 1 or 0
end

local function drawFlash(button)
    local flash = button.source.CooldownFlash
    local flashAlpha = flash and flash:IsShown() and flash:GetAlpha()
    flashAlpha = not secret(flashAlpha) and flashAlpha or 0
    if button.drawnFlash ~= flashAlpha then
        button.drawnFlash = flashAlpha
        button.readyFlash:SetAlpha(flashAlpha)
        button.readyFlash:SetShown(flashAlpha > 0)
    end
    if flashAlpha > 0 and flash.Flipbook then
        button.readyFlash:SetTexture(flash.Flipbook:GetTexture())
        button.readyFlash:SetTexCoord(flash.Flipbook:GetTexCoord())
    end
end

local function drawShadow(button, panel)
    if button.nativeFocus then
        local shown = button.nativeFocus:IsShown()
        if button.drawnShadowShown ~= shown then
            button.drawnShadowShown = shown
            button.focusShadow:SetShown(shown)
            button.shadow:SetShown(not shown)
        end
        if shown then
            local alpha = button.nativeFocus:GetAlpha()
            if secret(alpha) then
                button.focusShadow:SetAlpha(alpha)
                button.drawnShadowAlpha = nil
            elseif button.drawnShadowAlpha ~= alpha then
                button.focusShadow:SetAlpha(alpha)
                button.drawnShadowAlpha = alpha
            end
        end
    elseif panel.focus ~= button.drawnShadowFocus then
        button.drawnShadowFocus = panel.focus
        button.focusShadow:SetAlpha(panel.focus * 0.4)
        button.shadow:SetAlpha(1 - panel.focus)
    end
end

local function drawSelected(button)
    local source = button.source
    local checked = source.GetChecked and source:GetChecked()
    checked = not secret(checked) and checked == true
    local selected = checked or (source.CheckedTexture and source.CheckedTexture:IsShown()) or false
    if button.drawnChecked ~= selected then
        button.drawnChecked = selected
        button.checked:SetShown(selected)
    end
end

-- Press and focus motion only. Returns at once for a settled button.
local function animate(button, panel, ease, elapsed, settled)
    local pressGoal = button.pressGoal
    if button.press ~= pressGoal then
        button.press = approach(button.press, pressGoal, elapsed / (pressGoal == 1 and 0.04 or 0.085))
    end
    local press = button.press
    local moved = ease ~= button.drawnFocus or press ~= button.drawnPress
    if moved and not button.special then button.hitRectDirty = true end
    if press ~= button.drawnPress then
        button.highlight:SetAlpha(press)
        button.highlight:SetShown(press > 0)
    end
    -- The mouse area follows once the group has come to rest.
    local updateHitRect = settled and button.hitRectDirty
    if not moved and not updateHitRect then return end
    button.drawnFocus, button.drawnPress = ease, press
    local style, art = button.style, button.art
    local size = style.size + style.grow * ease - 3 * press
    art:SetSize(size, size)
    local x = (button.axisX * style.spreadX + panel.pushX) * ease
    local y = (button.axisY * style.spreadY + panel.pushY) * ease - 2 * press
    art:SetPoint("CENTER", button, "CENTER", x, y)
    if updateHitRect then
        local inset = (style.size - size) / 2
        button:SetHitRectInsets(inset + x, inset - x, inset - y, inset + y)
        button.hitRectDirty = false
    end
end

local function moveFocusBackdrop(panel, ease)
    local backdrop = panel.focusBackdrop
    if not backdrop or not panel.backdropShown or panel.drawnBackdropFocus == ease then return end
    local style = panel.buttons[1].style
    local size = style.size + style.grow * ease
    backdrop:SetSize(size + 2 * (style.x + style.spreadX * ease) + 44,
        size + 2 * (style.y + style.spreadY * ease) + 36)
    backdrop:SetPoint("CENTER", panel, "CENTER", panel.pushX * ease, panel.pushY * ease)
    panel.drawnBackdropFocus = ease
end

local function updateFocusBackdrop(panel, ease)
    local backdrop = panel.focusBackdrop
    if not backdrop then return end
    local state = panel.focusBackdropSource
    local source = state.texture
    local alpha = source:GetAlpha()
    local replacesStock = panel.hasVisibleButtons or (panel.sibling and panel.sibling.hasVisibleButtons)
    if not secret(alpha) then
        if replacesStock and alpha > 0 then
            state.alpha = alpha
            source:SetAlpha(0)
        elseif not replacesStock and state.alpha then
            if alpha == 0 then source:SetAlpha(state.alpha) end
            state.alpha = nil
        end
    end
    if not panel.hasVisibleButtons or not state.alpha then
        backdrop:Hide()
        panel.backdropShown = false
        return
    end
    mirrorAtlas(backdrop, source, state.alpha)
    panel.backdropShown = true
    moveFocusBackdrop(panel, ease)
end

local function drawObjectCursor(texture)
    local object = UnitIsGameObject("softinteract")
    if secret(object) or not object then return false end
    local inRange = UnitIsInInteractRange("softinteract")
    local loot = UnitHasLootInteraction("softinteract")
    if secret(inRange) or not inRange or secret(loot) or loot then return false end
    if C_PetInfo.IsPetOrderMoveToPending() then return false end
    -- Use the game's cursor renderer for objects such as fishing bobbers.
    local hasCursor = SetUnitCursorTexture(texture, "softinteract", nil, nil, false)
    if secret(hasCursor) or not hasCursor then
        texture:SetTexture([[Interface\Cursor\Interact]])
        texture:SetTexCoord(0, 1, 0, 1)
    end
    return true
end

local function refreshSpecialTexture(texture, source, unit, interactionButton)
    local visible = source and source:IsShown()
    texture:SetShown(not not visible)
    if not visible then return end
    if interactionButton and drawObjectCursor(texture) then return end
    local atlas = source:GetAtlas()
    if not secret(atlas) and atlas and atlas ~= "" then
        texture:SetAtlas(atlas)
    elseif not secret(unit) and type(unit) == "string" and UnitExists(unit) then
        SetPortraitTexture(texture, unit)
    else
        texture:SetTexture(source:GetTexture())
        if source.GetTexCoord then texture:SetTexCoord(source:GetTexCoord()) end
    end
end

local function syncFormActions(frame)
    for _, button in ipairs(frame.buttons) do
        local slot = actionSlot(button.source, button.slot)
        local changed = slot ~= button.slot
        local oldTexture = button.actionTexture
        refreshAction(button, slot, changed)
        if changed or oldTexture ~= button.actionTexture then
            updateCooldown(button, button.actionTexture and slot or nil)
            frame.elapsed = 1
        end
    end
end

-- A group is redrawn from the native buttons when something happens to it.
-- After that it stays responsive for a moment, then falls back to a slow check.
local hotTime, hotInterval, eventInterval = 0.35, 0.1, 0.1
local cooldownInterval, shadowInterval = 0.05, 0.03
local syncCount, motionCount = 0, 0

local function flyoutOpen()
    return GamepadSpellFlyout and GamepadSpellFlyout:IsShown() or false
end

local function currentBar()
    local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    if unit and unit.GetActiveBar then
        return unit:GetActiveBar(), unit.GetCurrentPage and unit:GetCurrentPage()
    end
end

-- One button of a settled group per frame. The four native slots of a group
-- change together, so any one of them gives a page or form change away.
local function probe(frame)
    local index = frame.probeIndex % 4 + 1
    frame.probeIndex = index
    local button = frame.buttons[index]
    local source = button.source
    if frame.special then
        for _, special in ipairs(frame.buttons) do
            if special.visible then
                local alpha = special.source:GetAlpha()
                if not secret(alpha) and alpha > 0 then return true end
            end
        end
    else
        local id = source:GetID()
        if secret(id) then id = nil end
        if id ~= button.sourceID then return true end
        if button.visible then
            local alpha = source:GetAlpha()
            if not secret(alpha) and alpha > 0 then return true end
        end
    end
    local flash = source.CooldownFlash
    if flash and flash:IsShown() then
        local alpha = flash:GetAlpha()
        if not secret(alpha) and alpha > 0 then return true end
    end
    return false
end

local function syncPanel(frame)
    syncCount = syncCount + 1
    local actionsDue = frame.actionElapsed >= 0.5 or frame.actionRevision ~= actionRevision
    local cooldownsDue = frame.cooldownRevision ~= cooldownRevision
    if actionsDue then
        frame.actionElapsed = 0
        frame.actionRevision = actionRevision
    end
    if cooldownsDue then
        frame.cooldownElapsed = 0
        frame.cooldownRevision = cooldownRevision
    end
    frame.elapsed = 0
    frame.stateRevision = stateRevision
    local decorate = actionsDue or frame.hot > 0
    local fallback = false
    for _, button in ipairs(frame.buttons) do
        local source = button.source
        if source.IsPopupOpen and source:IsPopupOpen() then
            fallback = true
            break
        end
    end
    frame.hasVisibleButtons = false
    frame.activeEffects = false
    for _, button in ipairs(frame.buttons) do
        local source = button.source
        local slot
        if not button.special then
            slot, button.sourceID = actionSlot(source, not actionsDue and button.slot)
        end
        local visible = (button.special or slot ~= nil) and not fallback and source:IsShown()
        local shownChanged = button.visible ~= visible
        if button.special then
            refreshSpecialTexture(button.icon, source.SpecialActionIcon, source:GetAttribute("unit"), button.interaction)
            refreshSpecialTexture(button.overlay, source.IconOverlay)
        else
            local slotChanged = button.slot ~= slot or shownChanged
            local oldTexture = button.actionTexture
            refreshAction(button, slot, slotChanged or actionsDue)
            if slotChanged or cooldownsDue or oldTexture ~= button.actionTexture then
                updateCooldown(button, button.actionTexture and slot or nil)
            end
            if slotChanged then frame.hot = hotTime end
        end
        if decorate or shownChanged then
            mirrorAtlas(button.background, source.SlotArt)
            mirrorAtlas(button.permabound, source.PermaboundOverlay)
            local glyph = source.ButtonIcon
            if glyph and glyph:IsShown() and not button.nativeGlyph then
                for _, region in ipairs({ glyph:GetRegions() }) do
                    if region:IsObjectType("Texture") and region:GetAtlas() then
                        button.nativeGlyph = region
                        break
                    end
                end
            end
            mirrorAtlas(button.glyph, glyph and glyph:IsShown() and button.nativeGlyph)
        end
        local alpha = source:GetAlpha()
        if visible and not secret(alpha) and alpha > 0 then
            button.sourceAlpha = alpha
            source:SetAlpha(0)
        elseif not visible and button.sourceAlpha and not secret(alpha) then
            if alpha == 0 then source:SetAlpha(button.sourceAlpha) end
            button.sourceAlpha = nil
        end
        local ownAlpha = visible and (button.sourceAlpha or 1) or 0
        if button:GetAlpha() ~= ownAlpha then button:SetAlpha(ownAlpha) end
        if shownChanged then addon.hudPromptsDirty = true end
        button.visible = visible
        frame.hasVisibleButtons = frame.hasVisibleButtons or visible
        drawFlash(button)
        drawSelected(button)
        if button.drawnFlash > 0 then frame.activeEffects = true end
    end
end

local function updatePanel(frame, elapsed, flyoutShown, activeBar)
    if flyoutShown == nil then flyoutShown, activeBar = flyoutOpen(), currentBar() end
    -- Includes the frames on which the shared handler skipped this group.
    local passed = elapsed + frame.skipped
    frame.skipped = 0
    frame.elapsed = frame.elapsed + passed
    frame.actionElapsed = frame.actionElapsed + passed
    frame.cooldownElapsed = frame.cooldownElapsed + passed
    -- The stealth event, the secure slot change and the new action texture
    -- can arrive on different frames, in either order.
    if frame.formSyncRemaining > 0 then
        frame.formSyncRemaining = frame.formSyncRemaining - elapsed
        syncFormActions(frame)
    end
    -- The controller presses buttons on the active bar only. That bar is
    -- sampled every frame, including a one-frame tap. A button elsewhere can
    -- only be pressed by the mouse, so one of the four is enough per frame.
    local pressing = false
    if not activeBar or frame.bar == activeBar or frame.pressHeld then
        local held = false
        for _, button in ipairs(frame.buttons) do
            local goal = pressTarget(button)
            button.pressGoal = goal
            if button.press ~= goal then pressing = true end
            if goal > 0 or button.press > 0 or button.mouseHeld then held = true end
        end
        frame.pressHeld = held
    else
        local button = frame.buttons[frame.probeIndex % 4 + 1]
        local goal = pressTarget(button)
        button.pressGoal = goal
        if button.press ~= goal then pressing, frame.pressHeld = true, true end
    end
    local focusGoal = frame.bar:GetWidth() > 235 and 1 or 0
    local transition = frame.focusGoal ~= focusGoal or frame.flyoutShown ~= flyoutShown
    if transition then
        frame.focusGoal = focusGoal
        frame.flyoutShown = flyoutShown
        addon.hudPromptsDirty = true
    end
    if transition or pressing then
        frame.hot = hotTime
    elseif frame.hot > 0 then
        frame.hot = frame.hot - elapsed
    end
    local sync = elapsed == 0 or transition
        or frame.elapsed >= (frame.hot > 0 and hotInterval or frame.idleInterval)
        or frame.elapsed >= eventInterval
            and (frame.actionRevision ~= actionRevision or frame.stateRevision ~= stateRevision)
        or probe(frame)
    local moving = pressing or frame.focus ~= focusGoal
    -- The native focus glow fades for a third of a second.
    local shadowsDue = sync or moving
    if not shadowsDue and frame.hot > 0 then
        frame.shadowElapsed = frame.shadowElapsed + elapsed
        shadowsDue = frame.shadowElapsed >= shadowInterval
    end
    if shadowsDue then frame.shadowElapsed = 0 end
    if sync then
        syncPanel(frame)
    else
        if frame.cooldownRevision ~= cooldownRevision and frame.cooldownElapsed >= cooldownInterval then
            frame.cooldownElapsed = 0
            frame.cooldownRevision = cooldownRevision
            for _, button in ipairs(frame.buttons) do
                if button.slot then updateCooldown(button, button.actionTexture and button.slot or nil) end
            end
        end
        if frame.activeEffects then
            frame.activeEffects = false
            for _, button in ipairs(frame.buttons) do
                drawFlash(button)
                if button.drawnFlash > 0 then frame.activeEffects = true end
            end
        end
    end
    if moving or sync then
        motionCount = motionCount + 1
        frame.focus = approach(frame.focus, focusGoal, elapsed * focusSpeed / (focusGoal == 1 and 0.12 or 0.15))
        local ease = frame.focus * frame.focus * (3 - 2 * frame.focus) * frame.focusGrowth
        local settled = frame.focus == focusGoal and not InCombatLockdown()
        for _, button in ipairs(frame.buttons) do
            animate(button, frame, ease, elapsed, settled)
        end
        if sync then updateFocusBackdrop(frame, ease) else moveFocusBackdrop(frame, ease) end
    end
    if shadowsDue then
        for _, button in ipairs(frame.buttons) do drawShadow(button, frame) end
    end
    frame.busy = moving or frame.hot > 0 or frame.pressHeld or frame.activeEffects or frame.formSyncRemaining > 0
end
addon.UpdateHUDPanel = updatePanel

-- One handler for every group on screen. It stops while the HUD is hidden.
local visiblePanels = {}
local dispatcher
local function setPanelVisible(panel, visible)
    local index = panel.visibleIndex
    if visible == (index ~= nil) then return end
    if visible then
        visiblePanels[#visiblePanels + 1] = panel
        panel.visibleIndex = #visiblePanels
    else
        local last = visiblePanels[#visiblePanels]
        visiblePanels[index] = last
        last.visibleIndex = index
        visiblePanels[#visiblePanels] = nil
        panel.visibleIndex = nil
    end
    if not dispatcher then
        dispatcher = CreateFrame("Frame")
        -- Groups at rest away from the active bar take turns, unless the
        -- bar, the page or a flyout changes. Then every group looks at once.
        local turn, lastFlyout, lastBar, lastPage = 0, nil, nil, nil
        dispatcher:SetScript("OnUpdate", function(_, elapsed)
            local flyoutShown, activeBar, page = flyoutOpen(), currentBar()
            local everyone = not activeBar or flyoutShown ~= lastFlyout or activeBar ~= lastBar or page ~= lastPage
            lastFlyout, lastBar, lastPage = flyoutShown, activeBar, page
            turn = (turn + 1) % 3
            for i = #visiblePanels, 1, -1 do
                local current = visiblePanels[i]
                if current then
                    if everyone or current.busy or current.bar == activeBar or i % 3 == turn then
                        updatePanel(current, elapsed, flyoutShown, activeBar)
                    else
                        current.skipped = current.skipped + elapsed
                    end
                end
            end
        end)
        addon.perfSections[#addon.perfSections + 1] = { "buttons", dispatcher, "OnUpdate" }
    end
    dispatcher:SetShown(#visiblePanels > 0)
end

-- A copy of a class wheel launcher. The game puts its own launcher back on
-- the stock spot after every press, so the copy is shown while it is closed.
function addon.CreateWheelArt(parent, source)
    local art = CreateFrame("Frame", nil, parent)
    local size = GamepadActionBarStyleUtil.CIRCULAR_BUTTON_EXPANDED_SIZE or 38
    art:SetSize(size, size)
    art:SetFrameLevel(source:GetFrameLevel())
    local prefix = "gamepad-actionbar-circleslot-"
    atlasLayer(art, "BACKGROUND", -2, prefix.."dropshadow", 4)
    local background = art:CreateTexture(nil, "BORDER")
    background:SetAllPoints(art)
    local icon = art:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(art)
    addIconMask(art, icon, "CircleMask")
    atlasLayer(art, "OVERLAY", 0, prefix.."border-normal", 0)
    local checked = atlasLayer(art, "OVERLAY", 1, prefix.."border-selected", 4)
    local arrow = art:CreateTexture(nil, "OVERLAY", nil, 2)
    if source.Arrow then
        arrow:SetSize(source.Arrow:GetSize())
        arrow:SetPoint("TOP", 0, source.closedArrowOffset or 4)
    end
    art:Hide()
    function art.Refresh()
        local native = source.icon
        local texture = native and native:GetTexture()
        if not secret(texture) and art.texture ~= texture then
            icon:SetTexture(texture)
            art.texture = texture
        end
        if native then
            local red, green, blue = native:GetVertexColor()
            if not secret(red) and red then icon:SetVertexColor(red, green, blue) end
            local gray = native:IsDesaturated()
            if not secret(gray) then icon:SetDesaturated(gray) end
        end
        local selected = source:GetChecked()
        checked:SetShown(not secret(selected) and selected == true)
        mirrorAtlas(background, source.SlotArt)
        mirrorAtlas(arrow, source.Arrow)
    end
    return art
end

function addon.HUDCounters()
    return syncCount, motionCount, #visiblePanels
end

function addon.CreateHUDGroup(bar, side, origin, special, direction, split)
    local owner = not special and CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    local panel = CreateFrame("Frame", nil, bar)
    panel.bar, panel.special = bar, special
    panel:SetSize(1, 1)
    panel.origin, panel.direction = origin, direction
    panel.offsetX, panel.offsetY = side == "Left" and -58 or 55, 0
    panel:SetPoint("CENTER", origin, "CENTER", panel.offsetX, panel.offsetY)
    panel:SetFrameLevel(bar:GetFrameLevel() + 6)
    local axis = groupAxes[direction]
    if split then
        panel.pushX, panel.pushY = axis and axis[1] * 4 or 0, axis and axis[2] * 5 or 0
    else
        panel.pushX, panel.pushY = styles[side].stockPushX, 0
    end
    panel.focus = bar:GetWidth() > 235 and 1 or 0
    panel.focusGrowth = 1
    panel.buttons = {}
    for index = 1, 4 do
        panel.buttons[index] = createButton(panel, owner, bar[side]["ActionButton"..index], side, index, special)
    end
    if special and side == "Right" and bar == GamepadMainActionBarFrame.PageUnit.actionBars.topBar then
        panel.buttons[1].interaction = true
    end
    panels[bar] = panels[bar] or {}
    if bar.BackgroundFocus then
        local sibling = panels[bar][side == "Left" and "Right" or "Left"]
        panel.focusBackdrop = panel:CreateTexture(nil, "BACKGROUND")
        panel.focusBackdropSource = sibling and sibling.focusBackdropSource or { texture = bar.BackgroundFocus }
        panel.sibling = sibling
        if sibling then sibling.sibling = panel end
    end
    panels[bar][side] = panel
    panel.elapsed, panel.actionElapsed, panel.cooldownElapsed, panel.formSyncRemaining = 0, 0, 0, 0
    panel.hot, panel.probeIndex, panel.skipped, panel.shadowElapsed = 0, 0, 0, 0
    -- Soft-interaction range has no event. Slightly different periods keep
    -- the groups from all being checked on the same frame.
    panelCount = panelCount + 1
    panel.idleInterval = special and 0.1 or 0.45 + 0.01 * (panelCount % 8)
    panelsBySourceGroup[bar[side]] = panel
    panel:SetScript("OnShow", function()
        panel.elapsed = 1
        panel.hot, panel.busy = hotTime, true
        addon.hudPromptsDirty = true
        setPanelVisible(panel, true)
    end)
    panel:SetScript("OnHide", function()
        addon.hudPromptsDirty = true
        setPanelVisible(panel, false)
    end)
    watchActions()
    updatePanel(panel, 0)
    setPanelVisible(panel, panel:IsVisible())
end

function addon.SyncFormHUD()
    local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    if not unit or not unit.actionBars then return end
    for row = 1, 3 do
        local panel = panelsBySourceGroup[addon.Group(unit, row)]
        if panel then
            panel.formSyncRemaining = 0.25
            panel.hot, panel.busy = hotTime, true
            if panel:IsVisible() then syncFormActions(panel) end
        end
    end
end

function addon.ApplyHUDSpacing(split, compact, separation, spread, axisBalance, focusGrowth)
    if InCombatLockdown() then return end
    local horizontalSpread = spread + axisBalance
    local verticalSpread = spread - axisBalance
    for bar, sides in pairs(panels) do
        for side, panel in pairs(sides) do
            local direction = panel.direction
            if direction == "stanceBar" then
                local parent = bar:GetParent()
                local host = parent and panels[parent.Bar]
                direction = host and host[side].direction or "topBar"
            end
            local axisX, axisY = unpack(groupAxes[direction])
            local sideSign = side == "Left" and -1 or 1
            local clusterSign = sideSign
            if compact then
                axisX, axisY = 0, 0
            elseif not split and axisX ~= 0 then
                clusterSign, axisX = axisX, sideSign
            end
            local baseX = side == "Left" and -58 or 55
            local x = baseX + clusterSign * separation / 2 + axisX * horizontalSpread
            local y = axisY * verticalSpread
            local growth = 1 + focusGrowth / 10
            if panel.focusGrowth ~= growth then panel.focusGrowth, panel.elapsed = growth, 1 end
            if x ~= panel.offsetX or y ~= panel.offsetY then
                panel:SetPoint("CENTER", panel.origin, "CENTER", x, y)
                panel.offsetX, panel.offsetY = x, y
            end
        end
    end
end

function addon.GetHUDGroupPromptAnchor(bar, side, index)
    local panel = panels[bar] and panels[bar][side]
    local button = panel and panel.buttons[index or 4]
    if button and button.visible and button.art:IsVisible() then return button.art end
end

-- The native targeting prompts never move. Place ours above the top button
-- of the expanded group, measured from the still center of that group.
local function shoulderOffset(panel)
    local style, growth = panel.buttons[1].style, panel.focusGrowth
    return panel.pushX * growth,
        style.y + (style.spreadY + panel.pushY) * growth + (style.size + style.grow * growth) / 2 + 9
end

local shoulderBars = { "friendlyTargetingBar", "hostileTargetingBar", "shortcutsBar", "stanceBar", "topBar" }

function addon.CreateHUDShoulderPrompts(watcher, unit)
    local prompts = {}
    for _, side in ipairs({ "Left", "Right" }) do
        local layers = {}
        for _, name in ipairs({ "Background", "Icon", "Highlight" }) do
            local source = unit[side.."Shoulder"..name]
            if not source then return end
            layers[#layers + 1] = { source = source, alpha = source:GetAlpha() }
        end
        prompts[side] = layers
    end
    for _, layers in pairs(prompts) do
        local frame = CreateFrame("Frame", nil, watcher)
        for index, layer in ipairs(layers) do
            layer.texture = frame:CreateTexture(nil, index == 3 and "OVERLAY" or "ARTWORK", nil, index - 1)
            if index > 1 then layer.texture:SetPoint("CENTER", layers[1].texture) end
        end
        layers.frame = frame
        layers[1].texture:SetPoint("BOTTOM", frame, "BOTTOM")
        frame:SetSize(1, 1)
        frame:Hide()
    end
    return function()
        local bars = unit.actionBars
        for side, layers in pairs(prompts) do
            local target = nil
            for _, name in ipairs(shoulderBars) do
                local bar = bars[name]
                local panel = bar and panels[bar] and panels[bar][side]
                if panel and panel.hasVisibleButtons and bar:IsVisible()
                    and (name ~= "stanceBar" or bar:GetParent() == bars.topBar:GetParent()) then
                    target = panel
                    break
                end
            end
            -- The targeting bars take the place of the top bar. One anchor for
            -- all of them, and a moment without any bar changes nothing.
            if target then
                target = panels[bars.topBar] and panels[bars.topBar][side] or target
                layers.seen = GetTime()
            elseif layers.anchor and GetTime() - layers.seen < 0.1 then
                target = layers.anchor
                addon.hudPromptsDirty = true
            end
            for _, layer in ipairs(layers) do
                local source, texture = layer.source, layer.texture
                local alpha = source:GetAlpha()
                if target and not secret(alpha) then
                    if not layers.anchor or alpha > 0 then layer.alpha = alpha end
                    mirrorAtlas(texture, source, layer.alpha, true)
                    if alpha ~= 0 then source:SetAlpha(0) end
                elseif layers.anchor and not secret(alpha) and alpha == 0 then
                    source:SetAlpha(layer.alpha)
                end
            end
            local x, y
            if target then x, y = shoulderOffset(target) end
            if target ~= layers.anchor or x ~= layers.x or y ~= layers.y then
                layers.anchor, layers.x, layers.y = target, x, y
                layers.frame:SetShown(target ~= nil)
                if target then layers.frame:SetPoint("BOTTOM", target, "CENTER", x, y) end
            end
        end
    end
end

-- Times our own handlers for a few seconds. Nothing is wrapped at other times.
local measuring
SLASH_FDLPERF1 = "/fdlperf"
SlashCmdList.FDLPERF = function()
    if measuring then return end
    measuring = true
    local frames, started = 0, GetTime()
    local syncs, motions = addon.HUDCounters()
    local repairs = addon.wheelRepairs or 0
    local restore, results = {}, {}
    for _, section in ipairs(addon.perfSections) do
        local name, frame, script = unpack(section)
        local original = frame:GetScript(script)
        local result = { name = name, time = 0, calls = 0 }
        results[#results + 1] = result
        restore[#restore + 1] = function() frame:SetScript(script, original) end
        frame:SetScript(script, function(...)
            local before = debugprofilestop()
            original(...)
            result.time = result.time + debugprofilestop() - before
            result.calls = result.calls + 1
        end)
    end
    local counter = CreateFrame("Frame")
    counter:SetScript("OnUpdate", function() frames = frames + 1 end)
    print("FDL: Measuring for 10 seconds.")
    C_Timer.After(10, function()
        counter:SetScript("OnUpdate", nil)
        for _, undo in ipairs(restore) do undo() end
        measuring = nil
        local seconds = math.max(GetTime() - started, 0.001)
        local total = 0
        frames = math.max(frames, 1)
        for _, result in ipairs(results) do
            total = total + result.time
            print(("FDL: %s %.4f ms per frame, %.1f calls per second."):format(
                result.name, result.time / frames, result.calls / seconds))
        end
        local endSyncs, endMotions, visible = addon.HUDCounters()
        print(("FDL: Total %.4f ms per frame. Game profiler %.4f ms."):format(total / frames,
            C_AddOnProfiler.GetAddOnMetric("ForeverDruidLayers", Enum.AddOnProfilerMetric.RecentAverageTime)))
        print(("FDL: Class wheels were put back %.1f times per second."):format(
            ((addon.wheelRepairs or 0) - repairs) / seconds))
        print(("FDL: %.0f FPS, %d groups, %.1f syncs and %.1f redraws per second."):format(
            frames / seconds, visible, (endSyncs - syncs) / seconds, (endMotions - motions) / seconds))
    end)
end
