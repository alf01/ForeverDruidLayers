local _, addon = ...
local noticeCooldown = 30
local soundCooldown = 10
local lastNoticeByAddon = {}
local lastSoundAt

local observer = CreateFrame("Frame")
observer:RegisterEvent("ADDON_ACTION_BLOCKED")
observer:RegisterEvent("ADDON_ACTION_FORBIDDEN")
observer:SetScript("OnEvent", function(_, _, reportedAddon)
    if not addon.IsEnabledForPlayer() then return end

    local name = type(reportedAddon) == "string" and reportedAddon ~= "" and reportedAddon or nil
    local key = name or false
    local now = GetTime()
    local lastNotice = lastNoticeByAddon[key]
    if lastNotice and now - lastNotice < noticeCooldown then return end
    lastNoticeByAddon[key] = now

    local attribution = name and (" attributed to |cffffffff" .. name:gsub("|", "||") .. "|r") or " without naming an addon"
    local message = "|cffff4747[Druid Gamepad Layers]|r WoW blocked an action" .. attribution
        .. ". |cffffd200If gamepad controls stop responding, type /reload when safe.|r"
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(message)
    else
        print(message)
    end

    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING and (not lastSoundAt or now - lastSoundAt >= soundCooldown) then
        lastSoundAt = now
        PlaySound(SOUNDKIT.RAID_WARNING, "SFX")
    end
end)
