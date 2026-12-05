    -- Never convert a historical death into a permanent no-attack loop.
    local rememberedLosses=(old.deaths or 0)+(entry and entry.deaths or 0)*.22
    local caution=math.min(.70,.14*rememberedLosses)
    priors.space+=low and caution or caution*.28
    priors.flank+=low and -.08 or caution*.30
    if options.learn and extra.telemetryScores then
        local micro,key=extra.telemetryScores(style,dist,hp)
        extra.lastMicroContext=key
        for plan,bias in pairs(micro) do
            priors[plan]=(priors[plan] or 0)+math.clamp(bias,-.85,.85)
        end
    end
    local total=0
    for _,v in pairs(old.arms) do total+=(v.n or 0) end
    local pick,score=nil,-math.huge
    for _,plan in ipairs({'pressure','guard','flank','space'}) do
        local arm=Brain.arm(style,plan)
        local n=arm.n or 0
        -- Real damage rewards and deaths; sparse arms get another chance,
        -- but no arm receives unbounded exploratory bonuses.
        local avg=(arm.reward or 0)/math.max(3,n)
        local payoff=math.clamp(avg*1.45,-1.25,1.05)
        local exploration=math.min(1.10,math.sqrt(math.log(total+4)/(n+2))*.58)
        local value=(priors[plan] or 0)+payoff+exploration
        if value>score then pick,score=plan,value end
    end
    Brain.plan=pick or 'pressure'
    if options.learn and extra.telemetryOpenPlan then extra.telemetryOpenPlan(style,Brain.plan,extra.lastMicroContext) end
    return Brain.plan
end
function Brain.recordAttack(t,charge,critical)
    if not options.learn or not t or t.id<0 then return end
    local e=Brain.entry(t)
    local hp=tonumber(t.model:GetAttribute('Health'))
    if not hp then return end
    if #Brain.pending>12 then table.remove(Brain.pending,1) end
    Brain.pending[#Brain.pending+1]={id=t.id,model=t.model,hp=hp,t=os.clock(),
        style=Brain.style(t),plan=Brain.plan,charge=charge,crit=critical,name=e.name}
    Brain.data.global.attempts+=1
    Brain.dirty=true
    if extra.telemetryEvent then extra.telemetryEvent('attack_attempt',{target=tostring(t.id),charge=math.floor(charge*1000)/1000,crit=critical and 1 or 0,plan=Brain.plan}) end
end
-- Only a native server hurt event with attacker == our EntityId can confirm
-- damage CAUSED BY THIS BOT. Enemy HP drops alone are ambiguous in crowded FFA.
function Brain.confirmServerHit(victim,damage)
    if not options.learn then return end
    local amount=tonumber(damage) or 0
    if amount<=0 then return end
    local id=tostring(victim)
    local now=os.clock()
    local match
    for i=#Brain.pending,1,-1 do
        local attempt=Brain.pending[i]
        if tostring(attempt.id)==id and now-attempt.t<1.6 then
            match=attempt
            table.remove(Brain.pending,i)
            break
        end
    end
    local global=Brain.data.global
    global.confirmedHits=(global.confirmedHits or 0)+1
    global.confirmedDamage=(global.confirmedDamage or 0)+amount
    if not match then
        global.unmatchedConfirmedHits=(global.unmatchedConfirmedHits or 0)+1
    end
    local entry=Brain.data.opponents[id]
    if not entry then
        local ok,all=pcall(World.targets)
        if ok and type(all)=='table' then
            for _,e in ipairs(all)do
                if tostring(e.id)==id then entry=Brain.entry(e);break end
            end
        end
    end
    if entry then
        entry.serverHits=(entry.serverHits or 0)+1
        entry.serverDamage=(entry.serverDamage or 0)+amount
        entry.damageOut=(entry.damageOut or 0)+amount -- align legacy opponent aggression stats with confirmed server hits
        entry.lastSeen=os.time()
    end
    local last=Brain.lastSeen[id]
    local style=match and match.style or (last and last.style) or 'unknown'
    local st=Brain.styleEntry(style)
    st.serverHits=(st.serverHits or 0)+1
    st.serverDamage=(st.serverDamage or 0)+amount
    if match then
        Brain.reward(style,match.plan,math.min(2,amount*.27),true)
        if match.crit then
            st.charge=math.clamp((st.charge or .955)-.002,.93,.99)
        end
    end
    Brain.dirty=true
    if extra.telemetryOnHit then extra.telemetryOnHit(victim,amount) end
