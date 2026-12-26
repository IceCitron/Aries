-- Tadries | same-server corner support for Tadpole alts
-- Standalone build using Aries navigation and hive claiming from ef9ef407.
-- No collector, farming inputs, token targeting or orientation controllers.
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
local old_session=shared_env.TadriesSession or shared_env.AriesSession
if type(old_session)=="table" and type(old_session.stop)=="function" then
    pcall(old_session.stop)
end
local session={active=true}
shared_env.TadriesSession=session
-- One movement owner per local character, including a switch back to Aries.
shared_env.AriesSession=session
-- Local bounded recorder: no network requests, global logs or account data.
do
    local D={enabled=true,capacity=480,buffer={},head=1,count=0,total=0,dropped=0,started=os.clock(),schema=1,build="tadries-1.3",exports=0}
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
    if previous.Name=="TadriesUI" then previous:Destroy() end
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
local settings={leaderId=0,leaderName="",corner=1,drop_routes=true,ledge_jumps=true,auto_follow=false,anti_afk=true}
local T={enabled=false,cornerNames={"NW","NE","SW","SE"},status="Choose your main on the Players tab",laps=0}

local config_store={schema=1,status="Defaults",dirty=false,scheduled=false,closed=false}
do
    local C=config_store
    local http=game:GetService("HttpService")
    local filename="Tadries_config_"..tostring(player.UserId)..".json"
    local backup=filename..".bak"
    local allowed={"auto_follow","drop_routes","ledge_jumps","anti_afk"}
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
        if type(saved.leaderId)=="number" and saved.leaderId>0 and saved.leaderId%1==0 and saved.leaderId~=player.UserId then
            settings.leaderId=saved.leaderId
            settings.leaderName=type(saved.leaderName)=="string" and saved.leaderName:sub(1,32) or ""
        end
        if type(saved.corner)=="number" and T.cornerNames[saved.corner] then settings.corner=saved.corner end
    end
    function C.snapshot()
        local out={leaderId=settings.leaderId,leaderName=settings.leaderName,corner=settings.corner}
        for _,key in ipairs(allowed) do out[key]=settings[key] end
        return {schema=C.schema,settings=out}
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
local gui=make("ScreenGui",pg,{Name="TadriesUI",ResetOnSpawn=false,DisplayOrder=100})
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
        Text="[T]",TextSize=16,Font=Enum.Font.Code,BorderSizePixel=0,Active=false
    })
    rounded(mark,10)
    make("Frame",header,{
        Position=UDim2.new(0,0,1,-1),Size=UDim2.new(1,0,0,1),
        BackgroundColor3=colors.border,BorderSizePixel=0
    })
end
local title=label(header,"TADRIES",UDim2.new(1,-174,1,0))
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
local version=label(sidebar,"Tadries 1.3",UDim2.new(1,-20,0,20))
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
    local order=({Home=1,Players=2,Config=3,Debug=4})[name] or 5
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
local navigation_detail="Waiting for main"
local route_cache={busy=false,stats={plans=0,replans=0,stalls=0,hits=0}}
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
    -- The only UI action allowed here is the visible hive claim.
    local function resolve()
        local chosen,duplicate
        local function add(button)
            if not available(button) then return end
            if chosen and chosen~=button then duplicate=true end
            chosen=button
        end
        for _,obj in ipairs(pg:GetDescendants()) do
            if not obj:IsA("GuiObject") or obj:IsDescendantOf(gui) then continue end
            local text=caption(obj):gsub("^tap","")
            text=text:gsub("^eclaim","claim")
            if (text~="claimhive" and text~="claimthishive" and text~="claimahive") or not visible(obj) then continue end
            local button=control(obj)
            if button then
                add(button)
            else
                -- The mobile Tap button may be a sibling of the action caption.
                local group=obj:IsA("Frame") and obj or obj.Parent
                if not group or not group:IsA("GuiObject") then continue end
                for _,child in ipairs(group:GetChildren()) do
                    local label=caption(child)
                    if label=="tap" or label=="e" or normalize_name(child.Name)=="tapbutton" then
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
    local function click(name,valid)
        local deadline=os.clock()+2
        local button,why,x,y
        repeat
            if not session.active or not valid() then return false,"Cancelled" end
            button,why=resolve()
            if button then
                x,y=point(button)
                if x then break end
                why="control covered"
            end
            task.wait(.15)
        until os.clock()>=deadline
        if not x then return false,name.." | "..why end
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
                if resolve()~=button then return false,"Control changed" end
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
        if not received and (not ok or (not sent and detail~="Cancelled")) then
            ok,sent,detail=pcall(send,true)
        end
        connection:Disconnect()
        if not ok then return false,"Click unavailable: "..tostring(sent):sub(1,120) end
        return sent,detail
    end
    function session.clickAction(kind,name,valid)
        if kind~="claim" then return false,"Unsupported action" end
        if busy then return false,"Another click is in progress" end
        busy=true
        local restore=main.Visible
        if restore then main.Visible=false end
        local ok,sent,detail=pcall(click,name,valid)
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

