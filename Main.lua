-- Luau | Main.lua | Roblox Studio LocalScript | BSSR remake test
-- Put this source in StarterPlayerScripts; requires Workspace.Zones.Flowers.
if not game:GetService("RunService"):IsStudio() then return end
local Players=game:GetService("Players")
local PathfindingService=game:GetService("PathfindingService")
local TweenService=game:GetService("TweenService")
local UIS=game:GetService("UserInputService")
local player=Players.LocalPlayer
local pg=player:WaitForChild("PlayerGui")
local previous=pg:FindFirstChild("AriesUI")
if previous then previous:Destroy() end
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
local settings={walking=false,field="Remake flower field",convert=false,tokens=false,quests=false}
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
local gui=make("ScreenGui",pg,{Name="AriesUI",ResetOnSpawn=false})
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
local version=label(sidebar,"ARIES / v1.3",UDim2.new(1,-20,0,20))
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
local generation=0
local navigation_status="Idle"
local function cancel_navigation()
    generation+=1
    local character=player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if humanoid and root then humanoid:MoveTo(root.Position) end
end
local function nearest_flower(root,folder)
    local nearest,distance
    for _,descendant in ipairs(folder:GetDescendants()) do
        local part
        if descendant:IsA("BasePart") then part=descendant
        elseif descendant:IsA("Model") then part=descendant.PrimaryPart end
        if part then
            local d=(part.Position-root.Position).Magnitude
            if not distance or d<distance then nearest=part; distance=d end
        end
    end
    return nearest
end
local function navigate()
    cancel_navigation()
    local current=generation
    navigation_status="Finding flowers"
    task.spawn(function()
        local character=player.Character
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        local root=character and character:FindFirstChild("HumanoidRootPart")
        local zones=workspace:FindFirstChild("Zones")
        local flowers=zones and zones:FindFirstChild("Flowers")
        if not humanoid or not root then navigation_status="Character missing"; return end
        if not flowers then navigation_status="Workspace.Zones.Flowers missing"; return end
        local target=nearest_flower(root,flowers)
        if not target then navigation_status="No flower parts found"; return end
        local destination=target.Position+Vector3.new(0,target.Size.Y/2,0)
        for attempt=1,3 do
            if current~=generation then return end
            navigation_status="Planning route ("..attempt.."/3)"
            local path=PathfindingService:CreatePath({
                AgentRadius=2,AgentHeight=5,
                AgentCanJump=true,WaypointSpacing=4
            })
            local ok=pcall(function()
                path:ComputeAsync(root.Position,destination)
            end)
            if current~=generation then return end
            if ok and path.Status==Enum.PathStatus.Success then
                navigation_status="Walking"
                local complete=true
                for _,waypoint in ipairs(path:GetWaypoints()) do
                    if current~=generation then return end
                    if waypoint.Action==Enum.PathWaypointAction.Jump then
                        humanoid.Jump=true
                    end
                    humanoid:MoveTo(waypoint.Position)
                    if not humanoid.MoveToFinished:Wait() then
                        complete=false
                        break
                    end
                end
                if complete then navigation_status="Destination reached"; return end
            end
            task.wait(.3)
        end
        if current==generation then navigation_status="Path unavailable" end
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
card(dashboard,"Honey: not connected")
card(dashboard,"Pollen: not connected")
local _,timer=card(dashboard,"Session: 00:00:00")
local _,status=card(dashboard,"Navigation: Idle")
card(dashboard,"Field: Remake flower field")
toggle(farming,"Walk to nearest flower","walking",function(enabled)
    if enabled then navigate()
    else cancel_navigation(); navigation_status="Idle" end
end)
toggle(farming,"Auto Convert (UI only)","convert")
toggle(tokens,"Collect Tokens (UI only)","tokens")
toggle(quests,"Auto Quests (UI only)","quests")
card(options,"Project: ARIES")
card(options,"Theme: Light Monochrome")
card(options,"Mode: BSSR Studio test")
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
    movement:Disconnect()
    release:Disconnect()
end)
local started=os.clock()
select_page("Dashboard")
task.spawn(function()
    while gui.Parent do
        local seconds=math.floor(os.clock()-started)
        timer.Text=string.format("Session: %02d:%02d:%02d",
            math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
        status.Text="Navigation: "..navigation_status
        task.wait(.25)
    end
end)
