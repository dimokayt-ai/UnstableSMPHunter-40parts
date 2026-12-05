    if not canCrit and tick-lastAttack<delay then return true end
    -- Real jump-critical window: jump while already in weapon reach, wait for the
    -- first DOWNWARD tick, cancel sprint, strike before touching the ground.
    local cycle=extra.critCycle
    if cycle and (cycle.id~=t.id or tick-cycle.start>18 or not canCrit or dist>3.55) then
        extra.critCycle=nil
        cycle=nil
    end
    if canCrit and not cycle and s.onGround and dist<3.18 and dist>.68 and
        tick-lastCritJump>=7 then
        local ceiling=World.blockRay(s.pos+Vector3.new(0,1.65,0),Vector3.new(0,1,0),1.05,{'Solid'})
        if not ceiling then
            extra.critCycle={id=t.id,start=tick,seenAir=false,reason=why}
            extra.critStats.started+=1
            wants.jump=true
            wants.sprint=false
            wants.forward=dist>2.25
            lastCritJump=tick
            navMode='CRIT: JUMP WINDUP'
            diag('critStart','Jump for vulnerability: '..why,1.4)
            return true
        end
    end
    cycle=extra.critCycle
    if cycle and cycle.id==t.id then
        wants.sprint=false
        wants.back=false
        if not s.onGround and not cycle.seenAir then
            cycle.seenAir=true
            extra.critStats.actualJumps+=1
        end
        if cycle.seenAir and s.onGround then
            -- Don't discard a fully charged attack just because the critical
            -- window was missed: deal a normal hit instead of idling a tick.
            extra.critCycle=nil
            extra.critStats.landMiss+=1
            if charge>=.94 then extra.critStats.groundFallback+=1 end
            cycle=nil
            navMode='CRIT: LANDING / INSTANT RE-ENGAGE'
        elseif not critical then
            wants.jump=true -- never release the held jump during an active crit hop
            if dist>2.45 then wants.forward=true end
            navMode='CRIT: WAIT FOR DESCENT'
            return true
        else
            -- We are falling now. Aim and swing immediately if ray/hitbox is valid.
            navMode='CRIT: DESCENDING HIT'
        end
    elseif canCrit and not critical and not s.onGround then
        -- Opportunistic airborne critical; wait only for descent, not next jump.
        wants.sprint=false
        return true
    end
    local trainedCharge=(options.learn and Brain.planStyle and Brain.styleEntry(Brain.planStyle).charge) or .955
    if canCrit and charge<trainedCharge then
        navMode='CRIT: CHARGE '..string.format('%.0f%%',charge*100)
        return true
    end
    if blocking and Hands.strength(Controller.alpha())<.96 then
        navMode='AXE: WAIT FULL CHARGE'
        return true
    end
    local eye=Controller.eye()
    local dir=realLook()
    local tr=extra.practice
    local reach=(options.practice and player:GetAttribute('Mode')=='practice') and tr.reach or 3.16
    local hit,hitDist=World.pick(eye,dir,reach+.02)
    if not hit or hit.id~=t.id or (hitDist and hitDist>reach) then return true end
    if not los(t,eye,at(t),true) then return true end
    if angle(dir,aim)>math.rad(blocking and 8 or 10) then return true end
    if cycle and cycle.id==t.id and not critical then return true end
    local pressed=pcall(function() Input.setVirtual('attack',true) end)
    if pressed then
        extra.diagStats.swings+=1
        if options.learn then Brain.recordAttack(t,charge,critical) end
        lastAttack=tick
        lastMeleePulse=tick
        if cycle and cycle.id==t.id then
            extra.diagStats.crits=(extra.diagStats.crits or 0)+1
            extra.critStats.confirmedCrits+=1 -- legacy metric: critical swings, NOT server-confirmed critical hits
            diag('critStrike',string.format('Critical swing: fall %.2f, HUD charge %.0f%%',s.fallDistance,charge*100),.35)
            extra.critCycle=nil
        end
        if blocking then
            extra.diagStats.axeSwings+=1
            extra.recentShieldAttempt={id=t.id,time=os.clock(),using=t.model:GetAttribute('Using')}
            diag('axeBreak','Fully charged axe strike at blocking '..t.model.Name,1.2)
        end
        if options.practice and player:GetAttribute('Mode')=='practice' and t.id<0 then
            tr.attempts+=1
            tr.pending[#tr.pending+1]={id=t.id,model=t.model,health=tonumber(t.model:GetAttribute('Health')) or 20,t=os.clock(),strength=Hands.strength(0),crit=critical}
            if #tr.pending>10 then table.remove(tr.pending,1) end
        end
        task.delay(.085,function() pcall(function() Input.setVirtual('attack',false) end) end)
    end
    return true
end


do
-- Adaptive MACE pilot. Learns the strongest VERIFIED attack route, not a visual-only flight effect.
-- Separate from the existing opponent-policy bandit. All uses go through the game's normal Input.
local MaceAI=extra.maceAI
local function maceSave(force)
    if not options.learn or type(writefile)~='function' then return false end
    if not force and (not MaceAI.dirty or os.clock()-MaceAI.savedAt<14) then return false end
    MaceAI.savedAt=os.clock()
    local payload={version=4,arms=MaceAI.arms,smashes=MaceAI.smashes,
        confirmedSmashes=MaceAI.confirmedSmashes,misses=MaceAI.misses,damage=MaceAI.damage,
        windLaunches=MaceAI.windLaunches,rocketLaunches=MaceAI.rocketLaunches,
        variants=MaceAI.variants,pearlTests=MaceAI.pearlTests or 0,
        pearlSuccess=MaceAI.pearlSuccess or 0,pearlFailures=MaceAI.pearlFailures or 0}
    local ok=pcall(function()writefile(MaceAI.file,Http:JSONEncode(payload))end)
    if ok then MaceAI.dirty=false end
    return ok
end
if type(readfile)=='function' then
    local ok,raw=pcall(readfile,MaceAI.file)
    if ok and type(raw)=='string' and #raw<70000 then
        local parsed,data=pcall(Http.JSONDecode,Http,raw)
        if parsed and type(data)=='table' and (data.version==4 or data.version==3) then
            if type(data.arms)=='table' then
                for key in pairs(MaceAI.arms) do
                    local old=data.arms[key]
                    if type(old)=='table' then
                        for _,field in ipairs({'n','reward','damage','success'}) do
                            if type(old[field])=='number' then
                                MaceAI.arms[key][field]=math.clamp(old[field],-100000,100000)
                            end
                        end
                    end
                end
            end
            if type(data.variants)=='table' then
                for key,arm in pairs(MaceAI.variants) do
                    local old=data.variants[key]
                    if type(old)=='table' then
                        for _,field in ipairs({'n','reward','success'}) do
                            if type(old[field])=='number' then arm[field]=math.clamp(old[field],-10000,10000)end
                        end
                    end
                end
            end
            for _,field in ipairs({'smashes','confirmedSmashes','misses','damage','windLaunches','rocketLaunches','pearlTests','pearlSuccess','pearlFailures'}) do
