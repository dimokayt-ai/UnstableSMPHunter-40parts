        local future=t.feet+(motion[t.id] and horizontal(motion[t.id].vel)*.075 or Vector3.zero)
        local aim=aimTo(future+Vector3.new(0,1.05,0))
        if aim then desiredLook=aim;preciseAim=true end
        if not equip(blade) then
            navMode='RAGE: READY GROUND FINISHER';return true
        end
        local charge=Hands.strength(Controller.alpha())
        if gap<3.02 and charge>.88 and tick-lastAttack>=10 and aim and
            angle(realLook(),aim)<math.rad(5.3) then
            local hit=World.pick(Controller.eye(),realLook(),3.25)
            if (hit and hit.id==t.id) or
                (gap<2.65 and los(t,Controller.eye(),at(t),true)) then
                -- World.pick can fail on fast-moving/sneaking hitboxes between
                -- local ticks. Native Hands.attack still performs its own
                -- authoritative pick, so try a LOS-validated close swing.
                local ok=pcall(function()Input.setVirtual('attack',true)end)
                if ok then
                    lastAttack=tick;r.closePunches+=1;r.lastHit=tick
                    r.meleeUntil=tick+18
                    if options.learn then Brain.recordAttack(t,charge,false) end
                    diag('rageGroundHit','Fallback sword against unreachable/stalled target',.30)
                    task.delay(.07,function()pcall(function()Input.setVirtual('attack',false)end)end)
                end
            else
                if tick%6==0 then r.blockedMelee+=1 end
                -- An obstructed/overlapping hitbox must produce a side-step,
                -- not an endless stationary sequence of failed attack attempts.
                local toward=horizontal(t.feet-s.pos)
                if toward.Magnitude>.01 then
                    local side=Vector3.new(-toward.Z,0,toward.X)
                    if (tick//18)%2==0 then side=-side end
                    if clearDistance(s.pos+Vector3.new(0,.9,0),side,2.1)>1.75 then
                        local floor=World.blockRay(s.pos+side*1.6+Vector3.new(0,1.2,0),-Vector3.yAxis,5.5,{'Solid'})
                        if floor and floor.normal.Y>.65 and math.abs(floor.pos.Y-s.pos.Y)<2 then
                            steer(side);wants.sprint=true
                        end
                    end
                end
            end
        end
        -- Maintain contact, but do not push enemies off a cliff or into web.
        local d=horizontal(t.feet-s.pos)
        if gap>2.0 and d.Magnitude>.01 and
            clearDistance(s.pos+Vector3.new(0,.8,0),d,2.2)>1.35 then
            steer(d);wants.sprint=true
        end
        navMode='RAGE: CLOSE-RANGE PRESSURE / PUNISH'
        if tick-r.pressureSince>120 and r.closePunches>0 then
            r.pressureSince=tick;r.meleeUntil=-1000
        end
        return true
    end
    -- Move into range instead of matching a crouch-walk's speed.
    if gap>2.5 and gap<3.45 and moving<2.7 then
        local ahead=t.feet+(motion[t.id] and horizontal(motion[t.id].vel)*.17 or Vector3.zero)
        local direction=horizontal(ahead-s.pos)
        if direction.Magnitude>.01 then steer(direction);wants.sprint=true end
        navMode='RAGE: CLOSE DISTANCE / NO PASSIVE FOLLOW'
    end
    return false
end

local function combatTick()
    if not running then return end
    local tick=Controller.tickCount
    for k in pairs(wants) do wants[k]=false end
    desiredLook=nil
    if extra.restockBusy then
        navMode='RESTOCKING INVENTORY'
        return
    end
    if not options.hunt or not alive() then
        if extra.trapMining then pcall(function()Input.setVirtual('attack',false)end);extra.trapMining=false end
        target=nil
        if mode then stopUse() end
        if webAttack then Input.setVirtual('attack',false);webAttack=false end
        return
    end
    local now=os.clock()
    if tick-lastScan>=3 or not refreshTargetInfo(target) or now-lastHurtAt<.3 then
        target=chooseTarget(now)
        lastScan=tick
    end
    if not target or not refreshTargetInfo(target) then
        if extra.trapMining then pcall(function()Input.setVirtual('attack',false)end);extra.trapMining=false end
        local food=tonumber(player:GetAttribute('Food')) or 20
        if stepFoodMode(nil,tick) then return end
        if mode then stopUse() end
        if food<=16 and tryFood(nil,tick,food,tonumber(player:GetAttribute('Health')) or 20) then return end
        if tryBuffs(tick) then return end
        navMode='NO TARGET / RESUPPLY'
        return
    end
    local s=Controller.state
    local dist=(target.feet-s.pos).Magnitude
    local aim=aimTo(at(target))
    if not aim then return end
    if tryBuffs(tick) then return end
    sampleVelocity(target,now)
    desiredLook=aim
    preciseAim=false
    local hp=tonumber(player:GetAttribute('Health')) or 20
    local hunger=tonumber(player:GetAttribute('Food')) or 20
    local smash=smashDanger(now)
    local seenMace=false
    for _,enemy in ipairs(World.targets()) do
        local d=(enemy.feet-s.pos).Magnitude
        if d<50 then
            local held=enemyHeldId(enemy)
            if held=='mace' or (options.elytra and enemy.model:GetAttribute('HasElytra')==true and enemy.model:GetAttribute('Gliding')==true and (held=='mace' or held=='wind_charge')) or (held=='wind_charge' and enemy.feet.Y-s.pos.Y>2.2) or
                (now-(extra.maceLastSeen[enemy.id] or -1000)<3 and enemy.feet.Y-s.pos.Y>1.2) then
                seenMace=true
                break
            end
        end
    end
    if seenMace then extra.lastMaceSeenAt=now end
    local macePrecaution=now-extra.lastMaceSeenAt<7
    local threat,threatOrigin,threatActor=dangerNear(target,dist,now)
    local exposed,exposureWhy=extra.exposure(target,now)
    local blast,blastPos,blastDist=explosionThreat(now)
    local learnedPlan=Brain.policy(target,dist,hp)
    if options.learn then
        local observed=Brain.entry(target)
        local remembered=observed and (observed.hits or 0)+(observed.misses or 0) or 0
        if learnedPlan=='pressure' and hp>14 and (not smash or smash.tt>1.2) and
            not blast and not s.inWeb and (exposed or remembered>3) then
            -- Saved attack/defend outcomes shift how readily we drop our guard.
            shieldRestUntil=math.max(shieldRestUntil,tick+8)
        end
    end
    local currentThreat=threatActor or target
    if blast and blastDist<7 and blastPos then currentThreat={feet=blastPos} end
    local nearestEnemyDist=math.huge
    local multiThreats=0
    for _,person in ipairs(World.targets()) do
        local d=(person.feet-s.pos).Magnitude
        if d<nearestEnemyDist then nearestEnemyDist=d end
        if d<5.5 then multiThreats=multiThreats+1 end
    end
    local emergency=(options.panicpearl and options.pearl and
        ((hp<8.2 and nearestEnemyDist<13) or (hp<12 and multiThreats>=2) or
         (blast and blastDist<6.2 and hp<12.5) or
         (s.inWeb and hp<11 and nearestEnemyDist<6)))

    -- If critically hurt, emergency pearl is allowed before web Lunge.
