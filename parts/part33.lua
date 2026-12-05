            local e=Brain.entry(target)
            local sign=e and e.strafeR>e.strafeL and -1 or 1
            local preferred=horizontal(to*(dist>2.5 and .65 or 0)+right*sign)
            if preferred.Magnitude>.1 and not extra.webLineBlocked(s.pos,s.pos+preferred*2.1,2.1) then
                steer(preferred);navMode='LEARNED: FLANK '..tostring(Brain.planStyle)
            end
        elseif learnedPlan=='space' and dist<2.6 then
            local away=horizontal(s.pos-target.feet)
            if away.Magnitude>.1 and not extra.webLineBlocked(s.pos,s.pos+away*1.8,1.8) then
                steer(away);navMode='LEARNED: SPACE '..tostring(Brain.planStyle)
            end
        end
    end
    if dist<3.6 then
        if melee(target,dist,aim,tick) then return end
    end
    local clear=los(target,Controller.eye(),at(target),true)
    -- Pearl intercept, but NEVER launch into a solid wall or hidden enemy.
    -- Re-evaluate target position right after their teleport.
    local teleported=options.intercept and now-lastTeleportChase<3.6 and lockedTargetId==target.id
    if options.pearl and dist>12 and dist<56 and tick-lastPearl>=46 and not s.inWeb
        and (teleported or dist>32 or target.feet.Y-s.pos.Y>4) then
        local slot,stack=slotFor(function(it) return it.id=='ender_pearl' end)
        local dir,n=chasePearl(target,now)
        if slot and dir then
            desiredLook=dir
            preciseAim=true
            if equip(slot) and angle(realLook(),dir)<math.rad(5.5) then
                if useInstant(stack,dir) then
                    extra.diagStats.pearls+=1
                    diag('chasePearl','Chasing teleported/remote target',1)
                    lastPearl=tick
                    navMode=teleported and 'PEARL INTERCEPT' or 'SAFE PEARL CHASE'
                end
            end
            return
        end
        -- No safe shot: keep walking/flanking, not staring and firing at the wall.
        navMode='BLOCKED PEARL: PATHFINDING'
    end
    local canLungePath=true
    if options.lunge and dist>7 and dist<45 and clear and not s.inWeb then
        local proposed=horizontal(target.feet-s.pos)
        if proposed.Magnitude>.1 then
            local travel=math.min(17,dist+1.7)
            local origin=s.pos
            -- Sample entire acceleration path; a dash can travel far beyond 1 block.
            for q=0,math.ceil(travel/.65) do
                local pnt=origin+proposed*(q*.65)
                if extra.Physics.webAt(pnt+Vector3.new(0,.35,0)) or
                    extra.Physics.webAt(pnt+Vector3.new(0,1.03,0)) then
                    canLungePath=false
                    break
                end
            end
            local current=os.clock()
            for k=#extra.ownWebs,1,-1 do
                local item=extra.ownWebs[k]
                if current-item.at>8 then table.remove(extra.ownWebs,k)
                else
                    local offset=horizontal(item.pos-origin)
                    local projection=math.clamp(offset:Dot(proposed),0,travel)
                    if (Vector3.new(item.pos.X-(origin.X+proposed.X*projection),0,item.pos.Z-(origin.Z+proposed.Z*projection))).Magnitude<1.8 then
                        canLungePath=false
                    end
                end
            end
            if canLungePath and extra.Physics.webBetween(origin+Vector3.new(0,.65,0),
                origin+proposed*travel+Vector3.new(0,.65,0)) then canLungePath=false end
        end
        if not canLungePath then
            extra.noLungeIntoWeb+=1
            diag('lungeAvoidWeb','Spear dash blocked: web intersects future landing path',2)
        end
    end
    if options.lunge and canLungePath and dist>7 and dist<45 and tick-lastLunge>=32 and clear and not s.inWeb then
        local slot,stack=slotFor(function(it,def) return def.kind=='spear' and it.ench and (it.ench.lunge or 0)>0 end)
        if slot then
            if equip(slot) then
                local dash=horizontal(target.feet-s.pos)
                if dash.Magnitude>.01 then
                    if s.onGround then
                        -- Jump first; next physics tick carries the player upward.
                        wants.jump=true
                        wants.forward=true
                        wants.sprint=true
                        extra.lungePrepAt=tick
                        extra.lungePrepId=target.id
                        navMode='LUNGE III: JUMP WINDUP'
                        diag('lungeWindup','Jumping before spear dash',4)
                        return
                    end
                    local ascending=s.vel.Y>.07
                    if ascending and angle(horizontal(realLook()),dash)<math.rad(26) then
                        if send({a='jab',st=snapshot(realLook())}) then
                            Controller.applyLocalPush(dash*Combat.lungeImpulse(stack.ench.lunge))
                            Controller.lungedAt=tick
                            lastLunge=tick
                            extra.lungePrepId=nil
                            navMode='LUNGE III: AIR DASH'
                            diag('lunge','Jab during upward motion '..string.format('vy %.2f',s.vel.Y),2)
                        end
                    elseif tick-extra.lungePrepAt>12 and s.vel.Y<-.05 then
                        -- Descending: do not waste a long-distance lunge on the ground.
                        extra.lungePrepId=nil
                    end
                end
            end
            return
        end
    end
    if options.disc and clear and dist>=4 and dist<25 and tick-lastDisc>=14 then
        local slot,stack=slotFor(function(it,def) return def.kind=='disc' end)
        if slot then
            local d=discAim(target)
            if d then desiredLook=d;preciseAim=true end
            if equip(slot) and d and angle(realLook(),d)<math.rad(5) then
                if useInstant(stack,d) then lastDisc=tick end
            end
            return
        end
    end
    if options.bow and clear and dist>13 and dist<82 and not s.inWeb and
        (not threatActor or (threatActor.feet-s.pos).Magnitude>10) and not smash then
        local slot=slotFor(function(it) return it.id=='bow' end)
        if slot then
            local d,n,arcClear=bowAim(target)
            if d and arcClear then
                desiredLook=d
                preciseAim=true
                if equip(slot) and angle(realLook(),d)<math.rad(5) and not Hands.using then
                    if beginUse('bow','main','bow',d) then
                        extra.bowState.draws+=1
                        diag('bowDraw','Bow draw requested; verifying native draw state',1.5)
                    end
                end
                navMode='BOW: ALIGN / START'
                return
            end
        end
    end
    if s.onGround and target.feet.Y-s.pos.Y>2.5 and dist<8 then wants.jump=true end
end

Input.isDown = function(key)
    if running and extra.freecam.active then
        -- Physical controls never drive the bot during observation.
