-- Destroying items: fewer questions, and the throw-away list, whose items are destroyed
-- as you loot them. An item gets on the list by the popup's third button.
local _, AL = ...
local db = AutoLazyDB
AutoLazyTrash = AutoLazyTrash or {} -- restored first: LoadSavedVariablesFirst
local trash = AutoLazyTrash         -- item ID -> true, this character's list
local info = {}                     -- the one item buffer

-- The ID and quality of the item on the cursor, when it comes from your bags (its slot is
-- locked) and is no quest item and starts no quest. Anything else always asks.
local function Held()
    local kind, id = GetCursorInfo()
    if kind ~= "item" then return end
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if C_Container.GetContainerItemInfo(bag, slot, info) and info.isLocked and info.itemID == id then
                local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
                if quest.isQuestItem or quest.questID then return end
                return id, info.quality
            end
        end
    end
end

-- The game's row of three buttons starts 28 from the popup's left edge, over the warning
-- icon (12 to 76: StaticPopup.xml:65, StaticPopup.lua:1711). Narrower buttons in a wider
-- popup start at 82, as clear of it as the row of two. The next StaticPopup_Show sets every
-- width and anchor again; until then maxWidthSoFar keeps the game from narrowing it.
local function Fit()
    local dialog = StaticPopup_FindVisible("DELETE_ITEM")
    local name = dialog and dialog:GetName()
    if not name or not _G[name .. "Button3"]:IsShown() then return end
    for i = 1, 3 do _G[name .. "Button" .. i]:SetWidth(100) end
    _G[name .. "Button1"]:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -63, 16)
    dialog:SetWidth(490)
    dialog.maxWidthSoFar = 490
end

local on = {}

-- UIParent shows its popup first: it registers the event at load (UIParent.lua:99, 358).
-- The event is the last thing the client does with a drop (WoW.exe 0x495300), so the item
-- can be destroyed inside it. Shift keeps the question, and with it the "always" button.
function on.DELETE_ITEM_CONFIRM(name, quality)
    if quality >= 3 then
        if not db.noTyping then return end
        StaticPopup_Hide("DELETE_GOOD_ITEM")
        StaticPopup_Show("DELETE_ITEM", name)
    elseif quality <= db.destroyUpTo and not IsShiftKeyDown() and Held() then
        DeleteCursorItem()
        StaticPopup_Hide("DELETE_ITEM")
    else
        Fit()
    end
end

-- The third button (StaticPopup.lua:1705, 1984), for grey and white items only: the greens
-- of one ID differ ("of the Owl").
local popup = StaticPopupDialogs.DELETE_ITEM
popup.button3 = "Yes, always"
function popup.DisplayButton3()
    local id, quality = Held()
    return id and quality and quality <= 1
end
function popup.OnAlt()
    local id = Held()
    if not id then return end
    local _, _, link = GetCursorInfo()
    trash[id] = true
    DeleteCursorItem()
    print("AutoLazy: " .. link .. " is thrown away from now on when you loot it. The list is in /autolazy.")
end

-- GAP: no event names an item you receive. A DLL should fire ITEM_RECEIVED(itemID, quantity).
-- Only the "You receive loot" lines count, so what you buy, make, trade for or take from the
-- mail stays. The line with a count first: the other would take "x2" into the link.
local function Pattern(format)
    local p = string.gsub(format, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    p = string.gsub(p, "%%s", "(.+)")
    return "^" .. string.gsub(p, "%%d", "(%%d+)") .. "$"
end
local MANY, ONE = Pattern(LOOT_ITEM_SELF_MULTIPLE), Pattern(LOOT_ITEM_SELF)

local events = CreateFrame("Frame")
local pending = {} -- item ID -> how many were looted and are still to go
local expires = 0  -- a count that found no item (you used it first) must not take a later one

-- Destroys as many as you looted, never more, so a stack you already had stays. The split
-- takes any count up to the whole stack, and the delete empties the cursor at once
-- (WoW.exe 0x4F9F70, 0x4897B0). With something on your cursor it waits for the next event.
local function ThrowAway()
    if GetTime() > expires then table.wipe(pending) end
    if next(pending) then
        if CursorHasItem() or GetCursorInfo() or SpellIsTargeting() then return end
        for bag = 0, 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local item = C_Container.GetContainerItemInfo(bag, slot, info)
                local left = item and not item.isLocked and pending[item.itemID]
                if left then
                    local id, link, count = item.itemID, item.hyperlink, math.min(left, item.stackCount)
                    SplitContainerItem(bag, slot, count)
                    local _, held = GetCursorInfo()
                    if held == id then
                        DeleteCursorItem()
                        pending[id] = left > count and left - count or nil
                        print("AutoLazy threw away " .. link .. (count > 1 and " x" .. count or "") .. ".")
                    end
                end
            end
        end
    end
    if not next(pending) then
        events:UnregisterEvent("BAG_UPDATE_DELAYED")
        events:UnregisterEvent("CURSOR_CHANGED")
    end
end
on.BAG_UPDATE_DELAYED, on.CURSOR_CHANGED = ThrowAway, ThrowAway

function on.CHAT_MSG_LOOT(text)
    if not next(trash) then return end
    local link, count = string.match(text, MANY)
    link = link or string.match(text, ONE)
    local id = link and C_Item.GetItemInfoInstant(link)
    if not id or not trash[id] then return end
    pending[id] = (pending[id] or 0) + (tonumber(count) or 1)
    expires = GetTime() + 60
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("CURSOR_CHANGED")
    C_Timer.After(0, ThrowAway) -- the item may be in the bags before its line
end

events:RegisterEvent("DELETE_ITEM_CONFIRM")
events:RegisterEvent("CHAT_MSG_LOOT")
events:SetScript("OnEvent", function(_, event, a1, a2) on[event](a1, a2) end)

-- The page's Show button: the list, where a click takes an item off it.
local function Keep(id) trash[id] = nil; pending[id] = nil end
function AL.TrashMenu(button)
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:SetScrollMode(400)
        root:CreateTitle(next(trash) and "Click an item to keep it again" or "Nothing on the list yet")
        for id in pairs(trash) do root:CreateButton(C_Item.GetItemNameByID(id) or "Item " .. id, Keep, id) end
    end)
end
