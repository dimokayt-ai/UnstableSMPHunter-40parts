    local threat,closestDist=nil,math.huge
    -- Inspect ALL nearby opponents, not just the currently selected target.
    for _,person in ipairs(people) do
        local d=(person.feet-s.pos).Magnitude
        if d<14 and d<closestDist then
            local held=person.model:GetAttribute('Held')
            local weapon=''
            if type(held)=='string' and #held<650 then
                local good,data=pcall(Http.JSONDecode,Http,held)
                if good and type(data)=='table' then weapon=tostring(data.id or '') end
            end
            local ranged=weapon=='bow' or weapon=='crossbow' or weapon=='trident' or weapon:find('throwing_disc')
            local limit=ranged and 13 or 5
            if d<limit and los(person,person.feet+Vector3.new(0,1,0),Controller.eye(),true) then
                local aggressive=(recentAttackerId==person.id and now-lastHurtAt<2.5)
                local facing=true
                local head=person.model.PrimaryPart
                if head then
                    local look=horizontal(head.CFrame.LookVector)
                    local toward=horizontal(s.pos-person.feet)
                    if look.Magnitude>.1 and toward.Magnitude>.1 then facing=look:Dot(toward)>-.15 end
                end
                if aggressive or facing or d<2.8 then
                    threat,closestDist=person,d
                end
            end
        end
    end
    return threat~=nil,threat and threat.feet or nil,threat
end

local function enemyHeldId(enemy)
    if not enemy or not enemy.model then return nil end
    local raw=enemy.model:GetAttribute('Held')
    if type(raw)~='string' or #raw>1000 then return nil end
    local ok,obj=pcall(Http.JSONDecode,Http,raw)
    return ok and type(obj)=='table' and obj.id or nil
end
-- Infer when the opponent is NOT currently threatening a melee trade.
-- Never assume that merely holding a sword means a player is hitting us.
extra.exposure=function(t,now)
    if not t or not t.model or not Controller.state then return false,'no target' end
    if t.model:GetAttribute('Using')=='shield' then return false,'blocking' end
    local item=enemyHeldId(t) or ''
    local meleeWeapon=(item:find('sword')~=nil or item:find('axe')~=nil or
        item:find('spear')~=nil or item=='mace' or item:find('trident')~=nil)
    local near=horizontal(Controller.state.pos-t.feet)
    local looking=false
    local root=t.model.PrimaryPart
    if root and near.Magnitude>.1 then
        looking=horizontal(root.CFrame.LookVector):Dot(near)>0.26
    end
    local vel=motion[t.id] and motion[t.id].vel or Vector3.zero
    local retreating=near.Magnitude>.1 and vel:Dot(-near)>1.7
    local freshDamage=(recentAttackerId==t.id and now-lastHurtAt<3.2)
    local unarmed=not meleeWeapon
    local idle=(not freshDamage and now-lastHurtAt>3.4)
    local vulnerable=unarmed or (retreating and not freshDamage) or
        (not looking and idle) or (idle and not meleeWeapon)
    local why=unarmed and ('no melee weapon: '..item) or
        (retreating and 'retreating') or (not looking and 'looking away') or
        (idle and 'not dealing damage') or 'actively fighting'
    return vulnerable,why
end

-- The game uses a 20Hz Minecraft-style simulation: vertical speed is
-- in blocks/tick, gravity .08, drag .98. Predict a FALLING attacker's
-- arrival near our HEAD, not only the eventual ground landing.
extra.predictMaceDrop=function(enemy,velocity,me)
    if not enemy or not enemy.feet or not me then return nil end
    local elevation=enemy.feet.Y-me.Y
    if elevation<1.15 or elevation>52 then return nil end
    local x,z=enemy.feet.X,enemy.feet.Z
    local y=enemy.feet.Y
    local vy=math.clamp(velocity.Y/20,-3.8,2.2)
    local vx=math.clamp(velocity.X/20,-3.0,3.0)
    local vz=math.clamp(velocity.Z/20,-3.0,3.0)
    local contact=nil
    local landing=nil
    for tick=1,54 do
        -- Airborne horizontal movement is less predictable than falling Y:
        -- damp extrapolation slightly as the prediction horizon lengthens.
        x+=vx;z+=vz
        vy=(vy-Config.GRAVITY)*(Config.DRAG_Y or .98)
        y+=vy
        vx*=.997;vz*=.997
        if not contact and y<=me.Y+2.15 then
            contact={point=Vector3.new(x,me.Y,z),tt=tick*.05,vertical=velocity.Y}
        end
        if y<=me.Y+.15 then
            landing=Vector3.new(x,me.Y,z)
            break
        end
    end
    if not contact then return nil end
    return {point=contact.point,tt=contact.tt,
        landing=landing or Vector3.new(x,me.Y,z),
        separation=Vector3.new(x-me.X,0,z-me.Z).Magnitude}
end

local function smashDanger(now)
    if not options.smashguard or not Controller.state then return nil end
    if now-extra.lastSmashScan<.05 then return extra.smashCached end
    extra.lastSmashScan=now
    local s=Controller.state
    local ok,ts=pcall(World.targets)
    if not ok then extra.smashCached=nil;return nil end
    local best,bestScore=nil,-math.huge
    for _,e in ipairs(ts) do
        local held=enemyHeldId(e)
        if held=='mace' then extra.maceLastSeen[e.id]=now end
        if held and held:find('spear',1,true) then extra.glideSpearCache[e.id]=now end
        local gliding=options.elytra and e.model:GetAttribute('HasElytra')==true and e.model:GetAttribute('Gliding')==true
        local elevation=e.feet.Y-s.pos.Y
        local v=sampleVelocity(e,now)
        local hasMace=held=='mace' or (now-(extra.maceLastSeen[e.id] or -1000)<2.6)
        local potentiallyMace=hasMace or (held=='wind_charge' and elevation>3.1)
        local spear=(held and held:find('spear',1,true)) or
            (now-(extra.glideSpearCache[e.id] or -1000)<1.8)
        if gliding and (e.feet-s.pos).Magnitude<51 then
            local root=e.model.PrimaryPart
            local rootV=root and root.AssemblyLinearVelocity/Config.BLOCK or Vector3.zero
            if rootV.Magnitude<1 or rootV.Magnitude>82 then rootV=v end
            local motionV=rootV.Magnitude>v.Magnitude and rootV or v
            local rel=s.pos-e.feet
            local relativeV=motionV-s.vel*20
            local closing=rel:Dot(relativeV)>1
            local approach=math.clamp(rel:Dot(relativeV)/math.max(relativeV:Dot(relativeV),1),0,1.65)
            local closest=(rel-relativeV*approach).Magnitude
            local error=rel-relativeV*approach
            local sep=Vector3.new(error.X,0,error.Z).Magnitude
            local lossPenalty=options.learn and math.min(3,Brain.styleEntry(spear and 'elytra_spear' or 'elytra_mace').deaths or 0) or 0
            if closing and approach<1.55+lossPenalty*.12 and
                closest<6.2+lossPenalty*.5 and motionV.Magnitude>5 then
                local spearAttack=spear and not hasMace
                local score=26-closest*2.0-approach*3+(spearAttack and 10 or 0)+(hasMace and 5 or 0)
                if score>bestScore then
                    bestScore=score
                    best={enemy=e,velocity=motionV,point=e.feet+motionV*approach,
                        tt=math.max(.05,approach),elevation=elevation,separation=sep,
