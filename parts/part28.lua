    if not options.food or mode or food>16 or tick-extra.lastFoodAt<18 then return false end
    -- Get a proper food item: do not burn golden apples for minor hunger when steak is available.
    local idx,stack=slotFor(function(it) return it.id=='cooked_beef' end)
    if not idx and food<=11 then
        idx,stack=slotFor(function(it) return it.id=='golden_apple' end)
    end
    if not idx then
        if food<=16 then diag('foodNeeded','Low hunger '..tostring(food)..': steak must be restocked',8) end
        return false
    end
    if t then
        fleeFrom(t,true)
        navMode='HUNGER: EAT / RETREAT'
    else
        navMode='HUNGER: EAT'
    end
    if equip(idx) then
        local dir=realLook()
        if beginUse('food','main',stack.id,dir) then
            extra.lastFoodAt=tick
            diag('eat','Start eating '..stack.id..' at food '..food,1)
        end
    end
    return true
end
local function stepFoodMode(t,tick)
    if mode~='food' then return false end
    if t then fleeFrom(t,true) end
    local food=tonumber(player:GetAttribute('Food')) or 20
    if tick-modeStart>=37 or food>=19 or (Hands.using==nil and tick-modeStart>8) then
        stopUse()
        diag('foodDone','Food now '..food,2)
    end
    return true
end

-- Cobweb finisher: favor a clean head hit on ANY trapped target.
-- When fully enclosed, mine only the block touching that enemy's hitbox.
local function trapFinisher(t,dist,tick,now)
    if extra.trapMining and tick-extra.trapMineStart>18 then
        pcall(function()Input.setVirtual('attack',false)end)
        extra.trapMining=false
    end
    if not t or dist>6.5 or Controller.state.inWeb then return false end
    local ownTrap=options.smashguard and extra.recentTrapPos and now-extra.lastTrapLife<=7 and
        (t.feet-extra.recentTrapPos).Magnitude<=3.5 and
        (not extra.trapVictimId or t.id==extra.trapVictimId)
    local inWeb=extra.Physics.webAt(t.feet+Vector3.new(0,.45,0)) or
        extra.Physics.webAt(t.feet+Vector3.new(0,1.0,0)) or
        extra.Physics.webAt(t.feet+Vector3.new(0,1.55,0))
    if not inWeb or (not ownTrap and dist>5) then return false end
    local eye=Controller.eye()
    if not eye then return false end
    local head=at(t,math.min(1.95,t.height*.97))
    local headDir=aimTo(head)
    if headDir and los(t,eye,head,true) then
        if extra.trapMining then
            pcall(function()Input.setVirtual('attack',false)end)
            extra.trapMining=false
        end
        desiredLook=headDir
        preciseAim=true
        if dist>2.65 then
            local approach=horizontal(t.feet-Controller.state.pos)
            if approach.Magnitude>.01 then
                steer(approach)
                wants.sprint=dist>4
            end
        else
            for k in pairs(wants) do wants[k]=false end
        end
        navMode='WEB FINISHER: SWORD TO HEAD'
        if dist<3.7 and angle(realLook(),headDir)<math.rad(11) then
            local beforeSwings=extra.diagStats.swings
            melee(t,dist,headDir,tick)
            if extra.diagStats.swings>beforeSwings then
                extra.diagStats.trapFinish+=1
                diag('trapHit','Sword click sent toward exposed web victim',2)
            end
        end
        return true
    end
    -- Walk laterally for a clean angle WITHOUT backing off from the trapped target.
    local delta=horizontal(t.feet-Controller.state.pos)
    local cross=delta.Magnitude>.05 and Vector3.new(-delta.Z,0,delta.X) or Vector3.new(1,0,0)
    if (ownTrap and now-extra.lastTrapLife<1.0) or dist>3.1 then
        -- Close distance first; circling forever at weapon range achieves no damage.
        local sidestep=horizontal(cross*sideSign*(dist>3.3 and .25 or 1)+
            delta*(dist>3.3 and 1.4 or -.1))
        if sidestep.Magnitude>.05 then steer(sidestep) end
        wants.sprint=dist>4
        desiredLook=headDir or aimTo(t.feet+Vector3.new(0,1.3,0))
        navMode='WEB FINISHER: CIRCLING / OPEN ANGLE'
        diag('trapFlank','Circling trapped target instead of retreating',2)
        return true
    end
    -- Entire enemy inside the web: remove only the occluding block around
    -- THAT ENEMY, even if a different player placed it. Never farm random webs.
    local dir=headDir or aimTo(t.feet+Vector3.new(0,1.15,0))
    if not dir then return true end
    local web=World.blockRay(eye,dir,4.5,{'Webs'})
    if not web or (web.pos-t.feet).Magnitude>2.1 then
        local sidestep=horizontal(cross*sideSign+delta*.22)
        if sidestep.Magnitude>.05 then steer(sidestep) end
        navMode='WEB FINISHER: SEEK BLOCKING WEB'
        return true
    end
    if extra.trapMining then
        desiredLook=dir
        navMode='WEB FINISHER: BREAK ENCLOSING WEB'
        return true
    end
    if now-extra.lastTrapBreak<.55 then return true end
    local sword=slotFor(function(it,def)return def.kind=='sword' end)
    if not sword then return true end
    desiredLook=dir
    preciseAim=true
    navMode='WEB FINISHER: OPEN WEB HITBOX'
    if equip(sword) and angle(realLook(),dir)<math.rad(9) then
        pcall(function() Input.setVirtual('attack',true) end)
        extra.trapMining=true
        extra.trapMineStart=tick
        extra.lastTrapBreak=now
        diag('trapOpen','Breaking only web covering trapped target',2)
    end
    return true
end


-- Rage ground finisher: close enemies were previously followed forever when
-- windOK=false. Sword is a limited fallback for stalled/shift-walking players,
-- NEVER for airborne smash, and only with a server-visible hitbox.
extra.rageMelee=function(t,dist,tick,hp,smash)
    local r=extra.rage
    local s=Controller.state
    if not s or not options.rage or mode or s.gliding or s.inWeb or s.inWater or
        extra.maceAI.phase or hp<7.6 or (smash and smash.tt<1.6) then
        -- A temporary defensive interruption should not erase evidence that
        -- we were stuck in range against the very same opponent.
        if not options.rage or s.gliding or s.inWeb or s.inWater or hp<7.6 then
            r.lockId=nil;r.pressureSince=-1000;r.meleeUntil=-1000
        end
        return false
    end
    local gap=horizontal(t.feet-s.pos).Magnitude
    if r.lockId~=t.id then
        r.lockId=t.id;r.pressureSince=tick;r.meleeUntil=-1000
    end
    if gap>3.45 or math.abs(t.feet.Y-s.pos.Y)>2.5 then
        r.pressureSince=tick;r.meleeUntil=-1000
        return false
    end
    local slow=t.model:GetAttribute('Sneaking')==true
    local moving=motion[t.id] and horizontal(motion[t.id].vel).Magnitude or 0
    local stalled=tick-r.pressureSince>30
    if slow or (moving<2.5 and stalled) or (tick<r.meleeUntil) then
        -- Limited window; no endless sword camp and no item swap every tick.
        r.meleeUntil=math.max(r.meleeUntil,tick+5)
        if not s.onGround and s.fallDistance>Combat.SMASH_MIN_FALL then return false end
        local blade=slotFor(function(it,def)return def.kind=='sword' and it.id=='netherite_sword' end) or
            slotFor(function(it,def)return def.kind=='sword' end)
        if not blade then return false end
