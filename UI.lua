local addonName, addon = ...
local title = "Druid Gamepad Layers"
local splitGroups, formLayers, independentPanels, optionsCategory
local isDruid, account

local function gamepadModeEnabled()
    return C_GamePad.IsEnabled() and InputUtil.IsGamepadUIEnabled()
end

function addon.IsEnabledForPlayer()
    return account and (isDruid or not account.druidOnly) and gamepadModeEnabled()
end

local artwork = "Interface\\AddOns\\" .. addonName .. "\\Media\\Settings.tga"
local artRows = { layout = 0, separateProwl = 1, hudLayout = 2, hideTriggerPrompts = 3,
    hudSeparation = 4, hudSpread = 5, hudAxisBalance = 6, hudFocusGrowth = 7 }
local layoutPreviews = {
    faces = { 0, "ABXY on all three trigger bars" },
    native = { 1, "WoW form buttons" },
    rt_lt = { 2, "Full RT + ABXY on LT" },
    rt_both = { 3, "Full RT + ABXY on LT+RT" },
    stock = { 0, "Stock Layout (Custom HUD)" },
    split = { 1, "Split Layout (Custom HUD)" },
    blizzard = { 2, "Blizzard HUD" },
}

local function artMarkup(x, y, width, height, displayWidth, displayHeight)
    return CreateTextureMarkup(artwork, 512, 512, displayWidth, displayHeight,
        x / 512, (x + width) / 512, y / 512, (y + height) / 512)
end

local function illustratedLabel(key, label)
    return artMarkup(32 * artRows[key], 0, 32, 32, 20, 20) .. " " .. label
end

local function illustratedTooltip(key, setting, description)
    return function()
        local value = setting:GetValue()
        local variant, status
        if type(value) == "number" then
            variant = value < 0 and 0 or value == 0 and 1 or 2
            if key == "hudFocusGrowth" then
                variant = value <= -10 and 0 or variant + 1
            end
            status = value == 0 and "0 (default)" or string.format("%+d", value)
        elseif key == "hideTriggerPrompts" then
            variant, status = value and 1 or 0, value and "Prompts hidden" or "Prompts visible"
        elseif key == "separateProwl" then
            variant, status = value and 1 or 0, value and "Separate Prowl buttons" or "Shared Cat Form buttons"
        else
            local preview = layoutPreviews[value]
            if not preview then return description end
            variant, status = unpack(preview)
        end
        local image = artMarkup(128 * variant, 32 + 60 * artRows[key], 128, 60, 166, 78)
        return description .. "\n\n" .. image .. "\n|cffffd998" .. status .. "|r"
    end
end

local function getHUDLayout(db)
    if db.hudLayout == "stock" or db.hudLayout == "split" or db.hudLayout == "blizzard" then
        return db.hudLayout
    end
    if db.independentPanels == true or (db.independentPanels == nil and db.independentRT == true) then
        return db.splitGroups == false and "stock" or "split"
    end
    if db.independentPanels == false or db.splitGroups ~= nil then
        return db.splitGroups == false and "blizzard" or "split"
    end
    return "stock"
end

local watched = {}
local function refreshScreen(screen, slots)
    local unit = screen and screen.PageUnit
    if not unit or not unit.actionBars or not unit.PageTracker then return end
    local isHud = screen == GamepadMainActionBarFrame
    if not isHud and not watched[unit] then
        watched[unit] = true
        unit:AddPageChangeCallback(function()
            if not InCombatLockdown() then refreshScreen(screen, addon.CurrentBank()) end
        end)
    end
    if not slots or not GamepadActionBarBindingUtil.IsStandardGamepadPageNum(unit:GetCurrentPage()) then return end
    local offset = addon.PageOffset(unit, slots)
    for row = 1, 3 do
        local group = addon.Group(unit, row)
        if not group then return end
        for face, index in ipairs(addon.faceIndices) do
            local button = group["ActionButton" .. index]
            local slot = slots[(row - 1) * 4 + face] + offset
            if button:GetID() ~= slot then
                addon.RefreshScreenSlots(isHud, unit)
                return
            end
        end
    end
end

