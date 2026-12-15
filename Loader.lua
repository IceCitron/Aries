-- Luau | Loader.lua | Roblox Luau executor | Aries diagnostic remote loader
-- Requires an executor that supports loadstring and HTTP requests.
local MAIN_URL = "https://raw.githubusercontent.com/IceCitron/Aries/navigation-rewrite/Main.lua"
local BUILD = "nav-test-1"

local function report(message, is_error)
    local full = "[ARIES] " .. tostring(message)
    if is_error then warn(full) else print(full) end
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "ARIES",
            Text = tostring(message):sub(1, 180),
            Duration = is_error and 10 or 5
        })
    end)
end

if not game:IsLoaded() then game.Loaded:Wait() end
report("Loader v" .. BUILD .. " started", false)

local function fetch(url)
    if type(game.HttpGet) == "function" then
        local ok, result = pcall(function() return game:HttpGet(url, true) end)
        if ok and type(result) == "string" and #result > 0 then
            return result
        end
        report("HttpGet unavailable; checking request API", false)
    end

    local request_function = (syn and syn.request) or http_request or request
    if type(request_function) == "function" then
        local ok, response = pcall(request_function, {
            Url = url,
            Method = "GET",
            Headers = { ["Cache-Control"] = "no-cache" }
        })
        if ok and type(response) == "table" then
            if response.StatusCode == 200 and type(response.Body) == "string" then
                return response.Body
            end
            return nil, "HTTP status: " .. tostring(response.StatusCode)
        end
        return nil, tostring(response)
    end
    return nil, "No supported HTTP API"
end

local source, fetch_error = fetch(MAIN_URL .. "?build=" .. BUILD .. "&cache_bust=" .. tostring(DateTime.now().UnixTimestampMillis))
if not source then
    report("Download failed: " .. tostring(fetch_error), true)
    return
end
report("Downloaded " .. #source .. " bytes", false)

if type(loadstring) ~= "function" then
    report("loadstring is unavailable in this environment", true)
    return
end

local compile_ok, compiled, compile_error = pcall(loadstring, source, "AriesMain")
if not compile_ok then
    report("Compile exception: " .. tostring(compiled), true)
    return
end
if type(compiled) ~= "function" then
    report("Compile failed: " .. tostring(compile_error), true)
    return
end

local run_ok, run_error = pcall(compiled)
if not run_ok then
    report("Startup failed: " .. tostring(run_error), true)
else
    report("Main.lua executed", false)
end
