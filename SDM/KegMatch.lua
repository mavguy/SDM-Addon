-- KegMatch.lua. One turn-based duel. No UI, network or saved variables.
-- Both clients simulate the entire match locally. Only the agreed seed,
-- inputs, acknowledgments and invitation controls go on the wire.
local _, ns = ...
local K, M = ns.Keg, {}
ns.KegMatch = M

local INVITE, CONNECT, RETRY, ACK, TURN = 30, 24, 3, 45, 180
M.inviteSeconds = INVITE
function M.new()
    return { phase="idle", seen={}, receipts={} }
end
function M.canShoot(m)
    return m.phase=="play" and not m.pending and m.game.side==m.mine and m.game.winner==0
end
function M.busy(m)
    return m.phase~="idle" and m.phase~="finished"
end

-- Each field is an unsigned decimal. No payload can specify a winner or edit HP.
local function packet(op,id,t,a,b,c)
    return table.concat({op,id,t or 0,a or 0,b or 0,c or 0},":")
end
local function parse(s)
    if type(s)~="string" or #s>68 then return end
    local op,id,t,a,b,c=s:match("^([ICDRBYSAQ]):(%d+):(%d+):(%d+):(%d+):(%d+)$")
    if not op or #id>10 or #t>10 or #a>10 or #b>10 or #c>10 then return end
    id,t,a,b,c=tonumber(id),tonumber(t),tonumber(a),tonumber(b),tonumber(c)
    if id<1 or id>2147483646 or s~=packet(op,id,t,a,b,c) then return end
    return op,id,t,a,b,c
end
local function validID(n)
    return type(n)=="number" and n>=1 and n<=2147483646 and math.floor(n)==n
end
local function copy(o)
    if type(o)~="table" then return o end
    local r={}
    for k,v in pairs(o) do r[k]=copy(v) end
    return r
