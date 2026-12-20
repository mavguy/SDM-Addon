-- Keg Wars. Presence, invitations and practice use the existing games tab.
local _,ns=...
local UI,KW,M=ns.UI,ns.KW,ns.KegMatch
local lobby,notice
local function visible()
    return lobby and lobby.tab.showKeg and lobby.tab:IsVisible() and lobby:IsVisible() and UI.IsOpen()
end
local function label(parent,x,y,w,msg,color,font,align)
    local s=UI.Text(parent,font or "GameFontHighlight",color or "white",align)
    s:SetPoint("TOPLEFT",x,-y)
    s:SetWidth(w)
    s:SetText(msg)
    return s
end
local function scores(p)
    local rows=KW.Board(p.period)
    local mine,rank
    local main=ns.MainOf(ns.playerGUID)
    for i,row in ipairs(rows) do
        row.person=row.guid
        if row.guid==main then mine,rank=row,i end
    end
    UI.ShowGameScores(p,rows,mine,rank,p.prev==p.period)
    p.prev=p.period
end
local function accept()
    if KW.Accept() and not visible() then UI.Show("games","keg") end
end
local function timeLeft()
    return math.max(0,(KW.match.deadline or 0)-LibGuildSync.Now()).."s"
end
local function prompt(parent,small)
    local p=UI.Panel(parent,ns.COLORS.bg,ns.COLORS.bronze)
    p:SetSize(336,small and 107 or 128)
    UI.KegIcon(p,"blue",43):SetPoint("TOPLEFT",10,-10)
    p.who=label(p,61,12,268,"","gold","GameFontNormal")
    p.when=label(p,61,34,268,"","white","GameFontHighlightSmall")
    p.yes=UI.FlatButton(p,"Accept",146,29,accept)
    p.yes:SetPoint("BOTTOMLEFT",14,13)
    p.yes:SetSelected(true)
    p.no=UI.FlatButton(p,"Decline",146,29,function()
        if KW.match.phase=="incoming" or (not small and not KW.match.game) then KW.Leave() end
    end)
    p.no:SetPoint("BOTTOMRIGHT",-14,13)
    p:Hide()
    return p
end
local function showPrompt(p)
    local m=KW.match
    local incoming=m.phase=="incoming"
    p.who:SetText(ns.NameOf(m.peer))
    local msg=incoming and "Keg Wars challenge" or m.phase=="outgoing" and "Waiting for a reply" or "Starting duel"
    p.when:SetText(msg.."  ·  "..timeLeft())
    p.yes:SetShown(incoming)
    p.yes:SetEnabled(incoming and KW.Available())
    p.no:SetText(incoming and "Decline" or "Cancel")
    p:Show()
end
local function popup()
    local show=KW.match.phase=="incoming" and KW.Available() and not visible() and not UI.DialogShown()
    if show then
        if not notice then
            notice=prompt(UIParent,true)
            notice:SetFrameStrata("DIALOG")
            notice:SetPoint("TOP",0,-126)
            UI.KegNotice=notice
        end
        showPrompt(notice)
    elseif notice then notice:Hide() end
end
local function buildRow(row)
    row.name=UI.Text(row)
    row.name:SetPoint("LEFT",5,0)
    row.name:SetWidth(209)
    row.name:SetWordWrap(true)
    if row.name.SetMaxLines then row.name:SetMaxLines(2) end
    row.challenge=UI.FlatButton(row,"Challenge",106,25,function()
        if row.item then KW.Challenge(row.item.guid) end
    end)
    row.challenge:SetPoint("RIGHT",-4,0)
    row.status=UI.Text(row,"GameFontHighlightSmall","muted","RIGHT")
    row.status:SetPoint("RIGHT",-12,0)
    UI.Tip(row,function() return row.item.name end,function()
        if row.item.rank==3 then return "SDM detected. No recent Keg Wars reply." end
        return row.item.rank==2 and "This player is busy." or "Online with Keg Wars."
    end)
end
local function drawRow(row,item)
    row.name:SetText(ns.ColoredName(item.guid))
    row.name:SetFontObject("GameFontHighlight")
    if row.name.IsTruncated and row.name:IsTruncated() then row.name:SetFontObject("GameFontHighlightSmall") end
    row.challenge:SetShown(item.rank==1)
    row.challenge:SetEnabled(item.rank==1 and KW.Available() and KW.match.phase=="idle")
    row.status:SetShown(item.rank~=1)
    row.status:SetText(item.rank==2 and "Busy" or "SDM only")
