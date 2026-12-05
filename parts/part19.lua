                        closest=closest,gliding=true,spear=spearAttack,
                        kind=spearAttack and 'spear' or 'glider',possibleMace=hasMace}
                end
            end
        end
        if potentiallyMace then
            local flat=Vector3.new(e.feet.X-s.pos.X,0,e.feet.Z-s.pos.Z).Magnitude
            -- Require airborne motion consistent with an actual incoming smash.
            -- A player holding mace on the ground or jumping UP is not impact ETA.
            local airborne=World.airborne(e.model)
            local falling=airborne and (v.Y<-1.15 or (elevation>6 and v.Y<.45))
            if falling and elevation>1.35 and elevation<52 and flat<22 then
                local approach=extra.predictMaceDrop(e,v,s.pos)
                if approach then
                    local sep=Vector3.new(approach.point.X-s.pos.X,0,approach.point.Z-s.pos.Z).Magnitude
                    if sep<11 and approach.tt<1.8 then
                        local loss=options.learn and math.min(3,Brain.styleEntry(gliding and 'elytra_mace' or 'mace').deaths or 0) or 0
                        local score=22-sep*1.45-approach.tt*3+(held=='mace' and 5 or 0)+loss*.7
                        if score>bestScore then
                            bestScore=score
                            best={enemy=e,velocity=v,point=approach.point,landing=approach.landing,
                                tt=approach.tt,elevation=elevation,separation=sep,
                                closest=sep,gliding=gliding,possibleMace=true,kind='mace'}
                        end
                    end
                end
            end
        end
    end
    -- Rage early warning: evaluate airborne mace users at apex as well as
    -- on descent. Position and velocity are native MC block/second data.
    if options.rage then
        for _,e in ipairs(ts) do
            local held=enemyHeldId(e)
            local level=e.feet.Y-s.pos.Y
            local flat=horizontal(e.feet-s.pos).Magnitude
            if flat<17 and level>2.0 and level<40 and
                (held=='mace' or (now-(extra.maceLastSeen[e.id] or -1000))<1.7) and
                World.airborne(e.model) then
                local v=sampleVelocity(e,now)
                -- y(t) = y0 + vy*t - 0.5*g*t^2, Minecraft-like g ~ 32b/s^2
                local g=32
                local eta=(v.Y+math.sqrt(math.max(0,v.Y*v.Y+2*g*(level-1.05))))/g
                eta=math.clamp(eta,.05,1.45)
                local point=e.feet+horizontal(v)*eta
                local drift=s.pos+horizontal(s.vel)*math.clamp(eta*20,0,10)
                local miss=horizontal(point-drift).Magnitude
                if eta<1.42 and miss<7.5 and
                    (v.Y<-.5 or (v.Y>0.4 and level>3.5)) then
                    local score=21+math.max(0,1.1-eta)*4+(7.5-miss)*1.8
                    if score>bestScore then
                        bestScore=score
                        best={enemy=e,velocity=v,point=point,landing=point,
                            tt=eta,elevation=level,separation=miss,closest=miss,
                            gliding=e.model:GetAttribute('Gliding')==true,
                            possibleMace=true,kind='mace_apex',rageEarly=true}
                        extra.rage.defenseReads+=1
                    end
                end
            end
        end
    end
    if best then
        extra.maceState.detections+=1
        extra.maceState.lastSeparation=best.separation
        extra.maceState.lastEta=best.tt
    end
    extra.smashCached=best
    return best
end
extra.smashEvade=function(smash,dryRun)
    local s=Controller.state
    if not s or not smash then return false end
    local impact=Vector3.new(smash.point.X,s.pos.Y,smash.point.Z)
    local away=horizontal(s.pos-impact)
    if away.Magnitude<.01 then away=horizontal(s.pos-smash.enemy.feet) end
    if away.Magnitude<.01 then away=Vector3.new(0,0,1) end
    local best,bestScore=nil,-math.huge
    local origin=s.pos+Vector3.new(0,.75,0)
    local horizon=math.clamp((smash.tt or .6)*4.5+.65,1.15,5.2)
    for i=0,15 do
        local phi=math.pi*2*i/16
        local direction=Vector3.new(math.cos(phi),0,math.sin(phi))
        local free=clearDistance(origin,direction,math.max(4,horizon))
        local reach=math.min(horizon,free-.22)
        if reach>.80 then
            local valid=true
            for _,d in ipairs({math.min(1.4,reach),math.min(2.6,reach),reach}) do
                local point=s.pos+direction*d
                local floor=World.blockRay(point+Vector3.new(0,2.3,0),Vector3.new(0,-1,0),5.5,{'Solid'})
                if not floor or floor.normal.Y<.65 or
                    math.abs(floor.pos.Y-s.pos.Y)>2 or
                    extra.webAvoidPoint(point) then
                    valid=false
                    break
                end
            end
            if valid then
                local landing=s.pos+direction*reach
                local separation=Vector3.new(landing.X-impact.X,0,landing.Z-impact.Z).Magnitude
                local momentum=Vector3.new(s.vel.X,0,s.vel.Z)*math.min(6,math.max(0,(smash.tt or .5)*9))
                local future=landing+momentum
                local futureSep=Vector3.new(future.X-impact.X,0,future.Z-impact.Z).Magnitude
                -- Choose the biggest achievable miss distance (not just furthest walk).
                local score=separation*2.15+futureSep*1.7+reach*.35+direction:Dot(away)*1.15
                if extra.dodgeLock and os.clock()<extra.dodgeLockUntil then
                    score+=math.max(0,direction:Dot(extra.dodgeLock))*3.5
                end
                if options.learn and smash.enemy and not dryRun then
                    local line=horizontal(smash.enemy.feet-s.pos)
                    local side=(line.X*direction.Z-line.Z*direction.X)>=0 and 'right' or 'left'
                    score+=Brain.dodgeScore(smash.enemy,side)
                end
                if score>bestScore then bestScore,best=score,direction end
            end
        end
    end
    if dryRun then return {safe=best~=nil,dir=best,score=bestScore} end
    if not best then
        extra.maceState.blockedRetreats+=1
        navMode='MACE: NO SAFE LATERAL FLOOR / TOTEM'
        return false
    end
    extra.dodgeLock=best
    extra.dodgeLockUntil=os.clock()+.28
    steer(best)
    wants.sprint=true
    wants.jump=false -- never jump into the descending mace hitbox
    wants.sneak=false
    if os.clock()-(extra.maceState.lastDodgeAt or -1000)>.45 then
        extra.maceState.urgentDodges+=1
        extra.maceState.lastDodgeAt=os.clock()
    end
    if options.learn and smash.enemy and (not Brain.dodge or os.clock()-Brain.dodge.t>1) then
        local toward=horizontal(smash.enemy.feet-s.pos)
        local side=(toward.X*best.Z-toward.Z*best.X)>=0 and 'right' or 'left'
        Brain.dodgeAttempt(smash.enemy,side,Brain.style(smash.enemy))
    end
    desiredLook=aimTo(at(smash.enemy)) or desiredLook
    navMode=smash.spear and 'ELYTRA SPEAR: SAFE SIDE DODGE' or 'MACE: SAFE SIDE DODGE'
    return true
end

