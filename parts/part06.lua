    planAt=-1000,planTarget=nil,planStyle=nil,dodge=nil,hitTick=0,saveError=nil,
    data={version=3,created=os.time(),global={deaths=0,kills=0,damageTaken=0,observedDamage=0,
        attempts=0,observedHits=0,episodes=0,samples=0,confirmedHits=0,confirmedDamage=0,unmatchedConfirmedHits=0,unverifiedHpDrops=0},opponents={},styles={},deaths={}}}
local function learnClamp(x,a,b)return math.clamp(tonumber(x) or 0,a,b) end
local function learnWeapon(t)
    if not t or not t.model then return '' end
    local raw=t.model:GetAttribute('Held')
    if type(raw)~='string' or #raw>800 then return '' end
    local ok,v=pcall(Http.JSONDecode,Http,raw)
    return ok and type(v)=='table' and tostring(v.id or '') or ''
end
function Brain.style(t)
    if not t or not t.model then return 'unknown' end
    local item=learnWeapon(t)
    local glide=t.model:GetAttribute('Gliding')==true
    if glide and item:find('spear',1,true) then return 'elytra_spear' end
    if glide and (item=='mace' or item=='wind_charge') then return 'elytra_mace' end
    if item=='mace' or item=='wind_charge' then return 'mace' end
    if item:find('spear',1,true) then return 'spear' end
    if item:find('axe',1,true) then return 'axe' end
    if item:find('sword',1,true) then return 'sword' end
    if item=='bow' or item=='crossbow' or item:find('trident',1,true) then return 'ranged' end
    if t.model:GetAttribute('Using')=='shield' then return 'shield' end
    return 'utility'
end
function Brain.entry(t)
    if not t then return nil end
    local id=tostring(t.id)
    local a=Brain.data.opponents[id]
    if not a then
        a={id=id,name=t.model and t.model.Name or id,seen=0,hits=0,misses=0,
            hurt=0,deaths=0,kills=0,damageIn=0,damageOut=0,attackSwitches=0,
            weaponCounts={},styles={},strafeL=0,strafeR=0,shield=0,air=0,
            firstSeen=os.time(),lastSeen=os.time()}
        Brain.data.opponents[id]=a
        Brain.dirty=true
    end
    if t.model then a.name=string.sub(t.model.Name,1,45) end
    return a
end
function Brain.styleEntry(style)
    local a=Brain.data.styles[style]
    if not a then
        a={seen=0,deaths=0,hurt=0,damageIn=0,observedDamage=0,arms={},dodge={left={n=0,w=0},right={n=0,w=0}},charge=.955}
        Brain.data.styles[style]=a
    end
    return a
end
function Brain.arm(style,plan)
    local a=Brain.styleEntry(style)
    local b=a.arms[plan]
    if not b then b={n=0,reward=0,success=0};a.arms[plan]=b end
    return b
end
function Brain.reward(style,plan,reward,positive)
    if not options.learn then return end
    local b=Brain.arm(style,plan)
    b.n=math.min(10000,(b.n or 0)+1)
    b.reward=learnClamp((b.reward or 0)*.999+reward,-1000,1000)
    if positive then b.success=(b.success or 0)+1 end
    Brain.dirty=true
