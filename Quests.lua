-- Shift at a quest giver: every complete quest is turned in, the biggest first;
-- then the offered quests, those you carry the items for first, are taken (an
-- accept page is accepted); the reward chosen last time for that quest; with no
-- quest left, an NPC's only gossip option is chosen. A banker opens the bank
-- without Shift.
local _, AL = ...
local db = AutoLazyDB
AutoLazyRewards = AutoLazyRewards or {} -- restored first: LoadSavedVariablesFirst
local rewards = AutoLazyRewards      -- quest ID -> the reward item this character chose last time

local npc, lastStep = nil, 0         -- the quest giver of our last step, and when
local refused = {}                   -- offers that would not go: an accept that failed, a turn-in not ready
local loading = {}                   -- quests whose objectives were asked for
local repeatNpc, repeatQuest         -- the last turn-in, by hand or by Shift
local completing, completingQuest    -- the quest giver and the quest of the open reward page

local function Shift() return IsLeftShiftKeyDown() or IsRightShiftKeyDown() end
-- The open quest window's own: a creature, object, item or sharing player
-- (### C_QuestLog.GetQuestDialogInfo()); gossip is not a quest window.
local function Giver()
    local dialog = C_QuestLog.GetQuestDialogInfo()
    return dialog and dialog.questGiverGUID or UnitGUID("npc")
end
local function DialogQuest()
    local dialog = C_QuestLog.GetQuestDialogInfo()
    return dialog and dialog.questID
end
local function Step() npc, lastStep = Giver(), GetTime() end

-- A step is ours while Shift is down, or at the same quest giver within 2 s of our
-- last one. UNVERIFIED: that 2 s covers the server's answer.
local function Ours()
    if not db.shiftQuests then return false end
    return Shift() or (npc ~= nil and npc == Giver() and GetTime() - lastStep <= 2)
end

-- How many items a quest asks for; nil while its data is not cached (it is asked
-- for, so the next visit can rank it). With `carried`, nil also unless every
-- objective is an item already in the bags.
local function Items(questID, carried)
    local details = C_QuestLog.GetQuestDetails(questID)
    if not details then
        if not loading[questID] then
            loading[questID] = true
            C_QuestLog.RequestLoadQuestByID(questID)
        end
        return
    end
    local total, list = 0, details.requirements
    if carried and #list == 0 then return end
    for i = 1, #list do
        local need = list[i]
        if need.kind == "item" then
            if carried and C_Item.GetItemCount(need.id) < need.count then return end
            total = total + need.count
        elseif carried then
            return
        end
    end
    return total
end

-- The list's best quest: the last turn-in here first (an offer only with its
-- items in the bags), then the most items (an offer counts them only when you
-- carry them all); a tie or no data keeps the list order.
local function Best(list, offers)
    local here = repeatNpc == Giver() and repeatQuest
    local best, bestIndex, bestScore
    for i = 1, #list do
        local quest = list[i]
        local id = quest.questID
        if (offers and not refused[id]) or (not offers and quest.isComplete) then
            local items = Items(id, offers)
            local score = items or 0
            if id == here and (items or not offers) then score = math.huge end
            if not best or score > bestScore then best, bestIndex, bestScore = id, i, score end
        end
    end
    return best, bestIndex
end

-- `greeting`: a quest greeting window, picked by place in the list (the stock
-- selectors); else gossip, by quest ID (### C_GossipInfo.SelectActiveQuest).
-- True when a quest was picked.
local function Pick(greeting)
    local quest, index = Best(C_GossipInfo.GetActiveQuests(), false)
    if quest then
        Step()
        if greeting then SelectActiveQuest(index) else C_GossipInfo.SelectActiveQuest(quest) end
        return true
    end
    quest, index = Best(C_GossipInfo.GetAvailableQuests(), true)
    if quest then
        Step()
        if greeting then SelectAvailableQuest(index) else C_GossipInfo.SelectAvailableQuest(quest) end
        return true
    end
end

-- The player's own choice, and ours, is the one taken next time, on later days too.
hooksecurefunc("GetQuestReward", function(choice)
    if choice and completingQuest and GetNumQuestChoices() > 1 then
        rewards[completingQuest] = GetQuestItemID("choice", choice)
    end
end)

local BANKER = 6 -- the icon type of a bank option (### Gossip, its icon table)
-- A banker with nothing but the bank to offer: no quest, one option, the bank's.
local function BankOnly()
    if C_GossipInfo.GetNumOptions() ~= 1 or C_GossipInfo.GetNumActiveQuests() > 0
        or C_GossipInfo.GetNumAvailableQuests() > 0 then return false end
    return C_GossipInfo.GetOptions()[1].icon == BANKER
end

local on = {}
-- No quest to pick: an NPC's only option (a flight master, a vendor) is chosen
-- (### C_GossipInfo.SelectOptionByIndex); of several, none. A banker's only
-- option, the bank, needs no Shift (the user's wish, 2026-12-09).
function on.GOSSIP_SHOW()
    if not db.shiftQuests then return end
    if Shift() then
        if Pick(false) then return end
        if C_GossipInfo.GetNumOptions() == 1 then C_GossipInfo.SelectOptionByIndex(1) end
    elseif BankOnly() then
        C_GossipInfo.SelectOptionByIndex(1)
    end
end
function on.QUEST_GREETING() if db.shiftQuests and Shift() then Pick(true) end end

-- An accept page is accepted. Until QUEST_ACCEPTED says it went, the quest counts
-- as refused, so an accept that fails (a full quest log) is not tried again.
function on.QUEST_DETAIL()
    local quest = DialogQuest()
    if not (quest and Ours()) then return end
    refused[quest] = true
    Step()
    AcceptQuest()
end

function on.QUEST_ACCEPTED(_, questID) refused[questID] = nil end

-- A turn-in page that cannot be completed (an offer whose items you lack) stops
-- the chain, and that offer is not picked again until it is turned in.
function on.QUEST_PROGRESS()
    if not Ours() then return end
    if IsQuestCompletable() then Step(); return CompleteQuest() end
    local quest = DialogQuest()
    if quest then refused[quest] = true end
end

function on.QUEST_COMPLETE()
    completing, completingQuest = Giver(), DialogQuest()
    if not Ours() then return end
    local n = GetNumQuestChoices()
    if n <= 1 then Step(); return GetQuestReward(n) end -- as QuestFrame.lua does: 0 with no choice
    local want = rewards[completingQuest]
    for i = 1, n do
        if want and GetQuestItemID("choice", i) == want then Step(); return GetQuestReward(i) end
    end
end

function on.QUEST_TURNED_IN(questID)
    repeatNpc, repeatQuest = completing or Giver(), questID
    refused[questID] = nil
end

-- The server's list of completed quests, sent at login and after each turn-in, leaves
-- the repeatable ones out (Quest.md "Completed quests"): a quest on it never comes back.
function on.QUEST_QUERY_COMPLETE()
    for quest in pairs(rewards) do
        if C_QuestLog.IsQuestFlaggedCompleted(quest) then rewards[quest] = nil end
    end
end

local events = CreateFrame("Frame")
for name in pairs(on) do events:RegisterEvent(name) end
events:SetScript("OnEvent", function(_, event, a1, a2) on[event](a1, a2) end)