end
function Brain.hurt(attacker,amount)
    if not options.learn or amount<=0 then return end
    Brain.data.global.damageTaken+=amount
    local a=attacker and Brain.lastSeen[tostring(attacker)]
    local style=a and a.style or (Brain.planStyle or 'unknown')
    local name=a and a.name or '?'
    local entry=attacker and Brain.data.opponents[tostring(attacker)]
    if entry then
        entry.hurt+=1;entry.damageIn+=amount
        entry.lastSeen=os.time()
    end
    local st=Brain.styleEntry(style)
    st.hurt+=1;st.damageIn+=amount
    Brain.reward(style,Brain.plan,-math.min(2.5,amount*.3),false)
    if Brain.dodge and os.clock()-Brain.dodge.t<1.1 and Brain.dodge.id==attacker then
        local side=Brain.styleEntry(Brain.dodge.style).dodge[Brain.dodge.side]
        side.n+=1;side.w-=1.3
        Brain.dodge=nil
    end
    Brain.dirty=true
    if extra.telemetryOnHurt then extra.telemetryOnHurt(attacker,amount) end
end
function Brain.dodgeAttempt(enemy,side,style)
    if options.learn and enemy then
        Brain.dodge={id=enemy.id,style=style or Brain.style(enemy),side=side,t=os.clock()}
    end
end
function Brain.dodgeScore(enemy,side)
    if not options.learn or not enemy then return 0 end
    local st=Brain.styleEntry(Brain.style(enemy)).dodge[side]
    return math.clamp((st.w or 0)/math.max(2,st.n or 0),-1,1)*1.9
end
function Brain.tick(state,damage)
    if not options.learn or not state then return end
    local now=os.clock()
    if Brain.dodge and now-Brain.dodge.t>1.1 then
        local a=Brain.styleEntry(Brain.dodge.style).dodge[Brain.dodge.side]
        a.n+=1;a.w+=.38
        Brain.dodge=nil
        Brain.dirty=true
    end
    -- Unverified HP changes are diagnostic only; never give a reward because
    -- another player could have damaged the same opponent after our swing.
    for i=#Brain.pending,1,-1 do
        local attempt=Brain.pending[i]
        local model=attempt.model
        local remaining=model and model.Parent and tonumber(model:GetAttribute('Health'))
        if remaining and remaining<attempt.hp-.07 then
            attempt.hpDrop=math.max(attempt.hpDrop or 0,attempt.hp-remaining)
        end
        if now-attempt.t>1.6 then
            local ep=Brain.data.opponents[tostring(attempt.id)]
            if attempt.hpDrop and attempt.hpDrop>.07 then
                Brain.data.global.unverifiedHpDrops=(Brain.data.global.unverifiedHpDrops or 0)+1
                if ep then ep.unverifiedHpDrops=(ep.unverifiedHpDrops or 0)+1 end
                -- Neither reward nor punishment: a server-tagged hit didn't arrive.
            else
                if ep then ep.misses=(ep.misses or 0)+1 end
                Brain.reward(attempt.style,attempt.plan,-.16,false)
            end
            local st=Brain.styleEntry(attempt.style)
            if attempt.crit then st.charge=math.clamp((st.charge or .955)+.005,.93,.99) end
            Brain.dirty=true
            table.remove(Brain.pending,i)
        end
