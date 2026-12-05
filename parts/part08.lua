    end
    if now-Brain.lastSample<.20 then return end
    Brain.lastSample=now
    local foe=target
    local frame={t=math.floor(now*10)/10,h=math.floor((tonumber(player:GetAttribute('Health')) or 0)*10)/10,
        x=math.floor(state.pos.X*10)/10,y=math.floor(state.pos.Y*10)/10,z=math.floor(state.pos.Z*10)/10,
        w=state.inWeb and 1 or 0,a=string.sub(navMode,1,43),p=Brain.plan}
    if foe and foe.model and foe.model.Parent then
        local style=Brain.style(foe)
        local e=Brain.entry(foe)
        local id=tostring(foe.id)
        local previous=Brain.lastSeen[id]
        local vel=motion[foe.id] and motion[foe.id].vel or Vector3.zero
        local offset=horizontal(state.pos-foe.feet)
        local cross=offset.X*vel.Z-offset.Z*vel.X
        if cross>.35 then e.strafeR+=1 elseif cross<-.35 then e.strafeL+=1 end
        if previous and previous.weapon~=learnWeapon(foe) then e.attackSwitches+=1 end
        if foe.model:GetAttribute('Using')=='shield' then e.shield+=1 end
        if foe.model:GetAttribute('Gliding')==true then e.air+=1 end
        e.seen+=1;e.lastSeen=os.time()
        e.styles[style]=(e.styles[style] or 0)+1
        local weapon=learnWeapon(foe)
        if weapon~='' then e.weaponCounts[weapon]=(e.weaponCounts[weapon] or 0)+1 end
        Brain.styleEntry(style).seen+=1
        Brain.lastSeen[id]={name=e.name,style=style,t=now,weapon=weapon}
        Brain.opponent=e.name
        frame.f=id;frame.s=style
        frame.d=math.floor((foe.feet-state.pos).Magnitude*10)/10
        frame.e=math.floor((tonumber(foe.model:GetAttribute('Health')) or 0)*10)/10
        frame.v=math.floor(vel.Magnitude*10)/10
        Brain.dirty=true
    end
    -- Track nearby third parties as well. Deaths in a crowded arena should
    -- teach the bot about the actual killer, not only its selected duel target.
    local okOthers,others=pcall(World.targets)
    if okOthers and type(others)=='table' then
        local visited=0
        for _,other in ipairs(others) do
            if other and other.id~=(foe and foe.id) and (other.feet-state.pos).Magnitude<24 then
                local e=Brain.entry(other)
                local style=Brain.style(other)
                local weapon=learnWeapon(other)
                local prev=Brain.lastSeen[tostring(other.id)]
                if prev and prev.weapon~=weapon then e.attackSwitches+=1 end
                e.seen+=1
                e.lastSeen=os.time()
                e.styles[style]=(e.styles[style] or 0)+1
                if weapon~='' then e.weaponCounts[weapon]=(e.weaponCounts[weapon] or 0)+1 end
                Brain.lastSeen[tostring(other.id)]={name=e.name,style=style,t=now,weapon=weapon}
                visited+=1
                if visited>=6 then break end
            end
        end
    end
    Brain.frames[#Brain.frames+1]=frame
    if #Brain.frames>110 then table.remove(Brain.frames,1) end
    Brain.data.global.samples+=1
end
function Brain.death(reason)
    if not options.learn then return end
    if extra.telemetryDeath then extra.telemetryDeath(reason) end
    local attacker=os.clock()-lastHurtAt<4 and recentAttackerId or nil
    local last=attacker and Brain.lastSeen[tostring(attacker)]
    local id=attacker and tostring(attacker) or (target and tostring(target.id))
    local entry=id and Brain.data.opponents[id]
    local mostSeen=nil
    if entry and type(entry.styles)=='table' then
        local n=-1
        for kind,v in pairs(entry.styles)do
            if type(v)=='number' and v>n then mostSeen=kind;n=v end
        end
    end
    local style=last and last.style or mostSeen or Brain.planStyle or 'unknown'
    local why=style=='elytra_spear' and 'Intercept high-speed spear before impact' or
        (style=='mace' or style=='elytra_mace') and 'Evade predicted smash, protect totem' or
        style=='sword' and 'Avoid prolonged unshielded melee' or
        'Reduce exposure and avoid repeating the fatal route'
    if entry then entry.deaths+=1 end
    Brain.styleEntry(style).deaths+=1
    Brain.data.global.deaths+=1
    Brain.reward(style,Brain.plan,-4,false)
    local copy={}
    for _,frame in ipairs(Brain.frames)do copy[#copy+1]=frame end
    local record={at=os.time(),by=entry and entry.name or last and last.name or 'unknown',
        id=id,style=style,plan=Brain.plan,cause=reason or 'health zero',lesson=why,frames=copy,
        source=Brain.life.lastSource,life=Brain.life.spawnCount,
        lastHp=tonumber(player:GetAttribute('Health')) or 0,
        recentAttacker=attacker and tostring(attacker) or nil,
        mistakes=extra.telemetryMistakes and extra.telemetryMistakes() or nil,
        archive='UnstableSMPFFA_death_'..tostring(Brain.data.global.deaths)..'.json'}
    local deaths=Brain.data.deaths
    deaths[#deaths+1]=record
    if #deaths>15 then table.remove(deaths,1) end
    Brain.data.global.episodes+=1
    Brain.frames={};Brain.dirty=true
    diag('brainDeath','Learned death vs '..style..' → '..why,0)
    local wrote=Brain.save(true)
    -- Verify the death made it to the executor disk, not just the in-memory table.
    local verified=false
    if wrote and type(readfile)=='function' then
        local ok,contents=pcall(readfile,Brain.file)
        if ok and type(contents)=='string' then
            local parsed,data=pcall(Http.JSONDecode,Http,contents)
            verified=parsed and type(data)=='table' and type(data.global)=='table'
                and data.global.deaths==Brain.data.global.deaths
                and type(data.deaths)=='table' and #data.deaths==#Brain.data.deaths
                and data.deaths[#data.deaths] and data.deaths[#data.deaths].at==record.at
        end
    end
    -- Full individual archive: unlike the compact main memory (15 recent
    -- replays), this is never pruned and can be inspected after hundreds of deaths.
    local archiveOK=false
    if type(writefile)=='function' and type(readfile)=='function' then
        local aok=pcall(function()
            writefile(record.archive,Http:JSONEncode(record))
        end)
        if aok then
            local ok,archRaw=pcall(readfile,record.archive)
            if ok and type(archRaw)=='string' then
                local decoded,arch=pcall(Http.JSONDecode,Http,archRaw)
                archiveOK=decoded and type(arch)=='table' and arch.id==record.id
                    and arch.at==record.at and #((arch.frames or {}))==#copy
            end
        end
    end
    Brain.life.archiveVerified=archiveOK and true or false
    Brain.life.archiveFile=record.archive
    Brain.life.confirmedSave=verified and true or false
    Brain.life.saveError=not verified and (Brain.saveError or 'main brain JSON readback mismatch') or
        (not archiveOK and 'separate death archive not verified') or nil
    diag('brainDeathSave',verified and (archiveOK and 'Main + archive death JSON verified on disk' or
        'Main JSON saved; individual archive verification failed') or
        'Death counted but disk verification failed: '..tostring(Brain.life.saveError),0)
end
function Brain.kill(n)
    if not options.learn then return end
