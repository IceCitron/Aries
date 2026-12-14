-- Luau | Loader.lua | Luau executor | Aries remote entry point
-- Only run code from repositories you trust.
local url = "https://raw.githubusercontent.com/IceCitron/Aries/main/Main.lua"
local ok, source = pcall(function()
    return game:HttpGet(url)
end)
if not ok then
    warn("[ARIES] Download failed:", source)
    return
end
local compile_ok, run_or_error = pcall(loadstring, source)
if not compile_ok or type(run_or_error) ~= "function" then
    warn("[ARIES] Compile failed:", run_or_error)
    return
end
local run_ok, run_error = pcall(run_or_error)
if not run_ok then
    warn("[ARIES] Startup failed:", run_error)
end
