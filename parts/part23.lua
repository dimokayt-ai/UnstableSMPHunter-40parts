    return chosen or fallback
end
local function maceFloorAt(point)
    -- Do not confuse flying high above NORMAL ground with the abyss: ray far
    -- enough to detect the map, reject true holes and floors far below arena.
    local ray=World.blockRay(point+Vector3.new(0,3.5,0),Vector3.new(0,-1,0),160,{'Solid'})
    return ray and ray.normal.Y>.50 and ray.pos.Y> -90, ray and ray.pos.Y or -1000
end
local function maceSafeFlightLook(raw,tick)
    local old=MaceAI.flightSafetyCache
    if old and tick-old.tick<=2 and angle(raw,old.raw)<math.rad(18) then
        return old.look,old.avoid
    end
    local state=Controller.state
    if not state then return raw,false end
    local vel=state.vel
    local velocityH=Vector3.new(vel.X,0,vel.Z)
    local heading=Vector3.new(raw.X,0,raw.Z)
    if heading.Magnitude<.03 then heading=velocityH end
    if heading.Magnitude<.03 then heading=horizontal(realLook()) end
    if heading.Magnitude<.03 then heading=Vector3.new(0,0,-1) end
    heading=heading.Unit
    local speed=velocityH.Magnitude
    local lookahead=math.clamp(10+speed*17,12,38)
    local roof=World.blockRay(state.pos+Vector3.new(0,1.45,0),Vector3.yAxis,9.5,{'Solid'})
    local head=state.pos+Vector3.new(0,1.15,0)
    -- Three future collision probes; do not turn the camera toward enemies
    -- if that would fly us into terrain.
    local wall=World.blockRay(head,heading,lookahead,{'Solid'})
    local inertia=velocityH.Magnitude>.05 and World.blockRay(head,velocityH.Unit,lookahead,{'Solid'}) or nil
    local ahead=state.pos+heading*(math.clamp(5+speed*10,7,17))+
        Vector3.new(vel.X,0,vel.Z)*math.min(7,lookahead/3)
    local floorOK,floorY=maceFloorAt(ahead)
    local roofThreat=roof and roof.dist<math.clamp(3.2+math.max(0,vel.Y)*12,3.2,8.0)
    local wallThreat=(wall and wall.dist<math.clamp(3.7+speed*15,4.5,lookahead)) or
        (inertia and inertia.dist<math.clamp(3.7+speed*13,4.5,lookahead))
    local emptyFloor=not floorOK
    local floorNear=floorOK and state.pos.Y-floorY<math.clamp(2.7-math.min(0,vel.Y)*3,2.7,5.5)
    local risk=roofThreat or wallThreat or emptyFloor or (floorNear and vel.Y<-.10)
    if not risk then
        -- Never deliberately point straight down during powered flight.
        local result=Vector3.new(heading.X,math.clamp(raw.Y,-.15,.48),heading.Z).Unit
        MaceAI.flightSafetyCache={tick=tick,raw=raw,look=result,avoid=false}
        return result,false
    end
    local chosen,score=nil,-math.huge
    for _,angleDeg in ipairs({0,35,-35,65,-65,95,-95,145,-145}) do
        local a=math.rad(angleDeg)
        local d=Vector3.new(heading.X*math.cos(a)-heading.Z*math.sin(a),0,
                            heading.X*math.sin(a)+heading.Z*math.cos(a))
        local obstacle=World.blockRay(head,d,lookahead,{'Solid'})
        local free=obstacle and obstacle.dist or lookahead
        local probe=state.pos+d*math.clamp(6+speed*10,8,16)
        local hasFloor,landingY=maceFloorAt(probe)
        local scoreNow=free*2.5+(hasFloor and 26 or -45)-math.abs(angleDeg)*.10
        if hasFloor and state.pos.Y-landingY<2.5 and vel.Y<-.08 then scoreNow-=7 end
        if free<3.5 then scoreNow-=35 end
        if scoreNow>score then chosen,score=d,scoreNow end
    end
    if roofThreat then extra.mobility.flightRoof+=1 end
    if wallThreat then extra.mobility.flightWalls+=1 end
    if emptyFloor then extra.mobility.flightVoids+=1 end
    extra.mobility.flightAvoids+=1
    local pitch=roofThreat and -.30 or (floorNear and .65 or (emptyFloor and .38 or .19))
    local safer=chosen or -heading
    -- When no safe corridor is available, slow down by steering away from the
    -- obstacle; avoid a suicidal straight dive at the nearest player.
    local result=(safer+Vector3.new(0,pitch,0)).Unit
    MaceAI.flightSafetyCache={tick=tick,raw=raw,look=result,avoid=true}
    return result,true
