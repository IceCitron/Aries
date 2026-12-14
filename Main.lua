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
local nav=make("ScrollingFrame",sidebar,{
    Position=UDim2.fromOffset(8,8),
    Size=UDim2.new(1,-16,1,-42),BackgroundTransparency=1,
    BorderSizePixel=0,ScrollBarThickness=2,
    AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new()
})
make("UIListLayout",nav,{Padding=UDim.new(0,7)})
local version=label(sidebar,"v5.3",UDim2.new(1,-20,0,20))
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
    -- Original BSS wiki field stamp artwork, mirrored by animeghoul/Beedash
    -- (f8532403d4d18b9f8756bce338acda5d394daaa9).
    -- 32x32 source RGBA, embedded and rendered at native pixel size.
    -- No runtime downloads or custom asset support required.
    local stamp_resolution=32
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
        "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", -- Pine Tree Forest
        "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", -- Stump Field
        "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", -- Mountain Top Field
        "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", -- Coconut Field
        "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", -- Pepper Patch
    }
    local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local lookup={}
    for i=1,#alphabet do lookup[alphabet:byte(i)]=i-1 end
    local decoded={}
    local function stamp_bytes(index)
        if decoded[index] then return decoded[index] end
        local encoded=stamp_data[index]
        local chunks={}
        for i=1,#encoded,4 do
            local a,b,c,d=encoded:byte(i,i+3)
            local v=(lookup[a] or 0)*262144+(lookup[b] or 0)*4096+
                (lookup[c] or 0)*64+(lookup[d] or 0)
            table.insert(chunks,string.char(math.floor(v/65536)%256))
            if c~=61 then table.insert(chunks,string.char(math.floor(v/256)%256)) end
            if d~=61 then table.insert(chunks,string.char(v%256)) end
        end
        local result=table.concat(chunks)
        assert(#result==stamp_resolution*stamp_resolution*4,"Invalid embedded stamp")
        decoded[index]=result
        return result
    end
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
            Name="FieldStamp",Position=UDim2.new(0,8,.5,-18),
            Size=UDim2.fromOffset(36,36),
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
        Position=UDim2.fromOffset(50,0),Size=UDim2.new(1,-70,1,0),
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
        Position=UDim2.fromOffset(10,88),Size=UDim2.new(1,-20,0,list_height),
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
        select_card.Size=UDim2.new(1,-6,0,open and (98+list_height) or 90)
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
            Position=UDim2.fromOffset(50,0),Size=UDim2.new(1,-67,1,0),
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