local function walk_segment(humanoid,root,point,current,timeout,blocked,vertical_tolerance,through_radius,guard_ground,turn)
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
    local aim=point
    humanoid:MoveTo(aim)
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
        if turn and flat<=turn.radius and vertical<=3.5 then
            -- Slide the walking goal along the exit lane as we approach the
            -- bend. Hand off by forward progress, not distance to the old tip.
            local d=point-root.Position
            local remaining=d.X*turn.x+d.Z*turn.z
            if remaining<=turn.radius*.32 then return true end
            local lead=math.clamp((turn.radius-remaining)*1.3,0,turn.radius)
            if lead>turn.lead+.15 then
                turn.lead=lead
                aim=point+turn.out*lead
                humanoid:MoveTo(aim)
                last_command=now
            end
        end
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
            humanoid:MoveTo(aim);last_command=now;refreshed=true
            session.diagnostics.record("movement","command_refresh",{generation=current,goal=session.diagnostics.vec(point)})
        elseif now-last_command>=3.5 then
            humanoid:MoveTo(aim);last_command=now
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
    stop_hive_claim()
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
        config_store.changed(true)
        if callback then callback(settings[key]) end
        sync()
    end)
end

-- Follow the named player's live zone. Only inspect the field folders, never
-- pick a destination by proximity to a different player or to a field center.
local aliases={}
for _,name in ipairs(field_names) do
    local full=normalize_name(name)
    aliases[full]=name
    aliases[full:gsub("field$",""):gsub("forest$",""):gsub("patch$","")]=name
end
local function fieldAt(position)
    local best,chosen,height
    for _,parent in ipairs({workspace,workspace:FindFirstChild("Zones")}) do
        for _,name in ipairs({"FlowerZones","FieldZones","Fields"}) do
            local folder=parent:FindFirstChild(name)
            if not folder then continue end
            for _,zone in ipairs(folder:GetChildren()) do
                local field=aliases[normalize_name(zone.Name)]
                if not field or not (zone:IsA("BasePart") or zone:IsA("Model")) then continue end
                local cf,size=zone_bounds(zone)
                local p=cf:PointToObjectSpace(position)
                local dy=math.abs(p.Y)
                if math.abs(p.X)<=size.X*.5 and math.abs(p.Z)<=size.Z*.5
                    and dy<=math.max(8,size.Y*.5+4) and (not height or dy<height) then
                    best,chosen,height=zone,field,dy
                end
            end
        end
    end
    return best,chosen
end

-- Scale each side by 1/sqrt(8). Rectangular and rotated fields keep the same
-- area fraction. The walking loop is inset so the avatar clears the edge.
local function cornerBounds(size,corner)
    local width,depth=size.X/math.sqrt(8),size.Z/math.sqrt(8)
    local x=(corner%2==0 and 1 or -1)*(size.X-width)/2
    local z=(corner>2 and 1 or -1)*(size.Z-depth)/2
    return {x=x,z=z,rx=width/2,rz=depth/2}
end
local function contains(cf,rect,point)
    local p=cf:PointToObjectSpace(point)
    return math.abs(p.X-rect.x)<=rect.rx and math.abs(p.Z-rect.z)<=rect.rz
