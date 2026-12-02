local _, addon = ...

-- The stock style anchors every button to its bar and rewrites that anchor
-- on expand, collapse and press. Keep the native button sizes and press Y.
local groups = {
    { "leftBar", "Right" }, { "rightBar", "Left", combatWatch = true },
    { "topBar", "Left", combatWatch = true }, { "bottomBar", "Left" },
    { "topBar", "Right", combatWatch = true }, { "bottomBar", "Right" },
    { "stanceBar", "Left" }, { "stanceBar", "Right" },
    { "leftBar", "Left" }, { "rightBar", "Right" },
    { "friendlyTargetingBar", "Left", 3 }, { "friendlyTargetingBar", "Right", 5 },
    { "hostileTargetingBar", "Left", 3 }, { "hostileTargetingBar", "Right", 5 },
    { "shortcutsBar", "Left", 3, ownOnly = true }, { "shortcutsBar", "Right", 5, ownOnly = true },
}
local groupCount = #groups
local combatGroups = {}
for i, group in ipairs(groups) do
    if group.combatWatch then combatGroups[#combatGroups + 1] = i end
end

-- Native center-relative coordinates in ActionBarStyles.lua. Used only to
-- recognize a stock placement when the restricted anchor cannot be identified.
local stockOffsets = {
    Left = { { -92, 0, -119, 0 }, { -58, 17, -75, 23 }, { -24, 0, -31, 0 }, { -58, -17, -75, -23 } },
    Right = { { 25, 0, 32, 0 }, { 55, 18, 70, 23 }, { 85, 0, 108, 0 }, { 55, -18, 70, -23 } },
}

local expandGroup = [[
        local motion = self:GetFrameRef("motion"..i)
        if motion and motion:IsVisible() then
            local origin = self:GetFrameRef("origin"..i)
            local width = self:GetFrameRef("bounds"..i):GetWidth()
            local direction = motion:GetAttribute("direction")
            local dx, dy = 0, 0
            if direction and width and width > 235 then
                -- The expanded style moves the square center from -58 to -75
                -- and the circular center from 55 to 70. Cancel that spread.
                dx = motion:GetAttribute("centerCorrection") + (self:GetAttribute(direction.."X") or 0)
                dy = self:GetAttribute(direction.."Y") or 0
            end
            local _, _, _, oldX, oldY = motion:GetPoint(1)
            if oldX ~= dx or oldY ~= dy then motion:SetPoint("CENTER", origin, "CENTER", dx, dy) end
        end
]]

local expansion = [[
    for i = 1, self:GetAttribute("groupCount") do
]] .. expandGroup .. [[
    end
]]

local anchorGroup = [[
        local motion = self:GetFrameRef("motion"..i)
        if motion and not motion:GetAttribute("ownPanel") and motion:IsVisible() then
            local native = self:GetFrameRef("native"..i)
            local bounds = self:GetFrameRef("bounds"..i)
            for j = 1, 4 do
                local button = self:GetFrameRef("button"..i..j)
                local point, relative, edge, bx, by = button:GetPoint(1)
                local result = point and "other anchor" or "anchor unreadable"
                if relative == native and point == "CENTER" and edge == "CENTER" then
                    result = "native"
                    button:SetPoint("CENTER", motion, "CENTER", bx, by)
                elseif point and relative == motion then
                    result = "split"
                elseif (not point or motion:GetAttribute("combatWatch")) and button:GetNumPoints() == 1 then
                    result = "no rectangle"
                    local x, y, w, h = button:GetRect()
                    local barX, barY, barWidth, barHeight = bounds:GetRect()
                    if x and barX then
                        result = "coordinate mismatch"
                        local mode = barWidth > 235 and "large" or "small"
                        local prefix = motion:GetAttribute("side")..mode..j
                        local stockX, stockY = self:GetAttribute(prefix.."x"), self:GetAttribute(prefix.."y")
                        local ratio = bounds:GetEffectiveScale()/button:GetEffectiveScale()
                        local dx = x + w/2 - (barX + barWidth/2)*ratio
                        local dy = y + h/2 - (barY + barHeight/2)*ratio
                        -- The pressed style changes Y by two. A popup or other
                        -- placement outside the known stock coordinates owns its anchor.
                        local pressed = self:GetAttribute("pressedY")
                        local tolerance = 0.99 / button:GetEffectiveScale()
                        if abs(dx-stockX) <= tolerance then
                            if abs(dy-stockY) <= tolerance and abs(dy-stockY) <= abs(dy-stockY-pressed) then
                                result = "matched"
                                button:ClearAllPoints()
                                button:SetPoint("CENTER", motion, "CENTER", stockX, stockY)
                            elseif abs(dy-stockY-pressed) <= tolerance then
                                result = "matched"
                                button:ClearAllPoints()
                                button:SetPoint("CENTER", motion, "CENTER", stockX, stockY+pressed)
                            end
                        end
                    end
                end
                if report then
                    local key = "fdl-anchor-"..i..j
                    if self:GetAttribute(key) ~= result then self:SetAttribute(key, result) end
                end
            end
        end
]]

local position = [[
    if not self:GetAttribute("splitGroups") then return end
    for i = 1, self:GetAttribute("groupCount") do
]] .. anchorGroup .. [[
    end
    local lt = self:GetFrameRef("leftBar")
    local rt = self:GetFrameRef("rightBar")
    local lx, _, lw = lt:GetRect()
    local rx, _, rw = rt:GetRect()
    if not lx or not rx then return end
    local ls, rs = lt:GetEffectiveScale(), rt:GetEffectiveScale()
    lx = (lx + lw / 2) * ls
    rx = (rx + rw / 2) * rs
    local stance = self:GetFrameRef("stanceBar")
    local linked
    if stance and stance:IsVisible() then
        local x, y, w, h = stance:GetRect()
        if x then
            local s = stance:GetEffectiveScale()
            local cx, cy = (x+w/2)*s, (y+h/2)*s
            for k = 1, 4 do
                local host = self:GetFrameRef("bounds"..k)
                local hx, hy, hw, hh = host:GetRect()
                local hs = host:GetEffectiveScale()
                if hx and abs(cx-(hx+hw/2)*hs)<1 and abs(cy-(hy+hh/2)*hs)<1 then
                    linked = k
                    break
                end
            end
        end
    end
    -- Native ActionBarStyles: the X of the top and bottom button of each
    -- diamond in the resting style. Only the native button offsets expand.
    local lSquare, lRound = -58, 55
    local rSquare, rRound = -58, 55
    if linked then
        local direction = self:GetAttribute("panel"..linked)
        self:GetFrameRef("motion7"):SetAttribute("direction", direction)
        self:GetFrameRef("motion8"):SetAttribute("direction", direction)
    end
    for i = 1, self:GetAttribute("groupCount") do
        local bar = self:GetFrameRef("bounds"..i)
        local role = i <= 6 and i
        if i == 7 then role = linked and (linked == 1 and 0 or linked)
        elseif i == 8 then role = linked and (linked == 1 and 1 or linked == 2 and 0 or linked+2) end
        if bar and role then
            local x, _, width = bar:GetRect()
            if x then
                local center = x + width / 2
                local square, round = -58, 55
                local dx = 0
                if rx > lx and role > 0 then
                    local scale = bar:GetEffectiveScale()
                    if role == 1 then dx = (rx + rSquare * rs)/scale - (center + round)
                    elseif role == 2 then dx = (lx + lRound * ls)/scale - (center + square)
                    elseif role <= 4 then dx = (lx + (lSquare + lRound)/2 * ls)/scale - (center + square)
                    else dx = (rx + (rSquare + rRound)/2 * rs)/scale - (center + round) end
                end
                local origin = self:GetFrameRef("origin"..i)
                local _, _, _, oldX = origin:GetPoint(1)
                if oldX ~= dx then origin:SetPoint("CENTER", bar, "CENTER", dx, 0) end
            end
        end
    end
]]

local controllers = {}
local origins = {}

local classWheelLayout
local positionClassWheel = [[
    local side, opening = ...
    local button = self:GetFrameRef(side)
    if not button or button:GetParent() == self:GetFrameRef("popup") then return end
    local origin = self:GetFrameRef("origin")
    local x, y = self:GetAttribute(side.."X"), self:GetAttribute(side.."Y")
    local _, relative, _, oldX, oldY = button:GetPoint(1)
    local pressedY = y + self:GetAttribute("pressedY")
    if not oldY then
        local bx, by, bw, bh = button:GetRect()
        local ox, oy, ow, oh = origin:GetRect()
        if bx and ox then
            local scale = origin:GetEffectiveScale() / button:GetEffectiveScale()
            oldX = bx + bw / 2 - (ox + ow / 2) * scale
            oldY = by + bh / 2 - (oy + oh / 2) * scale
            if abs(oldY - pressedY) < 0.5 then y = pressedY end
            if abs(oldX - x) < 0.5 and abs(oldY - y) < 0.5 then return end
        elseif opening then
            y = pressedY
        end
    elseif abs(oldY - pressedY) < 0.1 then
        y = pressedY
    end
    -- The game returns anchor offsets slightly rounded.
    if relative == origin and abs(oldX - x) < 0.1 and abs(oldY - y) < 0.1 then return end
    button:ClearAllPoints()
    button:SetPoint("CENTER", origin, "CENTER", x, y)
]]
local positionClassWheels = [[
    self:RunAttribute("position", "Left")
    self:RunAttribute("position", "Right")
]]

local function createClassWheelLayout(unit)
    local base = unit.BottomCenteredAnchor
    local popup = GamepadSpellFlyout
    if not base or not popup then return end
    local entries = {}
    for _, side in ipairs({ "Left", "Right" }) do
        local button, prompt = unit[side.."ClassAction"], unit[side.."InputPrompt"]
        local stock = button and button.anchorInfo
        if stock and stock.relativeTo == base and prompt then
            local point, relative, edge, x, y = prompt:GetPoint(1)
            if point == "CENTER" and relative == base and edge == "CENTER" then
                entries[side] = { button = button, prompt = prompt, x = stock.x, y = stock.y, promptX = x, promptY = y }
            end
        end
    end
    if not next(entries) then return end
    local origin = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    origin:SetAllPoints(base)
    local driver = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    driver:SetFrameRef("origin", origin)
    driver:SetFrameRef("popup", popup)
    for side, entry in pairs(entries) do
        driver:SetFrameRef(side, entry.button)
        driver:SetAttribute(side.."Y", entry.y)
    end
    driver:SetAttribute("pressedY", GamepadActionBarStyleUtil.PUSHED_BUTTON_ANCHOR_OFFSET.y)
    driver:SetAttribute("position", positionClassWheel)
    driver:SetAttribute("_onstate-fdlwheelcheck", [[
        if newstate == 1 and self:GetAttribute("shifted") then
    ]] .. positionClassWheels .. [[
            self:SetAttribute("state-fdlwheelcheck", nil)
        end
    ]])
    -- The native popup is still parented to its launcher during OnShow.
    -- Place that launcher before the radial takes its center snapshot.
    SecureHandlerWrapScript(popup, "OnShow", driver, [[
        if not control:GetAttribute("shifted") then return end
        local launcher = self:GetParent()
        if launcher == control:GetFrameRef("Left") then
            control:RunAttribute("position", "Left", true)
        elseif launcher == control:GetFrameRef("Right") then
            control:RunAttribute("position", "Right", true)
        end
        control:CallMethod("SyncWheels")
    ]])
    -- Closing hides the popup first and then puts the launcher back on the
    -- stock spot, so it has to be out of sight by then.
    SecureHandlerWrapScript(popup, "OnHide", driver, [[
        if control:GetAttribute("shifted") then control:CallMethod("SyncWheels", true) end
    ]])
    RegisterStateDriver(driver, "fdlwheelcheck", "[combat] 1; 0")
    local layout = { driver = driver, entries = entries, origin = origin }
    for _, entry in pairs(entries) do
        entry.art = addon.CreateWheelArt and addon.CreateWheelArt(unit, entry.button)
    end
    -- Closed: our copy is in place and the native launcher is transparent.
    -- Open: the native launcher sits in the middle of its wheel.
    function layout.Sync(closing)
        for _, entry in pairs(entries) do
            local button, art = entry.button, entry.art
            if art then
                local own = layout.shifted and button:IsShown() and (closing or not button:IsPopupOpen()) and true or false
                local alpha = button:GetAlpha()
                if not (issecretvalue and issecretvalue(alpha)) then
                    if own and alpha > 0 then
                        entry.alpha = alpha
                        button:SetAlpha(0)
                    elseif not own and entry.alpha then
                        if alpha == 0 then button:SetAlpha(entry.alpha) end
                        entry.alpha = nil
                    end
                end
                if own then art.Refresh() end
                if art:IsShown() ~= own then art:SetShown(own) end
            end
        end
    end
    function driver.SyncWheels(_, closing)
        layout.Sync(closing)
    end
    local poller = CreateFrame("Frame", nil, driver)
    -- The game returns anchor offsets slightly rounded. Restricted code is
    -- slow, so a wheel that cannot be placed is retried only now and then.
    local function misplaced(entry)
        local _, relative, _, x = entry.button:GetPoint(1)
        return (relative ~= origin or not x or math.abs(x - entry.shiftedX) > 0.1)
            and entry.button:IsVisible() and not entry.button:IsPopupOpen()
    end
    local retry, elapsedSync, popupShown = 0, 0, nil
    poller:SetScript("OnUpdate", function(_, elapsed)
        if not layout.shifted then return end
        -- The secure handlers above report at once. This is the backup.
        elapsedSync = elapsedSync + elapsed
        local shown = popup:IsShown()
        if retry > 0 then retry = retry - elapsed end
        if shown == popupShown and elapsedSync < 0.1 then return end
        popupShown, elapsedSync = shown, 0
        layout.Sync()
        if retry > 0 or InCombatLockdown() then return end
        for _, entry in pairs(entries) do
            if misplaced(entry) then
                driver:Execute(positionClassWheels)
                addon.wheelRepairs = (addon.wheelRepairs or 0) + 1
                for _, placed in pairs(entries) do
                    if misplaced(placed) then retry = 0.5 end
                end
                break
            end
        end
    end)
    addon.perfSections = addon.perfSections or {}
    addon.perfSections[#addon.perfSections + 1] = { "class wheels", poller, "OnUpdate" }
    return layout
end

function addon.ApplyClassWheelSpacing(unit, separation)
    if InCombatLockdown() or not unit then return end
    if not classWheelLayout and separation ~= 0 then classWheelLayout = createClassWheelLayout(unit) end
    local layout = classWheelLayout
    if not layout or layout.separation == separation then return end
    layout.separation = separation
    for side, entry in pairs(layout.entries) do
        local x = (side == "Left" and -1 or 1) * separation / 2
        entry.shiftedX = entry.x + x
        layout.driver:SetAttribute(side.."X", entry.shiftedX)
        entry.prompt:SetPoint("CENTER", layout.origin, "CENTER", entry.promptX + x, entry.promptY)
        if entry.art then entry.art:SetPoint("CENTER", layout.origin, "CENTER", entry.shiftedX, entry.y) end
    end
    layout.shifted = separation ~= 0
    layout.driver:SetAttribute("shifted", layout.shifted)
    layout.driver:Execute(positionClassWheels)
    layout.Sync()
end

-- Stock styling can run between combat state-driver passes. Mask the
-- misplaced render briefly and fail open if the secure repair cannot run.
local function updateCombatMask(entries, repairs, inCombat)
    local now = inCombat and GetTime()
    for _, index in ipairs(combatGroups) do
        local entry = entries[index]
        local bar = entry[1]
        local _, _, _, offset = entry[3]:GetPoint(1)
        local watch = inCombat and bar:IsVisible() and offset and math.abs(offset) > 1
        for _, button in ipairs(entry.buttons) do
            local repair = repairs[button]
            local misplaced = false
            if watch then
                local point, relative, edge = button:GetPoint(1)
                misplaced = not (issecretvalue and issecretvalue(relative)) and relative == bar
                    and point == "CENTER" and edge == "CENTER" and button:GetNumPoints() == 1
            end
            if misplaced and not repair then
                repair = { deadline = now + 0.3 }
                repairs[button] = repair
            end
            if repair then
                local alpha = button:GetAlpha()
                if not (issecretvalue and issecretvalue(alpha)) then
                    if misplaced and now < repair.deadline then
                        if alpha > 0 then
                            repair.alpha = alpha
                            button:SetAlpha(0)
                        end
                    elseif repair.alpha then
                        if alpha == 0 then button:SetAlpha(repair.alpha) end
                        repair.alpha = nil
                    end
                end
                if not misplaced and not repair.alpha then repairs[button] = nil end
            end
        end
    end
end

local function createTriggerPrompts(screen, unit, split)
    local prompts = {}
    for _, source in ipairs({ unit.LeftIcon, unit.RightIcon, unit.CenteredIcons }) do
        local combined = source == unit.CenteredIcons
        local template = combined and "InputPromptTwoIconTemplate" or "InputIconTextureFrameTemplate"
        local pair = { source = source, alpha = source:GetAlpha(),
            direction = not combined and (source == unit.LeftIcon and -1 or 1) or 0 }
        local locations = split and { "Left", "Right" } or { "Center" }
        pair.locations = locations
        if not split then pair.span = CreateFrame("Frame", nil, screen) end
        for _, side in ipairs(locations) do
            local copy = CreateFrame("Frame", nil, screen, template)
            if combined then
                copy:SetPromptInputIconKey(1, GAMEPAD_TRIGGER_LEFT)
                copy:SetPromptInputIconKey(2, GAMEPAD_TRIGGER_RIGHT)
                copy:SetUseDropShadow(true)
                copy:RefreshInputPromptSize()
            else
                copy.useDropShadow = true
                copy:SetInputKey(source.mappedButtonKey)
            end
            copy:Hide()
            pair[side] = copy
        end
        prompts[#prompts+1] = pair
    end
    return prompts
end

local function updateTriggerPrompts(unit, prompts, repairs, ownPanels)
    local bars = unit.actionBars
    local db = ForeverDruidLayersDB
    local hide = ownPanels and db and db.hideTriggerPrompts
    for _, pair in ipairs(prompts) do
        local source = pair.source
        local bar = source:GetParent()
        local replace = bar and (bar == bars.leftBar or bar == bars.rightBar or bar == bars.bottomBar or bar == bars.stanceBar)
        if replace and pair.span and not hide then
            local left = addon.GetHUDGroupPromptAnchor(bar, "Left")
            local right = addon.GetHUDGroupPromptAnchor(bar, "Right")
            replace = left and right
            if replace and (pair.spanLeft ~= left or pair.spanRight ~= right) then
                pair.span:SetPoint("TOPLEFT", left, "BOTTOMLEFT")
                pair.span:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, -4)
                pair.spanLeft, pair.spanRight = left, right
            end
        end
        local visible = not hide and replace and source:IsVisible()
        local focused
        if hide or replace then
            local alpha = source:GetAlpha()
            if alpha ~= 0 then
                pair.alpha = alpha
                source:SetAlpha(0)
            end
            pair.suppressed = true
        elseif pair.suppressed then
            source:SetAlpha(pair.alpha)
            pair.suppressed = false
        end
        if visible then focused = bar:GetWidth() > 235 end
        for _, side in ipairs(pair.locations) do
            local copy = pair[side]
            if visible then
                local target = pair.span
                if not target then
                    target = ownPanels and addon.GetHUDGroupPromptAnchor(bar, side) or bar[side].ActionButton4
                end
                if pair[side.."Anchor"] ~= target then
                    copy:ClearAllPoints()
                    local edge, x = "BOTTOM", 0
                    if ownPanels and not pair.span and pair.direction ~= 0 then
                        -- The neighboring lower group sits toward the center of the cluster.
                        edge = pair.direction < 0 and "BOTTOMLEFT" or "BOTTOMRIGHT"
                        x = pair.direction * 6
                    end
                    copy:SetPoint("TOP", target, edge, x, ownPanels and -5 or -3)
                    pair[side.."Anchor"] = target
                end
                if pair.focused ~= focused then
                    if focused then copy:SetFocused() else copy:SetPressable() end
                end
                if copy:GetAlpha() ~= pair.alpha then copy:SetAlpha(pair.alpha) end
            end
            local repair = visible and repairs and repairs[bar[side].ActionButton4]
            copy:SetShown(not not (visible and not (repair and repair.alpha)))
        end
        pair.focused = focused
    end
end

-- Read the ordinary frame's anchor outside combat. The restricted GetPoint
-- can omit an inaccessible relative frame. Only copy Blizzard's exact bar
-- anchor; an open flyout owns its own anchor.
local function reconcile(unit, driver)
    local fixes = {}
    local function measure(bar)
        local x, _, w = bar:GetRect()
        if not x then return end
        local s = bar:GetEffectiveScale()
        return (x+w/2)*s, s
    end
    local lx, ls = measure(unit.actionBars.leftBar)
    local rx, rs = measure(unit.actionBars.rightBar)
    if not lx or not rx then return end
    local overlay = unit.actionBars.stanceBar
    local linked
    if overlay and overlay:IsVisible() then
        local parent = overlay:GetParent()
        for k = 1, 4 do
            if parent and parent == unit.actionBars[groups[k][1]]:GetParent() then
                linked = k
                break
            end
        end
    end
    for i, entry in pairs(origins[unit]) do
        local bar, side, origin = entry[1], entry[2], entry[3]
        if i == 7 or i == 8 then
            local direction = linked and groups[linked][1]
            if entry.motion:GetAttribute("direction") ~= direction then
                fixes[#fixes+1] = ([[self:GetFrameRef("motion%d"):SetAttribute("direction", self:GetAttribute("panel%d"))]]):format(i, linked or 0)
            end
        end
        local role = not groups[i][3] and i
        if i == 7 then role = linked == 1 and 0 or linked
        elseif i == 8 then role = linked and (linked == 1 and 1 or linked == 2 and 0 or linked+2) end
        if role then
            local cx, scale = measure(bar)
            if cx then
                local dx = 0
                if rx > lx and role >= 1 and role <= 6 then
                    local target
                    if role == 1 then target = rx - 58*rs
                    elseif role == 2 then target = lx + 55*ls
                    elseif role <= 4 then target = lx + (-58+55)*ls/2
                    else target = rx + (-58+55)*rs/2 end
                    dx = (target-cx)/scale - (side == "Left" and -58 or 55)
                end
                local _, _, _, old = origin:GetPoint(1)
                if math.abs((old or 0)-dx) > 0.01 then
                    fixes[#fixes+1] = ([[self:GetFrameRef("origin%d"):SetPoint("CENTER",self:GetFrameRef("bounds%d"),"CENTER",%.12g,0)]]):format(i,i,dx)
                end
            end
        end
        if not entry.ownPanel and origin:IsVisible() then
            for j, button in ipairs(entry.buttons) do
                local point, relative, edge, x, y = button:GetPoint(1)
                if point == "CENTER" and relative == bar and edge == "CENTER" then
                    fixes[#fixes+1] = ([[do local b=self:GetFrameRef("button%d%d")
                    b:ClearAllPoints()
                    b:SetPoint("CENTER",self:GetFrameRef("motion%d"),"CENTER",%.12g,%.12g) end]]):format(i,j,i,x,y)
                end
            end
        end
    end
    if #fixes > 0 then
        fixes[#fixes+1] = [[self:RunAttribute("expansion")]]
        driver:Execute(table.concat(fixes, "\n"))
    end
end

local function refresh(screen, split, ownPanels)
    local unit = screen and screen.PageUnit
    if not unit or not unit.actionBars or not screen:IsShown() then return end
    local driver = controllers[unit]
    if not driver then
        local bars = unit.actionBars
        for _, group in ipairs(groups) do
            local bar = bars[group[1]]
            if bar and (not bar[group[2]] or not bar[group[2]].ActionButton4) then return end
            if not bar and not group[3] then return end
        end
        driver = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        driver:SetAttribute("groupCount", groupCount)
        driver:SetAttribute("splitGroups", split)
        origins[unit] = {}
        local mirrors = {}
        for i, group in ipairs(groups) do
            local name, side, role = unpack(group)
            local bar = bars[name]
            if bar and (ownPanels or not group.ownOnly) then
                if not mirrors[name] then
                    local mirror = CreateFrame("Frame", nil, bar, "SecureHandlerBaseTemplate")
                    mirror:SetAllPoints(bar)
                    mirrors[name] = mirror
                    driver:SetFrameRef(name, mirror)
                end
                local origin = CreateFrame("Frame", nil, bar, "SecureHandlerBaseTemplate")
                origin:SetSize(1, 1)
                -- The native targeting panels replace the top bar in the
                -- same parent. Share its horizontal origin, even while hidden.
                origin:SetPoint("CENTER", split and role and origins[unit][role][3] or mirrors[name], "CENTER", 0, 0)
                local motion = CreateFrame("Frame", nil, origin, "SecureHandlerBaseTemplate")
                motion:SetPoint("CENTER", origin, "CENTER", 0, 0)
                motion:SetAttribute("direction", role and "topBar" or name ~= "stanceBar" and name or nil)
                motion:SetAttribute("centerCorrection", side == "Left" and 17 or -15)
                motion:SetAttribute("side", side)
                motion:SetAttribute("combatWatch", group.combatWatch)
                motion:SetAttribute("ownPanel", ownPanels)
                local entry = { bar, side, origin, buttons = {}, motion = motion, ownPanel = ownPanels }
                origins[unit][i] = entry
                driver:SetFrameRef("origin"..i, origin)
                driver:SetFrameRef("motion"..i, motion)
                driver:SetFrameRef("bounds"..i, mirrors[name])
                driver:SetFrameRef("native"..i, bar)
                for j = 1, 4 do
                    local button = bar[side]["ActionButton"..j]
                    entry.buttons[j] = button
                    driver:SetFrameRef("button"..i..j, button)
                    if split and not ownPanels then
                        SecureHandlerWrapScript(button, "PostClick", driver, [[control:RunAttribute("restyle")]])
                    end
                end
                if ownPanels then
                    addon.CreateHUDGroup(bar, side, origin,
                        role ~= nil or name == "topBar" and side == "Right", role and "topBar" or name, split)
                end
            end
        end
        for i = 1, 4 do driver:SetAttribute("panel"..i, groups[i][1]) end
        driver:SetAttribute("leftBarX", -20)
        driver:SetAttribute("rightBarX", 20)
        driver:SetAttribute("topBarY", 20)
        driver:SetAttribute("bottomBarY", -20)
        local pressed = GamepadActionBarStyleUtil and GamepadActionBarStyleUtil.PUSHED_BUTTON_ANCHOR_OFFSET
        driver:SetAttribute("pressedY", pressed and pressed.y or -2)
        for side, offsets in pairs(stockOffsets) do
            for j, offset in ipairs(offsets) do
                driver:SetAttribute(side.."small"..j.."x", offset[1])
                driver:SetAttribute(side.."small"..j.."y", offset[2])
                driver:SetAttribute(side.."large"..j.."x", offset[3])
                driver:SetAttribute(side.."large"..j.."y", offset[4])
            end
        end
        driver:SetAttribute("position", position)
        driver:SetAttribute("expansion", expansion)
        driver:SetAttribute("restyle", [[self:RunAttribute("position"); self:RunAttribute("expansion")]])
        -- Native layout work can run after the first state notification.
        -- Use a few of the existing secure state-driver passes to cover that window.
        driver:SetAttribute("transition", [[
            self:RunAttribute("restyle")
            if self:GetAttribute("state-combat") == 1 then
                self:SetAttribute("fdl-checks", 4)
                self:SetAttribute("state-layoutcheck", nil)
            end
        ]])
        driver:SetAttribute("_onstate-layoutcheck", [[
            local remaining = self:GetAttribute("fdl-checks") or 0
            if newstate == 1 and remaining > 0 then
                self:RunAttribute("restyle")
                self:SetAttribute("fdl-checks", remaining - 1)
                if remaining > 1 then self:SetAttribute("state-layoutcheck", nil) end
            end
        ]])
        -- Later native restyles can outlast all four transition checks.
        -- Recheck the ordinary top groups and swapped RT D-pad throughout combat.
        if screen == GamepadMainActionBarFrame and split and not ownPanels then
            driver:SetAttribute("combatGroupCount", #combatGroups)
            for slot, index in ipairs(combatGroups) do driver:SetAttribute("combatGroup"..slot, index) end
            driver:SetAttribute("_onstate-topcheck", [[
                if newstate == 1 then
                    self:SetAttribute("state-topcheck", nil)
                    local report = true
                    self:SetAttribute("fdl-passes", (self:GetAttribute("fdl-passes") or 0) + 1)
                    for slot = 1, self:GetAttribute("combatGroupCount") do
                        local i = self:GetAttribute("combatGroup"..slot)
            ]] .. anchorGroup .. expandGroup .. [[
                    end
                end
            ]])
            RegisterStateDriver(driver, "topcheck", "[combat] 1; 0")
        end
        for _, name in ipairs({ "topBar", "friendlyTargetingBar", "hostileTargetingBar", "shortcutsBar" }) do
            if mirrors[name] then
                SecureHandlerWrapScript(mirrors[name], "OnShow", driver, [[control:RunAttribute("transition")]])
            end
        end
        local function track(state, condition)
            driver:SetAttribute("_onstate-"..state, [[self:RunAttribute("transition")]])
            RegisterStateDriver(driver, state, condition)
        end
        track("modifiers", "[mod:shift,mod:ctrl,mod:alt] 7; [mod:shift,mod:ctrl] 6; [mod:shift,mod:alt] 5; [mod:ctrl,mod:alt] 4; [mod:shift] 3; [mod:ctrl] 2; [mod:alt] 1; 0")
        track("combat", "[combat] 1; 0")
        track("stealth", "[stealth] 1; 0")
        RegisterStateDriver(driver, "layoutcheck", "[combat] 1; 0")
        controllers[unit] = driver
        local prompts
        if (split or ownPanels) and unit.LeftIcon and unit.RightIcon and unit.CenteredIcons then
            prompts = createTriggerPrompts(screen, unit, split)
        end
        -- A trigger can restyle whole bars without clicking any spell. Check
        -- visible buttons before drawing, including the release frame.
        local watcher = CreateFrame("Frame", nil, screen)
        local updateShoulders = ownPanels and addon.CreateHUDShoulderPrompts
            and addon.CreateHUDShoulderPrompts(watcher, unit)
        local repairs = screen == GamepadMainActionBarFrame and split and not ownPanels and {} or nil
        local promptElapsed, promptHot = 0, 0
        local leftHeld, rightHeld = unit.LeftShoulderHighlight, unit.RightShoulderHighlight
        local leftShown, rightShown
        if ownPanels then
            addon.perfSections = addon.perfSections or {}
            addon.perfSections[#addon.perfSections + 1] = { "prompts", watcher, "OnUpdate" }
            watcher:RegisterEvent("MODIFIER_STATE_CHANGED")
            watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
            watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
            watcher:SetScript("OnEvent", function() addon.hudPromptsDirty = true end)
        end
        watcher:SetScript("OnUpdate", function(_, elapsed)
            if ownPanels then
                promptElapsed = promptElapsed + elapsed
                -- LB and RB light up without an event of their own.
                local left, right = leftHeld and leftHeld:IsShown(), rightHeld and rightHeld:IsShown()
                if left ~= leftShown or right ~= rightShown then
                    leftShown, rightShown = left, right
                    addon.hudPromptsDirty = true
                end
                if addon.hudPromptsDirty then
                    addon.hudPromptsDirty = false
                    promptHot = 0.5
                else
                    if promptHot > 0 then promptHot = promptHot - elapsed end
                    if promptElapsed < (promptHot > 0 and 0.05 or 0.25) then return end
                end
                promptElapsed = 0
            end
            local inCombat = InCombatLockdown()
            if repairs and (inCombat or next(repairs)) then updateCombatMask(origins[unit], repairs, inCombat) end
            if prompts then updateTriggerPrompts(unit, prompts, repairs, ownPanels) end
            if updateShoulders then updateShoulders() end
            if inCombat or not split or ownPanels then return end
            for _, entry in pairs(origins[unit]) do
                if entry[3]:IsVisible() then
                    for _, button in ipairs(entry.buttons) do
                        local point, relative, edge = button:GetPoint(1)
                        if point == "CENTER" and relative == entry[1] and edge == "CENTER" then
                            reconcile(unit, driver)
                            return
                        end
                    end
                end
            end
        end)
    end
    if split then reconcile(unit, driver) end
end

SLASH_FDLGEOMETRY1 = "/fdlpos"
SlashCmdList.FDLGEOMETRY = function()
    local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    local entries = unit and origins[unit]
    if not entries then print("FDL: Custom HUD anchors are not active.") return end
    local driver = controllers[unit]
    local state = driver:GetAttribute("splitGroups") and "on" or "off"
    if entries[1].ownPanel then
        print("FDL: Custom HUD active. Split layout: " .. state .. ".")
        return
    end
    print(("FDL: Split layout: %s. Combat: %s. Layout passes: %d."):format(
        state, InCombatLockdown() and "yes" or "no", driver:GetAttribute("fdl-passes") or 0))
    for _, index in ipairs({ 2, 3, 5, 11, 12, 13, 14 }) do
        local entry = entries[index]
        if entry and entry[1]:IsVisible() then
            local moved, stock = 0, 0
            for _, button in ipairs(entry.buttons) do
                local _, relative = button:GetPoint(1)
                if not (issecretvalue and issecretvalue(relative)) then
                    if relative == entry.motion then moved = moved + 1
                    elseif relative == entry[1] then stock = stock + 1 end
                end
            end
            print(("FDL: %s %s, custom anchors %d/4, stock anchors %d/4."):format(groups[index][1], groups[index][2], moved, stock))
            if moved < 4 and groups[index].combatWatch then
                local results = {}
                for j = 1, 4 do
                    results[j] = driver:GetAttribute("fdl-anchor-"..index..j) or "-"
                end
                print("FDL: " .. table.concat(results, ", "))
            end
        end
    end
end

function addon.RefreshGeometry(split, ownPanels)
    if InCombatLockdown() then return end
    split = split ~= false
    if split or ownPanels then refresh(GamepadMainActionBarFrame, split, ownPanels) end
    if split then refresh(GamepadActionBarEditFrame, true) end
end