end
local function maceStableFlightLook(raw,tick)
    local safe,avoiding=maceSafeFlightLook(raw,tick)
    local prior=MaceAI.flightLook
    if prior and prior.Magnitude>.5 then
        -- Max ~11 degrees per native game tick: prevents violent camera swings.
        local dot=math.clamp(prior:Dot(safe),-1,1)
        local turn=math.acos(dot)
        local alpha=turn>.0001 and math.min(.19,math.rad(11)/turn) or 1
        safe=(prior:Lerp(safe,alpha)).Unit
    end
    MaceAI.flightLook=safe
    MaceAI.flightAvoiding=avoiding
    return safe,avoiding
end
local function maceSteer(target,eta)
    local s=Controller.state
    local predicted=maceAim(target,eta)
    -- Brake for existing momentum, otherwise we sail beyond the landing point.
    local extrapolate=math.clamp(eta*20,1,8)*.65
    local ahead=s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*extrapolate
    local error=Vector3.new(predicted.X-ahead.X,0,predicted.Z-ahead.Z)
    if error.Magnitude>.25 and
        clearDistance(s.pos+Vector3.new(0,.85,0),error.Unit,2)>1.2 then
        steer(error.Unit)
    end
    desiredLook=aimTo(predicted+Vector3.new(0,1.05,0)) or desiredLook
    preciseAim=true
end
local function maceStrike(target,dist,tick)
    local s=Controller.state
    if not s or s.gliding or s.inWater or s.inWeb or s.onGround or s.vel.Y>=-.018 then return false end
    local canSmash=s.fallDistance>Combat.SMASH_MIN_FALL+.015
    -- Even at insufficient height, use the MACE to hit; vanilla and this
    -- game's physics only trigger Wind Burst when fallDistance > 1.5.
    MaceAI.fallWindows+=1
    local aboveEnemy=s.pos.Y-target.feet.Y
    -- Reserve the swing for a genuine fall smash and for the bottom of the
    -- descent. A midair tap at 0.8 blocks wastes Wind Burst and its cooldown.
    -- The enemy's torso can be hit while our feet are ~0-2 blocks above it.
    if aboveEnemy>2.35 or aboveEnemy<-.55 or dist>3.4 then return false end
    if not canSmash then
        MaceAI.prematureStrikesPrevented=(MaceAI.prematureStrikesPrevented or 0)+1
        return true
    end
    MaceAI.reachWindows+=1
    local slot=maceBestSlot()
    if not slot or not equip(slot) then return true end
    local aim=aimTo(at(target,1.02))
    if not aim then return true end
    desiredLook=aim;preciseAim=true
    if angle(realLook(),aim)>math.rad(12) or not los(target,Controller.eye(),at(target),true) then return true end
    local hit,hd=World.pick(Controller.eye(),realLook(),3.27)
    if not hit or hit.id~=target.id or (hd and hd>3.21) then return true end
    -- Attack as soon as the collision is real: waiting for 0.6-speed cooldown
    -- burns the one-tick impact window. Prioritise wind-burst chaining.
    local charge=Hands.strength(Controller.alpha())
    if charge<.25 then MaceAI.lowChargeWindows+=1;return true end
    if tick-lastAttack<3 then return true end
    if pcall(function()Input.setVirtual('attack',true)end) then
        lastAttack=tick
        if canSmash then MaceAI.smashes+=1 else extra.maceChain.normalSwings+=1 end
        MaceAI.lastDamageTick=tick
        MaceAI.lastHitTarget=target.id
        MaceAI.lastHitMethod=MaceAI.method or 'chain'
        MaceAI.lastHitSmash=canSmash