end
-- Start at bottom left in field coordinates. Keep the middle turn above
-- the bottom edge so the long return from lane four has its own path.
local sweep={
    {-1,1},  {-1,-1},
    {-1/3,-1},{-1/3,2/3},
    {1/3,2/3},{1/3,-1},
    {1,-1},  {1,1},
}
local function cornerLoop(cf,rect,params,height,scale)
    scale=scale or 1
    local points={}
    local dx=(rect.rx-math.min(2.8,rect.rx*.30))*scale
    local dz=(rect.rz-math.min(2.8,rect.rz*.30))*scale
    for _,pair in ipairs(sweep) do
        local raw=cf:PointToWorldSpace(Vector3.new(rect.x+dx*pair[1],0,rect.z+dz*pair[2]))
        local hit=workspace:Raycast(raw+Vector3.new(0,6,0),Vector3.new(0,-14,0),params)
        if not hit or hit.Normal.Y<.6 or decorative_surface(hit.Instance)
            or math.abs(hit.Position.Y-raw.Y)>6 then return nil end
        local p=hit.Position+Vector3.new(0,height,0)
        if not contains(cf,rect,p) then return nil end
        table.insert(points,p)
    end
    return points
end
-- Only round a clear corner. Limit the lead on short crossovers so the
-- two bends never overlap, even with a speed buff or a smaller sweep.
local function sweepTurn(h,start,goal,following,params,height)
    local a,b=goal-start,following-goal
    local incoming=math.sqrt(a.X*a.X+a.Z*a.Z)
    local outgoing=math.sqrt(b.X*b.X+b.Z*b.Z)
    local radius=math.min(math.clamp(.8+h.WalkSpeed*.16,3,6),incoming*.42,outgoing*.42)
    if radius<1.8 or math.abs(a.X*b.X+a.Z*b.Z)>.5*incoming*outgoing then return end
    local entry=goal-a*(radius/incoming)
    local exit=goal+b*(radius/outgoing)
    if not route_cache.walk_corridor(h,goal,exit,params,height,12,true)
        or not route_cache.walk_corridor(h,entry,exit,params,height,12,true) then return end
    return {radius=radius,x=a.X/incoming,z=a.Z/incoming,out=b*(1/outgoing),lead=0}
end
local function stepTo(h,root,goal,id,params,cf,bounds,following,height)
    if at_position(root,goal,1.2) then return true end
    if route_cache.clear_walk(h,root,goal,params,180) then
        local seconds=math.clamp((goal-root.Position).Magnitude/math.max(h.WalkSpeed,1)+2,3,12)
        local turn=following and sweepTurn(h,root.Position,goal,following,params,height)
        return walk_segment(h,root,goal,id,seconds,nil,3.5,1.5,true,turn)
    end
    -- Permit a short detour around obstacles, confined to the current area.
    local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=false,WaypointSpacing=4})
    local ok=session.diagnostics.compute(path,root.Position,goal,"corner")
    local reached=false
    if ok and path.Status==Enum.PathStatus.Success and navigation_active(id,h) then
        local safe=true
        for _,wp in ipairs(path:GetWaypoints()) do
            if wp.Action==Enum.PathWaypointAction.Jump or not contains(cf,bounds,wp.Position) then
                safe=false;break
            end
        end
        if safe then reached=follow_field_path(path,h,root,goal,id) end
    end
    path:Destroy()
    return reached and at_position(root,goal,3)
end

