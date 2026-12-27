-- Luau | Main.lua | Roblox client | BSSR remake navigation prototype
-- Requires Workspace.Zones.Flowers; map compatibility outside the remake is unverified.
local Players=game:GetService("Players")
local PathfindingService=game:GetService("PathfindingService")
local RunService=game:GetService("RunService")
local TweenService=game:GetService("TweenService")
local UIS=game:GetService("UserInputService")
local player=Players.LocalPlayer
local pg=player:WaitForChild("PlayerGui")
-- Make script instances independently stoppable across reloads.
local shared_env=(_G or {})
pcall(function()
    if type(getgenv)=="function" then shared_env=getgenv() end
end)
local old_session=shared_env.AriesSession
if type(old_session)=="table" and type(old_session.stop)=="function" then
    pcall(old_session.stop)
end
local session={active=true}
shared_env.AriesSession=session
-- Local bounded recorder: no network requests, global logs or account data.
do
    local D={enabled=true,capacity=2400,buffer={},head=1,count=0,total=0,dropped=0,started=os.clock(),schema=1,build="accelerators-benchmark-1",exports=0}
    session.diagnostics=D
    local function redact(str,needle)
        if type(needle)~="string" or #needle<2 or not str:find(needle,1,true) then return str end
        local parts={}
        local from=1
        while true do
            local first,last=str:find(needle,from,true)
            if not first then parts[#parts+1]=str:sub(from);break end
            parts[#parts+1]=str:sub(from,first-1)
            parts[#parts+1]="[redacted]"
            from=last+1
        end
        return table.concat(parts)
    end
    local function clean(v,depth)
        local kind=type(v)
        if kind=="number" then return v==v and math.abs(v)<1e100 and v or nil end
        if kind=="boolean" then return v end
        if kind=="string" then
            local str=v:sub(1,2400)
            str=redact(str,player.Name)
            str=redact(str,player.DisplayName)
            str=redact(str,tostring(player.UserId))
            if str:find("://",1,true) then str=str:gsub("https?://[^%s]+","[url]") end
            return str:gsub("[^%w%p%s]","?")
        end
        if kind=="table" and depth<5 then
            local out={}
            local count=0
            for k,x in pairs(v) do
                if type(k)=="string" or type(k)=="number" then
                    out[k]=clean(x,depth+1)
                    count+=1
                    if count>=100 then break end
                end
            end
            return out
        end
        return nil
    end
    function D.vec(v)
        if typeof(v)~="Vector3" then return nil end
        return {x=math.round(v.X*100)/100,y=math.round(v.Y*100)/100,z=math.round(v.Z*100)/100}
    end
    function D.record(category,event,data)
        if not D.enabled then return end
        pcall(function()
            local entry={seq=D.total+1,t=math.round((os.clock()-D.started)*1000)/1000,category=category,event=event,data=clean(data,0)}
            if D.count<D.capacity then
                D.buffer[(D.head+D.count-1)%D.capacity+1]=entry
                D.count+=1
            else
                D.buffer[D.head]=entry
                D.head=D.head%D.capacity+1
                D.dropped+=1
            end
            D.total+=1
        end)
    end
    function D.events(last)
        local out={}
        for i=math.max(0,D.count-(last or D.count)),D.count-1 do out[#out+1]=D.buffer[(D.head+i-1)%D.capacity+1] end
        return out
    end
    function D.reset()
        D.buffer={};D.head=1;D.count=0;D.total=0;D.dropped=0;D.started=os.clock()
        D.record("session","cleared",{})
    end
    function D.trace(scope)
        return function(err)
            if D.enabled then
                local trace
                if debug and type(debug.traceback)=="function" then
                    local ok,value=pcall(debug.traceback,tostring(err),2)
                    if ok then trace=value end
                end
                D.record("error",scope,{message=tostring(err),trace=trace})
            end
            return err
        end
    end
    function D.compute(path,origin,destination,source)
        local capture=D.enabled
        local started=os.clock()
        if capture then D.record("path","compute_start",{source=source,origin=D.vec(origin),destination=D.vec(destination)}) end
        local ok,err=pcall(function() path:ComputeAsync(origin,destination) end)
        if capture and D.enabled then
            local count
            if ok and path.Status==Enum.PathStatus.Success then
                local got,points=pcall(function() return path:GetWaypoints() end)
                if got then count=#points end
            end
            D.record("path","compute_end",{source=source,elapsed_ms=math.round((os.clock()-started)*1000),ok=ok,status=ok and path.Status.Name or "error",waypoints=count,error=not ok and tostring(err) or nil,origin=D.vec(origin),destination=D.vec(destination)})
        end
        return ok,err
    end
    function D.report()
        local snapshot={}
        if D.snapshot then
            local ok,value=pcall(D.snapshot)
            if ok then snapshot=clean(value,0) else snapshot={error=clean(tostring(value),0)} end
        end
        return game:GetService("HttpService"):JSONEncode({schema=D.schema,build=D.build,generated_utc=os.date("!%Y-%m-%dT%H:%M:%SZ"),elapsed_s=math.round(os.clock()-D.started),recording=D.enabled,event_count=D.count,overwritten_events=D.dropped,total_events=D.total,snapshot=snapshot,events=D.events()})
    end
    D.record("session","startup",{build=D.build})
end
for _,previous in ipairs(pg:GetChildren()) do
    if previous.Name=="AriesUI" then previous:Destroy() end
end
local colors={
    background=Color3.fromRGB(242,242,244),
    sidebar=Color3.fromRGB(232,232,235),
    card=Color3.fromRGB(253,253,254),
    accent=Color3.fromRGB(40,40,45),
    text=Color3.fromRGB(38,38,42),
    muted=Color3.fromRGB(105,105,112),
    disabled=Color3.fromRGB(219,219,224),
    border=Color3.fromRGB(222,222,227)
}
local field_names={
    "Sunflower Field","Dandelion Field","Mushroom Field",
    "Blue Flower Field","Clover Field","Spider Field","Bamboo Field",
    "Strawberry Field","Pineapple Patch","Pumpkin Patch","Cactus Field",
    "Rose Field","Pine Tree Forest","Stump Field","Mountain Top Field",
    "Coconut Field","Pepper Patch"
}
local field_index=1
local settings={farming=false,dig_test=false,field=field_names[field_index],farm_petals=true,farm_stickers=true,buff_priority=true,auto_pop=true,farm_bubbles=true,under_balloons=true,under_clouds=true,farm_dupes=true,ignore_honey=true,near_position=false,field_position=1,smiley_wait=4,farm_marks=false,farm_fuzz=false,farm_showers=true,combo_coconuts=true,drop_routes=true,ledge_jumps=true,cannon_routes=true,convert=true,tokens=true,token_priorities=true,anchor=true,sprinklers=true,quadrant=0,sprinkler_type="Auto",face_bubbles=true,face_balloons=true,planters=false,planter_travel=false,quests=false}
session.visualOptions={
    {"Hide tokens","hide_tokens",true},{"Hide particles","hide_particles",true},
    {"Hide precise targets","hide_precise",true},{"Hide duped tokens","hide_dupes",false},
    {"Hide marks","hide_marks",true},{"Hide bees","hide_bees",true},
    {"Hide flowers","hide_flowers",true},{"Hide balloons","hide_balloons",true},
    {"Hide textures","hide_textures",true},{"Hide decorations","hide_decor",true},
    {"Disable 3D rendering (session only)","disable_3d",false},
    {"Hide other players","hide_players",false},{"Hide BSS UI","hide_bss",false}
}
settings.anti_lag=true
settings.show_fps=true
settings.smart_movement=true
settings.auto_nectar=true
settings.tide_popper=true
settings.shift_lock_aim=false
settings.anti_afk=true
session.patterns={"Adaptive","Balanced","Bubble","Balloon","Buff","Stationary"}
settings.farm_pattern="Adaptive"
session.supplies={
    items={
        {"super","Super Smoothie",1200},{"extract","Blue Extract",600},{"oil","Oil",600},{"enzymes","Enzymes",600},
        {"glue","Glue",600},{"drink","Tropical Drink",600},{"potion","Purple Potion",900},
        {"glitter","Glitter",900}
    },
    dice={"Off","Field Dice","Smooth Dice","Loaded Dice"},
    status="Off",fieldStatus="Off",blocked={},untilTime={},nextCheck=0,rolls=0
}
settings.auto_supplies=false
settings.auto_boost=false
settings.use_booster=false
settings.dice_type=1
settings.dice_limit=3
settings.keep_dice=5
for _,item in ipairs(session.supplies.items) do
    settings["use_"..item[1]]=false
    settings["keep_"..item[1]]=5
end
settings.smart_balloon=true
settings.defer_pop=true
settings.pop_micro=false
settings.micro_reserve=5
settings.balloon_size=5
settings.balloon_minutes=30
settings.blessing_seconds=120
for _,option in ipairs(session.visualOptions) do settings[option[2]]=option[3] end
-- Local, versioned preferences. Never execute configuration as Lua.
-- Keep farming, digging and planter jobs off on startup; hive claiming is the one startup action.
-- Planter automation and cross-field travel require explicit opt-in each session.
local config_store={schema=1,status="Defaults",dirty=false,scheduled=false,closed=false}
do
    local C=config_store
    local http=game:GetService("HttpService")
    local filename="Aries_config_"..tostring(player.UserId)..".json"
    local backup=filename..".bak"
    local allowed={"auto_supplies","tide_popper","shift_lock_aim","auto_nectar","auto_boost","use_booster","pop_micro","smart_balloon","defer_pop","smart_movement","anti_lag","anti_afk","show_fps","farm_petals","farm_stickers","buff_priority","auto_pop","farm_bubbles","under_balloons","under_clouds","farm_dupes","ignore_honey","near_position","farm_marks","farm_fuzz","farm_showers","combo_coconuts","drop_routes","ledge_jumps","cannon_routes","convert","tokens","token_priorities","anchor","sprinklers","face_bubbles","face_balloons","quests"}
    local limits={dice_type=4,dice_limit=20,keep_dice=1000}
    for _,item in ipairs(session.supplies.items) do
        table.insert(allowed,"use_"..item[1])
        limits["keep_"..item[1]]=1000
    end
    for _,option in ipairs(session.visualOptions) do
        if option[2]~="disable_3d" then table.insert(allowed,option[2]) end
    end
    local sprinkler_types={"Auto","Basic Sprinkler","Silver Soakers","Golden Gushers","Diamond Drenchers","The Supreme Saturator"}
    local function decode(raw)
        if type(raw)~="string" or #raw>65536 then return nil end
        local ok,data=pcall(function() return http:JSONDecode(raw) end)
        if ok and type(data)=="table" and data.schema==C.schema and type(data.settings)=="table" then return data end
        return nil
    end
    local function read(path)
        if type(readfile)~="function" then return nil end
        local ok,raw=pcall(readfile,path)
        if not ok then return nil end
        return decode(raw),raw
    end
    C.available=type(readfile)=="function" and type(writefile)=="function"
    C.data={}
    if C.available then
        local data,raw=read(filename)
        if data then
            C.data=data;C.last_good=raw;C.status="Loaded local config"
        else
            data,raw=read(backup)
            if data then
                C.data=data;C.last_good=raw;C.status="Recovered backup config"
            else
                C.status="No valid saved config; defaults"
            end
        end
    else
        C.status="Local file API unavailable"
    end
    local saved=C.data.settings
    if type(saved)=="table" then
        for _,key in ipairs(allowed) do
            if type(saved[key])=="boolean" then settings[key]=saved[key] end
        end
        if type(saved.field)=="string" and table.find(field_names,saved.field) then
            field_index=table.find(field_names,saved.field)
            settings.field=saved.field
        end
        for key,limit in pairs({field_position=9,smiley_wait=10,micro_reserve=100,balloon_size=100,balloon_minutes=120,blessing_seconds=600}) do
            local n=saved[key]
            if type(n)=="number" and n%1==0 and n>=(key=="field_position" and 1 or 0) and n<=limit then settings[key]=n end
        end
        for key,max in pairs(limits) do
            local n=saved[key]
            local min=(key=="dice_type" or key=="dice_limit") and 1 or 0
            if type(n)=="number" and n%1==0 and n>=min and n<=max then settings[key]=n end
        end
        if type(saved.quadrant)=="number" and saved.quadrant>=0 and saved.quadrant<=4 and saved.quadrant%1==0 then
            settings.quadrant=saved.quadrant
        end
        if table.find(session.patterns,saved.farm_pattern) then settings.farm_pattern=saved.farm_pattern end
        if table.find(sprinkler_types,saved.sprinkler_type) then settings.sprinkler_type=saved.sprinkler_type end
    end
    function C.settings_snapshot()
        local out={farm_pattern=settings.farm_pattern,micro_reserve=settings.micro_reserve,balloon_size=settings.balloon_size,balloon_minutes=settings.balloon_minutes,blessing_seconds=settings.blessing_seconds,field=settings.field,field_position=settings.field_position,smiley_wait=settings.smiley_wait,quadrant=settings.quadrant,sprinkler_type=settings.sprinkler_type}
        for key in pairs(limits) do out[key]=settings[key] end
        for _,key in ipairs(allowed) do out[key]=settings[key] end
        return out
    end
    function C.flush(force)
        if C.closed or not C.available or not C.snapshot or (not C.dirty and not force) then return false end
        local ok,raw=pcall(function() return http:JSONEncode(C.snapshot()) end)
        if not ok or not decode(raw) then C.status="Config serialization failed";return false end
        if C.last_good==raw and not force then C.dirty=false;return true end
        -- Preserve the last valid copy before replacing the primary file.
        if C.last_good then
            local backup_ok=pcall(writefile,backup,C.last_good)
            if not backup_ok then C.status="Config backup failed; previous file kept";return false end
        end
        local written=pcall(writefile,filename,raw)
        local valid,verified=read(filename)
        if not written or not valid or verified~=raw then
            C.status="Config write failed; backup retained"
            return false
        end
        C.last_good=raw
        C.dirty=false
        C.status="Saved locally"
        return true
    end
    function C.changed(immediate)
        if C.closed or not C.available then return end
        C.dirty=true
        if immediate then C.flush(false);return end
        if C.scheduled then return end
        C.scheduled=true
        task.delay(.7,function()
            C.scheduled=false
            if session.active and not C.closed then C.flush(false) end
        end)
    end
    function C.close()
        if C.closed then return end
        C.flush(false)
        C.closed=true
    end
end
local function make(class,parent,properties)
    local instance=Instance.new(class)
    for key,value in pairs(properties or {}) do instance[key]=value end
    if parent and instance:IsA("GuiObject") and parent:GetAttribute("AriesPage") then
        local order=(parent:GetAttribute("AriesOrder") or 0)+1
        parent:SetAttribute("AriesOrder",order)
        if not properties or properties.LayoutOrder==nil then instance.LayoutOrder=order end
    end
    instance.Parent=parent
    return instance
end
local function rounded(object,radius)
    make("UICorner",object,{CornerRadius=UDim.new(0,radius or 8)})
end
local function animate(object,properties)
    TweenService:Create(object,TweenInfo.new(0.18),properties):Play()
end
local function label(parent,value,size)
    return make("TextLabel",parent,{
        Size=size or UDim2.new(1,0,0,36),
        BackgroundTransparency=1,
        Text=value,TextSize=13,
        TextColor3=colors.text,
        TextXAlignment=Enum.TextXAlignment.Left,
        Font=Enum.Font.GothamMedium
    })
end
local gui=make("ScreenGui",pg,{Name="AriesUI",ResetOnSpawn=false,DisplayOrder=100})
local main=make("Frame",gui,{
    AnchorPoint=Vector2.new(.5,.5),
    Position=UDim2.fromScale(.5,.5),
    Size=UDim2.fromScale(.94,.86),
    BackgroundColor3=colors.background,
    BorderSizePixel=0,ClipsDescendants=true
})
rounded(main,18)
make("UIStroke",main,{Color=colors.border,Thickness=1})
make("UISizeConstraint",main,{MaxSize=Vector2.new(810,550)})
local header=make("Frame",main,{
    Size=UDim2.new(1,0,0,56),
    BackgroundColor3=colors.card,BorderSizePixel=0,Active=true
})
do
    local mark=make("TextLabel",header,{
        Position=UDim2.fromOffset(12,11),Size=UDim2.fromOffset(34,34),
        BackgroundColor3=colors.accent,TextColor3=colors.background,
        Text="[A]",TextSize=16,Font=Enum.Font.Code,BorderSizePixel=0,Active=false
    })
    rounded(mark,10)
    make("Frame",header,{
        Position=UDim2.new(0,0,1,-1),Size=UDim2.new(1,0,0,1),
        BackgroundColor3=colors.border,BorderSizePixel=0
    })
end
local title=label(header,"ARIES",UDim2.new(1,-174,1,0))
title.Position=UDim2.fromOffset(55,0)
title.TextSize=20
title.Font=Enum.Font.GothamBold
local close=make("TextButton",header,{
    Position=UDim2.new(1,-44,0,10),
    Size=UDim2.fromOffset(34,36),
    Text="–",TextSize=22,
    BackgroundColor3=colors.sidebar,TextColor3=colors.text
})
rounded(close)
local stop_button=make("TextButton",header,{
    Position=UDim2.new(1,-112,0,10),
    Size=UDim2.fromOffset(60,36),
    Text="STOP",TextSize=12,
    Font=Enum.Font.GothamBold,
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    AutoButtonColor=true
})
rounded(stop_button)
local sidebar=make("Frame",main,{
    Position=UDim2.fromOffset(0,56),
    Size=UDim2.new(.28,0,1,-56),
    BackgroundColor3=colors.sidebar,BorderSizePixel=0
})
local nav=make("ScrollingFrame",sidebar,{
    Position=UDim2.fromOffset(7,12),
    Size=UDim2.new(1,-14,1,-48),BackgroundTransparency=1,
    BorderSizePixel=0,ScrollBarThickness=2,
    AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new()
})
make("UIListLayout",nav,{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder})
local version=label(sidebar,"v6.7",UDim2.new(1,-20,0,20))
version.Position=UDim2.new(0,10,1,-25)
version.TextSize=10
version.TextColor3=colors.muted
local body=make("Frame",main,{
    Position=UDim2.new(.28,12,0,66),
    Size=UDim2.new(.72,-24,1,-78),
    BackgroundTransparency=1
})
do
    local function layout_window()
        local width=math.clamp(math.floor(main.AbsoluteSize.X*.23),94,158)
        sidebar.Size=UDim2.new(0,width,1,-56)
        body.Position=UDim2.fromOffset(width+10,66)
        body.Size=UDim2.new(1,-width-20,1,-78)
    end
    main:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout_window)
    layout_window()
end
local pages={}
local tabs={}
local function select_page(name)
    for key,page in pairs(pages) do
        local active=key==name
        page.Visible=active
        animate(tabs[key],{
            BackgroundColor3=active and colors.accent or colors.sidebar,
            TextColor3=active and colors.background or colors.text
        })
        local marker=tabs[key]:FindFirstChild("ActiveMark")
        if marker then marker.Visible=active end
    end
end
local function new_page(name)
    local order=({Search=1,Home=2,Farming=3,Statistics=4,Combat=5,Quests=6,Planters=7,Toys=8,Webhook=9,Config=10,Debug=11})[name] or 11
    local tab=make("TextButton",nav,{
        LayoutOrder=order,Size=UDim2.new(1,-2,0,42),Text=name,TextSize=12,
        TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,
        BackgroundColor3=colors.sidebar,TextColor3=colors.text,
        Font=Enum.Font.GothamMedium,AutoButtonColor=false,BorderSizePixel=0
    })
    rounded(tab,9)
    make("UIPadding",tab,{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,5)})
    local marker=make("Frame",tab,{
        Name="ActiveMark",Position=UDim2.new(0,-8,.5,-9),Size=UDim2.fromOffset(3,18),
        BackgroundColor3=colors.background,BorderSizePixel=0,Visible=false
    })
    rounded(marker,2)
    tabs[name]=tab
    local page=make("ScrollingFrame",body,{
        Size=UDim2.fromScale(1,1),
        BackgroundTransparency=1,BorderSizePixel=0,
        AutomaticCanvasSize=Enum.AutomaticSize.Y,
        CanvasSize=UDim2.new(),
        ScrollBarThickness=3,ScrollBarImageColor3=colors.muted,Visible=false
    })
    page:SetAttribute("AriesPage",true)
    make("UIListLayout",page,{Padding=UDim.new(0,9),SortOrder=Enum.SortOrder.LayoutOrder})
    local heading=label(page,name,UDim2.new(1,-6,0,38))
    heading.LayoutOrder=-100
    heading.TextSize=23
    heading.Font=Enum.Font.GothamBold
    pages[name]=page
    tab.Activated:Connect(function() select_page(name) end)
    return page
end
local function card(parent,value,height)
    local frame=make("Frame",parent,{
        Size=UDim2.new(1,-6,0,height or 48),
        BackgroundColor3=colors.card,BorderSizePixel=0
    })
    rounded(frame,11)
    make("UIStroke",frame,{Color=colors.border,Thickness=1})
    local text=label(frame,value,UDim2.new(1,-24,1,0))
    text.Position=UDim2.fromOffset(12,0)
    text.TextWrapped=true
    return frame,text
end
local stop_hive_claim=function() end
local generation=0
local navigation_status="Idle"
local navigation_detail="Select a field to start walking"
local route_cache={entries={},busy=false,epoch=0,warming=false,stats={hits=0,prepared=0,plans=0,replans=0,stalls=0}}
function route_cache.restore_auto_jump()
    local h=route_cache.autoJumpOwner
    route_cache.autoJumpOwner=nil
    if h and h.Parent then h.AutoJumpEnabled=true end
end
local function cancel_navigation()
    route_cache.restore_auto_jump()
    if route_cache.busy then session.diagnostics.record("navigation","cancel",{generation=generation,status=navigation_status}) end
    generation+=1
    if route_cache.busy then navigation_status="Cancelled" end
    route_cache.busy=false
    route_cache.deadline=nil
    local character=player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if humanoid and root then humanoid:MoveTo(root.Position) end
end

-- Most names are reused across thousands of flowers, particles and UI scans.
-- Bound the cache so dynamic captions cannot accumulate for an entire session.
local function normalize_name(value)
    local memo=route_cache.names
    if not memo then memo={};route_cache.names=memo;route_cache.nameCount=0 end
    local known=memo[value]
    if known then return known end
    local normalized=string.lower(value):gsub("[^%a%d]","")
    if #value<=64 and route_cache.nameCount<1024 then
        memo[value]=normalized
        route_cache.nameCount+=1
    end
    return normalized
end

-- Game actions use visible controls only. Never guess a hotbar slot or click a generic confirmation.
do
    local busy=false
    local function visible(node)
        while node and node~=pg do
            if node==gui or (node:IsA("GuiObject") and not node.Visible)
                or (node:IsA("LayerCollector") and not node.Enabled) then return false end
            node=node.Parent
        end
        return node==pg
    end
    local function caption(node)
        if node:IsA("TextLabel") or node:IsA("TextButton") then
            return normalize_name(node.ContentText or node.Text)
        end
        return ""
    end
    local function control(node)
        return node:IsA("GuiButton") and node or node:FindFirstAncestorWhichIsA("GuiButton")
    end
    local function available(button)
        return button and button.Active and button.Interactable and button.AbsoluteSize.X>=8
            and button.AbsoluteSize.Y>=8 and visible(button)
    end
    local function actionText(kind,key,text)
        if kind=="booster" then
            return text==key or text=="use"..key or text=="usethe"..key or text=="activate"..key
        end
        if kind=="claim" then return text=="claimhive" or text=="claimthishive" or text=="claimahive" end
        if kind=="convert" then return text=="makehoney" or text=="startmakinghoney" end
        if kind=="harvest" then
            return text=="harvestplanter" or text=="collectplanter" or text=="harvest"
                or text=="collect"..key or text=="harvest"..key
        end
        return text==key or text=="use"..key or text=="plant"..key
    end
    local function itemMatch(node,key)
        if normalize_name(node.Name)==key then return true end
        for _,attr in ipairs({"ItemName","Item","ActiveName","ItemType"}) do
            local value=node:GetAttribute(attr)
            if type(value)=="string" and normalize_name(value)==key then return true end
        end
        return false
    end
    -- Icon-only quickbar buttons need both the live assignment and an explicit slot number.
    local function slotButton(node,slots,key)
        if not slots or not node:IsA("GuiButton") then return false end
        local id=node:GetAttribute("SlotIndex") or node:GetAttribute("Slot") or node.Name:match("(%d+)$")
        local index=tonumber(id)
        if not index then return false end
        local entry=slots[index] or slots[tostring(index)]
        if type(entry)=="table" then entry=entry.Name or entry.Item end
        if type(entry)~="string" or normalize_name(entry)~=key then return false end
        while node and node~=pg do
            local n=normalize_name(node.Name)
            if n:find("quickbar",1,true) or n:find("hotbar",1,true) then return true end
            node=node.Parent
        end
        return false
    end
    local function firstSlot()
        local first,left,numbered
        for _,node in ipairs(pg:GetDescendants()) do
            if not node:IsA("GuiButton") or not available(node) then continue end
            local parent,index=node,nil
            while parent and parent~=pg do
                local n=normalize_name(parent.Name)
                index=index or parent:GetAttribute("SlotIndex") or parent:GetAttribute("Slot")
                    or n:match("^slot(%d+)$") or n:match("^button(%d+)$") or n:match("^quickbar(%d+)$")
                    or n:match("^hotbar(%d+)$") or n:match("^itemslot(%d+)$") or n:match("^(%d+)$")
                if n:find("quickbar",1,true) or n:find("hotbar",1,true) then
                    if tonumber(index) then numbered=true end
                    if tonumber(index)==1 then
                        if first and first~=node then return nil,"ambiguous first slot" end
                        first=node
                    elseif not index and (node:IsA("ImageButton") or n:find("slot",1,true))
                        and (not left or node.AbsolutePosition.X<left.AbsolutePosition.X) then left=node end
                    break
                end
                parent=parent.Parent
            end
        end
        local button=first or (not numbered and left)
        return button,button and "ready" or "slot 1 not visible"
    end
    local function resolve(kind,key,slots)
        if kind=="sprinkler" then return firstSlot() end
        local chosen,duplicate
        local function add(button)
            if not available(button) then return end
            if chosen and chosen~=button then duplicate=true end
            chosen=button
        end
        for _,obj in ipairs(pg:GetDescendants()) do
            if not obj:IsA("GuiObject") or obj:IsDescendantOf(gui) then continue end
            local text=caption(obj):gsub("^tap","")
            local matches=actionText(kind,key,text) or actionText(kind,key,text:gsub("^e",""))
            if kind=="item" and not matches then matches=itemMatch(obj,key) or slotButton(obj,slots,key) end
            local stopping=kind=="convert" and (text=="stopmakinghoney" or text=="stopconverting")
            if not (matches or stopping) or not visible(obj) then continue end
            if stopping then return nil,"already converting" end
            local button=control(obj)
            if button then
                add(button)
            else
                -- The mobile Tap button may be a sibling of the action caption.
                local group=obj:IsA("Frame") and obj or obj.Parent
                if not group or not group:IsA("GuiObject") then continue end
                for _,child in ipairs(group:GetChildren()) do
                    local label=caption(child)
                    if kind=="item" then
                        if label=="use" or label=="plant" then add(control(child)) end
                    elseif label=="tap" or label=="e" or normalize_name(child.Name)=="tapbutton" then
                        add(control(child))
                    end
                end
            end
        end
        if duplicate then return nil,"multiple matching controls" end
        return chosen,chosen and "ready" or "no visible control"
    end
    local function point(button)
        local corner,size=button.AbsolutePosition,button.AbsoluteSize
        for _,fy in ipairs({.5,.22,.78}) do
            for _,fx in ipairs({.5,.25,.75}) do
                local x,y=math.floor(corner.X+fx*size.X),math.floor(corner.Y+fy*size.Y)
                for _,hit in ipairs(pg:GetGuiObjectsAtPosition(x,y)) do
                    if hit==button or (hit:IsDescendantOf(button) and not hit:IsA("GuiButton")) then
                        local inset=game:GetService("GuiService"):GetGuiInset()
                        return x+inset.X,y+inset.Y
                    end
                    if hit.Active or hit:IsA("GuiButton") or hit:IsA("TextBox") or hit.BackgroundTransparency<1 then break end
                end
            end
        end
    end
    local function click(kind,name,valid,beforeClick)
        local single=kind=="supply"
        if single then kind="item" end
        local key=normalize_name(name)
        local deadline=os.clock()+(kind=="sprinkler" and .5 or 2)
        local button,why,x,y,slots,requested
        repeat
            if not session.active or not valid() then return false,"Cancelled" end
            button,why=resolve(kind,key,slots)
            if kind=="item" and not button and not requested then
                requested=true
                local cache=game:GetService("ReplicatedStorage"):FindFirstChild("ClientStatCache")
                if cache and cache:IsA("ModuleScript") then
                    task.spawn(function()
                        local ok,stats=pcall(function() return require(cache):Get() end)
                        if ok and type(stats)=="table" then
                            local bar=stats.Quickbar or stats.QuickBar or stats.Hotbar
                            if type(bar)=="table" then slots=bar end
                        end
                    end)
                end
            end
            if why=="already converting" then return false,why end
            if button then
                x,y=point(button)
                if x then break end
                why="control covered"
            end
            task.wait(.15)
        until os.clock()>=deadline
        if not x then return false,name.." | "..why end
        if beforeClick then
            if not beforeClick() then return false,"Sprinkler jump unavailable" end
            if not valid() or not available(button) then return false,"Cancelled" end
            x,y=point(button)
            if not x then return false,"Control covered" end
        end
        local vim=game:GetService("VirtualInputManager")
        local received=false
        local connection=button.InputBegan:Connect(function(input)
            if input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1 then
                received=true
            end
        end)
        local function send(mouse)
            if not session.active or not valid() or not available(button) then return false,"Cancelled" end
            if mouse then
                if resolve(kind,key,slots)~=button then return false,"Control changed" end
                x,y=point(button)
                if not x then return false,"Control covered" end
                vim:SendMouseButtonEvent(x,y,0,true,game,0)
                task.wait(.09)
                vim:SendMouseButtonEvent(x,y,0,false,game,0)
            else
                vim:SendTouchEvent(4,Enum.UserInputState.Begin.Value,x,y)
                task.wait(.1)
                vim:SendTouchEvent(4,Enum.UserInputState.End.Value,x,y)
            end
            task.wait(.18)
            return received,received and (mouse and "Mouse click" or "Touch click") or "Input missed "..name
        end
        local ok,sent,detail=pcall(send,false)
        if not received and (not ok or (not sent and detail~="Cancelled")) and not single then
            ok,sent,detail=pcall(send,true)
        end
        connection:Disconnect()
        if not ok then return false,"Click unavailable: "..tostring(sent):sub(1,120) end
        return sent,detail
    end
    function session.clickAction(kind,name,valid,beforeClick)
        if busy then return false,"Another click is in progress" end
        busy=true
        local restore=main.Visible
        if restore then main.Visible=false end
        if session.gameUI then session.gameUI(1) end
        local ok,sent,detail=pcall(click,kind,name,valid,beforeClick)
        if session.gameUI then session.gameUI(-1) end
        if restore and session.active and main.Parent then main.Visible=true end
        busy=false
        if not ok then detail=tostring(sent):sub(1,140);sent=false end
        session.diagnostics.record("input","action_click",{action=kind,item=name,sent=sent,detail=detail})
        return sent,detail
    end
end

-- Resolve named field zones first, rather than matching arbitrary map decorations.
local function selected_field_target(root,field_name)
    local desired=normalize_name(field_name)
    local short=desired:gsub("field$",""):gsub("patch$",""):gsub("forest$","")
    local containers={}
    for _,name in ipairs({"FlowerZones","FieldZones","Fields"}) do
        local folder=workspace:FindFirstChild(name)
        if folder then table.insert(containers,folder) end
    end
    local zones=workspace:FindFirstChild("Zones")
    if zones then
        for _,name in ipairs({"FlowerZones","FieldZones","Fields"}) do
            local folder=zones:FindFirstChild(name)
            if folder then table.insert(containers,folder) end
        end
    end
    for _,folder in ipairs(containers) do
        local exact=folder:FindFirstChild(field_name)
        if exact and (exact:IsA("BasePart") or exact:IsA("Model")) then return exact end
        for _,object in ipairs(folder:GetChildren()) do
            if (object:IsA("BasePart") or object:IsA("Model")) and
                (normalize_name(object.Name)==desired or normalize_name(object.Name)==short) then
                return object
            end
        end
    end
    -- Outside known zone containers, accept exact field names only.
    for _,object in ipairs(workspace:GetDescendants()) do
        if (object:IsA("BasePart") or object:IsA("Model")) and normalize_name(object.Name)==desired then
            return object
        end
    end
    return nil,"Field not found: "..field_name
end

local function zone_bounds(target)
    if target:IsA("BasePart") then return target.CFrame,target.Size end
    return target:GetBoundingBox()
end

-- Decorative roofs are not navigation surfaces. Keep them solid in
-- collision queries: reject their tops instead of ignoring their collisions.
local function decorative_surface(part)
    local node=part
    for _=1,6 do
        if not node or node==workspace then break end
        local n=normalize_name(node.Name)
        if n:find("tent",1,true) or n:find("canopy",1,true)
            or n:find("roof",1,true) or n:find("motherbear",1,true) then
            return true
        end
        node=node.Parent
    end
    return false
end

local function ground_params(character,root)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={character}
    params.RespectCanCollide=true
    params.CollisionGroup=root.CollisionGroup
    return params
end

local function surface_at(point,params)
    return workspace:Raycast(point+Vector3.new(0,4,0),Vector3.new(0,-12,0),params)
end

local function field_destinations(target,character,root,entrance_first)
    local cf,size=zone_bounds(target)
    local grounded,backup,seen={},{},{}
    local params=ground_params(character,root)
    local origin=root.Position
    local floor=workspace:Raycast(origin,Vector3.new(0,-10,0),params)
    local root_height=floor and math.clamp(origin.Y-floor.Position.Y,2,4.5) or 3
    local function sample(x,z)
        local p=cf:PointToWorldSpace(Vector3.new(x,0,z))
        local key=math.floor(p.X*2+.5)..":"..math.floor(p.Z*2+.5)
        if seen[key] then return end
        seen[key]=true
        local height=math.max(9,size.Y*.5+5)
        local hit=workspace:Raycast(p+Vector3.new(0,height,0),Vector3.new(0,-height-size.Y*.5-9,0),params)
        if hit and hit.Normal.Y>=.5 and not decorative_surface(hit.Instance)
            and math.abs(hit.Position.Y-cf.Position.Y)<=math.max(6,size.Y*.5+3) then
            local point=hit.Position+Vector3.new(0,root_height,0)
            local local_point=cf:PointToObjectSpace(point)
            if math.abs(local_point.Y)<=math.max(6,size.Y*.5+3) then
                grounded[#grounded+1]=point
                return
            end
        end
        if not entrance_first then backup[#backup+1]=p end
    end
    -- Put the first candidates along the actual approach edge rather than
    -- calculating multiple paths to the same X/Z at artificial Y heights.
    local relative=cf:PointToObjectSpace(origin)
    -- Sample the actual field perimeter as well as interior approaches.
    -- A route can end just inside a field rather than at its center.
    local dx=math.max(0,math.min(size.X*.46,size.X*.5-1.5))
    local dz=math.max(0,math.min(size.Z*.46,size.Z*.5-1.5))
    local x,z=math.clamp(relative.X,-dx,dx),math.clamp(relative.Z,-dz,dz)
    sample(x,z)
    sample(dx,z);sample(-dx,z);sample(x,dz);sample(x,-dz)
    sample(0,0)
    for _,f in ipairs({-1,-.5,0,.5,1}) do
        sample(dx,dz*f);sample(-dx,dz*f)
        sample(dx*f,dz);sample(dx*f,-dz)
    end
    sample(dx*.65,dz*.65);sample(-dx*.65,dz*.65)
    sample(dx*.65,-dz*.65);sample(-dx*.65,-dz*.65)
    local function rank(a,b)
        local function cost(p)
            local d=p-origin
            return d.Magnitude
        end
        return cost(a)<cost(b)
    end
    table.sort(grounded,rank)
    table.sort(backup,rank)
    return #grounded>0 and grounded or backup,cf,size
end

local function navigation_active(current,humanoid)
    return current==generation and session.active and humanoid.Parent==player.Character and humanoid.Health>0
        and (not route_cache.busy or not route_cache.deadline or os.clock()<route_cache.deadline)
end

local function at_position(root,point,radius)
    local delta=root.Position-point
    return Vector2.new(delta.X,delta.Z).Magnitude<=radius and math.abs(delta.Y)<=4.5
end

-- Native waypoints are near the walkable surface; probe locally so a
-- bridge or roof overhead cannot replace the waypoint with a higher floor.
function route_cache.waypoint_floor(point,params)
    local hit=workspace:Raycast(point+Vector3.new(0,1.25,0),Vector3.new(0,-5.5,0),params)
    if hit and hit.Normal.Y>=.45 and math.abs(hit.Position.Y-point.Y)<=4 then return hit end
    return nil
end

local function walk_segment(humanoid,root,point,current,timeout,blocked,vertical_tolerance,through_radius,guard_ground)
    local function active()
        return navigation_active(current,humanoid) and root.Parent==humanoid.Parent
            and not root.Anchored and humanoid.WalkSpeed>0
    end
    local function distance()
        local d=root.Position-point
        return Vector2.new(d.X,d.Z).Magnitude,math.abs(d.Y)
    end
    local function close(radius)
        local flat,vertical=distance()
        return flat<=radius and vertical<=(vertical_tolerance or 4.5)
    end
    if not active() or (blocked and blocked()) then return false end
    local reach_radius=through_radius or 2.2
    if close(through_radius or 1.9) then return true end
    local started=os.clock()
    local progress_time=started
    local best_flat,best_vertical=distance()
    local last_command=started
    local refreshed=false
    local ground_params_live=guard_ground and ground_params(humanoid.Parent,root) or nil
    local ground_start=ground_params_live and workspace:Raycast(root.Position,Vector3.new(0,-8,0),ground_params_live)
    local ground_height=ground_start and math.clamp(root.Position.Y-ground_start.Position.Y,2,4.5) or 3
    local air_since=nil
    local start_position=root.Position
    local horizontal_delta=Vector2.new(point.X-start_position.X,point.Z-start_position.Z)
    humanoid:MoveTo(point)
    -- Position progress is authoritative. MoveToFinished can belong to an
    -- earlier command, so never treat it as arrival or cancellation.
    while active() and os.clock()-started<timeout do
        if blocked and blocked() then return false end
        if close(reach_radius) then return true end
        local now=os.clock()
        if guard_ground and humanoid.FloorMaterial==Enum.Material.Air and root.AssemblyLinearVelocity.Y< -10 then
            local moved=Vector2.new(root.Position.X-start_position.X,root.Position.Z-start_position.Z)
            local t=horizontal_delta.Magnitude>.1 and math.clamp(moved:Dot(horizontal_delta)/horizontal_delta:Dot(horizontal_delta),0,1) or 0
            local expected_y=start_position.Y+(point.Y-start_position.Y)*t
            air_since=air_since or now
            if now-air_since>=.24 and root.Position.Y<expected_y-2.5 and not workspace:Raycast(root.Position,Vector3.new(0,-(ground_height+1.8),0),ground_params_live) then
                humanoid:MoveTo(root.Position)
                session.diagnostics.record("movement","unexpected_drop",{generation=current,position=session.diagnostics.vec(root.Position),goal=session.diagnostics.vec(point)})
                return false
            end
        else air_since=nil end
        local flat,vertical=distance()
        if flat<best_flat-.4 or (flat<=best_flat+.75 and vertical<best_vertical-.45) then
            progress_time=now
            best_flat,best_vertical=flat,vertical
            refreshed=false
        end
        local stall=math.clamp(1.4+12/math.max(humanoid.WalkSpeed,1),2,3.5)
        if humanoid.FloorMaterial==Enum.Material.Air then stall+=.6 end
        if now-progress_time>stall then
            route_cache.stats.stalls+=1
            session.diagnostics.record("movement","stall",{generation=current,position=session.diagnostics.vec(root.Position),goal=session.diagnostics.vec(point),horizontal=flat,vertical=vertical,elapsed_ms=math.round((now-started)*1000),walk_speed=humanoid.WalkSpeed,state=humanoid:GetState().Name})
            return false
        end
        -- Refresh an interrupted MoveTo once per short interval, not every
        -- frame. Generation checks still prevent stale movement commands.
        local ramp=guard_ground and math.abs(point.Y-start_position.Y)>1.5
        local retryDelay=ramp and .28 or 1.15
        if now-last_command>=retryDelay and now-progress_time>=retryDelay and not refreshed then
            humanoid:MoveTo(point);last_command=now;refreshed=true
            session.diagnostics.record("movement","command_refresh",{generation=current,goal=session.diagnostics.vec(point)})
        elseif now-last_command>=3.5 then
            humanoid:MoveTo(point);last_command=now
        end
        if through_radius then RunService.Heartbeat:Wait() else task.wait(.05) end
    end
    local reached=active() and close(through_radius or 2.5)
    if not reached then session.diagnostics.record("movement","segment_end_failed",{generation=current,position=session.diagnostics.vec(root.Position),goal=session.diagnostics.vec(point),elapsed_ms=math.round((os.clock()-started)*1000)}) end
    return reached
end

-- A straight walking shortcut must have continuous support, reasonable grade
-- and clearance. No corner cutting across walls, cliffs or decorative roofs.
-- Require a supported corridor, not only a clear ray down the middle.
-- Each side sample follows the local surface plane, so a lower floor
-- beneath a raised ramp cannot be mistaken for a walkable ramp edge.
function route_cache.side_support(hit,side,params,margin,tolerance)
    if not hit or hit.Normal.Y<.45 or decorative_surface(hit.Instance) then return false end
    for _,sign in ipairs({-1,1}) do
        local d=side*margin*sign
        local dy=-(hit.Normal.X*d.X+hit.Normal.Z*d.Z)/hit.Normal.Y
        local expected=hit.Position+d+Vector3.new(0,dy,0)
        local support=workspace:Raycast(expected+Vector3.new(0,2,0),Vector3.new(0,-4,0),params)
        if not support or support.Normal.Y<.45 or decorative_surface(support.Instance)
            or math.abs(support.Position.Y-expected.Y)>tolerance then return false end
    end
    return true
end

-- Strict shortcuts retain a full-width margin. Short native path legs can
-- cross ordinary ramp seams using a narrower, still two-sided corridor.
function route_cache.walk_corridor(humanoid,start,point,params,height,max_length,check_collision,native_leg)
    local delta=point-start
    local horizontal=Vector3.new(delta.X,0,delta.Z)
    local flat=horizontal.Magnitude
    if flat>(max_length or 32) then return false,false,"distance" end
    if flat<.4 then return math.abs(delta.Y)<2.7,false,"vertical" end
    local support=workspace:Raycast(start,Vector3.new(0,-(height+2.5),0),params)
    if not support or decorative_surface(support.Instance) then return false,false,"start support" end
    local target=workspace:Raycast(point+Vector3.new(0,.75,0),Vector3.new(0,-(height+4),0),params)
    if not target or target.Normal.Y<.45 or decorative_surface(target.Instance) then return false,false,"target support" end
    if math.abs(target.Position.Y-(point.Y-height))>2.7 then return false,false,"target height" end
    local side=Vector3.new(-horizontal.Z,0,horizontal.X).Unit
    local previous=support.Position
    local slope=math.tan(math.rad(math.clamp(humanoid.MaxSlopeAngle,20,55)))
    local steep=support.Normal.Y<.985 or target.Normal.Y<.985 or math.abs(target.Position.Y-support.Position.Y)>1
    local steps=math.max(1,math.ceil(flat/(native_leg and 1.6 or 2)))
    for i=1,steps do
        local sample=support.Position:Lerp(target.Position,i/steps)
        local hit=workspace:Raycast(sample+Vector3.new(0,2.25,0),Vector3.new(0,-4.5,0),params)
        if not hit or hit.Normal.Y<.45 or decorative_surface(hit.Instance) then return false,steep,"center support" end
        if math.abs(hit.Position.Y-sample.Y)>(native_leg and 2 or 1.6) then return false,steep,"height mismatch" end
        steep=steep or hit.Normal.Y<.985
        local step=hit.Position-previous
        if math.abs(step.Y)>Vector2.new(step.X,step.Z).Magnitude*slope+(native_leg and .8 or .45) then
            return false,steep,"grade"
        end
        if not route_cache.side_support(hit,side,params,native_leg and .75 or 1.25,native_leg and 1.5 or 1.1) then
            return false,steep,"side support"
        end
        if check_collision and workspace:Blockcast(CFrame.new(previous+Vector3.new(0,height+.8,0)),
            Vector3.new(2.4,1.8,2.4),step,params) then return false,steep,"collision" end
        previous=hit.Position
    end
    return true,steep
end

-- A ramp can be traversed continuously when its intermediate native
-- waypoints really are collinear with the supported segment.
function route_cache.aligned_goals(goals,first,last,start)
    local finish=goals[last]
    local delta=finish-start
    local flat=Vector2.new(delta.X,delta.Z)
    if flat.Magnitude<.5 then return false end
    for i=first,last-1 do
        local rel=goals[i]-start
        local t=Vector2.new(rel.X,rel.Z):Dot(flat)/flat:Dot(flat)
        if t<-.05 or t>1.05 then return false end
        local error=goals[i]-start:Lerp(finish,math.clamp(t,0,1))
        if Vector2.new(error.X,error.Z).Magnitude>.9 or math.abs(error.Y)>1.6 then return false end
    end
    return true
end

function route_cache.clear_walk(humanoid,root,point,params,max_length)
    local start=root.Position
    local support=workspace:Raycast(start,Vector3.new(0,-8,0),params)
    if not support or (humanoid.FloorMaterial==Enum.Material.Air and root.AssemblyLinearVelocity.Y< -12) then return false,false end
    local height=math.clamp(start.Y-support.Position.Y,2,4.5)
    return route_cache.walk_corridor(humanoid,start,point,params,height,max_length,true)
end

function route_cache.endpoint_ok(goal,destination)
    local d=goal-destination
    return d.X*d.X+d.Z*d.Z<=16 and math.abs(d.Y)<=4.5
end

local function follow_field_path(path,humanoid,root,destination,current,abort,arrival)
    if not navigation_active(current,humanoid) then return false end
    local waypoints=path:GetWaypoints()
    if #waypoints==0 then return false end
    local params=ground_params(humanoid.Parent,root)
    local support=workspace:Raycast(root.Position,Vector3.new(0,-10,0),params)
    local height=support and math.clamp(root.Position.Y-support.Position.Y,2,4.5) or 3
    local goals={}
    for i,wp in ipairs(waypoints) do
        local floor=route_cache.waypoint_floor(wp.Position,params)
        if floor and decorative_surface(floor.Instance) then
            navigation_detail="Rejected decorative route: "..floor.Instance.Name
            session.diagnostics.record("path","decorative_rejection",{generation=current,index=i,point=session.diagnostics.vec(wp.Position)})
            return false
        end
        -- Native waypoints commonly describe the ground, while MoveTo
        -- completion is checked against HumanoidRootPart height.
        goals[i]=floor and floor.Position+Vector3.new(0,height,0) or wp.Position
    end
    if not route_cache.endpoint_ok(goals[#goals],destination) then
        session.diagnostics.record("path","short_endpoint",{generation=current,endpoint=session.diagnostics.vec(goals[#goals]),destination=session.diagnostics.vec(destination)})
        return false,goals[#goals]
    end
    local blocked_index=nil
    local index=1
    local connection=path.Blocked:Connect(function(blocked)
        if blocked>=index and (not blocked_index or blocked_index<index or blocked<blocked_index) then
            session.diagnostics.record("path","blocked",{generation=current,blocked_index=blocked,current_index=index,position=session.diagnostics.vec(root.Position)})
            blocked_index=blocked
        end
    end)
    local function finish(ok)
        connection:Disconnect()
        session.diagnostics.record("path","follow_end",{generation=current,ok=ok,index=index,total=#waypoints,position=session.diagnostics.vec(root.Position),destination=session.diagnostics.vec(destination)})
        return ok
    end
    session.diagnostics.record("path","follow_start",{generation=current,total=#waypoints,destination=session.diagnostics.vec(destination)})
    while index<=#waypoints do
        if not navigation_active(current,humanoid) or (abort and abort()) then return finish(false) end
        if arrival and arrival() then return finish(true) end
        if blocked_index and blocked_index==index then return finish(false) end
        local wp=waypoints[index]
        local jumping=wp.Action==Enum.PathWaypointAction.Jump
        if jumping then return finish(false) end
        local next_index=index
        local ground=workspace:Raycast(root.Position,Vector3.new(0,-(height+2),0),params)
        local ramp_leg=(ground and ground.Normal.Y<.985) or math.abs(goals[index].Y-root.Position.Y)>1.25
        if not jumping and (index==1 or waypoints[index-1].Action~=Enum.PathWaypointAction.Jump) then
            -- Look ahead only across ordinary waypoints with live support.
            local farthest=index
            for j=index+1,math.min(#waypoints,index+5) do
                if (blocked_index and j>=blocked_index) or waypoints[j].Action~=Enum.PathWaypointAction.Walk
                    or (goals[j]-root.Position).Magnitude>(ramp_leg and 20 or 24) then break end
                farthest=j
            end
            -- Farthest clear target first: fewer repeated casts and fewer
            -- short movement commands. Never merge across jump waypoints.
            for j=farthest,index+1,-1 do
                local clear,sloped=route_cache.clear_walk(humanoid,root,goals[j],params,24)
                if clear and (not sloped or route_cache.aligned_goals(goals,index,j,root.Position)) then
                    next_index=j;ramp_leg=ramp_leg or sloped;break
                end
            end
        end
        local point=goals[next_index]
        local offset=root.Position-point
        local through_radius=nil
        -- Hand the next straight walking leg to Humanoid before its native
        -- arrival braking. Tight corners, jumps and final goals stay precise.
        if not jumping and next_index<#waypoints and waypoints[next_index+1].Action==Enum.PathWaypointAction.Walk
            and (not blocked_index or blocked_index>next_index+1) then
            local incoming=Vector2.new(-offset.X,-offset.Z)
            local next_delta=goals[next_index+1]-point
            local outgoing=Vector2.new(next_delta.X,next_delta.Z)
            if incoming.Magnitude>.1 and outgoing.Magnitude>2 and incoming.Unit:Dot(outgoing.Unit)>.94
                and math.abs(next_delta.Y)<=outgoing.Magnitude*.6+.3 then
                local clear,sloped=route_cache.clear_walk(humanoid,root,goals[next_index+1],params,26)
                if clear and (not sloped or route_cache.aligned_goals(goals,index,next_index+1,root.Position)) then
                    through_radius=math.min(math.clamp(humanoid.WalkSpeed*.16,2.3,4.2),outgoing.Magnitude*.65+1)
                    if sloped or ramp_leg then through_radius=math.min(through_radius,2.6) end
                end
            end
        end
        local horizontal=Vector2.new(offset.X,offset.Z).Magnitude
        if not jumping and horizontal>.9 and next_index==index then
            local supported,sloped,reason=route_cache.walk_corridor(humanoid,root.Position,point,params,height,32,false,true)
            ramp_leg=ramp_leg or sloped
            if not supported then
                session.diagnostics.record("path","unsupported_leg",{generation=current,index=index,reason=reason,position=session.diagnostics.vec(root.Position),goal=session.diagnostics.vec(point)})
                return finish(false),root.Position
            end
        end
        if ramp_leg and not jumping and not through_radius then through_radius=1.9 end
        if jumping or horizontal>(ramp_leg and 1.9 or 1.8) or math.abs(offset.Y)>(ramp_leg and 2.7 or 3) then
            navigation_status=(jumping and "Jump | " or "Walking | ")..math.floor((root.Position-destination).Magnitude).." studs"
            navigation_detail="Waypoint "..next_index.."/"..#waypoints
            local timeout=math.clamp(offset.Magnitude/math.max(humanoid.WalkSpeed,1)+3,3.5,8)
            local function blocked()
                return (abort and abort()) or (arrival and arrival()) or (blocked_index~=nil and blocked_index>=index and blocked_index<=next_index)
            end
            if not walk_segment(humanoid,root,point,current,timeout,blocked,ramp_leg and 2.7 or (through_radius and 2.5 or 3.5),through_radius,not jumping) then
                if arrival and arrival() and navigation_active(current,humanoid) then return finish(true) end
                session.diagnostics.record("path","waypoint_failed",{generation=current,index=next_index,action=wp.Action.Name,goal=session.diagnostics.vec(point),position=session.diagnostics.vec(root.Position)})
                return finish(false)
            end
        end
        index=next_index+1
    end
    return finish((arrival and arrival()) or at_position(root,destination,4))
end

-- Cached native paths are computation results only. The warm worker never
-- issues movement, input, or game actions. Foreground navigation owns movement.
do
    local entries=route_cache.entries
    local function dispose(entry,keep)
        if entry.connection then entry.connection:Disconnect();entry.connection=nil end
        if not keep then entry.path:Destroy() end
    end
    local function prune()
        local now=os.clock()
        for i=#entries,1,-1 do
            local e=entries[i]
            if e.blocked or now-e.created>35 or not e.target.Parent or e.character~=player.Character then
                table.remove(entries,i);dispose(e,false)
            end
        end
    end
    function route_cache.clear()
        route_cache.epoch+=1
        for i=#entries,1,-1 do
            dispose(entries[i],false)
            entries[i]=nil
        end
        route_cache.stats.hits=0
        route_cache.stats.prepared=0
    end
    function route_cache.store(path,origin,destination,target,character,jump,group)
        if not session.active or not target.Parent or character~=player.Character then path:Destroy();return false end
        prune()
        for i=#entries,1,-1 do
            local e=entries[i]
            if e.target==target and e.jump==jump and e.group==group and (e.origin-origin).Magnitude<5 then
                table.remove(entries,i);dispose(e,false)
            end
        end
        local cf,size=zone_bounds(target)
        local e={path=path,origin=origin,destination=destination,target=target,character=character,
            jump=jump,group=group,created=os.clock(),target_cf=cf,target_size=size,blocked=false}
        e.connection=path.Blocked:Connect(function() e.blocked=true end)
        entries[#entries+1]=e
        if #entries>10 then dispose(table.remove(entries,1),false) end
        return true
    end
    local function compatible(e,target,character,root)
        if e.target~=target or e.character~=character or e.jump~=settings.drop_routes
            or e.group~=root.CollisionGroup or e.blocked then return false end
        local cf,size=zone_bounds(target)
        if (cf.Position-e.target_cf.Position).Magnitude>1 or (size-e.target_size).Magnitude>1
            or cf.LookVector:Dot(e.target_cf.LookVector)<.995 or cf.UpVector:Dot(e.target_cf.UpVector)<.995 then return false end
        local delta=e.origin-root.Position
        return Vector2.new(delta.X,delta.Z).Magnitude<=2.5 and math.abs(delta.Y)<=1.5
    end
    function route_cache.has(target,character,root)
        prune()
        for _,e in ipairs(entries) do if compatible(e,target,character,root) then return true end end
        return false
    end
    function route_cache.take(target,character,root,humanoid)
        prune()
        if humanoid.FloorMaterial==Enum.Material.Air then return nil end
        local params=ground_params(character,root)
        local best,best_distance
        for i,e in ipairs(entries) do
            if compatible(e,target,character,root) then
                local delta=e.origin-root.Position
                local distance=delta.Magnitude
                -- Check the short connection from the live character to the
                -- original route origin, including intermediate support.
                local clear=true
                local ground=workspace:Raycast(root.Position,Vector3.new(0,-9,0),params)
                if not ground or decorative_surface(ground.Instance) then clear=false end
                if clear and distance>.5 then
                    if workspace:Blockcast(CFrame.new(root.Position),Vector3.new(2.6,2.4,2.6),delta,params) then clear=false end
                    for j=1,math.max(1,math.ceil(distance/1.5)) do
                        local point=root.Position:Lerp(e.origin,j/math.max(1,math.ceil(distance/1.5)))
                        local hit=workspace:Raycast(point+Vector3.new(0,1,0),Vector3.new(0,-10,0),params)
                        if not hit or hit.Normal.Y<.55 or decorative_surface(hit.Instance)
                            or math.abs(hit.Position.Y-ground.Position.Y)>2.5 then clear=false;break end
                    end
                end
                if clear and (not best_distance or distance<best_distance) then best,best_distance=i,distance end
            end
        end
        if not best then return nil end
        local e=table.remove(entries,best)
        dispose(e,true)
        return e
    end
end

-- Grounded, collision-aware A* fallback. All actual movement uses MoveTo.
-- No collision flags, gates, character speed, or positions are modified.
local function approach_field(humanoid,root,cf,size,current,budget,zone,localLeg,samples,maxCost,preview,transition,dropShortcut,reuseOnly)
    local center=cf.Position
    local character=humanoid.Parent
    local spacing=5
    budget=budget or 75
    local height_limit=math.max(7,size.Y/2+4)
    local function inside(p)
        if zone then
            local d=p-center
            return d.X*d.X+d.Z*d.Z<=4 and math.abs(d.Y)<=4.5
        end
        local q=cf:PointToObjectSpace(p)
        return math.abs(q.X)<=math.max(2,size.X*.42)
            and math.abs(q.Z)<=math.max(2,size.Z*.42)
            and math.abs(q.Y)<=height_limit
    end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={character}
    params.RespectCanCollide=true
    params.CollisionGroup=root.CollisionGroup
    local start_hit=workspace:Raycast(root.Position+Vector3.new(0,1,0),Vector3.new(0,-10,0),params)
    if not start_hit or start_hit.Normal.Y<.5 then return false,"No floor below character" end
    local root_height=math.clamp(root.Position.Y-start_hit.Position.Y,2,4.5)
    -- Memoize exact ray queries per search; never reuse them during movement.
    local floor_cache=nil
    local max_slope=math.tan(math.rad(math.clamp(humanoid.MaxSlopeAngle,20,55)))
    local function floor_at(x,z,reference_y)
        local levels
        if floor_cache then
            local column=floor_cache[x]
            if not column then column={};floor_cache[x]=column end
            levels=column[z]
            if not levels then levels={};column[z]=levels end
            local cached=levels[reference_y]
            if cached~=nil then return cached or nil end
        end
        local reach=math.max(3.5,spacing*.9)
        local hit=workspace:Raycast(Vector3.new(x,reference_y+reach,z),Vector3.new(0,-2*reach,0),params)
        local result
        if hit and not decorative_surface(hit.Instance) and hit.Normal.Y>=.55
            and math.abs(hit.Position.Y-reference_y)<=reach then result=hit.Position end
        if levels then levels[reference_y]=result or false end
        return result
    end
    -- A drop is a one-way edge. Sweep to the lip and down to solid ground.
    local dropLimit=dropShortcut and 40 or 18
    local function drop_floor(from,x,z)
        if not zone or not settings.drop_routes or center.Y>=from.Y+root_height-2 then return nil end
        local delta=Vector3.new(x-from.X,0,z-from.Z)
        if delta.Magnitude<2 or delta.Magnitude>10 then return nil end
        local hit=workspace:Raycast(Vector3.new(x,from.Y+1,z),Vector3.new(0,-(dropLimit+1),0),params)
        if not hit or hit.Normal.Y<.8 or decorative_surface(hit.Instance) then return nil end
        local to=hit.Position
        local fall=from.Y-to.Y
        if fall<2.5 or fall>dropLimit or to.Y+root_height<center.Y-3 then return nil end
        local side=Vector3.new(-delta.Z,0,delta.X).Unit
        if not route_cache.side_support(hit,side,params,1.3,1)
            or not route_cache.side_support(hit,delta.Unit,params,1.3,1) then return nil end
        local body=Vector3.new(2.5,3.8,2.5)
        local origin=from+Vector3.new(0,2.65,0)
        if workspace:Blockcast(CFrame.new(origin),body,delta,params)
            or workspace:Blockcast(CFrame.new(origin+delta),body,Vector3.new(0,-fall,0),params) then return nil end
        -- Reject gaps: the path must go from the upper shelf to the lower floor.
        for i=1,math.ceil(delta.Magnitude) do
            local p=from+delta*(i/math.ceil(delta.Magnitude))
            local floor=workspace:Raycast(p+Vector3.new(0,1,0),Vector3.new(0,-fall-2,0),params)
            if not floor or floor.Normal.Y<.5 or decorative_surface(floor.Instance) then return nil end
        end
        return to
    end
    local function clear_edge(from,to)
        local delta=to-from
        local horizontal=Vector2.new(delta.X,delta.Z).Magnitude
        if delta.Magnitude<.1 then return true end
        local count=math.max(1,math.ceil(horizontal/2))
        local previous=from
        for i=1,count do
            local expected=from:Lerp(to,i/count)
            local ground=i==count and to or floor_at(expected.X,expected.Z,expected.Y)
            if not ground or math.abs(ground.Y-expected.Y)>1.8 then return false end
            local step=ground-previous
            local distance=Vector2.new(step.X,step.Z).Magnitude
            if math.abs(step.Y)>distance*max_slope+.45 then return false end
            -- Follow the ramp in small sweeps; allow clearance at its toes.
            if workspace:Blockcast(CFrame.new(previous+Vector3.new(0,3.5,0)),
                Vector3.new(2.6,2.6,2.6),step,params) then return false end
            previous=ground
        end
        return true
    end
    if inside(root.Position) then return true,"Already inside field" end
    local started=os.clock()
    local blocked_edges={}
    local directions={{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}
    local origin=start_hit.Position
    local frontier_visited={}
    local function world_key(p)
        return math.floor(p.X/2+.5)..":"..math.floor(p.Z/2+.5)..":"..math.floor(p.Y/2+.5)
    end
    local function heap_push(heap,node)
        local i=#heap+1
        while i>1 do
            local parent=math.floor(i/2)
            if heap[parent].f<=node.f then break end
            heap[i]=heap[parent]
            i=parent
        end
        heap[i]=node
    end
    local function heap_pop(heap)
        local first=heap[1]
        local last=table.remove(heap)
        if #heap==0 then return first end
        local i=1
        while i*2<=#heap do
            local child=i*2
            if child+1<=#heap and heap[child+1].f<heap[child].f then child+=1 end
            if heap[child].f>=last.f then break end
            heap[i]=heap[child]
            i=child
        end
        heap[i]=last
        return first
    end
    local function key(x,z,y)
        return x..":"..z..":"..math.floor(y+.5)
    end
    local function heuristic(p)
        local q=cf:PointToObjectSpace(p)
        local dx=math.max(0,math.abs(q.X)-math.max(2,size.X*.42))
        local dz=math.max(0,math.abs(q.Z)-math.max(2,size.Z*.42))
        return math.sqrt(dx*dx+dz*dz)+1.7*math.max(0,math.abs(q.Y)-height_limit)
    end
    -- Index sampled entrances once. Search can leave the grid to climb a
    -- narrow ramp, then rejoin it at the upper landing.
    local entrances
    local function index_ramps()
        entrances={}
        navigation_status="Locating ramps"
        local ramps=route_cache.discover_ramps(humanoid,root,current)
        for id,ramp in ipairs(ramps) do
            if ramp.high.Y<=center.Y+5 then
                local x,z=math.floor(ramp.low.X/12),math.floor(ramp.low.Z/12)
                for i=x-1,x+1 do
                    for j=z-1,z+1 do
                        local k=i..":"..j
                        entrances[k]=entrances[k] or {}
                        table.insert(entrances[k],{id="ramp:"..id,ramp=ramp})
                    end
                end
            end
        end
        session.diagnostics.record("navigation","ramp_scan",{count=#ramps,generation=current})
    end
    local function plan(start_floor,resolution,node_limit,seconds)
        spacing=resolution
        floor_cache={}
        origin=start_floor
        local ix,iz=0,0
        local start_key=key(ix,iz,start_floor.Y)
        local first={x=ix,z=iz,p=start_floor,g=0,f=heuristic(start_floor),id=start_key}
        local open={first}
        local best={[start_key]=first}
        local closed={}
        local expanded=0
        local goal,frontier,landing
        local function expand_ramps(node)
            local bucket=entrances[math.floor(node.p.X/12)..":"..math.floor(node.p.Z/12)]
            if not bucket then return end
            for _,link in ipairs(bucket) do
                local ramp=link.ramp
                if closed[link.id] or not ramp.part.Parent or (node.p-ramp.low).Magnitude>11
                    or ramp.high.Y-node.p.Y<2 then continue end
                local prev=node
                -- Approach along the slope axis, starting on the flat apron.
                -- A diagonal directly to the inset sample can clip the edge.
                local axis=ramp.high-ramp.low
                local along=Vector3.new(axis.X,0,axis.Z).Unit
                local samples=table.clone(ramp.points)
                local inset=math.clamp(Vector2.new(axis.X,axis.Z).Magnitude*.07+1,1,6)
                local entry=ramp.low-along*inset
                local exit=ramp.high+along*inset
                local apron=floor_at(entry.X,entry.Z,ramp.low.Y)
                local top=floor_at(exit.X,exit.Z,ramp.high.Y)
                if apron and clear_edge(apron,ramp.low) then table.insert(samples,1,apron) end
                if top and clear_edge(ramp.high,top) then table.insert(samples,top) end
                for _,sample in ipairs(samples) do
                    local edge=world_key(prev.p)..">"..world_key(sample)
                    if blocked_edges[edge] or not clear_edge(prev.p,sample) then prev=nil;break end
                    prev={p=sample,parent=prev,edge=edge,ramp=link.id,g=prev.g+(prev.p-sample).Magnitude}
                end
                if prev and (not best[link.id] or best[link.id].g>prev.g) then
                    prev.id=link.id
                    prev.x=math.round((prev.p.X-origin.X)/spacing)
                    prev.z=math.round((prev.p.Z-origin.Z)/spacing)
                    prev.f=prev.g+1.45*heuristic(prev.p)
                    best[link.id]=prev
                    heap_push(open,prev)
                    if prev.p.Y>start_floor.Y+2 and not frontier_visited[world_key(prev.p)]
                        and (not landing or prev.f<landing.f) then landing=prev end
                end
            end
        end
        local frontier_score=math.huge
        local start_score=heuristic(start_floor)
        local limit_x=math.abs(center.X-origin.X)+math.max(145,size.X/2+40)
        local limit_z=math.abs(center.Z-origin.Z)+math.max(145,size.Z/2+40)
        local slice=os.clock()
        local deadline=math.min(slice+seconds,started+budget)
        while #open>0 and expanded<node_limit and os.clock()<deadline do
            if not navigation_active(current,humanoid) then floor_cache=nil;return nil,"Cancelled" end
            local node=heap_pop(open)
            if best[node.id]==node and not closed[node.id] then
                closed[node.id]=true
                expanded+=1
                if inside(node.p+Vector3.new(0,root_height,0)) then goal=node;break end
                -- A fixed center rarely coincides with a grid cell.
                if zone and (node.p-center).Magnitude<=14 then
                    local dest=floor_at(center.X,center.Z,center.Y-root_height)
                    if dest and inside(dest+Vector3.new(0,root_height,0)) then
                        local edge=world_key(node.p)..">"..world_key(dest)
                        if not blocked_edges[edge] and clear_edge(node.p,dest) then
                            goal={p=dest,parent=node,edge=edge}
                            break
                        end
                    end
                end
                if entrances then expand_ramps(node) end
                local h=heuristic(node.p)
                if node.parent and node.g>20 and h<start_score-12 and h<frontier_score and not frontier_visited[world_key(node.p)] then
                    frontier=node
                    frontier_score=h
                end
                for _,direction in ipairs(directions) do
                    local nx,nz=node.x+direction[1],node.z+direction[2]
                    local x,z=origin.X+nx*spacing,origin.Z+nz*spacing
                    if math.abs(x-origin.X)<=limit_x and math.abs(z-origin.Z)<=limit_z then
                        local floor=floor_at(x,z,node.p.Y)
                        local drop=false
                        if not floor or not clear_edge(node.p,floor) then
                            floor=drop_floor(node.p,x,z)
                            drop=floor~=nil
                        end
                        if floor then
                            local id=key(nx,nz,floor.Y)
                            local cost=node.g+(floor-node.p).Magnitude+(drop and 2 or 0)
                            local edge=world_key(node.p)..">"..world_key(floor)
                            if not closed[id] and (not best[id] or cost<best[id].g)
                                and not blocked_edges[edge] then
                                local next_node={x=nx,z=nz,p=floor,g=cost,f=cost+(zone and 1.45 or 1)*heuristic(floor),id=id,parent=node,edge=edge,drop=drop}
                                best[id]=next_node
                                heap_push(open,next_node)
                            end
                        end
                    end
                end
                if os.clock()-slice>=.004 then
                    if preview and not preview.active then floor_cache=nil;return nil,"Cancelled" end
                    if not preview then
                        navigation_status="Mapping terrain ("..spacing.." stud grid)"
                        navigation_detail=expanded.."/"..node_limit.." nodes | "..#open.." open"
                    end
                    task.wait()
                    slice=os.clock()
                end
            end
        end
        floor_cache=nil
        local complete=goal~=nil
        -- A reachable upper landing beats a same-level dead end.
        if not goal then goal=landing or frontier end
        if not goal then return nil,"No connected terrain route ("..expanded.." nodes, "..spacing.." stud grid)" end
        local route={}
        if not complete then frontier_visited[world_key(goal.p)]=true end
        while goal.parent do
            route[#route+1]=goal
            goal=goal.parent
        end
        for i=1,math.floor(#route/2) do
            local j=#route-i+1
            route[i],route[j]=route[j],route[i]
        end
        route.landing=not complete and landing~=nil
        route.resolution=resolution
        return route,complete and "Complete terrain route" or "Partial route; exploring automatically",complete
    end
    local last_reason="No connected route"
    local function remember(route)
        if dropShortcut=="ledgeExit" then return true,"Ledge shortcut landed" end
        if zone and route.complete and humanoid.FloorMaterial~=Enum.Material.Air then
            route_cache.trails[zone]={route=route,group=root.CollisionGroup,jump=settings.drop_routes}
        end
        return true,"Field reached by clear detour"
    end
    for attempt=1,(localLeg and 1 or 4) do
        if not navigation_active(current,humanoid) or os.clock()-started>budget then break end
        local floor=workspace:Raycast(root.Position+Vector3.new(0,1,0),Vector3.new(0,-10,0),params)
        if not floor then return false,"Floor unavailable" end
        local far=(root.Position-center).Magnitude>140
        local passes
        if budget<=12 then
            passes=far and {{8,1100,2.5},{4,1800,3.5}} or {{5,900,2},{3.5,1500,3}}
        else
            passes=far and {{8,2200,4.5},{4,6500,12}} or {{5,1600,3.5},{3.5,4800,9}}
        end
        -- Trace the field exit independently of the terrain grid. Try progressively
        -- farther landing points when the first sample is right on the lip.
        if dropShortcut=="rose" or dropShortcut=="ledgeExit" then
            local pos=floor.Position
            local direct={resolution=4}
            local dropped=false
            for i=1,80 do
                local offset=Vector3.new(center.X-pos.X,0,center.Z-pos.Z)
                if offset.Magnitude<.1 then break end
                local point=pos+offset.Unit*math.min(4,offset.Magnitude)
                local nextFloor=floor_at(point.X,point.Z,pos.Y)
                local drop=false
                if not nextFloor or not clear_edge(pos,nextFloor) then
                    nextFloor=nil
                    for distance=4,9 do
                        local candidate=pos+offset.Unit*math.min(distance,offset.Magnitude)
                        nextFloor=drop_floor(pos,candidate.X,candidate.Z)
                        if nextFloor then break end
                    end
                    if not nextFloor then return false,"Field crossing blocked" end
                    drop=true
                    dropped=true
                end
                table.insert(direct,{p=nextFloor,drop=drop,edge=world_key(pos)..">"..world_key(nextFloor)})
                pos=nextFloor
                -- For direct exits the landing ends this leg. Plan the rest from there.
                if drop and dropShortcut=="ledgeExit" then
                    center=pos+Vector3.new(0,root_height,0)
                    break
                end
            end
            if not dropped or not inside(pos+Vector3.new(0,root_height,0)) then return false,"No direct landing" end
            direct.complete=true
            samples=direct
        end
        local route,partial=samples,nil
        if samples then last_reason="Sampled ramp" end
        local saved=not samples and zone and route_cache.trails[zone]
        if saved and attempt==1 and saved.group==root.CollisionGroup and saved.jump==settings.drop_routes then
            for i=#saved.route,1,-1 do
                local node=saved.route[i]
                if not node.drop and (node.p-floor.Position).Magnitude<=14 and clear_edge(floor.Position,node.p) then
                    route={resolution=saved.route.resolution}
                    for j=i,#saved.route do table.insert(route,saved.route[j]) end
                    route_cache.stats.hits+=1
                    last_reason="Reusing verified terrain route"
                    break
                end
            end
        end
        if reuseOnly and not route then return false,"No safe route entry" end
        if localLeg then
            passes=dropShortcut and {{6,450,1.8},{4.5,550,1.4}} or {{6,450,1.8},{3.5,550,1.4}}
        elseif zone then
            passes=far and {{7,3600,6},{4,6500,10}} or {{5,1800,3},{3,3600,6}}
        end
        for _,pass in ipairs(passes) do
            if route then break end
            if zone then route_cache.stats.plans+=1 end
            if not navigation_active(current,humanoid) or os.clock()-started>budget then break end
            if zone and not localLeg and not entrances and center.Y-root.Position.Y>5 then index_ramps() end
            local candidate,reason,complete=plan(floor.Position,pass[1],pass[2],pass[3])
            last_reason=reason
            if candidate and #candidate>0 then
                if complete then route=candidate;route.complete=true;break end
                if not partial or (candidate.landing and not partial.landing)
                    or (candidate.landing==partial.landing and heuristic(candidate[#candidate].p)<heuristic(partial[#partial].p)) then
                    partial=candidate
                end
                if not zone and heuristic(floor.Position)-heuristic(candidate[#candidate].p)>=28 then break end
            end
        end
        -- Preview never issues movement or publishes a partially explored route.
        if preview then
            if preview.active and route and route.complete and navigation_active(current,humanoid) then
                preview.route=route
            end
            return false,"Preview complete"
        end
        if not localLeg then route=route or partial end
        if zone then
            local rampSteps=0
            for _,step in ipairs(route or {}) do if step.ramp then rampSteps+=1 end end
            session.diagnostics.record("navigation","terrain_plan",{attempt=attempt,reason=last_reason,ramp_steps=rampSteps,
                nodes=route and #route or 0,origin=session.diagnostics.vec(root.Position),target=session.diagnostics.vec(center)})
        end
        if not route then return false,last_reason end
        if maxCost then
            local cost,prev=0,floor.Position
            for _,step in ipairs(route) do
                cost+=(step.p-prev).Magnitude+(step.drop and 2 or 0)
                prev=step.p
            end
            if cost>=maxCost then return false,"Native route is shorter" end
        end
        spacing=route.resolution or spacing
        local failed=false
        local index=1
        while index<=#route do
            local node=route[index]
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            -- Planning time is bounded separately. A moving character can
            -- finish a local leg under the overall navigation deadline.
            if not localLeg and os.clock()-started>budget then return false,"Detour timed out" end
            local actual_floor=workspace:Raycast(root.Position+Vector3.new(0,1,0),Vector3.new(0,-10,0),params)
            local landing=node.drop and actual_floor and drop_floor(actual_floor.Position,node.p.X,node.p.Z)
            local clear=actual_floor and ((landing and (landing-node.p).Magnitude<.75) or
                (not node.drop and clear_edge(actual_floor.Position,node.p)))
            if not clear then
                blocked_edges[node.edge]=true
                failed=true
                break
            end
            -- Combine walking waypoints only if live floor and clearance
            -- checks pass. Preserve jump edges and their immediate landings.
            local next_index=index
            local edge=node.edge
            if not node.drop and (index==1 or not route[index-1].drop) then
                local last=index
                local reach=node.ramp and math.clamp(humanoid.WalkSpeed*4.5,36,112) or 18
                for j=index+1,math.min(#route,index+(node.ramp and 32 or 4)) do
                    if route[j].drop or route[j].ramp~=node.ramp or (route[j].p-actual_floor.Position).Magnitude>reach then break end
                    last=j
                end
                for j=last,index+1,-1 do
                    local shortcut=world_key(actual_floor.Position)..">"..world_key(route[j].p)
                    -- A clear centerline can still cut across a ramp edge.
                    -- Reject only this shortcut and keep the original leg available.
                    if not blocked_edges[shortcut] and clear_edge(actual_floor.Position,route[j].p)
                        and route_cache.walk_corridor(humanoid,root.Position,route[j].p+Vector3.new(0,root_height,0),params,root_height,reach,false,node.ramp~=nil) then
                        next_index=j;node=route[j];edge=shortcut;break
                    end
                end
            end
            navigation_status=(node.drop and "Dropping to ledge " or node.ramp and "Following ramp " or "Following detour ")..next_index.."/"..#route
            local target=node.p+Vector3.new(0,root_height,0)
            if node.drop then
                if humanoid.FloorMaterial==Enum.Material.Air then failed=true;break end
                session.diagnostics.record("navigation","ledge",{drop=node.drop==true,goal=session.diagnostics.vec(target)})
            end
            local timeout=math.clamp((root.Position-target).Magnitude/math.max(humanoid.WalkSpeed,1)+3,4,8)
            local supported=node.drop or next_index~=index or route_cache.walk_corridor(humanoid,root.Position,target,params,root_height,20,false,zone~=nil)
            local radius=node.drop and 2.2 or 1.25
            if transition and next_index==#route and not node.drop then
                radius=1.95
            elseif node.ramp and next_index<#route and route[next_index+1].ramp==node.ramp then
                radius=math.clamp(humanoid.WalkSpeed*.18,2.4,4.5)
            elseif zone and (next_index==#route or (route[next_index+1] and route[next_index+1].drop)) then
                radius=1
            end
            local tolerance=node.drop and 2.8 or 2
            if node.ramp and radius>2 then tolerance=math.max(tolerance,radius*.85) end
            if not supported or not walk_segment(humanoid,root,target,current,timeout,nil,tolerance,radius,not node.drop) then
                if zone then
                    last_reason=supported and "Movement stalled" or "Unsupported terrain"
                    session.diagnostics.record("navigation","terrain_retry",{reason=last_reason,position=session.diagnostics.vec(root.Position),goal=session.diagnostics.vec(target)})
                end
                blocked_edges[edge]=true
                failed=true
                break
            end
            if node.drop and zone then
                local untilGround=os.clock()+1.5
                while navigation_active(current,humanoid) and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<untilGround do
                    task.wait(.03)
                end
                if not navigation_active(current,humanoid) then return false,"Cancelled" end
                if humanoid.FloorMaterial==Enum.Material.Air or not at_position(root,target,3) then
                    blocked_edges[edge]=true
                    failed=true
                    break
                end
            end
            if inside(root.Position) then return remember(route) end
            index=next_index+1
        end
        if not failed and inside(root.Position) then return remember(route) end
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        humanoid:MoveTo(root.Position)
        if zone then
            route_cache.stats.replans+=1
            if failed then route_cache.trails[zone]=nil end
        end
        navigation_status="Detour blocked; replanning"
    end
    return false,last_reason
end

-- Red Cannon assistance uses the game's normal mobile interaction.
-- No remote is guessed and the server's unlock requirements remain in force.
local cannon_fields={["Mountain Top Field"]=true,["Coconut Field"]=true,["Pepper Patch"]=true}
local function find_red_cannon()
    local toys=workspace:FindFirstChild("Toys")
    local exact=toys and toys:FindFirstChild("Red Cannon")
    if exact and (exact:IsA("Model") or exact:IsA("BasePart")) then return exact end
    for _,object in ipairs(workspace:GetDescendants()) do
        if normalize_name(object.Name)=="redcannon" and (object:IsA("Model") or object:IsA("BasePart")) then
            return object
        end
    end
end
local function use_red_cannon(humanoid,root,field_cf,current)
    local function active()
        return navigation_active(current,humanoid) and root.Parent==humanoid.Parent
    end
    local function result(ok,reason)
        session.diagnostics.record("cannon","result",{ok=ok,reason=reason,position=session.diagnostics.vec(root.Position)})
        return ok,reason
    end
    local cannon=find_red_cannon()
    if not cannon then return result(false,"Red Cannon not found") end
    if field_cf and field_cf.Position.Y-root.Position.Y<12 then return result(false,"Already near field elevation") end
    local prompt,pad
    for _,item in ipairs(cannon:GetDescendants()) do
        if item:IsA("ProximityPrompt") and item.Enabled and not prompt then prompt=item end
        if item:IsA("BasePart") then
            local n=normalize_name(item.Name)
            if n=="platform" then pad=item elseif not pad and (n=="pad" or n=="activationpad") then pad=item end
        end
    end
    local function anchor()
        local parent=prompt and prompt.Parent
        if parent and parent:IsA("Attachment") then return parent.WorldPosition end
        if parent and parent:IsA("BasePart") then return parent.Position end
        if pad and pad.Parent then return pad.Position+Vector3.new(0,pad.Size.Y/2,0) end
        return zone_bounds(cannon).Position
    end
    if not prompt and not pad then return result(false,"No Red Cannon prompt or platform found") end
    local standing
    if pad and not prompt then
        local marker=anchor()
        local ground=ground_params(humanoid.Parent,root)
        ground.FilterDescendantsInstances={humanoid.Parent,cannon}
        local hit=workspace:Raycast(marker+Vector3.new(0,1,0),Vector3.new(0,-23,0),ground)
        if hit and hit.Normal.Y>=.5 and not decorative_surface(hit.Instance) then
            standing=hit.Position+Vector3.new(0,3,0)
        end
    end
    local function close()
        local d=root.Position-(standing or anchor())
        if prompt then return d.Magnitude<=prompt.MaxActivationDistance end
        return d.X*d.X+d.Z*d.Z<=9 and math.abs(d.Y)<=5
    end
    local params=ground_params(humanoid.Parent,root)
    local candidates={}
    local function candidate(goal)
        local d=goal-(standing or anchor())
        if prompt then
            if d.Magnitude>prompt.MaxActivationDistance then return end
        elseif d.X*d.X+d.Z*d.Z>9 or math.abs(d.Y)>5 then return end
        for _,other in ipairs(candidates) do
            if (other-goal).Magnitude<1 then return end
        end
        table.insert(candidates,goal)
    end
    local function add(p)
        local hit=workspace:Raycast(p+Vector3.new(0,4,0),Vector3.new(0,-14,0),params)
        if not hit or hit.Normal.Y<.5 or decorative_surface(hit.Instance) then return end
        candidate(hit.Position+Vector3.new(0,3,0))
    end
    if pad then
        local top=pad.Position+Vector3.new(0,pad.Size.Y/2,0)
        if standing then candidate(standing) else add(top) end
        -- Activation pads may be non-collidable. Keep the measured location
        -- as a planning target even when the center ray misses.
        if not standing then candidate(top+Vector3.new(0,3,0)) end
        for i=0,7 do
            local a=i*math.pi/4
            add(top+Vector3.new(math.cos(a)*2.5,0,math.sin(a)*2.5))
        end
    end
    if prompt then
        local r=math.min(5,prompt.MaxActivationDistance*.6)
        for i=0,7 do
            local a=i*math.pi/4
            add(anchor()+Vector3.new(math.cos(a)*r,0,math.sin(a)*r))
        end
        add(anchor())
        if #candidates==0 then candidate(anchor()) end
    end
    table.sort(candidates,function(a,b) return (a-root.Position).Magnitude<(b-root.Position).Magnitude end)
    session.diagnostics.record("cannon","approach",{prompt=prompt~=nil,pad=pad~=nil,goals=#candidates,position=session.diagnostics.vec(anchor())})
    local graphTried=false
    for i=1,math.min(3,#candidates) do
        if not active() or close() then break end
        navigation_status="Walking to Red Cannon"
        local p=candidates[i]
        route_cache.stats.plans+=1
        local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=false,WaypointSpacing=4})
        local ok=session.diagnostics.compute(path,root.Position,p,"cannon")
        if ok and path.Status==Enum.PathStatus.Success and active() then
            if pad and not prompt then
                local points=path:GetWaypoints()
                local last=points[#points]
                local floor=last and route_cache.waypoint_floor(last.Position,params)
                if floor and not decorative_surface(floor.Instance) then
                    local d=floor.Position-anchor()
                    if d.X*d.X+d.Z*d.Z<=9 and d.Y>=-22 and d.Y<=2 then
                        p=floor.Position+Vector3.new(0,3,0)
                        standing=p
                    end
                end
            end
            session.diagnostics.record("cannon","walk_target",{goal=session.diagnostics.vec(p)})
            follow_field_path(path,humanoid,root,p,current,nil,close)
        end
        path:Destroy()
        if active() and not close() and not graphTried and math.abs(root.Position.Y-p.Y)>7 then
            graphTried=true
            route_cache.cannon_graph(humanoid,root,cannon,p,current,params,active)
        end
        if active() and not close() then
            local _,why=approach_field(humanoid,root,CFrame.new(p),Vector3.new(4,1,4),current,20,cannon,i>1)
            session.diagnostics.record("cannon","walk",{goal=session.diagnostics.vec(p),reason=why,position=session.diagnostics.vec(root.Position)})
        end
    end
    if not active() then return result(false,"Cancelled") end
    if not close() then return result(false,"Cannot reach Red Cannon activation point") end
    humanoid:MoveTo(root.Position)
    local origin=root.Position
    local function airborne()
        return root.Position.Y-origin.Y>10 and humanoid.FloorMaterial==Enum.Material.Air
    end
    local held=false
    if prompt and prompt.Parent and prompt.Enabled then
        navigation_status="Using Red Cannon prompt"
        held=pcall(function() prompt:InputHoldBegin() end)
        if held then
            local untilTime=os.clock()+prompt.HoldDuration+.1
            while active() and not airborne() and os.clock()<untilTime do task.wait(.05) end
            pcall(function() prompt:InputHoldEnd() end)
        end
    end
    if not active() then return result(false,"Cancelled") end
    local firstButton
    local insetX,insetY=0,0
    pcall(function()
        local inset=game:GetService("GuiService"):GetGuiInset()
        insetX,insetY=inset.X,inset.Y
    end)
    local function tap_visible_button(mouse)
        local chosen
        for _,label in ipairs(pg:GetDescendants()) do
            if not (label:IsA("TextButton") or label:IsA("TextLabel")) or label:IsDescendantOf(gui) then continue end
            local text=normalize_name(label.ContentText or label.Text):gsub("^tap","")
            if text~="useredcannon" and text~="usetheredcannon" and text~="fireredcannon" and text~="firetheredcannon"
                and text~="launchredcannon" and text~="activateredcannon" and text~="redcannon" then continue end
            local button=label:IsA("TextButton") and label or label:FindFirstAncestorWhichIsA("GuiButton")
            -- Mobile can render the action caption beside a separate Tap control.
            if not button and text=="firetheredcannon" and label.Parent~=pg then
                for _,item in ipairs(label.Parent:GetChildren()) do
                    if item:IsA("TextButton") and item.Visible and item.Active and item.Interactable
                        and normalize_name(item.ContentText or item.Text)=="tap" then
                        if button then return false,"ambiguous" end
                        button=item
                    end
                end
            end
            if not button or not button.Active or not button.Interactable then continue end
            local node=label
            while node and node~=pg do
                if (node:IsA("GuiObject") and not node.Visible) or (node:IsA("ScreenGui") and not node.Enabled) then break end
                node=node.Parent
            end
            if node~=pg or button.AbsoluteSize.X<8 or button.AbsoluteSize.Y<8 then continue end
            if chosen and chosen~=button then return false,"ambiguous" end
            chosen=button
        end
        if not chosen then return false,"no visible button" end
        -- Test the exposed portion of the actual control, including the
        -- upper strip when a menu overlaps the bottom of the banner.
        local function exposed(x,y)
            for _,hit in ipairs(pg:GetGuiObjectsAtPosition(x,y)) do
                if hit==chosen then return true end
                if hit:IsA("GuiButton") or hit:IsA("TextBox") then return false end
                if hit:IsDescendantOf(chosen) then return true end
                if hit.Active or hit.BackgroundTransparency~=1 then return false end
                if hit:IsA("ImageLabel") and hit.ImageTransparency~=1 then return false end
                if hit:IsA("TextLabel") and hit.Text~="" and hit.TextTransparency~=1 then return false end
            end
            return false
        end
        local corner,size=chosen.AbsolutePosition,chosen.AbsoluteSize
        local pos
        for _,fy in ipairs(mouse and {.25,.5,.75} or {.5,.22,.78}) do
            for _,fx in ipairs({.5,.22,.78}) do
                local x,y=math.floor(corner.X+size.X*fx),math.floor(corner.Y+size.Y*fy)
                if exposed(x,y) then pos={X=x,Y=y};break end
            end
            if pos then break end
        end
        if not pos then return false,"covered" end
        if not active() or not close() or airborne() then return false,"left platform" end
        local vim=game:GetService("VirtualInputManager")
        if mouse and chosen~=firstButton then return false,"button changed" end
        firstButton=chosen
        -- Hit testing uses GUI coordinates. The input service uses viewport pixels.
        local x,y=pos.X+insetX,pos.Y+insetY
        local activated,received=false,false
        local inputConnection=chosen.InputBegan and chosen.InputBegan:Connect(function(input)
            if input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1 then
                received=true
            end
        end)
        local connection=chosen.Activated:Connect(function() activated=true end)
        local sent,err=pcall(function()
            if mouse then
                vim:SendMouseButtonEvent(x,y,0,true,game,0)
                task.wait(.08)
                vim:SendMouseButtonEvent(x,y,0,false,game,0)
            else
                vim:SendTouchEvent(3,Enum.UserInputState.Begin.Value,x,y)
                task.wait(.12)
                vim:SendTouchEvent(3,Enum.UserInputState.End.Value,x,y)
            end
        end)
        local untilTime=os.clock()+.8
        while active() and not activated and not airborne() and os.clock()<untilTime do task.wait(.05) end
        connection:Disconnect()
        if inputConnection then inputConnection:Disconnect() end
        session.diagnostics.record("cannon","input_result",{method=mouse and "mouse" or "touch",
            sent=sent,received=received,activated=activated,x=x,y=y,insetY=insetY,guiY=pos.Y,error=not sent and tostring(err):sub(1,120) or nil})
        if activated or airborne() then return true,"button activated" end
        if not mouse and active() and close() and humanoid.FloorMaterial~=Enum.Material.Air then
            return tap_visible_button(true)
        end
        return true,received and "input received without activation" or sent and "input missed button" or "input unavailable"
    end
    local scanAt=os.clock()+(held and 1 or 0)
    local deadline=scanAt+3
    local detail="no visible button"
    navigation_status="Checking Red Cannon activation"
    while active() and not airborne() and os.clock()<deadline do
        if os.clock()>=scanAt then
            if session.gameUI then session.gameUI(1) end
            local ok,tapped,reason=pcall(tap_visible_button)
            if session.gameUI then session.gameUI(-1) end
            detail=ok and reason or "touch unavailable"
            if not ok or tapped then
                scanAt=math.huge
                deadline=os.clock()+3
                if ok then
                    navigation_status="Checking Red Cannon launch"
                    session.diagnostics.record("cannon","button_tap",{result=detail})
                end
            else
                scanAt=os.clock()+.25
            end
        end
        task.wait(.05)
    end
    if not active() then return result(false,"Cancelled") end
    if not airborne() then
        session.diagnostics.record("cannon","activation_failed",{reason=detail})
        return result(false,"No launch detected ("..detail..")")
    end
    session.diagnostics.record("cannon","launched",{position=session.diagnostics.vec(root.Position)})
    navigation_status="Red Cannon flight"
    navigation_detail="Waiting for landing"
    local groundSince
    deadline=os.clock()+22
    while active() and os.clock()<deadline do
        if humanoid.FloorMaterial~=Enum.Material.Air and math.abs(root.AssemblyLinearVelocity.Y)<8 then
            groundSince=groundSince or os.clock()
            if os.clock()-groundSince>.5 then return result(true,"Red Cannon landing confirmed") end
        else groundSince=nil end
        task.wait(.1)
    end
    return result(false,"Red Cannon landing not confirmed")
end

-- Multi-stage navigation: resolve live zone geometry and gate approaches.
-- Never alter gate properties, unlocks, collisions, or character physics.
local function stage_checkpoints(target,character,root)
    local checkpoints,seen={},{}
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={character}
    params.RespectCanCollide=true
    params.CollisionGroup=root.CollisionGroup
    local function add(name,p)
        local key=math.floor(p.X/5+.5)..":"..math.floor(p.Y/4+.5)..":"..math.floor(p.Z/5+.5)
        if seen[key] then return end
        seen[key]=true
        table.insert(checkpoints,{name=name,p=p,key=key})
    end
    local function sample(name,p,height)
        local hit=workspace:Raycast(p+Vector3.new(0,height,0),Vector3.new(0,-(height+18),0),params)
        if hit and not decorative_surface(hit.Instance) and hit.Normal.Y>=.55 then
            add(name,hit.Position+Vector3.new(0,2.5,0))
        end
    end
    local zones=workspace:FindFirstChild("FlowerZones")
    if zones then
        for _,zone in ipairs(zones:GetChildren()) do
            if zone~=target and (zone:IsA("BasePart") or zone:IsA("Model")) then
                local cf,size=zone_bounds(zone)
                sample(zone.Name,cf.Position,math.max(6,size.Y/2+3))
                for _,v in ipairs({Vector3.new(.35,0,0),Vector3.new(-.35,0,0),Vector3.new(0,0,.35),Vector3.new(0,0,-.35)}) do
                    sample(zone.Name.." entrance",cf:PointToWorldSpace(Vector3.new(v.X*size.X,0,v.Z*size.Z)),math.max(6,size.Y/2+3))
                end
            end
        end
    end
    -- Recognize named gate containers, sampling BOTH approach sides rather
    -- than using the center of the barrier as the movement destination.
    -- Reuse only gate identities briefly. Approach geometry and floors are live.
    local gates=route_cache.gates
    if not gates or os.clock()>=route_cache.gateExpiry then
        gates={}
        for _,object in ipairs(workspace:GetDescendants()) do
            if object:IsA("Model") or object:IsA("BasePart") then
                local n=normalize_name(object.Name)
                if n:match("^%d+beegate$") or n:match("^beegate%d+$") or n:match("^gate%d+$") or n=="honeybeegate" then
                    gates[#gates+1]=object
                end
            end
        end
        route_cache.gates=gates
        route_cache.gateExpiry=os.clock()+15
    end
    for _,object in ipairs(gates) do
        if object.Parent and object:IsDescendantOf(workspace) then
            local cf,size=zone_bounds(object)
            if math.max(size.X,size.Z)<100 then
                local base=cf.Position-Vector3.new(0,size.Y/2,0)
                for _,v in ipairs({Vector3.new(1,0,0),Vector3.new(-1,0,0),Vector3.new(0,0,1),Vector3.new(0,0,-1)}) do
                    local extent=v.X~=0 and size.X/2 or size.Z/2
                    local d=cf:VectorToWorldSpace(v*(extent+5))
                    sample(object.Name.." approach",base+Vector3.new(d.X,0,d.Z),8)
                end
            end
        end
    end
    return checkpoints
end

local native_failures={generation=-1,entries={}}
-- Keep lateral escapes, opposite approaches and other floors available.
function route_cache.failed_approach(origin,point,current)
    if native_failures.generation~=current then return false end
    for _,area in ipairs(native_failures.areas or {}) do
        local d=point-area.center
        local from=origin-area.center
        if os.clock()<area.expires and math.abs(d.Y)<=4.5 and math.abs(from.Y)<=6
            and from.Magnitude<=55 and d.Magnitude<=30
            and from:Dot(area.direction)<2 and d:Dot(area.direction)>2 then return true end
    end
    return false
end

local function stage_native(humanoid,root,point,current,wide,abort)
    if not navigation_active(current,humanoid) or (abort and abort()) then return false end
    if at_position(root,point,4) then return true end
    if native_failures.generation~=current then
        native_failures={generation=current,entries={},areas={}}
    end
    local origin=root.Position
    local function key(p)
        return math.floor(p.X/3+.5)..":"..math.floor(p.Y/2+.5)..":"..math.floor(p.Z/3+.5)
    end
    if route_cache.failed_approach(origin,point,current) then return false end
    local cache_key=key(origin)..">"..key(point)..":"..tostring(settings.drop_routes)..":"..tostring(wide==true)
    local failed_at=native_failures.entries[cache_key]
    if failed_at and os.clock()-failed_at<12 then return false end
    route_cache.stats.plans+=1
    local path=PathfindingService:CreatePath({
        AgentRadius=2,AgentHeight=5,AgentCanJump=false,WaypointSpacing=wide and 6 or 4
    })
    local ok=session.diagnostics.compute(path,root.Position,point,"stage")
    if not navigation_active(current,humanoid) or (abort and abort()) then path:Destroy();return false end
    local reached=false
    if ok and path.Status==Enum.PathStatus.Success then
        local endpoint
        reached,endpoint=follow_field_path(path,humanoid,root,point,current,abort)
        if not reached and endpoint and native_failures.generation==current then
            native_failures.entries[cache_key]=os.clock()
            local d=point-endpoint
            local flat=Vector3.new(d.X,0,d.Z)
            if flat.Magnitude>2 and flat.Magnitude<=24 and math.abs(d.Y)<=4.5 then
                table.insert(native_failures.areas,{center=endpoint,direction=flat.Unit,expires=os.clock()+15})
            end
        end
    elseif ok and path.Status==Enum.PathStatus.NoPath and native_failures.generation==current then
        native_failures.entries[cache_key]=os.clock()
    end
    path:Destroy()
    return reached
end

local function navigate_stages(humanoid,root,target,points,cf,size,current)
    local checkpoints=stage_checkpoints(target,humanoid.Parent,root)
    local visited={}
    local final=cf.Position
    local deadline=math.min(os.clock()+45,(route_cache.deadline or math.huge)-15)
    local function distance(p)
        local d=p-final
        return Vector2.new(d.X,d.Z).Magnitude+math.abs(d.Y)*2
    end
    local function inside()
        local q=cf:PointToObjectSpace(root.Position)
        return math.abs(q.X)<=math.max(2,size.X*.46)
            and math.abs(q.Z)<=math.max(2,size.Z*.46)
            and math.abs(q.Y)<=math.max(7,size.Y/2+4)
    end
    local last_test=root.Position
    for stage=1,9 do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        if os.clock()>deadline then return false,"Stage time limit reached" end
        if inside() then return true,"Reached field through checkpoints" end
        -- The direct pass ran before staging. Retry after meaningful movement.
        local moved=root.Position-last_test
        local retry=moved.Magnitude>=35 or math.abs(moved.Y)>=5
        if retry then last_test=root.Position end
        for i=1,retry and math.min(#points,math.abs(root.Position.Y-cf.Position.Y)>12 and 1 or 3) or 0 do
            if not navigation_active(current,humanoid) or os.clock()>deadline then break end
            navigation_status="Stage "..stage..": testing field route"
            if stage_native(humanoid,root,points[i],current,false,function() return os.clock()>=deadline end) and inside() then
                return true,"Reached field through checkpoints"
            end
        end
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        local current_pos=root.Position
        local remaining=distance(current_pos)
        local ranked={}
        for _,cp in ipairs(checkpoints) do
            local delta=cp.p-current_pos
            local horizontal=Vector2.new(delta.X,delta.Z).Magnitude
            local progress=remaining-distance(cp.p)
            local vertical_gain=math.abs(current_pos.Y-final.Y)-math.abs(cp.p.Y-final.Y)
            if not visited[cp.key] and horizontal>=10 and horizontal<=185
                and math.abs(delta.Y)<=34 then
                -- Do not require immediate progress toward the destination:
                -- a ramp can start in the opposite direction.
                local score=horizontal*.65+math.abs(delta.Y)*1.5-math.clamp(progress,-70,70)*.85-math.clamp(vertical_gain,-20,20)*1.4
                table.insert(ranked,{cp=cp,score=score})
            end
        end
        -- Add short, grounded approach points around the current position.
        local params=RaycastParams.new()
        params.FilterType=Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances={humanoid.Parent}
        params.RespectCanCollide=true
        params.CollisionGroup=root.CollisionGroup
        for _,radius in ipairs({22,42}) do
            for i=0,7 do
                local angle=i*math.pi/4
                local p=current_pos+Vector3.new(math.cos(angle)*radius,0,math.sin(angle)*radius)
                local hit=workspace:Raycast(p+Vector3.new(0,5,0),Vector3.new(0,-13,0),params)
                if hit and not decorative_surface(hit.Instance) and hit.Normal.Y>=.55 then
                    local point=hit.Position+Vector3.new(0,2.5,0)
                    local key=math.floor(point.X/5+.5)..":"..math.floor(point.Y/4+.5)..":"..math.floor(point.Z/5+.5)
                    if not visited[key] then
                        local progress=remaining-distance(point)
                        table.insert(ranked,{cp={name="local approach",p=point,key=key},score=radius+12-math.clamp(progress,-70,70)*.8})
                    end
                end
            end
        end
        table.sort(ranked,function(a,b) return a.score<b.score end)
        local advanced=false
        local fallback={}
        for i=1,math.min(#ranked,5) do
            if not navigation_active(current,humanoid) or os.clock()>deadline then break end
            local cp=ranked[i].cp
            if route_cache.failed_approach(root.Position,cp.p,current) then continue end
            navigation_status="Stage "..stage..": "..cp.name
            navigation_detail="Testing checkpoint "..i.."/"..math.min(#ranked,5).." | "..math.floor((root.Position-cp.p).Magnitude).." studs"
            local before=root.Position
            if stage_native(humanoid,root,cp.p,current,false,function() return os.clock()>=deadline end) and at_position(root,cp.p,5) then
                visited[cp.key]=true
                advanced=true
                break
            end
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            humanoid:MoveTo(root.Position)
            visited[cp.key]=true
            if distance(before)-distance(root.Position)>12 then advanced=true;break end
            if not route_cache.failed_approach(root.Position,cp.p,current) and (root.Position-cp.p).Magnitude<=115 then table.insert(fallback,cp) end
        end
        if not advanced then
            for i=1,math.min(#fallback,2) do
                if not navigation_active(current,humanoid) or os.clock()>deadline then break end
                local cp=fallback[i]
                navigation_status="Stage "..stage..": local detour to "..cp.name
                local reached=approach_field(humanoid,root,CFrame.new(cp.p),Vector3.new(10,2,10),current,math.min(9,math.max(1,deadline-os.clock())))
                visited[cp.key]=true
                if reached and at_position(root,cp.p,6) then advanced=true;break end
                if not navigation_active(current,humanoid) then return false,"Cancelled" end
                humanoid:MoveTo(root.Position)
            end
        end
        if not advanced then
            return false,"No reachable intermediate checkpoint ("..#ranked.." nearby candidates, "..#checkpoints.." detected)"
        end
    end
    return inside(),"Checkpoint stage limit reached"
end

-- Discover walkable slopes of any color and named ramp geometry.
-- Use real raycast hits to trace an uphill centerline, not model pivots.
local ramp_cache={generation=-1}
function route_cache.discover_ramps(humanoid,root,current)
    local origin=root.Position
    if ramp_cache.origin and ramp_cache.character==humanoid.Parent and ramp_cache.group==root.CollisionGroup
        and os.clock()-(ramp_cache.time or 0)<15 and (origin-ramp_cache.origin).Magnitude<180 then return ramp_cache.ramps end
    local ramps={}
    local params=ground_params(humanoid.Parent,root)
    local slice=os.clock()
    for _,part in ipairs(workspace:GetDescendants()) do
        if os.clock()-slice>=.004 then
            task.wait()
            if not navigation_active(current,humanoid) then return ramps end
            slice=os.clock()
        end
        if part:IsA("BasePart") and part.CanCollide
            and math.max(part.Size.X,part.Size.Z)>=8 and (part.Position-origin).Magnitude<700 then
            local name=normalize_name(part.Name)
            local parent_name=part.Parent and normalize_name(part.Parent.Name) or ""
            local inclined=math.abs(part.CFrame.UpVector.Y)<.985 or part:IsA("WedgePart") or part:IsA("CornerWedgePart")
            if (name:find("ramp",1,true) or name:find("slope",1,true)
                or parent_name:find("ramp",1,true) or parent_name:find("slope",1,true) or inclined) and
                not decorative_surface(part) then
                -- Try both local horizontal axes, accepting only a continuous slope.
                for _,axis in ipairs({"X","Z"}) do
                    local length=axis=="X" and part.Size.X or part.Size.Z
                    if length>=8 then
                        local samples={}
                        local steps=math.clamp(math.ceil(length/3),4,28)
                        local height=math.min(45,part.Size.Y/2+10)
                        local function probe(fraction)
                            local along=(fraction-.5)*length*.88
                            local local_point=axis=="X" and Vector3.new(along,0,0) or Vector3.new(0,0,along)
                            local p=part.CFrame:PointToWorldSpace(local_point)
                            local hit=workspace:Raycast(p+Vector3.new(0,height,0),Vector3.new(0,-height*2,0),params)
                            if hit and hit.Instance==part and hit.Normal.Y>=.5 then return hit.Position end
                        end
                        local first,last=probe(0),probe(1)
                        if first and last and math.abs(last.Y-first.Y)>=2.5 then
                            samples[1]=first
                            for i=1,steps-1 do
                                local p=probe(i/steps)
                                if not p then samples={};break end
                                samples[#samples+1]=p
                            end
                            if #samples>0 then samples[#samples+1]=last end
                        end
                        if #samples>=5 then
                            local rise=samples[#samples].Y-samples[1].Y
                            if math.abs(rise)>=2.5 then
                                if rise<0 then
                                    local reversed={}
                                    for i=#samples,1,-1 do table.insert(reversed,samples[i]) end
                                    samples=reversed
                                end
                                local valid=true
                                for i=2,#samples do
                                    local d=samples[i]-samples[i-1]
                                    local flat=Vector2.new(d.X,d.Z).Magnitude
                                    if d.Y<-.5 or d.Y>flat*1.2+.4 then valid=false;break end
                                end
                                if valid then
                                    table.insert(ramps,{part=part,points=samples,low=samples[1],high=samples[#samples]})
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if navigation_active(current,humanoid) then
        ramp_cache={generation=current,origin=origin,ramps=ramps,character=humanoid.Parent,group=root.CollisionGroup,time=os.clock()}
    end
    return ramps
end

local function climb_ramps(humanoid,root,cf,current,bidirectional,visited)
    local ramps=route_cache.discover_ramps(humanoid,root,current)
    local used=visited or {}
    local params=ground_params(humanoid.Parent,root)
    local floor=workspace:Raycast(root.Position,Vector3.new(0,-9,0),params)
    local root_height=floor and math.clamp(root.Position.Y-floor.Position.Y,2,4.5) or 3
    local climbed=0
    for _=1,5 do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        if not bidirectional and root.Position.Y>=cf.Position.Y-7 then return climbed>0,"Reached target elevation" end
        local candidates={}
        local live_floor=workspace:Raycast(root.Position,Vector3.new(0,-(root_height+2),0),params)
        for _,ramp in ipairs(ramps) do
            if ramp.part.Parent and ramp.part.CanCollide and not used[ramp.part] then
                local function consider(entry,exit,reverse)
                    local start=entry+Vector3.new(0,root_height,0)
                    local finish=exit+Vector3.new(0,root_height,0)
                    local d=start-root.Position
                    local elevation_gain=math.abs(root.Position.Y-cf.Position.Y)-math.abs(finish.Y-cf.Position.Y)
                    local distance_gain=(root.Position-cf.Position).Magnitude-(finish-cf.Position).Magnitude
                    local useful
                    if bidirectional then
                        useful=elevation_gain>1.5 or (distance_gain>12 and math.abs(finish.Y-cf.Position.Y)<18)
                    else
                        useful=finish.Y>root.Position.Y+1.5 and exit.Y<=cf.Position.Y+8
                    end
                    local already_on=live_floor and live_floor.Instance==ramp.part
                    if useful and (already_on or (math.abs(d.Y)<=15 and d.Magnitude<230)) then
                        local bonus=0
                        if cf.Position.Y-root.Position.Y>12 and not reverse and elevation_gain>1.5 then
                            bonus=math.min(24,elevation_gain*1.5)
                            if not already_on and d.Magnitude<=32 and route_cache.clear_walk(humanoid,root,start,params,32) then
                                bonus+=20
                            end
                        end
                        table.insert(candidates,{ramp=ramp,entry=entry,reverse=reverse,
                            score=(already_on and -100 or d.Magnitude)+(finish-cf.Position).Magnitude*.30-elevation_gain*.65-bonus})
                    end
                end
                consider(ramp.low,ramp.high,false)
                if bidirectional then consider(ramp.high,ramp.low,true) end
            end
        end
        table.sort(candidates,function(a,b) return a.score<b.score end)
        local advanced=false
        local fallback=nil
        local limit=math.min(#candidates,4)
        for i=1,limit+1 do
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            local candidate=i<=limit and candidates[i] or fallback
            if not candidate then break end
            local ramp=candidate.ramp
            if not ramp.part.Parent then continue end
            local entrance=candidate.entry+Vector3.new(0,root_height,0)
            local on_ramp=workspace:Raycast(root.Position,Vector3.new(0,-(root_height+2),0),params)
            local resume_index=1
            if on_ramp and on_ramp.Instance==ramp.part then
                local distance=math.huge
                for j=1,#ramp.points do
                    local p=ramp.points[candidate.reverse and (#ramp.points-j+1) or j]+Vector3.new(0,root_height,0)
                    if (p-root.Position).Magnitude<distance then resume_index=j;distance=(p-root.Position).Magnitude end
                end
                if distance<=5 then
                    entrance=ramp.points[candidate.reverse and (#ramp.points-resume_index+1) or resume_index]+Vector3.new(0,root_height,0)
                else resume_index=1 end
            end
            navigation_status="Approaching ramp"
            navigation_detail=ramp.part:GetFullName()
            local reached
            if i<=limit then
                reached=(root.Position-entrance).Magnitude<=4 or stage_native(humanoid,root,entrance,current)
                if not reached and not fallback and (root.Position-entrance).Magnitude<=90 then fallback=candidate end
            else
                reached=approach_field(humanoid,root,CFrame.new(entrance),Vector3.new(6,1,6),current,9)
            end
            used[ramp.part]=true
            if reached and navigation_active(current,humanoid) and (root.Position-entrance).Magnitude<=6 then
                local complete=true
                local index=resume_index
                local function point_at(i)
                    return ramp.points[candidate.reverse and (#ramp.points-i+1) or i]
                end
                while index<=#ramp.points do
                    if not navigation_active(current,humanoid) then return false,"Cancelled" end
                    local next_index=index
                    local p=point_at(index)
                    local hit=surface_at(p,params)
                    if not hit or hit.Instance~=ramp.part then complete=false;break end
                    -- Keep the ramp centerline; only merge where the whole
                    -- walking corridor remains supported.
                    for j=index+1,math.min(index+6,#ramp.points) do
                        local endpoint=point_at(j)
                        local delta=endpoint+Vector3.new(0,root_height,0)-root.Position
                        if delta.Magnitude>20 then break end
                        local clear=true
                        for k=index,j do
                            local sample=point_at(k)
                            local surface=surface_at(sample,params)
                            if not surface or surface.Instance~=ramp.part
                                or math.abs(surface.Position.Y-sample.Y)>1 then clear=false;break end
                        end
                        if not clear or not route_cache.clear_walk(humanoid,root,endpoint+Vector3.new(0,root_height,0),params,20) then break end
                        next_index=j
                    end
                    navigation_status=(candidate.reverse and "Descending ramp " or "Climbing ramp ")..next_index.."/"..#ramp.points
                    navigation_detail=ramp.part:GetFullName()
                    humanoid.Jump=false
                    local function walk_sample(sample,timeout)
                        local goal=sample+Vector3.new(0,root_height,0)
                        if at_position(root,goal,1.9) and math.abs(root.Position.Y-goal.Y)<=2.7 then return true end
                        local supported,_,reason=route_cache.walk_corridor(humanoid,root.Position,goal,params,root_height,22,false,true)
                        if not supported then
                            session.diagnostics.record("path","ramp_edge_rejected",{generation=current,reason=reason,position=session.diagnostics.vec(root.Position),goal=session.diagnostics.vec(goal)})
                            return false
                        end
                        return walk_segment(humanoid,root,goal,current,timeout,nil,2.7,2.2,true)
                    end
                    local reached_sample=walk_sample(point_at(next_index),math.clamp((root.Position-point_at(next_index)).Magnitude/math.max(1,humanoid.WalkSpeed)+2.5,4,8))
                    if not reached_sample and next_index~=index and navigation_active(current,humanoid) and humanoid.FloorMaterial~=Enum.Material.Air then
                        next_index=index
                        reached_sample=walk_sample(p,4)
                    end
                    if not reached_sample then complete=false;break end
                    index=next_index+1
                end
                if complete then
                    climbed+=1;advanced=true
                    if bidirectional then return true,"Ramp traversed: "..ramp.part:GetFullName() end
                    break
                end
            end
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            humanoid:MoveTo(root.Position)
        end
        if not advanced then break end
    end
    return climbed>0,"Ramp scan: "..#ramps.." candidates; "..climbed.." climbed"
end

-- Rose is in the 15-bee zone, but the final approach can require a
-- different slope from the main blue uphill route. Replan at every landing.
local function rose_approach(humanoid,root,target,cf,size,current)
    local function inside()
        local p=cf:PointToObjectSpace(root.Position)
        local params=ground_params(humanoid.Parent,root)
        local hit=workspace:Raycast(root.Position,Vector3.new(0,-8,0),params)
        return math.abs(p.X)<=size.X*.49 and math.abs(p.Z)<=size.Z*.49
            and math.abs(p.Y)<=6 and hit~=nil and not decorative_surface(hit.Instance)
            and math.abs(hit.Position.Y-cf.Position.Y)<=5
            and humanoid.FloorMaterial~=Enum.Material.Air
    end
    local gate_visited={}
    local ramp_visited={}
    local checkpoints=nil
    local last_reason="No reachable Rose entrance"
    for stage=1,5 do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        if inside() then return true,"Rose Field reached" end
        local points=field_destinations(target,humanoid.Parent,root,true)
        local entrance_limit=math.min(#points,math.abs(root.Position.Y-cf.Position.Y)>12 and 2 or 5)
        for index=1,entrance_limit do
            local point=points[index]
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            navigation_status="Rose entrance "..index.."/"..entrance_limit
            navigation_detail="Trying a grounded field entrance"
            if stage_native(humanoid,root,point,current) and inside() then
                return true,"Rose Field reached through entrance "..index
            end
        end
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        -- If below the 15-bee area, try the actual gate approaches first.
        local advanced=false
        if root.Position.Y<cf.Position.Y-12 then
            local gates={}
            checkpoints=checkpoints or stage_checkpoints(target,humanoid.Parent,root)
            for _,cp in ipairs(checkpoints) do
                local n=normalize_name(cp.name)
                if (n:find("15beegate",1,true) or n:find("honeybeegate",1,true)
                    or n:find("beegate15",1,true) or n:find("gate15",1,true))
                    and not gate_visited[cp.key] and (cp.p-root.Position).Magnitude>6 then
                    table.insert(gates,cp)
                end
            end
            table.sort(gates,function(a,b)
                return (a.p-root.Position).Magnitude<(b.p-root.Position).Magnitude
            end)
            for i=1,math.min(#gates,4) do
                if not navigation_active(current,humanoid) then return false,"Cancelled" end
                local cp=gates[i]
                gate_visited[cp.key]=true
                navigation_status="Rose route: 15-bee gate"
                navigation_detail=cp.name
                if stage_native(humanoid,root,cp.p,current) then advanced=true;break end
            end
        end
        if not advanced then
            local before=root.Position
            navigation_status="Rose route: scanning slopes"
            local climbed,reason=climb_ramps(humanoid,root,cf,current,true,ramp_visited)
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            last_reason=reason
            advanced=climbed and (root.Position-before).Magnitude>3
        end
        if not advanced then break end
    end
    return inside(),last_reason
end

-- Compute a small batch from the current position and choose actual path
-- cost, not just distance to the field. Failed traversals are replanned from
-- the live position instead of replaying the old path from its first point.
-- Minimize the measured polyline length to a valid sampled entrance.
-- The straight-line distance is a lower bound, not a route estimate.
function route_cache.plan(humanoid,root,points,current,limit,failed,cached)
    local origin=root.Position
    local params=ground_params(humanoid.Parent,root)
    local floor=workspace:Raycast(origin,Vector3.new(0,-10,0),params)
    local height=floor and math.clamp(origin.Y-floor.Position.Y,2,4.5) or 3
    local ranked={}
    local function key(p)
        return math.floor(p.X/3+.5)..":"..math.floor(p.Y/3+.5)..":"..math.floor(p.Z/3+.5)
    end
    local function route_key(destination)
        return key(origin)..">"..key(destination)
    end
    for _,destination in ipairs(points) do
        ranked[#ranked+1]={destination=destination,bound=(destination-origin).Magnitude}
    end
    table.sort(ranked,function(a,b) return a.bound<b.bound end)
    local best,best_cost,last_reason
    local attempted,pruned=0,0
    local started=os.clock()
    local deadline=math.min(started+6,route_cache.deadline or math.huge)
    local selection_reason="exhausted"
    local function measure(path,destination)
        local waypoints=path:GetWaypoints()
        if #waypoints==0 then return nil end
        local previous=origin
        local cost=0
        for _,wp in ipairs(waypoints) do
            local hit=route_cache.waypoint_floor(wp.Position,params)
            if (hit and decorative_surface(hit.Instance))
                or (wp.Action==Enum.PathWaypointAction.Jump) then return nil end
            local point=hit and hit.Position+Vector3.new(0,height,0) or wp.Position
            cost+=(point-previous).Magnitude
            previous=point
        end
        if not route_cache.endpoint_ok(previous,destination) then return nil end
        -- Include the final connection so all costs are comparable to
        -- the same straight-line lower bound, including cached paths.
        return cost+(destination-previous).Magnitude
    end
    local function consider(candidate,cost)
        if not cost or (best_cost and cost>=best_cost) then
            if candidate.path then candidate.path:Destroy() end
            return
        end
        if best and best.path then best.path:Destroy() end
        best,best_cost=candidate,cost
        best.cost=cost
    end
    if cached then
        consider({path=cached.path,origin=cached.origin,destination=cached.destination,key=route_key(cached.destination),cached=true},
            measure(cached.path,cached.destination))
    end
    local exhausted=true
    for i,candidate in ipairs(ranked) do
        if not navigation_active(current,humanoid) then
            if best and best.path then best.path:Destroy() end
            return nil,"Cancelled"
        end
        -- Sorted lower bounds let us stop when every remaining sampled
        -- entrance is mathematically unable to beat our best measured route.
        if best_cost and candidate.bound>=best_cost-.01 then
            pruned=#ranked-i+1
            break
        end
        -- Stop spending time on marginal improvements once a viable route
        -- is known. Exact lower-bound pruning above still takes precedence.
        if best_cost and (candidate.bound>=best_cost*.90 or attempted>=3 or os.clock()-started>=1.5) then
            exhausted=false;selection_reason="fast viable route";break
        end
        if attempted>=limit or os.clock()>=deadline then exhausted=false;selection_reason="planning budget";break end
        local destination=candidate.destination
        local id=route_key(destination)
        if failed[id] then continue end
        if candidate.bound<=32 then
            local clear,sloped=route_cache.clear_walk(humanoid,root,destination,params,32)
            if clear and not sloped then
                consider({direct=true,origin=origin,destination=destination,key=id},candidate.bound)
                continue
            end
        end
        attempted+=1
        route_cache.stats.plans+=1
        navigation_status="Comparing shortest routes "..i.."/"..#ranked
        local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=false,WaypointSpacing=4})
        local ok,err=session.diagnostics.compute(path,origin,destination,"shortest")
        if not navigation_active(current,humanoid) then
            path:Destroy()
            if best and best.path then best.path:Destroy() end
            return nil,"Cancelled"
        end
        local cost=ok and path.Status==Enum.PathStatus.Success and measure(path,destination) or nil
        if cost then
            session.diagnostics.record("path","candidate_length",{destination=session.diagnostics.vec(destination),length=cost,lower_bound=candidate.bound})
            consider({path=path,origin=origin,destination=destination,key=id},cost)
        else
            last_reason=ok and path.Status.Name or tostring(err):sub(1,90)
            if ok and path.Status==Enum.PathStatus.Success then last_reason="Invalid route surface" end
            failed[id]=true
            path:Destroy()
        end
    end
    session.diagnostics.record("path","shortest_selection",{tested=attempted,candidates=#ranked,pruned=pruned,complete=exhausted,
        length=best_cost,selection_reason=selection_reason,destination=best and session.diagnostics.vec(best.destination),direct=best and best.direct==true,
        cached=best and best.cached==true,elapsed_ms=math.round((os.clock()-started)*1000)})
    if best then best.complete=exhausted;best.tested=attempted;best.candidates=#ranked end
    return best,last_reason or "No native route"
end

-- Field travel has one immutable destination per live zone. No perimeter sampling.
do
    local centers=setmetatable({},{__mode="k"})
    local function center(zone)
        if not centers[zone] then
            local cf=zone_bounds(zone)
            centers[zone]=cf.Position
        end
        return centers[zone]
    end

    route_cache.trails=setmetatable({},{__mode="k"})

    -- The graph proposes connections. Only the live terrain follower can
    -- confirm a walk, and only sampled ramps connect separate elevations.
    local links,linkOrder={},{}
    local function travel_graph(humanoid,root,target,goal,current,params,active,returning,toCannon)
        local start={p=root.Position,id="start"}
        local nodes={start}
        local function add(p,id)
            local node={p=p,id=id}
            table.insert(nodes,node)
            return node
        end
        local finish=add(goal,"goal")
        local names={}
        for _,field in ipairs(field_names) do names[normalize_name(field)]=true end
        -- Hive pads belong to the hive model, not the field-zone folder.
        local folder=target.Parent
        if returning or toCannon then
            local field=selected_field_target(root,settings.field)
            folder=field and field.Parent
        end
        for _,zone in ipairs(folder and folder:GetChildren() or {}) do
            if zone~=target and names[normalize_name(zone.Name)] and (zone:IsA("BasePart") or zone:IsA("Model")) then
                -- Project the field onto the trip line and clamp to its interior.
                -- Only the selected field is required to end at its center.
                local cf,size=zone_bounds(zone)
                local crossing=center(zone)
                local d=goal-start.p
                local len2=d.X*d.X+d.Z*d.Z
                if size and len2>1 then
                    local rel=crossing-start.p
                    local t=math.clamp((rel.X*d.X+rel.Z*d.Z)/len2,0,1)
                    local q=cf:PointToObjectSpace(start.p+d*t)
                    crossing=cf:PointToWorldSpace(Vector3.new(math.clamp(q.X,-size.X*.4,size.X*.4),0,
                        math.clamp(q.Z,-size.Z*.4,size.Z*.4)))
                end
                local hit=surface_at(crossing,params)
                if not hit or hit.Normal.Y<.5 or decorative_surface(hit.Instance) or math.abs(hit.Position.Y-crossing.Y)>5 then
                    hit=surface_at(center(zone),params)
                end
                if hit and hit.Normal.Y>=.5 and not decorative_surface(hit.Instance) then
                    add(hit.Position+Vector3.new(0,3,0),zone.Name)
                end
            end
        end
        navigation_status="Connecting ramp landings"
        local ramps=route_cache.discover_ramps(humanoid,root,current)
        if not active() then return false end
        local support=returning and workspace:Raycast(root.Position,Vector3.new(0,-8,0),params)
        for i,ramp in ipairs(ramps) do
            if not ramp.part.Parent then continue end
            local axis=ramp.high-ramp.low
            local flat=Vector3.new(axis.X,0,axis.Z)
            if flat.Magnitude<2 then continue end
            local offset=flat.Unit*math.clamp(flat.Magnitude*.07+1,1,6)
            local function landing(p,d)
                local hit=surface_at(p+d,params)
                if hit and hit.Normal.Y>=.5 and math.abs(hit.Position.Y-p.Y)<3 and not decorative_surface(hit.Instance) then
                    return hit.Position
                end
                return p
            end
            local low=add(landing(ramp.low,offset*(-1))+Vector3.new(0,3,0),"low"..i)
            local high=add(landing(ramp.high,offset)+Vector3.new(0,3,0),"high"..i)
            low.other,high.other=high,low
            low.ramp,high.ramp=ramp,ramp
            high.reverse=true
            if support and support.Instance==ramp.part and goal.Y<root.Position.Y-2
                and low.p.Y<root.Position.Y-1 then
                start.other,start.ramp,start.reverse=low,ramp,true
            end
        end
        local function key(p)
            return string.format("%.0f/%.0f/%.0f",p.X,p.Y,p.Z)
        end
        for _,node in ipairs(nodes) do node.key=key(node.p) end
        local function link_id(a,b) return (a.key or key(a.p))..">"..b.key end
        session.diagnostics.record("navigation","graph_ready",{nodes=#nodes,ramps=#ramps})
        local denied,visited={},{}
        local function next_leg(source)
            local dist,prev,done={[source]=0},{},{}
            while true do
                local a,cost=nil,math.huge
                for node,d in pairs(dist) do
                    if not done[node] and d<cost then a,cost=node,d end
                end
                if not a then return nil end
                if a==finish then
                    local path={}
                    while a~=source do
                        table.insert(path,1,a)
                        a=prev[a]
                    end
                    return path
                end
                done[a]=true
                for _,b in ipairs(nodes) do
                    if done[b] or visited[b] or b==start or (denied[a] and denied[a][b]) then continue end
                    local delta=b.p-a.p
                    local climb=a.other==b
                    local descent=settings.drop_routes and delta.Y< -7 and delta.Y>=-18 and delta.Magnitude<=125
                        and b.p.Y>=goal.Y-3
                    if not climb and ((math.abs(delta.Y)>7 and not descent) or delta.Magnitude>210) then continue end
                    local saved=links[link_id(a,b)]
                    local weight=delta.Magnitude+(climb and 1 or descent and 10 or 8+math.abs(delta.Y)*2)
                    if returning and a.reverse and not climb and not descent and not (denied[a] and denied[a][a.other]) then
                        weight+=100
                    end
                    local trail=saved and route_cache.trails[saved]
                    if trail and trail.group==root.CollisionGroup and trail.jump==settings.drop_routes then weight*=.8 end
                    if not dist[b] or cost+weight<dist[b] then
                        dist[b],prev[b]=cost+weight,a
                    end
                end
            end
        end
        local deadline=os.clock()+45
        local prepared,early
        local function start_preview(origin,target)
            local nextId=link_id(origin,target)
            local existing=links[nextId] and route_cache.trails[links[nextId]]
            if not existing then
                local pending={id=nextId,active=true}
                local proxy={Position=origin.p,CollisionGroup=root.CollisionGroup}
                task.defer(function()
                    if not pending.active or not active() then return end
                    local ok,err=pcall(approach_field,humanoid,proxy,CFrame.new(target.p),
                        Vector3.new(4,1,4),current,5,{},true,nil,nil,pending)
                    if not ok then session.diagnostics.record("navigation","preview_error",{reason=tostring(err)}) end
                end)
                return pending
            end
        end
        local function walk(a,b,back,after,beyond)
            local id=link_id(a,b)
            if not links[id] then
                if #linkOrder>=96 then links[table.remove(linkOrder,1)]=nil end
                table.insert(linkOrder,id)
                links[id]={}
            end
            local token=links[id]
            local samples
            if a.other==b then
                samples={}
                local points=a.ramp.points
                local first=1
                if returning and a.reverse then
                    local under=workspace:Raycast(root.Position,Vector3.new(0,-8,0),params)
                    if under and under.Instance==a.ramp.part then
                        local best=math.huge
                        for j=1,#points do
                            local distance=(points[#points-j+1]-under.Position).Magnitude
                            if distance<best then best,first=distance,j end
                        end
                        if points[#points-first+1].Y>under.Position.Y then first+=1 end
                    end
                end
                for j=first,#points do
                    local p=points[a.reverse and #points-j+1 or j]
                    table.insert(samples,{p=p,ramp=id,edge=id.."/"..j})
                end
                table.insert(samples,{p=b.p-Vector3.new(0,3,0),ramp=id,edge=id.."/exit"})
                samples.complete=true
                samples.resolution=4
            end
            local preplanned=prepared and prepared.id==id and prepared.route and not samples
            if preplanned then
                route_cache.trails[token]={route=prepared.route,group=root.CollisionGroup,jump=settings.drop_routes}
            end
            prepared=nil
            -- Give short ramps the approach time to plan the ground route past the exit.
            local pending
            if samples and after and b.other~=after and not back then
                if early and early.id==link_id(b,after) then pending=early
                else pending=start_preview(b,after) end
            end
            if early and early~=pending then early.active=false end
            early=nil
            if not samples and beyond and b.other==after and not back then
                early=start_preview(after,beyond)
            end
            navigation_detail=a.id.." to "..b.id
            local transition=after and samples~=nil
            local started=os.clock()
            local ok,reason=approach_field(humanoid,root,CFrame.new(b.p),Vector3.new(4,1,4),current,15,token,true,samples,nil,nil,transition)
            if pending then
                pending.active=false
                if ok and pending.route then prepared=pending end
            end
            if early and (not ok or not active() or os.clock()>=deadline) then early.active=false;early=nil end
            if not active() then return false end
            ok=ok and at_position(root,b.p,2) and humanoid.FloorMaterial~=Enum.Material.Air
            session.diagnostics.record("navigation","graph_leg",{from=a.id,to=b.id,goal=session.diagnostics.vec(b.p),
                elapsed_ms=math.floor((os.clock()-started)*1000),preplanned=preplanned==true,ramp=samples~=nil,descending=samples~=nil and a.reverse==true,hive=returning==true,backtrack=back,ok=ok,reason=reason})
            if not ok then route_cache.trails[token]=nil end
            return ok
        end
        local itinerary
        local stack={start}
        for _=1,32 do
            if not active() or os.clock()>=deadline then break end
            local a=stack[#stack]
            if a==finish then return true end
            itinerary=itinerary or next_leg(a)
            local b=itinerary and itinerary[1]
            if not b then
                if #stack==1 then break end
                visited[a]=true
                table.remove(stack)
                if not walk(a,stack[#stack],true) then break end
            elseif walk(a,b,false,itinerary[2],itinerary[3]) then
                table.remove(itinerary,1)
                visited[a]=true
                table.insert(stack,b)
            else
                if not active() then break end
                itinerary=nil
                denied[a]=denied[a] or {}
                denied[a][b]=true
                route_cache.stats.replans+=1
                humanoid:MoveTo(root.Position)
                if not at_position(root,a.p,2) then
                    if not walk({p=root.Position,id="recovery"},a,true) then break end
                end
            end
        end
        if active() then
            session.diagnostics.record("navigation","graph_fallback",{position=session.diagnostics.vec(root.Position),junctions=#stack})
        end
        return false
    end

    function route_cache.cannon_graph(humanoid,root,cannon,goal,current,params,active)
        return travel_graph(humanoid,root,cannon,goal,current,params,active,false,true)
    end

    function route_cache.return_graph(humanoid,root,pad,current,params,active)
        local hit=surface_at(pad.Position,params)
        local goal=pad.Position+Vector3.new(0,3,0)
        if hit and hit.Normal.Y>=.5 and not decorative_surface(hit.Instance) then
            goal=hit.Position+Vector3.new(0,3,0)
        end
        return travel_graph(humanoid,root,pad,goal,current,params,active,true)
    end

    function route_cache.walk_center(humanoid,root,target,name,current,returning)
        local params=ground_params(humanoid.Parent,root)
        local raw=returning and target.Position or center(target)
        local fixed=raw+Vector3.new(0,3,0)
        local hit=surface_at(raw,params)
        if hit and hit.Normal.Y>=.5 and not decorative_surface(hit.Instance) then
            fixed=Vector3.new(raw.X,hit.Position.Y+3,raw.Z)
        end
        local goal={p=fixed,name=name}
        local function active()
            return navigation_active(current,humanoid) and root.Parent==humanoid.Parent and target.Parent~=nil
        end
        local function landed()
            return humanoid.FloorMaterial~=Enum.Material.Air
        end
        local function arrived()
            return landed() and at_position(root,fixed,2)
        end
        session.diagnostics.record("navigation","target_resolved",{generation=current,field=name,
            center=session.diagnostics.vec(fixed),origin=session.diagnostics.vec(root.Position),candidates=1})
        local function probe(a,b)
            local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,
                AgentCanJump=false,WaypointSpacing=5})
            route_cache.stats.plans+=1
            local ok=session.diagnostics.compute(path,a.p,b.p,"center")
            local points=ok and path.Status==Enum.PathStatus.Success and path:GetWaypoints()
            local function reject() path:Destroy();return nil end
            if not active() or not points or #points==0 then return reject() end
            local last=points[#points].Position
            if not route_cache.endpoint_ok(last,b.p) then return reject() end
            for _,wp in ipairs(points) do
                local floor=route_cache.waypoint_floor(wp.Position,params)
                if floor and decorative_surface(floor.Instance) then return reject() end
            end
            return {points=points,to=b,path=path}
        end
        local function follow(edge)
            local points=edge.points
            local through=0
            for i,wp in ipairs(points) do
                if i<=through then continue end
                edge.index=i
                if not active() or edge.blocked then return false end
                if arrived() then return true end
                local jump=wp.Action==Enum.PathWaypointAction.Jump
                if jump then return false end
                local point=wp.Position
                local floor=route_cache.waypoint_floor(point,params)
                if floor then point=floor.Position+Vector3.new(0,3,0) end
                local handoff=false
                if floor and floor.Normal.Y<.985 and landed() then
                    -- Collect the straight run first. Validate longest-first so a
                    -- long slope doesn't repeat the same casts for every sample.
                    local goals={[i]=point}
                    local last=i
                    local reach=math.clamp(humanoid.WalkSpeed*4.5,32,112)
                    for j=i+1,math.min(i+28,#points) do
                        if points[j].Action~=Enum.PathWaypointAction.Walk then break end
                        local hit=route_cache.waypoint_floor(points[j].Position,params)
                        if not hit or decorative_surface(hit.Instance) then break end
                        goals[j]=hit.Position+Vector3.new(0,3,0)
                        if (goals[j]-root.Position).Magnitude>reach+6 then break end
                        if not route_cache.aligned_goals(goals,i,j,root.Position) then break end
                        last=j
                        if hit.Normal.Y>=.985 then break end
                    end
                    for j=last,i+1,-1 do
                        if route_cache.clear_walk(humanoid,root,goals[j],params,reach) then
                            point,through=goals[j],j
                            handoff=j<last and route_cache.clear_walk(humanoid,root,goals[j+1],params,reach+6)
                            break
                        end
                    end
                end
                local delta=point-root.Position
                navigation_status="Walking to "..name
                navigation_detail=edge.to.name.." | "..i.."/"..#points.." | Center "..math.floor((fixed-root.Position).Magnitude).." studs"
                local radius=math.max(i,through)==#points and 1.25 or 2
                if handoff then radius=math.clamp(humanoid.WalkSpeed*.18,2.4,4) end
                if not walk_segment(humanoid,root,point,current,math.clamp(delta.Magnitude/math.max(1,humanoid.WalkSpeed)+3,4,8),
                    function() return edge.blocked or not active() end,3.5,radius,not jump) then
                    return false
                end
            end
            if not active() then return false end
            -- A native endpoint may be snapped a few studs away. Finish
            -- the short remaining distance to the actual zone coordinate.
            if not at_position(root,edge.to.p,2) then
                if not at_position(root,edge.to.p,6) or not walk_segment(humanoid,root,edge.to.p,current,4,
                    function() return edge.blocked or not active() end,4.5,1.5,true) then return false end
            end
            local untilGround=os.clock()+2
            while active() and not landed() and os.clock()<untilGround do task.wait(.05) end
            return active() and landed() and at_position(root,edge.to.p,2)
        end

        local function run_edge(edge)
            edge.index=1
            local connection=edge.path.Blocked:Connect(function(index)
                if index>=edge.index then edge.blocked=true end
            end)
            local ok,reached=pcall(follow,edge)
            connection:Disconnect()
            edge.path:Destroy()
            if not ok then error(reached) end
            return reached,edge.blocked
        end
        local function settle()
            local untilGround=os.clock()+3
            while active() and not landed() and os.clock()<untilGround do task.wait(.05) end
        end
        settle()
        if not active() then return end
        -- Probe the top surfaces instead of relying on a single vertical wall face.
        local function try_ledge()
            local gravity=workspace.Gravity
            if gravity<=0 then return end
            local height=humanoid.JumpHeight
            if humanoid.UseJumpPower then height=humanoid.JumpPower^2/(2*gravity) end
            if not height or height<3 then return end
            local start=root.Position
            local base=workspace:Raycast(start,Vector3.new(0,-8,0),params)
            if not base then return end
            local offset=fixed-start
            local flat=Vector3.new(offset.X,0,offset.Z)
            if flat.Magnitude<5 then return end
            local up=Vector3.new(0,1,0)
            local lift=start.Y-base.Position.Y
            local reason,riseSeen,attempts="no ledge",nil,{}
            local function top(pos,y)
                local reach=math.min(80,math.max(height+2,fixed.Y-y+2))
                return workspace:Raycast(Vector3.new(pos.X,y+reach,pos.Z),up*(-reach-4),params)
            end
            local rose=name=="Rose Field"
            local depths=rose and {3,1.6,2.25,4.5,6} or {3}
            local function scan(angle,origin,axis,staged)
                local forward=axis.Unit
                local across=Vector3.new(-forward.Z,0,forward.X)
                local dir=(forward+across*angle).Unit
                local side=Vector3.new(-dir.Z,0,dir.X)
                local prev=origin
                local step=rose and 1.25 or 2
                for distance=step,math.min(axis.Magnitude,160),step do
                    local hit=top(origin+dir*distance,prev.Y)
                    if not hit or decorative_surface(hit.Instance) then reason="gap or decoration";return end
                    if hit.Position.Y-prev.Y<1.9 then
                        if hit.Position.Y<prev.Y-2 then reason="gap";return end
                        prev=hit.Position
                        continue
                    end
                    -- Refine the edge, then sample the actual launch and landing floors.
                    local lo,hi=prev,hit.Position
                    for _=1,4 do
                        local mid=lo:Lerp(hi,.5)
                        local floor=top(mid,prev.Y)
                        if not floor then return end
                        if floor.Position.Y>prev.Y+1.5 then hi=floor.Position else lo=floor.Position end
                    end
                    local launchHit=top(lo-dir*2.2,prev.Y)
                    if not launchHit or launchHit.Normal.Y<.8 or decorative_surface(launchHit.Instance) then return end
                    local launch=launchHit.Position
                    local function checkDepth(depth)
                        local surface=top(hi+dir*depth,launch.Y)
                        if not surface or surface.Normal.Y<.8 or decorative_surface(surface.Instance) then
                            reason="no solid landing";return
                        end
                        local rise=surface.Position.Y-launch.Y
                        riseSeen=rise
                        -- Rose has a climbable lip just above the free-jump estimate.
                        -- Allow a contact attempt without changing the humanoid's jump power.
                        local wallJump=rose and rise>=height-1 and math.abs(surface.Position.Y+lift-fixed.Y)<2
                        if rise<2 or rise>(wallJump and height+2 or height-.25) or surface.Position.Y+lift>fixed.Y+3 then
                            reason="rise outside jump range";return
                        end
                        if not route_cache.side_support(surface,side,params,1.25,.8)
                            or not route_cache.side_support(surface,dir,params,1.25,.8) then
                            reason="narrow landing";return
                        end
                        local body=Vector3.new(2.4,4.6,2.4)
                        local origin=launch+up*2.6
                        local clearance=math.max(height,rise+.35)
                        local apex=origin+up*clearance
                        local span=surface.Position-launch-up*rise
                        if workspace:Blockcast(CFrame.new(origin),body,up*clearance,params)
                            or workspace:Blockcast(CFrame.new(apex),body,span,params)
                            or workspace:Blockcast(CFrame.new(apex+span),body,up*(rise-clearance),params) then
                            reason="blocked jump";return
                        end
                        return surface.Position+up*lift,wallJump and dir or nil
                    end
                    -- A single fixed sample can miss a shelf between two rises.
                    -- Keep both support checks and revalidate the chosen point at takeoff.
                    local depth
                    local bestRise,bestReason
                    for _,candidate in ipairs(depths) do
                        riseSeen=nil
                        if checkDepth(candidate) then depth=candidate;break end
                        if riseSeen and riseSeen>=2 and (not bestRise or riseSeen<bestRise) then
                            bestRise,bestReason=riseSeen,reason
                        end
                    end
                    if not depth then
                        if bestRise then riseSeen,reason=bestRise,bestReason end
                        return
                    end
                    local function landing() return checkDepth(depth) end
                    local approach=launch+up*lift
                    if not staged and not route_cache.clear_walk(humanoid,root,approach,params,165) then
                        reason="blocked approach";return
                    end
                    return approach,landing
                end
            end
            local approach,landing,staged
            local function search(origin,axis,angles,remoteStart)
                for _,angle in ipairs(angles) do
                    reason,riseSeen="no reachable edge",nil
                    approach,landing=scan(angle,origin,axis,remoteStart)
                    if approach then staged=remoteStart;return end
                    table.insert(attempts,{angle=angle,rise=riseSeen,reason=reason,sunflower=remoteStart})
                end
            end
            local angles=rose and {0,.12,-.12,.25,-.25,.45,-.45,.7,-.7} or {0,.2,-.2}
            if not rose or flat.Magnitude<=160 then search(base.Position,flat,angles,false) end
            -- A trip from the hive may start beyond the jump scan. Probe the
            -- Sunflower side first, then route to the takeoff, not the field center.
            if rose and not approach then
                local sunflower=selected_field_target(root,"Sunflower Field")
                local floor=sunflower and surface_at(center(sunflower),params)
                if floor and not decorative_surface(floor.Instance) and math.abs(floor.Position.Y-base.Position.Y)<8 then
                    local d=fixed-floor.Position
                    local axis=Vector3.new(d.X,0,d.Z)
                    if axis.Magnitude>5 then
                        search(floor.Position,axis,angles,true)
                        -- Search parallel lines along the shared boundary. A raised
                        -- foothold can be only a few studs wide between fan rays.
                        local lateral=Vector3.new(-axis.Z,0,axis.X).Unit
                        for n=1,24 do
                            if approach then break end
                            if n%6==0 then
                                task.wait()
                                if not active() or not settings.ledge_jumps then return end
                            end
                            local offset=math.ceil(n/2)*3*(n%2==0 and -1 or 1)
                            local lane=surface_at(floor.Position+lateral*offset,params)
                            if lane and math.abs(lane.Position.Y-floor.Position.Y)<2 and not decorative_surface(lane.Instance) then
                                search(lane.Position,axis,{0},true)
                                if not approach then attempts[#attempts].offset=offset end
                            end
                        end
                    end
                end
            end
            if not approach and rose and flat.Magnitude>160 then search(base.Position,flat,angles,false) end
            if not approach then
                session.diagnostics.record("navigation","jump_rejected",{field=name,height=height,attempts=attempts})
                return
            end
            navigation_status="Approaching ledge to "..name
            session.diagnostics.record("navigation","jump_plan",{field=name,height=height,rise=riseSeen,
                takeoff=session.diagnostics.vec(approach),sunflower=staged})
            local walked
            if staged and not route_cache.clear_walk(humanoid,root,approach,params,155) then
                local path=probe({p=root.Position},{p=approach,name="Rose takeoff"})
                if path then
                    if not active() then path.path:Destroy();return end
                    walked=run_edge(path)
                end
                if not walked and active() and settings.ledge_jumps then
                    walked=approach_field(humanoid,root,CFrame.new(approach),Vector3.new(4,1,4),current,12,{},true)
                end
            else
                walked=true
            end
            if walked and active() and settings.ledge_jumps then
                walked=walk_segment(humanoid,root,approach,current,(approach-root.Position).Magnitude/math.max(1,humanoid.WalkSpeed)+3,
                    function() return not active() or not settings.ledge_jumps end,1,1,true)
            end
            if not active() or not settings.ledge_jumps then return end
            local goalPoint,wallDir
            if walked and landed() then goalPoint,wallDir=landing() end
            if not goalPoint then
                session.diagnostics.record("navigation","jump_rejected",{field=name,height=height,
                    reason=not walked and "approach failed" or not landed() and "airborne at takeoff" or reason})
                return
            end
            navigation_status="Jumping to "..name
            local ok
            if wallDir then
                -- Lock the inward wall normal before takeoff. Keep that heading
                -- above the lip, where a horizontal ray no longer hits the wall.
                local elapsed,held,airborne=0,0,false
                local jumped=false
                local launchY=root.Position.Y
                local heading=wallDir
                local originalRotate=humanoid.AutoRotate
                local drive,contact,jumpAt
                local function press()
                    if not active() or not settings.ledge_jumps then return end
                    humanoid:Move(heading,false)
                    -- Some input controllers clear Jump before the next physics step.
                    if jumpAt and not airborne and elapsed-jumpAt<.22 and landed() then
                        humanoid.Jump=true
                    end
                end
                local success,err=pcall(function()
                    humanoid.AutoRotate=true
                    drive=RunService.PreSimulation:Connect(press)
                    while active() and settings.ledge_jumps and elapsed<2.5 do
                        press()
                        local dt=RunService.Heartbeat:Wait()
                        if not active() or not settings.ledge_jumps then break end
                        elapsed+=dt
                        if not jumped then
                            local face=workspace:Raycast(root.Position,heading*2.2,params)
                            if face and math.abs(face.Normal.Y)<.4 and landed() then
                                if not contact then
                                    heading=Vector3.new(-face.Normal.X,0,-face.Normal.Z).Unit
                                    contact=true
                                end
                                -- Wall contact starts the timer even if rotation lags.
                                held+=dt
                                if held>=.12 then
                                    jumpAt=elapsed
                                    jumped=true
                                    press()
                                end
                            elseif not landed() then
                                held=0
                            end
                            if not jumped and elapsed>1.2 then break end
                        elseif not landed() then
                            airborne=true
                        elseif airborne or root.Position.Y>launchY+2 then
                            ok=math.abs(root.Position.Y-goalPoint.Y)<2 and root.Position.Y>launchY+2
                            break
                        elseif elapsed-jumpAt>.55 then break end
                    end
                end)
                if drive then drive:Disconnect() end
                if humanoid.Parent then humanoid.AutoRotate=originalRotate end
                if not active() then return end
                humanoid:Move(Vector3.new(0,0,0),false)
                session.diagnostics.record("navigation","rose_wall",{contact=contact==true,jump_requested=jumped,airborne=airborne,
                    direction=session.diagnostics.vec(heading),rise=riseSeen,gained=root.Position.Y-launchY,
                    ok=ok==true,error=not success and tostring(err) or nil})
            else
                humanoid.Jump=true
                ok=walk_segment(humanoid,root,goalPoint,current,2.5,function() return not active() end,1,1.5,false)
            end
            if not active() then return end
            settle()
            local reached=ok and landed() and (wallDir~=nil or at_position(root,goalPoint,2)) and root.Position.Y>start.Y+1
            session.diagnostics.record("navigation","ledge_jump",{field=name,ok=reached,height=height})
            return reached
        end
        if settings.ledge_jumps and not returning and landed() and fixed.Y>root.Position.Y+2 then
            for _=1,(name=="Rose Field" and 3 or 1) do
                if not try_ledge() or not active() or not settings.ledge_jumps or fixed.Y<=root.Position.Y+2 then break end
            end
            if not active() then return end
        end
        if settings.drop_routes and landed() and root.Position.Y>fixed.Y+2 then
            local function within(field)
                local zone=selected_field_target(root,field)
                if not zone then return false end
                local cf,size=zone_bounds(zone)
                local p=size and cf:PointToObjectSpace(root.Position)
                return p and math.abs(p.X)<=size.X*.5+3 and math.abs(p.Z)<=size.Z*.5+3
                    and math.abs(p.Y)<=size.Y*.5+7
            end
            local aim,event
            if (returning or name=="Sunflower Field") and within("Rose Field") then
                event="rose_drop"
                if returning then
                    local sunflower=selected_field_target(root,"Sunflower Field")
                    if sunflower then
                        local rawSun=center(sunflower)
                        local ground=surface_at(rawSun,params)
                        aim=Vector3.new(rawSun.X,(ground and ground.Position.Y or rawSun.Y)+3,rawSun.Z)
                    end
                else
                    aim=fixed
                end
            else
                aim,event=fixed,returning and "hive_drop" or "field_drop"
            end
            if aim then
                -- Only the dedicated Rose to Sunflower route traces the entire trip.
                -- Other exits replan from the first landing without caching a partial trail.
                local fullCrossing=not returning and event=="rose_drop"
                local ok,why=approach_field(humanoid,root,CFrame.new(aim),Vector3.new(4,1,4),
                    current,5,fullCrossing and target or {},true,nil,nil,nil,nil,fullCrossing and "rose" or "ledgeExit")
                session.diagnostics.record("navigation",event,{ok=ok,reason=why,hive=returning==true})
                if not active() then return end
                settle()
                if not active() then return end
            end
        end
        local reason
        local saved=route_cache.trails[target]
        local nearby=false
        if saved and saved.group==root.CollisionGroup and saved.jump==settings.drop_routes then
            for _,node in ipairs(saved.route) do
                if (node.p-root.Position).Magnitude<=14 then nearby=true;break end
            end
        end
        -- Rejoin a short known terrain route before paying for another native
        -- probe. Each segment is still floor- and collision-tested as we walk.
        if nearby and not returning and not arrived() and active() and landed()
            and math.abs(fixed.Y-root.Position.Y)<=2 then
            local direct=(fixed-root.Position).Magnitude
            local reused=approach_field(humanoid,root,CFrame.new(fixed),Vector3.new(4,1,4),
                current,15,target,true,nil,direct*1.15+6,nil,nil,nil,true)
            if not active() then return end
            if reused then reason="Reused terrain route" end
        end
        if not arrived() then
            -- A field selection acts as a single virtual tap on the field center.
            navigation_status="Planning to "..name
            local edge=probe({p=root.Position},goal)
            if not returning and not edge and not nearby and active() and settings.cannon_routes and cannon_fields[name] and fixed.Y-root.Position.Y>=12 then
                local launched,why=use_red_cannon(humanoid,root,CFrame.new(fixed),current)
                if not active() then return end
                navigation_detail=why
                settle()
                if not active() then return end
                if not landed() then navigation_status="No reachable path: waiting for landing";return end
                if not arrived() then edge=probe({p=root.Position},goal) end
            end
            if not active() then if edge then edge.path:Destroy() end;return end
            -- Compare a short terrain crossing against a long native detour.
            local delta=fixed-root.Position
            -- Compare the entire descent before committing to a ramp. The
            -- height limit applies to each checked landing, not the whole trip.
            if settings.drop_routes and delta.Y< -2 and active() and landed() then
                local length,prev=0,root.Position
                if edge then
                    for _,wp in ipairs(edge.points) do
                        length+=(wp.Position-prev).Magnitude
                        prev=wp.Position
                    end
                end
                local threshold=delta.Magnitude+4
                if not edge or length>threshold then
                    local origin=root.Position
                    local crossed=approach_field(humanoid,root,CFrame.new(fixed),Vector3.new(4,1,4),
                        current,15,target,true,nil,edge and length-3 or nil,nil,nil,true)
                    if edge and (not active() or crossed or (root.Position-origin).Magnitude>3) then
                        edge.path:Destroy()
                        edge=nil
                    end
                    if not active() then return end
                end
            end
            for attempt=1,3 do
                if not edge then break end
                local reached,blocked=run_edge(edge)
                if reached or not blocked or not active() or arrived() or attempt==3 then break end
                humanoid:MoveTo(root.Position)
                route_cache.stats.replans+=1
                navigation_status="Replanning around obstacle"
                edge=probe({p=root.Position},goal)
            end
            if not active() then return end

        end
        if active() and not arrived() then
            humanoid:MoveTo(root.Position)
            settle()
            if not active() then return end
            if returning and root.Position.Y>fixed.Y+4 then
                if route_cache.return_graph(humanoid,root,target,current,params,active) then reason="Hive ramp route" end
            elseif not returning and not nearby and math.abs(fixed.Y-root.Position.Y)>7 then
                local reached=travel_graph(humanoid,root,target,fixed,current,params,active)
                if reached then reason="Field graph" end
            end
            if active() and not arrived() then
                navigation_status="Finding ground route to "..name
                local ok
                ok,reason=approach_field(humanoid,root,CFrame.new(fixed),Vector3.new(4,1,4),current,90,target)
            end
            settle()
        end
        if not active() then return end
        if arrived() then
            humanoid:MoveTo(root.Position)
            navigation_status="Destination reached"
        else
            navigation_status="No reachable path: "..name
        end
        navigation_detail=(reason and reason.." | " or "")..string.format("Center (%.2f, %.2f, %.2f) | %.1f studs away",fixed.X,fixed.Y,fixed.Z,(root.Position-fixed).Magnitude)
    end
end

local function navigate(target_override,label_override)
    if not session.active then return end
    stop_hive_claim()
    cancel_navigation()
    local current=generation
    route_cache.busy=true
    route_cache.deadline=os.clock()+120
    route_cache.stats.plans=0
    route_cache.stats.replans=0
    route_cache.stats.stalls=0
    local field_name=label_override or settings.field
    navigation_status="Finding "..field_name
    navigation_detail="Resolving live destination"
    session.diagnostics.record("navigation","start",{generation=current,field=field_name,override=target_override~=nil})
    task.spawn(function()
        local owned_path
        local started_at=os.clock()
        local ok,err=xpcall(function()
            local character=player.Character
            local humanoid=character and character:FindFirstChildOfClass("Humanoid")
            local root=character and character:FindFirstChild("HumanoidRootPart")
            if not humanoid or not root then navigation_status="Character unavailable";return end
            if not navigation_active(current,humanoid) then return end
            if root.Anchored or humanoid.WalkSpeed<=0 then navigation_status="Movement unavailable";return end
            if humanoid.AutoJumpEnabled then
                humanoid.AutoJumpEnabled=false
                route_cache.autoJumpOwner=humanoid
            end
            if label_override=="Red Cannon" and not target_override then
                local landed,why=use_red_cannon(humanoid,root,nil,current)
                if current==generation then
                    navigation_status=landed and "Destination reached" or "Red Cannon unavailable"
                    navigation_detail=why
                    if not landed then
                        main.Visible=true
                        pcall(function()
                            game:GetService("StarterGui"):SetCore("SendNotification",{Title="Aries",Text=why,Duration=6})
                        end)
                    end
                end
                return
            end
            local target,target_error=target_override,nil
            if not target then target,target_error=selected_field_target(root,field_name) end
            if not target or not target.Parent then navigation_status=target_error or "Field target unavailable";return end
            local returning=target_override~=nil and label_override=="Owned hive"
            if returning or (not target_override and not label_override) then
                route_cache.walk_center(humanoid,root,target,returning and label_override or field_name,current,returning)
                return
            end
            local is_rose=not target_override and field_name=="Rose Field"
            local points,cf,size=field_destinations(target,character,root,is_rose)
            session.diagnostics.record("navigation","target_resolved",{generation=current,field=field_name,center=session.diagnostics.vec(cf.Position),size=session.diagnostics.vec(size),candidates=#points,origin=session.diagnostics.vec(root.Position)})
            local params=ground_params(character,root)
            local nav_started=os.clock()
            local failed={}
            local last_reason="No route"
            local function active()
                return navigation_active(current,humanoid) and root.Parent==character and target.Parent~=nil
            end
            local function arrived()
                if not active() or humanoid.FloorMaterial==Enum.Material.Air then return false end
                if target_override then
                    local d=root.Position-cf.Position
                    return Vector2.new(d.X,d.Z).Magnitude<=5 and math.abs(d.Y)<=math.max(7,size.Y*.5+5)
                end
                local p=cf:PointToObjectSpace(root.Position)
                if math.abs(p.X)>size.X*.49 or math.abs(p.Z)>size.Z*.49
                    or math.abs(p.Y)>math.max(6,size.Y*.5+3) then return false end
                local hit=workspace:Raycast(root.Position,Vector3.new(0,-9,0),params)
                return hit~=nil and hit.Normal.Y>=.5 and not decorative_surface(hit.Instance)
                    and math.abs(hit.Position.Y-cf.Position.Y)<=math.max(5,size.Y*.5+3)
            end
            local function done(method)
                if not active() or not arrived() then return false end
                humanoid:MoveTo(root.Position)
                navigation_detail=method.." | "..string.format("%.1fs",os.clock()-nav_started)
                navigation_status="Destination reached"
                return true
            end
            local function refresh()
                points,cf,size=field_destinations(target,character,root,is_rose)
            end
            local last_pass
            local function native_pass(limit)
                if not active() then return false end
                if done("Already inside destination") then return true end
                if last_pass then
                    local shift=root.Position-last_pass
                    if shift.Magnitude<4 then return false end
                    -- Entrances unreachable from below may work after a climb.
                    if shift.Magnitude>=20 or math.abs(shift.Y)>=4 then failed={} end
                end
                last_pass=root.Position
                refresh()
                -- Cached and direct routes compete on distance with newly
                -- calculated native paths rather than automatically winning.
                local cached=not target_override and route_cache.take(target,character,root,humanoid)
                local chosen,reason=route_cache.plan(humanoid,root,points,current,limit,failed,cached)
                if not chosen then last_reason=reason;return false end
                owned_path=chosen.path
                local reached
                if chosen.direct then
                    navigation_status="Shortest grounded approach"
                    reached=walk_segment(humanoid,root,chosen.destination,current,
                        math.clamp(chosen.cost/math.max(humanoid.WalkSpeed,1)+3,4,10),
                        function() return not active() or arrived() end,3.5,nil,true)
                    reached=reached or arrived()
                else
                    navigation_status=chosen.cached and "Shortest cached route" or "Shortest native route"
                    reached=follow_field_path(owned_path,humanoid,root,chosen.destination,current,function() return not active() end,arrived)
                end
                local method=string.format("%s | %.1f studs | %d planned",chosen.complete and "Shortest sampled route" or "Best route within budget",chosen.cost,chosen.tested)
                if reached and done(method) then
                    if chosen.cached then route_cache.stats.hits+=1 end
                    if owned_path then
                        route_cache.store(owned_path,chosen.origin,chosen.destination,target,character,settings.drop_routes,root.CollisionGroup)
                        owned_path=nil
                    end
                    return true
                end
                if owned_path then owned_path:Destroy();owned_path=nil end
                failed[chosen.key]=true
                route_cache.stats.replans+=1
                last_reason="Selected route blocked or wrong landing"
                if active() then
                    humanoid:MoveTo(root.Position)
                    local landing_deadline=os.clock()+5
                    while active() and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<landing_deadline do task.wait(.1) end
                end
                return false
            end
            if done("Already inside destination") then return end
            local ground_deadline=os.clock()+3
            while active() and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<ground_deadline do task.wait(.1) end
            if not active() then return end

            local native_origin=root.Position
            if native_pass(math.min(#points,6)) then return end
            if not active() then return end
            -- A failed traversal can still get us around an obstacle. Try
            -- the destination again from that new position before detouring.
            if (root.Position-native_origin).Magnitude>=5 then
                session.diagnostics.record("navigation","local_replan",{generation=current,position=session.diagnostics.vec(root.Position)})
                if native_pass(8) then return end
                if not active() then return end
            end
            local delta=root.Position-cf.Position
            local elevated=math.abs(delta.Y)>10
            if not target_override and elevated then
                -- Do not spend another round on the same unreachable elevation.
                if not is_rose and settings.cannon_routes and cannon_fields[field_name] then
                    local landed,reason=use_red_cannon(humanoid,root,cf,current)
                    last_reason=reason
                    if not active() then return end
                    if done("Cannon arrival") then return end
                    if landed and native_pass(10) then return end
                end
                if not active() then return end
                if humanoid.FloorMaterial==Enum.Material.Air then
                    local landing=os.clock()+4
                    while active() and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<landing do task.wait(.1) end
                    if humanoid.FloorMaterial==Enum.Material.Air then navigation_status="No reachable path: waiting for landing";return end
                end
                if is_rose then
                    navigation_status="Rose entrance and slope route"
                    local _,reason=rose_approach(humanoid,root,target,cf,size,current)
                    last_reason=reason
                else
                    local used_ramps={}
                    for transition=1,3 do
                        if not active() then return end
                        navigation_status="Elevation transition "..transition.."/3"
                        local before=root.Position
                        local advanced,reason=climb_ramps(humanoid,root,cf,current,true,used_ramps)
                        last_reason=reason
                        if not active() then return end
                        if done("Elevation route") then return end
                        if not advanced or (root.Position-before).Magnitude<3 then break end
                        if native_pass(8) then return end
                        if math.abs(root.Position.Y-cf.Position.Y)<=8 then break end
                    end
                end
                if not active() then return end
                if done("Elevation route") or native_pass(10) then return end
            elseif native_pass(8) then return end
            if not active() then return end
            refresh()
            local remaining=root.Position-cf.Position
            local long_route=math.abs(remaining.Y)>10 or Vector2.new(remaining.X,remaining.Z).Magnitude>100
            if long_route and not target_override then
                navigation_status="Planning intermediate checkpoints"
                local _,reason=navigate_stages(humanoid,root,target,points,cf,size,current)
                last_reason=reason
                if not active() then return end
                if done("Checkpoint route") or native_pass(8) then return end
            end
            if not active() then return end
            navigation_status="Planning local terrain detour"
            local _,reason=approach_field(humanoid,root,cf,size,current,math.max(1,math.min(25,route_cache.deadline-os.clock())))
            last_reason=reason
            if not active() then return end
            if done("Terrain detour") or native_pass(8) then return end
            if active() then
                navigation_status="No reachable path: "..field_name
                navigation_detail=last_reason.." | "..string.format("%.1fs",os.clock()-nav_started)
            end
        end,session.diagnostics.trace("navigation"))
        if owned_path then owned_path:Destroy() end
        if current==generation then
            route_cache.restore_auto_jump()
            local timed_out=route_cache.deadline and os.clock()>=route_cache.deadline
            route_cache.busy=false
            route_cache.deadline=nil
            if session.active and navigation_status~="Destination reached" then
                local character=player.Character
                local humanoid=character and character:FindFirstChildOfClass("Humanoid")
                local root=character and character:FindFirstChild("HumanoidRootPart")
                if humanoid and root then humanoid:MoveTo(root.Position) end
                if not ok then
                    navigation_status="Navigation error"
                    navigation_detail=tostring(err):sub(1,200)
                elseif timed_out then
                    navigation_status="No reachable path: time budget reached"
                elseif not navigation_status:find("No reachable",1,true) and not navigation_status:find("unavailable",1,true)
                    and not navigation_status:find("not found",1,true) then
                    navigation_status="No reachable path: "..field_name
                end
            end
            session.diagnostics.record("navigation","end",{generation=current,field=field_name,status=navigation_status,detail=navigation_detail,elapsed_ms=math.round((os.clock()-started_at)*1000),plans=route_cache.stats.plans,replans=route_cache.stats.replans,stalls=route_cache.stats.stalls})
        end
    end)
    return current
end

-- Farm state machine: travel, gather, collect nearby tokens, convert, repeat.
-- Actual movement and tool use are ordinary Humanoid and Tool operations.
local farm_generation=0
local farm_status="Idle"
local farm_attempts=0
local farm_cycles=0
local farm_token_visits=0
local farm_running=false
local farm_tool=nil
local dig_status="Idle"
local dig_method="Not started"
local dig_inventory="Touch input not tested"
local touch_hold=nil
local dig_attempts=0
local dig_generation=0
local token_status="Idle"
local convert_at_owned_hive

session.statRefs={}
local function read_stat(name)
    local ref=session.statRefs[name]
    if ref and ref.Parent and ref.Parent.Parent==player and ref.Parent.Name=="CoreStats" and ref.Name==name then return ref.Value end
    session.statRefs[name]=nil
    for _,folder_name in ipairs({"CoreStats","Stats","leaderstats"}) do
        local stats=player:FindFirstChild(folder_name)
        local value=stats and stats:FindFirstChild(name)
        if value and (value:IsA("IntValue") or value:IsA("NumberValue")) then
            if folder_name=="CoreStats" then session.statRefs[name]=value end
            return value.Value
        end
    end
    local value=player:GetAttribute(name)
    if type(value)=="number" then return value end
    return nil
end
local function backpack_stats()
    local pollen,capacity=read_stat("Pollen"),read_stat("Capacity")
    if capacity and capacity<=0 then capacity=nil end
    if pollen==nil or capacity==nil then
        local character=player.Character
        local progress=character and character:FindFirstChild("ProgressLabel",true)
        if progress and progress:IsA("TextLabel") then
            local current,max=progress.Text:match("([%d,]+)%s*/%s*([%d,]+)%s*$")
            if pollen==nil and current then pollen=tonumber((current:gsub(",",""))) end
            if capacity==nil and max then capacity=tonumber((max:gsub(",",""))) end
        end
    end
    if capacity and capacity<=0 then capacity=nil end
    return pollen,capacity,read_stat("Honey")
end
local function release_touch()
    local hold=touch_hold
    if not hold then return end
    touch_hold=nil
    if hold.connection then hold.connection:Disconnect() end
    local ok,err=pcall(function()
        hold.service:SendTouchEvent(hold.id,Enum.UserInputState.End.Value,hold.x,hold.y)
    end)
    if not ok then
        dig_inventory="Touch release failed: "..tostring(err):sub(1,120)
    end
end
-- Both facing modes use the same target and leave walking to the gather worker.
local facing={status="Idle",next_scan=0}
do
    local F=facing
    local renderKey="AriesCameraAim_"..tostring(session)
    function F.release()
        local aim=F.cameraAim
        if aim then
            F.cameraAim=nil
            RunService:UnbindFromRenderStep(renderKey)
            if aim.mouse and UIS.MouseBehavior==Enum.MouseBehavior.LockCenter then
                UIS.MouseBehavior=aim.mouse
            end
            if aim.controls.RotationType==Enum.RotationType.CameraRelative then
                aim.controls.RotationType=aim.rotation
            end
        end
        if F.aligner then F.aligner:Destroy();F.aligner=nil end
        if F.axis then F.axis:Destroy();F.axis=nil end
        if F.humanoid and F.humanoid.Parent and F.original_rotate~=nil then
            F.humanoid.AutoRotate=F.original_rotate
        end
        F.humanoid=nil
        F.original_rotate=nil
        F.target=nil
        F.kind=nil
        F.next_scan=0
        F.status="Idle"
    end
    local function canAim(humanoid,root)
        return session.active~=false and settings.farming and not main.Visible
            and humanoid.Parent and root.Parent and humanoid.Health>0 and not root.Anchored
            and humanoid.FloorMaterial~=Enum.Material.Air and not humanoid.Sit
            and (settings.face_bubbles or settings.face_balloons)
    end
    local function cameraAvailable(camera,humanoid,root,guiService)
        return camera and (camera.CameraType==Enum.CameraType.Custom or camera.CameraType==Enum.CameraType.Follow)
            and (camera.CameraSubject==humanoid or camera.CameraSubject==root)
            and not guiService.MenuIsOpen and not UIS:GetFocusedTextBox()
            and not (UIS.KeyboardEnabled and (UIS:IsKeyDown(Enum.KeyCode.LeftAlt) or UIS:IsKeyDown(Enum.KeyCode.RightAlt)))
    end
    local function rotateCamera(aim,dt)
        local camera,root,target=aim.camera,aim.root,F.target
        if not settings.shift_lock_aim or not canAim(F.humanoid,root) or not target or not target.Parent
            or workspace.CurrentCamera~=camera or not cameraAvailable(camera,F.humanoid,root,aim.guiService) then
            F.release()
            return
        end
        local delta=target.Position-root.Position
        if delta.X*delta.X+delta.Z*delta.Z<2.25 then F.release();return end
        -- Apply shift-lock rotation after the normal camera update. Touch has no
        -- cursor to capture, and never needs a keyboard or a synthetic Shift tap.
        if aim.controls.RotationType~=Enum.RotationType.CameraRelative then
            aim.controls.RotationType=Enum.RotationType.CameraRelative
        end
        if aim.mouse and UIS.MouseBehavior~=Enum.MouseBehavior.LockCenter then
            UIS.MouseBehavior=Enum.MouseBehavior.LockCenter
        end
        -- Orbit the current focus in yaw only, preserving zoom and vertical pitch.
        local frame=camera.CFrame
        local look=frame.LookVector
        local yaw=math.atan2(look.Z*delta.X-look.X*delta.Z,look.X*delta.X+look.Z*delta.Z)
        if math.abs(yaw)<.0001 then return end
        local limit=math.rad(540)*math.min(dt,.1)
        local pivot=camera.Focus.Position
        camera.CFrame=CFrame.new(pivot)*CFrame.Angles(0,math.clamp(yaw,-limit,limit),0)*(frame-pivot)
    end
    local function beginCameraAim(humanoid,root)
        local camera,guiService=workspace.CurrentCamera,game:GetService("GuiService")
        if not cameraAvailable(camera,humanoid,root,guiService) then
            F.release();F.next_scan=os.clock()+.25
            return false
        end
        local controls=UserSettings():GetService("UserGameSettings")
        local aim={camera=camera,root=root,guiService=guiService,controls=controls,rotation=controls.RotationType}
        if UIS.MouseEnabled and UIS.KeyboardEnabled and not UIS.TouchEnabled then aim.mouse=UIS.MouseBehavior end
        F.cameraAim=aim
        F.humanoid,F.original_rotate=humanoid,humanoid.AutoRotate
        humanoid.AutoRotate=true
        RunService:BindToRenderStep(renderKey,Enum.RenderPriority.Camera.Value+1,function(dt)
            if F.cameraAim~=aim then return end
            local ok,err=pcall(rotateCamera,aim,dt)
            if not ok then
                F.release()
                F.next_scan=os.clock()+2
                F.status="Camera aim unavailable"
                session.diagnostics.record("farm","camera_aim_error",{reason=tostring(err)})
            end
        end)
        return true
    end
    local function own_balloon(model)
        for _,key in ipairs({"PlayerName","Owner","OwnerUserId","Player","UserId"}) do
            local v=model:GetAttribute(key)
            local child=model:FindFirstChild(key)
            if v==nil and child and child:IsA("ValueBase") then v=child.Value end
            if v~=nil and v~="" and v~=0 then
                return v==player or v==player.Name or v==player.UserId or v==tostring(player.UserId)
            end
        end
        return nil
    end
    F.own_balloon=own_balloon
    function F.golden(obj)
        return obj:GetAttribute("Golden")==true or obj:GetAttribute("IsGolden")==true
            or obj:GetAttribute("BalloonType")=="Golden" or obj:GetAttribute("BubbleType")=="Golden"
            or obj.Name=="GoldenBubble" or obj.Name=="Golden Bubble"
            or obj.Name=="GoldenBalloon" or obj.Name=="Golden Balloon"
    end
    local function eligible(part,root,cf,size,kind)
        if not part or not part.Parent or not part:IsA("BasePart") then return nil end
        local delta=part.Position-root.Position
        local distance=Vector2.new(delta.X,delta.Z).Magnitude
        if distance<1.5 then return nil end
        if (kind=="Bubble" and math.abs(delta.Y)>8) or delta.Y< -8 then return nil end
        local q=cf:PointToObjectSpace(Vector3.new(part.Position.X,root.Position.Y,part.Position.Z))
        if math.abs(q.X)>size.X*.5 or math.abs(q.Z)>size.Z*.5 then return nil end
        return distance
    end
    local function scan(root,cf,size)
        local best,kind,best_score
        local tide=settings.tide_popper and F.tide
        -- Score directions in the existing facing scan. A sector with several
        -- aligned targets can beat the nearest single bubble in another direction.
        local lanes=tide and tide.enabled and {} or nil
        local function consider(part,category,model)
            local distance=eligible(part,root,cf,size,category)
            if not distance then return end
            if lanes then
                local bubble=category=="Bubble"
                local own=bubble and own_balloon(model)
                if bubble and own==false then return end
                local delta=part.Position-root.Position
                local bin=math.floor(math.atan2(delta.Z,delta.X)*12/math.pi+.5)%24
                local lane=lanes[bin] or {score=0,top=0}
                lanes[bin]=lane
                local value=bubble and (tide.surge and 2 or 3) or (tide.surge and 5 or 1)
                if own then value*=1.2 end
                if F.golden(model) or (part~=model and F.golden(part)) then
                    if bubble then value*=2
                    elseif not tide.blessing or tide.blessing<14400 then value*=1.8 end
                end
                value*=24/(24+distance)
                if part==F.target then value*=1.12 end
                lane.score+=value
                if value>lane.top then lane.top,lane.part,lane.kind=value,part,category end
                return
            end
            -- Near bubbles get a small preference; retain a valid current
            -- target unless a meaningfully better one appears.
            local score=distance+(category=="Balloon" and 3 or 0)-(part==F.target and 4 or 0)
            if not best_score or score<best_score then best,kind,best_score=part,category,score end
        end
        if settings.face_bubbles then
            local particles=workspace:FindFirstChild("Particles")
            if particles then
                for _,obj in ipairs(particles:GetChildren()) do
                    if obj.Name=="Bubble" or (lanes and (obj.Name=="GoldenBubble" or obj.Name=="Golden Bubble")) then
                        if obj:IsA("BasePart") then consider(obj,"Bubble",obj)
                        elseif obj:IsA("Model") then consider(obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart",true),"Bubble",obj) end
                    end
                end
            end
        end
        if settings.face_balloons then
            local balloons=workspace:FindFirstChild("Balloons")
            local field_balloons=balloons and balloons:FindFirstChild("FieldBalloons")
            if field_balloons then
                for _,model in ipairs(field_balloons:GetChildren()) do
                    if own_balloon(model) then
                        local body=model:FindFirstChild("BalloonBody") or model:FindFirstChild("BalloonRoot")
                        if not body or not body:IsA("BasePart") then body=model:FindFirstChildWhichIsA("BasePart",true) end
                        consider(body,"Balloon",model)
                    end
                end
            end
        end
        if lanes then
            for bin,lane in pairs(lanes) do
                local left,right=lanes[(bin-1)%24],lanes[(bin+1)%24]
                local score=lane.score+.35*((left and left.score or 0)+(right and right.score or 0))
                if not best_score or score>best_score then best,kind,best_score=lane.part,lane.kind,score end
            end
        end
        return best,kind
    end
    function F.update(humanoid,root,cf,size)
        if not canAim(humanoid,root) then F.release();return end
        if (F.humanoid and F.humanoid~=humanoid)
            or (F.cameraAim and (not settings.shift_lock_aim or F.cameraAim.root~=root or F.cameraAim.camera~=workspace.CurrentCamera))
            or (F.aligner and (settings.shift_lock_aim or F.aligner.Parent~=root
                or F.axis.Parent~=root or F.aligner.Attachment0~=F.axis)) then F.release() end
        local now=os.clock()
        local enabled=F.kind=="Bubble" and settings.face_bubbles or F.kind=="Balloon" and settings.face_balloons
        if now>=F.next_scan or (F.target and (not enabled or not eligible(F.target,root,cf,size,F.kind))) then
            F.target,F.kind=scan(root,cf,size)
            F.next_scan=now+((F.tide and F.tide.surge) and .22 or .35)
        end
        if not F.target then
            if F.humanoid then F.release();F.next_scan=now+.35 end
            return
        end
        local distance=eligible(F.target,root,cf,size,F.kind)
        if not distance then F.release();return end
        local prefix=(F.tide and F.tide.enabled) and "Tide aim · " or "Facing "
        if not F.humanoid then
            -- Do not override another system's existing orientation mover.
            if root:FindFirstChildWhichIsA("BodyGyro") or root:FindFirstChildWhichIsA("AlignOrientation") then
                F.release();F.next_scan=now+.35;return
            end
        end
        if settings.shift_lock_aim then
            if not F.cameraAim and not beginCameraAim(humanoid,root) then return end
            F.status="Shift Lock | "..prefix..F.kind
            return
        end
        local point=F.target.Position
        local goal=Vector3.new(point.X,root.Position.Y,point.Z)
        if not F.aligner then
            -- PrimaryAxisLookAt points the attachment's X axis at the goal.
            -- Map that axis to the character's forward direction (local -Z).
            local axis=Instance.new("Attachment")
            F.axis=axis
            axis.Name="AriesFacingAxis"
            axis.Axis=Vector3.new(0,0,-1)
            axis.Parent=root
            local aligner=Instance.new("AlignOrientation")
            F.aligner=aligner
            aligner.Name="AriesFacing"
            aligner.Mode=Enum.OrientationAlignmentMode.OneAttachment
            aligner.AlignType=Enum.AlignType.PrimaryAxisLookAt
            aligner.Attachment0=axis
            aligner.LookAtPosition=goal
            aligner.RigidityEnabled=false
            aligner.MaxTorque=30000
            aligner.MaxAngularVelocity=math.rad(720)
            aligner.Responsiveness=30
            F.humanoid=humanoid
            F.original_rotate=humanoid.AutoRotate
            humanoid.AutoRotate=false
            aligner.Parent=root
        else
            F.aligner.LookAtPosition=goal
        end
        F.status=prefix..F.kind
    end
end
local function release_collector()
    facing.release()
    release_touch()
    if farm_tool then
        local tool=farm_tool
        farm_tool=nil
        pcall(function() tool:Deactivate() end)
    end
end
local function stop_farming()
    if farm_running then session.diagnostics.record("farm","stop",{id=farm_generation,status=farm_status}) end
    session.farm_after_claim=false
    if farm_running and session.metrics then session.metrics.finish() end
    local was_running=farm_running
    farm_generation+=1
    farm_running=false
    settings.farming=false
    release_collector()
    if was_running then cancel_navigation() end
    farm_status="Stopped"
    token_status="Idle"
end
local function farm_active(id)
    return session.active and farm_running and settings.farming and id==farm_generation
end
-- A stationary touch is held through the normal game input path.
-- No guessed collection remotes or repeated collector activation.
local function open_touch_point()
    local camera=workspace.CurrentCamera
    if not camera then return nil,nil,"Camera unavailable" end
    local viewport=camera.ViewportSize
    if viewport.X<100 or viewport.Y<100 then return nil,nil,"Viewport unavailable" end
    local candidates={{.56,.57},{.48,.56},{.64,.53},{.43,.48},{.56,.42}}
    for _,fraction in ipairs(candidates) do
        local x=math.floor(viewport.X*fraction[1])
        local y=math.floor(viewport.Y*fraction[2])
        local ok,objects=pcall(function() return pg:GetGuiObjectsAtPosition(x,y) end)
        if ok then
            local blocked=false
            for _,object in ipairs(objects) do
                if object:IsA("GuiButton") or object:IsA("TextBox") or object.Active
                    or object.BackgroundTransparency<.95 then
                    blocked=true
                    break
                end
            end
            if not blocked then return x,y end
        end
    end
    return nil,nil,"No clear game-world touch point"
end

local function dig_once(character,humanoid)
    if not character or character~=player.Character or humanoid.Health<=0 then
        release_touch()
        return false,"Character unavailable",false
    end
    if main.Visible then
        release_touch()
        return false,"Minimize Aries to resume touch hold",false
    end
    if touch_hold and touch_hold.character~=character then release_touch() end
    if touch_hold then
        local hold=touch_hold
        local detail=hold.observed and
            (hold.processed and "Touch received by UI" or "Game-world touch observed")
            or "Touch sent; no matching input observed"
        dig_inventory=detail.." | "..hold.x..", "..hold.y
        return true,detail,false
    end
    local x,y,why=open_touch_point()
    if not x then dig_inventory=why;return false,why,false end
    local got,service=pcall(function() return game:GetService("VirtualInputManager") end)
    if not got or not service then
        dig_inventory="VirtualInputManager unavailable"
        return false,dig_inventory,false
    end
    local hold={service=service,id=1,x=x,y=y,character=character,observed=false}
    hold.connection=UIS.InputBegan:Connect(function(input,processed)
        if input.UserInputType==Enum.UserInputType.Touch and
            (Vector2.new(input.Position.X,input.Position.Y)-Vector2.new(x,y)).Magnitude<=45 then
            hold.observed=true
            hold.processed=processed
        end
    end)
    touch_hold=hold
    local ok,err=pcall(function()
        service:SendTouchEvent(hold.id,Enum.UserInputState.Begin.Value,x,y)
    end)
    if not ok then
        hold.connection:Disconnect()
        touch_hold=nil
        dig_inventory="Touch API error: "..tostring(err):sub(1,140)
        return false,dig_inventory,false
    end
    dig_inventory="Touch down sent | "..x..", "..y.." | Waiting for input observation"
    return true,"Holding touch",true
end

local function stop_dig_test()
    dig_generation+=1
    release_touch()
    settings.dig_test=false
    if dig_status~="Idle" then dig_status="Stopped" end
end

local function start_dig_test()
    if not session.active then return end
    stop_farming()
    stop_hive_claim()
    cancel_navigation()
    release_touch()
    dig_generation+=1
    local id=dig_generation
    dig_attempts=0
    dig_method="Touch hold"
    dig_status="Starting stationary touch test"
    dig_inventory="Waiting for touch API"
    local initial_pollen=backpack_stats()
    local reopen=main.Visible
    main.Visible=false
    task.spawn(function()
        task.wait(.4)
        local started=os.clock()
        local ok,err=pcall(function()
            while session.active and settings.dig_test and id==dig_generation and os.clock()-started<12 do
                local character=player.Character
                local humanoid=character and character:FindFirstChildOfClass("Humanoid")
                if not humanoid or humanoid.Health<=0 then
                    release_touch()
                    dig_status="Waiting for character"
                else
                    local held,method,new_hold=dig_once(character,humanoid)
                    dig_method=method
                    if new_hold then dig_attempts+=1 end
                    dig_status=method.." | Holds: "..dig_attempts
                    local pollen=backpack_stats()
                    if pollen~=nil and initial_pollen~=nil then
                        dig_status=dig_status.." | Pollen change: "..string.format("%+.0f",pollen-initial_pollen)
                    else
                        dig_status=dig_status.." | Pollen stat unavailable"
                    end
                    if not held and not main.Visible then break end
                end
                task.wait(.25)
            end
        end)
        if id~=dig_generation then return end
        release_touch()
        settings.dig_test=false
        dig_status=ok and ("Finished | "..dig_status) or ("Touch test error: "..tostring(err):sub(1,120))
        if session.active and reopen then main.Visible=true end
    end)
end

local function wait_farm_navigation(id,nav_id,timeout)
    if not nav_id then return false,"Navigation unavailable" end
    local deadline=os.clock()+timeout
    while farm_active(id) and generation==nav_id and os.clock()<deadline do
        if not route_cache.busy then
            return navigation_status=="Destination reached",navigation_status
        end
        task.wait(.1)
    end
    if farm_active(id) and generation==nav_id then cancel_navigation() end
    return false,"Navigation cancelled or timed out"
end
local function inside_farm(cf,size,point,margin)
    local p=cf:PointToObjectSpace(point)
    return math.abs(p.X)<=math.max(1,size.X*.5-margin)
        and math.abs(p.Z)<=math.max(1,size.Z*.5-margin)
        and math.abs(p.Y)<=math.max(6,size.Y/2+3)
end
local function farm_floor(cf,size,point,params,root_height,ground_y)
    local y=ground_y or cf.Position.Y
    local hit=workspace:Raycast(Vector3.new(point.X,y+6,point.Z),
        Vector3.new(0,-12,0),params)
    if not hit or hit.Normal.Y<.5 or decorative_surface(hit.Instance)
        or math.abs(hit.Position.Y-y)>5 then return nil end
    local p=hit.Position+Vector3.new(0,root_height,0)
    if inside_farm(cf,size,p,2.5) then return p end
end
local function clear_farm_walk(root,target,params)
    local delta=target-root.Position
    if math.abs(delta.Y)>5 then return false end
    local direction=Vector3.new(delta.X,0,delta.Z)
    if direction.Magnitude<.5 then return true end
    return not workspace:Blockcast(CFrame.new(root.Position+Vector3.new(0,.75,0)),Vector3.new(2.2,1.8,2.2),delta,params)
end
local function make_farm_pattern(cf,size,params,root_height,ground_y)
    local points={}
    local rows=math.clamp(math.ceil(size.Z/13),3,8)
    local cols=math.clamp(math.ceil(size.X/13),3,8)
    for row=1,rows do
        local z=((row-1)/(rows-1)-.5)*math.max(1,size.Z-10)
        for i=1,cols do
            local col=row%2==1 and i or cols-i+1
            local x=((col-1)/(cols-1)-.5)*math.max(1,size.X-10)
            local p=farm_floor(cf,size,cf:PointToWorldSpace(Vector3.new(x,0,z)),params,root_height,ground_y)
            if p then table.insert(points,p) end
        end
    end
    return points
end
-- Farm region and sprinkler lifecycle. Coordinates are local to the
-- actual FlowerZone, so rotated fields and unequal sides work naturally.
local farm_region={positions={"Center","North","Northeast","East","Southeast","South","Southwest","West","Northwest"}}
-- Reorder the same floor-checked points in field space. No extra raycasts
-- when Adaptive changes strategy or the user switches during a run.
function farm_region.orderPattern(points,cf,size,mode)
    if mode=="Stationary" then return {} end
    if mode=="Balanced" or #points<2 then return points end
    local ordered={}
    local cols=math.clamp(math.ceil(size.X/13),3,8)
    local rows=math.clamp(math.ceil(size.Z/13),3,8)
    for index,p in ipairs(points) do
        local q=cf:PointToObjectSpace(p)
        local x=q.X/math.max(1,size.X-10)+.5
        local z=q.Z/math.max(1,size.Z-10)+.5
        local col=math.round(x*(cols-1))
        local row=math.round(z*(rows-1))
        local key
        if mode=="Bubble" then
            -- Sweep across the rows in alternating columns.
            key=col*rows+(col%2==0 and row or rows-1-row)
        else
            -- Search from the center outward, visiting each square ring in order.
            local u,v=col-(cols-1)*.5,row-(rows-1)*.5
            local radius=math.max(math.abs(u),math.abs(v))
            key=radius*16+math.atan2(v,u)
        end
        ordered[#ordered+1]={p=p,key=key,index=index}
    end
    table.sort(ordered,function(a,b)
        if a.key==b.key then return a.index<b.index end
        return a.key<b.key
    end)
    local out={}
    -- Stay close to the center between balloons, but retain a fallback for
    -- sparse grids. A visible own balloon can still pull us across the region.
    local limit=mode=="Balloon" and math.min(9,#ordered) or #ordered
    for i=1,limit do out[i]=ordered[i].p end
    return out
end
function farm_region.near(cf,size,index)
    local axis=({{0,0},{0,-1},{1,-1},{1,0},{1,1},{0,1},{-1,1},{-1,0},{-1,-1}})[index]
    local w,d=math.min(size.X,36),math.min(size.Z,36)
    return cf*CFrame.new(axis[1]*(size.X-w)*.5,0,axis[2]*(size.Z-d)*.5),Vector3.new(w,size.Y,d)
end
do
    local names={"NW","NE","SW","SE"}
    local offsets={{-1,-1},{1,-1},{-1,1},{1,1}}
    local sprinkler_counts={
        ["Basic Sprinkler"]=1,["Silver Soakers"]=2,["Golden Gushers"]=3,
        ["Diamond Drenchers"]=4,["The Supreme Saturator"]=1
    }
    local function horizontal(a,b)
        return Vector2.new(a.X-b.X,a.Z-b.Z).Magnitude
    end
    local function active(id,character,humanoid,root)
        return farm_active(id) and player.Character==character and root.Parent~=nil and humanoid.Health>0
    end
    local function walk(id,character,humanoid,root,point,full_cf,full_size,params)
        if not active(id,character,humanoid,root) or not inside_farm(full_cf,full_size,point,1) then return false end
        local function near()
            return horizontal(root.Position,point)<=2 and math.abs(root.Position.Y-point.Y)<=3
        end
        if near() then return true end
        if not clear_farm_walk(root,point,params) then
            local nav_id=generation
            local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=false,WaypointSpacing=4})
            local ok=session.diagnostics.compute(path,root.Position,point,"anchor")
            local waypoints=ok and path.Status==Enum.PathStatus.Success and path:GetWaypoints() or nil
            path:Destroy()
            if not active(id,character,humanoid,root) or nav_id~=generation or not waypoints then return false end
            for _,wp in ipairs(waypoints) do
                if not inside_farm(full_cf,full_size,wp.Position,0) then return false end
            end
            for _,wp in ipairs(waypoints) do
                if not active(id,character,humanoid,root) or nav_id~=generation then return false end
                if wp.Action==Enum.PathWaypointAction.Jump then return false end
                if not walk_segment(humanoid,root,wp.Position,nav_id,5,nil,4) then return false end
            end
            return near()
        end
        local nav_id=generation
        local timeout=math.clamp(horizontal(root.Position,point)/math.max(humanoid.WalkSpeed,1)+3,4,12)
        local reached=walk_segment(humanoid,root,point,nav_id,timeout,function()
            return not active(id,character,humanoid,root) or not inside_farm(full_cf,full_size,root.Position,0)
        end,3)
        if active(id,character,humanoid,root) and nav_id==generation then humanoid:MoveTo(root.Position) end
        return reached and near()
    end
    local function bounds(cf,size,q)
        if q==0 then return cf,size end
        local offset=offsets[q]
        return cf*CFrame.new(offset[1]*size.X*.25,0,offset[2]*size.Z*.25),
            Vector3.new(size.X*.5,size.Y,size.Z*.5)
    end
    local function center_point(cf,size,root,params,root_height,ground_y)
        local best,best_distance
        for _,offset in ipairs({{0,0},{-.23,0},{.23,0},{0,-.23},{0,.23},{-.23,-.23},{.23,.23},{-.23,.23},{.23,-.23}}) do
            local sample=cf:PointToWorldSpace(Vector3.new(offset[1]*size.X,0,offset[2]*size.Z))
            local p=farm_floor(cf,size,sample,params,root_height,ground_y)
            if p then
                local d=horizontal(root.Position,p)+(clear_farm_walk(root,p,params) and 0 or 1000)
                if not best_distance or d<best_distance then best,best_distance=p,d end
            end
        end
        return best,best_distance
    end
    local function equipped()
        if settings.sprinkler_type~="Auto" then return settings.sprinkler_type end
        local name=player:GetAttribute("EquippedSprinkler")
        if sprinkler_counts[name] then return name end
        for _,folder in ipairs({player,player:FindFirstChild("CoreStats") or player,player:FindFirstChild("Stats") or player}) do
            for _,key in ipairs({"EquippedSprinkler","Sprinkler"}) do
                local value=folder:FindFirstChild(key)
                if value and value:IsA("StringValue") and sprinkler_counts[value.Value] then return value.Value end
            end
        end
        return nil
    end
    local function owner_state(object)
        for _,key in ipairs({"Owner","Player","OwnerUserId","UserId"}) do
            local v=object:GetAttribute(key)
            local child=object:FindFirstChild(key)
            if v==nil and child and child:IsA("ValueBase") then v=child.Value end
            if v~=nil and v~="" and v~=0 then
                if v==player or v==player.Name or v==player.UserId or v==tostring(player.UserId) then return true end
                return false
            end
        end
        return nil
    end
    local function gadgets()
        local results={}
        local folder=workspace:FindFirstChild("Gadgets")
        if not folder then return results end
        for _,obj in ipairs(folder:GetChildren()) do
            local kind=obj:GetAttribute("SprinklerType") or obj.Name
            if not sprinkler_counts[kind] and type(kind)=="string" then
                for known in pairs(sprinkler_counts) do
                    if normalize_name(kind):gsub("s$","")==normalize_name(known):gsub("s$","") then kind=known;break end
                end
            end
            if sprinkler_counts[kind] then
                local base=obj:FindFirstChild("Base",true)
                local point
                if base and base:IsA("BasePart") then point=base.Position
                elseif obj:IsA("Model") then point=obj:GetPivot().Position
                elseif obj:IsA("BasePart") then point=obj.Position end
                if point then results[obj]={pos=point,kind=kind,owner=owner_state(obj)} end
            end
        end
        return results
    end
    local function positions(cf,size,count,params,root_height,ground_y)
        local patterns={
            [1]={{0,0}},
            [2]={{-.30,-.30},{.30,.30}},
            [3]={{-.30,-.30},{.30,-.30},{0,.30}},
            [4]={{-.30,-.30},{.30,-.30},{.30,.30},{-.30,.30}}
        }
        local result={}
        for _,pair in ipairs(patterns[count]) do
            local p=farm_floor(cf,size,cf:PointToWorldSpace(Vector3.new(pair[1]*size.X,0,pair[2]*size.Z)),params,root_height,ground_y)
            if p then table.insert(result,p) end
        end
        return result
    end
    function farm_region.prepare(state,id,character,humanoid,root,full_cf,full_size,params,root_height,ground_y)
        local q=state.quadrant
        if q==nil then
            if settings.near_position or not settings.anchor then q=0
            elseif settings.quadrant~=0 then q=settings.quadrant
            else
                local best_distance
                for index=1,4 do
                    local cf,size=bounds(full_cf,full_size,index)
                    local point,distance=center_point(cf,size,root,params,root_height,ground_y)
                    if point and (not best_distance or distance<best_distance) then q,best_distance=index,distance end
                end
                if q==nil then q=0;state.anchor_fallback=true end
            end
            state.quadrant=q
        end
        local cf,size=bounds(full_cf,full_size,q)
        state.label=q==0 and (state.anchor_fallback and "Whole field (anchor unavailable)" or "Whole field") or names[q]
        if settings.near_position then
            cf,size=farm_region.near(full_cf,full_size,settings.field_position)
            state.label="Near "..farm_region.positions[settings.field_position]
        end
        if not inside_farm(cf,size,root.Position,2.5) then
            local point=center_point(cf,size,root,params,root_height,ground_y)
            farm_status="Walking to "..state.label.." anchor"
            if not point or not walk(id,character,humanoid,root,point,full_cf,full_size,params)
                or not inside_farm(cf,size,root.Position,0) then
                if settings.near_position or settings.quadrant~=0 then return nil,nil,"Could not reach "..state.label.." anchor" end
                if not active(id,character,humanoid,root) then return nil,nil,"Stopped" end
                if not inside_farm(full_cf,full_size,root.Position,0) then return nil,nil,"Outside field" end
                state.quadrant=0;state.anchor_fallback=true;state.label="Whole field (anchor unavailable)"
                cf,size=full_cf,full_size
            end
        end
        if not settings.sprinklers then state.sprinkler_status="Sprinklers off";return cf,size end
        if not active(id,character,humanoid,root) then return nil,nil,"Stopped" end
        local kind=equipped() or state.detected_type
        local count=sprinkler_counts[kind] or 1
        local current=gadgets()
        state.placed=state.placed or {}
        local placed={}
        for obj,data in pairs(current) do
            if (data.owner==true or (state.placed[obj] and data.owner~=false))
                and (not kind or kind==data.kind)
                and inside_farm(cf,size,data.pos,0) then
                placed[obj]=true
                if not kind then kind=data.kind end
            end
        end
        state.placed=placed
        count=sprinkler_counts[kind] or 1
        local observed=0
        for _ in pairs(placed) do observed+=1 end
        if observed>=count then state.sprinkler_status="Sprinklers "..observed.."/"..count;return cf,size end
        -- Do not repeatedly send requests when the server does not confirm
        -- placement. Retry only after a later field entry and a cooldown.
        if os.clock()<(state.retry_after or 0) then return cf,size end
        release_collector()
        local attempted=0
        while observed<count and attempted<4 and active(id,character,humanoid,root) do
            local points=positions(cf,size,count,params,root_height,ground_y)
            local best,best_score
            current=gadgets()
            for _,point in ipairs(points) do
                local nearest=math.huge
                for obj,data in pairs(current) do
                    if state.placed[obj] or inside_farm(cf,size,data.pos,0) then
                        nearest=math.min(nearest,horizontal(point,data.pos))
                    end
                end
                local score=math.min(nearest,30)-horizontal(root.Position,point)*.2
                if nearest>=7
                    and (not best_score or score>best_score) then best,best_score=point,score end
            end
            if not best then state.sprinkler_status="No clear sprinkler spot";break end
            farm_status="Placing sprinklers | "..state.label.." | "..observed.."/"..count
            if not walk(id,character,humanoid,root,best,full_cf,full_size,params) then
                state.sprinkler_status="Sprinkler spot unreachable";break
            end
            task.wait(.25)
            if not active(id,character,humanoid,root) or not settings.sprinklers or
                not inside_farm(cf,size,root.Position,1) or humanoid.FloorMaterial==Enum.Material.Air then break end
            local before=gadgets()
            local at=root.Position
            attempted+=1
            local function ready()
                return settings.sprinklers and active(id,character,humanoid,root) and horizontal(root.Position,at)<3
                    and inside_farm(cf,size,Vector3.new(root.Position.X,at.Y,root.Position.Z),1)
            end
            local function jump()
                if not ready() or humanoid.FloorMaterial==Enum.Material.Air then return false end
                local untilTime=os.clock()+.65
                repeat
                    humanoid.Jump=true
                    RunService.Heartbeat:Wait()
                    if not ready() then return false end
                    if root.Position.Y>at.Y+.45 then return true end
                until os.clock()>=untilTime
                return false
            end
            local function placement()
                for obj,data in pairs(gadgets()) do
                    local old=before[obj]
                    local fresh=not old or horizontal(old.pos,data.pos)>1
                    if fresh and data.owner~=false and horizontal(at,data.pos)<=9
                        and inside_farm(full_cf,full_size,Vector3.new(data.pos.X,at.Y,data.pos.Z),0) then
                        return obj,data.kind
                    end
                end
            end
            local function keyOne()
                local input=game:GetService("UserInputService")
                if input:GetFocusedTextBox() or main.Visible or not ready() then return false,"Input unavailable" end
                local vim=game:GetService("VirtualInputManager")
                if not jump() then return false,"Sprinkler jump unavailable" end
                if input:GetFocusedTextBox() or main.Visible or not ready() then return false,"Cancelled" end
                vim:SendKeyEvent(true,Enum.KeyCode.One,false,game)
                task.wait(.09)
                vim:SendKeyEvent(false,Enum.KeyCode.One,false,game)
                return true,"Slot 1 key"
            end
            local found,found_kind,why
            for pass=1,2 do
                local sent
                if pass==1 then
                    sent,why=session.clickAction("sprinkler","Sprinkler Builder",ready,jump)
                else
                    local deadline=os.clock()+2
                    while ready() and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<deadline do task.wait(.05) end
                    if not ready() then break end
                    found,found_kind=placement()
                    if found then break end
                    local ok
                    ok,sent,why=pcall(keyOne)
                    if not ok then why=tostring(sent):sub(1,100);sent=false end
                end
                -- InputBegan can be missed on mobile. Check the field even if the UI
                -- never acknowledged the tap, before sending another slot action.
                local deadline=os.clock()+((sent or (why and why:find("Input missed"))) and 3.5 or .35)
                repeat
                    found,found_kind=placement()
                    if found or not active(id,character,humanoid,root) or not settings.sprinklers then break end
                    task.wait(.12)
                until os.clock()>=deadline
                session.diagnostics.record("farm","sprinkler_attempt",{method=pass==1 and "tap" or "key1",
                    sent=sent,detail=why,confirmed=found~=nil,kind=found_kind,slot=1})
                if found or not ready() then break end
            end
            if not active(id,character,humanoid,root) then return nil,nil,"Stopped" end
            if not found then
                state.sprinkler_status="Slot 1 unconfirmed | "..tostring(why)
                break
            end
            state.placed[found]=true
            observed+=1
            kind=found_kind or kind
            state.detected_type=kind
            count=sprinkler_counts[kind] or 1
            state.sprinkler_status="Sprinklers "..observed.."/"..count
            if observed<count then task.wait(2.5) end
        end
        if observed<count then state.retry_after=os.clock()+60 end
        if not state.sprinkler_status then state.sprinkler_status="Placement pending" end
        return cf,size
    end
end

-- Priority levels are configurable per token family. Unknown textures
-- retain the old proximity-based collection behavior.
-- Asset identifiers from public BSS decal metadata and community token lists;
-- these can change between game versions.
-- Public decal and item metadata, plus observed collectible texture identifiers.
-- Distinct appearances get distinct settings. When variants share an image,
-- group them until the client exposes a reliable distinction.
local token_entries={
    {"1629547638","Token Link","Boosts",500,locked=true},
    {"1472256444","Baby Love","Boosts",150},
    {"253828517","Melody","Boosts",150},
    {"1629649299","Focus","Boosts",100},
    {"65867881","Haste / Haste+ / Pollen Boost / Rage+","Boosts",100},
    {"1442863423","Blue Boost","Boosts",100},
    {"1442859163","Red Boost","Boosts",100},
    {"3877732821","White Boost","Boosts",100},
    {"2000457501","Inspire","Boosts",150},
    {"1442700745","Rage","Boosts",100},
    {"4528208186","Flame Fuel","Boosts",100},
    {"2652424740","Festive Blessing","Boosts",100},
    {"2652364563","Beesmas Cheer","Boosts",100},
    {"1442725244","Bomb (Red / Blue / Buzz)","Bombs & marks",40},
    {"1442764904","Bomb+ (Red / Blue / Buzz)","Bombs & marks",40},
    {"1874692303","Blue Bomb Sync","Bombs & marks",100},
    {"1874704640","Red Bomb Sync","Bombs & marks",100},
    {"2499514197","Honey Mark / Honey Mark+","Bombs & marks",100},
    {"2499540966","Pollen Mark / Pollen Mark+","Bombs & marks",100},
    {"6077288982","Festive Mark","Bombs & marks",100},
    {"8173559749","Target Practice / Precise Mark","Bombs & marks",100},
    {"4528379338","Mark Surge","Bombs & marks",100},
    {"1671281844","Beamstorm","Bee abilities",100},
    {"8083436978","Inflate Balloons","Bee abilities",100},
    {"8083943936","Surprise Party","Bee abilities",100},
    {"4528414666","Summon Frog","Bee abilities",100},
    {"3582519526","Tornado","Bee abilities",100},
    {"4519523935","Triangulate","Bee abilities",100},
    {"4519549299","Inferno","Bee abilities",100},
    {"4889322534","Fuzz Bombs","Bee abilities",100},
    {"4889470194","Pollen Haze","Bee abilities",100},
    {"5877998606","Mind Hack","Bee abilities",100},
    {"5877939956","Glitch / Smile / Map Corruption","Bee abilities",100},
    {"1839454544","Gumdrop Barrage / Gummy Storm","Bee abilities",100},
    {"2319083910","Impale","Bee abilities",100},
    {"3582501342","Rain Cloud / Rain Call","Bee abilities",100},
    {"1753904608","Tabby Love","Bee abilities",100},
    {"1104415222","Scratch / Bond","Bee abilities",100},
    {"2319100769","Fetch","Bee abilities",100},
    {"1874564120","Pulse / Festive Gift / Snowglobe Shake / Test Station / Mark","Bee abilities",100},
    {"177997841","Bear Morph / Glob","Morphs",150},
    {"1472425802","Brown Bear Morph","Morphs",150},
    {"1472491940","Black Bear Morph","Morphs",150},
    {"1472532912","Polar Bear Morph","Morphs",150},
    {"1472580249","Panda Bear Morph","Morphs",150},
    {"1489734171","Science Bear Morph","Morphs",150},
    {"2032949183","Mother Bear Morph","Morphs",150},
    {"2305425690","Puppy Love","Bee abilities",100},
    {"1472135114","Honey Gift","Bee gifts",40,{"1472108387"},true},
    {"2028453802","Blueberry Gift","Bee gifts",45,{},true},
    {"2028574353","Fetch Treat","Bee gifts",45,{},true},
}
local token_catalog={}
local token_priority={}
local token_enabled={}
for _,entry in ipairs(token_entries) do
    local id=entry[1]
    token_catalog[id]=entry
    local saved=type(config_store.data.tokens)=="table" and config_store.data.tokens[id]
    local weight=type(saved)=="table" and saved.weight
    token_priority[id]=type(weight)=="number" and weight==weight and math.abs(weight)<math.huge
        and math.clamp(math.floor(weight+.5),1,200) or entry[4]
    if entry.locked then token_priority[id]=entry[4] end
    token_enabled[id]=not (type(saved)=="table" and saved.enabled==false)
    entry.blue=not (entry[2]:match("^Red ") or entry[2]:match("^White ") or entry[2]:find("Precise")
        or entry[2]=="Flame Fuel" or entry[2]=="Inferno")
    entry.dupe=entry.blue and not (type(saved)=="table" and saved.dupe==false)
    entry.priority=entry.locked or type(saved)=="table" and saved.priority==true
    for _,alias in ipairs(entry[5] or {}) do token_catalog[alias]=entry end
end
local function token_decal(item)
    local front=item:FindFirstChild("FrontDecal")
    if front and front:IsA("Decal") and front.Texture~="" then return front end
    return item:FindFirstChildWhichIsA("Decal",true)
end
local function token_asset(texture)
    if type(texture)~="string" then return nil end
    return texture:match("^rbxassetid://(%d+)$")
        or texture:match("[?&]id=(%d+)")
        or texture:match("^(%d+)$")
end
local function bee_gift_source(item)
    -- Generic honey/fruit/treat art is also used by non-bee drops.
    -- Require explicit source metadata rather than guessing by texture.
    for _,key in ipairs({"Source","SourceType","Ability","AbilityName","Origin"}) do
        local value=item:GetAttribute(key)
        local child=item:FindFirstChild(key)
        if value==nil and child and child:IsA("StringValue") then value=child.Value end
        if type(value)=="string" then
            local source=normalize_name(value)
            if source:find("honeygift",1,true) or source:find("blueberrygift",1,true)
                or source:find("festivegift",1,true) or source:find("fetch",1,true)
                or source=="bee" or source=="beeability" then return true end
        end
    end
    return false
end
-- All farm targets compete in one scan. Elevated effects are projected onto the
-- selected patch before any movement is issued by the gather worker.
do
    local boosts={["1442863423"]=true,["1442859163"]=true,["3877732821"]=true}
    local effects={
        bubble={"farm_bubbles","Bubble",143},fuzzbomb={"farm_fuzz","Fuzz bomb",118},
        dustbunny={"farm_fuzz","Fuzz bomb",118},pollenmark={"farm_marks","Pollen mark",74},
        honeymark={"farm_marks","Honey mark",74},mark={"farm_marks","Mark",74},
        shower={"farm_showers","Shower",165},showermark={"farm_showers","Shower",165},
    }
    local function part(obj)
        if obj:IsA("BasePart") or obj:IsA("Attachment") then return obj end
        if obj:IsA("Model") then return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart",true) end
        return obj:FindFirstChildWhichIsA("BasePart",true)
    end
    local function public(obj)
        local owner=obj:FindFirstChild("Owner")
        local who=owner and owner:IsA("ValueBase") and owner.Value or obj:GetAttribute("Owner") or obj:GetAttribute("OwnerUserId")
        if who and who~=0 and who~="" and who~=player and who~=player.Name and tostring(who)~=tostring(player.UserId) then return false end
        return obj.Name=="C" or obj.Name==player.Name or not Players:FindFirstChild(obj.Name)
    end
    -- Read the same live TileGrid as nectar tracking. Rebuild each scan so a
    -- refreshed or removed buff cannot leave a stale bonus on future tokens.
    local buffNames={}
    for _,entry in ipairs(token_entries) do
        if entry[3]=="Boosts" and entry[2]~="Token Link" then
            for name in entry[2]:gmatch("[^/]+") do buffNames[normalize_name(name)]=entry[1] end
        end
    end
    local petalNames={petal="petal",petals="petal",bloompetal="petal",petaltoken="petal",petalbuff="petal"}
    for _,color in ipairs({"red","blue","white","scarlet","cyan","grey","gray","black","yellow","green",
        "pink","violet","merigold","marigold","periwinkle","orange","purple"}) do
        local id=(color=="gray" and "grey" or color=="merigold" and "marigold" or color).."petal"
        for _,name in ipairs({color.."petal",color.."petals","petal"..color,"bloompetal"..color,
            color.."bloompetal",color.."petalbuff",color.."petaltoken"}) do petalNames[name]=id end
    end
    local function petalId(obj,namedFolder)
        local name=normalize_name(obj.Name)
        local id=petalNames[name]
        if not id and not namedFolder and not obj:GetAttribute("PetalColor") then
            local tag=obj:GetAttribute("TokenType") or obj:GetAttribute("Type")
            if type(tag)=="string" then id=petalNames[normalize_name(tag)] end
            if not id then return end
        end
        if name=="petalshuriken" or name=="petalplanter" then return end
        local color=obj:GetAttribute("PetalColor") or obj:GetAttribute("ColorName") or (namedFolder and obj.Name)
        if type(color)=="string" then
            local n=normalize_name(color)
            return petalNames[n.."petal"] or petalNames[n] or id or "petal"
        end
        return id or "petal"
    end
    local function timer(tile,secondsMax)
        local remaining=tile:GetAttribute("TimeLeft") or tile:GetAttribute("Remaining")
        local duration=tile:GetAttribute("Duration")
        if type(remaining)=="number" and type(duration)=="number" and duration>0 then
            return math.clamp(remaining/duration,0,1)
        end
        local bar=tile:FindFirstChild("Bar",true)
        if bar and bar:IsA("GuiObject") and bar.Visible then
            local y,x=bar.Size.Y,bar.Size.X
            if y.Offset==0 and y.Scale>=0 and y.Scale<1 then return y.Scale end
            if x.Offset==0 and x.Scale>0 and x.Scale<1 then return x.Scale end
        end
        for _,label in ipairs(tile:GetDescendants()) do
            if label:IsA("TextLabel") and label.Visible then
                local t=label.Text:lower()
                local m,sec=t:match("^%s*(%d+):(%d%d)%s*$")
                local seconds=m and tonumber(m)*60+tonumber(sec) or tonumber(t:match("^%s*(%d+%.?%d*)%s*s%s*$") or "")
                if seconds then remaining=seconds;break end
            end
        end
        if type(remaining)=="number" then return math.clamp(remaining/(secondsMax or 30),0,1) end
    end
    local function remainingSeconds(tile)
        local value=tile:GetAttribute("TimeLeft") or tile:GetAttribute("Remaining")
        if type(value)=="number" then return math.max(0,value) end
        for _,label in ipairs(tile:GetDescendants()) do
            if label:IsA("TextLabel") and label.Visible then
                local text=label.Text:lower()
                local h,m,s=text:match("^%s*(%d+):(%d%d):(%d%d)%s*$")
                if h then return tonumber(h)*3600+tonumber(m)*60+tonumber(s) end
                m,s=text:match("^%s*(%d+):(%d%d)%s*$")
                if m then return tonumber(m)*60+tonumber(s) end
                local n=tonumber(text:match("^%s*(%d+%.?%d*)%s*s%s*$") or "")
                if n then return n end
            end
        end
        local duration=tile:GetAttribute("Duration")
        if type(duration)=="number" and duration>0 then
            local f=timer(tile,duration)
            if f then return f*duration end
        end
    end
    -- Tide Popper is driven by the equipped collector and live buff signals.
    -- Never infer power or surge activations from bubble visits or input attempts.
    local tide={phase="Waiting"}
    facing.tide=tide
    local function tideStacks(tile)
        for _,key in ipairs({"Stacks","Stack","Count","Combo"}) do
            local n=tonumber(tile:GetAttribute(key))
            if n and n>=0 and n<=500 then return n end
        end
        for _,label in ipairs(tile:GetDescendants()) do
            if label:IsA("TextLabel") and label.Visible then
                local text=label.Text:lower()
                local n=tonumber(text:match("^%s*x?%s*(%d+)%s*x?%s*$") or text:match("(%d+)%s*/%s*500") or "")
                if n and n<=500 then return n end
            end
        end
    end
    local function collectorName()
        local character=player.Character
        local tool=character and character:FindFirstChildWhichIsA("Tool")
        if tool then
            local name=normalize_name(tostring(tool:GetAttribute("CollectorName") or tool.Name))
            if name~="collector" and name~="tool" then return name end
        end
        if character and (character:FindFirstChild("Tide Popper") or character:FindFirstChild("TidePopper")) then return "tidepopper" end
        local name=player:GetAttribute("EquippedCollector") or player:GetAttribute("Collector")
        if type(name)=="string" and name~="" then return normalize_name(name) end
        for _,folder in pairs({player,player:FindFirstChild("CoreStats"),player:FindFirstChild("Stats")}) do
            local value=folder:FindFirstChild("EquippedCollector") or folder:FindFirstChild("Collector")
            if value and value:IsA("StringValue") and value.Value~="" then return normalize_name(value.Value) end
        end
    end
    function tide.reset()
        tide.enabled,tide.surge,tide.nearFull=false,false,false
        tide.power,tide.seconds,tide.blessing,tide.source=nil,nil,nil,nil
        tide.phase=settings.tide_popper and "Waiting" or "Off"
        facing.next_scan=0
    end
    function tide.update(levels)
        if not settings.tide_popper then
            if tide.phase~="Off" then tide.reset() end
            return
        end
        local name=collectorName()
        local power=levels.tidePower or tonumber(player:GetAttribute("TidePower"))
        local seconds=levels.surgeSeconds or tonumber(player:GetAttribute("TidalSurgeTimeLeft"))
        local blessing=levels.tideBlessing or tonumber(player:GetAttribute("TideBlessingTimeLeft"))
        local surge=player:GetAttribute("TidalSurgeActive")
        if surge==nil then surge=levels.surge or (seconds and seconds>0) end
        local signal=levels.tideTile or (power and power>0) or surge or (blessing and blessing>0)
        local detected=name=="tidepopper" or (not name and signal)
        local old=tide.phase
        tide.enabled=not not detected
        tide.source=detected and (name and "Collector" or "Buff") or nil
        tide.surge=tide.enabled and not not surge
        tide.power=tide.enabled and not tide.surge and power and math.clamp(math.floor(power),0,500) or nil
        tide.seconds=tide.surge and seconds and math.max(0,seconds) or nil
        tide.blessing=tide.enabled and blessing and math.clamp(blessing,0,14400) or nil
        tide.nearFull=tide.power~=nil and tide.power>=400
        tide.phase=not tide.enabled and "Not detected" or tide.surge and "Tidal Surge" or tide.nearFull and "Near surge" or "Charging"
        if old~=tide.phase then
            facing.next_scan=0
            if session.diagnostics then
                session.diagnostics.record("farm","tide_phase",{phase=tide.phase,power=tide.power,seconds=tide.seconds,source=tide.source})
            end
        end
    end
    function farm_region.buffLevels()
        local levels={}
        if not (settings.buff_priority or settings.auto_pop or settings.smart_balloon or settings.tide_popper) then return levels end
        local screen=pg:FindFirstChild("ScreenGui")
        if not screen or (not screen.Enabled and not (settings.anti_lag and settings.hide_bss)) then return levels end
        for _,grid in ipairs(screen:GetChildren()) do
            if grid.Name~="TileGrid" or not grid:IsA("GuiObject") or not grid.Visible then continue end
            levels.scanned=true
            for _,tile in ipairs(grid:GetChildren()) do
                if not tile:IsA("GuiObject") or not tile.Visible then continue end
                local name=normalize_name(tostring(tile:GetAttribute("BuffName") or tile.Name))
                if settings.tide_popper then
                    local key=name
                    if not key:find("tid",1,true) then
                        local title=tile:FindFirstChild("Title")
                        if title and title:IsA("TextLabel") then key=normalize_name(title.Text) end
                    end
                    if key=="tidepower" then
                        levels.tideTile=true
                        levels.tidePower=tideStacks(tile)
                    elseif key=="tidalsurge" or key=="tidesurge" then
                        levels.surgeSeconds=remainingSeconds(tile)
                        levels.surge=levels.surgeSeconds==nil or levels.surgeSeconds>0
                    elseif key=="tideblessing" then
                        levels.tideBlessing=remainingSeconds(tile)
                        if not levels.tideBlessing then
                            local fraction=timer(tile,14400)
                            if fraction then levels.tideBlessing=fraction*14400 end
                        end
                    end
                end
                if name=="popstar" or name=="popstaractive" then
                    levels.popSeconds=remainingSeconds(tile)
                    levels.pop=levels.popSeconds==nil or levels.popSeconds>0
                elseif name=="balloonblessing" then
                    levels.blessing=remainingSeconds(tile)
                end
                if not settings.buff_priority then continue end
                local petal=petalId(tile,false) or petalNames[name]
                if petalNames[name] and petalNames[name]~="petal" then petal=petalNames[name] end
                local id=petal or buffNames[name]
                if not id then
                    local icon=tile:FindFirstChild("Icon",true)
                    local asset=icon and (icon:IsA("ImageLabel") or icon:IsA("ImageButton")) and token_asset(icon.Image)
                    local entry=asset and token_catalog[asset]
                    if entry and entry[3]=="Boosts" and entry[2]~="Token Link" then id=entry[1] end
                end
                if id then
                    local fraction=timer(tile,petal and 10 or 30)
                    if fraction and fraction>0 and fraction<1 then
                        levels[id]=math.min(levels[id] or 1,fraction)
                    end
                end
            end
        end
        return levels
    end
    local function identify(obj,dupe)
        local decal=token_decal(obj)
        local asset=decal and decal.Transparency<.75 and token_asset(decal.Texture)
        if dupe and not asset then
            local image=obj:FindFirstChildWhichIsA("ImageLabel",true)
            if image and image.Visible then asset=token_asset(image.Image) end
        end
        if dupe and (obj.Name=="☺" or normalize_name(obj.Name)=="smiley") then asset="5877939956" end
        return asset and token_catalog[asset]
    end
    -- Sticker drops can be named pickups or anonymous rotating rainbow tokens.
    local hues=setmetatable({},{__mode="k"})
    local function sticker(obj,body,named)
        local decal=token_decal(obj)
        if decal and decal.Transparency>=.75 then return false end
        if named or obj:GetAttribute("StickerID") or obj:GetAttribute("StickerName")
            or obj:GetAttribute("IsSticker")==true or obj:FindFirstChild("Sticker") then return true end
        for _,tag in ipairs({obj.Name,obj:GetAttribute("TokenType") or "",obj:GetAttribute("Type") or "",
            obj:GetAttribute("Item") or "",decal and decal.Name or ""}) do
            local n=normalize_name(tostring(tag))
            if n=="sticker" or n=="stickertoken" or n=="rainbowstickertoken" or n=="rainbowsticker" then return true end
        end
        if not decal or token_catalog[token_asset(decal.Texture)] then return false end
        -- Require several distinct saturated hues on the same unknown pickup.
        local color=decal.Color3
        if not color then return false end
        local hue,sat,val=color:ToHSV()
        if sat<.55 and body.Color then hue,sat,val=body.Color:ToHSV() end
        if sat<.55 or val<.4 then return false end
        local state=hues[obj]
        if not state then state={count=0};hues[obj]=state end
        local bin=math.floor(hue*8)
        if not state[bin] then state[bin]=true;state.count+=1 end
        return state.count>=4
    end
    function farm_region.sticker(cf,size,root,params,height,y,ignored,current)
        if not settings.farm_stickers then return end
        local best,cost
        local now=os.clock()
        local function inspect(obj,named)
            if (ignored[obj] or 0)>now then return end
            local body=part(obj)
            if not body then return end
            local pos=body:IsA("Attachment") and body.WorldPosition or body.Position
            if math.abs(pos.Y-y)>9 or not inside_farm(cf,size,Vector3.new(pos.X,y+height,pos.Z),1) then return end
            local distance=(root.Position-pos).Magnitude-(current==obj and 5 or 0)
            if cost and cost<=distance then return end
            if not sticker(obj,body,named) or not public(obj) then return end
            local point=farm_floor(cf,size,pos,params,height,y)
            if point and clear_farm_walk(root,point,params) then
                cost=distance
                best={obj=obj,point=point,sticker=true,title="Field sticker"}
            end
        end
        for _,folderName in ipairs({"Collectibles","StickerTokens","StickerCollectibles"}) do
            local folder=workspace:FindFirstChild(folderName)
            if folder then
                for _,obj in ipairs(folder:GetChildren()) do inspect(obj,folderName~="Collectibles") end
            end
        end
        return best
    end
    -- Index nested effects once, then track new instances without walking the
    -- entire scene every frame. Inspect properties live as effects are animated.
    local tracked=setmetatable({},{__mode="k"})
    local reported=setmetatable({},{__mode="k"})
    local function markerName(obj)
        local name=normalize_name(obj.Name)
        if name=="coconuts" or name=="warningdisks" then return end
        if name:find("coconut",1,true) or name:find("warningdisk",1,true)
            or name:find("warningdisc",1,true) or name=="warningcircle" or name=="combocircle" then return name end
    end
    local tracking=false
    local nextReconcile=0
    function farm_region.trackCoconuts(ui)
        tracking=true
        nextReconcile=0
        local function track(obj)
            if (obj:IsA("BasePart") or obj:IsA("Model") or obj:IsA("Attachment"))
                and markerName(obj) then tracked[obj]=true end
        end
        local connection=workspace.DescendantAdded:Connect(track)
        local removal=workspace.DescendantRemoving:Connect(function(obj)
            tracked[obj]=nil;reported[obj]=nil
        end)
        ui.Destroying:Connect(function()
            tracking=false
            table.clear(tracked)
            table.clear(reported)
            connection:Disconnect()
            removal:Disconnect()
        end)
        for _,parent in pairs({workspace:FindFirstChild("Particles"),workspace.CurrentCamera,
            workspace:FindFirstChild("Coconuts"),workspace:FindFirstChild("WarningDisks")}) do
            for _,obj in ipairs(parent:GetDescendants()) do track(obj) end
        end
    end
    local function blue(c)
        return c and c.B>c.R+.18 and c.B>=c.G-.08
    end
    local function blueRing(obj)
        if obj:IsA("Decal") then return blue(obj.Color3) end
        if obj:IsA("ImageLabel") then return blue(obj.ImageColor3) end
        if obj:IsA("BasePart") then return blue(obj.Color) end
        if obj:IsA("CylinderHandleAdornment") or obj:IsA("SphereHandleAdornment") then return blue(obj.Color3) end
        return false
    end
    function farm_region.catch(cf,size,root,params,height,y,ignored,current)
        if not settings.combo_coconuts then return end
        local best,bestCost
        local now=os.clock()
        if tracking and now<nextReconcile and not next(tracked) then return end
        local bright,dark={},{}
        local function inspect(obj,paired)
            if (ignored[obj] or 0)>now then return end
            local name=markerName(obj)
            if not obj.Parent then return end
            if not name then tracked[obj]=nil;return end
            local disk=name:find("disk",1,true) or name:find("disc",1,true)
                or name:find("circle",1,true) or name:find("warning",1,true)
            local body=part(obj)
            if not body then return end
            local pos=body:IsA("Attachment") and body.WorldPosition or body.Position
            if pos.Y<y-4 or (pos.Y>y+180 and not name:find("combococonut",1,true)) then return end
            local ground=Vector3.new(pos.X,y+height,pos.Z)
            if not inside_farm(cf,size,ground,0) then return end
            local flag=obj:GetAttribute("Combo")
            if flag==nil then flag=obj:GetAttribute("IsCombo") end
            local tag=normalize_name(tostring(obj:GetAttribute("Ability") or obj:GetAttribute("Type") or obj:GetAttribute("Source") or ""))
            local combo=paired or flag==true or name:find("combo",1,true) or tag:find("combo",1,true)
            local color=body:IsA("BasePart") and body.Color
            local function reject(why)
                if reported[obj]==why or not session.diagnostics then return end
                reported[obj]=why
                session.diagnostics.record("farm","coconut_skip",{marker=obj.Name,parent=typeof(obj.Parent)=="Instance" and obj.Parent.Name or nil,
                    point=session.diagnostics.vec(pos),reason=why,tag=tag,color=color and tostring(color),height=pos.Y-y})
            end
            if flag==false then return end
            if disk then
                if color and color.R>color.G+.2 and color.R>color.B+.2 then return end
                if not combo and tag~="" and not tag:find("coconut",1,true) then return reject("other effect") end
                -- Observed warning layers: lime at +3, deep green at +3.5.
                -- Never chase a single green disk or combine unrelated locations.
                if not combo and name=="warningdisk" and color then
                    local layer
                    if math.abs(color.R-.529)<.025 and color.G>.975 and math.abs(color.B-.388)<.025 then
                        layer=bright
                    elseif math.abs(color.R-.043)<.025 and math.abs(color.G-.239)<.025 and color.B<.025 then
                        layer=dark
                    end
                    if layer then
                        layer[#layer+1]={obj=obj,pos=pos}
                        return
                    end
                end
                if not combo and blue(color) and body.Transparency<1 then combo=true end
                if not combo and obj.GetDescendants then
                    for _,child in ipairs(obj:GetDescendants()) do
                        if blueRing(child) or normalize_name(child.Name):find("combococonut",1,true) then
                            combo=true;break
                        end
                    end
                end
            end
            if not combo then return reject("no combo marker") end
            local distance=(ground-root.Position).Magnitude
            local cost=distance+(disk and 0 or 1000)-(current==obj and 6 or 0)
            if bestCost and cost>=bestCost then return end
            local point=farm_floor(cf,size,ground,params,height,y)
            if not point then
                local q=cf:PointToObjectSpace(ground)
                local x,z=math.max(0,size.X*.5-2.6),math.max(0,size.Z*.5-2.6)
                local inset=cf:PointToWorldSpace(Vector3.new(math.clamp(q.X,-x,x),q.Y,math.clamp(q.Z,-z,z)))
                point=farm_floor(cf,size,inset,params,height,y)
            end
            if not point then return reject("no floor") end
            if not clear_farm_walk(root,point,params) then return reject("blocked") end
            bestCost=cost
            best={obj=obj,point=point,combo=true,paired=paired,disk=not not disk,title="Combo coconut"}
        end
        -- New markers arrive via DescendantAdded. Reconcile objects that were
        -- parented before they were named, without rescanning every movement tick.
        if not tracking or now>=nextReconcile then
            nextReconcile=now+.5
            local function discover(obj)
                if tracking then
                    if markerName(obj) then tracked[obj]=true end
                else inspect(obj) end
            end
            local particles=workspace:FindFirstChild("Particles")
            if particles then
                for _,obj in ipairs(particles:GetChildren()) do
                    discover(obj)
                    if obj.Name=="Coconuts" or obj.Name=="WarningDisks" then
                        for _,child in ipairs(obj:GetChildren()) do discover(child) end
                    end
                end
            end
        end
        for obj in pairs(tracked) do
            if obj.Parent then inspect(obj) else tracked[obj]=nil end
        end
        for _,lower in ipairs(bright) do
            for _,upper in ipairs(dark) do
                local delta=upper.pos-lower.pos
                if math.abs(delta.Y-.5)<.15 and delta.X^2+delta.Z^2<1 then
                    lower.matched=true
                    upper.matched=true
                    inspect(lower.obj,true)
                    break
                end
            end
        end
        if session.diagnostics then
            for _,layer in ipairs({bright,dark}) do
                for _,item in ipairs(layer) do
                    if not item.matched and not reported[item.obj] then
                        reported[item.obj]="unpaired"
                        session.diagnostics.record("farm","coconut_skip",{reason="unpaired",marker=item.obj.Name,
                            point=session.diagnostics.vec(item.pos),layer=layer==bright and "lime" or "dark"})
                    end
                end
            end
        end
        return best
    end
    function farm_region.updatePop(now,levels,particles)
        local F=farm_region
        F.buffAt=now
        tide.update(levels)
        F.blessing=levels.blessing or tonumber(player:GetAttribute("BalloonBlessingTimeLeft"))
        local active=player:GetAttribute("PopStarActive")
        local star=particles and (particles:FindFirstChild("PopStar") or particles:FindFirstChild("Pop Star"))
        local seconds=levels.popSeconds or tonumber(player:GetAttribute("PopStarTimeLeft"))
        if active==nil then
            active=levels.pop or (seconds and seconds>0) or (star and public(star))
        end
        local phase="Off"
        if settings.auto_pop then
            if active then
                phase="Active"
                F.recoverUntil=now+8
            elseif now<(F.recoverUntil or 0) then phase="Recovery"
            else phase="Charging" end
        else F.recoverUntil=nil end
        if not active then F.microUsed=false end
        F.personalPop=active==true and (levels.pop or player:GetAttribute("PopStarActive")==true or (seconds and seconds>0))
        F.phase=phase
        F.popSeconds=active and seconds or nil
        F.activePop=not not active
        return phase=="Active"
    end
    -- Decide from eligible targets in this scan, never from the whole server.
    -- React to Pop Star and buff deadlines immediately. Briefly retain a pattern
    -- between pickups so disappearing effects do not cause a turn every scan.
    function farm_region.choosePattern(now,popping,recovering,bubbles,balloons,urgent,buffs)
        local F=farm_region
        local selected=settings.farm_pattern
        local mode,reason=selected,"Manual"
        if selected=="Adaptive" then
            local immediate=false
            if tide.surge and bubbles>0 then
                mode,reason,immediate="Bubble","Extend Tidal Surge",true
            elseif popping and bubbles>0 then
                mode,reason,immediate="Bubble","Pop Star",true
            elseif tide.surge and balloons>0 then
                mode,reason,immediate="Balloon","Tidal Surge",true
            elseif urgent or (recovering and buffs>0) then
                mode,reason,immediate="Buff",urgent and "Buff expiring" or "Pop Star recovery",true
            elseif tide.nearFull and bubbles>0 then
                mode,reason,immediate="Bubble","Build Tide Power",true
            elseif bubbles>=3 then
                mode,reason="Bubble","Nearby bubbles"
            elseif balloons>0 then
                mode,reason="Balloon","Own balloon nearby"
            else
                mode,reason="Balanced","General collection"
            end
            if not immediate and F.selectedPattern==selected and F.pattern~=mode
                and F.pattern~="Balanced" and now<(F.patternUntil or 0) then
                local enabled=(F.pattern=="Bubble" and settings.farm_bubbles)
                    or (F.pattern=="Balloon" and settings.under_balloons)
                    or (F.pattern=="Buff" and (settings.tokens or settings.farm_dupes or settings.farm_petals))
                if enabled then return F.pattern end
            end
        end
        if F.pattern~=mode or F.selectedPattern~=selected then
            F.patternUntil=now+1.5
            F.selectedPattern,F.pattern=selected,mode
            if session.diagnostics then
                session.diagnostics.record("farm","pattern_change",{selected=selected,mode=mode,reason=reason})
            end
        end
        F.patternReason=reason
        return mode
    end
    function farm_region.pick(cf,size,root,params,rootHeight,ignored,groundY,current,seen)
        local now=os.clock()
        local candidates,cells,added={},{},{}
        local smart=settings.smart_movement
        local velocity=smart and root.AssemblyLinearVelocity
        local speed=velocity and math.sqrt(velocity.X^2+velocity.Z^2) or 0
        local levels=farm_region.buffLevels()
        local particles=workspace:FindFirstChild("Particles")
        local popping=farm_region.updatePop(now,levels,particles)
        local recovering=farm_region.phase=="Recovery"
        local stats=farm_region.stats
        if stats and stats.running then stats.observe(popping,levels) end
        if settings.farm_pattern=="Stationary" then
            farm_region.choosePattern(now,popping,recovering,0,0,false,0)
            return
        end
        local bubbles,balloons,buffs,urgent=0,0,0,false
        local function consider(obj,body,key,title,weight,hold,high,locked,buff,fraction)
            if not body or not body.Parent or (ignored[obj] or 0)>now then return end
            local pos=body:IsA("Attachment") and body.WorldPosition or body.Position
            local delta=pos-root.Position
            local d2=delta.X*delta.X+delta.Z*delta.Z
            if d2>1024 and not (key=="under_balloons" and settings.farm_pattern=="Balloon") then return end
            if delta.Y< -6 or delta.Y>(high and 85 or 8) then return end
            local distance=math.sqrt(d2)
            local projected=Vector3.new(pos.X,groundY+rootHeight,pos.Z)
            if not inside_farm(cf,size,projected,3) then return end
            if key=="under_balloons" and tide.surge and settings.face_balloons then
                -- Leave room to face the balloon instead of standing directly
                -- below it. Stay on the near side, inside the selected farm area.
                local dx,dz=delta.X,delta.Z
                if distance<1.5 then
                    dx,dz=pos.X-cf.Position.X,pos.Z-cf.Position.Z
                    if dx*dx+dz*dz<1 then dx,dz=1,0 end
                end
                local scale=7/math.sqrt(dx*dx+dz*dz)
                local aim=projected-Vector3.new(dx*scale,0,dz*scale)
                if inside_farm(cf,size,aim,3) then projected=aim end
            end
            if added[obj] then return end
            added[obj]=true
            if key=="farm_bubbles" then bubbles+=1
            elseif key=="under_balloons" then balloons+=1
            elseif buff and not locked then
                buffs+=1
                if fraction and fraction<=.25 then urgent=true end
            end
            local rank=(weight-1)*.30-distance+(obj==current and 5 or 0)
            local c={obj=obj,body=body,key=key,title=title,weight=weight,point=projected,
                hold=hold,rank=rank,locked=locked==true,index=#candidates+1,buff=buff,fraction=fraction}
            candidates[c.index]=c
            if smart then
                if speed>4 and distance>2 then
                    c.rank+=3*(velocity.X*delta.X+velocity.Z*delta.Z)/(speed*distance)
                end
                -- Leave room for distant own balloons in the selected field.
                c.cell=math.floor(delta.X/9)*128+math.floor(delta.Z/9)
                local bucket=cells[c.cell] or {}
                cells[c.cell]=bucket
                if #bucket<6 then bucket[#bucket+1]=c end
            end
        end
        local function petal(obj,namedFolder)
            if not settings.farm_petals then return end
            local id=petalId(obj,namedFolder)
            if not id or not public(obj) then return end
            local body=part(obj)
            if not body then return end
            local fraction=levels[id] or levels.petal
            local bonus=fraction and math.floor(330*(1-fraction)^2+.5) or 0
            local title=id=="petal" and "Petal" or id:sub(1,1):upper()..id:sub(2,-6).." petal"
            if bonus>0 then title=title.." | Buff +"..bonus end
            consider(obj,body,"farm_petals",title,160+bonus,nil,false,false,true,fraction)
        end
        if settings.farm_petals then
            for _,parent in pairs({workspace,particles,workspace.CurrentCamera}) do
                for _,name in ipairs({"Petals","BloomPetals","PetalTokens"}) do
                    local folder=parent:FindFirstChild(name)
                    if folder then for _,obj in ipairs(folder:GetChildren()) do petal(obj,true) end end
                end
            end
        end
        local function token(obj,dupe)
            if (ignored[obj] or 0)>now or not public(obj) then return end
            local entry=identify(obj,dupe)
            if not entry then return end
            local id=entry[1]
            if not token_enabled[id] or (dupe and not entry.dupe) then return end
            if id=="1472135114" then
                if settings.ignore_honey then return end
            elseif entry[6] and not bee_gift_source(obj) then return end
            local weight=settings.token_priorities and token_priority[id] or 100
            if weight<=0 then return end
            if settings.token_priorities and entry.priority then weight=200+weight end
            if farm_region.phase=="Charging" and boosts[id] then
                weight=math.max(weight,id=="1442863423" and 215 or 190)
            end
            local title=entry[2]
            if dupe then
                local smile=id=="5877939956"
                if not smile and not entry.locked then
                    seen[obj]=seen[obj] or now
                    if token_catalog["5877939956"].dupe and token_enabled["5877939956"]
                        and now-seen[obj]<settings.smiley_wait then return end
                end
                title=smile and "Smiley" or "Duped "..title
                weight=smile and 250 or math.max(155,weight)
            end
            local fraction=levels[id]
            if fraction then
                local bonus=math.floor((recovering and 390 or 300)*(1-fraction)^2+.5)
                weight+=bonus
                title=title.." | Buff +"..bonus
            end
            if entry.locked then weight=entry[4] end
            consider(obj,part(obj),dupe and "farm_dupes" or "tokens",title,weight,dupe and 1.15 or nil,dupe,entry.locked,entry[3]=="Boosts" or fraction~=nil,fraction)
        end
        local collectibles=workspace:FindFirstChild("Collectibles")
        if collectibles and (settings.tokens or settings.farm_dupes or settings.farm_petals) then
            for _,item in ipairs(collectibles:GetChildren()) do
                if item:IsA("BasePart") and (item.Position-root.Position).Magnitude<40 then
                    petal(item,false)
                    local dupe=item:GetAttribute("Duped")==true or item.Name=="DupedToken"
                    if (dupe and settings.farm_dupes) or (not dupe and settings.tokens) then token(item,dupe) end
                end
            end
        end
        if settings.farm_dupes then
            local function duplicates(parent)
                local folder=parent and parent:FindFirstChild("DupedTokens")
                if folder then for _,item in ipairs(folder:GetChildren()) do token(item,true) end end
            end
            duplicates(workspace.CurrentCamera)
            duplicates(workspace)
            duplicates(particles)
        end
        if particles then
            for _,obj in ipairs(particles:GetChildren()) do
                if obj:IsA("BasePart") then
                    local p,r=obj.Position,root.Position
                    if (p.X-r.X)^2+(p.Z-r.Z)^2>1024 then continue end
                end
                if obj.Name~="Petals" and obj.Name~="BloomPetals" and obj.Name~="PetalTokens" then petal(obj,false) end
                local name=normalize_name(obj.Name)
                local effect=effects[name]
                if tide.enabled and name=="goldenbubble" then effect=effects.bubble end
                if not effect and (obj.Name=="WarningDisk" or obj.Name=="Mark") then
                    local kind=obj:GetAttribute("Ability") or obj:GetAttribute("Type") or obj:GetAttribute("Source")
                    if type(kind)=="string" then effect=effects[normalize_name(kind)] end
                end
                if effect and settings[effect[1]] and public(obj) then
                    local bubble=effect[1]=="farm_bubbles"
                    local weight=effect[3]
                    if bubble and settings.auto_pop then
                        local ending=popping and farm_region.popSeconds and farm_region.popSeconds<=4
                        weight=popping and (ending and 390 or 325) or (recovering and 143 or 165)
                    end
                    if bubble and tide.enabled then
                        if facing.own_balloon(obj)==false then continue end
                        weight=math.max(weight,tide.surge and 330 or tide.nearFull and 245 or 190)
                        if facing.golden(obj) then weight+=45 end
                    end
                    consider(obj,part(obj),effect[1],effect[2],weight,effect[1]=="farm_marks" and 1.5 or nil,false)
                end
            end
        end
        if settings.under_balloons then
            local folder=workspace:FindFirstChild("Balloons")
            local field=folder and folder:FindFirstChild("FieldBalloons")
            if field then
                for _,obj in ipairs(field:GetChildren()) do
                    if facing.own_balloon(obj) then
                        local body=obj:FindFirstChild("BalloonBody") or obj:FindFirstChild("BalloonRoot") or part(obj)
                        local weight=popping and 180 or 84
                        if tide.surge then
                            weight=facing.golden(obj) and 270 or 215
                        end
                        consider(obj,body and part(body),"under_balloons","Under balloon",weight,(popping or tide.surge) and .35 or 2,true)
                    end
                end
            end
        end
        if settings.under_clouds then
            local clouds=workspace:FindFirstChild("Clouds")
            if clouds then
                for _,obj in ipairs(clouds:GetChildren()) do
                    consider(obj,part(obj:FindFirstChild("Plane") or obj),"under_clouds","Under cloud",77,2,true)
                end
            end
        end
        local mode=farm_region.choosePattern(now,popping,recovering,bubbles,balloons,urgent,buffs)
        -- Bonuses affect destination ranking only. Saved weights, expiry bonuses
        -- and the separate locked Token Link tier are unchanged.
        if mode~="Balanced" then
            for _,c in ipairs(candidates) do
                if c.locked then continue end
                if mode=="Bubble" and c.key=="farm_bubbles" then
                    c.rank+=36
                elseif mode=="Balloon" and c.key=="under_balloons" then
                    c.rank+=58
                    c.hold=tide.surge and .5 or 3
                elseif mode=="Buff" and c.buff then
                    c.rank+=30+24*(1-(c.fraction or 1))
                end
            end
        end
        if smart then
            -- Only inspect adjacent buckets. Nearby effects influence the route,
            -- never the saved token weights or the actual walk destination.
            local cap=popping and 32 or 24
            for _,c in ipairs(candidates) do
                local bonus=0
                for row=-128,128,128 do
                    for col=-1,1 do
                        local bucket=cells[c.cell+row+col]
                        if not bucket then continue end
                        for _,other in ipairs(bucket) do
                            if c==other then continue end
                            local dx,dz=other.point.X-c.point.X,other.point.Z-c.point.Z
                            local d2=dx*dx+dz*dz
                            if d2<81 then
                                local value=math.min(10,other.weight*.06)
                                if mode=="Bubble" and other.key=="farm_bubbles" then value*=2
                                elseif mode=="Balloon" and other.key=="under_balloons" then value*=3
                                elseif mode=="Buff" and other.buff then value*=1.5
                                elseif popping and (other.key=="farm_bubbles" or other.key=="under_balloons") then value*=1.5 end
                                bonus+=value*(1-d2/81)
                                if bonus>=cap then break end
                            end
                        end
                        if bonus>=cap then break end
                    end
                    if bonus>=cap then break end
                end
                c.bonus=math.min(cap,bonus)
                c.rank+=c.bonus
            end
        end
        if #candidates==0 then return end
        local function ahead(a,b)
            if a.locked~=b.locked then return a.locked end
            if a.rank==b.rank then return a.index<b.index end
            return a.rank>b.rank
        end
        local function reachable(c)
            local point=farm_floor(cf,size,c.point,params,rootHeight,groundY)
            if point and clear_farm_walk(root,point,params) then
                c.point=point
                return true
            end
        end
        -- The winner is usually reachable. Sort only when a fallback is needed.
        local best=candidates[1]
        for i=2,#candidates do
            if ahead(candidates[i],best) then best=candidates[i] end
        end
        if reachable(best) then return best end
        if #candidates>1 then
            table.sort(candidates,ahead)
            for i=2,#candidates do
                if reachable(candidates[i]) then return candidates[i] end
            end
        end
    end
end
-- Planter jobs are executed by the existing farm worker, never a second
-- movement loop. Only visible/local planter state and the local inventory
-- are read. Unknown ownership, inventory or growth prevents an action.
local planter_service={status="Off",next_check=0,placed=0,harvested=0,last_fields={},blocked={},levels={},rows={},
    target=80,harvest_at=100,limit=3,kind="Auto reusable",wanted={},
    targets={},lead=3,history={},rates={},targetOptions={0,20,40,60,70,80,90,100},leadOptions={1,2,3,4,6,8,12}}
do
    local P=planter_service
    P.types={
        {"Comforting","8137322789",{"Dandelion Field","Bamboo Field","Pine Tree Forest"}},
        {"Motivating","8137317537",{"Mushroom Field","Spider Field","Stump Field","Rose Field"}},
        {"Refreshing","8137318809",{"Blue Flower Field","Strawberry Field","Coconut Field"}},
        {"Satisfying","8137320184",{"Sunflower Field","Pineapple Patch","Pumpkin Patch"}},
        {"Invigorating","8137321630",{"Clover Field","Cactus Field","Mountain Top Field","Pepper Patch"}}
    }
    P.kinds={"Auto reusable","Plastic Planter","Candy Planter","Red Clay Planter","Blue Clay Planter",
        "Tacky Planter","Pesticide Planter","Heat-Treated Planter","Hydroponic Planter","Petal Planter","Planter Of Plenty"}
    local by_field,by_icon,by_kind,by_buff={},{},{},{}
    for _,entry in ipairs(P.types) do
        P.wanted[entry[1]]=true
        by_icon[entry[2]]=entry[1]
        by_buff[normalize_name(entry[1].." Nectar")]=entry[1]
        by_buff[normalize_name("Nectar "..entry[1])]=entry[1]
        for _,field in ipairs(entry[3]) do by_field[field]=entry[1] end
    end
    local saved=config_store.data.planters
    if type(saved)=="table" then
        if table.find(P.kinds,saved.kind) then P.kind=saved.kind end
        if table.find({1,2,3},saved.limit) then P.limit=saved.limit end
        if table.find({60,70,80,90,100},saved.target) then P.target=saved.target end
        if table.find({90,95,100},saved.harvest_at) then P.harvest_at=saved.harvest_at end
        if table.find(P.leadOptions,saved.lead) then P.lead=saved.lead end
        if type(saved.targets)=="table" then
            for _,entry in ipairs(P.types) do
                local name=entry[1]
                local target=saved.targets[name]
                if table.find(P.targetOptions,target) and target~=0 then P.targets[name]=target end
            end
        end
        if type(saved.wanted)=="table" then
            for _,entry in ipairs(P.types) do
                local name=entry[1]
                if type(saved.wanted[name])=="boolean" then P.wanted[name]=saved.wanted[name] end
            end
        end
    end
    for i=2,#P.kinds do by_kind[normalize_name(P.kinds[i])]=P.kinds[i] end
    for _,name in ipairs({"Paper Planter","Ticket Planter","Festive Planter","Sticker Planter"}) do
        by_kind[normalize_name(name)]=name
    end
    local preferred={
        Comforting={"Hydroponic Planter","Blue Clay Planter","Tacky Planter"},
        Refreshing={"Pesticide Planter","Hydroponic Planter","Blue Clay Planter"},
        Satisfying={"Petal Planter","Tacky Planter"},
        Motivating={"Heat-Treated Planter","Candy Planter","Red Clay Planter","Pesticide Planter"},
        Invigorating={"Heat-Treated Planter","Red Clay Planter","Pesticide Planter"}
    }
    local function value(obj,key)
        local v=obj:GetAttribute(key)
        local child=obj:FindFirstChild(key)
        if v==nil and child and child:IsA("ValueBase") then v=child.Value end
        return v
    end
    local function own(obj)
        for _,key in ipairs({"Owner","OwnerUserId","Player","UserId"}) do
            local v=value(obj,key)
            if v~=nil and v~="" and v~=0 then
                return v==player or v==player.Name or v==player.UserId or v==tostring(player.UserId)
            end
        end
        return nil
    end
    local function flat(a,b)
        return Vector2.new(a.X-b.X,a.Z-b.Z).Magnitude
    end
    local function find_field(pos)
        local best,best_y
        local containers={}
        local zones=workspace:FindFirstChild("Zones")
        for _,parent in ipairs({workspace,zones or workspace}) do
            for _,name in ipairs({"FlowerZones","FieldZones","Fields"}) do
                local folder=parent:FindFirstChild(name)
                if folder then containers[folder]=true end
            end
        end
        for folder in pairs(containers) do
            for _,zone in ipairs(folder:GetChildren()) do
                if zone:IsA("BasePart") or zone:IsA("Model") then
                    local field
                    for _,name in ipairs(field_names) do
                        local normalized=normalize_name(name)
                        local short=normalized:gsub("field$",""):gsub("patch$",""):gsub("forest$","")
                        if normalize_name(zone.Name)==normalized or normalize_name(zone.Name)==short then field=name;break end
                    end
                    if field then
                        local cf,size=zone_bounds(zone)
                        local q=cf:PointToObjectSpace(pos)
                        if math.abs(q.X)<=size.X*.5 and math.abs(q.Z)<=size.Z*.5
                            and math.abs(q.Y)<=math.max(12,size.Y*.5+4) and (not best_y or math.abs(q.Y)<best_y) then
                            best,best_y=field,math.abs(q.Y)
                        end
                    end
                end
            end
        end
        return best
    end
    local function growth_text(container)
        if not container then return nil end
        for _,text in ipairs(container:GetDescendants()) do
            if text:IsA("TextLabel") then
                local n=tonumber(text.Text:match("%((%d+%.?%d*)%%%)") or text.Text:match("^%s*(%d+%.?%d*)%%%s*$"))
                if n and n>=0 and n<=100 then return n end
            end
        end
    end
    local function growth_value(model)
        local v=value(model,"GrowthPercent")
        if type(v)=="number" and v>=0 and v<=100 then return v<=1 and v*100 or v end
        v=value(model,"Growth")
        if type(v)=="number" and v>=0 and v<=1 then return v*100 end
        return nil
    end
    -- Percentages are on a 24-hour scale. Learn net loss per hour from
    -- spaced readings. Replenishment starts a new interval, not a negative rate.
    local baseline=100/24
    function P.observe(name,level,now)
        local sample=P.history[name]
        if type(level)~="number" then
            P.history[name]=nil
            return
        end
        if not sample or now-sample.lastAt>900 or level>sample.last+.01 or level==0 then
            P.history[name]={start=level,at=now,last=level,lastAt=now}
            return
        end
        sample.last,sample.lastAt=level,now
        local dt,loss=now-sample.at,sample.start-level
        -- Do not extrapolate a rounded one-percent boundary over a few seconds.
        if dt>=600 and loss>=1 then
            local rate=loss*3600/dt
            if rate>=.1 and rate<=baseline*2 then
                local old=P.rates[name]
                P.rates[name]=old and old*.6+rate*.4 or rate
            end
            sample.start,sample.at=level,now
        end
    end
    function P.targetFor(name)
        return settings.auto_nectar and P.targets[name] or P.target
    end
    function P.forecast(name,level)
        if type(level)~="number" then return end
        local rate=P.rates[name] or baseline
        local target=P.targetFor(name)
        local hours=math.max(0,(level-target)/rate)
        return {target=target,rate=rate,hours=hours,projected=math.max(0,level-rate*P.lead),
            due=level<=target,soon=hours<=P.lead}
    end
    local function readNectar(tile)
        local seconds=tile:GetAttribute("TimeLeft") or tile:GetAttribute("Remaining")
        if type(seconds)=="number" and seconds>=0 and seconds<=86400 then return seconds/864 end
        for _,obj in ipairs(tile:GetDescendants()) do
            if obj:IsA("TextLabel") and obj.Visible then
                local t=obj.Text:lower()
                local n=tonumber(t:match("^%s*(%d+%.?%d*)%%%s*$") or "")
                if n and n<=100 then return n end
                local h,m,s=t:match("^%s*(%d+):(%d%d):(%d%d)%s*$")
                if h and tonumber(m)<60 and tonumber(s)<60 then
                    local remaining=tonumber(h)*3600+tonumber(m)*60+tonumber(s)
                    if remaining<=86400 then return remaining/864 end
                end
            end
        end
        local bar=tile:FindFirstChild("Bar",true)
        if bar and bar:IsA("GuiObject") then
            local y,x=bar.Size.Y,bar.Size.X
            if y.Offset==0 and y.Scale>=0 and y.Scale<1 then return y.Scale*100 end
            if x.Offset==0 and x.Scale>=0 and x.Scale<=1 then return x.Scale*100 end
            if y.Offset==0 and y.Scale==1 then return 100 end
        end
    end
    function P.nectar()
        local levels={}
        local screen=pg:FindFirstChild("ScreenGui")
        local readable=false
        if screen then
            for _,grid in ipairs(screen:GetChildren()) do
                if grid.Name~="TileGrid" or not grid:IsA("GuiObject") or not grid.Visible then continue end
                for _,tile in ipairs(grid:GetChildren()) do
                    if not tile:IsA("GuiObject") or not tile.Visible then continue end
                    local icon=tile:FindFirstChild("Icon",true)
                    local id=icon and (icon:IsA("ImageLabel") or icon:IsA("ImageButton")) and token_asset(icon.Image)
                    local name=by_icon[id] or by_buff[normalize_name(tostring(tile:GetAttribute("BuffName") or tile.Name))]
                    if name or id then readable=true end
                    if name then
                        local percent=readNectar(tile)
                        if percent then levels[name]=percent
                        elseif levels[name]==nil then levels[name]=false end
                    end
                end
            end
        end
        local now=os.clock()
        for _,entry in ipairs(P.types) do
            local name=entry[1]
            -- Missing buff in a populated grid means no active nectar. An
            -- unavailable grid or an unreadable nectar tile is not a zero.
            if readable and levels[name]==nil then levels[name]=0 end
            P.observe(name,levels[name],now)
        end
        P.levels=levels
        return levels
    end
    function P.scan()
        local folder=workspace:FindFirstChild("Planters")
        local result,models,bulbs={},{},{}
        if not folder then P.rows={};P.scan_detail="Workspace.Planters missing";return nil end
        for _,obj in ipairs(folder:GetChildren()) do
            if obj:IsA("Model") then
                local soil=obj:FindFirstChild("Soil",true)
                local kind=by_kind[normalize_name(obj.Name)]
                if kind then
                    if not soil or not soil:IsA("BasePart") then soil=obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart",true) end
                    if soil then models[#models+1]={model=obj,soil=soil,kind=kind,pos=soil.Position,owner=own(obj)} end
                end
            elseif obj:IsA("BasePart") then
                local display=obj:FindFirstChild("Planter Gui",true)
                local n=growth_text(display)
                if n and n>=0 and n<=100 and own(obj)~=false then
                    bulbs[#bulbs+1]={obj=obj,pos=obj.Position,growth=n,owner=own(obj)}
                end
            end
        end
        -- The local player's planter bulb exposes the growth GUI. Match it
        -- to one nearby pot only; reject ambiguous matches or other owners.
        local matches={}
        for _,bulb in ipairs(bulbs) do
            local nearest,dist,second
            for _,m in ipairs(models) do
                if m.owner~=false then
                    local d=flat(m.pos,bulb.pos)
                    if math.abs(m.pos.Y-bulb.pos.Y)<=12 and d<=6 then
                        if not dist or d<dist then second=dist;nearest,dist=m,d
                        elseif not second or d<second then second=d end
                    end
                end
            end
            if nearest and (not second or second-dist>=1.5) then
                if matches[nearest] then matches[nearest]=false else matches[nearest]=bulb end
            end
        end
        local uncertain=false
        for _,m in ipairs(models) do
            local bulb=matches[m]
            if bulb==false then uncertain=true end
            if m.owner==true or (bulb and m.owner~=false) then
                local growth=bulb and bulb.growth or growth_value(m.model) or growth_text(m.model:FindFirstChild("Planter Gui",true))
                m.growth=growth
                m.bulb=bulb and bulb.obj
                m.field=find_field(m.pos)
                m.nectar=m.field and by_field[m.field]
                result[#result+1]=m
            end
        end
        -- A local growth indicator that cannot be matched means active-slot
        -- accounting is not reliable enough to place another planter.
        for _,bulb in ipairs(bulbs) do
            local found=false
            for _,m in ipairs(result) do if m.bulb==bulb.obj then found=true;break end end
            if not found then uncertain=true end
        end
        P.rows=result
        P.scan_detail=string.format("Models: %d | Growth labels: %d | Detected: %d",#models,#bulbs,#result)
        P.uncertain=uncertain
        return result
    end
    -- require() and Get() may yield indefinitely in an incompatible remake.
    -- Never execute them on the farm/movement worker. One read-only worker
    -- per session, with a freshness limit and no concurrent retry storm.
    local function inventory()
        local now=os.clock()
        local data=P.inventory_data
        local fresh=data and now-(P.inventory_time or 0)<=45
        if not P.inventory_pending and now>=(P.inventory_retry or 0) then
            local module=game:GetService("ReplicatedStorage"):FindFirstChild("ClientStatCache")
            P.inventory_retry=now+15
            if module and module:IsA("ModuleScript") then
                P.inventory_pending=true
                P.inventory_started=now
                session.diagnostics.record("planter","inventory_read_start",{})
                task.defer(function()
                    if not session.active or not settings.planters then P.inventory_pending=false;return end
                    local ok,stats=xpcall(function() return require(module):Get() end,session.diagnostics.trace("planter_inventory"))
                    if not session.active then return end
                    local eggs=ok and type(stats)=="table" and stats.Eggs
                    if type(eggs)=="table" then
                        local snapshot={}
                        for key,n in pairs(eggs) do
                            if type(key)=="string" and type(n)=="number" then snapshot[key]=n end
                        end
                        P.inventory_data=snapshot
                        P.inventory_time=os.clock()
                    else
                        P.inventory_data=nil
                    end
                    P.inventory_pending=false
                    P.inventory_retry=os.clock()+15
                    session.diagnostics.record("planter","inventory_read_end",{ok=ok,available=P.inventory_data~=nil,elapsed_ms=math.round((os.clock()-now)*1000)})
                end)
            end
        end
        if fresh then return data end
        if P.inventory_pending then
            P.status=now-(P.inventory_started or now)>5 and "Inventory read stalled; farming continues" or "Reading planter inventory"
        else
            P.status="Inventory unavailable; farming continues"
        end
        return nil
    end
    local function count_owned(eggs,kind)
        local key=kind:gsub(" Planter$","").."Planter"
        if kind=="Planter Of Plenty" then key="Planter Of Plenty" end
        for _,k in ipairs({key,kind,kind:gsub(" ",""),"PlanterOfPlenty"}) do
            if k~="PlanterOfPlenty" or kind=="Planter Of Plenty" then
                local n=eggs[k]
                if type(n)=="number" and n>0 then return n end
            end
        end
        return 0
    end
    local function allowedField(field,home)
        return field==home or (settings.planter_travel
            and not (settings.defer_pop and (facing.tide.surge or (settings.auto_nectar and farm_region.activePop))))
    end
    local function canPlant(name,levels)
        if not P.wanted[name] then return false end
        local level=levels[name]
        if not settings.auto_nectar then return type(level)~="number" or level<P.target end
        local f=P.forecast(name,level)
        return f and f.soon
    end
    local function chooseKind(eggs,used,nectar)
        local function available(kind)
            return not used[kind] and count_owned(eggs,kind)>0
        end
        if P.kind~="Auto reusable" then return available(P.kind) and P.kind or nil end
        if available("Planter Of Plenty") then return "Planter Of Plenty" end
        for _,kind in ipairs(preferred[nectar]) do if available(kind) then return kind end end
        for i=2,#P.kinds do if available(P.kinds[i]) then return P.kinds[i] end end
    end
    local function priority(name,level)
        -- Deficit dominates travel. For comparable needs prefer the two
        -- blue-hive targets, then a shorter trip or a rested field.
        local f=P.forecast(name,level)
        local bias=name=="Comforting" and 4 or name=="Motivating" and 2 or 0
        return (f.due and 100 or 0)+f.target-f.projected+bias
    end
    local function harvestAllowed(m,job,levels)
        if not m or not m.growth or m.growth<P.harvest_at then return false end
        if not settings.auto_nectar then return true end
        if P.uncertain or not m.nectar or not P.wanted[m.nectar] then return false end
        local level=levels[m.nectar]
        if type(level)~="number" then return false end
        if level<=P.targetFor(m.nectar) then return true end
        -- A mature surplus planter can free a full slot for an actual deficit.
        local replace=job.replace
        if not replace or #P.rows<P.limit or not P.wanted[replace] or type(levels[replace])~="number"
            or levels[replace]>=P.targetFor(replace) or not allowedField(job.destination,settings.field) then return false end
        for _,other in ipairs(P.rows) do
            if other.nectar==replace or other.field==job.destination then return false end
        end
        return true
    end
    function P.next_job(id,root,field_name,harvest_only)
        local now=os.clock()
        if not settings.planters or not farm_active(id) or P.running or now<P.next_check then return nil end
        P.next_check=now+20
        local list=P.scan()
        local levels=P.nectar()
        session.diagnostics.record("planter","job_scan",{field=field_name,harvest_only=harvest_only,count=list and #list,
            detail=P.scan_detail,uncertain=P.uncertain,travel=settings.planter_travel,levels=levels,rates=P.rates})
        if not list then P.status="Planter folder unavailable";return nil end
        if settings.auto_nectar and P.uncertain then P.status="Waiting for reliable planter ownership";return end
        local occupied,used,working={},{},{}
        local harvest,harvestScore,spare,spareScore
        local ready_elsewhere,unknown,unreadable=0,0,0
        for _,m in ipairs(list) do
            if m.field then occupied[m.field]=true end
            used[m.kind]=true
            if m.nectar then working[m.nectar]=true end
            if not m.growth or not m.field then unknown+=1;continue end
            if m.growth<P.harvest_at then continue end
            if settings.auto_nectar and (not P.wanted[m.nectar] or type(levels[m.nectar])~="number") then continue end
            if not allowedField(m.field,field_name) then ready_elsewhere+=1;continue end
            if (P.blocked[m.field] or 0)>now then continue end
            local d=(root.Position-m.pos).Magnitude
            local job={action="harvest",field=m.field,model=m.model,kind=m.kind,nectar=m.nectar}
            if harvestAllowed(m,job,levels) then
                local score=settings.auto_nectar and priority(m.nectar,levels[m.nectar])-d*.01 or -d
                if not harvestScore or score>harvestScore then harvest,harvestScore=job,score end
            elseif settings.auto_nectar then
                local score=levels[m.nectar]-P.targetFor(m.nectar)-d*.01
                if not spareScore or score>spareScore then spare,spareScore=job,score end
            end
        end
        if harvest then return harvest end
        if harvest_only then P.status=unknown>0 and "Waiting for planter data" or "Monitoring mature planters";return end
        if P.uncertain or (settings.auto_nectar and unknown>0) then P.status="Planter ownership, growth or slot count uncertain";return end
        local full=#list>=P.limit
        if full and not spare then
            P.status=ready_elsewhere>0 and "Ready elsewhere | Travel deferred" or "Growing | "..#list.."/"..P.limit.." slots"
            return
        end
        local eggs
        local best,best_score
        for _,entry in ipairs(P.types) do
            local nectar=entry[1]
            local level=levels[nectar]
            if not P.wanted[nectar] or working[nectar] then continue end
            if settings.auto_nectar and type(level)~="number" then unreadable+=1;continue end
            if not canPlant(nectar,levels) or (full and level>=P.targetFor(nectar)) then continue end
            for _,field in ipairs(entry[3]) do
                if not allowedField(field,field_name) or occupied[field] or (P.blocked[field] or 0)>now then continue end
                if not eggs then
                    eggs=inventory()
                    if not farm_active(id) or not settings.planters or not eggs then return end
                end
                local kind=chooseKind(eggs,used,nectar)
                -- The harvested reusable planter will be returned to inventory.
                if not kind and full and table.find(P.kinds,spare.kind)
                    and (P.kind=="Auto reusable" or P.kind==spare.kind) then kind=spare.kind end
                if not kind then continue end
                local zone=selected_field_target(root,field)
                if not zone then continue end
                local cf=zone_bounds(zone)
                local age=now-(P.last_fields[field] or -1e9)
                local recent=age<3600 and 1-age/3600 or 0
                local distance=flat(root.Position,cf.Position)+math.abs(root.Position.Y-cf.Position.Y)*2.5
                local score
                if settings.auto_nectar then
                    score=priority(nectar,level)-distance*.01-8*recent
                else
                    score=-(type(level)=="number" and level or 50)*2-distance*.04-120*recent
                end
                if not best_score or score>best_score then
                    best,best_score={action="plant",field=field,kind=kind,nectar=nectar},score
                end
            end
        end
        if full and best then
            spare.replace,spare.destination=best.nectar,best.field
            return spare
        end
        if not best then
            if unreadable>0 then P.status="Waiting for readable nectar levels"
            elseif ready_elsewhere>0 then P.status="Ready elsewhere | Travel deferred"
            elseif full then P.status="Holding mature planters above target"
            elseif not settings.planter_travel then P.status="No planter needed or available in this field"
            else P.status="Monitoring targets and available planters" end
        end
        return best
    end
    local function get_current(job)
        local list=P.scan()
        if not list then return nil end
        for _,m in ipairs(list) do if m.model==job.model and m.field==job.field then return m end end
    end
    local function wait_route(id,nav_id,character,job_deadline)
        local until_time=math.min(os.clock()+50,job_deadline-12)
        while settings.planters and settings.planter_travel and farm_active(id) and player.Character==character
            and generation==nav_id and os.clock()<until_time do
            if not route_cache.busy then return navigation_status=="Destination reached" end
            task.wait(.2)
        end
        if generation==nav_id then cancel_navigation() end
        return false
    end
    local function interact(m,root,active,job)
        return session.clickAction("harvest",m.kind,function()
            return active() and harvestAllowed(m,job,P.levels) and m.model.Parent and flat(root.Position,m.pos)<=6
                and math.abs(root.Position.Y-m.pos.Y)<=7
        end)
    end
    function P.perform(id,job,character,humanoid,root)
        local deadline=os.clock()+(job.field==settings.field and 30 or 75)
        local function active()
            return farm_active(id) and settings.planters and (settings.planter_travel or job.field==settings.field)
                and player.Character==character and root.Parent and humanoid.Health>0 and os.clock()<deadline
        end
        local function fail(reason)
            P.status=reason
            session.diagnostics.record("planter","job_failed",{action=job.action,field=job.field,kind=job.kind,reason=reason,position=session.diagnostics.vec(root.Position)})
            P.blocked[job.field]=os.clock()+180
            P.next_check=math.max(P.next_check,os.clock()+120)
        end
        if not active() then return end
        P.status=(job.action=="plant" and "Planting " or "Harvesting ")..job.kind.." | "..job.field
        P.lastDecision=(job.action=="plant" and "Plant " or "Harvest ")..(job.nectar or job.kind).." in "..job.field
        if job.replace then P.lastDecision..=" for "..job.replace end
        farm_status=P.status
        local zone=selected_field_target(root,job.field)
        if not zone then fail("Planter field unavailable");return end
        local cf,size=zone_bounds(zone)
        if not inside_farm(cf,size,root.Position,0) then
            if not settings.planter_travel then fail("Planter travel disabled");return end
            if not wait_route(id,navigate(nil,job.field),character,deadline) then
                if farm_active(id) then fail("Planter route failed or timed out: "..job.field) end
                return
            end
        end
        if not active() then return end
        if not inside_farm(cf,size,root.Position,0) then fail("Not inside planter field");return end
        if job.action=="harvest" then
            local m=get_current(job)
            if not harvestAllowed(m,job,P.nectar()) then fail("Harvest state changed");return end
            local params=ground_params(character,root)
            local floor=workspace:Raycast(root.Position,Vector3.new(0,-10,0),params)
            local height=floor and math.clamp(root.Position.Y-floor.Position.Y,2,4.5) or 3
            local approaches={}
            for _,offset in ipairs({Vector3.new(3,0,0),Vector3.new(-3,0,0),Vector3.new(0,0,3),Vector3.new(0,0,-3),Vector3.new(2,0,2),Vector3.new(-2,0,-2)}) do
                local point=farm_floor(cf,size,m.pos+offset,params,height,root.Position.Y-height)
                if point then approaches[#approaches+1]=point end
            end
            table.sort(approaches,function(a,b) return (a-root.Position).Magnitude<(b-root.Position).Magnitude end)
            if flat(root.Position,m.pos)>4.5 or math.abs(root.Position.Y-m.pos.Y)>7 then
                local reached=false
                local nav_id=generation
                for i=1,math.min(#approaches,3) do
                    if not active() then break end
                    local point=approaches[i]
                    local abort=function() return not active() end
                    if clear_farm_walk(root,point,params) then
                        reached=walk_segment(humanoid,root,point,nav_id,5,abort,3)
                    else
                        reached=stage_native(humanoid,root,point,nav_id,false,abort)
                    end
                    if reached and flat(root.Position,m.pos)<=6 then break end
                    reached=false
                end
                if not reached then if active() then fail("Planter approach failed: no reachable side") end;return end
            end
            if not active() then return end
            humanoid:MoveTo(root.Position)
            m=get_current(job)
            if not harvestAllowed(m,job,P.nectar()) or flat(root.Position,m.pos)>6
                or math.abs(root.Position.Y-m.pos.Y)>7 then fail("Harvest proximity/state unconfirmed");return end
            local sent,method=interact(m,root,active,job)
            session.diagnostics.record("planter","harvest_interaction",{sent=sent,method=method,kind=m.kind,growth=m.growth,field=m.field})
            if not sent then fail(method or "Harvest action unavailable");return end
            P.status="Verifying harvest | "..method
            local verify_until=os.clock()+8
            while active() and m.model.Parent and os.clock()<verify_until do task.wait(.2) end
            if not active() then return end
            if m.model.Parent then fail("Harvest unconfirmed via "..method.."; check game prompt");return end
            P.harvested+=1
            P.inventory_data=nil
            P.inventory_retry=0
            P.last_fields[job.field]=os.clock()
            P.status="Harvested "..job.kind
            session.diagnostics.record("planter","harvest_confirmed",{kind=job.kind,field=job.field})
            -- Walk across the local reward area; no remote collection or
            -- changes to the bee-only token priority catalog.
            for _,offset in ipairs({Vector3.zero,Vector3.new(4,0,0),Vector3.new(0,0,4),Vector3.new(-4,0,0),Vector3.new(0,0,-4)}) do
                if not active() then break end
                local p=farm_floor(cf,size,m.pos+offset,params,height,root.Position.Y-height)
                if p and clear_farm_walk(root,p,params) then walk_segment(humanoid,root,p,generation,3,function() return not active() end,3) end
            end
        else
            local list=P.scan()
            if not list or P.uncertain or #list>=P.limit then fail("Planter slots changed");return end
            for _,m in ipairs(list) do
                if m.field==job.field or m.kind==job.kind or m.nectar==job.nectar then fail("Field, nectar or planter already occupied");return end
            end
            if P.kind~="Auto reusable" and P.kind~=job.kind then fail("Planter selection changed");return end
            local eggs=inventory()
            -- A cross-field walk can outlast the inventory cache.
            local timeout=math.min(deadline,os.clock()+3)
            while not eggs and P.inventory_pending and active() and os.clock()<timeout do
                task.wait(.2)
                eggs=inventory()
            end
            if not active() then return end
            if not eggs or count_owned(eggs,job.kind)<1 then fail("Planter inventory changed");return end
            if not canPlant(job.nectar,P.nectar()) then fail("Nectar target changed");return end
            if not inside_farm(cf,size,root.Position,2) or humanoid.FloorMaterial==Enum.Material.Air then
                fail("No grounded planting spot");return
            end
            humanoid:MoveTo(root.Position)
            local sent,why=session.clickAction("item",job.kind,function()
                return active() and canPlant(job.nectar,P.levels) and inside_farm(cf,size,root.Position,2)
                    and humanoid.FloorMaterial~=Enum.Material.Air
            end)
            if not sent then fail(why);return end
            local deadline=os.clock()+8
            local confirmed=false
            repeat
                local updated=P.scan()
                for _,m in ipairs(updated or {}) do
                    if m.field==job.field and m.kind==job.kind then confirmed=true;break end
                end
                if confirmed or not active() then break end
                task.wait(.25)
            until os.clock()>=deadline
            if not active() then return end
            if not confirmed then fail("Placement unconfirmed; no rapid retries");return end
            P.placed+=1
            P.inventory_data=nil
            P.inventory_retry=0
            P.status="Planted "..job.kind.." | "..job.field
            session.diagnostics.record("planter","placement_confirmed",{kind=job.kind,field=job.field})
        end
        P.next_check=math.max(P.next_check,os.clock()+120)
    end
end

-- Supply decisions run on the farming worker. Only optional booster travel exits gathering.
do
    local S=session.supplies
    local blue={blueflowerfield=true,bamboofield=true,pinetreeforest=true,stumpfield=true}
    local mixed={sunflowerfield=true,dandelionfield=true,spiderfield=true,cloverfield=true,
        pineapplepatch=true,pumpkinpatch=true,cactusfield=true,mountaintopfield=true}
    function S.booster(field)
        local key=normalize_name(field)
        return blue[key] and "Blue Field Booster" or mixed[key] and "Field Booster" or nil
    end
    local function count(eggs,name)
        for key,n in pairs(eggs) do
            if type(key)=="string" and normalize_name(key)==normalize_name(name) and type(n)=="number" then return n end
        end
        return 0
    end
    local function inventory()
        local cache=game:GetService("ReplicatedStorage"):FindFirstChild("ClientStatCache")
        if not cache or not cache:IsA("ModuleScript") then return end
        local ok,data=pcall(function() return require(cache):Get() end)
        if ok and type(data)=="table" and type(data.Eggs)=="table" then return data.Eggs end
    end
    local function buffs(field)
        local screen=pg:FindFirstChild("ScreenGui")
        if not screen then return end
        local out,found={},false
        local target=normalize_name(field)
        local function read(text)
            if type(text)~="string" then return end
            local key=normalize_name(text)
            if key==target.."boost" or key=="fieldboost"..target or key==target.."fieldboost"
                or key==target or key=="boost"..target then out.field=true end
            for _,item in ipairs(S.items) do
                if key==normalize_name(item[2]) then out[item[1]]=true end
            end
        end
        for _,grid in ipairs(screen:GetChildren()) do
            if grid.Name~="TileGrid" or not grid:IsA("GuiObject") or not grid.Visible then continue end
            found=true
            for _,tile in ipairs(grid:GetChildren()) do
                if not tile:IsA("GuiObject") or not tile.Visible then continue end
                read(tile.Name)
                read(tile:GetAttribute("BuffName"))
                read(tile:GetAttribute("BuffType"))
                read(tile:GetAttribute("DisplayName"))
                read(tile:GetAttribute("Field"))
                local title=tile:FindFirstChild("Title")
                if title and title:IsA("TextLabel") then read(title.Text) end
            end
        end
        return found and out or nil
    end
    function S.choose(now,field,live,eggs,active)
        local function ready(key,name)
            return now>=(S.blocked[name] or 0) and now>=(S.untilTime[name] or 0)
                and count(eggs,name)>settings["keep_"..key]
        end
        if settings.auto_boost then
            if live.field or now<(S.untilTime[field] or 0) then S.fieldStatus=field.." boosted"
            elseif settings.defer_pop and facing.tide.surge then S.fieldStatus="Waiting for Tidal Surge"
            elseif active then S.fieldStatus="Waiting for Pop Star"
            elseif S.boostWait==math.huge then S.fieldStatus="Unconfirmed boost | Paused until next run"
            elseif now<(S.boostWait or 0) then S.fieldStatus="Waiting for boost result"
            else
                local toy=settings.use_booster and S.booster(field)
                if toy and now>=(S.blocked[toy] or 0) then return "booster",toy end
                local dice=S.dice[settings.dice_type]
                if dice~="Off" and S.rolls<settings.dice_limit and ready("dice",dice) then
                    return "dice",dice,0
                end
                if settings.use_glitter and ready("glitter","Glitter") then return "glitter","Glitter",900 end
                S.fieldStatus="No eligible boost | Dice "..S.rolls.."/"..settings.dice_limit
            end
        else S.fieldStatus="Off" end
        if not settings.auto_supplies then S.status="Off";return end
        if live.super or now<(S.untilTime["Super Smoothie"] or 0) then S.status="Super Smoothie active";return end
        for _,item in ipairs(S.items) do
            local key,name,seconds=table.unpack(item)
            if key~="glitter" and settings["use_"..key] and not live[key] and ready(key,name) then
                return key,name,seconds
            end
        end
        S.status="Monitoring buffs and reserves"
    end
    function S.check(id,field,valid)
        local now=os.clock()
        S.nextCheck=now+4
        local live=buffs(field)
        if not live then S.status="Waiting for buff grid";S.fieldStatus=S.status;return end
        local eggs=inventory()
        local key,name,seconds=S.choose(now,field,live,eggs or {},farm_region.activePop)
        if not eggs then S.status="Inventory unavailable" end
        if not key or not valid() then return end
        if key=="booster" then return name end
        local before=count(eggs,name)
        local function allowed()
            local current=buffs(field)
            if not current or current[key] or ((key=="dice" or key=="glitter") and current.field) then return false end
            if not valid() or count(eggs,name)<=settings["keep_"..key] then return false end
            if key=="dice" then return settings.auto_boost and S.dice[settings.dice_type]==name and S.rolls<settings.dice_limit end
            if key=="glitter" then return settings.auto_boost and settings.use_glitter end
            return settings.auto_supplies and settings["use_"..key]
        end
        if not allowed() then return end
        release_collector()
        S.blocked[name]=now+60
        local sent,detail=session.clickAction("supply",name,allowed)
        if key=="dice" and (sent or tostring(detail):find("Input missed",1,true)) then S.rolls+=1 end
        S.pending={key=key,name=name,before=before,seconds=seconds,field=field,time=os.clock(),sent=sent,detail=detail}
        S.status="Checking "..name
        S.nextCheck=os.clock()+2
    end
    function S.verify()
        local p=S.pending
        local now=os.clock()
        S.nextCheck=now+2
        local eggs=inventory()
        local live=buffs(p.field) or {}
        local boosted=live.field and (p.key=="dice" or p.key=="glitter")
        local used=live[p.key] or boosted or (eggs and count(eggs,p.name)<p.before)
        if not used and now-p.time<6 then return end
        S.pending=nil
        if used then
            if p.key=="dice" and not p.sent and not tostring(p.detail):find("Input missed",1,true) then S.rolls+=1 end
            S.untilTime[p.name]=now+p.seconds
            S.blocked[p.name]=now+10
            if p.key=="glitter" then S.untilTime[p.field]=now+900 end
        else
            S.blocked[p.name]=math.huge
        end
        if p.key=="dice" or p.key=="glitter" then
            S.boostWait=used and now+10 or math.huge
        end
        S.last=p.name..(used and " confirmed" or " unconfirmed | "..tostring(p.detail):sub(1,45))
        session.diagnostics.record("farm","supply_result",{name=p.name,confirmed=not not used,field=p.field,boosted=not not boosted,detail=p.detail})
    end
    function S.travel(id,name,field,root)
        S.blocked[name]=os.clock()+300
        local toys=workspace:FindFirstChild("Toys")
        local toy=toys and toys:FindFirstChild(name)
        local pad=toy and toy:FindFirstChild("Platform",true)
        if not pad or not pad:IsA("BasePart") then S.fieldStatus=name.." pad unavailable";return end
        local function active()
            local live=buffs(field)
            return live and not live.field and farm_active(id) and settings.auto_boost and settings.use_booster and settings.field==field
                and pad.Parent and root.Parent and (root.Position-pad.Position).Magnitude<8
        end
        farm_status="Walking to "..name
        local reached=wait_farm_navigation(id,navigate(pad,name),90)
        if not reached or not active() then S.fieldStatus=name.." unavailable";return end
        local sent,detail=session.clickAction("booster",name,active)
        if sent then
            S.blocked[name]=os.clock()+3600
            S.boostWait=os.clock()+12
        end
        S.nextCheck=os.clock()+5
        S.last=name.." | "..tostring(detail)
    end
end

function config_store.snapshot()
    local tokens={}
    for _,entry in ipairs(token_entries) do
        local id=entry[1]
        tokens[id]={weight=token_priority[id],enabled=token_enabled[id],dupe=entry.dupe,priority=entry.priority}
    end
    local P=planter_service
    local wanted={}
    for _,entry in ipairs(P.types) do wanted[entry[1]]=P.wanted[entry[1]] end
    return {schema=config_store.schema,settings=config_store.settings_snapshot(),tokens=tokens,
        planters={kind=P.kind,limit=P.limit,target=P.target,harvest_at=P.harvest_at,wanted=wanted,targets=P.targets,lead=P.lead}}
end


local function gather_field(id,field_name,character,humanoid,root,target,region_state)
    local full_cf,full_size=zone_bounds(target)
    local cf,size=full_cf,full_size
    local params=ground_params(character,root)
    local floor=workspace:Raycast(root.Position,Vector3.new(0,-10,0),params)
    local root_height=floor and math.clamp(root.Position.Y-floor.Position.Y,2,4.5) or 3
    if not inside_farm(cf,size,root.Position,0) then return "reenter","Outside field" end
    local ground_y=floor and floor.Position.Y or root.Position.Y-root_height
    local why
    cf,size,why=farm_region.prepare(region_state,id,character,humanoid,root,full_cf,full_size,params,root_height,ground_y)
    if not cf then return "reenter",why or "Anchor unavailable" end
    if not farm_active(id) then return "failed","Stopped" end
    session.gathering=id
    local selected=settings.farm_pattern
    local grid=selected~="Stationary" and make_farm_pattern(cf,size,params,root_height,ground_y) or nil
    local pattern=grid or {}
    local routes={Balanced=grid}
    local routeMode
    if selected=="Stationary" then
        region_state.rest=region_state.rest or root.Position
        humanoid:MoveTo(root.Position)
    else region_state.rest=nil end
    session.diagnostics.record("farm","gather_ready",{id=id,field=field_name,region=region_state.label,pattern_points=#pattern,position=session.diagnostics.vec(root.Position),ground_y=ground_y,sprinkler=region_state.sprinkler_status})
    -- A missing roaming grid must not prevent collector activation.
    -- Try nearby floor samples and keep digging in place if none are safe.
    local function local_roam()
        local best,best_distance
        for _,radius in ipairs({6,10}) do
            for i=0,7 do
                local angle=i*math.pi/4
                local sample=root.Position+Vector3.new(math.cos(angle)*radius,0,math.sin(angle)*radius)
                local point=farm_floor(cf,size,sample,params,root_height,root.Position.Y-root_height)
                if point and clear_farm_walk(root,point,params) then
                    local distance=(point-root.Position).Magnitude
                    if distance>3 and (not best_distance or distance>best_distance) then
                        best,best_distance=point,distance
                    end
                end
            end
            if best then break end
        end
        return best
    end
    local ignored=setmetatable({},{__mode="k"})
    local pattern_index=1
    local function setRoute(mode)
        if routeMode==mode then return end
        if not grid then
            grid=make_farm_pattern(cf,size,params,root_height,ground_y)
            routes.Balanced=grid
        end
        routes[mode]=routes[mode] or farm_region.orderPattern(grid,cf,size,mode)
        pattern,routeMode,pattern_index=routes[mode],mode,1
        if mode=="Buff" then return end
        local closest=math.huge
        for index,p in ipairs(pattern) do
            local distance=(p-root.Position).Magnitude
            if distance<closest then closest=distance;pattern_index=index end
        end
    end
    local target_point,focus,holdUntil
    local seen=setmetatable({},{__mode="k"})
    local target_deadline=0
    local next_token_scan=0
    local next_swing=0
    local last_gain=os.clock()
    local gathering_since=last_gain
    local confirmed_gain=false
    local planter_tick=last_gain
    local last_pollen,_,last_honey=backpack_stats()
    local collector_mode="tool"
    local last_switch=os.clock()
    local facing_failed=false
    local next_status=0
    local consecutive_blocked=0
    local next_roam_retry=0
    local blocked_points={}
    local target_progress_at=os.clock()
    local target_best=math.huge
    local last_move_refresh=0
    local catching,catchUntil,catchGoal,landingUntil
    local nextSticker=0
    while farm_active(id) and player.Character==character and humanoid.Health>0 and target.Parent do
        local now=os.clock()
        if settings.field~=field_name then return "failed","Field changed" end
        if catching and now>=catchUntil then ignored[catching]=now+5 end
        local catch=farm_region.catch(full_cf,full_size,root,params,root_height,ground_y,ignored,catching)
        if farm_region.stats then farm_region.stats.combo(catch,root.Position,now) end
        if catch then landingUntil=catch.disk and now+.22 or nil end
        if not catch and landingUntil and now<landingUntil and catchGoal and settings.combo_coconuts then
            catch={obj=catching,point=catchGoal,combo=true,title="Combo coconut"}
        end
        if not catch then
            landingUntil=nil
            if catching or now>=nextSticker then
                nextSticker=now+.2
                catch=farm_region.sticker(full_cf,full_size,root,params,root_height,ground_y,ignored,catching)
            end
        end
        local pollen,capacity,honey=backpack_stats()
        -- Long pickups and duplicate holds can pause normal target scans.
        if settings.tide_popper and now-(farm_region.buffAt or -10)>1.2 then
            farm_region.updatePop(now,farm_region.buffLevels(),workspace:FindFirstChild("Particles"))
        end
        if pollen and capacity and pollen>=capacity and not (catch and catch.combo) then return "full","Backpack full" end
        if not catch and not catching and farm_region.balloonDue then
            local reason=farm_region.balloonDue(now,capacity)
            if reason then return "balloon",reason end
        end
        if not catch and catching and catchGoal then
            session.diagnostics.record("farm","pickup_end",{distance=(root.Position-catchGoal).Magnitude,point=session.diagnostics.vec(catchGoal)})
        end
        if not catch and not inside_farm(cf,size,root.Position,0) then
            if catching and inside_farm(full_cf,full_size,root.Position,0) then return "return_anchor","Pickup ended outside farming region" end
            return "reenter","Left "..(region_state.label or "field").." boundary"
        end
        if not catch and catching then
            catching,catchGoal=nil,nil
            next_token_scan=0
        end

        local supplies=session.supplies
        if supplies and not catch and not main.Visible and now>=supplies.nextCheck
            and (supplies.pending or settings.auto_supplies or settings.auto_boost) then
            local function valid()
                local fill,limit=backpack_stats()
                return fill and limit and fill<limit and farm_active(id) and settings.field==field_name and player.Character==character
                    and root.Parent and humanoid.Health>0 and not main.Visible
                    and inside_farm(full_cf,full_size,root.Position,0)
                    and not farm_region.catch(full_cf,full_size,root,params,root_height,ground_y,ignored,nil)
            end
            if supplies.pending then supplies.verify()
            elseif pollen and capacity and pollen<capacity then
                local toy=supplies.check(id,field_name,valid)
                if toy then return "booster",toy end
            end
            if not farm_active(id) then return "failed","Stopped" end
            if supplies.pending then task.wait(.05);continue end
        end
        local stats_pending=settings.convert and (pollen==nil or capacity==nil)
        -- Unknown capacity disables only the conversion decision, not digging.
        if (pollen and last_pollen and pollen~=last_pollen) or (honey and last_honey and honey>last_honey) then
            last_gain=now
        end
        if pollen and last_pollen and pollen>last_pollen then confirmed_gain=true end
        last_pollen,last_honey=pollen,honey

        -- Mature harvests do not depend on pollen-stat availability or a
        -- single uninterrupted backpack cycle. Placement still requires gain.
        local P=planter_service
        if P.farm_id~=id then P.farm_id=id;P.farm_seconds=0 end
        if not main.Visible then P.farm_seconds=(P.farm_seconds or 0)+math.clamp(now-planter_tick,0,.5) end
        planter_tick=now
        if not catch and settings.planters and now>=P.next_check then
            if P.farm_seconds<10 or main.Visible then
                P.status="Waiting for 10s of farming"
                P.next_check=now+2
            else
                local harvest_only=now-gathering_since<30 or not confirmed_gain or now-last_gain>10
                local ok,job=xpcall(function() return P.next_job(id,root,field_name,harvest_only) end,session.diagnostics.trace("planter_scheduler"))
                if not farm_active(id) then return "failed","Stopped" end
                if not ok then
                    planter_service.status="Planter scan error: "..tostring(job):sub(1,100)
                    planter_service.next_check=now+120
                elseif job then
                    return "planter",job
                end
            end
        end

        if main.Visible then release_collector() end
        if not facing_failed and (settings.face_bubbles or settings.face_balloons) then
            local ok,err=pcall(facing.update,humanoid,root,full_cf,full_size)
            if not ok then
                facing.release();facing_failed=true
                session.diagnostics.record("farm","facing_error",{reason=tostring(err)})
            end
        elseif facing.humanoid then facing.release() end
        if now>=next_swing then
            if not main.Visible and pollen~=nil and now-last_gain>=9 and now-last_switch>=9 then
                release_collector()
                collector_mode=collector_mode=="tool" and "touch" or "tool"
                session.diagnostics.record("collector","mode_switch",{mode=collector_mode,reason="no gain",pollen=pollen,seconds_without_gain=now-last_gain})
                last_switch=now
            end
            local tool=character:FindFirstChildOfClass("Tool")
            if main.Visible then
                dig_method="Minimize Aries to resume collector"
                next_swing=now+.3
                last_switch=now
            elseif collector_mode=="tool" and tool then
                release_touch()
                if farm_tool then
                    pcall(function() farm_tool:Deactivate() end)
                    farm_tool=nil
                end
                local ok=pcall(function() tool:Activate() end)
                if ok then
                    farm_tool=tool;farm_attempts+=1;dig_method="Equipped tool activation"
                    next_swing=now+.55
                else
                    collector_mode="touch";last_switch=now;next_swing=now+.15
                    dig_method="Tool activation unavailable; switching input"
                end
            else
                if farm_tool then pcall(function() farm_tool:Deactivate() end);farm_tool=nil end
                local ok,method,new_hold=dig_once(character,humanoid)
                if not farm_active(id) then return "failed","Stopped" end
                dig_method=method
                if new_hold then farm_attempts+=1 end
                next_swing=now+(ok and .25 or 1)
            end
        end

        if catch then
            -- Keep digging, but preempt tokens, Smiley holds and roaming until impact.
            if catching~=catch.obj or (catch.disk and catchGoal and (catchGoal-catch.point).Magnitude>3) then
                catching,catchUntil,catchGoal=catch.obj,now+(catch.sticker and 10 or 6),nil
                target_point,focus,holdUntil=nil,nil,nil
                session.diagnostics.record("farm",catch.sticker and "sticker_target" or "coconut_target",{combo=catch.combo,paired=catch.paired,distance=(root.Position-catch.point).Magnitude,marker=catch.obj.Name,point=session.diagnostics.vec(catch.point)})
            end
            if not catchGoal or (catchGoal-catch.point).Magnitude>.6 or now-last_move_refresh>.25 then
                catchGoal=catch.point
                humanoid:MoveTo(catchGoal)
                last_move_refresh=now
            end
            farm_status=(catch.sticker and "Collecting " or "Catching ")..catch.title.." | "..field_name
            token_status=catch.title
            task.wait(.05)
            continue
        end
        if selected~=settings.farm_pattern then
            selected=settings.farm_pattern
            region_state.rest=selected=="Stationary" and root.Position or nil
            target_point,focus,holdUntil,routeMode=nil,nil,nil,nil
            next_token_scan,next_roam_retry,consecutive_blocked=0,0,0
            humanoid:MoveTo(root.Position)
        end
        if focus and (not focus.obj.Parent or not focus.body.Parent or not settings[focus.key]) then
            target_point,focus,holdUntil=nil,nil,nil
            next_token_scan=0
        end
        if target_point then
            local delta=root.Position-target_point
            local close=Vector2.new(delta.X,delta.Z).Magnitude<(focus and 1.8 or 2.7) and math.abs(delta.Y)<3.5
            if close then
                if focus and focus.hold and not holdUntil then
                    holdUntil=now+focus.hold
                    humanoid:MoveTo(root.Position)
                end
                if not holdUntil or now>=holdUntil then
                    if focus then
                        ignored[focus.obj]=now+(focus.hold and 1 or 5)
                        if focus.key=="under_balloons" and farm_region.pattern=="Balloon" then
                            -- Other pickups can still interrupt. Don't walk off to a grid
                            -- point while this balloon is on its one-second revisit delay.
                            next_roam_retry=now+1.4
                            farm_region.patternUntil=now+1.4
                        end
                        if focus.key=="tokens" or focus.key=="farm_dupes" then farm_token_visits+=1 end
                        if farm_region.stats then farm_region.stats.visit(focus) end
                    end
                    target_point,focus,holdUntil=nil,nil,nil
                    next_token_scan=0
                    consecutive_blocked=0
                end
            elseif now>=target_deadline or (now-target_progress_at>2.5 and not main.Visible) then
                session.diagnostics.record("farm","target_timeout",{kind=focus and focus.key or "roam",position=session.diagnostics.vec(root.Position),target=session.diagnostics.vec(target_point),distance=delta.Magnitude})
                if focus then ignored[focus.obj]=now+8 else blocked_points[target_point]=now+15 end
                target_point,focus,holdUntil=nil,nil,nil
                consecutive_blocked+=1
            else
                holdUntil=nil
                if delta.Magnitude<target_best-.45 then target_best=delta.Magnitude;target_progress_at=now end
                if now-last_move_refresh>=1.4 and now-target_progress_at>1.15 and not main.Visible then
                    humanoid:MoveTo(target_point);last_move_refresh=now
                end
            end
        end
        if consecutive_blocked>=6 then
            target_point,focus,holdUntil=nil,nil,nil
            consecutive_blocked=0
            next_roam_retry=now+2
            humanoid:MoveTo(root.Position)
        end
        if now>=next_token_scan and not (holdUntil and focus and focus.key=="farm_dupes") then
            next_token_scan=now+(selected=="Stationary" and 1 or .3)
            local pick=farm_region.pick(cf,size,root,params,root_height,ignored,ground_y,focus and focus.obj,seen)
            local same=pick and focus and pick.obj==focus.obj
            if same then
                focus.bonus=pick.bonus
                if focus.hold~=pick.hold then
                    focus.hold=pick.hold
                    if holdUntil then holdUntil=math.min(holdUntil,now+(pick.hold or 0)) end
                end
            end
            if same and pick.weight~=focus.weight then
                focus.weight,focus.title=pick.weight,pick.title
                token_status=pick.title.." | Weight "..pick.weight
            end
            if focus and not same and not pick then
                -- Drop a missing or filtered target so the roaming pattern can resume.
                focus,target_point,holdUntil=nil,nil,nil
            end
            if pick and (not focus or (same and (pick.point-target_point).Magnitude>2)
                or (not same and (pick.locked or holdUntil or now-last_move_refresh>=.45))) then
                focus,target_point,holdUntil=pick,pick.point,nil
                token_status=pick.title.." | Weight "..pick.weight
                session.diagnostics.record("farm","move_target",{kind=pick.key,name=pick.title,target=session.diagnostics.vec(pick.point),priority=pick.weight,cluster_bonus=pick.bonus})
                target_best=(root.Position-pick.point).Magnitude
                target_deadline=now+math.clamp(target_best/math.max(humanoid.WalkSpeed or 16,1)+3,5,10)
                target_progress_at=now;last_move_refresh=now
                humanoid:MoveTo(pick.point)
            elseif not focus then token_status=selected=="Stationary" and "Holding position" or "Scanning field" end
        end
        if selected=="Stationary" then
            -- Return to the original spot after an enabled special pickup.
            local rest=region_state.rest
            if rest and not target_point and now>=next_roam_retry and (root.Position-rest).Magnitude>3 then
                next_roam_retry=now+2
                if inside_farm(cf,size,rest,0) and clear_farm_walk(root,rest,params) then
                    target_point=rest
                    target_best=(root.Position-rest).Magnitude
                    target_deadline=now+math.clamp(target_best/math.max(humanoid.WalkSpeed,1)+3,4,10)
                    target_progress_at,last_move_refresh=now,now
                    humanoid:MoveTo(rest)
                end
            end
        elseif not target_point and now>=next_roam_retry then
            setRoute(farm_region.pattern or "Balanced")
            for _=1,#pattern do
                local p=pattern[pattern_index]
                pattern_index=pattern_index%#pattern+1
                if (blocked_points[p] or 0)<=now and (root.Position-p).Magnitude>=2.8 and clear_farm_walk(root,p,params) then
                    target_point=p
                    session.diagnostics.record("farm","move_target",{kind="pattern",target=session.diagnostics.vec(p)})
                    target_deadline=now+math.clamp((root.Position-p).Magnitude/math.max(humanoid.WalkSpeed,1)+3,4,7)
                    target_best=(root.Position-p).Magnitude;target_progress_at=now;last_move_refresh=now
                    humanoid:MoveTo(p)
                    break
                end
            end
            if not target_point then
                local point=local_roam()
                if point then
                    target_point=point
                    session.diagnostics.record("farm","move_target",{kind="local",target=session.diagnostics.vec(point)})
                    target_deadline=now+5
                    target_best=(root.Position-point).Magnitude;target_progress_at=now;last_move_refresh=now
                    humanoid:MoveTo(point)
                else
                    session.diagnostics.record("farm","no_roam_target",{position=session.diagnostics.vec(root.Position),pattern_points=#pattern})
                    humanoid:MoveTo(root.Position)
                    next_roam_retry=now+2
                end
            end
        end
        if now>=next_status then
            next_status=now+.5
            local prefix=focus and focus.title or (target_point and "Digging + roaming" or "Digging in place")
            prefix=(farm_region.pattern or selected).." | "..prefix
            farm_status=prefix.." | "..field_name.." / "..(region_state.label or "Field").." | "..(region_state.sprinkler_status or "").." | "..farm_attempts.." activations | "..dig_method
            if facing.status~="Idle" then farm_status=farm_status.." | "..facing.status end
            if stats_pending then farm_status=farm_status.." | Capacity/stats unknown; conversion waiting" end
            if now-last_gain>18 and pollen~=nil then farm_status=farm_status.." | No stat gain detected" end
        end
        task.wait(.08)
    end
    return "failed","Character or field unavailable"
end

local function start_farming()
    if not session.active then return end
    if session.hive_claim_active then
        settings.farming=false
        farm_status="Waiting for hive claim; farm queued"
        if session.farm_after_claim then return end
        session.farm_after_claim=true
        local id=farm_generation
        task.spawn(function()
            while session.active and session.hive_claim_active and id==farm_generation and session.farm_after_claim do task.wait(.2) end
            local queued=session.farm_after_claim
            session.farm_after_claim=false
            if session.active and queued and id==farm_generation then start_farming() end
        end)
        return
    end
    stop_dig_test()
    stop_farming()
    stop_hive_claim()
    cancel_navigation()
    settings.farming=true
    farm_running=true
    local id=farm_generation
    local field_name=settings.field
    local region_state={}
    farm_attempts,farm_cycles,farm_token_visits=0,0,0
    facing.tide.reset()
    session.metrics.reset()
    for name,t in pairs(session.supplies.blocked) do
        if t==math.huge then session.supplies.blocked[name]=nil end
    end
    if session.supplies.boostWait==math.huge then session.supplies.boostWait=nil end
    session.supplies.rolls=0
    session.supplies.nextCheck=os.clock()+5
    farm_region.phase,farm_region.recoverUntil,farm_region.buffAt=nil,nil,nil
    farm_region.pattern,farm_region.selectedPattern,farm_region.patternReason=nil,nil,nil
    farm_region.lastTrip,farm_region.nextBalloon=os.clock(),0
    farm_region.amountNow,farm_region.balloonStatus,farm_region.blessing=nil,nil,nil
    dig_method="Detecting collector"
    farm_status="Starting "..field_name
    session.diagnostics.record("farm","start",{id=id,field=field_name})
    main.Visible=false
    task.spawn(function()
        local ok,err=xpcall(function()
            local recovery=0
            local balloonTrip
            while farm_active(id) do
                local character=player.Character
                local humanoid=character and character:FindFirstChildOfClass("Humanoid")
                local root=character and character:FindFirstChild("HumanoidRootPart")
                if not humanoid or not root or humanoid.Health<=0 then farm_status="Character unavailable";break end
                local pollen,capacity=backpack_stats()
                local full=pollen and capacity and pollen>=capacity
                if full or (balloonTrip and settings.smart_balloon and settings.convert) then
                    if not settings.convert then farm_status="Backpack full | Auto Convert disabled";break end
                    if not convert_at_owned_hive then farm_status="Conversion unavailable";break end
                    if full and farm_region.tryMicro(id) then
                        session.diagnostics.record("farm","micro_space_restored",{})
                        recovery=0
                        continue
                    end
                    if not farm_active(id) then return end
                    local optional=not full and balloonTrip
                    balloonTrip=nil
                    local converted,reason=convert_at_owned_hive(id,optional)
                    if farm_generation==id then session.metrics.atHive=false end
                    if not farm_active(id) then return end
                    if not converted then farm_status=reason;break end
                    farm_region.lastTrip=os.clock()
                    farm_region.cooldown=os.clock()+90
                    farm_region.balloonStatus=reason
                    if reason~="Balloon unconfirmed" then farm_cycles+=1 end
                    session.diagnostics.record("farm","conversion_end",{trigger=optional or "Full",result=reason})
                    recovery=0
                else
                    local target,reason=selected_field_target(root,field_name)
                    if not target then farm_status=reason or "Field unavailable";break end
                    local cf,size=zone_bounds(target)
                    if not inside_farm(cf,size,root.Position,0) then
                        farm_status="Walking to "..field_name
                        local reached,why=wait_farm_navigation(id,navigate(),310)
                        if not farm_active(id) then return end
                        if not reached then farm_status="Navigation failed: "..why;break end
                    end
                    farm_status="Arrived | Starting collector"
                    if player.Character~=character or not root.Parent then farm_status="Character changed during travel";break end
                    local result,detail=gather_field(id,field_name,character,humanoid,root,target,region_state)
                    if session.gathering==id then session.gathering=nil end
                    session.diagnostics.record("farm","gather_end",{id=id,result=result,detail=result~="planter" and detail or nil})
                    if not farm_active(id) then return end
                    release_collector()
                    humanoid:MoveTo(root.Position)
                    if result=="balloon" then balloonTrip=detail
                    elseif result=="full" or result=="return_anchor" then recovery=0
                    elseif result=="booster" then
                        session.supplies.travel(id,detail,field_name,root)
                        recovery=0
                    elseif result=="planter" then
                        local P=planter_service
                        P.running=id
                        P.next_check=math.max(P.next_check,os.clock()+120)
                        session.diagnostics.record("planter","job_start",{action=detail.action,field=detail.field,kind=detail.kind,nectar=detail.nectar,replace=detail.replace})
                        local job_started=os.clock()
                        local job_ok,job_err=xpcall(function() P.perform(id,detail,character,humanoid,root) end,session.diagnostics.trace("planter_job"))
                        session.diagnostics.record("planter","job_end",{ok=job_ok,status=P.status,elapsed_ms=math.round((os.clock()-job_started)*1000)})
                        if P.running==id then P.running=nil end
                        if not farm_active(id) then return end
                        if route_cache.busy then cancel_navigation() end
                        humanoid:MoveTo(root.Position)
                        P.next_check=math.max(P.next_check,os.clock()+120)
                        if not job_ok then
                            P.status="Planter job error: "..tostring(job_err):sub(1,100)
                            P.blocked[detail.field]=os.clock()+180
                        end
                        farm_status="Resuming "..field_name.." after planter job"
                        recovery=0
                    elseif result=="reenter" then
                        recovery+=1
                        if recovery>2 then farm_status=detail;break end
                        farm_status="Recovering farming anchor"
                        -- Inside the full field, the next gather pass walks
                        -- back to the same quadrant without rerouting to the field.
                        if not inside_farm(cf,size,root.Position,0) then
                            local reached,why=wait_farm_navigation(id,navigate(),310)
                            if not farm_active(id) then return end
                            if not reached then farm_status=why;break end
                        end
                    else farm_status=detail;break end
                end
                task.wait(.15)
            end
        end,session.diagnostics.trace("farm"))
        if id~=farm_generation then return end
        if not ok then farm_status="Farm error: "..tostring(err):sub(1,160) end
        session.diagnostics.record("farm","end",{id=id,ok=ok,status=farm_status})
        release_collector()
        session.metrics.finish()
        farm_running=false
        settings.farming=false
        token_status="Idle"
        cancel_navigation()
    end)
end

local cancel_selection=function() end
local shutdown_started=false
local function stop_aries()
    if shutdown_started then return end
    shutdown_started=true
    if session.stopAntiAFK then session.stopAntiAFK() end
    session.diagnostics.record("session","shutdown",{})
    -- Flush before stop_aries resets the live boolean settings.
    config_store.close()
    if session.restoreVisuals then session.restoreVisuals() end
    session.active=false
    if shared_env.AriesSession==session then shared_env.AriesSession=nil end

    -- Invalidate running movement/farming coroutines before removing the interface.
    for key,value in pairs(settings) do
        if type(value)=="boolean" then settings[key]=false end
    end
    stop_dig_test()
    stop_farming()
    cancel_navigation()
    stop_hive_claim()
    cancel_selection()

    local character=player.Character
    local active_tool=character and character:FindFirstChildOfClass("Tool")
    if active_tool then
        pcall(function() active_tool:Deactivate() end)
    end

    navigation_status="Stopped"
    farm_status="Stopped"
    gui:Destroy()
end
session.stop=stop_aries
stop_button.Activated:Connect(stop_aries)
-- Persistent emergency shutdown remains visible even when the main window is hidden.
local terminate_button=make("TextButton",gui,{
    Name="TerminateAries",
    Position=UDim2.new(1,-112,0,65),
    Size=UDim2.fromOffset(100,38),
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    Text="TERMINATE",
    Font=Enum.Font.GothamBold,
    TextSize=12,
    ZIndex=20
})
rounded(terminate_button,9)
terminate_button.Activated:Connect(stop_aries)
stop_button.Text="END"


-- Hive claim helper: uses replicated interaction prompts where available.
-- Never assumes private game remotes or claims success without confirmation.
local hive_generation=0
local hive_status="Idle"
stop_hive_claim=function()
    hive_generation+=1
    if session.hive_claim_active then
        session.hive_claim_active=false
        hive_status="Stopped"
        cancel_navigation()
    end
end
-- Manual selection favors the Red Cannon; startup selection favors the player.
-- Original BSS: Workspace.Honeycombs contains one model per hive.
-- Owner is authoritative when replicated; unknown ownership is NOT treated as free.
local detected_hive_model=nil
local detected_hive_part=nil
local hive_scan_summary="Not scanned"

local function cannon_position()
    local best
    for _,object in ipairs(workspace:GetDescendants()) do
        local n=object.Name:lower():gsub("[%s_%-]","")
        if n=="redcannon" then
            if object:IsA("BasePart") then return object.Position end
            if object:IsA("Model") then return object:GetPivot().Position end
            if object:IsA("Attachment") then return object.WorldPosition end
        end
    end
    return best
end

local function read_hive_ownership(hive)
    local owner=hive:FindFirstChild("Owner")
        or hive:FindFirstChild("ClaimedBy")
    if not owner then return nil end
    if owner:IsA("ObjectValue") then return owner.Value~=nil end
    if owner:IsA("StringValue") then return owner.Value~="" end
    if owner:IsA("IntValue") or owner:IsA("NumberValue") then
        return owner.Value~=0
    end
    return nil
end

local function hive_position(hive)
    if hive:IsA("Model") then return hive:GetPivot().Position end
    if hive:IsA("BasePart") then return hive.Position end
    return nil
end

local function hive_claim_pad(hive)
    local best,best_score
    for _,part in ipairs(hive:GetDescendants()) do
        if part:IsA("BasePart") then
            local name=part.Name:lower()
            local score=0
            if name:find("claim") then score+=100 end
            if name:find("platform") or name:find("pad") then score+=75 end
            if name:find("base") then score+=25 end
            if part.CanCollide then score+=10 end
            if part.Size.X>=3 and part.Size.Z>=3 then score+=10 end
            if name:find("cell") or name:find("slot") then score-=90 end
            if not best or score>best_score then
                best,best_score=part,score
            end
        end
    end
    return best
end

local function scan_free_hives(origin)
    local collection=workspace:FindFirstChild("Honeycombs")
    if not collection then
        hive_scan_summary="Workspace.Honeycombs not found"
        detected_hive_model=nil;detected_hive_part=nil
        return nil,hive_scan_summary
    end
    local red_cannon=origin or cannon_position()
    if not red_cannon then
        hive_scan_summary="Red Cannon not found; cannot rank hives"
        detected_hive_model=nil;detected_hive_part=nil
        return nil,hive_scan_summary
    end

    local free_count,occupied_count,unknown_count=0,0,0
    local chosen,chosen_part,best_distance
    for _,hive in ipairs(collection:GetChildren()) do
        local ownership=read_hive_ownership(hive)
        if ownership==false then
            free_count+=1
            local part=hive_claim_pad(hive)
            local pos=hive_position(hive)
            if part and pos then
                local distance=(pos-red_cannon).Magnitude
                if not best_distance or distance<best_distance then
                    chosen,chosen_part,best_distance=hive,part,distance
                end
            end
        elseif ownership==true then
            occupied_count+=1
        else
            unknown_count+=1
        end
    end
    hive_scan_summary=string.format("%d free / %d occupied / %d unknown",
        free_count,occupied_count,unknown_count)
    detected_hive_model=chosen
    detected_hive_part=chosen_part
    if not chosen then
        return nil,"No verifiably free hive with claim pad ("..hive_scan_summary..")"
    end
    local id=chosen:FindFirstChild("HiveID")
    local label=id and tostring(id.Value) or chosen.Name
    return chosen_part,"Selected hive "..label..(origin and " nearest player (" or " nearest Red Cannon (")..hive_scan_summary..")"
end

local function selected_hive_target(origin)
    local part,detail=scan_free_hives(origin)
    if not part then return nil,nil,detail end
    local prompt
    for _,item in ipairs(detected_hive_model:GetDescendants()) do
        if item:IsA("ProximityPrompt") and item.Enabled and
            item.ActionText:lower():find("claim") then
            prompt=item;break
        end
    end
    return part,prompt
end

-- The claim request is device-independent. The server remains responsible
-- for accepting the request, validating proximity and assigning ownership.
local function hive_owned_by_player(hive)
    if not hive then return false end
    local owner=hive:FindFirstChild("Owner") or hive:FindFirstChild("ClaimedBy")
    if not owner then return false end
    if owner:IsA("ObjectValue") then return owner.Value==player end
    if owner:IsA("StringValue") then
        return owner.Value==player.Name or owner.Value==tostring(player.UserId)
    end
    if owner:IsA("IntValue") or owner:IsA("NumberValue") then
        return owner.Value==player.UserId
    end
    return false
end

local function get_owned_hive()
    local collection=workspace:FindFirstChild("Honeycombs")
    if not collection then return nil end
    for _,hive in ipairs(collection:GetChildren()) do
        if hive_owned_by_player(hive) then return hive end
    end
    return nil
end

-- Prepare the next leg during an existing productive phase, one worker
-- at a time. No background controller is allowed to move the character.
function route_cache.warm(id,character,root,direction)
    if direction=="field" then return end
    if route_cache.busy or route_cache.warming or not farm_active(id) or not root.Parent then return end
    local humanoid=character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.FloorMaterial==Enum.Material.Air then return end
    local field=settings.field
    local target
    if direction=="hive" then
        local hive=get_owned_hive()
        target=hive and hive_claim_pad(hive)
    else
        target=selected_field_target(root,field)
    end
    if not target or not target.Parent or route_cache.has(target,character,root) then return end
    local epoch=route_cache.epoch
    local nav_id=generation
    local origin=root.Position
    local group=root.CollisionGroup
    local jump=settings.drop_routes
    route_cache.warming=true
    task.spawn(function()
        local path
        local function valid()
            return session.active and farm_active(id) and player.Character==character and root.Parent
                and generation==nav_id and route_cache.epoch==epoch and not route_cache.busy
                and settings.field==field and settings.drop_routes==jump and target.Parent
        end
        local ok,err=pcall(function()
            if not valid() then return end
            local proxy={Position=origin,CollisionGroup=group}
            local points=field_destinations(target,character,proxy,direction=="field" and field=="Rose Field")
            for i=1,math.min(#points,2) do
                if not valid() then break end
                local destination=points[i]
                path=PathfindingService:CreatePath({
                    AgentRadius=2,AgentHeight=5,AgentCanJump=false,WaypointSpacing=4
                })
                local computed,compute_error=session.diagnostics.compute(path,origin,destination,"background")
                if not computed then error(compute_error,0) end
                if valid() and path.Status==Enum.PathStatus.Success then
                    local waypoints=path:GetWaypoints()
                    if #waypoints>1 then
                        local stored=route_cache.store(path,origin,destination,target,character,jump,group)
                        path=nil
                        if stored then route_cache.stats.prepared+=1;break end
                    end
                end
                if path then path:Destroy();path=nil end
                if i<#points then task.wait(.3) end
            end
        end)
        if path then path:Destroy() end
        route_cache.warming=false
    end)
end

-- Recheck ownership and position before each conversion attempt.
-- Pollen changes are observed rather than assuming that the request succeeded.
-- Read the owned hive balloon without touching field balloons or other players' values.
do
    local F=farm_region
    local units={k=1e3,m=1e6,b=1e9,t=1e12,q=1e15}
    function F.amount(value)
        if type(value)=="number" then return value>=0 and value or nil end
        if type(value)~="string" then return end
        local raw=value:lower():gsub("<.->",""):gsub(",",""):match("^[^/]+")
        if not raw then return end
        local number,suffix=raw:match("(%d+%.?%d*)%s*([kmbtq]?)%s*$")
        if number then return tonumber(number)*(units[suffix] or 1) end
    end
    function F.balloonValue(model)
        for _,key in ipairs({"Pollen","BalloonPollen","Amount","PollenAmount"}) do
            local value=F.amount(model:GetAttribute(key))
            if value then return value end
            local child=model:FindFirstChild(key,true)
            if child and child:IsA("ValueBase") then
                value=F.amount(child.Value)
                if value then return value end
            end
        end
        for _,obj in ipairs(model:GetDescendants()) do
            if obj:IsA("TextLabel") and (obj.Name=="TextLabel" or obj.Name=="Amount" or obj.Name=="Pollen") then
                local value=F.amount(obj.Text)
                if value then return value end
            end
        end
    end
    function F.readBalloon()
        local folder=workspace:FindFirstChild("Balloons")
        folder=folder and folder:FindFirstChild("HiveBalloons")
        if not folder then return end
        local spawn=player:FindFirstChild("SpawnPos")
        local origin=spawn and spawn:IsA("CFrameValue") and spawn.Value.Position
        local nearest,dist=nil,14
        for _,model in ipairs(folder:GetChildren()) do
            local owned=facing.own_balloon(model)
            if owned then return F.balloonValue(model) end
            if owned==nil and origin then
                local root=model:FindFirstChild("BalloonRoot",true) or model:FindFirstChild("BalloonBody",true)
                if root and root:IsA("BasePart") then
                    local offset=root.Position-origin
                    local d=Vector2.new(offset.X,offset.Z).Magnitude
                    if d<dist then nearest,dist=model,d end
                end
            end
        end
        if nearest then return F.balloonValue(nearest) end
    end
    function F.tryMicro(id)
        if not settings.pop_micro or not settings.auto_pop or not settings.convert or F.microUsed then return false end
        F.updatePop(os.clock(),F.buffLevels(),workspace:FindFirstChild("Particles"))
        if not F.personalPop then return false end
        F.microUsed=true
        local cache=game:GetService("ReplicatedStorage"):FindFirstChild("ClientStatCache")
        if not cache or not cache:IsA("ModuleScript") then return false end
        local ok,stats=pcall(function() return require(cache):Get() end)
        local eggs=ok and type(stats)=="table" and stats.Eggs
        if type(eggs)~="table" then return false end
        local function valid()
            local count=eggs["Micro-Converter"] or eggs.MicroConverter
            local pollen,capacity=backpack_stats()
            return farm_active(id) and settings.pop_micro and settings.auto_pop and settings.convert
                and type(count)=="number" and count>settings.micro_reserve
                and pollen and capacity and pollen>=capacity and F.personalPop
        end
        if not valid() then return false end
        local sent=session.clickAction("item","Micro-Converter",valid)
        if not sent then return false end
        for i=1,12 do
            task.wait(.15)
            if not farm_active(id) then return false end
            local pollen,capacity=backpack_stats()
            if pollen and capacity and pollen<capacity then return true end
        end
        return false
    end
    function F.balloonDue(now,capacity)
        if not settings.smart_balloon or not settings.convert or now<(F.nextBalloon or 0) then return end
        F.nextBalloon=now+1
        local refreshed=now-(F.buffAt or -10)>.5
        if refreshed then
            F.updatePop(now,F.buffLevels(),workspace:FindFirstChild("Particles"))
        end
        local amount=F.readBalloon()
        F.amountNow=amount
        if not amount or amount<=0 then F.balloonStatus=amount and "Empty" or "No readable hive balloon";return end
        local age=now-(F.lastTrip or now)
        local reason
        if settings.blessing_seconds>0 and F.blessing and F.blessing>0 and F.blessing<=settings.blessing_seconds then
            reason="Blessing expiring"
        elseif settings.balloon_size>0 and capacity and amount>=settings.balloon_size*capacity then
            reason="Size target"
        elseif settings.balloon_minutes>0 and age>=settings.balloon_minutes*60 then
            reason="Time limit"
        end
        F.balloonStatus="Monitoring"
        if not reason then return end
        if now<(F.cooldown or 0) then F.balloonStatus="Cooldown";return end
        -- A surge can begin between the last target scan and a scheduled trip.
        if settings.defer_pop and settings.tide_popper then
            if not refreshed then F.updatePop(now,F.buffLevels(),workspace:FindFirstChild("Particles")) end
            if facing.tide.surge then F.balloonStatus="Waiting for Tidal Surge";return end
        end
        if settings.defer_pop and F.activePop then F.balloonStatus="Waiting for Pop Star";return end
        F.balloonStatus=reason
        return reason
    end
end

convert_at_owned_hive=function(id,optional)
    local hive=get_owned_hive()
    if not hive then return false,"Claim a hive before Auto Convert" end
    local pad=hive_claim_pad(hive)
    if not pad then return false,"Owned hive platform unavailable" end
    local character=player.Character
    local root=character and character:FindFirstChild("HumanoidRootPart")
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local function valid()
        return farm_active(id) and settings.convert and root and root.Parent==character
            and player.Character==character and humanoid and humanoid.Health>0
            and pad.Parent and hive_owned_by_player(hive)
    end
    local function on_pad(radius)
        local d=root.Position-pad.Position
        return Vector2.new(d.X,d.Z).Magnitude<=radius and math.abs(d.Y)<=7
            and humanoid.FloorMaterial~=Enum.Material.Air
    end
    local balloon,drainStart,drainProgress,previous,missingSince,nextRead
    local deadline=os.clock()+600
    local attempts,returns=0,0
    local last,progress,missing,away
    local check_until
    while valid() and os.clock()<deadline do
        local t=os.clock()
        local pollen=backpack_stats()
        local atHive=on_pad(check_until and 5 or 2.5)
        if session.metrics then session.metrics.atHive=atHive end
        if pollen and pollen<=0 then
            if not settings.smart_balloon then return true,"Conversion complete" end
            if t>=(nextRead or 0) then
                balloon=farm_region.readBalloon()
                farm_region.amountNow=balloon
                nextRead=t+1
            end
            if not balloon or balloon<=0 then
                if not drainStart then return true,optional and "Balloon unconfirmed" or "Conversion complete" end
                missingSince=missingSince or t
                if balloon==0 then return true,"Balloon cleared" end
                if t-missingSince>=2 then return true,"Balloon unconfirmed" end
                task.wait(.25)
                continue
            end
            missingSince=nil
            if atHive then
                drainStart=drainStart or t
                if previous and balloon<previous then drainProgress=t end
                previous=balloon
                if t-(drainProgress or drainStart)>20 or t-drainStart>180 then
                    return true,"Balloon unconfirmed"
                end
                farm_status="Converting balloon | "..string.format("%.0f",balloon)
                if drainProgress or progress or t-drainStart<2 then
                    task.wait(.25)
                    continue
                end
            end
        end
        if not atHive then
            away=away or t
            if not check_until or t-away>=.75 then
                if returns>=3 then return false,"Could not stay on owned hive pad" end
                returns+=1
                farm_status="Returning to owned hive"
                local reached,reason=wait_farm_navigation(id,navigate(pad,"Owned hive"),310)
                if not reached then return false,"Hive route failed: "..tostring(reason) end
                check_until,last,progress,away,missing=nil,nil,nil,nil,nil
                continue
            end
        elseif pollen==nil then
            missing=missing or t
            if t-missing>=5 then return false,"Pollen stat unavailable" end
        else
            away,missing=nil,nil
            check_until=check_until or t+1.2
            if last and pollen<last then progress=t end
            last=pollen
            if progress and t-progress>=15 then
                session.diagnostics.record("navigation","conversion_stall",{pollen=pollen,attempts=attempts,returns=returns})
                if attempts>=2 then return false,"Conversion stalled at owned hive" end
                -- Recenter if needed and observe again before retrying a toggle.
                check_until,progress=nil,nil
                continue
            end
            if not progress and t>=check_until then
                if not on_pad(2.5) then check_until=nil;continue end
                if attempts>=2 then return false,"Conversion did not resume" end
                attempts+=1
                local ok,why=session.clickAction("convert","Make Honey",function()
                    local remaining=backpack_stats()
                    return valid() and on_pad(2.5) and remaining and remaining>=pollen
                end)
                if not ok and why~="already converting" then
                    if not valid() then return false,"Conversion cancelled" end
                    local remaining=backpack_stats()
                    if pollen<=0 and drainStart then return true,"Balloon unconfirmed" end
                    if not remaining or remaining>=pollen then return false,why end
                end
                progress=t
            end
            farm_status=progress and ("Making honey | "..string.format("%.0f",pollen).." pollen left") or "Checking conversion"
        end
        task.wait(.25)
    end
    return false,"Conversion cancelled, hive changed or timed out"
end

local function request_hive_claim(hive,current,stillAtPad)
    if current~=hive_generation or not session.active then return end
    if hive_owned_by_player(hive) then
        hive_status="Hive claimed successfully"
        return
    end
    if read_hive_ownership(hive)~=false then
        hive_status="Hive no longer free; trying another hive"
        return "taken"
    end
    local id=hive:FindFirstChild("HiveID")
    local label=id and id:IsA("ValueBase") and tostring(id.Value) or hive.Name
    local existing=get_owned_hive()
    if existing then
        hive_status="You already own a hive"
        return
    end
    hive_status="Claiming hive "..label
    local ok,why=session.clickAction("claim","Claim Hive",function()
        return session.active and current==hive_generation and stillAtPad()
            and read_hive_ownership(hive)==false and not get_owned_hive()
    end)
    if not ok then
        if hive_owned_by_player(hive) then hive_status="Hive claimed successfully";return end
        hive_status=why
        return "retry"
    end
    local deadline=os.clock()+5
    while os.clock()<deadline and current==hive_generation and session.active do
        if hive_owned_by_player(hive) then
            hive_status="Hive "..label.." claimed successfully"
            return
        end
        if read_hive_ownership(hive)==true then
            hive_status="Hive taken by another player; trying another hive"
            return "taken"
        end
        task.wait(.2)
    end
    if current==hive_generation and session.active then
        hive_status="Claim not confirmed"
        return "retry"
    end
end

local function claim_hive(startup)
    if not session.active then return end
    if session.hive_claim_active and startup then return end
    if get_owned_hive() then hive_status="You already own a hive"; return end
    stop_dig_test()
    stop_hive_claim()
    stop_farming()
    cancel_navigation()
    local current,nav_id=hive_generation,generation
    session.hive_claim_active=true
    hive_status="Waiting for hive and character data"
    task.spawn(function()
        local function active()
            return current==hive_generation and nav_id==generation and session.active
        end
        local function ready()
            local collection=workspace:FindFirstChild("Honeycombs")
            if not collection then return false end
            local children=collection:GetChildren()
            if #children==0 then return false end
            for _,hive in ipairs(children) do
                if read_hive_ownership(hive)==nil then return false end
            end
            return true
        end
        local ok,err=pcall(function()
            local character,humanoid,root
            local deadline,stable_since=os.clock()+25,nil
            while active() and os.clock()<deadline do
                if get_owned_hive() then hive_status="You already own a hive";return end
                character=player.Character
                humanoid=character and character:FindFirstChildOfClass("Humanoid")
                root=character and character:FindFirstChild("HumanoidRootPart")
                if humanoid and humanoid.Health>0 and root and not root.Anchored and humanoid.WalkSpeed>0 and ready() then
                    stable_since=stable_since or os.clock()
                    if not startup or os.clock()-stable_since>=1 then break end
                else
                    stable_since=nil
                end
                task.wait(.2)
            end
            if not active() then return end
            if not stable_since or os.clock()>=deadline then
                hive_status="Hive or character data unavailable"
                return
            end
            for attempt=1,6 do
                if not active() then return end
                if get_owned_hive() then hive_status="You already own a hive";return end
                if player.Character~=character or not root.Parent or humanoid.Health<=0 then
                    hive_status="Character changed"
                    return
                end
                hive_status="Finding available hive"
                local destination_part,_,target_error=selected_hive_target(startup and root.Position or nil)
                if not destination_part then hive_status=target_error or "No hive claim pads found";return end
                local target_hive=detected_hive_model
                local function target_changed()
                    return get_owned_hive()~=nil or not destination_part.Parent or
                        not target_hive.Parent or read_hive_ownership(target_hive)~=false
                end
                if not target_changed() then
                    local position=destination_part.Position+Vector3.new(0,destination_part.Size.Y/2+2.5,0)
                    hive_status="Walking to hive"
                    local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=false,WaypointSpacing=4})
                    local computed=session.diagnostics.compute(path,root.Position,position,"hive")
                    if not active() then path:Destroy();return end
                    if computed and path.Status==Enum.PathStatus.Success then
                        follow_field_path(path,humanoid,root,position,nav_id,target_changed)
                    end
                    path:Destroy()
                    if not active() then return end
                    if not target_changed() and not at_position(root,position,3.5) then
                        hive_status="Stepping onto claim platform"
                        walk_segment(humanoid,root,position,nav_id,9,target_changed)
                    end
                    if not active() then return end
                    humanoid:MoveTo(root.Position)
                    if get_owned_hive() then hive_status="You already own a hive";return end
                    if not target_changed() then
                        if not at_position(root,position,6) then
                            hive_status="Cannot reach claim pad"
                            task.wait(.5)
                            continue
                        end
                        hive_status="Standing on hive claim platform"
                        task.wait(.35)
                        if not active() then return end
                        if player.Character~=character or not root.Parent or humanoid.Health<=0 then
                            hive_status="Character changed";return
                        end
                        if not target_changed() then
                            if not at_position(root,position,6) then hive_status="Returning to claim pad";continue end
                            local outcome=request_hive_claim(target_hive,current,function()
                                return active() and player.Character==character and root.Parent and humanoid.Health>0
                                    and at_position(root,position,6)
                            end)
                            if outcome=="retry" then
                                task.wait(math.min(attempt,3))
                                continue
                            end
                            if outcome~="taken" then return end
                        end
                    end
                end
                if get_owned_hive() then hive_status="You already own a hive";return end
                hive_status="Hive no longer available; finding another"
                task.wait(.25)
            end
            if active() and not get_owned_hive() then hive_status="Hive claim stopped after six attempts | "..hive_status end
        end)
        if current==hive_generation then
            if nav_id~=generation then hive_status="Stopped"
            elseif not ok then hive_status="Hive claim error: "..tostring(err):sub(1,120) end
            session.hive_claim_active=false
            if nav_id==generation and session.active then cancel_navigation() end
        end
    end)
end

local toggle_views={}
local function toggle(parent,title,key,callback)
    local frame,text=card(parent,title,50)
    text.Size=UDim2.new(1,-80,1,0)
    text.TextSize=12
    local button=make("TextButton",frame,{
        Position=UDim2.new(1,-62,.5,-14),
        Size=UDim2.fromOffset(50,28),
        BackgroundColor3=colors.disabled,Text="",BorderSizePixel=0,AutoButtonColor=false
    })
    rounded(button,20)
    local knob=make("Frame",button,{
        Size=UDim2.fromOffset(22,22),
        Position=UDim2.fromOffset(3,3),
        BackgroundColor3=colors.card,BorderSizePixel=0
    })
    rounded(knob,20)
    local previous=nil
    local function sync()
        local enabled=settings[key]==true
        if enabled==previous then return end
        previous=enabled
        animate(button,{BackgroundColor3=enabled and colors.accent or colors.disabled})
        animate(knob,{Position=UDim2.fromOffset(enabled and 25 or 3,3)})
    end
    toggle_views[key]=sync
    sync()
    button.Activated:Connect(function()
        settings[key]=not settings[key]
        if key~="farming" and key~="dig_test" and key~="planters" and key~="planter_travel" then config_store.changed(true) end
        if callback then callback(settings[key]) end
        sync()
    end)
end
local dashboard=new_page("Home")
-- Farm session measurements. Sample existing counters without scanning the field again.
do
    local M={}
    session.metrics=M
    farm_region.stats=M
    local data
    function M.reset()
        local pollen,_,honey=backpack_stats()
        M.running=farm_running
        data={last=os.clock(),elapsed=0,gather=0,hive=0,other=0,startHoney=honey,honey=honey,
            lastPollen=pollen,pollen=0,cycles=farm_cycles,tokens=farm_token_visits,
            combos=0,near=0,bubbles=0,clusters=0,visits=0,pops=0,surges=0,samples=0,blue=0,melody=0,focus=0,
            frames=0,seconds=0,field=settings.field,mode=settings.smart_movement and "Smart" or "Individual"}
        M.data=data
    end
    function M.combo(c,position,now)
        if not M.running or not c or not c.combo then return end
        -- The disk and falling mesh can represent the same landing.
        if not data.goal or now-data.seen>.35 or (c.point-data.goal).Magnitude>5 then
            data.combos+=1
            data.reached=false
        end
        data.goal,data.seen=c.point,now
        if not data.reached and (position-c.point).Magnitude<=5 then
            data.near+=1
            data.reached=true
        end
    end
    function M.visit(c)
        if not M.running then return end
        data.visits+=1
        if c.key=="farm_bubbles" then data.bubbles+=1 end
        if (c.bonus or 0)>0 then data.clusters+=1 end
    end
    function M.frames(n,seconds)
        if not M.running then return end
        data.frames+=n
        data.seconds+=seconds
    end
    function M.observe(pop,levels)
        if facing.tide.surge and not data.surge then data.surges+=1 end
        data.surge=facing.tide.surge
        if settings.auto_pop then
            if pop and not data.pop then data.pops+=1 end
            data.pop=pop
            data.popSeen=true
        end
        if levels.scanned then
            data.samples+=1
            if levels["1442863423"] then data.blue+=1 end
            if levels["253828517"] then data.melody+=1 end
            if levels["1629649299"] then data.focus+=1 end
        end
    end
    function M.sample(pollen,honey)
        if not M.running then return end
        local now=os.clock()
        local dt=now-data.last
        data.last=now
        data.elapsed+=dt
        local phase=M.atHive and "hive" or (session.gathering==farm_generation and "gather" or "other")
        data[phase]+=dt
        if honey then
            data.startHoney=data.startHoney or honey
            data.honey=honey
        end
        if pollen and data.lastPollen then data.pollen+=math.max(0,pollen-data.lastPollen) end
        data.lastPollen=pollen
        if data.mode~=(settings.smart_movement and "Smart" or "Individual") then data.mode="Mixed" end
    end
    function M.finish()
        if not M.running then return end
        local pollen,_,honey=backpack_stats()
        M.sample(pollen,honey)
        M.running=false
        M.atHive=false
    end
    M.reset()
end
local farming=new_page("Farming")
do
    local page=new_page("Statistics")
    local M=session.metrics
    local _,header=card(page,"",86)
    local _,income=card(page,"",86)
    local _,time=card(page,"",76)
    local _,moves=card(page,"",88)
    local _,buffs=card(page,"",80)
    local _,blue=card(page,"",88)
    local _,tideInfo=card(page,"",88)
    local reset=make("TextButton",page,{Size=UDim2.new(1,-6,0,38),Text="Reset statistics",
        TextColor3=colors.background,BackgroundColor3=colors.accent,Font=Enum.Font.GothamMedium,TextSize=12,BorderSizePixel=0})
    rounded(reset,9)
    local _,note=card(page,"Starts fresh with Auto farm. Honey includes spending. Pollen counts observed increases. Visits track arrivals. Buff percentages use visible timer samples.",92)
    note.TextSize=11
    local function amount(n)
        if not n then return "—" end
        for i,suffix in ipairs({"T","B","M","K"}) do
            local unit=1000^(5-i)
            if math.abs(n)>=unit then return string.format("%.2f%s",n/unit,suffix) end
        end
        return string.format("%.0f",n)
    end
    local function duration(t)
        return string.format("%02d:%02d:%02d",math.floor(t/3600),math.floor(t/60)%60,math.floor(t)%60)
    end
    local function render()
        local d=M.data
        local net=d.honey and d.honey-d.startHoney
        local function percent(n)
            return d.samples>0 and string.format("%.0f%%",100*n/d.samples) or "—"
        end
        header.Text=(M.running and "Running" or d.elapsed>0 and "Stopped" or "Ready").."   •   "..duration(d.elapsed)..
            "\n"..d.field.."   •   "..d.mode.." movement"
        local pattern=settings.farm_pattern
        if pattern=="Adaptive" and farm_region.pattern and farm_region.selectedPattern==pattern then
            pattern..=" → "..farm_region.pattern.."  ·  "..farm_region.patternReason
        end
        header.Text..="\nPattern    "..pattern
        income.Text="Net honey / hour    "..(d.elapsed<10 and "Waiting for 10s" or amount(net and net*3600/d.elapsed))..
            "\nNet honey    "..amount(net).."     •     Pollen / sec    "..amount(d.elapsed>0 and d.pollen/d.elapsed or nil)..
            "\nConversions    "..(farm_cycles-d.cycles)
        time.Text="Gathering    "..duration(d.gather).."     •     At hive    "..duration(d.hive)..
            "\nTravel and other    "..duration(d.other).."     •     Farm FPS    "..amount(d.seconds>0 and d.frames/d.seconds or nil)
        moves.Text="Token visits    "..(farm_token_visits-d.tokens).."     •     Bubble visits    "..d.bubbles..
            "\nCluster visits    "..d.clusters.." / "..d.visits.."     •     Pop Stars seen    "..(d.popSeen and d.pops or "—")..
            "\nCombo targets within 5 studs    "..d.near.." / "..d.combos
        local F=farm_region
        local phase=settings.auto_pop and (F.phase or "Waiting") or "Off"
        if phase=="Active" and F.popSeconds then phase..=" ("..math.ceil(F.popSeconds).."s)" end
        local status=settings.smart_balloon and settings.convert and (F.balloonStatus or "Waiting") or "Off"
        blue.Text="Pop Star    "..phase.."     •     Blessing left    "..(F.blessing and duration(F.blessing) or "—")..
            "\nHive balloon    "..amount(F.amountNow).."     •     "..status
        local t=facing.tide
        local tidePhase=t.phase
        if t.surge and t.seconds then tidePhase..=" ("..math.ceil(t.seconds).."s)" end
        tideInfo.Text="Tide Popper    "..tidePhase.."     •     Surges seen    "..d.surges..
            "\nTide Power    "..(t.power and t.power.." / 500" or "—").."     •     Tide Blessing    "..(t.blessing and duration(t.blessing) or "—")
        buffs.Text="Buff presence during target scans\nBlue Boost    "..percent(d.blue).."     •     Melody    "..percent(d.melody).."     •     Focus    "..percent(d.focus)
    end
    reset.Activated:Connect(function() M.reset();render() end)
    local updated=0
    function M.tick(pollen,honey)
        M.sample(pollen,honey)
        if main.Visible and page.Visible and os.clock()-updated>=.5 then
            render()
            updated=os.clock()
        end
    end
    render()
end
local tokens=new_page("Search")
local quests=new_page("Quests")
local config=new_page("Config")
toggle(config,"Shift Lock camera aiming","shift_lock_aim",function() facing.release() end)
do
    local _,hint=card(config,"Turns the camera toward bubbles, your balloons and Tide Popper targets. Hold Alt to free the mouse. Turn off to use AlignOrientation.",78)
    hint.TextSize=11
    hint.TextWrapped=true
    hint.TextColor3=colors.muted
end
local options=config
local hives=dashboard
-- Anti-AFK is tied to the local player, independent of character and worker lifetimes.
do
    local state={status="Off",sent=0,failures=0}
    session.antiAFK=state
    local listener,note,pendingUp,lastAt,lastIdle
    local function show(message)
        state.status=message
        note.Text=message
    end
    local function release()
        if not pendingUp then return true end
        if not pcall(pendingUp,false) then return false end
        pendingUp=nil
        return true
    end
    local function press(method)
        local input
        local function send(down)
            if method=="VirtualInput" then
                input=input or UIS:CreateVirtualInput()
                input:SendKey(down,Enum.KeyCode.F15,false)
            else
                input=input or game:GetService("VirtualInputManager")
                input:SendKeyEvent(down,Enum.KeyCode.F15,false,game)
            end
        end
        if not pcall(send,true) then return false end
        -- Never click, touch the screen, or hold a key across a frame.
        pendingUp=send
        return release() or release()
    end
    local function onIdle(seconds)
        local now=os.clock()
        if not session.active or not gui.Parent or not settings.anti_afk
            or (lastAt and now-lastAt<25) then return end
        if not release() then show("F15 release pending");return end
        if UIS:GetFocusedTextBox() or game:GetService("GuiService").MenuIsOpen or UIS:IsKeyDown(Enum.KeyCode.F15) then
            show("Waiting for text input, menus or F15 to clear")
            return
        end
        -- A repeated event in the same idle period means that sending the
        -- previous input did not establish a reset. Try the other input API.
        local continued=lastAt and now-lastAt<100 and seconds>lastIdle
        lastAt,lastIdle=now,seconds
        local method=state.method or "VirtualInput"
        local other=method=="VirtualInput" and "VirtualInputManager" or "VirtualInput"
        if continued then method,other=other,method end
        local ok=press(method)
        if not ok and not pendingUp then method=other;ok=press(method) end
        if ok then
            state.sent+=1
            state.method=method
            show((continued and "Still idle · " or "").."F15 sent · "..method.." · "..state.sent.." total")
        else
            state.failures+=1
            show(pendingUp and "F15 release pending" or "Input unavailable · Will retry on the next idle event")
        end
        session.diagnostics.record("idle","input",{sent=ok,method=method,seconds=seconds,continued=continued==true})
    end
    function session.stopAntiAFK()
        if listener then listener:Disconnect();listener=nil end
        release()
        lastAt,lastIdle=nil,nil
    end
    local function configure(enabled)
        session.stopAntiAFK()
        if not enabled then show("Off");return end
        if not player.Idled then show("Idle notifications unavailable");return end
        local connection
        connection=player.Idled:Connect(function(seconds)
            if connection~=listener then return end
            local ok,err=pcall(onIdle,seconds)
            if not ok then
                release()
                state.failures+=1
                show("Input unavailable · Will retry on the next idle event")
                session.diagnostics.record("idle","error",{reason=tostring(err)})
            end
        end)
        listener=connection
        show("Ready · Sends F15 when Roblox reports inactivity")
    end
    toggle(config,"Anti-AFK","anti_afk",configure)
    local frame
    frame,note=card(config,"",48)
    note.TextSize=11
    note.TextColor3=colors.muted
    configure(settings.anti_afk)
end
-- End Anti-AFK
for _,name in ipairs({"Combat","Toys","Webhook"}) do
    card(new_page(name),name.." controls are not available yet.")
end
do
    local P=planter_service
    local planters=new_page("Planters")
    toggle(planters,"Auto planters (session only)","planters",function(enabled)
        P.next_check=math.max(P.next_check,os.clock()+5)
        P.status=enabled and "Waiting for stable farming" or "Off"
    end)
    toggle(planters,"Allow cross-field planter travel (session only)","planter_travel",function()
        P.next_check=math.max(P.next_check,os.clock()+5)
    end)
    toggle(planters,"Automatic nectar management","auto_nectar",function()
        P.next_check=math.max(P.next_check,os.clock()+5)
    end)
    local _,isolation_note=card(planters,"Enable Auto farm and Auto planters to run. Nectar management forecasts shortages and holds surplus harvests. Turn it off to use the original growth schedule.",84)
    isolation_note.TextSize=11
    local _,current=card(planters,"Planters: Idle",112)
    local function selector(title,values,initial,set)
        local index=initial
        local button=make("TextButton",planters,{
            Size=UDim2.new(1,-6,0,44),BackgroundColor3=colors.card,TextColor3=colors.text,
            Font=Enum.Font.GothamMedium,TextSize=12,TextWrapped=true,AutoButtonColor=false,
            BorderSizePixel=0
        })
        rounded(button,10)
        make("UIStroke",button,{Color=colors.border,Thickness=1})
        local function refresh() button.Text=title..": "..tostring(values[index]).."  v" end
        refresh()
        button.Activated:Connect(function()
            index=index%#values+1
            set(values[index])
            config_store.changed(true)
            P.next_check=math.max(P.next_check,os.clock()+5)
            refresh()
        end)
    end
    selector("Planter",P.kinds,table.find(P.kinds,P.kind) or 1,function(v) P.kind=v end)
    selector("Active slots",{1,2,3},table.find({1,2,3},P.limit) or 3,function(v) P.limit=v end)
    selector("Default nectar target (%)",{60,70,80,90,100},table.find({60,70,80,90,100},P.target) or 3,function(v) P.target=v end)
    selector("Plant ahead (hours)",P.leadOptions,table.find(P.leadOptions,P.lead) or 3,function(v) P.lead=v end)
    selector("Harvest growth %",{90,95,100},table.find({90,95,100},P.harvest_at) or 3,function(v) P.harvest_at=v end)
    local heading=label(planters,"Nectar levels & targets",UDim2.new(1,-6,0,28))
    heading.TextColor3=colors.muted
    heading.TextSize=12
    local rows={}
    for index,entry in ipairs(P.types) do
        local frame,name=card(planters,entry[1].." Nectar",155)
        name.Position=UDim2.fromOffset(58,5)
        name.Size=UDim2.new(1,-120,0,29)
        name.Font=Enum.Font.GothamBold
        name.TextSize=12
        local icon=make("ImageLabel",frame,{
            Position=UDim2.fromOffset(9,8),Size=UDim2.fromOffset(39,39),
            BackgroundTransparency=1,Image="rbxassetid://"..entry[2],ScaleType=Enum.ScaleType.Fit,Active=false
        })
        local enabled=make("TextButton",frame,{
            Position=UDim2.new(1,-53,0,8),Size=UDim2.fromOffset(43,28),
            Font=Enum.Font.GothamMedium,TextSize=11,BorderSizePixel=0,AutoButtonColor=false
        })
        rounded(enabled,7)
        local function sync()
            local active=P.wanted[entry[1]]
            enabled.Text=active and "ON" or "OFF"
            enabled.BackgroundColor3=active and colors.accent or colors.disabled
            enabled.TextColor3=active and colors.background or colors.text
        end
        enabled.Activated:Connect(function()
            P.wanted[entry[1]]=not P.wanted[entry[1]]
            config_store.changed(true)
            P.next_check=math.max(P.next_check,os.clock()+5)
            sync()
        end)
        sync()
        local amount=label(frame,"Unknown",UDim2.new(1,-72,0,21))
        local key=entry[1]
        local target=make("TextButton",frame,{
            Position=UDim2.fromOffset(12,73),Size=UDim2.fromOffset(118,30),
            BackgroundColor3=colors.sidebar,TextColor3=colors.text,Font=Enum.Font.GothamMedium,
            TextSize=11,BorderSizePixel=0,AutoButtonColor=false})
        rounded(target,7)
        local function syncTarget()
            target.Text=P.targets[key] and ("Target "..P.targets[key].."%  v") or ("Default "..P.target.."%  v")
            target.Visible=settings.auto_nectar
        end
        target.Activated:Connect(function()
            local index=table.find(P.targetOptions,P.targets[key] or 0) or 1
            local chosen=P.targetOptions[index%#P.targetOptions+1]
            P.targets[key]=chosen~=0 and chosen or nil
            syncTarget()
            config_store.changed(true)
            P.next_check=math.max(P.next_check,os.clock()+5)
        end)
        syncTarget()
        local forecast=label(frame,"",UDim2.new(1,-152,0,36))
        forecast.Position=UDim2.fromOffset(140,70)
        forecast.TextSize=11
        forecast.TextWrapped=true
        forecast.TextColor3=colors.muted
        amount.Position=UDim2.fromOffset(58,32)
        amount.TextSize=12
        amount.TextColor3=colors.muted
        local track=make("Frame",frame,{
            Position=UDim2.fromOffset(12,58),Size=UDim2.new(1,-24,0,7),
            BackgroundColor3=colors.disabled,BorderSizePixel=0,ClipsDescendants=true
        })
        rounded(track,4)
        local fill=make("Frame",track,{
            Size=UDim2.fromScale(0,1),BackgroundColor3=colors.accent,BorderSizePixel=0
        })
        rounded(fill,4)
        local fields=label(frame,table.concat(entry[3],", "),UDim2.new(1,-24,0,42))
        fields.Position=UDim2.fromOffset(12,110)
        fields.TextColor3=colors.muted
        fields.TextSize=11
        fields.TextWrapped=true
        fields.TextYAlignment=Enum.TextYAlignment.Top
        rows[index]={entry=entry,frame=frame,amount=amount,fill=fill,forecast=forecast,syncTarget=syncTarget}
    end
    local heading2=label(planters,"Active planters",UDim2.new(1,-6,0,28))
    heading2.TextSize=12
    heading2.TextColor3=colors.muted
    local active_rows={}
    for i=1,3 do
        local _,text=card(planters,"Empty / not detected",64)
        text.TextSize=12
        active_rows[i]=text
    end
    local _,summary=card(planters,"Placed: 0 | Harvested: 0",48)
    local function refresh()
        local levels=P.nectar()
        local active=P.scan()
        for _,row in ipairs(rows) do
            local level=levels[row.entry[1]]
            local known=type(level)=="number"
            local key=row.entry[1]
            row.syncTarget()
            row.amount.Text=known and string.format("%.1f%%  ·  %dh %02dm left",level,math.floor(level*.24),math.floor(level*14.4)%60) or "Level unavailable"
            local f=P.forecast(key,level)
            if not settings.auto_nectar then row.forecast.Text="Growth schedule"
            elseif not P.wanted[key] then row.forecast.Text="Disabled"
            elseif not f then row.forecast.Text="Waiting for data"
            else
                local state=f.due and "At or below target" or (f.soon and "Plant ahead" or string.format("Target in %.1fh",f.hours))
                row.forecast.Text=state.. "\n"..string.format("%.1f%% / h",f.rate)..(P.rates[key] and " measured" or " estimated")
            end
            row.fill.Size=UDim2.fromScale(known and math.clamp(level/100,0,1) or 0,1)
            local border=row.frame:FindFirstChildOfClass("UIStroke")
            if border then border.Color=table.find(row.entry[3],settings.field) and colors.accent or colors.border end
        end
        for i,text in ipairs(active_rows) do
            local m=active and active[i]
            text.Text=m and (m.kind.." | "..(m.field or "Unknown field").."\nGrowth: "..(m.growth and string.format("%.1f%%",m.growth) or "unknown"))
                or (active and "Empty / not detected" or "Planter data unavailable")
        end
        current.Text=not settings.planters and "Auto planters: Off"
            or (not farm_running and "Enable Auto Farm to run planter jobs" or P.status)
        current.Text=current.Text.."\n"..(P.scan_detail or "Scanning planter data")
        if P.lastDecision then current.Text..="\nLast plan · "..P.lastDecision end
        summary.Text="Placed: "..P.placed.." | Harvested: "..P.harvested
    end
    task.spawn(function()
        while session.active and gui.Parent do
            if main.Visible and planters.Visible then
                local ok,err=pcall(refresh)
                if not ok then current.Text="Planter monitor: "..tostring(err):sub(1,100) end
            end
            task.wait(2)
        end
    end)
end
-- Diagnostics UI and independent read-only sampler.
do
    local D=session.diagnostics
    local page=new_page("Debug")
    local ui={}
    function D.snapshot()
        local character=player.Character
        local root=character and character:FindFirstChild("HumanoidRootPart")
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        local pollen,capacity,honey=backpack_stats()
        local P=planter_service
        local plants={}
        for i,m in ipairs(P.rows or {}) do
            if i>20 then break end
            plants[#plants+1]={kind=m.kind,field=m.field,growth=m.growth,position=D.vec(m.pos)}
        end
        local options=config_store.settings_snapshot()
        options.farming=settings.farming
        options.planters=settings.planters
        options.planter_travel=settings.planter_travel
        options.dig_test=settings.dig_test
        return {
            field=settings.field,options=options,menu_visible=main.Visible,
            anti_afk=session.antiAFK,
            benchmark=session.jellyBenchmark,
            navigation={status=navigation_status,detail=navigation_detail,generation=generation,busy=route_cache.busy,warming=route_cache.warming,
                plans=route_cache.stats.plans,replans=route_cache.stats.replans,stalls=route_cache.stats.stalls,hits=route_cache.stats.hits,prepared=route_cache.stats.prepared},
            tide={phase=facing.tide.phase,power=facing.tide.power,surge_seconds=facing.tide.seconds,
                blessing_seconds=facing.tide.blessing,source=facing.tide.source,surges=session.metrics.data.surges},
            farm={pattern=farm_region.pattern,pattern_reason=farm_region.patternReason,supplies=session.supplies.status,field_boost=session.supplies.fieldStatus,last_item=session.supplies.last,dice_rolls=session.supplies.rolls,phase=farm_region.phase,balloon=farm_region.amountNow,balloon_status=farm_region.balloonStatus,blessing_seconds=farm_region.blessing,status=farm_status,running=farm_running,id=farm_generation,cycles=farm_cycles,activations=farm_attempts,token_visits=farm_token_visits,token_status=token_status,
                queued_after_claim=session.farm_after_claim==true,collector=dig_method,dig_test=dig_status,touch_detail=dig_inventory,touch_held=touch_hold~=nil,
                facing=facing.status,orientation_controller=facing.aligner~=nil,camera_aim=facing.cameraAim~=nil},
            hive={status=hive_status,claiming=session.hive_claim_active==true},
            planters={status=P.status,levels=P.levels,rates=P.rates,targets=P.targets,target=P.target,lead=P.lead,last=P.lastDecision,scan=P.scan_detail,uncertain=P.uncertain,rows=plants,inventory_pending=P.inventory_pending==true,
                inventory_wait=P.inventory_pending and math.round(os.clock()-(P.inventory_started or os.clock())) or nil,inventory_available=P.inventory_data~=nil,
                job_running=P.running~=nil,next_check_s=math.max(0,math.round(P.next_check-os.clock())),farm_seconds=P.farm_seconds,placed=P.placed,harvested=P.harvested},
            stats={pollen=pollen,capacity=capacity,honey=honey},
            character=root and humanoid and {position=D.vec(root.Position),velocity=D.vec(root.AssemblyLinearVelocity),move_direction=D.vec(humanoid.MoveDirection),
                move_goal=D.vec(humanoid.WalkToPoint),walk_speed=humanoid.WalkSpeed,health=humanoid.Health,state=humanoid:GetState().Name,
                floor=humanoid.FloorMaterial.Name,anchored=root.Anchored,auto_rotate=humanoid.AutoRotate,sitting=humanoid.Sit} or {available=false}
        }
    end
    local _,intro=card(page,"Local diagnostic recording starts automatically. Reproduce a problem with the menu hidden, then return here to save a report. Nothing is uploaded automatically.",96)
    intro.TextSize=11
    local _,summary=card(page,"Recording...",72)
    ui.summary=summary
    local function button(text,callback)
        local b=make("TextButton",page,{Size=UDim2.new(1,-6,0,38),Text=text,Font=Enum.Font.GothamMedium,TextSize=12,
            TextWrapped=true,TextColor3=colors.text,BackgroundColor3=colors.card,AutoButtonColor=false,BorderSizePixel=0})
        rounded(b,8)
        make("UIStroke",b,{Color=colors.border,Thickness=1})
        b.Activated:Connect(function()
            local ok,err=pcall(callback)
            if not ok then ui.result.Text="Diagnostic action failed: "..tostring(err):sub(1,100) end
        end)
        return b
    end
    local _,result=card(page,"Report not exported. Save a JSON file or copy the report.",76)
    ui.result=result
    result.TextSize=11
    ui.pause=button("Pause recording",function()
        if D.enabled then D.record("session","paused",{});D.enabled=false
        else D.enabled=true;D.record("session","resumed",{}) end
        ui.pause.Text=D.enabled and "Pause recording" or "Resume recording"
        result.Text=D.enabled and "Recording resumed." or "Recording paused. Existing events retained."
    end)
    button("Mark current problem",function()
        if not D.enabled then result.Text="Resume recording before marking a problem.";return end
        D.record("session","problem_marker",D.snapshot())
        result.Text="Problem marked with current subsystem state."
    end)
    button("Save JSON report",function()
        if type(writefile)~="function" then result.Text="File export unavailable. Use Copy report or Prepare text export.";return end
        local raw=D.report()
        D.exports+=1
        local filename="Aries_diagnostics_"..os.date("!%Y%m%d_%H%M%S").."_"..D.exports..".json"
        writefile(filename,raw)
        if type(readfile)=="function" then
            local ok,check=pcall(readfile,filename)
            if not ok or check~=raw then result.Text="File write returned, but readback could not be verified: "..filename;return end
        end
        result.Text="Saved "..filename.." ("..#raw.." bytes). Upload this file to the chat."
    end)
    local function show_chunk()
        local raw=ui.raw
        if not raw then return end
        local total=math.max(1,math.ceil(#raw/5000))
        ui.chunk=math.clamp(ui.chunk or 1,1,total)
        ui.text.Text=raw:sub((ui.chunk-1)*5000+1,ui.chunk*5000)
        result.Text="Text export chunk "..ui.chunk.."/"..total..". Copy each chunk in order without adding characters."
    end
    local function prepare(raw)
        ui.raw=raw
        ui.chunk=1
        ui.text.Visible=true
        ui.next.Visible=#raw>5000
        ui.previous.Visible=ui.next.Visible
        show_chunk()
    end
    local function copyReport(raw)
        prepare(raw)
        local read=type(getclipboard)=="function" and getclipboard or fromclipboard
        local attempted={}
        local status="Clipboard unavailable"
        for _,write in ipairs({setclipboard or false,toclipboard or false}) do
            if type(write)=="function" and not attempted[write] then
                attempted[write]=true
                local ok,value=pcall(write,raw)
                status="Copy failed"
                if ok and value~=false then
                    status="Copy unverified"
                    if type(read)~="function" then break end
                    task.wait(.15)
                    if ui.raw~=raw then return end
                    local got,check=pcall(read)
                    if not got or type(check)~="string" then break end
                    if check==raw then
                        result.Text="Verified JSON on device clipboard ("..#raw.." bytes)."
                        return
                    end
                    status="Clipboard mismatch"
                end
            end
        end
        result.Text=status..". Select the report below or save the JSON file."
    end
    button("Copy JSON report",function() copyReport(D.report()) end)
    -- One-shot Accelerators benchmark. No remote calls, purchases, hotkeys or farm hooks.
    do
        local function installBench()
            local types={"Rad","Hasty","Cool"}
            local wanted={rad="Rad",hasty="Hasty",cool="Cool",diamond="Diamond"}
            local report={status="Not run"}
            local armed,running,spent
            local GS=game:GetService("GuiService")
            local function check(ok,why)
                if not ok then error(why,0) end
                return ok
            end
            local function norm(v)
                return normalize_name(tostring(v or ""))
            end
            local function bee(v)
                return wanted[(norm(v):gsub("^gifted",""):gsub("bee$",""))]
            end
            local function field(node,key)
                local value=node:GetAttribute(key)
                if value~=nil then return value end
                local obj=node:FindFirstChild(key)
                if obj and obj:IsA("ValueBase") then return obj.Value end
            end
            local function gifted(obj)
                local mark=field(obj,"Gifted")
                if mark==nil then mark=field(obj,"IsGifted") end
                if mark==nil then mark=field(obj,"GiftedCell") end
                if mark~=nil then return mark==true or mark==1 or norm(mark)=="true" end
                return obj:FindFirstChild("GiftedCell")~=nil or norm(field(obj,"CellType")):match("^gifted")~=nil
            end
            local function identity(obj)
                return bee(field(obj,"CellType") or field(obj,"BeeType") or field(obj,"Type"))
            end
            local function partOf(obj)
                if obj:IsA("BasePart") then return obj end
                if obj:IsA("Model") and obj.PrimaryPart then return obj.PrimaryPart end
                return obj:FindFirstChildWhichIsA("BasePart",true)
            end
            local function inventory()
                local cache=game:GetService("ReplicatedStorage"):FindFirstChild("ClientStatCache")
                check(cache and cache:IsA("ModuleScript"),"Inventory unavailable")
                local data=require(cache):Get()
                check(type(data)=="table" and type(data.Eggs)=="table","No inventory counts")
                local n=data.Eggs.RoyalJelly or data.Eggs["Royal Jelly"] or data.Eggs.Jelly
                check(type(n)=="number" and n>=0 and n<math.huge and n%1==0,"Cannot read Royal Jelly count")
                return n,data
            end
            local function unique(t,msg)
                check(#t==1,msg.." ("..#t.." matches)")
                return t[1]
            end
            local function scan(hive)
                local cells=check(hive:FindFirstChild("Cells"),"No Cells folder on owned hive")
                local byType={Rad={},Hasty={},Cool={}}
                local seen=0
                for _,obj in ipairs(cells:GetChildren()) do
                    local name=identity(obj)
                    if name and byType[name] and gifted(obj) then
                        table.insert(byType[name],obj)
                    end
                    if field(obj,"CellType") or field(obj,"BeeType") then seen=seen+1 end
                end
                report.cells_read=seen
                local plan={}
                for i,name in ipairs(types) do
                    local obj=unique(byType[name],"Need exactly one Gifted "..name)
                    local part=check(partOf(obj),"No cell geometry for "..name)
                    check(cells:FindFirstChild(obj.Name)==obj,"Ambiguous cell ID")
                    local slot={id=obj.Name,original=name,pos=part.Position,obj=obj}
                    plan[i]=slot
                end
                -- The three adjacent slots form a V. Check world geometry, not an assumed row numbering.
                local a,b,c=plan[1].pos,plan[2].pos,plan[3].pos
                local width=(a-c).Magnitude
                local left,right=(b-a).Magnitude,(b-c).Magnitude
                local camera=check(workspace.CurrentCamera,"No game camera")
                check(width>0 and math.abs(a.Y-c.Y)<width*.1 and b.Y<a.Y-width*.08
                    and math.abs(left-right)<width*.12 and left>width*.45 and left<width*.9
                    and (c-a):Dot(camera.CFrame.RightVector)>width*.5,
                    "Face The Accelerators. Expected Rad left, Hasty below, Cool right")
                local pitch=math.min(left,right)
                for _,other in ipairs(cells:GetChildren()) do
                    local part=partOf(other)
                    if part then
                        for _,slot in ipairs(plan) do
                            check(slot.obj==other or (part.Position-slot.pos).Magnitude>=pitch*.82,
                                "Cells are not adjacent or overlap")
                        end
                    end
                end
                return plan
            end
            local function guard(ctx)
                check(running==ctx and not ctx.stop and session.active and gui.Parent,"Cancelled")
                check(os.clock()<ctx.deadline,"Benchmark timed out")
                check(not (farm_running or settings.farming or settings.dig_test or route_cache.busy
                    or session.hive_claim_active or session.farm_after_claim or planter_service.running or touch_hold),
                    "Stop farming, travel, digging and planter jobs first")
                check(not GS.MenuIsOpen and not UIS:GetFocusedTextBox(),"Close Roblox menus and text input")
                check(ctx.hive.Parent and hive_owned_by_player(ctx.hive),"Hive ownership changed")
                check(player.Character==ctx.character and ctx.root.Parent==ctx.character and ctx.hum.Health>0
                    and (ctx.root.Position-ctx.origin).Magnitude<1.5,"Character moved or respawned")
                check(workspace.CurrentCamera==ctx.cam,"Camera changed")
            end
            local function state(ctx,slot)
                local cells=check(ctx.hive:FindFirstChild("Cells"),"Lost hive cells")
                local obj=check(cells:FindFirstChild(slot.id),"Lost cell "..slot.id)
                local p=check(partOf(obj),"Lost geometry "..slot.id)
                check((p.Position-slot.pos).Magnitude<.35,"Cell moved "..slot.id)
                return identity(obj),gifted(obj),obj,p
            end
            local function verify(ctx)
                guard(ctx)
                for _,slot in ipairs(ctx.slots) do
                    local name,isGift=state(ctx,slot)
                    check(name==slot.expected and isGift,"Unexpected bee in "..slot.id..". Expected Gifted "..slot.expected)
                end
            end
            local function elapsed(t)
                return math.floor((os.clock()-t)*1000+.5)
            end
            local function sleepUntil(ctx,seconds,fn,reason)
                local untilAt=os.clock()+seconds
                repeat
                    guard(ctx)
                    local result=fn()
                    if result then return result end
                    task.wait(.04)
                until os.clock()>untilAt
                error(reason,0)
            end
            local function textOf(obj)
                if obj:IsA("TextLabel") or obj:IsA("TextButton") then return norm(obj.ContentText) end
                return ""
            end
            local function shown(obj)
                while obj and obj~=pg do
                    if obj==gui or (obj:IsA("GuiObject") and not obj.Visible)
                        or (obj:IsA("LayerCollector") and not obj.Enabled) then return false end
                    obj=obj.Parent
                end
                return obj==pg
            end
            local function screen()
                return check(pg:FindFirstChild("ScreenGui"),"Bee Swarm ScreenGui missing")
            end
            local function same(a,b)
                return a==b or a:IsDescendantOf(b)
            end
            local function blocked(hit)
                return hit.Active or hit:IsA("GuiButton") or hit:IsA("TextBox") or hit.BackgroundTransparency<1
            end
            local function reveal(obj)
                local parent=obj.Parent
                while parent and parent~=pg do
                    if parent:IsA("ScrollingFrame") then
                        local delta=obj.AbsolutePosition.Y+obj.AbsoluteSize.Y*.5-parent.AbsolutePosition.Y
                        local height=parent.AbsoluteSize.Y
                        if delta<8 or delta>height-8 then
                            parent.CanvasPosition=Vector2.new(parent.CanvasPosition.X,
                                math.max(0,parent.CanvasPosition.Y+delta-height*.5))
                            task.wait(.06)
                        end
                    end
                    parent=parent.Parent
                end
            end
            local function point(obj)
                check(shown(obj) and obj.AbsoluteSize.X>=5 and obj.AbsoluteSize.Y>=5,"Hidden control: "..obj.Name)
                local inset=GS:GetGuiInset()
                local pos=obj.AbsolutePosition+obj.AbsoluteSize*.5
                local x,y=math.floor(pos.X),math.floor(pos.Y)
                for _,hit in ipairs(pg:GetGuiObjectsAtPosition(x,y)) do
                    if same(hit,obj) and (hit==obj or not hit:IsA("GuiButton")) then
                        return x+inset.X,y+inset.Y
                    end
                    if blocked(hit) then break end
                end
                error("Covered control: "..obj.Name,0)
            end
            local function dropPoint(ctx,slot)
                local _,_,obj,part=state(ctx,slot)
                local pt,visible=ctx.cam:WorldToViewportPoint(part.Position)
                local x,y=math.floor(pt.X),math.floor(pt.Y)
                check(visible and pt.Z>0,"Face your hive. Cell off screen: "..slot.id)
                local ray=ctx.cam:ViewportPointToRay(x,y)
                local hit=workspace:Raycast(ray.Origin,ray.Direction*55)
                check(hit and same(hit.Instance,obj),"No clear view of "..slot.id..". Move closer or change camera angle")
                local inset=GS:GetGuiInset()
                for _,v in ipairs(pg:GetGuiObjectsAtPosition(x-inset.X,y-inset.Y)) do
                    check(not blocked(v),"UI covers "..slot.id.." ("..v.Name..")")
                end
                return x,y
            end
            local function send(ctx,phase,x,y)
                local vim=game:GetService("VirtualInputManager")
                if UIS.TouchEnabled then
                    vim:SendTouchEvent(6,phase.Value,x,y)
                elseif phase==Enum.UserInputState.Change then
                    vim:SendMouseMoveEvent(x,y,game)
                else
                    vim:SendMouseButtonEvent(x,y,0,phase==Enum.UserInputState.Begin,game,0)
                end
            end
            local function tap(ctx,button)
                reveal(button)
                guard(ctx)
                check(button:IsA("GuiButton") and button.Active and button.Interactable,"Disabled control: "..button.Name)
                local x,y=point(button)
                send(ctx,Enum.UserInputState.Begin,x,y)
                task.wait(.055)
                send(ctx,Enum.UserInputState.End,x,y)
                task.wait(.09)
                guard(ctx)
            end
            -- Only use specific controls in Bee Swarm's own screen. Never tap a guessed position.
            local function find(root,predicate,description)
                local found={}
                for _,v in ipairs(root:GetDescendants()) do
                    if v:IsA("GuiObject") and predicate(v) and shown(v) then table.insert(found,v) end
                end
                if #found>1 then error("Ambiguous "..description,0) end
                return found[1]
            end
            local function control(v)
                return v and (v:IsA("GuiButton") and v or v:FindFirstAncestorWhichIsA("GuiButton"))
            end
            local function tab(ctx,system)
                local name=system and "System" or "Inventory"
                local names=system and {system=true,settings=true,options=true,config=true}
                    or {inventory=true,eggs=true,items=true}
                local btn=find(screen(),function(v)
                    if not v:IsA("GuiButton") then return false end
                    local key=norm(v.Name):gsub("button$",""):gsub("tab$",""):gsub("menu$","")
                    if not names[key] then return false end
                    local group=norm(v.Parent.Name)
                    return group:find("menu",1,true) or group:find("tab",1,true) or group:find("bar",1,true)
                        or group=="buttons" or group=="screengui"
                end,name.." menu")
                tap(ctx,check(btn,"Cannot identify the "..name.." menu button"))
            end
            local function jelly()
                return find(screen(),function(v)
                    if not (v:IsA("GuiButton") or v:IsA("ImageLabel") or v:IsA("Frame")) then return false end
                    local key=norm(v:GetAttribute("ItemName") or v:GetAttribute("ItemType") or v.Name)
                    if key~="royaljelly" and key~="jelly" then return false end
                    local parent=v.Parent
                    while parent and parent~=pg do
                        local group=norm(parent.Name)
                        if group:find("shop",1,true) or group:find("quickbar",1,true) or group:find("hotbar",1,true) then return false end
                        if group:find("inventory",1,true) or group:find("eggs",1,true) or group=="items" then return true end
                        parent=parent.Parent
                    end
                    return false
                end,"Royal Jelly inventory entry")
            end
            local function openJelly(ctx)
                local item=jelly()
                if not item then
                    tab(ctx,false)
                    item=sleepUntil(ctx,2,jelly,"Royal Jelly item missing in inventory")
                end
                reveal(item)
                point(item)
                return item
            end
            local function row(key)
                return find(screen(),function(v)
                    local caption=textOf(v)
                    return caption==key or caption:sub(1,#key)==key and #caption<=#key+24
                end,key.." label")
            end
            local function settingsOpen(ctx)
                local function get() return row("untilbeetype") end
                if not get() then tab(ctx,true) end
                local v=sleepUntil(ctx,2,get,"Auto-Jelly settings not visible. Open System at Until Bee Type")
                reveal(v)
                return v
            end
            local function flag(v)
                if not v then return nil end
                for _,k in ipairs({"Checked","IsSelected","Toggled","Value","IsOn"}) do
                    local value=field(v,k)
                    if type(value)=="boolean" then return value end
                end
                for _,c in ipairs(v:GetChildren()) do
                    local key=norm(c.Name)
                    if c:IsA("GuiObject") and (key=="checkmark" or key=="tick" or key=="selectedmark") then return c.Visible end
                end
                if v:IsA("GuiButton") then
                    local value=textOf(v)
                    if value=="on" or value=="true" or value=="enabled" then return true end
                    if value=="off" or value=="false" or value=="disabled" then return false end
                    if v.BackgroundTransparency<.3 then
                        local color=v.BackgroundColor3
                        if color.G-color.R>.28 and color.G-color.B>.15 then return true end
                        if color.R-color.G>.28 and color.R-color.B>.15 then return false end
                    end
                end
            end
            local function setting(key)
                local label=row(key)
                if not label then return nil end
                local labelText=textOf(label)
                if labelText==key.."on" or labelText==key.."enabled" then return true end
                if labelText==key.."off" or labelText==key.."disabled" then return false end
                local switch=control(label)
                if not switch then
                    switch=find(label.Parent,function(o) return o:IsA("GuiButton") end,key.." toggle")
                end
                return flag(switch)
            end
            local function jellyOptions()
                local _,data=inventory()
                local opts=data.AutoJellySettings or data.AutoJelly
                if type(opts)~="table" and type(data.Settings)=="table" then
                    opts=data.Settings.AutoJellySettings or data.Settings.AutoJelly
                end
                if type(opts)~="table" then return {} end
                return opts
            end
            local function exactType(value)
                if type(value)~="table" then return bee(value) end
                local name,count=nil,0
                for k,v in pairs(value) do
                    if v then
                        count=count+1
                        name=bee(type(k)=="number" and v or k)
                    end
                end
                if count==1 then return name end
            end
            local function target(opts,label)
                local value=opts.BeeTypes or opts.BeeType or opts.TargetBeeTypes or opts.TargetBeeType
                if value==nil and type(opts.UntilBeeType)~="boolean" then value=opts.UntilBeeType end
                if value~=nil then return exactType(value) end
                if not label then return nil end
                local selected=label:GetAttribute("BeeType") or textOf(label):gsub("^untilbeetype","")
                if selected~="" then return bee(selected) end
                local button=find(label.Parent,function(v)
                    return v:IsA("GuiButton") and bee(textOf(v))~=nil
                end,"selected bee type")
                return button and bee(textOf(button))
            end
            local function validateSelection(ctx)
                local options=jellyOptions()
                if options.BeeType or options.BeeTypes or options.TargetBeeTypes or options.TargetBeeType
                    or type(options.UntilBeeType)=="string" or type(options.UntilBeeType)=="table" then
                    check(target(options,nil)==ctx.target,"Auto-Jelly type changed since selection")
                end
                check(options.RequireGifted~=false and options.Gifted~=false and options.UntilBeeType~=false
                    and options.RequireMutation~=true and options.Mutation~=true and options.UntilMythic~=true
                    and options.UntilLegendary~=true and options.StopOnHigherRarity~=true and options.StopOnHigher~=true,
                    "Auto-Jelly requirements changed")
            end
            local function filters(opts)
                local function read(key,short)
                    local value=opts[key]
                    if value==nil then value=opts[short] end
                    if type(value)=="boolean" then return value end
                    return setting(norm(key))
                end
                local giftedOnly=read("RequireGifted","Gifted")
                local mutation=read("RequireMutation","Mutation")
                local legend=read("UntilLegendary","Legendary")
                local mythic=read("UntilMythic","Mythic")
                local higher=read("StopOnHigherRarity","StopOnHigher")
                if higher==nil then higher=setting("stopifhigher") end
                if higher==nil then higher=setting("stophigher") end
                report.filters={gifted=giftedOnly,mutation=mutation,legendary=legend,mythic=mythic,higher=higher}
                check(giftedOnly==true and mutation==false and legend==false and mythic==false,
                    "Cannot verify Auto-Jelly. Enable Require Gifted only, disable rarity and mutation filters")
                check(higher==false,"Cannot verify Stop on higher rarity is off")
                check(opts.UntilBeeType~=false,"Until Bee Type is off")
            end
            local function pickerButton(label,current)
                local v=find(label.Parent,function(o)
                    if not o:IsA("GuiButton") then return false end
                    local n=norm(o.Name)
                    return bee(textOf(o))==current or n=="beetypebutton" or n=="choosebeetype" or n=="selectbeetype"
                end,"type selector")
                return check(v or control(label),"Cannot locate Until Bee Type selector")
            end
            local function option(name)
                return find(screen(),function(v)
                    if not v:IsA("GuiButton") then return false end
                    if bee(v:GetAttribute("BeeType") or v.Name)~=name and bee(textOf(v))~=name then return false end
                    local p=v.Parent
                    while p and p~=pg do
                        local key=norm(p.Name)
                        if key:find("beetype",1,true) or key:find("beeselect",1,true)
                            or key:find("beepicker",1,true) or key:find("autojelly",1,true) then return true end
                        p=p.Parent
                    end
                    return false
                end,name.." picker option")
            end
            local function choose(ctx,name)
                local label=settingsOpen(ctx)
                local opts=jellyOptions()
                local current=target(opts,label)
                check(current and current==ctx.target,"Expected only "..ctx.target.." selected under Until Bee Type")
                filters(opts)
                if current==name then return end
                tap(ctx,pickerButton(label,current))
                local destination=sleepUntil(ctx,1.8,function() return option(name) end,"No "..name.." option found")
                local previous=option(current)
                local multi=previous and flag(previous)==true and flag(destination)==false
                tap(ctx,destination)
                if multi and previous and shown(previous) and flag(previous)==true and flag(destination)==true then
                    tap(ctx,previous)
                end
                if shown(destination) and option(name) then
                    local group=destination.Parent
                    while group and group~=screen() do
                        local done=find(group,function(o)
                            local t=textOf(o)
                            return o:IsA("GuiButton") and (t=="done" or t=="apply" or t=="close")
                        end,"picker close")
                        if done then tap(ctx,done);break end
                        group=group.Parent
                    end
                end
                local ready=sleepUntil(ctx,2,function()
                    local v=row("untilbeetype")
                    if v and target(jellyOptions(),v)==name then return v end
                end,"Could not verify single target "..name)
                check(shown(ready),"Target panel disappeared")
                filters(jellyOptions())
                ctx.target=name
            end
            local function drag(ctx,slot,item)
                verify(ctx)
                check(ctx.live and spent and ctx.target==slot.next,"Not confirmed for this target")
                validateSelection(ctx)
                check(jelly()==item,"Jelly control changed")
                local x,y=point(item)
                local tx,ty=dropPoint(ctx,slot)
                local before=inventory()
                check(before==ctx.balance and before>0,"Royal Jelly balance changed or empty")
                local ok,err=pcall(function()
                    send(ctx,Enum.UserInputState.Begin,x,y)
                    task.wait(.08)
                    guard(ctx)
                    send(ctx,Enum.UserInputState.Change,(x+tx)/2,(y+ty)/2)
                    task.wait()
                    send(ctx,Enum.UserInputState.Change,tx,ty)
                    task.wait(.05)
                    verify(ctx)
                    validateSelection(ctx)
                    local x2,y2=dropPoint(ctx,slot)
                    check(x2==tx and y2==ty,"Camera moved during drag")
                end)
                if not ok then
                    pcall(send,ctx,Enum.UserInputState.Change,x,y)
                    pcall(send,ctx,Enum.UserInputState.End,x,y)
                    error(err,0)
                end
                send(ctx,Enum.UserInputState.End,tx,ty)
                -- A stop event queued with the drop must win over a same-frame prompt.
                task.wait()
                guard(ctx)
            end
            -- Accept only a new question about this jelly operation. An unrecognized dialog stops the run.
            local function yes()
                return find(screen(),function(v)
                    return v:IsA("GuiButton") and textOf(v)=="yes"
                end,"confirmation")
            end
            local function confirmRoll(ctx,slot,btn,questions)
                local node=btn.Parent
                local source=norm(slot.expected).."bee"
                local destination=norm(slot.next).."bee"
                for _=1,4 do
                    if not node or node==screen() then break end
                    local q=""
                    for _,v in ipairs(node:GetDescendants()) do
                        if v:IsA("TextLabel") and shown(v) then q=q..textOf(v) end
                    end
                    local function has(key) return q:find(key,1,true)~=nil end
                    if #q>0 then
                        local specific=has(source) and (has("royaljelly") or has("transform") or has("autojelly"))
                        local combo=slot.expected~="Diamond" and has("theaccelerators") and (has("break") or has("remove") or has("deactivate"))
                        local autowarn=has("autojelly") and has(destination) and has("gifted")
                        check(#q<520 and not (has("starjelly") or has("robux") or has("purchase")
                            or has("startreat") or has("mutation") or has("beequip") or has("buy") or has("mythic"))
                            and (specific or combo or autowarn),"Unrecognized prompt at "..slot.id..". No confirmation sent")
                        check(not questions[q] and #questions<3,"Repeated jelly prompt")
                        questions[q]=true
                        table.insert(questions,true)
                        task.wait()
                        verify(ctx)
                        validateSelection(ctx)
                        check(yes()==btn and inventory()==ctx.balance,"Dialog or balance changed")
                        tap(ctx,btn)
                        return
                    end
                    node=node.Parent
                end
                error("Unverified confirmation on "..slot.id,0)
            end
            local function waitResult(ctx,slot,index,step)
                local questions={}
                local lastBtn,lastAt
                local balance=sleepUntil(ctx,10,function()
                    local name,gift=state(ctx,slot)
                    local n=inventory()
                    check(n<=ctx.balance,"Inventory changed unexpectedly")
                    if name==slot.next and gift and n<ctx.balance then return n end
                    if name==slot.expected and gift and n==ctx.balance then
                        local btn=yes()
                        if btn and (btn~=lastBtn or os.clock()-lastAt>.55) then
                            confirmRoll(ctx,slot,btn,questions)
                            lastBtn,lastAt=btn,os.clock()
                        elseif not btn then lastBtn=nil end
                    end
                    return nil
                end,"Could not verify Gifted "..slot.next.." in "..slot.id..". Check hive before continuing")
                step.jelly=ctx.balance-balance
                step.confirmations=#questions
                ctx.balance=balance
                slot.expected=slot.next
                verify(ctx)
                report.slots[index].current=slot.expected
            end
            local function roundTrip(ctx)
                local started=os.clock()
                local phaseStart=started
                for phase=1,2 do
                    for i,slot in ipairs(ctx.slots) do
                        local targetName=phase==1 and "Diamond" or slot.original
                        local step={cell=slot.id,from=slot.expected,to=targetName,phase=phase,verified=false}
                        table.insert(report.steps,step)
                        local at=os.clock()
                        report.status=(ctx.live and "Rolling " or "Checking ")..slot.id.." > "..targetName
                        ctx.hint.Text=report.status.."   |   STOP"
                        verify(ctx)
                        slot.next=targetName
                        if ctx.target~=targetName then choose(ctx,targetName) end
                        local item=openJelly(ctx)
                        step.setup_ms=elapsed(at)
                        check(not yes(),"Dismiss the existing confirmation first")
                        if ctx.live then
                            drag(ctx,slot,item)
                            waitResult(ctx,slot,i,step)
                            step.verified=true
                        else
                            dropPoint(ctx,slot)
                            check(inventory()==ctx.balance,"Inventory changed during check")
                        end
                        step.elapsed_ms=elapsed(at)
                        D.record("benchmark","slot",step)
                    end
                    verify(ctx)
                    if phase==1 then report.out_ms=elapsed(phaseStart) else report.back_ms=elapsed(phaseStart) end
                    phaseStart=os.clock()
                end
                report.round_trip_ms=elapsed(started)
                report.verified=ctx.live
                report.jelly_used=report.start_jelly-ctx.balance
                report.status="Resetting selector"
                choose(ctx,"Diamond")
                verify(ctx)
                check(inventory()==ctx.balance,"Jelly balance changed during reset")
                report.selector_reset=true
                report.total_ms=elapsed(started)
            end
            local function inspectFailure()
                -- Report only relevant control names and option keys, never game chat or the player data table.
                local hints,seen={},{}
                local function add(name)
                    if #hints<36 and not seen[name] then
                        seen[name]=true
                        table.insert(hints,name:sub(1,68))
                    end
                end
                report.controls=hints
                for _,v in ipairs(screen():GetDescendants()) do
                    if v:IsA("GuiObject") then
                        local n=norm(v.Name)
                        if v:IsA("GuiButton") and (norm(v.Parent.Name):find("menu",1,true) or norm(v.Parent.Name):find("bar",1,true)) then
                            add(v.Parent.Name.."/"..v.Name.." "..v.ClassName)
                        end
                        if n:find("jelly",1,true) or n:find("beetype",1,true) or n:find("inventory",1,true)
                            or n:find("system",1,true) or n:find("eggs",1,true) or n:find("requiregift",1,true) then
                            add(v.Parent.Name.."/"..v.Name.." "..v.ClassName)
                        end
                    end
                end
                for k in pairs(jellyOptions()) do
                    if type(k)=="string" then add("Option: "..k) end
                end
            end
            local function setup(ctx,approval)
                ctx.hive=check(get_owned_hive(),"Claim a hive first")
                ctx.character=check(player.Character,"No character")
                ctx.hum=check(ctx.character:FindFirstChildOfClass("Humanoid"),"No humanoid")
                ctx.root=check(ctx.character:FindFirstChild("HumanoidRootPart"),"No character root")
                ctx.origin=ctx.root.Position
                ctx.cam=check(workspace.CurrentCamera,"No game camera")
                ctx.target="Diamond"
                guard(ctx)
                ctx.balance=inventory()
                report.start_jelly=ctx.balance
                check(ctx.balance>=6,"Not enough Royal Jelly for six changes")
                ctx.slots=scan(ctx.hive)
                if approval then
                    check(approval.hive==ctx.hive and approval.balance==ctx.balance and approval.character==ctx.character
                        and os.clock()<approval.expires,"Review expired or inventory changed. Check again")
                end
                for i,slot in ipairs(ctx.slots) do
                    slot.expected=slot.original
                    report.slots[i]={cell=slot.id,original=slot.original,current=slot.original}
                    if approval then
                        local old=approval.slots[i]
                        check(old.obj==slot.obj and old.id==slot.id and (old.pos-slot.pos).Magnitude<.35,"Slot changed since review")
                    end
                    for _,key in ipairs({"Beequip","BeequipID","Mutation","MutationType"}) do
                        local v=field(slot.obj,key)
                        check(not v or v==0 or v=="" or norm(v)=="none","Protected "..key.." on "..slot.id)
                    end
                end
                check(not yes(),"Dismiss existing confirmation first")
                choose(ctx,"Diamond")
                verify(ctx)
                if ctx.live then
                    check(not spent,"One run per load")
                    spent=true
                end
                roundTrip(ctx)
            end
            local function summary()
                local slots={}
                for _,s in ipairs(report.slots) do
                    table.insert(slots,s.cell.." "..s.original..(s.current~=s.original and " > "..s.current or ""))
                end
                local details=table.concat(slots,"   ")
                if report.round_trip_ms then
                    details=details..string.format("\nOut %.2fs   Back %.2fs   Both %.2fs",report.out_ms/1000,
                        report.back_ms/1000,report.round_trip_ms/1000)
                    if report.total_ms then details=details..string.format("   With reset %.2fs",report.total_ms/1000) end
                end
                if report.jelly_used then details=details.."\nRoyal Jelly used: "..report.jelly_used end
                return report.status.."\n"..details
            end
            local _,help=card(page,"Accelerators speed test   |   Stand still facing your hive. Set Until Bee Type to Diamond only, Require Gifted on, all other filters and Stop Higher off. The check changes selectors, never bees.",100)
            help.TextSize=11
            local _,statusLabel=card(page,"Check the slots first. Live test replaces all three bees twice without converting. Costs vary. Auto-Jelly can spend your entire stock. Old mutations may be lost.",114)
            statusLabel.TextSize=11
            local review,confirm,abort
            local function disarm()
                armed=nil
                confirm.Visible=false
            end
            local function run(approval)
                if running or spent or not session.active or not main.Visible or not page.Visible then return end
                if approval and (approval~=armed or os.clock()>=approval.expires) then disarm();return end
                disarm()
                local ctx={live=approval~=nil,deadline=os.clock()+100}
                running=ctx
                report={mode=ctx.live and "live" or "no_spend",status="Starting",steps={},slots={},verified=false}
                session.jellyBenchmark=report
                review.Visible=false
                abort.Visible=true
                local hint=make("TextButton",gui,{Text="Checking hive   |   STOP",TextWrapped=true,TextSize=11,
                    Font=Enum.Font.GothamBold,BackgroundColor3=colors.accent,TextColor3=colors.background,
                    Size=UDim2.fromOffset(200,36),Position=UDim2.new(.5,-100,1,-42),ZIndex=50})
                rounded(hint,9)
                ctx.hint=hint
                hint.Activated:Connect(function() ctx.stop=true end)
                main.Visible=false
                session.gameUI(1)
                local ok,err=pcall(function()
                    task.wait(.12)
                    setup(ctx,approval)
                end)
                if not ok then
                    if spent and session.active and gui.Parent then task.wait(.25) end
                    report.status=(report.verified and "Bees restored, cleanup failed: " or "Stopped: ")..tostring(err):sub(1,148)
                    pcall(inspectFailure)
                    if ctx.slots and ctx.live then
                        for i,record in ipairs(report.slots) do
                            local readable,current,isGift=pcall(state,ctx,ctx.slots[i])
                            record.current=(readable and current and (isGift and "" or "non-gifted ")..current) or "unknown"
                        end
                        local read,n=pcall(inventory)
                        if read then report.jelly_used=report.start_jelly-n end
                    end
                elseif ctx.live then
                    report.status="Verified 3 Gifted Diamonds and all 3 original Gifted types restored"
                else
                    report.status="Check only, no rolls. Menu timings exclude rolling and confirmations"
                end
                running=nil
                hint:Destroy()
                session.gameUI(-1)
                D.record("benchmark","finish",report)
                if not session.active or not gui.Parent then return end
                main.Visible=true
                select_page("Debug")
                abort.Visible=false
                review.Visible=not spent
                statusLabel.Text=summary()
                if ok and not ctx.live then
                    ctx.expires=os.clock()+60
                    armed=ctx
                    help.Text="LIVE once, Gifted Rad / Hasty / Cool > 3 Gifted Diamonds > original types. Balance "..ctx.balance..
                        " RJ. Average ~210k, NO CAP. May lose mutations or run out before restoration. Check slots below."
                    confirm.Visible=true
                    task.delay(60,function()
                        if armed==ctx and session.active and gui.Parent then
                            disarm()
                            help.Text="Review expired. Run the no-spend check again."
                        end
                    end)
                elseif ctx.live and spent then
                    help.Text=report.selector_reset and "One run complete. Auto-Jelly is set to Diamond. Copy benchmark for detailed timings."
                        or "Stopped. Do not repeat. Check these slots and the Auto-Jelly selector before using any more jelly."
                else
                    help.Text="No new rolls. Verify your hive and Auto-Jelly settings. Copy benchmark for control diagnostics."
                end
            end
            review=button("Check Accelerators switch (no jelly)",function() run(nil) end)
            confirm=button("CONFIRM LIVE TEST   |   Spend Royal Jelly once",function()
                if armed then run(armed) end
            end)
            confirm.Visible=false
            confirm.BackgroundColor3=Color3.fromRGB(160,47,37)
            confirm.TextColor3=Color3.new(1,1,1)
            abort=button("Stop benchmark",function() if running then running.stop=true end end)
            abort.Visible=false
            button("Copy benchmark",function()
                copyReport(game:GetService("HttpService"):JSONEncode({build=D.build,benchmark=report}))
            end)
            local function changed()
                if running and (main.Visible or not page.Visible) then running.stop=true end
                if armed and (not main.Visible or not page.Visible) then disarm() end
            end
            main:GetPropertyChangedSignal("Visible"):Connect(changed)
            page:GetPropertyChangedSignal("Visible"):Connect(changed)
        end
        installBench()
    end
    -- End Accelerators benchmark
    button("Copy coconut report",function()
        local events=D.events()
        local recent={}
        for i=#events,1,-1 do
            local e=events[i]
            if e.category=="farm" and (e.event:find("coconut",1,true) or e.event=="pickup_end") then
                table.insert(recent,1,e)
                if #recent==15 then break end
            end
        end
        local report={build=D.build,field=settings.field,combo=settings.combo_coconuts,
            recording=D.enabled,running=farm_running,events=recent}
        local http=game:GetService("HttpService")
        local raw=http:JSONEncode(report)
        while #raw>5000 and #recent>1 do
            table.remove(recent,1)
            raw=http:JSONEncode(report)
        end
        copyReport(raw)
    end)
    button("Prepare text export (manual fallback)",function() prepare(D.report()) end)
    ui.previous=button("Previous text chunk",function()
        if ui.raw then ui.chunk-=1;show_chunk() end
    end)
    ui.next=button("Next text chunk",function()
        if ui.raw then ui.chunk+=1;show_chunk() end
    end)
    ui.previous.Visible=false
    ui.next.Visible=false
    ui.text=make("TextBox",page,{Size=UDim2.new(1,-6,0,240),Text="",Font=Enum.Font.Code,TextSize=10,
        TextColor3=colors.text,BackgroundColor3=colors.card,TextWrapped=true,MultiLine=true,ClearTextOnFocus=false,
        TextEditable=true,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,Visible=false})
    rounded(ui.text,8)
    button("Clear recorded events",function()
        if not ui.confirm_clear or os.clock()>ui.confirm_clear then
            ui.confirm_clear=os.clock()+5
            result.Text="Press Clear recorded events again within 5 seconds to confirm."
            return
        end
        ui.confirm_clear=nil
        D.reset()
        ui.raw=nil;ui.text.Text="";ui.text.Visible=false;ui.next.Visible=false;ui.previous.Visible=false
        result.Text="Diagnostic buffer cleared. Saved files are unchanged."
    end)
    local _,preview=card(page,"Recent events",210)
    preview.TextSize=10
    preview.Font=Enum.Font.Code
    preview.TextYAlignment=Enum.TextYAlignment.Top
    local last_state={}
    local next_sample=0
    task.spawn(function()
        while session.active and gui.Parent do
            local now=os.clock()
            if D.enabled and now>=next_sample then
                local ok,sample=pcall(D.snapshot)
                if ok then
                    local active=sample.navigation.busy or sample.navigation.warming or sample.farm.running or sample.hive.claiming or sample.farm.queued_after_claim
                    next_sample=now+(active and 1 or 5)
                    D.record("sample","state",sample)
                    for _,name in ipairs({"navigation","farm","hive","planters"}) do
                        local status=sample[name].status
                        if status~=last_state[name] then
                            D.record(name,"status",{status=status})
                            last_state[name]=status
                        end
                    end
                else
                    next_sample=now+5
                    D.record("error","sampler",{message=tostring(sample)})
                end
            end
            if page.Visible and main.Visible then
                summary.Text=(D.enabled and "RECORDING" or "PAUSED").." | "..D.count.."/"..D.capacity.." events\nOverwritten: "..D.dropped.." | Elapsed: "..math.floor(now-D.started).."s\nPlans: "..route_cache.stats.plans.." | Replans: "..route_cache.stats.replans.." | Stalls: "..route_cache.stats.stalls
                local lines={"Recent events"}
                for _,event in ipairs(D.events(9)) do
                    local data=event.data or {}
                    local detail=data.status or data.reason or data.method or data.source or ""
                    lines[#lines+1]=string.format("%.1fs %s/%s %s",event.t,event.category,event.event,tostring(detail):sub(1,65))
                end
                preview.Text=table.concat(lines,"\n")
            end
            task.wait(.5)
        end
    end)
end
-- Anti Lag changes client visuals only. Keep the original instances, collision
-- geometry and token identifiers available to the farm and route workers.
do
    local originals=setmetatable({},{__mode="k"})
    local connections={}
    local queue,head={},1
    local running,renderOff,closed=false,false,false
    local uiUsers=0
    local groups={
        collectibles="hide_tokens",dupedtokens="hide_dupes",stickercollectibles="hide_tokens",
        stickertokens="hide_tokens",particles="hide_particles",precisetargets="hide_precise",
        precisetarget="hide_precise",targetpractice="hide_precise",crosshair="hide_precise",
        marks="hide_marks",pollenmark="hide_marks",honeymark="hide_marks",mark="hide_marks",
        bees="hide_bees",flowers="hide_flowers",balloons="hide_balloons",fieldballoons="hide_balloons",
        decorations="hide_decor",decoration="hide_decor",decor="hide_decor",mapdecorations="hide_decor"
    }
    local function restore(obj)
        local old=originals[obj]
        if not old then return end
        originals[obj]=nil
        if obj[old.key]==old.applied then obj[old.key]=old.value end
    end
    local function set(obj,key,value)
        local old=originals[obj]
        if old and old.key~=key then restore(obj);old=nil end
        if obj[key]==value then return end
        originals[obj]={key=key,value=obj[key],applied=value}
        obj[key]=value
    end
    local function syncUI()
        local screen=pg:FindFirstChild("ScreenGui")
        if not screen or not screen:IsA("ScreenGui") or screen==gui then return end
        if running and settings.hide_bss and uiUsers==0 then set(screen,"Enabled",false)
        else restore(screen) end
    end
    function session.gameUI(delta)
        uiUsers=math.max(0,uiUsers+delta)
        if uiUsers>0 and settings.shift_lock_aim and facing.cameraAim then facing.release() end
        syncUI()
    end
    local function group(obj)
        local node=obj
        while node and node~=workspace do
            if node==player.Character then return "self" end
            if node:IsA("Model") and Players:GetPlayerFromCharacter(node) then return "hide_players" end
            local key=groups[normalize_name(node.Name)]
            if key then
                if key=="hide_tokens" and (obj:GetAttribute("Duped")==true or obj.Name=="DupedToken") then return "hide_dupes" end
                return key
            end
            if node.Name=="DupedToken" or node:GetAttribute("Duped")==true then return "hide_dupes" end
            node=node.Parent
        end
    end
    local function apply(obj)
        if not obj:IsDescendantOf(workspace) then restore(obj);return end
        local part=obj:IsA("BasePart")
        local texture=obj:IsA("Decal")
        local fx=obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam")
            or obj:IsA("Sparkles") or obj:IsA("Smoke") or obj:IsA("Fire")
        local overlay=obj:IsA("BillboardGui") or obj:IsA("SurfaceGui")
        if not (part or texture or fx or overlay) then return end
        local key=group(obj)
        local hide=key and settings[key]
        if not key then hide=(texture and settings.hide_textures) or (fx and settings.hide_particles) end
        if not hide then restore(obj);return end
        if part or texture then
            set(obj,"LocalTransparencyModifier",1)
        else
            set(obj,"Enabled",false)
        end
    end
    local function enqueue(obj)
        if running then queue[#queue+1]=obj end
    end
    local function drain(dt)
        if head>#queue then return end
        -- Reduce scene filtering work on frames that already missed 40 FPS.
        local deadline=os.clock()+((dt and dt>.025) and .00065 or .0015)
        local stop=math.min(#queue,head+249)
        while head<=stop do
            local obj=queue[head]
            queue[head]=false
            head+=1
            pcall(apply,obj)
            if head%16==0 and os.clock()>deadline then break end
        end
        if head>#queue then queue={};head=1 end
    end
    local function disconnect()
        for _,c in ipairs(connections) do c:Disconnect() end
        connections={}
        queue={};head=1
    end
    local function stop()
        running=false
        disconnect()
        for obj in pairs(originals) do pcall(restore,obj) end
        if renderOff then
            if pcall(function() RunService:Set3dRenderingEnabled(true) end) then renderOff=false end
        end
    end
    function session.restoreVisuals()
        closed=true
        stop()
    end
    gui.Destroying:Connect(session.restoreVisuals)
    local header=make("TextButton",config,{Text="Anti Lag  −",Size=UDim2.new(1,-6,0,42),
        Font=Enum.Font.GothamMedium,TextSize=14,BackgroundColor3=colors.accent,TextColor3=colors.background})
    rounded(header,9)
    local panel=make("Frame",config,{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1})
    panel:SetAttribute("AriesPage",true)
    make("UIListLayout",panel,{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder})
    header.Activated:Connect(function()
        panel.Visible=not panel.Visible
        header.Text=panel.Visible and "Anti Lag  −" or "Anti Lag  +"
    end)
    local status
    local function update(skipWorld)
        if closed then return end
        if not settings.anti_lag then
            stop()
            status.Text="Off · Visuals restored"
            return
        end
        if not running then
            running=true
            table.insert(connections,workspace.DescendantAdded:Connect(enqueue))
            table.insert(connections,workspace.DescendantRemoving:Connect(function(obj)
                if originals[obj] then pcall(restore,obj) end
            end))
            table.insert(connections,pg.ChildAdded:Connect(function(child)
                if child.Name=="ScreenGui" then syncUI() end
            end))
            table.insert(connections,RunService.Heartbeat:Connect(drain))
        end
        syncUI()
        status.Text="Active · Visual changes are local and reversible."
        if renderOff~=settings.disable_3d then
            if pcall(function() RunService:Set3dRenderingEnabled(not settings.disable_3d) end) then
                renderOff=settings.disable_3d
            else
                settings.disable_3d=renderOff
                status.Text="3D rendering control unavailable on this client."
            end
        end
        if not skipWorld then queue=workspace:GetDescendants();head=1 end
    end
    toggle(panel,"Anti Lag","anti_lag",function() update() end)
    -- Count rendered frames per elapsed second. Keep the meter independent of
    -- the visual filters so the same measurement runs with Anti Lag off.
    do
        local meter=make("TextLabel",gui,{
            Name="AriesFPS",Position=UDim2.fromOffset(14,106),Size=UDim2.fromOffset(100,42),
            BackgroundColor3=colors.accent,BackgroundTransparency=.12,TextColor3=colors.background,
            Font=Enum.Font.GothamMedium,TextSize=12,Text="",BorderSizePixel=0,Active=false,ZIndex=19})
        rounded(meter,9)
        local frames,seconds=0,0
        local totals,mode,sampling,field
        local connection
        local readout
        local function average(key)
            local bucket=totals[key]
            if bucket.time==0 then return "—" end
            return string.format("%.1f (%ds)",bucket.frames/bucket.time,math.floor(bucket.time+.5))
        end
        local function display(rate)
            local current=rate and string.format("%.0f FPS",rate) or "— FPS"
            meter.Text=current.."\nAnti Lag "..(settings.anti_lag and "ON" or "OFF")
            meter.Visible=settings.show_fps and not main.Visible
            if readout then
                readout.Text=current.."  ·  Gathering averages\nON  "..average(true).."    OFF  "..average(false)
            end
        end
        local function reset()
            totals={[true]={time=0,frames=0},[false]={time=0,frames=0}}
            frames,seconds,field=0,0,settings.field
            display()
        end
        local function sample(dt)
            if dt<=0 then return end
            if field~=settings.field then reset() end
            local collecting=session.gathering~=nil and session.gathering==farm_generation
                and settings.farming and not main.Visible
            if mode~=settings.anti_lag or sampling~=collecting then
                mode,sampling=settings.anti_lag,collecting
                frames,seconds=0,0
                display()
                return
            end
            frames+=1
            seconds+=dt
            if seconds<.5 then return end
            if sampling then
                if session.metrics then session.metrics.frames(frames,seconds) end
                local bucket=totals[mode]
                bucket.time+=seconds
                bucket.frames+=frames
            end
            display(frames/seconds)
            frames,seconds=0,0
        end
        local function disconnectMeter()
            if connection then connection:Disconnect();connection=nil end
            meter.Visible=false
        end
        local function syncMeter()
            disconnectMeter()
            readout.Parent.Visible=settings.show_fps
            if settings.show_fps then
                frames,seconds=0,0
                display()
                connection=RunService.RenderStepped:Connect(sample)
            end
        end
        toggle(panel,"Show FPS counter","show_fps",syncMeter)
        local _,stats=card(panel,"",58)
        readout=stats
        readout.TextSize=12
        local clear=make("TextButton",panel,{Size=UDim2.new(1,-6,0,36),Text="Reset FPS averages",
            Font=Enum.Font.GothamMedium,TextSize=12,BackgroundColor3=colors.card,TextColor3=colors.text})
        rounded(clear,8)
        clear.Activated:Connect(reset)
        main:GetPropertyChangedSignal("Visible"):Connect(function()
            meter.Visible=settings.show_fps and not main.Visible
        end)
        gui.Destroying:Connect(disconnectMeter)
        reset()
        syncMeter()
    end
    local _,info=card(panel,"",44)
    status=info
    status.TextSize=11
    for _,option in ipairs(session.visualOptions) do
        local key=option[2]
        toggle(panel,option[1],key,function() update(key=="hide_bss" or key=="disable_3d") end)
    end
    update()
end
toggle(config,"Digging test","dig_test",function(enabled)
    if enabled then start_dig_test() else stop_dig_test() end
end)
local _,dig_live=card(config,"Dig test: Idle",108)
dig_live.TextWrapped=true
local _,dig_scan_live=card(config,"Touch input not tested",108)
dig_scan_live.TextWrapped=true
dig_scan_live.TextSize=11
local honey_label,pollen_label
do
    local metrics=make("Frame",dashboard,{
        LayoutOrder=-90,Size=UDim2.new(1,-6,0,172),
        BackgroundTransparency=1,BorderSizePixel=0
    })
    local function metric(caption)
        local frame=make("Frame",metrics,{
            BackgroundColor3=colors.card,BorderSizePixel=0,
            Size=UDim2.new(1,0,0,82)
        })
        rounded(frame,12)
        make("UIStroke",frame,{Color=colors.border,Thickness=1})
        local heading=label(frame,caption,UDim2.new(1,-24,0,22))
        heading.Position=UDim2.fromOffset(12,7)
        heading.TextSize=11
        heading.TextColor3=colors.muted
        local value=label(frame,"...",UDim2.new(1,-24,0,33))
        value.Position=UDim2.fromOffset(12,26)
        value.Font=Enum.Font.GothamBold
        value.TextSize=20
        value.TextScaled=true
        make("UITextSizeConstraint",value,{MinTextSize=10,MaxTextSize=20})
        return frame,value
    end
    local honey,pollen
    honey,honey_label=metric("HONEY")
    pollen,pollen_label=metric("BACKPACK")
    local track=make("Frame",pollen,{
        Name="CapacityTrack",Position=UDim2.new(0,12,1,-15),Size=UDim2.new(1,-24,0,6),
        BackgroundColor3=colors.disabled,BorderSizePixel=0,ClipsDescendants=true
    })
    rounded(track,3)
    local fill=make("Frame",track,{
        Name="Fill",Size=UDim2.fromScale(0,1),BackgroundColor3=colors.accent,BorderSizePixel=0
    })
    rounded(fill,3)
    local function resize()
        local wide=metrics.AbsoluteSize.X>=355
        metrics.Size=UDim2.new(1,-6,0,wide and 82 or 172)
        honey.Size=UDim2.new(wide and .5 or 1,wide and -4 or 0,0,82)
        pollen.Size=honey.Size
        pollen.Position=wide and UDim2.new(.5,4,0,0) or UDim2.fromOffset(0,90)
    end
    metrics:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
end
local _,selected_field_status=card(dashboard,"Field: "..settings.field,48)
local _,farm_status_label=card(dashboard,"Farming: Idle",76)
local _,status=card(dashboard,"Navigation: Idle",56)
local _,hive_status_label=card(dashboard,"Hive: Idle",56)
local _,cycle_label=card(dashboard,"Farm cycles: 0",48)
local _,timer=card(dashboard,"Session: 00:00:00",48)
-- Mobile field dropdown. The Farming page scrolls the expanded list,
-- so there is no competing nested scrolling region.
local farming_layout=farming:FindFirstChildOfClass("UIListLayout")
farming_layout.SortOrder=Enum.SortOrder.LayoutOrder
for _,child in ipairs(farming:GetChildren()) do
    if child:IsA("TextLabel") then child.LayoutOrder=-100 end
end

do
    -- Original BSS Wiki field stamp artwork, mirrored by animeghoul/Beedash.
    -- 40x40 RGBA resampled directly from 128x128 original assets.
    local stamp_resolution=40
    local stamp_data={
        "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", -- Sunflower Field
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGhoaARoaGgEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFwcXFxcXAAAAAAAAAAAAAAAAFxcXBRcXFwMAAAAAAAAAABcXFwcXFxcvFxcXExYWFg0AAAAAAAAAAAAAAAAYGBgcGBgYfxcXF6MXFxeSGBgYIAAAAAAYGBh7FxcXfRcXF7cXFxesGBgYkRcXF5UXFxcHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBgGFxcXXBcXF5EXFxfaFxcX3BcXFyMXFxeTFxcXzBcXF7QXFxfIFxcXNRYWFgMXFxesFxcX7hcXF58XFxexGBgYEgAAAAAYGBgdGRkZ2Ds7O+cvLy/OGhoa4xcXF6MXFxdzJSUl4ygoKPgyMjLXUFBQ8UdHR/gZGRn7FxcXNgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXUBcXF+IqKirpYWFhwSAgIPAXFxdKFxcX9khISMJYWFjMICAg3hcXF8MYGBgoGhoa+YODg9ampqbNMzMz2hoaGtAXFxeqGhoa3UVFRfrIyMj8zMzM7WdnZ/ofHx/2Hh4e8z8/P/zNzc38zc3N7M3NzffNzc3sISEh9BcXF3cAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXEBcXF80pKSnAqamp8cjIyOdDQ0PeFxcX2SAgIPW9vb3lzMzM/aWlpeIiIiL9IiIi+DExMf/ExMT+zMzM/76+vvh9fX3WYmJi6nl5efu+vr79zMzM/szMzP7MzMznw8PDrr6+vtXFxcXrzc3N/s3Nzf3MzMz9f39/4xsbG+UXFxdLAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyoXFxfsUFBQtMzMzO7Mzcz9ubu58XZ3dtCFhYbzzMzL/czMy//LzMr/tra1/52dnf+VlZX/zMvL/7q7uv+qrKr2qaqp6Kmpqf24uLf/ubq4/66urP99fn7+gIKA/IGCgvmam5v2lJSV/8PEw//Mzcz9dXZ2+RsbG/cXFxfNFxcXIwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcLFxcXvkRERM65ubn9zM7M/bK1sv0uMC3/LC0s/jU2Nf9gYF//gIB+/5WVk/+ZmZn/cXFx/1paXP87PD3/JScl/yEhIP8nJyf/JSUl/ycpJv8cIR7/HykZ/x4pFf8fKxn/GCQT/xgdFP9QU0//sbSy/issLPsYGBiLGBgYBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF84nJyf4U1NT/srMyv3DxsP8Oj44/0RVPP9ibF3/Tk9M/zAwLv8uLyz/KSkp/0JCQv9xdXH/iY2F/9PT0v++vr7/lpaW/0hISP8nLCb/c4Nr/01zNv9MdS7/TXQx/0twLf9HZi3/HCEY/3N2dfs6Ozv8Ghoa6hcXF8oXFxdZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdWISEhqCwsLP69u779jpGM/jdCMv9pdWT/zNHK/4KDg/81Njb/uLi4/9/f3//e3t7/2dnZ/93d3P/d3d3/3t7e/9/f3/9ubm//Iigh/4OWdv94mmP/Tnws/1B8K/9QfCr/UHwu/yQxGv93eXj9nZ2d9lZWVuVoaGi0GBgYVBgYGAMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHR0dAYxMTHStbOz+2lravwxQCj/qbWg/8fJx/8vLy7/n5+f/9/f3//g4OD/3t7e/97e3v/e3t7/3t7e/97e3v/e3t7/lpeY/yQmJP+ToY7/aZBN/1B/K/9Qfyr/UX8q/1F/Lv8lNhv/amtq/s7MzPvNzc3tgICA1hkZGfMXFxdHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXBRcXF54XFxevRERE87q6uv14e3nuR1BF/7zBuf9ucG7/Njg2/9XX1v/e39//4ODg/9/f3//f39//39/f/97e3v/e3t7/3t7e/6Gio/8ZGhr/fIp2/2eQRv9Rgyr/UYMq/1KDKv9Sgi3/IzIY/3J1dP3Mzcz1zc3N/J+fn/0aGhr0FxcXQgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFzoXFxf6ZWVl0LS0tOzMzM3+bG9s1U9XSf9xc2//HBwa/3h6eP/d397/3uDg/+Dg4P/f39//4ODg/+Dg4P/e3t7/3t7e/97e3v+5urn/GBsY/1JrP/9VhC3/U4cp/1KHKv9Thin/UoYt/yc6G/9kZWT9y8zL+83NzfWjo6P7HR0d5RgYGBwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhQICAg18zMzOrMzMz+zMzM8VpeXfNaY1X/XmBc/y4uLP+0tbP/3uDg/97g4P/f39//3t7e/9/f3//g4OD/3t7e/97e3v/d3d3/jI2M/yElHP9dgET/VIgs/1WJKf9TiSr/U4kp/1OJLf8mOxv/UlNR/c3NzNO2trb4SkpK+xgYGNsAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGRkZQR4eHvaioqL8zMzM/cvMzP9kcF76cIlj/1dbU/91dXb/3N7c/+Dg4P/g4OD/39/f/97e3v/f39//4ODg/9/f3//d4Nz/2dzY/4KCgf8YHxL/U4Iw/1SNK/9UjSv/VIwq/1WMKP9Xiyz/KUAa/IqKiOvAwL/+MzMz+xcXF9AXFxdmAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFjIcHBzfISEh/YqKivTLzMz+X2Vc/ktbRv96fnb/T1BR/9zd3P/f39//39/f/9/f3//f39//4ODg/+Dg4P/e3t7/3uHe/97h3v9dXV3/GicT/1WILf9Wjyr/VY8q/1WPKf9Wjyj/V44r/y9HHP9PUE37urm6/TAwMP0hISG2FxcXZgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWVlZEBoaGp9QUFD2y87N/WtxbP00QS//kpyK/zM0Mv+nqan/3N3d/9/e3//f39//3+Df/9/g3v/e4N7/3+Hf/93g3f+oqaf/JCYh/zdXH/9Ykin/WJEs/017Lf9HcCv/V4Y0/1OAMf8vRx3/RERC/c3Mzf2ZmZn6MTEx/xcXF8oAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxd6LS0t/sbGxvxeYlz2LT0k/42mf/9lamL/MTEy/4yOjP/P1sz/0dbO/97i3P/N1cv/1NvU/9/g3f+oqqb/LS4s/ys7Hv9WkC7/WJQq/zpcIP8ZIxT/JSsh/x4mGv8cIxj/HiYZ/zA0Mf3LzMv9zMzM+nR0dPwZGRmxAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyAXFxdsFxcXo0pKSv7NzM78b3pr+ThSKv+uwKP/iY2G/yQlI/9ZW1r/goOA/1VYVv+go6D/rrKu/5GVlP8/QUD/IyYi/yg2Hv9Rgyn/WJoo/1aKLf8WHhH/Gxsb/0ZHRP9fYVn/dHhv/xobG/9NTEz+y8zM/szMzPdmZmbxFxcX1AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxeuHR0d5zU1NfCPj4/8zszN/GhtY/1UYE//lZiV/x0gHv+dnp7/oKCg/01NTf8bGxv/Hx8d/x4gIP8XHhj/GR0a/zpKLv9pmEX/W5sp/1ubLP8yUxv/LC8r/25wbf/BxMD/29/b/9fe2f9PUVD/dHNz/8zMzPlhYWH4Ghoa+hcXF8YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGBgYqEJCQtbIyMj6zMzM+svNy/KAinj5U1xN/ywvLf9hY2L/3t/f/9/f3//FxcX/IiIi/z8/Pv8XHBf/GVQo/xY3H/8nQBj/XJss/1yfJ/9enS3/NlMk/3N3c//d4N3/2+DZ/9vh3P/c393/ODg4/2RkZP+8vLzuISEh8hcXF8MXFxc6AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6Q5OTnstra2/c3NzfzLzcr7UlZP/iosKv8nKSj/m5+b/97g3v/f4N//3uDf/21vbv9eYF3/KzIr/xZbJ/8UXyz/FSgP/1+dMv9doyb/YZ8v/x0tD/9eY13/0tjP/665o//Ezb7/ub63/zk4Nv9sbG3+ycvK/Xh4ePQaGhr7FxcXtQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhnGhoa4iMjI/+GhobvyszK5kpNSf8nKib/Li8u/8DFwP/e4t7/3uHe/97g3/+LjYz/QkZC/yotKv8SPR//Fmsu/xUlD/9bli//XqUn/16mJ/84WRv/GRwW/zQ2Mf8fIhv/MzQy/y8xL/8vLzD/cnJz/szNzfzNzc36RkZG8BcXF6MAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAG5ubhc/Pz/TSkpK9sjKyPE6PTn+IiQg/yorK//O08z/3eHd/97h3v/e4N//amxr/zY6Nf88PTj/FDAa/yBkMP8WIRj/SX0k/2CpKP9gqSb/YqQt/y1MHP8UGRb/FSYc/xQbF/8uPiL/JSwb/25tbvvOzMz9zc3N+TAwMPoXFxeTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgYGAVeXl43JiYm2kdHR/7Fx8XtUFlL+UdORf8nKCX/c3xu/9TV0v/U1NL/vr+8/yoqK/9iZ2D/TFVF/xQyHv8Xay//FCIU/0BuHv9gqyb/X60m/2GsJ/9FcSH/EyQW/yBmNP8XLBz/M0wg/yk/Gv9iZGLrwL++911dXfocHBzzFxcXlQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxenIiIi8zY2Nv+urq7yxcrE50JOPP8qMyr/XGZY/yImI/8fHx7/GhoY/xscGf8uNCj/nK+Q/zpJLf8VNh//Fn01/xQhFf89aiD/Yq8n/2GvJf9jryb/RHMd/xMiFv8iVi//EiAW/0BuKv8wTxz/ZGdi63d4dt4YGBjoFxcXXhcXFzIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGBgYyj09Pd3Hx8fpzc3N/czNzOtfY13/Kjwd/4OxZf97lW7/MDst/x0jHP8ZLhz/Z4xT/4W4Yv8nPxv/FDgd/xuKNv8TIxb/PGQg/2SyKP9jsib/ZLIm/1uSK/8RIA7/ID4l/xMeFf89dCn/HC0U/29vcOptbGzsFxgXyBYYFxgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6A4ODjyoqKi8MbGxv3MzM7/ZGZi/ytEF/9rsjT/eLlH/z9lLP8XJBj/H0kk/0yCKf9psDH/LEcY/xgyGf83jTz/Fy0Z/yxKFf9mtCj/Y7Ul/2S0Jf9kqzL/HC8P/xcfGP8VHhf/OmQg/xsqEf9sa2v7goOD7xsdHPsWGRiuAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhFGxsb5BoaGv1nZ2f/ysrJ/21ubf8rRhX/abYp/2i3Kf88aR7/Fh0Y/xYgGP89aSL/Z7Yp/zNdG/8UHhb/GDEf/xUhE/9IfCf/Z7gl/2a4Jf9nuCX/Zrgn/1eWKf8zWhz/N2Ye/2WoNf8tRR3/X19c98nLyrxFR0asFhgXyQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA9PT2HMTEx/7y9vP1rcGz/N1ch/2WoMv9mqjH/RnEm/xghF/8WHRb/OFoj/2WpMf9gmTX/IDEa/x0iF/9CYSz/XZgw/0+IJP9PiyL/X54s/06DKP9DeB//XJA2/1N9Nv8xSyD/HCEZ/4CCf/3Mzc39aGho8RcXF7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcSQEBA0WRkZP/DwsL/io2H4yInHP4VIw//FyUQ/R8rF/wWGRX+GBka/xcgFP8jMBr+HS0R/C44JvUxNy7/MT8m/xwmFP8rMCr+KjQn/ik4JP8nLCn/NTkz/ygqJf8zMzL/TU9Q/pCSkPzGycb9y8zL/4uLi/sYGBjrFhYWAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZGRkRFxcXvycnJ/+Wlpb/zMzN/szMzNSxsrH3q6us/aGhofytrq73mZyb/Juam/2gn6D4rq6u7ZGTkdu5urnuyMnK/ru6uv+srKv8srKy/KmqqPq+wL3+wMDB/cbExP24t7b9ycnJ/a2urv2anJvzwMLA/szMzP6YmJj8GBgY+hcXFyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHBwcBBkZGeGAgID9zc3N+MzMzPvMzMz6ycnJ8X9/f/1zc3P/zc3N/c3Nzf3Nzc39y8vL/VdXV/41NTX4qqqq2szMzP/MzMz/qKio/zw8PP0nJyf+oqKi/sbGxv3Nzc39zc3N/X5+fv0eHh7+GRkZ+jIyMvyGhob2NjY2/RcXF9sXFxcRAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAbGxubPz8/+qOjo9iTk5PrsbGx0WhoaN8YGBj5KSkp/qenp/3Nzc39zc3N/bm5ufokJCTpGxsbokpKSuo4ODj+KCgo/iMjI/0YGBjGGBgY7CUlJfh8fHz9kJCQ/mJiYvogICD6FxcXgxYWFjUZGRmeGxsb/RcXF+cXFxcnAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAExMTAxcXF8wXFxfvFxcX8RcXF/kXFxf5FxcXhxsbG9pPT0/9d3d3/EZGRv0iIiLzGBgYyhcXF6QXFxfzFxcXshcXF4UXFxdjFxcXFxcXF58XFxf7Ghoa+xoaGugZGRm5FxcX1BcXFxwAAAAAFxcXBBcXF5oXFxdaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcJGBgYEBcXFxYXFxc7FxcXcxcXFxEXFxdtFxcX3xcXF8UXFxeoFxcXURYWFgwXFxcFFxcXJRcXFwEAAAAAAAAAAAAAAAAXFxcMFxcXThcXFz8XFxcYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFhgXFxcCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==", -- Dandelion Field
        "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", -- Mushroom Field
        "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", -- Blue Flower Field
        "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", -- Clover Field
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGhoaARoaGgEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFwcXFxcXAAAAAAAAAAAAAAAAFxcXBRcXFwMAAAAAAAAAABcXFwcXFxcvFxcXExYWFg0AAAAAAAAAAAAAAAAYGBgcGBgYfxcXF6MXFxeSGBgYIAAAAAAYGBh7FxcXfRcXF7cXFxesGBgYkRcXF5UXFxcHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBgGFxcXXBcXF5EXFxfaFxcX3BcXFyMXFxeTFxcXzBcXF7QXFxfIFxcXNRYWFgMXFxesFxcX7hcXF58XFxexGBgYEgAAAAAYGBgdGRkZ2Ds7O+cvLy/OGhoa4xcXF6MXFxdzJSUl4ygoKPgyMjLXUFBQ8UdHR/gZGRn7FxcXNgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXUBcXF+IqKirpYWFhwSAgIPAXFxdKGBgY9klJScJYWFjMICAg3hcXF8MYGBgoGhoa+YKCgtalpaXNMzMz2hoaGtAXFxeqGRkZ3UVFRfrIyMj8zMzM7WdnZ/ofHx/2Hh4e8z8/P/zNzc38zc3N7M3NzffNzc3sISEh9BcXF3cAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXEBcXF80pKSnAqamp8cjIyOdDQ0PeFxcX2SAgIPW9vb3lzMzM/aSkpOIiIiL9IiIi+DExMf/Dw8P+zMzM/729vfh9fX3WYmJi6nh4ePu9vb39zMzM/szMzP7MzMznw8PDrr6+vtXExMTrzc3N/s3Nzf3MzMz9f39/4xsbG+UXFxdLAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyoXFxfsUFBQtMzMzO7Mzcz9ubu58XZ3dtCFhYbzzMzL/czMy//MzMz/tra2/5ydnP+WlpX/zM3L/7q8uv+qq6r2qamp6Kqoqf23t7j/urm6/66trP9+fXz+gYGA/IGCgvmampr2lZSV/8PEw//Mzcz9dXZ2+RsbG/cXFxfNFxcXIwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcLFxcXvkRERM65ubn9zM7M/bK1sv0uMC3/LS4r/jU2Mf9aXVf/e357/5OWlf+ZmZb/cXFw/1pdWv88Pzz/HiIe/x0gHv8oJyf/JCYm/yUlJv8dHhn/ISYa/x4nF/8eKRn/GCMT/xYcE/9QU07/sbSz/issLPsYGBiLGBgYBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF84nJyf4U1NT/srMyv3CxsP8Oj84/zZLJv8zSyP/JTkZ/x8tGP8rOh//HSUV/yItG/8oMyP/GBsY/xkdGP8iLxv/YHBW/0lSR/8WHRn/Hycb/yk3Hf9LcDL/THUw/0lwLv9GaC3/GyEX/3N2dfs6Ozv8Ghoa6hcXF8oXFxdZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdWISEhqCwsLP68vbz9jZGN/jhBM/8zUCH/T3st/057Lf9QeS//UHou/5Gqff9pflf/GiEX/xskF/8bJhn/T2I//3mDcf95fXf/YGla/0dXPP8ZIxf/JDYY/0JlJv9Sey3/UXww/yUzGv95eHj9nJ2d9lZWVuVoaGi0GBgYVBgYGAMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHR0dAYxMTHStLS0+2tqZfwrPR3/UHww/1F+LP9Qfiz/UH4r/1V+M/+suKX/LDAq/xYYFv8/TjD/HCIW/5qel/+BgoH/g4KB/4KEf/9/hHv/WmdT/x4pGf8dKxb/Rmoq/1F/Lv8lNhn/a2pq/s3MzPvNzc3tfn5+1hkZGfMXFxdHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXBRcXF54XFxevRERE87u6u/17enjuKD0d/1aDMf9QgSn/UIIp/1qFOf+ku5H/anBp/xcZFv83PDn/c4Rr/xgeFv+nqKX/oqOh/4ODgv+Dg4L/goOB/36EfP9fclf/IDAX/zZRIP9TgS//IjMW/3R0c/3Mzc31zc3N/KCgoP0aGhr0FxcXQgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFzoXFxf6ZWVl0LS0tOzMzMz+bnBs1S1EHP9Ugy3/U4Yu/3ebW/+/zbP/u7+3/xkcGP8YGxj/aW1p/4COeP8iLxn/g5Z1/8HDu/+ho5//g4aD/4GDgP+DgoD/e4V0/0FbK/8cKxD/UXwx/yU6GP9kZWP9zc3N+83NzfWkpKT7HR0d5RcXFxwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhQICAg18zMzOrMzMz+zMzN8VtcWvMyTBv/XIo3/5exg//f59n/ytbC/1xkVP8XGhX/MDQu/9re2f9uf2b/JTAb/yIvG/8yPCv/HSAc/yktJ/98gXn/h4iG/5ugmP9if07/HCYV/z5gJf8oPBv/UVJQ/czMzNO1tbX4SkpK+xgYGNsAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGRkZQR4eHvaioqL8zMzM/czMzP9mcF/6UnI5/77Tsv/P2MX/scmb/09sOP8YHhT/JC4Z/4eYev/j7OD/TWVB/xcdEP8YIBb/IjQW/zVGK/91hG3/prqY/9LVzv+wta3/bYZU/yQuHP8nORv/Kz0f/ImJieu/v7/+MjIy+xgYGNAXFxdmAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFjIcHBzfISEh/YqKifTMzMv+XWNb/ktSQ//U29D/jaV4/zZRIv8eJxf/FxkV/zNGKP/R4Mv/1uLM/2eOSv9Icif/SGgx/2qOTP+1x6X/5u3j/+Po3/+/xb//pKaj/3yFd/9HUEP/GB0U/yU1Hf9PT0/7uLi3/TAwMP0hISG2FxcXZgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWVlZEBoaGp9QUFD2zM7M/m5ubv4bHRv/Nz8z/yItFv8ZIxb/JCwi/xwiF/+eq5r/4+rh/93m1v/D2Lj/l7aA/8jawf/k69//3uHb/7C4rf9IVT//YGla/83Py/+DhoH/ZXxZ/xkjE/8aJRr/REVD/cvMzP2YmJj6MTEx/xcXF8oAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxd6LS0t/sbIxv1fYV7/Ky4r/4eJg/+bn5b/yMrE/5WYkv8vMy3/6Ozp/8XPwf9kc1//mqCb/+br4v/q7en/1NrS/zI9Lv8XHhb/Fh4V/0BFPP/V1tL/nZ+Y/2mJUP8fLhT/ISkd/zIzMP3Kzcv9zMzM+nR0dPwZGRmxAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyAXFxdsFxcXo0pKSv7Mzcv8bW9s/RkdGP8xOyr/t8mo/8bYuv94fHP/SlBL/6mvpf+LkIr/RkxG/xkcHP96gXn/4ujd/8vSyf8aIxj/JjMe/x4sGf84SDD/n6mY/6qwpv9/jXT/Iywb/xsgF/9PTkvmy83M/s3NzfdlZWXxFxcX1AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxeuHR0d5zU1NfCQkJD8zc3M/G9xb/4yPiv/GSQU/zNPHP+ApGP/Y2lf/z5GQf9WZFD/f396/3Bza/8aHBr/GiYX/4SpaP/h5tr/YWxb/yI5E/9OdjH/l7l//7zJs/+6wLX/2NrV/ygrJf8cHxv/dXRz+8zMy/lgYGD4Ghoa+hcXF8YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGBgYqEJCQtbIyMj6zc3N+szMy/KYnZH5TF8+/0x3Lv8YJg//cHtr/52gnP8dHBr/FxwX/0JFQP86Pjj/FxoV/xohF/9NbDb/3OjU/8HTtv+Wt3//z9/A/8rNxv/N0cv/2uDX/8XOv/85QTb/HB4c/2ViY/67u7ruISEh8hgYGMMXFxc6AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6Q5OTnstra2/c3NzfzNzMr7VVZS/ic4G/9hnTH/K0cb/zg/Nv/EysT/JCcj/xogFv8dKhf/GyQW/xcbF/8rOSL/K0Ad/8PNv//p7un/5e7i/6q3pv8jKCH/MDct/zE5MP8jLSD/OEU2/zM2NP9ubG38ysrK/Xh4ePQaGhr7FxcXtQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhnGhoa4iMjI/+GhobvzMvN5kxNTP8rPCD/YKEw/ztYJP8/RD7/5enj/62xq/+HjIb/vsy0/6a/kv9hdVX/Gx4V/4OJf//k6eL/2+jT/3yqYP8sRSH/FR8V/xceEf8ZHBr/HCUV/zJNHf8xOC3/c3Nz/s7OzfzNzc36RUVF8BcXF6MAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAG5ubhc/Pz/TSkpK9snIyvE9Pz3+Lz8m/0hxKf8fLxP/fYN9/8jXxf+ZpZH/cnVz/7m9u//d39v/jpKR/4aHhv/r7ur/1efL/3KVWf8kQRP/JEIT/0l7Jv+Gqmf/vM+x/1qNL/9jpC3/JjIa/2xtbvvNzcz9zc3N+TAwMPoXFxeTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgYGAVeXl43JiYm2khISP7Hx8btXGBW+TI3Lf8nNh7/ZG1g/97k4P/g69z/Pk06/xodGv8gIyD/UlNP/9rd2//n6ef/3+fc/6HHif88WCn/HzQU/2GkMf9hqyj/utWn/8fdtv9mqi//Y6sq/ylBGf9gY2PrwMHA915eXvodHR3zFxcXlQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxenIiIi8zY2Nv+urq7yx8nF50BEP/8bGxr/got//+Ln3//X29T/z9LM/7jCuP9DSkH/HSYY/y40L/+9zbb/2+rU/9rk1f/g59z/lZuS/xssFv9VjSv/aqU8/9PkyP+my4X/ZK8o/2SuKf8wTxv/Y2dl63d3d94XFxfoFxcXXhcXFzIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGBgYyj09Pd3Hx8fpzc3N/czMzO5fYl//REhE/83Qzf9ydXH/JScj/yEmHv8/RD//anVi/1xsUf+DkXj/fbJX/1h8O/86UCv/O0M2/3p+ev9ze3P/LUge/3KYW//e6tT/frlO/2S0Jv9msSz/Hi0T/25ub+psbWzsGBgYyBkZGRgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6A4ODjyoqKi8MbGxv3Mzcv/ZGdk/zQ2M/8oLCf/HykZ/0NqJ/9RiCf/Sncm/xsmD/9veGz/1efJ/16LPv8WIRD/HTcT/zRWH/8eLhb/UFRQ/6m0ov+61Kj/z+S9/2q0Lv9ltSb/Z7Is/x0sD/9sa2v7g4SC7x0dHfsXFxeuAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhFGxsb5BoaGv1nZ2f/ycrJ/25xbf8dJBr/SVs//6y8oP+YyG//abQr/2e4Kf9IeST/Hywb/7vCuv+CnXH/IDQV/2evNf9ntiv/VYwt/x8mGP8lJSP/tbe0/8jbuf9zuTv/aLco/2u1MP8sRBv/Xl9f98rKyrxGRkasFxcXyQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA+Pj6HMjIy/729vf5tcW3/OlYl/4KuX/+4zKr/y9bG/6LKhv9qrjn/aKQ6/x4yF/95fHn/hJZ3/xglEP9Vii//a6Y//46jef+QlYr/JjEi/zU5Nf+OlI7/iKR3/1R9Nf8xTCL/GiAZ/3+Cgf3Lzcz9aGho8RgYGLwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcSQEBA0WRkZP/BwsL/io2I4yImH/4WIg7/GSQT/TQ1N/wrKyr/JjAg/xklEP8mKR7/HiAe/0lKR/4wMjH/MDMo/yIoHP8xLy7+MDMr/iw1Kf8pKSn/Ojo6/yopKP8zMzT/T1BP/o+RkPzGyMf9y83M/4uLi/sZGRnrFhYWAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZGRkRFxcXvyYmJv+Wlpb/y83M/svMzNSysrP3q6ys/aChoPysra33nJub/Jyam/2goKD4rq6u7pGSkt67vbzzycrK/7u7u/+sq6r8s7Ox/Kyrqvq/wL7+wMDB/cXFxv24uLn9ycnK/a6urf2bm5vzwcLB/svMzP6ZmZn8GBgY+hcXFyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHBwcBBkZGeGAgID9zc3N+MzMzPvMzMz6ycnJ8X9/f/1zc3P/zMzM/c3Nzf3MzMz9zMzM/VdXV/42Njb4qqqq2szMzP/MzMz/qKio/zs7O/0nJyf+oaGh/sbGxv3Nzc39zc3N/X9/f/0dHR3+GBgY+jMzM/yFhYX2Nzc3/RcXF9sXFxcRAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAbGxubQEBA+qOjo9iUlJTrsrKy0WdnZ98XFxf5KCgo/qenp/3Nzc39zc3N/bq6uvolJSXpGhoaokpKSuo4ODj+KCgo/iIiIv0YGBjGGBgY7CUlJfh8fHz9j4+P/mNjY/ohISH6FxcXgxcXFzUZGRmeGxsb/RgYGOcYGBgnAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAExMTAxcXF8wXFxfvFxcX8RcXF/kXFxf5FxcXhxoaGtpPT0/9dnZ2/EZGRv0jIyPzFxcXyhcXF6QXFxfzFxcXshcXF4UXFxdjFxcXFxcXF58XFxf7Ghoa+xoaGugZGRm5FxcX1BcXFxwAAAAAFxcXBBcXF5oXFxdaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcJGBgYEBcXFxYXFxc7FxcXcxcXFxEXFxdtFxcX3xYWFsUYGBioFxcXURcXFwwXFxcFFxcXJRgYGAEAAAAAAAAAAAAAAAAXFxcMFxcXThcXFz8XFxcYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFxgYGBgCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==", -- Spider Field
        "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", -- Bamboo Field
        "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", -- Strawberry Field
        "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", -- Pineapple Patch
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGxsbARsbGwEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFwcXFxcXAAAAAAAAAAAAAAAAFxcXBRcXFwMAAAAAAAAAABcXFwcXFxcvFxcXExYWFg0AAAAAAAAAAAAAAAAYGBgcGBgYfxcXF6MXFxeSGBgYIAAAAAAYGBh7GBgYfRgYGLcXFxesGBgYkRgYGJUXFxcHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBgGFxcXXBcXF5EXFxfaFxcX3BcXFyMXFxeTFxcXzBcXF7QXFxfIFxcXNRYWFgMXFxesFxcX7hcXF58XFxexGBgYEgAAAAAYGBgdGRkZ2Ds7O+cvLy/OGhoa4xcXF6MXFxdzJSUl4ygoKPgxMTHXUFBQ8UZGRvgZGRn7FxcXNgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXUBcXF+IqKirpYWFhwSAgIPAYGBhKFxcX9khISMJYWFjMICAg3hcXF8MYGBgoGhoa+YODg9ampqbNMzMz2hoaGtAXFxeqGhoa3UVFRfrIyMj8zMzM7WdnZ/ofHx/2Hh4e8z8/P/zMzMz8zc3N7M3NzffNzc3sISEh9BcXF3cAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXEBcXF80pKSnAqqqq8cnJyedDQ0PeFhYW2SAgIPW9vb3lzMzM/aWlpeIiIiL9IiIi+DExMf/ExMT+zMzM/76+vvh9fX3WYmJi6nl5efu+vr79zMzM/szMzP7MzMznw8PDrr6+vtXFxcXrzMzM/s3Nzf3MzMz9gICA4xsbG+UXFxdLAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyoXFxfsUFBQtM3Nze7Mzcz9uru68XZ4dtCFhYTzzMzL/czMzP/MzMv/tra2/52enf+UlpX/y8zM/7q8uP+qrKr2qamp6KmoqP23t7f/uLm6/6ytrf99fXz+gYGA/IKCgfmbm5v2lJSV/8PEw//Mzsz9dXZ1+RsbG/cYGBjNFxcXIwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcLFxcXvkVERc65ubn9zM7M/bO2s/0uMS7/Ky4q/jM2Mv9aXFn/fXx8/5WVlP+YmZj/cXJx/1ldWP87QDr/HB8a/x0gHP8mKCX/JCci/yQoI/8aHhj/HikX/xwoFf8fKRb/GiIU/xYeFv9RVFH/sbSx/issK/sYGBiLGBgYBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF84oKCj4U1NT/svMy/3DxsP8OD43/zVKJv8ySyH/JDoW/x4vGP8nOB7/GicV/yEtGv8tOCP/GBwY/xofFf8iKB3/R09G/1tuTv9CYSv/QWEp/0pyLf9MdC7/TXUv/0pwLf9EZy3/HCEZ/3R3dPs6Ozr8GRkZ6hcXF8oXFxdZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdWISEhqC0tLf69vLz9j5GO/jZDMv8xUR//TXws/057Lf9Ney7/TXsu/1B6MP9Qei//N1Ii/x0hFv9iWiz/blcq/yAjFf8vRSD/Unst/098Kv9MfCz/THws/018LP9OfS3/UHwu/yQyG/95enr9nJ2e9lZWVuVoaGi0GBkWVBgZFgMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHJycgYyMjLStLO0+2tqZvwqPhr/UHwt/09+Kv9Qfiv/T34q/09/K/9QfS3/UH0t/z5bK/8ZHBL/Ni4V/3hTJ/9INh7/HisV/013LP9PgCn/UH8r/1B/K/9Qfyv/UH8r/1J/LP8nNRn/aWpq/szNzPvNzc3tgICA1hkaF/MXGBVHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXBRcXF54XFxevRERE87q6uv16eXfuJz4Z/1OAK/9Pgir/UIIp/1GBKf9SgSr/T3kp/ztaJf8iNBr/GBwY/xkZFf9MOhj/WkId/xkeEf9FaSn/UIIs/1GCLf9Rgin/UYMq/1GDK/9SgS3/IzIZ/3N0cv3Nzc71zc3N/J+fn/0ZGxn0FxgWQgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFzoXFxf6ZmZm0LW1tezNzM3+bm9s1SxFG/9Tgy7/UoQs/1OELf9MeC3/N1Id/zZAGv8sIgj/Ny0P/yIjEf8YGRT/RTMZ/3RQI/8aHBH/Mkgh/zVRIv8zTR//SnMt/1KGLf9Thiv/U4Us/yc5G/9kZWL9zMzL+8zMzPWjo6P7HB4d5RcZGBwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhQICAg183NzerMzMz+zczM8VtdW/MxTB3/U4gq/1SDLf8vTR7/IC0R/21LD/+0aQ//3IUX/+CLGP94XiX/JS8V/1pGHP+CVib/LiMT/yQpGv8aIxT/GSAT/xonFf81Ux7/U4Uq/1KJLf8oOx3/U1JQ/cvMy9O1tbX4SkpK+xcZGNsAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGRkZQR4eHvahoaH8zMzM/cvNzf9ncV36S3Ms/1CCKv8qQBj/HyET/3BHDf/ifg7//ooD//6KA//gfw//MyAK/0A2HP+FWiL/hlgi/1hGI/8dHBX/WU4Y/4FrIP8/NRD/GR8P/zROHf9YhzD/Kz8b/IqKh+u+wL/+MjIy+xcXF9AXFxdmAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFjIdHR3fISEh/YmJifTMzMv+YGVa/jBLGv84WiT/GiER/35UFv/yiQj/94gD//2KAv/+iQP/zXMN/ysdC/8iHxP/TDge/0MxG/8zKxP/NycO/8N3Ev/0jQf/2IUU/0UzDv8ZHxL/QmMp/zBFHf9PT0/7t7i6/TAwMP0hISG2FxcXZgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWVlZEBsbG59QUFD2zc7K/WtwaP0mOBv/Jjca/zkrDf/dgxL/+IsG/6dYB//yhgr//okC//yLBv+jYBT/PTES/yMiEv8nIRH/SCwN/6NbC//4jAX/8IoG//qLBf++cRD/OTIT/yUzGf8sQx3/Q0VE/cvMzf2YmJj6MDAw/xcXF8oAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxd6Li4u/sjFx/xfYVv2JTEc/ykqGf9zTxP/+YsH/9d6Df9QMAv/vGkS//yHAf//igD//IsE/8WLF//Lgxj/0n0N/++JDv/4jAn/9IkE//GJDf+wXwj/54cO/5tiEv8fHxP/LkIn/zE0Mf3LzMv9zMzM+nR0dPwZGRmxAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyAXFxdsFxcXo0pKSv7Mzs78bnlo+S5AHf9CMxP/wXgV//uMB/+hWxL/Lh0L/71nDv/+iwD//4oB//2LAf/7iwP/+YwE//uLBP/9igL//okB//6JBf/lhBb/OB0D/7NsEf/pjBb/NCYO/xghFP9NTkzmzM3N/s3NzfdmZmbxFxcX1AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxeuHR0d5zQ0NPCQkJD8y83N/GRsY/0eJhX/STIR//GOD//8iwT/i1IS/zcjC//zhwz//4oB//+KAv//igL//YsD/+KJEf+gVgr/338P//+KAv/9igP/8okO/0gtCv9nOw//7Y0Y/0YqDP8YGhn/c3Rz+8vMzPlhYWH4Gxsb+hcXF8YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXqEJCQtbIyMj6zMzM+srOyvJ4h3L5GSET/0kyCv/0jAz//YsG/4VNFP9qOwr/+4sH//+JBP//igP//4oC//+KAv/mhRb/LxoI/41OCv/+iQT//ooD//yKBP+JUhH/TTAP/+eJEv9uRxb/Gx0c/2JlZP66u7vuISEh8hgYGMMXFxc6AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6Q6Ojrst7e3/c3NzfzMzcz7UVRQ/hcbFv9YQBb/844O//uMBf92RxP/pV8Q//+KAv//igP//4oC//+KAv/9iwP/5ooQ/0YpBP+rZRP//ooE//2LA//9iQT/kFQU/y8hCf/bghT/gF4t/zY3NP9rbWv8ycnJ/Xd3d/QaGhr7FxcXtQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhnGxsb4iIiIv+EhITvzM3L5khLSP8XGhb/NSkM/+qQGf/8iwX/g0wQ/6hfDv//igP//4oC//6KAv/+iwL//ooC//SKDP9VNBD/ajwM//iMCv//igH//okE/65mDf8qHg3/u4Ah/zkyEv8xMi//c3Nx/s3NzPzMzMz6RUVF8BcXF6MAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAG9vbxc/Pz/TSkpK9snKyfE4Ozf+GR4Y/yYqFv++dxP/+YwH/5VWDv+TVQ7//YoE//+KAv//igL//osC//6KAv/thxH/PyQJ/4ZOE//7iwf//YsC//6KA//cegj/dUAE/558Hv8kMRP/HyEc/21ua/vNzcz9zc3N+TAwMPoXFxeTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgYGAVcXFw3Jycn2khISP7Fx8XtTllI+Sc3Gf8WIBH/UkMQ/9yOE/+waRD/gUoN//uLB///igH//osC//6LAv//igL/0XgQ/y0dCf+gXRH//4oD//2LAv/9igP//YoF//eNDP9tTw//GyAT/yIuHP9gY2Drvr/B91xdXfodHR3zFxcXlQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxenIiIi8zc3N/+vr6/yxsnD50JPPf8eLxf/Mk8f/xwmEP96cyL/s5Mh/6FnG//mgw7//YoG//6LAf/+iwL//ooD/8VxEf9DKg3/wnIW//+JBP/+iwH//YsC//yKBv/XhRj/LSUR/yxBGP8vSxz/ZGdh63d4eN4XFxfoFxcXXhcXFzIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXyj09Pd3Gxsbpzc3N/c3MzetfZGD/Jj0Z/12cLf8pQBj/HSgV/zdDFf9APRL/NiQJ/8VxEv/6iwT//ooC//+KAv/ZfAv/XTsO/8F5Hf/5jAj//IsE//iNAv/dihP/XUIP/xorD/9XiS//Hi0Q/29ubupvbG3sGBgYyBkZGRgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6A3Nzfyo6Oj8MbGxv3Oys3/ZGdj/ylFGP9lsyn/VJEi/yxGF/8cKxP/GCUO/xsiE/80Jwz/kWEV/713Ef/NfRH/o2oV/zAhD/8zKw7/kmwZ/7uKHP+fdBj/Qj8R/xcjDv9EdiD/aLIw/xssDv9sa2r7hYSE7x0dHfsXFxeuAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdFGxsb5BoaGv1oaGj/zMnK/21ubP8pRhb/aLUr/2W4Jv9osyr/ZKow/1qfLf9HdyL/IzsU/xwmE/8dIBD/IiEN/yEmFf8aIxT/GSYR/xslEv8bKQ7/HCsR/zdYHf89ax//aLEw/2q2L/8rRh3/XWBe98vLyrxGRkasFxcXyQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA9PT2HMTEx/729u/1tbmn/Nlch/2WnMv9lqTD/YaYq/2atMf9nrzL/Zq01/1qSL/9HbCv/KTwd/ztZJv9Gayz/UHsv/1B6MP8pSBr/NlYm/yxGH/9HcCf/XI82/1N8Nv8xSiH/GyEZ/4CDgP3MzMv9aGho8RgYGLwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcSQEBA0WRkZP/BwsL/iY6K4x8oHP4WIg//GCQQ/SEwFvwXKA/+GSoP/hUlD/8kMhr+Hi4R/C45JvUwNy3/Lz8p/xwkFf8rLyn+KzQl/iw2Jv8pKir/Njkz/ygqJv8zNTL/TlBN/o+Sj/zGycb9y8zL/4uLi/sZGRnrFhYWAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZGRkRFxcXvyYmJv+Wlpb/zM3M/svMzNSxsrH3q6qs/aGfofytrK33nJub/Juamv2fn6D4rq6v7ZOTk9u5u7ruysnJ/ru7vf+srKr8srOy/Kuqqvq+vr7+wr/C/cbFxf24ubn9x8rK/aytrP2anJrzwcLA/svMy/6ZmZn8GBgY+hcXFyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHBwcBBkZGeGAgID9zMzM+MzMzPvMzMz6ycnJ8X9/f/1zc3P/zc3N/c3Nzf3Nzc39y8vL/VZWVv42Njb4qqqq2szMzP/MzMz/qKio/zw8PP0oKCj+oaGh/sbGxv3Nzc39zc3N/X5+fv0dHR3+GBgY+jMzM/yFhYX2NjY2/RcXF9sXFxcRAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAbGxubPz8/+qOjo9iTk5PrsbGx0WhoaN8YGBj5KCgo/qampv3Nzc39zc3N/bq6uvokJCTpGxsboklJSeo4ODj+Jycn/iIiIv0YGBjGFxcX7CYmJvh9fX39kZGR/mNjY/ohISH6FxcXgxcXFzUYGBieGxsb/RcXF+cXFxcnAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAExMTAxcXF8wXFxfvFxcX8RcXF/kXFxf5FhgXhxocG9pPUFD9d3d3/EZGRv0jIyPzFxcXyhcXF6QXFxfzFxcXshcXF4UXFxdjFxcXFxcXF58XFxf7GBsX+xkcGOgZGhm5FxcX1BcXFxwAAAAAFxcXBBcXF5oXFxdaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcJGBgYEBcXFxYXFxc7FxcXcxYYFxEWGBdtFxgX3xcXF8UXFxeoGBgYURcXFwwXFxcFFxcXJRgYGAEAAAAAAAAAAAAAAAAXFxcMFxcXThYYFT8VFxQYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYXFxgYGBgCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==", -- Pumpkin Patch
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGhoaARoaGgEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFwcXFxcXAAAAAAAAAAAAAAAAFxcXBRcXFwMAAAAAAAAAABcXFwcXFxcvFxcXExYWFg0AAAAAAAAAAAAAAAAXFxccFxcXfxcXF6MXFxeSGBgYIAAAAAAYGBh7FxcXfRgYGLcXFxesGBgYkRcXF5UXFxcHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBgGFxcXXBcXF5EXFxfaFxcX3BcXFyMXFxeTFxcXzBcXF7QXFxfIFxcXNRYWFgMXFxesFxcX7hcXF58XFxexGBgYEgAAAAAZGRkdGRkZ2Ds7O+cvLy/OGhoa4xcXF6MXFxdzJSUl4ygoKPgxMTHXT09P8UZGRvgYGBj7FxcXNgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXUBcXF+IqKirpYWFhwSAgIPAXFxdKGBgY9klJScJYWFjMICAg3hcXF8MYGBgoGhoa+YKCgtalpaXNMzMz2hoaGtAXFxeqGBgY3URERPrHx8f8zMzM7WdnZ/ofHx/2Hh4e8z8/P/zNzc38zc3N7M3NzffNzc3sICAg9BcXF3cAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXEBcXF80pKSnAqamp8cjIyOdDQ0PeFxcX2SAgIPW9vb3lzMzM/aSkpOIiIiL9IiIi+DExMf/Dw8P+zMzM/729vfh9fX3WYmJi6nh4ePu9vb39zMzM/szMzP7MzMznw8PDrr6+vtXExMTrzc3N/s3Nzf3MzMz9f39/4xsbG+UXFxdLAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyoXFxfsUFBQtMzMzO7Mzcz9ubu58XZ3dtCFhYbzzMzL/czMy//MzMv/tra2/5ydnP+Wlpf/zMzN/7u7uv+rrKr2qKmo6Kepp/22t7b/urq5/62trP9/fn3+goGA/IKCgfmam5r2lZWV/8PEw//Mzc39dXZ2+RsbG/cXFxfNFxcXIwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcLFxcXvkRERM65ubn9zM7M/bK1sv0uMC3/LS4s/jU2M/9bXVf/e319/5SWlv+XmZr/b3Jx/1tcXP86Ozj/HyUY/xwiHf8kKSX/Iyci/yYoI/8cHhj/HygZ/x4oFf8eKRj/GSIU/xccFP9QU0//sbSy/issLfsXFxeLGBgYBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF84nJyf4U1NT/svLyv3DxsP8OT84/zdLJv80SyP/JTga/x4tGP8pOB7/GyYV/xwjGP8dIhr/GyEW/yItGf8qNiD/T1lM/1tvUP9CYSz/QWIq/0pxLf9MdS3/THQx/0pvL/9HZi//GyEY/3N2dfs6Ozv8Ghoa6hcXF8oXFxdZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdWISEhqCwsLP69vLz9jpCN/jdCMv8yUR//TXws/056Lf9Oei//UXov/z1aJv8hKhb/JTcQ/z9iGv83ZAr/VYUY/yM3DP8YIhT/Mkoi/1B4Lv9Peiz/Tnsq/0x8Kv9NfCv/T3wu/yQzG/94eXn9nZ6c9lZWVuVnZ2e0GBgYVBgYGAMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHR0dAYxMTHStLS0+2pqZfwrPRv/UX0u/1B/Kv9Rfiv/T34s/0pxLv8dKBT/LEUL/3/HHf+B1hP/iOIK/4bkB/+BzxX/P2MU/xYdEf8uPyD/KD0Y/0VsIv9QgCv/UIAs/1F/Lv8kNhr/ampp/s7My/vNzc3tfn5+1hkZGfMXFxdHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXBRcXF54XFxevRERE87q7u/16enfuKD4a/052LP9Icyj/T4Ev/1F9MP8jOBj/Iz0N/3vHFP+E5QT/g+UE/4fjBv+H4wb/hOIF/2yqF/8UHQ7/GycU/zNRIP9RfCr/UIMq/1GCKv9SgS3/IzIX/3N0c/3Nzsz1zc3N/KCgoP0aGhr0FxcXQgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFzoXFxf6ZWVl0LS0tOzNzMz+bnBs1SxEHf80UR7/ITEW/z9iKv8xSSH/HioU/1+bDv+G5QL/heUC/4XbEf9EcQ3/UIcK/4PfB/92vBf/GCUP/zBKHv9ThS7/U4Yq/1KGKv9Rhyr/UoYt/yg6G/9kZWT9zM3M+83NzfWkpKT7HR0d5RgYGBwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhQICAg18zMzOrMzMz+zczM8VtcW/MxTB//UYEv/yxDG/8aKRH/GiAX/yxFFf+I3g//hOYB/4XiCP9Aag3/FSMG/2OoEP+E5QH/dLsX/xYiDP88XSD/U4kp/1OKKf9Tiif/U4oo/1SIK/8oPBz/UlNR/cvMy9O1tbX4SkpK+xgYGNsAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGRkZQR4eHvaioqL8zMzM/cvNzP9mcF/6SnIr/1WLKv9Vhy3/QGMm/xohFf88XxX/h+MH/4XlAf+C3Qj/MFsF/2irEf+H5AX/h+UB/3W3Gv8VIgv/N1og/1SNKv9VjCr/VY0o/1SNKf9VjCz/KkAd/ImKh+u/v77+MjIy+xgYGNAXFxdmAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFjIcHBzfISEh/YqKivTMzMz+X2Rc/i5LGP9Vjiv/VI4q/z1fJP8XHxH/WZIR/4XkA/+F5QH/heUD/4jhDv+G5AP/h+UC/4HdB/9VixP/IC0U/1CBK/9Xjyr/Vows/1aMLv9Wjyn/Vo4r/y5HH/9PT077ubm5/TExMf0iIiK2FxcXZgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWVlZEBoaGp9QUFD2zc3O/Wtxav0kOxX/WJEr/1mQLv8pPxn/Fh4O/22uE/+E5QH/heYB/4XlAf+F5QL/heUC/4bkA/+B3Aj/SXYP/xUfD/9XiTD/V48t/zFSGv8jPhn/RG8m/1iSLf8vSx7/Q0RC/czMzP2ampr6MTEx/xcXF8oAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxd6Li4u/sbGyPxhYF/2JjsX/1qTLP9XjS//Hi4V/xgbEf82Vg//fs4T/4XlAf+F5gH/heUB/3zZCP+F5QT/ieEN/zVXDv8bLBL/Vo8v/0dyKP8bJxT/GBwV/yU2Gf9Fbyb/P2Ip/zMzMP3MzMv9zc3N+nR0dPwYGBixAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyAXFxdsFxcXo0pKSv7Kzsz8b3lo+TJRHf9alyz/WI4t/xwpE/8ZHxL/JC8T/0BvCv+F5Ab/heUC/4XlAv+F5QH/h+UC/4XbDv8mPA//JjcZ/1B9MP8hLxT/HSwN/1SBFv8vSQ3/FyIR/zBKIP9NTkrmzM3M/s3NzfdlZWXxFxcX1AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxeuHR0d5zQ0NPCQkJD8zczL/GRtX/0wUhr/W5sr/0+GKP8XIw//OFUV/16YEf9AcAb/ieIL/4XlAf+F5QH/heUB/4blAv990gr/ITQH/xofFP8YHxP/FR0R/05/EP+I4wn/Z6UZ/xgdFP8cHhn/dHRx/szMy/lhYWH4Ghoa+hcXF8YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXqEJCQtbIyMj6zc3N+szMzPJ3h3P5MVAd/12eLP9Siij/JjYb/0JnDv+I4wb/ieIG/4XlAf+F5QL/heUB/4XlAv+F5QX/g+IF/1uREv8uRQ3/Mk0S/1mSFf+G3Ar/huME/2SmDP8aHhb/HR0b/2RlY/+7vLvuISEh8hgYGMMXFxc6AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6Q6Ojrst7e3/c3NzfzMzcz7UFRR/h82E/9goCz/UoYn/xkoEf9EcxD/huUC/4XlAf+F5QH/heUB/4blA/+E3wr/fdQM/4TjBP+F5AT/h+MJ/4XgCP+F5QX/heYC/4XkBP9dlxP/NTcy/zMyM/9sbm38yMrK/Xh4ePQaGhr7FxcXtQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhnGxsb4iIiIv+GhobvyszK5khLSv8jORj/YaIu/0+CJ/8cKRD/ZaYV/4bjBP+F5QH/heUB/4TlA/9xvBX/L04N/y1UB/981Qr/heUB/4XlA/+D4wP/heUC/4XlA/+I4BH/Ol0S/xYeEv8xMy//cnR0/svNzPzNzc36RUVF8BcXF6MAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAG9vbxc/Pz/TSkpK9snKyPE3Ozj+HzYS/2GjLv8sRxX/HiUV/zhYE/94vxb/h+MI/4XlAf+H5Af/N2MK/yY9Bv9jnhT/heEH/4bkBP+H4Q3/h94Q/222GP9knxv/PGIS/xkmDf8+YyX/JzIe/2xtbvvMzMv9zc3N+S8vL/oXFxeTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgYGAVdXV03JSUl2kdHR/7GyMXtTVhI+S9QGv9jpy3/KkQX/xshEv8lNBD/FiAJ/z9sD/+I4Qv/heYB/4HcCP+I4g3/huQD/4beB/9ZkBT/Jj0Q/xkmCv8UHQ3/FyAR/xgoD/9EdCD/ZKgv/ypAGP9jZGPrvsC/911dXfodHR3zFhgXlQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxenIiIi8zY2Nv+urq7yx8rF50RNPf8dMBD/YKUv/yxKFv9Faxb/e8YV/1iOFv9BcQv/ht4K/4XlAf+F5gL/heUC/4XlAv9prBH/Fh0O/yI3Ff9QgCz/NVwb/0d4If9amCn/Ya0o/2OvKf8xTxv/Y2Zl63d4eN4XFxfoGBgYXhYYFzIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXyjw8PN3Gxsbpzc3N/c3My+tgY2D/Jj0Y/2WlMP8fOgz/RHMR/4LgCP+E5QP/hOEJ/4TmAf+E5QH/heUC/4XlA/+F5gH/ZqoS/x0vEf9Uiyf/Y7En/2KzJ/9isyb/Y7Mk/2OyJ/9lsCv/Hi0S/29ubOpsbWzsFxgXyBcZGBgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6A3Nzfyo6Oj8MfHx/3NzM3/ZGZi/ypGGf9osC3/MVEa/0ZzFf+F4wz/guID/4TjBP+F5QL/heUB/4XlAf+F5QH/huUC/1uQGf8kPBL/Yago/2a1Jv9jtiX/Y7Yk/2S2JP9ltiT/aLMr/x0uEf9rbGr7g4OC7xsdHPsVFxauAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdFGxsb5BoaGv1oaGj/ysrJ/2xubP8pRxX/aLMs/ypJFf82XBD/heIP/4TkBv+F5QH/heUB/4XmAP+F5QH/heUB/4bkBf9FchT/Iz0O/2WxKP9nuCX/Zrkl/2a5Jv9nuCX/aLcn/2q1L/8sRRv/Xl9f98zLzLxFR0asFhgXyQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA+Pj6HMjIy/729vf1rcG7/N1ci/2WmNf9HcCz/HzIQ/2qlH/+D1hn/g9Mb/4DQF/+F1xf/cbgW/2uwEf+AyyD/Pmgi/zVXHv9QiiL/X6As/02CJf9EdyD/XJAy/1N9M/8xTCL/HCIb/3+Cgf3MzMz9Z2dn8RgYGLwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcSQUFB0WRkZP/CwcL/ioyJ4yInHv4XIxD/GiIU/RgaF/wXIQ//HzIO/xcpDf8mORr/ITMN/ygxHv8xOij/MkIk/xgiFf8sLyn+KjQm/iw2Jv8oKij/NTg1/ygqJ/8zNDD/Tk9Q/pCSkfzGycj9y83M/4uLi/sZGRnrFhcUAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZGRkRFxcXvyYmJv+Wlpb/zMzN/szMzNSys7L3rKys/Z+goPytraz3m5ud/Jqamv2en5/4rK6u7pCUkt65uLfzy8nJ/7u6u/+rrK38srOz/Kirqvq9v77+wcDB/cbExf23uLf9yMnI/a2trf2bm5vzwMHB/szMzP6ZmZn8GBgY+hcXFiAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHBwcBBkZGeGAgID9zc3N+MzMzPvMzMz6ycnJ8YCAgP1zc3P/zc3N/c3Nzf3Nzc39y8vL/VZWVv42Njb4qamp2szMzP/MzMz/qKio/zw8PP0nJyf+oaGh/sbGxv3Nzc39zc3N/X5+fv0eHh7+Ghoa+jIyMvyFhYX2Nzc3/RcXF9sXFxcRAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAbGxubQEBA+qOjo9iTk5PrsbGx0WdnZ98YGBj5KCgo/qampv3Nzc39zc3N/bq6uvokJCTpGhoaoklJSeo4ODj+KCgo/iMjI/0XFxfGFxcX7CQkJPh9fX39kZGR/mNjY/ohISH6FxcXgxcXFzUZGRmeHBwc/RgYGOcYGBgnAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAExMTAxcXF8wXFxfvFxcX8RcXF/kXFxf5FhkVhxkcGNpPUE79d3d3/EZGRv0jJCHzGBgWyhcXF6QXFxfzGBgYshcXF4UXFxdjFxcXFxcXF58XFxf7Ghoa+xoaGugaGhq5FxcX1BcXFxwAAAAAFxgVBBcXFpoXFxdaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcJGBgYEBcXFxYXFxc7FxcXcxYYFREXGRZtFhcW3xcXF8UXFxeoFxcVURYXFAwXFxcFFxcXJRgYGAEAAAAAAAAAAAAAAAAXFxcMFxcXThcXFz8WFhYYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcYFxgXFxcCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==", -- Cactus Field
        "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", -- Rose Field
        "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", -- Pine Tree Forest
        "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", -- Stump Field
        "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", -- Mountain Top Field
        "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", -- Coconut Field
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGhoaARoaGgEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFwcXFxcXAAAAAAAAAAAAAAAAFxcXBRcXFwMAAAAAAAAAABcXFwcXFxcvFxcXExYWFg0AAAAAAAAAAAAAAAAXFxccFxcXfxcXF6MXFxeSGBgYIAAAAAAYGBh7FxcXfRgYGLcXFxesGBgYkRcXF5UXFxcHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBgGFxcXXBcXF5EXFxfaFxcX3BcXFyMXFxeTFxcXzBcXF7QXFxfIFxcXNRYWFgMXFxesFxcX7hcXF58XFxexGBgYEgAAAAAZGRkdGRkZ2Ds7O+cvLy/OGhoa4xcXF6MXFxdzJSUl4ygoKPgxMTHXT09P8UZGRvgYGBj7FxcXNgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXUBcXF+IqKirpYWFhwSAgIPAXFxdKGBgY9klJScJYWFjMICAg3hcXF8MYGBgoGhoa+YKCgtalpaXNMzMz2hoaGtAXFxeqGBgY3URERPrHx8f8zMzM7WdnZ/ofHx/2Hh4e8z8/P/zNzc38zc3N7M3NzffNzc3sICAg9BcXF3cAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXEBcXF80pKSnAqamp8cjIyOdDQ0PeFxcX2SAgIPW9vb3lzMzM/aSkpOIiIiL9IiIi+DExMf/Dw8P+zMzM/729vfh9fX3WYmJi6nh4ePu9vb39zMzM/szMzP7MzMznw8PDrr6+vtXExMTrzc3N/s3Nzf3MzMz9f39/4xsbG+UXFxdLAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyoXFxfsUFBQtMzMzO7Mzcz9ubu58XZ3dtCFhYbzzMzL/czMzP/MzMz/tra2/5ycnv+Wlpf/zczN/7u7u/+prKr2qKqq6Kepqf23uLj/ubq7/62trv9+fX3+gYCA/IKDgvmanJr2lJWV/8PEwv/Mzsz9dXZ1+RsbG/cXFxfNFxcXIwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcLFxcXvkRERM65ubn9zM7M/bK1sv0uMC3/LS4s/jU2M/9aXVj/e358/5SWlv+YmJf/cXFx/1pdWf85QTb/HScW/xsiGf8lKSb/JCci/yQoIf8cHxf/HygY/x4nGP8dKhj/GSQV/xgdFv9QU1D/sbSx/issK/sXFxeLGBgYBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF84nJyf4U1NT/svLyv3DxsP8OT84/zZLJf80SyL/JDkY/x0uGP8nOR7/GScU/yAvGP8zRyD/OlYk/09wMv9MajL/ZYJS/2OCT/9BYyb/QWMm/0pyK/9MdS7/THQu/0pwLv9HZy//HCEZ/3R2c/s6Ozn8Ghoa6hcXF8oXFxdZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdWISEhqCwsLP69vLz9jpCN/jVDMv8yUR7/TXws/057Lv9Ney//TXsu/1B6L/9Qei//T3st/098Kv9PfCr/TXws/018LP9OfCz/T3wt/097LP9NfSv/TX0q/1B8Kv9QfCv/UHsu/ycwGv95eHn9nZ6d9lZWVuVnZ2e0FxkWVBcaFgMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHR0dAYxMTHStLO0+2tqZvwrPhr/UHwt/09+Kv9Qfiv/T34q/09/K/9Qfir/UH4q/1B+Kv9Qfin/UH4p/09/K/9Pfyv/UH8r/1F/K/9Rfyv/UH8p/1B/Kf9Rfyr/SHMq/0BjKv8dKhn/ampq/s3Nz/vNzc3tfn5+1hgaF/MWGBVHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXBRcXF54XFxevRERE87u6u/17enjuKD4Z/1KBK/9QgSr/UYEr/1KBKv9SgSr/UIEp/1CBKf9QgSj/UYEo/1GBKP9RgSj/UIIq/1GCKf9Rgir/UoIq/1GDKf9Rgyn/UX8t/yIzFf8jLhf/FxgW/3Vzc/7Nzc71zc3N/KCgoP0ZGhn0FxgWQgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFzoXFxf6ZWVl0LS0tOzNzMz+bnBt1SxFG/9ThS3/UoUr/1OEK/9ThCv/U4Qr/1CGKf9Qhin/UYYp/1KFKf9ShSn/U4Uq/1KGK/9Shiv/UYcq/1KHKf9Uhir/U4cp/0x5Kv8gKhb/O1Ud/xcaEv9kZGT9zc3N+83NzfWkpKT7HR0d5RgYGBwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhQICAg18zMzOrMzMz+zczM8VtcW/MxTB7/Uogr/1GJKv9SiSr/U4gq/1OIKv9SiSj/Uoko/1SIKf9Vhyv/VYcr/1OHLf9Tgy7/SnUq/0BjJP9AZyX/S3Uo/1WJKf9NfC7/GSUS/z5fHv8WGhH/UlJS/szMzNO1tbX4SkpK+xgYGNsAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGRkZQR4eHvaioqL8zMzM/cvNy/9mcF76SnMs/1SMK/9TjCr/VIwq/1WLKf9Viyv/VI0n/1OKLP9EZyn/KUAb/x83Ff8jOxv/GCsW/x8pFv8eIhD/Hy4S/yIwFv88WiH/Sm0x/xksCv9jjDT/FxsQ/4SFgvi/v77+MzMz+xgYGNAXFxdmAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFjIcHBzfISEh/YqKivTMzMv+YGRc/i9LGf9VjSr/VI4p/1WOKf9WjSj/Vo0s/1CILf8+ZyT/GCcO/0hNFf+AgCL/LTcT/yAbEv9wHBD/bzkc/ywzGP8lNRX/IzUQ/xUhD/8qQhP/L0kX/xcZFP9PT038ubm4/TAwMP0iIiK2FxcXZgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWVlZEBoaGp9QUFD2zM7L/Wtwaf0mOxf/WY8v/1iPK/9XjC7/SHMn/y5MHv8nQRT/PEoX/4J/Gf/15Rb/0sUf/yIhDP+BGg3/yCES/zIVD/8pNhn/RGce/1F8H/9Phg7/brQf/yg5GP8fIxz/Q0VE/czLzf2ZmZn6MTEx/xcXF8oAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxd6LS0t/sXHx/1eYWD8GiIW/ylBHf8jOhX/IDcY/xsrDv9ASBH/iYca/8rBFv/76wv//OoI/3VxGP86HBH/2RQK/9YeDv8zFQ7/GSAT/xUcD/8iNA3/heES/4vrEP8jOwr/GB8Y/zEzM/3My839zMzM+nV0dfwYGBixAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyAXFxdsFxcXo0lJSf7Mzc3+dnhq/zc4E/9VWA//goEZ/4J/Fv+4shT/6NwQ//3rBf/+6wH//usD/9bHEf8mJgr/chcM//YMBP/6CgL/txEK/3wyGf8hHhP/MUYV/1eTFv+L7BP/Q3AV/xUbF/9MTkzmzMzL/szMzPdlZWXxFxcX1AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxeuHR0d5zQ0NPCQkJD8zcvK/Xd1Xv99dxn/+ukS//3rCP/96wX//usB//7rAP/96gH/++kC//3qBf+koRP/KSAR/8cSCf/+CgL//AsB//sJAf+hHwv/HxwU/xkbE/8XGw//V4of/0RrGP8cIRj/dHV0+83MzPliYmL4Ghoa+hcXF8YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXqEJCQtbIyMj6zc3N+sfJyPyQkm//fXUb//zpCv/+6wL//usB//7rAP/+6wD//eoB//ztBf/Z0BT/P0UP/0gdC//uGQr//wgD//4JAv/9CgD/0SUO/2AkD/9sKhP/QBsR/zI9If8gLBT/ISUf/2NjYv68u7ruISEh8hgYGMMXFxc6AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6Q6Ojrst7e3/c3NzfzKy8z9UFFR/0Q/EP/15xj/++sJ//vrCP/76gj/++sJ//vqB//p3hD/U1sP/y4dEP+vGw//9hUH//0KAv/9CgH//QoA//MXBP/yFQT/8xcK/4YVDf8aFxf/Nj4x/zY8Mv9tbWv8ysvI/Xd3d/QbGxv7FxcXtQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhnGxsb4iIiIv+GhobvysvN5khKSv8aHBH/RFcV/1NmEf9leRn/VGET/z9MEf9udBH/TVcO/yskEP+OGA3/9Q8F//4LA//7DgP/+w4C//wLAP/9DAH//goC/+UPBf9iFQ3/GxcU/0dhJP8zPSr/dHNy/szNzPzNzc36RUVF8BcXF6MAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAG9vbxc/Pz/TSkpK9sjJyfE3PDX+GScV/yZIGP8lQxn/IDYY/yI2G/8jMx3/KSsd/zEfEf+jIhL/8w4E//4JAf/9CgL/+hQD//gXBf/8CwD//QsA/+QPBv9xGg7/IRgS/z43Ff95mS//JjMY/21rbPvMzc79zc3N+TAwMPoXFxeTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgYGAVdXV03JSUl2kdHR/7GycbtTFpG+TBQG/9kqC7/Y6ks/2CZMf8mNhf/IBoS/1sXCv/FEwr/+A0C//0LAv/9EAX/+Q4C//gaCf/6DgL/8w8E/8sWCv9YEgv/GxgS/y4/FP9rlyf/aqgq/yhAFv9jYmHrv7/A91xcXPocHBzzFhgVlQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxenIiIi8zY2Nv+urq7yxcvG50ROOv8eMBH/Yqkq/2aqJ/9AWh3/QxQL/74WC//sFQj/+wsF//wKAv/5CQH/8Q4F/+MUBv/mNRD/yBoL/3EZDv8vFA7/JioZ/zleHP9jpy3/ZK4p/2SuKv8vUBr/ZWVm63h3ed4XFxfoFxcXXhYYFTIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXyjw8PN3Gxsbpzc3N/cvNy+tfY17/Jj0Z/2OuK/9gpCn/ICwP/3McEv/lEgn/6w8F/8sXCf+bGAz/kR8W/2URCv8+FQv/Ty8W/y4aDv8pKRT/MEkW/1GHJv9ksSn/Y7In/2SzJ/9lsSz/HCwQ/3BubuptbW7sFxgXyBgaGRgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6A3Nzfyo6Oj8MfHx/3KzMv/ZGdh/ypFF/9msSr/ZK4s/zJSFP8nGAz/OhQP/zsVEP8tGw7/IicR/xchDP8fLhP/GCsJ/zFMHv8tThj/UIUk/2atKP9ltSb/ZbUm/2W1Jv9ltib/aLMs/xwtEP9sbGv7goOE7xodHPsWGBeuAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdFGxsb5BoaGv1oaGj/ycrJ/2xva/8qSBb/arQr/2a3Jv9jsCv/V4sl/z5nGP8/bSD/TYEi/0uEIf9cnS3/Za4y/2WsL/9ntC3/Zrcp/2a3J/9nuSP/Z7gk/2e4JP9nuCT/aLgl/2q1Lv8sRR3/XV9d98nLybxFR0asFhgXyQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA+Pj6HMjIy/729vf1tcGv/N1gi/2anMv9mqjH/YKcr/2atMf9orDL/aKs2/2aoL/9przH/V5kp/1KRI/9nri7/YKIv/06IJP9PiiL/X6Ap/02CJP9EdyD/WpAz/1F9Nf8vTCL/HCMb/3+Bf/3LzMv9Z2dn8RcXF7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcSQUFB0WRkZP/CwsH/iY2J4yIoIf4VIw//FyQQ/SAwFPwXKA3+GioO/hUkEv8iMhn+Gy4R/Co6JfUwOCr/Lz8l/xskFv8tLyr+LTIo/is4Iv8mLCf/NDkz/ycqKP80NDP/T1BO/o+Sj/zGyMX9y8zL/4uLi/sZGRnrFhYWAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZGRkRFxcXvyYmJv+Wlpb/zczM/s3MzNSysrL3q6yr/Z+hn/ytraz3m5ua/Juamf2goKD4rq6u7ZKTk9u6urruysrJ/rq7u/+rrKv8tbOz/Kyqq/q/vr3+wcDB/cXFxv24ubn9ycrJ/a2urP2bm5rzwMLA/svMy/6YmJj8GBgY+hcXFyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHBwcBBkZGeGAgID9zc3N+MzMzPvMzMz6ycnJ8YCAgP1zc3P/zMzM/c3Nzf3Nzc39y8vL/VZWVv42Njb4qqqq2szMzP/MzMz/qKio/zw8PP0nJyf+oqKi/sbGxv3Nzc39zc3N/X5+fv0eHh7+GBgY+jIyMvyFhYX2Nzc3/RcXF9sXFxcRAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAbGxubQEBA+qOjo9iTk5PrsbGx0WhoaN8YGBj5KCgo/qampv3Nzc39zc3N/bm5ufokJCTpGxsboklJSeo4ODj+Jycn/iMjI/0ZGRnGGBgY7CUlJfh9fX39kZGR/mNjY/ogICD6FxcXgxcXFzUYGBieGxsb/RgYGOcYGBgnAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAExMTAxcXF8wXFxfvFxcX8RcXF/kXFxf5FhgXhxocG9pPUFD9d3d3/EZGRv0iJCHzFhkWyhcXFqQXFxfzGBgYshcXF4UXFxdjFxcXFxcXF58XFxf7GBoZ+xkbGugZGhm5FxcX1BcXFxwAAAAAFxcXBBcXF5oXFxdaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcJGBgYEBcXFxYXFxc7FxcXcxYYFxEWGBdtFxgX3xcXF8UXFxeoFRgVURUXFAwXFxcFFxcXJRgYGAEAAAAAAAAAAAAAAAAXFxcMFxcXThYYFz8WGBcYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFxgYGBgCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==", -- Pepper Patch
    }
    local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local lookup={}
    for i=1,#alphabet do lookup[alphabet:byte(i)]=i-1 end
    local function decode_stamp64(encoded)
        local chunks={}
        for i=1,#encoded,4 do
            local a,b,c,d=encoded:byte(i,i+3)
            local v=(lookup[a] or 0)*262144+(lookup[b] or 0)*4096+
                (lookup[c] or 0)*64+(lookup[d] or 0)
            table.insert(chunks,string.char(math.floor(v/65536)%256))
            if c~=61 then table.insert(chunks,string.char(math.floor(v/256)%256)) end
            if d~=61 then table.insert(chunks,string.char(v%256)) end
        end
        return table.concat(chunks)
    end
    local decoded={}
    local function stamp_bytes(index)
        if decoded[index] then return decoded[index] end
        local result=decode_stamp64(stamp_data[index])
        assert(#result==stamp_resolution*stamp_resolution*4,"Invalid embedded stamp")
        decoded[index]=result
        return result
    end

    local native_size=128
    local native_groups={}
    local native_state={}
    local native_assets={}
    local native_waiters={}
    local native_base="https://raw.githubusercontent.com/IceCitron/Aries/2d797ee2c16803243e0fa460aa65296316959c69/assets/native-stamps-v5.6-part"
    local function native_pixels(index)
        local group=index<=8 and 1 or 2
        local slot=index<=8 and index or index-8
        if native_groups[group]==nil then
            native_groups[group]=false
            local ok,pack=pcall(function()
                local raw=game:HttpGet(native_base..group..".json")
                return game:GetService("HttpService"):JSONDecode(raw)
            end)
            native_groups[group]=ok and type(pack)=="table" and pack.size==native_size
                and type(pack.rows)=="table" and pack.rows or "failed"
        else
            while native_groups[group]==false and session.active do task.wait(.1) end
        end
        local rows=native_groups[group]
        local row=type(rows)=="table" and rows[slot]
        if not row or row.field~=field_names[index] or type(row.rle)~="string" then return nil end
        local packed=decode_stamp64(row.rle)
        local chunks={}
        local i,total=1,0
        while i<=#packed do
            local code=packed:byte(i)
            i+=1
            local count=code<128 and code+1 or code-127
            local length=code<128 and count*4 or 4
            if i+length-1>#packed then return nil end
            local data=packed:sub(i,i+length-1)
            i+=length
            chunks[#chunks+1]=code<128 and data or string.rep(data,count)
            total+=count*4
            if total>native_size*native_size*4 then return nil end
        end
        if total~=native_size*native_size*4 then return nil end
        return table.concat(chunks)
    end

    -- PNG fallback for clients that cannot allocate an EditableImage but can
    -- register local image files. Encode exact RGBA; no resampling.
    local function be32(n)
        return string.char(bit32.band(bit32.rshift(n,24),255),bit32.band(bit32.rshift(n,16),255),
            bit32.band(bit32.rshift(n,8),255),bit32.band(n,255))
    end
    local crc_table={}
    for n=0,255 do
        local c=n
        for _=1,8 do
            c=bit32.band(c,1)==1 and bit32.bxor(bit32.rshift(c,1),0xEDB88320) or bit32.rshift(c,1)
        end
        crc_table[n]=c
    end
    local function png_chunk(kind,body)
        local data=kind..body
        local crc=0xFFFFFFFF
        for i=1,#data do
            crc=bit32.bxor(bit32.rshift(crc,8),crc_table[bit32.band(bit32.bxor(crc,data:byte(i)),255)])
        end
        return be32(#body)..data..be32(bit32.bxor(crc,0xFFFFFFFF))
    end
    local function native_png(pixels)
        local rows={}
        for y=0,native_size-1 do rows[#rows+1]="\0"..pixels:sub(y*native_size*4+1,(y+1)*native_size*4) end
        local raw=table.concat(rows)
        local chunks={string.char(0x78,0x01)}
        local pos=1
        while pos<=#raw do
            local n=math.min(65535,#raw-pos+1)
            local inverse=65535-n
            chunks[#chunks+1]=string.char(pos+n>#raw and 1 or 0,n%256,math.floor(n/256),inverse%256,math.floor(inverse/256))
            chunks[#chunks+1]=raw:sub(pos,pos+n-1)
            pos+=n
        end
        local a,b=1,0
        for i=1,#raw do a=(a+raw:byte(i))%65521;b=(b+a)%65521 end
        chunks[#chunks+1]=be32(b*65536+a)
        return string.char(137,80,78,71,13,10,26,10)..
            png_chunk("IHDR",be32(native_size)..be32(native_size)..string.char(8,6,0,0,0))..
            png_chunk("IDAT",table.concat(chunks))..png_chunk("IEND","")
    end
    local function attach_native(frame,index,asset)
        if not frame.Parent or frame:GetAttribute("StampIndex")~=index or not asset then return end
        if frame:FindFirstChild("NativeStamp") then return end
        local art=frame:FindFirstChild("EmbeddedWikiStamp")
        local image=make("ImageLabel",frame,{
            Name="NativeStamp",Position=UDim2.fromOffset(2,2),
            Size=UDim2.new(1,-4,1,-4),BackgroundTransparency=1,
            ScaleType=Enum.ScaleType.Fit,ImageTransparency=1,Active=false
        })
        local ok=pcall(function()
            if asset.editable then image.ImageContent=Content.fromObject(asset.editable)
            else image.Image=asset.uri end
        end)
        if not ok then image:Destroy();return end
        local function loaded()
            if not image.Parent then return end
            local ready=image.IsLoaded or asset.editable~=nil
            image.ImageTransparency=ready and 0 or 1
            if art and art.Parent then art.Visible=not ready end
        end
        image:GetPropertyChangedSignal("IsLoaded"):Connect(loaded)
        loaded()
    end
    local function request_native(frame,index)
        if native_assets[index] then attach_native(frame,index,native_assets[index]);return end
        if native_state[index]=="failed" then return end
        native_waiters[index]=native_waiters[index] or setmetatable({},{__mode="k"})
        native_waiters[index][frame]=true
        if native_state[index]=="loading" then return end
        native_state[index]="loading"
        task.spawn(function()
            local asset
            local ok=pcall(function()
                local pixels=native_pixels(index)
                if not pixels or not session.active then return end
                local editable
                local made=pcall(function()
                    editable=game:GetService("AssetService"):CreateEditableImage({Size=Vector2.new(native_size,native_size)})
                    assert(editable,"EditableImage budget exhausted")
                    editable:WritePixelsBuffer(Vector2.zero,Vector2.new(native_size,native_size),buffer.fromstring(pixels))
                    local test=Content.fromObject(editable)
                end)
                if made and editable then
                    asset={editable=editable}
                else
                    if editable then pcall(function() editable:Destroy() end) end
                    local loader=type(getcustomasset)=="function" and getcustomasset
                        or (type(getsynasset)=="function" and getsynasset)
                    if loader and type(writefile)=="function" and session.active then
                        local path="Aries_stamp_native_v56_"..index..".png"
                        writefile(path,native_png(pixels))
                        local uri=loader(path)
                        if type(uri)=="string" and uri~="" then asset={uri=uri} end
                    end
                end
            end)
            if not session.active then
                if asset and asset.editable then pcall(function() asset.editable:Destroy() end) end
                return
            end
            if ok and asset then
                native_assets[index]=asset
                native_state[index]="ready"
                for waiting in pairs(native_waiters[index] or {}) do attach_native(waiting,index,asset) end
            else
                native_state[index]="failed"
            end
            native_waiters[index]=nil
        end)
    end
    gui.Destroying:Connect(function()
        for _,asset in pairs(native_assets) do
            if asset.editable then pcall(function() asset.editable:Destroy() end) end
        end
    end)
    -- Merge matching color runs into rectangles. Mild color quantization
    -- keeps frame counts reasonable without the old coarse 24px sampling.
    local rectangle_cache={}
    local function stamp_rects(index)
        if rectangle_cache[index] then return rectangle_cache[index] end
        local bytes=stamp_bytes(index)
        local n=stamp_resolution
        local function quant(v)
            return math.min(255,math.floor(v/8+.5)*8)
        end
        local function pixel(x,y)
            local r,g,b,a=bytes:byte((y*n+x)*4+1,(y*n+x)*4+4)
            if a<4 then return 0 end
            return quant(r)*16777216+quant(g)*65536+quant(b)*256+quant(a)
        end
        local rects={}
        local previous={}
        for y=0,n-1 do
            local current={}
            local x=0
            while x<n do
                local ink=pixel(x,y)
                local last=x+1
                while last<n and pixel(last,y)==ink do last+=1 end
                if ink~=0 then
                    local key=x..":"..last..":"..ink
                    local rect=previous[key]
                    if rect then rect.h+=1
                    else
                        rect={x=x,y=y,w=last-x,h=1,ink=ink}
                        table.insert(rects,rect)
                    end
                    current[key]=rect
                end
                x=last
            end
            previous=current
        end
        rectangle_cache[index]=rects
        return rects
    end
    local function make_stamp(parent)
        local frame=make("Frame",parent,{
            Name="FieldStamp",Position=UDim2.new(0,8,.5,-22),
            Size=UDim2.fromOffset(44,44),
            BackgroundColor3=Color3.fromRGB(249,248,246),
            BorderSizePixel=0,Active=false,ClipsDescendants=true
        })
        rounded(frame,4)
        make("UIStroke",frame,{Color=Color3.fromRGB(185,185,188),Thickness=1})
        return frame
    end
    local function clear_stamp(frame)
        local art=frame:FindFirstChild("EmbeddedWikiStamp")
        if art then art:Destroy() end
        local native=frame:FindFirstChild("NativeStamp")
        if native then native:Destroy() end
        frame:SetAttribute("StampIndex",nil)
    end
    local function paint_stamp(frame,index)
        if frame:GetAttribute("StampIndex")==index then return end
        clear_stamp(frame)
        local art=make("Frame",frame,{
            Name="EmbeddedWikiStamp",Position=UDim2.fromOffset(2,2),
            Size=UDim2.new(1,-4,1,-4),BackgroundTransparency=1,Active=false
        })
        for _,rect in ipairs(stamp_rects(index)) do
            local ink=rect.ink
            local r=math.floor(ink/16777216)%256
            local g=math.floor(ink/65536)%256
            local b=math.floor(ink/256)%256
            local a=ink%256
            make("Frame",art,{
                Position=UDim2.fromOffset(rect.x,rect.y),
                Size=UDim2.fromOffset(rect.w,rect.h),
                BackgroundColor3=Color3.fromRGB(r,g,b),BackgroundTransparency=1-a/255,
                BorderSizePixel=0,Active=false
            })
        end
        frame:SetAttribute("StampIndex",index)
        request_native(frame,index)
    end
    local select_card,select_title=card(farming,"Selected field",98)
    select_card.LayoutOrder=-90
    select_title.Size=UDim2.new(1,-24,0,32)
    local field_button=make("TextButton",select_card,{
        Position=UDim2.fromOffset(10,36),Size=UDim2.new(1,-20,0,52),
        BackgroundColor3=colors.accent,Text="",AutoButtonColor=false
    })
    rounded(field_button,8)
    local selected_stamp=make_stamp(field_button)
    local selected_name=make("TextLabel",field_button,{
        Position=UDim2.fromOffset(58,0),Size=UDim2.new(1,-78,1,0),
        BackgroundTransparency=1,Text=settings.field,TextColor3=colors.background,
        Font=Enum.Font.GothamMedium,TextSize=12,
        TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,Active=false
    })
    local arrow=make("TextLabel",field_button,{
        Position=UDim2.new(1,-21,0,0),Size=UDim2.fromOffset(18,52),
        BackgroundTransparency=1,Text="v",TextColor3=colors.background,
        Font=Enum.Font.Code,TextSize=16,Active=false
    })
    local row_height=52
    local row_gap=4
    local list_height=#field_names*row_height+(#field_names-1)*row_gap
    local field_menu=make("Frame",select_card,{
        Position=UDim2.fromOffset(10,96),Size=UDim2.new(1,-20,0,list_height),
        BackgroundTransparency=1,Visible=false
    })
    make("UIListLayout",field_menu,{
        SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,row_gap)
    })
    local field_options={}
    local dropdown_open=false
    local paint_pending=false
    local function queue_visible_stamps()
        if paint_pending or not dropdown_open then return end
        paint_pending=true
        task.defer(function()
            paint_pending=false
            if not session.active or not dropdown_open or not farming.Visible or not main.Visible then return end
            local top=farming.AbsolutePosition.Y
            local bottom=top+farming.AbsoluteSize.Y
            for index,row in ipairs(field_options) do
                local y=row.button.AbsolutePosition.Y
                if y+row_height>=top-50 and y<=bottom+50 then
                    paint_stamp(row.stamp,index)
                elseif row.stamp:GetAttribute("StampIndex")~=nil then
                    clear_stamp(row.stamp)
                end
            end
        end)
    end
    local function refresh_field_options()
        selected_name.Text=settings.field
        paint_stamp(selected_stamp,field_index)
        for index,row in ipairs(field_options) do
            local selected=index==field_index
            row.button.BackgroundColor3=selected and colors.accent or colors.background
            row.name.TextColor3=selected and colors.background or colors.text
            row.mark.Text=selected and "*" or ""
            row.mark.TextColor3=selected and colors.background or colors.muted
        end
    end
    local function set_dropdown(open)
        dropdown_open=open
        field_menu.Visible=open
        select_card.Size=UDim2.new(1,-6,0,open and (106+list_height) or 98)
        arrow.Text=open and "^" or "v"
        if open then
            queue_visible_stamps()
            task.delay(.1,queue_visible_stamps)
        else
            for _,row in ipairs(field_options) do
                if row.stamp:GetAttribute("StampIndex")~=nil then clear_stamp(row.stamp) end
            end
        end
    end
    for index,field_name in ipairs(field_names) do
        local option=make("TextButton",field_menu,{
            LayoutOrder=index,Size=UDim2.new(1,0,0,row_height),
            BackgroundColor3=colors.background,Text="",AutoButtonColor=false
        })
        rounded(option,7)
        local stamp=make_stamp(option)
        local name=make("TextLabel",option,{
            Position=UDim2.fromOffset(58,0),Size=UDim2.new(1,-75,1,0),
            BackgroundTransparency=1,Text=field_name,TextColor3=colors.text,
            Font=Enum.Font.GothamMedium,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,
            TextTruncate=Enum.TextTruncate.AtEnd,Active=false
        })
        local mark=make("TextLabel",option,{
            Position=UDim2.new(1,-19,0,0),Size=UDim2.fromOffset(16,row_height),
            BackgroundTransparency=1,Text="",TextColor3=colors.muted,
            Font=Enum.Font.Code,TextSize=15,Active=false
        })
        field_options[index]={button=option,stamp=stamp,name=name,mark=mark}
        option.Activated:Connect(function()
            local changed=settings.field~=field_name
            local resume_farm=changed and farm_running
            if changed then
                stop_dig_test()
                stop_farming()
                stop_hive_claim()
                cancel_navigation()
                route_cache.clear()
                navigation_status="Idle"
                navigation_detail="Selected "..field_name
            end
            field_index=index
            settings.field=field_name
            if changed then config_store.changed(true) end
            refresh_field_options()
            set_dropdown(false)
            farming.CanvasPosition=Vector2.zero
            if resume_farm then start_farming()
            elseif not farm_running then navigate() end
        end)
    end
    field_button.Activated:Connect(function() set_dropdown(not dropdown_open) end)
    farming:GetPropertyChangedSignal("CanvasPosition"):Connect(queue_visible_stamps)
    farming:GetPropertyChangedSignal("AbsoluteSize"):Connect(queue_visible_stamps)
    farming:GetPropertyChangedSignal("Visible"):Connect(function()
        if not farming.Visible then set_dropdown(false) end
    end)
    main:GetPropertyChangedSignal("Visible"):Connect(function()
        if not main.Visible then set_dropdown(false) end
    end)
    refresh_field_options()
    set_dropdown(false)
end

local walk_button=make("TextButton",farming,{
    LayoutOrder=-80,
    Size=UDim2.new(1,-6,0,40),
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    Text="Walk to selected field",
    Font=Enum.Font.GothamBold,
    TextSize=12
})
rounded(walk_button,8)
local nav_card,nav_live=card(farming,"Navigation: Idle",64)
nav_card.LayoutOrder=90
nav_live.TextWrapped=true
local farm_state_card,farm_state_live=card(farming,"Farming: Idle",80)
farm_state_card.LayoutOrder=91
farm_state_live.TextWrapped=true
local detail_card,nav_detail_live=card(farming,"Select a field to start walking",220)
detail_card.LayoutOrder=93
detail_card.Visible=false
nav_detail_live.TextWrapped=true
nav_detail_live.TextSize=11
nav_detail_live.Font=Enum.Font.Code
do
    local show=make("TextButton",farming,{
        LayoutOrder=92,Size=UDim2.new(1,-6,0,38),
        BackgroundColor3=colors.card,TextColor3=colors.text,
        Font=Enum.Font.GothamMedium,TextSize=12,
        Text="Navigation details  +",AutoButtonColor=false,BorderSizePixel=0
    })
    rounded(show,9)
    make("UIStroke",show,{Color=colors.border,Thickness=1})
    show.Activated:Connect(function()
        detail_card.Visible=not detail_card.Visible
        show.Text=detail_card.Visible and "Navigation details  -" or "Navigation details  +"
    end)
end
walk_button.Activated:Connect(function()
    stop_dig_test()
    if session.farm_after_claim then stop_farming() end
    if farm_running or settings.farming then
        main.Visible=false
        return
    end
    navigate()
end)

toggle(farming,"Auto farm","farming",function(enabled)
    if enabled then
        if session.farm_after_claim then stop_farming() else start_farming() end
    else stop_farming() end
end)
do
    local function changed()
        if farm_running then start_farming() end
    end
    local function action(parent,text)
        local button=make("TextButton",parent,{
            Size=UDim2.new(1,-6,0,40),BackgroundColor3=colors.card,TextColor3=colors.text,
            Font=Enum.Font.GothamMedium,TextSize=12,Text=text,TextWrapped=true,AutoButtonColor=false})
        rounded(button,8)
        return button
    end
    local header=action(farming,"")
    local panel=make("Frame",farming,{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1})
    panel:SetAttribute("AriesPage",true)
    make("UIListLayout",panel,{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder})
    local function display()
        header.Text="Blue hive farm settings  "..(panel.Visible and "−" or "+")
        header.BackgroundColor3=colors.accent
        header.TextColor3=colors.background
    end
    header.Activated:Connect(function() panel.Visible=not panel.Visible;display() end)
    display()
    local function note(text)
        local line=label(panel,text,UDim2.new(1,-10,0,34))
        line.TextSize=11;line.TextWrapped=true;line.TextColor3=colors.muted
    end
    local function picker(title,labels,read,write,multi,weighted)
        local headerButton=action(panel,"")
        local rows={}
        local open=false
        local function refresh()
            local count,chosen=0,nil
            for index,button in ipairs(rows) do
                local selected=read(index)
                if selected then count+=1;chosen=labels[index] end
                button.Text=(selected and "✓  " or "")..labels[index]
                button.BackgroundColor3=selected and colors.accent or colors.card
                button.TextColor3=selected and colors.background or colors.text
                button.Visible=open
                if weighted and weighted[index].locked then button.Text=labels[index].."  ·  500 (locked)" end
                if weighted then
                    local value=button:FindFirstChild("Weight")
                    if value and not value:IsFocused() then value.Text=tostring(token_priority[weighted[index][1]]) end
                end
            end
            local summary=multi and (count.." / "..#labels) or chosen or "Choose"
            headerButton.Text=title.."  ·  "..summary.."  "..(open and "−" or "+")
        end
        for i,titleText in ipairs(labels) do
            local button=action(panel,titleText)
            rows[i]=button
            if weighted and weighted[i].locked then button.Interactable=false end
            if weighted and not weighted[i].locked then
                button.TextXAlignment=Enum.TextXAlignment.Left
                make("UIPadding",button,{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,72)})
                local id=weighted[i][1]
                local value=make("TextBox",button,{Name="Weight",Size=UDim2.fromOffset(54,30),
                    Position=UDim2.new(1,9,.5,-15),BackgroundColor3=colors.sidebar,TextColor3=colors.text,
                    Font=Enum.Font.GothamMedium,TextSize=13,Text=tostring(token_priority[id]),ClearTextOnFocus=true})
                rounded(value,6)
                value.FocusLost:Connect(function()
                    local n=tonumber(value.Text)
                    if n and n==n and math.abs(n)<math.huge then
                        token_priority[id]=math.clamp(math.floor(n+.5),1,200)
                        write(i,true)
                        config_store.changed(true)
                    end
                    value.Text=tostring(token_priority[id])
                    refresh()
                end)
            end
            button.Activated:Connect(function()
                write(i,not read(i))
                if not multi then open=false end
                config_store.changed(true)
                refresh()
            end)
        end
        headerButton.Activated:Connect(function() open=not open;refresh() end)
        if weighted then farming:GetPropertyChangedSignal("Visible"):Connect(function() if farming.Visible then refresh() end end) end
        refresh()
    end
    local hints={
        Adaptive="Switch between bubbles, expiring buffs, own balloons and balanced collection as targets change.",
        Balanced="Use the original row sweep and your normal token weights.",
        Bubble="Sweep in columns and favor bubbles. Enable Farm bubbles for bubble targets.",
        Balloon="Favor your own balloons and linger underneath. Enable Farm under balloons for balloon targets.",
        Buff="Search from the center out. Favor buff tokens and petals, especially when timers run low.",
        Stationary="Dig in place. Enabled combo catches, stickers, conversion and scheduled trips can still move you."
    }
    local hint
    picker("Farming pattern",session.patterns,function(i)return settings.farm_pattern==session.patterns[i] end,function(i)
        settings.farm_pattern=session.patterns[i]
        hint.Text=hints[settings.farm_pattern]
    end,false)
    hint=label(panel,hints[settings.farm_pattern],UDim2.new(1,-10,0,46))
    hint.TextSize=11;hint.TextWrapped=true;hint.TextColor3=colors.muted
    toggle(panel,"Intelligent movement","smart_movement")
    note("Favor nearby groups of pickups and avoid sharp turns. Switch off for individual targeting.")
    toggle(panel,"Auto buff token priority","buff_priority")
    note("Buff expiry adds up to 300 weight, or 390 during Pop Star recovery. Saved weights stay unchanged.")
    toggle(panel,"Auto Pop Star","auto_pop")
    note("Favor blue boost tokens, then bubbles during Pop Star. Restore expiring buffs for 8s afterward.")
    toggle(panel,"Manage Tide Popper","tide_popper",function()
        facing.tide.reset()
        facing.release()
    end)
    note("Aim waves through bubbles and own balloons. Uses the facing toggles and activates only when Tide Popper is detected.")
    toggle(panel,"Smart hive balloon conversion","smart_balloon")
    toggle(panel,"Delay optional trips during Pop Star or Tidal Surge","defer_pop")
    note("Auto convert must be on. Any enabled threshold can trigger a trip. Full backpacks return unless a Micro-Converter frees space.")
    local function threshold(key,title,values,unit)
        local b=action(panel,"")
        local function sync()
            local n=settings[key]
            b.Text=title.."  ·  "..(n==0 and "Off" or n..unit)
        end
        b.Activated:Connect(function()
            settings[key]=values[(table.find(values,settings[key]) or 0)%#values+1]
            config_store.changed(true)
            sync()
        end)
        sync()
    end
    toggle(panel,"Use one Micro-Converter per active Pop Star","pop_micro")
    threshold("micro_reserve","Keep Micro-Converters",{0,1,3,5,10,15,20,30,50,75,100}," in reserve")
    threshold("balloon_size","Hive balloon target",{0,1,2,5,10,15,20,30,50,75,100},"× capacity")
    threshold("balloon_minutes","Maximum time between trips",{0,5,10,15,20,30,40,50,60,90,120}," min")
    threshold("blessing_seconds","Refresh blessing with",{0,30,60,90,120,180,240,300,600}," s left")
    toggle(panel,"Farm bubbles","farm_bubbles")
    toggle(panel,"Collect bloom petals (+10% expiry bonus)","farm_petals")
    toggle(panel,"Farm under balloons","under_balloons")
    toggle(panel,"Farm under clouds","under_clouds")
    toggle(panel,"Farm fuzz bombs","farm_fuzz")
    toggle(panel,"Farm marks","farm_marks")
    toggle(panel,"Farm showers","farm_showers")
    toggle(panel,"Catch combo coconuts only","combo_coconuts")
    toggle(panel,"Collect field stickers","farm_stickers")
    toggle(panel,"Ignore honey tokens","ignore_honey")
    toggle(panel,"Farm duped tokens","farm_dupes")
    local row,text=card(panel,"",46)
    text.Size=UDim2.new(1,-108,1,0);text.TextSize=12
    local function refreshWait()
        text.Text="Smiley token wait  ·  "..settings.smiley_wait.." s"
    end
    for _,delta in ipairs({-1,1}) do
        local button=action(row,delta<0 and "−" or "+")
        button.Size=UDim2.fromOffset(36,34)
        button.Position=UDim2.new(1,delta<0 and -86 or -44,.5,-17)
        button.BackgroundColor3=colors.sidebar
        button.TextSize=18
        button.Activated:Connect(function()
            settings.smiley_wait=math.clamp(settings.smiley_wait+delta,0,10)
            config_store.changed(true)
            refreshWait()
        end)
    end
    refreshWait()
    note("Wait for a Smiley before chasing other duplicates. Set to 0 for immediate collection.")
    toggle(panel,"Farm near position","near_position",function(on)
        if on then settings.anchor=false;config_store.changed(true) end
        changed()
    end)
    picker("Field position",farm_region.positions,function(i)return settings.field_position==i end,function(i)
        settings.field_position=i
        if settings.near_position then changed() end
    end,false)
    local labels,entries={},{}
    for _,entry in ipairs(token_entries) do
        if entry.blue then
            table.insert(entries,entry)
            table.insert(labels,entry[1]=="5877939956" and "Smiley / Glitch" or entry[2])
        end
    end
    picker("Priority tokens (1–200)",labels,function(i)return entries[i].priority end,function(i,on)
        if entries[i].locked then return end
        entries[i].priority=on
        if on then settings.token_priorities=true;settings.tokens=true;token_enabled[entries[i][1]]=true end
    end,true,entries)
    picker("Allowed duped tokens",labels,function(i)return entries[i].dupe end,function(i,on)
        entries[i].dupe=on
    end,true)
    note("Edit weights here or in Search. Higher numbers win. Near position replaces quadrant anchoring.")
    toggle(farming,"Anchor to one quadrant","anchor",function(on)
        if on then settings.near_position=false;config_store.changed(true) end
        changed()
    end)
    local quadrant=make("TextButton",farming,{
        Size=UDim2.new(1,-6,0,40),BackgroundColor3=colors.card,
        TextColor3=colors.text,Font=Enum.Font.GothamMedium,TextSize=12,
        Text="Quadrant: Auto  v",AutoButtonColor=false
    })
    rounded(quadrant,8)
    local names={"Auto","NW","NE","SW","SE"}
    quadrant.Text="Quadrant: "..names[settings.quadrant+1].."  v"
    quadrant.Activated:Connect(function()
        settings.quadrant=(settings.quadrant+1)%5
        quadrant.Text="Quadrant: "..names[settings.quadrant+1].."  v"
        config_store.changed(true)
        changed()
    end)
    toggle(farming,"Auto Sprinklers (slot 1)","sprinklers",changed)
    local types={"Auto","Basic Sprinkler","Silver Soakers","Golden Gushers","Diamond Drenchers","The Supreme Saturator"}
    local type_index=table.find(types,settings.sprinkler_type) or 1
    local selector=make("TextButton",farming,{
        Size=UDim2.new(1,-6,0,40),BackgroundColor3=colors.card,
        TextColor3=colors.text,Font=Enum.Font.GothamMedium,TextSize=12,
        Text="Sprinkler: "..settings.sprinkler_type.."  v",AutoButtonColor=false,TextWrapped=true
    })
    rounded(selector,8)
    selector.Activated:Connect(function()
        type_index=type_index%#types+1
        settings.sprinkler_type=types[type_index]
        selector.Text="Sprinkler: "..settings.sprinkler_type.."  v"
        config_store.changed(true)
        changed()
    end)
end
toggle(farming,"Face bubbles across field","face_bubbles",function() facing.release() end)
toggle(farming,"Face own balloons across field","face_balloons",function() facing.release() end)
toggle(farming,"Ledge drops","drop_routes")
toggle(farming,"Ledge jumps","ledge_jumps")
toggle(farming,"Red Cannon","cannon_routes")
do
    local test=make("TextButton",farming,{
        Size=UDim2.new(1,-6,0,42),BackgroundColor3=colors.accent,TextColor3=colors.background,
        Text="Test Red Cannon",Font=Enum.Font.GothamMedium,TextSize=12,BorderSizePixel=0
    })
    rounded(test,9)
    test.Activated:Connect(function()
        stop_dig_test()
        stop_farming()
        main.Visible=false
        navigate(nil,"Red Cannon")
    end)
end
local hive_selector=make("TextButton",hives,{
    Size=UDim2.new(1,-6,0,50),
    BackgroundColor3=colors.card,
    TextColor3=colors.text,
    Text="AUTO-DETECT FREE HIVE NEAR RED CANNON",
    Font=Enum.Font.GothamMedium,
    TextSize=12,
    TextWrapped=true
})
rounded(hive_selector,8)
-- Preserves emergency shutdown's cleanup callback.
cancel_selection=function() end
local function update_auto_hive()
    local _,message=scan_free_hives()
    if not session.hive_claim_active then hive_status=message end
    hive_selector.Text=message
end
hive_selector.Activated:Connect(update_auto_hive)
update_auto_hive()
local claim_button=make("TextButton",hives,{
    Size=UDim2.new(1,-6,0,42),
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    Text="WALK TO & CLAIM HIVE",
    Font=Enum.Font.GothamBold,
    TextSize=12
})
rounded(claim_button,8)
claim_button.Activated:Connect(function()
    update_auto_hive()
    claim_hive()
end)
local stop_claim_button=make("TextButton",hives,{
    Size=UDim2.new(1,-6,0,38),
    BackgroundColor3=colors.disabled,
    TextColor3=colors.text,
    Text="CANCEL HIVE NAVIGATION",
    Font=Enum.Font.GothamMedium,
    TextSize=12
})
rounded(stop_claim_button,8)
stop_claim_button.Activated:Connect(function()
    stop_hive_claim()
    local character=player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if humanoid and root then humanoid:MoveTo(root.Position) end
end)
toggle(farming,"Auto convert","convert")
do
    local S=session.supplies
    local function button(parent,text)
        local b=make("TextButton",parent,{Text=text,Size=UDim2.new(1,-6,0,40),TextSize=12,
            BackgroundColor3=colors.card,TextColor3=colors.text,Font=Enum.Font.GothamMedium,BorderSizePixel=0})
        rounded(b,9)
        return b
    end
    local header=button(farming,"Consumables & field boosts  +")
    local panel=make("Frame",farming,{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,Visible=false})
    panel:SetAttribute("AriesPage",true)
    make("UIListLayout",panel,{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder})
    header.Activated:Connect(function()
        panel.Visible=not panel.Visible
        header.Text="Consumables & field boosts  "..(panel.Visible and "−" or "+")
    end)
    local _,info=card(panel,"",94)
    info.TextSize=11
    function S.render()
        if not panel.Visible then return end
        info.Text=(settings.auto_supplies and S.status or "Consumables off").."\n"..
            (settings.auto_boost and S.fieldStatus or "Field boosts off").."\n"..(S.last or "No attempts yet")
    end
    local function choice(key,title,values,byIndex)
        local b=button(panel,"")
        local function sync()
            b.Text=title.."  ·  "..tostring(byIndex and values[settings[key]] or settings[key])
        end
        b.Activated:Connect(function()
            local i=byIndex and settings[key] or table.find(values,settings[key]) or 0
            i=i%#values+1
            settings[key]=byIndex and i or values[i]
            config_store.changed(true)
            sync()
        end)
        sync()
    end
    local reserves={0,1,3,5,10,15,20,25,50,100,250,500,1000}
    toggle(panel,"Manage selected field boost","auto_boost")
    card(panel,"Try a matching dispenser first, then dice, then Glitter. Keep farming the selected field. Dice limits reset when Auto farm starts.",82)
    toggle(panel,"Travel to blue or mixed field booster","use_booster")
    choice("dice_type","Dice",S.dice,true)
    choice("dice_limit","Maximum rolls per run",{1,2,3,5,10,15,20})
    choice("keep_dice","Keep dice in reserve",reserves)
    toggle(panel,"Use Glitter in selected field","use_glitter")
    choice("keep_glitter","Keep Glitter in reserve",reserves)
    toggle(panel,"Maintain selected consumables","auto_supplies")
    card(panel,"Enable each item separately. Tap a reserve to change it. Aries needs a visible item control or assigned hotbar slot.",70)
    for _,item in ipairs(S.items) do
        if item[1]~="glitter" then
            toggle(panel,item[2],"use_"..item[1])
            choice("keep_"..item[1],"Keep "..item[2].." in reserve",reserves)
        end
    end
end
toggle(tokens,"Collect bee tokens","tokens")
toggle(tokens,"Token priorities","token_priorities")
local _,token_live=card(tokens,"Tokens: Idle",64)
token_live.TextWrapped=true
do
    local layout=tokens:FindFirstChildOfClass("UIListLayout")
    layout.SortOrder=Enum.SortOrder.LayoutOrder
    local order=-100
    for _,child in ipairs(tokens:GetChildren()) do
        if child:IsA("GuiObject") then child.LayoutOrder=order;order+=1 end
    end
    local search=make("TextBox",tokens,{
        LayoutOrder=-50,Size=UDim2.new(1,-6,0,38),
        BackgroundColor3=colors.card,TextColor3=colors.text,
        PlaceholderColor3=colors.muted,PlaceholderText="Search bee tokens",
        Text="",ClearTextOnFocus=false,TextSize=13,Font=Enum.Font.GothamMedium
    })
    rounded(search,7)
    local filter=make("TextButton",tokens,{
        LayoutOrder=-49,Size=UDim2.new(1,-6,0,38),
        BackgroundColor3=colors.card,TextColor3=colors.text,
        Font=Enum.Font.GothamMedium,TextSize=12,Text="All bee tokens  v",AutoButtonColor=false
    })
    rounded(filter,7)
    local categories={"All bee tokens","Boosts","Bombs & marks","Bee abilities","Morphs","Bee gifts"}
    local category_index=1
    local rows={}
    local built=false
    local drag=nil
    local function end_drag()
        if not drag then return end
        tokens.ScrollingEnabled=drag.was_scrolling
        drag=nil
        if config_store.dirty then config_store.flush(false) end
    end
    local function update_drag(x)
        if not drag then return end
        local track=drag.track
        local fraction=math.clamp((x-track.AbsolutePosition.X)/math.max(1,track.AbsoluteSize.X),0,1)
        drag.set(math.floor(1+199*fraction+.5))
    end
    local changed=UIS.InputChanged:Connect(function(input)
        if drag and ((drag.touch and input==drag.input)
            or (not drag.touch and input.UserInputType==Enum.UserInputType.MouseMovement)) then
            update_drag(input.Position.X)
        end
    end)
    local ended=UIS.InputEnded:Connect(function(input)
        if drag and (input==drag.input or (not drag.touch and input.UserInputType==Enum.UserInputType.MouseButton1)) then
            end_drag()
        end
    end)
    local function refresh_visibility()
        end_drag()
        local query=search.Text:lower()
        local category=categories[category_index]
        for _,row in ipairs(rows) do
            local entry=row.entry
            local matches=category=="All bee tokens" or entry[3]==category
            local text_match=query=="" or entry[2]:lower():find(query,1,true) or entry[1]:find(query,1,true)
            row.frame.Visible=matches and not not text_match
        end
    end
    local function append_row(entry,index)
        local id,name=entry[1],entry[2]
        local frame,text=card(tokens,name,88)
        frame.LayoutOrder=index
        text.Position=UDim2.fromOffset(52,0)
        text.Size=UDim2.new(1,-112,0,44)
        text.TextSize=12
        text.TextWrapped=true
        local icon=make("ImageLabel",frame,{
            Name="TokenIcon",Position=UDim2.fromOffset(8,5),
            Size=UDim2.fromOffset(38,38),BackgroundTransparency=1,
            Image="rbxassetid://"..id,ScaleType=Enum.ScaleType.Fit,Active=false
        })
        local fallback=make("TextLabel",frame,{
            Position=icon.Position,Size=icon.Size,BackgroundTransparency=1,
            Text="?",Font=Enum.Font.Code,TextSize=17,TextColor3=colors.muted,
            Active=false,Visible=not icon.IsLoaded
        })
        icon:GetPropertyChangedSignal("IsLoaded"):Connect(function()
            fallback.Visible=not icon.IsLoaded
        end)
        local value=make("TextBox",frame,{
            Position=UDim2.new(1,-55,0,7),Size=UDim2.fromOffset(46,30),
            BackgroundColor3=colors.background,TextColor3=colors.text,
            Font=Enum.Font.Code,TextSize=14,ClearTextOnFocus=false,
            Text=tostring(token_priority[id])
        })
        rounded(value,6)
        local hit=make("TextButton",frame,{
            Position=UDim2.fromOffset(14,45),Size=UDim2.new(1,-84,0,36),
            BackgroundTransparency=1,Text="",AutoButtonColor=false,Active=true
        })
        local track=make("Frame",hit,{
            Position=UDim2.new(0,0,.5,-3),Size=UDim2.new(1,0,0,6),
            BackgroundColor3=colors.disabled,BorderSizePixel=0,Active=false
        })
        rounded(track,4)
        local fill=make("Frame",track,{
            Size=UDim2.fromScale(0,1),BackgroundColor3=colors.accent,BorderSizePixel=0,Active=false
        })
        rounded(fill,4)
        local knob=make("Frame",track,{
            AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(0,.5),
            Size=UDim2.fromOffset(19,19),BackgroundColor3=colors.accent,BorderSizePixel=0,Active=false
        })
        rounded(knob,10)
        make("UIStroke",knob,{Color=colors.card,Thickness=2})
        local enabled=make("TextButton",frame,{
            Position=UDim2.new(1,-55,0,46),Size=UDim2.fromOffset(46,28),
            TextSize=11,Font=Enum.Font.GothamMedium,AutoButtonColor=false
        })
        rounded(enabled,6)
        local function refresh()
            local weight=token_priority[id]
            local fraction=math.clamp((weight-1)/199,0,1)
            if not value:IsFocused() then value.Text=tostring(weight) end
            fill.Size=UDim2.fromScale(fraction,1)
            knob.Position=UDim2.fromScale(fraction,.5)
            local active=token_enabled[id]
            enabled.Text=active and "ON" or "OFF"
            enabled.BackgroundColor3=active and colors.accent or colors.disabled
            enabled.TextColor3=active and colors.background or colors.text
            text.TextColor3=active and colors.text or colors.muted
            icon.ImageTransparency=active and 0 or .45
            fill.BackgroundColor3=active and colors.accent or colors.muted
            knob.BackgroundColor3=fill.BackgroundColor3
        end
        if entry.locked then
            value.TextEditable=false
            value.ClearTextOnFocus=false
            hit.Visible=false
            text.Text=name.." (locked)"
        end
        local function set_weight(weight)
            if entry.locked then return end
            local next_weight=math.clamp(math.floor(weight+.5),1,200)
            if token_priority[id]~=next_weight then
                token_priority[id]=next_weight
                config_store.changed(false)
            end
            refresh()
        end
        hit.InputBegan:Connect(function(input)
            local touch=input.UserInputType==Enum.UserInputType.Touch
            if not touch and input.UserInputType~=Enum.UserInputType.MouseButton1 then return end
            if drag then return end
            if value:IsFocused() then value:ReleaseFocus() end
            drag={input=input,touch=touch,track=track,set=set_weight,was_scrolling=tokens.ScrollingEnabled}
            tokens.ScrollingEnabled=false
            update_drag(input.Position.X)
        end)
        value.FocusLost:Connect(function()
            local n=tonumber(value.Text)
            if n and n==n and math.abs(n)<math.huge then set_weight(n) end
            value.Text=tostring(token_priority[id])
        end)
        enabled.Activated:Connect(function()
            token_enabled[id]=not token_enabled[id]
            config_store.changed(true)
            refresh()
        end)
        refresh()
        rows[index]={entry=entry,frame=frame,refresh=refresh}
    end
    local function build_rows()
        if built then return end
        built=true
        for index,entry in ipairs(token_entries) do append_row(entry,index) end
        refresh_visibility()
    end
    filter.Activated:Connect(function()
        category_index=category_index%#categories+1
        filter.Text=categories[category_index].."  v"
        refresh_visibility()
    end)
    search:GetPropertyChangedSignal("Text"):Connect(refresh_visibility)
    tokens:GetPropertyChangedSignal("Visible"):Connect(function()
        if tokens.Visible then build_rows();for _,row in ipairs(rows) do row.refresh() end else end_drag() end
    end)
    main:GetPropertyChangedSignal("Visible"):Connect(function()
        if not main.Visible then end_drag() end
    end)
    gui.Destroying:Connect(function()
        end_drag()
        changed:Disconnect()
        ended:Disconnect()
    end)
end
toggle(quests,"Auto Quests (UI only)","quests")
do
    local _,state=card(config,"Config: "..config_store.status,58)
    local _,info=card(config,"Preferences auto-save on this device. Auto Farm and Digging Test start off; hive claiming runs once.",64)
    info.TextColor3=colors.muted
    info.TextSize=12
    local save=make("TextButton",config,{
        Size=UDim2.new(1,-6,0,44),BackgroundColor3=colors.accent,
        TextColor3=colors.background,Font=Enum.Font.GothamBold,TextSize=12,
        Text="Save configuration now",BorderSizePixel=0
    })
    rounded(save,9)
    save.Activated:Connect(function()
        config_store.flush(true)
        state.Text="Config: "..config_store.status
    end)
    task.spawn(function()
        while session.active and gui.Parent do
            -- Retry a failed write at a low rate; no per-frame disk writes.
            if config_store.dirty and not config_store.scheduled then config_store.flush(false) end
            if config.Visible then state.Text="Config: "..config_store.status end
            task.wait(3)
        end
    end)
end
local terminate_settings=make("TextButton",options,{
    Size=UDim2.new(1,-6,0,44),
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    Text="TERMINATE ARIES",
    Font=Enum.Font.GothamBold,
    TextSize=12
})
rounded(terminate_settings,9)
terminate_settings.Activated:Connect(stop_aries)
local launcher=make("TextButton",gui,{
    Position=UDim2.fromOffset(14,65),
    Size=UDim2.fromOffset(84,36),
    Text="[A] ARIES",TextSize=12,
    Font=Enum.Font.GothamBold,BorderSizePixel=0,
    BackgroundColor3=colors.accent,
    TextColor3=colors.background
})
rounded(launcher,12)
make("UIStroke",launcher,{Color=colors.border,Thickness=1})
launcher.Activated:Connect(function()
    main.Visible=not main.Visible
    if main.Visible then facing.release();release_touch() end
end)
close.Activated:Connect(function() main.Visible=false end)
local dragging,origin,starting
header.InputBegan:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1
        or input.UserInputType==Enum.UserInputType.Touch then
        dragging=input
        origin=input.Position
        starting=main.Position
    end
end)
local movement=UIS.InputChanged:Connect(function(input)
    if dragging and (input==dragging or
        (dragging.UserInputType==Enum.UserInputType.MouseButton1
        and input.UserInputType==Enum.UserInputType.MouseMovement)) then
        local delta=input.Position-origin
        main.Position=UDim2.new(
            starting.X.Scale,starting.X.Offset+delta.X,
            starting.Y.Scale,starting.Y.Offset+delta.Y
        )
    end
end)
local release=UIS.InputEnded:Connect(function(input)
    if input==dragging then dragging=nil end
end)
gui.Destroying:Connect(function()
    session.stopAntiAFK()
    config_store.close()
    route_cache.clear()
    release_touch()
    stop_dig_test()
    cancel_navigation()
    stop_farming()
    stop_hive_claim()
    cancel_selection()
    movement:Disconnect()
    release:Disconnect()
end)
local started=os.clock()
select_page("Home")
farm_region.trackCoconuts(gui)
claim_hive(true)
task.spawn(function()
    while gui.Parent and session.active do
        local pollen,capacity,honey
        if session.metrics.running or main.Visible then
            pollen,capacity,honey=backpack_stats()
            session.metrics.tick(pollen,honey)
        end
        if not main.Visible then
            task.wait(.25)
            continue
        end
        local seconds=math.floor(os.clock()-started)
        timer.Text=string.format("Session: %02d:%02d:%02d",
            math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
        status.Text="Navigation: "..navigation_status
        nav_live.Text="Navigation: "..navigation_status
        nav_detail_live.Text=navigation_detail.."\nPrepared routes: "..route_cache.stats.prepared..
            " | Cache hits: "..route_cache.stats.hits..(route_cache.warming and " | Planning next leg" or "")..
            "\nPlans: "..route_cache.stats.plans.." | Replans: "..route_cache.stats.replans.." | Stalls: "..route_cache.stats.stalls
        selected_field_status.Text="Field: "..settings.field
        farm_status_label.Text="Farming: "..farm_status
        farm_state_live.Text="Farming: "..farm_status
        hive_status_label.Text="Hive: "..hive_status
        if farming.Visible then session.supplies.render() end
        local function number_text(n) return n~=nil and string.format("%.0f",n) or "unavailable" end
        honey_label.Text=number_text(honey)
        pollen_label.Text=number_text(pollen).." / "..number_text(capacity)
        local track=pollen_label.Parent:FindFirstChild("CapacityTrack")
        local fill=track and track:FindFirstChild("Fill")
        if fill then
            fill.Size=UDim2.fromScale(pollen and capacity and capacity>0 and math.clamp(pollen/capacity,0,1) or 0,1)
        end
        dig_live.Text="Dig test: "..dig_status
        dig_scan_live.Text=dig_inventory
        if settings.dig_test then
            farm_status_label.Text="Dig test: "..dig_status
        end
        cycle_label.Text="Farm cycles: "..farm_cycles.." | Collector activations: "..farm_attempts
        token_live.Text="Tokens: "..token_status.." | Visits: "..farm_token_visits
        for _,sync in pairs(toggle_views) do sync() end
        task.wait(.25)
    end
end)
