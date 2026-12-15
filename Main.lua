-- Luau | Main.lua | Roblox client | BSSR remake navigation prototype
-- Requires Workspace.Zones.Flowers; map compatibility outside the remake is unverified.
local Players=game:GetService("Players")
local PathfindingService=game:GetService("PathfindingService")
local RunService=game:GetService("RunService")
local TweenService=game:GetService("TweenService")
local UIS=game:GetService("UserInputService")
local player=Players.LocalPlayer
if not player then
    local until_time=os.clock()+15
    repeat task.wait(.1);player=Players.LocalPlayer until player or os.clock()>=until_time
end
assert(player,"LocalPlayer unavailable")
local pg=player:WaitForChild("PlayerGui",15)
assert(pg,"PlayerGui unavailable")
-- Make script instances independently stoppable across reloads.
local shared_env=(_G or {})
pcall(function()
    if type(getgenv)=="function" then shared_env=getgenv() end
end)
local old_session=shared_env.AriesSession
if type(old_session)=="table" and type(old_session.stop)=="function" then
    pcall(old_session.stop)
end
local session={active=true,startup_stage="initializing"}
shared_env.AriesSession=session
print("[zxcghoul] Session initialized")
-- Local bounded recorder: no network requests, global logs or account data.
do
    local D={enabled=true,capacity=2400,buffer={},head=1,count=0,total=0,dropped=0,started=os.clock(),schema=1,build="zxcghoul-navigation-7",exports=0}
    session.diagnostics=D
    local function redact(str,needle)
        if type(needle)~="string" or #needle<2 then return str end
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
            str=str:gsub("https?://[^%s]+","[url]")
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
local settings={farming=false,dig_test=false,field=field_names[field_index],jump_routes=true,cannon_routes=true,convert=true,tokens=true,token_priorities=true,anchor=true,sprinklers=true,quadrant=0,sprinkler_type="Auto",face_bubbles=true,face_balloons=true,planters=false,planter_travel=false,quests=false}
-- Local, versioned preferences. Never execute configuration as Lua.
-- Keep farming, digging and planter jobs off on startup; hive claiming is the one startup action.
-- Planter automation and cross-field travel require explicit opt-in each session.
local config_store={schema=1,status="Defaults",dirty=false,scheduled=false,closed=false}
do
    local C=config_store
    local http=game:GetService("HttpService")
    local filename="Aries_config_"..tostring(player.UserId)..".json"
    local backup=filename..".bak"
    local allowed={"jump_routes","cannon_routes","convert","tokens","token_priorities","anchor","sprinklers","face_bubbles","face_balloons","quests"}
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
        if type(saved.quadrant)=="number" and saved.quadrant>=0 and saved.quadrant<=4 and saved.quadrant%1==0 then
            settings.quadrant=saved.quadrant
        end
        if table.find(sprinkler_types,saved.sprinkler_type) then settings.sprinkler_type=saved.sprinkler_type end
    end
    function C.settings_snapshot()
        local out={field=settings.field,quadrant=settings.quadrant,sprinkler_type=settings.sprinkler_type}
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
session.startup_stage="creating interface"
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
        Text="[Z]",TextSize=16,Font=Enum.Font.Code,BorderSizePixel=0,Active=false
    })
    rounded(mark,10)
    make("Frame",header,{
        Position=UDim2.new(0,0,1,-1),Size=UDim2.new(1,0,0,1),
        BackgroundColor3=colors.border,BorderSizePixel=0
    })
end
local title=label(header,"zxcghoul",UDim2.new(1,-174,1,0))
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
local version=label(sidebar,"Nav test 7",UDim2.new(1,-20,0,20))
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
    local order=({Dashboard=1,Farming=2,Tokens=3,Planters=4,Hive=5,Quests=6,Settings=7,Config=8,Diagnostics=9})[name] or 9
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
local navigation_detail="Select a field and tap Walk"
local route_cache={busy=false,epoch=0,warming=false,stats={hits=0,prepared=0,plans=0,replans=0,stalls=0}}
function route_cache.clear() route_cache.epoch+=1 end
function route_cache.stop_motion()
    local motion=route_cache.motion
    if not motion then return end
    route_cache.motion=nil
    if motion.connection then motion.connection:Disconnect() end
    if motion.bound then pcall(function() RunService:UnbindFromRenderStep("AriesNativeMovement") end) end
    if motion.humanoid.Parent then pcall(function() motion.humanoid:Move(Vector3.zero,false) end) end
end
local function cancel_navigation()
    if route_cache.busy then session.diagnostics.record("navigation","cancel",{generation=generation,status=navigation_status}) end
    generation+=1
    route_cache.stop_motion()
    if route_cache.busy then navigation_status="Cancelled" end
    route_cache.busy=false
    route_cache.deadline=nil
    local character=player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if humanoid and root then humanoid:MoveTo(root.Position) end
end

local function normalize_name(value)
    return string.lower(value):gsub("[^%a%d]","")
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
        for _,name in ipairs({"FlowerZones","FieldZones","Fields","Flowers"}) do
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

