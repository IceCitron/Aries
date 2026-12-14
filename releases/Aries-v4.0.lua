-- Luau | Main.lua | Roblox client | BSSR remake navigation prototype
-- Requires Workspace.Zones.Flowers; map compatibility outside the remake is unverified.
local Players=game:GetService("Players")
local PathfindingService=game:GetService("PathfindingService")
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
for _,previous in ipairs(pg:GetChildren()) do
    if previous.Name=="AriesUI" then previous:Destroy() end
end
local colors={
    background=Color3.fromRGB(242,242,244),
    sidebar=Color3.fromRGB(229,229,232),
    card=Color3.fromRGB(235,235,238),
    accent=Color3.fromRGB(48,48,52),
    text=Color3.fromRGB(38,38,42),
    muted=Color3.fromRGB(128,128,134),
    disabled=Color3.fromRGB(212,212,216),
    border=Color3.fromRGB(218,218,221)
}
local field_names={
    "Sunflower Field","Dandelion Field","Mushroom Field",
    "Blue Flower Field","Clover Field","Spider Field","Bamboo Field",
    "Strawberry Field","Pineapple Patch","Pumpkin Patch","Cactus Field",
    "Rose Field","Pine Tree Forest","Stump Field","Mountain Top Field",
    "Coconut Field","Pepper Patch"
}
local field_index=1
local settings={walking=false,farming=false,field=field_names[field_index],jump_routes=true,cannon_routes=false,convert=false,tokens=false,quests=false}
local function make(class,parent,properties)
    local instance=Instance.new(class)
    for key,value in pairs(properties or {}) do instance[key]=value end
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
    Size=UDim2.fromScale(.9,.8),
    BackgroundColor3=colors.background,
    BorderSizePixel=0,ClipsDescendants=true
})
rounded(main,14)
make("UISizeConstraint",main,{MaxSize=Vector2.new(700,460)})
local header=make("Frame",main,{
    Size=UDim2.new(1,0,0,48),
    BackgroundColor3=colors.background,BorderSizePixel=0,Active=true
})
local title=label(header,"♈  ARIES",UDim2.new(1,-70,1,0))
title.Position=UDim2.fromOffset(16,0)
title.TextSize=20
title.Font=Enum.Font.GothamBold
local close=make("TextButton",header,{
    Position=UDim2.new(1,-38,0,9),
    Size=UDim2.fromOffset(30,30),
    Text="×",TextSize=22,
    BackgroundColor3=colors.sidebar,TextColor3=colors.text
})
rounded(close)
local stop_button=make("TextButton",header,{
    Position=UDim2.new(1,-106,0,9),
    Size=UDim2.fromOffset(62,30),
    Text="STOP",TextSize=12,
    Font=Enum.Font.GothamBold,
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    AutoButtonColor=true
})
rounded(stop_button)
local sidebar=make("Frame",main,{
    Position=UDim2.fromOffset(0,48),
    Size=UDim2.new(.28,0,1,-48),
    BackgroundColor3=colors.sidebar,BorderSizePixel=0
})
local subtitle=label(sidebar,"BEE EDITION",UDim2.new(1,-20,0,30))
subtitle.Position=UDim2.fromOffset(10,6)
subtitle.TextSize=10
subtitle.TextColor3=colors.muted
local nav=make("Frame",sidebar,{
    Position=UDim2.fromOffset(8,42),
    Size=UDim2.new(1,-16,1,-76),BackgroundTransparency=1
})
make("UIListLayout",nav,{Padding=UDim.new(0,7)})
local version=label(sidebar,"ARIES / v4.0",UDim2.new(1,-20,0,20))
version.Position=UDim2.new(0,10,1,-25)
version.TextSize=10
version.TextColor3=colors.muted
local body=make("Frame",main,{
    Position=UDim2.new(.28,12,0,60),
    Size=UDim2.new(.72,-24,1,-72),
    BackgroundTransparency=1
})
local pages={}
local tabs={}
local function select_page(name)
    for key,page in pairs(pages) do
        local active=key==name
        page.Visible=active
        animate(tabs[key],{
            BackgroundColor3=active and colors.accent or colors.card,
            TextColor3=active and colors.background or colors.text
        })
    end
end
local function new_page(name)
    local tab=make("TextButton",nav,{
        Size=UDim2.new(1,0,0,36),Text=name,TextSize=12,
        BackgroundColor3=colors.card,TextColor3=colors.text,
        Font=Enum.Font.GothamMedium
    })
    rounded(tab)
    tabs[name]=tab
    local page=make("ScrollingFrame",body,{
        Size=UDim2.fromScale(1,1),
        BackgroundTransparency=1,BorderSizePixel=0,
        AutomaticCanvasSize=Enum.AutomaticSize.Y,
        CanvasSize=UDim2.new(),
        ScrollBarThickness=3,Visible=false
    })
    make("UIListLayout",page,{Padding=UDim.new(0,8)})
    local heading=label(page,name,UDim2.new(1,-6,0,36))
    heading.TextSize=22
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
    rounded(frame)
    make("UIStroke",frame,{Color=colors.border,Thickness=1})
    local text=label(frame,value,UDim2.new(1,-24,1,0))
    text.Position=UDim2.fromOffset(12,0)
    return frame,text
end
local stop_hive_claim=function() end
local generation=0
local navigation_status="Idle"
local navigation_detail="Select a field and tap Walk"
local taught_routes={}
local active_recording=nil
local recording_serial=0
local function cancel_navigation()
    generation+=1
    recording_serial+=1
    active_recording=nil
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

