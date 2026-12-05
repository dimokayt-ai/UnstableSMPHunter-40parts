    bowState={draws=0,shots=0,cancelled=0,failedStarts=0,lastCharge=0,lastTicks=0,retryAt=-1000},
    maceState={detections=0,urgentDodges=0,blockedRetreats=0,predictionTests=0,lastSeparation=nil,lastEta=nil},
    smashMeleeEvadeAt=-1000,
    autoRespawn={startedDead=nil,lastRequest=-1000,attempts=0,successes=0,lastError=nil,lastKit=nil,wasDead=false},
    critStats={started=0,actualJumps=0,landMiss=0,groundFallback=0,confirmedCrits=0},
    dodgeLock=nil,dodgeLockUntil=-1000
}
-- A previous FreeCam version saved placeholder keys in the GAME settings.
-- Repair that legacy damage once; current FreeCam must NEVER modify Settings.binds.
local function repairObserverBinds()
    local repaired=0
    for _,action in ipairs(extra.Settings.ACTIONS or {}) do
        if extra.Settings.binds[action.id]=='__HUNTER_OBSERVER_BLOCKED__' then
            extra.Settings.binds[action.id]=action.default
            repaired+=1
        end
    end
    if repaired>0 then pcall(extra.Settings.save) end
    return repaired
end
repairObserverBinds()

local function diag(kind,desc,interval)
    local now=os.clock()
    if extra.lastLogTimes[kind] and now-extra.lastLogTimes[kind]<(interval or 1.4) then return end
    extra.lastLogTimes[kind]=now
    extra.diagnosticEvents[#extra.diagnosticEvents+1]={t=math.floor(now*10)/10,kind=kind,what=desc}
    if extra.telemetryEvent then extra.telemetryEvent(kind,{message=desc}) end
    if #extra.diagnosticEvents>150 then table.remove(extra.diagnosticEvents,1) end
end

-- Practice learns from server-replicated dummy HP, not from the bot's own swing animations.
if type(readfile)=='function' then
    local ok,raw=pcall(readfile,'UnstableSMPFFA_training.json')
    if ok and type(raw)=='string' then
        local parsed,data=pcall(Http.JSONDecode,Http,raw)
        if parsed and type(data)=='table' then
            local tr=extra.practice
            if type(data.reach)=='number' then tr.reach=math.clamp(data.reach,2.65,3.16) end
            if type(data.threshold)=='number' then tr.threshold=math.clamp(data.threshold,.88,.995) end
        end
    end
end

local uiRows = {}

local function connect(signal, callback)
    local c = signal:Connect(callback)
    links[#links+1] = c
    return c
end
local function alive()
    return player.Character and player.Character:GetAttribute('Alive') == true and Controller.state ~= nil
end
local function send(t)
    -- Token bucket capped at 400/s total for this script. Never catch up after a freeze.
    if not running or tokens < 1 then return false end
    tokens = tokens - 1
    t.k = Controller.tickCount
    local ok = pcall(function() Action:FireServer(t) end)
    if ok then actions = actions + 1 end
    return ok
end
local function horizontal(v)
    local a = Vector3.new(v.X,0,v.Z)
    return a.Magnitude > 1e-5 and a.Unit or Vector3.zero
end
local function angle(a,b)
    return math.acos(math.clamp(a:Dot(b),-1,1))
end
local function deltaYaw(a,b)
    return math.atan2(math.sin(b-a), math.cos(b-a))
end
local function realLook()
    return Controller.look()
end
local function aimTo(point)
    local eye = Controller.eye()
    if not eye then return nil end
    local d = point - eye
    if d.Magnitude < .01 then return nil end
    return d.Unit
end
local function at(t, vertical)
    return t.feet + Vector3.new(0, vertical or math.clamp(t.height * .58, .8, 1.25), 0)
end
local function slotFor(predicate)
    for i=1,9 do
        local it = Hands.inv.hotbar[i]
        if it and it.count ~= 0 and predicate(it, Items.def(it)) then
            return i,it
        end
    end
    return nil
end
local lastEquipRequest, pendingEquipSlot = -1000, nil
local function serverHeldId()
    local c = player.Character
    local raw = c and c:GetAttribute('Held')
    if type(raw) ~= 'string' then return nil end
    local ok,v=pcall(Http.JSONDecode,Http,raw)
    return ok and type(v)=='table' and v.id or nil
end
local function equip(index)
    if not index or not alive() or mode then return false end
    local it=Hands.inv.hotbar[index]
    if not it then return false end
    local tick=Controller.tickCount
    if Hands.inv.selected~=index or serverHeldId()~=it.id then
        if tick-lastEquipRequest>=9 or pendingEquipSlot~=index then
            pendingEquipSlot=index
            lastEquipRequest=tick
            equipReadyAt=tick+5
            -- Native callback schedules Hands.select from the legitimate game stack.
            local key='hotbar'..tostring(index)
            pcall(function() Input.setVirtual(key,true) end)
            task.defer(function() pcall(function() Input.setVirtual(key,false) end) end)
        end
        return false
    end
    return tick>=equipReadyAt
end
local function feedback()
    for _, callback in ipairs(Hands.onChanged or {}) do task.spawn(callback) end
end
-- Trigger the game's own input handlers for uses and swaps. This is more
-- reliable than forging useStart/useStop, especially for charged bow shots.
local function stopUse(cancel)
    if not mode then return end
    -- A cancelled bow draw must NOT fire a weak arrow. The native API can
    -- cancel without sending useStop; a completed draw uses the normal release.
    if mode=='bow' and cancel then
        pcall(function() Hands.stopUsing(true) end)
        extra.bowState.cancelled+=1
    end
    pcall(function() Input.setVirtual('use', false) end)
    mode, modeItem, modeHand = nil, nil, nil
end
local function beginUse(kind,hand,item,dir)
    if mode or not alive() or not dir then return false end
    if kind=='bow' and (Controller.tickCount<extra.bowState.retryAt or
        (Hands.using and Hands.using.kind~='bow')) then return false end
    if hand == 'main' and (not Hands.held() or Hands.held().id ~= item) then return false end
    if hand == 'off' and (not Hands.inv.offhand or Hands.inv.offhand.id ~= item) then return false end
    mode, modeStart, modeItem, modeHand = kind, Controller.tickCount, item, hand
    local ok = pcall(function() Input.setVirtual('use', true) end)
    if not ok then mode, modeItem, modeHand = nil, nil, nil end
    return ok
end
local function useInstant(stack,dir)
    if not stack or not dir then return false end
    return beginUse('instant','main',stack.id,dir)
end

-- Swap via the registered input, so the game's own inventory predictor,
-- attack-reset bookkeeping and server packet remain in sync.
local function swapOffhand(slot)
    if not slot or not equip(slot) or mode then return false end
    if Controller.tickCount-lastSwap < 35 then return false end
    -- Await the server's replicated held item, not just the local slot number.
    -- Prevents swapping a stale bow/sword into the offhand on high ping.
    local held = Hands.inv.hotbar[slot]
    local char = player.Character
    if not held or not char then return false end
    local encoded = char:GetAttribute('Held')
    if type(encoded) ~= 'string' then return false end
    local good,serverHeld=pcall(Http.JSONDecode,Http,encoded)
    if not good or type(serverHeld)~='table' or serverHeld.id~=held.id then return false end
    lastSwap=Controller.tickCount
