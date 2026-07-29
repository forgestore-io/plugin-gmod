
-- ForgeStore Garry's Mod Plugin v1.1.0
-- Compatible with DarkRP, ULX, SAM and any admin mod
-- Place in: garrysmod/lua/autorun/server/
--
-- Contrat réel de l'API:
--   GET  /api/plugin/queue            -> {meta={execute_offline}, players=[...]}
--   GET  /api/plugin/queue/offline    -> {commands=[{id,command,player={name,uuid},conditions={delay}}]}
--   GET  /api/plugin/queue/online/{p} -> {commands=[...]} (joueurs listés ET connectés)
--   DELETE /api/plugin/queue          -> {"ids":[...]} pour confirmer
-- Auth: header X-ForgeStore-Secret.

if not SERVER then return end

local API_BASE      = "https://forgestore.net/api/plugin"
local POLL_INTERVAL = 30

CreateConVar("forgestore_secret", "", FCVAR_PROTECTED + FCVAR_ARCHIVE, "ForgeStore secret key")

local function secret() return GetConVar("forgestore_secret"):GetString() end
local function log(msg) print("[ForgeStore] " .. tostring(msg)) end

local function headers()
    return {
        ["X-ForgeStore-Secret"] = secret(),
        ["User-Agent"]          = "ForgeStore-GMod/1.1.0",
    }
end

local function executeCmd(cmd, playerName, uuid)
    cmd = cmd:gsub("{player}", playerName or "")
             :gsub("{name}",   playerName or "")
             :gsub("{uuid}",   uuid or "")
    -- game.ConsoleCommand exécute une ligne complète (RunConsoleCommand ne
    -- prend pas de chaîne avec arguments et bloque plusieurs commandes)
    game.ConsoleCommand(cmd .. "\n")
    log("Executed: " .. cmd)
end

local function markDone(ids)
    if #ids == 0 then return end
    HTTP({
        url     = API_BASE .. "/queue",
        method  = "DELETE",
        body    = util.TableToJSON({ ids = ids }),
        type    = "application/json",
        headers = headers(),
        success = function() end,
        failed  = function(err) log("markDone failed: " .. tostring(err)) end,
    })
end

local function isPlayerOnline(name)
    for _, ply in ipairs(player.GetAll()) do
        if ply:Nick() == name then return true end
    end
    return false
end

local function runCommandsFrom(url, fallbackName)
    http.Fetch(url, function(body, _, _, code)
        if code ~= 200 or not body then return end
        local data = util.JSONToTable(body)
        if not data or not istable(data.commands) or #data.commands == 0 then return end

        log(("Executing %d command(s)"):format(#data.commands))
        local done = {}
        for _, c in ipairs(data.commands) do
            if c.command then
                local pname = (c.player and c.player.name) or fallbackName or ""
                local uuid  = (c.player and c.player.uuid) or ""
                local delay = (c.conditions and tonumber(c.conditions.delay)) or 0
                if delay > 0 then
                    timer.Simple(delay, function() executeCmd(c.command, pname, uuid) end)
                else
                    executeCmd(c.command, pname, uuid)
                end
                done[#done + 1] = c.id
            end
        end
        markDone(done)
    end, function(err) log("fetch failed: " .. tostring(err)) end, headers())
end

local function pollQueue()
    if secret() == "" then return end
    http.Fetch(API_BASE .. "/queue", function(body, _, _, code)
        if code ~= 200 or not body then return end
        local data = util.JSONToTable(body)
        if not data then return end

        -- 1. Commandes offline
        if data.meta and data.meta.execute_offline then
            runCommandsFrom(API_BASE .. "/queue/offline", nil)
        end

        -- 2. Commandes online: joueurs listés ET connectés
        if istable(data.players) then
            for _, p in ipairs(data.players) do
                if p.name and isPlayerOnline(p.name) then
                    runCommandsFrom(API_BASE .. "/queue/online/" .. p.name, p.name)
                end
            end
        end
    end, function(err) log("poll failed: " .. tostring(err)) end, headers())
end

timer.Create("ForgeStorePoll", POLL_INTERVAL, 0, pollQueue)
timer.Simple(5, pollQueue)

-- Livraison rapide quand un joueur rejoint
hook.Add("PlayerInitialSpawn", "ForgeStoreJoin", function()
    timer.Simple(8, pollQueue)
end)

concommand.Add("forgestore_check", function(ply)
    if IsValid(ply) and not ply:IsSuperAdmin() then return end
    log("Manual queue check…")
    pollQueue()
end)

log("Loaded — polling every " .. POLL_INTERVAL .. "s. Set your key: forgestore_secret \"YOUR_KEY\"")