            pearlSuccess=extra.maceAI.pearlSuccess,pearlFailures=extra.maceAI.pearlFailures},
        freecam=extra.freecam.active,freecamPos=extra.freecam.position and tostring(extra.freecam.position),training={attempts=extra.practice.attempts,hits=extra.practice.hits,misses=extra.practice.misses,reach=extra.practice.reach},elytraThreat=extra.smashCached and extra.smashCached.gliding or false,path=extra.route and {done=extra.route.done,waypoints=extra.route.route and #extra.route.route or 0,index=extra.route.index,expanded=extra.route.visited} or nil,
        target=target and target.model and target.model.Name,
        targetDist=target and state and (target.feet-state.pos).Magnitude,
        inWeb=state and state.inWeb, bomb=bomb, bombDist=dist,
        offhand=Hands.inv.offhand and Hands.inv.offhand.id,
        holding=Hands.held() and Hands.held().id,
        validChasePearl=pearlDir~=nil,
        validEscapePearl=state and escapePearl(target,now)~=nil,
        lastTeleportSeconds=now-lastTeleportChase,
        hp=tonumber(player:GetAttribute('Health')) or 0,food=player:GetAttribute('Food'),restocking=extra.restockBusy,
        smash=extra.smashCached and extra.smashCached.enemy and extra.smashCached.enemy.model.Name or nil,
        smashDistance=extra.smashCached and extra.smashCached.separation,pit=extra.pitCached and extra.pitCached.height,
        lastMaceTrap=extra.lastTrapAt,lastFoodAt=extra.lastFoodAt,historyCount=#extra.diagnosticEvents,
        maceTotemPriority=os.clock()-extra.lastMaceSeenAt<7,pitPending=extra.pitPending~=nil,
        exposed=target and extra.exposure(target,now) or false,
        critStage=extra.critCycle and (Controller.state.onGround and 'ground' or 'air') or nil,
        hpGui=options.hpview,webPearl=extra.lastWebPearl,webLanding=extra.webLand and tostring(extra.webLand),
        spectatorInputBlocked=extra.observerBlocked,observerYellow=extra.freecam.glow~=nil,
        buff=extra.buffPlan and {phase=extra.buffPlan.phase,potion=extra.buffPlan.potion} or nil,
        buffEffects=activeEffects(),buffStats=extra.potionStats,webRestocks=extra.webRestocks,
        hudCharge=Hands.strength(Controller.alpha()),
        bow={draws=extra.bowState.draws,shots=extra.bowState.shots,
            failedStarts=extra.bowState.failedStarts,cancelled=extra.bowState.cancelled,
            native=Hands.using and Hands.using.kind or nil,charge=extra.bowState.lastCharge,
            ticks=extra.bowState.lastTicks},
        maceDefense=extra.maceState,
        brain=Brain.snapshot(),telemetry=Telemetry.snapshot(),
        trapBatch=extra.trapBatch and {sent=extra.trapBatch.sent,total=#extra.trapBatch.cells},
        glideSpear=extra.smashCached and extra.smashCached.spear or false,avoidedWebLunges=extra.noLungeIntoWeb,
        lastUI=extra.lastUiUpdate,uiError=extra.guiLastError,uiStage=extra.uiStage,uiThread=extra.uiThread,uiPlayersID=extra.uiIdentityPlayers}
end
function api.report()
    local state=Controller.state
    local inv={}
    for i=1,9 do
        local stack=Hands.inv.hotbar[i]
        inv[i]=stack and {id=stack.id,count=stack.count or 1} or false
    end
    local others={}
    local ok,all=pcall(World.targets)
    if ok then
        for _,person in ipairs(all) do
            if state and (person.feet-state.pos).Magnitude<25 then
                others[#others+1]={name=person.model.Name,dist=math.floor((person.feet-state.pos).Magnitude*10)/10,
                    hp=person.model:GetAttribute('Health'),item=enemyHeldId(person)}
            end
        end
    end
    return {game=game.Name,placeId=game.PlaceId,clock=os.clock(),
        nav=navMode,mode=mode,target=target and target.model and target.model.Name,
        food=player:GetAttribute('Food'),hp=player:GetAttribute('Health'),pos=state and tostring(state.pos),
        onGround=state and state.onGround,inWeb=state and state.inWeb,hCollide=state and state.hCollide,
        freecam=extra.freecam.active,training={attempts=extra.practice.attempts,hits=extra.practice.hits,misses=extra.practice.misses,damage=extra.practice.damage,reach=extra.practice.reach},elytraThreat=extra.smashCached and extra.smashCached.gliding or false,route=extra.route and {active=true,steps=extra.route.route and #extra.route.route or 0,index=extra.route.index,expanded=extra.route.visited,done=extra.route.done} or nil,
        trapVictim=extra.trapVictimId,trapAge=os.clock()-extra.trapVictimSince,
        velocity=state and tostring(state.vel),offhand=Hands.inv.offhand and Hands.inv.offhand.id,
        hotbar=inv,nearbyEnemies=others,statistics=extra.diagStats,history=extra.diagnosticEvents,
        respawn=extra.autoRespawn,critSpeed=extra.critStats,
        options=options,brain=Brain.snapshot(),telemetry=Telemetry.snapshot()}
end
function api.testMaceEvade()
    local s=Controller.state
    if not s then return {ready=false} end
    local dry=extra.smashEvade({enemy={feet=s.pos+Vector3.new(0,13,0)},
        point=s.pos,tt=.85,elevation=13,separation=0},true)
    return {ready=true,safe=dry and dry.safe or false,
        direction=dry and dry.dir and tostring(dry.dir) or nil,
        score=dry and dry.score or nil}
end
function api.testMacePrediction()
    local s=Controller.state
    local base=s and s.pos or Vector3.zero
    local results={}
    for _,test in ipairs({
        {label='straight fall',height=12,v=Vector3.new(0,-8,0)},
        {label='sideways fall',height=12,v=Vector3.new(8,-8,2)},
        {label='long fall',height=36,v=Vector3.new(0,-2,0)}
    }) do
        local prediction=extra.predictMaceDrop({feet=base+Vector3.new(0,test.height,0)},test.v,base)
        results[#results+1]={name=test.label,predicted=prediction~=nil,
            eta=prediction and prediction.tt or nil,
            offset=prediction and Vector3.new(prediction.point.X-base.X,0,prediction.point.Z-base.Z).Magnitude or nil}
    end
    return results
end
function api.brain() return Brain.snapshot() end
function api.telemetry() return Telemetry.snapshot() end
function api.flushTelemetry() return Telemetry.flush(true) end
function api.learnedSituations()
    local out={}
    for key,bag in pairs(Telemetry.patterns) do
        local arms={}
        for name,a in pairs(bag.arms or {})do arms[#arms+1]={name=name,episodes=a.n,score=Telemetry.q(a.ema),dealt=Telemetry.q(a.deal),taken=Telemetry.q(a.take),deaths=a.deaths} end
        table.sort(arms,function(a,b)return a.score>b.score end)
        out[#out+1]={context=key,episodes=bag.n,arms=arms}
    end
    table.sort(out,function(a,b)return a.episodes>b.episodes end)
    while #out>35 do table.remove(out) end
    return out
end
function api.testDeathDetector()
    -- Pure state-machine check; DOES NOT change player HP or stored history.
    local a,r,n=false,false,0
    local sequence={{true,20},{true,12},{false,0},{false,0},{false,0},
        {true,20},{true,4},{true,0},{false,0},{true,20}}
    for _,v in ipairs(sequence) do
        local healthy=v[1] and v[2]>.05
        local dead=not v[1] or v[2]<=.01
        if healthy and not a then a=true;r=false end