-- Native baseline: no grid search, custom ramp detection or checkpoints.
local function field_destinations(target,character,root,exact)
    local cf,size=zone_bounds(target)
    local params=ground_params(character,root)
    local origin=root.Position
    local support=workspace:Raycast(origin,Vector3.new(0,-10,0),params)
    local height=support and math.clamp(origin.Y-support.Position.Y,2,4.5) or 3
    local points,seen={},{}
    local function add(x,z)
        local p=cf:PointToWorldSpace(Vector3.new(x,0,z))
        local key=math.floor(p.X*2+.5)..":"..math.floor(p.Z*2+.5)
        if seen[key] then return end
        seen[key]=true
        local rise=math.max(8,size.Y*.5+5)
        local function usable(hit)
            return hit and hit.Normal.Y>=.45 and not decorative_surface(hit.Instance)
                and math.abs(hit.Position.Y-cf.Position.Y)<=math.max(6,size.Y*.5+3)
        end
        local hit=workspace:Raycast(p+Vector3.new(0,3,0),Vector3.new(0,-(size.Y*.5+10),0),params)
        if not usable(hit) then hit=workspace:Raycast(p+Vector3.new(0,rise,0),Vector3.new(0,-rise-size.Y*.5-8,0),params) end
        if usable(hit) then
            points[#points+1]=hit.Position+Vector3.new(0,height,0)
        end
    end
    if exact then
        add(0,0)
        if #points==0 then points[1]=cf.Position+Vector3.new(0,math.min(size.Y*.5,3)+height,0) end
    else
        local q=cf:PointToObjectSpace(origin)
        local x,z=math.max(0,size.X*.5-3),math.max(0,size.Z*.5-3)
        local px,pz=math.clamp(q.X,-x,x),math.clamp(q.Z,-z,z)
        add(px,pz);add(x,pz);add(-x,pz);add(px,z);add(px,-z);add(0,0)
        add(x*.65,0);add(-x*.65,0);add(0,z*.65);add(0,-z*.65)
        table.sort(points,function(a,b) return (a-origin).Magnitude<(b-origin).Magnitude end)
        if #points==0 then points[1]=cf.Position end
    end
    return points,cf,size
end

-- Only used as a local recovery when the engine reports NoPath. Verify
-- a short, nearly level walking corridor, not a route over ramps or gaps.
function route_cache.local_clear(root,point,params)
    local origin=root.Position
    local delta=point-origin
    local flat=Vector3.new(delta.X,0,delta.Z)
    if flat.Magnitude<.5 or flat.Magnitude>48 or math.abs(delta.Y)>3 then return false end
    local floor=workspace:Raycast(origin,Vector3.new(0,-8,0),params)
    if not floor or floor.Normal.Y<.9 or decorative_surface(floor.Instance) then return false end
    local height=math.clamp(origin.Y-floor.Position.Y,2,4.5)
    local side=Vector3.new(-flat.Z,0,flat.X).Unit
    local previous=floor.Position
    local count=math.ceil(flat.Magnitude/1.5)
    for i=1,count do
        local p=origin:Lerp(point,i/count)
        local expected=p.Y-height
        local center
        for _,offset in ipairs({0,-1.25,1.25}) do
            local sample=Vector3.new(p.X,expected+1.5,p.Z)+side*offset
            local hit=workspace:Raycast(sample,Vector3.new(0,-3,0),params)
            if not hit or hit.Normal.Y<.9 or decorative_surface(hit.Instance)
                or math.abs(hit.Position.Y-expected)>1.1 then return false end
            if offset==0 then center=hit.Position end
        end
        if math.abs(center.Y-previous.Y)>.8 then return false end
        if workspace:Blockcast(CFrame.new(previous+Vector3.new(0,height+.3,0)),
            Vector3.new(2.4,2.5,2.4),center-previous,params) then return false end
        previous=center
    end
    return true
end

-- Native ComputeAsync can reject positions near solid geometry. Preserve
-- normal character-root origins; retry with separately measured floor points.
function route_cache.endpoint(point,params)
    local hit=workspace:Raycast(point+Vector3.new(0,.5,0),Vector3.new(0,-8,0),params)
    if hit and hit.Normal.Y>=.45 and not decorative_surface(hit.Instance) then
        return hit.Position+Vector3.new(0,.5,0)
    end
    return point
end

local function navigation_active(current,humanoid)
    return current==generation and session.active and humanoid.Parent==player.Character and humanoid.Health>0
        and (not route_cache.busy or not route_cache.deadline or os.clock()<route_cache.deadline)
end

local function at_position(root,point,radius)
    local d=root.Position-point
    return Vector2.new(d.X,d.Z).Magnitude<=radius and math.abs(d.Y)<=4.5
end

-- One directional movement owner. Standard Humanoid physics and collisions.
function route_cache.drive(humanoid,root,goals,current,abort,arrival,deadline,final_radius,final_vertical,source)
    if #goals==0 or not navigation_active(current,humanoid) then return false,"Cancelled or empty route" end
    route_cache.stop_motion()
    local motion={humanoid=humanoid,direction=Vector3.zero,current=current}
    route_cache.motion=motion
    local function valid()
        return route_cache.motion==motion and navigation_active(current,humanoid)
            and root.Parent==humanoid.Parent and not root.Anchored and humanoid.WalkSpeed>0
    end
    local index=1
    local previous=root.Position
    local best=math.huge
    local progressed=os.clock()
    local jumped=false
    local jump_at=nil
    local air_at=nil
    local last_status=0
    local terrain=source=="terrain_graph"
    local ok,reached,reason=xpcall(function()
        local function apply()
            if not valid() then return end
            local moved,move_err=pcall(function() humanoid:Move(motion.direction,false) end)
            if not moved then motion.error=tostring(move_err) end
        end
        local bound,bind_err=pcall(function()
            RunService:BindToRenderStep("AriesNativeMovement",Enum.RenderPriority.Input.Value+1,apply)
        end)
        motion.bound=bound
        if not bound then
            motion.connection=RunService.Heartbeat:Connect(apply)
            session.diagnostics.record("movement","render_fallback",{reason=tostring(bind_err)})
        end
        session.diagnostics.record("movement","controller_ready",{mode=bound and "render" or "heartbeat"})
        while valid() and os.clock()<deadline do
            if motion.error then return false,"Movement API: "..motion.error end
            if abort and abort(index) then return false,"Cancelled or blocked" end
            if arrival and arrival() then return true,"Destination reached" end
            local now=os.clock()
            local goal=goals[index]
            local position=root.Position
            local offset=goal.point-position
            local delta=Vector2.new(offset.X,offset.Z)
            local distance=delta.Magnitude
            local vertical=math.abs(offset.Y)
            local incoming=Vector2.new(goal.point.X-previous.X,goal.point.Z-previous.Z)
            local velocity=root.AssemblyLinearVelocity
            local is_final=index==#goals
            local radius=is_final and (final_radius or 1.5) or (terrain and 1 or 1.15)
            local vertical_limit=is_final and (final_vertical or 4) or (terrain and 2.8 or 4.5)
            local passed=false
            if not is_final and not goal.jump and incoming.Magnitude>.1 then
                local axis=incoming.Unit
                local forward=Vector2.new(velocity.X,velocity.Z):Dot(axis)
                local next_delta=goals[index+1].point-goal.point
                local outgoing=Vector2.new(next_delta.X,next_delta.Z)
                local straight=outgoing.Magnitude>.1 and outgoing.Unit:Dot(axis)>.85 and not goals[index+1].jump
                local lead=straight and math.clamp(forward*.08,.65,terrain and 1.5 or 2.1) or (terrain and .25 or .65)
                local along=delta:Dot(axis)
                local lateral=(delta-axis*along).Magnitude
                passed=along<=lead and lateral<=(terrain and 1 or 1.5) and distance<=(terrain and 2.5 or 4) and vertical<=vertical_limit
            end
            if goal.jump and not jumped then
                if not settings.jump_routes then return false,"Jump disabled" end
                if humanoid.FloorMaterial~=Enum.Material.Air then
                    humanoid.Jump=true;jumped=true;jump_at=now
                end
            end
            local jump_ready=not goal.jump or (jumped and now-(jump_at or now)>.12)
            if jump_ready and ((distance<=radius and vertical<=vertical_limit) or passed) then
                if is_final then
                    if not arrival or arrival() then return true,"Waypoint reached" end
                    return false,"Endpoint reached outside destination"
                end
                previous=goal.point
                index+=1
                best=math.huge;progressed=now;jumped=false;jump_at=nil
                local next_offset=goals[index].point-root.Position
                local flat=Vector3.new(next_offset.X,0,next_offset.Z)
                motion.direction=flat.Magnitude>.05 and flat.Unit or Vector3.zero
            else
                local flat=Vector3.new(offset.X,0,offset.Z)
                motion.direction=flat.Magnitude>.05 and flat.Unit or Vector3.zero
                if distance+vertical*.25<best-.3 then
                    best=distance+vertical*.25;progressed=now
                end
                if humanoid.FloorMaterial==Enum.Material.Air and velocity.Y< -12 then
                    air_at=air_at or now
                    if now-air_at>.65 and position.Y<goal.point.Y-7 then
                        session.diagnostics.record("movement","unexpected_drop",{generation=current,index=index,position=session.diagnostics.vec(position),goal=session.diagnostics.vec(goal.point)})
                        return false,"Unexpected drop"
                    end
                else air_at=nil end
                local stall_limit=math.clamp(1.8+12/math.max(humanoid.WalkSpeed,1),2.4,5)
                if humanoid.FloorMaterial==Enum.Material.Air then stall_limit+=1 end
                if now-progressed>stall_limit then
                    route_cache.stats.stalls+=1
                    session.diagnostics.record("movement","stall",{generation=current,index=index,position=session.diagnostics.vec(position),goal=session.diagnostics.vec(goal.point),horizontal=distance,vertical=vertical,source=source})
                    return false,"No waypoint progress"
                end
            end
            if now-last_status>.25 then
                last_status=now
                navigation_detail=(terrain and "Terrain" or "Native").." controller | Waypoint "..index.."/"..#goals
            end
            RunService.Heartbeat:Wait()
        end
        return false,"Movement cancelled or timed out"
    end,session.diagnostics.trace("native_controller"))
    if route_cache.motion==motion then route_cache.stop_motion() end
    if not ok then return false,tostring(reached) end
    return reached,reason
end

local function walk_segment(humanoid,root,point,current,timeout,blocked,vertical_tolerance)
    return route_cache.drive(humanoid,root,{{point=point,jump=false}},current,blocked,nil,
        os.clock()+timeout,1.7,vertical_tolerance or 4,"local")
end

local function follow_field_path(path,humanoid,root,destination,current,abort,arrival)
    local waypoints=path:GetWaypoints()
    if #waypoints==0 then return false,"Empty path" end
    local params=ground_params(humanoid.Parent,root)
    local support=workspace:Raycast(root.Position,Vector3.new(0,-10,0),params)
    local height=support and math.clamp(root.Position.Y-support.Position.Y,2,4.5) or 3
    local goals={}
    for _,wp in ipairs(waypoints) do
        local floor=workspace:Raycast(wp.Position+Vector3.new(0,1,0),Vector3.new(0,-5,0),params)
        if floor and decorative_surface(floor.Instance) then return false,"Decorative surface" end
        goals[#goals+1]={point=floor and floor.Position+Vector3.new(0,height,0) or wp.Position,jump=wp.Action==Enum.PathWaypointAction.Jump}
    end
    local blocked={}
    local connection=path.Blocked:Connect(function(index)
        blocked[index]=true
        session.diagnostics.record("path","blocked",{generation=current,index=index})
    end)
    local function interrupted(index)
        return (abort and abort()) or blocked[index]==true
    end
    local length=0
    local previous=root.Position
    for _,goal in ipairs(goals) do length+=(goal.point-previous).Magnitude;previous=goal.point end
    local deadline=math.min(os.clock()+math.clamp(length/math.max(humanoid.WalkSpeed,1)*2+8,12,100),route_cache.deadline or math.huge)
    session.diagnostics.record("path","follow_start",{generation=current,total=#goals,length=length,destination=session.diagnostics.vec(destination),controller="Humanoid.Move"})
    local reached,reason=route_cache.drive(humanoid,root,goals,current,interrupted,arrival,deadline,2,4,"native_path")
    connection:Disconnect()
    session.diagnostics.record("path","follow_end",{generation=current,ok=reached,reason=reason,position=session.diagnostics.vec(root.Position)})
    return reached,reason
end

local function stage_native(humanoid,root,point,current,wide,abort)
    if not navigation_active(current,humanoid) or (abort and abort()) then return false end
    if at_position(root,point,2) then return true end
    route_cache.stats.plans+=1
    local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=settings.jump_routes,WaypointSpacing=6})
    local computed=session.diagnostics.compute(path,root.Position,point,"local_native")
    local reached=false
    if computed and path.Status==Enum.PathStatus.Success and navigation_active(current,humanoid) and not (abort and abort()) then
        reached=follow_field_path(path,humanoid,root,point,current,abort)
    end
    path:Destroy()
    return reached
end

-- Independent, lazy 3D surface graph. Unlike the connector probe, this
-- planner does not require ANY successful native path before walking.
-- Each edge is sampled against actual collidable terrain and body clearance.
function route_cache.terrain_plan(humanoid,root,cf,size,exact,params,active,step_size,budget)
    local origin=root.Position
    local floor=workspace:Raycast(origin,Vector3.new(0,-10,0),params)
    if not floor or decorative_surface(floor.Instance) then return nil,"No start surface" end
    local height=math.clamp(origin.Y-floor.Position.Y,2,4.5)
    step_size=step_size or 4
    local slope=math.tan(math.rad(math.clamp(humanoid.MaxSlopeAngle,20,50)))
    local started=os.clock()
    local deadline=math.min(started+(budget or 8),route_cache.deadline or math.huge)
    local dx=math.max(0,size.X*.5-3)
    local dz=math.max(0,size.Z*.5-3)
    local max_distance=math.min(420,math.max(100,(origin-cf.Position).Magnitude+90))
    local dirs={{1,0},{0,1},{-1,0},{0,-1},{1,1},{-1,1},{-1,-1},{1,-1}}
    local stats={expanded=0,edges=0,accepted=0,support=0,grade=0,collision=0,side=0,dominated=0,spacing=step_size,min_y=floor.Position.Y,max_y=floor.Position.Y}
    local closest=math.huge
    local closest_point=floor.Position
    local best_vertical=math.abs(floor.Position.Y-cf.Position.Y)
    local function heuristic(p)
        local q=cf:PointToObjectSpace(p)
        local x=exact and math.max(0,math.abs(q.X)-2) or math.max(0,math.abs(q.X)-dx)
        local z=exact and math.max(0,math.abs(q.Z)-2) or math.max(0,math.abs(q.Z)-dz)
        local y=math.max(0,math.abs(p.Y-(cf.Position.Y+height))-3)
        -- Favor reaching the correct level, not merely the X/Z footprint.
        return math.sqrt(x*x+z*z)+2.5*y
    end
    local function goal(p)
        local q=cf:PointToObjectSpace(p)
        if exact then
            return Vector2.new(q.X,q.Z).Magnitude<=3 and math.abs(p.Y-cf.Position.Y)<=math.max(6,size.Y*.5+4)
        end
        return math.abs(q.X)<=dx and math.abs(q.Z)<=dz
            and math.abs(q.Y)<=math.max(6,size.Y*.5+3)
            and math.abs(p.Y-height-cf.Position.Y)<=math.max(5,size.Y*.5+3)
    end
    local function key(ix,iz,y)
        return ix..":"..iz..":"..math.floor(y/1.5+.5)
    end
    local function edge(from,tx,tz)
        stats.edges+=1
        local d=Vector3.new(tx-from.X,0,tz-from.Z)
        local distance=d.Magnitude
        if distance<.05 then return from end
        local side=Vector3.new(-d.Z,0,d.X).Unit
        local samples=math.ceil(distance/1.75)
        local previous=from
        for i=1,samples do
            local p=from+d*(i/samples)
            local hit=workspace:Raycast(Vector3.new(p.X,previous.Y+2.7,p.Z),Vector3.new(0,-5.4,0),params)
            if not hit or hit.Normal.Y<.55 or decorative_surface(hit.Instance) then stats.support+=1;return nil end
            local change=hit.Position-previous
            local horizontal=Vector2.new(change.X,change.Z).Magnitude
            if math.abs(change.Y)>math.min(2.1,horizontal*slope+.4) then stats.grade+=1;return nil end
            for _,sign in ipairs({-1,1}) do
                local offset=side*1.1*sign
                local y=-(hit.Normal.X*offset.X+hit.Normal.Z*offset.Z)/hit.Normal.Y
                local expected=hit.Position+offset+Vector3.new(0,y,0)
                local lateral=workspace:Raycast(expected+Vector3.new(0,1.45,0),Vector3.new(0,-2.9,0),params)
                if not lateral or lateral.Normal.Y<.5 or decorative_surface(lateral.Instance)
                    or math.abs(lateral.Position.Y-expected.Y)>1.15 then stats.side+=1;return nil end
            end
            if workspace:Blockcast(CFrame.new(previous+Vector3.new(0,height+.45,0)),
                Vector3.new(2.4,2.4,2.4),change,params) then stats.collision+=1;return nil end
            previous=hit.Position
        end
        stats.accepted+=1
        return previous
    end
    -- Binary heap; immutable queue entries let us discard stale costs.
    local heap={}
    local function push(node)
        local i=#heap+1
        while i>1 do
            local parent=math.floor(i/2)
            if heap[parent].f<=node.f then break end
            heap[i]=heap[parent];i=parent
        end
        heap[i]=node
    end
    local function pop()
        local first=heap[1]
        local last=table.remove(heap)
        if #heap>0 then
            local i=1
            while i*2<=#heap do
                local child=i*2
                if child<#heap and heap[child+1].f<heap[child].f then child+=1 end
                if heap[child].f>=last.f then break end
                heap[i]=heap[child];i=child
            end
            heap[i]=last
        end
        return first
    end
    local start={ix=0,iz=0,p=floor.Position,g=0}
    start.key=key(0,0,start.p.Y)
    local weight=step_size>=6 and 1.9 or 1.5
    start.f=heuristic(start.p+Vector3.new(0,height,0))*weight
    local best={[start.key]=start}
    push(start)
    local found
    session.diagnostics.record("path","terrain_start",{origin=session.diagnostics.vec(origin),floor=session.diagnostics.vec(floor.Position),target=session.diagnostics.vec(cf.Position),spacing=step_size,
        floor_name=floor.Instance.Name,floor_class=floor.Instance.ClassName,
        floor_size=floor.Instance:IsA("BasePart") and session.diagnostics.vec(floor.Instance.Size) or nil,
        floor_transparency=floor.Instance:IsA("BasePart") and floor.Instance.Transparency or nil})
    while #heap>0 and stats.expanded<5500 and os.clock()<deadline do
        if not active() or (root.Position-origin).Magnitude>3 then return nil,"Terrain search cancelled" end
        local n=pop()
        if best[n.key]~=n then continue end
        stats.expanded+=1
        stats.min_y=math.min(stats.min_y,n.p.Y);stats.max_y=math.max(stats.max_y,n.p.Y)
        best_vertical=math.min(best_vertical,math.abs(n.p.Y-cf.Position.Y))
        local h=heuristic(n.p+Vector3.new(0,height,0))
        if h<closest then closest=h;closest_point=n.p end
        if goal(n.p+Vector3.new(0,height,0)) then found=n;break end
        for _,dir in ipairs(dirs) do
            local ix,iz=n.ix+dir[1],n.iz+dir[2]
            local tx,tz=origin.X+ix*step_size,origin.Z+iz*step_size
            if Vector2.new(tx-origin.X,tz-origin.Z).Magnitude>max_distance then continue end
            -- A cheap endpoint probe can rule out a dominated same-level
            -- neighbor before the expensive corridor casts. On slopes or
            -- ambiguous levels, always validate the full edge as before.
            local flat=Vector2.new(tx-n.p.X,tz-n.p.Z).Magnitude
            local probe=workspace:Raycast(Vector3.new(tx,n.p.Y+2.7,tz),Vector3.new(0,-5.4,0),params)
            if probe and probe.Normal.Y>.985 and math.abs(probe.Position.Y-n.p.Y)<.2 then
                local known=best[key(ix,iz,probe.Position.Y)]
                if known and math.abs(known.p.Y-probe.Position.Y)<.05 and known.g<=n.g+flat+.0001 then
                    stats.dominated+=1
                    continue
                end
            end
            local p=edge(n.p,tx,tz)
            if not p then continue end
            local k=key(ix,iz,p.Y)
            local g=n.g+(p-n.p).Magnitude
            if best[k] and best[k].g<=g+.001 then continue end
            local next_node={ix=ix,iz=iz,p=p,g=g,key=k,parent=n}
            next_node.f=g+heuristic(p+Vector3.new(0,height,0))*weight
            best[k]=next_node
            push(next_node)
        end
        if stats.expanded%24==0 then
            navigation_detail="Terrain search | "..stats.expanded.." nodes"
            task.wait()
        end
    end
    local reason=found and "Route found" or (#heap==0 and "No connected walking surface" or "Terrain search budget exhausted")
    local goals={}
    if found then
        local chain={}
        local n=found
        while n do chain[#chain+1]=n;n=n.parent end
        -- Only merge consecutive grid edges with the same direction.
        -- All intermediate support checks remain valid; corners stay intact.
        local i=#chain-1
        while i>=1 do
            local previous=chain[i+1]
            local a=chain[i]
            local vx,vz=a.ix-previous.ix,a.iz-previous.iz
            local j=i
            while j>1 and i-j<3 and chain[j-1].ix-chain[j].ix==vx
                and chain[j-1].iz-chain[j].iz==vz
                and math.abs(chain[j-1].p.Y-chain[j].p.Y)<.5
                and math.abs(chain[j].p.Y-previous.p.Y)<.5 do j-=1 end
            goals[#goals+1]={point=chain[j].p+Vector3.new(0,height,0),jump=false}
            i=j-1
        end
    end
    stats.elapsed_ms=math.round((os.clock()-started)*1000)
    stats.reason=reason
    stats.waypoints=#goals
    stats.length=found and found.g or nil
    stats.closest=session.diagnostics.vec(closest_point)
    stats.best_vertical_error=best_vertical
    stats.frontier=#heap
    session.diagnostics.record("path","terrain_end",stats)
    if #goals==0 then return nil,reason end
    return goals,reason,found.g
end

local function navigate(target_override,label_override)
    if not session.active then return end
    stop_hive_claim()
    cancel_navigation()
    local current=generation
    local field_name=label_override or settings.field
    route_cache.busy=true
    route_cache.deadline=os.clock()+120
    route_cache.stats.plans=0;route_cache.stats.replans=0;route_cache.stats.stalls=0
    navigation_status="Finding "..field_name
    navigation_detail="Hybrid navigation"
    session.diagnostics.record("navigation","start",{generation=current,field=field_name,engine="native+terrain"})
    task.spawn(function()
        local owned_path,best_path
        local started=os.clock()
        local ok,err=xpcall(function()
            local character=player.Character
            local humanoid=character and character:FindFirstChildOfClass("Humanoid")
            local root=character and character:FindFirstChild("HumanoidRootPart")
            if not humanoid or not root then navigation_status="Character unavailable";return end
            local target=target_override or selected_field_target(root,field_name)
            if not target or not target.Parent then navigation_status="Field not found: "..field_name;return end
            local cf,size=zone_bounds(target)
            local params=ground_params(character,root)
            local function active()
                return navigation_active(current,humanoid) and root.Parent==character and target.Parent~=nil
            end
            local function arrived()
                if not active() or humanoid.FloorMaterial==Enum.Material.Air then return false end
                local d=root.Position-cf.Position
                if target_override then return Vector2.new(d.X,d.Z).Magnitude<=5 and math.abs(d.Y)<=math.max(7,size.Y*.5+5) end
                local q=cf:PointToObjectSpace(root.Position)
                if math.abs(q.X)>size.X*.49 or math.abs(q.Z)>size.Z*.49 or math.abs(q.Y)>math.max(6,size.Y*.5+3) then return false end
                local floor=workspace:Raycast(root.Position,Vector3.new(0,-9,0),params)
                return floor~=nil and not decorative_surface(floor.Instance) and math.abs(floor.Position.Y-cf.Position.Y)<=math.max(5,size.Y*.5+3)
            end
            local function done(method)
                navigation_status="Destination reached"
                navigation_detail=string.format("%s | %.1fs",method or "Native route",os.clock()-started)
            end
            local tried={}
            local reason="No native path"
            for attempt=1,3 do
                if not active() then return end
                local land=os.clock()+4
                while active() and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<land do task.wait(.1) end
                if not active() then return end
                if arrived() then done();return end
                if humanoid.FloorMaterial==Enum.Material.Air then reason="Waiting for landing";break end
                local origin=root.Position
                local points=field_destinations(target,character,root,target_override~=nil)
                session.diagnostics.record("navigation","target_resolved",{field=field_name,target_name=target.Name,center=session.diagnostics.vec(cf.Position),size=session.diagnostics.vec(size),origin=session.diagnostics.vec(origin),candidates=#points,attempt=attempt,jump=settings.jump_routes})
                local best_point,best_length,best_key
                local count=0
                local plan_start=os.clock()
                local mode=attempt==1 and "root" or "ground_both"
                for _,point in ipairs(points) do
                    if not active() or count>=3 or (best_path and os.clock()-plan_start>1.5) then break end
                    local key=mode..":"..string.format("%.0f:%.0f:%.0f>%.0f:%.0f:%.0f",origin.X/5,origin.Y/5,origin.Z/5,point.X/2,point.Y/2,point.Z/2)
                    if tried[key] then continue end
                    if best_length and (point-origin).Magnitude>=best_length then break end
                    count+=1;route_cache.stats.plans+=1
                    navigation_status="Planning native route "..count.."/3"
                    owned_path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=settings.jump_routes,WaypointSpacing=6})
                    local start_point=mode=="ground_both" and route_cache.endpoint(origin,params) or origin
                    local end_point=mode~="root" and route_cache.endpoint(point,params) or point
                    local computed=session.diagnostics.compute(owned_path,start_point,end_point,"native_"..mode)
                    if not active() then return end
                    if computed and owned_path.Status==Enum.PathStatus.Success then
                        local waypoints=owned_path:GetWaypoints()
                        local length=0
                        local previous=origin
                        for _,wp in ipairs(waypoints) do length+=(wp.Position-previous).Magnitude;previous=wp.Position end
                        length+=(point-previous).Magnitude
                        if #waypoints>0 and (not best_length or length<best_length) then
                            if best_path then best_path:Destroy() end
                            best_path=owned_path;owned_path=nil
                            best_point=point;best_length=length;best_key=key
                        end
                    else
                        tried[key]=true
                        reason="Native path unavailable ("..mode..": "..(computed and owned_path.Status.Name or "compute error")..")"
                    end
                    if owned_path then owned_path:Destroy();owned_path=nil end
                end
                if best_path then
                    if not active() then return end
                    session.diagnostics.record("path","selected",{length=best_length,candidates=count,attempt=attempt})
                    navigation_status="Following native route"
                    local reached,why=follow_field_path(best_path,humanoid,root,best_point,current,function() return not active() end,arrived)
                    best_path:Destroy();best_path=nil
                    if not active() then return end
                    if arrived() then done();return end
                    reason=why or "Route ended outside destination"
                    tried[best_key]=true
                    route_cache.stats.replans+=1
                else
                    -- Avoid launching more native searches when a nearby
                    -- destination already has a verified unobstructed floor.
                    for _,point in ipairs(points) do
                        if not active() then return end
                        if route_cache.local_clear(root,point,params) then
                            navigation_status="Walking verified local approach"
                            session.diagnostics.record("path","local_recovery",{origin=session.diagnostics.vec(root.Position),destination=session.diagnostics.vec(point),attempt=attempt})
                            local reached,why=route_cache.drive(humanoid,root,{{point=point,jump=false}},current,
                                function() return not active() end,arrived,math.min(os.clock()+12,route_cache.deadline),1.8,3,"local_recovery")
                            if arrived() then done();return end
                            reason=why or "Local approach ended outside destination"
                            break
                        end
                    end
                end
                if attempt>=2 then
                    if not active() then return end
                    navigation_status="Planning independent terrain route"
                    local before=root.Position
                    route_cache.stats.plans+=1
                    -- Coarse pass covers a wider area with fewer expansions.
                    -- If it misses narrow ramps, retain the original 4-stud grid.
                    local goals,why,length=route_cache.terrain_plan(humanoid,root,cf,size,target_override~=nil,params,active,6,4)
                    if not active() then return end
                    if not goals then
                        route_cache.stats.plans+=1
                        goals,why,length=route_cache.terrain_plan(humanoid,root,cf,size,target_override~=nil,params,active,4,8)
                    end
                    if not active() then return end
                    if not goals then reason=why;break end
                    navigation_status="Following terrain route"
                    local reached,detail=route_cache.drive(humanoid,root,goals,current,
                        function() return not active() end,arrived,
                        math.min(os.clock()+math.clamp(length/math.max(humanoid.WalkSpeed,1)*2+8,12,75),route_cache.deadline),1.2,2.8,"terrain_graph")
                    if arrived() then done("Terrain route");return end
                    if not active() then return end
                    reason=detail or "Terrain route incomplete"
                    session.diagnostics.record("path","terrain_follow_end",{ok=reached,reason=reason,position=session.diagnostics.vec(root.Position)})
                    if (root.Position-before).Magnitude<5 then break end
                    route_cache.stats.replans+=1
                    tried={}
                end
            end
            navigation_status="No reachable path: "..field_name
            navigation_detail=reason
        end,session.diagnostics.trace("navigation"))
        if owned_path then owned_path:Destroy() end
        if best_path then best_path:Destroy() end
        if current==generation then
            route_cache.stop_motion()
            route_cache.busy=false;route_cache.deadline=nil
            if not ok then navigation_status="Navigation error";navigation_detail=tostring(err):sub(1,200)
            elseif navigation_status~="Destination reached" and not navigation_status:find("No reachable",1,true)
                and not navigation_status:find("unavailable",1,true) and not navigation_status:find("not found",1,true) then
                navigation_status="No reachable path: "..field_name
            end
            session.diagnostics.record("navigation","end",{generation=current,field=field_name,status=navigation_status,detail=navigation_detail,elapsed_ms=math.round((os.clock()-started)*1000),plans=route_cache.stats.plans,replans=route_cache.stats.replans,stalls=route_cache.stats.stalls})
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

local function read_stat(name)
    for _,folder_name in ipairs({"CoreStats","Stats","leaderstats"}) do
        local stats=player:FindFirstChild(folder_name)
        local value=stats and stats:FindFirstChild(name)
        if value and (value:IsA("IntValue") or value:IsA("NumberValue")) then return value.Value end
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
-- Yaw-only facing while gathering. Never change camera, position, or speed.
local facing={status="Idle",next_scan=0}
do
    local F=facing
    function F.release()
        if F.gyro then F.gyro:Destroy();F.gyro=nil end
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
    local function own_balloon(model)
        for _,key in ipairs({"PlayerName","Owner","OwnerUserId","Player","UserId"}) do
            local v=model:GetAttribute(key)
            local child=model:FindFirstChild(key)
            if v==nil and child and child:IsA("ValueBase") then v=child.Value end
            if v~=nil and v~="" and v~=0 then
                return v==player or v==player.Name or v==player.UserId or v==tostring(player.UserId)
            end
        end
        return false
    end
    local function eligible(part,root,cf,size,kind)
        if not part or not part.Parent or not part:IsA("BasePart") then return nil end
        local delta=part.Position-root.Position
        local distance=Vector2.new(delta.X,delta.Z).Magnitude
        if distance<1.5 or distance>(kind=="Bubble" and 22 or 35) then return nil end
        if math.abs(delta.Y)>(kind=="Bubble" and 8 or 65) then return nil end
        local q=cf:PointToObjectSpace(Vector3.new(part.Position.X,root.Position.Y,part.Position.Z))
        if math.abs(q.X)>size.X*.5 or math.abs(q.Z)>size.Z*.5 then return nil end
        return distance
    end
    local function scan(root,cf,size)
        local best,kind,best_score
        local function consider(part,category)
            local distance=eligible(part,root,cf,size,category)
            if not distance then return end
            -- Near bubbles get a small preference; retain a valid current
            -- target unless a meaningfully better one appears.
            local score=distance+(category=="Balloon" and 3 or 0)-(part==F.target and 4 or 0)
            if not best_score or score<best_score then best,kind,best_score=part,category,score end
        end
        if settings.face_bubbles then
            local particles=workspace:FindFirstChild("Particles")
            if particles then
                for _,obj in ipairs(particles:GetChildren()) do
                    if obj.Name=="Bubble" then
                        if obj:IsA("BasePart") then consider(obj,"Bubble")
                        elseif obj:IsA("Model") then consider(obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart",true),"Bubble") end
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
                        consider(body,"Balloon")
                    end
                end
            end
        end
        return best,kind
    end
    function F.update(humanoid,root,cf,size)
        if not settings.farming or main.Visible or humanoid.Health<=0 or root.Anchored
            or humanoid.FloorMaterial==Enum.Material.Air or humanoid.Sit
            or not (settings.face_bubbles or settings.face_balloons) then F.release();return end
        if F.humanoid and F.humanoid~=humanoid then F.release() end
        local now=os.clock()
        local enabled=F.kind=="Bubble" and settings.face_bubbles or F.kind=="Balloon" and settings.face_balloons
        if now>=F.next_scan or (F.target and (not enabled or not eligible(F.target,root,cf,size,F.kind))) then
            F.target,F.kind=scan(root,cf,size)
            F.next_scan=now+.35
        end
        if not F.target then
            if F.gyro then F.release();F.next_scan=now+.35 end
            return
        end
        local distance=eligible(F.target,root,cf,size,F.kind)
        if not distance then F.release();return end
        local point=F.target.Position
        local goal=CFrame.lookAt(root.Position,Vector3.new(point.X,root.Position.Y,point.Z))
        if not F.gyro or F.gyro.Parent~=root then
            -- Do not override another system's existing orientation mover.
            if root:FindFirstChildWhichIsA("BodyGyro") or root:FindFirstChildWhichIsA("AlignOrientation") then
                F.release();F.next_scan=now+.35;return
            end
            F.humanoid=humanoid
            F.original_rotate=humanoid.AutoRotate
            local gyro=Instance.new("BodyGyro")
            gyro.Name="AriesFacing"
            gyro.MaxTorque=Vector3.new(0,30000,0)
            gyro.P=5000
            gyro.D=450
            gyro.CFrame=goal
            F.gyro=gyro
            gyro.Parent=root
            humanoid.AutoRotate=false
        else
            F.gyro.CFrame=goal
        end
        F.status="Facing "..F.kind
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
        return false,"Minimize zxcghoul to resume touch hold",false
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
            return navigation_status=="Destination reached",navigation_status.." | "..navigation_detail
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
local farm_region={}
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
            local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=settings.jump_routes,WaypointSpacing=4})
            local ok=session.diagnostics.compute(path,root.Position,point,"anchor")
            local waypoints=ok and path.Status==Enum.PathStatus.Success and path:GetWaypoints() or nil
            if not active(id,character,humanoid,root) or nav_id~=generation or not waypoints then path:Destroy();return false end
            for _,wp in ipairs(waypoints) do
                if not inside_farm(full_cf,full_size,wp.Position,0) then path:Destroy();return false end
            end
            local reached=follow_field_path(path,humanoid,root,point,nav_id,function()
                return not active(id,character,humanoid,root) or not inside_farm(full_cf,full_size,root.Position,0)
            end)
            path:Destroy()
            return reached and near()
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
            if sprinkler_counts[obj.Name] then
                local base=obj:FindFirstChild("Base",true)
                local point
                if base and base:IsA("BasePart") then point=base.Position
                elseif obj:IsA("Model") then point=obj:GetPivot().Position
                elseif obj:IsA("BasePart") then point=obj.Position end
                if point then results[obj]={pos=point,kind=obj.Name,owner=owner_state(obj)} end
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
            if not settings.anchor then q=0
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
        if not inside_farm(cf,size,root.Position,2.5) then
            local point=center_point(cf,size,root,params,root_height,ground_y)
            farm_status="Walking to "..state.label.." anchor"
            if not point or not walk(id,character,humanoid,root,point,full_cf,full_size,params)
                or not inside_farm(cf,size,root.Position,0) then
                if settings.quadrant~=0 then return nil,nil,"Could not reach "..state.label.." anchor" end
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
        local events=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
        local remote=events and events:FindFirstChild("PlayerActivesCommand")
        if not remote or not remote:IsA("RemoteEvent") then
            state.sprinkler_status="Sprinkler action unavailable"
            state.retry_after=os.clock()+60
            return cf,size
        end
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
                if nearest>=7 and clear_farm_walk(root,point,params)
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
            local sent=pcall(function() remote:FireServer({Name="Sprinkler Builder"}) end)
            if not sent then state.sprinkler_status="Sprinkler request failed";break end
            local deadline=os.clock()+3.5
            local found,found_kind
            repeat
                for obj,data in pairs(gadgets()) do
                    if not before[obj] and data.owner~=false and (not kind or kind==data.kind)
                        and horizontal(at,data.pos)<=8 and inside_farm(cf,size,data.pos,0) then
                        found,found_kind=obj,data.kind;break
                    end
                end
                if found or not active(id,character,humanoid,root) then break end
                task.wait(.15)
            until os.clock()>=deadline
            if not active(id,character,humanoid,root) then return nil,nil,"Stopped" end
            if not found then
                state.sprinkler_status="Placement unconfirmed ("..observed.."/"..count..")"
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
    {"1629547638","Token Link","Boosts",200},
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
    token_enabled[id]=not (type(saved)=="table" and saved.enabled==false)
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
local function token_rank(item,decal)
    local asset=decal and token_asset(decal.Texture)
    local entry=asset and token_catalog[asset]
    if not entry or not token_enabled[entry[1]] or (entry[6] and not bee_gift_source(item)) then
        return 0,"Not an enabled bee token",asset
    end
    return settings.token_priorities and token_priority[entry[1]] or 100,entry[2],asset
end
local function nearest_farm_token(cf,size,root,params,root_height,ignored,ground_y,current_token)
    local folder=workspace:FindFirstChild("Collectibles")
    if not folder then return nil,nil,"Collectibles unavailable" end
    local best,best_position,best_score,best_name,best_level
    local now=os.clock()
    for _,item in ipairs(folder:GetChildren()) do
        if item:IsA("BasePart") and (ignored[item] or 0)<=now
            and inside_farm(cf,size,item.Position,3) then
            -- Restrict candidates to visible, plausibly local/public tokens.
            local owner=item:FindFirstChild("Owner")
            local other=owner and owner:IsA("ObjectValue") and owner.Value~=nil and owner.Value~=player
            local named_for_other=false
            if item.Name~="C" and item.Name~=player.Name then
                named_for_other=Players:FindFirstChild(item.Name)~=nil
            end
            local decal=token_decal(item)
            local visible=decal and decal.Transparency<.75
            local distance=(item.Position-root.Position).Magnitude
            if visible and not other and not named_for_other and distance<=32 then
                local level,name=token_rank(item,decal)
                -- Continuous weights: 1..200 contribute up to 59.7 studs
                -- of preference. A five-stud current-target bonus limits churn.
                local bonus=settings.token_priorities and (level-1)*.30 or 0
                local score=bonus-distance+(item==current_token and 5 or 0)
                if level>0 and (not best_score or score>best_score) then
                    local p=farm_floor(cf,size,item.Position,params,root_height,ground_y)
                    if p and clear_farm_walk(root,p,params) then
                        best,best_position,best_score,best_name,best_level=item,p,score,name,level
                    end
                end
            end
        end
    end
    return best,best_position,best and (best_name.." | Weight "..best_level) or "Scanning field",best_level
end
-- Planter jobs are executed by the existing farm worker, never a second
-- movement loop. Only visible/local planter state and the local inventory
-- are read. Unknown ownership, inventory or growth prevents an action.
local planter_service={status="Off",next_check=0,placed=0,harvested=0,last_fields={},blocked={},levels={},rows={},
    target=80,harvest_at=100,limit=3,kind="Auto reusable",wanted={}}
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
    local by_field,by_icon,by_kind={},{},{}
    for _,entry in ipairs(P.types) do
        P.wanted[entry[1]]=true
        by_icon[entry[2]]=entry[1]
        for _,field in ipairs(entry[3]) do by_field[field]=entry[1] end
    end
    local saved=config_store.data.planters
    if type(saved)=="table" then
        if table.find(P.kinds,saved.kind) then P.kind=saved.kind end
        if table.find({1,2,3},saved.limit) then P.limit=saved.limit end
        if table.find({60,70,80,90,100},saved.target) then P.target=saved.target end
        if table.find({90,95,100},saved.harvest_at) then P.harvest_at=saved.harvest_at end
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
    function P.nectar()
        local levels={}
        local screen=pg:FindFirstChild("ScreenGui")
        local grids=0
        if screen then
            for _,grid in ipairs(screen:GetChildren()) do
                if grid.Name=="TileGrid" then
                    grids+=1
                    for _,tile in ipairs(grid:GetChildren()) do
                        local icon=tile:FindFirstChild("Icon",true)
                        local id=icon and (icon:IsA("ImageLabel") or icon:IsA("ImageButton")) and token_asset(icon.Image)
                        local name=id and by_icon[id]
                        if name then
                            local bar=tile:FindFirstChild("Bar",true)
                            local percent
                            for _,obj in ipairs(tile:GetDescendants()) do
                                if obj:IsA("TextLabel") then
                                    local n=tonumber(obj.Text:match("^%s*(%d+%.?%d*)%%%s*$"))
                                    if n then percent=math.clamp(n,0,100);break end
                                end
                            end
                            if percent==nil and bar and bar:IsA("GuiObject")
                                and bar.Size.Y.Offset==0 and bar.Size.Y.Scale>=0 and bar.Size.Y.Scale<=1 then
                                percent=math.floor(bar.Size.Y.Scale*100+.5)
                            end
                            levels[name]=percent~=nil and percent or false
                        end
                    end
                end
            end
        end
        if grids>0 then
            for _,entry in ipairs(P.types) do
                if levels[entry[1]]==nil then levels[entry[1]]=0 end
            end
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
                m.actor=value(m.model,"ActorID") or value(m.model,"ActorId") or (m.bulb and (value(m.bulb,"ActorID") or value(m.bulb,"ActorId")))
                if type(m.actor)~="number" and type(m.actor)~="string" then m.actor=nil end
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
    function P.next_job(id,root,field_name,harvest_only)
        if not settings.planters or not farm_active(id) or P.running or os.clock()<P.next_check then return nil end
        P.next_check=os.clock()+20
        local list=P.scan()
        session.diagnostics.record("planter","job_scan",{field=field_name,harvest_only=harvest_only,count=list and #list,detail=P.scan_detail,uncertain=P.uncertain,travel=settings.planter_travel})
        if not list then P.status="Planter folder unavailable";return nil end
        local occupied,used,working={},{},{}
        local best_harvest,best_distance,ready_elsewhere,unknown= nil,nil,0,0
        for _,m in ipairs(list) do
            if m.field then occupied[m.field]=true end
            used[m.kind]=true
            if m.nectar then working[m.nectar]=true end
            if not m.growth or not m.field then unknown+=1 end
            if m.field and m.growth and m.growth>=P.harvest_at then
                if not settings.planter_travel and m.field~=field_name then ready_elsewhere+=1
                elseif (P.blocked[m.field] or 0)<=os.clock() then
                    local d=(root.Position-m.pos).Magnitude
                    if not best_distance or d<best_distance then
                        best_harvest={action="harvest",field=m.field,model=m.model,kind=m.kind};best_distance=d
                    end
                end
            end
        end
        if best_harvest then return best_harvest end
        if ready_elsewhere>0 then P.status="Mature planter in another field; enable cross-field travel or select its field";return nil end
        if harvest_only then P.status=unknown>0 and "Harvest waiting: growth or field unknown" or "No mature planter ready";return nil end
        local levels=P.nectar()
        if P.uncertain then P.status="Planter ownership/slot count uncertain";return nil end
        if #list>=P.limit then P.status="Growing | "..#list.."/"..P.limit.." slots";return nil end
        local eggs=inventory()
        if not farm_active(id) or not settings.planters then return nil end
        if not eggs then return nil end
        local best,best_score
        for _,entry in ipairs(P.types) do
            local nectar=entry[1]
            local level=levels[nectar]
            if P.wanted[nectar] and not working[nectar] and (type(level)~="number" or level<P.target) then
                local options={}
                if P.kind~="Auto reusable" then options[1]=P.kind
                else
                    options[#options+1]="Planter Of Plenty"
                    for _,kind in ipairs(preferred[nectar] or {}) do options[#options+1]=kind end
                    for i=2,#P.kinds do options[#options+1]=P.kinds[i] end
                end
                local kind
                for _,name in ipairs(options) do
                    if not used[name] and count_owned(eggs,name)>0 then kind=name;break end
                end
                if kind then
                    for _,field in ipairs(entry[3]) do
                        if (settings.planter_travel or field==field_name) and not occupied[field] and (P.blocked[field] or 0)<=os.clock() then
                            local zone=selected_field_target(root,field)
                            if zone then
                                local cf=zone_bounds(zone)
                                local age=os.clock()-(P.last_fields[field] or -1e9)
                                local recent=age<3600 and 120*(1-age/3600) or 0
                                local score=(type(level)=="number" and level or 50)*2+
                                    flat(root.Position,cf.Position)*.04+math.abs(root.Position.Y-cf.Position.Y)*.1+recent
                                if not best_score or score<best_score then
                                    best,best_score={action="plant",field=field,kind=kind,nectar=nectar},score
                                end
                            end
                        end
                    end
                end
            end
        end
        if not best then P.status=settings.planter_travel and "No eligible planter / nectar target" or "No eligible planter job in farming field" end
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
    local function interact(m,root,active)
        local function visible(obj)
            local node=obj
            while node and node~=pg do
                if node:IsA("GuiObject") and not node.Visible then return false end
                if node:IsA("LayerCollector") and not node.Enabled then return false end
                node=node.Parent
            end
            return node==pg
        end
        local function harvest_text(text)
            local n=normalize_name(text or "")
            return n=="harvestplanter" or n=="collectplanter" or n=="harvest" or n=="collect"..normalize_name(m.kind)
                or n=="harvest"..normalize_name(m.kind)
        end
        -- Prefer the actual planter's interaction, including hold prompts.
        local prompt=m.model:FindFirstChildWhichIsA("ProximityPrompt",true)
        if not prompt and m.bulb then prompt=m.bulb:FindFirstChildWhichIsA("ProximityPrompt",true) end
        if prompt and prompt.Enabled and harvest_text(prompt.ActionText) then
            local parent=prompt.Parent
            local pos=parent:IsA("Attachment") and parent.WorldPosition or (parent:IsA("BasePart") and parent.Position or m.pos)
            if (root.Position-pos).Magnitude<=prompt.MaxActivationDistance and prompt.HoldDuration<=4 then
                local began=pcall(function() prompt:InputHoldBegin() end)
                if began then
                    local until_time=os.clock()+prompt.HoldDuration+.1
                    while active() and os.clock()<until_time do task.wait(.05) end
                    pcall(function() prompt:InputHoldEnd() end)
                    return active(),"Planter prompt"
                end
            end
        end
        -- A harvest button can contain a nested label rather than its own Text.
        -- Allow only a unique visible harvest control; never generic Yes/Collect.
        if not main.Visible then
            local chosen
            local until_time=os.clock()+2
            repeat
                chosen=nil
                local ambiguous=false
                for _,obj in ipairs(pg:GetDescendants()) do
                    if obj:IsA("GuiButton") and obj.Active and visible(obj) and obj.AbsoluteSize.X>10 and obj.AbsoluteSize.Y>10 then
                        local match=obj:IsA("TextButton") and harvest_text(obj.Text)
                        if not match then
                            for _,child in ipairs(obj:GetDescendants()) do
                                if child:IsA("TextLabel") and visible(child) and harvest_text(child.Text) then match=true;break end
                            end
                        end
                        if match then
                            if chosen then ambiguous=true;break end
                            chosen=obj
                        end
                    end
                end
                if ambiguous then chosen=nil;break end
                if chosen or not active() then break end
                task.wait(.15)
            until os.clock()>=until_time
            if chosen and active() then
                local pos=chosen.AbsolutePosition+chosen.AbsoluteSize*.5
                local ok=pcall(function()
                    local vim=game:GetService("VirtualInputManager")
                    vim:SendTouchEvent(2,Enum.UserInputState.Begin.Value,pos.X,pos.Y)
                    task.wait(.08)
                    vim:SendTouchEvent(2,Enum.UserInputState.End.Value,pos.X,pos.Y)
                end)
                if ok then return true,"Harvest button" end
            end
        end
        if not active() then return false,"Cancelled" end
        local events=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
        local collect=events and events:FindFirstChild("PlanterModelCollect")
        if m.actor~=nil and collect and collect:IsA("RemoteEvent") then
            local sent=pcall(function() collect:FireServer(m.actor) end)
            return sent,"Existing actor ID request"
        end
        return false,"No harvest prompt/button or replicated actor ID"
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
            if not m or not m.growth or m.growth<P.harvest_at then fail("Harvest state changed");return end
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
            if not m or not m.growth or m.growth<P.harvest_at or flat(root.Position,m.pos)>6
                or math.abs(root.Position.Y-m.pos.Y)>7 then fail("Harvest proximity/state unconfirmed");return end
            local sent,method=interact(m,root,active)
            session.diagnostics.record("planter","harvest_interaction",{sent=sent,method=method,kind=m.kind,growth=m.growth,field=m.field,actor_available=m.actor~=nil})
            if not sent then fail(method or "Harvest action unavailable");return end
            P.status="Verifying harvest | "..method
            local verify_until=os.clock()+8
            while active() and m.model.Parent and os.clock()<verify_until do task.wait(.2) end
            if not active() then return end
            if m.model.Parent then fail("Harvest unconfirmed via "..method.."; check game prompt");return end
            P.harvested+=1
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
                if m.field==job.field or m.kind==job.kind then fail("Field or planter already occupied");return end
            end
            local eggs=inventory()
            if not active() then return end
            if not eggs or count_owned(eggs,job.kind)<1 then fail("Planter inventory changed");return end
            if not P.wanted[job.nectar] then fail("Nectar target disabled");return end
            if not inside_farm(cf,size,root.Position,2) or humanoid.FloorMaterial==Enum.Material.Air then
                fail("No grounded planting spot");return
            end
            local events=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
            local remote=events and events:FindFirstChild("PlayerActivesCommand")
            if not remote or not remote:IsA("RemoteEvent") then fail("Planting action unavailable");return end
            humanoid:MoveTo(root.Position)
            local sent=pcall(function() remote:FireServer({Name=job.kind}) end)
            if not sent then fail("Planting request failed");return end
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
            P.status="Planted "..job.kind.." | "..job.field
            session.diagnostics.record("planter","placement_confirmed",{kind=job.kind,field=job.field})
        end
        P.next_check=math.max(P.next_check,os.clock()+120)
    end
end

function config_store.snapshot()
    local tokens={}
    for _,entry in ipairs(token_entries) do
        local id=entry[1]
        tokens[id]={weight=token_priority[id],enabled=token_enabled[id]}
    end
    local P=planter_service
    local wanted={}
    for _,entry in ipairs(P.types) do wanted[entry[1]]=P.wanted[entry[1]] end
    return {schema=config_store.schema,settings=config_store.settings_snapshot(),tokens=tokens,
        planters={kind=P.kind,limit=P.limit,target=P.target,harvest_at=P.harvest_at,wanted=wanted}}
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
    local pattern=make_farm_pattern(cf,size,params,root_height,ground_y)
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
    local closest=math.huge
    for index,p in ipairs(pattern) do
        local distance=(p-root.Position).Magnitude
        if distance<closest then closest=distance;pattern_index=index end
    end
    local target_point,target_token
    local target_level=0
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
    while farm_active(id) and player.Character==character and humanoid.Health>0 and target.Parent do
        local now=os.clock()
        if settings.field~=field_name then return "failed","Field changed" end
        if not inside_farm(cf,size,root.Position,0) then return "reenter","Left "..(region_state.label or "field").." boundary" end
        local pollen,capacity,honey=backpack_stats()
        if pollen and capacity and pollen>=capacity then return "full","Backpack full" end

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
        if settings.planters and now>=P.next_check then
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
        if not facing_failed and not target_point and humanoid.MoveDirection.Magnitude<.1 then
            local ok=pcall(facing.update,humanoid,root,cf,size)
            if not ok then facing.release();facing_failed=true end
        else
            if facing.gyro then facing.release() end
        end
        if now>=next_swing then
            if not main.Visible and pollen~=nil and now-last_gain>=9 and now-last_switch>=9 then
                release_collector()
                collector_mode=collector_mode=="tool" and "touch" or "tool"
                session.diagnostics.record("collector","mode_switch",{mode=collector_mode,reason="no gain",pollen=pollen,seconds_without_gain=now-last_gain})
                last_switch=now
            end
            local tool=character:FindFirstChildOfClass("Tool")
            if main.Visible then
                dig_method="Minimize zxcghoul to resume collector"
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

        if target_token and (not target_token.Parent or not settings.tokens) then
            if not target_token.Parent then farm_token_visits+=1 end
            target_point,target_token=nil,nil
        end
        if target_point then
            local delta=root.Position-target_point
            if Vector2.new(delta.X,delta.Z).Magnitude<(target_token and 1.8 or 2.7) and math.abs(delta.Y)<3.5 then
                if target_token then
                    ignored[target_token]=now+5
                    farm_token_visits+=1
                end
                target_point,target_token=nil,nil
                consecutive_blocked=0
            elseif now>=target_deadline or (now-target_progress_at>2.5 and not main.Visible) then
                session.diagnostics.record("farm","target_timeout",{kind=target_token and "token" or "roam",position=session.diagnostics.vec(root.Position),target=session.diagnostics.vec(target_point),distance=delta.Magnitude})
                if target_token then ignored[target_token]=now+8 else blocked_points[target_point]=now+15 end
                target_point,target_token=nil,nil
                consecutive_blocked+=1
            else
                if delta.Magnitude<target_best-.45 then target_best=delta.Magnitude;target_progress_at=now end
                if now-last_move_refresh>=1.4 and now-target_progress_at>1.15 and not main.Visible then
                    humanoid:MoveTo(target_point);last_move_refresh=now
                end
            end
        end
        if consecutive_blocked>=6 then
            target_point,target_token=nil,nil
            consecutive_blocked=0
            next_roam_retry=now+2
            humanoid:MoveTo(root.Position)
        end
        if settings.tokens and now>=next_token_scan then
            next_token_scan=now+.5
            if target_token then
                local decal=token_decal(target_token)
                if decal then
                    target_level=token_rank(target_token,decal)
                else
                    target_level=0
                end
                if target_level==0 then
                    target_token,target_point=nil,nil
                end
            end
            local token,point,detail,level=nearest_farm_token(cf,size,root,params,root_height,ignored,ground_y,target_token)
            -- Keep a committed target until arrival unless the replacement
            -- has materially higher priority. Do not turn every scan.
            if token and (not target_token or (token~=target_token and settings.token_priorities
                and level>=target_level+20 and now-last_move_refresh>=.85)) then
                target_token,target_point,target_level=token,point,level
                token_status=detail
                session.diagnostics.record("farm","move_target",{kind="token",target=session.diagnostics.vec(point),priority=level})
                target_deadline=now+5
                target_best=(root.Position-point).Magnitude;target_progress_at=now;last_move_refresh=now
                if facing.gyro then facing.release() end
                humanoid:MoveTo(point)
            elseif not target_token then
                token_status=detail
            end
        elseif not settings.tokens then token_status="Disabled" end
        if not target_point and now>=next_roam_retry then
            for _=1,#pattern do
                local p=pattern[pattern_index]
                pattern_index=pattern_index%#pattern+1
                if (blocked_points[p] or 0)<=now and (root.Position-p).Magnitude>=2.8 and clear_farm_walk(root,p,params) then
                    target_point=p
                    session.diagnostics.record("farm","move_target",{kind="pattern",target=session.diagnostics.vec(p)})
                    target_deadline=now+math.clamp((root.Position-p).Magnitude/math.max(humanoid.WalkSpeed,1)+3,4,7)
                    target_best=(root.Position-p).Magnitude;target_progress_at=now;last_move_refresh=now
                    if facing.gyro then facing.release() end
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
                    if facing.gyro then facing.release() end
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
            local prefix=target_token and "Walking to token" or (target_point and "Digging + roaming" or "Digging in place")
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
        settings.farming=true
        farm_status="Waiting for hive claim; Auto Farm queued"
        if session.farm_after_claim then return end
        local ticket={}
        session.farm_after_claim=ticket
        local id=farm_generation
        session.diagnostics.record("farm","queued_after_claim",{id=id})
        task.spawn(function()
            local deadline=os.clock()+120
            while session.active and session.hive_claim_active and id==farm_generation
                and session.farm_after_claim==ticket and settings.farming and os.clock()<deadline do task.wait(.2) end
            if not session.active or id~=farm_generation or session.farm_after_claim~=ticket or not settings.farming then return end
            session.farm_after_claim=false
            if session.hive_claim_active then
                stop_hive_claim()
                session.diagnostics.record("farm","hive_wait_expired",{})
            end
            start_farming()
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
    dig_method="Detecting collector"
    farm_status="Starting "..field_name
    session.diagnostics.record("farm","start",{id=id,field=field_name})
    main.Visible=false
    task.spawn(function()
        local ok,err=xpcall(function()
            local recovery=0
            local navigation_retries=0
            local unavailable_since=nil
            while farm_active(id) do
                local character=player.Character
                local humanoid=character and character:FindFirstChildOfClass("Humanoid")
                local root=character and character:FindFirstChild("HumanoidRootPart")
                if not humanoid or not root or humanoid.Health<=0 or root.Anchored or humanoid.WalkSpeed<=0 then
                    unavailable_since=unavailable_since or os.clock()
                    farm_status="Waiting for character and movement readiness"
                    if os.clock()-unavailable_since>=25 then farm_status="Character unavailable after 25s";break end
                    task.wait(.25)
                    continue
                end
                unavailable_since=nil
                local pollen,capacity=backpack_stats()
                if pollen and capacity and pollen>=capacity then
                    if not settings.convert then farm_status="Backpack full | Auto Convert disabled";break end
                    if not convert_at_owned_hive then farm_status="Conversion unavailable";break end
                    local converted,reason=convert_at_owned_hive(id)
                    if not farm_active(id) then return end
                    if not converted then farm_status=reason;break end
                    farm_cycles+=1
                    recovery=0
                else
                    local target,reason=selected_field_target(root,field_name)
                    if not target then farm_status=reason or "Field unavailable";break end
                    local cf,size=zone_bounds(target)
                    if not inside_farm(cf,size,root.Position,0) then
                        farm_status="Walking to "..field_name
                        local reached,why=wait_farm_navigation(id,navigate(),310)
                        if not farm_active(id) then return end
                        if not reached then
                            navigation_retries+=1
                            if why:find("No connected walking surface",1,true) or why:find("Terrain search budget exhausted",1,true) then
                                farm_status="Navigation failed: "..why;break
                            end
                            farm_status="Navigation retry "..navigation_retries.."/2 | "..why
                            session.diagnostics.record("farm","navigation_retry",{attempt=navigation_retries,reason=why})
                            if navigation_retries>2 then farm_status="Navigation failed: "..why;break end
                            task.wait(1)
                            continue
                        end
                    end
                    navigation_retries=0
                    farm_status="Arrived | Starting collector"
                    if player.Character~=character or not root.Parent then farm_status="Character changed during travel";break end
                    local result,detail=gather_field(id,field_name,character,humanoid,root,target,region_state)
                    session.diagnostics.record("farm","gather_end",{id=id,result=result,detail=result~="planter" and detail or nil})
                    if not farm_active(id) then return end
                    release_collector()
                    humanoid:MoveTo(root.Position)
                    if result=="full" then recovery=0
                    elseif result=="planter" then
                        local P=planter_service
                        P.running=id
                        P.next_check=math.max(P.next_check,os.clock()+120)
                        session.diagnostics.record("planter","job_start",{action=detail.action,field=detail.field,kind=detail.kind})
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
        farm_running=false
        settings.farming=false
        token_status="Idle"
        cancel_navigation()
        if session.active then
            main.Visible=true
            warn("[zxcghoul] Auto Farm stopped: "..farm_status)
        end
    end)
end

local cancel_selection=function() end
local shutdown_started=false
local function stop_aries()
    if shutdown_started then return end
    shutdown_started=true
    session.diagnostics.record("session","shutdown",{})
    -- Flush before stop_aries resets the live boolean settings.
    config_store.close()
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

-- Background preparation is disabled in the native baseline.

-- Single conversion request, only at the player's confirmed owned hive.
-- Pollen changes are observed rather than assuming that the request succeeded.
convert_at_owned_hive=function(id)
    local hive=get_owned_hive()
    if not hive then return false,"Claim a hive before Auto Convert" end
    local pad=hive_claim_pad(hive)
    if not pad then return false,"Owned hive platform unavailable" end
    local events=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
    local remote=events and events:FindFirstChild("PlayerHiveCommand")
    if not remote or not remote:IsA("RemoteEvent") then return false,"Hive conversion event unavailable" end
    farm_status="Returning to owned hive"
    local reached,reason=wait_farm_navigation(id,navigate(pad,"Owned hive"),310)
    if not farm_active(id) then return false,"Cancelled" end
    if not reached then return false,"Hive route failed: "..reason end
    local character=player.Character
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if not settings.convert then return false,"Auto Convert disabled" end
    if not root or not pad.Parent or not hive_owned_by_player(hive) then return false,"Hive ownership unavailable" end
    local delta=root.Position-pad.Position
    if Vector2.new(delta.X,delta.Z).Magnitude>7 or math.abs(delta.Y)>10 then
        return false,"Not close enough to owned hive"
    end
    local before=read_stat("Pollen")
    if before==nil then return false,"Pollen stat unavailable" end
    if before<=0 then return true,"Backpack empty" end
    -- Avoid toggling an already active conversion if it is visibly progressing.
    farm_status="Checking conversion"
    task.wait(1.2)
    if not farm_active(id) then return false,"Cancelled" end
    local current_pollen=read_stat("Pollen")
    if current_pollen==nil then return false,"Pollen stat unavailable" end
    if current_pollen>=before then
        if not settings.convert then return false,"Auto Convert disabled" end
        if not root.Parent or player.Character~=character or not hive_owned_by_player(hive) then return false,"Hive ownership or character changed" end
        local distance=root.Position-pad.Position
        if Vector2.new(distance.X,distance.Z).Magnitude>7 or math.abs(distance.Y)>10 then return false,"Moved away from owned hive" end
        local ok=pcall(function() remote:FireServer("ToggleHoneyMaking") end)
        if not ok then return false,"Conversion request failed" end
    end
    farm_status="Making honey"
    local deadline=os.clock()+600
    local last_progress=os.clock()
    local last=current_pollen
    while farm_active(id) and os.clock()<deadline do
        if not settings.convert then return false,"Auto Convert disabled" end
        if player.Character~=character or not hive_owned_by_player(hive) then return false,"Hive or character changed" end
        local now=read_stat("Pollen")
        if now==nil then return false,"Pollen stat unavailable" end
        if now<=0 then return true,"Conversion complete" end
        if now<last then last_progress=os.clock() end
        if os.clock()-last_progress>35 then return false,"Conversion not progressing; check hive Make Honey action" end
        last=now
        farm_status="Making honey | "..string.format("%.0f",now).." pollen left"
        task.wait(.5)
    end
    return false,"Conversion cancelled or timed out"
end

local function request_hive_claim(hive,current)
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
    if not id or not (id:IsA("IntValue") or id:IsA("NumberValue") or id:IsA("StringValue")) then
        hive_status="HiveID unavailable; claim manually"
        return
    end
    local events=game:GetService("ReplicatedStorage"):FindFirstChild("Events")
    local remote=events and events:FindFirstChild("ClaimHive")
    if not remote or not remote:IsA("RemoteEvent") then
        hive_status="ClaimHive event unavailable; claim manually"
        return
    end
    local existing=get_owned_hive()
    if existing then
        hive_status="You already own a hive"
        return
    end
    hive_status="Requesting hive "..tostring(id.Value)
    local ok=pcall(function() remote:FireServer(id.Value) end)
    if not ok then
        hive_status="Claim request failed; use Claim Hive manually"
        return
    end
    local deadline=os.clock()+5
    while os.clock()<deadline and current==hive_generation and session.active do
        if hive_owned_by_player(hive) then
            hive_status="Hive "..tostring(id.Value).." claimed successfully"
            return
        end
        if read_hive_ownership(hive)==true then
            hive_status="Hive taken by another player; trying another hive"
            return "taken"
        end
        task.wait(.2)
    end
    if current==hive_generation and session.active then
        hive_status="Claim not confirmed; tap Claim Hive manually"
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
                hive_status="Hive or character data unavailable; use manual claim"
                return
            end
            for attempt=1,6 do
                if not active() then return end
                if get_owned_hive() then hive_status="You already own a hive";return end
                if player.Character~=character or not root.Parent or humanoid.Health<=0 then
                    hive_status="Character changed; use manual claim"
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
                    local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=settings.jump_routes,WaypointSpacing=6})
                    local computed=session.diagnostics.compute(path,root.Position,position,"hive")
                    if not active() then path:Destroy();return end
                    if computed and path.Status==Enum.PathStatus.Success then
                        follow_field_path(path,humanoid,root,position,nav_id,target_changed)
                    end
                    path:Destroy()
                    if not active() then return end
                    if not target_changed() and not at_position(root,position,3.5) then
                        hive_status="Retrying native route to claim platform"
                        stage_native(humanoid,root,position,nav_id,false,target_changed)
                    end
                    if not active() then return end
                    humanoid:MoveTo(root.Position)
                    if get_owned_hive() then hive_status="You already own a hive";return end
                    if not target_changed() then
                        if not at_position(root,position,6) then
                            hive_status="Cannot reach claim pad; use manual claim"
                            return
                        end
                        hive_status="Standing on hive claim platform"
                        task.wait(.35)
                        if not active() then return end
                        if player.Character~=character or not root.Parent or humanoid.Health<=0 then
                            hive_status="Character changed; use manual claim";return
                        end
                        if not target_changed() then
                            if not at_position(root,position,6) then hive_status="Moved away from claim pad";return end
                            if request_hive_claim(target_hive,current)~="taken" then return end
                        end
                    end
                end
                if get_owned_hive() then hive_status="You already own a hive";return end
                hive_status="Hive no longer available; finding another"
                task.wait(.25)
            end
            if active() then hive_status="No hive claimed after six attempts; use manual claim" end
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
        if key=="farming" then text.Text=title..(session.farm_after_claim and " (waiting for hive)" or "") end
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
session.startup_stage="building tabs"
local dashboard=new_page("Dashboard")
local farming=new_page("Farming")
local tokens=new_page("Tokens")
local quests=new_page("Quests")
local options=new_page("Settings")
local hives=new_page("Hive")
local config=new_page("Config")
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
    local _,isolation_note=card(planters,"Planter automation starts off. Enable only after normal farming is working; field travel is separate.",72)
    isolation_note.TextSize=11
    local _,current=card(planters,"Planters: Idle",90)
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
    selector("Nectar target",{60,70,80,90,100},table.find({60,70,80,90,100},P.target) or 3,function(v) P.target=v end)
    selector("Harvest growth %",{90,95,100},table.find({90,95,100},P.harvest_at) or 3,function(v) P.harvest_at=v end)
    local heading=label(planters,"Nectar levels & targets",UDim2.new(1,-6,0,28))
    heading.TextColor3=colors.muted
    heading.TextSize=12
    local rows={}
    for index,entry in ipairs(P.types) do
        local frame,name=card(planters,entry[1].." Nectar",120)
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
        fields.Position=UDim2.fromOffset(12,70)
        fields.TextColor3=colors.muted
        fields.TextSize=11
        fields.TextWrapped=true
        fields.TextYAlignment=Enum.TextYAlignment.Top
        rows[index]={entry=entry,frame=frame,amount=amount,fill=fill}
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
            row.amount.Text=known and (tostring(level).."% of 24h") or "Level unavailable"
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
    local page=new_page("Diagnostics")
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
            plants[#plants+1]={kind=m.kind,field=m.field,growth=m.growth,actor_available=m.actor~=nil,position=D.vec(m.pos)}
        end
        local options=config_store.settings_snapshot()
        options.farming=settings.farming
        options.planters=settings.planters
        options.planter_travel=settings.planter_travel
        options.dig_test=settings.dig_test
        return {
            field=settings.field,options=options,menu_visible=main.Visible,
            navigation={status=navigation_status,detail=navigation_detail,generation=generation,busy=route_cache.busy,warming=route_cache.warming,
                plans=route_cache.stats.plans,replans=route_cache.stats.replans,stalls=route_cache.stats.stalls,hits=route_cache.stats.hits,prepared=route_cache.stats.prepared},
            farm={status=farm_status,running=farm_running,id=farm_generation,cycles=farm_cycles,activations=farm_attempts,token_visits=farm_token_visits,token_status=token_status,
                queued_after_claim=not not session.farm_after_claim,collector=dig_method,dig_test=dig_status,touch_detail=dig_inventory,touch_held=touch_hold~=nil,
                facing=facing.status,orientation_controller=facing.gyro~=nil},
            hive={status=hive_status,claiming=session.hive_claim_active==true},
            planters={status=P.status,scan=P.scan_detail,uncertain=P.uncertain,rows=plants,inventory_pending=P.inventory_pending==true,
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
    button("Copy JSON report",function()
        local copy=type(setclipboard)=="function" and setclipboard or (type(toclipboard)=="function" and toclipboard or nil)
        if not copy then result.Text="Clipboard API unavailable. Use Save JSON or Prepare text export.";return end
        local raw=D.report()
        copy(raw)
        result.Text="Copied JSON report ("..#raw.." bytes). Paste it into the chat or save it as a .json file."
    end)
    local function show_chunk()
        local raw=ui.raw
        if not raw then return end
        local total=math.max(1,math.ceil(#raw/5000))
        ui.chunk=math.clamp(ui.chunk or 1,1,total)
        ui.text.Text=raw:sub((ui.chunk-1)*5000+1,ui.chunk*5000)
        result.Text="Text export chunk "..ui.chunk.."/"..total..". Copy each chunk in order without adding characters."
    end
    button("Prepare text export (manual fallback)",function()
        ui.raw=D.report()
        ui.chunk=1
        ui.text.Visible=true
        ui.next.Visible=true
        ui.previous.Visible=true
        show_chunk()
    end)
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
                summary.Text=D.build.." | "..(D.enabled and "RECORDING" or "PAUSED").." | "..D.count.."/"..D.capacity.." events\nOverwritten: "..D.dropped.." | Elapsed: "..math.floor(now-D.started).."s\nPlans: "..route_cache.stats.plans.." | Replans: "..route_cache.stats.replans.." | Stalls: "..route_cache.stats.stalls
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
        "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", -- Dandelion Field
        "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", -- Mushroom Field
        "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", -- Blue Flower Field
        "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", -- Clover Field
        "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", -- Spider Field
        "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", -- Bamboo Field
        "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", -- Strawberry Field
        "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", -- Pineapple Patch
        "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", -- Pumpkin Patch
        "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", -- Cactus Field
        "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", -- Rose Field
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGhoaARoaGgEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFwcXFxcXAAAAAAAAAAAAAAAAFxcXBRcXFwMAAAAAAAAAABcXFwcXFxcvFxcXExYWFg0AAAAAAAAAAAAAAAAYGBgcGBgYfxcXF6MXFxeSGBgYIAAAAAAYGBh7FxcXfRcXF7cXFxesGBgYkRcXF5UXFxcHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBgGFxcXXBcXF5EXFxfaFxcX3BcXFyMXFxeTFxcXzBcXF7QXFxfIFxcXNRYWFgMXFxesFxcX7hcXF58XFxexGBgYEgAAAAAYGBgdGRkZ2Ds7O+cvLy/OGhoa4xcXF6MXFxdzJSUl4ygoKPgyMjLXUFBQ8UdHR/gZGRn7FxcXNgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXUBcXF+IqKirpYWFhwSAgIPAXFxdKFxcX9khISMJYWFjMICAg3hcXF8MZGRkoGxsb+YODg9ampqbNMzMz2hoaGtAXFxeqGRkZ3UVFRfrIyMj8zMzM7WdnZ/ofHx/2Hh4e8z8/P/zNzc38zc3N7M3NzffNzc3sISEh9BcXF3cAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXEBcXF80pKSnAqamp8cjIyOdDQ0PeFxcX2SAgIPW9vb3lzMzM/aWlpeIiIiL9IyMj+DIyMv/ExMT+zMzM/729vfh9fX3WYmJi6nh4ePu+vr79zMzM/szMzP7MzMznw8PDrr6+vtXFxcXrzc3N/s3Nzf3MzMz9f39/4xsbG+UXFxdLAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyoXFxfsUFBQtMzMzO7Mzcz9ubu58XZ3ddCFhYTzzMzL/czMzP/MzMz/tra2/5udnP+Wlpb/zsvM/7q7uv+rq6r2qKqq6KeoqP25t7b/urm6/62tr/99fX7+gYGB/IGCgfmanJr2lJWV/8PEw//Mzcz9dXZ1+RsbG/cXFxfNFxcXIwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcLFxcXvkRERM65ubn9zM7M/bK1sv0uMC3/Ky4q/jM2Mv9aXVj/e357/5WVlv+YmJv/cXFx/1dgWP80Szn/FDgg/xQoGv8nKCb/JSUm/yYmIv8cHRn/ICka/x4oGP8gKhj/GyMT/xcdFP9QU1D/sbSx/issKvsYGBiLGBgYBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF84nJyf4U1NT/svLyv3DxsP8OT84/zZLJ/8ySyH/JjkW/yItF/8bJBn/ECAW/xBBIv8VbTj/E3I6/xd0QP8Yo1X/PI1h/0BIRP8dJxf/QVst/0pyLv9LdC//TnQw/0xvL/9HZzD/GyEZ/3N2c/s6Ozr8Ghoa6hcXF8oXFxdZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxdWISEhqCwsLP69vLz9jpCO/jZDMv8zUB3/THst/1B6Lf9IaTH/ITMb/yt9Pf8Wt1f/DLda/xGHRf8HNh//ELZb/xKzWP8ORCX/FxgT/x8vFP9OeC7/Tnwr/098LP9OfSz/T3wu/yUyHP94eXn9nJ2e9lZWVuVoaGi0GBgYVBgYGAMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHR0dAYxMTHStLO0+2tqZvwrPhr/UH0v/09+Lf9PeCn/IzMW/xYaFv8WLhj/GlYs/wtEIP8JNhv/DEAk/wyURf8IulP/EKFQ/w85Iv8UGhP/M04g/019Lf9PgCv/UIAq/1F/K/8nNRn/amtr/szNzPvNzc3tgICA1hkZGfMXFxdHAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFxcXBRcXF54XFxevRERE87u6u/17enjuJz0Y/1GCLP9Ogij/T4Ar/ylAG/8hLhj/GiMY/xQjGP8LTSr/EnI8/xOLS/8Hulj/A75X/wi9V/8UnlD/FTYg/xYeE/83VSH/UYIq/1GDKv9Tgiz/IjIZ/3N1c/3Mzc31zc3N/J+fn/0aGhr0FxcXQgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFzoXFxf6ZWVl0LS0tOzNzMz+bm9t1StFG/9QhSr/UIYp/1CFKv9SgC7/TnQv/xsoFv8aUCr/ErNb/w1wNf8HUyr/D51T/xCgUP8NWSz/DT0f/xouHf8ZGhf/HiwU/0x5Kv9Thiv/VIUt/yY6G/9jZWL9zMzL+8zMzPWjo6P7HR0d5RgYGBwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhQICAg18zMzOrMzMz+zczM8VtcW/MxTB3/U4ct/1KIK/9SiCv/VIgr/zlcIv8ZRh//GKJN/wa/Vv8KjEX/DCwc/w8oHP8MLxv/EyEZ/xYaFf8iLRr/IzQW/z1jIv9Shij/VIgo/1WHKf8nPBz/UFJO/czMy9O1tbX4SkpK+xgYGNsAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGRkZQR4eHvaioqL8zMzM/cvMzP9ncV36S3Is/1WLK/9Viyr/VYss/0t3K/8eOxj/DoxB/wu8Vf8Fv1j/HLJZ/ws5Hv8OLRv/HXtH/ww2IP8UGhf/JzYc/1R8Mv9Viyr/VI0p/1SNKf9VjCz/Kj8b/ImKh+u+wL/+MzMz+xkZGdAXFxdmAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFjIcHBzfISEh/YqKivTMzMv+YGVa/jBLGf9XjCv/Vo0p/1CDLP8hOBj/DVMr/wm8WP8Ou1f/D7VY/x+EQP8SKBj/C04p/w66XP8Pp1L/DFAq/xQfF/8fMhL/UYEr/1ePKP9Wjyj/V44r/zBGHv9PT0/7uLm7/TAwMP0iIiK2FxcXZgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWVlZEBoaGp9QUFD2zc7M/WtxaP0lOxf/WZEt/1mQK/82UyH/FiEc/xFFJ/8QdTn/D18t/wxDH/8QKxz/DyQa/w6WTP8Ev1r/BL9Z/w60Wf8LWS7/FSQW/xwuFP89Yx//WJAr/1iSKf8vTBr/RERC/c3Nzv2ZmZn6MDAw/xcXF8oAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxd6Li4u/sbHxvxhYF72JjsX/1iUK/9Hdyb/EycP/xFNLf8LPx//CTke/w9FJf8OVC7/D1kz/w96QP8JvVv/BL9Z/wO/WP8Ev1f/EKxX/w4+Jv8RJBz/FyIU/052K/9ZlSr/PmIk/zIyL/3MzM39zMzM+nV1dfwZGRmxAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXFyAXFxdsFxcXo0pKSv7Kzsv8bnlo+TJRHf9Xki//K0oc/w9NJP8ZsVj/ErVZ/wy1WP8LuFz/DYxG/w2qVP8Hvlr/CL9W/wTAVP8IvVj/CZhI/w5aMP8PKBj/GFs4/w4rGv8bKBT/Qm0n/zpdIv9NTU7mzMzM/szMzPdkZGTxFxcX1AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxeuHR0d5zU1NfCQkJD8zMzM/GRtX/0yTxr/MlQc/xxEG/8WqFL/C7xY/w21VP8IvVj/D5pO/wwuHf8INh7/DWAw/xCNSf8Qn1D/Dmg1/w8nGv8VIhr/ESca/w91PP8Tkkv/EC0c/xchFP8kNR7/c3N0+8zMy/lhYWH4Ghoa+hcXF8YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGBgYqEJCQtbIyMj6zMzM+srMy/J2iWz5Kj8b/xopFP8qTSj/FEwr/w5GJv8QRSX/Dlkw/wtKJf8RYjP/Dm45/wtDI/8JLRz/Cywb/w0nGv8OLBj/DmEy/xGNSf8QmFD/Eo5F/yBUMP8aHxf/HCAZ/2VjYv67u7ruISEh8hgYGMMXFxc6AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6Q5OTnstra2/czMzPzLzMz7UFRO/iEzFv9BaSf/ID8W/xI6Hf8aRif/EyEW/xAjFP8TYi3/DbZW/xG+W/8NtFf/E51R/wluM/8OgUD/EaFQ/wy+Wv8MZjD/DiQY/xIiFv8ZLBj/NkQv/zE0Mf9ubGz8ysrJ/Xh4ePQaGhr7FxcXtQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhnGhoa4iMjI/+FhYXvy8vM5klMSP8lORf/YqIv/1ajMv9FqUX/N3s4/xYqFv8bczf/DLVX/wTAVv8NwFj/CcBX/wzAWP8Ivlb/BcBX/wa/V/8Fv1j/DIBA/xEeFP8hMBj/Q2gn/12QOP8xPSz/cnJ1/s3MzvzMzMz6RkZG8BcXF6MAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAG5ubhc+Pj7TSkpK9sjIyfE4Ozf+IDUS/2GlLP9cqif/UZQr/x84Ff8dWiz/FrpX/wXAV/8DwFf/Br9W/wW/Vf8CwVf/AsFX/wLAV/8CwFf/AsBX/w22WP8URyX/FxwV/xcfEf8nOBn/ISgf/2xsbvvOzc39zc3N+S8vL/oXFxeTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABkZGQVdXV03JSUl2kdHR/7GycXtTVhH+S9RG/9lqSr/Yqkm/1GCK/8VOxb/HKBI/xHAV/8Fv1f/B79W/w2tVP8OiEL/D7RW/wW7V/8Ivln/FL5W/w66Vf8VgTr/FTgf/yJFJv8lMSD/GhkY/xgYFv9iYmL3v8G/91xeXfoaHRzzFxcXlQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBinIiIi8zY2Nv+urq7yxsrE50VNPP8eMBP/Y6gu/1iVJv8aNA7/IH42/xa/U/8Jv1X/CMFV/wq+U/8RbjT/DycZ/ww3H/8IRij/FVos/yV2PP8bXS3/Cjoh/xo9KP8dNx7/GCEU/xYZEf8XGBb/ZWVl8nd4d94XGRjoFxkYXhcXFzIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGBgYyj09Pd3Hx8fpzc3N/czNyutfY1//Jjwb/2WrLv8+aCD/IDoa/yeVSP8WrUz/GLJQ/xSeT/8klEn/GVEn/xFAJP8XbTb/D2U1/w47IP8UKhr/GzMe/x0yIP8WKhX/GTEQ/zhdGv9Thy//HSYY/25vbOpsbWvsFxgXyBgYGBgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABcXF6A4ODjyoqKi8MbGxv3My8v/ZWdh/ylFGf9nsC7/PGkb/x45F/8RLRT/FDIb/xEsGv8TJRj/FSIW/xcgFf8PKRj/GJBF/wi/WP8TkUz/ECMW/xceFf8iOBL/QG4e/12jJ/9otin/Z7Qt/xosDv9rbWr7g4OC7xwcHPsXFxeuAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYGBhFGxsb5BoaGv1nZ2f/ysnI/21va/8pRxf/Z7Up/2OtKf9HhiH/O2we/ytMGv8aLxL/JD0T/z5nI/8zUR7/FSES/xNdMP8IvVf/FKZP/xcxGP8dLBf/YqMw/2e3Kf9nuCX/Z7gn/2i1Mf8rRR3/XV9e98zLy7xHR0esGBgYyQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA9PT2HMTEx/729uv1ub2n/N1gh/2WnMf9mqjH/Yacs/2esNP9prDb/aas6/2WoM/9orzL/Voow/xcgEf8XRCn/F41J/xZqM/8mQCH/Fx0R/0dtKf9EdyH/WpA0/1N9NP8xTCL/HCEY/4CCgP3Mzcv9Z2dn8RcXF7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcSQEBA0WRkZP/Bw8L/iI6K4yAoHf4WIhD/GCQQ/SEwF/wXJw7+GyoQ/hYkE/8jMRj+Hi0Q/Cw4JfUyMC//LDEv/xgeHP8tLSz/KCgq/ygqKf8oKif/NDk0/yYqKP8yNDT/TlBQ/o+QjvzHyMX9zMzL/4uLi/sZGRnrFhYWAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZGRkRFxcXvycnJ/+Wlpb/zMzM/szMzNSys7L3rKus/aGgofytrK33nJub/Jybmv2goKD4rq6u7ZOSktu8ubruycnI/7u7uv+srKz8srOz/ayrrPu+wL7+v8HA/cXGxP24ubj9ycnK/a2trP2bnJrzwsLB/szMzP6ZmZn8GRkZ+hcXFyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHBwcBBkZGeGAgID9zc3N+MzMzPvMzMz6ycnJ8X9/f/1zc3P/zc3N/c3Nzf3Nzc39y8vL/VZWVv42Njb4qqqq2szMzP/MzMz/qKio/zs7O/0oKCj+oaGh/sbGxv3Nzc39zc3N/X5+fv0dHR3+GRkZ+jIyMvyEhIT2NjY2/RgYGNsXFxcRAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAbGxubPz8/+qKiotiTk5PrsrKy0WhoaN8YGBj5KSkp/qampv3Nzc39zc3N/bm5ufokJCTpGxsboklJSeo4ODj+Jycn/iIiIv0YGBjGGBgY7CYmJvh9fX39kZGR/mNjY/ohISH6GBgYgxYWFjUYGBieGxsb/RcXF+cXFxcnAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAExMTAxcXF8wXFxfvFxcX8RcXF/kXFxf5FxcXhxoaGtpPT0/9d3d3/EZGRv0iIiLzGBgYyhcXF6QXFxfzFxcXshcXF4UXFxdjFxcXFxcXF58XFxf7Ghoa+xoaGugaGhq5FxcX1BcXFxwAAAAAFxcXBBcXF5oXFxdaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAXFxcJGBgYEBcXFxYXFxc7FxcXcxcXFxEXFxdtFxcX3xcXF8UXFxeoFxcXURYWFgwXFxcFFxcXJRgYGAEAAAAAAAAAAAAAAAAXFxcMFxcXThgYGD8YGBgYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABYWFhgXFxcCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==", -- Pine Tree Forest
        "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", -- Stump Field
        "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", -- Mountain Top Field
        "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", -- Coconut Field
        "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", -- Pepper Patch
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
            local resume_farm=changed and (farm_running or not not session.farm_after_claim)
            local resume_walk=changed and route_cache.busy and not resume_farm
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
            elseif resume_walk then navigate() end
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
local detail_card,nav_detail_live=card(farming,"Select a field and tap Walk",220)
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
        start_farming()
    else stop_farming() end
end)
do
    local function changed()
        if farm_running then start_farming() end
    end
    toggle(farming,"Anchor to one quadrant","anchor",changed)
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
    toggle(farming,"Auto Sprinklers","sprinklers",changed)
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
toggle(farming,"Face nearby bubbles","face_bubbles",function() facing.release() end)
toggle(farming,"Face own field balloons","face_balloons",function() facing.release() end)
toggle(farming,"Native path jumps","jump_routes")
card(farming,"Navigation test build: native + independent terrain routes. Cannon and background routing are disabled.",66)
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
-- Passive RemoteEvent inventory. No remotes are fired or invoked.
local remote_status_label
local function inspect_hive_remotes()
    if not session.active then return end
    local names={}
    local scanned=0
    for _,remote in ipairs(game:GetDescendants()) do
        if remote:IsA("RemoteEvent") or remote:IsA("RemoteFunction") then
            scanned+=1
            local path=remote:GetFullName()
            local normalized=path:lower()
            if normalized:find("hive") or normalized:find("claim") then
                table.insert(names,path)
            end
        end
    end
    table.sort(names)
    if #names==0 then
        remote_status_label.Text="Remote scan: "..scanned.." remotes, no hive/claim match"
        hive_status="No matching remote names; claiming method unknown"
    else
        local first=names[1]
        remote_status_label.Text="Remote matches: "..#names.." (tap to inspect)"
        hive_status="Hive remote candidate: "..first:sub(1,95)
    end
    shared_env.AriesHiveRemoteDiagnostics={
        scanned=scanned,
        matches=names,
        note="Inventory only. Remote names do not reveal required arguments."
    }
    print("[zxcghoul] Passive hive remote inventory, "..#names.." matches")
    for _,path in ipairs(names) do print("[zxcghoul]",path) end
end
local scan_remote_button=make("TextButton",hives,{
    Size=UDim2.new(1,-6,0,39),
    BackgroundColor3=colors.disabled,
    TextColor3=colors.text,
    Text="INSPECT HIVE REMOTES (READ ONLY)",
    Font=Enum.Font.GothamMedium,
    TextSize=11
})
rounded(scan_remote_button,8)
scan_remote_button.Activated:Connect(inspect_hive_remotes)
local _,remote_label=card(hives,"Remote scan: not started")
remote_status_label=remote_label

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
            local fraction=(weight-1)/199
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
        local function set_weight(weight)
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
        rows[index]={entry=entry,frame=frame}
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
        if tokens.Visible then build_rows() else end_drag() end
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
    Text="TERMINATE zxcghoul",
    Font=Enum.Font.GothamBold,
    TextSize=12
})
rounded(terminate_settings,9)
terminate_settings.Activated:Connect(stop_aries)
local launcher=make("TextButton",gui,{
    Position=UDim2.fromOffset(14,65),
    Size=UDim2.fromOffset(84,36),
    Text="[Z] zxcghoul",TextSize=12,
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
session.startup_stage="selecting dashboard"
select_page("Dashboard")
main.Visible=true
session.startup_stage="ready"
session.ready=true
print("[zxcghoul] Native navigation interface ready")
session.diagnostics.record("session","ready",{})
-- Optional hive startup must not prevent the interface from launching.
task.defer(function()
    if not session.active or settings.farming or farm_running then return end
    local ok,err=xpcall(function() claim_hive(true) end,session.diagnostics.trace("startup_hive"))
    if not ok then
        session.hive_claim_active=false
        hive_status="Startup hive claim failed: "..tostring(err):sub(1,120)
        warn("[zxcghoul] "..hive_status)
    end
end)
task.spawn(function()
    while gui.Parent and session.active do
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
        local pollen,capacity,honey=backpack_stats()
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