local function field_destinations(target,character,root)
    local cf,size=zone_bounds(target)
    local points,seen={},{}
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    local excluded={character}
    if target:IsA("BasePart") and not target.CanCollide then
        table.insert(excluded,target)
    end
    params.FilterDescendantsInstances=excluded
    pcall(function() params.RespectCanCollide=true end)
    local function add_point(p)
        local key=math.floor(p.X+.5)..":"..math.floor(p.Y+.5)..":"..math.floor(p.Z+.5)
        if not seen[key] then seen[key]=true;table.insert(points,p) end
    end
    local function sample(x,z)
        local p=cf:PointToWorldSpace(Vector3.new(x,0,z))
        local origin=Vector3.new(p.X,cf.Position.Y+size.Y/2+8,p.Z)
        local hit=workspace:Raycast(origin,Vector3.new(0,-math.max(28,size.Y+20),0),params)
        -- Navigation mesh endpoints should be above a real floor, not on
        -- the upper face of an invisible field-volume marker.
        if hit and hit.Normal.Y>.5 and math.abs(hit.Position.Y-cf.Position.Y)<=math.max(12,size.Y/2+5) then
            add_point(hit.Position+Vector3.new(0,1.5,0))
            add_point(hit.Position+Vector3.new(0,3,0))
        end
        add_point(Vector3.new(p.X,cf.Position.Y,p.Z))
        add_point(Vector3.new(p.X,cf.Position.Y-size.Y/2+2.5,p.Z))
    end
    sample(0,0)
    local dx,dz=size.X*.30,size.Z*.30
    sample(dx,0);sample(-dx,0);sample(0,dz);sample(0,-dz)
    sample(dx,dz);sample(dx,-dz);sample(-dx,dz);sample(-dx,-dz)
    return points,cf,size
end

local function navigation_active(current,humanoid)
    return current==generation and session.active and humanoid.Parent~=nil and humanoid.Health>0
end

local function at_position(root,point,radius)
    local delta=root.Position-point
    return Vector2.new(delta.X,delta.Z).Magnitude<=radius and math.abs(delta.Y)<=7
end

local function walk_segment(humanoid,root,point,current,timeout,blocked)
    if not navigation_active(current,humanoid) then return false end
    if at_position(root,point,2.2) then return true end
    local finished,reached=false,false
    local connection=humanoid.MoveToFinished:Connect(function(success)
        finished=true
        reached=success
    end)
    local started=os.clock()
    local start_position=root.Position
    humanoid:MoveTo(point)
    while navigation_active(current,humanoid) and os.clock()-started<timeout do
        if at_position(root,point,2.8) or (finished and reached) then
            connection:Disconnect()
            return true
        end
        if blocked and blocked() then break end
        if finished and not reached then break end
        if os.clock()-started>3 and (root.Position-start_position).Magnitude<.5 then break end
        task.wait(.1)
    end
    connection:Disconnect()
    return navigation_active(current,humanoid) and at_position(root,point,3)
end

local function follow_field_path(path,humanoid,root,destination,current)
    local waypoints=path:GetWaypoints()
    local blocked_index
    local connection=path.Blocked:Connect(function(index)
        blocked_index=index
    end)
    local function finish(ok)
        connection:Disconnect()
        return ok
    end
    navigation_detail="Path ready: "..#waypoints.." waypoints"
    for index,waypoint in ipairs(waypoints) do
        if not navigation_active(current,humanoid) then return finish(false) end
        if blocked_index and blocked_index>=index then return finish(false) end
        local jumping=waypoint.Action==Enum.PathWaypointAction.Jump
        if jumping or not at_position(root,waypoint.Position,2.2) then
            if jumping and humanoid.FloorMaterial~=Enum.Material.Air then
                humanoid.Jump=true
            end
            navigation_status=(jumping and "Jump waypoint: " or "Walking: ")..math.floor((root.Position-destination).Magnitude).." studs"
            navigation_detail="Waypoint "..index.."/"..#waypoints
            local timeout=math.clamp((root.Position-waypoint.Position).Magnitude/math.max(humanoid.WalkSpeed,1)+4,4,8)
            if not walk_segment(humanoid,root,waypoint.Position,current,timeout,function()
                return blocked_index~=nil and blocked_index>=index
            end) then return finish(false) end
        end
    end
    return finish(at_position(root,destination,5))
end