local function patrol(zone,field,h,root,id)
    local function active()
        return T.enabled and zone.Parent and root.Parent==h.Parent and navigation_active(id,h)
    end
    local cf,size=zone_bounds(zone)
    local area={x=0,z=0,rx=size.X/2,rz=size.Z/2}
    local rect=cornerBounds(size,settings.corner)
    local function inField()
        return contains(cf,area,root.Position) and math.abs(cf:PointToObjectSpace(root.Position).Y)<=math.max(9,size.Y*.5+4)
    end
    if not inField() then
        route_cache.deadline=os.clock()+120
        route_cache.stats.plans,route_cache.stats.replans,route_cache.stats.stalls=0,0,0
        navigation_status="Traveling to "..field
        if h.AutoJumpEnabled then
            h.AutoJumpEnabled=false
            route_cache.autoJumpOwner=h
        end
        route_cache.walk_center(h,root,zone,field,id,false)
        if id~=generation then return end
        route_cache.restore_auto_jump()
        route_cache.deadline=nil
        if not active() or not inField() then return "Could not reach "..field end
    end
    local params=ground_params(h.Parent,root)
    local ground=workspace:Raycast(root.Position,Vector3.new(0,-10,0),params)
    local height=ground and math.clamp(root.Position.Y-ground.Position.Y,2,4.5) or 3
    local label=T.cornerNames[settings.corner].." corner of "..field
    -- Retry a blocked leg, then inset the complete sweep. Skipping a turn
    -- would cut diagonally through the lanes and count an incomplete lap.
    for _,scale in ipairs({1,.85,.7}) do
        if not active() then return end
        local points=cornerLoop(cf,rect,params,height,scale)
        if not points then continue end
        local index,joined,retrying=1,false,false
        while active() do
            if not inField() then return "Left field" end
            local inside=contains(cf,rect,root.Position)
            navigation_status=(inside and "Walking · " or "Joining · ")..label
            navigation_detail="Point "..index.."/"..#points.." · "..T.laps.." loops"
            local nextIndex=index%#points+1
            local started=os.clock()
            local reached=stepTo(h,root,points[index],id,params,cf,inside and rect or area,
                inside and points[nextIndex],height)
            if not active() then return end
            if reached then
                if index==1 and joined then T.laps+=1 end
                joined,retrying=true,false
                index=nextIndex
                -- Moving legs already yield on Heartbeat. Only yield here
                -- for an immediate arrival, e.g. coincident points.
                if os.clock()-started<.001 then task.wait() end
            elseif retrying then
                break
            else
                retrying=true
                task.wait(.2)
            end
        end
    end
    return "Corner blocked, checking again"
end

-- A new field, corner, or character invalidates the previous movement worker.
local function cancelWalk()
    if not T.worker then return end
    T.worker=nil
    cancel_navigation()
end
local function beginWalk(zone,field,h,root)
    cancelWalk()
    generation+=1
    local id=generation
    T.worker,T.character=id,h.Parent
    settings.field=field
    route_cache.busy=true
    session.diagnostics.record("support","join",{field=field,corner=T.cornerNames[settings.corner]})
    task.spawn(function()
        local ok,reason=xpcall(function() return patrol(zone,field,h,root,id) end,session.diagnostics.trace("support"))
        if T.worker~=id then return end
        cancelWalk()
        navigation_status=ok and (reason or "Rechecking character") or "Walk interrupted"
        navigation_detail=ok and "Retrying shortly" or tostring(reason):sub(1,150)
        T.retry=os.clock()+3
    end)
end

local function resetTarget()
    cancelWalk()
    T.zone,T.field,T.candidate,T.since,T.missingSince=nil,nil,nil,nil,nil
    T.retry,T.laps=0,0
    navigation_status,navigation_detail="Idle","Waiting for a field"
end
local function setFollow(active)
    resetTarget()
    T.enabled=active and settings.leaderId>0 and settings.leaderId~=player.UserId
    if not T.enabled then
        stop_hive_claim()
        T.status=settings.leaderId==0 and "Choose your main on the Players tab" or "Paused"
        return
    end
    stop_hive_claim()
    T.nextClaim=0
    T.status="Looking for your main"
end
local function liveRig(owner)
    local char=owner and owner.Character
    local h=char and char:FindFirstChildOfClass("Humanoid")
    local root=char and char:FindFirstChild("HumanoidRootPart")
    if h and h.Health>0 and root and root.Parent==char then return h,root end
end

