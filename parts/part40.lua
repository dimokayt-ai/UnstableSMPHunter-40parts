        if dead and a and not r then n+=1;a=false;r=true end
    end
    return {pass=n==2,expected=2,actual=n,liveArmed=Brain.life.armed,
        realRecorded=Brain.data.global.deaths}
end
function api.opponentMemory(id)
    if id then
        return Brain.data.opponents[tostring(id)]
    end
    return target and Brain.data.opponents[tostring(target.id)] or nil
end
function api.deathReplays()
    local out={}
    for _,d in ipairs(Brain.data.deaths) do
        out[#out+1]={at=d.at,by=d.by,style=d.style,plan=d.plan,lesson=d.lesson,frames=#d.frames}
    end
    return out
end
function api.saveBrain() return Brain.save(true) end
function api.exportBrain()
    Brain.save(true)
    local ok,data=pcall(Http.JSONEncode,Http,Brain.data)
    if not ok then return false,tostring(data) end
    local cb=type(setclipboard)=='function' and setclipboard or type(toclipboard)=='function' and toclipboard
    local copied=cb and pcall(cb,data) or false
    local stored=type(writefile)=='function' and pcall(writefile,Brain.file,data) or false
    return copied or stored,Brain.file
end
connect(copyBrain.MouseButton1Click,function()
    local ok=api.exportBrain()
    copyBrain.Text=ok and 'BRAIN EXPORTED ✓' or 'Cannot export brain'
end)
function api.exportReport()
    local ok,str=pcall(function()return Http:JSONEncode(api.report()) end)
    if not ok then return false,tostring(str) end
    local written=false
    if type(writefile)=='function' then written=pcall(writefile,'UnstableSMPFFA_report.json',str) end
    local cb=type(setclipboard)=='function' and setclipboard or type(toclipboard)=='function' and toclipboard
    local copied=cb and pcall(cb,str) or false
    return copied or written,(copied and 'Copied to clipboard' or (written and 'Saved UnstableSMPFFA_report.json' or 'Clipboard/file unavailable'))
end
connect(copyReport.MouseButton1Click,function()
    local ok,message=api.exportReport()
    copyReport.Text=ok and 'Report ready ✓' or 'No export API'
    diag('report',message,0)
end)
env[KEY]=api
connect(close.MouseButton1Click,api.unload)
extra.refresh=0
extra.healthErrorShown=false
connect(Run.Heartbeat,function(dt)
    if not running then return end
    extra.refresh=extra.refresh+dt
    if extra.refresh<.13 then return end
    extra.refresh=0
    if type(writefile)=='function' and os.clock()-extra.lastReportSaved>14 then
        extra.lastReportSaved=os.clock()
        pcall(function() writefile('UnstableSMPFFA_report.json',Http:JSONEncode(api.report())) end)
    end
    -- Some engine event callbacks lose executor permissions; restore them safely.
    if type(setthreadidentity)=='function' then pcall(setthreadidentity,8) end
    local ok,err=pcall(refreshHealthTags)
    if not ok and not extra.healthErrorShown then
        extra.healthErrorShown=true
        warn('[Hunter HP] ',tostring(err))
    end
    local uiOk,uiErr=pcall(function()
    statusBar.BackgroundColor3=options.hunt and Color3.fromRGB(55,204,114) or Color3.fromRGB(115,119,129)
    for key,r in pairs(uiRows) do
        r.button.Text='  '..r.desc..(options[key] and '   [ON]' or '   [OFF]')
        r.button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
    end
    if options.hunt then
        local allHp={}
        local okList,nearby=pcall(World.targets)
        if okList and Controller.state then
            table.sort(nearby,function(a,b)
                return (a.feet-Controller.state.pos).Magnitude<(b.feet-Controller.state.pos).Magnitude
            end)
            for i=1,math.min(3,#nearby) do
                local m=nearby[i].model
                local health=tonumber(m:GetAttribute('Health')) or 0
                local name=tostring(m:GetAttribute('DisplayName') or m.Name)
                allHp[#allHp+1]=string.format('%s %.1f HP',name:sub(1,15),health)
            end
        end
        enemiesHP.Text=#allHp>0 and table.concat(allHp,'   •   ') or 'Игроки: никого рядом'
        if target and target.model and target.model.Parent and Controller.state then
            local dist=(target.feet-Controller.state.pos).Magnitude
            local health=tonumber(target.model:GetAttribute('Health')) or 0
            local maximum=tonumber(target.model:GetAttribute('MaxHealth')) or 20
            summary.Text=string.format('%s  |  HP %.1f/%.0f  |  %.0fм',target.model.Name,health,maximum,dist)
        else
            summary.Text='Цель: поиск игроков...'
        end
        detail.Text='Тактика: '..(mode or navMode)..'  |  HP '..tostring(math.floor((player:GetAttribute('Health') or 0)*10)/10)
    else
        enemiesHP.Text='HP игроков: пауза'
        summary.Text='Пауза  |  настройки сохранены'
        detail.Text='Нажми Full Auto PvP для старта'
    end
    end)
    if not uiOk and not extra.healthErrorShown then
        extra.healthErrorShown=true
        warn('[Hunter GUI] ',tostring(uiErr))
    end
end)
-- Reliable UI refresh that runs independently of the more privileged HP-tag pass.
-- The GUI text is initialized above, so even without this pass all buttons are labelled.
extra.hudClock=0
connect(Run.RenderStepped,function(dt)
    if not running or not gui then return end
    extra.hudClock+=dt
    if extra.hudClock<.24 then return end
    extra.hudClock=0
    local ok,err=pcall(function()
        extra.uiThread=type(getthreadidentity)=='function' and getthreadidentity() or -1
        extra.uiStage='buttons'
        local brain=Brain.snapshot()
        brainStatus.Text=string.format('BRAIN  %d ENEMIES  |  %d DEATHS  |  %s',
            brain.opponents,brain.deaths,string.upper(brain.plan or 'OBSERVE'))
        for key,row in pairs(uiRows) do
            row.button.Text='  '..row.desc..(options[key] and '   [ON]' or '   [OFF]')
            row.button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
        end
        extra.uiStage='bar'
        statusBar.BackgroundColor3=options.hunt and Color3.fromRGB(55,204,114) or Color3.fromRGB(115,119,129)
        extra.uiStage='targets'
        if options.hunt and Controller.state then
            local all={}
            local people=World.targets()
            table.sort(people,function(a,b)
                return (a.feet-Controller.state.pos).Magnitude<(b.feet-Controller.state.pos).Magnitude
            end)
            for i=1,math.min(3,#people) do
                local m=people[i].model
                local h=tonumber(m:GetAttribute('Health')) or 0
                local name=tostring(m:GetAttribute('DisplayName') or m.Name)
                all[#all+1]=string.format('%s %.1fHP',name:sub(1,13),h)
            end
            extra.uiStage='playersCompose'
            local display=#all>0 and table.concat(all,'  |  ') or 'Игроков рядом нет'
            extra.uiStage='playersSet'
            extra.uiIdentityPlayers=type(getthreadidentity)=='function' and getthreadidentity() or -1
            if type(setthreadidentity)=='function' then pcall(setthreadidentity,8) end
            enemiesHP.Text=display
            extra.uiStage='targetText'
            if target and target.model and target.model.Parent then
                local h=tonumber(target.model:GetAttribute('Health')) or 0
                local max=tonumber(target.model:GetAttribute('MaxHealth')) or 20
                local d=(target.feet-Controller.state.pos).Magnitude
                summary.Text=string.format('%s  HP %.1f/%.0f  |  %.0fм',target.model.Name,h,max,d)
            else
                summary.Text='Цель: поиск...'
            end
            extra.uiStage='detailText'
            detail.Text='Тактика: '..(mode or navMode)..'   |   HP '..string.format('%.1f',tonumber(player:GetAttribute('Health')) or 0)
        else
            enemiesHP.Text=options.hunt and 'Ожидаю персонажа...' or 'HP: пауза'
            summary.Text=options.hunt and 'Цель: поиск...' or 'Бот на паузе'
            detail.Text=options.hunt and navMode or 'Нажми Full Auto PvP'
        end
        extra.lastUiUpdate=os.clock()
        extra.uiStage='ok'
    end)
    if not ok then extra.guiLastError=tostring(err) end
end)
save()
diag('brainLoad',Brain.restored and 'Combat brain memory restored from PC' or 'Combat brain started fresh; it will persist locally',0)
warn('[Unstable SMP FFA] Adaptive PvP Hunter + Battle Brain loaded. Unload = X.')
