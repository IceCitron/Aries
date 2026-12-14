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
local settings={farming=false,dig_test=false,field=field_names[field_index],jump_routes=true,cannon_routes=true,convert=true,tokens=true,quests=false}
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
local title=label(header,"[A]  ARIES",UDim2.new(1,-122,1,0))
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
local nav=make("ScrollingFrame",sidebar,{
    Position=UDim2.fromOffset(8,42),
    Size=UDim2.new(1,-16,1,-76),BackgroundTransparency=1,
    BorderSizePixel=0,ScrollBarThickness=2,
    AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new()
})
make("UIListLayout",nav,{Padding=UDim.new(0,7)})
local version=label(sidebar,"ARIES / v5.1",UDim2.new(1,-20,0,20))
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
local function cancel_navigation()
    generation+=1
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
    local points,seen={},{}
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    local excluded={character}
    if target:IsA("BasePart") and not target.CanCollide then
        table.insert(excluded,target)
    end
    params.FilterDescendantsInstances=excluded
    pcall(function() params.RespectCanCollide=true end)
    params.CollisionGroup=root.CollisionGroup
    local function add_point(p)
        local key=math.floor(p.X+.5)..":"..math.floor(p.Y+.5)..":"..math.floor(p.Z+.5)
        if not seen[key] then seen[key]=true;table.insert(points,p) end
    end
    local function sample(x,z)
        local p=cf:PointToWorldSpace(Vector3.new(x,0,z))
        local origin=Vector3.new(p.X,cf.Position.Y+size.Y/2+8,p.Z)
        local hit=workspace:Raycast(origin,Vector3.new(0,-math.max(28,size.Y+20),0),params)
        -- For entrance-first routes, require a real surface at field height.
        if hit and not decorative_surface(hit.Instance) and hit.Normal.Y>.5 and math.abs(hit.Position.Y-cf.Position.Y)<= (entrance_first and 5 or math.max(12,size.Y/2+5)) then
            add_point(hit.Position+Vector3.new(0,2.5,0))
            if not entrance_first then
                add_point(hit.Position+Vector3.new(0,1.5,0))
            end
        end
        if not entrance_first then
            add_point(Vector3.new(p.X,cf.Position.Y,p.Z))
            add_point(Vector3.new(p.X,cf.Position.Y-size.Y/2+2.5,p.Z))
        end
    end
    if entrance_first then
        local dx,dz=size.X*.43,size.Z*.43
        for _,fraction in ipairs({-.65,0,.65}) do
            sample(dx,dz*fraction)
            sample(-dx,dz*fraction)
            sample(dx*fraction,dz)
            sample(dx*fraction,-dz)
        end
        sample(0,0)
        table.sort(points,function(a,b)
            return (a-root.Position).Magnitude<(b-root.Position).Magnitude
        end)
    else
        sample(0,0)
        local dx,dz=size.X*.30,size.Z*.30
        sample(dx,0);sample(-dx,0);sample(0,dz);sample(0,-dz)
        sample(dx,dz);sample(dx,-dz);sample(-dx,dz);sample(-dx,-dz)
    end
    return points,cf,size
end

local function navigation_active(current,humanoid)
    return current==generation and session.active and humanoid.Parent~=nil and humanoid.Health>0
end

local function at_position(root,point,radius)
    local delta=root.Position-point
    return Vector2.new(delta.X,delta.Z).Magnitude<=radius and math.abs(delta.Y)<=7
end

local function walk_segment(humanoid,root,point,current,timeout,blocked,vertical_tolerance)
    if not navigation_active(current,humanoid) then return false end
    local function close(radius)
        local d=root.Position-point
        return Vector2.new(d.X,d.Z).Magnitude<=radius and math.abs(d.Y)<= (vertical_tolerance or 7)
    end
    if close(2.2) then return true end
    local finished,reached=false,false
    local connection=humanoid.MoveToFinished:Connect(function(success)
        finished=true
        reached=success
    end)
    local started=os.clock()
    local start_position=root.Position
    humanoid:MoveTo(point)
    while navigation_active(current,humanoid) and os.clock()-started<timeout do
        if close(2.8) or (finished and reached and close(3)) then
            connection:Disconnect()
            return true
        end
        if blocked and blocked() then break end
        if finished and not reached then break end
        if os.clock()-started>3 and (root.Position-start_position).Magnitude<.5 then break end
        task.wait(.1)
    end
    connection:Disconnect()
    return navigation_active(current,humanoid) and close(3)
end