end
local function buildPlayers(p)
    local left=UI.Panel(p.home)
    left:SetPoint("TOPLEFT")
    left:SetSize(356,438)
    label(left,12,12,225,"Online monkeys","gold","GameFontNormalLarge")
    p.count=label(left,233,16,110,"","acidLight","GameFontHighlightSmall","RIGHT")
    UI.GameLine(left,40)
    p.players=UI.List(left,36,buildRow,drawRow)
    p.players:SetPoint("TOPLEFT",8,-46)
    p.players:SetSize(340,324)
    p.players.emptyMessage="No other SDM players online yet."
    UI.GameLine(left,377)
    p.hint=label(left,10,389,336,"","muted","GameFontHighlightSmall","CENTER")
    p.request=prompt(left)
    p.request:SetPoint("CENTER")
end
local function buildSide(p)
    local side=UI.GameSide(p.home,"KegTitle")
    label(side,12,101,280,"Guild duels","gold","GameFontNormal")
    UI.Tip(side.help,"Keg Wars","Challenge an online guildmate. Your opponent has 30 seconds to accept. First shot is random. Take turns until one fort falls. You have three minutes per turn.\n\nDrag from your cannon to aim, or drag in the sky to adjust. Hit the round target for bonus damage. Catch a supply crate to repair.\n\nOnly finished guild duels count. Leaving or timing out cancels the duel. Practice is private.")
    UI.KegIcon(side,"flint",61):SetPoint("TOPLEFT",14,-141)
    label(side,88,145,248,"Captain Flint","white","GameFontNormal")
    label(side,88,167,248,"Deadeye  ·  Practice only","gold","GameFontHighlightSmall")
    p.practice=UI.FlatButton(side,"Practice",247,32,function() KW.Practice() end)
    p.practice:SetPoint("TOPLEFT",88,-194)
    UI.Tip(p.practice,"Practice","Play against Captain Flint. Practice never changes the guild scoreboard.")
    UI.GameScores(p,side,scores,function()
        return "Wins and losses in completed guild duels. Linked characters share their main’s score."
    end,"No guild duels yet.","Duel scores")
end
function UI.BuildKeg(tab)
    local p=CreateFrame("Frame",nil,tab)
    p.tab=tab
    p:SetPoint("TOPLEFT",0,-34)
    p:SetPoint("BOTTOMRIGHT")
    p.home=CreateFrame("Frame",nil,p)
    p.home:SetAllPoints()
    buildPlayers(p)
    buildSide(p)
    p:SetScript("OnHide",function() UI.PauseKeg(p) end)
    lobby=p
    return p
end
function UI.PauseKeg(p)
    if p.arena then UI.StopKegArena(p.arena) end
    if KW.match.phase=="incoming" then C_Timer.After(0,popup) end
end
function UI.RefreshKeg(p,e)
    popup()
    local m=KW.match
    local playing=KW.practice or m.game
    p.home:SetShown(not playing)
    if playing then
        if not p.arena then p.arena=UI.BuildKegArena(p) end
        p.arena:Show()
        UI.RefreshKegArena(p.arena,e)
        return
    end
    if p.arena then UI.StopKegArena(p.arena) p.arena:Hide() end
    local idle=m.phase=="idle"
    p.players:SetShown(idle)
    p.request:SetShown(not idle)
    if not idle then showPrompt(p.request) end
    p.practice:SetEnabled(idle and KW.Available())
    if idle then
        KW.Poll()
        local rows=KW.Online()
        local ready=0
        for _,r in ipairs(rows) do if r.rank==1 then ready=ready+1 end end
        p.count:SetText(ready.." ready")
        p.players:SetItems(rows,true)
    end
    p.hint:SetText(not KW.Available() and "Challenges paused." or m.status or
        (idle and "Challenge a guildmate or practice with Flint." or "Only completed guild duels count."))
    scores(p)
end
function UI.CheckKeg(p)
    if not p then return end
    if KW.practice or KW.match.game then
        if p.arena and p.arena.blocked~=not KW.Available() then UI.RefreshKeg(p) end
    else UI.RefreshKeg(p) end
end
ns.On("KegChanged",function(e)
    if visible() then UI.RefreshKeg(lobby,e) else popup() end
end)
ns.On("KegClock",function()
    if visible() then
        if KW.match.game and lobby.arena then UI.KegTurn(lobby.arena)
        elseif M.busy(KW.match) then showPrompt(lobby.request) end
    else popup() end
end)
