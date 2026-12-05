    local count=math.clamp(n or 1,1,20)
    Brain.data.global.kills+=count
    local style=Brain.planStyle or 'unknown'
    Brain.reward(style,Brain.plan,3*count,true)
    local e=target and Brain.entry(target)
    if e then e.kills+=count end
    Brain.dirty=true
    diag('brainKill','Server kills increased; rewarding '..Brain.plan..' vs '..style,1)
end
function Brain.snapshot()
    local global=Brain.data.global
    local n=0;for _ in pairs(Brain.data.opponents)do n+=1 end
    local style=Brain.planStyle or 'unknown'
    local e=Brain.data.styles[style]
    local best={}
    if e and e.arms then
        for plan,a in pairs(e.arms) do best[#best+1]={plan=plan,tries=a.n,score=math.floor((a.reward or 0)*100)/100} end
        table.sort(best,function(a,b)return a.score>b.score end)
    end
    return {file=Brain.file,loaded=Brain.restored,saved=Brain.fileWritten,
        saveError=Brain.saveError,enabled=options.learn,opponents=n,deaths=global.deaths,
        kills=global.kills,observedHits=global.observedHits,attempts=global.attempts,
        confirmedHits=global.confirmedHits or 0,
        confirmedDamage=math.floor((global.confirmedDamage or 0)*10)/10,
        legacyEstimatedHits=global.legacyHpHits or global.observedHits or 0,
        legacyEstimatedDamage=math.floor((global.legacyHpDamage or global.observedDamage or 0)*10)/10,
        unmatchedServerHits=global.unmatchedConfirmedHits or 0,
        unverifiedHpDrops=global.unverifiedHpDrops or 0,
        damageTaken=math.floor(global.damageTaken*10)/10,
        observedDamage=math.floor(global.observedDamage*10)/10,samples=global.samples,
        current=Brain.opponent,style=style,plan=Brain.plan,learnedStyle=best,
        detector={armed=Brain.life.armed,recorded=Brain.life.recorded,
            spawns=Brain.life.spawnCount,events=Brain.life.detected,
            lastSource=Brain.life.lastSource,lastDeathAt=Brain.life.lastDeathAt,
            savedAndVerified=Brain.life.confirmedSave,
            archiveVerified=Brain.life.archiveVerified,archiveFile=Brain.life.archiveFile,
            saveError=Brain.life.saveError},
        lastDeath=Brain.data.deaths[#Brain.data.deaths] and {
            by=Brain.data.deaths[#Brain.data.deaths].by,
            style=Brain.data.deaths[#Brain.data.deaths].style,
            lesson=Brain.data.deaths[#Brain.data.deaths].lesson,
            source=Brain.data.deaths[#Brain.data.deaths].source,
            archive=Brain.data.deaths[#Brain.data.deaths].archive,
            replayFrames=#(Brain.data.deaths[#Brain.data.deaths].frames or {})} or nil}

end


-- HIGH-FIDELITY COMBAT TELEMETRY (20 Hz + server-verified event stream).
-- Compact append-only PC chunks; bounded RAM, no HTTP and no client-side invented kills.
-- We do NOT pretend this is a neural network: per-context incremental outcome learning.
local Telemetry={indexFile='UnstableSMPFFA_telemetry_index.json',prefix='UnstableSMPFFA_telemetry_',
    seq=0,session=tostring(os.time())..'-'..tostring(math.floor(os.clock()*1000)),
    buffer={},events=0,frames=0,flushed=0,failed=0,lastFlush=os.clock(),
    lastSnapshot=-1000,lastRich=-1000,lastRisk=-1000,nearby=0,nearby5=0,
    terrainRisk=0,wasWeb=false,wasGround=true,lastNav=nil,pearl=nil,
    planned=nil,patterns=nil,debug={},recentErrors={},pearlOutcome=nil}
function Telemetry.q(x,precision)
    if type(x)~='number' or x~=x then return 0 end
    return math.floor(x*(precision or 100)+.5)/(precision or 100)
end
function Telemetry.vec(v,p)
    if not v then return nil end
    return {Telemetry.q(v.X,p),Telemetry.q(v.Y,p),Telemetry.q(v.Z,p)}
end
Telemetry.patterns=Brain.data.micro
if type(Telemetry.patterns)~='table' then
    Brain.data.micro={}
    Telemetry.patterns=Brain.data.micro
    Brain.dirty=true
end
-- Pcall separately so a missing index does not affect this script.
if type(readfile)=='function' then
    local ok,raw=pcall(readfile,Telemetry.indexFile)
    if ok and type(raw)=='string' then
        local good,d=pcall(Http.JSONDecode,Http,raw)
        if good and type(d)=='table' then Telemetry.seq=math.max(0,math.floor(tonumber(d.seq) or 0)) end
    end
end
function Telemetry.event(kind,attrs)
    if not options.learn then return end
    -- Preserve a compact explanation of recent bad decisions for every death.
    local important={unsafe_pearl_blocked=true,web_enter=true,routeFail=true,
        webPearl=true,maceEscape=true,panic=true,chasePearl=true,
        damage_taken=true,critMiss=true,webNoPearl=true,pitFailed=true}
    if important[kind] then
        Telemetry.recentErrors[#Telemetry.recentErrors+1]={at=Telemetry.q(os.clock(),10),kind=kind,
            nav=string.sub(navMode,1,42),detail=attrs and attrs.message or nil}
        while #Telemetry.recentErrors>36 do table.remove(Telemetry.recentErrors,1)end
    end
    -- Every thrown pearl is linked to its observed displacement and safety.
    if kind=='webPearl' or kind=='panic' or kind=='chasePearl' or
        kind=='maceEscape' or kind=='pitPearl' or kind=='pitRescue' then
        local state=Controller.state
        if state and not Telemetry.pearl then
            Telemetry.pearl={t=os.clock(),kind=kind,from=state.pos,
                health=tonumber(player:GetAttribute('Health')) or 20,
                expected=extra.webLand or (extra.pitPending and extra.pitPending.pos),
                moved=false,landing=nil}
        end
    end
    if #Telemetry.buffer>=1700 then Telemetry.flush(false) end
    local data={t=Telemetry.q(os.clock(),1000),e=kind}
    if type(attrs)=='table' then for k,v in pairs(attrs) do data[k]=v end end
    Telemetry.buffer[#Telemetry.buffer+1]=data
    Telemetry.events+=1
    if #Telemetry.buffer>=340 then Telemetry.flush(false) end
end
extra.telemetryEvent=Telemetry.event
function Telemetry.flush(force)
    if type(writefile)~='function' then return false end
    if #Telemetry.buffer==0 then return true end
    local now=os.clock()
    if not force and #Telemetry.buffer<310 and now-Telemetry.lastFlush<18 then return false end
    -- Never drop unsaved events on a failed write. JSON only contains numbers/strings/tables.
    local batch=Telemetry.buffer
    local fn=Telemetry.prefix..string.format('%06d',Telemetry.seq+1)..'.json'
    local payload={v=1,session=Telemetry.session,seq=Telemetry.seq+1,
        created=os.time(),duration=Telemetry.q(now-Telemetry.lastFlush),records=batch}
    local ok,raw=pcall(Http.JSONEncode,Http,payload)
    if not ok then Telemetry.failed+=1;return false end
    local saved=pcall(writefile,fn,raw)
    if not saved then Telemetry.failed+=1;return false end
    -- Saving index is independent; no duplicate session history in memory.
    Telemetry.seq+=1
    Telemetry.buffer={}
    Telemetry.flushed+=#batch
    Telemetry.lastFlush=now
    local index={v=1,seq=Telemetry.seq,flushed=Telemetry.flushed,session=Telemetry.session,
        lastFile=fn,bytes=#raw,lastSaved=os.time()}
    pcall(writefile,Telemetry.indexFile,Http:JSONEncode(index))
    return true
end
function Telemetry.context(style,dist,hp)