end
function Brain.save(force)
    if not options.learn or type(writefile)~='function' then return false end
    if not force and (not Brain.dirty or os.clock()-Brain.lastSave<8) then return false end
    Brain.lastSave=os.clock()
    local keys={}
    for k,v in pairs(Brain.data.opponents) do keys[#keys+1]={id=k,last=v.lastSeen or 0} end
    if #keys>85 then
        table.sort(keys,function(a,b)return a.last>b.last end)
        for i=86,#keys do Brain.data.opponents[keys[i].id]=nil end
    end
    while #Brain.data.deaths>15 do table.remove(Brain.data.deaths,1)end
    if type(Brain.data.micro)=='table' then
        local order={}
        for k,e in pairs(Brain.data.micro) do order[#order+1]={k=k,at=e.updated or 0} end
        if #order>480 then
            table.sort(order,function(a,b)return a.at>b.at end)
            for i=481,#order do Brain.data.micro[order[i].k]=nil end
        end
    end
    local ok,err=pcall(function()writefile(Brain.file,Http:JSONEncode(Brain.data))end)
    if ok then Brain.dirty=false;Brain.saveError=nil;Brain.fileWritten=true
    else Brain.saveError=tostring(err) end
    return ok
end
function Brain.load()
    if type(readfile)~='function' then return false end
    local ok,raw=pcall(readfile,Brain.file)
    if not ok or type(raw)~='string' or #raw>1800000 then return false end
    local parsed,old=pcall(Http.JSONDecode,Http,raw)
    if not parsed or type(old)~='table' or old.version~=3 then return false end
    if type(old.opponents)~='table' or type(old.styles)~='table' or type(old.global)~='table' then return false end
    Brain.data=old
    Brain.fileWritten=true
    if type(old.deaths)~='table' then Brain.data.deaths={} end
    return true
end
Brain.restored=Brain.load()
-- Existing v3 databases contain HP-change correlations, not verified hits.
-- Preserve that historical evidence separately; never relabel it as server proof.
local hitGlobal=Brain.data.global
if type(hitGlobal.confirmedHits)~='number' then
    hitGlobal.legacyHpHits=tonumber(hitGlobal.observedHits) or 0
    hitGlobal.legacyHpDamage=tonumber(hitGlobal.observedDamage) or 0
    hitGlobal.confirmedHits=0;hitGlobal.confirmedDamage=0
    hitGlobal.unmatchedConfirmedHits=0;hitGlobal.unverifiedHpDrops=0
    Brain.dirty=true
end
function Brain.policy(t,dist,hp)
    if not options.learn or not t then return 'baseline' end
    local style=Brain.style(t)
    local now=os.clock()
    if Brain.planTarget==t.id and Brain.planStyle==style and now-Brain.planAt<1.3 then return Brain.plan end
    Brain.planAt=now;Brain.planTarget=t.id;Brain.planStyle=style
    local entry=Brain.entry(t)
    local old=Brain.styleEntry(style)
    -- Contextual bandit with Laplace smoothing and modest exploration. History
    -- changes scores, but hard survival rules always override these preferences.
    local aggressive=('sword'==style or style=='axe' or style=='spear' or style=='elytra_spear')
    local flying=style=='elytra_spear' or style=='elytra_mace'
    local low=hp<13 or (hp<15.5 and entry and entry.deaths>=3 and
        (entry.damageIn or 0)>math.max(1,(entry.serverDamage or entry.damageOut or 0))*1.35)
    -- Earlier logic let repeated mace deaths make "space" permanently dominant.
    -- This is a combat policy, not immunity: healthy characters can test counters,
    -- while low health or a falling attacker still forces survival overrides.
    local priors={pressure=low and -.65 or .65,guard=aggressive and .25 or -.35,
        flank=low and .10 or .85,space=low and 1.3 or -.30}
    if dist>7 then priors.pressure=.65;priors.flank=-.20;priors.space=-.50 end
    if style=='mace' or style=='elytra_mace' or style=='elytra_spear' then
        priors.pressure=-.70;priors.guard=-.85
        priors.flank=low and .45 or 1.05
        priors.space=low and 1.75 or .35
    elseif style=='spear' then
        priors.flank=low and .45 or 1.15
        priors.space=low and 1.35 or .05
        priors.guard=-.2
    elseif style=='axe' then
        priors.guard=-.65 -- an axe disables a shield
        priors.flank=low and .35 or 1.05
    elseif style=='sword' then
        priors.flank=low and .2 or .92
        priors.guard=low and .65 or .10
    elseif style=='ranged' or style=='utility' then
        priors.pressure=low and -.15 or 1.10
        priors.guard=-.65
    end
