-- Keg Wars. Shared Lua 5.1 rules for guild duels and Deadeye practice.
-- No UI, wall clock, global random state, addon messages or combat APIs.
local _, ns = ...
local K = {}
if ns then ns.Keg = K end
local W, H, X, STEP = 1440, 634, 304, 1/120
local floor, max, min, abs, sqrt = math.floor, math.max, math.min, math.abs, math.sqrt
local G, LEN = 424, 88
K.W, K.H, K.X, K.LEN = W, H, X, LEN
K.weapons = {
    {name="Powder keg", stock=-1, damage=26, radius=34},
    {name="Banana split", stock=2, damage=11, radius=20},
    {name="Fireball", stock=1, damage=18, radius=31},
    {name="Saboteur", stock=1, damage=20, radius=27},
    {name="Thunder totem", stock=1, damage=22, radius=38},
}
local function clamp(x,a,b) return min(b,max(a,x)) end
local function integer(x,a,b)
    return type(x)=="number" and x>=a and x<=b and floor(x)==x
end
local function rng(seed)
    return function(lo,hi)
        seed=seed*48271 % 2147483647
        return lo+floor(seed/2147483647*(hi-lo+1))
    end
end
local function roll(g,salt)
    return rng((g.seed + salt*3797 + g.turn*51011)%2147483646+1)
end
local function Wind(g)
    local r=roll(g,11)
    -- The first duel has a forgiving opening. Later gusts force corrections.
    if g.turn==1 then return (g.first==1 and 1 or -1)*r(1,3) end
    local sign= r(0,1)==0 and -1 or 1
    local v=sign*r(2,10)
    if abs(v-g.wind)<4 then v=-v end
    return v
end
local function Supply(g)
    local r=roll(g,4)
    local side=r(0,1)==0 and -1 or 1
    return {x=720+side*r(92,206), y=r(202,308)}
end
local spots={{d=201,h=94},{d=109,h=185}}
local function Fort(y)
    local u={hp=100,spot=spots[1],ground=y,ammo={},burn=0,craters={},hits=0,dealt=0,healed=0}
    for i,v in ipairs(K.weapons) do u.ammo[i]=v.stock end
    return u
end
function K.new(seed,first)
    first=first or 1
    assert(integer(seed,1,2147483646) and integer(first,1,2))
    local r=rng(seed)
    local g={seed=seed,first=first,turn=1,side=first,round=1,winner=0,
        forts={Fort(r(420,466)),Fort(r(415,463))},wind=0}
    g.wind, g.supply = Wind(g),Supply(g)
    return g
end
function K.cannon(g,side)
    return side==1 and X or W-X,g.forts[side].ground-46,side==1 and 1 or -1
end
local function distance(x,side) return side==1 and x or W-x end
local function Solid(g,side,x,y)
    local fort=g.forts[side]
    local d,h=distance(x,side),fort.ground-y
    if d>368 or d<0 then return end
    local part
    if d<225 and h>0 and h <= (d>183 and 140 or (d>150 and 185 or 211)) then
        part="keep"
    elseif d>=225 and d<335 and h>=0 and h<=62 and abs(d-X)<42 then
        return "cannon"
    elseif h<=5 and d<=min(361,365+h*.23) then
        part="rock"
    end
    if not part then return end
    for _,c in ipairs(fort.craters) do
        if (x-c.x)^2+(y-c.y)^2<c.r^2 then return end
    end
    return part
end