local function refreshSlots()
    if not formLayers then return end
    addon.Initialize()
    if not addon.LayoutReady() then return end
    addon.RefreshForms()
    addon.LearnStance()
    local slots = addon.CurrentBank()
    refreshScreen(GamepadMainActionBarFrame, slots)
    refreshScreen(GamepadActionBarEditFrame, slots)
end

local function refreshHUDSpacing()
    if independentPanels and addon.ApplyHUDSpacing then
        local db = ForeverDruidLayersDB
        local hud = GamepadMainActionBarFrame
        addon.ApplyHUDSpacing(splitGroups, hud and hud.useCompactLayout, db.hudSeparation, db.hudSpread,
            db.hudAxisBalance, db.hudFocusGrowth)
        if hud and addon.ApplyClassWheelSpacing then addon.ApplyClassWheelSpacing(hud.PageUnit, db.hudSeparation) end
    end
end

local function refresh()
    if InCombatLockdown() or not addon.IsEnabledForPlayer() then return end
    refreshSlots()
    if (splitGroups or independentPanels) and addon.RefreshGeometry then
        addon.RefreshGeometry(splitGroups, independentPanels)
    end
    refreshHUDSpacing()
end

local function registerOptions(category, db)
    local staged = { layout = db.layout or "faces", separateProwl = db.separateProwl ~= false,
        hudLayout = db.hudLayout, hideTriggerPrompts = db.hideTriggerPrompts == true }
    local layout, prowl
    if isDruid then
        layout = Settings.RegisterAddOnSetting(category, "FDL_FormLayout", "layout", staged,
            "string", illustratedLabel("layout", "Druid Form Buttons"), "faces")
        local formDropdown = Settings.CreateDropdown(category, layout, function()
            local choices = Settings.CreateControlTextContainer()
            choices:Add("faces", "ABXY on RT, LT, and LT+RT")
            choices:Add("native", "Default WoW form buttons")
            choices:Add("rt_lt", "Full RT + ABXY on LT")
            choices:Add("rt_both", "Full RT + ABXY on LT+RT")
            return choices:GetData()
        end, illustratedTooltip("layout", layout, "Gold buttons change with form. Full RT includes the D-pad and ABXY."))
        formDropdown:AddShownPredicate(addon.IsEnabledForPlayer)
        prowl = Settings.RegisterAddOnSetting(category, "FDL_SeparateProwl", "separateProwl", staged,
            "boolean", illustratedLabel("separateProwl", "Separate Prowl Buttons"), true)
        local prowlCheckbox = Settings.CreateCheckbox(category, prowl, illustratedTooltip("separateProwl", prowl,
            "Use a separate set of action buttons in Prowl. Uncheck to use the regular Cat Form buttons."))
        prowlCheckbox:AddShownPredicate(addon.IsEnabledForPlayer)
    end
    local hud = Settings.RegisterAddOnSetting(category, "FDL_HUDLayout", "hudLayout", staged,
        "string", illustratedLabel("hudLayout", "HUD Layout"), "stock")
    local hudDropdown = Settings.CreateDropdown(category, hud, function()
        local choices = Settings.CreateControlTextContainer()
        choices:Add("stock", "Stock Layout (Custom HUD)")
        choices:Add("split", "Split Layout (Custom HUD)")
        choices:Add("blizzard", "Blizzard HUD")
        return choices:GetData()
    end, illustratedTooltip("hudLayout", hud,
        "Stock Layout follows the game's arrangement. Split Layout places the D-pad on the left and ABXY on the right."))
    hudDropdown:AddShownPredicate(addon.IsEnabledForPlayer)
    local function showCustomSettings()
        return independentPanels and not InCombatLockdown() and addon.IsEnabledForPlayer()
    end
    local function applyCustomSetting(setting, key, value)
        if value == db[key] then return end
        if not showCustomSettings() then
            setting:SetValue(db[key])
            return
        end
        db[key] = value
        refreshHUDSpacing()
    end
    db.hideTriggerPrompts = staged.hideTriggerPrompts
    local hide = Settings.RegisterAddOnSetting(category, "FDL_HideTriggerPrompts", "hideTriggerPrompts", staged,
        "boolean", illustratedLabel("hideTriggerPrompts", "Hide Trigger Prompts"), false)
    local hideCheckbox = Settings.CreateCheckbox(category, hide, illustratedTooltip("hideTriggerPrompts", hide,
        "Hide the LT, RT, and LT+RT prompts below the action groups."))
    hideCheckbox:AddShownPredicate(showCustomSettings)
    hide:SetValueChangedCallback(function(setting, value) applyCustomSetting(setting, "hideTriggerPrompts", value) end)
    local function addSlider(variable, key, label, minValue, maxValue, step, tooltip)
        local value = db[key]
        if type(value) ~= "number" or value ~= value then value = 0 end
        db[key] = math.max(minValue, math.min(maxValue, value))
        staged[key] = db[key]
        local setting = Settings.RegisterAddOnSetting(category, variable, key, staged, "number", illustratedLabel(key, label), 0)
        local options = Settings.CreateSliderOptions(minValue, maxValue, step)
        local labels = MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label
        if labels and labels.Right then
            options:SetLabelFormatter(labels.Right, function(n) return string.format("%.0f", n) end)
        end
        local slider = Settings.CreateSlider(category, setting, options, illustratedTooltip(key, setting, tooltip))
        slider:AddShownPredicate(showCustomSettings)
        setting:SetValueChangedCallback(function(control, value) applyCustomSetting(control, key, value) end)
    end
    addSlider("FDL_HUDSeparation", "hudSeparation", "Side Separation", -240, 240, 2,
        "Move the left and right sides closer together or farther apart. Zero keeps the original separation.")
    addSlider("FDL_HUDSpread", "hudSpread", "Group Spread", -16, 48, 2,
        "Move the groups of four buttons toward or away from the center of their side. Applies to the full HUD.")
    addSlider("FDL_HUDAxisBalance", "hudAxisBalance", "Horizontal / Vertical Balance", -40, 40, 2,
        "Positive values spread the groups horizontally and bring them closer vertically. Negative values do the reverse. Applies to the full HUD.")
    addSlider("FDL_HUDFocusGrowth", "hudFocusGrowth", "Active Group Growth", -10, 10, 1,
        "Adjust how much the active groups grow. Zero keeps the usual growth. At -10 the groups stay at their resting size.")
    local dialog = "FOREVER_DRUID_LAYERS_CONFIRM_RELOAD"
    local restoring = false
    local function cancel()
        restoring = true
        if layout then
            layout:SetValue(db.layout or "faces")
            prowl:SetValue(db.separateProwl ~= false)
        end
        hud:SetValue(db.hudLayout)
        restoring = false
    end
    StaticPopupDialogs[dialog] = {
        text = "Reload the interface to apply the " .. title .. " settings?",
        button1 = "Reload", button2 = "Cancel",
        timeout = 0, whileDead = true, hideOnEscape = true,
        OnCancel = cancel,
        OnAccept = function()
            if not addon.IsEnabledForPlayer() then
                cancel()
                return
            end
            if InCombatLockdown() then
                cancel()
                print("FDL: Change this setting after combat.")
                return
            end
            if layout then db.layout, db.separateProwl = staged.layout, staged.separateProwl end
            db.hudLayout = staged.hudLayout
            ReloadUI()
        end,
    }
    local function confirm()
        if restoring or (staged.layout == (db.layout or "faces") and staged.separateProwl == (db.separateProwl ~= false)
            and staged.hudLayout == db.hudLayout) then return end
        if not addon.IsEnabledForPlayer() then
            cancel()
        elseif InCombatLockdown() then
            cancel()
            print("FDL: Change this setting after combat.")
        elseif not StaticPopup_Visible(dialog) and not StaticPopup_Show(dialog) then
            cancel()
        end
    end
    if layout then
        layout:SetValueChangedCallback(confirm)
        prowl:SetValueChangedCallback(confirm)
    end
    hud:SetValueChangedCallback(confirm)