local function follow_field_path(path,humanoid,root,destination,current)
    local waypoints=path:GetWaypoints()
    local params=ground_params(humanoid.Parent,root)
    -- Reject paths whose waypoints land on decorative geometry.
    for _,waypoint in ipairs(waypoints) do
        local floor=surface_at(waypoint.Position,params)
        if floor and decorative_surface(floor.Instance) then
            navigation_detail="Rejected decorative surface: "..floor.Instance:GetFullName()
            return false
        end
    end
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
        if jumping and not settings.jump_routes then return finish(false) end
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
    budget=budget or 75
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
        local reach=math.max(3.5,spacing*.9)
        local hit=workspace:Raycast(Vector3.new(x,reference_y+reach,z),Vector3.new(0,-2*reach,0),params)
        if not hit or decorative_surface(hit.Instance) or hit.Normal.Y<.55 or math.abs(hit.Position.Y-reference_y)>reach then return nil end
        return hit.Position
    end
    local gravity=workspace.Gravity
    local jump_velocity=humanoid.UseJumpPower and humanoid.JumpPower or math.sqrt(2*gravity*humanoid.JumpHeight)
    local max_rise=math.min(3.5,jump_velocity*jump_velocity/(2*math.max(gravity,1))*.6)
    local function jump_floor(x,z,from)
        if not settings.jump_routes or max_rise<2.2 then return nil end
        local hit=workspace:Raycast(Vector3.new(x,from.Y+max_rise+.3,z),Vector3.new(0,-max_rise,0),params)
        if not hit or decorative_surface(hit.Instance) or hit.Normal.Y<.7 then return nil end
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
        local delta=to-from
        local horizontal=Vector2.new(delta.X,delta.Z).Magnitude
        if delta.Magnitude<.1 then return true end
        local max_slope=math.tan(math.rad(math.clamp(humanoid.MaxSlopeAngle,20,55)))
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
    local function plan(start_floor,resolution,node_limit,seconds)
        spacing=resolution
        origin=start_floor
        local ix,iz=0,0
        local start_key=key(ix,iz,start_floor.Y)
        local first={x=ix,z=iz,p=start_floor,g=0,f=heuristic(start_floor),id=start_key}
        local open={first}
        local best={[start_key]=first}
        local closed={}
        local expanded=0
        local goal,frontier
        local frontier_score=math.huge
        local start_score=heuristic(start_floor)
        local limit_x=math.abs(center.X-origin.X)+math.max(145,size.X/2+40)
        local limit_z=math.abs(center.Z-origin.Z)+math.max(145,size.Z/2+40)
        local deadline=math.min(os.clock()+seconds,started+budget)
        while #open>0 and expanded<node_limit and os.clock()<deadline do
            if not navigation_active(current,humanoid) then return nil,"Cancelled" end
            local node=heap_pop(open)
            if best[node.id]==node and not closed[node.id] then
                closed[node.id]=true
                expanded+=1
                if inside(node.p+Vector3.new(0,root_height,0)) then goal=node;break end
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
                        local jumping=false
                        if not floor or not clear_edge(node.p,floor) then
                            floor=jump_floor(x,z,node.p)
                            jumping=floor~=nil and clear_jump(node.p,floor)
                            if not jumping then floor=nil end
                        end
                        if floor then
                            local id=key(nx,nz,floor.Y)
                            local cost=node.g+(floor-node.p).Magnitude+(jumping and 2 or 0)
                            local edge=world_key(node.p)..">"..world_key(floor)
                            if not closed[id] and (not best[id] or cost<best[id].g)
                                and not blocked_edges[edge] then
                                local next_node={x=nx,z=nz,p=floor,g=cost,f=cost+heuristic(floor),id=id,parent=node,edge=edge,jump=jumping}
                                best[id]=next_node
                                heap_push(open,next_node)
                            end
                        end
                    end
                end
                if expanded%24==0 then
                    navigation_status="Mapping terrain ("..spacing.." stud grid)"
                    navigation_detail=expanded.."/"..node_limit.." nodes | "..#open.." open"
                    task.wait()
                end
            end
        end
        local complete=goal~=nil
        if not goal and #open>0 then goal=frontier end
        if not goal then return nil,"No connected terrain route ("..expanded.." nodes, "..spacing.." stud grid)" end
        local route={}
        if not complete then frontier_visited[world_key(goal.p)]=true end
        while goal.parent do
            table.insert(route,1,goal)
            goal=goal.parent
        end
        return route,complete and "Complete terrain route" or "Partial route; exploring automatically",complete
    end
    local last_reason="No connected route"
    for attempt=1,4 do
        if not navigation_active(current,humanoid) or os.clock()-started>budget then break end
        local floor=workspace:Raycast(root.Position+Vector3.new(0,1,0),Vector3.new(0,-10,0),params)
        if not floor then return false,"Floor unavailable" end
        local far=(root.Position-center).Magnitude>140
        local passes=far and {{8,4500,12},{4,6500,16}} or {{5,3200,9},{3.5,4800,12}}
        local route,partial
        for _,pass in ipairs(passes) do
            if not navigation_active(current,humanoid) or os.clock()-started>budget then break end
            local candidate,reason,complete=plan(floor.Position,pass[1],pass[2],pass[3])
            last_reason=reason
            if candidate and #candidate>0 then
                if complete then route=candidate;break end
                if not partial or heuristic(candidate[#candidate].p)<heuristic(partial[#partial].p) then partial=candidate end
            end
        end
        route=route or partial
        if not route then return false,last_reason end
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
            if not walk_segment(humanoid,root,target,current,6,nil,2.8) then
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
    local cannon=find_red_cannon()
    if not cannon then return false,"Red Cannon not found" end
    local prompt=cannon:FindFirstChildWhichIsA("ProximityPrompt",true)
    if not prompt or not prompt.Enabled then
        return false,"No native cannon prompt; using ground route"
    end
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
    if not prompt.Parent or not prompt.Enabled then return false,"Cannon prompt unavailable" end
    local launch_origin=root.Position
    navigation_status="Activating native cannon prompt"
    navigation_detail="Checking for automatic launch"
    local held=pcall(function() prompt:InputHoldBegin() end)
    if not held then return false,"Cannon interaction unavailable; using ground route" end
    local hold_end=os.clock()+math.clamp(prompt.HoldDuration+.1,.1,5)
    while navigation_active(current,humanoid) and os.clock()<hold_end do task.wait(.05) end
    pcall(function() prompt:InputHoldEnd() end)
    if not navigation_active(current,humanoid) then return false,"Cancelled" end
    local deadline=os.clock()+5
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
    for _,object in ipairs(workspace:GetDescendants()) do
        if object:IsA("Model") or object:IsA("BasePart") then
            local n=normalize_name(object.Name)
            if n:match("^%d+beegate$") or n:match("^beegate%d+$") or n:match("^gate%d+$") or n=="honeybeegate" then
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
                if hit and not decorative_surface(hit.Instance) and hit.Normal.Y>=.55 then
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

-- Discover walkable slopes of any color and named ramp geometry.
-- Use real raycast hits to trace an uphill centerline, not model pivots.
local function discover_ramps(humanoid,root)
    local ramps={}
    local params=ground_params(humanoid.Parent,root)
    for _,part in ipairs(workspace:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide and not decorative_surface(part) then
            local name=normalize_name(part.Name)
            local parent_name=part.Parent and normalize_name(part.Parent.Name) or ""
            local inclined=math.abs(part.CFrame.UpVector.Y)<.985 or part:IsA("WedgePart") or part:IsA("CornerWedgePart")
            if (name:find("ramp",1,true) or name:find("slope",1,true)
                or parent_name:find("ramp",1,true) or parent_name:find("slope",1,true) or inclined) and
                math.max(part.Size.X,part.Size.Z)>=8 and (part.Position-root.Position).Magnitude<700 then
                -- Try both local horizontal axes, accepting only a continuous slope.
                for _,axis in ipairs({"X","Z"}) do
                    local length=axis=="X" and part.Size.X or part.Size.Z
                    if length>=8 then
                        local samples={}
                        local steps=math.clamp(math.ceil(length/3),4,28)
                        for i=0,steps do
                            local along=(i/steps-.5)*length*.88
                            local local_point=axis=="X" and Vector3.new(along,0,0) or Vector3.new(0,0,along)
                            local p=part.CFrame:PointToWorldSpace(local_point)
                            local height=math.min(45,part.Size.Y/2+10)
                            local hit=workspace:Raycast(p+Vector3.new(0,height,0),Vector3.new(0,-height*2,0),params)
                            if hit and hit.Instance==part and hit.Normal.Y>=.5 then
                                table.insert(samples,hit.Position)
                            else
                                samples={}
                                break
                            end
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
    return ramps
end

local function climb_ramps(humanoid,root,cf,current,bidirectional,visited)
    local ramps=discover_ramps(humanoid,root)
    local used=visited or {}
    local params=ground_params(humanoid.Parent,root)
    local floor=surface_at(root.Position,params)
    local root_height=floor and math.clamp(root.Position.Y-floor.Position.Y,2,4.5) or 3
    local climbed=0
    for _=1,5 do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        if not bidirectional and root.Position.Y>=cf.Position.Y-7 then return climbed>0,"Reached target elevation" end
        local candidates={}
        for _,ramp in ipairs(ramps) do
            if not used[ramp.part] then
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
                    if useful and math.abs(d.Y)<=15 and d.Magnitude<230 then
                        table.insert(candidates,{ramp=ramp,entry=entry,reverse=reverse,
                            score=d.Magnitude+(finish-cf.Position).Magnitude*.30-elevation_gain*.65})
                    end
                end
                consider(ramp.low,ramp.high,false)
                if bidirectional then consider(ramp.high,ramp.low,true) end
            end
        end
        table.sort(candidates,function(a,b) return a.score<b.score end)
        local advanced=false
        for i=1,math.min(#candidates,4) do
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            local candidate=candidates[i]
            local ramp=candidate.ramp
            used[ramp.part]=true
            local entrance=candidate.entry+Vector3.new(0,root_height,0)
            navigation_status="Approaching ramp"
            navigation_detail=ramp.part:GetFullName()
            local reached=(root.Position-entrance).Magnitude<=4 or stage_native(humanoid,root,entrance,current)
            if not reached and (root.Position-entrance).Magnitude<=110 and navigation_active(current,humanoid) then
                reached=approach_field(humanoid,root,CFrame.new(entrance),Vector3.new(6,1,6),current,22)
            end
            if reached and navigation_active(current,humanoid) and (root.Position-entrance).Magnitude<=6 then
                local complete=true
                for index=1,#ramp.points do
                    if not navigation_active(current,humanoid) then return false,"Cancelled" end
                    local p=ramp.points[candidate.reverse and (#ramp.points-index+1) or index]
                    local hit=surface_at(p,params)
                    if not hit or hit.Instance~=ramp.part then complete=false;break end
                    navigation_status=(candidate.reverse and "Descending ramp " or "Climbing ramp ")..index.."/"..#ramp.points
                    navigation_detail=ramp.part:GetFullName()
                    humanoid.Jump=false
                    if not walk_segment(humanoid,root,p+Vector3.new(0,root_height,0),current,5,nil,2) then
                        complete=false;break
                    end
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
    local last_reason="No reachable Rose entrance"
    for stage=1,5 do
        if not navigation_active(current,humanoid) then return false,"Cancelled" end
        if inside() then return true,"Rose Field reached" end
        local points=field_destinations(target,humanoid.Parent,root,true)
        for index,point in ipairs(points) do
            if not navigation_active(current,humanoid) then return false,"Cancelled" end
            navigation_status="Rose entrance "..index.."/"..#points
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
            for _,cp in ipairs(stage_checkpoints(target,humanoid.Parent,root)) do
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

local function navigate(target_override,label_override)
    if not session.active then return end
    stop_hive_claim()
    cancel_navigation()
    local current=generation
    local field_name=label_override or settings.field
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
            local target,target_error=target_override,nil
            if not target then target,target_error=selected_field_target(root,field_name) end
            if not target or not target.Parent then navigation_status=target_error or "Field target unavailable";return end
            local is_rose=field_name=="Rose Field"
            local points,cf,size=field_destinations(target,character,root,is_rose)
            local ramp_report=""
            if is_rose then
                local reached,reason=rose_approach(humanoid,root,target,cf,size,current)
                if not navigation_active(current,humanoid) then return end
                if reached then
                    humanoid:MoveTo(root.Position)
                    navigation_status="Destination reached"
                    navigation_detail=reason
                    return
                end
                ramp_report=reason
                points,cf,size=field_destinations(target,character,root,true)
            elseif cf.Position.Y-root.Position.Y>15 then
                navigation_status="Scanning uphill ramps"
                local _,reason=climb_ramps(humanoid,root,cf,current)
                if not navigation_active(current,humanoid) then return end
                ramp_report=reason
            end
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
                local max_attempts=is_rose and 13 or 8
                if attempts>max_attempts then break end
                navigation_status="Planning route "..attempts.."/"..math.min(#points,max_attempts)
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
                local delta=root.Position-cf.Position
                local long_route=math.abs(delta.Y)>12 or Vector2.new(delta.X,delta.Z).Magnitude>140
                navigation_status="Mapping walkable terrain"
                local reached,reason=approach_field(humanoid,root,cf,size,current,long_route and 110 or 65)
                if not navigation_active(current,humanoid) then return end
                if not reached and long_route then
                    local terrain_reason=reason
                    navigation_status="Testing alternate checkpoint routes"
                    reached,reason=navigate_stages(humanoid,root,target,points,cf,size,current)
                    if not navigation_active(current,humanoid) then return end
                    reason=terrain_reason.." | "..reason
                end
                humanoid:MoveTo(root.Position)
                navigation_status=reached and "Destination reached" or ("No reachable path: "..field_name)
                navigation_detail=info.."\nCurrent: "..vec(root.Position).."\n"..ramp_report.."\nPath: "..last_reason.." | "..reason
            end
        end)
        if not ok and current==generation and session.active then
            cancel_navigation()
            navigation_status="Navigation error"
            navigation_detail=tostring(err):sub(1,200)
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
local function release_collector()
    release_touch()
    if farm_tool then
        local tool=farm_tool
        farm_tool=nil
        pcall(function() tool:Deactivate() end)
    end
end
local function stop_farming()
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
        if navigation_status=="Destination reached" then return true end
        local status=navigation_status:lower()
        if status:find("no reachable",1,true) or status:find("not found",1,true)
            or status:find("unavailable",1,true) or status:find("missing",1,true)
            or status:find("navigation error",1,true) or status:find("no walkable",1,true) then
            return false,navigation_status
        end
        task.wait(.25)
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
    return not workspace:Blockcast(CFrame.new(root.Position),Vector3.new(2.5,2.4,2.5),delta,params)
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
local function nearest_farm_token(cf,size,root,params,root_height,ignored,ground_y)
    local folder=workspace:FindFirstChild("Collectibles")
    if not folder then return nil,nil,"Collectibles unavailable" end
    local best,best_position,best_distance
    for _,item in ipairs(folder:GetChildren()) do
        if item:IsA("BasePart") and (ignored[item] or 0)<=os.clock()
            and inside_farm(cf,size,item.Position,3) then
            -- Restrict candidates to visible, plausibly local/public tokens.
            local owner=item:FindFirstChild("Owner")
            local other=owner and owner:IsA("ObjectValue") and owner.Value~=nil and owner.Value~=player
            local named_for_other=false
            if item.Name~="C" and item.Name~=player.Name then
                named_for_other=Players:FindFirstChild(item.Name)~=nil
            end
            local decal=item:FindFirstChildWhichIsA("Decal",true)
            local visible=decal and decal.Transparency<.75
            local distance=(item.Position-root.Position).Magnitude
            if visible and not other and not named_for_other and distance<=32
                and (not best_distance or distance<best_distance) then
                local p=farm_floor(cf,size,item.Position,params,root_height,ground_y)
                if p and clear_farm_walk(root,p,params) then
                    best,best_position,best_distance=item,p,distance
                end
            end
        end
    end
    return best,best_position,best and "Nearby token" or "Scanning field"
end
local function gather_field(id,field_name,character,humanoid,root,target)
    local cf,size=zone_bounds(target)
    local params=ground_params(character,root)
    local floor=workspace:Raycast(root.Position,Vector3.new(0,-10,0),params)
    local root_height=floor and math.clamp(root.Position.Y-floor.Position.Y,2,4.5) or 3
    if not inside_farm(cf,size,root.Position,0) then return "reenter","Outside field" end
    local ground_y=floor and floor.Position.Y or root.Position.Y-root_height
    local pattern=make_farm_pattern(cf,size,params,root_height,ground_y)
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
    local target_deadline=0
    local next_token_scan=0
    local next_swing=0
    local last_gain=os.clock()
    local last_pollen,_,last_honey=backpack_stats()
    local next_status=0
    local consecutive_blocked=0
    local next_roam_retry=0
    while farm_active(id) and player.Character==character and humanoid.Health>0 and target.Parent do
        local now=os.clock()
        if settings.field~=field_name then return "failed","Field changed" end
        if not inside_farm(cf,size,root.Position,0) then return "reenter","Left field boundary" end
        local pollen,capacity,honey=backpack_stats()
        if pollen and capacity and pollen>=capacity then return "full","Backpack full" end
        local stats_pending=settings.convert and (pollen==nil or capacity==nil)
        -- Unknown capacity disables only the conversion decision, not digging.
        if (pollen and last_pollen and pollen~=last_pollen) or (honey and last_honey and honey>last_honey) then
            last_gain=now
        end
        last_pollen,last_honey=pollen,honey

        if main.Visible then release_touch() end
        if now>=next_swing then
            local ok,method,new_hold=dig_once(character,humanoid)
            dig_method=method
            if new_hold then farm_attempts+=1 end
            next_swing=now+(ok and .25 or 1)
        end

        if target_token and (not target_token.Parent or not settings.tokens) then
            if not target_token.Parent then farm_token_visits+=1 end
            target_point,target_token=nil,nil
        end
        if target_point then
            local delta=root.Position-target_point
            if Vector2.new(delta.X,delta.Z).Magnitude<1.8 and math.abs(delta.Y)<3.5 then
                if target_token then
                    ignored[target_token]=now+5
                    farm_token_visits+=1
                end
                target_point,target_token=nil,nil
                consecutive_blocked=0
            elseif now>=target_deadline then
                if target_token then ignored[target_token]=now+8 end
                target_point,target_token=nil,nil
                consecutive_blocked+=1
            end
        end
        if consecutive_blocked>=6 then
            target_point,target_token=nil,nil
            consecutive_blocked=0
            next_roam_retry=now+2
            humanoid:MoveTo(root.Position)
        end
        if settings.tokens and not target_token and now>=next_token_scan then
            next_token_scan=now+.45
            local token,point,detail=nearest_farm_token(cf,size,root,params,root_height,ignored,ground_y)
            token_status=detail
            if token then
                target_token,target_point=token,point
                target_deadline=now+5
                humanoid:MoveTo(point)
            end
        elseif not settings.tokens then token_status="Disabled" end
        if not target_point and now>=next_roam_retry then
            for _=1,#pattern do
                local p=pattern[pattern_index]
                pattern_index=pattern_index%#pattern+1
                if (root.Position-p).Magnitude>=2 and clear_farm_walk(root,p,params) then
                    target_point=p
                    target_deadline=now+math.clamp((root.Position-p).Magnitude/math.max(humanoid.WalkSpeed,1)+3,4,7)
                    humanoid:MoveTo(p)
                    break
                end
            end
            if not target_point then
                local point=local_roam()
                if point then
                    target_point=point
                    target_deadline=now+5
                    humanoid:MoveTo(point)
                else
                    humanoid:MoveTo(root.Position)
                    next_roam_retry=now+2
                end
            end
        end
        if now>=next_status then
            next_status=now+.5
            local prefix=target_token and "Walking to token" or (target_point and "Digging + roaming" or "Digging in place")
            farm_status=prefix.." | "..field_name.." | "..farm_attempts.." holds | "..dig_method
            if stats_pending then farm_status=farm_status.." | Capacity/stats unknown; conversion waiting" end
            if now-last_gain>18 and pollen~=nil then farm_status=farm_status.." | No stat gain detected" end
        end
        task.wait(.08)
    end
    return "failed","Character or field unavailable"
end

local function start_farming()
    if not session.active then return end
    stop_dig_test()
    stop_farming()
    stop_hive_claim()
    cancel_navigation()
    settings.farming=true
    farm_running=true
    local id=farm_generation
    local field_name=settings.field
    farm_attempts,farm_cycles,farm_token_visits=0,0,0
    dig_method="Detecting collector"
    farm_status="Starting "..field_name
    main.Visible=false
    task.spawn(function()
        local ok,err=pcall(function()
            local recovery=0
            while farm_active(id) do
                local character=player.Character
                local humanoid=character and character:FindFirstChildOfClass("Humanoid")
                local root=character and character:FindFirstChild("HumanoidRootPart")
                if not humanoid or not root or humanoid.Health<=0 then farm_status="Character unavailable";break end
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
                        if not reached then farm_status="Navigation failed: "..why;break end
                    end
                    farm_status="Arrived | Starting collector"
                    if player.Character~=character or not root.Parent then farm_status="Character changed during travel";break end
                    local result,detail=gather_field(id,field_name,character,humanoid,root,target)
                    if not farm_active(id) then return end
                    release_collector()
                    humanoid:MoveTo(root.Position)
                    if result=="full" then recovery=0
                    elseif result=="reenter" then
                        recovery+=1
                        if recovery>2 then farm_status=detail;break end
                        farm_status="Recovering field position"
                        local reached,why=wait_farm_navigation(id,navigate(),310)
                        if not farm_active(id) then return end
                        if not reached then farm_status=why;break end
                    else farm_status=detail;break end
                end
                task.wait(.15)
            end
        end)
        if id~=farm_generation then return end
        if not ok then farm_status="Farm error: "..tostring(err):sub(1,160) end
        release_collector()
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
    stop_dig_test()
    stop_hive_claim()
    if get_owned_hive() then hive_status="You already own a hive"; return end
    settings.farming=false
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

local toggle_views={}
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
    local function sync()
        button.BackgroundColor3=settings[key] and colors.accent or colors.disabled
        knob.Position=UDim2.fromOffset(settings[key] and 25 or 3,3)
    end
    toggle_views[key]=sync
    sync()
    button.Activated:Connect(function()
        settings[key]=not settings[key]
        if callback then callback(settings[key]) end
        sync()
    end)
end
local dashboard=new_page("Dashboard")
local farming=new_page("Farming")
local tokens=new_page("Tokens")
local quests=new_page("Quests")
local options=new_page("Settings")
local hives=new_page("Hive")
local config=new_page("Config")
toggle(config,"Digging test","dig_test",function(enabled)
    if enabled then start_dig_test() else stop_dig_test() end
end)
local _,dig_live=card(config,"Dig test: Idle",108)
dig_live.TextWrapped=true
local _,dig_scan_live=card(config,"Touch input not tested",108)
dig_scan_live.TextWrapped=true
dig_scan_live.TextSize=11
local _,honey_label=card(dashboard,"Honey: reading stats")
local _,pollen_label=card(dashboard,"Pollen: reading stats")
local _,cycle_label=card(dashboard,"Farm cycles: 0")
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

do
    -- Use the native field stamp image if it is exposed in a named GUI
    -- image or sticker template. Local stamp artwork is the offline fallback.
    local stamp_patterns={
        {"..#.#....",".#####...","##+#+##..",".#######.","..####...","....#....",".##.#....","..###....","....#...."},
        {"...#.....",".#.#.#...","..###....","#####....","..###.#..","...#.#...","...##....","..##.....","...#....."},
        {"...###...","..#####..",".##+#+##.","#########","...###...","...###...","...###...","..#####..","........."},
        {"...##....",".##..##..","###..###.",".##++##..","...##....","...#.....","...#.##..","...###...","...#....."},
        {"..##.##..",".########","..######.","...####..","..######.",".###.###.","....#....","...#.....","..#......"},
        {"#.#...#.#",".#.#.#.#.","..#####..","##.###.##","..#####..",".#.###.#.","#..###..#","..#...#..",".#.....#."},
        {"..##..##.","..##..##.","..##..##.",".+##.+##.","..##..##.","..##..##.","..##..##.",".##+..##.","..##..##."},
        {"...#.#...",".########","..######.","..#+##+#.","..######.","...####..","...#+#...","....#....","........."},
        {"..#.#.#..","...###...","..#####..",".#+##+#..",".##+##+#.",".#+##+##.","..##+##..","...###...","........."},
        {"....##...","...##....",".###+###.","#########","###+##+##","###+##+##",".###+###.","..#####..","........."},
        {"...##....","...##....","#..##....","#..##..#.","#####..#.","...#####.","...##....","...##....","..####..."},
        {"...###...","..##+##..",".###+###.","..#####..","...###...","....#....",".##.#....","..###....","....#...."},
        {"....#....","...###...","..#####..","...###...",".#######.","..#####..","#########","...###...","...###..."},
        {"..#####..",".##+++##.","##+###+##","#########",".#######.","..#####..","..#####..",".#######.","........."},
        {".....#...","....###..","...##+##.","..###++##",".###+####","###.#####","#########",".........","........."},
        {"...###...","..##+##..",".##+#+##.","#########","##+###++#","##+####+#",".#######.","..#####..","........."},
        {".....##..","....##...","..####...","..#####..","...####..","..####...","..###....",".###.....","##......."}
    }
    -- Original BSS stamp artwork, as linked by the Russian Bee Swarm
    -- Simulator Wiki's "Косметические предметы" page.
    -- https://bee-swarm-simulator.fandom.com/ru/wiki/Косметические_предметы
    -- Artwork belongs to its respective game creators; URL metadata from Fandom.
    local wiki_stamp_urls={
        ["Sunflower Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/5/59/Hivesticker_Sunflower_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145933&path-prefix=ru",
        ["Dandelion Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/4/41/Hivesticker_Dandelion_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145924&path-prefix=ru",
        ["Mushroom Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/0/00/Hivesticker_Mushroom_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145926&path-prefix=ru",
        ["Blue Flower Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/3/39/Hivesticker_Blue_Flower_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145921&path-prefix=ru",
        ["Clover Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/8/86/Hivesticker_Clover_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145922&path-prefix=ru",
        ["Spider Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/c/ca/Hivesticker_Spider_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145931&path-prefix=ru",
        ["Bamboo Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/9/9b/Hivesticker_Bamboo_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145920&path-prefix=ru",
        ["Strawberry Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/6/6e/Hivesticker_Strawberry_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145932&path-prefix=ru",
        ["Pineapple Patch"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/9/9b/Hivesticker_Pineapple_Patch_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145928&path-prefix=ru",
        ["Pumpkin Patch"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/7/77/Hivesticker_Pumpkin_Patch_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145929&path-prefix=ru",
        ["Cactus Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/5/54/Hivesticker_Cactus_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145922&path-prefix=ru",
        ["Rose Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/8/8a/Hivesticker_Rose_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145930&path-prefix=ru",
        ["Pine Tree Forest"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/2/29/Hivesticker_Pine_Tree_Forest_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145929&path-prefix=ru",
        ["Stump Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/1/11/Hivesticker_Stump_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145933&path-prefix=ru",
        ["Mountain Top Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/b/b2/Hivesticker_Mountain_Top_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145925&path-prefix=ru",
        ["Coconut Field"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/4/4b/Hivesticker_Coconut_Field_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145923&path-prefix=ru",
        ["Pepper Patch"]="https://static.wikia.nocookie.net/bee-swarm-simulator/images/1/1d/Hivesticker_Pepper_Patch_Stamp.png/revision/latest/scale-to-width-down/80?cb=20231214145927&path-prefix=ru",
    }
    local native_stamps={}
    local stamp_lookup={}
    for index,name in ipairs(field_names) do
        local key=normalize_name(name.." Stamp")
        stamp_lookup[key]=index
        stamp_lookup["hivesticker"..key]=index
    end
    local function stamp_index(value)
        if type(value)~="string" then return nil end
        return stamp_lookup[normalize_name(value:gsub("<[^>]+>",""))]
    end
    local function make_stamp(parent)
        local frame=make("Frame",parent,{
            Name="FieldStamp",Position=UDim2.new(0,8,.5,-15),
            Size=UDim2.fromOffset(30,30),
            BackgroundColor3=Color3.fromRGB(249,248,246),
            BorderSizePixel=0,Active=false
        })
        rounded(frame,4)
        make("UIStroke",frame,{Color=Color3.fromRGB(185,185,188),Thickness=1})
        return frame
    end
    local function paint_stamp(frame,index)
        for _,child in ipairs(frame:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        local art=make("Frame",frame,{
            Name="LocalStamp",Position=UDim2.fromOffset(3,3),
            Size=UDim2.new(1,-6,1,-6),BackgroundTransparency=1,Active=false
        })
        for y,row in ipairs(stamp_patterns[index]) do
            local x=1
            while x<=#row do
                local ink=row:sub(x,x)
                local last=x
                while last<#row and row:sub(last+1,last+1)==ink do last+=1 end
                if ink~="." then
                    make("Frame",art,{
                        Position=UDim2.fromScale((x-1)/9,(y-1)/9),
                        Size=UDim2.fromScale((last-x+1)/9,1/9),
                        BackgroundColor3=ink=="#" and Color3.fromRGB(62,62,66) or Color3.fromRGB(149,149,153),
                        BorderSizePixel=0,Active=false
                    })
                end
                x=last+1
            end
        end
        local native=native_stamps[index]
        if native then
            local image=make("ImageLabel",frame,{
                Name=native.source=="wiki" and "WikiFieldStamp" or "NativeFieldStamp",Position=UDim2.fromOffset(2,2),
                Size=UDim2.new(1,-4,1,-4),BackgroundTransparency=1,
                Image=native.image,ImageRectOffset=native.offset,ImageRectSize=native.rect,
                ScaleType=Enum.ScaleType.Fit,Active=false,ImageTransparency=1
            })
            local function loaded()
                if not image.Parent then return end
                art.Visible=not image.IsLoaded
                image.ImageTransparency=image.IsLoaded and 0 or 1
            end
            image:GetPropertyChangedSignal("IsLoaded"):Connect(loaded)
            loaded()
        end
    end

    local select_card,select_title=card(farming,"Selected field",90)
    select_card.LayoutOrder=-90
    select_title.Size=UDim2.new(1,-24,0,32)
    local field_button=make("TextButton",select_card,{
        Position=UDim2.fromOffset(10,36),Size=UDim2.new(1,-20,0,44),
        BackgroundColor3=colors.accent,Text="",AutoButtonColor=false
    })
    rounded(field_button,8)
    local selected_stamp=make_stamp(field_button)
    local selected_name=make("TextLabel",field_button,{
        Position=UDim2.fromOffset(44,0),Size=UDim2.new(1,-64,1,0),
        BackgroundTransparency=1,Text=settings.field,TextColor3=colors.background,
        Font=Enum.Font.GothamMedium,TextSize=12,
        TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,Active=false
    })
    local arrow=make("TextLabel",field_button,{
        Position=UDim2.new(1,-21,0,0),Size=UDim2.fromOffset(18,44),
        BackgroundTransparency=1,Text="v",TextColor3=colors.background,
        Font=Enum.Font.Code,TextSize=16,Active=false
    })
    local row_height=46
    local row_gap=4
    local list_height=#field_names*row_height+(#field_names-1)*row_gap
    local field_menu=make("Frame",select_card,{
        Position=UDim2.fromOffset(10,103),Size=UDim2.new(1,-20,0,list_height),
        BackgroundTransparency=1,Visible=false
    })
    make("UIListLayout",field_menu,{
        SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,row_gap)
    })
    local field_options={}
    local dropdown_open=false
    local scan_running=false
    local last_scan=-math.huge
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

    local function refresh_native_stamps()
        if scan_running or os.clock()-last_scan<12 then return end
        scan_running=true
        last_scan=os.clock()
        task.spawn(function()
            pcall(function()
                local candidates,conflict={},{}
                for _,source in ipairs({pg,game:GetService("ReplicatedStorage")}) do
                    for count,object in ipairs(source:GetDescendants()) do
                        if not session.active then return end
                        if (object:IsA("ImageLabel") or object:IsA("ImageButton"))
                            and not object:IsDescendantOf(gui) and object.Image~="" then
                            local index=stamp_index(object.Name)
                            local parent=object.Parent
                            if not index and parent then
                                index=stamp_index(parent.Name)
                                if not index then
                                    local labels={}
                                    for _,child in ipairs(parent:GetChildren()) do
                                        if child:IsA("TextLabel") or child:IsA("TextButton") then
                                            local match=stamp_index(child.Text)
                                            if match then labels[match]=true end
                                        end
                                    end
                                    local first=next(labels)
                                    if first and next(labels,first)==nil then index=first end
                                end
                            end
                            if index then
                                local data={image=object.Image,offset=object.ImageRectOffset,rect=object.ImageRectSize}
                                local key=data.image..":"..tostring(data.offset)..":"..tostring(data.rect)
                                if candidates[index] and candidates[index].key~=key then
                                    conflict[index]=true
                                else
                                    data.key=key
                                    candidates[index]=data
                                end
                            end
                        end
                        if count%350==0 then task.wait() end
                    end
                end
                if not session.active then return end
                local changed=false
                for index,data in pairs(candidates) do
                    if not conflict[index] and (not native_stamps[index] or
                        (native_stamps[index].source~="wiki" and native_stamps[index].key~=data.key)) then
                        native_stamps[index]=data
                        paint_stamp(field_options[index].stamp,index)
                        changed=true
                    end
                end
                if changed then paint_stamp(selected_stamp,field_index) end
            end)
            scan_running=false
        end)
    end

    -- Roblox ImageLabel cannot reliably render an external HTTPS URL.
    -- When the client supports local custom assets, cache the exact wiki PNG
    -- and register that local file. Never execute anything from the CDN.
    local wiki_running=false
    local wiki_last_scan=-math.huge
    local wiki_note=label(select_card,"Stamp artwork: BSS Wiki",UDim2.new(1,-20,0,14))
    wiki_note.Position=UDim2.fromOffset(10,80)
    wiki_note.TextSize=9
    wiki_note.TextColor3=colors.muted
    local function valid_png(bytes)
        return type(bytes)=="string" and #bytes>=33 and #bytes<=512*1024
            and bytes:sub(1,8)==string.char(137,80,78,71,13,10,26,10)
            and bytes:sub(13,16)=="IHDR"
    end
    local function refresh_wiki_stamps()
        if wiki_running or os.clock()-wiki_last_scan<45 then return end
        wiki_running=true
        wiki_last_scan=os.clock()
        task.spawn(function()
            local ok=pcall(function()
                local asset_loader=type(getcustomasset)=="function" and getcustomasset
                    or (type(getsynasset)=="function" and getsynasset)
                if not asset_loader or type(writefile)~="function" then
                    wiki_note.Text="Stamps: native/local fallback"
                    return
                end
                local prefix="Aries_stamp_v1_"
                if type(makefolder)=="function" then
                    local folder_ok=pcall(function()
                        if type(isfolder)~="function" or not isfolder("AriesStamps") then
                            makefolder("AriesStamps")
                        end
                    end)
                    if folder_ok then prefix="AriesStamps/v1_" end
                end
                local loaded=0
                for index,name in ipairs(field_names) do
                    if not session.active or not select_card.Parent then return end
                    if native_stamps[index] and native_stamps[index].source=="wiki" then
                        loaded+=1
                    else
                        local success=pcall(function()
                            local path=prefix..name:gsub(" ","_")..".png"
                            local bytes
                            if type(readfile)=="function" then
                                local found,cached=pcall(readfile,path)
                                if found and valid_png(cached) then bytes=cached end
                            end
                            if not bytes then
                                local url=wiki_stamp_urls[name]
                                local fetched,body=pcall(function() return game:HttpGet(url) end)
                                if fetched and valid_png(body) then bytes=body end
                                if not bytes then
                                    local http=type(request)=="function" and request
                                        or (type(http_request)=="function" and http_request)
                                    if http then
                                        local requested,response=pcall(http,{
                                            Url=url,Method="GET",
                                            Headers={Accept="image/png"}
                                        })
                                        if requested and type(response)=="table"
                                            and response.StatusCode==200 and valid_png(response.Body) then
                                            bytes=response.Body
                                        end
                                    end
                                end
                                if not bytes then return end
                                if not session.active then return end
                                writefile(path,bytes)
                            end
                            if not session.active then return end
                            local content=asset_loader(path)
                            if type(content)~="string" or content=="" then return end
                            native_stamps[index]={source="wiki",image=content,
                                offset=Vector2.zero,rect=Vector2.zero,key="wiki:"..path}
                            paint_stamp(field_options[index].stamp,index)
                            if index==field_index then paint_stamp(selected_stamp,index) end
                            loaded+=1
                        end)
                    end
                    if not session.active then return end
                    wiki_note.Text="Wiki stamps: "..loaded.."/"..#field_names
                    task.wait(.06)
                end
                if loaded<#field_names then
                    wiki_note.Text="Wiki: "..loaded.."/"..#field_names.." | fallback for rest"
                end
            end)
            wiki_running=false
            if not ok and session.active then wiki_note.Text="Stamps: native/local fallback" end
        end)
    end

    local function set_dropdown(open)
        dropdown_open=open
        field_menu.Visible=open
        select_card.Size=UDim2.new(1,-6,0,open and (114+list_height) or 102)
        arrow.Text=open and "^" or "v"
        if open then
            refresh_wiki_stamps()
            refresh_native_stamps()
        end
    end
    for index,field_name in ipairs(field_names) do
        local option=make("TextButton",field_menu,{
            LayoutOrder=index,Size=UDim2.new(1,0,0,row_height),
            BackgroundColor3=colors.background,Text="",AutoButtonColor=false
        })
        rounded(option,7)
        local stamp=make_stamp(option)
        paint_stamp(stamp,index)
        local name=make("TextLabel",option,{
            Position=UDim2.fromOffset(44,0),Size=UDim2.new(1,-61,1,0),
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
            if settings.field~=field_name and farm_running then stop_farming() end
            field_index=index
            settings.field=field_name
            refresh_field_options()
            set_dropdown(false)
            farming.CanvasPosition=Vector2.zero
        end)
    end
    field_button.Activated:Connect(function() set_dropdown(not dropdown_open) end)
    farming:GetPropertyChangedSignal("Visible"):Connect(function()
        if not farming.Visible then set_dropdown(false) end
    end)
    main:GetPropertyChangedSignal("Visible"):Connect(function()
        if not main.Visible then set_dropdown(false) end
    end)
    refresh_field_options()
    set_dropdown(false)
    refresh_wiki_stamps()
    refresh_native_stamps()
end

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
local farm_state_card,farm_state_live=card(farming,"Farming: Idle",80)
farm_state_card.LayoutOrder=-78
farm_state_live.TextWrapped=true
local detail_card,nav_detail_live=card(farming,"Select a field and tap Walk",220)
detail_card.LayoutOrder=-77
nav_detail_live.TextWrapped=true
nav_detail_live.TextSize=12
walk_button.Activated:Connect(function()
    stop_dig_test()
    if farm_running or settings.farming then stop_farming() end
    navigate()
end)

toggle(farming,"Auto Farm (dig + roam)","farming",function(enabled)
    if enabled then start_farming() else stop_farming() end
end)
toggle(farming,"Jump shortcuts","jump_routes")
toggle(farming,"Red Cannon (native automatic prompt)","cannon_routes")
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
toggle(farming,"Auto Convert at owned hive","convert")
toggle(tokens,"Collect nearby field tokens","tokens")
local _,token_live=card(tokens,"Tokens: Idle",64)
token_live.TextWrapped=true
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
card(options,"Mode: Field farming cycle")
local launcher=make("TextButton",gui,{
    Position=UDim2.fromOffset(14,65),
    Size=UDim2.fromOffset(84,36),
    Text="[A] ARIES",TextSize=12,
    Font=Enum.Font.GothamBold,
    BackgroundColor3=colors.accent,
    TextColor3=colors.background
})
rounded(launcher)
launcher.Activated:Connect(function()
    main.Visible=not main.Visible
    if main.Visible then release_touch() end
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
select_page("Dashboard")
task.spawn(function()
    while gui.Parent and session.active do
        local seconds=math.floor(os.clock()-started)
        timer.Text=string.format("Session: %02d:%02d:%02d",
            math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
        status.Text="Navigation: "..navigation_status
        nav_live.Text="Navigation: "..navigation_status
        nav_detail_live.Text=navigation_detail
        selected_field_status.Text="Field: "..settings.field
        farm_status_label.Text="Farming: "..farm_status
        farm_state_live.Text="Farming: "..farm_status
        hive_status_label.Text="Hive: "..hive_status
        local pollen,capacity,honey=backpack_stats()
        local function number_text(n) return n~=nil and string.format("%.0f",n) or "unavailable" end
        honey_label.Text="Honey: "..number_text(honey)
        pollen_label.Text="Pollen: "..number_text(pollen).." / "..number_text(capacity)
        dig_live.Text="Dig test: "..dig_status
        dig_scan_live.Text=dig_inventory
        if settings.dig_test then
            farm_status_label.Text="Dig test: "..dig_status
        end
        cycle_label.Text="Farm cycles: "..farm_cycles.." | Touch holds: "..farm_attempts
        token_live.Text="Tokens: "..token_status.." | Visits: "..farm_token_visits
        for _,sync in pairs(toggle_views) do sync() end
        task.wait(.25)
    end
end)
