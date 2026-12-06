-- ChatLinks.lua: clickable event links in chat (and the link in the chat
-- line SDM prints for an officer's new post in Guild News).
--
-- Chat can only carry the game's own link types, so an event goes out as
-- plain text everyone can read: "[SDM Event: Molten Core, Sat 5 Dec, 8:00 PM]
-- (sdm 0ABCDEF0-3)". Members with SDM see that text turned into a link (a
-- chat filter, on their screen only); clicking it opens the event in SDM.
-- Links use the game's "addon" link type, which the default UI hands to
-- addons. Text from 0.3.0 ("[SDM Gig: ...]") still works.
local _, ns = ...
local Lib = LibGuildSync

local ChatLinks = {}
ns.ChatLinks = ChatLinks

local PATTERN = "%[SDM (%a+): ([^%]]-)%] %(sdm (%x+)%-(%d+)%)"
local LINK = "|cffb7e75b|Haddon:SDM:gig:%s:%s|h[SDM Event: %s]|h|r"
local WORDS = { Event = true, Gig = true }

function ChatLinks.Text(item)
    local gig = item.gig
    local title = gig.ti:gsub("[%[%]]", "")
    return ("[SDM Event: %s, %s] (sdm %s)"):format(title, ns.When(gig.at), ns.Events.Code(item))
end

-- Into the open chat box, or a new guild message ready to send.
function ChatLinks.Insert(item)
    local text = ChatLinks.Text(item)
    local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if box and box:IsShown() then
        box:Insert(text)
        return
    end
    local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
    if open then
        ns.Try(open, "/g " .. text)
    end
end

-- Turns the plain text into a link, on this screen only.
function ChatLinks.Linkify(message)
    if type(message) ~= "string" or not message:find("[SDM ", 1, true) then
        return message
    end
    return (message:gsub(PATTERN, function(word, text, tail, id)
        if not WORDS[word] then
            return nil
        end
        return LINK:format(tail, id, text)
    end))
end

local function Filter(_, _, message, ...)
    if issecretvalue and issecretvalue(message) then
        return false
    end
    local linked = ChatLinks.Linkify(message)
    if linked ~= message then
        return false, linked, ...
    end
    return false
end

-- A click on one of our links.
local lastOpen = 0
function ChatLinks.Open(link)
    if type(link) ~= "string" then
        return
    end
    -- an officer's post in Guild News (the chat line SDM prints for a new one)
    local post = ns.News.LinkedPost(link)
    if post then
        if GetTime() - lastOpen >= 0.3 and ns.UI and ns.UI.ShowPost then
            lastOpen = GetTime()
            ns.UI.ShowPost(post)
        end
        return
    end
    -- a poll (the chat line SDM prints for a new one)
    local poll = ns.Polls.Linked(link)
    if poll then
        if GetTime() - lastOpen >= 0.3 and ns.UI and ns.UI.ShowPoll then
            lastOpen = GetTime()
            ns.UI.ShowPoll(poll)
        end
        return
    end
    local tail, id = link:match("^addon:SDM:gig:(%x+):(%d+)")
    if not tail or GetTime() - lastOpen < 0.3 then
        return
    end
    lastOpen = GetTime()
    local item = ns.Events.FindByCode(tail, id)
    if not item then
        ns.Print("That event is over or was removed.")
        return
    end
    if ns.UI and ns.UI.ShowEvent then
        ns.UI.ShowEvent(item.key)
    end
end

local CHANNELS = { "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_COMMUNITIES_CHANNEL", "CHAT_MSG_SAY" }

function ChatLinks.Init()
    local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if add then
        for _, event in ipairs(CHANNELS) do
            ns.Try(add, event, Filter)
        end
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link)
            ChatLinks.Open(link)
        end, ChatLinks)
    end
    if SetItemRef then
        hooksecurefunc("SetItemRef", function(link)
            ChatLinks.Open(link)
        end)
    end
end

ns.On("Ready", ChatLinks.Init)