-- Grounded, collision-aware A* fallback. All actual movement uses MoveTo.
-- No collision flags, gates, character speed, or positions are modified.
local function approach_field(humanoid,root,cf,size,current,budget)
    local center=cf.Position
    local character=humanoid.Parent
    local spacing=5
    budget=budget or 55
    local height_limit=math.max(7,size.Y/2+4)
    local function inside(p)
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
    local function floor_at(x,z,reference_y)
        local hit=workspace:Raycast(Vector3.new(x,reference_y+4,z),Vector3.new(0,-8,0),params)
        if not hit or hit.Normal.Y<.55 or math.abs(hit.Position.Y-reference_y)>3.25 then return nil end
        return hit.Position
    end
    local gravity=workspace.Gravity
    local jump_velocity=humanoid.UseJumpPower and humanoid.JumpPower or math.sqrt(2*gravity*humanoid.JumpHeight)
    local max_rise=math.min(3.5,jump_velocity*jump_velocity/(2*math.max(gravity,1))*.6)
    local function jump_floor(x,z,from)
        if not settings.jump_routes or max_rise<2.2 then return nil end
        local hit=workspace:Raycast(Vector3.new(x,from.Y+max_rise+.3,z),Vector3.new(0,-max_rise,0),params)
        if not hit or hit.Normal.Y<.7 then return nil end
        local rise=hit.Position.Y-from.Y
        if rise<.8 or rise>max_rise then return nil end
        return hit.Position
    end
    local function clear_jump(from,to)
        if not settings.jump_routes then return false end
        local delta=to-from
        local horizontal=Vector3.new(delta.X,0,delta.Z)
        if delta.Y<.8 or delta.Y>max_rise or horizontal.Magnitude>7.2 then return false end
        local discriminant=jump_velocity*jump_velocity-2*gravity*delta.Y
        if discriminant<=0 then return false end
        local flight=(jump_velocity+math.sqrt(discriminant))/math.max(gravity,1)
        if horizontal.Magnitude>humanoid.WalkSpeed*flight*.75 then return false end
        local apex=delta.Y+.5
        local body=Vector3.new(3.2,3.6,3.2)
        local offset=Vector3.new(0,2.9,0)
        if workspace:Blockcast(CFrame.new(from+offset),body,Vector3.new(0,apex,0),params) then return false end
        if workspace:Blockcast(CFrame.new(from+offset+Vector3.new(0,apex,0)),body,horizontal,params) then return false end
        return not workspace:Blockcast(CFrame.new(to+offset+Vector3.new(0,.5,0)),body,Vector3.new(0,-.45,0),params)
    end
    local function clear_edge(from,to)
        local middle=(from+to)/2
        local mid_floor=floor_at(middle.X,middle.Z,middle.Y)
        if not mid_floor then return false end
        local offset=Vector3.new(0,2.9,0)
        local delta=to-from
        if delta.Magnitude<.1 then return true end
        local hit=workspace:Blockcast(CFrame.new(from+offset),Vector3.new(3.4,3.6,3.4),delta,params)
        if hit then return false end
        -- Additional body-height rays guard against a cast starting in contact.
        local horizontal=Vector3.new(delta.X,0,delta.Z)
        if horizontal.Magnitude>.1 then
            local side=Vector3.new(-horizontal.Z,0,horizontal.X).Unit*1.4
            for _,shift in ipairs({Vector3.zero,side,-side}) do
                if workspace:Raycast(from+Vector3.new(0,2.5,0)+shift,delta,params) then
                    return false
                end
            end
        end
        return true
    end
    if inside(root.Position) then return true,"Already inside field" end
    local started=os.clock()
    local blocked_edges={}
    local directions={{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}
    local origin=start_hit.Position
    local function key(x,z,y)
        return x..":"..z..":"..math.floor(y+.5)
    end
    local function heuristic(p)
        local q=cf:PointToObjectSpace(p)
        local dx=math.max(0,math.abs(q.X)-math.max(2,size.X*.42))
        local dz=math.max(0,math.abs(q.Z)-math.max(2,size.Z*.42))
        return math.sqrt(dx*dx+dz*dz)+math.max(0,math.abs(q.Y)-height_limit)
    end
    local function plan(start_floor)
        local ix=math.floor((start_floor.X-origin.X)/spacing+.5)
        local iz=math.floor((start_floor.Z-origin.Z)/spacing+.5)
        local start_key=key(ix,iz,start_floor.Y)
        local first={x=ix,z=iz,p=start_floor,g=0,f=heuristic(start_floor),id=start_key}
        local open={first}
        local best={[start_key]=first}
        local closed={}
        local expanded=0
        local goal
        local limit_x=math.abs(center.X-origin.X)+math.max(45,size.X/2+15)
        local limit_z=math.abs(center.Z-origin.Z)+math.max(45,size.Z/2+15)
        local deadline=math.min(os.clock()+10,started+budget)
        while #open>0 and expanded<1200 and os.clock()<deadline do
            if not navigation_active(current,humanoid) then return nil,"Cancelled" end
            local index=1
            for i=2,#open do if open[i].f<open[index].f then index=i end end
            local node=open[index]
            open[index]=open[#open]
            open[#open]=nil
            if best[node.id]==node and not closed[node.id] then
                closed[node.id]=true
                expanded+=1
                if inside(node.p+Vector3.new(0,root_height,0)) then goal=node;break end
                for _,direction in ipairs(directions) do
                    local nx,nz=node.x+direction[1],node.z+direction[2]
                    local x,z=origin.X+nx*spacing,origin.Z+nz*spacing
                    if math.abs(x-origin.X)<=limit_x and math.abs(z-origin.Z)<=limit_z then
                        local floor=floor_at(x,z,node.p.Y)
                        local jumping=false
                        if not floor or not clear_edge(node.p,floor) then
                            floor=jump_floor(x,z,node.p)
                            jumping=floor~=nil and clear_jump(node.p,floor)
                            if not jumping then floor=nil end
                        end
                        if floor then
                            local id=key(nx,nz,floor.Y)
                            local cost=node.g+(floor-node.p).Magnitude+(jumping and 2 or 0)
                            local edge=node.id..">"..id
                            if not closed[id] and (not best[id] or cost<best[id].g)
                                and not blocked_edges[edge] then
                                local next_node={x=nx,z=nz,p=floor,g=cost,f=cost+heuristic(floor),id=id,parent=node,edge=edge,jump=jumping}
                                best[id]=next_node
                                table.insert(open,next_node)
                            end
                        end
                    end
                end
                if expanded%24==0 then
                    navigation_status="Finding detour ("..expanded.." nodes)"
                    task.wait()
                end
            end
        end
        if not goal then return nil,"No clear ground detour ("..expanded.." nodes)" end
        local route={}
        while goal.parent do
            table.insert(route,1,goal)
            goal=goal.parent
        end
        return route
    end
    for attempt=1,3 do
        if not navigation_active(current,humanoid) or os.clock()-started>budget then break end
        local floor=workspace:Raycast(root.Position+Vector3.new(0,1,0),Vector3.new(0,-10,0),params)
        if not floor then return false,"Floor unavailable" end
        local route,reason=plan(floor.Position)
        if not route then return false,reason end
        local failed=false
        for index,node in ipairs(route) do
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            if os.clock()-started>budget then return false,"Detour timed out" end
            local actual_floor=workspace:Raycast(root.Position+Vector3.new(0,1,0),Vector3.new(0,-10,0),params)
            local clear=actual_floor and ((node.jump and clear_jump(actual_floor.Position,node.p)) or
                (not node.jump and clear_edge(actual_floor.Position,node.p)))
            if not clear then
                blocked_edges[node.edge]=true
                failed=true
                break
            end
            navigation_status=(node.jump and "Jump shortcut " or "Following detour ")..index.."/"..#route
            local target=node.p+Vector3.new(0,root_height,0)
            if node.jump then
                if humanoid.FloorMaterial==Enum.Material.Air then failed=true;break end
                humanoid.Jump=true
            end
            if not walk_segment(humanoid,root,target,current,4) then
                blocked_edges[node.edge]=true
                failed=true
                break
            end
            if inside(root.Position) then return true,"Field reached by clear detour" end
        end
        if not failed and inside(root.Position) then return true,"Field reached by clear detour" end
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        humanoid:MoveTo(root.Position)
        navigation_status="Detour blocked; replanning"
    end
    return false,"No collision-free detour found"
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
    local cannon=find_red_cannon()
    if not cannon then return false,"Red Cannon not found" end
    local cf,size=zone_bounds(cannon)
    if math.abs(root.Position.Y-field_cf.Position.Y)<12 then return false,"Already near field elevation" end
    if (root.Position-cf.Position).Magnitude>140 then return false,"Too far from Red Cannon" end
    local character=humanoid.Parent
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={character,cannon}
    params.RespectCanCollide=true
    local candidates={}
    for _,v in ipairs({Vector3.new(1,0,0),Vector3.new(-1,0,0),Vector3.new(0,0,1),Vector3.new(0,0,-1)}) do
        local extent=v.X~=0 and size.X/2 or size.Z/2
        local p=cf:PointToWorldSpace(v*(extent+3))
        local hit=workspace:Raycast(p+Vector3.new(0,10,0),Vector3.new(0,-25,0),params)
        if hit and hit.Normal.Y>.5 then table.insert(candidates,hit.Position+Vector3.new(0,2.5,0)) end
    end
    table.sort(candidates,function(a,b) return (a-root.Position).Magnitude<(b-root.Position).Magnitude end)
    local reached=(root.Position-cf.Position).Magnitude<=8
    for _,p in ipairs(candidates) do
        if reached or not navigation_active(current,humanoid) then break end
        navigation_status="Walking to Red Cannon"
        local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4})
        local ok=pcall(function() path:ComputeAsync(root.Position,p) end)
        if ok and path.Status==Enum.PathStatus.Success and navigation_active(current,humanoid) then
            reached=follow_field_path(path,humanoid,root,p,current)
        elseif (root.Position-p).Magnitude<8 and navigation_active(current,humanoid) then
            reached=walk_segment(humanoid,root,p,current,4)
        end
    end
    if not navigation_active(current,humanoid) then return false,"Cancelled" end
    if not reached then return false,"Cannot reach Red Cannon" end
    humanoid:MoveTo(root.Position)
    navigation_status="Tap Red Cannon in game"
    navigation_detail="25 discovered bee types required. Minimize Aries if needed; tap the game's cannon button."
    local launch_origin=root.Position
    local deadline=os.clock()+25
    local launched=false
    while navigation_active(current,humanoid) and os.clock()<deadline do
        local delta=root.Position-launch_origin
        if delta.Y>12 and humanoid.FloorMaterial==Enum.Material.Air then launched=true;break end
        task.wait(.1)
    end
    if not launched then return false,"Cannon not activated" end
    navigation_status="Red Cannon flight"
    navigation_detail="Waiting for landing before continuing field navigation"
    local flight_deadline=os.clock()+22
    local ground_since
    while navigation_active(current,humanoid) and os.clock()<flight_deadline do
        if humanoid.FloorMaterial~=Enum.Material.Air and math.abs(root.AssemblyLinearVelocity.Y)<8 then
            ground_since=ground_since or os.clock()
            if os.clock()-ground_since>.5 then return true,"Cannon landing detected" end
        else
            ground_since=nil
        end
        task.wait(.1)
    end
    return false,"Cannon landing not confirmed"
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
        if hit and hit.Normal.Y>=.55 then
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
    for _,object in ipairs(workspace:GetDescendants()) do
        if object:IsA("Model") or object:IsA("BasePart") then
            local n=normalize_name(object.Name)
            if n:match("^%d+beegate$") or n:match("^beegate%d+$") or n:match("^gate%d+$") then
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
    end
    return checkpoints
end

local function stage_native(humanoid,root,point,current)
    if not navigation_active(current,humanoid) then return false end
    if at_position(root,point,4) then return true end
    local path=PathfindingService:CreatePath({
        AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4
    })
    local ok=pcall(function() path:ComputeAsync(root.Position,point) end)
    if not navigation_active(current,humanoid) then return false end
    if ok and path.Status==Enum.PathStatus.Success then
        return follow_field_path(path,humanoid,root,point,current)
    end
    return false
end

local function navigate_stages(humanoid,root,target,points,cf,size,current)
    local checkpoints=stage_checkpoints(target,humanoid.Parent,root)
    local visited={}
    local final=cf.Position
    local deadline=os.clock()+105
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
    for stage=1,9 do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        if os.clock()>deadline then return false,"Stage time limit reached" end
        if inside() then return true,"Reached field through checkpoints" end
        -- Re-test the actual destination from every intermediate landing.
        for i=1,math.min(#points,4) do
            if not navigation_active(current,humanoid) or os.clock()>deadline then break end
            navigation_status="Stage "..stage..": testing field route"
            if stage_native(humanoid,root,points[i],current) and inside() then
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
                local score=horizontal+math.abs(delta.Y)*2-math.clamp(progress,-70,70)*.35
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
                if hit and hit.Normal.Y>=.55 then
                    local point=hit.Position+Vector3.new(0,2.5,0)
                    local key=math.floor(point.X/5+.5)..":"..math.floor(point.Y/4+.5)..":"..math.floor(point.Z/5+.5)
                    if not visited[key] then
                        local progress=remaining-distance(point)
                        table.insert(ranked,{cp={name="local approach",p=point,key=key},score=radius+12-math.clamp(progress,-70,70)*.35})
                    end
                end
            end
        end
        table.sort(ranked,function(a,b) return a.score<b.score end)
        local advanced=false
        local fallback={}
        for i=1,math.min(#ranked,8) do
            if not navigation_active(current,humanoid) or os.clock()>deadline then break end
            local cp=ranked[i].cp
            navigation_status="Stage "..stage..": "..cp.name
            navigation_detail="Testing checkpoint "..i.."/"..math.min(#ranked,8).." | "..math.floor((root.Position-cp.p).Magnitude).." studs"
            if stage_native(humanoid,root,cp.p,current) and at_position(root,cp.p,5) then
                visited[cp.key]=true
                advanced=true
                break
            end
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            humanoid:MoveTo(root.Position)
            visited[cp.key]=true
            if (root.Position-cp.p).Magnitude<=115 then table.insert(fallback,cp) end
        end
        if not advanced then
            for i=1,math.min(#fallback,2) do
                if not navigation_active(current,humanoid) or os.clock()>deadline then break end
                local cp=fallback[i]
                navigation_status="Stage "..stage..": local detour to "..cp.name
                local reached=approach_field(humanoid,root,CFrame.new(cp.p),Vector3.new(10,2,10),current,math.min(22,math.max(1,deadline-os.clock())))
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

-- Learn actual user-walked routes rather than inventing map coordinates.
-- Routes are held locally for this script instance, not sent anywhere.
local function field_contains(target,position)
    local cf,size=zone_bounds(target)
    local p=cf:PointToObjectSpace(position)
    return math.abs(p.X)<=size.X*.47 and math.abs(p.Z)<=size.Z*.47
        and math.abs(p.Y)<=math.max(7,size.Y/2+4)
end

local function begin_route_recording(field_name)
    if not session.active then return false end
    local character=player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if not root or not humanoid then
        navigation_status="Character unavailable"
        return false
    end
    local target,err=selected_field_target(root,field_name)
    if not target then navigation_status=err or "Field target unavailable";return false end
    if field_contains(target,root.Position) then
        navigation_status="Start recording outside the selected field"
        return false
    end
    cancel_navigation()
    stop_hive_claim()
    local serial=recording_serial
    local record={field=field_name,points={{p=root.Position,jump=false}}}
    active_recording=record
    navigation_status="Recording route to "..field_name
    navigation_detail="Walk normally to the field. No cannon or teleport during recording."
    task.spawn(function()
        local deadline=os.clock()+360
        local airborne=false
        while session.active and recording_serial==serial and active_recording==record do
            if player.Character~=character or humanoid.Health<=0 or not root.Parent
                or not target.Parent or os.clock()>deadline then
                navigation_status="Route recording cancelled"
                navigation_detail="Character changed, field unloaded, or recording timed out."
                break
            end
            local last=record.points[#record.points].p
            local delta=root.Position-last
            local grounded=humanoid.FloorMaterial~=Enum.Material.Air
            if not grounded then airborne=true end
            if grounded and (delta.Magnitude>=3.5 or (airborne and delta.Magnitude>=1.5)) then
                if delta.Magnitude>15 or math.abs(delta.Y)>9 then
                    navigation_status="Route recording cancelled"
                    navigation_detail="Large movement detected; record a normal walking route."
                    break
                end
                table.insert(record.points,{p=root.Position,jump=airborne})
                airborne=false
            end
            if grounded and field_contains(target,root.Position) then
                if (root.Position-record.points[#record.points].p).Magnitude>1 then
                    table.insert(record.points,{p=root.Position,jump=false})
                end
                if #record.points>=2 then
                    taught_routes[field_name]=record.points
                    navigation_status="Route saved: "..field_name
                    navigation_detail=#record.points.." checkpoints. Return to the starting area and tap Walk."
                else
                    navigation_status="Route too short; record again"
                end
                break
            end
            if #record.points>=700 then
                navigation_status="Recording limit reached; no route saved"
                break
            end
            navigation_detail="Recorded "..#record.points.." points | Walk to "..field_name
            task.wait(.1)
        end
        if active_recording==record then active_recording=nil end
    end)
    return true
end

local function replay_recorded_route(humanoid,root,target,field_name,current)
    local route=taught_routes[field_name]
    if not route then return false,"No recorded route" end
    -- Only join a close checkpoint on the correct elevation, or reach one
    -- through native pathfinding. Never jump directly across a wall.
    local nearby={}
    for index,node in ipairs(route) do
        local d=node.p-root.Position
        local horizontal=Vector2.new(d.X,d.Z).Magnitude
        if horizontal<=70 and math.abs(d.Y)<=12 then
            table.insert(nearby,{index=index,score=d.Magnitude})
        end
    end
    table.sort(nearby,function(a,b) return a.score<b.score end)
    local first
    for i=1,math.min(#nearby,5) do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        local index=nearby[i].index
        local point=route[index].p
        if (root.Position-point).Magnitude<=3 or stage_native(humanoid,root,point,current) then
            if (root.Position-point).Magnitude<=6 then first=index;break end
        end
    end
    if not first then return false,"Return near recorded route start" end
    local deadline=os.clock()+180
    for index=first+1,#route do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        if os.clock()>deadline then return false,"Recorded route timed out" end
        local node=route[index]
        navigation_status="Recorded route "..index.."/"..#route
        navigation_detail=field_name
        local delta=node.p-root.Position
        if delta.Magnitude>17 then return false,"Recorded checkpoint too far away" end
        if node.jump then
            if humanoid.FloorMaterial==Enum.Material.Air then
                local until_ground=os.clock()+2
                while navigation_active(current,humanoid) and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<until_ground do task.wait(.1) end
            end
            if not navigation_active(current,humanoid) or humanoid.FloorMaterial==Enum.Material.Air then
                return false,"Jump start not grounded"
            end
            humanoid.Jump=true
        end
        humanoid:MoveTo(node.p)
        local until_point=os.clock()+4
        local arrived=false
        while navigation_active(current,humanoid) and os.clock()<until_point do
            local d=root.Position-node.p
            if Vector2.new(d.X,d.Z).Magnitude<=1.7 and math.abs(d.Y)<=2.5
                and humanoid.FloorMaterial~=Enum.Material.Air then
                arrived=true;break
            end
            task.wait(.08)
        end
        if not arrived then
            if navigation_active(current,humanoid) then humanoid:MoveTo(root.Position) end
            return false,"Recorded checkpoint blocked: "..index
        end
    end
    return field_contains(target,root.Position),"Recorded route finished"
end

local function navigate()
    if not session.active then return end
    stop_hive_claim()
    cancel_navigation()
    local current=generation
    local field_name=settings.field
    navigation_status="Finding "..field_name
    navigation_detail="Resolving field zone"
    task.spawn(function()
        local ok,err=pcall(function()
            local character=player.Character
            if current~=generation or not session.active then return end
            if not character then navigation_status="Character unavailable";return end
            local humanoid=character:FindFirstChildOfClass("Humanoid")
            local root=character:FindFirstChild("HumanoidRootPart")
            if not humanoid or not root then navigation_status="Character parts missing";return end
            if root.Anchored or humanoid.WalkSpeed<=0 then
                navigation_status="Movement unavailable"
                navigation_detail="Anchored: "..tostring(root.Anchored).." | WalkSpeed: "..tostring(humanoid.WalkSpeed)
                return
            end
            local target,target_error=selected_field_target(root,field_name)
            if not target then navigation_status=target_error or "Field target unavailable";return end
            if taught_routes[field_name] then
                local reached,reason=replay_recorded_route(humanoid,root,target,field_name,current)
                if not navigation_active(current,humanoid) then return end
                if reached then
                    humanoid:MoveTo(root.Position)
                    navigation_status="Destination reached"
                    navigation_detail="Recorded route: "..field_name
                    return
                end
                humanoid:MoveTo(root.Position)
                navigation_detail=reason.." | Trying automatic route"
            end
            local points,cf,size=field_destinations(target,character,root)
            if settings.cannon_routes and cannon_fields[field_name] and math.abs(root.Position.Y-cf.Position.Y)>12 then
                local landed,reason=use_red_cannon(humanoid,root,cf,current)
                if not navigation_active(current,humanoid) then return end
                if not landed and humanoid.FloorMaterial==Enum.Material.Air then
                    navigation_status="No reachable path: "..field_name
                    navigation_detail=reason
                    return
                end
                navigation_detail=reason
                points,cf,size=field_destinations(target,character,root)
            end
            local function vec(v)
                return string.format("%.1f, %.1f, %.1f",v.X,v.Y,v.Z)
            end
            local info=target:GetFullName().."\nField: "..vec(cf.Position).." | Size: "..vec(size).."\nPlayer: "..vec(root.Position)
            navigation_detail=info
            local attempts,last_reason=0,"NoPath"
            local ground_deadline=os.clock()+2
            while navigation_active(current,humanoid) and humanoid.FloorMaterial==Enum.Material.Air and os.clock()<ground_deadline do
                task.wait(.1)
            end
            for _,destination in ipairs(points) do
                if not navigation_active(current,humanoid) then return end
                if at_position(root,destination,4) then
                    humanoid:MoveTo(root.Position)
                    navigation_status="Destination reached"
                    navigation_detail=field_name
                    return
                end
                attempts+=1
                if attempts>8 then break end
                navigation_status="Planning route "..attempts.."/"..math.min(#points,8)
                local path=PathfindingService:CreatePath({
                    AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4
                })
                local computed,compute_error=pcall(function()
                    path:ComputeAsync(root.Position,destination)
                end)
                if not navigation_active(current,humanoid) then return end
                if computed and path.Status==Enum.PathStatus.Success then
                    if follow_field_path(path,humanoid,root,destination,current) then
                        humanoid:MoveTo(root.Position)
                        navigation_status="Destination reached"
                        navigation_detail=field_name
                        return
                    end
                    last_reason="Waypoint movement failed"
                else
                    last_reason=computed and path.Status.Name or tostring(compute_error):sub(1,100)
                end
                if not navigation_active(current,humanoid) then return end
                humanoid:MoveTo(root.Position)
                navigation_detail=info.."\nLast route: "..last_reason
                task.wait(.12)
            end
            if navigation_active(current,humanoid) then
                local stage_reason=""
                local delta=root.Position-cf.Position
                if math.abs(delta.Y)>12 or Vector2.new(delta.X,delta.Z).Magnitude>140 then
                    navigation_status="Planning intermediate checkpoints"
                    local reached,reason=navigate_stages(humanoid,root,target,points,cf,size,current)
                    if not navigation_active(current,humanoid) then return end
                    if reached then
                        humanoid:MoveTo(root.Position)
                        navigation_status="Destination reached"
                        navigation_detail=reason
                        return
                    end
                    stage_reason=reason.." | "
                end
                navigation_detail=info.."\nPath: "..last_reason.." | "..stage_reason.."Searching collision-free detour"
                local reached,reason=approach_field(humanoid,root,cf,size,current)
                if not navigation_active(current,humanoid) then return end
                humanoid:MoveTo(root.Position)
                navigation_status=reached and "Destination reached" or ("No reachable path: "..field_name)
                navigation_detail=info.."\nCurrent: "..vec(root.Position).."\nPath: "..last_reason.." | "..stage_reason..reason
            end
        end)
        if not ok and current==generation and session.active then
            cancel_navigation()
            navigation_status="Navigation error"
            navigation_detail=tostring(err):sub(1,200)
        end
    end)
end

-- Farming uses ordinary equipped-tool activation; it does not invoke game remotes.
local farm_generation=0
local farm_status="Idle"
local farm_attempts=0
local function stop_farming()
    farm_generation+=1
    farm_status="Stopped"
end
local function get_gathering_tool(character, humanoid)
    local tool=character:FindFirstChildOfClass("Tool")
    if tool then return tool end
    local backpack=player:FindFirstChildOfClass("Backpack")
    local candidate=backpack and backpack:FindFirstChildOfClass("Tool")
    if candidate then
        humanoid:EquipTool(candidate)
        return character:FindFirstChildOfClass("Tool")
    end
    return nil
end
local function start_farming()
    if not session.active then return end
    stop_farming()
    local farm_id=farm_generation
    farm_attempts=0
    task.spawn(function()
        local character=player.Character or player.CharacterAdded:Wait()
        if farm_id~=farm_generation then return end
        local humanoid=character:FindFirstChildOfClass("Humanoid")
        if not humanoid then farm_status="Humanoid unavailable"; return end

        -- Navigate once, then operate the equipped collector tool.
        farm_status="Walking to field"
        navigate()
        local deadline=os.clock()+260
        while farm_id==farm_generation and session.active and os.clock()<deadline do
            if navigation_status=="Destination reached" then break end
            if navigation_status:find("missing") or navigation_status:find("unavailable")
                or navigation_status:find("not supported") or navigation_status:find("No BaseParts")
                or navigation_status:find("No reachable path") or navigation_status:find("No walkable ground")
                or navigation_status:find("Field not found") or navigation_status:find("Navigation error") then
                farm_status="Navigation failed: "..navigation_status
                return
            end
            task.wait(.3)
        end
        if farm_id~=farm_generation then return end
        if navigation_status~="Destination reached" then
            farm_status="Could not reach field: "..navigation_status
            return
        end

        while farm_id==farm_generation and settings.farming and session.active do
            character=player.Character
            humanoid=character and character:FindFirstChildOfClass("Humanoid")
            if not humanoid or humanoid.Health<=0 then
                farm_status="Character unavailable"
                break
            end
            local tool=get_gathering_tool(character,humanoid)
            if not tool then
                farm_status="No Tool equipped; equip a collector"
                break
            end
            local ok,err=pcall(function() tool:Activate() end)
            if not ok then
                farm_status="Activation error: "..tostring(err):sub(1,80)
                break
            end
            farm_attempts+=1
            farm_status="Activating "..tool.Name.." ("..farm_attempts..")"
            task.wait(.55) -- avoid rapid activation; actual cooldown is game-specific
            pcall(function() tool:Deactivate() end)
        end
        if farm_id==farm_generation and farm_status:find("Activating") then
            farm_status="Stopped"
        end
    end)
end

local cancel_selection=function() end
local shutdown_started=false
local function stop_aries()
    if shutdown_started then return end
    shutdown_started=true
    session.active=false
    if shared_env.AriesSession==session then shared_env.AriesSession=nil end

    -- Invalidate running movement/farming coroutines before removing the interface.
    for key,value in pairs(settings) do
        if type(value)=="boolean" then settings[key]=false end
    end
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
    hive_status="Stopped"
end
-- Hive selection is manual on mobile: the original BSS contains six
-- hive stations, but naming-based part scans can count several per station.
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

local function scan_free_hives()
    local collection=workspace:FindFirstChild("Honeycombs")
    if not collection then
        hive_scan_summary="Workspace.Honeycombs not found"
        detected_hive_model=nil;detected_hive_part=nil
        return nil,hive_scan_summary
    end
    local red_cannon=cannon_position()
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
    return chosen_part,"Selected hive "..label.." nearest Red Cannon ("..hive_scan_summary..")"
end

local function selected_hive_target()
    local part,detail=scan_free_hives()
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

local function request_hive_claim(hive,current)
    if current~=hive_generation or not session.active then return end
    if hive_owned_by_player(hive) then
        hive_status="Hive claimed successfully"
        return
    end
    if read_hive_ownership(hive)~=false then
        hive_status="Hive no longer free; try again"
        return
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
            hive_status="Hive taken by another player; try again"
            return
        end
        task.wait(.2)
    end
    if current==hive_generation and session.active then
        hive_status="Claim not confirmed; tap Claim Hive manually"
    end
end

local function claim_hive()
    if not session.active then return end
    stop_hive_claim()
    if get_owned_hive() then hive_status="You already own a hive"; return end
    settings.farming=false
    settings.walking=false
    stop_farming()
    cancel_navigation()
    local current=hive_generation
    hive_status="Finding available hive"
    task.spawn(function()
        local character=player.Character or player.CharacterAdded:Wait()
        if current~=hive_generation or not session.active then return end
        local humanoid=character:FindFirstChildOfClass("Humanoid")
        local root=character:FindFirstChild("HumanoidRootPart")
        if not humanoid or not root then hive_status="Character unavailable"; return end
        local destination_part,prompt,target_error=selected_hive_target()
        if not destination_part then
            hive_status=target_error or "No hive claim pads found"
            return
        end
        local target_hive=detected_hive_model
        if not target_hive or read_hive_ownership(target_hive)~=false then
            hive_status="Hive no longer free; refresh detection"
            return
        end
        hive_status=prompt and "Claim prompt found" or "Selected pad; claim may be manual"
        -- Aim for the TOP CENTER of the claim platform, not the hive wall.
        -- Move only when a valid claim prompt was found, and stop within range.
        local position=destination_part.Position+
            Vector3.new(0,destination_part.Size.Y/2+2.5,0)
        hive_status="Target: "..destination_part:GetFullName()
        local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4})
        local ok=pcall(function() path:ComputeAsync(root.Position,position) end)
        if ok and path.Status==Enum.PathStatus.Success then
            for _,waypoint in ipairs(path:GetWaypoints()) do
                if current~=hive_generation then return end
                if waypoint.Action==Enum.PathWaypointAction.Jump then humanoid.Jump=true end
                hive_status="Walking to hive"
                humanoid:MoveTo(waypoint.Position)
                if not humanoid.MoveToFinished:Wait() then break end
            end
        end
        if current~=hive_generation then return end
        -- Move onto the center and stop trying once close. Avoid orbiting
        -- a pad because its Y height differs from HumanoidRootPart height.
        local function horizontal_distance()
            return (Vector3.new(root.Position.X,0,root.Position.Z)-
                Vector3.new(position.X,0,position.Z)).Magnitude
        end
        if horizontal_distance()>3.5 then
            hive_status="Stepping onto claim platform"
            local started=os.clock()
            while current==hive_generation and session.active and os.clock()-started<9 do
                humanoid:MoveTo(position)
                if horizontal_distance()<=3.5 then break end
                task.wait(.35)
            end
        end
        if current~=hive_generation then return end
        if horizontal_distance()>6 then
            hive_status="Cannot reach claim pad; stop and try manually"
            return
        end
        humanoid:MoveTo(root.Position)
        hive_status="Standing on hive claim platform"
        task.wait(.35)
        if current~=hive_generation then return end
        request_hive_claim(target_hive,current)
    end)
end

local function toggle(parent,title,key,callback)
    local frame,text=card(parent,title)
    text.Size=UDim2.new(1,-76,1,0)
    local button=make("TextButton",frame,{
        Position=UDim2.new(1,-60,.5,-13),
        Size=UDim2.fromOffset(48,26),
        BackgroundColor3=colors.disabled,Text=""
    })
    rounded(button,20)
    local knob=make("Frame",button,{
        Size=UDim2.fromOffset(20,20),
        Position=UDim2.fromOffset(3,3),
        BackgroundColor3=colors.background
    })
    rounded(knob,20)
    button.Activated:Connect(function()
        settings[key]=not settings[key]
        animate(button,{BackgroundColor3=settings[key] and colors.accent or colors.disabled})
        animate(knob,{Position=UDim2.fromOffset(settings[key] and 25 or 3,3)})
        if callback then callback(settings[key]) end
    end)
end
local dashboard=new_page("Dashboard")
local farming=new_page("Farming")
local tokens=new_page("Tokens")
local quests=new_page("Quests")
local options=new_page("Settings")
local hives=new_page("Hive")
card(dashboard,"Honey: not connected")
card(dashboard,"Pollen: not connected")
local _,timer=card(dashboard,"Session: 00:00:00")
local _,status=card(dashboard,"Navigation: Idle")
local _,selected_field_status=card(dashboard,"Field: "..settings.field)
local _,farm_status_label=card(dashboard,"Farming: Idle")
local _,hive_status_label=card(dashboard,"Hive: Idle")
-- Mobile field dropdown. The Farming page scrolls the expanded list,
-- so there is no competing nested scrolling region.
local farming_layout=farming:FindFirstChildOfClass("UIListLayout")
farming_layout.SortOrder=Enum.SortOrder.LayoutOrder
for _,child in ipairs(farming:GetChildren()) do
    if child:IsA("TextLabel") then child.LayoutOrder=-100 end
end

local select_card,select_title=card(farming,"Selected field",90)
select_card.LayoutOrder=-90
select_title.Size=UDim2.new(1,-24,0,32)
local field_button=make("TextButton",select_card,{
    Position=UDim2.fromOffset(10,36),
    Size=UDim2.new(1,-20,0,44),
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    Font=Enum.Font.GothamMedium,
    TextSize=12,
    Text=settings.field.."  ▾",
    AutoButtonColor=false
})
rounded(field_button,8)

local row_height=44
local row_gap=4
local list_height=#field_names*row_height+(#field_names-1)*row_gap
local field_menu=make("Frame",select_card,{
    Position=UDim2.fromOffset(10,88),
    Size=UDim2.new(1,-20,0,list_height),
    BackgroundTransparency=1,
    Visible=false
})
make("UIListLayout",field_menu,{
    SortOrder=Enum.SortOrder.LayoutOrder,
    Padding=UDim.new(0,row_gap)
})
local field_options={}
local dropdown_open=false
local function set_dropdown(open)
    dropdown_open=open
    field_menu.Visible=open
    select_card.Size=UDim2.new(1,-6,0,open and (98+list_height) or 90)
    field_button.Text=settings.field..(open and "  ▴" or "  ▾")
end

local function refresh_field_options()
    for index,button in ipairs(field_options) do
        local selected=index==field_index
        button.BackgroundColor3=selected and colors.accent or colors.background
        button.TextColor3=selected and colors.background or colors.text
        button.Text=(selected and "✓  " or "")..field_names[index]
    end
end

for index,field_name in ipairs(field_names) do
    local option=make("TextButton",field_menu,{
        LayoutOrder=index,
        Size=UDim2.new(1,0,0,row_height),
        BackgroundColor3=colors.background,
        TextColor3=colors.text,
        Font=Enum.Font.GothamMedium,
        TextSize=13,
        Text=field_name,
        AutoButtonColor=false
    })
    rounded(option,7)
    field_options[index]=option
    option.Activated:Connect(function()
        field_index=index
        settings.field=field_name
        refresh_field_options()
        set_dropdown(false)
        -- A selection alone does not start or redirect movement.
        farming.CanvasPosition=Vector2.zero
    end)
end
field_button.Activated:Connect(function()
    set_dropdown(not dropdown_open)
end)
farming:GetPropertyChangedSignal("Visible"):Connect(function()
    if not farming.Visible then set_dropdown(false) end
end)
main:GetPropertyChangedSignal("Visible"):Connect(function()
    if not main.Visible then set_dropdown(false) end
end)
refresh_field_options()
set_dropdown(false)

local walk_button=make("TextButton",farming,{
    LayoutOrder=-80,
    Size=UDim2.new(1,-6,0,40),
    BackgroundColor3=colors.accent,
    TextColor3=colors.background,
    Text="WALK TO SELECTED FIELD",
    Font=Enum.Font.GothamBold,
    TextSize=12
})
rounded(walk_button,8)
local nav_card,nav_live=card(farming,"Navigation: Idle",64)
nav_card.LayoutOrder=-79
nav_live.TextWrapped=true
local detail_card,nav_detail_live=card(farming,"Select a field and tap Walk",190)
detail_card.LayoutOrder=-78
nav_detail_live.TextWrapped=true
nav_detail_live.TextSize=12
local teach_button=make("TextButton",farming,{
    LayoutOrder=-77,
    Size=UDim2.new(1,-6,0,44),
    BackgroundColor3=colors.disabled,
    TextColor3=colors.text,
    Font=Enum.Font.GothamMedium,
    TextSize=12,
    Text="TEACH ROUTE (WALK MANUALLY)"
})
rounded(teach_button,8)
teach_button.Activated:Connect(function()
    if active_recording then
        recording_serial+=1
        active_recording=nil
        navigation_status="Recording cancelled"
        navigation_detail="Previously saved routes are unchanged"
        return
    end
    settings.farming=false
    settings.walking=false
    stop_farming()
    if begin_route_recording(settings.field) then main.Visible=false end
end)
walk_button.Activated:Connect(function()
    if settings.farming then settings.farming=false; stop_farming() end
    navigate()
end)

toggle(farming,"Walk to selected field","walking",function(enabled)
    if enabled then navigate()
    else cancel_navigation(); navigation_status="Idle" end
end)
toggle(farming,"Auto Farm (activate collector)","farming",function(enabled)
    if enabled then start_farming() else stop_farming() end
end)
toggle(farming,"Jump shortcuts","jump_routes")
toggle(farming,"Red Cannon assist (tap to launch)","cannon_routes")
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
    hive_status=message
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
    print("[ARIES] Passive hive remote inventory, "..#names.." matches")
    for _,path in ipairs(names) do print("[ARIES]",path) end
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
card(hives,"Selects the free hive nearest Red Cannon")
toggle(farming,"Auto Convert (UI only)","convert")
toggle(tokens,"Collect Tokens (UI only)","tokens")
toggle(quests,"Auto Quests (UI only)","quests")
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
card(options,"Project: ARIES")
card(options,"Theme: Light Monochrome")
card(options,"Mode: Field collector test")
local launcher=make("TextButton",gui,{
    Position=UDim2.fromOffset(14,65),
    Size=UDim2.fromOffset(84,36),
    Text="♈ ARIES",TextSize=12,
    Font=Enum.Font.GothamBold,
    BackgroundColor3=colors.accent,
    TextColor3=colors.background
})
rounded(launcher)
launcher.Activated:Connect(function() main.Visible=not main.Visible end)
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
    cancel_navigation()
    stop_farming()
    stop_hive_claim()
    cancel_selection()
    movement:Disconnect()
    release:Disconnect()
end)
local started=os.clock()
select_page("Dashboard")
task.spawn(function()
    while gui.Parent and session.active do
        local seconds=math.floor(os.clock()-started)
        timer.Text=string.format("Session: %02d:%02d:%02d",
            math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
        status.Text="Navigation: "..navigation_status
        nav_live.Text="Navigation: "..navigation_status
        nav_detail_live.Text=navigation_detail
        teach_button.Text=active_recording and "CANCEL ROUTE RECORDING" or (taught_routes[settings.field] and "RECORD ROUTE AGAIN (SAVED)" or "TEACH ROUTE (WALK MANUALLY)")
        selected_field_status.Text="Field: "..settings.field
        farm_status_label.Text="Farming: "..farm_status
        hive_status_label.Text="Hive: "..hive_status
        task.wait(.25)
    end
end)