local function Impact(g,sim,kind,t,x,y,part)
    local def=K.weapons[kind]
    local target=3-g.side
    local d=distance(x,target)
    local h=g.forts[target].ground-y
    local strength=0
    local spot=g.forts[target].spot
    if part=="keep" then
        local direct=spot and abs(d-spot.d)<=36 and abs(h-spot.h)<=29
        strength=direct and 1.26 or h>143 and .62 or 1
    elseif part=="cannon" then strength=.67
    elseif part=="rock" then strength=clamp(1-max(0,d-215)/250+min(0,h)/200,0,.95) end
    if kind==5 and part then strength=max(strength,h>=-110 and .92 or .5) end
    local amount=floor(def.damage*strength+.5)
    local strike={t=t,x=x,y=y,critical=strength>1,part=part or (d<0 and "long" or "short"),damage=amount,
        r=(part=="keep" or part=="rock") and def.radius or 0}
    sim.hits[#sim.hits+1]=strike
    sim.damage=sim.damage+amount
    sim.duration=max(sim.duration,t)
end

-- All projectiles use one ballistic model. Previewing a shot has no side effects.
-- Store only every fourth position, plus each exact transition and landing.
local function launch(g,shot,angle,power,kind,paths)
    local x,y,dir=K.cannon(g,g.side)
    local a=angle*math.pi/180
    local ax=kind==5 and 0 or g.wind*15.5
    local v=185+6.25*power
    local dx,dy=math.cos(a)*dir,-math.sin(a)
    local supply=g.supply
    local target=3-g.side
    local ground=g.forts[target].ground
    local function trace(t,sx,sy,vx,vy,mode)
        local points
        local function sample()
            if not paths then return end
            local n=#points
            if n>0 and points[n-2]==t then return end
            points[n+1],points[n+2],points[n+3]=t,sx,sy
        end
        local function segment()
            if not paths then return end
            points={}
            shot.paths[#shot.paths+1]={mode=mode,p=points}
            sample()
        end
        segment()
        for step=1,1080 do
            if mode=="glide" then
                local delta=distance(sx,target)-151
                vx=dir*clamp(delta*2.2,-196,196)
                vy=min(211,vy+240*STEP)
            else
                vx,vy=vx+ax*STEP,vy+G*STEP
            end
            t=t+STEP
            sx,sy=sx+vx*STEP,sy+vy*STEP
            if step%4==0 then sample() end
            if supply and (not shot.pick or t<shot.pick) and
                (((sx-supply.x)/46)^2+((sy-supply.y+11)/49)^2<1
                or (abs(sx-supply.x)<=29 and abs(sy-supply.y-45)<26)) then
                shot.pick=t
            end
            if kind==2 and mode=="shell" and vy>=0 then
                sample()
                shot.split=t
                for i=-1,1 do
                    trace(t,sx,sy,vx*(1+i*.068),vy-i*32,"banana")
                end
                return
            end
            local d=distance(sx,target)
            if kind==4 and mode=="shell" and vy>0 and d<=433 and d>8 and sy<ground-62 then
                sample()
                mode="glide"
                shot.chute=t
                vy=61
                segment()
            end
            local part=Solid(g,target,sx,sy)
            if part or sx<0 or sx>W or sy>H+18 or step==1080 then
                sample()
                Impact(g,shot,kind,t,sx,sy,part)
                return
            end
        end
    end
    trace(0,x+dx*LEN,y+dy*LEN,dx*v,dy*v,"shell")
end
local function valid(g,a,p,k)
    return g.winner==0 and not g.pending and integer(a,10,77) and integer(p,15,100)
        and integer(k,1,#K.weapons) and g.forts[g.side].ammo[k]~=0
end
K.valid=valid
function K.trace(g,a,p,k,paths)
    if not valid(g,a,p,k) then return end
    local s={side=g.side,angle=a,power=p,kind=k,turn=g.turn,damage=0,duration=0,hits={},paths={}}
    launch(g,s,a,p,k,paths)
    table.sort(s.hits,function(u,v) return u.t<v.t end)
    s.heal=(s.pick and 12 or 0)+(k==4 and s.damage>=12 and 10 or 0)
    s.burn=k==3 and s.damage>=10 and 2 or 0
    return s
end
function K.fire(g,a,p,k)
    local s=K.trace(g,a,p,k,true)
    if not s then return end
    g.pending=s
    return s
end

-- Apply the flight exactly once. Burn damage happens after the burning side
-- returns fire. A lethal direct hit takes priority over subsequent effects.
function K.commit(g)
    local s=g.pending
    if not s then return end
    g.pending=nil
    local side,other=g.side,3-g.side
    local actor,victim=g.forts[side],g.forts[other]
    if actor.ammo[s.kind]>0 then actor.ammo[s.kind]=actor.ammo[s.kind]-1 end
    if s.damage>0 then actor.hits=actor.hits+1 end
    s.net=min(victim.hp,s.damage)
    actor.dealt=actor.dealt+s.net
    victim.hp=victim.hp-s.net
    for _,hit in ipairs(s.hits) do
        if hit.r>0 then
            -- A breach exposes the high tower. Never show a bullseye over a hole.
            local spot=victim.spot
            if spot and (hit.critical or
                (distance(hit.x,other)-spot.d)^2+(victim.ground-hit.y-spot.h)^2 < (hit.r+13)^2) then
                victim.spot=spot.d==spots[1].d and spots[2] or nil
                if victim.spot then
                    local newX=other==1 and spots[2].d or W-spots[2].d
                    if not Solid(g,other,newX,victim.ground-spots[2].h) then victim.spot=nil end
                end
            end
            victim.craters[#victim.craters+1]={x=hit.x,y=hit.y,r=hit.r}
            if #victim.craters>22 then table.remove(victim.craters,1) end
        end
    end
    s.repair=min(100-actor.hp,s.heal)
    actor.hp=actor.hp+s.repair
    actor.healed=actor.healed+s.repair
    if s.burn>0 then victim.burn=s.burn end
    if s.pick then g.supply=nil g.refill=g.turn+3 end
    s.burnHit=0
    if victim.hp==0 then
        g.winner=side
    elseif actor.burn>0 then
        s.burnHit=min(6,actor.hp)
        actor.hp=actor.hp-s.burnHit
        actor.burn=actor.burn-1
        victim.dealt=victim.dealt+s.burnHit
        if actor.hp==0 then g.winner=other end
    end
    if g.winner==0 then
        g.turn=g.turn+1
        g.side=other
        if g.side==g.first then g.round=g.round+1 end
        g.wind=Wind(g)
        if g.turn==g.refill then g.supply=Supply(g) end
    end
    return s
end

-- Flint considers the same paths and ammunition as the player. Advance
-- this search a few trajectories per frame during the aiming animation.
function K.planner(g)
    if g.pending or g.winner~=0 then return end
    local r=roll(g,79)
    local u,v=g.forts[g.side],g.forts[3-g.side]
    local a,p,score,chosen,answer
    local center=r(26,44)
    local kind,offset,power=1,-1,46
    return function(budget)
        if answer then return answer end
        while kind<=#K.weapons do
            if u.ammo[kind]==0 then
                kind=kind+1
            else
                if budget<=0 then return end
                budget=budget-1
                local elevation=center+6*offset
                local s=K.trace(g,elevation,power,kind,false)
                local best=s.damage+min(100-u.hp,s.heal)*.92+s.burn*5
                local hit=s.hits[1]
                best=best-abs(distance(hit.x,3-g.side)-164)*.022+r(0,140)/100
                if s.damage>=v.hp then best=best+42 end
                if not score or score<best then a,p,score,chosen=elevation,power,best,kind end
                power=power+2
                if power>100 then
                    power=46
                    offset=offset+1
                    if offset>1 then offset,kind=-1,kind+1 end
                end
            end
        end
        local noise=r(-4,4)
        a=clamp(a+r(-2,2),10,77)
        p=clamp(p+noise,15,100)
        answer={angle=a,power=p,kind=chosen}
        return answer
    end
end

function K.plan(g)
    local search=K.planner(g)
    if search then return search(math.huge) end
end
return K