local function followTick(now)
    if not T.enabled then return end
    local leader=Players:GetPlayerByUserId(settings.leaderId)
    local _,leaderRoot=liveRig(leader)
    if not leaderRoot or leader==player then
        T.candidate=nil
        T.missingSince=T.missingSince or now
        if not leader or now-T.missingSince>=4 then
            if T.zone then resetTarget() end
            if session.hive_claim_active then stop_hive_claim();T.nextClaim=0 end
        end
        T.status=leader and "Waiting for main to respawn" or "Waiting for main in this server"
        return
    end
    T.missingSince=nil
    local zone,name=fieldAt(leaderRoot.Position)
    -- Ignore fields the main only runs through. Keep supporting the last field
    -- during a trip to the hive, until the main settles in another field.
    if zone~=T.candidate then T.candidate,T.since=zone,now end
    if zone and zone~=T.zone and now-T.since>=1.25 then
        cancelWalk()
        T.zone,T.field,T.laps,T.retry=zone,name,0,0
    end
    if T.zone and not T.zone.Parent then resetTarget() end
    local h,root=liveRig(player)
    if not h or root.Anchored or h.WalkSpeed<=0 then
        cancelWalk()
        T.status="Waiting for this alt to respawn or move"
        return
    end
    if T.worker and T.character~=h.Parent then cancelWalk() end
    if session.hive_claim_active then T.status="Claiming a hive";return end
    if not get_owned_hive() then
        cancelWalk()
        if now>=T.nextClaim then
            T.nextClaim=now+30
            claim_hive(true)
        end
        T.status=hive_status
        return
    end
    if not T.zone then
        T.status=zone and "Checking "..name or "Waiting for main to enter a field"
        return
    end
    T.status=zone==T.zone and "Main in "..T.field or zone and "Checking "..name or "Holding "..T.field.." while main is away"
    if not T.worker and now>=T.retry then beginWalk(T.zone,T.field,h,root) end
end

-- Main selection is local to this alt. A display name is never used as identity.
local home=new_page("Home")
local roster=new_page("Players")
local config=new_page("Config")
local debugPage=new_page("Debug")
local function button(parent,title,pressed)
    local b=make("TextButton",parent,{Size=UDim2.new(1,-6,0,44),Font=Enum.Font.GothamBold,TextSize=12,
        TextWrapped=true,Text=title,TextColor3=colors.background,BackgroundColor3=colors.accent,BorderSizePixel=0})
    rounded(b,10)
    b.Activated:Connect(pressed)
    return b
end
local function mainName()
    return settings.leaderId>0 and ("@"..settings.leaderName) or "Select main"
end

local mainButton=button(home,"Choose main",function() select_page("Players") end)
local run=button(home,"Start following",function()
    if settings.leaderId==0 then select_page("Players");return end
    setFollow(not T.enabled)
end)
local _,live=card(home,"",74)
local _,hint=card(home,"Four passes, then back along the bottom of your corner. Covers about one eighth of the field. No wand or pickup chasing.",68)
hint.TextSize=11;hint.TextColor3=colors.muted
local choices=make("Frame",home,{Size=UDim2.new(1,-6,0,94),BackgroundTransparency=1})
local cornerButtons={}
local function drawCorners()
    for i,b in ipairs(cornerButtons) do
        b.BackgroundColor3=i==settings.corner and colors.accent or colors.card
        b.TextColor3=i==settings.corner and colors.background or colors.text
    end
end
for i,name in ipairs(T.cornerNames) do
    local b=button(choices,name,function()
        if settings.corner==i then return end
        settings.corner=i
        config_store.changed(true)
        cancelWalk()
        T.laps,T.retry=0,0
        drawCorners()
    end)
    b.Size=UDim2.new(.5,-4,0,43)
    b.Position=UDim2.new((i-1)%2*.5,i%2==0 and 4 or 0,0,i>2 and 50 or 0)
    cornerButtons[i]=b
end
drawCorners()
local _,hiveLive=card(home,"",44)
local _,rosterHint=card(roster,"Select your main from this server. The selection is saved by account ID.",56)
rosterHint.TextSize=12
local rosterRows={}
local function refreshPlayers()
    local here={}
    for _,other in ipairs(Players:GetPlayers()) do
        if other==player or other.UserId<=0 then continue end
        local id=other.UserId
        here[id]=true
        if not rosterRows[id] then
            rosterRows[id]=button(roster,"",function()
                local owner=Players:GetPlayerByUserId(id)
                if not owner or owner==player then return end
                if settings.leaderId~=id then setFollow(false) end
                settings.leaderId,settings.leaderName=id,owner.Name
                if not T.enabled then T.status="Ready to follow @"..owner.Name end
                config_store.changed(true)
                select_page("Home")
            end)
        end
        rosterRows[id].Text=(id==settings.leaderId and "Selected   " or "")..other.DisplayName.."   @"..other.Name
    end
    for id,row in pairs(rosterRows) do
        if not here[id] then row:Destroy();rosterRows[id]=nil end
    end
    rosterHint.Text=next(here) and "Choose your main by @username, then start following on Home."
        or "No other players here yet. Join the same server as your main."
