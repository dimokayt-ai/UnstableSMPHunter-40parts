    if Config.JUG or (gameMode~='arena' and gameMode~='practice') then return end
    r.wasDead=true
    local now=os.clock()
    if not r.startedDead then r.startedDead=now end
    if now-r.startedDead<1.3 or now-r.lastRequest<2.8 then return end
    local menus=extra.Menus
    if not menus then
        local ok,v=pcall(require,mcScripts.Menus)
        if ok then extra.Menus=v;menus=v end
    end
    r.lastRequest=now
    if menus and type(menus.onRespawn)=='function' then
        r.attempts+=1
        local ok,err=pcall(menus.onRespawn)
        r.lastError=ok and nil or tostring(err)
        diag(ok and 'autoRespawn' or 'autoRespawnError',
            ok and 'Requested normal game respawn via Menus.onRespawn' or tostring(err),1)
    else
        r.lastError='Menus.onRespawn unavailable; wait for game UI to initialize'
        diag('autoRespawnWait',r.lastError,5)
    end
end
local function afterTick(state)
    if not running then return end
    local hp=tonumber(player:GetAttribute('Health')) or 20
    if options.hunt and options.antikb and state and state.vel and hp<previousHp and state.vel.Magnitude>.55 then
        state.vel=Vector3.new(state.vel.X*.16,math.min(state.vel.Y,.18),state.vel.Z*.16)
    end
    if hp<previousHp-.03 and not recentAttackerId then
        lastHurtAt=os.clock()
        retreatUntil=Controller.tickCount+16
    end
    observeLife('Controller.onTick')
    local isAlive=player:GetAttribute('Alive')==true and hp>.01
    if options.learn and hp<previousHp-.025 then
        if extra.maceAI.phase then
            local lost=previousHp-hp
            extra.maceAI.damageTaken+=lost
            extra.maceAI.reward(extra.maceAI.method or 'chain',-math.min(4,lost)*.28,nil)
        end
        local attacker=recentAttackerId
        if os.clock()-lastHurtAt>2.5 then attacker=nil end
        Brain.hurt(attacker,previousHp-hp)
    end
    local liveKills=tonumber(player:GetAttribute('TotalKills')) or 0
    if options.learn and liveKills>Brain.lastKills then Brain.kill(liveKills-Brain.lastKills) end
    Brain.lastKills=liveKills
    if options.learn and isAlive and state then Brain.tick(state,hp<previousHp and previousHp-hp or 0) end
    if options.learn and isAlive and state then Telemetry.sample(state) end
    previousHp=hp
    extra.maceAI.save(false)
    if options.practice and player:GetAttribute('Mode')=='practice' then
        local tr=extra.practice
        local current=os.clock()
        for i=#tr.pending,1,-1 do
            local attempt=tr.pending[i]
            local model=attempt.model
            local observed=model and model.Parent and tonumber(model:GetAttribute('Health'))
            if observed and observed<attempt.health-.07 then
                tr.hits+=1
                tr.damage+=math.max(0,attempt.health-observed)
                extra.diagStats.practiceHits=(extra.diagStats.practiceHits or 0)+1
                table.remove(tr.pending,i)
            elseif current-attempt.t>1.0 then
                tr.misses+=1
                table.remove(tr.pending,i)
            end
        end
        if tr.attempts-tr.lastTune>=18 then
            tr.lastTune=tr.attempts
            local ratio=tr.hits/math.max(1,tr.hits+tr.misses)
            if ratio<.55 then tr.reach=math.max(2.77,tr.reach-.07)
            elseif ratio>.85 then tr.reach=math.min(3.16,tr.reach+.035) end
            diag('practiceTune',string.format('Server-confirmed dummy hits %d/%d, reach %.2f, damage %.1f',tr.hits,tr.attempts,tr.reach,tr.damage),0)
            if type(writefile)=='function' then
                pcall(writefile,'UnstableSMPFFA_training.json',Http:JSONEncode({reach=tr.reach,threshold=tr.threshold,tests=tr.attempts,hits=tr.hits}))
            end
        end
    end
    if extra.recentShieldAttempt and os.clock()-extra.recentShieldAttempt.time<.9 then
        local entry=extra.recentShieldAttempt
        if target and target.id==entry.id and target.model:GetAttribute('Using')~='shield' then
            extra.diagStats.shieldOpened+=1
            diag('shieldOpened','Shield no longer raised after axe strike',1)
            extra.recentShieldAttempt=nil
        end
    elseif extra.recentShieldAttempt then
        extra.recentShieldAttempt=nil
    end
    if extra.pitPending and state then
        local pending=extra.pitPending
        if state.pos.Y>pending.y+1.65 then
            extra.diagStats.pitEscapes+=1
            diag('pitSuccess','Reached higher ground: +'..string.format('%.1f',state.pos.Y-pending.y),0)
            extra.pitPending=nil
        elseif Controller.tickCount-pending.tick>70 then
            diag('pitFailed','Pearl did not reach elevated ledge; retry other route',0)
            extra.pitPending=nil
        end
    end
    if state and state.inWeb and extra.lastLogTimes.webEnter==nil then
        extra.diagStats.webEscapes+=1
        diag('webEnter','Entered cobweb at '..tostring(state.pos),0)
        extra.lastLogTimes.webEnter=os.clock()
    elseif state and not state.inWeb then
        extra.lastLogTimes.webEnter=nil
    end
end
local function protectedAfterTick(...)
    if not running then return end
    local ok,err=pcall(afterTick,...)
    if not ok then diag('learnRecover','Learning tick recovered: '..tostring(err),3) end
end
table.insert(Controller.onTick,protectedAfterTick)
connect(Run.Heartbeat,function(dt)
    if not running then return end
    observeLife('Heartbeat')
    autoRespawnTick()
    tokens=math.min(1,tokens+math.min(dt,.15)*400)
    turnCamera(dt)
    if options.hunt then inventoryWork() end
    if options.learn and os.clock()-Brain.lastSave>8 then Brain.save(false) end
    if options.learn and #Telemetry.buffer>=200 and os.clock()-Telemetry.lastFlush>15 then Telemetry.flush(false) end
end)
connect(player.Idled,function()
    pcall(function() VirtualUser:CaptureController();VirtualUser:ClickButton2(Vector2.zero) end)
end)

-- K = spectator FreeCam. The 3D camera is overridden AFTER the game renderer
-- while the native combat controller continues ticking and aiming independently.
extra.originalTakeLook=Input.takeLook
Input.takeLook=function(...)
    if running and extra.freecam.active then
        pcall(extra.originalTakeLook,...)
        return Vector2.zero
    end
    return extra.originalTakeLook(...)
end
extra.refreshObserverGlow=function()
    local f=extra.freecam
    local char=player.Character
    if not f.active or not char then return end
    if f.glow and f.glow.Adornee==char and f.glow.Parent then return end
    if f.glow then pcall(function()f.glow:Destroy()end) end
    local gl=Instance.new('Highlight')
    gl.Name='HunterSpectatorYellow'
    gl.Adornee=char
    gl.FillColor=Color3.fromRGB(255,221,0)
    gl.OutlineColor=Color3.fromRGB(255,231,45)
    gl.FillTransparency=.55
    gl.OutlineTransparency=0
    gl.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
    gl.Parent=char
    f.glow=gl
end
extra.toggleFreecam=function()
    local f=extra.freecam
    f.active=not f.active
    f.dragging=f.active -- capture mouse on entry; movement rotates without RMB
    f.held={}
    if f.active then