end
local function send(e,to,text)
    e.sent[#e.sent+1]={to=to,text=text}
end
local function set(m,e,phase,deadline,status)
    m.phase,m.deadline,m.status=phase,deadline,status
    m.pending,m.retry=nil,nil
    e.changed=true
end
local function repeatSend(m,e,now,text)
    m.pending,m.retry=text,now+RETRY
    send(e,m.peer,text)
end
local function reset(m,e,why)
    set(m,e,"idle",nil,why)
    m.game,m.peer,m.mine,m.id,m.seed,m.start,m.last=nil,nil,nil,nil,nil,nil,nil
end
local function finish(m,e,now)
    if m.game.winner==0 then return end
    set(m,e,"finished")
    e.result={id=m.id,peer=m.peer,won=m.game.winner==m.mine,at=now,side=m.mine}
end
local function start(m,e,now)
    m.game=K.new(m.seed,1+m.seed%2)
    set(m,e,"play",now+TURN)
end
function M.resolve(g,e,a,p,k)
    if not K.valid(g,a,p,k) then return end
    e.before=copy(g)
    K.fire(g,a,p,k)
    e.shot=K.commit(g)
    return true
end
local function fire(m,e,now,a,p,k)
    if not M.resolve(m.game,e,a,p,k) then return end
    set(m,e,"play",now+TURN)
    return true
end
-- Both sides credit the realm day of the terminal hit, even if its receipt
-- arrives after midnight. HP is compared against our own simulation.
local function receipt(m,turn,now)
    local g=m.game
    return packet("A",m.id,turn,g.forts[1].hp,g.forts[2].hp,g.winner~=0 and now or 0)
end
local function clean(m,now)
    for key,untilTime in pairs(m.seen) do
        if now>=untilTime then m.seen[key]=nil end
    end
    for key,r in pairs(m.receipts) do
        if now>=r.expires then m.receipts[key]=nil end
    end
end

local function receive(m,e,now,peer,text,seed,blocked)
    local op,id,t,a,b,c=parse(text)
    if not op or not peer then return end
    local key=peer.."/"..id
    if op=="Q" and t+a+b+c==0 then m.seen[key]=now+INVITE+10 end
    if op=="I" then
        if t<=now-INVITE or t>now+5 or a+b+c~=0 or m.seen[key] then return end
        m.seen[key]=now+INVITE+10
        if blocked or M.busy(m) or m.phase=="finished" then
            send(e,peer,packet("B",id))
            return
        end
        if not validID(seed) then return end
        m.peer,m.mine,m.id,m.start,m.seed=peer,2,id,t,seed
        set(m,e,"incoming",math.min(now,t)+INVITE)
        return
    end
    -- A lost final receipt can be retried after either player closed the board.
    local r=m.receipts[key]
    if op=="S" and r and r.text==text then
        send(e,peer,r.ack)
        return
    end
    if m.peer~=peer or m.id~=id or not M.busy(m) then return end
    if op=="Q" and t+a+b+c==0 then
        reset(m,e,m.game and "Opponent left. No score." or "Challenge canceled.")
    elseif op=="D" or op=="B" then
        if m.phase=="outgoing" and t+a+b+c==0 then
            reset(m,e,op=="D" and "Challenge declined." or "Opponent is busy.")
        end
    elseif op=="C" and m.mine==1 and t==m.start and validID(a) and b+c==0 then
        if m.phase=="outgoing" then
            m.seed=a
            set(m,e,"ready",now+CONNECT)
            repeatSend(m,e,now,packet("R",id,t,a))
        elseif m.phase=="ready" and m.seed==a then
            send(e,peer,m.pending)
        end
    elseif op=="R" and m.mine==2 and t==m.start and a==m.seed and b+c==0 then
        if m.phase=="accepting" then start(m,e,now) end
        if m.phase=="play" then send(e,peer,packet("Y",id,t,a)) end
    elseif op=="Y" and m.phase=="ready" and t==m.start and a==m.seed and b+c==0 then
        start(m,e,now)
    elseif op=="S" then
        -- A legal first shot also confirms the ready handshake. A reply to
        -- our move proves delivery even if its separate receipt was lost.
        if m.phase=="ready" and m.seed%2==1 and t==1 then
            local g=K.new(m.seed,2)
            if K.valid(g,a,b,c) then start(m,e,now) end
        end
        local g=m.game
        if m.phase~="play" or g.side==m.mine or g.turn~=t or g.winner~=0 then return end
        if not fire(m,e,now,a,b,c) then return end
        local ack=receipt(m,t,now)
        m.receipts[key]={text=text,ack=ack,expires=now+ACK+10}
        send(e,peer,ack)
        finish(m,e,now)
    elseif op=="A" and m.phase=="play" and m.pending and t==m.last then
        local terminal=m.game.winner~=0
        if text==receipt(m,t,c) and (not terminal or (c>=m.deadline-ACK-3 and c<=now+3)) then
            set(m,e,"play",now+TURN)
            finish(m,e,c)
        else
            send(e,peer,packet("Q",id))
            reset(m,e,"Shots disagreed. Match canceled.")
        end
    end
end

-- All side effects are returned to the host. A host may display the flight
-- after the turn is resolved without blocking network progress.
function M.apply(m,op,now,peer,a,b,c)
    local e={sent={}}
    clean(m,now)
    if m.deadline and now>=m.deadline then
        if m.phase~="incoming" then send(e,m.peer,packet("Q",m.id)) end
        reset(m,e,m.phase=="play" and "Match timed out. No score." or "Challenge expired.")
        if op~="receive" then return e end
    end
    if op=="receive" then
        receive(m,e,now,peer,a,b,c)
    elseif op=="invite" and m.phase=="idle" and peer and validID(a) then
        m.id,m.peer,m.mine,m.start=a,peer,1,now
        set(m,e,"outgoing",now+INVITE)
        repeatSend(m,e,now,packet("I",a,now))
    elseif op=="accept" and m.phase=="incoming" then
        set(m,e,"accepting",now+CONNECT)
        repeatSend(m,e,now,packet("C",m.id,m.start,m.seed))
    elseif op=="shoot" and M.canShoot(m) then
        if fire(m,e,now,a,b,c) then
            m.last,m.deadline=e.shot.turn,now+ACK
            repeatSend(m,e,now,packet("S",m.id,m.last,a,b,c))
        end
    elseif op=="leave" or op=="offline" then
        if M.busy(m) and op=="leave" then
            send(e,m.peer,packet(m.phase=="incoming" and "D" or "Q",m.id))
        end
        reset(m,e,op=="offline" and "Opponent disconnected. No score." or nil)
    elseif op=="tick" and m.retry and now>=m.retry then
        repeatSend(m,e,now,m.pending)
    end
    return e
end
return M