end
toggle(config,"Start following saved main on load","auto_follow")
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
toggle(config,"Ledge drops during travel","drop_routes")
toggle(config,"Ledge jumps during travel","ledge_jumps")
local _,savedState=card(config,"",52)
card(config,"If your main goes to the hive, this alt keeps walking in the last field. Leaving the server pauses movement until the same account returns.",84)
local _,details=card(debugPage,"",86)
local export=make("TextBox",debugPage,{Size=UDim2.new(1,-6,0,116),Text="",PlaceholderText="Local route report",
    Font=Enum.Font.Code,TextSize=11,TextWrapped=true,MultiLine=true,ClearTextOnFocus=false,
    TextColor3=colors.text,BackgroundColor3=colors.card,BorderSizePixel=0,ClipsDescendants=true})
rounded(export,8)
session.diagnostics.snapshot=function()
    return {field=T.field,corner=T.cornerNames[settings.corner],laps=T.laps,following=T.enabled,
        status=T.status,hive=hive_status,navigation=navigation_status,detail=navigation_detail,anti_afk=session.antiAFK}
end
button(debugPage,"Copy JSON report",function()
    local raw=session.diagnostics.report()
    local copy=setclipboard or toclipboard
    if type(copy)=="function" and pcall(copy,raw) then export.Text="Report copied"
    else export.Text=raw;export:CaptureFocus();export.CursorPosition=#raw+1;export.SelectionStart=1 end
end)

local function updateUI()
    if not main.Visible then return end
    if roster.Visible then refreshPlayers() end
    mainButton.Text=settings.leaderId>0 and ("Main   "..mainName().."     ·     Change") or "Choose main"
    run.Text=T.enabled and "Stop following" or "Start following"
    live.Text=T.status.."\n"..navigation_status.."\n"..T.cornerNames[settings.corner].." corner   ·   "..T.laps.." loops"
    hiveLive.Text="Hive  ·  "..hive_status
    savedState.Text=config_store.status
    details.Text=navigation_status.."\n"..navigation_detail
end
stop_button.Activated:Connect(function()
    setFollow(false)
    updateUI()
end)

local launcher=make("TextButton",gui,{
    Position=UDim2.fromOffset(14,65),
    Size=UDim2.fromOffset(84,36),
    Text="TADRIES",TextSize=12,
    Font=Enum.Font.GothamBold,BorderSizePixel=0,
    BackgroundColor3=colors.accent,
    TextColor3=colors.background
})
rounded(launcher,12)
make("UIStroke",launcher,{Color=colors.border,Thickness=1})
launcher.Activated:Connect(function()
    main.Visible=not main.Visible
    if main.Visible then updateUI() end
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

local function cleanup()
    if not session.active then return end
    session.active=false
    session.stopAntiAFK()
    setFollow(false)
    config_store.close()
    movement:Disconnect();release:Disconnect()
    if shared_env.TadriesSession==session then shared_env.TadriesSession=nil end
    if shared_env.AriesSession==session then shared_env.AriesSession=nil end
end
local function terminate()
    cleanup()
    gui:Destroy()
end
session.stop=terminate
gui.Destroying:Connect(cleanup)
button(config,"Terminate Tadries",terminate)
select_page(settings.leaderId>0 and "Home" or "Players")
if settings.auto_follow and settings.leaderId>0 then setFollow(true) end
updateUI()
task.spawn(function()
    while gui.Parent and session.active do
        local ok,err=pcall(followTick,os.clock())
        if not ok then
            cancelWalk()
            T.status="Checking server again"
            navigation_detail=tostring(err):sub(1,120)
            session.diagnostics.record("support","check_error",{message=navigation_detail})
        end
        updateUI()
        task.wait(ok and .4 or 2)
    end
end)
