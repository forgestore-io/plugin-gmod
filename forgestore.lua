-- ForgeStore Garry's Mod Plugin v1.0.0
-- Compatible with DarkRP, ULX, SAM and any admin mod
-- Place in: garrysmod/lua/autorun/server/

if not SERVER then return end

local API_BASE      = "https://forgestore.net/api/plugin"
local SECRET        = GetConVar and GetConVar("forgestore_secret"):GetString() or ""
local POLL_INTERVAL = 30

CreateConVar("forgestore_secret", "", FCVAR_PROTECTED, "ForgeStore secret key")

local function log(msg) print("[ForgeStore] " .. tostring(msg)) end

local function executeCmd(cmd, player, uuid, amount)
    cmd = cmd:gsub("{player}", player or "")
             :gsub("{name}",   player or "")
             :gsub("{uuid}",   uuid   or "")
             :gsub("{amount}", amount or "")
    RunConsoleCommand(cmd)
    log("Executed: " .. cmd)
end

local function markDone(id)
    http.Post(API_BASE .. "/queue/done",
        "id=" .. id .. "&secret=" .. SECRET,
        function() end,
        function(e) log("markDone error: " .. tostring(e)) end)
end

local function pollQueue()
    SECRET = GetConVar("forgestore_secret"):GetString()
    if SECRET == "" then return end

    http.Fetch(API_BASE .. "/queue?secret=" .. SECRET, function(body, _, _, code)
        if code ~= 200 or not body or body == "[]" then return end
        local ok, items = pcall(util.JSONToTable, body)
        if not ok or type(items) ~= "table" then return end

        log("Executing " .. #items .. " command(s)")
        for _, item in ipairs(items) do
            if item.command then
                executeCmd(item.command, item.player, item.uuid, item.amount)
                markDone(item.id)
            end
        end
    end, function(e) log("Poll error: " .. tostring(e)) end)
end

-- Start polling
timer.Create("ForgeStore_Poll", POLL_INTERVAL, 0, pollQueue)
timer.Simple(3, pollQueue)

-- Deliver on player connect
hook.Add("PlayerInitialSpawn", "ForgeStore_Spawn", function()
    timer.Simple(2, pollQueue)
end)

-- Console commands
concommand.Add("forgestore_secret", function(ply, cmd, args)
    if IsValid(ply) then return end
    RunConsoleCommand("forgestore_secret", args[1] or "")
    log("Secret key updated.")
    pollQueue()
end)

concommand.Add("forgestore_check", function(ply)
    if IsValid(ply) then return end
    pollQueue()
    log("Queue check triggered.")
end)

concommand.Add("forgestore_info", function(ply)
    if IsValid(ply) then return end
    log("Secret: " .. (SECRET ~= "" and "set" or "NOT SET"))
    log("API: " .. API_BASE)
end)

log("Plugin loaded.")
