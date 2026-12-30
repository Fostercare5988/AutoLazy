-- AutoLazy: farm-item rolls, bind-on-pickup warnings, quiet roll chat, destroying items, Shift
-- quests and gossip, and one tray for the minimap buttons. Its page in ClassicAPI's
-- Settings window (AddOn Options, /autolazy, or /al when no other addon has it).
-- Doc headings are ClassicAPI's docs/api; "FrameXML" is the client's own code.
if not CLASSIC_API_VERSION then error("AutoLazy needs ClassicAPI.", 0) end

local _, AL = ...
AutoLazyDB = AutoLazyDB or {} -- restored first: LoadSavedVariablesFirst
local db = AutoLazyDB

local function Choices(...)
    local choices = Settings.CreateControlTextContainer()
    for i = 1, select("#", ...), 2 do
        local value, label = select(i, ...)
        choices:Add(value, label)
    end
    return choices:GetData()
end
local function RollChoices() return Choices("MANUAL", "Manual", "NEED", "Need", "GREED", "Greed", "PASS", "Pass") end
local function DestroyChoices() return Choices(-1, "Off", 0, "Grey", 1, "Up to white", 2, "Up to green") end

-- The page in play order: a section header, a switch { key, label, tip, default },
-- a choice { key, label, tip, default, choices }, or a function that adds its own row.
local PAGE = {
    "Loot",
    { "roll", "Auto-roll farm items", "Inside their instance, rolls on the items below the way you choose. Every other item is left to you.", true },
    { "rollSand", "Corrupted Sand", "The Black Morass.", "PASS", RollChoices },
    { "rollBijous", "Bijous", "Zul'Gurub.", "NEED", RollChoices },
    { "rollCoins", "Coins", "Zul'Gurub.", "NEED", RollChoices },
    { "rollScarabs", "Scarabs", "Ruins of Ahn'Qiraj.", "MANUAL", RollChoices },
    { "rollScraps", "Wartorn Scraps", "Naxxramas: cloth, leather, chain and plate.", "MANUAL", RollChoices },
    { "confirmBind", "Accept bind-on-pickup", "Accepts the \"will bind to you\" warning when you loot or roll, anywhere.", true },
    { "hideRollChat", "Hide roll spam", "Roll lines leave chat. The winner, the items you receive and money stay.", true },
    "Destroying items",
    { "destroyUpTo", "Destroy without asking", "An item of this quality from your bags is destroyed as soon as you drop it outside them. Quest items always ask. Hold Shift while you drop it to be asked anyway.", 0, DestroyChoices },
    { "noTyping", "No typing DELETE", "Blue and better items ask Yes or No, without the word to type.", true },
    function(layout)
        layout:AddInitializer(CreateSettingsButtonInitializer("Throw-away list", "Show", function(self) AL.TrashMenu(self) end,
            "Items this character throws away as you loot them. To add a grey or white one, drop it outside your bags and choose \"Yes, always\". What you already carry, buy or get by mail stays.", true))
    end,
    "Quests",
    { "shiftQuests", "Shift quests and gossip", "Hold Shift when a quest giver opens: every complete quest is turned in, the biggest first, and every offered quest is accepted. A reward is taken when there is one, or the one you chose last time for that quest. An NPC with only one chat option (a flight master, a vendor) opens it. A banker opens the bank without Shift.", true },
    "Minimap",
    { "tray", "Minimap tray", "The other addons' minimap buttons move into one panel, opened by the AutoLazy button. Drag the button to move it; right-click it for this page.", true },
    { "hideRadioLfg", "Hide Pirate Radio and Group Finder", "Their minimap buttons are gone, tray included.", true },
}

-- Fill the defaults now (the features start before the window registers the page),
-- and clear every saved key no row owns (KNOWN_PATTERNS KP-64).
local owned = {}
for _, row in ipairs(PAGE) do
    if type(row) == "table" then
        owned[row[1]] = true
        if db[row[1]] == nil then db[row[1]] = row[4] end
    end
end
for key in pairs(db) do if not owned[key] then db[key] = nil end end

-- What a row runs when its value changes: AL.apply[key](). The rest is read where it is used.
AL.apply = {}

local function Rolling() return db.roll end

local category
SettingsRegistrar:AddRegistrant(function()
    local layout, rollRow
    category, layout = Settings.RegisterVerticalLayoutCategory("AutoLazy")
    for _, row in ipairs(PAGE) do
        if type(row) == "string" then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(row))
        elseif type(row) == "function" then
            row(layout)
        else
            local key, name, tip, default, choices = row[1], row[2], row[3], row[4], row[5]
            local setting = Settings.RegisterAddOnSetting(category, "AutoLazy_" .. key, key, db, type(default), name, default)
            if AL.apply[key] then setting:SetValueChangedCallback(AL.apply[key]) end
            if choices then
                local made = Settings.CreateDropdown(category, setting, choices, tip)
                if choices == RollChoices then made:SetParentInitializer(rollRow, Rolling) end
            else
                local made = Settings.CreateCheckbox(category, setting, tip)
                if key == "roll" then rollRow = made end
            end
        end
    end
    Settings.RegisterAddOnCategory(category)
end)

function AL.OpenPage()
    if category then Settings.OpenToCategory(category:GetID()) end
end

-- /autolazy always; /al too, unless another addon claims it (AtlasLoot does). The chat
-- box runs the first match in SlashCmdList's hash order (FrameXML ChatFrame.lua:2235),
-- so a shared command picks a winner by chance. Asked at login, once every addon is in.
SLASH_AUTOLAZY1 = "/autolazy"
SlashCmdList.AUTOLAZY = AL.OpenPage

local function Claimed(command)
    for key in pairs(SlashCmdList) do
        local i = 1
        while key ~= "AUTOLAZY" and _G["SLASH_" .. key .. i] do
            if strlower(_G["SLASH_" .. key .. i]) == command then return true end
            i = i + 1
        end
    end
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    if not Claimed("/al") then SLASH_AUTOLAZY2 = "/al" end
end)
