local a=Brain.styleEntry(Brain.dodge.style).dodge[Brain.dodge.side]
a.n+=1;a.w+=.38
Brain.dodge=nil
Brain.dirty=true
end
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
else
if ep then ep.misses=(ep.misses or 0)+1 end
Brain.reward(attempt.style,attempt.plan,-.16,false)
end
local st=Brain.styleEntry(attempt.style)
if attempt.crit then st.charge=math.clamp((st.charge or .955)+.005,.93,.99) end
Brain.dirty=true
table.remove(Brain.pending,i)
end
end
if now-Brain.lastSample<.20 then return end
Brain.lastSample=now
local foe=target
local frame={t=math.floor(now*10)/10,h=math.floor((tonumber(player:GetAttribute('Health')) or 0)*10)/10,
x=math.floor(state.pos.X*10)/10,y=math.floor(state.pos.Y*10)/10,z=math.floor(state.pos.Z*10)/10,
w=state.inWeb and 1 or 0,a=string.sub(navMode,1,43),p=Brain.plan}
if foe and foe.model and foe.model.Parent then
local style=Brain.style(foe)
local e=Brain.entry(foe)
local id=tostring(foe.id)
local previous=Brain.lastSeen[id]
local vel=motion[foe.id] and motion[foe.id].vel or Vector3.zero
local offset=horizontal(state.pos-foe.feet)
local cross=offset.X*vel.Z-offset.Z*vel.X
if cross>.35 then e.strafeR+=1 elseif cross<-.35 then e.strafeL+=1 end
if previous and previous.weapon~=learnWeapon(foe) then e.attackSwitches+=1 end
if foe.model:GetAttribute('Using')=='shield' then e.shield+=1 end
if foe.model:GetAttribute('Gliding')==true then e.air+=1 end
e.seen+=1;e.lastSeen=os.time()
e.styles[style]=(e.styles[style] or 0)+1
local weapon=learnWeapon(foe)
if weapon~='' then e.weaponCounts[weapon]=(e.weaponCounts[weapon] or 0)+1 end
Brain.styleEntry(style).seen+=1
Brain.lastSeen[id]={name=e.name,style=style,t=now,weapon=weapon}
Brain.opponent=e.name
frame.f=id;frame.s=style
frame.d=math.floor((foe.feet-state.pos).Magnitude*10)/10
frame.e=math.floor((tonumber(foe.model:GetAttribute('Health')) or 0)*10)/10
frame.v=math.floor(vel.Magnitude*10)/10
Brain.dirty=true
end
local okOthers,others=pcall(World.targets)
if okOthers and type(others)=='table' then
local visited=0
for _,other in ipairs(others) do
if other and other.id~=(foe and foe.id) and (other.feet-state.pos).Magnitude<24 then
local e=Brain.entry(other)
local style=Brain.style(other)
local weapon=learnWeapon(other)
local prev=Brain.lastSeen[tostring(other.id)]
if prev and prev.weapon~=weapon then e.attackSwitches+=1 end
e.seen+=1
e.lastSeen=os.time()
e.styles[style]=(e.styles[style] or 0)+1
if weapon~='' then e.weaponCounts[weapon]=(e.weaponCounts[weapon] or 0)+1 end
Brain.lastSeen[tostring(other.id)]={name=e.name,style=style,t=now,weapon=weapon}
visited+=1
if visited>=6 then break end
end
end
end
Brain.frames[#Brain.frames+1]=frame
if #Brain.frames>110 then table.remove(Brain.frames,1) end
Brain.data.global.samples+=1
end
function Brain.death(reason)
if not options.learn then return end
if extra.telemetryDeath then extra.telemetryDeath(reason) end
local attacker=os.clock()-lastHurtAt<4 and recentAttackerId or nil
local last=attacker and Brain.lastSeen[tostring(attacker)]
local id=attacker and tostring(attacker) or (target and tostring(target.id))
local entry=id and Brain.data.opponents[id]
local mostSeen=nil
if entry and type(entry.styles)=='table' then
local n=-1
for kind,v in pairs(entry.styles)do
if type(v)=='number' and v>n then mostSeen=kind;n=v end
end
end
local style=last and last.style or mostSeen or Brain.planStyle or 'unknown'
local why=style=='elytra_spear' and 'Intercept high-speed spear before impact' or
(style=='mace' or style=='elytra_mace') and 'Evade predicted smash, protect totem' or
style=='sword' and 'Avoid prolonged unshielded melee' or
'Reduce exposure and avoid repeating the fatal route'
if entry then entry.deaths+=1 end
Brain.styleEntry(style).deaths+=1
Brain.data.global.deaths+=1
Brain.reward(style,Brain.plan,-4,false)
local copy={}
for _,frame in ipairs(Brain.frames)do copy[#copy+1]=frame end
local record={at=os.time(),by=entry and entry.name or last and last.name or 'unknown',
id=id,style=style,plan=Brain.plan,cause=reason or 'health zero',lesson=why,frames=copy,
source=Brain.life.lastSource,life=Brain.life.spawnCount,
lastHp=tonumber(player:GetAttribute('Health')) or 0,
recentAttacker=attacker and tostring(attacker) or nil,
mistakes=extra.telemetryMistakes and extra.telemetryMistakes() or nil,
archive='UnstableSMPFFA_death_'..tostring(Brain.data.global.deaths)..'.json'}
local deaths=Brain.data.deaths
deaths[#deaths+1]=record
if #deaths>15 then table.remove(deaths,1) end
Brain.data.global.episodes+=1
Brain.frames={};Brain.dirty=true
diag('brainDeath','Learned death vs '..style..' → '..why,0)
local wrote=Brain.save(true)
local verified=false
if wrote and type(readfile)=='function' then
local ok,contents=pcall(readfile,Brain.file)
if ok and type(contents)=='string' then
local parsed,data=pcall(Http.JSONDecode,Http,contents)
verified=parsed and type(data)=='table' and type(data.global)=='table'
