-- Luau | Loader.lua | Roblox client | Native navigation test startup
local BUILD = "nav-test-4"
local EXPECTED = 'build="native-navigation-baseline-4"'
local BASE = "https://raw.githubusercontent.com/IceCitron/Aries/"
local logs={}
local panel
local function report(stage,message,failed)
    local line="[ARIES] "..stage..": "..tostring(message)
    logs[#logs+1]=line
    if failed then warn(line) else print(line) end
    if panel then pcall(function() panel.Text=table.concat(logs,"\n") end) end
    if failed then
        pcall(function()
            if type(writefile)=="function" then writefile("Aries_nav_startup.txt",table.concat(logs,"\n")) end
        end)
    end
end
local function run()
    local ui_ok,ui_err=pcall(function()
    local player=game:GetService("Players").LocalPlayer
    if player then
        local pg=player:WaitForChild("PlayerGui",15)
        if pg then
            local prior=pg:FindFirstChild("AriesStartup")
            if prior then prior:Destroy() end
            local screen=Instance.new("ScreenGui")
            screen.Name="AriesStartup"
            screen.ResetOnSpawn=false
            screen.DisplayOrder=101
            screen.Parent=pg
            local frame=Instance.new("Frame",screen)
            frame.AnchorPoint=Vector2.new(.5,.5)
            frame.Position=UDim2.fromScale(.5,.5)
            frame.Size=UDim2.fromScale(.88,.40)
            frame.BackgroundColor3=Color3.fromRGB(32,33,37)
            panel=Instance.new("TextBox",frame)
            panel.Position=UDim2.fromOffset(12,12)
            panel.Size=UDim2.new(1,-24,1,-54)
            panel.BackgroundTransparency=1
            panel.TextColor3=Color3.new(1,1,1)
            panel.TextSize=13
            panel.TextWrapped=true
            panel.MultiLine=true
            panel.ClearTextOnFocus=false
            panel.TextXAlignment=Enum.TextXAlignment.Left
            panel.TextYAlignment=Enum.TextYAlignment.Top
            panel.Text=""
            local close=Instance.new("TextButton",frame)
            close.Size=UDim2.new(1,-24,0,32)
            close.Position=UDim2.new(0,12,1,-40)
            close.Text="Close startup report"
            close.Activated:Connect(function() panel=nil;screen:Destroy() end)
        end
    end
    end)
    if not ui_ok then warn("[ARIES] Startup panel unavailable: "..tostring(ui_err)) end
    report("Loader",BUILD)
    if not game:IsLoaded() then
        report("Waiting","Game loading")
        local deadline=os.clock()+30
        repeat task.wait(.25) until game:IsLoaded() or os.clock()>=deadline
        if not game:IsLoaded() then error("Game did not finish loading",0) end
    end
    local function fetch(url)
        local ok,body=pcall(function() return game:HttpGet(url,true) end)
        if ok and type(body)=="string" and #body>0 and body:find(EXPECTED,1,true) then
            return body
        end
        local reason=ok and "Response was not the expected Lua source" or tostring(body)
        local request_function=(syn and syn.request) or http_request or request
        if type(request_function)=="function" then
            local got,response=pcall(request_function,{Url=url,Method="GET",Headers={["Cache-Control"]="no-cache"}})
            if got and type(response)=="table" and response.StatusCode==200 and type(response.Body)=="string"
                and response.Body:find(EXPECTED,1,true) then return response.Body end
            if got and type(response)=="table" then reason="HTTP status: "..tostring(response.StatusCode) end
        end
        return nil,reason
    end
    local source
    for _,ref in ipairs({"navigation-rewrite","2a19256584daef6761202a18dabb584925f0f1a1"}) do
        report("Download",ref)
        local err
        source,err=fetch(BASE..ref.."/Main.lua?build="..BUILD.."&t="..tostring(DateTime.now().UnixTimestampMillis))
        if source then break end
        report("Download retry",err)
    end
    if not source then error("Unable to download the navigation test source",0) end
    report("Downloaded",#source.." bytes")
    if type(loadstring)~="function" then error("loadstring is unavailable",0) end
    local fn,compile_error=loadstring(source,"AriesNativeMain")
    if type(fn)~="function" then error("Compile failed: "..tostring(compile_error),0) end
    report("Compile","OK")
    local ok,err=xpcall(fn,function(e)
        if debug and type(debug.traceback)=="function" then
            return debug.traceback(tostring(e),2)
        end
        return tostring(e)
    end)
    if not ok then error("Main startup failed: "..tostring(err),0) end
    report("Startup","Main returned successfully")
    if panel then
        local screen=panel.Parent.Parent
        task.delay(2,function()
            if screen.Parent then screen:Destroy() end
            panel=nil
        end)
    end
end
local ok,err=xpcall(run,function(e) return tostring(e) end)
if not ok then report("ERROR",err,true) end
