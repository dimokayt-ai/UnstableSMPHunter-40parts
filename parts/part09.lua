and data.global.deaths==Brain.data.global.deaths
and type(data.deaths)=='table' and #data.deaths==#Brain.data.deaths
and data.deaths[#data.deaths] and data.deaths[#data.deaths].at==record.at
end
end
local archiveOK=false
if type(writefile)=='function' and type(readfile)=='function' then
local aok=pcall(function()
writefile(record.archive,Http:JSONEncode(record))
end)
if aok then
local ok,archRaw=pcall(readfile,record.archive)
if ok and type(archRaw)=='string' then
local decoded,arch=pcall(Http.JSONDecode,Http,archRaw)
archiveOK=decoded and type(arch)=='table' and arch.id==record.id
and arch.at==record.at and #((arch.frames or {}))==#copy
end
end
end
Brain.life.archiveVerified=archiveOK and true or false
Brain.life.archiveFile=record.archive
Brain.life.confirmedSave=verified and true or false
Brain.life.saveError=not verified and (Brain.saveError or 'main brain JSON readback mismatch') or
(not archiveOK and 'separate death archive not verified') or nil
diag('brainDeathSave',verified and (archiveOK and 'Main + archive death JSON verified on disk' or
'Main JSON saved; individual archive verification failed') or
'Death counted but disk verification failed: '..tostring(Brain.life.saveError),0)
end
function Brain.kill(n)
if not options.learn then return end
local count=math.clamp(n or 1,1,20)
Brain.data.global.kills+=count
local style=Brain.planStyle or 'unknown'
Brain.reward(style,Brain.plan,3*count,true)
local e=target and Brain.entry(target)
if e then e.kills+=count end
Brain.dirty=true
diag('brainKill','Server kills increased; rewarding '..Brain.plan..' vs '..style,1)
end
function Brain.snapshot()
local global=Brain.data.global
local n=0;for _ in pairs(Brain.data.opponents)do n+=1 end
local style=Brain.planStyle or 'unknown'
local e=Brain.data.styles[style]
local best={}
if e and e.arms then
for plan,a in pairs(e.arms) do best[#best+1]={plan=plan,tries=a.n,score=math.floor((a.reward or 0)*100)/100} end
table.sort(best,function(a,b)return a.score>b.score end)
end
return {file=Brain.file,loaded=Brain.restored,saved=Brain.fileWritten,
saveError=Brain.saveError,enabled=options.learn,opponents=n,deaths=global.deaths,
kills=global.kills,observedHits=global.observedHits,attempts=global.attempts,
confirmedHits=global.confirmedHits or 0,
confirmedDamage=math.floor((global.confirmedDamage or 0)*10)/10,
legacyEstimatedHits=global.legacyHpHits or global.observedHits or 0,
legacyEstimatedDamage=math.floor((global.legacyHpDamage or global.observedDamage or 0)*10)/10,
unmatchedServerHits=global.unmatchedConfirmedHits or 0,
unverifiedHpDrops=global.unverifiedHpDrops or 0,
damageTaken=math.floor(global.damageTaken*10)/10,
observedDamage=math.floor(global.observedDamage*10)/10,samples=global.samples,
current=Brain.opponent,style=style,plan=Brain.plan,learnedStyle=best,
detector={armed=Brain.life.armed,recorded=Brain.life.recorded,
spawns=Brain.life.spawnCount,events=Brain.life.detected,
lastSource=Brain.life.lastSource,lastDeathAt=Brain.life.lastDeathAt,
savedAndVerified=Brain.life.confirmedSave,
archiveVerified=Brain.life.archiveVerified,archiveFile=Brain.life.archiveFile,
saveError=Brain.life.saveError},
lastDeath=Brain.data.deaths[#Brain.data.deaths] and {
by=Brain.data.deaths[#Brain.data.deaths].by,
style=Brain.data.deaths[#Brain.data.deaths].style,
lesson=Brain.data.deaths[#Brain.data.deaths].lesson,
source=Brain.data.deaths[#Brain.data.deaths].source,
archive=Brain.data.deaths[#Brain.data.deaths].archive,
replayFrames=#(Brain.data.deaths[#Brain.data.deaths].frames or {})} or nil}

end


local Telemetry={indexFile='UnstableSMPFFA_telemetry_index.json',prefix='UnstableSMPFFA_telemetry_',
seq=0,session=tostring(os.time())..'-'..tostring(math.floor(os.clock()*1000)),
buffer={},events=0,frames=0,flushed=0,failed=0,lastFlush=os.clock(),
lastSnapshot=-1000,lastRich=-1000,lastRisk=-1000,nearby=0,nearby5=0,
terrainRisk=0,wasWeb=false,wasGround=true,lastNav=nil,pearl=nil,
planned=nil,patterns=nil,debug={},recentErrors={},pearlOutcome=nil}
function Telemetry.q(x,precision)
if type(x)~='number' or x~=x then return 0 end
return math.floor(x*(precision or 100)+.5)/(precision or 100)
end
function Telemetry.vec(v,p)
if not v then return nil end
return {Telemetry.q(v.X,p),Telemetry.q(v.Y,p),Telemetry.q(v.Z,p)}
end
Telemetry.patterns=Brain.data.micro
if type(Telemetry.patterns)~='table' then
Brain.data.micro={}
Telemetry.patterns=Brain.data.micro
Brain.dirty=true
end
if type(readfile)=='function' then
local ok,raw=pcall(readfile,Telemetry.indexFile)
if ok and type(raw)=='string' then
local good,d=pcall(Http.JSONDecode,Http,raw)
if good and type(d)=='table' then Telemetry.seq=math.max(0,math.floor(tonumber(d.seq) or 0)) end
end
end
function Telemetry.event(kind,attrs)
if not options.learn then return end
local important={unsafe_pearl_blocked=true,web_enter=true,routeFail=true,
webPearl=true,maceEscape=true,panic=true,chasePearl=true,
damage_taken=true,critMiss=true,webNoPearl=true,pitFailed=true}
if important[kind] then
Telemetry.recentErrors[#Telemetry.recentErrors+1]={at=Telemetry.q(os.clock(),10),kind=kind,
nav=string.sub(navMode,1,42),detail=attrs and attrs.message or nil}
while #Telemetry.recentErrors>36 do table.remove(Telemetry.recentErrors,1)end
end
if kind=='webPearl' or kind=='panic' or kind=='chasePearl' or
kind=='maceEscape' or kind=='pitPearl' or kind=='pitRescue' then
local state=Controller.state