end

local function repairOptions()
    if SettingsPanel and SettingsPanel:IsShown() and SettingsPanel:GetCurrentCategory() == optionsCategory then
        SettingsPanel:RepairDisplay()
    end
end

local function registerGeneralOptions(category, enabledAtLogin)
    local function addNotice(text, shouldShow)
        local notice = CreateSettingsListSectionHeaderInitializer(text)
        notice:AddShownPredicate(shouldShow)
        Settings.RegisterInitializer(category, notice)
    end
    addNotice("|cffff5050Settings unavailable. Enable Gamepad mode in WoW, then /reload.|r", function()
        return not gamepadModeEnabled()
    end)
    if not isDruid then
        local text = enabledAtLogin and "Druid Only is on. Reload to unload the HUD." or "This character is disabled by Druid Only."
        addNotice(text, function() return gamepadModeEnabled() and account.druidOnly end)
    end
    if not enabledAtLogin then
        addNotice("Reload the interface to activate HUD settings.", addon.IsEnabledForPlayer)
    end
    local only = Settings.RegisterAddOnSetting(category, "FDL_DruidOnly", "druidOnly", account, "boolean", "Druid Only", false)
    Settings.CreateCheckbox(category, only,
        "Enable the HUD and block alerts only on Druids. Applies to all characters. Reload to unload an active HUD.")
    only:SetValueChangedCallback(repairOptions)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, cvar)
    if event == "PLAYER_LOGIN" then
        local _, class = UnitClass("player")
        isDruid = class == "DRUID"
        if type(ForeverDruidLayersAccountDB) ~= "table" then ForeverDruidLayersAccountDB = {} end
        account = ForeverDruidLayersAccountDB
        account.druidOnly = account.druidOnly == true
        local enabled = addon.IsEnabledForPlayer()
        optionsCategory = Settings.RegisterVerticalLayoutCategory(title)
        registerGeneralOptions(optionsCategory, enabled)
        self:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
        self:RegisterEvent("CVAR_UPDATE")
        if not enabled then
            Settings.RegisterAddOnCategory(optionsCategory)
            return
        end
        if type(ForeverDruidLayersDB) ~= "table" then ForeverDruidLayersDB = {} end
        local db = ForeverDruidLayersDB
        db.hudLayout = getHUDLayout(db)
        if not addon.RefreshGeometry then
            print("FDL: Geometry.lua did not load. Restart WoW.")
        end
        if not addon.PrepareStorage then
            print("FDL: Storage.lua did not load. Restart WoW.")
        end
        if db.hudLayout ~= "blizzard" and not addon.CreateHUDGroup then
            print("FDL: RTPanel.lua did not load. Restart WoW.")
        end
        independentPanels = db.hudLayout ~= "blizzard" and addon.CreateHUDGroup ~= nil
        splitGroups = independentPanels and db.hudLayout == "split"
        formLayers = isDruid and db.layout ~= "native"
        registerOptions(optionsCategory, db)
        Settings.RegisterAddOnCategory(optionsCategory)
        if formLayers then
            addon.Configure(db.layout, db.separateProwl)
            for _, name in ipairs({"UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS", "UPDATE_BONUS_ACTIONBAR",
                "UPDATE_STEALTH", "PLAYER_LOGOUT"}) do
                self:RegisterEvent(name)
            end
        elseif isDruid then
            addon.RestoreStance()
        end
        if formLayers or independentPanels then
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
            if independentPanels then self:RegisterEvent("PLAYER_REGEN_DISABLED") end
            C_Timer.NewTicker(0.25, refresh)
        end
    elseif event == "PLAYER_LOGOUT" then
        addon.RestoreStance()
        return
    elseif event == "INPUT_DEVICE_INTERFACE_TRANSITION" or event == "CVAR_UPDATE" then
        if event == "INPUT_DEVICE_INTERFACE_TRANSITION" or (type(cvar) == "string" and cvar:lower() == "gamepadenable") then
            repairOptions()
        end
        return
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        repairOptions()
    end
    refresh()
    if independentPanels and formLayers and (event == "UPDATE_STEALTH" or event == "UPDATE_SHAPESHIFT_FORM"
        or event == "UPDATE_BONUS_ACTIONBAR") and addon.IsEnabledForPlayer() then
        addon.SyncFormHUD()
    end
end)
