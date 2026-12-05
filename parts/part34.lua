        if key=='use' and mode then return originalIsDown(key) end
        if wants[key]~=nil then return wants[key] end
        return false
    end
    if running and options.hunt and key=='use' and mode then return originalIsDown(key) end
    if running and options.hunt and wants[key]~=nil then return wants[key] end
    return originalIsDown(key)
end

connect(MC.Remotes.Event.OnClientEvent,function(kind,data)
    if not running or type(data)~='table' then return end
    if (kind=='fuse' or kind=='orbital') and typeof(data.pos)=='Vector3' then
        lastExplosivePos=data.pos
        lastExplosiveAt=os.clock()
        return
    end
    if kind~='hurt' then return end
    if options.learn and extra.telemetryEvent then
        extra.telemetryEvent('hurt_packet',{victim=tostring(data.id or ''),
            attacker=tostring(data.attacker or ''),damage=tonumber(data.damage or data.dmg or data.amount) or 0})
    end
    local id=player:GetAttribute('EntityId')
    if options.learn and data.attacker==id and data.id~=id then
        if extra.maceAI.lastHitTarget==data.id and Controller.tickCount-extra.maceAI.lastDamageTick<40 then
            local amount=tonumber(data.damage or data.dmg or data.amount) or 0
            if amount>0 then
                if extra.maceAI.lastHitSmash then
                    extra.maceAI.confirmedSmashes+=1
                    extra.maceChain.hits+=1
                end
                extra.maceAI.damage+=amount
                extra.maceAI.reward(extra.maceAI.lastHitMethod or extra.maceAI.method or 'chain',math.min(10,amount)*.65+1,amount)
                local variant=extra.maceAI.windVariant and extra.maceAI.variants[extra.maceAI.windVariant]
                if variant and not extra.maceAI.variantHit then
                    variant.reward+=math.min(12,amount)*.6+1
                    variant.success+=1
                    extra.maceAI.variantHit=true
                    extra.maceAI.dirty=true
                end
                extra.maceChain.lastConfirmedTick=Controller.tickCount
                extra.maceAI.lastHitTarget=nil
                if extra.maceAI.phase=='afterstrike' and Controller.state and Controller.state.vel.Y>.05 and extra.maceAI.lastHitSmash then
                    extra.maceAI.phase='rebound';extra.maceAI.stageTick=Controller.tickCount
                    extra.maceAI.method='chain'
                    extra.maceChain.launches+=1
                end
            end
        end
        local ok,err=pcall(Brain.confirmServerHit,data.id,data.damage or data.dmg or data.amount)
        if not ok then diag('brainHitError','Server hit accounting: '..tostring(err),3) end
    end
    if data.id==id and data.attacker and data.attacker~=id then
        recentAttackerId=data.attacker
        lastHurtAt=os.clock()
        extra.diagStats.injuries+=1
        diag('hurt','Hit by entity '..tostring(data.attacker)..'; HP='..tostring(player:GetAttribute('Health')),1)
        retreatUntil=Controller.tickCount+math.floor((tonumber(player:GetAttribute('Health')) or 20)<16 and 30 or 10)
    end
end)

local function protectedCombatTick(...)
    if not running then return end
    local ok,err=pcall(combatTick,...)
    if not ok then
        for k in pairs(wants) do wants[k]=false end
        pcall(function() Input.setVirtual('attack',false) end)
        if mode then pcall(stopUse,true) end
        diag('combatRecover','Combat tick recovered: '..tostring(err),3)
    end
end
table.insert(Controller.beforeTick, protectedCombatTick)
local previousHp=tonumber(player:GetAttribute('Health')) or 20
local function observeLife(source)
    if not running then return end
    local aliveAttr=player:GetAttribute('Alive')
    local currentHp=tonumber(player:GetAttribute('Health'))
    local isAlive=aliveAttr==true and currentHp and currentHp>.05
    local isDead=aliveAttr==false or (currentHp and currentHp<=.01)
    local life=Brain.life
    if isAlive then
        if not life.armed then
            life.armed=true
            life.recorded=false
            life.spawnCount+=1
            life.lastSource='respawn:'..tostring(source)
            -- A new life must not inherit the last attacker's killer identity.
            recentAttackerId=nil
            lastHurtAt=-1000
            Brain.frames={}
            Brain.pending={}
            previousHp=currentHp
            diag('brainRespawn','Rearmed death detector for life #'..tostring(life.spawnCount),0)
        end
        Brain.lastAlive=true
        -- Leave previousHp untouched during ordinary combat: afterTick needs
        -- the old value to attribute nonlethal damage accurately.
        return
    end
    if not isDead or not life.armed or life.recorded then return end
    -- Claim the entire death episode BEFORE saving. Alive and Health normally
    -- change separately; both can fire alongside a Heartbeat in the same frame.
    life.armed=false
    life.recorded=true
    life.detected+=1
    life.lastSource=tostring(source)
    life.lastDeathAt=os.clock()
    Brain.lastAlive=false
    if options.learn then
        local finalHp=currentHp or 0
        local lost=math.max(0,previousHp-finalHp)
        if lost>.025 then
            local attacker=os.clock()-lastHurtAt<4 and recentAttackerId or nil
            Brain.hurt(attacker,lost)
        end
        previousHp=finalHp
        local ok,err=pcall(function()
            Brain.death('confirmed death: '..tostring(source)..' / Alive='..tostring(aliveAttr)..
                ' / Health='..tostring(finalHp))
        end)
        if not ok then
            life.saveError='death handler failed: '..tostring(err)
            diag('brainDeathError',life.saveError,0)
        end
    end
end
-- Health/Alive events are fired even if the game immediately cleared
-- Controller.state; Controller.onTick is never required to detect a death.
connect(player:GetAttributeChangedSignal('Alive'),function()observeLife('AliveChanged')end)
connect(player:GetAttributeChangedSignal('Health'),function()observeLife('HealthChanged')end)
connect(player.CharacterRemoving,function()observeLife('CharacterRemoving')end)
connect(player.CharacterAdded,function()observeLife('CharacterAdded')end)
-- Auto respawn must run independently of Controller.beforeTick/onTick: the
-- game's native Client calls Controller.clear() immediately on death.
local function autoRespawnTick()
    if not running then return end
    local r=extra.autoRespawn
    local living=player:GetAttribute('Alive')==true and
        (tonumber(player:GetAttribute('Health')) or 0)>.05 and Controller.state~=nil
    if living then
        if r.wasDead then
            r.successes+=1
            diag('autoRespawnOk','Respawn acknowledged by game, life # '..tostring(r.successes),0)
        end
        r.startedDead=nil
        r.wasDead=false
        return
    end
    if not options.respawn or player:GetAttribute('Alive')~=false then
        r.startedDead=nil
        return
    end
    local gameMode=player:GetAttribute('Mode')
    -- Normal FFA/practice only; never interfere with duel results or JUG lives.
