-- Qustāh · Shindo Life · V1.00

-- After a teleport the hub reloads itself from this raw link (queue_on_teleport)
local rawLink =
    "https://raw.githubusercontent.com/79650/jewvjs-s-savhas-sh-sahsvsjebebs-wneve/refs/heads/main/QustahShindo.lua"

local env = (getgenv and getgenv()) or _G
-- Downloads go through qustah.xyz: the Worker fetches each file from GitHub, so a logger sees qustah.xyz and not the
-- repos. jsDelivr stays as the fallback when the proxy is unreachable (it can lag 12 h behind a push). ?t= skips caches.
local function mirrorOf(url)
    return (
        url:gsub(
            "^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/refs/heads/([^/]+)/",
            "https://cdn.jsdelivr.net/gh/%1/%2@%3/"
        )
    )
end
-- the file's text, or nil and why each source failed; primary is the qustah.xyz link, raw the GitHub link for fallback
local function fetch(primary, raw)
    local sources = { primary }
    if raw then
        sources[#sources + 1] = mirrorOf(raw)
    end
    local problems = {}
    for _, source in ipairs(sources) do
        local ok, text = pcall(function()
            return game:HttpGet(source .. "?t=" .. os.time(), true)
        end)
        -- a web page (a proxy's 404 / error / challenge page) is not a script: no Lua file starts with "<"
        local page = ok and type(text) == "string" and text:match("^%s*<") ~= nil
        if ok and type(text) == "string" and #text > 0 and not page then return text end
        problems[#problems + 1] = (source:match("^https://([^/]+)") or source)
            .. ": "
            .. (page and "a web page, not the file" or ok and "empty answer" or tostring(text))
    end
    return nil, table.concat(problems, "; ")
end
-- the code queued for teleports: always the latest hub, from the same two sources
-- (with the Luarmor key when there is one: it reads the global script_key, which is gone in the next place; it stays
-- on this PC, inside the executor's teleport queue)
local luarmorKey = script_key or env.script_key
local function reloadSource()
    local code = (
        'local function get(url) local ok, text = pcall(function() return game:HttpGet(url .. "?t=" .. os.time(), true) end) '
        .. 'if ok and type(text) == "string" and #text > 0 and not text:match("^%%s*<") then return text end end\n'
        .. "loadstring(get(%q) or get(%q))()"
    ):format("https://qustah.xyz/q/hub/QustahShindo.lua", mirrorOf(rawLink))
    if type(luarmorKey) == "string" and luarmorKey ~= "" then
        code = ("script_key = %q\nlocal env = (getgenv and getgenv()) or _G env.script_key = script_key\n"):format(
            luarmorKey
        ) .. code
    end
    return code
end

if game.GameId ~= 1511883870 then -- Shindo Life only
    warn("Qustāh Shindo: this game is not Shindo Life, script not loaded")
    return
end
repeat
    task.wait()
until game:IsLoaded()

local function stopMentorBoss()
    local stop = env.QustahMentorBossStop
    if type(stop) == "function" then pcall(stop) end
    local prior = env.QustahMentorBoss
    env.QustahMentorBoss, env.QustahMentorBossStop = nil, nil
    if prior then pcall(function()
        prior:Disconnect()
    end) end
end
stopMentorBoss()
if env.QustahShindoCore and env.QustahShindoCore.Unload then pcall(env.QustahShindoCore.Unload) end

----- Mentor boss (headless) -----
-- The 5th mentor task takes you to the training boss map (workspace.bossbattle). While Farm › Daily › Auto mentor is
-- on (the file below exists), the hub opens there without its window: it only teleports above each NPC, sets its
-- health to its negative (as the kill aura does) and presses M1. When the boss dies the game sends you back, and the
-- hub queued for that teleport opens normally and carries on with the next mentor task.
local mentorAutoFile = "QustahShindoMentor.on"
local canReadMentor, autoMentor = false, false
if type(isfile) == "function" then
    canReadMentor, autoMentor = pcall(isfile, mentorAutoFile)
end
if workspace:FindFirstChild("bossbattle") and canReadMentor and autoMentor then
    local player = game:GetService("Players").LocalPlayer
    local queueFn = (syn and syn.queue_on_teleport) or queue_on_teleport or (fluxus and fluxus.queue_on_teleport)
    if queueFn then pcall(queueFn, reloadSource()) end
    pcall(function()
        game:GetService("StarterGui"):SetCore(
            "SendNotification",
            { Title = "Qustāh", Text = "Mentor boss: farming, the menu opens back on the map", Duration = 6 }
        )
    end)
    local function bossTarget()
        local folder = workspace:FindFirstChild("npc")
        for _, v in ipairs(folder and folder:GetChildren() or {}) do
            local hum, root, head =
                v:FindFirstChild("Humanoid"), v:FindFirstChild("HumanoidRootPart"), v:FindFirstChild("Head")
            if
                v:IsA("Model")
                and v:FindFirstChild("npctype")
                and string.find(v.Name, "npc")
                and hum
                and root
                and head
                and head.Position.Y > -1000
                and hum.Health > 0
            then
                return v
            end
        end
    end
    local connection
    connection = game:GetService("RunService").Heartbeat:Connect(function()
        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local target = root and bossTarget()
        if not target then return end
        local anti = target:FindFirstChild("antiexploit")
        if anti then pcall(function()
            anti:Destroy()
        end) end
        root.CFrame = target.HumanoidRootPart.CFrame * CFrame.new(0, 7, 0.3)
        local camera = workspace.CurrentCamera
        if camera and (camera.CFrame.Position - target.HumanoidRootPart.Position).Magnitude > 0.001 then
            camera.CFrame = CFrame.new(camera.CFrame.Position, target.HumanoidRootPart.Position)
        end
        pcall(function()
            target.Humanoid.Health = -target.Humanoid.Health
        end)
        local update = char:FindFirstChild("combat") and char.combat:FindFirstChild("update")
        if update then update:FireServer("mouse1", true) end
    end)
    env.QustahMentorBoss = connection
    env.QustahMentorBossStop = function()
        connection:Disconnect()
        if env.QustahMentorBoss == connection then
            env.QustahMentorBoss, env.QustahMentorBossStop = nil, nil
        end
    end
    return
end

-- the UI lib (raw GitHub, then jsDelivr; see fetch at the top): a clear error when neither works
local Lib
do
    local source, problems = fetch(
        "https://qustah.xyz/q/lib.lua",
        "https://raw.githubusercontent.com/79650/gwanjkcdsjawbdnjascdas-ui-lib/refs/heads/main/qustah-ui-lib/dist/qustah-ui-lib.lua"
    )
    local chunk, compileError
    if source then
        chunk, compileError = loadstring(source)
    end
    if not chunk then
        error("[Qustah Shindo] the UI lib could not be loaded: " .. tostring(problems or compileError), 0)
    end
    Lib = chunk()
end
----- Shindo files -----
-- The ESP (bar presets, the panels, the menu preview) and the teleport locations live in their own raw files, next
-- to Auto Spin RELL. A file that does not load leaves the hub working without it: the ESP becomes a stub (no panels,
-- a notice on its page), the Locations card stays empty, and the error is reported in Settings › Info.
local shindoProxy = "https://qustah.xyz/q/data/shindo/"
local fileErrors = {}
-- valid(value) says whether the file returned what the hub needs; anything else counts as a failed download
local function loadShindoFile(name, valid, ...)
    local args = table.pack(...)
    local ok, result = pcall(function()
        local source, problems = fetch(
            shindoProxy .. name,
            "https://raw.githubusercontent.com/79650/dg3b2352313124scjd3124sanhgcdsahncdas457hs1amgdcankjcj/refs/heads/main/shindo/"
                .. name
        )
        if not source then error(problems, 0) end
        local chunk, err = loadstring(source)
        if not chunk then error(err, 0) end
        local value = chunk()
        if type(value) == "function" then value = value(table.unpack(args, 1, args.n)) end
        return value
    end)
    if ok and result ~= nil and valid(result) then return result end
    fileErrors[name] = ok and ("returned " .. typeof(result) .. " instead of the module") or tostring(result)
    return nil
end
local EspKit = loadShindoFile("esp.lua", function(kit)
    return type(kit) == "table"
        and type(kit.Create) == "function"
        and type(kit.Preview) == "function"
        and type(kit.Palettes) == "table"
end, Lib)
if not EspKit then
    local plain = Color3.new(1, 1, 1)
    EspKit = {
        Missing = true,
        Palettes = {
            Mode = {},
            Health = {},
            ColorAt = function()
                return plain
            end,
        },
        Create = function(cfg)
            local state = cfg.State
            function state.DropAll() end
            function state:Destroy() end
            return state
        end,
        Preview = function(card)
            card:Notice({
                Kind = "warning",
                Title = "ESP could not be loaded",
                Desc = "Re-run the hub; the details are in Settings › Info",
                Icon = "triangle-alert",
            })
        end,
    }
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer

----- Places -----
local places = {
    mainMenu = 4616652839,
    myHome = 5451410109,
    dungeonSelect = 7524809704,
    tournament = 6602058266,
    mentorFight = 8184506020, -- the sensei fight (training 5/5), a private server
}
local function placeKind()
    local id = game.PlaceId
    if id == places.mainMenu then return "menu" end
    if id == places.myHome then return "home" end
    if id == places.dungeonSelect then return "dungeonselect" end
    if id == places.tournament then return "tournament" end
    if id == places.mentorFight then return "bossbattle" end
    if workspace:FindFirstChild("dungeons") then return "dungeon" end
    if workspace:FindFirstChild("cutscene") then return "eventboss" end
    if workspace:FindFirstChild("bossbattle") then return "bossbattle" end
    return "map"
end
local placeType = placeKind()
local placeTypeNames = {
    menu = "Main menu",
    home = "My Home",
    dungeonselect = "Dungeon select",
    tournament = "Tournament",
    dungeon = "Dungeon",
    eventboss = "Event boss",
    bossbattle = "Boss battle",
    map = "Map",
}
local function placeName()
    return placeTypeNames[placeType] or "Map"
end

local queue = (syn and syn.queue_on_teleport) or queue_on_teleport or (fluxus and fluxus.queue_on_teleport)
-- wanted: the hub should open again after the next teleport; done: queued for it in this server
local hubQueue = { wanted = false, done = false }
local hubStopFile = "QustahShindoHub.stop"
local rellStopFile = "QustahShindoRELL.stop"
local function queuePermission(path, allowed)
    if not (isfile and writefile and delfile) then return false end
    return pcall(function()
        if allowed then
            if isfile(path) then delfile(path) end
        else
            writefile(path, "1")
        end
    end)
end
local function guardQueue(path, code)
    return ("if not isfile or isfile(%q) then return end\n%s"):format(path, code)
end
-- Re-open the hub after a teleport. It is queued the moment a teleport starts (LocalPlayer.OnTeleport, as Infinite
-- Yield's keepiy does), not when asked: on some executors a queue made long before is pushed out by scripts queued
-- after it.
-- Several features ask for it (Re-execute, Auto mentor, the sniper...), each under its own name: one that is switched
-- off (hubQueue.drop) does not stop the hub from opening for the others.
hubQueue.owners = {}
local function queueHub(owner)
    hubQueue.owners[owner] = true
    if env.QustahLoaderQueued then return end -- (the loader already does, for every game)
    if not queue or not (isfile and writefile and delfile) then return end
    if queuePermission(hubStopFile, true) then hubQueue.wanted = true end
end
function hubQueue.drop(owner)
    hubQueue.owners[owner] = nil
    if next(hubQueue.owners) ~= nil then return end
    hubQueue.wanted = false
    queuePermission(hubStopFile, false)
end
function hubQueue.now()
    if hubQueue.done or not hubQueue.wanted or env.QustahLoaderQueued then return end
    local ok, result = pcall(queue, guardQueue(hubStopFile, reloadSource()))
    hubQueue.done = ok and result ~= false
end

----- Shared helpers -----
local function statz()
    return LocalPlayer:FindFirstChild("statz")
end
local function mainGui()
    return LocalPlayer.PlayerGui:FindFirstChild("Main")
end
local function character()
    return LocalPlayer.Character
end
local function rootPart()
    local c = character()
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function fire(...) -- startevent: spins, claims, teleports...
    local ev = LocalPlayer:FindFirstChild("startevent")
    if ev then ev:FireServer(...) end
end
local function combat(...) -- the character's combat remote: keys, M1
    local c = character()
    local u = c and c:FindFirstChild("combat") and c.combat:FindFirstChild("update")
    if u then u:FireServer(...) end
end
local function rellCoinOut() -- the game's "Not Enough RELL Coin." notification
    local n = LocalPlayer.PlayerGui:FindFirstChild("notifui")
    local k = n and n:FindFirstChild("keymove")
    local t = k and k:FindFirstChild("Tex")
    return t ~= nil and t.Text == "Not Enough RELL Coin."
end
local function tpTo(cf)
    local r = rootPart()
    if r and cf then r.CFrame = cf end
end
local function missionUI()
    local m = mainGui()
    return m and m:FindFirstChild("ingame") and m.ingame:FindFirstChild("Missionstory")
end
-- Mission state: the game's own "currentmission" value (ObjectValue). The mission UI stays open after a mission ends, so it is not reliable;
-- if currentmission is missing the mission UI is used as a fallback.
local function currentMission()
    local cm = LocalPlayer:FindFirstChild("currentmission")
    if cm and cm:IsA("ObjectValue") then return cm.Value, true end
    return nil, false
end
local function inMission()
    local cur, known = currentMission()
    if known then return cur ~= nil end
    local m = missionUI()
    return m ~= nil and m.Visible and m:FindFirstChild("title") and m.title.Text == "[Objective: Mission]"
end
local function missionInfo(m) -- mission text, type and target position
    local function val(n)
        local o = m and m:FindFirstChild(n)
        return o and o.Value
    end
    local t = val("target")
    local pos
    if typeof(t) == "Instance" and t:IsA("BasePart") then
        pos = t.Position
    elseif typeof(t) == "Instance" and t:IsA("Model") then
        pos = t:GetPivot().Position
    elseif typeof(t) == "Vector3" then
        pos = t
    end
    local text, objective = val("text"), val("objective")
    return type(text) == "string" and text or nil, type(objective) == "string" and objective or nil, pos
end
local function fireVC(command) -- fires workspace.VC.RemoteEvent directly (no chat message is sent)
    local vc = workspace:FindFirstChild("VC")
    local re = vc and vc:FindFirstChild("RemoteEvent")
    if re then
        re:FireServer(command)
        return true
    end
    return false
end
local function cancelMission()
    return fireVC("!cancel")
end
-- Display names: every entry in alljutsu has a REALNAME value. Lists show that name; the code name is used internally.
local Names = { code = {}, label = {} } -- code[display] = code name, label[code name] = display
local function realName(inst)
    local r = inst and inst:FindFirstChild("REALNAME")
    local v = r and r.Value
    return (type(v) == "string" and v ~= "") and v or nil
end
-- clothes have no name in the game, only a code: "access137" reads Accessories 137, "cloak236" Cloak 236
function Names.cloth(code)
    local kind, number = tostring(code):match("^(%a+)(%d+)$")
    local word = kind == "access" and "Accessories" or kind == "cloak" and "Cloak" or nil
    return word and (word .. " " .. number) or nil
end
local function labelFor(code, inst)
    if Names.label[code] then return Names.label[code] end
    local n = realName(inst) or Names.cloth(code)
    if not n then return code end -- REALNAME not there yet: show the code, cache nothing
    if Names.code[n] and Names.code[n] ~= code then n = n .. " (" .. code .. ")" end -- two entries with the same display name
    Names.label[code], Names.code[n] = n, code
    return n
end
local function toCode(x)
    if Names.code[x] then return Names.code[x] end
    local kind, number = tostring(x):match("^(%a+) (%d+)$")
    local prefix = kind == "Accessories" and "access" or kind == "Cloak" and "cloak" or nil
    return prefix and (prefix .. number) or x
end
local function toLabel(code)
    return Names.label[code] or labelFor(code)
end
local function mapList(list, fn)
    local out = {}
    for _, v in ipairs(type(list) == "table" and list or {}) do
        out[#out + 1] = fn(v)
    end
    return out
end
-- anyHealth: also count mobs whose health is 0 on the client but which are still alive on the server.
-- (We set their health to 0 locally while attacking; the Humanoid is removed once the mob really dies.)
local function validNPC(v, anyHealth)
    return v:IsA("Model")
        and v:FindFirstChild("npctype")
        and v.Name:lower():find("npc")
        and v:FindFirstChild("HumanoidRootPart")
        and v:FindFirstChild("Humanoid")
        and v:FindFirstChild("Head")
        and v.Head.Position.Y > -1000
        and (anyHealth or v.Humanoid.Health > 0)
        and not v:FindFirstChild("fullsusanoo")
end
local function npcs(anyHealth)
    local folder = workspace:FindFirstChild("npc")
    local out = {}
    if folder then
        for _, v in ipairs(folder:GetChildren()) do
            if validNPC(v, anyHealth) then out[#out + 1] = v end
        end
    end
    return out
end
local function susanooNPCs() -- is there a mob that cannot be hit (full susanoo)?
    local folder = workspace:FindFirstChild("npc")
    if not folder then return 0 end
    local n = 0
    for _, v in ipairs(folder:GetChildren()) do
        if
            v:IsA("Model")
            and v:FindFirstChild("npctype")
            and v:FindFirstChild("fullsusanoo")
            and v:FindFirstChild("Humanoid")
        then
            n += 1
        end
    end
    return n
end
local function lookAt(pos)
    local cam = workspace.CurrentCamera
    if cam and (pos - cam.CFrame.Position).Magnitude > 0.001 then cam.CFrame = CFrame.new(cam.CFrame.Position, pos) end
end

local Window, unloadThis
-- Hub loops: all of them stop on Unload, an error in one iteration does not kill the loop, and errors are reported to Settings › Info.
local hub = { Running = true, Conns = {}, Cleanup = {}, Started = os.clock() }
hub.StartStats = nil -- usage stats: only the Luarmor builds carry them (tools/bundle.py)
-- One step toward cf, at most 150 studs (true once there): the game's Char script notes every move over 200
-- studs in one go that lands near a scroll or an NPC, and acts on two of them in 20 s; a step a frame stays under
-- it (as a run, just quick)
function hub.StepTo(cf)
    local r = rootPart()
    if not (r and cf) then return false end
    local offset = cf.Position - r.Position
    if offset.Magnitude <= 150 then
        r.CFrame = cf
        return true
    end
    r.CFrame = cf.Rotation + r.Position + offset.Unit * 150
    return false
end
local function hubError(tag, err, context)
    local now, message = os.clock(), tostring(err)
    hub.ErrorRecords = hub.ErrorRecords or {}
    local key = tag .. "\0" .. (message:match("[^\r\n]+") or message)
    local record = hub.ErrorRecords[key]
    if not record then
        record = { Count = 0, LastReport = -math.huge }
        hub.ErrorRecords[key] = record
    end
    record.Count = record.Count + 1
    if now - record.LastReport < 10 then return end
    record.LastReport = now
    local detail = { Module = tag, Operation = context or "Update", RepeatCount = record.Count }
    if Window then pcall(function()
        Window:ReportError(tag, message, false, detail)
    end) end
end
local function loop(tag, interval, fn) -- interval: a number or a function returning a number
    task.spawn(function()
        while hub.Running do
            local okDelay, delay = pcall(function()
                return type(interval) == "function" and interval() or interval
            end)
            if not okDelay then hubError(tag .. " interval", delay) end
            task.wait(
                okDelay and type(delay) == "number" and delay == delay and delay >= 0 and delay < math.huge and delay
                    or 0.25
            )
            if not hub.Running then break end
            local ok, err = pcall(fn)
            if not ok then hubError(tag, err, "Loop iteration") end
        end
    end)
end
local function hubConnect(signal, fn)
    local c = signal:Connect(function(...)
        if not hub.Running then return end
        local ok, err = pcall(fn, ...)
        if not ok then hubError("Event", err) end
    end)
    hub.Conns[#hub.Conns + 1] = c
    return c
end
hubConnect(LocalPlayer.OnTeleport, function(state)
    if state == Enum.TeleportState.Started or state == Enum.TeleportState.InProgress then hubQueue.now() end
end)
local function whenVisible(object, fn)
    if not object then return fn end
    local visible = false
    local function run(...)
        if hub.Running and visible then return fn(...) end
    end
    hub.Cleanup[#hub.Cleanup + 1] = Lib.Util.watchInView(object, function(on)
        visible = on
        if on and hub.Running then
            local ok, err = pcall(fn)
            if not ok then hubError("Visible panel", err) end
        end
    end)
    return run
end
-- runs callback every interval seconds while the card is on screen
local function cardLoop(tag, card, interval, callback)
    hub.Cleanup[#hub.Cleanup + 1] = card:WhileVisible(interval, function()
        if not hub.Running then return end
        local ok, err = pcall(callback)
        if not ok then hubError(tag, err, "Visible card update") end
    end)
end
local function notify(title, content, icon, color)
    if Window then Window:Notify({ Title = title, Content = content, Icon = icon or "bell", Color = color }) end
end
-- Codes: the game's code box (Main.Customization.Codes) sends what is typed as startevent "addtwitter"; a code the
-- server takes lands in statz.twitter under its own name, which is how a working code is told from a wrong or old one
-- (one table: the main chunk is near Lua's 200 locals)
local Codes = { results = {}, file = "QustahShindo/codes.json" } -- results: code -> last result
function Codes.list()
    local st = statz()
    return st and st:FindFirstChild("twitter")
end
function Codes.isUsed(code)
    local used = Codes.list()
    return used ~= nil and used:FindFirstChild(code) ~= nil
end
-- sends one code and waits up to 4 s for it to land: "accepted", "used" (in the list already) or "invalid"; "sent"
-- when there is no list to check (a new account)
function Codes.try(code)
    if Codes.isUsed(code) then return "used" end
    fire("addtwitter", code)
    if not Codes.list() then return "sent" end
    for _ = 1, 20 do
        task.wait(0.2)
        if Codes.isUsed(code) then return "accepted" end
    end
    return "invalid"
end
-- the codes listed as active on 24 Dec 2026 (code, reward); the Codes card has an Enter button for each one not entered yet
Codes.active = {
    { "6Years0fSHINDOLIFE!", "150k RC + 300 spins" },
    { "2mLikesC0d3d!", "40k RC + 400 spins" },
    { "FACEIDFIXUPD!", "15k RC + 150 spins" },
    { "ThankYouForPatience250Patch!", "10k RC + 100 spins" },
    { "NewBugPatchandFixes250!", "10k RC + 100 spins" },
    { "NewFREEFALLings2026!", "10k RC + 100 spins" },
    { "20NewCloaksAdded!", "10k RC + 100 spins" },
    { "FixUpdateIsOutEarly!", "10k RC + 100 spins" },
    { "FixingShindoBuggyTimes!", "10k RC + 100 spins" },
    { "TickDamageBugs!", "10k RC + 100 spins" },
    { "LetsGOOOO40k!", "10k RC + 100 spins" },
    { "PatchUpdate249point5!", "10k RC + 100 spins" },
    { "FutureAndRELLSeas!", "5k RC + 50 spins" },
    { "IsTheNextinLine!", "5k RC + 50 spins" },
    { "ItsTrulyLegendary!", "5k RC + 50 spins" },
    { "OneOfaKind!", "5k RC + 50 spins" },
    { "ThisPlatformaintReady!", "5k RC + 50 spins" },
    { "TheCommunitygonnaEat!", "5k RC + 50 spins" },
    { "BoredomWillBeRescued!", "5k RC + 50 spins" },
    { "WePerfectedRELLSeas!", "5k RC + 50 spins" },
    { "forTheFuture!", "5k RC + 50 spins" },
    { "ofOurGames!", "5k RC + 50 spins" },
    { "beforeWerecord!", "5k RC + 50 spins" },
    { "RELLSeasMovie3!", "5k RC + 50 spins" },
    { "theWorkloadSeems!", "5k RC + 50 spins" },
    { "neverENDING!", "5k RC + 50 spins" },
    { "RELLGIFTsc!", "Server Creator" },
    { "RELLGIFTbag!", "Bloodline Bag" },
}
-- the codes that didn't work are remembered over sessions (file: a list of them), shown last with "Didn't work"
pcall(function()
    if not (isfile and readfile and isfile(Codes.file)) then return end
    for _, code in ipairs(HttpService:JSONDecode(readfile(Codes.file))) do
        Codes.results[code] = "invalid"
    end
end)
function Codes.save()
    if not writefile then return end
    local failed = {}
    for _, item in ipairs(Codes.active) do
        if Codes.results[item[1]] == "invalid" then failed[#failed + 1] = item[1] end
    end
    local ok, err = pcall(function()
        if makefolder and isfolder and not isfolder("QustahShindo") then makefolder("QustahShindo") end
        writefile(Codes.file, HttpService:JSONEncode(failed))
    end)
    if not ok then hubError("Codes save", err) end
end

-- invisible platform that prevents falling (kept under the feet while farming)
local Platform
local platformUsers = 0
local platformFixed -- boss safe spot: the platform stays fixed there
local SafePart -- boss safe zone (client-side floor)
local function platformOn()
    platformUsers += 1
    if Platform then return end
    Platform = Instance.new("Part")
    Platform.Anchored, Platform.Transparency, Platform.Size, Platform.CanCollide = true, 1, Vector3.new(6, 1, 6), true
    Platform.Parent = workspace
    task.spawn(function()
        local mine = Platform
        while Platform == mine do -- if it is rebuilt, the old loop exits
            local r = rootPart()
            if platformFixed then
                Platform.CFrame = platformFixed
            elseif r then
                Platform.CFrame = r.CFrame * CFrame.new(0, -3.4, 0)
            end
            RunService.RenderStepped:Wait()
        end
    end)
end
local function platformOff()
    platformUsers = math.max(platformUsers - 1, 0)
    if platformUsers == 0 and Platform then
        Platform:Destroy()
        Platform = nil
    end
end
local function hubStop() -- Unload: loops, events, platform
    hub.Running = false
    queuePermission(hubStopFile, false)
    queuePermission(rellStopFile, false)
    for _, fn in ipairs(hub.Cleanup) do
        pcall(fn)
    end
    table.clear(hub.Cleanup)
    for _, c in ipairs(hub.Conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(hub.Conns)
    platformUsers = 0
    platformFixed = nil
    if Platform then
        pcall(function()
            Platform:Destroy()
        end)
        Platform = nil
    end
    if SafePart then
        pcall(function()
            SafePart:Destroy()
        end)
        SafePart = nil
    end
end
-- Boss safe spot: 1000 studs above the mission giver's talk part (the part with the scroll).
-- The mission does not end right after the boss dies and full-susanoo bosses cannot be hit, so we wait here until the next boss.
local safeHeight = 1000
local function giverTalkPart(giver)
    local mg = giver and giver:FindFirstChild("missiongiver")
    return mg and mg:FindFirstChild("HumanoidRootPart")
end
-- Safe zone: an 85x85 client-side floor. You can move freely on it (no constant teleporting);
-- if you walk off or fall, you are put back in the middle.
local safeSize = Vector3.new(85, 2, 85)
-- Distance from the root part to the feet while standing, from the rig's size (the animated legs are unreliable):
-- R6: half the root + leg height (0.96 + 1.92 = 2.88) · R15: HipHeight + half the root.
local function rootToFeet(c, r)
    local h = c:FindFirstChildOfClass("Humanoid")
    local r15 = false
    if h then
        local ok, isR15 = pcall(function()
            return h.RigType == Enum.HumanoidRigType.R15
        end)
        r15 = ok and isR15 == true
    end
    if r15 and h.HipHeight > 0 then return h.HipHeight + r.Size.Y / 2 end
    local leg = c:FindFirstChild("Left Leg") or c:FindFirstChild("Right Leg")
    if leg and leg:IsA("BasePart") then return r.Size.Y / 2 + leg.Size.Y end
    return r.Size.Y / 2 + 2
end
local function safeStandCF(part) -- exactly on top of the floor (+0.15 margin), never inside it
    local c, r = character(), rootPart()
    local up = part.Size.Y / 2 + 0.15 + ((c and r) and rootToFeet(c, r) or 3)
    return part.CFrame * CFrame.new(0, up, 0)
end
-- The game's movement systems (wall walk / tree jump / water walk) probably detect the ground from parts in workspace.map;
-- with our part at the workspace root in the Default collision group the character sank into it.
-- So the safe floor is cloned from a real ground part of the map and parented next to it (workspace.map).
local function mapGroundTemplate()
    local r, c = rootPart(), character()
    if r then -- first, the part under your feet
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c, SafePart, Platform }
        local hit = workspace:Raycast(r.Position, Vector3.new(0, -60, 0), params)
        local p = hit and hit.Instance
        if p and p:IsA("Part") and p.Anchored and p.CanCollide and p.Parent and p.Parent ~= workspace.CurrentCamera then
            return p
        end
    end
    local map = workspace:FindFirstChild("map") -- otherwise a large, flat part from the map
    if map then
        for _, p in ipairs(map:GetChildren()) do
            if p:IsA("Part") and p.Anchored and p.CanCollide and p.Size.X >= 8 and p.Size.Z >= 8 then return p end
        end
    end
end
local function safePartAt(cf)
    if not SafePart or not SafePart.Parent then
        local tpl = mapGroundTemplate()
        local ok, clone = pcall(function()
            return tpl and tpl:Clone()
        end)
        SafePart = (ok and clone) or Instance.new("Part")
        pcall(function()
            SafePart:ClearAllChildren()
        end) -- do not copy textures, scripts etc.
        SafePart.Name = "QustahSafe"
        SafePart.Anchored, SafePart.CanCollide, SafePart.Size = true, true, safeSize
        pcall(function()
            SafePart.CanQuery, SafePart.CanTouch = true, true
        end)
        pcall(function()
            SafePart.Shape = Enum.PartType.Block
        end)
        SafePart.Transparency = 0.6
        if not (ok and clone) then
            SafePart.Material = Enum.Material.Plastic
            SafePart.Color = Color3.fromRGB(120, 125, 140)
        end
        SafePart.CFrame = cf
        local map = workspace:FindFirstChild("map")
        SafePart.Parent = (tpl and tpl.Parent and tpl.Parent ~= workspace.CurrentCamera and tpl.Parent)
            or map
            or workspace
    end
    if SafePart.CFrame ~= cf then SafePart.CFrame = cf end
    return SafePart
end
local function onSafePart(r, part) -- is the player on the floor (with some room for jumping)
    local rel = part.CFrame:PointToObjectSpace(r.Position)
    return math.abs(rel.X) <= part.Size.X / 2 + 1
        and math.abs(rel.Z) <= part.Size.Z / 2 + 1
        and rel.Y > -1
        and rel.Y < 60
end
local function goSafe(giver)
    local talk = giverTalkPart(giver)
    if not talk then return false end
    local part = safePartAt(CFrame.new(talk.Position + Vector3.new(0, safeHeight, 0)))
    platformFixed = part.CFrame * CFrame.new(0, -12, 0) -- the follow platform is parked below the floor so the two do not overlap and push you around
    local r = rootPart()
    if r and not onSafePart(r, part) then
        tpTo(safeStandCF(part))
        r.AssemblyLinearVelocity = Vector3.zero
    end
    return true
end
local function leaveSafe()
    platformFixed = nil
    if SafePart then
        SafePart:Destroy()
        SafePart = nil
    end
end
-- Anti-slide: on the safe floor, horizontal velocity is cleared while no movement key is pressed (leftover momentum from teleports etc.)
hubConnect(RunService.Heartbeat, function()
    if not SafePart then return end
    local c = character()
    local r = c and c:FindFirstChild("HumanoidRootPart")
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if not (r and h and onSafePart(r, SafePart)) then return end
    if h.MoveDirection.Magnitude < 0.05 then
        local v = r.AssemblyLinearVelocity
        if math.abs(v.X) + math.abs(v.Z) > 0.1 then r.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0) end
    end
end)

-- attack an NPC: stand above / behind it, face it, press keys + M1
local Attack = { Height = 0, Distance = 10, Mode = "Legacy (M1 + E)" } -- Height / Distance are fixed (no setting); Legacy is on by default
-- Melee / Legacy distance depends on the fighting style: short-range styles 7, others 10 studs
local shortStyles = { [""] = true, boxing = true, jeetkunedo = true, muaythai = true, mma = true }
local function meleeDistance()
    local st = LocalPlayer:FindFirstChild("statz")
    local fs = st and st:FindFirstChild("fightingstyle")
    if not fs or shortStyles[fs.Value] then return 7 end
    return 10
end
local function attackNPC(v)
    local hrp = v:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local ae = v:FindFirstChild("antiexploit") -- remove the mob's protection (as in NukeVsCity)
    if ae then ae:Destroy() end
    lookAt(hrp.Position)
    if Attack.Mode == "Legacy (M1 + E)" then -- stay close, both M1 and E
        tpTo(hrp.CFrame * CFrame.new(0, 0, meleeDistance()))
        combat("mouse1", true)
        combat("key", "e")
        combat("key", "eend")
    else
        tpTo(hrp.CFrame * CFrame.new(0, Attack.Height, Attack.Distance))
        for _ = 1, 3 do
            combat("key", "e")
            combat("key", "eend")
        end
    end
    pcall(function()
        v.Humanoid.Health = -v.Humanoid.Health
    end) -- set health to its negative (client side)
    hub.AuraTarget = v -- let the kill aura hit the farm's current target
end

----- Default settings -----
-- Where a fresh start (and a reset) begins: every setting named as profile files name it ("ui accent"), grouped by
-- tab. A saved profile or AutoLoad still wins over these.
local defaultFlags = {
    -- Interface
    ["ui accent"] = "B1B2B7",
    ["ui anon"] = false,
    ["ui bg"] = "",
    ["ui bg alpha"] = 15,
    ["ui blur"] = true,
    ["ui debug"] = false,
    ["ui dock"] = "Side",
    ["ui edge glow"] = false,
    ["ui edge gradient"] = false,
    ["ui font"] = "Ubuntu",
    ["ui glow"] = true,
    ["ui hud keys"] = false,
    ["ui hud session"] = false,
    ["ui hud stats"] = "Off",
    ["ui hud watermark"] = false,
    ["ui live"] = false,
    ["ui menu key"] = "RightShift",
    ["ui mouse"] = true,
    ["ui pagetabs"] = "Sidebar",
    ["ui sounds"] = false,
    ["ui texture"] = "Marble",
    ["ui textsize"] = "Normal",
    ["ui theme"] = "Ash",
    ["ui transparency"] = 2.5,
    -- Farm
    ["dl chi"] = false,
    ["dl m1"] = false,
    ["dl rush"] = false,
    ["dl tree"] = false,
    ["farm aura"] = false,
    ["farm boss"] = false,
    ["farm bossmode"] = "Random",
    ["farm bosspick"] = {},
    ["farm legacy"] = true,
    ["farm scroll"] = false,
    ["farm stats"] = {},
    ["mt auto"] = false,
    ["rank max"] = false,
    ["rank on"] = false,
    ["rank rc"] = false,
    ["rank stop"] = false,
    ["rank stopat"] = 500,
    ["sc hideowned"] = true,
    ["sc notify"] = false,
    ["sc notifymin"] = 5,
    ["sc mytime"] = false,
    ["sc rarity"] = "All",
    ["sc maps"] = {},
    ["sc categories"] = {},
    ["sn on"] = false,
    -- Spin
    ["is autosave"] = true,
    ["is bl on"] = false,
    ["is bl on list"] = {},
    ["is bl on slots"] = { "1", "2" },
    ["is delay"] = 0.25,
    ["is elem on"] = false,
    ["is elem on list"] = {},
    ["is elem on slots"] = { "1", "2" },
    ["is ken on"] = false,
    ["is ken on list"] = {},
    ["is ken on slots"] = { "1" },
    ["is race on"] = false,
    ["is race on list"] = {},
    ["is reset"] = 0,
    ["rell delay"] = 0.3,
    ["rell queue"] = true,
    -- Combat
    ["fov color"] = { Color = "000000", Alpha = 0.5 },
    ["fov filled"] = true,
    ["fov fillcolor"] = "000000",
    ["fov fillopacity"] = 20,
    ["fov origin"] = "Mouse",
    ["fov radius"] = 85,
    ["fov show"] = true,
    ["fov sides"] = 100,
    ["fov thick"] = 2,
    ["fov tline"] = false,
    ["sa enabled"] = { Value = false },
    ["sa hitchance"] = 100,
    ["sa infrange"] = false,
    ["sa maxdist"] = 1000,
    ["sa part"] = "Torso",
    ["sa predict"] = true,
    ["sa predstr"] = 85,
    ["sa priority"] = "Mouse",
    ["sa spread"] = 5,
    ["sa vischeck"] = false,
    -- Visuals
    ["esp chams"] = true,
    ["esp chamsby"] = "Custom",
    ["esp chamscolor"] = "000000",
    ["esp chamsfill"] = 65,
    ["esp chamsout"] = "FFFFFF",
    ["esp chamsoutalpha"] = 35,
    ["esp dist"] = true,
    ["esp enabled"] = { Value = true },
    ["esp hbar"] = true,
    ["esp hpcolors"] = "Ice",
    ["esp hpopacity"] = 100,
    ["esp hpseg"] = 5,
    ["esp hpstyle"] = "Smooth",
    ["esp hptext"] = true,
    ["esp limit"] = 30,
    ["esp maxdist"] = 2500,
    ["esp mbar"] = true,
    ["esp mdopacity"] = 100,
    ["esp mdstyle"] = "Stripes",
    ["esp modecolors"] = "Aurora",
    ["esp mseg"] = 1,
    ["esp mtext"] = false,
    ["esp name"] = true,
    ["esp pins"] = {},
    ["esp sleep"] = false,
    ["esp throttle"] = false,
    ["esp tsize"] = 14,
    ["esp user"] = true,
    ["fx lightningfix"] = true,
    ["fx satorifix"] = true,
    ["fx susanoofix"] = true,
    -- Player
    ["cc rb"] = false,
    ["cc rb interval"] = 1,
    ["cc rb parts"] = "Both",
    ["mv dash"] = false,
    ["mv dashspeed"] = 125,
    ["mv fov"] = 70,
    ["mv puppet"] = false,
    ["mv puppetcount"] = 5,
    ["mv puppetspeed"] = 200,
    ["mv run"] = false,
    ["p antiafk"] = true,
    ["p clicktp"] = false,
    ["p noclip"] = false,
    ["sh antilag"] = false,
    ["sh bounty"] = false,
    ["sh immortal"] = false,
    ["sh nocombat"] = false,
    ["sh rank"] = "Real",
    ["sh scroll"] = false,
    ["sh scrollspawn"] = true,
    ["sh unbreak"] = false,
    -- Server
    ["misc queue"] = false,
    ["s action"] = "Notify",
    ["s autorejoin"] = false,
    ["s group"] = "",
    ["s rank"] = 1,
    ["s staff"] = false,
}

----- Window -----
Window = Lib:CreateWindow({
    Title = "Qustāh",
    Version = "", -- no version badge next to the title
    Folder = "QustahShindo",
    Tags = { "SHINDO" },
    ToggleKey = Enum.KeyCode.RightShift,
    Size = Vector2.new(850, 500),
    -- the Minigames / Target Assist look: tabs down the side, each tab's pages under it while it is open
    DockSide = "Side",
    PageTabs = "Sidebar",
    -- the dock (Settings › Dock: Right / Bottom) shows the tabs' icons; the sidebar only their names
    SidebarIcons = false,
    -- no Dashboard / Settings names in the title row (the dock has both): their pages sit in the middle like every tab's
    HeaderTabs = false,
    ProfileDot = false, -- (the sidebar profile card: just the avatar, no dot)
    Blur = true,
    BlurSize = 20,
    Texture = "Marble",
    EdgeGradient = false,
    BackgroundTransparency = 0.025,
    Defaults = defaultFlags,
    ResetButtons = false, -- no reset icons (an element can ask for one with Reset = true)
    OnClose = function()
        if unloadThis then unloadThis() end
    end,
})
-- a raw file that did not load (see "Shindo files"): reported once, here and after each later download
local function reportFileErrors()
    for name, err in pairs(fileErrors) do
        hubError("File " .. name, err, "Download")
        notify("Qustāh Shindo", name .. " could not be loaded; the hub runs without it", "triangle-alert", "warning")
    end
    table.clear(fileErrors)
end
reportFileErrors()

do
    local dashboard = Window:DashboardTab({
        Title = "Home",
        Icon = "home-2",
        Modules = false,
        Info = {
            {
                "Rank",
                tostring(
                    statz()
                            and statz():FindFirstChild("prestige")
                            and statz().prestige:FindFirstChild("rank")
                            and statz().prestige.rank.Value
                        or "-"
                ),
            },
        },
    })
    local dashboardPage = dashboard.Pages and dashboard.Pages[1] or dashboard
    -- Codes: Active = the active codes u haven't entered yet, each with an Enter button; Entered = every code u
    -- entered (statz.twitter). A code that goes through moves from the first list to the second.
    local codesCard = dashboardPage:Card({ Title = "Codes", Icon = "gift", Side = "Right" })
    local codesHead = codesCard:HeaderText({ Text = "", Color = "muted" })
    local codeTabs = codesCard:Tabs({ "Active", "Entered" })
    local entering = {}
    local shownCodes
    local refreshCodes, activeList
    -- enters one code of the list and notes the result; nil when it is being entered already
    local function enter(item)
        local code = item.Code
        if entering[code] then return nil end
        entering[code] = true
        activeList:SetDesc(item.Title, "Entering...")
        local ok, result = pcall(Codes.try, code)
        entering[code] = nil
        if not ok then
            hubError("Codes", result)
            result = nil
        else
            Codes.results[code] = result
            Codes.save()
        end
        shownCodes = nil
        pcall(refreshCodes)
        return result
    end
    activeList = codeTabs.Active:ItemList({
        Icon = false,
        Search = false,
        Button = "Enter",
        Rows = 4,
        Empty = "All active codes entered",
        Items = {},
        Callback = function(item)
            task.spawn(function()
                local result = enter(item)
                if result == "accepted" then
                    notify("Codes", item.Code .. " accepted: " .. item.Reward, "gift", "success")
                elseif result == "invalid" then
                    notify("Codes", item.Code .. " didn't work (expired?)", "gift", "warning")
                elseif result == "sent" then
                    notify("Codes", "Entered " .. item.Code, "gift")
                end
            end)
        end,
    })
    -- Enter all: one after the other, a second apart; pressed again it stops. The ones that already didn't work are
    -- left out, unless there is nothing else.
    local all = { running = false }
    all.button = codeTabs.Active:Button({
        Title = "Enter all",
        Style = "Primary",
        Done = false,
        Callback = function()
            if all.running then
                all.running = false
                return
            end
            local todo, failed = {}, {}
            for _, item in ipairs(Codes.active) do
                if not Codes.isUsed(item[1]) then
                    local list = Codes.results[item[1]] == "invalid" and failed or todo
                    list[#list + 1] = { Title = item[1], Code = item[1], Reward = item[2] }
                end
            end
            if #todo == 0 then todo = failed end
            if #todo == 0 then return notify("Codes", "All active codes entered", "gift") end
            all.running = true
            task.spawn(function()
                local worked, didnt, sent = 0, 0, 0
                for i, item in ipairs(todo) do
                    if not (hub.Running and all.running) then break end
                    all.button:SetTitle(("Stop (%d/%d)"):format(i, #todo))
                    local result = enter(item)
                    if result == "accepted" then
                        worked = worked + 1
                    elseif result == "invalid" then
                        didnt = didnt + 1
                    elseif result == "sent" then
                        sent = sent + 1
                    end
                    if i < #todo and all.running then task.wait(1) end
                end
                all.running = false
                if not hub.Running then return end
                all.button:SetTitle("Enter all")
                notify(
                    "Codes",
                    sent > 0 and (sent .. " sent") or ("%d worked, %d didn't"):format(worked, didnt),
                    "gift",
                    (worked > 0 or sent > 0) and "success" or "warning"
                )
            end)
        end,
    })
    local enteredTable =
        codeTabs.Entered:Table({ Height = 150, Search = true, Columns = { "Entered codes" }, Items = {} })
    function refreshCodes()
        local used = Codes.list()
        local names = {}
        for _, c in ipairs(used and used:GetChildren() or {}) do
            names[#names + 1] = c.Name
        end
        table.sort(names, function(a, b)
            return a:lower() < b:lower()
        end)
        local left, failed = {}, {} -- (the ones that didn't work go last)
        for _, item in ipairs(Codes.active) do
            if not (used and used:FindFirstChild(item[1])) then
                local didnt = Codes.results[item[1]] == "invalid"
                local list = didnt and failed or left
                list[#list + 1] = {
                    Title = item[1],
                    Desc = didnt and "Didn't work" or item[2],
                    Code = item[1],
                    Reward = item[2],
                }
            end
        end
        for _, row in ipairs(failed) do
            left[#left + 1] = row
        end
        local leftKey = {}
        for i, row in ipairs(left) do
            leftKey[i] = row.Title .. "=" .. row.Desc
        end
        local key = table.concat(names, "\0") .. "\1" .. table.concat(leftKey, "\0")
        if key == shownCodes then return end
        shownCodes = key
        local rows = {}
        for i, name in ipairs(names) do
            rows[i] = { name }
        end
        enteredTable:SetItems(rows)
        activeList:SetItems(left)
        codesHead:Set(used and (#left > 0 and (#left .. " left") or (#names .. " used")) or "")
    end
    pcall(refreshCodes) -- (filled right away; then every 2 s while it is on screen)
    cardLoop("Codes", codesCard, 2, refreshCodes)
end

-- A card's live state on the right of its title row, its title dot green while it runs (yellow while it waits), and
-- with meta ({ Tab }) the same state on the Dashboard's Modules list. read() returns the text and "success"
-- (running), "warning" (on, waiting) or nil (off, the title row then stays empty unless it has something to say);
-- it is asked twice a second and only changes redraw. meta.Show = function(text): shown there instead of in the title
-- row (a card with tabs up there has no room for a sentence).
local function liveStatus(card, name, read, meta)
    local head = card:HeaderText({ Text = "", Color = "muted" })
    local shown
    loop(name .. " status", 0.5, function()
        local text, role = read()
        text = tostring(text or "")
        if shown == text .. "|" .. tostring(role) then return end
        shown = text .. "|" .. tostring(role)
        if meta and meta.Show then meta.Show(role and text or nil) else head:Set(text) end
        head:SetColor(role or "muted")
        card:SetDot(role)
        if meta then Window:SetModule(name, role and "On" or "Off", role and text or nil, meta) end
    end)
end

local Tabs = {
    Farm = Window:Tab({ Title = "Farm", Icon = "sack" }),
    Spin = placeType == "menu" and Window:Tab({ Title = "Spin", Icon = "cards-playing" }) or nil, -- spins only work in the main menu
    Combat = Window:Tab({ Title = "Combat", Icon = "fist", Compact = true }),
    Visuals = Window:Tab({ Title = "Visuals", Icon = "eye-solid" }),
    Player = Window:Tab({ Title = "Player", Icon = "account" }),
    Loadout = Window:Tab({ Title = "Loadout", Icon = "backpack" }),
    Server = Window:Tab({ Title = "Server", Icon = "globe-earth", Compact = true }),
}
-- In the main menu only Spin, Loadout (Changer and Movesets) and Server are of use: the other tabs stay built (their
-- settings load as usual) but out of the dock
if placeType == "menu" then
    for _, name in ipairs({ "Farm", "Combat", "Visuals", "Player" }) do
        Tabs[name]:SetHidden(true)
    end
end
-- Combat tab: two pages, Aim (silent aim, checks, FOV) and Defense (block, immortal, auto reset, skill speed). Cards
-- built in one part of the file and filled from another are kept here too (one local: the file is near Lua's limit).
local pages = {
    Aim = Tabs.Combat:Page("Aim", { Compact = true }),
    Defense = Tabs.Combat:Page("Defense", { Compact = true }),
    Styles = Tabs.Combat:Page("Styles", { Compact = true }),
    Servers = Tabs.Server:Page("Hop", { Compact = true }),
}
local playerPage = Tabs.Player:Page("Main", { Compact = true })
local movementPage = Tabs.Player:Page("Movement", { Compact = true })
local teleportsPage = Tabs.Server:Page("Teleport")
local colorsPage = Tabs.Player:Page("Appearance") -- character colours, rainbow and outfit

if placeType == "tournament" then
    Window:Notify({
        Title = "Tournament",
        Content = "You are in tournament mode. Exploiting here can easily get you banned.",
        Icon = "triangle-alert",
        Color = "warning",
    })
end

----- Universal: Silent Aim · ESP · Player · Server -----
do
    ----- Services -----
    local function service(name)
        local s = game:GetService(name)
        return (cloneref and cloneref(s)) or s
    end
    local Players = service("Players")
    local RunService = service("RunService")
    local UserInputService = service("UserInputService")
    local Workspace = service("Workspace")
    local TeleportService = service("TeleportService")
    local HttpService = service("HttpService")
    local VirtualUser = service("VirtualUser")

    local LocalPlayer = Players.LocalPlayer
    local Camera = Workspace.CurrentCamera
    local FindFirstChild = game.FindFirstChild -- a plain call so no namecall happens inside the hook

    local env = (getgenv and getgenv()) or _G

    local newcclosure = newcclosure or function(f)
        return f
    end
    local vec2, vec3, rgb = Vector2.new, Vector3.new, Color3.new
    local black, white = rgb(0, 0, 0), rgb(1, 1, 1)

    ----- Settings -----
    local settings = {
        -- silent aim
        SA_Enabled = false,
        SA_HitChance = 100,
        SA_Part = "Head",
        SA_Priority = "Mouse",
        SA_InfRange = false, -- Parvus-style ScreenPointToRay (see the hook)
        SA_VisCheck = false,
        SA_MaxDist = 1000,
        SA_Predict = false,
        SA_PredStrength = 100,
        SA_TeamCheck = true, -- Target checks: All Checks
        SA_SkipIFrames = true, -- Target checks: iFrames
        SA_SkipCounters = true, -- Target checks: Counters
        SA_Spread = 0,
        SA_MouseHook = false,
        SA_TPMark = false,
        SA_TPMarkAnywhere = false,
        -- fov
        FOV_Show = true,
        FOV_Radius = 120,
        FOV_Sides = 64,
        FOV_Thick = 1,
        FOV_Color = rgb(1, 1, 1),
        FOV_Alpha = 0,
        FOV_Filled = false,
        FOV_FillColor = Color3.new(1, 1, 1),
        FOV_FillOpacity = 0.25,
        FOV_Origin = "Mouse",
        FOV_TargetLine = false,
        -- esp
        ESP_Enabled = true,
        ESP_MaxDist = 2500,
        PlayerLimit = 30,
        Pins = {},
        HealthBar = true,
        ModeBar = true,
        HealthPreset = "Ice",
        ModePreset = "Aurora",
        HealthBarStyle = "Smooth",
        ModeBarStyle = "Stripes",
        HealthBarOpacity = 1,
        ModeBarOpacity = 1,
        Name = true,
        User = true,
        HealthText = true,
        Distance = true,
        TextSize = 14,
        DodgeKinds = { Dodges = true, Counters = true },
        DodgeActiveText = true,
        HealthSegments = 5,
        ModeText = false,
        ModeSegments = 1,
        Chams = true,
        ChamsFill = 0.65,
        ChamsOutlineAlpha = 0.35,
        ChamsBy = "Custom",
        ChamsColor = rgb(0, 0, 0),
        ChamsOutline = rgb(1, 1, 1),
        DistanceThrottle = false,
        OffscreenSleep = false,
        ColTarget = rgb(0.75, 0.45, 1),
        -- world
        -- player
        NoClip = false,
        AntiAfk = true,
        ClickTP = false,
        ClickTPDistance = 500,
        HopMode = "Random",
        -- server
        StaffAlert = false,
        StaffGroup = 0,
        StaffRank = 1,
        StaffAction = "Notify",
        AutoRejoin = false,
    }
    local function set(key)
        return function(v)
            settings[key] = v
        end
    end
    ----- Render: Drawing -----
    -- Only the on-screen FOV and target line use Drawing; ESP uses BillboardGui.
    local Render = { Available = type(Drawing) == "table" and type(Drawing.new) == "function" }
    Render.Unsupported = {}
    function Render.new(kind)
        if Render.Unsupported[kind] then return nil end
        local ok, object = pcall(Drawing.new, kind)
        if not ok or not object then -- a shape this executor lacks is skipped, not reported
            Render.Unsupported[kind] = true
            return nil
        end
        return object
    end
    function Render.remove(o)
        pcall(function()
            o:Remove()
        end)
    end

    ----- Helpers -----
    local function getCharacter(plr)
        local char = plr and plr.Character
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid")
        local root = char:FindFirstChild("HumanoidRootPart")
        if not (hum and root) then return end
        return char, hum, root
    end
    ----- Health -----
    -- Measured in game: for your own character Humanoid.Health changes first (and alone reaches 0 when you die); for
    -- other players the server's "fakehealth" value changes first, sometimes a frame earlier, and alone reaches 0 when
    -- they die. So your health is read from the Humanoid and everyone else's from fakehealth (the Humanoid while it is
    -- missing, e.g. just after a respawn). The maximum is Humanoid.MaxHealth; when the game leaves it below the current
    -- health, the health itself is used so the bar never shows more than full.
    local function healthValue(hum)
        local char = hum.Parent
        if char and char ~= LocalPlayer.Character then
            local fake = FindFirstChild(char, "fakehealth")
            local value = fake and fake:IsA("ValueBase") and tonumber(fake.Value)
            if value then return value end
        end
        return tonumber(hum.Health) or 0
    end
    local function healthMax(hum, health)
        return math.max(tonumber(hum.MaxHealth) or 1, health or 0, 1)
    end
    local function isAlive(hum)
        return hum and healthValue(hum) > 0
    end
    -- Bar colour presets (picked on the ESP preview): three stops each, from empty through the middle to full. A preset's colour
    -- at p (0..1) is read along its stops; the bars show the stops as a gradient (the ESP module).
    local modePresets, healthPresets = EspKit.Palettes.Mode, EspKit.Palettes.Health
    local presetAt = EspKit.Palettes.ColorAt
    local function modeColorFor(mode)
        return presetAt(modePresets[settings.ModePreset] or modePresets.Ocean, mode)
    end
    local function toScreen(pos)
        local v, on = Camera:WorldToViewportPoint(pos)
        return vec2(v.X, v.Y), on, v.Z
    end
    -- health bar colour by the chosen preset (picked on the ESP preview); "Classic" goes red → yellow → green
    local function healthColor(p)
        return presetAt(healthPresets[settings.HealthPreset] or healthPresets.Classic, p)
    end

    -- visibility: up to 10 raycasts per player per second (cached)
    local VisParams = RaycastParams.new()
    VisParams.FilterType = Enum.RaycastFilterType.Exclude
    VisParams.IgnoreWater = true
    local VisCache = {}
    local function isVisible(plr, char, part)
        local now = os.clock()
        local c = VisCache[plr]
        if c and c.char == char and c.part == part and c.camera == Camera and now - c.t < 0.1 then return c.v end
        VisParams.FilterDescendantsInstances = { LocalPlayer.Character, Camera }
        local origin = Camera.CFrame.Position
        local hit = Workspace:Raycast(origin, part.Position - origin, VisParams)
        local visible = (hit == nil) or hit.Instance:IsDescendantOf(char)
        VisCache[plr] = { t = now, v = visible, char = char, part = part, camera = Camera }
        return visible
    end

    ----- Silent Aim: target selection -----
    local Silent = { Target = nil, Hooked = false }
    local CanHook = typeof(hookmetamethod) == "function"
        and typeof(getnamecallmethod) == "function"
        and typeof(checkcaller) == "function"
    local RandomPick = {}

    local function pickPart(plr, char, mousePos)
        local mode = settings.SA_Part
        if mode == "Head" then return char:FindFirstChild("Head") end
        if mode == "Torso" then
            return char:FindFirstChild("UpperTorso")
                or char:FindFirstChild("Torso")
                or char:FindFirstChild("HumanoidRootPart")
        end
        local parts = {}
        for _, name in ipairs({ "Head", "UpperTorso", "Torso", "HumanoidRootPart", "LowerTorso" }) do
            local p = char:FindFirstChild(name)
            if p then parts[#parts + 1] = p end
        end
        if #parts == 0 then return end
        if mode == "Random" then
            local r = RandomPick[plr]
            if not r or os.clock() - r.t > 1 or not r.part.Parent then
                r = { t = os.clock(), part = parts[math.random(1, #parts)] }
                RandomPick[plr] = r
            end
            return r.part
        end
        local best, bestD = nil, math.huge -- "Closest": the part closest to the cursor
        for _, p in ipairs(parts) do
            local sp, on = toScreen(p.Position)
            if on then
                local d = (sp - mousePos).Magnitude
                if d < bestD then
                    best, bestD = p, d
                end
            end
        end
        return best
    end

    local function fovOrigin()
        if settings.FOV_Origin == "Center" then return Camera.ViewportSize / 2 end
        return UserInputService:GetMouseLocation()
    end

    ----- Silent Aim: who the game lets you hit (squad, dead, duel, rogue, friendly fire, party war, owner, zombify) -----
    local function valueOf(parent, name)
        local o = parent and parent:FindFirstChild(name)
        if o and o:IsA("ValueBase") then return o.Value end
    end
    local function relations(plr)
        local statz = plr:FindFirstChild("statz")
        local duel = statz and statz:FindFirstChild("duel")
        local char = plr.Character
        local party = valueOf(plr, "currentparty")
        local partyObject = typeof(party) == "Instance" and party or nil
        local owner = char and char:FindFirstChild("owner")
        return {
            player = plr,
            character = char,
            party = party,
            duel = duel and duel:IsA("ValueBase") and duel.Value or nil,
            duel2 = valueOf(duel, "duel2"),
            inDuel = valueOf(duel, "induel") == true,
            rogue = valueOf(statz, "rogue"),
            hasOwner = owner ~= nil and owner:IsA("ValueBase"),
            owner = owner and owner:IsA("ValueBase") and owner.Value or nil,
            zombify = char ~= nil and char:FindFirstChild("zombify") ~= nil,
            friendlyFire = valueOf(partyObject, "friendlyfire") == true,
            partyWar = partyObject ~= nil and partyObject:FindFirstChild("partywar") ~= nil,
        }
    end
    local function duelWith(r, char)
        return r.inDuel and (r.duel == char or r.duel2 == char)
    end
    -- true when the game would not let `own` hit `r`
    local function protectedFrom(r, own)
        if r.zombify or own.zombify then return false end
        local mutual = duelWith(r, own.character) and duelWith(own, r.character)
        local blocked
        if own.party ~= nil and r.party == own.party then
            blocked = not r.friendlyFire
                or (own.hasOwner and r.hasOwner and own.owner == r.owner)
                or (r.hasOwner and r.owner == own.character)
        else
            local team, myTeam = r.player.Team, own.player.Team
            blocked = not r.player.Neutral
                and not own.player.Neutral
                and team ~= nil
                and myTeam ~= nil
                and team.Name == myTeam.Name
                and not mutual
        end
        if own.party ~= nil and r.party ~= nil and own.party ~= r.party and own.partyWar and r.partyWar then
            blocked = false
        end
        if not workspace:FindFirstChild("arena") and (own.rogue or r.rogue) then blocked = false end
        if own.inDuel or r.inDuel then return not mutual end -- a duel with somebody else always wins
        return blocked
    end

    -- Target checks: iFrames and Counters skip ppl while the game has one of these marks in their character (the
    -- same marks the ESP's dodge counter lights up on; checked in game with QustahMarkerSpy)
    local saMarks = { -- (one table: the main chunk is at Luau's 200-locals limit)
        iFrame = { invincible = true, intangible = true, intangiblebunny = true, intangiblezetsu = true },
        counter = { saradacounter = true, clicktp3 = true, saberudodge = true, azimdodge = true, jashinreflect = true },
        notCounter = { damagecounter = true, nostuncancounter = true, shurikenpushnocounter = true },
    }
    function saMarks.inEscape(char)
        local iframes, counters = settings.SA_SkipIFrames, settings.SA_SkipCounters
        if not (iframes or counters) then return false end
        for _, child in ipairs(char:GetChildren()) do
            local name = child.Name
            if iframes and saMarks.iFrame[name] then return true end
            if counters and (saMarks.counter[name] or (name:sub(-7) == "counter" and not saMarks.notCounter[name])) then return true end
        end
        return false
    end

    local function findTarget()
        local origin = fovOrigin()
        local best, bestScore = nil, math.huge
        local own = settings.SA_TeamCheck and relations(LocalPlayer)
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local char, hum, root = getCharacter(plr)
                if
                    char
                    and isAlive(hum)
                    and not char:FindFirstChild("stayonground")
                    and not (own and protectedFrom(relations(plr), own))
                then
                    local dist = (root.Position - Camera.CFrame.Position).Magnitude
                    if dist <= settings.SA_MaxDist then
                        local part = pickPart(plr, char, origin)
                        if part then
                            local sp, on = toScreen(part.Position)
                            local fovDist = (sp - origin).Magnitude
                            if
                                on
                                and fovDist <= settings.FOV_Radius
                                and (not settings.SA_VisCheck or isVisible(plr, char, part))
                                and not saMarks.inEscape(char)
                            then
                                local score = fovDist
                                if settings.SA_Priority == "Distance" then
                                    score = dist
                                elseif settings.SA_Priority == "Health" then
                                    score = healthValue(hum)
                                end
                                if score < bestScore then
                                    local pos = part.Position
                                    if settings.SA_Predict and settings.SA_PredStrength > 0 then -- 100% = a 1000 studs/s projectile
                                        pos = pos
                                            + part.AssemblyLinearVelocity
                                                * (dist / 1000)
                                                * (settings.SA_PredStrength / 100)
                                    end
                                    best, bestScore = { Player = plr, Part = part, Position = pos }, score
                                end
                            end
                        end
                    end
                end
            end
        end
        return best
    end

    -- Hit chance and spread are rolled once per shot window (0.1 s), and again on every new click.
    -- (math.random, not Random:NextNumber(), and no other method call either: this runs inside the __namecall hook, and a
    -- method call there changes the name of the game's own call, which is passed on when hit chance lets a shot miss)
    local Roll = { t = -math.huge, passed = true, x = 0, y = 0, z = 0 }
    local function roll()
        local chance = settings.SA_HitChance
        if chance <= 0 then return false end
        local now = os.clock()
        if now - Roll.t > 0.1 then
            Roll.t = now
            Roll.passed = chance >= 100 or math.random() * 100 < chance
            Roll.x, Roll.y, Roll.z = math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1
        end
        return Roll.passed
    end
    -- the point to hit: the target's (predicted) position plus this shot's spread inside the part
    local function aimPoint(target)
        local part, pos = target.Part, target.Position
        local spread = settings.SA_Spread or 0
        if spread > 0 and part and part.Parent then
            local half = part.Size * 0.5 * (spread / 100)
            pos = pos + part.CFrame.Rotation * Vector3.new(Roll.x * half.X, Roll.y * half.Y, Roll.z * half.Z)
        end
        return pos
    end

    local function installNamecallHook()
        if Silent.Hooked or not CanHook then return Silent.Hooked end
        local state = env.QustahShindoNamecallV1
        if not state then
            state = {}
            local wrapper = newcclosure(function(self, ...)
                local handler = state.handler
                if handler then
                    local ray = handler(self)
                    if ray then return ray end
                end
                return state.previous(self, ...)
            end)
            local ok, previous = pcall(hookmetamethod, game, "__namecall", wrapper)
            if not ok or type(previous) ~= "function" then
                hubError("Silent Aim __namecall", previous or "Hook did not return the original function")
                return false
            end
            state.previous = previous
            env.QustahShindoNamecallV1 = state
        end
        local function redirect(self)
            local target = Silent.Target
            if not (hub.Running and settings.SA_Enabled and target and Camera and self == Camera) or checkcaller() then
                return
            end
            local method = getnamecallmethod()
            if (method ~= "ScreenPointToRay" and method ~= "ViewportPointToRay") or not roll() then return end
            local position = aimPoint(target)
            local direction = position - Camera.CFrame.Position
            if direction.Magnitude <= 0.001 then return end
            if settings.SA_InfRange then return Ray.new(position, direction) end
            return Ray.new(Camera.CFrame.Position, direction.Unit)
        end
        state.handler = redirect
        Silent.Hooked = true
        hub.Cleanup[#hub.Cleanup + 1] = function()
            if state.handler == redirect then state.handler = nil end
            Silent.Hooked = false
        end
        return true
    end

    -- Mouse Hit Hook: for skills that read Mouse.Hit / Mouse.Target instead of a ray. Installed only when switched on,
    -- because every property read in the game then passes through __index.
    local function installMouseHook()
        if not (CanHook and settings.SA_Enabled and settings.SA_MouseHook) then return false end
        local state = env.QustahShindoIndexV1
        if not state then
            local okMouse, mouse = pcall(function()
                return LocalPlayer:GetMouse()
            end)
            if not okMouse or not mouse then return false end
            state = { mouse = mouse }
            local wrapper = newcclosure(function(self, key)
                if
                    (key == "Hit" or key == "Target")
                    and self == state.mouse
                    and state.handler
                    and not checkcaller()
                then
                    local ok, value = pcall(state.handler, key)
                    if ok and value ~= nil then return value end
                end
                return state.previous(self, key)
            end)
            local ok, previous = pcall(hookmetamethod, game, "__index", wrapper)
            if not ok or type(previous) ~= "function" then
                hubError("Mouse Hit Hook", previous or "Hook did not return the original function")
                return false
            end
            state.previous = previous
            env.QustahShindoIndexV1 = state
        end
        if state.handler and state.owner == hub then return true end
        local function handler(key)
            local target = Silent.Target
            if
                not (hub.Running and settings.SA_Enabled and settings.SA_MouseHook and target and Camera) or not roll()
            then
                return nil
            end
            if key == "Target" then return target.Part end
            local pos = aimPoint(target)
            local look = pos - Camera.CFrame.Position
            if look.Magnitude > 0.0001 then return CFrame.lookAt(pos, pos + look) end
            return CFrame.new(pos)
        end
        state.handler, state.owner = handler, hub
        hub.Cleanup[#hub.Cleanup + 1] = function()
            if state.handler == handler then
                state.handler, state.owner = nil, nil
            end
        end
        return true
    end

    -- TP Mark: a left click fires the closest TP mark (projectileparent.weewoo) inside the FOV and in click range; with
    -- Outside FOV on, the one closest to u in click range, wherever it is.
    local function clickTPMark()
        local _, hum, root = getCharacter(LocalPlayer)
        local container = workspace:FindFirstChild("projectileparent")
        if not (root and hum and hum.Health > 0 and container and Camera) then return end
        local origin = fovOrigin()
        local anywhere = settings.SA_TPMarkAnywhere
        local best, limit = nil, anywhere and math.huge or settings.FOV_Radius
        for _, object in ipairs(container:GetChildren()) do
            local click = object.Name == "weewoo" and object:FindFirstChild("clickpart")
            click = click and click:FindFirstChild("CLICKPART")
            local detector = click and click:FindFirstChildOfClass("ClickDetector")
            local away = detector and click:IsA("BasePart") and (click.Position - root.Position).Magnitude
            if away and away <= detector.MaxActivationDistance then
                if anywhere then
                    if away < limit then
                        best, limit = detector, away
                    end
                else
                    local sp, on = toScreen(click.Position)
                    local d = (sp - origin).Magnitude
                    if on and d < limit then
                        best, limit = detector, d
                    end
                end
            end
        end
        if best and fireclickdetector then pcall(fireclickdetector, best) end
    end

    hubConnect(UserInputService.InputBegan, function(input, processed)
        if not hub.Running then return end
        if
            input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
        then
            Roll.t = -math.huge -- a new click is a new shot: roll again
        end
        if processed or not settings.SA_TPMark or UserInputService:GetFocusedTextBox() then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 then clickTPMark() end
    end)

    ----- FOV drawings -----
    -- Drawing objects of the FOV circle and the target line (Combat): created on first use, hidden when a frame does
    -- not use them. drawings.Frame counts the frames. (The overhead ESP is in its own file, see EspKit below.)
    local drawings = { Frame = 0 }

    local function use(e, key, kind) -- objects are created on first use
        local o = e.Obj[key]
        if not o then
            o = Render.new(kind)
            if not o then return nil end
            e.Obj[key] = o
        end
        e.Stamp[key] = drawings.Frame
        e.Vis[key] = true
        return o
    end
    -- Hides FOV / target-line drawings not used this frame; track visibility for executors without readable properties.
    local function hideUnused(e, all)
        for key, o in pairs(e.Obj) do
            if e.Vis[key] and (all or e.Stamp[key] ~= drawings.Frame) then
                local ok = pcall(function()
                    o.Visible = false
                end)
                e.Vis[key] = false
                if not ok then
                    Render.remove(o)
                    e.Obj[key], e.Stamp[key] = nil, nil
                end
            end
        end
    end
    -- a player who left: drop their Silent Aim caches (visibility ray, random part)
    local function forgetPlayer(plr)
        VisCache[plr] = nil
        RandomPick[plr] = nil
    end

    ----- ESP -----
    -- The state table the ESP module fills (panels, selection); the game reads below are handed to it.
    local esp = {}
    function esp.ModeInfo(char)
        local combat = FindFirstChild(char, "combat")
        local mode = combat and FindFirstChild(combat, "mode")
        if not (mode and mode:IsA("ValueBase")) then return nil end
        local value = tonumber(mode.Value)
        if not value then return nil end
        local capacity
        local okMax, maxValue = pcall(function()
            return mode.MaxValue
        end)
        if okMax and tonumber(maxValue) and maxValue > 0 then capacity = maxValue end
        if not capacity then
            local okAttr, attr = pcall(function()
                return mode:GetAttribute("MaxValue") or mode:GetAttribute("Max")
            end)
            if not okAttr then attr = nil end
            if type(attr) == "number" and attr > 0 and attr ~= math.huge then capacity = attr end
        end
        return value, capacity
    end
    -- Dodge: every escape a player has on his keys (statz.keys: the slot's value is the skill's alljutsu name, its
    -- "cooldown" child counts down). The kinds shown are picked in Overhead › Text. Shown: an escape that is ready
    -- (green, no number), else the one that comes back first (red seconds), each with its own icon from alljutsu.
    -- Names, cooldowns and icons from the QustahSkillDump (alljutsu "img" decals); bosses' and NPCs' copies left out.
    esp.Escapes = {
        -- dodges
        taijutsudodge = { kind = "Dodges", icon = "rbxassetid://11600642540" }, -- Taijutsu Body Dodge, 25 s
        autododge = { kind = "Dodges", icon = "rbxassetid://5999107233" }, -- Copy Style: Reflex Enhance, 25 s
        crowillusion = { kind = "Dodges", icon = "rbxassetid://5287941346" }, -- Copy Style: Hawk Illusion (Itachi), 24 s
        -- substitutions
        logsub = { kind = "Substitutions", icon = "rbxassetid://7337194521" }, -- Body Replacement, 40 s
        -- counters (they answer a hit)
        blazedodge = { kind = "Counters", icon = "rbxassetid://6124484467" }, -- Copy Style: Blaze Illusion, 20 s
        intangible = { kind = "Counters", icon = "rbxassetid://5898348883" }, -- Reality Style: Warp (bloodline), 25 s
        flickercounter = { kind = "Counters", icon = "rbxassetid://5288536037" }, -- Copy Style: Counter, 20 s
        azim1 = { kind = "Counters", icon = "rbxassetid://6234665793" }, -- Time Style: Reflex Stun, 24 s
        saberu3 = { kind = "Counters", icon = "rbxassetid://6280920130" }, -- Light Style: Dimensional Counter, 24 s
        sengoku3 = { kind = "Counters", icon = "rbxassetid://6168797013" }, -- Kami Style: Ultra Counter, 20 s
        sengoku3inferno = { kind = "Counters", icon = "rbxassetid://8612408877" },
        shinren3 = { kind = "Counters", icon = "rbxassetid://7548434312" }, -- Rengoku Style: Tailed Spirit Counter, 25 s
        shinren3ramen = { kind = "Counters", icon = "rbxassetid://10087449780" },
        shinren3yang = { kind = "Counters", icon = "rbxassetid://7555380903" },
        sarachi3 = { kind = "Counters", icon = "rbxassetid://7449317656" }, -- Copy Style: Shuriken Counter, 25 s
        sarachig3 = { kind = "Counters", icon = "rbxassetid://7455884990" },
        borugai3 = { kind = "Counters", icon = "rbxassetid://12603844029" }, -- Maki Style: Massive Counter Rasen, 25 s
        borugai3skin = { kind = "Counters", icon = "rbxassetid://12621021400" },
        dokuten3 = { kind = "Counters", icon = "rbxassetid://8045840849" }, -- Tengoku Style: 128 Palm Counter, 25 s
        scor3 = { kind = "Counters", icon = "rbxassetid://8063950118" }, -- Scorpion Style: 128 Palm Counter, 25 s
        godinsectc = { kind = "Counters", icon = "rbxassetid://9557770902" }, -- Bug Style: Counter Bite, 22 s
        horsemankorashi = { kind = "Counters", icon = "rbxassetid://7808538389" }, -- Eastwood-Korashi mode C (slot c holds the bloodline's name), 24 s
        jashin1 = { kind = "Counters", icon = "rbxassetid://5894158046" }, -- Curse Technique: Death Counter, 25 s
        jinshiki3 = { kind = "Counters", icon = "rbxassetid://9311691205" }, -- Shiki Style: Counter Combo, 26 s
        raidengold3 = { kind = "Counters", icon = "rbxassetid://12446157113" }, -- Saberu Style: Shiver Counter, 25 s
        raidensaberu3 = { kind = "Counters", icon = "rbxassetid://12446134699" },
        smoke3 = { kind = "Counters", icon = "rbxassetid://7251442179" }, -- Smoke Style: Dement Counter, 25 s
        thor3 = { kind = "Counters", icon = "rbxassetid://10189121010" }, -- Odin Style: Bifrost Counter, 25 s
        thor3purp = { kind = "Counters", icon = "rbxassetid://10428755309" },
    }
    esp.Escapes.taijutsubody = esp.Escapes.taijutsudodge -- (older name of the same slot)
    esp.Escapes.taijutsubodydodge = esp.Escapes.taijutsudodge
    function esp.EscapeOf(text)
        local name = tostring(text):lower():gsub("[%s_%-]", "")
        return esp.Escapes[name]
    end
    function esp.IsDodgeName(text) -- (kept: true for any escape)
        return esp.EscapeOf(text) ~= nil
    end
    esp.DodgeCache = setmetatable({}, { __mode = "k" })
    -- returns the seconds left (0 = ready) and the icon, or nil when no shown kind is on his keys
    function esp.DodgeCooldown(plr)
        local now = os.clock()
        local cached = esp.DodgeCache[plr]
        if not cached or now - cached.t > 2 then
            local found = {}
            local statz = FindFirstChild(plr, "statz")
            local keys = statz and FindFirstChild(statz, "keys")
            if keys then
                for _, v in ipairs(keys:GetDescendants()) do
                    local escape = v:IsA("StringValue") and v.Name ~= "cooldown" and esp.EscapeOf(v.Value)
                    if escape then
                        local slot = v
                        while slot.Parent and slot.Parent ~= keys do
                            slot = slot.Parent
                        end
                        local cooldown = slot.Parent == keys and slot:FindFirstChild("cooldown", true)
                        if cooldown then found[#found + 1] = { escape = escape, value = cooldown } end
                    end
                end
            end
            cached = { t = now, list = found }
            esp.DodgeCache[plr] = cached
        end
        -- an older ESP module draws one fixed icon (Taijutsu Body Dodge's) for every escape: with it only that dodge
        -- is shown, as before, so a player without it never gets its icon
        local icons = esp.DodgeIcons == true
        local kinds = settings.DodgeKinds or {}
        local best, bestLeft
        for _, item in ipairs(cached.list) do
            local v = item.value
            local shown = icons and kinds[item.escape.kind] or (not icons and item.escape == esp.Escapes.taijutsudodge)
            if shown and v.Parent and v:IsA("ValueBase") then
                local left = math.max(tonumber(v.Value) or 0, 0)
                if not best or left < bestLeft then best, bestLeft = item, left end
            end
        end
        if not best then return nil end
        return bestLeft, best.escape.icon
    end
    -- What the game puts in a character while an escape is up (seen in GlobalFunctions' hit code, checked in game with
    -- QustahMarkerSpy). A marker names its skills when it is known; otherwise (and for the other "...counter" markers)
    -- it lights a ready icon of its kind: the cooldown only starts when the escape ends, so the one that is up reads 0.
    esp.ActiveMarks = {
        intangible = { "Counters", "intangible" },
        intangiblezetsu = { "Dodges" },
        autododge = { "Dodges", "autododge", "taijutsudodge" },
        akumahanddodge = { "Dodges" },
        logsub2 = { "Substitutions", "logsub" },
        logsub = { "Substitutions", "logsub" },
        sandsub = { "Substitutions" },
        saberudodge = { "Counters", "saberu3" },
        azimdodge = { "Counters", "azim1" },
        jashinreflect = { "Counters", "jashin1" },
        -- every counter seen so far puts this one in (Raiden, Sengoku, Sarachia, Doku, Bug, Jinshiki, Odin); the
        -- counters with their own mark above are left out
        clicktp3 = { "Counters", "horsemankorashi" }, -- Eastwood-Korashi mode C counter (seen in game, with invincible)
        saradacounter = { "Counters", "blazedodge", "flickercounter", "sengoku3", "sengoku3inferno", "shinren3", "shinren3ramen", "shinren3yang", "sarachi3", "sarachig3", "borugai3", "borugai3skin", "dokuten3", "scor3", "godinsectc", "jinshiki3", "raidengold3", "raidensaberu3", "smoke3", "thor3", "thor3purp" },
    }
    esp.NotCounterMarks = saMarks.notCounter -- (shared with silent aim's Target checks)
    -- the markers on his character: { { kind, names = { [escape] = true } or nil }, ... }
    function esp.ActiveMarksOn(char)
        local found = {}
        if not char then return found end
        for _, child in ipairs(char:GetChildren()) do
            local name = child.Name
            local mark = esp.ActiveMarks[name]
            if not mark and name:sub(-7) == "counter" and not esp.NotCounterMarks[name] then mark = { "Counters" } end
            if mark then
                local names
                for index = 2, #mark do
                    names = names or {}
                    names[esp.Escapes[mark[index]] or false] = true
                end
                found[#found + 1] = { kind = mark[1], names = names }
            end
        end
        return found
    end
    -- every shown escape on his keys: { icon, left (0 = ready), active, counter }, counters first, then ready ones
    -- before the ones counting down (the ESP draws counters left of the name, the rest right of it)
    function esp.DodgeList(plr)
        esp.DodgeCooldown(plr) -- (refreshes the slot cache)
        local cached = esp.DodgeCache[plr]
        if not cached then return nil end
        local kinds = settings.DodgeKinds or {}
        local marks = esp.ActiveMarksOn(plr.Character)
        local list, seen = {}, {}
        for _, item in ipairs(cached.list) do
            local v, escape = item.value, item.escape
            if kinds[escape.kind] and not seen[escape] and v.Parent and v:IsA("ValueBase") then
                seen[escape] = true
                list[#list + 1] = { escape = escape, icon = escape.icon, left = math.max(tonumber(v.Value) or 0, 0), counter = escape.kind == "Counters", kind = escape.kind }
            end
        end
        for _, mark in ipairs(marks) do
            local pick
            for _, entry in ipairs(list) do -- a skill the marker names (a ready one: its cooldown starts when it ends)
                if mark.names and mark.names[entry.escape] and not entry.active and (not pick or entry.left < pick.left) then pick = entry end
            end
            if not pick and not mark.names then -- else a ready one of its kind (its cooldown starts when it ends)
                for _, entry in ipairs(list) do
                    if entry.kind == mark.kind and not entry.active and (not pick or entry.left < pick.left) then pick = entry end
                end
            end
            if pick then pick.active = true end
        end
        table.sort(list, function(a, b)
            if a.counter ~= b.counter then return a.counter end
            if (a.left > 0) ~= (b.left > 0) then return a.left == 0 end
            return a.left < b.left
        end)
        return #list > 0 and list or nil
    end

    EspKit.Create({
        State = esp,
        Settings = settings,
        Players = Players,
        LocalPlayer = LocalPlayer,
        Workspace = Workspace,
        RunService = RunService,
        Name = "QustahESP",
        DodgeImage = "rbxassetid://11600642540",
        Health = healthValue,
        MaxHealth = healthMax,
        HealthColor = healthColor,
        ModeColor = modeColorFor,
        Downed = function(char)
            return char:FindFirstChild("stayonground") ~= nil
        end,
        Error = hubError,
    })
    hub.Cleanup[#hub.Cleanup + 1] = function()
        esp:Destroy()
    end

    -- FOV circle and target line (global objects)
    local Global = { Obj = {}, Stamp = {}, Vis = {} }
    local function updateGlobal()
        -- (Drawing's Transparency is the opacity: 1 = solid; FOV_Alpha is the picker's transparency)
        local opacity = 1 - (settings.FOV_Alpha or 0)
        if settings.SA_Enabled and settings.FOV_Show then
            local origin = fovOrigin()
            -- the outline, always; Filled adds a see-through disc under it (so the circle keeps its edge)
            local c = use(Global, "fov", "Circle")
            if c then
                c.Position, c.Radius, c.Color, c.NumSides, c.Thickness, c.Filled, c.Transparency, c.ZIndex, c.Visible =
                    origin,
                    settings.FOV_Radius,
                    settings.FOV_Color,
                    settings.FOV_Sides,
                    settings.FOV_Thick,
                    false,
                    opacity,
                    4,
                    true
            end
            if settings.FOV_Filled then
                local f = use(Global, "fovfill", "Circle")
                if f then
                    f.Position, f.Radius, f.Color, f.NumSides, f.Thickness, f.Filled, f.Transparency, f.ZIndex, f.Visible =
                        origin,
                        settings.FOV_Radius,
                        settings.FOV_FillColor,
                        settings.FOV_Sides,
                        1,
                        true,
                        settings.FOV_FillOpacity,
                        3,
                        true
                end
            end
        end
        local t = Silent.Target
        if settings.SA_Enabled and settings.FOV_TargetLine and t then
            local sp, on = toScreen(t.Position)
            if on then
                local l = use(Global, "tline", "Line")
                if l then
                    l.From, l.To, l.Color, l.Thickness, l.Transparency, l.ZIndex, l.Visible =
                        fovOrigin(), sp, settings.ColTarget, settings.FOV_Thick, 1, 4, true
                end
            end
        end
        hideUnused(Global)
    end

    ----- Player (movement) -----
    local NoClip = { parts = {}, changed = {} }
    function NoClip.restore(part)
        if NoClip.changed[part] then
            NoClip.changed[part] = nil
            pcall(function()
                part.CanCollide = true
            end)
        end
    end
    local function stopNoClip()
        if NoClip.added then
            NoClip.added:Disconnect()
            NoClip.removed:Disconnect()
        end
        NoClip.added, NoClip.removed, NoClip.character = nil, nil, nil
        for part in pairs(NoClip.changed) do
            NoClip.restore(part)
        end
        table.clear(NoClip.parts)
    end
    function NoClip.bind(char)
        stopNoClip()
        NoClip.character = char
        local function add(obj)
            if obj:IsA("BasePart") then NoClip.parts[obj] = true end
        end
        NoClip.added = char.DescendantAdded:Connect(add)
        NoClip.removed = char.DescendantRemoving:Connect(function(obj)
            NoClip.parts[obj] = nil
            NoClip.restore(obj)
        end)
        for _, obj in ipairs(char:GetDescendants()) do
            add(obj)
        end
    end

    hubConnect(RunService.Stepped, function()
        if not hub.Running then return end
        local char = LocalPlayer.Character
        -- (also while da scroll sniper is going to or grabbing a scroll: it lands in and around map parts)
        local sniperOn = hub.ScrollSnipe and hub.ScrollSnipe.Sniper and (hub.ScrollBusy or hub.SniperMoving)
        if (settings.NoClip or sniperOn) and char then
            if NoClip.character ~= char then NoClip.bind(char) end
            for part in pairs(NoClip.parts) do
                if part.CanCollide then
                    NoClip.changed[part] = true
                    part.CanCollide = false
                end
            end
        elseif NoClip.character then
            stopNoClip()
        end
    end)

    -- Click TP (its key in Player › Movement): to the point under the cursor, at most Click TP distance away
    local function clickTeleport()
        if not (hub.Running and settings.ClickTP) or UserInputService:GetFocusedTextBox() then return end
        local char, hum, root = getCharacter(LocalPlayer)
        if not (char and root and Camera and hum and hum.Health > 0) then return end
        local cursor = UserInputService:GetMouseLocation()
        local ray = Camera:ViewportPointToRay(cursor.X, cursor.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { char, Camera }
        local maximum = settings.ClickTPDistance
        local direction = ray.Direction.Unit
        local hit =
            workspace:Raycast(ray.Origin, direction * (maximum + (ray.Origin - root.Position).Magnitude), params)
        local destination = hit and (hit.Position + vec3(0, hum.HipHeight + root.Size.Y / 2, 0))
            or (root.Position + direction * maximum)
        local offset = destination - root.Position
        if offset.Magnitude > maximum then destination = root.Position + offset.Unit * maximum end
        hum.Sit = false
        char:PivotTo(char:GetPivot() + (destination - root.Position))
        root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
    end

    ----- Anti-AFK -----
    do
        -- With getconnections the game's idle handlers are switched off, so the 20 minute kick never fires and no input is sent.
        -- Without it, a fake right click answers the Idled event instead.
        local disabledIdle = {}
        local fallbackIdle
        local function releaseIdle()
            if fallbackIdle then
                fallbackIdle:Disconnect()
                fallbackIdle = nil
            end
            for _, c in ipairs(disabledIdle) do
                pcall(function()
                    c:Enable()
                end)
            end
            table.clear(disabledIdle)
        end
        local function applyAntiAfk()
            if not (hub.Running and settings.AntiAfk) then
                releaseIdle()
                return
            end
            if fallbackIdle or #disabledIdle > 0 then return end
            if type(getconnections) == "function" then
                local ok, links = pcall(getconnections, LocalPlayer.Idled)
                if ok and type(links) == "table" then
                    for _, c in ipairs(links) do
                        pcall(function()
                            -- If the executor cannot report the prior state, leave it alone.
                            if c.Enabled == true and type(c.Enable) == "function" and type(c.Disable) == "function" then
                                c:Disable()
                                disabledIdle[#disabledIdle + 1] = c
                            end
                        end)
                    end
                end
            end
            if #disabledIdle == 0 then
                fallbackIdle = LocalPlayer.Idled:Connect(function()
                    if not (hub.Running and settings.AntiAfk) then return end
                    pcall(function()
                        VirtualUser:CaptureController()
                        VirtualUser:ClickButton2(Vector2.zero)
                    end)
                end)
            end
        end
        hub.SetAntiAfk = function(v)
            settings.AntiAfk = v
            applyAntiAfk()
        end
        applyAntiAfk()
        hub.Cleanup[#hub.Cleanup + 1] = releaseIdle
    end

    local Spectating = nil
    local onSpectate = nil -- set by the Spectate card: keeps its list on who u watch
    local ContextActionService = service("ContextActionService")
    local spectate
    -- A / D while watching someone: previous / next player. The keys are sunk so ur own character stays put.
    local function cycleSpectate(_, state, input)
        if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Sink end
        local others = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then others[#others + 1] = plr end
        end
        if #others == 0 then return Enum.ContextActionResult.Sink end
        local at = table.find(others, Spectating) or 1
        local step = input.KeyCode == Enum.KeyCode.A and -1 or 1
        spectate(others[(at - 1 + step) % #others + 1])
        return Enum.ContextActionResult.Sink
    end
    function spectate(plr)
        Spectating = plr
        local _, hum = getCharacter(plr or LocalPlayer)
        if hum and Camera then Camera.CameraSubject = hum end
        if plr and plr ~= LocalPlayer then
            ContextActionService:BindActionAtPriority(
                "QustahSpectateCycle",
                cycleSpectate,
                false,
                Enum.ContextActionPriority.High.Value,
                Enum.KeyCode.A,
                Enum.KeyCode.D
            )
        else
            ContextActionService:UnbindAction("QustahSpectateCycle")
        end
        if onSpectate then onSpectate(plr) end
    end

    ----- Server -----

    -- A teleport of the hub that Roblox turned down (the server filled up, closed...) is tried again: `go` gets the number
    -- of the try. Up to 5 tries, 3 s apart (15 s when Roblox says there were too many).
    hubQueue.trip = { left = 0, try = 0, at = -math.huge }
    function hubQueue.trip.start(go)
        hubQueue.trip.go, hubQueue.trip.try, hubQueue.trip.left, hubQueue.trip.at = go, 1, 4, os.clock()
        go(1)
    end
    hubConnect(TeleportService.TeleportInitFailed, function(plr, result)
        if (plr ~= nil and plr ~= LocalPlayer) or not hubQueue.trip.go or os.clock() - hubQueue.trip.at > 60 then return end
        if hubQueue.trip.left <= 0 then
            hubQueue.trip.go = nil
            return notify("Teleport", "Didn't work after 5 tries", "server-off", "warning")
        end
        hubQueue.trip.left, hubQueue.trip.try, hubQueue.trip.at = hubQueue.trip.left - 1, hubQueue.trip.try + 1, os.clock()
        local go, try = hubQueue.trip.go, hubQueue.trip.try
        task.delay(result == Enum.TeleportResult.Flooded and 15 or 3, function()
            if hub.Running and hubQueue.trip.go == go and hubQueue.trip.try == try then go(try) end
        end)
    end)

    local function rejoin()
        hubQueue.trip.start(function(try)
            -- (after two failed tries this server is most likely gone: any server of the place)
            if #Players:GetPlayers() <= 1 or try > 2 then
                TeleportService:Teleport(game.PlaceId, LocalPlayer)
            else
                TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
            end
        end)
    end
    local function fetchServers()
        local list, cursor = {}, nil
        for _ = 1, 3 do
            local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100%s"):format(
                game.PlaceId,
                cursor and ("&cursor=" .. cursor) or ""
            )
            local ok, data = pcall(function()
                return HttpService:JSONDecode(game:HttpGet(url))
            end)
            if not ok or type(data) ~= "table" or type(data.data) ~= "table" then break end
            for _, s in ipairs(data.data) do
                if s.id ~= game.JobId and (s.playing or 0) < (s.maxPlayers or 0) then list[#list + 1] = s end
            end
            cursor = data.nextPageCursor
            if not cursor then break end
        end
        return list
    end
    local hopBusy = false
    -- a server with room: a random one, the one with the fewest players or the lowest ping (Servers › Order)
    local function serverHop(mode)
        if not hub.Running or hopBusy then return end
        hopBusy = true
        local ok, err = pcall(function()
            local list = fetchServers()
            if not hub.Running then return end
            if #list == 0 then
                notify("Server hop", "No suitable server found", "server-off", "warning")
                return
            end
            local sorted = mode == "Emptiest" or mode == "Lowest ping"
            if mode == "Emptiest" then
                table.sort(list, function(a, b)
                    return (a.playing or 0) < (b.playing or 0)
                end)
            elseif mode == "Lowest ping" then
                table.sort(list, function(a, b)
                    return (a.ping or 9999) < (b.ping or 9999)
                end)
            end
            hubQueue.trip.start(function() -- (each try takes another server off the list)
                local pick = table.remove(list, sorted and 1 or math.random(1, math.max(#list, 1)))
                if not pick then
                    return notify("Server hop", "No suitable server found", "server-off", "warning")
                end
                notify(
                    "Server hop",
                    ("Joining a server with %d/%d players"):format(pick.playing or 0, pick.maxPlayers or 0),
                    "shuffle"
                )
                if hub.Running then TeleportService:TeleportToPlaceInstance(game.PlaceId, pick.id, LocalPlayer) end
            end)
        end)
        -- Coalesce staff checks that finish just after the first request.
        task.delay(ok and 3 or 0, function()
            hopBusy = false
        end)
        if not ok then hubError("Server hop", err) end
    end

    local function checkStaff(plr)
        if not (settings.StaffAlert and settings.StaffGroup > 0) or plr == LocalPlayer then return end
        task.spawn(function()
            local ok, rank = pcall(function()
                return plr:GetRankInGroup(settings.StaffGroup)
            end)
            if not (hub.Running and settings.StaffAlert and ok and rank and rank >= settings.StaffRank) then return end
            notify("Staff in game", ("%s (rank %d) joined the server"):format(plr.Name, rank), "shield-alert", "danger")
            if settings.StaffAction == "Hop" then
                serverHop("Random")
            elseif settings.StaffAction == "Leave" then
                LocalPlayer:Kick("Qustāh: staff joined, left the game")
            end
        end)
    end

    ----- Combat -----
    do
        local Combat = pages.Aim
        -- one Silent Aim card with three tabs: Main (on / off, hit chance, part, priority, spread, hooks), Checks (who and how
        -- far) and TP Mark (left click)
        local AimCard =
            Combat:Card({ Title = "Silent aim", Icon = "pistol", Desc = "Bends ur shots without movin da camera" })
        local aimTabs = AimCard:Tabs({ "Main", "Checks", "TP Mark" })
        local Aim = aimTabs.Main
        if not CanHook then
            Combat:Warning(
                "Your executor doesn't support hookmetamethod; Silent Aim won't work.",
                { Title = "No hook", Level = "danger" }
            )
        end
        local function refreshAimStatus()
            local active = settings.SA_Enabled and CanHook and installNamecallHook()
            if active and settings.SA_MouseHook then installMouseHook() end
            local limited = not CanHook or settings.SA_Enabled and not active
            Window:SetModule(
                "Silent Aim",
                limited and "Limited" or (active and "On" or "Off"),
                limited and "Hook unavailable" or nil,
                { Tab = "Combat" }
            )
        end
        local saToggle = Aim:Toggle({
            Title = "Enabled",
            PillTitle = "Silent aim",
            Flag = "sa_enabled",
            Default = false,
            Bindable = true,
            Callback = function(on)
                settings.SA_Enabled = on
                if not on then Silent.Target = nil end
                refreshAimStatus()
            end,
        })
        if not CanHook then saToggle:Lock("Executor doesn't support hooks") end
        Aim:Segment({
            Title = "Aim at",
            Flag = "sa_part",
            Items = { "Head", "Torso", "Random", "Closest" },
            Default = "Head",
            Callback = set("SA_Part"),
        })
        Aim:Slider({
            Title = "Hit chance",
            Flag = "sa_hitchance",
            Min = 0,
            Max = 100,
            Default = 100,
            Suffix = "%",
            Callback = set("SA_HitChance"),
        })
        Aim:Dropdown({
            Title = "Priority",
            Flag = "sa_priority",
            Default = "Mouse",
            Items = {
                { Title = "Mouse", Desc = "Closest to ur cursor" },
                { Title = "Distance", Desc = "Closest to u" },
                { Title = "Health", Desc = "Lowest hp" },
            },
            Callback = set("SA_Priority"),
        })
        Aim:Toggle({
            Title = "Inf range",
            Desc = "Hits da target at any range",
            Flag = "sa_infrange",
            Default = false,
            DependsOn = { Flag = "sa_enabled", Mode = "Hide", Reason = "" },
            Callback = set("SA_InfRange"),
        })
        Aim:Slider({
            Title = "Aim spread",
            Desc = "Spreads hits over da part",
            Flag = "sa_spread",
            Min = 0,
            Max = 100,
            Default = 0,
            Step = 5,
            Suffix = "%",
            Callback = set("SA_Spread"),
        })
        local mouseHookToggle = Aim:Toggle({
            Title = "Mouse hit hook",
            Desc = "For skills that read Mouse.Hit",
            Flag = "sa_mousehook",
            Default = false,
            Callback = function(on)
                settings.SA_MouseHook = on
                if on and settings.SA_Enabled then installMouseHook() end
            end,
        })
        if not CanHook then mouseHookToggle:Lock("Executor doesn't support hooks") end

        local TPMark = aimTabs["TP Mark"]
        local tpMarkToggle = TPMark:Toggle({
            Title = "Left click",
            Desc = "Left click TPs u to da nearest mark",
            Flag = "sa_tpmark",
            Default = false,
            Callback = set("SA_TPMark"),
        })
        TPMark:Toggle({
            Title = "Outside FOV",
            Desc = "Takes da nearest mark in range even outside ur FOV",
            Flag = "sa_tpmarkanywhere",
            Default = false,
            Callback = set("SA_TPMarkAnywhere"),
        })
        if type(fireclickdetector) ~= "function" then
            tpMarkToggle:Lock("Executor doesn't support fireclickdetector")
        end

        local Checks = aimTabs.Checks
        Checks:Toggle({
            Title = "Visibility check",
            Desc = "Skips ppl behind walls",
            Flag = "sa_vischeck",
            Default = false,
            Callback = set("SA_VisCheck"),
        })
        Checks:Dropdown({
            Title = "Target checks",
            Desc = "Who silent aim skips",
            Flag = "sa_checks",
            Multi = true,
            Items = { "All Checks", "iFrames", "Counters" },
            Default = { "All Checks", "iFrames", "Counters" },
            Callback = function(list)
                local on = {}
                for _, item in ipairs(type(list) == "table" and list or {}) do
                    on[item] = true
                end
                settings.SA_TeamCheck = on["All Checks"] == true
                settings.SA_SkipIFrames = on.iFrames == true
                settings.SA_SkipCounters = on.Counters == true
            end,
            Tooltip = "All Checks: squad, duel, rogue, friendly fire, party war, owner & zombify · iFrames: invincible, Reality Warp · Counters: hitting them sets it off · Downed & dead ppl are always skipped",
        })
        Checks:Slider({
            Title = "Max distance",
            Flag = "sa_maxdist",
            Min = 50,
            Max = 3000,
            Default = 1000,
            Step = 10,
            Suffix = " studs",
            Callback = set("SA_MaxDist"),
        })
        Checks:Toggle({
            Title = "Prediction",
            Desc = "Aims ahead of movin targets",
            Flag = "sa_predict",
            Default = false,
            Callback = set("SA_Predict"),
        })
        Checks:Slider({
            Title = "Prediction strength",
            Flag = "sa_predstr",
            Min = 0,
            Max = 300,
            Default = 100,
            Step = 5,
            Suffix = "%",
            DependsOn = { Flag = "sa_predict", Reason = "" },
            Callback = set("SA_PredStrength"),
        })

        -- Right column: one FOV card with two tabs, Circle (on / off, size, origin) and Style (sides, thickness, colour,
        -- fill with its own colour and opacity, target line). The circle shows while silent aim is on.
        local FovCard = Combat:Card({ Title = "FOV", Icon = "scope", Side = "Right" })
        local fovTabs = FovCard:Tabs({ "Circle", "Style" })
        local FovStyle = fovTabs.Style
        FovCard = fovTabs.Circle
        FovCard:Toggle({
            Title = "Show FOV",
            Desc = "Da aim circle, while silent aim is on",
            Flag = "fov_show",
            Default = true,
            Callback = set("FOV_Show"),
        })
        FovCard:Slider({
            Title = "Radius",
            Flag = "fov_radius",
            Min = 10,
            Max = 600,
            Default = 120,
            Suffix = " px",
            Callback = set("FOV_Radius"),
        })
        FovCard:Segment({
            Title = "Origin",
            Flag = "fov_origin",
            Items = { "Mouse", "Center" },
            Default = "Mouse",
            Callback = function(v)
                settings.FOV_Origin = v
            end,
        })
        -- Sides: up to 100 (a perfect circle even at the largest radius; 64 is enough up to ~400 px)
        FovStyle:Slider({
            Title = "Sides",
            Flag = "fov_sides",
            Min = 3,
            Max = 100,
            Default = 64,
            Callback = set("FOV_Sides"),
        })
        FovStyle:Slider({
            Title = "Thickness",
            Flag = "fov_thick",
            Min = 1,
            Max = 5,
            Default = 1,
            Suffix = " px",
            Callback = set("FOV_Thick"),
        })
        FovStyle:ColorPicker({
            Title = "FOV color",
            Flag = "fov_color",
            Default = Color3.new(1, 1, 1),
            Alpha = true,
            Transparency = 0,
            Callback = function(c, t)
                settings.FOV_Color = c
                if t ~= nil then settings.FOV_Alpha = t end
            end,
        })
        FovStyle:Toggle({
            Title = "Filled",
            Desc = "Fills da circle in, its edge stays",
            Flag = "fov_filled",
            Default = false,
            Callback = set("FOV_Filled"),
        })
        FovStyle:ColorPicker({
            Title = "Fill color",
            Flag = "fov_fillcolor",
            Default = Color3.new(1, 1, 1),
            DependsOn = { Flag = "fov_filled", Reason = "" },
            Callback = set("FOV_FillColor"),
        })
        FovStyle:Slider({
            Title = "Fill opacity",
            Flag = "fov_fillopacity",
            Min = 5,
            Max = 100,
            Step = 5,
            Default = 25,
            Suffix = "%",
            DependsOn = { Flag = "fov_filled", Reason = "" },
            Callback = function(v)
                settings.FOV_FillOpacity = v / 100
            end,
        })
        FovStyle:Toggle({
            Title = "Target line",
            Desc = "A line from da FOV to ur target",
            Flag = "fov_tline",
            Default = false,
            Callback = set("FOV_TargetLine"),
        })
    end

    ----- Combat: Style switch -----
    do
        local Styles = pages.Styles
        local Card = Styles:Card({
            Title = "Style switch",
            Icon = "yin-yang",
            Desc = "Cycles your fighting styles and clears their local effects",
        })

        local state = { on = false, speed = 4, index = 0, final = nil, picked = { "airbending", "puppetart" } }
        local switches, removed, budget, tickAcc = 0, 0, 0, 0
        local FINAL_STYLE = "lightjokeifist"
        local charConns = {}

        local function stylesFolder()
            local all = ReplicatedStorage:FindFirstChild("alljutsu")
            return all and all:FindFirstChild("FIGHTINGSTYLES")
        end
        local function styleNames()
            local names, folder = {}, stylesFolder()
            if folder then
                for _, s in ipairs(folder:GetChildren()) do
                    names[#names + 1] = s.Name
                end
            end
            table.sort(names)
            if #names == 0 then names = { "airbending", "puppetart" } end
            return names
        end
        local function selectStyle(name)
            local remote = LocalPlayer:FindFirstChild("startevent")
            local style = stylesFolder() and stylesFolder():FindFirstChild(name)
            if not remote or not style then return false end
            return (pcall(remote.FireServer, remote, "selectmartialstyle", style))
        end
        local function removeOwn(obj)
            if not state.on or not obj or not obj.Parent then return end
            local char = LocalPlayer.Character
            if not char then return end
            local parent, name = obj.Parent, obj.Name:lower()
            local hit = (parent == char and name == "airbendstaff" and obj:IsA("Model"))
                or (parent == char and name == "windstaff" and obj:IsA("BasePart"))
                or (
                    obj:IsA("Attachment")
                    and parent
                    and parent.Parent == char
                    and (
                        (parent.Name == "HumanoidRootPart" and name == "puppetcontrol")
                        or ((parent.Name == "Left Arm" or parent.Name == "Right Arm") and name == "puppet")
                    )
                )
            if hit and pcall(function()
                obj:Destroy()
            end) then removed = removed + 1 end
        end
        local function isStyleNotice(text)
            if type(text) ~= "string" then return false end
            return text:gsub("<[^>]+>", ""):lower():match("^%s*equipped%s+.+%s+fighting%s+style%.?%s*$") ~= nil
        end
        local function clearNotice(obj)
            if not state.on or not obj or not obj.Parent then return end
            if
                obj:IsA("StringValue")
                and isStyleNotice(obj.Value)
                and pcall(function()
                    obj:Destroy()
                end)
            then
                removed = removed + 1
            end
        end
        local function sweep()
            if not state.on then return end
            local char = LocalPlayer.Character
            if char then
                for _, o in ipairs(char:GetChildren()) do
                    removeOwn(o)
                    if o.Name == "HumanoidRootPart" or o.Name == "Left Arm" or o.Name == "Right Arm" then
                        for _, c in ipairs(o:GetChildren()) do
                            removeOwn(c)
                        end
                    end
                end
            end
            local noti = LocalPlayer:FindFirstChild("noti")
            if noti then
                for _, o in ipairs(noti:GetChildren()) do
                    clearNotice(o)
                end
            end
        end
        local function disc()
            for _, c in pairs(charConns) do
                pcall(function()
                    c:Disconnect()
                end)
            end
            table.clear(charConns)
        end
        local function watchChar(char)
            disc()
            if not char or not state.on then return end
            charConns[#charConns + 1] = char.DescendantAdded:Connect(function(o)
                removeOwn(o)
            end)
            sweep()
        end

        local status = Card:Info({ Title = "State", Value = "Idle" })
        Card:Toggle({
            Title = "Enabled",
            PillTitle = "Style switch",
            Flag = "styleswitch_on",
            Default = false,
            Bindable = true,
            Callback = function(on)
                local was = state.on
                state.on = on == true
                if was == state.on then return end
                state.index, budget = 0, 0
                if state.on then
                    watchChar(LocalPlayer.Character)
                else
                    selectStyle(state.final or FINAL_STYLE)
                    sweep()
                    disc()
                end
            end,
        })
        Card:Slider({
            Title = "Speed",
            Flag = "styleswitch_speed",
            Reset = false,
            Min = 1,
            Max = 100,
            Step = 1,
            Default = 4,
            Suffix = " /s",
            Callback = function(v)
                state.speed = math.clamp(tonumber(v) or 4, 1, 100)
            end,
        })
        local picker = Card:Dropdown({
            Title = "Styles",
            Flag = "styleswitch_styles",
            Multi = true,
            Items = styleNames(),
            Default = state.picked,
            Callback = function(list)
                if type(list) == "table" then
                    state.picked = list
                    state.index = 0
                end
            end,
        })
        Card:Dropdown({
            Title = "Final style",
            Desc = "Style to settle on when disabled",
            Flag = "styleswitch_final",
            Items = styleNames(),
            Callback = function(v)
                state.final = type(v) == "string" and v or nil
            end,
        })
        Card:Button({
            Title = "Refresh list",
            Callback = function()
                picker:Refresh(styleNames())
            end,
        })

        local Now = Styles:Card({ Title = "Now", Side = "Right", Icon = "clock-4" })
        local lastInfo = Now:Info({ Title = "Last requested style", Value = "-" })
        local countInfo = Now:Info({ Title = "Switches", Value = "0" })
        local removedInfo = Now:Info({ Title = "Removed", Value = "0" })

        local shownState, shownCount, shownRemoved, shownName
        local function show(text, role)
            if shownState ~= text then
                status:Set(text)
                if status.SetColor then status:SetColor(role) end
                shownState = text
            end
        end
        hubConnect(LocalPlayer.CharacterAdded, watchChar)
        hubConnect(LocalPlayer.DescendantAdded, function(o)
            if state.on and o:IsA("StringValue") then clearNotice(o) end
        end)
        hub.Cleanup[#hub.Cleanup + 1] = function()
            state.on = false
            disc()
        end

        hubConnect(RunService.Heartbeat, function(dt)
            if state.on then
                tickAcc = tickAcc + dt
                if tickAcc >= 0.25 then
                    tickAcc = 0
                    sweep()
                end
                local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health <= 0 then return show("Waiting for the character", "warning") end
                if #state.picked < 2 then return show("Pick at least two styles", "warning") end
                if not LocalPlayer:FindFirstChild("startevent") or not stylesFolder() then
                    return show("Remote or style folder not found", "danger")
                end
                budget = math.min(budget + dt * state.speed, math.max(1, state.speed / 4))
                while budget >= 1 do
                    budget = budget - 1
                    state.index = state.index % #state.picked + 1
                    local name = state.picked[state.index]
                    if not selectStyle(name) then
                        budget = 0
                        return show("Style not found: " .. tostring(name), "danger")
                    end
                    switches = switches + 1
                    if shownName ~= name then
                        lastInfo:Set(name)
                        shownName = name
                    end
                end
                show(("Switching (%d styles, %d /s)"):format(#state.picked, state.speed), "live")
            else
                show("Idle", "muted")
            end
            if shownCount ~= switches then
                countInfo:Set(tostring(switches))
                shownCount = switches
            end
            if shownRemoved ~= removed then
                removedInfo:Set(tostring(removed))
                shownRemoved = removed
            end
        end)
    end

    ----- Combat: Anti lag (Styles) -----
    do
        local Styles = pages.Styles
        -- Anti lag: another player switching fighting styles over and over floods everyone with puppet art / air staff
        -- models. Their models are counted as they appear (the puppet in projectileparent.<name>mouse, the air staff on
        -- the character); 3 within 2 s marks that player for 3 s (kept while they go on), and while marked their style
        -- models are removed on this screen only. Normal use (one switch now and then) is never touched.
        local antiLag = { On = false, records = {}, removed = 0 }
        local spamWindow, spamCount, spamHold = 2, 3, 3
        local blockedRow
        -- the player a style model belongs to, and whether it is one of the counted (first) models
        local function styleOwner(obj)
            local parent = obj.Parent
            if not parent then return nil end
            local name = obj.Name:lower()
            local owner, counted
            if name == "puppetart" and obj:IsA("Model") then
                local pp = workspace:FindFirstChild("projectileparent")
                if pp and parent.Parent == pp and parent.Name:sub(-5) == "mouse" then
                    owner, counted = Players:FindFirstChild(parent.Name:sub(1, -6)), true
                end
            elseif (name == "airbendstaff" and obj:IsA("Model")) or (name == "windstaff" and obj:IsA("BasePart")) then
                owner, counted = Players:GetPlayerFromCharacter(parent), name == "airbendstaff"
            elseif
                obj:IsA("Attachment")
                and (
                    (name == "puppetcontrol" and parent.Name == "HumanoidRootPart")
                    or (name == "puppet" and (parent.Name == "Left Arm" or parent.Name == "Right Arm"))
                )
            then
                owner = parent.Parent and Players:GetPlayerFromCharacter(parent.Parent)
            end
            if owner and owner ~= LocalPlayer then return owner, counted end
            return nil
        end
        local function dropStyleModel(obj, owner)
            if
                obj.Parent
                and styleOwner(obj) == owner
                and pcall(function()
                    obj:Destroy()
                end)
            then
                antiLag.removed = antiLag.removed + 1
            end
        end
        local function sweepOwner(owner)
            local char = owner.Character
            for _, obj in ipairs(char and char:GetChildren() or {}) do
                if obj.Name == "HumanoidRootPart" or obj.Name == "Left Arm" or obj.Name == "Right Arm" then
                    for _, child in ipairs(obj:GetChildren()) do
                        dropStyleModel(child, owner)
                    end
                else
                    dropStyleModel(obj, owner)
                end
            end
            local pp = workspace:FindFirstChild("projectileparent")
            local mouse = pp and pp:FindFirstChild(owner.Name .. "mouse")
            for _, obj in ipairs(mouse and mouse:GetChildren() or {}) do
                dropStyleModel(obj, owner)
            end
        end
        local watchedNames =
            { puppetart = true, airbendstaff = true, windstaff = true, puppetcontrol = true, puppet = true }
        hubConnect(workspace.DescendantAdded, function(obj)
            if not antiLag.On or not watchedNames[obj.Name:lower()] then return end
            local owner, counted = styleOwner(obj)
            if not owner then return end
            local now = os.clock()
            local record = antiLag.records[owner]
            if counted then
                record = record or { times = {}, untilTime = 0 }
                antiLag.records[owner] = record
                local times = record.times
                while times[1] and now - times[1] > spamWindow do
                    table.remove(times, 1)
                end
                times[#times + 1] = now
                if #times >= spamCount then
                    local fresh = now >= record.untilTime
                    record.untilTime = now + spamHold
                    if fresh then sweepOwner(owner) end
                end
            end
            if record and now < record.untilTime then dropStyleModel(obj, owner) end
        end)
        hubConnect(Players.PlayerRemoving, function(owner)
            antiLag.records[owner] = nil
        end)
        local AntiCard = Styles:Card({ Title = "Anti lag", Icon = "shield-half", Side = "Right" })
        AntiCard:Toggle({
            Title = "Anti lag",
            Desc = "Clears style spam (puppet art, air staff) from others",
            Flag = "sh_antilag",
            Default = false,
            Callback = function(v)
                antiLag.On = v
                table.clear(antiLag.records)
            end,
        })
        blockedRow = AntiCard:Info({ Title = "Lag blocked", Value = "-" })
        loop("Anti lag", 0.25, function()
            if not antiLag.On then return end
            local now, active = os.clock(), 0
            for owner, record in pairs(antiLag.records) do
                if now < record.untilTime then
                    active = active + 1
                    sweepOwner(owner) -- (a model can arrive in pieces)
                elseif not record.times[#record.times] or now - record.times[#record.times] > spamHold then
                    antiLag.records[owner] = nil
                end
            end
            blockedRow:Set(
                active > 0 and ("Now: " .. active .. " · " .. antiLag.removed .. " removed")
                    or (antiLag.removed > 0 and (antiLag.removed .. " removed") or "-")
            )
        end)
    end

    ----- Visuals -----
    do
        local Visuals = Tabs.Visuals
        local EspPage = Visuals:Page("ESP")

        local General = EspPage:Card({ Title = "ESP", Icon = "user-multiple", Side = "Left" })
        General:Toggle({
            Title = "ESP enabled",
            Desc = "Info over every player",
            Flag = "esp_enabled",
            Default = true,
            Bindable = true,
            Callback = function(on)
                settings.ESP_Enabled = on
                Window:SetModule(
                    "ESP",
                    EspKit.Missing and "Unavailable" or (on and "On" or "Off"),
                    nil,
                    { Tab = "Visuals" }
                )
            end,
        })
        local EspTabs = General:Tabs({ "Range", "Performance" })
        EspTabs.Range:Slider({
            Title = "Range",
            Flag = "esp_maxdist",
            Min = 100,
            Max = 5000,
            Default = 2500,
            Step = 50,
            Suffix = " studs",
            Callback = set("ESP_MaxDist"),
        })
        EspTabs.Range:Slider({
            Title = "Nearest players",
            Desc = "Closest ppl, pins are extra",
            Flag = "esp_limit",
            Min = 5,
            Max = 30,
            Default = 30,
            Callback = set("PlayerLimit"),
        })
        EspTabs.Performance:Toggle({
            Title = "Distance throttle",
            Desc = "Far ones update less",
            Flag = "esp_throttle",
            Default = false,
            Callback = set("DistanceThrottle"),
        })
        EspTabs.Performance:Toggle({
            Title = "Offscreen sleep",
            Desc = "Pauses when they're off screen",
            Flag = "esp_sleep",
            Default = false,
            Callback = set("OffscreenSleep"),
        })

        -- player info, health and mode: what the overhead panel shows (drawn by the ESP module)
        local ElementTabs = EspPage:Card({ Title = "Overhead", Icon = "type", Side = "Left" })
            :Tabs({ "Text", "Health", "Mode" })
        do
            local InfoCard = ElementTabs.Text
            InfoCard:Toggle({
                Title = "Name",
                Desc = "Their display name",
                Flag = "esp_name",
                Default = true,
                Callback = set("Name"),
            })
            InfoCard:Toggle({
                Title = "Username",
                Desc = "Da account name, in grey",
                Flag = "esp_user",
                Default = true,
                Callback = set("User"),
            })
            InfoCard:Toggle({
                Title = "Distance",
                Desc = "How far they are",
                Flag = "esp_dist",
                Default = true,
                Callback = set("Distance"),
            })
            InfoCard:Dropdown({
                Title = "Dodge counter",
                Desc = "Escapes shown next to da name, with their cooldown",
                Flag = "esp_dodgekinds",
                Multi = true,
                Items = { "Dodges", "Substitutions", "Counters" },
                Default = { "Dodges", "Counters" },
                Callback = function(list)
                    local kinds = {}
                    for _, kind in ipairs(type(list) == "table" and list or {}) do
                        kinds[kind] = true
                    end
                    settings.DodgeKinds = kinds
                    esp.StyleRevision = (esp.StyleRevision or 0) + 1
                end,
            })
            InfoCard:Toggle({
                Title = "Active text",
                Desc = "Writes Active over a dodge while it is up",
                Flag = "esp_dodgeactive",
                Default = true,
                Callback = function(value)
                    settings.DodgeActiveText = value
                    esp.StyleRevision = (esp.StyleRevision or 0) + 1
                end,
            })
            InfoCard:Slider({
                Title = "Name text size",
                Flag = "esp_tsize",
                Min = 10,
                Max = 20,
                Default = 14,
                Suffix = " px",
                Callback = set("TextSize"),
            })

            local HealthCard = ElementTabs.Health
            HealthCard:Toggle({
                Title = "Health bar",
                Desc = "Their hp as a bar",
                Flag = "esp_hbar",
                Default = true,
                Callback = set("HealthBar"),
            })
            HealthCard:Toggle({
                Title = "Health text",
                Desc = "Hp as numbers",
                Flag = "esp_hptext",
                Default = true,
                Callback = set("HealthText"),
            })
            HealthCard:Slider({
                Title = "Health bar segments",
                Flag = "esp_hpseg",
                Min = 1,
                Max = 10,
                Default = 5,
                DependsOn = { Flag = "esp_hbar", Reason = "" },
                Callback = set("HealthSegments"),
            })
        end

        ----- ESP live preview -----
        -- The overhead panel exactly as the in-game BillboardGui shows it (esp.BuildPanel / UpdatePanel), on a soft blurred
        -- colour background; no character. Values are your real ones (Humanoid health, combat.mode, your dodge cooldown) and
        -- follow the settings at once. Drawn in the menu, so this part is GUI. The card has no title row: only the preview.
        local PreviewCard = EspPage:Card({ Side = "Right" }) -- no title: just the live panel
        EspKit.Preview(PreviewCard, {
            Settings = settings,
            Renderer = esp,
            Read = function()
                local char = character()
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local mode, capacity
                if char and settings.ModeBar then
                    mode, capacity = esp.ModeInfo(char)
                end
                return {
                    display = LocalPlayer.DisplayName,
                    user = LocalPlayer.Name,
                    health = hum and healthValue(hum) or nil,
                    maxHealth = hum and healthMax(hum, healthValue(hum)) or 100,
                    downed = char ~= nil and char:FindFirstChild("stayonground") ~= nil,
                    mode = mode,
                    modeCap = capacity,
                    distance = 42,
                    dodge = (esp.DodgeCooldown(LocalPlayer)),
                    dodgeIcon = select(2, esp.DodgeCooldown(LocalPlayer)),
                    escapes = esp.DodgeList(LocalPlayer),
                }
            end,
            Controls = {
                {
                    Label = "HP",
                    Presets = healthPresets,
                    Keys = {
                        colors = "esp_hpcolors",
                        style = "esp_hpstyle",
                        opacity = "esp_hpopacity",
                        presetSetting = "HealthPreset",
                        styleSetting = "HealthBarStyle",
                        opacitySetting = "HealthBarOpacity",
                        barSetting = "HealthBar",
                    },
                },
                {
                    Label = "MD",
                    Presets = modePresets,
                    Keys = {
                        colors = "esp_modecolors",
                        style = "esp_mdstyle",
                        opacity = "esp_mdopacity",
                        presetSetting = "ModePreset",
                        styleSetting = "ModeBarStyle",
                        opacitySetting = "ModeBarOpacity",
                        barSetting = "ModeBar",
                    },
                },
            },
        })

        do
            local ModeCard = ElementTabs.Mode
            ModeCard:Toggle({
                Title = "Mode bar",
                Desc = "Their mode as a bar",
                Flag = "esp_mbar",
                Default = true,
                Callback = set("ModeBar"),
            })
            ModeCard:Toggle({
                Title = "Mode text",
                Desc = "Mode as numbers",
                Flag = "esp_mtext",
                Default = false,
                DependsOn = { Flag = "esp_mbar", Reason = "" },
                Callback = set("ModeText"),
            })
            ModeCard:Slider({
                Title = "Mode bar segments",
                Flag = "esp_mseg",
                Min = 1,
                Max = 10,
                Default = 1,
                DependsOn = { Flag = "esp_mbar", Reason = "" },
                Callback = set("ModeSegments"),
            })

            -- Target Pins: pinned players ignore the range and the nearest-players limit
            local PinsCard = EspPage:Card({
                Title = "Target pins",
                Icon = "pin",
                Wide = "Bottom",
                Desc = "Pinned ppl ignore range nd da limit",
            })
            PinsCard:PlayerList({
                Flag = "esp_pins",
                Multi = true,
                Height = 120,
                Callback = function(ids)
                    local pins = {}
                    for _, id in ipairs(type(ids) == "table" and ids or { ids }) do
                        if tonumber(id) then pins[tonumber(id)] = true end
                    end
                    settings.Pins = pins
                end,
            })
        end

        do -- Visuals › ESP (Chams) and Style (a block: their locals end here)
            local Chams = EspPage:Card({ Title = "Chams", Icon = "paint-bucket", Side = "Right" })
            Chams:Toggle({
                Title = "Chams",
                Desc = "Colours them through walls",
                Flag = "esp_chams",
                Default = true,
                Style = "Switch",
                Callback = set("Chams"),
            })
            local ChamsTabs = Chams:Tabs({ "Fill", "Outline" })
            ChamsTabs.Fill:Slider({
                Title = "Fill transparency",
                Flag = "esp_chamsfill",
                Min = 0,
                Max = 100,
                Default = 65,
                Suffix = "%",
                DependsOn = { Flag = "esp_chams", Reason = "" },
                Callback = function(v)
                    settings.ChamsFill = v / 100
                end,
            })
            ChamsTabs.Outline:Slider({
                Title = "Outline transparency",
                Flag = "esp_chamsoutalpha",
                Min = 0,
                Max = 100,
                Default = 35,
                Suffix = "%",
                DependsOn = { Flag = "esp_chams", Reason = "" },
                Callback = function(v)
                    settings.ChamsOutlineAlpha = v / 100
                end,
            })
            ChamsTabs.Fill:Segment({
                Title = "Color by",
                Flag = "esp_chamsby",
                Items = { "Custom", "Health" },
                Default = "Custom",
                Style = "Pills",
                DependsOn = { Flag = "esp_chams", Reason = "" },
                Callback = set("ChamsBy"),
            })
            ChamsTabs.Fill:ColorPicker({
                Title = "Fill color",
                Flag = "esp_chamscolor",
                Default = black,
                DependsOn = { Flag = "esp_chams", Reason = "" },
                Callback = set("ChamsColor"),
            })
            ChamsTabs.Outline:ColorPicker({
                Title = "Outline color",
                Flag = "esp_chamsout",
                Default = white,
                DependsOn = { Flag = "esp_chams", Reason = "" },
                Callback = set("ChamsOutline"),
            })

            local function clampOpacity(v)
                return math.clamp(tonumber(v) or 100, 10, 100) / 100
            end -- percent → 0.1 .. 1
            -- Bar colours, styles and opacity: set from the capsules on the ESP preview. They have no row of their own in the
            -- menu (Window:Value), but are saved with profiles under their own flags.
            Window:Value({ Flag = "esp_hpcolors", Default = "Ice", Callback = set("HealthPreset") })
            Window:Value({ Flag = "esp_hpstyle", Default = "Smooth", Callback = set("HealthBarStyle") })
            Window:Value({
                Flag = "esp_hpopacity",
                Default = 100,
                Callback = function(v)
                    settings.HealthBarOpacity = clampOpacity(v)
                end,
            })
            Window:Value({ Flag = "esp_modecolors", Default = "Aurora", Callback = set("ModePreset") })
            Window:Value({ Flag = "esp_mdstyle", Default = "Stripes", Callback = set("ModeBarStyle") })
            Window:Value({
                Flag = "esp_mdopacity",
                Default = 100,
                Callback = function(v)
                    settings.ModeBarOpacity = clampOpacity(v)
                end,
            })
        end
    end

    ----- Movement -----
    do
        -- Each feature is set up when switched on and drops all of its connections when switched off. If the same scripts were also
        -- run on their own (getgenv().AlwaysRunStop / fv / puppetdash / WiderDashStop), those are stopped first so two copies never run.
        local Move = {}
        local moveCfg = { PuppetSpeed = 200, PuppetLimit = 5, PuppetGap = 0.3, DashSpeed = 125, Fov = nil }
        local genv = (getgenv and getgenv()) or _G

        -- Always Run: keeps combat.run on, but lets it go while M1 is used or the character blocks
        function Move.alwaysRun()
            if type(genv.AlwaysRunStop) == "function" then genv.AlwaysRunStop() end
            if type(genv.NoDelayStop) == "function" then genv.NoDelayStop() end
            local p = LocalPlayer
            local uis = game:GetService("UserInputService")
            local holdTime = 0.45
            local lastM1 = 0
            local links, watched = {}, {}
            local runValue
            local function isFighting()
                local char = p.Character
                local combatFolder = char and char:FindFirstChild("combat")
                local deflect = combatFolder and combatFolder:FindFirstChild("deflect")
                return (deflect and deflect.Value)
                    or uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
                    or os.clock() - lastM1 <= holdTime
            end
            local function clear()
                for _, c in ipairs(links) do
                    c:Disconnect()
                end
                for _, c in pairs(watched) do
                    c:Disconnect()
                end
                links, watched = {}, {}
                runValue = nil
            end
            local function bind(h)
                clear()
                local function check(v)
                    if
                        watched[v]
                        or v.Name ~= "run"
                        or not v:IsA("BoolValue")
                        or v.Parent ~= h:FindFirstChild("combat")
                    then
                        return
                    end
                    runValue = v
                    local function apply()
                        if v:IsDescendantOf(h) and not v.Value and not isFighting() then v.Value = true end
                    end
                    watched[v] = v:GetPropertyChangedSignal("Value"):Connect(apply)
                    apply()
                end
                links[1] = h.DescendantAdded:Connect(check)
                links[2] = h.DescendantRemoving:Connect(function(v)
                    if watched[v] then
                        watched[v]:Disconnect()
                        watched[v] = nil
                    end
                end)
                for _, v in ipairs(h:GetDescendants()) do
                    check(v)
                end
            end
            local a = p.CharacterAdded:Connect(bind)
            local b = p.CharacterRemoving:Connect(clear)
            if p.Character then bind(p.Character) end

            -- The value is switched off when a fight starts and back on when it ends.
            local c = uis.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 then lastM1 = os.clock() end
            end)
            local fighting = false
            local d = RunService.Heartbeat:Connect(function()
                local now = isFighting() and true or false
                if now == fighting then return end
                fighting = now
                if runValue and runValue.Parent then runValue.Value = not fighting end
            end)
            return function()
                a:Disconnect()
                b:Disconnect()
                c:Disconnect()
                d:Disconnect()
                clear()
            end
        end

        -- No-Delay: removes the combo, jutsu and slowdown slowdowns (combat.combat.delayfront, combat.jutsuactiv, combat.slowdown)
        function Move.noDelay()
            if type(genv.NoDelayStop) == "function" then genv.NoDelayStop() end
            local p = LocalPlayer
            local links, watched = {}, {}
            local function apply(v)
                local char = p.Character
                local combat = char and char:FindFirstChild("combat")
                if not combat then return end
                local n, parent = v.Name:lower(), v.Parent
                if n == "slowdown" and parent == combat then
                    pcall(function()
                        v:Destroy()
                    end)
                elseif
                    (n == "jutsuactiv" and parent == combat)
                    or (n == "delayfront" and parent == combat:FindFirstChild("combat"))
                then
                    if v:IsA("BoolValue") and v.Value then v.Value = false end
                end
            end
            local function unwatch(v)
                if watched[v] then
                    for _, c in ipairs(watched[v]) do
                        c:Disconnect()
                    end
                    watched[v] = nil
                end
            end
            local function watch(v)
                if watched[v] or not v:FindFirstAncestor("combat") then return end -- (all three live in there)
                local list = { v:GetPropertyChangedSignal("Name"):Connect(function()
                    apply(v)
                end) }
                if v:IsA("ValueBase") then
                    list[#list + 1] = v:GetPropertyChangedSignal("Value"):Connect(function()
                        apply(v)
                    end)
                end
                watched[v] = list
                apply(v)
            end
            local function bind(char)
                for v in pairs(watched) do
                    unwatch(v)
                end
                if links.added then links.added:Disconnect() end
                if links.removed then links.removed:Disconnect() end
                local combat = char:FindFirstChild("combat")
                for _, v in ipairs(combat and combat:GetDescendants() or {}) do
                    watch(v)
                end
                links.added = char.DescendantAdded:Connect(watch)
                links.removed = char.DescendantRemoving:Connect(unwatch)
            end
            links.char = p.CharacterAdded:Connect(bind)
            -- A short scan catches values that were created before a listener could attach.
            local elapsed = 0
            links.beat = RunService.Heartbeat:Connect(function(dt)
                elapsed = elapsed + dt
                if elapsed < 0.05 then return end
                elapsed = 0
                local char = p.Character
                local combat = char and char:FindFirstChild("combat")
                local inner = combat and combat:FindFirstChild("combat")
                for _, v in ipairs(combat and combat:GetChildren() or {}) do
                    apply(v)
                end
                for _, v in ipairs(inner and inner:GetChildren() or {}) do
                    apply(v)
                end
            end)
            if p.Character then bind(p.Character) end
            return function()
                for _, c in pairs(links) do
                    c:Disconnect()
                end
                for v in pairs(watched) do
                    unwatch(v)
                end
            end
        end

        -- FOV: applies the slider value; while flyjutsu is active (and during the 1.2 s tween after it ends) the game cannot change the FOV.
        -- Always active while the hub is running (no separate toggle).
        function Move.flyFov()
            if type(genv.fv) == "function" then genv.fv() end
            local p = LocalPlayer
            local connections, characterConnections = {}, {}
            local cameraConnection, camera, character
            local originalFov, lastFov
            local locked, saved, writing, alive = false, nil, false, true
            local revision = 0
            local function isFly(v)
                return v.Name == "flyjutsu" and v:IsA("LocalScript")
            end
            local function hasFly()
                if character then
                    for _, v in ipairs(character:GetChildren()) do
                        if isFly(v) then return true end
                    end
                end
                return false
            end
            local function writeFov(value)
                if not camera or camera.FieldOfView == value then return end
                if originalFov == nil then originalFov = camera.FieldOfView end
                lastFov = value
                writing = true
                camera.FieldOfView = value
                writing = false
            end
            local function releaseCamera()
                if cameraConnection then
                    cameraConnection:Disconnect()
                    cameraConnection = nil
                end
                if camera and originalFov ~= nil and math.abs(camera.FieldOfView - lastFov) < 0.001 then
                    camera.FieldOfView = originalFov
                end
                originalFov, lastFov = nil, nil
            end
            local function enforce()
                if locked and camera and saved and not writing then writeFov(saved) end
            end
            local function bindCamera()
                releaseCamera()
                camera = workspace.CurrentCamera
                if not camera then return end
                if not locked or saved == nil then saved = moveCfg.Fov or camera.FieldOfView end
                cameraConnection = camera:GetPropertyChangedSignal("FieldOfView"):Connect(enforce)
                if moveCfg.Fov then writeFov(moveCfg.Fov) end
                enforce()
            end
            local function begin()
                revision = revision + 1
                if not locked then saved = moveCfg.Fov or (camera and camera.FieldOfView) or nil end
                locked = true
                enforce()
            end
            local function finish()
                if hasFly() then return end
                revision = revision + 1
                local token = revision
                -- flyjutsu tweens the FOV over 1 s when it ends
                task.delay(1.2, function()
                    if alive and revision == token and not hasFly() then
                        enforce()
                        locked = false
                    end
                end)
            end
            local function bindCharacter(h)
                for _, c in ipairs(characterConnections) do
                    c:Disconnect()
                end
                characterConnections = {}
                revision = revision + 1
                locked = false
                character = h
                characterConnections[1] = h.ChildAdded:Connect(function(v)
                    if isFly(v) then begin() end
                end)
                characterConnections[2] = h.ChildRemoved:Connect(function(v)
                    if isFly(v) then finish() end
                end)
                if hasFly() then begin() end
            end
            bindCamera()
            connections[1] = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
            connections[2] = p.CharacterAdded:Connect(bindCharacter)
            if p.Character then bindCharacter(p.Character) end
            Move.setFov = function(v) -- slider: apply immediately; the value is also kept while flying
                moveCfg.Fov = v
                saved = v
                writeFov(v)
            end
            return function()
                Move.setFov = nil
                alive = false
                revision = revision + 1
                locked = false
                releaseCamera()
                for _, c in ipairs(connections) do
                    c:Disconnect()
                end
                for _, c in ipairs(characterConnections) do
                    c:Disconnect()
                end
            end
        end

        -- Puppet: directional puppet jumps in the air (count, gap and speed come from moveCfg)
        function Move.puppet()
            if type(genv.puppetdash) == "function" then genv.puppetdash() end
            if type(genv.pd) == "function" then genv.pd() end
            local p = LocalPlayer
            local u = UserInputService
            local r = RunService
            local alive, connections, characterLinks = true, {}, {}
            local h, hum, root, animator, used, last, epoch = nil, nil, nil, nil, 0, 0, 0
            local tracks, owned = {}, {}
            local baseJumpPower, appliedJumpPower, jumpSound
            local pending = false
            local ids = { front = "13193731783", right = "13193698000", left = "13193705218", back = "13193769102" }
            local byId = {}
            for direction, id in pairs(ids) do
                byId[id] = direction
            end
            local function restoreJump()
                if hum and hum.Parent and appliedJumpPower and hum.JumpPower == appliedJumpPower and baseJumpPower then
                    hum.JumpPower = baseJumpPower
                end
                appliedJumpPower = nil
            end
            local function clear()
                restoreJump()
                epoch = epoch + 1
                pending = false
                for _, c in ipairs(characterLinks) do
                    c:Disconnect()
                end
                characterLinks = {}
                for _, t in pairs(tracks) do
                    pcall(function()
                        t:Stop()
                        t:Destroy()
                    end)
                end
                tracks, owned = {}, {}
                if jumpSound then
                    jumpSound:Destroy()
                    jumpSound = nil
                end
            end
            local function allowed()
                if
                    not h
                    or p.Character ~= h
                    or not hum
                    or not root
                    or not animator
                    or hum.Health <= 0
                    or root.Anchored
                then
                    return false
                end
                if hum.FloorMaterial ~= Enum.Material.Air or hum.PlatformStand or h:FindFirstChild("stayonground") then
                    return false
                end
                local fake = h:FindFirstChild("fakehealth")
                if fake and fake.Value <= 0 then return false end
                local c = h:FindFirstChild("combat")
                if not c or c:FindFirstChild("attacked") or c:FindFirstChild("landed") then return false end
                for _, name in ipairs({ "wallwalk", "ragdoll", "disable", "canrun", "canrunfromslice" }) do
                    local v = c:FindFirstChild(name)
                    if v and v.Value then return false end
                end
                if root:FindFirstChild("flyattachment") or root:FindFirstChild("stick") then return false end
                local statz = p:FindFirstChild("statz")
                local race = statz and statz:FindFirstChild("race")
                return (race and race.Value == "puppet") or workspace:FindFirstChild("EggEvent") ~= nil
            end
            local function cameraDirection(dir, fallback)
                local camera = workspace.CurrentCamera
                local d = camera
                        and ((dir == "left" or dir == "right") and camera.CFrame.RightVector or camera.CFrame.LookVector)
                    or fallback
                d = Vector3.new(d.X, 0, d.Z)
                if d.Magnitude <= 0.001 then d = Vector3.new(fallback.X, 0, fallback.Z) end
                d = d.Magnitude > 0.001 and d.Unit or Vector3.new(0, 0, -1)
                return (dir == "back" or dir == "right") and -d or d
            end
            local function direction()
                local d = hum.MoveDirection
                d = Vector3.new(d.X, 0, d.Z)
                if d.Magnitude <= 0.001 then return end
                d = d.Unit
                local camera = workspace.CurrentCamera
                local dir = "front"
                if camera then
                    local cf = CFrame.lookAt(root.Position, root.Position + d)
                    local offset = camera.CFrame.Position - root.Position
                    local function near(axis)
                        return offset.Magnitude > 0.001 and offset.Unit:Dot(axis.Unit) >= 0.5
                    end
                    if near((cf * CFrame.Angles(0, math.pi / 2, 0)).LookVector) then
                        dir = "right"
                    elseif near((cf * CFrame.Angles(0, -math.pi / 2, 0)).LookVector) then
                        dir = "left"
                    elseif near(cf.LookVector) then
                        dir = "back"
                    end
                end
                return dir, cameraDirection(dir, d)
            end
            local function releaseDash()
                local v = root:FindFirstChild("dashvelocity")
                if
                    not v
                    or not v:IsA("LinearVelocity")
                    or v.VelocityConstraintMode ~= Enum.VelocityConstraintMode.Plane
                then
                    return
                end
                local q = root.AssemblyLinearVelocity
                local a, b = v.PrimaryTangentAxis, v.SecondaryTangentAxis
                local d = a * v.PlaneVelocity.X + b * v.PlaneVelocity.Y
                if d.Magnitude > 150 then d = d.Unit * 150 end
                v:Destroy()
                root.AssemblyLinearVelocity = q - a * q:Dot(a) - b * q:Dot(b) + d
                local attachment = root:FindFirstChild("DashAttachment")
                if attachment and not root:FindFirstChild("dashvelocity") then attachment:Destroy() end
            end
            local function boost(d)
                if not root or not root.Parent then return end
                local q = root.AssemblyLinearVelocity
                root.AssemblyLinearVelocity = Vector3.new(d.X * moveCfg.PuppetSpeed, q.Y, d.Z * moveCfg.PuppetSpeed)
            end
            local function bind(character)
                clear()
                h, hum, root, animator = character, nil, nil, nil
                used, last = 0, 0
                local token = epoch
                task.spawn(function()
                    local a = character:WaitForChild("Humanoid", 5)
                    local b = character:WaitForChild("HumanoidRootPart", 5)
                    local c = a and a:WaitForChild("Animator", 5)
                    if not alive or token ~= epoch or not a or not b or not c then return end
                    hum, root, animator = a, b, c
                    baseJumpPower = a.FloorMaterial ~= Enum.Material.Air and a.JumpPower or nil
                    appliedJumpPower = nil
                    jumpSound = Instance.new("Sound")
                    jumpSound.SoundId = "rbxassetid://9165300727"
                    jumpSound.Volume = 1
                    jumpSound.Parent = character
                    local function landed()
                        if used == 0 and not appliedJumpPower then return end
                        used = 0
                        epoch = epoch + 1
                        last = 0
                        pending = false
                        for _, track in pairs(tracks) do
                            if track.IsPlaying then track:Stop(0.05) end
                        end
                        restoreJump()
                    end
                    characterLinks[#characterLinks + 1] = a.StateChanged:Connect(function(_, state)
                        if state == Enum.HumanoidStateType.Landed or state == Enum.HumanoidStateType.Dead then
                            landed()
                        end
                    end)
                    characterLinks[#characterLinks + 1] = a:GetPropertyChangedSignal("FloorMaterial"):Connect(function()
                        if a.FloorMaterial ~= Enum.Material.Air then landed() end
                    end)
                    characterLinks[#characterLinks + 1] = c.AnimationPlayed:Connect(function(track)
                        local id = track.Animation and track.Animation.AnimationId:match("%d+")
                        if not byId[id] or owned[track] or a.FloorMaterial ~= Enum.Material.Air then return end
                        used = used + 1
                        last = os.clock()
                        -- the game's own puppet jump sets jump power to 1.5x before playing the animation
                        baseJumpPower = a.JumpPower / 1.5
                        local d = cameraDirection(byId[id], a.MoveDirection)
                        local currentRoot, currentEpoch = root, epoch
                        task.spawn(function()
                            r.PreSimulation:Wait()
                            if
                                alive
                                and epoch == currentEpoch
                                and root == currentRoot
                                and currentRoot.Parent
                                and a.FloorMaterial == Enum.Material.Air
                            then
                                boost(d)
                            end
                        end)
                    end)
                end)
            end
            connections[#connections + 1] = u.JumpRequest:Connect(function()
                local limit, gap = moveCfg.PuppetLimit, moveCfg.PuppetGap
                if not alive or pending or used < 2 or used >= limit or os.clock() - last < gap or not allowed() then
                    return
                end
                local token, count = epoch, used
                local dir, d = direction()
                if not dir then return end
                pending = true
                task.delay(0.05, function()
                    if not alive or token ~= epoch then return end
                    pending = false
                    if used ~= count or used >= limit or os.clock() - last < gap or not allowed() then return end
                    used = used + 1
                    last = os.clock()
                    releaseDash()
                    if baseJumpPower then
                        appliedJumpPower = baseJumpPower * 1.5
                        hum.JumpPower = appliedJumpPower
                    end
                    local combat = h:FindFirstChild("combat")
                    local remote = combat and combat:FindFirstChild("update")
                    if remote and remote:IsA("RemoteEvent") then
                        remote:FireServer("puppetboost")
                        local deflect = combat:FindFirstChild("deflect")
                        if deflect and deflect.Value then remote:FireServer("sublog") end
                    end
                    boost(d)
                    local t = tracks[dir]
                    if not t then
                        local animation = Instance.new("Animation")
                        animation.AnimationId = "rbxassetid://" .. ids[dir]
                        local ok, value = pcall(function()
                            return animator:LoadAnimation(animation)
                        end)
                        animation:Destroy()
                        if ok then
                            t = value
                            tracks[dir] = t
                            owned[t] = true
                        end
                    end
                    for _, other in ipairs(animator:GetPlayingAnimationTracks()) do
                        local id = other.Animation and other.Animation.AnimationId:match("%d+")
                        if byId[id] then other:Stop() end
                    end
                    if t then
                        t.Priority = Enum.AnimationPriority.Action4
                        t:Play()
                    end
                    local jump = tracks.jump
                    if not jump then
                        local animation = Instance.new("Animation")
                        animation.AnimationId = "rbxassetid://9126997146"
                        local ok, value = pcall(function()
                            return animator:LoadAnimation(animation)
                        end)
                        animation:Destroy()
                        if ok then
                            jump = value
                            tracks.jump = jump
                            owned[jump] = true
                        end
                    end
                    if jump then
                        jump.Priority = Enum.AnimationPriority.Action3
                        jump:Play()
                    end
                    if jumpSound then jumpSound:Play() end
                    hum:ChangeState(Enum.HumanoidStateType.Jumping)
                    for _, other in ipairs(animator:GetPlayingAnimationTracks()) do
                        if other.Animation and other.Animation.AnimationId:match("%d+") == "9102156017" then
                            other:Stop()
                        end
                    end
                    local marker = Instance.new("IntValue")
                    marker.Name = "dbljump"
                    marker.Parent = h
                    game:GetService("Debris"):AddItem(marker, 1)
                    last = os.clock()
                end)
            end)
            connections[#connections + 1] = p.CharacterAdded:Connect(bind)
            connections[#connections + 1] = p.CharacterRemoving:Connect(function(character)
                if character == h then
                    clear()
                    h, hum, root, animator = nil, nil, nil, nil
                end
            end)
            if p.Character then bind(p.Character) end
            return function()
                alive = false
                clear()
                for _, c in ipairs(connections) do
                    c:Disconnect()
                end
            end
        end

        -- Wider dash: fixed dash speed from moveCfg (left alone while right click is held)
        function Move.widerDash()
            if type(genv.WiderDashStop) == "function" then genv.WiderDashStop() end
            local connection = RunService.PreSimulation:Connect(function()
                local char = LocalPlayer.Character
                local root = char and char:FindFirstChild("HumanoidRootPart")
                if not root or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return end
                local dash = root:FindFirstChild("dashvelocity")
                if
                    not dash
                    or not dash:IsA("LinearVelocity")
                    or dash.VelocityConstraintMode ~= Enum.VelocityConstraintMode.Plane
                then
                    return
                end
                local velocity = dash.PlaneVelocity
                if velocity.Magnitude > 0 then dash.PlaneVelocity = velocity.Unit * moveCfg.DashSpeed end
            end)
            return function()
                connection:Disconnect()
            end
        end

        local moveStops = {}
        local function moveToggle(key) -- toggle → start / stop
            return function(on)
                if moveStops[key] then
                    pcall(moveStops[key])
                    moveStops[key] = nil
                end
                if on then
                    local ok, stop = pcall(Move[key])
                    if ok then
                        moveStops[key] = stop
                    else
                        hubError(key, stop)
                    end
                end
            end
        end
        hub.Cleanup[#hub.Cleanup + 1] = function()
            for k, stop in pairs(moveStops) do
                pcall(stop)
                moveStops[k] = nil
            end
        end
        hub.MoveStops = moveStops -- for tests

        local moveTab = movementPage
        moveStops.flyFov = Move.flyFov() -- FOV protection is always on

        local Basic = moveTab:Card({ Title = "Movement", Icon = "move" })
        Basic:Toggle({
            Title = "Always run",
            Desc = "Sprints without holdin shift, pauses while u M1 or block",
            Flag = "mv_run",
            Default = false,
            Callback = moveToggle("alwaysRun"),
        })
        Basic:Toggle({
            Title = "No-Delay",
            Desc = "No slowdown after combos, jutsus nd slowdowns",
            Flag = "mv_nodelay",
            Default = false,
            Callback = moveToggle("noDelay"),
        })
        Basic:Toggle({
            Title = "NoClip",
            Desc = "Walk through walls",
            Flag = "p_noclip",
            Default = false,
            Callback = set("NoClip"),
        })
        Basic:Toggle({
            Title = "Click TP",
            Desc = "Teleports where u click",
            Flag = "p_clicktp",
            Default = false,
            Callback = set("ClickTP"),
        })
        Basic:Keybind({
            Title = "Click TP key",
            Flag = "p_clicktpkey",
            Chord = true,
            Default = { Enum.KeyCode.LeftControl, Enum.UserInputType.MouseButton1 },
            DependsOn = { Flag = "p_clicktp", Mode = "Hide", Reason = "" },
            Pressed = clickTeleport,
        })
        Basic:Slider({
            Title = "Click TP distance",
            Flag = "p_clicktpdist",
            Min = 10,
            Max = 500,
            Step = 5,
            Default = 500,
            Suffix = " studs",
            DependsOn = { Flag = "p_clicktp", Mode = "Hide", Reason = "" },
            Callback = set("ClickTPDistance"),
        })

        -- Panic TP: one key sends u far up into the sky, the other drops u onto a random spawn point (both only
        -- while Enabled is on; no key is bound until u pick one)
        local panic = { on = false, height = 50000000000 }
        local PanicCard = moveTab:Card({ Title = "Panic TP", Icon = "server-off", Side = "Left" })
        -- (the keys below work only while it is on)
        PanicCard:HeaderSwitch({
            Flag = "ab_on",
            Default = false,
            Callback = function(on)
                panic.on = on
            end,
        })
        local function panicOn()
            return hub.Running and panic.on
        end
        PanicCard:Keybind({
            Title = "Go up",
            Desc = "Teleports u high into da sky",
            Flag = "ab_upkey",
            DependsOn = { Flag = "ab_on", Reason = "" },
            Pressed = function()
                if not panicOn() then return end
                local root = rootPart()
                if root then root.CFrame = root.CFrame + Vector3.new(0, panic.height, 0) end
            end,
        })
        PanicCard:Keybind({
            Title = "Back to spawn",
            Desc = "Drops u onto a random spawn",
            Flag = "ab_spawnkey",
            DependsOn = { Flag = "ab_on", Reason = "" },
            Pressed = function()
                if not panicOn() then return end
                local char, root = LocalPlayer.Character, rootPart()
                if not (char and root) then return end
                local spawns = {}
                for _, part in ipairs(workspace:GetDescendants()) do
                    if part:IsA("SpawnLocation") then spawns[#spawns + 1] = part end
                end
                if #spawns == 0 then
                    notify("Panic TP", "No spawn point on dis map", "triangle-alert", "warning")
                    return
                end
                root.AssemblyLinearVelocity = Vector3.zero -- (clears the falling speed)
                char:PivotTo(spawns[math.random(#spawns)].CFrame + Vector3.new(0, 5, 0))
            end,
        })

        local Puppet = moveTab:Card({ Title = "Puppet jump", Icon = "rabbit", Side = "Right" })
        Puppet:HeaderSwitch({ Flag = "mv_puppet", Default = false, Callback = moveToggle("puppet") })
        Puppet:Slider({
            Title = "Speed",
            Flag = "mv_puppetspeed",
            Min = 50,
            Max = 400,
            Default = 200,
            DependsOn = { Flag = "mv_puppet", Reason = "" },
            Callback = function(v)
                moveCfg.PuppetSpeed = v
            end,
        })
        Puppet:Stepper({
            Title = "Count",
            Flag = "mv_puppetcount",
            Min = 2,
            Max = 10,
            Default = 5,
            DependsOn = { Flag = "mv_puppet", Reason = "" },
            Callback = function(v)
                moveCfg.PuppetLimit = v
            end,
        })

        -- Camera (FOV, FPS cap, 3D render) on Player › Main (built after the Misc card, further down)
        function pages.buildCamera(page)
            local Cam = page:Card({ Title = "Camera", Icon = "switch-camera", Side = "Right" })
            Cam:Slider({
                Title = "FOV",
                Flag = "mv_fov",
                Min = 30,
                Max = 120,
                Default = 70,
                Callback = function(v)
                    if Move.setFov then
                        Move.setFov(v)
                    else
                        moveCfg.Fov = v
                    end
                end,
            })
            -- FPS cap through the executor's setfpscap (0 = no cap). "Default" is hands off: the cap that was there before
            -- the hub set one comes back (another unlocker's, or the Roblox menu's: UserGameSettings.FramerateCap, 60 where
            -- it can't be read). Only Roblox's own drop to 60 under a higher menu value is put right (every 2 s).
            -- "Low FPS in background" caps at 15 while the Roblox window is not focused, then puts the chosen cap back
            local fpsCaps = { Unlimited = 0 }
            local fpsItems = { "Default" }
            for _, n in ipairs({ 75, 100, 165, 200, 280, 300, 360, 480, 500, 540, 600, 720 }) do
                fpsCaps[tostring(n)] = n
                fpsItems[#fpsItems + 1] = tostring(n)
            end
            fpsItems[#fpsItems + 1] = "Unlimited"
            local fps = { choice = "Default", unfocused = false, lowInBackground = false, nextCheck = 0 }
            local function menuCap()
                local ok, cap = pcall(function()
                    return UserSettings():GetService("UserGameSettings").FramerateCap
                end)
                cap = ok and tonumber(cap)
                return (cap and cap > 0) and cap or 60
            end
            local function targetFps()
                if fps.lowInBackground and fps.unfocused then return 15 end
                return fpsCaps[fps.choice] or menuCap()
            end
            local function currentCap()
                local ok, cap = pcall(function()
                    return getfpscap()
                end)
                return ok and tonumber(cap) or nil
            end
            local function applyFps()
                if not setfpscap then return end
                if fpsCaps[fps.choice] or (fps.lowInBackground and fps.unfocused) then
                    if not fps.set then fps.before = currentCap() end
                    fps.set = true
                    pcall(setfpscap, targetFps())
                elseif fps.set then
                    fps.set = false
                    pcall(setfpscap, fps.before or menuCap())
                end
            end
            local function needCap(name)
                notify(name, "Ur executor has no setfpscap", "triangle-alert", "warning")
            end
            Cam:Dropdown({
                Title = "FPS cap",
                Flag = "fx_fpscap",
                Items = fpsItems,
                Default = "Default",
                Callback = function(v)
                    fps.choice = v
                    if not setfpscap and v ~= "Default" then needCap("FPS cap") end
                    applyFps()
                end,
            })
            Cam:Toggle({
                Title = "Low FPS in background",
                Desc = "15 FPS while Roblox isn't focused",
                Flag = "fx_bgfps",
                Default = false,
                Callback = function(on)
                    fps.lowInBackground = on
                    if on and not setfpscap then needCap("Low FPS in background") end
                    applyFps()
                end,
            })
            hubConnect(UserInputService.WindowFocusReleased, function()
                fps.unfocused = true
                if fps.lowInBackground then applyFps() end
            end)
            hubConnect(UserInputService.WindowFocused, function()
                fps.unfocused = false
                if fps.lowInBackground then applyFps() end
            end)
            pcall(function()
                local gameSettings = UserSettings():GetService("UserGameSettings")
                hubConnect(gameSettings:GetPropertyChangedSignal("FramerateCap"), function()
                    fps.before = nil
                    if not fps.set and setfpscap then pcall(setfpscap, menuCap()) end
                end)
            end)
            hubConnect(RunService.Heartbeat, function()
                if not (setfpscap and getfpscap) or os.clock() < fps.nextCheck then return end
                fps.nextCheck = os.clock() + 2
                local current = currentCap()
                if not current then return end
                if fps.set then
                    if current ~= targetFps() then pcall(setfpscap, targetFps()) end
                elseif current == 60 and menuCap() > 60 then -- (any other cap is somebody else's: left alone)
                    pcall(setfpscap, menuCap())
                end
            end)
            -- Disable 3D render: RunService:Set3dRenderingEnabled(false); the world stops drawing, the game keeps running.
            -- The hub's backdrop (theme colour and texture) covers the blank screen under the menu
            local renderOff = false
            Cam:Toggle({
                Title = "Disable 3D render",
                Desc = "Black screen, da game keeps running (AFK farm)",
                Flag = "fx_no3d",
                Default = false,
                Callback = function(on)
                    renderOff = on
                    pcall(RunService.Set3dRenderingEnabled, RunService, not on)
                    -- (the game leaves a white screen: a Qustah backdrop covers it)
                    if Window and Window.SetBackdrop then Window:SetBackdrop(on, "3D render is off") end
                end,
            })
            hub.Cleanup[#hub.Cleanup + 1] = function()
                fps.choice, fps.lowInBackground = "Default", false
                applyFps()
                if renderOff then pcall(RunService.Set3dRenderingEnabled, RunService, true) end
            end
        end

        local Dash = moveTab:Card({ Title = "Wider dash", Icon = "wind", Side = "Right" })
        Dash:HeaderSwitch({ Flag = "mv_dash", Default = false, Callback = moveToggle("widerDash") })
        Dash:Slider({
            Title = "Speed",
            Flag = "mv_dashspeed",
            Min = 50,
            Max = 300,
            Default = 125,
            Suffix = " studs/s",
            DependsOn = { Flag = "mv_dash", Reason = "" },
            Callback = function(v)
                moveCfg.DashSpeed = v
            end,
        })

        ----- Player: general -----
        local Spec = playerPage:Card({ Title = "Spectate", Icon = "tv-classic", Side = "Left" })
        local specList = Spec:PlayerList({ Title = "Player", Multi = false, Height = 120 })
        onSpectate = function(plr)
            if plr and plr ~= LocalPlayer then specList:Set({ plr.UserId }, true) end
        end
        local specRow = Spec:Row({ Widths = { 2, 1 } })
        specRow:Button({
            Title = "Spectate",
            Style = "Primary",
            Callback = function()
                local chosen = specList:GetPlayers()
                if chosen and chosen[1] then spectate(chosen[1]) end
            end,
        })
        specRow:Button({
            Title = "Stop",
            Style = "Ghost",
            Callback = function()
                spectate(nil)
            end,
        })
        -- Who u watch: HP (the game's fakehealth, else the Humanoid's), STM (combat.stamina2) and bloodlines (statz.main
        -- kg1-4); the rows show only while spectating someone else
        local specRows = {
            Spec:Info({ Title = "Health", Value = "-" }),
            Spec:Info({ Title = "STM", Value = "-" }),
            Spec:Info({ Title = "Bloodline", Value = "-" }),
        }
        local function amount(v)
            local cur = v and v:IsA("ValueBase") and tonumber(v.Value)
            if not cur then return nil end
            local ok, max = pcall(function()
                return v.MaxValue
            end)
            if ok and tonumber(max) then return ("%d / %d"):format(math.floor(cur + 0.5), math.floor(max + 0.5)) end
            return tostring(math.floor(cur + 0.5))
        end
        local function specStats(plr)
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local hp = amount(char and char:FindFirstChild("fakehealth"))
                or (hum and ("%d / %d"):format(math.floor(hum.Health + 0.5), math.floor(hum.MaxHealth + 0.5)))
            local combat = char and char:FindFirstChild("combat")
            local main = plr:FindFirstChild("statz") and plr.statz:FindFirstChild("main")
            local bloodlines = {}
            for i = 1, 4 do
                local v = main and main:FindFirstChild("kg" .. i)
                if v and v:IsA("ValueBase") and type(v.Value) == "string" and v.Value ~= "" then
                    bloodlines[#bloodlines + 1] = toLabel(v.Value)
                end
            end
            return {
                hp or "-",
                amount(combat and combat:FindFirstChild("stamina2")) or "-",
                #bloodlines > 0 and table.concat(bloodlines, " · ") or "None",
            }
        end
        local specShown, specNext = nil, 0
        local function showSpecRows(on)
            if specShown == on then return end
            specShown = on
            for _, row in ipairs(specRows) do
                row:SetVisible(on)
            end
        end
        showSpecRows(false)
        hubConnect(RunService.Heartbeat, function()
            local plr = Spectating
            local watching = plr ~= nil and plr ~= LocalPlayer and plr.Parent ~= nil
            showSpecRows(watching)
            if not watching or os.clock() < specNext then return end
            specNext = os.clock() + 0.25
            local ok, values = pcall(specStats, plr)
            if not ok then return end
            for i, row in ipairs(specRows) do
                row:Set(values[i])
            end
        end)
    end

    ----- Server -----
    local Server = pages.Servers
    local SrvCard = Server:Card({ Title = "Servers", Icon = "server", Desc = "Pick by players nd ping" })

    local servers = SrvCard:ServerList({
        Fetch = fetchServers,
        Current = function()
            -- the ping Roblox shows (Shift+F3 "Data Ping"), as on the Dashboard; GetNetworkPing doubled if it can't be read
            local ok, ping = pcall(function()
                return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
            end)
            if not (ok and type(ping) == "number" and ping > 0) then
                ok, ping = pcall(function()
                    return LocalPlayer:GetNetworkPing() * 2000
                end)
            end
            return {
                id = game.JobId,
                playing = #Players:GetPlayers(),
                maxPlayers = Players.MaxPlayers,
                ping = ok and math.floor(ping + 0.5) or 0,
            }
        end,
        OnJoin = function(server, current)
            if current then
                rejoin()
                return
            end
            hubQueue.trip.go = nil -- (ur own pick: an earlier hop is not tried again over it)
            notify(
                "Server",
                ("Joining a server with %d/%d players"):format(server.playing or 0, server.maxPlayers or 0),
                "log-in"
            )
            TeleportService:TeleportToPlaceInstance(game.PlaceId, server.id, LocalPlayer)
        end,
        OnHop = function(order)
            serverHop(order or settings.HopMode)
        end,
        -- sorts the list and picks where Hop goes
        Order = { Flag = "s_hopmode", Default = "Random", Callback = set("HopMode") },
    })
    if servers.Order then -- (profiles from before call it "Low players")
        function servers.Order:_load(value)
            self:Set(value == "Low players" and "Emptiest" or value)
        end
    end
    Server:FitHeight(SrvCard, servers.Frame, { Min = 110, Fallback = 220 })

    local Opt = Server:Card({ Title = "Options", Icon = "settings-2", Side = "Right" })
    Opt:ListItem({
        Title = "Staff alert",
        Desc = "Warns u when staff joins",
        Toggle = true,
        Flag = "s_staff",
        Default = false,
        Callback = function(on)
            settings.StaffAlert = on
            if on then
                for _, p in ipairs(Players:GetPlayers()) do
                    checkStaff(p)
                end
            end
        end,
    })
    local staffDependency = { Flag = "s_staff", Mode = "Hide", Reason = "" }
    Opt:Input({
        Title = "Group ID",
        Placeholder = "game's group ID",
        Flag = "s_group",
        Numeric = true,
        DependsOn = staffDependency,
        Callback = function(text)
            settings.StaffGroup = tonumber(text) or 0
        end,
    })
    Opt:Slider({
        Title = "Min rank",
        Flag = "s_rank",
        Min = 1,
        Max = 255,
        Default = 1,
        DependsOn = staffDependency,
        Callback = set("StaffRank"),
    })
    Opt:Segment({
        Title = "Action",
        Flag = "s_action",
        Items = { "Notify", "Hop", "Leave" },
        Default = "Notify",
        DependsOn = staffDependency,
        Callback = set("StaffAction"),
    })
    Opt:ListItem({
        Title = "Auto rejoin on kick",
        Desc = "Comes back after a kick",
        Toggle = true,
        Flag = "s_autorejoin",
        Default = false,
        Callback = set("AutoRejoin"),
    })
    Opt:ListItem({
        Title = "Re-execute after teleport",
        Toggle = true,
        Flag = "misc_queue",
        Default = false,
        Desc = queue and "Hub opens again after a tp" or "Ur executor can't do this (no queue_on_teleport)",
        Callback = function(on)
            if on then
                queueHub("reexecute")
            else
                hubQueue.owners.once = nil -- (a map trip or a spin reset that asked for one teleport)
                hubQueue.drop("reexecute")
            end
        end,
    })

    local JobCard = Server:Card({ Title = "Job ID", Icon = "hash", Side = "Right" })
    JobCard:Info({ Title = "This server", Value = string.sub(game.JobId, 1, 8), Copy = game.JobId })
    JobCard:ActionInput({
        Placeholder = "Job ID",
        Button = "Join",
        Validate = function(text)
            if text == "" then return nil end
            return #text >= 30, #text >= 30 and "Looks valid" or "Job ID is too short"
        end,
        Callback = function(jobId)
            TeleportService:TeleportToPlaceInstance(game.PlaceId, jobId, LocalPlayer)
        end,
    })

    -- The RPG maps as the spawn list names them, with their place ids (the game's Arena menu:
    -- Main.ingame.Menu.ArenaTab.List.<name>.place) and the level each asks for (the menu checks Tempest and Shindai
    -- Valley; Dawn Hideout also needs the Dawn Membership pass). Used by the Scrolls page.
    hub.Maps = {
        order = {
            "Ember",
            "Dunes",
            "Haze",
            "Nimbus",
            "Obelisk",
            "Blaze",
            "Forest of Embers",
            "Training Field",
            "Great Narumaki Bridge",
            "Mount Maki",
            "Ryuji Cave",
            "Shikai Forest",
            "Jejunes",
            "Vinland",
            "Tempest",
            "Shindai Valley",
            "Dawn Hideout",
        },
        ids = {
            ["Ember"] = 4601350214,
            ["Dunes"] = 4601350394,
            ["Dunes Village"] = 4601350394,
            ["Haze"] = 4601350760,
            ["Nimbus"] = 4601350656,
            ["Obelisk"] = 4601350809,
            ["Blaze"] = 6986372023,
            ["Forest of Embers"] = 5447073001,
            ["Training Field"] = 5431071837,
            ["Training Fields"] = 5431071837,
            ["Great Narumaki Bridge"] = 5451398863,
            ["Narumaki Bridge"] = 5451398863,
            ["Mount Maki"] = 5255237254,
            ["Ryuji Cave"] = 5824792748,
            ["Shikai Forest"] = 6602103757,
            ["Jejunes"] = 7923764447,
            ["Vinland"] = 5451405681,
            ["Tempest"] = 6901575446,
            ["Shindai Valley"] = 5451401540,
            ["Dawn Hideout"] = 5431069982,
        },
        levels = { [6901575446] = 300, [5451401540] = 800, [5431069982] = 1000 },
    }
    function hub.Maps.hasPass()
        local passes = LocalPlayer:FindFirstChild("gamepasses")
        return passes ~= nil and passes:FindFirstChild("privateservers") ~= nil
    end
    -- whether ur level lets u in (true, or false and why)
    function hub.Maps.canEnter(placeId)
        local need = hub.Maps.levels[placeId]
        local s = statz()
        local lvl = s and s:FindFirstChild("lvl") and s.lvl:FindFirstChild("lvl")
        if need and lvl and lvl.Value < need then return false, "Needs Lvl " .. need end
        return true
    end
    -- To a map: a new private server of it (Server Creator pass) or a normal one, as the Arena menu does; the hub is
    -- queued to open again there. Returns false and why when it can't go.
    function hub.Maps.travel(placeId, private)
        local ok, why = hub.Maps.canEnter(placeId)
        if not ok then return false, why end
        if private and not hub.Maps.hasPass() then return false, "No Server Creator pass" end
        queueHub("once")
        fire(private and "createprivateserver" or "rpgteleport", placeId)
        return true
    end

    ----- Settings + startup -----
    Window:SetModule(
        "ESP",
        EspKit.Missing and "Unavailable" or (settings.ESP_Enabled and "On" or "Off"),
        nil,
        { Tab = "Visuals" }
    )
    Window:SetModule("Silent Aim", CanHook and "Off" or "Limited", not CanHook and "no hook" or nil, { Tab = "Combat" })

    Window:OnKick(function()
        if settings.AutoRejoin then
            task.delay(2, function()
                if hub.Running and settings.AutoRejoin then rejoin() end
            end)
        end
    end)

    ----- Loops -----
    hubConnect(Workspace:GetPropertyChangedSignal("CurrentCamera"), function()
        Camera = Workspace.CurrentCamera
    end)
    hubConnect(Players.PlayerRemoving, function(plr)
        forgetPlayer(plr)
        if Spectating == plr then spectate(nil) end
    end)
    hubConnect(Players.PlayerAdded, checkStaff)

    -- Each part of the frame runs in its own pcall: an error in the FOV drawings does not stop the world settings or
    -- spectating, and the other way round. (The ESP panels have their own 25 Hz loop in the ESP module.)
    local function safe(tag, fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then hubError(tag, err) end -- reports the same error at most once every 10 s
        return ok
    end

    hubConnect(RunService.RenderStepped, function()
        if not hub.Running then return end
        drawings.Frame += 1
        if not Camera then
            Silent.Target = nil
            hideUnused(Global, true)
            esp.DropAll()
            return
        end
        if settings.SA_Enabled and Silent.Hooked then
            local ok, target = pcall(findTarget)
            Silent.Target = ok and target or nil
            if not ok then hubError("Silent Aim", target) end
        else
            Silent.Target = nil
        end
        if Render.Available then -- no Drawing API: nothing can be drawn
            safe("FOV", updateGlobal) -- FOV circle and target line (Combat)
        end
        if Spectating then
            local _, hum = getCharacter(Spectating)
            if hum and Camera.CameraSubject ~= hum then Camera.CameraSubject = hum end
        end
    end)

    ----- Unload -----
    env.QustahShindoCore = {
        Unload = function()
            if not hub.Running then return end
            pcall(hubStop) -- loops, events, cleanups and the platform; hub.Running = false
            for _, o in pairs(Global.Obj) do
                Render.remove(o)
            end
            stopNoClip()
            spectate(nil)
            env.QustahShindoCore = nil
            pcall(function()
                Window:Destroy()
            end)
        end,
    }
    unloadThis = env.QustahShindoCore.Unload
end

----- Farm -----
do
    local Farm = Tabs.Farm
    local QuestPage = Farm:Page("Auto Farm")
    local DailyPage = Farm:Page("Daily", { Compact = true })

    local farm = {
        Scroll = false,
        Boss = false,
        BossSpecific = false,
        BossSel = {}, -- Specific (multi-select) / Random
        StuckAfter = 60, -- cancel stuck missions (no setting, handled internally)
        Stats = {},
        AutoRank = false,
        RankAfterMax = false,
        RankRC = false,
        RankStop = false,
        RankStopAt = 500,
        -- Mentor and Daily use separate keys so turning one off does not stop the other
        PunchD = false,
        TreeD = false,
        MentorAuto = false,
        MentorTask = nil,
        Rush = false,
        Chi = false,
        Session = { Missions = 0, Bosses = 0, Ranks = 0, Seconds = 0 }, -- this run's totals (Auto Farm card)
    }
    local missionTasks = {
        ["[Objective: Push-Up Training]"] = "punch",
        ["[Objective: Tree-Jump Training]"] = "tree",
        ["[Objective: Accuracy Training]"] = "shoot",
        ["[Objective: Deflecting Training]"] = "deflect",
    }
    local function mentorTaskFromUI()
        local m = missionUI()
        local title = m and m.Visible and m:FindFirstChild("title")
        return title and missionTasks[title.Text] or nil
    end
    -- The mentor's own state, as the server reads it (workspace.sensei.MAINSCRIPT.missiontypes): statz.currentsensei is
    -- your mentor (only it trains you); statz.senseifolder[<mentor>] holds the progress (100 = done for good) and
    -- dailytrainings, which picks the next training: 0 push-ups, 1 tree jumps, 2 accuracy, 3 deflecting, 4 the sensei
    -- fight; 5 = done until the next reset (the game says every 12 hours).
    local trainingByCount = { [0] = "punch", [1] = "tree", [2] = "shoot", [3] = "deflect", [4] = "boss" }
    local missionByObjective = {
        ["Push-Up Training"] = "punch",
        ["Tree-Jump Training"] = "tree",
        ["Accuracy Training"] = "shoot",
        ["Deflecting Training"] = "deflect",
    }
    local function myMentor()
        local st = statz()
        local c = st and st:FindFirstChild("currentsensei")
        return c and c.Value ~= "" and tostring(c.Value) or nil
    end
    -- next training of a mentor: task, trainings done today, progress; or nil and why ("maxed", "done", "none")
    local function mentorNext(name)
        local st = statz()
        local folder = st and st:FindFirstChild("senseifolder")
        local v = name and folder and folder:FindFirstChild(name)
        if not v then return nil, "none" end
        local progress = tonumber(v.Value) or 0
        local today = tonumber(v:FindFirstChild("dailytrainings") and v.dailytrainings.Value) or 0
        if progress >= 100 then return nil, "maxed", today, progress end
        if today >= 5 then return nil, "done", today, progress end
        return trainingByCount[today], nil, today, progress
    end
    -- the running mentor training: its task, the mission object, and whether it is still counting down to the start
    local function mentorMission()
        local mission = currentMission()
        local objective = mission and mission:FindFirstChild("objective")
        local task = objective and missionByObjective[objective.Value]
        if not task then return nil end
        local text = mission:FindFirstChild("text")
        return task, mission, text ~= nil and tostring(text.Value):find("^Starting in") ~= nil
    end
    -- when today's five were done, per mentor (a file, so it is known after a teleport): the next reset is about 12 h later
    local mentorDoneFile = "QustahShindoMentorDone.txt"
    local mentorDoneAt = {}
    pcall(function()
        if isfile and readfile and isfile(mentorDoneFile) then
            for name, t in readfile(mentorDoneFile):gmatch("([^\n=]+)=(%d+)") do
                mentorDoneAt[name] = tonumber(t)
            end
        end
    end)
    local function noteMentorDone(name)
        if mentorDoneAt[name] and os.time() - mentorDoneAt[name] < 12 * 3600 then return end
        mentorDoneAt[name] = os.time()
        pcall(function()
            if not writefile then return end
            local lines = {}
            for n, t in pairs(mentorDoneAt) do
                lines[#lines + 1] = n .. "=" .. t
            end
            writefile(mentorDoneFile, table.concat(lines, "\n"))
        end)
    end
    local function resetLeft(name)
        local at = mentorDoneAt[name]
        if not at then return nil end
        local left = at + 12 * 3600 - os.time()
        return left > 0 and left or nil
    end
    function hub.MentorBusy()
        return (hub.MentorPendingUntil or 0) > os.clock()
            or (farm.MentorAuto and (mentorMission() ~= nil or mentorTaskFromUI() ~= nil))
    end
    local greenScroll = "http://www.roblox.com/asset/?id=5459241648"
    if env.QustahShindoCore then
        env.QustahShindoCore.Farm, env.QustahShindoCore.Hub = farm, hub
    end -- for tests

    local function timerReady(giver) -- has the boss mission giver's cooldown finished
        local ok, txt = pcall(function()
            return giver.missiongiver.timer.time.time.Text
        end)
        return ok and (txt == "00:00" or txt == "59:59")
    end
    local function talkTo(giver)
        local mg = giver:FindFirstChild("missiongiver")
        if not (mg and mg:FindFirstChild("HumanoidRootPart") and mg:FindFirstChild("CLIENTTALK")) then return end
        tpTo(mg.HumanoidRootPart.CFrame + Vector3.new(0, -0.8, 0))
        mg.CLIENTTALK:FireServer(LocalPlayer)
    end
    -- the missions folder lists every boss; only the bosses on this map contain a "missiongiver" (the NPC you talk to)
    local bossFolders = { "bossdropmission", "sengokubossfight" }
    local function bossGivers()
        local out = {}
        for _, folderName in ipairs(bossFolders) do
            local f = workspace:FindFirstChild(folderName)
            local missions = f and f:FindFirstChild("missions")
            if missions then
                for _, g in ipairs(missions:GetChildren()) do
                    if g:FindFirstChild("missiongiver") then out[#out + 1] = g end
                end
            end
        end
        return out
    end
    local function names(list)
        local out, seen = {}, {}
        for _, g in ipairs(list) do
            if not seen[g.Name] then
                seen[g.Name] = true
                out[#out + 1] = g.Name
            end
        end
        table.sort(out)
        return out
    end
    local function greenInfo(v) -- is this a green "defeat" giver, and is it giving a mission right now
        local gm = v:FindFirstChild("Head") and v.Head:FindFirstChild("givemission")
        local typ = v:FindFirstChild("Talk") and v.Talk:FindFirstChild("typ")
        if
            not (gm and typ and typ.Value == "defeat" and gm:FindFirstChild("color") and gm.color.Image == greenScroll)
        then
            return false
        end
        return true,
            gm.Enabled and v:FindFirstChild("HumanoidRootPart") ~= nil and v:FindFirstChild("CLIENTTALK") ~= nil
    end
    local function acceptScrollQuest(alive) -- take a green scroll "defeat" mission
        local givers = workspace:FindFirstChild("missiongivers")
        if not givers or not alive() then return end
        for _, v in ipairs(givers:GetChildren()) do
            local green, open = greenInfo(v)
            if green and open then
                tpTo(v.HumanoidRootPart.CFrame + Vector3.new(0, 3, 0))
                for _ = 1, 20 do
                    if not alive() or inMission() then break end
                    v.CLIENTTALK:FireServer()
                    v.CLIENTTALK:FireServer("accept")
                    task.wait(0.1)
                    if inMission() or not alive() then break end
                end
                return true
            end
        end
    end
    local bossGiver -- giver of the boss mission currently in progress
    local lastGiver -- last boss giver, used for the safe spot
    local bossKilled = false -- did we actually kill a mob during this boss mission
    local function giverTaken(g) -- is someone else already doing this boss mission
        local p = g:FindFirstChild("position")
        local p1 = p and p:FindFirstChild("p1")
        return p1 ~= nil and p1:FindFirstChild("inmission") ~= nil
    end
    local progressAt = os.clock()
    local lastMission, lastAmount, cancelAt
    local function checkStuck(mission)
        local amount = mission and mission:FindFirstChild("amount")
        local progress = amount and amount:IsA("ValueBase") and tonumber(amount.Value)
        if progress and (not lastAmount or progress > lastAmount) then
            lastAmount, progressAt, cancelAt = progress, os.clock(), nil
        end
        if farm.StuckAfter <= 0 or os.clock() - progressAt < farm.StuckAfter then return false end
        if not cancelAt or os.clock() - cancelAt >= 5 then
            cancelAt = os.clock()
            if cancelMission() then
                notify("Auto farm", "Mission timed out; waiting for cancellation", "circle-x", "warning")
            end
        end
        return true
    end
    local function acceptFrom(list, pick, alive)
        for _, g in ipairs(list) do
            if not alive() or inMission() then return inMission() end
            local wanted = pick == "Random"
                or (type(pick) == "table" and table.find(pick, g.Name) ~= nil)
                or g.Name == pick
            if wanted and timerReady(g) and not giverTaken(g) then
                leaveSafe()
                talkTo(g)
                task.wait(1.5)
                if inMission() then
                    bossGiver, lastGiver, bossKilled, progressAt = g, g, false, os.clock()
                    return true
                end
            end
        end
    end
    -- Only this mission's mobs: those whose type appears in the mission text and are within 500 studs of the mission point.
    -- If none are found the filter is relaxed step by step (type only → distance only → everything during a boss mission).
    local function missionMobs()
        local all = npcs(true)
        local cur = currentMission()
        if not cur then return all end
        local text, _, pos = missionInfo(cur)
        local function pick(useText, useDist)
            local out = {}
            for _, v in ipairs(all) do
                local nt = v:FindFirstChild("npctype")
                local t = nt and nt:IsA("ValueBase") and nt.Value or nil
                local okText = not useText
                    or (text and type(t) == "string" and t ~= "" and text:find(t, 1, true) ~= nil)
                local okDist = not useDist or (pos and (v.HumanoidRootPart.Position - pos).Magnitude < 500)
                if okText and okDist and t ~= "Sengoku2" then out[#out + 1] = v end
            end
            return out
        end
        local list = (text and pos) and pick(true, true) or {}
        if #list == 0 and text then list = pick(true, false) end
        if #list == 0 and pos then list = pick(false, true) end
        if #list == 0 and bossGiver then list = all end
        return list
    end
    local function killMissionMobs(flagFn)
        local mission = currentMission()
        local list = missionMobs()
        if #list > 0 then leaveSafe() end
        for _, v in ipairs(list) do
            -- Keep hitting until the mob's Humanoid is removed (it died on the server) or the mission ends.
            -- Health is not checked: we set it to 0 locally so it always looks "dead", which made us leave before the boss was killed.
            while
                flagFn()
                and inMission()
                and currentMission() == mission
                and v.Parent
                and v:FindFirstChild("Humanoid")
            do
                if checkStuck(mission) then
                    leaveSafe()
                    return
                end
                pcall(attackNPC, v) -- keep the loop alive if the mob is removed mid-attack
                task.wait(0.05)
            end
            if not (v.Parent and v:FindFirstChild("Humanoid")) then
                progressAt = os.clock()
                if bossGiver then bossKilled = true end
            end
        end
        -- boss mission: the boss is really dead or cannot be hit (full susanoo) → wait at the safe spot until the mission ends.
        -- If the boss has not spawned yet, wait in place (moving away might stop it from loading at all).
        if bossGiver and flagFn() and inMission() and #missionMobs() == 0 and (bossKilled or susanooNPCs() > 0) then
            goSafe(bossGiver)
        end
    end

    local function farmAlive()
        return hub.Running and (farm.Scroll or farm.Boss)
    end
    loop("Auto farm", 0.2, function()
        if not farmAlive() then
            if SafePart or platformFixed then leaveSafe() end
            return
        end -- farm turned off: remove the safe floor
        if placeType ~= "map" or hub.ScrollBusy or hub.MentorBusy() then return end
        hub.FarmBusy = true
        local ok, err = pcall(function()
            local cur = currentMission()
            if cur ~= lastMission then
                if lastMission and not cur and not cancelAt then -- finished, not cancelled
                    farm.Session.Missions = farm.Session.Missions + 1
                    Window:Count("Missions")
                end
                lastMission, progressAt, lastAmount, cancelAt = cur, os.clock(), nil, nil
            end
            if cur then
                local _, objective = missionInfo(cur)
                if objective and objective ~= "Mission" then -- a mission type the farm cannot do
                    if cancelMission() then
                        notify("Auto farm", "Mission type '" .. objective .. "', cancelled", "circle-x", "warning")
                    end
                    task.wait(1)
                    return
                end
            end
            if inMission() and checkStuck(cur) then
                leaveSafe()
                return
            end
            if inMission() then
                killMissionMobs(farmAlive)
                return
            end
            if bossGiver and bossKilled then
                farm.Session.Bosses = farm.Session.Bosses + 1
                Window:Count("Bosses")
            end
            bossGiver, bossKilled = nil, false -- mission finished
            if
                farm.Boss
                and acceptFrom(
                    bossGivers(),
                    (farm.BossSpecific and #farm.BossSel > 0 and farm.BossSel) or "Random",
                    function()
                        return hub.Running and farm.Boss
                    end
                )
            then
                return
            end
            if hub.Running and farm.Scroll and not inMission() then
                leaveSafe()
                acceptScrollQuest(function()
                    return hub.Running and farm.Scroll
                end)
                return
            end
            -- only boss farm is on and no boss is ready: wait above the last boss until the next one
            if farm.Boss and lastGiver and lastGiver.Parent then goSafe(lastGiver) end
        end)
        hub.FarmBusy = false
        if not farmAlive() then leaveSafe() end
        if not ok then error(err, 0) end
    end)

    local autoFarmCard = QuestPage:Card({ Title = "Auto farm", Icon = "robot" })
    local function farmToggle(card, title, key, desc)
        card:Toggle({
            Title = title,
            Desc = desc,
            Flag = "farm_" .. key:lower(),
            Default = false,
            Callback = function(on)
                if on ~= farm[key] then
                    if on then
                        platformOn()
                    else
                        platformOff()
                    end
                end
                farm[key] = on
            end,
        })
    end
    farmToggle(autoFarmCard, "Green scroll farm", "Scroll", "Takes scroll quests nd does em")
    farmToggle(autoFarmCard, "Boss farm", "Boss", "Fights bosses when they're ready")
    -- (auto rank stops once your spins reach this; the amount sits on the same line)
    autoFarmCard:Toggle({
        Title = "Stop at spins",
        Desc = "Stops auto rank at this many spins",
        Flag = "rank_stop",
        Default = false,
        Callback = function(v)
            farm.RankStop = v
        end,
        Slider = {
            Flag = "rank_stopat",
            Min = 50,
            Max = 1000,
            Step = 10,
            Default = 500,
            Callback = function(v)
                farm.RankStopAt = v
            end,
        },
    })
    autoFarmCard:Spacer(6)
    local session = autoFarmCard:Metrics({ Items = { "Missions", "Bosses", "Ranks", "Farm time" } })
    -- a rank-up (or a prestige at MAX) shows as the level going back down from 1000
    local lastLevel, sessionTick = nil, os.clock()
    loop("Farm session", 1, function()
        local now = os.clock()
        if farmAlive() then farm.Session.Seconds = farm.Session.Seconds + (now - sessionTick) end
        sessionTick = now
        local s = statz()
        local lvl = s and s:FindFirstChild("lvl") and s.lvl:FindFirstChild("lvl")
        local level = lvl and tonumber(lvl.Value)
        if level and lastLevel and lastLevel >= 1000 and level < lastLevel then
            farm.Session.Ranks = farm.Session.Ranks + 1
            Window:Count("Rank-ups")
        end
        lastLevel = level or lastLevel
        local t = math.floor(farm.Session.Seconds)
        session:Set("Missions", farm.Session.Missions)
        session:Set("Bosses", farm.Session.Bosses)
        session:Set("Ranks", farm.Session.Ranks)
        session:Set("Farm time", string.format("%d:%02d", math.floor(t / 3600), math.floor(t % 3600 / 60)))
    end)
    liveStatus(autoFarmCard, "Auto Farm", function()
        if not (farm.Scroll or farm.Boss) then return nil end
        if placeType ~= "map" then return "Not on a map", "warning" end
        if hub.MentorBusy() then return "Paused · mentor", "warning" end
        if inMission() then
            if bossGiver then return bossKilled and "Boss down" or "Boss fight", "live" end
            return "In mission", "live"
        end
        if farm.Scroll then return "Taking a quest", "live" end
        return "Waiting for a boss", "warning"
    end, { Tab = "Farm" })

    local Conf = QuestPage:Card({ Title = "Farm options", Icon = "hammer-wrench", Side = "Right" })
    Conf:Toggle({
        Title = "Legacy farm mode",
        Desc = "M1 + E, stays close",
        Flag = "farm_legacy",
        Default = true,
        Callback = function(v)
            Attack.Mode = v and "Legacy (M1 + E)" or "Jutsu (E)"
        end,
    })
    Conf:Toggle({
        Title = "NPC kill aura",
        Desc = "Hits every npc near u",
        Flag = "farm_aura",
        Default = false,
        Callback = function(v)
            hub.FarmAura = v
        end,
    })

    -- Selection: Random (whichever boss is ready) or Specific (only the ticked ones; the list shows only then;
    -- with nothing ticked it works like Random)
    local function pickCard(title, icon, list, keySpecific, keySel, flagPrefix)
        local pickedCard = QuestPage:Card({ Title = title, Icon = icon })
        pickedCard:Segment({
            Title = "Selection",
            Flag = flagPrefix .. "mode",
            Items = { "Random", "Specific" },
            Default = "Random",
            Callback = function(v)
                farm[keySpecific] = v == "Specific"
            end,
        })
        local dd = pickedCard:Dropdown({
            Title = "Bosses",
            Flag = flagPrefix .. "pick",
            Items = list,
            Default = {},
            Multi = true,
            AllowNone = true,
            Search = true,
            DependsOn = { Flag = flagPrefix .. "mode", Value = "Specific", Mode = "Hide" },
            Callback = function(v)
                farm[keySel] = type(v) == "table" and v or { v }
            end,
        })
        return pickedCard, dd
    end
    local bossList = names(bossGivers())
    local BossSet, bossDD = pickCard("Boss farm", "skull", bossList, "BossSpecific", "BossSel", "farm_boss")
    local bossTotal = 0
    local bossBar = BossSet:Progress({
        Title = "Bosses on map",
        Desc = "Ready to fight",
        Value = 0,
        Max = 1,
        Format = function(v)
            return bossTotal > 0 and ("%d / %d ready"):format(v, bossTotal) or "—"
        end,
    })

    local function refreshList(dd, list, keySel, flag)
        dd:SetItems(list, true)
        local keep = {} -- drop selections that are not on this map
        for _, n in ipairs(farm[keySel]) do
            if table.find(list, n) then keep[#keep + 1] = n end
        end
        if #keep ~= #farm[keySel] then
            Window:SetFlag(flag, keep)
            farm[keySel] = keep
        end
    end
    local function refreshBosses()
        refreshList(bossDD, names(bossGivers()), "BossSel", "farm_bosspick")
    end
    -- boss counters: "ready / total" (ready = cooldown finished and nobody has taken it)
    local function updateCounts()
        local bReady, bTotal = 0, 0
        for _, g in ipairs(bossGivers()) do
            bTotal += 1
            if timerReady(g) and not giverTaken(g) then
                bReady += 1
            end
        end
        bossTotal = bTotal
        bossBar:SetMax(math.max(bTotal, 1))
        bossBar:Set(bReady)
        -- (no bosses on this map: says so instead of "Ready to fight" over an empty bar)
        bossBar:SetDesc(bTotal > 0 and "Ready to fight" or "No bosses on dis map")
    end
    pcall(updateCounts)
    cardLoop("Farm counts", BossSet, 2, updateCounts)
    -- Boss NPCs may load later (distant ones): the lists refresh by themselves when a missiongiver appears or disappears
    local pending = false
    local function queueRefresh(obj)
        if obj.Name ~= "missiongiver" or pending then return end
        pending = true
        task.delay(0.5, function()
            pending = false
            if hub.Running then pcall(refreshBosses) end
        end)
    end
    local watched = {}
    local function watchBossFolder(f)
        if watched[f] or not table.find(bossFolders, f.Name) then return end
        watched[f] = true
        hubConnect(f.DescendantAdded, queueRefresh) -- the missions folder itself may also arrive later
        hubConnect(f.DescendantRemoving, queueRefresh)
        queueRefresh({ Name = "missiongiver" })
    end
    for _, folderName in ipairs(bossFolders) do
        local f = workspace:FindFirstChild(folderName)
        if f then
            watched[f] = true
            hubConnect(f.DescendantAdded, queueRefresh)
            hubConnect(f.DescendantRemoving, queueRefresh)
        end
    end
    hubConnect(workspace.ChildAdded, watchBossFolder)

    local progression = QuestPage:Card({ Title = "Progression", Icon = "trophy", Side = "Right" })
    local growTabs = progression:Tabs({ "Rank", "Stats" })
    local levelBar = growTabs.Rank:Progress({ Title = "Level", Value = 0, Max = 1000 })
    growTabs.Rank:Toggle({
        Title = "Auto rank",
        Desc = "Ranks up at lvl 1000",
        Flag = "rank_on",
        Default = false,
        Callback = function(v)
            farm.AutoRank = v
        end,
    })
    growTabs.Rank:Toggle({
        Title = "Rank up after MAX",
        Desc = "Prestiges once ur rank is maxed",
        Flag = "rank_max",
        Default = false,
        Callback = function(v)
            farm.RankAfterMax = v
        end,
    })
    growTabs.Rank:Toggle({
        Title = "Use RELL coins",
        Desc = "Spends RELL coins on da prestige",
        Flag = "rank_rc",
        Default = false,
        Callback = function(v)
            farm.RankRC = v
        end,
    })
    growTabs.Stats:Dropdown({
        Title = "Stats",
        Flag = "farm_stats",
        Multi = true,
        Items = { "chakra", "ninjutsu", "taijutsu", "health" },
        Default = {},
        Callback = function(list)
            farm.Stats = type(list) == "table" and list or {}
        end,
    })
    local pointsInfo = growTabs.Stats:Info({ Title = "Points", Value = "-" })
    local function statPoints()
        local s = statz()
        local pts = s and s:FindFirstChild("mastery") and s.mastery:FindFirstChild("points")
        return pts and tonumber(pts.Value) or nil
    end
    local function level()
        local s = statz()
        local lvl = s and s:FindFirstChild("lvl") and s.lvl:FindFirstChild("lvl")
        return lvl and tonumber(lvl.Value) or nil
    end
    loop(
        "Progression",
        1,
        whenVisible(progression.frame, function()
            levelBar:Set(math.min(level() or 0, 1000))
            local points = statPoints()
            pointsInfo:Set(points and tostring(points) or "-")
        end)
    )
    liveStatus(progression, "Progression", function()
        local lvl = level()
        if farm.AutoRank then
            if not lvl then return "No stats", "warning" end
            return "Lv " .. lvl .. " / 1000", "live"
        end
        if #farm.Stats > 0 then
            local points = statPoints() or 0
            if points > 0 then return points .. " points", "live" end
            return "No points", "warning"
        end
        return nil
    end)
    loop("Auto rank", 0.3, function()
        local s = statz()
        if not (farm.AutoRank and s) then return end
        local spins = s:FindFirstChild("spins")
        if farm.RankStop and spins and spins.Value >= farm.RankStopAt then
            Window:SetFlag("rank_on", false)
            notify("Auto rank", "Spin target reached, stopped", "crown")
            return
        end
        if farm.RankRC then
            if rellCoinOut() then
                Window:SetFlag("rank_rc", false)
                notify("Auto rank", "Out of RELL Coins", "triangle-alert", "warning")
            else
                fire("maxlvlpres2")
            end
        end
        local lvl = s:FindFirstChild("lvl") and s.lvl:FindFirstChild("lvl")
        if lvl and lvl.Value >= 1000 then fire(farm.RankAfterMax and "maxlvlpres" or "rankup") end
    end)

    loop("Auto stats", 0.25, function()
        if #farm.Stats == 0 then return end
        local s = statz()
        local pts = s and s:FindFirstChild("mastery") and s.mastery:FindFirstChild("points")
        if pts and pts.Value > 0 then
            for _, stat in ipairs(farm.Stats) do
                for _, amt in ipairs({ 1, 17, 288 }) do
                    fire("addstat", stat, amt)
                end
            end
        end
    end)
    if placeType ~= "map" then
        QuestPage:Warning("Missions only work on a map (now: " .. placeName() .. ").", { Level = "info" })
    end

    -- the Daily page's cards, in the order they stand: Auto daily left; Daily tracker, then Mentor right
    local autoDailyCard = DailyPage:Card({ Title = "Auto daily", Icon = "calendar", Side = "Left" })
    local trackerCard = DailyPage:Card({ Title = "Daily tracker", Icon = "list-checks", Side = "Right" })

    ----- Mentor -----
    local mentors = { "Narumaki", "Jiso Seishin", "Shindai Akuma", "Ryuji Kenichi", "Bruce Kenichi" }
    do
        -- (one card, under the Daily tracker: titled with your mentor's name)
        local mentorCard = DailyPage:Card({ Title = "Mentor", Icon = "graduation-cap", Side = "Right" })
        local mentorTabs = mentorCard:Tabs({ "Auto", "Kenjutsu" })
        -- Auto mentor: takes your mentor's next training when none is running and does it (push-ups, tree jumps, accuracy,
        -- deflecting). The fifth (boss) runs on the boss map without the menu; see "Mentor boss (headless)" at the top.
        mentorTabs.Auto:Toggle({
            Title = "Auto mentor",
            Desc = "Takes da mentor missions nd does em",
            Flag = "mt_auto",
            Default = false,
            Callback = function(v)
                farm.MentorAuto = v
                if not v then
                    farm.MentorTask, hub.MentorPendingUntil = nil, nil
                end
                pcall(function()
                    if v then
                        writefile(mentorAutoFile, "1")
                        queueHub("mentor")
                    elseif isfile(mentorAutoFile) then
                        delfile(mentorAutoFile)
                    end
                end)
                if not v and hubQueue.owners.mentor then hubQueue.drop("mentor") end
            end,
        })
        local todayBar = mentorTabs.Auto:Progress({ Title = "Today", Steps = 5, Value = 0 })

        -- Kenjutsu: each slot trains its style up to 5 (statz.genkailevel["<style>trainer"].exp), as the game's own Train
        -- buttons check; slot 2 needs the second kenjutsu slot (statz.unlocked.kenjutsuslot2)
        local kenjutsu = {}
        function kenjutsu.training(slot)
            local st = statz()
            local style = st and st:FindFirstChild(slot == 2 and "breathingstyle2" or "breathingstyle")
            local code = style and style.Value or ""
            if code == "" then return nil end
            local levels = st:FindFirstChild("genkailevel")
            local trainer = levels and levels:FindFirstChild(code .. "trainer")
            local exp, maxExp = trainer and trainer:FindFirstChild("exp"), trainer and trainer:FindFirstChild("maxexp")
            return code, exp and tonumber(exp.Value) or 0, maxExp and tonumber(maxExp.Value) or 5
        end
        function kenjutsu.label(code)
            local aj = ReplicatedStorage:FindFirstChild("alljutsu")
            local styles = aj and aj:FindFirstChild("ALLKENSTYLES")
            return labelFor(code, styles and styles:FindFirstChild(code))
        end
        function kenjutsu.train(slot)
            local code, exp = kenjutsu.training(slot)
            if not code then return notify("Kenjutsu", "No kenjutsu in slot " .. slot, "triangle-alert", "warning") end
            if exp >= 5 then
                return notify("Kenjutsu", kenjutsu.label(code) .. " is already maxed", "triangle-alert", "warning")
            end
            fire(slot == 2 and "trainkenmaster2" or "trainkenmaster")
        end
        function kenjutsu.hasSecond()
            local st = statz()
            return st and st:FindFirstChild("unlocked") and st.unlocked:FindFirstChild("kenjutsuslot2") ~= nil
        end
        kenjutsu.bars = {
            mentorTabs.Kenjutsu:Progress({ Title = "Kenjutsu", Steps = 5, Value = 0 }),
            mentorTabs.Kenjutsu:Progress({ Title = "Kenjutsu 2", Steps = 5, Value = 0 }),
        }
        local trainRow = mentorTabs.Kenjutsu:Row()
        trainRow:Button({
            Title = "Train 1",
            Callback = function()
                kenjutsu.train(1)
            end,
        })
        kenjutsu.button2 = trainRow:Button({
            Title = "Train 2",
            Callback = function()
                kenjutsu.train(2)
            end,
        })

        local taskNames = {
            punch = "Push-ups",
            tree = "Tree jumps",
            shoot = "Accuracy",
            deflect = "Deflecting",
            boss = "Sensei fight",
        }
        local function clock(seconds)
            return string.format("%d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
        end
        local mentorStatus, refreshMentor -- (what Auto mentor is doing: written in the Next row, see refreshMentor)
        liveStatus(mentorCard, "Mentor", function()
            if not farm.MentorAuto then return nil end
            local running, _, starting = mentorMission()
            if running and starting then return taskNames[running] .. " soon", "accent" end
            local current = farm.MentorTask or running or mentorTaskFromUI()
            if current then return taskNames[current] or tostring(current), "live" end
            if (hub.MentorPendingUntil or 0) > os.clock() then return "Taking a mission", "live" end
            local mine = myMentor()
            local _, why = mentorNext(mine)
            if why == "maxed" then return "Mentor maxed", "muted" end
            if why == "done" then return "Done today", "muted" end
            if hub.MentorElsewhere then return "Mentor on another map", "warning" end
            return "Waiting for a mission", "warning"
        end, {
            Tab = "Farm",
            Show = function(text)
                mentorStatus = text
                if refreshMentor then refreshMentor() end
            end,
        })
        local missionNote = "" -- time left, or "Starting in 7s" (after the numbers)
        local missionActive = false
        local missionBar = mentorTabs.Auto:Progress({
            Title = "Current mission",
            Value = 0,
            Max = 1,
            Format = function(value, maxValue)
                if not missionActive then return "No mission" end
                return tostring(value)
                    .. " / "
                    .. tostring(maxValue)
                    .. (missionNote ~= "" and (" · " .. missionNote) or "")
            end,
        })
        local nextRow = mentorTabs.Auto:Info({ Title = "Next", Value = "-" })
        mentorTabs.Auto:Button({
            Title = "Go to mentor",
            Style = "Primary",
            Callback = function()
                local sensei = workspace:FindFirstChild("sensei")
                if sensei and sensei:FindFirstChild("missions") then
                    -- your own mentor first (only it trains you), else the one on this map
                    local mine = myMentor()
                    local order = { mine }
                    for _, name in ipairs(mentors) do
                        if name ~= mine then order[#order + 1] = name end
                    end
                    for _, name in ipairs(order) do
                        local g = sensei.missions:FindFirstChild(name)
                        if g then
                            talkTo(g)
                            return notify("Mentor", name .. " talked to", "graduation-cap")
                        end
                    end
                    if mine then return notify("Mentor", mine .. " is not on this map", "triangle-alert", "warning") end
                end
                local ken = workspace:FindFirstChild("Ken Mentor")
                if ken and ken:FindFirstChild("HumanoidRootPart") then
                    tpTo(ken.HumanoidRootPart.CFrame + Vector3.new(-6, 4, 0))
                    return notify("Mentor", "Went to Ken Mentor", "graduation-cap")
                end
                notify("Mentor", "No mentor on this map", "triangle-alert", "warning")
            end,
        })
        -- the running training: min / max (the server's count), time left in s, and its "Starting in" text while it counts down
        local function missionAmounts()
            local task, mission, starting = mentorMission()
            if not task then return nil end
            local function num(n)
                local o = mission:FindFirstChild(n)
                return o and tonumber(o.Value)
            end
            local amount, maxAmount, timeLeft = num("min") or 0, num("max") or 0, num("time")
            if maxAmount <= 0 then return nil end
            local text = mission:FindFirstChild("text")
            missionNote = starting and tostring(text.Value)
                or (timeLeft and string.format("%d:%02d left", math.floor(timeLeft / 60), timeLeft % 60) or "")
            return amount, maxAmount, task
        end
        function refreshMentor()
            local mine = myMentor()
            mentorCard:SetTitle(mine or "Mentor")
            local nextTask, why, today = mentorNext(mine)
            today = today or 0
            if why == "done" or today >= 5 then noteMentorDone(mine) end
            todayBar:Set(math.min(today, 5))
            todayBar:SetColor(today >= 5 and "live" or nil)
            local left = mine and resetLeft(mine)
            -- one row: "Next  Accuracy (3/5)", with Auto mentor on "Now  Waiting for a mission · Accuracy (3/5)", and
            -- once today's five are done "Done today · resets in ~6:12"
            local upNext = "-"
            if why == "maxed" then
                upNext = "Maxed out"
            elseif why == "done" or today >= 5 then
                upNext = "Done today" .. (left and (" · resets in ~" .. clock(left)) or "")
            elseif nextTask then
                upNext = taskNames[nextTask] .. " (" .. (today + 1) .. "/5)"
            end
            local busy = mentorStatus ~= nil and why ~= "maxed" and why ~= "done" and today < 5
            nextRow:SetTitle(busy and "Now" or "Next")
            nextRow:Set(busy and (mentorStatus .. (nextTask and (" · " .. upNext) or "")) or upNext)
            local amount, maxAmount, task = missionAmounts()
            missionActive = amount ~= nil
            missionBar:SetVisible(missionActive) -- (only while a training runs)
            missionBar:SetTitle(task and taskNames[task] or "Current mission")
            missionBar:SetMax(amount and maxAmount or 1)
            missionBar:Set(amount or 0)
            -- Kenjutsu: one bar per slot, titled with its style; the second only with the second slot
            local second = kenjutsu.hasSecond()
            kenjutsu.button2:SetVisible(second)
            kenjutsu.bars[2]:SetVisible(second)
            for slot, bar in ipairs(kenjutsu.bars) do
                local code, exp = kenjutsu.training(slot)
                bar:SetTitle(code and kenjutsu.label(code) or ("Kenjutsu" .. (slot == 2 and " 2" or "") .. " · none"))
                bar:Set(code and math.min(exp, 5) or 0)
                bar:SetColor(code and exp >= 5 and "live" or nil)
            end
        end
        refreshMentor()
        loop("Mentor progress", 1, whenVisible(mentorCard.frame, refreshMentor))
    end
    -- a task runs when its toggle is on or Auto mentor picked it
    local function doing(task)
        return farm.MentorTask == task
    end
    -- where the kunai targets stand, from each map's mentor
    local kunaiSpots = {
        [5451398863] = { "Narumaki", Vector3.new(-22, 0, -45) },
        [6901575446] = { "Jiso Seishin", Vector3.new(50, 0, 10) },
        [5451401540] = { "Shindai Akuma", Vector3.new(-100, 7, -170) },
        [5431071837] = { "Ryuji Kenichi", Vector3.new(0, 320, -300) },
    }
    local function mentorGiver(name)
        local sensei = workspace:FindFirstChild("sensei")
        local g = sensei and sensei:FindFirstChild("missions") and sensei.missions:FindFirstChild(name)
        return g and g:FindFirstChild("missiongiver") and g.missiongiver:FindFirstChild("HumanoidRootPart") and g
    end
    local lastSpotTp = 0
    local function toKunaiSpot() -- every 5 s, as the game moves you away after a throw
        local spot = kunaiSpots[game.PlaceId]
        local g = spot and mentorGiver(spot[1])
        if g and os.clock() - lastSpotTp > 5 then
            lastSpotTp = os.clock()
            tpTo(g.missiongiver.HumanoidRootPart.CFrame + spot[2])
        end
    end
    local function aimAtKunai()
        local mine = workspace.Terrain:FindFirstChild(LocalPlayer.Name)
        local aim = mine and mine:FindFirstChild("kunaiaim")
        if aim then lookAt(aim.Position) end
    end
    local lastTalk = 0
    loop("Auto mentor", 0.25, function()
        if not farm.MentorAuto then return end
        if placeType == "bossbattle" then
            farm.MentorTask = "boss"
            return
        end
        -- a training running: its task from the mission itself (nothing done while it counts down to the start)
        local running, _, starting = mentorMission()
        if running then
            farm.MentorTask = not starting and running or nil
            return
        end
        local m = missionUI()
        if m and m.Visible and mentorTaskFromUI() then
            farm.MentorTask = mentorTaskFromUI()
            return
        end
        farm.MentorTask = nil
        if hub.FarmBusy or hub.ScrollBusy or inMission() then return end
        -- no training: ask your mentor for the next one, unless today's five are done or the mentor is maxed
        local mine = myMentor()
        local _, why, today = mentorNext(mine)
        if why == "maxed" then return end
        if why == "done" then
            noteMentorDone(mine)
            return
        end
        local g = mine and mentorGiver(mine)
        if not g and not mine then -- no mentor yet: this map's one
            for _, name in ipairs(mentors) do
                g = mentorGiver(name)
                if g then break end
            end
        end
        hub.MentorElsewhere = mine ~= nil and g == nil
        if not g then return end
        if os.clock() - lastTalk < 3 then return end
        lastTalk = os.clock()
        leaveSafe()
        hub.MentorPendingUntil = os.clock() + 3
        talkTo(g)
        if today == 4 and os.clock() - (hub.MentorFightNote or -60) > 60 then
            hub.MentorFightNote = os.clock()
            notify("Mentor", "Sensei fight (5/5): the game takes u there", "graduation-cap")
        end
    end)
    loop("Mentor", 0.05, function()
        if hub.FarmBusy or hub.ScrollBusy then return end
        local shoot, deflect = doing("shoot"), doing("deflect")
        if shoot or deflect then
            toKunaiSpot()
            aimAtKunai() -- deflecting: face the kunai; accuracy: face and throw
        end
        if doing("punch") or farm.PunchD or shoot then combat("mouse1", true) end
        if doing("tree") or farm.TreeD then combat("takemovement2") end
        if doing("boss") then -- the sensei fight, when the menu is open there
            local target
            local folder = workspace:FindFirstChild("npc")
            for _, v in ipairs(folder and folder:GetChildren() or {}) do
                local hum, root = v:FindFirstChild("Humanoid"), v:FindFirstChild("HumanoidRootPart")
                if
                    v:IsA("Model")
                    and v:FindFirstChild("npctype")
                    and string.find(v.Name, "npc")
                    and hum
                    and root
                    and hum.Health > 0
                then
                    target = v
                    break
                end
            end
            if target then
                local anti = target:FindFirstChild("antiexploit")
                if anti then pcall(function()
                    anti:Destroy()
                end) end
                tpTo(target.HumanoidRootPart.CFrame * CFrame.new(0, 7, 0.3))
                lookAt(target.HumanoidRootPart.Position)
                pcall(function()
                    target.Humanoid.Health = -target.Humanoid.Health
                end)
                combat("mouse1", true)
            end
        end
    end)
    -- Auto mentor stays on across teleports while its file is there
    if isfile and pcall(isfile, mentorAutoFile) and isfile(mentorAutoFile) then
        task.defer(function()
            Window:SetFlag("mt_auto", true)
        end)
    end

    ----- Daily -----
    autoDailyCard:HeaderButton({
        Title = "Claim all",
        Callback = function() -- claims every daily and main mission
            -- a quest worth claiming: not claimed yet and, when the game says how far it is, finished (as the game's own
            -- Claim buttons check before sending)
            local function claimable(q)
                local claimed, amount, maxAmount =
                    q:FindFirstChild("claim"), q:FindFirstChild("amount"), q:FindFirstChild("maxamount")
                if claimed and claimed:IsA("BoolValue") and claimed.Value then return false end
                if amount and maxAmount and tonumber(amount.Value) and tonumber(maxAmount.Value) then
                    return amount.Value >= maxAmount.Value
                end
                return true
            end
            local st = statz()
            local m = st and st:FindFirstChild("mission")
            if m then
                for i = 1, 14 do
                    local q = m:FindFirstChild("dailyquest" .. i)
                    if q and claimable(q) then fire("claim", q) end
                end
            end
            -- every main mission the game has, the event fights (fightpain, fightforged, fightshindai...) included
            local mm = st and st:FindFirstChild("mainmission")
            if mm then
                for _, q in ipairs(mm:GetChildren()) do
                    if claimable(q) then fire("claim2", q) end
                end
            end
            notify("Missions", "Requested daily and main mission rewards", "gift")
        end,
    })
    -- toggles u turned on (Start at reset turns them on again for a new day); one the hub turns off once its daily
    -- is done stays on this list
    local dailyWanted, dailyAutoOff = {}, false
    for _, item in ipairs({
        { "M1", "Punches for da M1 daily", "dl_m1", "PunchD" },
        { "Rush", "Rushes for da rush daily", "dl_rush", "Rush" },
        { "Chi charge", "Charges chi for da daily", "dl_chi", "Chi" },
        { "Tree jumps", "Jumps for da tree daily", "dl_tree", "TreeD" },
    }) do
        autoDailyCard:Toggle({
            Title = item[1],
            Desc = item[2],
            Flag = item[3],
            Default = false,
            Callback = function(v)
                farm[item[4]] = v
                if v then
                    dailyWanted[item[3]] = true
                elseif not dailyAutoOff then
                    dailyWanted[item[3]] = nil
                end
            end,
        })
    end
    local daily = { StartAtReset = true, NotifyDone = true }
    autoDailyCard:Divider({ Title = "Schedule" })
    autoDailyCard:Toggle({
        Title = "Start at reset",
        Desc = "Turns ur toggles back on when da day resets",
        Flag = "dl_start",
        Default = true,
        Callback = function(v)
            daily.StartAtReset = v
        end,
    })
    autoDailyCard:Toggle({
        Title = "Notify when all done",
        Flag = "dl_notify",
        Default = true,
        Callback = function(v)
            daily.NotifyDone = v
        end,
    })
    -- daily quest type -> Auto daily toggle (the boss daily has no toggle: it is only tracked)
    local dailyFlags =
        { punch = "dl_m1", rush = "dl_rush", chakra = "dl_chi", treejump = "dl_tree", fightboss = "fightboss" }
    local dailyState = { dl_m1 = "PunchD", dl_rush = "Rush", dl_chi = "Chi", dl_tree = "TreeD" } -- flag -> farm field
    -- Daily Tracker: a bar per daily the game gave you (green once it is done)
    local trackerHead = trackerCard:HeaderText({ Text = "" })
    local dailyLabels =
        { punch = "M1", rush = "Rush", chakra = "Chi charge", treejump = "Tree jumps", fightboss = "Boss quest" }
    local dailyBars = {}
    local lastAmount = {}
    local dailyDone, dailyTotal = 0, 0 -- every daily on the list (Auto daily status)
    local claimAt = setmetatable({}, { __mode = "k" })
    local allDoneBefore = nil -- (nil until the first look: no "all done" notice for a day finished before the hub)
    loop("Daily schedule", 2, function()
        local st = statz()
        local m = st and st:FindFirstChild("mission")
        if not m then return end
        local reset, groups, now = false, {}, os.clock()
        for i = 1, 14 do
            local q = m:FindFirstChild("dailyquest" .. i)
            local flag = q and q:IsA("ValueBase") and dailyFlags[tostring(q.Value)]
            local bar = dailyBars[i]
            if bar then bar:SetVisible(flag ~= nil and flag ~= false) end
            if flag then
                local amount, maxAmount, claimed =
                    q:FindFirstChild("amount"), q:FindFirstChild("maxamount"), q:FindFirstChild("claim")
                local a = amount and amount:IsA("ValueBase") and tonumber(amount.Value)
                local mx = maxAmount and maxAmount:IsA("ValueBase") and tonumber(maxAmount.Value)
                local previous = lastAmount[i]
                if a ~= nil and mx and mx > 0 then
                    if previous and previous.flag == flag and a < previous.amount then reset = true end
                    lastAmount[i] = { flag = flag, amount = a }
                end
                if a ~= nil and mx and mx > 0 then
                    if not bar then -- (a bar once the game gives its numbers)
                        bar = trackerCard:Progress({ Title = dailyLabels[tostring(q.Value)], Value = 0, Max = mx })
                        dailyBars[i] = bar
                    end
                    bar:SetTitle(dailyLabels[tostring(q.Value)])
                    bar:SetMax(mx)
                    bar:Set(math.min(a, mx))
                    bar:SetColor(a >= mx and "live" or nil)
                end
                local group = groups[flag]
                if not group then
                    group = { total = 0, done = 0 }
                    groups[flag] = group
                end
                group.total += 1
                if a ~= nil and mx and mx > 0 and a >= mx then
                    group.done += 1
                    -- a finished daily is claimed (and its toggle turned off below)
                    if claimed and claimed:IsA("BoolValue") and not claimed.Value and now >= (claimAt[q] or 0) then
                        claimAt[q] = now + 6
                        fire("claim", q)
                    end
                end
            else
                lastAmount[i] = nil
            end
        end
        if reset then -- a new day: claim again, and turn ur toggles back on
            table.clear(claimAt)
            if daily.StartAtReset then
                for flag in pairs(dailyWanted) do
                    if not farm[dailyState[flag]] then Window:SetFlag(flag, true) end
                end
            end
        end
        dailyDone, dailyTotal = 0, 0
        for _, group in pairs(groups) do
            dailyDone, dailyTotal = dailyDone + group.done, dailyTotal + group.total
        end
        local allDone = dailyTotal > 0 and dailyDone >= dailyTotal
        trackerHead:Set(dailyTotal > 0 and string.format("%d / %d done", dailyDone, dailyTotal) or "")
        trackerHead:SetColor(allDone and "live" or "muted")
        if allDone and allDoneBefore == false and daily.NotifyDone then notify("Daily", "All dailies done", "check") end
        allDoneBefore = allDone
        for flag, group in pairs(groups) do
            if dailyState[flag] and farm[dailyState[flag]] == true and group.total == group.done then
                dailyAutoOff = true
                Window:SetFlag(flag, false)
                dailyAutoOff = false
            end
        end
    end)

    liveStatus(autoDailyCard, "Daily", function()
        local running = 0
        for _, field in pairs(dailyState) do
            if farm[field] then running = running + 1 end
        end
        local all = dailyTotal > 0 and dailyDone >= dailyTotal
        if running == 0 then return all and "All done" or nil end
        return string.format("%d / %d done", dailyDone, dailyTotal), "live"
    end, { Tab = "Farm" })
    loop("Daily", 0.05, function()
        if hub.FarmBusy or hub.ScrollBusy then return end
        if farm.Rush then combat("rushw") end
        if farm.Chi then
            combat("key", "c")
            combat("key", "cend")
        end
    end)
end

----- Farm › Scrolls -----
-- Timed scrolls: the moves of the game's own Sub Abilities and Weapons menus (Main.ingame.Menu.JutsuTab / WeaponsTab
-- .<code>, in PlayerGui or ReplicatedStorage); bloodline stages and the rest are left out. The game keeps each scroll's spawn in
-- workspace.GLOBALTIME.clienttell.<code>: its time (Value "hh:mm", once AM and once PM), location and rarity; only the
-- timed ones are listed (the ones with no time drop from a boss). GLOBALTIME.globalesttime is the game's own clock
-- (12-hour, no AM/PM; the menu's "EST" text shows the same value). A spawned scroll stays 25 minutes or until the next
-- full hour, whichever comes first (the wiki's spawn list); the ones already over in the current 12-hour round go to
-- their own tab (Passed). Names come from REALNAME (of the code, or of it without its BOSSDROP / unlock part), and
-- "have it" from statz.unlocked (the code, <code>scroll for a scroll picked up, or the code without its BOSSDROP /
-- unlock part). One wide card: Timed / Passed as tables (a dot per row: green out now, orange within 5 minutes, grey
-- later; red in Passed) and Settings: the rarity / map / category filters (the menu's sections), "My time" (the times
-- in the PC's own clock, worked out from how far each one is from the game's clock) nd the notice, the scroll snipe
-- (its loop sits with the Shindo farm code below); the game's clock and how many u own sit in the title row. The "!"
-- shows what a move needs (alljutsu.<code>.stats / Story).
do
    local ScrollPage = Tabs.Farm:Page("Scrolls")
    local scrolls = {
        HideOwned = true,
        Notify = false,
        NotifyBefore = 5,
        Life = 25,
        Told = {},
        MyTime = false,
        MinRarity = 0,
        Maps = {},
        Categories = {},
    }
    -- minutes a scroll spawned at `at` (minutes into the round) stays: 25, cut short at the next full hour
    local function lifeOf(at)
        local toHour = 60 - at % 60
        return math.min(scrolls.Life, toHour)
    end
    -- minutes into the round -> "hh:mm" as the game writes it
    local function clockOf(m)
        m = math.floor(m + 0.5) % 720
        local h = math.floor(m / 60)
        return string.format("%02d:%02d", h == 0 and 12 or h, m % 60)
    end

    local function timeFolder()
        return workspace:FindFirstChild("GLOBALTIME")
    end
    -- minutes into the game's 12-hour cycle, or nil before the clock is there
    local function clockMinutes()
        local g = timeFolder()
        local v = g and g:FindFirstChild("globalesttime")
        local h, m, sec = tostring(v and v.Value or ""):match("^(%d+):(%d+):?(%d*)")
        if not h then return nil end
        return (tonumber(h) % 12) * 60 + tonumber(m) + (tonumber(sec) or 0) / 60
    end
    local function shortPlace(location)
        local text = tostring(location or ""):gsub("^%[RPG%]%s*", ""):gsub("^Village:%s*", ""):gsub("%s+$", "")
        return text
    end
    -- the move a spawn entry stands for: BOSSDROPrasentoss -> rasentoss, firebendingunlock -> firebending
    local function baseCode(code)
        local base = code:gsub("^BOSSDROP", ""):gsub("unlock$", "")
        return base ~= "" and base or code
    end
    -- the game's menu tabs with timed scrolls (Sub Abilities, Weapons): the player's copy, else the original in
    -- ReplicatedStorage.Main
    local function menuTab(root, name)
        local main = root and root:FindFirstChild("Main")
        local ingame = main and main:FindFirstChild("ingame")
        local menu = ingame and ingame:FindFirstChild("Menu")
        return menu and menu:FindFirstChild(name)
    end
    local function gameTab(name)
        return menuTab(LocalPlayer:FindFirstChildOfClass("PlayerGui"), name) or menuTab(ReplicatedStorage, name)
    end
    local function subMenu()
        return gameTab("JutsuTab")
    end
    -- the menu's button for a spawn entry (for the code, or the move it stands for); a hidden button is a move the
    -- game has taken out, so it does not count, except the five Kendo Arts moves (hidden, still in the game: see
    -- Kendo Arts below)
    local kendoCodes = { "swordair", "swordflame", "swordliquid", "swordshock", "swordstone" }
    local function subButton(code)
        for _, name in ipairs({ "JutsuTab", "WeaponsTab" }) do
            local tab = gameTab(name)
            local button = tab and (tab:FindFirstChild(code) or tab:FindFirstChild(baseCode(code)))
            if button and button:IsA("GuiObject") and (button.Visible or table.find(kendoCodes, button.Name)) then
                return button, tab
            end
        end
        return nil
    end
    local function owned(code)
        local st = statz()
        local u = st and st:FindFirstChild("unlocked")
        if not u then return false end
        local base = baseCode(code)
        return u:FindFirstChild(code) ~= nil
            or u:FindFirstChild(code .. "scroll") ~= nil
            or (base ~= code and (u:FindFirstChild(base) ~= nil or u:FindFirstChild(base .. "scroll") ~= nil))
    end
    hub.ScrollOwned = owned -- (the snipe loop asks it too, so it never goes for one u have)
    -- a spawned scroll's part to click, when it is out (Y -1000..2000; stored copies sit outside): its "sh"; under
    -- GLOBALTIME any clickable part, however deep (weapon spawns like SL2kiba are built differently)
    local skipFolders = { clienttell = true, DOSPAWM = true }
    function hub.ScrollPart(v, deep)
        if skipFolders[v.Name] then return nil end
        local part = v:IsA("Model") and v:FindFirstChild("sh")
        if not (part and part:IsA("BasePart")) and deep then
            local cd = v:FindFirstChildWhichIsA("ClickDetector", true)
            part = cd and cd.Parent
        end
        if not (part and part:IsA("BasePart")) then return nil end
        return (part.Position.Y > -1000 and part.Position.Y < 2000) and part or nil
    end
    -- the entry with the display name: a direct child of alljutsu, else one nested deeper (weapons and kenjutsu
    -- styles sit in sub-folders), for the code or else the move it stands for; the deep lookup is indexed once and
    -- redone only for a name it did not have
    local deep
    local deepWatched
    local function entryOf(aj, name)
        local inst = aj:FindFirstChild(name)
        if realName(inst) then return inst end
        -- (built once and again only when a name comes in: alljutsu is thousands of parts, and names it never has,
        -- weapons, are asked every refresh)
        if deepWatched ~= aj then
            deepWatched, deep = aj, nil
            hubConnect(aj.DescendantAdded, function(d)
                if d.Name == "REALNAME" then deep = nil end
            end)
        end
        if not deep then
            deep = {}
            for _, d in ipairs(aj:GetDescendants()) do
                if d.Name == "REALNAME" and d.Parent and deep[d.Parent.Name] == nil then
                    deep[d.Parent.Name] = d.Parent
                end
            end
        end
        return deep[name] or nil
    end
    -- (two moves can share a name: demondeath and demondeathhalloween2 are both "Reaper Spirit", owned apart; the
    -- Halloween one gets it said)
    -- a weapon's name: ReplicatedStorage.saber.powers.<code>.REALNAME (or realname), as the game's Weapons menu reads it
    local function weaponName(code)
        local saber = ReplicatedStorage:FindFirstChild("saber")
        local powers = saber and saber:FindFirstChild("powers")
        local entry = powers and powers:FindFirstChild(code)
        local lower = entry and entry:FindFirstChild("realname")
        return realName(entry) or (lower and type(lower.Value) == "string" and lower.Value ~= "" and lower.Value) or nil
    end
    local function nameOf(code)
        local aj = ReplicatedStorage:FindFirstChild("alljutsu")
        local base = baseCode(code)
        -- the menu the scroll is in says where its name is (a sub ability and a weapon can share a code)
        local _, tab = subButton(code)
        local weapon = tab and tab.Name == "WeaponsTab"
        local move = aj and realName(entryOf(aj, code) or (base ~= code and entryOf(aj, base)) or nil)
        local name = (weapon and weaponName(code))
            or move
            or weaponName(code)
            or (base ~= code and weaponName(base))
            or code
        if name ~= code and code:lower():find("halloween") and not name:lower():find("halloween") then
            name = name .. " (Halloween)"
        end
        return name
    end
    hub.ScrollName = nameOf -- (the snipe loop's notices)
    -- the menu's sections ([Taijutsu-Arts], [Summoning]...): each button belongs to the header above it, by the menu's
    -- order (LayoutOrder under a layout, else the position); worked out again when the menu's children change
    local sectionsOf = {} -- [tab] = { count, at, sections }
    local function categoryOf(code)
        local _, tab = subButton(code)
        if not tab then return nil end
        local cached = sectionsOf[tab]
        -- (the menu's children are counted again at most every 2 s, not once per scroll: it has hundreds)
        local children = (not cached or os.clock() - cached.at > 2) and tab:GetChildren()
        if cached and children and cached.count == #children then cached.at = os.clock() end
        if not cached or (children and cached.count ~= #children) then
            cached = { count = #children, at = os.clock(), sections = {} }
            sectionsOf[tab] = cached
            local sections = cached.sections
            local layout = tab:FindFirstChildWhichIsA("UIGridStyleLayout")
            local items = {}
            for _, c in ipairs(children) do
                local header = c:IsA("TextLabel") and tostring(c.Text):match("^%[(.+)%]$")
                if header or c:IsA("ImageButton") then
                    local y = layout and c.LayoutOrder or (c.Position.Y.Scale * 1e6 + c.Position.Y.Offset)
                    items[#items + 1] =
                        { obj = c, header = header, y = y, x = c.Position.X.Scale * 1e6 + c.Position.X.Offset }
                end
            end
            table.sort(items, function(a, b)
                if a.y ~= b.y then return a.y < b.y end
                if (a.header ~= nil) ~= (b.header ~= nil) then return a.header ~= nil end
                return a.x < b.x
            end)
            local current
            for _, item in ipairs(items) do
                if item.header then
                    current = (item.header:gsub("%-", " "))
                else
                    sections[item.obj.Name] = current
                end
            end
        end
        local section = cached.sections[code] or cached.sections[baseCode(code)]
        return section or (tab.Name == "WeaponsTab" and "Weapons" or nil)
    end
    -- what a move needs before it can be learnt: alljutsu.<code>.stats (level, ninjutsu, taijutsu, chi, ryo) and
    -- Story (a story rank, with the village unless any village will do; "Creator" ones have none)
    local statNames = { { "lvl", "Lvl" }, { "nin", "Nin" }, { "tai", "Tai" }, { "cha", "Chi" } }
    local function thousands(n)
        local text = tostring(math.floor(n))
        repeat
            local done
            text, done = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
        until done == 0
        return text
    end
    local requirements = {}
    local function requirementsOf(code)
        if requirements[code] ~= nil then return requirements[code] or nil end
        local aj = ReplicatedStorage:FindFirstChild("alljutsu")
        local base = baseCode(code)
        local entry = aj and (entryOf(aj, code) or (base ~= code and entryOf(aj, base)) or nil)
        local parts = {}
        local stats = entry and entry:FindFirstChild("stats")
        if stats then
            for _, pair in ipairs(statNames) do
                local v = stats:FindFirstChild(pair[1])
                if v and tonumber(v.Value) and tonumber(v.Value) > 0 then
                    parts[#parts + 1] = pair[2] .. " " .. thousands(v.Value)
                end
            end
            local ryo = stats:FindFirstChild("ryo")
            if ryo and tonumber(ryo.Value) and tonumber(ryo.Value) > 0 then
                parts[#parts + 1] = thousands(ryo.Value) .. " Ryo"
            end
        end
        local story = entry and entry:FindFirstChild("Story")
        local team, rank = story and story:FindFirstChild("team"), story and story:FindFirstChild("rank")
        if team and rank and team.Value ~= "Creator" then
            parts[#parts + 1] = "Story rank "
                .. tostring(rank.Value)
                .. (team.Value ~= "All" and (" (" .. tostring(team.Value) .. ")") or "")
        end
        local text = #parts > 0 and table.concat(parts, " · ") or nil
        if entry then requirements[code] = text or false end -- (cached once the entry is there)
        return text
    end
    -- under 5 minutes in minutes and seconds ("4 min 30 sec", "45 sec"), else in minutes
    local function minutesText(m)
        m = math.max(0, m)
        if m < 5 then
            local total = math.ceil(m * 60)
            local mins, secs = math.floor(total / 60), total % 60
            if mins == 0 then return secs .. " sec" end
            return secs == 0 and (mins .. " min") or (mins .. " min " .. secs .. " sec")
        end
        m = math.floor(m + 0.5)
        if m < 60 then return m .. " min" end
        return string.format("%d h %02d min", math.floor(m / 60), m % 60)
    end

    -- the timed scrolls with when they come (or how long one stays); the ones over in this round in passed
    local function readScrolls()
        local timed, passed = {}, {}
        local g = timeFolder()
        local folder = g and g:FindFirstChild("clienttell")
        local now = clockMinutes()
        local menuThere = subMenu() ~= nil
        for _, c in ipairs(folder and folder:GetChildren() or {}) do
            -- sub abilities and weapons only (everything if the game's menu is nowhere)
            if not menuThere or subButton(c.Name) then
                local h, m = tostring(c.Value):match("^(%d+):(%d+)$")
                if h then
                    local loc, rar = c:FindFirstChild("location"), c:FindFirstChild("rarity")
                    local e =
                        { code = c.Name, place = shortPlace(loc and loc.Value), rarity = rar and tonumber(rar.Value) }
                    e.owned = owned(c.Name)
                    e.category = categoryOf(c.Name)
                    e.time, e.at = c.Value, (tonumber(h) % 12) * 60 + tonumber(m)
                    if now then
                        local since = (now - e.at) % 720
                        local life = lifeOf(e.at)
                        if since < life then
                            e.left = life - since
                        else
                            e.wait = (e.at - now) % 720
                        end
                        -- already over in this round; one early in the next round still counts when it is within the hour
                        if not e.left and e.at < now and e.wait > 60 then e.ago = since end
                    end
                    if e.ago then
                        passed[#passed + 1] = e
                    else
                        timed[#timed + 1] = e
                    end
                end
            end
        end
        -- out now first (least time left first), then by how soon
        table.sort(timed, function(a, b)
            if (a.left ~= nil) ~= (b.left ~= nil) then return a.left ~= nil end
            if a.left then return a.left < b.left end
            if a.wait and b.wait and a.wait ~= b.wait then return a.wait < b.wait end
            return a.code < b.code
        end)
        table.sort(passed, function(a, b) -- back soonest first
            if a.wait ~= b.wait then return a.wait < b.wait end
            return a.code < b.code
        end)
        return timed, now, passed
    end
    -- "HH:MM" on the PC's own clock, `offset` minutes from now
    local function localClock(offset)
        local t = os.date("*t")
        local m = math.floor(t.hour * 60 + t.min + t.sec / 60 + offset + 0.5) % 1440
        return string.format("%02d:%02d", math.floor(m / 60), m % 60)
    end
    -- a timed entry's spawn and despawn times: the game's (EST) or, with My time, the PC's
    local function timesOf(e)
        local life = lifeOf(e.at)
        if not scrolls.MyTime or not (e.left or e.wait or e.ago) then return e.time, clockOf(e.at + life) end
        local from = e.left and -(life - e.left) or (e.ago and -e.ago or e.wait)
        return localClock(from), localClock(from + life)
    end
    local rarityMin = { ["All"] = 0, ["1/6 or rarer"] = 6, ["1/8 or rarer"] = 8, ["1/10"] = 10 }
    -- the maps of the spawn list (more are added as the game names them)
    local mapNames = {
        "Blaze",
        "Dawn Hideout",
        "Dunes",
        "Dunes Village",
        "Ember",
        "Forest of Embers",
        "Great Narumaki Bridge",
        "Haze",
        "Jejunes",
        "Nimbus",
        "Obelisk",
        "Shindai Valley",
        "Tempest",
        "Training Fields",
    }
    -- the menu's sections (more are added as the menu names them)
    local categoryNames = {
        "GEN 1 Tailed",
        "GEN 2 Tailed",
        "GEN 3 Tailed",
        "Hidden Technique",
        "Illusionary",
        "Medical",
        "Mode Awakenings",
        "Race Spec",
        "Summoning",
        "Taijutsu Arts",
        "Vanishing Clones",
    }
    local function passes(e)
        if e.rarity and e.rarity < scrolls.MinRarity then return false end
        if next(scrolls.Maps) and not scrolls.Maps[e.place] then return false end
        if next(scrolls.Categories) and not scrolls.Categories[e.category or ""] then return false end
        return true
    end

    -- Sniper (filled in below): the boss scrolls (they only drop once the boss is down) are left out and marked in the
    -- lists; one table, the main chunk is near Lua's 200 locals
    local sniper = {
        boss = {
            tail1 = true,
            tail2 = true,
            tail3 = true,
            tail4 = true,
            tail5 = true,
            tail6 = true,
            tail7 = true,
            tail8 = true,
            tail9 = true,
            rabbit = true,
            santastand = true,
            snakesummoning = true,
            toadsummoning = true,
            hawksummoning = true,
            karmadunes = true,
            karmaember = true,
            karmahaze = true,
            karmaobelisk = true,
            karmanimbus = true,
        },
    }
    hub.ScrollBoss = sniper.boss -- (the snipe loop leaves these alone: a boss is fought, not clicked)
    local function listName(code)
        return nameOf(code) .. (sniper.boss[code] and " (Boss)" or "")
    end

    -- One wide card: the two lists, the sniper and the settings as tabs
    local listCard = ScrollPage:Card({ Title = "Spawns", Icon = "scroll-text", Wide = true })
    local listTabs, listTabSelect = listCard:Tabs({ "Timed", "Passed", "Sniper", "Settings" })
    local timeColumns = {
        "Item",
        { Title = "Place", Width = 0.22 },
        { Title = "Spawn Time", Width = 0.15 },
        { Title = "Despawn", Width = 0.15 },
        { Title = "Rarity", Width = 0.1 },
    }
    -- Join: a new private server of the scroll's map (a normal one without the Server Creator pass)
    local function joinRow(row)
        local private = hub.Maps.hasPass()
        local ok, why = hub.Maps.travel(row.PlaceId, private)
        local text = ok and ("Going to " .. row[2] .. (private and " (private)" or " (no pass: normal server)")) or why
        notify("Scrolls", text, "scroll-text", not ok and "warning" or nil)
    end
    local timedList = listTabs.Timed:Table({
        Height = 300,
        Search = true,
        Sortable = false,
        Columns = timeColumns,
        Empty = "No more scrolls this round",
        Actions = {
            {
                Title = "Join",
                Callback = joinRow,
                Show = function(row)
                    return row.PlaceId ~= nil and not row.Owned
                end,
            },
        },
    })
    local passedList = listTabs.Passed:Table({
        Height = 300,
        Search = true,
        Sortable = false,
        Columns = timeColumns,
        Empty = "Nothing passed yet this round",
    })

    -- Settings in sections: Filters, Times, Snipe (Teleport to spawn after only while it is on), Menu; the game's
    -- clock and the owned count sit in the card's title row
    local settings = listTabs.Settings
    local refreshLists
    settings:Divider({ Title = "Filters" })
    settings:Dropdown({
        Title = "Rarity",
        Flag = "sc_rarity",
        Default = "All",
        Items = { "All", "1/6 or rarer", "1/8 or rarer", "1/10" },
        Callback = function(v)
            scrolls.MinRarity = rarityMin[v] or 0
            if refreshLists then refreshLists() end
        end,
    })
    local mapsDrop = settings:Dropdown({
        Title = "Maps",
        Flag = "sc_maps",
        Multi = true,
        NoneText = "All maps",
        Items = mapNames,
        Callback = function(list)
            scrolls.Maps = {}
            for _, name in ipairs(type(list) == "table" and list or {}) do
                scrolls.Maps[name] = true
            end
            if refreshLists then refreshLists() end
        end,
    })
    local categoriesDrop = settings:Dropdown({
        Title = "Category",
        Flag = "sc_categories",
        Multi = true,
        NoneText = "All categories",
        Items = categoryNames,
        Callback = function(list)
            scrolls.Categories = {}
            for _, name in ipairs(type(list) == "table" and list or {}) do
                scrolls.Categories[name] = true
            end
            if refreshLists then refreshLists() end
        end,
    })
    settings:Toggle({
        Title = "Hide unlocked",
        Desc = "Leaves out da scrolls u already have",
        Flag = "sc_hideowned",
        Default = true,
        Callback = function(v)
            scrolls.HideOwned = v
            if refreshLists then refreshLists() end
        end,
    })
    settings:Divider({ Title = "Times" })
    settings:Toggle({
        Title = "My time",
        Desc = "Spawn and despawn in ur own clock instead of EST",
        Flag = "sc_mytime",
        Default = false,
        Callback = function(v)
            scrolls.MyTime = v
            if refreshLists then refreshLists() end
        end,
    })
    settings:Toggle({
        Title = "Notify before spawn",
        Desc = "For scrolls u don't have yet",
        Flag = "sc_notify",
        Default = false,
        Callback = function(v)
            scrolls.Notify = v
        end,
        Slider = {
            Flag = "sc_notifymin",
            Min = 1,
            Max = 30,
            Default = 5,
            Suffix = " min",
            Callback = function(v)
                scrolls.NotifyBefore = v
            end,
        },
    })
    -- (the snipe loop lives with the Shindo farm code below and reads hub.ScrollSnipe)
    hub.ScrollGaveUp = setmetatable({}, { __mode = "k" }) -- scrolls it clicked for 60 s without getting them
    hub.ScrollSnipe = { On = false, Spawn = true, Sniper = false } -- Sniper: on while the scroll sniper is
    settings:Divider({ Title = "Snipe" })
    settings:Toggle({
        Title = "Scroll snipe",
        Desc = "Grabs scrolls on ur map da moment they spawn",
        Flag = "sh_scroll",
        Default = false,
        Callback = function(v)
            hub.ScrollSnipe.On = v
        end,
    })
    settings:Toggle({
        Title = "Teleport to spawn after",
        Desc = "Back to spawn after a grab",
        Flag = "sh_scrollspawn",
        Default = true,
        DependsOn = { Flag = "sh_scroll", Mode = "Hide", Reason = "" },
        Callback = function(v)
            hub.ScrollSnipe.Spawn = v
        end,
    })
    -- Kendo Arts: the game hid its five element "Control" moves (swordflame, swordair...) when [Race-Spec] took
    -- the place of their section ([Kendo-Arts]); they still work for those who have them. This puts them back in the
    -- player's own copy of the Sub Abilities menu (nothing is sent), as their own section right under the first one
    -- ([Taijutsu-Arts]): the game's header cloned, the rows spaced like the menu's own, and everything below moved
    -- down to make room (the menu places each thing by hand, no layout). Their moves (alljutsu.subjutsu.<code>) have
    -- no "type" value, so the menu's Equip card shows "Type:" with nothing after it; a "Kendo" one is added to the
    -- player's copy, as Taijutsu moves have "Taijutsu". Off puts everything back as it was.
    local function kendoType(on)
        local aj = ReplicatedStorage:FindFirstChild("alljutsu")
        for _, code in ipairs(kendoCodes) do
            local move = aj and aj:FindFirstChild(code, true)
            local kind = move and move:FindFirstChild("type")
            if on and move and not kind then
                kind = Instance.new("StringValue")
                kind.Name, kind.Value = "type", "Kendo"
                kind:SetAttribute("Qustah", true)
                kind.Parent = move
            elseif not on and kind and kind:GetAttribute("Qustah") then
                kind:Destroy()
            end
        end
    end
    local kendoKept = {} -- what Kendo Arts moved -> its own Position, Visible
    local function keep(object)
        if not kendoKept[object] then kendoKept[object] = { Position = object.Position, Visible = object.Visible } end
    end
    local function kendoArts(on)
        kendoType(on)
        local tab = menuTab(LocalPlayer:FindFirstChildOfClass("PlayerGui"), "JutsuTab")
        if not tab then return end
        local header = tab:FindFirstChild("QustahKendoArts")
        if not on then
            if header then header:Destroy() end
            for _, c in ipairs(tab:GetChildren()) do
                if c.Name == "QustahKendoSlot" then c:Destroy() end
            end
            for object, kept in pairs(kendoKept) do
                if object.Parent then
                    object.Position, object.Visible = kept.Position, kept.Visible
                end
            end
            kendoKept = {}
            return
        end
        local buttons = {}
        for _, code in ipairs(kendoCodes) do
            local b = tab:FindFirstChild(code)
            if b and b:IsA("GuiObject") then buttons[#buttons + 1] = b end
        end
        if #buttons == 0 then return end
        if header then -- (in place: only show them again if the game hid them)
            for _, b in ipairs(buttons) do
                b.Visible = true
            end
            return
        end
        -- the menu's own spacing: its columns, its row step, and how far a header sits above / below its rows
        -- (a row's buttons are not all at exactly the same height, nor a column's at the same x: values closer than
        -- half a button are one row / column)
        local ys, xs, heights, widths, headers = {}, {}, {}, {}, {}
        for _, c in ipairs(tab:GetChildren()) do
            if c:IsA("ImageButton") and c.Visible and not table.find(kendoCodes, c.Name) then
                ys[#ys + 1], xs[#xs + 1] = c.Position.Y.Scale, c.Position.X.Scale
                heights[#heights + 1], widths[#widths + 1] = c.Size.Y.Scale, c.Size.X.Scale
            elseif c:IsA("TextLabel") and c.Name == "amt" and tostring(c.Text):match("^%[.+%]$") then
                headers[#headers + 1] = c
            end
        end
        if #ys == 0 or #headers < 2 then return end
        local function median(list)
            table.sort(list)
            return list[math.ceil(#list / 2)]
        end
        local function clusters(list, gap)
            table.sort(list)
            local out = {}
            for _, v in ipairs(list) do
                if not out[#out] or v - out[#out] > gap then out[#out + 1] = v end
            end
            return out
        end
        local rows = clusters(ys, median(heights) / 2)
        local columns = clusters(xs, median(widths) / 2)
        table.sort(headers, function(a, b)
            return a.Position.Y.Scale < b.Position.Y.Scale
        end)
        local step = math.huge
        for i = 2, #rows do
            step = math.min(step, rows[i] - rows[i - 1])
        end
        if step == math.huge then return end
        -- the section goes where the second header is now; it and everything below move down by the new section
        local at = headers[2].Position.Y.Scale
        local above, below = nil, nil -- the first section's last row, the next one's first
        for _, y in ipairs(rows) do
            if y < at then
                above = y
            elseif not below then
                below = y
            end
        end
        if not (above and below) then return end
        local first = below -- (its rows start where the next section's did)
        local lastRow = first + (math.ceil(#buttons / #columns) - 1) * step
        local shift = lastRow + (at - above) - at
        for _, c in ipairs(tab:GetChildren()) do
            if c:IsA("GuiObject") and not table.find(kendoCodes, c.Name) and c.Position.Y.Scale >= at - 1e-6 then
                keep(c)
                c.Position =
                    UDim2.new(c.Position.X.Scale, c.Position.X.Offset, c.Position.Y.Scale + shift, c.Position.Y.Offset)
            end
        end
        header = headers[1]:Clone()
        header.Name = "QustahKendoArts"
        header.Text = "[Kendo-Arts]"
        header.Position = UDim2.new(headers[1].Position.X.Scale, headers[1].Position.X.Offset, at, 0)
        header.Parent = tab
        local function slot(i)
            return UDim2.new(columns[(i - 1) % #columns + 1], 0, first + math.floor((i - 1) / #columns) * step, 0)
        end
        for i, b in ipairs(buttons) do
            keep(b)
            b.Position = slot(i)
            b.Visible = true
        end
        -- two of the menu's own empty slots ("num") after the last move, as its other sections have
        local empty = tab:FindFirstChild("num")
        if empty then
            for i = #buttons + 1, math.min(#buttons + 2, math.ceil(#buttons / #columns) * #columns) do
                local filler = empty:Clone()
                filler.Name = "QustahKendoSlot"
                filler.Position = slot(i)
                filler.Visible = true
                filler.Parent = tab
            end
        end
    end
    local controlOn = true -- (the toggle's default)
    settings:Divider({ Title = "Menu" })
    settings:Toggle({
        Title = "Kendo Arts in menu",
        Desc = "Shows da hidden Control moves under [Kendo-Arts]",
        Flag = "sc_kendoarts",
        Default = true,
        Callback = function(v)
            controlOn = v
            pcall(kendoArts, v)
        end,
    })
    -- (the menu comes back with each respawn: put them back in)
    loop("Kendo Arts", 3, function()
        if controlOn then kendoArts(true) end
    end)
    hub.Cleanup[#hub.Cleanup + 1] = function()
        pcall(kendoArts, false)
    end
    local headInfo = listCard:HeaderText({ Text = "", Color = "muted" })

    function refreshLists()
        local timed, now, passed = readScrolls()
        local have, all = 0, 0
        for _, list in ipairs({ timed, passed }) do
            for _, e in ipairs(list) do
                all = all + 1
                if e.owned then have = have + 1 end
            end
        end
        local owned = all > 0 and (have .. " / " .. all .. " owned") or ""
        headInfo:Set(now and (clockOf(now) .. (owned ~= "" and (" · " .. owned) or "")) or owned)
        -- a map the list above does not know yet joins the dropdown
        local added = false
        for _, list in ipairs({ timed, passed }) do
            for _, e in ipairs(list) do
                if e.place ~= "" and not table.find(mapNames, e.place) then
                    mapNames[#mapNames + 1] = e.place
                    added = true
                end
            end
        end
        if added then
            table.sort(mapNames)
            mapsDrop:Refresh(mapNames)
        end
        local addedCategory = false
        for _, list in ipairs({ timed, passed }) do
            for _, e in ipairs(list) do
                if e.category and not table.find(categoryNames, e.category) then
                    categoryNames[#categoryNames + 1] = e.category
                    addedCategory = true
                end
            end
        end
        if addedCategory then
            table.sort(categoryNames)
            categoriesDrop:Refresh(categoryNames)
        end
        local function rows(list, row)
            local out = {}
            for _, e in ipairs(list) do
                if not (scrolls.HideOwned and e.owned) and passes(e) then out[#out + 1] = row(e) end
            end
            return out
        end
        timedList:SetItems(rows(timed, function(e)
            local dot = e.left and "live" or ((e.wait or 99) <= 5 and "warning" or "muted")
            local spawn, despawn = timesOf(e)
            return {
                listName(e.code),
                e.place,
                spawn,
                despawn,
                e.rarity and ("1/" .. e.rarity) or "?",
                Dot = dot,
                Info = requirementsOf(e.code),
                Code = e.code,
                PlaceId = hub.Maps and hub.Maps.ids[e.place],
                Owned = e.owned,
            }
        end))
        passedList:SetItems(rows(passed, function(e)
            local spawn, despawn = timesOf(e)
            return {
                listName(e.code),
                e.place,
                spawn,
                despawn,
                e.rarity and ("1/" .. e.rarity) or "?",
                Dot = "danger",
                Info = requirementsOf(e.code),
                Code = e.code,
            }
        end))
    end
    loop("Scroll list", 5, whenVisible(listCard.frame, refreshLists))

    -- a heads-up for each scroll u don't have, NotifyBefore minutes ahead (once per spawn)
    loop("Scroll notify", 10, function()
        if not scrolls.Notify then return end
        local timed = readScrolls()
        for _, e in ipairs(timed) do
            local soon = not e.owned and e.wait ~= nil and e.wait <= scrolls.NotifyBefore
            if soon and not scrolls.Told[e.code] then
                scrolls.Told[e.code] = true
                notify(
                    "Scroll soon",
                    nameOf(e.code) .. " · " .. (e.place ~= "" and e.place or "?") .. " in " .. minutesText(e.wait),
                    "scroll-text"
                )
            elseif not soon then
                scrolls.Told[e.code] = nil -- (told again before its next spawn)
            end
        end
    end)

    -- Sniper: goes after the next timed scroll u don't have (the filters in Settings apply) on its own. It skips the
    -- boss scrolls and the maps ur level (or the Dawn pass) doesn't open, leaves for the scroll's map a few minutes
    -- before it spawns (private servers only: a new one of that map, needs the Server Creator pass) and grabs it with
    -- the snipe loop. Each server rolls its own spawns: no scroll there once it is out -> a new private server of that
    -- map while there is time, up to
    -- Max servers, then that one is left for this spawn. When several are due at once, the map with the most of them
    -- comes first. After a grab, a next one on the same map is waited for here or in a new server (Same map). The hub opens again
    -- after each teleport; the settings and the state (tries, skipped, teleport time) are kept in a file so it goes on there.
    sniper.file = "QustahShindo/sniper.json"
    sniper.cfg = {
        On = false,
        NewServer = true,
        Lead = 1,
        Dawn = false,
        MaxServers = 5,
        Target = "",
        Tries = 0,
        Skip = {},
        Travel = 60, -- seconds a teleport takes here (an average of the last ones)
        Load = 10, -- seconds from the hub open to da scroll list read (an average too)
        LeftAt = 0, -- os.time() of the last teleport, to time it once the hub is open again
    }
    sniper.run = { arrived = os.clock(), leftAt = -math.huge, grabbed = false, was = {} }
    sniper.notesSeen = setmetatable({}, { __mode = "k" }) -- [DOSPAWM note] = os.clock() it was first seen
    sniper.loading = true -- until the saved state is put back (a settings profile may flip the flags first)
    pcall(function()
        if not (isfile and isfile(sniper.file)) then return end
        local data = HttpService:JSONDecode(readfile(sniper.file))
        if type(data) ~= "table" then return end
        for k, default in pairs(sniper.cfg) do
            if type(data[k]) == type(default) then sniper.cfg[k] = data[k] end
        end
        local c = sniper.cfg
        c.Lead = math.clamp(math.floor(c.Lead), 1, 10)
        c.MaxServers = math.clamp(math.floor(c.MaxServers), 1, 15)
        c.Travel = math.clamp(c.Travel, 10, 300)
        c.Load = math.clamp(tonumber(c.Load) or 10, 0, 180)
        -- timed: from the teleport to the hub open again (only a sane one, ten minutes or less)
        local took = c.LeftAt > 0 and os.time() - c.LeftAt
        if took and took >= 5 and took <= 600 then c.Travel = math.floor(c.Travel * 0.6 + took * 0.4 + 0.5) end
        c.LeftAt = 0
        local skip = {}
        for code, v in pairs(c.Skip) do
            if type(code) == "string" and v == true then skip[code] = true end
        end
        c.Skip = skip
    end)
    sniper.fromFile = table.clone(sniper.cfg)
    function sniper.save()
        local ok = pcall(function()
            if makefolder and isfolder and not isfolder("QustahShindo") then makefolder("QustahShindo") end
            writefile(sniper.file, HttpService:JSONEncode(sniper.cfg))
        end)
        if not ok and not sniper.saveWarned then -- (once: it would go on after a teleport without its state)
            sniper.saveWarned = true
            notify(
                "Scroll sniper",
                "Can't save its state (writefile), it won't go on after a teleport",
                "scroll-text",
                "warning"
            )
        end
    end
    local sniperTab = listTabs.Sniper
    local function setting(key)
        return function(v)
            sniper.cfg[key] = v
            sniper.save()
        end
    end
    sniperTab:Toggle({
        Title = "Scroll sniper",
        Desc = "Goes after da next scroll u don't have, private servers only",
        Flag = "sn_on",
        Default = sniper.cfg.On,
        Callback = function(v)
            local c = sniper.cfg
            if v and not c.On and not sniper.loading then -- a new session (not the one restored after a teleport)
                c.Tries, c.Target, c.Skip = 0, "", {}
            end
            setting("On")(v)
            if v then
                sniper.run.done, sniper.run.passCode = nil, nil
            end
            hub.ScrollSnipe.Sniper = v
            if v then
                queueHub("sniper")
            elseif hubQueue.owners.sniper then
                hubQueue.drop("sniper")
            end
        end,
    })
    sniper.status = sniperTab:Info({ Title = "Status", Value = "Off" })
    sniperTab:Divider({ Title = "Route" })
    sniperTab:Segment({
        Title = "Same map next",
        Style = "Track",
        Flag = "sn_same",
        Default = sniper.cfg.NewServer and "New server" or "Stay here",
        Items = { "New server", "Stay here" },
        Callback = function(v)
            setting("NewServer")(v == "New server")
        end,
    })
    sniperTab:Stepper({
        Title = "Leave before spawn",
        Flag = "sn_lead",
        Min = 1,
        Max = 10,
        Default = sniper.cfg.Lead,
        Suffix = " min",
        Callback = setting("Lead"),
    })
    sniperTab:Stepper({
        Title = "Max servers per scroll",
        Desc = "Then it leaves dat spawn",
        Flag = "sn_maxservers",
        Min = 1,
        Max = 15,
        Default = sniper.cfg.MaxServers,
        Callback = setting("MaxServers"),
    })
    sniperTab:Divider({ Title = "Extras" })
    sniperTab:Toggle({
        Title = "Dawn Hideout access",
        Desc = "Lvl 1000 nd da Dawn Membership pass",
        Flag = "sn_dawn",
        Default = sniper.cfg.Dawn,
        Callback = setting("Dawn"),
    })
    hub.AfterAutoLoad = hub.AfterAutoLoad or {}
    hub.AfterAutoLoad[#hub.AfterAutoLoad + 1] = function() -- the file wins over a settings profile
        local c = sniper.fromFile
        for k, v in pairs(c) do
            sniper.cfg[k] = v
        end
        Window:SetFlag("sn_on", c.On)
        Window:SetFlag("sn_same", c.NewServer and "New server" or "Stay here")
        Window:SetFlag("sn_maxservers", c.MaxServers)
        Window:SetFlag("sn_lead", c.Lead)
        Window:SetFlag("sn_dawn", c.Dawn)
        sniper.cfg.On = c.On
        -- (the snipe loop runs on this one: setting the flag to the value it already has does not call the toggle
        -- back, so after a teleport it stayed off and the sniper only ever went to the scroll, never grabbed it)
        hub.ScrollSnipe.Sniper = c.On
        if c.On then queueHub("sniper") end -- (as the toggle does: back after a kick, a rejoin or the game's own teleport)
        sniper.loading = false
        sniper.save()
        -- after a hop with da sniper on: the hub opens on its tab, its status in sight (a normal start keeps the
        -- window where it was)
        if c.On and placeType ~= "menu" then
            task.defer(function()
                pcall(function()
                    Tabs.Farm:Select()
                    ScrollPage:Select()
                    listTabSelect:Select("Sniper")
                end)
            end)
        end
    end

    function sniper.show(text)
        local run = sniper.run
        hub.SniperMoving = text:find("^Going to") ~= nil or text:find("^Grabbing") ~= nil -- (noclip only then)
        if text ~= run.shown then
            run.shown, run.shownAt = text, os.clock()
        end
        sniper.status:Set(text)
    end
    -- a status that should change within 2 min; one still up after that is a stuck server (waiting for the next
    -- spawn, grabbing, a pass or code, none left are not)
    local stuckStates = { "Going to", "Looking for", "Reading", "Waiting for da", "Not here", "new private server" }
    function sniper.stuck()
        local run = sniper.run
        if not (run.shown and run.shownAt and os.clock() - run.shownAt > 120) then return false end
        for _, start in ipairs(stuckStates) do
            if run.shown:find(start, 1, true) then return true end
        end
        return false
    end
    -- ready once the Spawns list itself is there (the same read as the Timed / Passed tables, the game's clock with
    -- it) and has stayed the same size for 2 s, with the character and statz.unlocked in
    hubConnect(workspace.DescendantAdded, function(d)
        if d.Parent and d.Parent.Name == "DOSPAWM" then sniper.notesSeen[d] = os.clock() end
    end)
    function sniper.ready()
        local run = sniper.run
        if run.ready then return true end
        local st = statz()
        local timed, now, passed = readScrolls()
        local size = #timed + #passed
        if not (now and size > 0 and st and st:FindFirstChild("unlocked") and rootPart()) then
            run.listSize = nil
            return false
        end
        if size ~= run.listSize then
            run.listSize, run.listSince = size, os.clock()
            return false
        end
        run.ready = os.clock() - run.listSince >= 2
        if run.ready then -- (how long da game took to load here: timed into needs)
            local took = os.clock() - run.arrived
            if took <= 180 then
                sniper.cfg.Load = math.floor(sniper.cfg.Load * 0.6 + took * 0.4 + 0.5)
                sniper.save()
            end
        end
        return run.ready
    end
    -- the scroll in this server: the model named by its code, out in the map (the game keeps scroll models stored far
    -- below / above, -1000..2000 is out, as the snipe loop and DogeHub check); with `any`, else a model out under
    -- another name with the same game name, else the game's own note for it (one that came after its spawn)
    local function outModel(model)
        return model ~= nil and not hub.ScrollGaveUp[model] and hub.ScrollPart(model, model.Parent ~= workspace) ~= nil
    end
    function sniper.find(code, any)
        -- (the stored copy and the one out in the map share the name: every child is looked at, not the first)
        local folders = { workspace, workspace:FindFirstChild("GLOBALTIME") }
        for _, folder in ipairs(folders) do
            for _, model in ipairs(folder:GetChildren()) do
                if model.Name == code and outModel(model) then return model end
            end
        end
        if not any then return end
        local name = nameOf(code)
        for _, folder in ipairs(folders) do
            for _, model in ipairs(folder:GetChildren()) do
                if model.Name ~= code and outModel(model) and nameOf(model.Name) == name then return model end
            end
        end
        -- the game's own "<name> HAS SPAWNED" note for this server (GLOBALTIME.DOSPAWM, with its spot in pos): out
        -- here even before its model has reached us. Two moves can share a name (the Reaper Spirits: the notes
        -- carry the game's name without the hub's "(Halloween)"), so only a note first seen after this spawn began
        -- counts; a note there when u came in counts once
        for model in pairs(hub.ScrollGaveUp) do -- (that note is about the one it couldn't take)
            if model.Parent and nameOf(model.Name) == name then return end
        end
        local notes = folders[2] and folders[2]:FindFirstChild("DOSPAWM")
        local plain = name:gsub(" %(Halloween%)$", ""):lower()
        local began = sniper.run.spawnedAt or -math.huge
        for _, note in ipairs(notes and notes:GetChildren() or {}) do
            if note:IsA("StringValue") and note.Value:lower():find(plain, 1, true) then
                sniper.notesSeen[note] = sniper.notesSeen[note] or os.clock()
                local seen = sniper.notesSeen[note]
                if seen >= began - 5 or seen <= sniper.run.arrived + 5 then return note end
            end
        end
    end
    -- minutes a scroll must still stay for a teleport there to make sense: the teleport (as timed) and 30 s to grab
    -- minutes a scroll must still have to be worth a server: da teleport, da game's load here, 30 s to grab it
    function sniper.needs()
        return (sniper.cfg.Travel + sniper.cfg.Load + 30) / 60
    end
    -- minutes until a scroll is gone (out now or coming)
    function sniper.endsIn(e)
        return e.left or ((e.wait or 0) + lifeOf(e.at))
    end
    -- a scroll the sniper goes for at all (its map's place id), whenever it comes; else nil and why not
    function sniper.wanted(e)
        local id = hub.Maps and hub.Maps.ids[e.place]
        if e.owned then return nil, "owned" end
        if sniper.boss[e.code] then return nil, "boss" end
        if not passes(e) then return nil, "filtered" end
        if not id then return nil, "unknown map" end
        if not hub.Maps.canEnter(id) or (id == hub.Maps.ids["Dawn Hideout"] and not sniper.cfg.Dawn) then
            return nil, "locked map"
        end
        return id
    end
    -- the next scroll to go after (and its map's place id). One out in this server comes first (two can be out at
    -- once; it is grabbed before leaving). Of the ones out now or due within Leave before spawn, the map with the
    -- most of them wins (the first of the list on it); else the first of the list (out now, then the soonest).
    -- Also says whether any wanted one is left at all, this round or the next.
    function sniper.pick(again)
        local timed, now, passed = readScrolls()
        if not now then return nil, nil, true, true end -- (the game's clock is not there yet)
        local skip, was = sniper.cfg.Skip, sniper.run.was
        local first, firstId, any
        local due, skippedOut, live = {}, {}, {} -- live: every one worth going for, by map

        local why = { total = 0 } -- why the others are left out (the reason when none is left)
        for _, list in ipairs({ timed, passed }) do
            for _, e in ipairs(list) do
                if was[e.code] == false and e.owned and (e.code == sniper.run.target or hub.LastGrab == e.code) then
                    hub.LastGrab = nil
                    sniper.got(e.code)
                end
                was[e.code] = e.owned
                local _, reason = sniper.wanted(e)
                why.total = why.total + 1
                if reason then why[reason] = (why[reason] or 0) + 1 end
            end
        end
        sniper.run.why = why
        for _, e in ipairs(timed) do
            if skip[e.code] and not e.left then skip[e.code] = nil end -- its spawn is over: may be tried next time
            local id = sniper.wanted(e)
            if id then any = true end
            if id and skip[e.code] and (e.left or 0) >= sniper.needs() then skippedOut[#skippedOut + 1] = e.code end
            if id and not skip[e.code] then
                if e.left and id == game.PlaceId and sniper.find(e.code) then return e, id, true end
                if e.wait or (e.left or 0) >= sniper.needs() then -- one about to go is not worth a teleport
                    if not first then
                        first, firstId = e, id
                    end
                    live[id] = live[id] or {}
                    table.insert(live[id], e)
                    if e.left or e.wait <= sniper.cfg.Lead then due[#due + 1] = { e = e, id = id } end
                end
            end
        end
        for _, e in ipairs(passed) do
            if sniper.wanted(e) then any = true end
        end
        -- Where to go first, of the maps with one due now: the most it can get, as a route.
        --   here: what that map gives if u go now and stay (out now, or out within 10 min: waited for there)
        --   then: the best other map still worth it after that (its scrolls alive once u are done here nd got there)
        -- On a tie: more due right now, then the one gone soonest (a 15 min one before a 25 min one).
        local needs, horizon = sniper.needs(), math.max(sniper.cfg.Lead, 10)
        local function stay(id)
            local n, last = 0, 0
            for _, e in ipairs(live[id] or {}) do
                if e.left or e.wait <= horizon then
                    n, last = n + 1, math.max(last, e.wait or 0)
                end
            end
            return n, needs + last + 0.5 -- (scrolls nd minutes there, the teleport in included)
        end
        local value, dueCount = {}, {}
        for _, d in ipairs(due) do
            dueCount[d.id] = (dueCount[d.id] or 0) + 1
        end
        for id in pairs(dueCount) do
            local here, spent = stay(id)
            local after = 0
            for other, list in pairs(live) do
                if other ~= id then
                    local n = 0
                    for _, e in ipairs(list) do
                        if sniper.endsIn(e) > spent + needs then n = n + 1 end
                    end
                    after = math.max(after, n)
                end
            end
            value[id] = here + after
        end
        local best
        for _, d in ipairs(due) do
            local a, b = d.id, best and best.id
            if
                not best
                or value[a] > value[b]
                or (value[a] == value[b] and dueCount[a] > dueCount[b])
                or (value[a] == value[b] and dueCount[a] == dueCount[b] and sniper.endsIn(d.e) < sniper.endsIn(best.e))
            then
                best = d
            end
        end
        if best then return best.e, best.id, true end
        -- every one out now has had its servers but there is still time: round again from the first (better than
        -- waiting for the next spawn)
        if #skippedOut > 0 and not again then
            for _, code in ipairs(skippedOut) do
                skip[code] = nil
            end
            sniper.cfg.Tries, sniper.cfg.Target = 0, ""
            sniper.save()
            notify("Scroll sniper", "All skipped, still time: trying em again", "scroll-text")
            return sniper.pick(true)
        end
        return first, firstId, any
    end
    function sniper.got(code)
        sniper.run.grabbed = true
        notify("Scroll sniper", nameOf(code) .. " got", "scroll-text", "success")
    end
    function sniper.go(id, name, why)
        local run, c = sniper.run, sniper.cfg
        if run.target and owned(run.target) then return sniper.show("Already got " .. name .. ", not going") end
        if os.clock() - run.leftAt < 30 then return sniper.show(run.leaving) end -- a teleport is on its way
        local hop = why == "not in this server"
        if hop and c.Tries >= c.MaxServers then
            c.Skip[c.Target] = true
            sniper.save()
            notify("Scroll sniper", name .. ": not in " .. c.Tries .. " servers, skipped", "scroll-text", "warning")
            return
        end
        local ok, err = hub.Maps.travel(id, true)
        if not ok and not hub.Maps.hasPass() then
            -- the Server Creator pass comes free with the game's code (RELLGIFTsc!, in the Codes list): sent once,
            -- then it goes on as soon as the pass is there
            if not run.passCode then
                run.passCode = "sending"
                task.spawn(function()
                    run.passCode = Codes.try("RELLGIFTsc!")
                end)
            end
            if run.passCode == "sending" then return sniper.show("Entering da Server Creator code...") end
            return sniper.show("No Server Creator pass (code " .. tostring(run.passCode) .. "), waiting for it")
        end
        if not ok then return sniper.show("Can't go: " .. err) end
        if hop then c.Tries = c.Tries + 1 end -- (only a server it really went to counts)
        run.leftAt = os.clock()
        c.LeftAt = os.time()
        sniper.save()
        run.leaving = (why and (why .. ", ") or "") .. "new private server on " .. name
        sniper.show(run.leaving)
    end
    loop("Scroll sniper", 2, function()
        local run, c = sniper.run, sniper.cfg
        if not c.On then return sniper.show(run.done or "Off") end
        if placeType ~= "map" then return sniper.show("Join a map first") end
        -- the same status for 2 min where it should move on: a new server of the target's map (not one of its tries)
        if sniper.stuck() then
            local was = run.shown
            run.shownAt = os.clock()
            notify("Scroll sniper", 'Stuck on "' .. was .. '" for 2 min, new server', "scroll-text", "warning")
            return sniper.go(run.targetId or game.PlaceId, run.target and nameOf(run.target) or "dis map", "stuck")
        end
        if not sniper.ready() then return sniper.show("Waiting for da scroll list") end
        local e, id, any, noClock = sniper.pick()
        if noClock then return sniper.show("Waiting for da game's clock") end
        if not any then
            -- only once the list is surely all there (right after a teleport it fills in bit by bit) and stays so
            local why = run.why or { total = 0 }
            local parts = {}
            for _, reason in ipairs({ "owned", "boss", "filtered", "locked map", "unknown map" }) do
                if why[reason] then parts[#parts + 1] = why[reason] .. " " .. reason end
            end
            local text = "None left of " .. why.total .. (#parts > 0 and (": " .. table.concat(parts, ", ")) or "")
            if why.total < 40 or os.clock() - run.arrived < 60 then return sniper.show("Reading da scroll list...") end
            run.noneSince = run.noneSince or os.clock()
            if os.clock() - run.noneSince < 30 then return sniper.show(text) end
            run.done = text
            Window:SetFlag("sn_on", false)
            notify("Scroll sniper", text .. ", sniper off", "scroll-text", "success")
            return sniper.show(text)
        end
        run.noneSince = nil
        if not e then return sniper.show("Nothing due, waiting for da next round") end
        run.targetId = id
        if run.target ~= e.code then
            run.target, run.outSince, run.noteSince = e.code, nil, nil
        end
        run.spawnedAt = e.left and (os.clock() - (lifeOf(e.at) - e.left) * 60) or nil
        if c.Target ~= e.code then
            c.Target, c.Tries = e.code, 0
            sniper.save()
        end
        local name = nameOf(e.code) .. " · " .. e.place
        -- the snipe loop is on a scroll here (this target or another one): no teleport, no hop, no pull to a note
        -- spot until it is done
        if hub.ScrollBusy then
            local on = hub.ScrollGrabbing
            return sniper.show("Grabbing " .. ((on == nil or on == e.code) and name or nameOf(on)))
        end
        if game.PlaceId ~= id then
            if e.left or e.wait <= c.Lead then return sniper.go(id, name) end
            return sniper.show("Next: " .. name .. " in " .. minutesText(e.wait))
        end
        if e.wait then
            if run.grabbed and c.NewServer and e.wait <= c.Lead then return sniper.go(id, name, "new server") end
            return sniper.show("Here, " .. name .. " in " .. minutesText(e.wait))
        end
        -- out now: the snipe loop grabs it; not in this server -> a new one at once (the game is loaded by now, see
        -- sniper.ready; 3 s only for one that has just come out, to reach us)
        local found = sniper.find(e.code, true)
        if found and found:IsA("ValueBase") then
            -- only the game's note: its model has not reached us (too far off), so to the spot the note gives (7 studs
            -- above, as the snipe loop); the model comes in there and the snipe loop takes it
            -- (the note can stay after the scroll is gone: no model there in 20 s (it streams in once u are there) -> not here after all)
            run.noteSince = run.noteSince or os.clock()
            if os.clock() - run.noteSince < 20 then
                local spot = found:FindFirstChild("pos")
                local at = spot and spot.Value
                local root = rootPart()
                if typeof(at) == "CFrame" and root and (root.Position - at.Position).Magnitude > 60 then
                    for _ = 1, 200 do -- (a step a frame, see hub.StepTo)
                        if hub.StepTo(at + Vector3.new(0, 7, 0)) then break end
                        task.wait()
                    end
                end
                return sniper.show("Going to " .. name .. " (spawned here)")
            end
            found = nil
        end
        if found then return sniper.show("Grabbing " .. name) end
        if os.clock() - (run.takenAt or -math.huge) < 5 then -- the snipe loop saw it go, not to u: someone else has it
            run.takenAt = nil
            return sniper.go(id, name, "taken by someone else")
        end
        run.outSince = run.outSince or os.clock()
        if os.clock() - run.outSince < 3 then return sniper.show("Looking for " .. name) end
        if e.left < sniper.needs() then return sniper.show("Not here, no time for another server: " .. name) end
        sniper.go(id, name, "not in this server")
    end)
    function hub.ScrollTakenByOther()
        sniper.run.takenAt = os.clock()
    end
end

----- Spin -----
if Tabs.Spin then -- main menu only
    local Spin = Tabs.Spin
    local InfPage = Spin:Page("Inf Spin")
    local RellPage = Spin:Page("RELL")

    ----- Inf Spin -----
    local saveFile = "QustahShindo/infspin.json"
    local infSpin = {
        Elements = {},
        Bloodlines = {},
        Kenjutsu = {},
        Races = {},
        ElemSlots = { "1", "2" },
        BlSlots = { "1", "2" },
        KenSlots = { "1" },
        On = { Element = false, Bloodline = false, Kenjutsu = false, Race = false },
        ResetAt = 0,
        AutoSave = true,
        Delay = 0.25,
    }
    local savePending, saveRevision = false, 0
    local function persist(deferred) -- slider changes share one write per 0.3 s
        if not writefile then return end
        if deferred then
            if savePending then return end
            savePending, saveRevision = true, saveRevision + 1
            local revision = saveRevision
            task.delay(0.3, function()
                if savePending and saveRevision == revision then persist() end
            end)
            return
        end
        savePending, saveRevision = false, saveRevision + 1
        local ok, err = pcall(function()
            if makefolder and isfolder and not isfolder("QustahShindo") then makefolder("QustahShindo") end
            writefile(saveFile, HttpService:JSONEncode(infSpin))
        end)
        if not ok then hubError("Inf Spin save", err) end
    end
    hub.Cleanup[#hub.Cleanup + 1] = function()
        if savePending then persist() end
    end
    local fromFile -- state read from the json (restored after AutoLoad)
    pcall(function()
        if isfile and isfile(saveFile) then
            local data = HttpService:JSONDecode(readfile(saveFile))
            if type(data) ~= "table" then return end
            local clean = {}
            for k, default in pairs(infSpin) do
                local v = data[k]
                if type(v) == type(default) then
                    if k == "On" then
                        clean.On = {}
                        for name in pairs(default) do
                            clean.On[name] = v[name] == true
                        end
                    elseif type(v) == "table" then
                        clean[k] = {}
                        for _, item in ipairs(v) do
                            if type(item) == "string" then table.insert(clean[k], item) end
                        end
                    elseif type(v) ~= "number" or (v == v and math.abs(v) < math.huge) then
                        clean[k] = v
                    end
                end
            end
            if clean.Delay then clean.Delay = math.clamp(clean.Delay, 0.1, 2) end
            if clean.ResetAt then clean.ResetAt = math.clamp(math.floor(clean.ResetAt), 0, 100) end
            for k, v in pairs(clean) do
                infSpin[k] = type(v) == "table" and table.clone(v) or v
            end
            fromFile = clean
        end
    end)

    local function lists()
        local alljutsu = ReplicatedStorage:FindFirstChild("alljutsu")
        local el, kg, ken, race = {}, {}, {}, {}
        local function add(t, n, inst) -- add it to the list under its display name
            n = labelFor(n, inst)
            if not table.find(t, n) then t[#t + 1] = n end
        end
        local rare = workspace:FindFirstChild("RAREKGS")
        if alljutsu then
            if rare then -- this week's rotating limiteds
                for _, v in ipairs(rare:GetChildren()) do
                    local j = alljutsu:FindFirstChild(v.Name)
                    if v.Name ~= "KGTEMPLATE" and j and v:FindFirstChild("tim") and v.tim.Value ~= "N/A" then
                        if j:FindFirstChild("ELEMENT") then add(el, v.Name, j) end
                        if j:FindFirstChild("KG") then add(kg, v.Name, j) end
                    end
                end
            end
            for _, v in ipairs(alljutsu:GetChildren()) do
                if v:FindFirstChild("ELEMENT") and not v:FindFirstChild("limited") then add(el, v.Name, v) end
                if v:FindFirstChild("KG") and not v:FindFirstChild("cantspin") and not v:FindFirstChild("limited") then
                    add(kg, v.Name, v)
                end
            end
            local ks = alljutsu:FindFirstChild("ALLKENSTYLES")
            if ks then
                for _, v in ipairs(ks:GetChildren()) do
                    if v:FindFirstChild("BREATHINGSTYLE") and not v:FindFirstChild("limited") then
                        add(ken, v.Name, v)
                    end
                end
            end
        end
        pcall(function()
            for _, v in ipairs(mainGui().RaceCustom.Frame.ScrollingFrame:GetChildren()) do
                if v:FindFirstChild("icon") and (not v.icon:FindFirstChild("lock") or not v.icon.lock.Visible) then
                    add(race, v.Name)
                end
            end
        end)
        pcall(function()
            for dna, r in pairs({
                celestialdna = "celestial",
                snakedna = "snake",
                sharkdna = "shark",
                puppetdna = "puppet",
            }) do
                if statz().unlocked:FindFirstChild(dna) then add(race, r) end
            end
        end)
        for _, t in ipairs({ el, kg, ken, race }) do
            table.sort(t)
        end
        return el, kg, ken, race
    end
    local elementList, bloodlineList, kenjutsuList, raceList = lists()
    local function orDash(t)
        return #t > 0 and t or { "-" }
    end

    local function has(list, v)
        return v ~= nil and v ~= "" and table.find(list, v) ~= nil
    end
    local function gp(name)
        return LocalPlayer:FindFirstChild("gamepasses") and LocalPlayer.gamepasses:FindFirstChild(name) ~= nil
    end
    local function saveAndLeave()
        fire("band", "Eye")
        task.wait(1)
        if hub.Running and not env.RELL_RUNNING then fire("arenateleport", places.myHome) end
    end
    local function resetAndRejoin()
        queueHub("once")
        fire("band", "\128")
        task.wait()
        if hub.Running and not env.RELL_RUNNING then TeleportService:Teleport(game.PlaceId, LocalPlayer) end
    end

    -- single loop: for every enabled category, spin in turn until the wanted result arrives
    -- A category that is on but has an empty "Wanted" or "Slots" list is skipped.
    local categories = {
        { on = "Element", flag = "is_elem_on", wanted = "Elements", slots = "ElemSlots", label = "Elements" },
        { on = "Bloodline", flag = "is_bl_on", wanted = "Bloodlines", slots = "BlSlots", label = "Bloodlines" },
        { on = "Kenjutsu", flag = "is_ken_on", wanted = "Kenjutsu", slots = "KenSlots", label = "Kenjutsu" },
        { on = "Race", flag = "is_race_on", wanted = "Races", label = "Race" },
    }
    local function asList(v)
        return type(v) == "table" and v or {}
    end
    local function ready(c) -- enabled and the list is not empty
        if not infSpin.On[c.on] then return false end
        if #asList(infSpin[c.wanted]) == 0 then return false, "Wanted is empty" end
        if c.slots and #asList(infSpin[c.slots]) == 0 then return false, "Slots is empty" end
        return true
    end
    local warned = {}
    local function warning(key, message)
        if warned[key] == message then return end
        warned[key] = message
        notify("Inf Spin", message, "triangle-alert", "warning")
    end
    loop("Inf Spin", function()
        return tonumber(infSpin.Delay) or 0.25
    end, function()
        if placeType ~= "menu" or env.RELL_RUNNING or env.RELLOpening then return end
        local s = statz()
        if not (s and s:FindFirstChild("spins") and s:FindFirstChild("main")) then return end
        local active = {}
        for _, c in ipairs(categories) do
            local ok, why = ready(c)
            if ok then
                active[c.on] = true
                warned[c.on] = nil
            elseif why and not warned[c.on] then
                warned[c.on] = true
                notify("Inf Spin", c.label .. ": " .. why .. ", skipped", "triangle-alert", "warning")
            end
        end
        if not next(active) then return end
        local delay = tonumber(infSpin.Delay) or 0.25
        local pending, blocked, low, sent = false, false, false, false
        local function check(c, val, unlocked, cost, send, label)
            if not hub.Running or env.RELL_RUNNING or env.RELLOpening or not infSpin.On[c] then
                blocked = true
                return
            end
            if not val or not unlocked then
                blocked = true
                warning(label, label .. " slot not found or locked")
                return
            end
            warned[label] = nil
            if
                has(
                    infSpin[c == "Element" and "Elements" or c == "Bloodline" and "Bloodlines" or c == "Race" and "Races" or "Kenjutsu"],
                    val.Value
                )
            then
                return
            end
            pending = true
            if cost == 0 or s.spins.Value >= infSpin.ResetAt + cost then
                sent = cost > 0 or sent
                -- the next spin only goes once this one has come back (another result, or the spin taken): on a slow
                -- connection it would otherwise land on top of the one u wanted. No answer in 3 s: go on
                local before, had, asked = val.Value, s.spins.Value, os.clock()
                send()
                local limit = cost > 0 and 3 or 1.5
                while
                    hub.Running
                    and infSpin.On[c]
                    and val.Value == before
                    and not (cost > 0 and s.spins.Value < had)
                    and os.clock() - asked < limit
                do
                    task.wait()
                end
                task.wait(math.max(0.1, delay - (os.clock() - asked)))
            else
                low = true
            end
        end
        if active.Element then
            for _, n in ipairs(asList(infSpin.ElemSlots)) do
                local slot = "element" .. n
                check("Element", s.main:FindFirstChild(slot), (tonumber(n) or 9) <= 2 or gp(slot), 1, function()
                    fire("spin", slot)
                end, slot)
            end
        end
        if active.Bloodline then
            for _, n in ipairs(asList(infSpin.BlSlots)) do
                local slot = "kg" .. n
                check(
                    "Bloodline",
                    s.main:FindFirstChild(slot),
                    (tonumber(n) or 9) <= 2 or gp("genkai" .. n),
                    1,
                    function()
                        fire("spin", slot)
                    end,
                    slot
                )
            end
        end
        if active.Kenjutsu then
            for _, n in ipairs(asList(infSpin.KenSlots)) do
                local key = n == "1" and "breathingstyle" or "breathingstyle2"
                local unlocked = n == "1"
                    or (s:FindFirstChild("unlocked") and s.unlocked:FindFirstChild("kenjutsuslot2"))
                check("Kenjutsu", s:FindFirstChild(key), unlocked, 10, function()
                    if n == "1" then
                        fire("spinBREATHING")
                    else
                        fire("spinBREATHING", key)
                    end
                end, key)
            end
        end
        if active.Race then
            if rellCoinOut() then -- out of coins: turn off the race spin instead of firing remotes for nothing
                infSpin.On.Race = false
                Window:SetFlag("is_race_on", false)
                persist()
                notify("Inf Spin", "Out of RELL Coins, race spin stopped", "triangle-alert", "warning")
                active.Race = nil
                if not next(active) then return end
            else
                check("Race", s:FindFirstChild("race"), true, 0, function()
                    fire("spinrace")
                end, "Race")
            end
        end
        if not hub.Running or env.RELL_RUNNING or env.RELLOpening or blocked then return end
        if not pending then
            for _, c in ipairs(categories) do
                if active[c.on] then
                    infSpin.On[c.on] = false
                    Window:SetFlag(c.flag, false)
                end
            end
            persist()
            notify("Inf Spin", "Got what you wanted" .. (infSpin.AutoSave and ", saving" or ""), "sparkles", "success")
            if infSpin.AutoSave then saveAndLeave() end
        elseif low and not sent then
            persist()
            notify("Inf Spin", "Out of spins, resetting and rejoining", "rotate-ccw")
            resetAndRejoin()
            task.wait(5)
        end
    end)

    -- Each item's real spin chance, as the game's own Mastery menu shows it (Main.ingame.Menu.BossTab.<code>.rarity):
    -- the game rewrites that text to the share of its pool ("... 2.50%", the reduce passes counted); before that it
    -- reads "[n/d]", taken as n/d. Nil for items the menu does not list.
    local function spinChance(code)
        local gui = mainGui()
        local ingame = gui and gui:FindFirstChild("ingame")
        local menu = ingame and ingame:FindFirstChild("Menu")
        local tab = menu and menu:FindFirstChild("BossTab")
        local entry = tab and tab:FindFirstChild(code)
        local label = entry and entry:FindFirstChild("rarity")
        if not (label and label:IsA("TextLabel")) then return nil end
        local text = tostring(label.Text)
        local pct = tonumber(text:match("([%d%.]+)%%%s*$"))
        if pct then return pct end
        local n, d = text:match("%[(%d+)%s*/%s*(%d+)%]")
        n, d = tonumber(n), tonumber(d)
        return (n and d and d > 0) and (n / d * 100) or nil
    end
    -- the chance one spin lands on any of `codes`, and about how many spins that takes
    local function chanceText(codes)
        local total, known = 0, false
        for _, code in ipairs(codes or {}) do
            local pct = spinChance(code)
            if pct then
                total, known = total + pct, true
            end
        end
        if not known then return "-" end
        local spins = total > 0 and math.ceil(100 / total) or nil
        return string.format("%.2f%%", total) .. (spins and (" · ~" .. spins .. " spins") or "")
    end

    local function category(
        page,
        side,
        title,
        icon,
        listKey,
        items,
        slotKey,
        slotItems,
        onFlag,
        onKey,
        desc,
        withChance
    )
        local c = page:Card({ Title = title, Icon = icon, Side = side, Desc = desc })
        local chanceRow
        -- lists show display names; saves and spin checks use code names
        local dd = c:Dropdown({
            Title = "Wanted",
            Flag = onFlag .. "_list",
            Multi = true,
            Items = orDash(items),
            Default = mapList(infSpin[listKey], toLabel),
            Search = true,
            Callback = function(list)
                infSpin[listKey] = mapList(list, toCode)
                persist()
                if chanceRow then chanceRow:Set(chanceText(infSpin[listKey])) end
            end,
        })
        if withChance then
            chanceRow = c:Info({ Title = "Chance per spin", Value = chanceText(infSpin[listKey]) })
            -- (the game writes the percentages a moment after the menu loads, and again when a reduce pass changes)
            loop(
                "Spin chance " .. title,
                5,
                whenVisible(c.frame, function()
                    chanceRow:Set(chanceText(infSpin[listKey]))
                end)
            )
        end
        if slotKey then
            c:Dropdown({
                Title = "Slots",
                Flag = onFlag .. "_slots",
                Multi = true,
                Items = slotItems,
                Default = infSpin[slotKey],
                Callback = function(list)
                    infSpin[slotKey] = list
                    persist()
                end,
            })
        end
        c:Toggle({
            Title = "Start spinning",
            Desc = "Spins till u get what u picked",
            Flag = onFlag,
            Default = infSpin.On[onKey],
            Callback = function(on)
                if on and (env.RELL_RUNNING or env.RELLOpening) then
                    task.defer(function()
                        Window:SetFlag(onFlag, false)
                    end)
                    return notify("Inf Spin", "Stop Auto Spin RELL first", "triangle-alert", "warning")
                end
                infSpin.On[onKey] = on
                persist()
                local any = infSpin.On.Element or infSpin.On.Bloodline or infSpin.On.Kenjutsu or infSpin.On.Race
                if not any and hubQueue.owners.infspin then hubQueue.drop("infspin") end
                if on and placeType ~= "menu" then
                    notify("Inf Spin", "Only works in the main menu", "triangle-alert", "warning")
                end
            end,
        })
        return dd
    end
    local ddE = category(
        InfPage,
        "Left",
        "Elements",
        "flame",
        "Elements",
        elementList,
        "ElemSlots",
        { "1", "2", "3", "4" },
        "is_elem_on",
        "Element",
        nil,
        true
    )
    local ddB = category(
        InfPage,
        "Right",
        "Bloodlines",
        "droplet",
        "Bloodlines",
        bloodlineList,
        "BlSlots",
        { "1", "2", "3", "4" },
        "is_bl_on",
        "Bloodline",
        nil,
        true
    )
    local ddK = category(
        InfPage,
        "Left",
        "Kenjutsu",
        "axe",
        "Kenjutsu",
        kenjutsuList,
        "KenSlots",
        { "1", "2" },
        "is_ken_on",
        "Kenjutsu",
        "Each spin costs 10 spins",
        true
    )
    local ddR = category(
        InfPage,
        "Right",
        "Race",
        "alien",
        "Races",
        raceList,
        nil,
        nil,
        "is_race_on",
        "Race",
        "Costs RELL Coins, not reset"
    )

    local Set = InfPage:Card({ Title = "Settings", Icon = "settings-2", Wide = "Bottom" })
    liveStatus(Set, "Inf Spin", function()
        local active = {}
        for _, key in ipairs({ "Element", "Bloodline", "Kenjutsu", "Race" }) do
            if infSpin.On[key] then active[#active + 1] = key end
        end
        if #active == 0 then return nil end
        if env.RELL_RUNNING or env.RELLOpening then return "Paused · RELL", "warning" end
        return "Spinning " .. table.concat(active, ", "), "live"
    end, { Tab = "Spin" })
    Set:Slider({
        Title = "Reset when spins reach",
        Desc = "Rolls back da save nd rejoins at this many spins",
        Flag = "is_reset",
        Min = 0,
        Max = 100,
        Default = infSpin.ResetAt,
        Callback = function(v)
            infSpin.ResetAt = v
            persist(true)
        end,
    })
    Set:Slider({
        Title = "Spin delay",
        Flag = "is_delay",
        Min = 0.1,
        Max = 2,
        Step = 0.05,
        Default = infSpin.Delay,
        Suffix = " s",
        Callback = function(v)
            infSpin.Delay = v
            persist(true)
        end,
    })
    Set:Toggle({
        Title = "Save when done",
        Desc = "Saves nd goes home when u get it",
        Flag = "is_autosave",
        Default = infSpin.AutoSave,
        Callback = function(v)
            infSpin.AutoSave = v
            persist()
        end,
    })
    local row = Set:Row()
    row:Button({
        Title = "Refresh lists",
        Callback = function()
            elementList, bloodlineList, kenjutsuList, raceList = lists()
            local function refreshWanted(dropdown, items, key)
                dropdown:SetItems(orDash(items), true)
                infSpin[key] = mapList(dropdown:Get(), toCode)
            end
            refreshWanted(ddE, elementList, "Elements")
            refreshWanted(ddB, bloodlineList, "Bloodlines")
            refreshWanted(ddK, kenjutsuList, "Kenjutsu")
            refreshWanted(ddR, raceList, "Races")
            persist()
        end,
    })
    row:Button({ Title = "Reset spins", Hold = 0.75, Callback = resetAndRejoin })
    row:Button({ Title = "Save spins", Style = "Soft", Hold = 0.75, Callback = saveAndLeave })
    if (infSpin.On.Element or infSpin.On.Bloodline or infSpin.On.Kenjutsu) and placeType == "menu" then queueHub("infspin") end
    -- Do not let the settings profile (AutoLoad) turn Inf Spin off: restore the json state after a rejoin
    hub.AfterAutoLoad = hub.AfterAutoLoad or {}
    hub.AfterAutoLoad[#hub.AfterAutoLoad + 1] = function()
        if type(fromFile) ~= "table" then return end
        local function put(flag, v)
            if v ~= nil then Window:SetFlag(flag, v) end
        end
        local function putWanted(flag, values)
            if type(values) == "table" then put(flag, mapList(values, toLabel)) end
        end
        putWanted("is_elem_on_list", fromFile.Elements)
        putWanted("is_bl_on_list", fromFile.Bloodlines)
        putWanted("is_ken_on_list", fromFile.Kenjutsu)
        putWanted("is_race_on_list", fromFile.Races)
        put("is_elem_on_slots", fromFile.ElemSlots)
        put("is_bl_on_slots", fromFile.BlSlots)
        put("is_ken_on_slots", fromFile.KenSlots)
        put("is_reset", fromFile.ResetAt)
        put("is_delay", fromFile.Delay)
        put("is_autosave", fromFile.AutoSave)
        local on = type(fromFile.On) == "table" and fromFile.On or {}
        for _, c in ipairs(categories) do
            put(c.flag, on[c.on] == true)
        end
    end

    ----- Auto Spin RELL -----
    -- Auto Spin RELL loads from its own raw link and reloads itself from it after a rejoin
    local rellLink =
        "https://raw.githubusercontent.com/79650/dg3b2352313124scjd3124sanhgcdsahncdas457hs1amgdcankjcj/refs/heads/main/rellauto"
    local function openRell()
        if env.RELL_RUNNING then return true end
        if env.RELLOpening then return false end
        for _, c in ipairs(categories) do
            if infSpin.On[c.on] then
                notify("Auto Spin RELL", "Stop Inf Spin first", "triangle-alert", "warning")
                return false
            end
        end
        queuePermission(rellStopFile, not env.RELL_NOQUEUE)
        env.RELLOpening = true
        env.RELL_BOOT_CANCEL = false
        local src = fetch("https://qustah.xyz/q/data/rellauto", rellLink)
        if not hub.Running or env.RELL_BOOT_CANCEL then
            env.RELLOpening = false
            return false
        end
        local fn = src and loadstring(src)
        if not fn then
            env.RELLOpening = false
            notify(
                "Auto Spin RELL",
                "Couldn't download the script (raw GitHub and jsDelivr)",
                "triangle-alert",
                "danger"
            )
            return false
        end
        task.spawn(function() -- it waits for the menu to load while opening: do not lock the button
            local ok, err = pcall(fn)
            if not ok then
                warn("Auto Spin RELL:", err)
                if env.RELLStop then pcall(env.RELLStop) end
            end
        end)
        for _ = 1, 40 do -- wait up to ~20 s for it to start running
            if env.RELL_RUNNING or env.RELL_BOOT_CANCEL then break end
            task.wait(0.5)
        end
        env.RELLOpening = false
        return env.RELL_RUNNING == true
    end
    hub.Cleanup[#hub.Cleanup + 1] = function()
        env.RELL_BOOT_CANCEL = true
        if env.RELLStop then env.RELLStop() end
    end
    function hub.StopRell()
        env.RELL_BOOT_CANCEL = true
        if env.RELLStop then env.RELLStop() end
        queuePermission(rellStopFile, false)
        local g = LocalPlayer.PlayerGui:FindFirstChild("QustahRELL")
        if g then g:Destroy() end
        Window:SetModule("Auto Spin RELL", "Off", nil, { Tab = "Spin" })
        notify("Auto Spin RELL", "Stopped, won't run on the next rejoin", "circle-stop")
    end
    local RellCard =
        RellPage:Card({ Title = "Auto spin RELL", Icon = "frog", Desc = "Spins bloodlines till u get RELL" })
    local rellRow = RellCard:Row({ Widths = { 2, 1 } })
    rellRow:Button({
        Title = "Open auto spin RELL",
        Style = "Primary",
        Callback = function()
            if placeType ~= "menu" then
                return notify(
                    "Auto Spin RELL",
                    "Only works in the main menu (now: " .. placeName() .. ")",
                    "triangle-alert",
                    "warning"
                )
            end
            if openRell() then Window:SetModule("Auto Spin RELL", "On", nil, { Tab = "Spin" }) end
        end,
    })
    rellRow:Button({
        Title = "Stop",
        Style = "Danger",
        Callback = function()
            hub.StopRell()
        end,
    })
    liveStatus(RellCard, "Auto Spin RELL", function()
        if env.RELL_RUNNING then return "Spinning", "live" end
        if env.RELLOpening then return "Opening", "warning" end
        return nil
    end)
    RellCard:Slider({
        Title = "Spin delay",
        Flag = "rell_delay",
        Min = 0.3,
        Max = 3,
        Step = 0.1,
        Default = 0.3,
        Suffix = " s",
        Callback = function(v)
            env.RELL_DELAY = v
        end,
    })
    RellCard:Toggle({
        Title = "Re-run after rejoin",
        Desc = "Keeps goin after a rejoin",
        Flag = "rell_queue",
        Default = true,
        Callback = function(on)
            env.RELL_NOQUEUE = not on
            queuePermission(rellStopFile, on and env.RELL_RUNNING == true)
            if on and env.RELL_RUNNING and env.RELLQueue then env.RELLQueue() end
        end,
    })

    local SpinsCard = RellPage:Card({ Title = "Spins", Icon = "gift", Side = "Right" })
    local spinsInfo = SpinsCard:Info({ Title = "Spins left", Value = "-" })
    local slotInfo = SpinsCard:Info({ Title = "Bloodlines", Value = "-" })
    local elemInfo = SpinsCard:Info({ Title = "Elements", Value = "-" })
    local function join(s, prefix)
        local list = {}
        local main = s:FindFirstChild("main")
        for i = 1, 4 do
            local v = main and main:FindFirstChild(prefix .. i)
            if v and v.Value ~= "" then list[#list + 1] = v.Value end
        end
        return #list > 0 and table.concat(list, ", ") or "-"
    end
    loop(
        "Spins",
        1,
        whenVisible(SpinsCard.frame, function()
            local s = statz()
            if not s then return end
            local spins = s:FindFirstChild("spins")
            spinsInfo:Set(spins and tostring(spins.Value) or "-")
            slotInfo:Set(join(s, "kg"))
            elemInfo:Set(join(s, "element"))
        end)
    )
    Window:SetModule("Auto Spin RELL", env.RELL_RUNNING and "On" or "Off", nil, { Tab = "Spin" })
end

----- Player: Shindo -----
do
    local playerTab = playerPage -- Player › Main (Spectate and Camera are added elsewhere)
    local shindo = { NoCombat = false, Unbreak = false }

    local defenseCard = pages.Defense:Card({ Title = "Defense", Icon = "shield-half", Side = "Left" })
    local defenseTabs = defenseCard:Tabs({ "Block", "Misc" })
    local Game, Block = defenseTabs.Misc, defenseTabs.Block
    pages.DefenseBlock = Block
    -- one card with three tabs (Skill speed and Mechanics are filled in further down), Camera under it
    pages.PlayerTabs = playerTab
        :Card({ Title = "Player", Icon = "sliders-tune", Side = "Right" })
        :Tabs({ "Skill speed", "Mechanics", "Misc" })
    local PlayerCard = pages.PlayerTabs.Misc
    Game:Toggle({
        Title = "Disable in combat",
        Desc = "Lets u tp / leave mid fight",
        Flag = "sh_nocombat",
        Default = false,
        Callback = function(v)
            shindo.NoCombat = v
        end,
    })
    Game:Toggle({
        Title = "Immortal",
        Desc = "Gets up right away when knocked",
        Flag = "sh_immortal",
        Default = false,
        Callback = function(v)
            shindo.Immortal = v
        end,
    })
    hubConnect(RunService.Heartbeat, function()
        if not shindo.Immortal then return end
        local c = character()
        if not c then return end
        local st = c:FindFirstChild("stayonground")
        if st then st:Destroy() end
        local r = c:FindFirstChild("HumanoidRootPart")
        local ko = r and r:FindFirstChild("KO")
        if ko then ko:Destroy() end
        local h = c:FindFirstChildOfClass("Humanoid")
        if h and not h.AutoRotate then h.AutoRotate = true end
    end)
    -- Block wear: the block bar is the character's blockbreaker module (Character.blockbreaker). Every hit goes
    -- through its increasecooldown(damage), which lowers the bar and, once it is empty, sends combat.update
    -- "blockbreak" to the server (the game's forced breaks too: they call it with 3,000,000). Its function is
    -- wrapped in the game's own copy of the module (found in the client's memory, else by require) so each hit counts
    -- at shindo.Wear (0-1): Block HP 2x = 0.5, Unbreakable = 0 (the bar never goes down). The bar stays on screen.
    -- Regen: the module fills the bar back (3 + 0.4 % of max health every 0.4 s) only while u are not blocking
    -- (combat.deflect). Its fill is the module's own local (returncooldown's upvalue, the max getmax's): with
    -- debug.getupvalue / setupvalue Qustah adds to it every 0.4 s, while blocking too ("Regen while blocking") and
    -- faster ("Block regen" 2x adds as much again as the game does) and more often ("Regen tick": a fill every 0.2 s
    -- instead of the game's 0.4 is twice as fast), then redraws the bar (the module's barresize).
    shindo.Wear = 1
    local wrapped = setmetatable({}, { __mode = "k" }) -- module table -> its own increasecooldown
    local function blockModules(c)
        local module = c and c:FindFirstChild("blockbreaker")
        if not (module and module:IsA("ModuleScript")) then return {} end
        local found = {}
        if getgc then
            pcall(function()
                for _, t in ipairs(getgc(true)) do
                    if
                        type(t) == "table"
                        and type(rawget(t, "increasecooldown")) == "function"
                        and type(rawget(t, "returncooldown")) == "function"
                        and type(rawget(t, "overheat")) == "function"
                    then
                        local fn = wrapped[t] or rawget(t, "increasecooldown")
                        local okEnv, fenv = pcall(getfenv, fn)
                        if
                            not (okEnv and type(fenv) == "table" and typeof(rawget(fenv, "script")) == "Instance")
                            or rawget(fenv, "script") == module
                        then
                            found[#found + 1] = t
                        end
                    end
                end
            end)
        end
        if #found == 0 then
            local ok, t = pcall(require, module)
            if ok and type(t) == "table" and type(rawget(t, "increasecooldown")) == "function" then found[1] = t end
        end
        return found
    end
    local function applyWear()
        for _, t in ipairs(blockModules(character())) do
            if not wrapped[t] then
                local own = rawget(t, "increasecooldown")
                wrapped[t] = own
                rawset(t, "increasecooldown", function(amount, ...)
                    local wear = shindo.Wear
                    if not hub.Running or wear >= 1 or type(amount) ~= "number" then return own(amount, ...) end
                    if wear <= 0 then return end
                    return own(amount * wear, ...)
                end)
            end
        end
    end
    local function restoreWear()
        for t, own in pairs(wrapped) do
            pcall(rawset, t, "increasecooldown", own)
        end
        table.clear(wrapped)
    end
    hub.Cleanup[#hub.Cleanup + 1] = restoreWear
    local blockHP = 1
    local function setWear()
        shindo.Wear = shindo.Unbreak and 0 or 1 / blockHP
        if shindo.Wear < 1 then pcall(applyWear) end
    end
    shindo.RegenBlocking, shindo.Regen, shindo.RegenTick = false, 1, 0.4
    local canRegen = type(debug) == "table"
        and type(debug.getupvalue) == "function"
        and type(debug.setupvalue) == "function"
    local function upvalue(fn, index) -- (Luau gives the value; plain Lua the name first)
        local a, b = debug.getupvalue(fn, index)
        if type(a) == "string" and b ~= nil then return b end
        return a
    end
    local barOf = { character = nil, module = nil, at = -math.huge, wait = 3 } -- the block bar module, looked up once per body
    local function blockBar(c)
        if barOf.character == c and barOf.module then return barOf.module end
        -- (not found: again after 3 s, then 6, 12... 60 at most, each look goes through the whole memory)
        if barOf.character ~= c then
            barOf.wait = 3
        elseif os.clock() - barOf.at < barOf.wait then
            return nil
        else
            barOf.wait = math.min(barOf.wait * 2, 60)
        end
        barOf.character, barOf.at = c, os.clock()
        barOf.module = blockModules(c)[1]
        return barOf.module
    end
    local function regenTick()
        if not (canRegen and (shindo.RegenBlocking or shindo.Regen > 1 or shindo.RegenTick < 0.4)) then return end
        local c = character()
        local t = blockBar(c)
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        local deflect = c and c:FindFirstChild("combat") and c.combat:FindFirstChild("deflect")
        local ret, getmax = t and rawget(t, "returncooldown"), t and rawget(t, "getmax")
        if not (ret and hum and deflect and hum.Health > 0) then return end
        local hp = upvalue(ret, 1)
        local max = getmax and upvalue(getmax, 3)
        if type(max) ~= "number" then max = 40 + hum.MaxHealth * 0.3 end
        if type(hp) ~= "number" or hp >= max or rawget(t, "overheat") and t.overheat() then return end
        local step = 3 + hum.MaxHealth * 0.004
        -- each tick fills step x Block regen; when u are not blocking the game's own fill (step every 0.4 s) counts
        local add = deflect.Value and (shindo.RegenBlocking and step * shindo.Regen or 0)
            or step * shindo.Regen - step * shindo.RegenTick / 0.4
        if add <= 0 then return end
        debug.setupvalue(ret, 1, math.min(max, hp + add))
        local okEnv, fenv = pcall(getfenv, ret)
        local redraw = okEnv and type(fenv) == "table" and rawget(fenv, "barresize")
        if type(redraw) == "function" then pcall(redraw) end
    end
    loop("Block regen", function()
        return shindo.RegenTick
    end, regenTick)
    Block:Toggle({
        Title = "Unbreakable blocks",
        Desc = "Ur block can't be broken",
        Flag = "sh_unbreak",
        Default = false,
        Callback = function(v)
            shindo.Unbreak = v
            setWear()
        end,
    })
    -- (Auto perfect block comes next, from Mechanics; the regen switch and the sliders after it, at the bottom)
    pages.BlockSliders = function()
        -- (Unbreakable on: the bar never goes down, so these and Block HP hide)
        local hideWhenUnbreakable = { Flag = "sh_unbreak", Not = true, Mode = "Hide", Reason = "" }
        local regenToggle = Block:Toggle({
            Title = "Regen while blocking",
            Desc = "Ur block fills back even while u hold it",
            Flag = "sh_blockregen",
            Default = false,
            DependsOn = hideWhenUnbreakable,
            Callback = function(v)
                shindo.RegenBlocking = v
            end,
        })
        local regenSlider = Block:Slider({
            Title = "Block regen",
            Desc = "How fast ur block fills back",
            Flag = "sh_blockregenx",
            Min = 1,
            Max = 10,
            Default = 1,
            Step = 1,
            Suffix = "x",
            DependsOn = hideWhenUnbreakable,
            Callback = function(v)
                shindo.Regen = v
            end,
        })
        local tickSlider = Block:Slider({
            Title = "Regen tick",
            Desc = "How often ur block fills (da game: every 0.4 s)",
            Flag = "sh_blockregentick",
            Min = 0.05,
            Max = 0.4,
            Default = 0.4,
            Step = 0.05,
            Suffix = " s",
            DependsOn = hideWhenUnbreakable,
            Callback = function(v)
                shindo.RegenTick = v
            end,
        })
        if not canRegen then
            regenToggle:Lock("Executor can't edit upvalues")
            regenSlider:Lock("Executor can't edit upvalues")
            tickSlider:Lock("Executor can't edit upvalues")
        end
        Block:Slider({
            Title = "Block HP",
            Desc = "How many hits ur block takes",
            Flag = "sh_blockhp",
            Min = 1,
            Max = 10,
            Default = 1,
            Step = 1,
            Suffix = "x",
            DependsOn = hideWhenUnbreakable,
            Callback = function(v)
                blockHP = v
                setWear()
            end,
        })
    end

    -- Bounty alert: a bounty mission on u shows in workspace.missiontypes.currentmissions as text "Locate and execute
    -- <ur name>" with the hunter in team; u hear of each hunter once (again if they take it again later)
    local bounty = { On = false, Told = {} }
    local hunterRow
    Game:Toggle({
        Title = "Bounty alert",
        Desc = "Tells u who's hunting u",
        Flag = "sh_bounty",
        Default = false,
        Callback = function(v)
            bounty.On = v
            if not v then
                table.clear(bounty.Told)
                if hunterRow then hunterRow:Set("-") end
            end
        end,
    })
    hunterRow = Game:Info({ Title = "Hunted by", Value = "-" })
    loop("Bounty alert", 1.5, function()
        if not bounty.On then return end
        local missions = workspace:FindFirstChild("missiontypes")
        local current = missions and missions:FindFirstChild("currentmissions")
        local hunters, seen = {}, {}
        local wanted = "Locate and execute " .. LocalPlayer.Name
        for _, mission in ipairs(current and current:GetChildren() or {}) do
            local text, team = mission:FindFirstChild("text"), mission:FindFirstChild("team")
            local hunter = team and tostring(team.Value) or ""
            if text and tostring(text.Value):find(wanted, 1, true) and hunter ~= "" and not seen[hunter] then
                seen[hunter] = true
                hunters[#hunters + 1] = hunter
            end
        end
        hunterRow:Set(#hunters > 0 and table.concat(hunters, ", ") or "-")
        for _, hunter in ipairs(hunters) do
            if not bounty.Told[hunter] then
                bounty.Told[hunter] = true
                notify("Bounty", hunter .. " is hunting u", "crosshair", "warning")
            end
        end
        for hunter in pairs(bounty.Told) do
            if not seen[hunter] then bounty.Told[hunter] = nil end
        end
    end)

    hubConnect(LocalPlayer.CharacterAdded, function(c)
        if shindo.Wear >= 1 then return end
        task.wait(2.5) -- (the game requires the new block module first)
        if hub.Running and shindo.Wear < 1 and character() == c then pcall(applyWear) end
    end)
    hubConnect(RunService.Stepped, function()
        if shindo.NoCombat and LocalPlayer:FindFirstChild("incombat") then LocalPlayer.incombat.Value = false end
    end)

    local Aura = PlayerCard
    -- Kill aura: hits only the current target. If the farm is attacking a mob it is that mob, otherwise the closest valid NPC.
    -- The target's "antiexploit" is removed and its health is set to its negative (Health = -Health, 5 times; client side).
    -- Runs when either Player > NPC kill aura or Farm > Configurations is on.
    local function isValidNPC(npc)
        if not npc:IsA("Model") then return false end
        local head = npc:FindFirstChild("Head")
        local humanoid = npc:FindFirstChildOfClass("Humanoid")
        local root = npc:FindFirstChild("HumanoidRootPart")
        return head
            and head:IsA("BasePart")
            and humanoid
            and root
            and root:IsA("BasePart")
            and npc:FindFirstChild("npctype")
            and npc.Name:lower():find("npc")
            and head.Position.Y > -1000
            and humanoid.Health > 0
    end
    local function auraTarget(r, folder)
        local t = hub.AuraTarget -- the farm's target: kept until it dies on the server, even if its health already reads 0 locally
        if t and t.Parent == folder and t:FindFirstChild("Humanoid") and t:FindFirstChild("HumanoidRootPart") then
            return t
        end
        hub.AuraTarget = nil
        local best, bestD
        for _, npc in ipairs(folder:GetChildren()) do
            if isValidNPC(npc) then
                local d = (npc.HumanoidRootPart.Position - r.Position).Magnitude
                if not bestD or d < bestD then
                    best, bestD = npc, d
                end
            end
        end
        return best
    end
    hubConnect(RunService.Heartbeat, function()
        if not (hub.Running and hub.FarmAura) then return end
        local r = rootPart()
        local folder = workspace:FindFirstChild("npc")
        if not (r and folder) then return end
        local npc = auraTarget(r, folder)
        if not npc then return end
        pcall(function()
            local ae = npc:FindFirstChild("antiexploit")
            if ae then ae:Remove() end
            npc.Humanoid.Health = -npc.Humanoid.Health
            npc.Humanoid.Health = -npc.Humanoid.Health
            npc.Humanoid.Health = -npc.Humanoid.Health
            npc.Humanoid.Health = -npc.Humanoid.Health
            npc.Humanoid.Health = -npc.Humanoid.Health
        end)
    end)

    Aura:Toggle({
        Title = "Anti-AFK",
        Desc = "No 20 min idle kick",
        Flag = "p_antiafk",
        Default = true,
        Callback = function(v)
            if hub.SetAntiAfk then hub.SetAntiAfk(v) end
        end,
    })
    ----- Display rank (the last row of the Player card) -----
    -- Client side only: other players still see your real rank. "Real" puts the original value back.
    do
        local ranks = {
            "Real",
            "RELL",
            "F 0",
            "D 1",
            "D 2",
            "D 3",
            "C 1",
            "C 2",
            "C 3",
            "B 1",
            "B 2",
            "B 3",
            "A 1",
            "A 2",
            "A 3",
            "S 1",
            "S 2",
            "S 3",
            "V 1",
            "V 2",
            "V 3",
            "X 1",
            "X 2",
            "X 3",
            "Y 1",
            "Y 2",
            "Y 3",
            "Z 1",
            "Z 2",
            "Z 3",
            "MAX-0",
            "MAX-1",
            "MAX-67",
            "MAX-999",
            "FSK",
            "xxx",
            "ㅤ",
            "???",
        }
        local realRank
        local function rankValue()
            local ls = LocalPlayer:FindFirstChild("leaderstats")
            return ls and ls:FindFirstChild("Rank")
        end
        local function applyRank()
            local rv = rankValue()
            if not rv then return end
            local want = shindo.DisplayRank
            if want and want ~= "Real" then
                if realRank == nil then realRank = rv.Value end
                if rv.Value ~= want then pcall(function()
                    rv.Value = want
                end) end
            elseif realRank ~= nil then
                pcall(function()
                    rv.Value = realRank
                end)
                realRank = nil
            end
        end
        Aura:Dropdown({
            Title = "Display rank",
            Flag = "sh_rank",
            Default = "Real",
            Items = ranks,
            Callback = function(v)
                shindo.DisplayRank = v
                applyRank()
            end,
        })
        loop("Display rank", 1, applyRank) -- the server rewrites it on rank-up, so it is reapplied
        hub.Cleanup[#hub.Cleanup + 1] = function()
            shindo.DisplayRank = "Real"
            applyRank()
        end
    end
    local function toSpawn()
        local sp = workspace:FindFirstChild("SpawnLocation")
        if sp then return tpTo(sp.CFrame + Vector3.new(0, 3, 0)) end
        local spawns = workspace:FindFirstChild("spawns")
        if spawns then
            for _, v in ipairs(spawns:GetChildren()) do
                if v:IsA("BasePart") then return tpTo(v.CFrame + Vector3.new(0, 3, 0)) end
            end
        end
    end
    local ignored = setmetatable({}, { __mode = "k" })
    -- one whose part went away under u: taken (weapons can sit in unlocked under another name than their spawn), left
    -- until it is wholly gone, so a later spawn of the same model counts again
    local taken = setmetatable({}, { __mode = "k" })
    local function hasScroll(name) -- (the Scrolls page's check when it is there: it knows unlock / BOSSDROP names)
        if hub.ScrollOwned then return hub.ScrollOwned(name) end
        local s = statz()
        local u = s and s:FindFirstChild("unlocked")
        return u and (u:FindFirstChild(name) or u:FindFirstChild(name .. "scroll"))
    end
    -- a player's click on a part: the camera turned onto it, then the mouse moved there and pressed (VirtualInputManager)
    -- The game's camera script puts a Custom camera back every frame, before the sent click is read: the click's ray
    -- then starts from wherever it was (zoomed out, behind a wall) and misses. So the camera is Scriptable while it
    -- grabs, set beside the scroll (not on ur character, 7 studs above it) looking straight at it.
    local function aimAt(part) -- (every frame while it grabs: the camera stays locked on the scroll)
        local cam = workspace.CurrentCamera
        if cam.CameraType ~= Enum.CameraType.Scriptable then cam.CameraType = Enum.CameraType.Scriptable end
        cam.CFrame = CFrame.lookAt(part.Position + Vector3.new(6, 3, 0), part.Position)
        return cam
    end
    local function clickOn(part)
        local cam = aimAt(part)
        local input = game:GetService("VirtualInputManager")
        local point, onScreen = cam:WorldToViewportPoint(part.Position)
        if not onScreen then return end
        input:SendMouseMoveEvent(point.X, point.Y, game)
        input:SendMouseButtonEvent(point.X, point.Y, 0, true, game, 1)
        input:SendMouseButtonEvent(point.X, point.Y, 0, false, game, 1)
    end
    -- how many things u have unlocked: one more during a grab is the scroll (a weapon can sit in unlocked under
    -- another name than its spawn's model)
    local function unlockedCount()
        local st = statz()
        local u = st and st:FindFirstChild("unlocked")
        return u and #u:GetChildren() or 0
    end
    -- the hub's own windows on or off: a real click on a spot under the hub lands on the hub, not the scroll
    -- what a grab has taken over (the hub's windows hidden, the camera held): given back if the hub is unloaded
    -- in the middle of one
    local hiddenNow, cameraHeld = {}, nil
    hub.Cleanup[#hub.Cleanup + 1] = function()
        for g in pairs(hiddenNow) do
            if g.Parent then g.Enabled = true end
        end
        table.clear(hiddenNow)
        local held = cameraHeld
        cameraHeld = nil
        if held and held.camera.Parent then
            held.camera.CameraType = held.type
            held.camera.CFrame = held.cframe
        end
    end
    local function hubWindows(show, list)
        if show then
            for _, g in ipairs(list) do
                hiddenNow[g] = nil
                if g.Parent then g.Enabled = true end
            end
            return {}
        end
        -- (by reference: with a protected gui parent the lib names its ScreenGuis with random GUIDs)
        local lib = Window and Window.Lib
        local notes = lib and lib._notifyHolder
        for _, g in ipairs({
            Window and Window.gui or false,
            Window and Window._backdrop or false,
            notes and notes.Parent or false,
            lib and lib._pillGui or false,
        }) do
            if typeof(g) == "Instance" and g:IsA("ScreenGui") and g.Enabled then
                g.Enabled = false
                hiddenNow[g] = true
                list[#list + 1] = g
            end
        end
        return list
    end
    -- Spots of the game's own "HAS SPAWNED" notes (GLOBALTIME.DOSPAWM.<note>.pos), for a spawn built outside
    -- GLOBALTIME / without an "sh": anything clickable under a workspace child near one counts. Looked up every 2 s
    -- (a deep search of the map), and never under a character or NPC (they have ClickDetectors too)
    local nearNotes, nearNotesAt = {}, -math.huge
    local function partOut(part) -- (still there and out in the map: -1000..2000, stored copies sit outside)
        return part.Parent ~= nil and part.Position.Y > -1000 and part.Position.Y < 2000
    end
    local function noteSpawns()
        if os.clock() - nearNotesAt < 2 then return nearNotes end
        nearNotes, nearNotesAt = {}, os.clock()
        local gt = workspace:FindFirstChild("GLOBALTIME")
        local notes = gt and gt:FindFirstChild("DOSPAWM")
        local spots = {}
        local boss = hub.ScrollBoss or {}
        for _, note in ipairs(notes and notes:GetChildren() or {}) do
            local pos = note:FindFirstChild("pos")
            if pos and typeof(pos.Value) == "CFrame" and not boss[note.Name] then
                spots[#spots + 1] = pos.Value.Position
            end
        end
        if #spots == 0 then return nearNotes end
        -- every clickable part within 40 studs of a note, however it sits in the map (its own ClickDetector or its
        -- model's), keyed by its top-level workspace child; never one under a character or NPC
        local function take(part)
            if not part:IsA("BasePart") or part:IsDescendantOf(gt) then return end
            local cd = part:FindFirstChildWhichIsA("ClickDetector")
                or (part.Parent and part.Parent:FindFirstChildWhichIsA("ClickDetector"))
            if not cd then return end
            local top = part
            while top.Parent and top.Parent ~= workspace do
                top = top.Parent
            end
            if top.Parent ~= workspace or nearNotes[top] then return end
            local model = part:FindFirstAncestorWhichIsA("Model")
            if model and model:FindFirstChildWhichIsA("Humanoid") then return end
            nearNotes[top] = part
        end
        local ok = pcall(function()
            for _, at in ipairs(spots) do
                for _, part in ipairs(workspace:GetPartBoundsInRadius(at, 40)) do
                    take(part)
                end
            end
        end)
        if not ok then -- (no spatial query: the workspace children one by one)
            for _, v in ipairs(workspace:GetChildren()) do
                if v ~= gt and not v:FindFirstChildWhichIsA("Humanoid", true) then
                    local cd = v:FindFirstChildWhichIsA("ClickDetector", true)
                    local part = cd and cd.Parent
                    if part and part:IsA("BasePart") then
                        for _, at in ipairs(spots) do
                            if (part.Position - at).Magnitude < 40 then take(part) end
                        end
                    end
                end
            end
        end
        return nearNotes
    end
    loop("Scroll snipe", 0.1, function()
        local on = hub.ScrollSnipe.On or hub.ScrollSnipe.Sniper
        if not on or hub.FarmBusy or (hub.MentorBusy and hub.MentorBusy()) or inMission() then return end
        local byNote = noteSpawns()
        for _, folder in ipairs({ workspace, workspace:FindFirstChild("GLOBALTIME") }) do
            local inGlobal = folder ~= workspace -- (GLOBALTIME: every child, nested parts too, as DogeHub)
            for _, v in ipairs(folder:GetChildren()) do
                local deep = inGlobal
                local boss = hub.ScrollBoss and hub.ScrollBoss[v.Name]
                local sh = not ignored[v] and not boss and (byNote[v] or (hub.ScrollPart and hub.ScrollPart(v, deep)))
                if sh and v:FindFirstChildWhichIsA("Humanoid", true) then sh = nil end -- (a boss or NPC: never clicked)
                if taken[v] then
                    if not sh then taken[v] = nil end
                    sh = nil
                end
                if sh then
                    if hasScroll(v.Name) then
                        ignored[v] = true
                    else
                        hub.ScrollBusy, hub.ScrollGrabbing = true, v.Name
                        local camera = workspace.CurrentCamera
                        -- (put back once done, error or not: clickOn moves it and makes it Scriptable)
                        local cameraBefore = camera and camera.CFrame
                        local cameraType = camera and camera.CameraType
                        if camera then cameraHeld = { camera = camera, type = cameraType, cframe = cameraBefore } end
                        local hidden = {} -- (the hub's windows, back on once done, error or not)
                        local name = (hub.ScrollName or tostring)(v.Name)
                        local ok, err = pcall(function()
                            -- as DogeHub: on it and clicking every frame until it is yours or gone (taken by anyone,
                            -- despawned), 60 s at most: yours is told by unlocked. One click right after the teleport
                            -- can land before the server has u there
                            local first, frames, started, before = true, 0, os.clock(), unlockedCount()
                            local reached, gaveUp
                            local function got()
                                return hasScroll(v.Name) or unlockedCount() > before
                            end
                            while
                                hub.Running
                                and (hub.ScrollSnipe.On or hub.ScrollSnipe.Sniper)
                                and not inMission()
                                and v.Parent
                                and sh.Parent
                                and partOut(sh)
                            do
                                if got() then break end
                                local spent = os.clock() - started
                                -- 60 s of clicking (or 3 min with the way there): not one u can take, let it go
                                if spent > 180 or (reached and os.clock() - reached > 60) then
                                    gaveUp = true
                                    break
                                end
                                -- the hub hidden 5 s, shown 1 s, so it can still be reached while this goes on
                                if spent % 6 < 5 then
                                    if #hidden == 0 then hidden = hubWindows(false, hidden) end
                                elseif #hidden > 0 then
                                    hidden = hubWindows(true, hidden)
                                end
                                -- 7 studs above it, not on it: the game's Char script notes a long teleport that lands
                                -- within 5 studs of a scroll (or 50 of an NPC) and acts on two of them in 20 s; the
                                -- click still reaches it from there
                                if hub.StepTo(sh.CFrame + Vector3.new(0, 7, 0)) then -- (on the way: no click from afar)
                                    reached = reached or os.clock()
                                    local cd = sh:FindFirstChildWhichIsA("ClickDetector")
                                        or (sh.Parent and sh.Parent:FindFirstChildWhichIsA("ClickDetector"))
                                    if cd and fireclickdetector then pcall(fireclickdetector, cd, 0) end
                                    if first then combat("mouse1", true) end
                                    -- and a real click on it, as a player does (camera turned onto it, the mouse sent
                                    -- there): for executors whose fireclickdetector does not reach the server
                                    if frames % 6 == 0 then
                                        pcall(clickOn, sh)
                                    else
                                        pcall(aimAt, sh)
                                    end
                                    first, frames = false, frames + 1
                                end
                                task.wait()
                            end
                            hidden = hubWindows(true, hidden) -- (back now: the wait below is not a click)
                            local still = hub.Running
                                and (hub.ScrollSnipe.On or hub.ScrollSnipe.Sniper)
                                and not inMission()
                            local gone = still and frames > 0 and not (v.Parent and partOut(sh))
                            if gone and not got() then -- (unlocked can come in a moment after the part goes)
                                local waitUntil = os.clock() + 2
                                while not got() and os.clock() < waitUntil do
                                    task.wait(0.1)
                                end
                            end
                            if got() then
                                ignored[v] = true
                                hub.LastGrab = v.Name
                                notify("Scroll snipe", name .. " collected", "scroll", "success")
                            elseif gaveUp then
                                taken[v], hub.ScrollGaveUp[v] = true, true
                                notify("Scroll snipe", "Can't take " .. name .. ", skipped it", "scroll", "warning")
                                if hub.ScrollTakenByOther then hub.ScrollTakenByOther() end
                            elseif gone then
                                taken[v] = true -- (left until the spawn is wholly gone)
                                notify("Scroll snipe", name .. " taken by someone else", "scroll", "warning")
                                if hub.ScrollTakenByOther then hub.ScrollTakenByOther() end
                            end
                            if still and hub.ScrollSnipe.Spawn and (gone or gaveUp or got()) then toSpawn() end
                        end)
                        hub.ScrollBusy, hub.ScrollGrabbing = false, nil
                        if cameraBefore and camera.Parent then
                            cameraHeld = nil
                            camera.CameraType = cameraType
                            camera.CFrame = cameraBefore
                        end
                        hubWindows(true, hidden)
                        if not ok then error(err, 0) end
                        return
                    end
                end
            end
        end
    end)
end

----- Teleport -----
local teleportData = loadShindoFile("teleports.lua", function(data)
    return type(data) == "table"
end) or {}
reportFileErrors()
do
    -- One wide card, three lists, all searchable with their distance:
    --   Places: the saved spots of this map
    --   NPCs:   everything standing in workspace.npc (named by its npctype) and the boss mission givers, kept up to
    --           date as they come and go
    --   Spots:  what the map itself has right now: duel pads, the wanted board, spawn points
    local here = teleportData[game.PlaceId] or {}
    local function myPosition()
        local r = rootPart()
        return r and r.Position
    end
    local Locations = teleportsPage:Card({ Title = "Locations", Icon = "map", Wide = true })
    local tpTabs = Locations:Tabs({ "Places", "NPCs", "Spots" })

    local places = {}
    for _, p in ipairs(here) do
        places[#places + 1] = { Title = p[1], Position = Vector3.new(p[2], p[3], p[4]) }
    end
    -- (a map with no saved places gets the same list as the other tabs, with its empty line in the middle)
    tpTabs.Places:LocationList({
        Items = places,
        Rows = 6,
        Icon = false,
        Placeholder = #places > 0 and ("Search " .. #places .. " places") or "Search places…",
        Empty = #places > 0 and "No place with that name" or "No saved places on this map",
        Origin = myPosition,
        Callback = function(item)
            tpTo(CFrame.new(item.Position))
        end,
    })

    -- the part to stand next to: the thing itself, its root, its primary part or any part inside it
    local function partOf(inst)
        if not inst or not inst.Parent then return nil end
        if inst:IsA("BasePart") then return inst end
        local part = inst:FindFirstChild("HumanoidRootPart")
            or (inst:IsA("Model") and inst.PrimaryPart)
            or inst:FindFirstChildWhichIsA("BasePart", true)
        if part and part.Position.Y < -1000 then return nil end -- parked under the map: not reachable
        return part
    end
    -- a list fed by collect() -> { { name, instance, offset } }: refreshed only when the names change;
    -- the same name twice gets a number; a row teleports next to its instance as it is now
    local function liveList(section, placeholder, empty, collect)
        local list = section:LocationList({
            Items = {},
            Rows = 6,
            Icon = false,
            Placeholder = placeholder,
            Empty = empty,
            Origin = myPosition,
            Interval = 1,
            Callback = function(item)
                local part = partOf(item.Instance)
                if part then
                    tpTo(part.CFrame * item.Offset)
                else
                    notify("Teleport", item.Title .. " is gone", "triangle-alert", "warning")
                end
            end,
        })
        local lastKey
        return function()
            local found = collect()
            local seen, items, keys = {}, {}, {}
            for _, f in ipairs(found) do
                seen[f[1]] = (seen[f[1]] or 0) + 1
                local title = seen[f[1]] > 1 and (f[1] .. " " .. seen[f[1]]) or f[1]
                local inst = f[2]
                items[#items + 1] = {
                    Title = title,
                    Instance = inst,
                    Offset = f[3] or CFrame.new(0, 3, 0),
                    Position = function()
                        local part = partOf(inst)
                        return part and part.Position
                    end,
                }
                keys[#keys + 1] = title
            end
            local key = table.concat(keys, "\0")
            if key ~= lastKey then
                lastKey = key
                list:SetItems(items)
            end
        end
    end
    local function byName(a, b)
        return a[1]:lower() < b[1]:lower()
    end

    local refreshNPCs = liveList(tpTabs.NPCs, "Search NPCs", "No NPC here", function()
        local out = {}
        local folder = workspace:FindFirstChild("npc")
        for _, model in ipairs(folder and folder:GetChildren() or {}) do
            if model:IsA("Model") and partOf(model) then
                local t = model:FindFirstChild("npctype")
                local v = t and t:IsA("ValueBase") and t.Value
                out[#out + 1] = { (type(v) == "string" and v ~= "") and v or model.Name, model, CFrame.new(0, 2, 6) }
            end
        end
        -- boss mission givers count as NPCs too (marked to stay on top): workspace.bossdropmission.missions["Ryuji Kenichi"].missiongiver
        local missions = workspace:FindFirstChild("bossdropmission")
            and workspace.bossdropmission:FindFirstChild("missions")
        for _, mission in ipairs(missions and missions:GetChildren() or {}) do
            local giver = mission:FindFirstChild("missiongiver") or mission
            if partOf(giver) then out[#out + 1] = { mission.Name .. " Mission", giver, CFrame.new(0, 2, 6), true } end
        end
        -- missions first (they are easy to lose among many mobs), then everything by name
        table.sort(out, function(a, b)
            if (a[4] == true) ~= (b[4] == true) then return a[4] == true end
            return byName(a, b)
        end)
        return out
    end)

    local refreshSpots = liveList(tpTabs.Spots, "Search duels, spawns…", "Nothing on this map", function()
        local out = {}
        -- duel arenas: workspace.map2.duel["1v1s"].pad1, pad2...
        local duel = workspace:FindFirstChild("map2") and workspace.map2:FindFirstChild("duel")
        for _, arena in ipairs(duel and duel:GetChildren() or {}) do
            local pads = 0
            for _, pad in ipairs(arena:GetChildren()) do
                if pad.Name:lower():find("^pad") and partOf(pad) then
                    pads += 1
                    out[#out + 1] = { "Duel · " .. arena.Name .. " " .. pad.Name, pad }
                end
            end
            if pads == 0 and partOf(arena) then out[#out + 1] = { "Duel · " .. arena.Name, arena } end
        end
        -- the wanted board, on the maps that have one: one row, at workspace.WANTED.Model (the folder's other parts
        -- are the same place)
        local wanted = workspace:FindFirstChild("WANTED")
        local board = wanted and (wanted:FindFirstChild("Model") or wanted)
        if board and partOf(board) then out[#out + 1] = { "Wanted", board, CFrame.new(0, 3, 6) } end
        local spawns = workspace:FindFirstChild("spawns")
        for _, sp in ipairs(spawns and spawns:GetChildren() or {}) do
            if partOf(sp) then out[#out + 1] = { "Spawn · " .. sp.Name, sp } end
        end
        return out
    end)

    refreshNPCs()
    refreshSpots()
    -- NPCs spawn and despawn: listen to the folder (it can also appear later); everything is looked at again every few seconds
    local watched
    local function watch()
        local folder = workspace:FindFirstChild("npc")
        if folder and folder ~= watched then
            watched = folder
            local queued = false
            local function queue()
                if queued then return end
                queued = true
                task.delay(0.3, function()
                    queued = false
                    if hub.Running then pcall(refreshNPCs) end
                end)
            end
            hubConnect(folder.ChildAdded, queue)
            hubConnect(folder.ChildRemoved, queue)
        end
    end
    watch()
    cardLoop("Teleport lists", Locations, 3, function()
        watch()
        refreshNPCs()
        refreshSpots()
    end)

    -- AFK spots only exist in My Home
    if placeType == "home" then
        local afk = teleportsPage:Card({ Title = "AFK", Icon = "bed", Side = "Right" })
        local function apartment()
            local map = workspace:FindFirstChild("map")
            return map and map:FindFirstChild(LocalPlayer.Name .. "apartment")
        end
        for _, a in ipairs({ { "Bed", "afkreward", "bed" }, { "Ramen", "Ramen", "soup" } }) do
            afk:Button({
                Title = a[1],
                Icon = a[3],
                Align = "Left",
                Callback = function()
                    local ap = apartment()
                    local part = ap and ap:FindFirstChild(a[2])
                    if part then
                        tpTo(part.CFrame)
                    else
                        notify("AFK", a[1] .. " not found", "triangle-alert", "warning")
                    end
                end,
            })
        end
        local seatRow = afk:Row({ Gap = 4 })
        for i = 1, 4 do
            seatRow:Button({
                Title = "Seat " .. i,
                Size = "Small",
                Callback = function()
                    local ap = apartment()
                    local model = ap and ap:FindFirstChild("Model")
                    local seats = {}
                    if model then
                        for _, s in ipairs(model:GetChildren()) do
                            if s:IsA("Seat") then seats[#seats + 1] = s end
                        end
                    end
                    if seats[i] then
                        tpTo(seats[i].CFrame)
                    else
                        notify("AFK", "Seat " .. i .. " not found", "triangle-alert", "warning")
                    end
                end,
            })
        end
    end
end

----- Character colors -----
-- Colours go through the game's own remote: startevent:FireServer(part, "r,g,b") with values 0-1. Rainbow cycles the
-- hue on a timer; turning it off (or unloading) puts back the colours you had before.
do
    local parts = {
        { key = "haircolor", title = "Hair" },
        { key = "skin", title = "Body" },
        { key = "beardcolor", title = "Beard" },
    }
    local groups = { hair = { "haircolor", "beardcolor" }, body = { "skin" } }
    local rainbow = { hair = false, body = false }
    local interval, hue = 1, 0
    local colors, animated, restore = {}, {}, {}
    local pickers = {}

    local function parseHex(text)
        text = type(text) == "string" and text:match("^%s*#?(%x%x%x%x%x%x)%s*$")
        return text and Color3.fromHex(text)
    end
    local function currentColor(part) -- the colour the game has saved for this part
        local s = statz()
        local character = s and s:FindFirstChild("character")
        local value = character and character:FindFirstChild(part)
        local v = value and value:IsA("ValueBase") and value.Value
        if typeof(v) == "Color3" then return v end
        if typeof(v) == "BrickColor" then return v.Color end
        if type(v) ~= "string" then return nil end
        local a, b, c = v:match("^%s*([^,]+),%s*([^,]+),%s*([^,]+)%s*$")
        a, b, c = tonumber(a), tonumber(b), tonumber(c)
        if a and b and c and a >= 0 and a <= 1 and b >= 0 and b <= 1 and c >= 0 and c <= 1 then
            return Color3.new(a, b, c)
        end
        return parseHex(v)
    end
    local function send(part, color)
        local remote = LocalPlayer:FindFirstChild("startevent")
        if not (remote and remote:IsA("RemoteEvent")) then return false end
        return pcall(function()
            remote:FireServer(part, ("%.9f,%.9f,%.9f"):format(color.R, color.G, color.B))
        end)
    end
    local function groupOf(part)
        return part == "skin" and "body" or "hair"
    end
    -- the hair colour also goes on both hair pieces of your character (Customize.Hair.hair and Customize.Hair2.hair),
    -- and is put back on them after a respawn
    local hairColor
    local function paintHair(color)
        hairColor = color
        local customize = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Customize")
        if not customize then return end
        for _, name in ipairs({ "Hair", "Hair2" }) do
            local piece = customize:FindFirstChild(name)
            local hair = piece and piece:FindFirstChild("hair")
            if hair and hair:IsA("BasePart") then
                pcall(function()
                    hair.Color = color
                end)
            end
        end
    end
    hubConnect(LocalPlayer.CharacterAdded, function(character)
        if not hairColor then return end
        local customize = character:WaitForChild("Customize", 15)
        if not customize then return end
        task.wait(1) -- (after the game has dressed the character)
        if hub.Running and hairColor then paintHair(hairColor) end
    end)
    -- haircolor also goes out as haircolor2 (the second hair piece; the game keeps no saved value for it)
    local function sendColor(part, color)
        if not send(part, color) then return false end
        if part == "haircolor" then
            send("haircolor2", color)
            paintHair(color)
        end
        return true
    end

    local card = colorsPage:Card({ Title = "Character colors", Icon = "palette" })
    -- the preview: a clone of your character, recoloured as you pick (body parts for Body; parts named or inside
    -- something named hair / beard for Hair / Beard)
    local preview = card:Viewport({ Height = 150, Spin = true, Lower = 0.05 })
    local bodyParts = {
        Head = true,
        Torso = true,
        ["Left Arm"] = true,
        ["Right Arm"] = true,
        ["Left Leg"] = true,
        ["Right Leg"] = true,
        UpperTorso = true,
        LowerTorso = true,
        LeftUpperArm = true,
        LeftLowerArm = true,
        LeftHand = true,
        RightUpperArm = true,
        RightLowerArm = true,
        RightHand = true,
        LeftUpperLeg = true,
        LeftLowerLeg = true,
        LeftFoot = true,
        RightUpperLeg = true,
        RightLowerLeg = true,
        RightFoot = true,
    }
    local function previewPart(part, model)
        if bodyParts[part.Name] and part.Parent == model then return "skin" end
        -- the hair pieces: everything under Customize.Hair / Customize.Hair2 (and any other Hair* there), and the
        -- hair accessory the game puts on the character (an Accessory with a generic name; it takes the hair colour)
        if part:FindFirstAncestorWhichIsA("Accessory") then return "haircolor" end
        local customize = model:FindFirstChild("Customize")
        if customize and part:IsDescendantOf(customize) then
            local piece = part
            while piece.Parent ~= customize do
                piece = piece.Parent
            end
            if piece.Name:lower():find("^hair") then return "haircolor" end
        end
        local node = part
        while node and node ~= model do
            local name = node.Name:lower()
            if name:find("beard") then return "beardcolor" end
            if name:find("hair") then return "haircolor" end
            node = node.Parent
        end
        return nil
    end
    local function paintPreview()
        local model = preview.Model
        if not model then return end
        for _, d in ipairs(model:GetDescendants()) do
            if d:IsA("BasePart") then
                local part = previewPart(d, model)
                local color = part and (animated[part] or colors[part])
                if color then pcall(function()
                    d.Color = color
                end) end
            elseif d:IsA("BodyColors") then
                d:Destroy() -- (it would paint the body over our colour)
            end
        end
    end
    -- the preview takes your character again when it changes, and when its Customize pieces change (the game adds
    -- Hair2's hair a moment after the character spawns, so a copy taken right away has only the first hair)
    local previewOf, previewPieces, readColors
    local function piecesOf(character)
        local customize = character and character:FindFirstChild("Customize")
        return customize and #customize:GetDescendants() or 0
    end
    loop(
        "Look preview",
        1,
        whenVisible(card.frame, function()
            local character = LocalPlayer.Character
            local pieces = piecesOf(character)
            if character ~= previewOf or pieces ~= previewPieces then
                -- (your saved colours, read again for each new character; a picked colour stays while only the pieces change)
                if character ~= previewOf and readColors then readColors() end
                previewOf, previewPieces = character, pieces
                preview:SetObject(character)
                paintPreview()
            end
        end)
    )

    -- one picker open at a time; the preview eases onto your head while Hair or Beard is open (whole body otherwise)
    local openPicker
    local function headPieces(model)
        local list = { model:FindFirstChild("Head") }
        local customize = model:FindFirstChild("Customize")
        for _, piece in ipairs(customize and customize:GetChildren() or {}) do
            local name = piece.Name:lower()
            if name:find("^hair") or name:find("beard") then list[#list + 1] = piece end
        end
        return list
    end
    local function onPickerOpen(key, open)
        if open then
            if openPicker and openPicker ~= key and pickers[openPicker] then pickers[openPicker]:SetOpen(false) end
            openPicker = key
            preview:Focus(key ~= "skin" and headPieces or nil)
        elseif openPicker == key then
            openPicker = nil
            preview:Focus(nil)
        end
    end
    -- each row gets its own Apply, shown only while the picked colour differs from the one you have
    local function sameColor(a, b)
        return a ~= nil and b ~= nil and a:ToHex() == b:ToHex()
    end
    local function updateAction(key)
        local picker = pickers[key]
        if picker then
            picker:ShowAction(
                not rainbow[groupOf(key)] and colors[key] ~= nil and not sameColor(colors[key], currentColor(key))
            )
        end
    end
    for _, part in ipairs(parts) do
        colors[part.key] = currentColor(part.key)
        pickers[part.key] = card:ColorPicker({
            Title = part.title,
            Default = colors[part.key] or Color3.new(1, 1, 1),
            RainbowButton = false, -- (the Rainbow card on the right does that)
            OnOpen = function(open)
                onPickerOpen(part.key, open)
            end,
            Action = {
                Title = "Apply",
                Callback = function()
                    if not pickers[part.key].ActionVisible then return end -- (the panel's Apply with nothing changed: just closes)
                    local color = colors[part.key]
                    if rainbow[groupOf(part.key)] then
                        notify("Character colors", "Turn the rainbow off first", "triangle-alert", "warning")
                    elseif color and sendColor(part.key, color) then
                        pickers[part.key]:ShowAction(false)
                        notify("Character colors", part.title .. " color sent", "palette")
                        task.delay(1.5, function()
                            previewOf = nil
                        end) -- (the preview takes your character again, as the game dressed it)
                    else
                        notify("Character colors", "Could not send the color", "triangle-alert", "warning")
                    end
                end,
            },
            Callback = function(color)
                if not animated[part.key] then
                    colors[part.key] = color
                    paintPreview()
                    updateAction(part.key)
                end
            end,
        })
    end
    -- Reset: back to the colours the game has saved for you (drops the picks you have not applied)
    function readColors()
        for _, part in ipairs(parts) do
            local color = not animated[part.key] and currentColor(part.key)
            if color then
                colors[part.key] = color
                pickers[part.key]:Set(color, true)
            end
            updateAction(part.key)
        end
        paintPreview()
    end
    card:Button({
        Title = "Reset",
        Callback = function()
            readColors()
        end,
    })

    -- Rainbow: on / off in the title, which parts (Hair = hair and beard, Body = skin, Both), how often it changes
    local function restoreGroup(group)
        for _, part in ipairs(groups[group]) do
            if animated[part] then
                local original = restore[part]
                if original and sendColor(part, original) then
                    colors[part] = original
                else
                    colors[part] = currentColor(part) or colors[part] or Color3.new(1, 1, 1)
                    if part == "haircolor" then hairColor = nil end -- (nothing to put back: leave the hair to the game)
                end
                if hub.Running and pickers[part] then pickers[part]:Set(colors[part], true) end
            end
            restore[part], animated[part] = nil, nil
        end
        paintPreview()
    end
    local rainbowOn, rainbowParts = false, "Both"
    local function setGroup(group, on)
        if on == rainbow[group] then return end
        rainbow[group] = on
        if on then
            for _, part in ipairs(groups[group]) do
                restore[part] = currentColor(part) or false
            end -- false: nothing to put back
        else
            restoreGroup(group)
        end
        for _, part in ipairs(groups[group]) do
            updateAction(part)
        end
    end
    local function syncRainbow()
        setGroup("hair", rainbowOn and rainbowParts ~= "Body")
        setGroup("body", rainbowOn and rainbowParts ~= "Hair")
    end
    local rb = colorsPage:Card({ Title = "Rainbow", Icon = "droplets", Side = "Right" }) -- (above Outfit)
    rb:HeaderSwitch({
        Flag = "cc_rb",
        Default = false,
        Callback = function(on)
            rainbowOn = on
            syncRainbow()
        end,
    })
    rb:Segment({
        Title = "Parts",
        Flag = "cc_rb_parts",
        Items = { "Hair", "Body", "Both" },
        Default = "Both",
        Style = "Pills",
        Callback = function(v)
            rainbowParts = v
            syncRainbow()
        end,
    })
    rb:Slider({
        Title = "Interval",
        Flag = "cc_rb_interval",
        Min = 0.25,
        Max = 5,
        Step = 0.05,
        Default = 1,
        Suffix = " s",
        Callback = function(v)
            interval = v
        end,
    })

    hub.Cleanup[#hub.Cleanup + 1] = function()
        restoreGroup("hair")
        restoreGroup("body")
    end
    task.spawn(function()
        while hub.Running do
            local dt = task.wait(interval)
            if not hub.Running then break end
            hue = (hue + dt * 0.18) % 1
            local color = Color3.fromHSV(hue, 1, 1)
            local changed = false
            for group, members in pairs(groups) do
                if rainbow[group] then
                    for _, part in ipairs(members) do
                        if restore[part] ~= nil and sendColor(part, color) then
                            animated[part] = color
                            changed = true
                            if pickers[part] then pickers[part]:Set(color, true) end
                        end
                    end
                end
            end
            if changed then paintPreview() end
        end
    end)
end

----- Loadout -----
do
    local function refreshRCNames()
        pcall(function()
            local shop = mainGui().RYOshop.Shoplimited.BossTabb
            for i = 1, 3 do
                shop["bg" .. i].kg.name.Text = workspace.RCGENKAI["item" .. i].Value
            end
        end)
    end
    local function showShopCodes()
        local ok = pcall(function()
            local items = mainGui().RYOshop.ShopItems
            for _, v in ipairs(items.bigshop:GetChildren()) do
                if v:FindFirstChild("purchase") then v.purchase.Text = v.Name end
            end
            for _, v in ipairs(items.limitedshop:GetChildren()) do
                if v:FindFirstChild("kg") then v.kg.ryo2.Text = v.Name end
            end
        end)
        refreshRCNames()
        notify(
            "Code names",
            ok and "Showed code names in the RC Shop" or "RC Shop not found",
            ok and "scan-search" or "triangle-alert",
            not ok and "warning" or nil
        )
    end
    local function setShopVisible(on)
        pcall(function()
            local gui = mainGui()
            gui.RYOshop.Visible = on
            gui.Blur.Visible = not on
            gui.ingame.Menu.Visible = not on
        end)
    end
    ----- Selection lists -----
    local function childNames(folder) -- lists show the game's original (code) names
        local out = {}
        if folder then
            for _, v in ipairs(folder:GetChildren()) do
                out[v.Name] = true
            end
        end
        return out
    end

    local Lists = {}
    local function buildLists()
        local alljutsu = ReplicatedStorage:FindFirstChild("alljutsu")
        local gui = mainGui()
        local el, bl = {}, {}
        if alljutsu then -- the game's own markers: ELEMENT / KG
            for _, v in ipairs(alljutsu:GetChildren()) do
                if v:FindFirstChild("ELEMENT") then el[v.Name] = true end
                if v:FindFirstChild("KG") then bl[v.Name] = true end
            end
        end
        Lists.element = el
        Lists.bloodline = bl
        Lists.kenjutsu = childNames(alljutsu and alljutsu:FindFirstChild("ALLKENSTYLES"))
        Lists.style = childNames(alljutsu and alljutsu:FindFirstChild("FIGHTINGSTYLES"))
        local shop = gui and gui:FindFirstChild("RYOshop") and gui.RYOshop:FindFirstChild("ShopItems")
        Lists.cloth = childNames(shop and shop:FindFirstChild("bigshop"))
        local limited = childNames(shop and shop:FindFirstChild("limitedshop"))
        for code in pairs(bl) do
            limited[code] = true
        end
        Lists.limited = limited
    end
    local function count(map)
        local n = 0
        for _ in pairs(map) do
            n += 1
        end
        return n
    end
    local emptyList = { "-" }
    local function sourceOf(key, code) -- object to read REALNAME from
        local aj = ReplicatedStorage:FindFirstChild("alljutsu")
        if not aj then return nil end
        if key == "kenjutsu" then
            local f = aj:FindFirstChild("ALLKENSTYLES")
            return f and f:FindFirstChild(code)
        end
        if key == "style" then
            local f = aj:FindFirstChild("FIGHTINGSTYLES")
            return f and f:FindFirstChild(code)
        end
        if key == "cloth" then return nil end
        return aj:FindFirstChild(code)
    end
    local function itemsOf(key) -- alphabetically sorted name list (the game's display names)
        local out = {}
        for code in pairs(Lists[key] or {}) do
            out[#out + 1] = labelFor(code, sourceOf(key, code))
        end
        local function order(name) -- (numbers count as numbers: 2 comes before 10)
            return (name:lower():gsub("%d+", function(d)
                return ("%09d"):format(tonumber(d))
            end))
        end
        table.sort(out, function(a, b)
            return order(a) < order(b)
        end)
        return #out > 0 and out or emptyList
    end

    local function refreshLists(silent)
        buildLists()
        Lists.version = (Lists.version or 0) + 1 -- (the slot lists fill themselves again)
        if not silent then
            notify(
                "Lists refreshed",
                ("%d bloodlines · %d elements · %d kenjutsu · %d styles · %d clothes"):format(
                    count(Lists.bloodline),
                    count(Lists.element),
                    count(Lists.kenjutsu),
                    count(Lists.style),
                    count(Lists.cloth)
                ),
                "refresh-cw"
            )
        end
    end
    buildLists()

    ----- Loadout -----
    local Loadout = Tabs.Loadout:Page("Changer", { Compact = true })

    -- The game's value for a slot as a readable name, or "Empty"
    local function slotNow(get)
        local ok, v = pcall(function()
            local o = get()
            return o and o.Value
        end)
        if ok and type(v) == "string" and v ~= "" then return toLabel(v) end
        return "Empty"
    end
    local slotGetters = {
        element = function(i)
            return function()
                return statz().main["element" .. i]
            end
        end,
        bloodline = function(i)
            return function()
                return statz().main["kg" .. i]
            end
        end,
        cloth = function(i)
            return function()
                return workspace["4hourshop"]["item" .. i]
            end
        end,
        limited = function(i)
            return function()
                return workspace.RCGENKAI["item" .. i]
            end
        end,
        kenjutsu = function()
            return function()
                return statz().breathingstyle
            end
        end,
        style = function()
            return function()
                return statz().fightingstyle
            end
        end,
    }
    -- A list for every slot (Changer, RC Shop). A slot shows what is in it now; another choice in its list is only marked
    -- (green edge) until Apply sets them all. A slot with a choice waiting keeps it when the game changes the slot.
    -- instant: no Apply, a choice is set right away (one that can't be set goes back)
    local function slotEditor(title, onApplied, instant)
        local editor = { slots = {} } -- slots: { key, index, name, list, now, pick } (now, pick: names as shown)
        local function changedSlots()
            local out = {}
            for _, slot in ipairs(editor.slots) do
                if slot.pick and slot.pick ~= slot.now then out[#out + 1] = slot end
            end
            return out
        end
        local function paint()
            for _, slot in ipairs(editor.slots) do
                slot.list:SetMark(slot.pick and slot.pick ~= slot.now and "success" or nil)
            end
            local n, button = #changedSlots(), editor.button
            if not button then return end
            button:SetTitle(n == 0 and "Nothin changed" or ("Apply %d change%s"):format(n, n == 1 and "" or "s"))
            if n == 0 then
                button:Lock("")
            else
                button:Unlock()
            end
        end
        -- the names a slot can hold; what is in it now is always one of them
        local function slotItems(slot)
            local items = itemsOf(slot.key)
            if slot.now and not table.find(items, slot.now) then
                items = table.clone(items)
                table.insert(items, 1, slot.now)
            end
            return items
        end
        function editor.add(parent, key, index, name, listTitle, titleWidth)
            local slot = { key = key, index = index, name = name }
            slot.list = parent:Dropdown({
                Title = listTitle,
                Wide = true,
                TitleWidth = titleWidth,
                Items = itemsOf(key),
                Search = true,
                NoneText = "Empty",
                Callback = function(v)
                    slot.pick = (v ~= "-" and v ~= nil) and v or nil
                    if instant then
                        editor.apply()
                    end
                    paint()
                end,
            })
            editor.slots[#editor.slots + 1] = slot
            return slot
        end
        function editor.refresh()
            for _, slot in ipairs(editor.slots) do
                local now = slotNow(slotGetters[slot.key](slot.index))
                now = now ~= "Empty" and now or nil
                if now ~= slot.now or Lists.version ~= slot.version then
                    local waiting = slot.pick and slot.pick ~= slot.now
                    -- (a name can come late: the choice is kept by its code)
                    local code = waiting and toCode(slot.pick)
                    slot.now, slot.version = now, Lists.version
                    local items = slotItems(slot)
                    slot.pick = waiting and toLabel(code) or now
                    slot.list:SetItems(items)
                    slot.list:Set(slot.pick, true)
                elseif slot.pick == nil and now then -- (the list was cleared)
                    slot.pick = now
                    slot.list:Set(now, true)
                end
            end
            paint()
        end
        function editor.apply()
            local changes, done = changedSlots(), {}
            if #changes == 0 then return end
            for _, slot in ipairs(changes) do
                local ok = pcall(function()
                    slotGetters[slot.key](slot.index)().Value = toCode(slot.pick)
                end)
                if ok then
                    done[#done + 1] = slot.name .. ": " .. slot.pick
                elseif instant then
                    slot.pick = slot.now
                    slot.list:Set(slot.now, true)
                end
            end
            onApplied()
            if #done == #changes then
                notify(title, table.concat(done, ", "), "check")
            else
                local text = ("%d of %d set (%s)"):format(#done, #changes, placeName())
                notify(title, text, "triangle-alert", "warning")
            end
        end
        function editor.addApply(parent)
            editor.button = parent:Button({ Title = "Nothin changed", Style = "Primary", Callback = editor.apply })
        end
        return editor
    end

    ----- Loadout › Changer: a tab per type with a list for each slot, one Apply for all of them; what is on you, right -----
    local refreshCurrent
    do
        local Pick = Loadout:Card({ Title = "Changer", Icon = "arrow-left-right" })
        local editor = slotEditor("Changer", function()
            refreshCurrent()
        end)
        local kindTabs = Pick:Tabs({ "Element", "Bloodline", "Kenjutsu", "Style" })
        for i = 1, 4 do
            editor.add(kindTabs.Element, "element", i, "Element " .. i, tostring(i))
        end
        for i = 1, 4 do
            editor.add(kindTabs.Bloodline, "bloodline", i, "Bloodline " .. i, tostring(i))
        end
        editor.add(kindTabs.Kenjutsu, "kenjutsu", 1, "Kenjutsu", "Kenjutsu", 60)
        local styleSlot = editor.add(kindTabs.Style, "style", 1, "Style", "Style", 60)
        -- Buy style: the game's own unlock (selectmartialstyle), paid in RELL Coins; an owned style is just equipped
        kindTabs.Style:Button({
            Title = "Buy style",
            Style = "Ghost",
            Hold = 1,
            Callback = function()
                local code = styleSlot.pick and toCode(styleSlot.pick)
                if not code then return notify("Buy style", "Pick one from the list first", "list", "warning") end
                local aj = ReplicatedStorage:FindFirstChild("alljutsu")
                local styles = aj and aj:FindFirstChild("FIGHTINGSTYLES")
                local style = styles and styles:FindFirstChild(code)
                local st = statz()
                if not (style and st) then
                    notify("Buy style", "Style not found", "triangle-alert", "warning")
                    return
                end
                local name = labelFor(code, style)
                local unlocked = st:FindFirstChild("unlocked")
                if unlocked and unlocked:FindFirstChild(code) then
                    fire("selectmartialstyle", style)
                    notify("Buy style", name .. " is already urs, equipped it", "check")
                    return
                end
                -- (ur RC is not read, the hub doesn't know where the game keeps it: the game's answer tells instead, the
                -- style in unlocked or its "Not Enough" note)
                local price = style:FindFirstChild("spins") and tonumber(style.spins.Value)
                local cost = price and (" for %d RC"):format(price) or ""
                local oldNote = rellCoinOut()
                fire("selectmartialstyle", style)
                task.spawn(function()
                    for _ = 1, 15 do
                        task.wait(0.2)
                        local now = statz() and statz():FindFirstChild("unlocked")
                        if now and now:FindFirstChild(code) then
                            return notify("Buy style", "Bought " .. name .. cost, "check", "success")
                        end
                        if rellCoinOut() and not oldNote then break end
                    end
                    local why = rellCoinOut() and not oldNote and "Not enough RC" .. (price and (", needs %d"):format(price) or "")
                    notify("Buy style", why or (name .. " wasn't bought (RC or its scroll missin?)"), "triangle-alert", "warning")
                end)
            end,
        })
        editor.addApply(Pick) -- (under the tabs: it counts the changes waiting in all of them)

        local Now = Loadout:Card({ Title = "Current", Icon = "list", Side = "Right" })
        Now:HeaderButton({
            Title = "Refresh",
            Hold = 1,
            Callback = function()
                refreshLists(false)
                refreshCurrent()
            end,
        })
        local nowTable = Now:Table({
            Height = 168,
            Sortable = false,
            Columns = { { Title = "Slot", Width = 0.24 }, "Element · Bloodline" },
            Items = {},
        })
        local drawn
        function refreshCurrent()
            editor.refresh()
            local rows = {}
            for i = 1, 4 do
                local element, blood = slotNow(slotGetters.element(i)), slotNow(slotGetters.bloodline(i))
                rows[i] = { "Slot " .. i, element .. " · " .. blood }
            end
            rows[5] = { "Kenjutsu", slotNow(slotGetters.kenjutsu()) }
            rows[6] = { "Style", slotNow(slotGetters.style()) }
            local key = {}
            for i, row in ipairs(rows) do
                key[i] = row[2]
            end
            key = table.concat(key, "\0")
            if key == drawn then return end -- (drawn again only when something changed)
            drawn = key
            nowTable:SetItems(rows)
        end
        refreshCurrent()
    end

    ----- Loadout › RC Shop: a tab per kind (4 accessories, 3 limited) with a list for every slot, set as soon as it is picked; options right -----
    local Shop = Tabs.Loadout:Page("RC Shop", { Compact = true })
    if placeType == "menu" then Shop:SetHidden(true) end -- (menu: Loadout shows Changer and Movesets only)
    local refreshShopNow
    do
        local editor = slotEditor("RC Shop", function()
            refreshRCNames()
            refreshShopNow()
        end, true)
        local ShopCard = Shop:Card({ Title = "RC Shop", Icon = "store" })
        local kinds = ShopCard:Tabs({ "Accessories", "Limited" })
        for i = 1, 4 do
            editor.add(kinds.Accessories, "cloth", i, "Slot " .. i, tostring(i))
        end
        for i = 1, 3 do
            editor.add(kinds.Limited, "limited", i, "Limited " .. i, tostring(i))
        end
        local options = Shop:Card({ Title = "Options", Icon = "settings-2", Side = "Right", Desc = "On ur screen only. Lists empty? Turn Show in game on once, den Refresh" })
        options:Toggle({
            Title = "Show in game",
            Callback = function(on)
                setShopVisible(on)
            end,
        })
        local buttons = options:Row({ Gap = 6 })
        buttons:Button({ Title = "Codes", Callback = showShopCodes })
        buttons:Button({
            Title = "Refresh",
            Hold = 1,
            Callback = function()
                refreshLists(false)
                refreshShopNow()
            end,
        })
        refreshShopNow = editor.refresh -- (it rolls over every 4 hours)
        refreshShopNow()
    end

    ----- Loadout › Movesets: anyone's moveset in this server (what is on their keys, their elements, bloodlines,
    -- kenjutsu, style), now or in one of their saved movesets, and your own saves (the game's Movesets tab: 5 slots):
    -- they can be loaded here, saving stays in the game's own menu
    do
        local MovesetPage = Tabs.Loadout:Page("Movesets", { Compact = true })
        local keyOrder = { "r", "t", "y", "f", "g", "h", "c", "v", "b", "n", "z", "wep", "wep2", "wep3" }
        local keyTitles = { wep = "Weapon 1", wep2 = "Weapon 2", wep3 = "Weapon 3" }
        local shown = { player = LocalPlayer } -- whose movesets
        -- a move's module by its code name (alljutsu is big: it is walked once, and again at most every 10 s for a new
        -- one; now = true, when a button needs it, walks it at once)
        local moveNames, moveIndex, indexedAt = {}, {}, -math.huge
        local function findMove(code, now)
            local saber = ReplicatedStorage:FindFirstChild("saber")
            local powers = saber and saber:FindFirstChild("powers")
            local found = powers and powers:FindFirstChild(code) or moveIndex[code]
            if found and found.Parent then return found end
            if not now and os.clock() - indexedAt < 10 then return nil end
            indexedAt = os.clock()
            table.clear(moveIndex)
            local aj = ReplicatedStorage:FindFirstChild("alljutsu")
            for _, d in ipairs(aj and aj:GetDescendants() or {}) do
                if d:IsA("ModuleScript") and not moveIndex[d.Name] then moveIndex[d.Name] = d end
            end
            return moveIndex[code]
        end
        local function moveLabel(code) -- the game's name: jutsu, kenjutsu or fighting style
            if type(code) ~= "string" or code == "" then return "Empty" end
            local aj = ReplicatedStorage:FindFirstChild("alljutsu")
            local found = aj and aj:FindFirstChild(code)
            for _, folder in ipairs({ "ALLKENSTYLES", "FIGHTINGSTYLES" }) do
                local f = not found and aj and aj:FindFirstChild(folder)
                found = found or (f and f:FindFirstChild(code))
            end
            if found then return labelFor(code, found) end
            -- a jutsu sits inside its element / bloodline, a weapon in saber.powers. Their names stay out of the lists'
            -- own name table: a rework has the same name as the jutsu it replaces
            local name = moveNames[code]
            if name == nil then
                local move = findMove(code)
                local real = move and (move:FindFirstChild("REALNAME") or move:FindFirstChild("realname"))
                name = real and type(real.Value) == "string" and real.Value ~= "" and real.Value or false
                if move then moveNames[code] = name end
            end
            return name or code
        end
        local function valueIn(folder, name)
            local v = folder and folder:FindFirstChild(name)
            if v and v:IsA("ValueBase") then return v.Value end
            return nil
        end
        -- what the shown moveset holds, by name (r, t... element1, kg1, breathingstyle, fightingstyle, throwable...), or nil
        -- and why not
        local function movesetOf(plr, view)
            local st = plr and plr.Parent and plr:FindFirstChild("statz")
            if not st then return nil, "Not in the server" end
            local out = {}
            if view == "Now" then
                local keys, main, sword =
                    st:FindFirstChild("keys"), st:FindFirstChild("main"), st:FindFirstChild("sword")
                if not keys then return nil, "The game doesn't share this" end
                for _, k in ipairs(keyOrder) do
                    out[k] = valueIn(keys, k)
                end
                for i = 1, 4 do
                    out["element" .. i], out["kg" .. i] = valueIn(main, "element" .. i), valueIn(main, "kg" .. i)
                end
                for _, n in ipairs({ "breathingstyle", "breathingstyle2", "fightingstyle" }) do
                    out[n] = valueIn(st, n)
                end
                out.throwable, out.throwable2 = valueIn(sword, "throwable"), valueIn(sword, "throwable2")
                return out
            end
            local saves = st:FindFirstChild("movesetsaving")
            local save = saves and saves:FindFirstChild("save" .. view)
            if not save then return nil, "The game doesn't share this" end
            if valueIn(save, "saved") == false then return nil, "Save " .. view .. " is empty" end
            for _, v in ipairs(save:GetChildren()) do
                if v:IsA("ValueBase") and v.Name ~= "saved" then out[v.Name] = v.Value end
            end
            return out
        end
        -- two movesets the same on these names (a name neither has is skipped; nothing in common: not the same)
        local function sameMoveset(a, b, names)
            if not (a and b) then return false end
            local compared = 0
            for _, k in ipairs(names) do
                if a[k] ~= nil and b[k] ~= nil then
                    compared += 1
                    if a[k] ~= b[k] then return false end
                end
            end
            return compared > 0
        end

        -- someone else's moves onto your keys: only the ones you have unlocked, on the keys the game lets you put a jutsu
        -- on, sent the way the game's own Equip does (equipjutsu, key, the jutsu's module)
        local copyKeys = { "r", "t", "y", "f", "g", "h", "v", "b", "n" }
        -- Load: your own save (made in the game's Movesets tab) without opening its menu. The game's own "loadloadout" goes
        -- first. The server refuses it for a while after the last switch (a note in LocalPlayer.noti: "... until you can
        -- switch loadouts"); then the same save is put on piece by piece with the calls of the game's own Equip buttons:
        --   kgbag (elements, bloodlines, kenjutsu), selectmartialstyle, equipkg / equipmode (C and Z), equipjutsu (keys),
        --   equipweapon (weapon, throwables). Weapon 2 / 3 have no Equip of their own.
        -- What the game says happened is what is told: every piece is checked in statz after it is sent.
        local loader = { busy = false }
        -- stylua: ignore
        loader.order = {
            "element1", "element2", "element3", "element4", "kg1", "kg2", "kg3", "kg4",
            "breathingstyle", "breathingstyle2", "fightingstyle", "c", "z",
            "r", "t", "y", "f", "g", "h", "v", "b", "n", "wep", "wep2", "wep3", "throwable", "throwable2",
        }
        loader.titles = {
            breathingstyle = "Kenjutsu",
            breathingstyle2 = "Kenjutsu 2",
            fightingstyle = "Style",
            throwable = "Throwable 1",
            throwable2 = "Throwable 2",
        }
        for i = 1, 4 do
            loader.titles["element" .. i], loader.titles["kg" .. i] = "Element " .. i, "Bloodline " .. i
        end
        -- the names where what you have now is not what the save holds (an empty place in the save is left alone: the
        -- game has no call that empties one)
        function loader.left(want)
            local now, out = movesetOf(LocalPlayer, "Now"), {}
            for _, name in ipairs(loader.order) do
                local v = want[name]
                if type(v) == "string" and v ~= "" and (now or {})[name] ~= v then out[#out + 1] = name end
            end
            return out, now or {}
        end
        -- sends one piece; nil when there is nothing to send. Second value: the call is a switch (sent again it takes the
        -- thing off), so it is sent once only. Nothing you don't own is sent for C, Z, style and weapons: for some of them
        -- the same call would buy it
        function loader.send(name, code, now)
            local aj = ReplicatedStorage:FindFirstChild("alljutsu")
            local st = statz()
            local unlocked = st and st:FindFirstChild("unlocked")
            if not (aj and unlocked) then return nil end
            local modes = aj:FindFirstChild("modes")
            local kind, slot = name:match("^(%a+)(%d)$")
            if kind == "element" or kind == "kg" then
                fire("kgbag", (kind == "element" and "e" or "kg") .. slot, code)
                return true
            elseif name == "breathingstyle" then
                fire("kgbag", code, code)
                return true
            elseif name == "breathingstyle2" then
                if not unlocked:FindFirstChild("kenjutsuslot2") then return nil end
                fire("kgbag", code, code, true)
                return true
            elseif name == "fightingstyle" then
                local styles = aj:FindFirstChild("FIGHTINGSTYLES")
                local style = styles and styles:FindFirstChild(code)
                if code == "basic" then
                    style = "basic"
                elseif not (style and unlocked:FindFirstChild(code)) then
                    return nil
                end
                fire("selectmartialstyle", style)
                return true
            elseif name == "c" then -- the bloodline on C: one of the four you wear
                local main = st:FindFirstChild("main")
                for i = 1, 4 do
                    local worn = main and main:FindFirstChild("kg" .. i)
                    local blood = worn and (worn.Value == code or worn.Value .. "mode" == code) and worn.Value
                    local entry = blood and blood ~= "" and aj:FindFirstChild(blood)
                    if entry then
                        local mode = modes and modes:FindFirstChild(blood .. "mode")
                        if entry:FindFirstChild("mode") or code ~= blood then
                            if not (mode and unlocked:FindFirstChild(mode.Name)) then return nil end
                            fire("equipmode", mode)
                        else
                            if not unlocked:FindFirstChild(blood) then return nil end
                            fire("equipkg", worn)
                        end
                        return true, true
                    end
                end
                return nil
            elseif name == "z" then
                if not (modes and unlocked:FindFirstChild(code)) then return nil end
                local base = code:match("^(.+)REWORK$")
                if modes:FindFirstChild(code) then
                    fire("equipmode", modes[code], code)
                elseif base and modes:FindFirstChild(base) then
                    fire("equipmoderework", modes[base], base)
                else
                    return nil
                end
                return true, true
            elseif name == "wep" or kind == "throwable" or name == "throwable" then
                if now.throwable == code or now.throwable2 == code then return nil end -- (worn, in the other place)
                local item = unlocked:FindFirstChild(code) and findMove(code, true)
                if not item then return nil end
                fire("equipweapon", item)
                return true, true
            elseif #name == 1 then
                local move = findMove(code, true)
                if not move then return nil end
                fire("equipjutsu", name, move)
                return true
            end
            return nil
        end
        function loader.pieces(want)
            local switched = {}
            for _ = 1, 2 do -- (twice: a new bloodline or a move that sat on another key can empty a place already filled)
                local todo = loader.left(want)
                if #todo == 0 then break end
                for _, name in ipairs(todo) do
                    if not hub.Running then return end
                    local _, now = loader.left(want)
                    if now[name] ~= want[name] and not switched[name] then
                        local sent, switch = loader.send(name, want[name], now)
                        if switch then switched[name] = true end
                        for _ = 1, sent and 10 or 0 do
                            task.wait(0.1)
                            now = movesetOf(LocalPlayer, "Now") or {}
                            if now[name] == want[name] then break end
                        end
                        loader.draw()
                    end
                end
            end
        end
        -- the game's "You have 00:38 left until you can switch loadouts": true for that note, and the time in it
        function loader.readNote(note)
            local text = note:IsA("StringValue") and note.Value or ""
            if not text:lower():find("switch loadout", 1, true) then return false end
            return true, text:match("%d+:%d+")
        end
        function loader.run(n)
            local want = movesetOf(LocalPlayer, tostring(n))
            if not want then return end
            local before = #loader.left(want)
            local refused, wait = false, nil
            local notes = LocalPlayer:FindFirstChild("noti")
            local link = notes
                and notes.ChildAdded:Connect(function(note)
                    local is, time = loader.readNote(note)
                    if is then
                        refused, wait = true, time
                    end
                end)
            fire("loadloadout", n)
            local left = before
            for _ = 1, 30 do
                task.wait(0.1)
                left = #loader.left(want)
                if refused or left == 0 then break end
            end
            if link then link:Disconnect() end
            -- (some of it changed: the game took it, whatever is left it leaves out itself)
            local taken = not refused and (left == 0 or left < before)
            if not taken and hub.Running then
                local why = refused and ("Loadouts r on cooldown" .. (wait and (" (" .. wait .. ")") or "")) or "Game didn't switch"
                notify("Movesets", why .. ", puttin slot " .. n .. " on piece by piece", "clock")
                loader.pieces(want)
            end
            local missing = {}
            for _, name in ipairs(loader.left(want)) do
                missing[#missing + 1] = loader.titles[name] or keyTitles[name] or name:upper()
            end
            if taken or #missing == 0 then
                notify("Movesets", "Loaded slot " .. n, "download", "success")
            elseif #missing >= before then
                notify("Movesets", "Slot " .. n .. " didn't load, try again in a bit", "triangle-alert", "warning")
            else
                local text = "Loaded slot " .. n .. " without " .. table.concat(missing, ", ")
                notify("Movesets", text, "triangle-alert", "warning")
            end
        end
        function loader.press(n)
            if loader.busy then return end
            loader.busy = true
            -- (the card counts along: how many of the things that differed are on you by now)
            local want = movesetOf(LocalPlayer, tostring(n))
            loader.loading = want and { view = tostring(n), total = #loader.left(want) } or nil
            loader.draw()
            local ok, err = pcall(loader.run, n)
            loader.busy, loader.loading = false, nil
            loader.draw()
            if not ok then hubError("Movesets", err) end
        end
        local function copyMoves(from)
            local st = statz()
            local unlocked, myKeys = st and st:FindFirstChild("unlocked"), st and st:FindFirstChild("keys")
            if not (from and unlocked and myKeys) then return end
            local copied, missing = 0, {}
            for _, k in ipairs(copyKeys) do
                local code = from[k]
                if type(code) == "string" and code ~= "" and valueIn(myKeys, k) ~= code then
                    local move = unlocked:FindFirstChild(code) and findMove(code, true)
                    if move then
                        fire("equipjutsu", k, move)
                        copied += 1
                        task.wait(0.25)
                    else
                        missing[#missing + 1] = moveLabel(code)
                    end
                end
            end
            notify(
                "Movesets",
                (copied == 0 and "Nothing to copy" or (copied .. " move" .. (copied == 1 and "" or "s") .. " copied"))
                    .. (#missing > 0 and (" · u don't have " .. table.concat(missing, ", ")) or ""),
                "copy",
                #missing > 0 and "warning" or nil
            )
        end

        -- one card for each save, side by side (someone else: what they wear now comes first). Bright: what differs from
        -- you, faded: the same (a card with nothing different is all bright, with a green line under its name). Load on
        -- your own saves, Copy (the moves only) on someone else's
        local refreshMoveset
        local SavesCard = MovesetPage:Card({ Wide = true })
        local playerPick = SavesCard:PlayerPick({
            Profile = true,
            Callback = function(id)
                shown.player = Players:GetPlayerByUserId(id) or LocalPlayer
                refreshMoveset()
            end,
        })
        local views, viewItems = { "Now", "1", "2", "3", "4", "5" }, {}
        for i, view in ipairs(views) do
            viewItems[i] = { Key = view, Title = view == "Now" and "Now" or ("Save " .. view), Hidden = view == "Now" }
        end
        local setCards = SavesCard:SetCards({
            Title = "Saves",
            LineHeight = 17,
            Columns = 3,
            LineColumns = 2,
            HeadButton = true,
            LineTips = false,
            Soft = true,
            Fill = true,
            Items = viewItems,
            OnButton = function(view)
                if shown.player == LocalPlayer then
                    loader.press(tonumber(view))
                else
                    copyMoves((movesetOf(shown.player, view)))
                end
            end,
        })
        -- the lines of a card: tag and the names it holds
        local cardLines = {}
        for _, key in ipairs({ "r", "t", "y", "f", "g", "h", "c", "v", "b", "n", "z" }) do
            cardLines[#cardLines + 1] = { tag = key:upper(), names = { key } }
        end
        -- the rest of a set stays off the card (it gets crowded): it shows with the mouse on the "different" note
        local restLines = {
            { tag = "1", names = { "element1", "kg1" } },
            { tag = "2", names = { "element2", "kg2" } },
            { tag = "3", names = { "element3", "kg3" } },
            { tag = "4", names = { "element4", "kg4" } },
            { tag = "Kenjutsu", names = { "breathingstyle", "breathingstyle2" } },
            { tag = "Style", names = { "fightingstyle" } },
            { tag = "Weapon", names = { "wep", "wep2", "wep3" } },
            { tag = "Throwable", names = { "throwable", "throwable2" } },
        }
        -- "Cement Style: Solid Wall" -> Solid Wall, "Acid Style" -> Acid (the whole name shows on hover)
        local function shortName(name)
            return name:match("^[^:]+:%s*(.+)$") or name:match("^(.+) Style$") or name
        end
        local function hasAny(set, names)
            for _, name in ipairs(names) do
                if set and (set[name] or "") ~= "" then return true end
            end
            return false
        end
        local function linesOf(set, sets, left)
            local differs, out = {}, {}
            for _, name in ipairs(left) do
                differs[name] = true
            end
            for _, line in ipairs(cardLines) do
                if line == "-" then
                    out[#out + 1] = "-"
                else
                    -- (only what one of the cards has, then on all of them: Load stays in view without scrolling)
                    local wanted = false
                    for _, other in pairs(sets) do
                        wanted = wanted or hasAny(other, line.names)
                    end
                    if wanted then
                        local short, long, new = {}, {}, false
                        for _, name in ipairs(line.names) do
                            local code = set[name] or ""
                            if code ~= "" then
                                local full = moveLabel(code)
                                short[#short + 1], long[#long + 1] = shortName(full), full
                            end
                            new = new or differs[name] == true
                        end
                        local text = #short > 0 and table.concat(short, " · ") or "empty"
                        out[#out + 1] = {
                            line.tag,
                            text,
                            Color = new and "heading" or nil,
                            Dim = #short == 0 or (not new and #left > 0),
                            Tip = table.concat(long, " · "),
                        }
                    end
                end
            end
            return out
        end
        local function restOf(set, left)
            local out = {}
            for _, line in ipairs(restLines) do
                local names, new = {}, false
                for _, name in ipairs(line.names) do
                    if (set[name] or "") ~= "" then names[#names + 1] = shortName(moveLabel(set[name])) end
                    new = new or table.find(left, name) ~= nil
                end
                if #names > 0 then
                    out[#out + 1] = line.tag .. ": " .. table.concat(names, " · ") .. (new and " (different)" or "")
                end
            end
            return table.concat(out, "\n")
        end
        local drawnCards = {} -- (a card is drawn again only when something on it changed)
        function refreshMoveset()
            local plr = shown.player
            local self_ = plr == LocalPlayer
            local mine = movesetOf(LocalPlayer, "Now") or {}
            local gone = not (plr and plr.Parent)
            if gone then
                playerPick:SetNote("Left the server", "warning")
            else
                playerPick:SetNote("")
            end
            local sets, reasons = {}, {}
            for _, view in ipairs(views) do
                if not (self_ and view == "Now") then
                    sets[view], reasons[view] = movesetOf(plr, view)
                end
            end
            for _, view in ipairs(views) do
                local set, why = sets[view], reasons[view]
                local item = { Hidden = self_ and view == "Now", Lines = false, Button = false, Mark = false }
                item.Progress, item.Faded, item.Foot = false, false, false
                if set then
                    local left = loader.left(set)
                    item.Lines, item.HeadTip = linesOf(set, sets, left), restOf(set, left)
                    -- (the number is the keys on the card only; what else differs is in the tip)
                    local keys = 0
                    for _, name in ipairs(left) do
                        keys += #name == 1 and 1 or 0
                    end
                    item.Note = keys > 0 and (keys .. " different") or "build different"
                    if #left == 0 then
                        item.Note = self_ and "" or "same as urs"
                    end
                    item.Color = #left == 0 and "success" or "muted"
                    item.Mark = #left == 0
                    local bloods = {}
                    for i = 1, 4 do
                        local code = set["kg" .. i] or ""
                        if code ~= "" then bloods[#bloods + 1] = moveLabel(code) end
                    end
                    item.Foot = #bloods > 0 and table.concat(bloods, " · ") or false
                    local loading = self_ and loader.loading
                    if loading and loading.view == view then
                        local done = math.max(0, loading.total - #left)
                        item.Note, item.Color = ("Loading %d / %d"):format(done, loading.total), "muted"
                        item.Progress = math.max(0.02, done / math.max(1, loading.total))
                        item.Mark = false
                    elseif self_ then
                        item.Button, item.Faded = #left > 0 and "Load" or false, loading and true or false
                    else
                        item.Button = not sameMoveset(set, mine, copyKeys) and "Copy" or false
                    end
                elseif why then
                    item.Empty = why:find("empty") and "empty" or "not shared"
                end
                local parts = { tostring(item.Hidden), tostring(item.Note), tostring(item.Button) }
                parts[#parts + 1] = tostring(item.Empty) .. tostring(item.HeadTip)
                parts[#parts + 1] = tostring(item.Foot) .. tostring(item.Progress) .. tostring(item.Faded)
                for _, line in ipairs(item.Lines or {}) do
                    parts[#parts + 1] = line == "-" and "-" or (line[1] .. line.Tip .. tostring(line.Dim))
                end
                local key = table.concat(parts, "\0")
                if drawnCards[view] ~= key then
                    drawnCards[view] = key
                    setCards:SetItem(view, item)
                end
            end
        end
        loader.draw = refreshMoveset
        refreshMoveset()
        cardLoop("Movesets", SavesCard, 1, refreshMoveset)
    end

    -- (the game changes slots too, e.g. a spin or the 4-hour shop rolling over: read them again now and then)
    task.spawn(function()
        while hub.Running do
            task.wait(3)
            if not hub.Running then break end
            pcall(refreshCurrent)
            pcall(refreshShopNow)
        end
    end)

    task.delay(4, function()
        if hub.Running then refreshLists(true) end
    end) -- if the menu loads late, read the lists once more
end

----- Mechanics (Player › Main) · Skill speed · Low HP reset · Graphics / FPS drop fixes (Visuals) · Outfit (Player › Appearance) -----
do
    local function disconnectList(list)
        for _, c in ipairs(list) do
            pcall(function()
                c:Disconnect()
            end)
        end
        table.clear(list)
    end
    local function watch(list, tag, signal, fn)
        list[#list + 1] = signal:Connect(function(...)
            if not hub.Running then return end
            local ok, err = pcall(fn, ...)
            if not ok then hubError(tag, err) end
        end)
        return list[#list]
    end
    local function combatRemote()
        local c = character()
        local combatFolder = c and c:FindFirstChild("combat")
        local remote = combatFolder and combatFolder:FindFirstChild("update")
        return remote and remote:IsA("RemoteEvent") and remote or nil
    end

    ----- Anti FreeFall / Anti Mode Fly / Anti Wall Walk -----
    -- The game runs these from PlayerGui.Passive; switching one on disables that script (and keeps it disabled when the
    -- game turns it back on). Switching it off puts the script back the way the game had it.
    local mech = {
        AntiFreeFall = false,
        AntiModeFly = false,
        AntiWallWalk = false,
        PerfectBlock = false,
        LowHP = false,
        LowHPAt = 10,
    }
    local passiveKeys = { Skydiving = "AntiFreeFall", Flight = "AntiModeFly", WallWalking = "AntiWallWalk" }
    local held = {}
    local function offValue(property)
        return property == "Disabled"
    end
    local function releasePassive(object, gone)
        local state = held[object]
        if not state then return end
        held[object] = nil
        state.link:Disconnect()
        state.gone:Disconnect()
        if not gone then
            pcall(function()
                if object[state.prop] == offValue(state.prop) then object[state.prop] = state.original end
            end)
        end
    end
    local function suppressPassive(object, key)
        if held[object] then return end
        local property
        for _, name in ipairs({ "Disabled", "Enabled", "Visible" }) do
            if pcall(function()
                return object[name]
            end) then
                property = name
                break
            end
        end
        if not property then return end
        local state = { prop = property, original = object[property], key = key }
        held[object] = state
        local function enforce()
            if held[object] ~= state or not mech[key] then return end
            local want = offValue(property)
            if object[property] ~= want then
                state.original = object[property]
                object[property] = want
            end
        end
        state.link = object:GetPropertyChangedSignal(property):Connect(function()
            pcall(enforce)
        end)
        state.gone = object.Destroying:Connect(function()
            releasePassive(object, true)
        end)
        pcall(enforce)
    end
    local function scanPassive()
        local passive = LocalPlayer.PlayerGui:FindFirstChild("Passive")
        if not passive then return end
        for name, key in pairs(passiveKeys) do
            local object = passive:FindFirstChild(name)
            if object and mech[key] then suppressPassive(object, key) end
        end
    end
    hubConnect(LocalPlayer.PlayerGui.DescendantAdded, function(object)
        local key = passiveKeys[object.Name]
        if key and mech[key] and object.Parent and object.Parent.Name == "Passive" then suppressPassive(object, key) end
    end)
    local function setPassive(key, on)
        mech[key] = on
        if on then
            scanPassive()
            return
        end
        for object, state in pairs(held) do
            if state.key == key then releasePassive(object) end
        end
    end
    hub.Cleanup[#hub.Cleanup + 1] = function()
        for object in pairs(held) do
            releasePassive(object)
        end
    end

    ----- Auto Perfect Block -----
    -- Reads the damage counter (combat.damagecounter, or the DAMAGETRACKER label in the menu); once a hit reaches
    -- 200,000 it presses block + M1 for 0.05 s. It blocks again only after the counter goes back down.
    local pb =
        { tracker = nil, property = nil, character = nil, link = nil, blocked = false, last = nil, pressed = nil }
    local function releaseBlock(remote, token)
        if not remote or (token and pb.pressed ~= token) then return end
        pb.pressed = nil
        pcall(function()
            remote:FireServer("mouse1", false)
        end)
        pcall(function()
            remote:FireServer("mouse2", false)
        end)
    end
    local function onDamage()
        if not (mech.PerfectBlock and pb.tracker) then return end
        local number
        if pb.property == "Value" then
            number = tonumber(pb.tracker.Value)
        else
            number = tonumber((tostring(pb.tracker.Text):gsub(",", ""):gsub("%s", "")))
        end
        if not number or number ~= number or number < 0 or number == math.huge then return end
        if number == 0 or (pb.last and number < pb.last) then pb.blocked = false end
        pb.last = number
        if number < 200000 or pb.blocked then return end
        local remote = combatRemote()
        if not remote then return end
        pb.blocked = true
        local token = {}
        pb.pressed = token
        remote:FireServer("mouse2", true)
        remote:FireServer("mouse1", true)
        task.delay(0.05, function()
            releaseBlock(remote, token)
        end)
    end
    local function clearBlockWatch()
        if pb.link then
            pb.link:Disconnect()
            pb.link = nil
        end
        pb.tracker, pb.character, pb.blocked, pb.last = nil, nil, false, nil
    end
    loop("Auto Perfect Block", 0.1, function()
        if not mech.PerfectBlock then
            if pb.tracker then clearBlockWatch() end
            return
        end
        local c = character()
        local combatFolder = c and c:FindFirstChild("combat")
        local counter = combatFolder and combatFolder:FindFirstChild("damagecounter")
        local object, property
        if counter and (counter:IsA("NumberValue") or counter:IsA("IntValue")) then
            object, property = counter, "Value"
        else
            object = mainGui()
            for _, name in ipairs({ "DAMAGETRACKER", "damageopponent", "bg", "name" }) do
                object = object and object:FindFirstChild(name)
            end
            property = "Text"
            if
                object
                and not object:IsA("TextLabel")
                and not object:IsA("TextBox")
                and not object:IsA("TextButton")
            then
                object = nil
            end
        end
        if object ~= pb.tracker or c ~= pb.character then
            clearBlockWatch()
            pb.tracker, pb.property, pb.character = object, property, c
            if object and c then
                pb.link = object:GetPropertyChangedSignal(property):Connect(function()
                    pcall(onDamage)
                end)
            end
        end
        if pb.tracker then onDamage() end
    end)
    hub.Cleanup[#hub.Cleanup + 1] = clearBlockWatch

    ----- Auto reset at low HP -----
    -- Uses the game's own health (fakehealth); resets once when it drops to the threshold, again only after it rose above.
    local lowHP = { character = nil, sent = false, ready = false }
    loop("Auto reset", 0.1, function()
        if not mech.LowHP then return end
        local c = character()
        if c ~= lowHP.character then
            lowHP.character, lowHP.sent, lowHP.ready = c, false, false
        end
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        local fake = c and c:FindFirstChild("fakehealth")
        if not (hum and hum.Health > 0 and fake and fake:IsA("ValueBase")) then return end
        local health, maximum = tonumber(fake.Value), hum.MaxHealth
        if
            not health
            or health ~= health
            or health < 0
            or maximum ~= maximum
            or maximum <= 0
            or maximum == math.huge
        then
            return
        end
        if health > 0 or c:FindFirstChild("stayonground") then lowHP.ready = true end -- a real 0, not a character still loading
        if not lowHP.ready then return end
        if health / maximum * 100 > mech.LowHPAt then
            lowHP.sent = false
        elseif not lowHP.sent then
            lowHP.sent = true
            hum.Health = 0
        end
    end)

    local mechCard = pages.PlayerTabs.Mechanics
    for _, item in ipairs({
        { "Anti freefall", "No skydiving state", "mc_freefall", "AntiFreeFall" },
        { "Anti mode fly", "No mode flight", "mc_modefly", "AntiModeFly" },
        { "Anti wall walk", "No wall walkin", "mc_wallwalk", "AntiWallWalk" },
    }) do
        mechCard:Toggle({
            Title = item[1],
            Desc = item[2],
            Flag = item[3],
            Default = false,
            Callback = function(v)
                setPassive(item[4], v)
            end,
        })
    end
    pages.DefenseBlock:Toggle({
        Title = "Auto perfect block",
        Desc = "Blocks big hits (200K+) by itself",
        Flag = "mc_perfectblock",
        Default = false,
        Callback = function(v)
            mech.PerfectBlock = v
        end,
    })
    pages.BlockSliders()

    local resetCard = pages.Defense:Card({ Title = "Auto reset", Icon = "heart", Side = "Right" })
    resetCard:Toggle({
        Title = "Auto reset at low HP",
        Desc = "Resets at da hp u pick",
        Flag = "mc_lowhp",
        Default = false,
        Callback = function(v)
            mech.LowHP = v
        end,
    })
    resetCard:Slider({
        Title = "Health threshold",
        Flag = "mc_lowhpat",
        Min = 1,
        Max = 99,
        Default = 10,
        Suffix = "%",
        DependsOn = { Flag = "mc_lowhp", Reason = "" },
        Callback = function(v)
            mech.LowHPAt = v
        end,
    })

    ----- Skill speed -----
    -- Changes the flight speed of these skills (their flyjutsu script's "speed" value) and puts the game's value back
    -- when the cast ends or the skill is switched off. Global overrides every flight-based skill.
    local skillCfg = {
        { id = "Global", title = "Global skill speed", speed = 200, desc = "Every flyin skill, beats da ones below" },
        { id = "Ray", title = "Ray Kerade 1st", speed = 140 },
        { id = "Wind", title = "Demon Warp", speed = 150 },
        { id = "Doku", title = "Doku 2nd", speed = 150 },
        { id = "Kamaki", title = "Kamaki Akuma 3rd", speed = 150 },
    }
    local skillOn = {}
    for _, s in ipairs(skillCfg) do
        skillOn[s.id] = false
    end
    local function startSkillSpeed()
        local P = LocalPlayer
        local links, characterLinks, folderLinks = {}, {}, {}
        local objects, changed, matched = {}, {}, {}
        local effectOwners = setmetatable({}, { __mode = "k" })
        local scriptEffects = setmetatable({}, { __mode = "k" })
        local castSeen = setmetatable({}, { __mode = "k" })
        local effectSeen = setmetatable({}, { __mode = "k" })
        local updateFrame = 0
        local casts, castRecords, modelRecords = {}, {}, {}
        local currentCharacter, currentRoot, currentFolder
        local tag = "Skill speed"
        local function availableEffect(effect)
            local owner = effect and effectOwners[effect]
            return effect and (not owner or owner.Parent == P.Character)
        end
        local function number(v)
            return v and (v:IsA("IntValue") or v:IsA("NumberValue"))
        end
        local function joint(j, a, b)
            return a
                and b
                and j
                and (j:IsA("JointInstance") or j:IsA("WeldConstraint"))
                and j.Part0 == a
                and j.Part1 == b
        end
        local function armLinked(h, model, side)
            local own, effect = h:FindFirstChild(side), model:FindFirstChild(side)
            return effect ~= nil and joint(effect:FindFirstChild("main"), own, effect)
        end
        local function cacheModel(model)
            if not model or modelRecords[model] then return end
            local record = { welds = {}, links = {} }
            modelRecords[model] = record
            local function refresh()
                table.clear(record.welds)
                for _, child in ipairs(model:GetChildren()) do
                    if child:IsA("Weld") then record.welds[#record.welds + 1] = child end
                end
            end
            watch(record.links, tag, model.ChildAdded, refresh)
            watch(record.links, tag, model.ChildRemoved, refresh)
            refresh()
        end
        local function dropModel(model)
            local record = model and modelRecords[model]
            if record then
                disconnectList(record.links)
                modelRecords[model] = nil
            end
        end
        local function removeCast(cast)
            local record = castRecords[cast]
            if not record then return end
            disconnectList(record.links)
            local index = table.find(casts, cast)
            if index then table.remove(casts, index) end
            castRecords[cast], castSeen[cast] = nil, nil
        end
        local function addCast(cast)
            if cast.Name ~= "flyjutsu" or not cast:IsA("LocalScript") or castRecords[cast] then return end
            local record = { links = {} }
            castRecords[cast] = record
            casts[#casts + 1] = cast
            castSeen[cast] = updateFrame
            local function refresh()
                record.speed = cast:FindFirstChild("speed")
                record.original = cast:FindFirstChild("origspeed")
            end
            watch(record.links, tag, cast.ChildAdded, refresh)
            watch(record.links, tag, cast.ChildRemoved, refresh)
            refresh()
        end
        local function bindCharacter(char)
            disconnectList(characterLinks)
            for index = #casts, 1, -1 do
                removeCast(casts[index])
            end
            if currentCharacter then
                dropModel(currentCharacter:FindFirstChild("arm2"))
                dropModel(currentCharacter:FindFirstChild("lion"))
            end
            currentCharacter = char
            currentRoot = char and char:FindFirstChild("HumanoidRootPart")
            if not char then return end
            local function added(object)
                if object.Name == "HumanoidRootPart" then currentRoot = object end
                if object.Name == "arm2" or object.Name == "lion" then cacheModel(object) end
                addCast(object)
            end
            watch(characterLinks, tag, char.ChildAdded, added)
            watch(characterLinks, tag, char.ChildRemoved, function(object)
                if object == currentRoot then currentRoot = nil end
                removeCast(object)
                dropModel(object)
            end)
            for _, object in ipairs(char:GetChildren()) do
                added(object)
            end
        end
        local function bindFolder(folder)
            disconnectList(folderLinks)
            table.clear(objects)
            currentFolder = folder
            if not folder then return end
            local function track(object)
                if
                    (object.Name == "humanboulder2" and object:IsA("Model"))
                    or (object.Name == "windmill" and object:IsA("BasePart"))
                then
                    objects[object] = true
                end
            end
            watch(folderLinks, tag, folder.ChildAdded, track)
            watch(folderLinks, tag, folder.ChildRemoved, function(object)
                objects[object] = nil
            end)
            for _, object in ipairs(folder:GetChildren()) do
                track(object)
            end
        end
        watch(links, tag, P.CharacterAdded, bindCharacter)
        watch(links, tag, P.CharacterRemoving, function(char)
            if currentCharacter == char then bindCharacter(nil) end
        end)
        watch(links, tag, workspace.ChildAdded, function(object)
            if object.Name == "projectileparent" then bindFolder(object) end
        end)
        watch(links, tag, workspace.ChildRemoved, function(object)
            if object == currentFolder then bindFolder(nil) end
        end)
        bindCharacter(P.Character)
        bindFolder(workspace:FindFirstChild("projectileparent"))

        local skills = {
            {
                id = "Ray",
                test = function(_, root, folder)
                    if not root or not folder then return false end
                    for v in pairs(objects) do
                        if v.Name == "humanboulder2" and v.Parent == folder and availableEffect(v) then
                            local m, w = v:FindFirstChild("main"), v:FindFirstChild("Weld")
                            if w and w:IsA("Weld") and joint(w, root, m) then return v end
                        end
                    end
                    return false
                end,
            },
            {
                id = "Wind",
                test = function(_, root, folder)
                    if not root or not folder then return false end
                    for v in pairs(objects) do
                        if v.Name == "windmill" and v.Parent == folder and availableEffect(v) then
                            local e, w = v:FindFirstChild("effect"), v:FindFirstChild("windmill")
                            if
                                e
                                and e:IsA("StringValue")
                                and e.Value == "demonwindmill"
                                and w
                                and w:IsA("Weld")
                                and joint(w, root, v)
                            then
                                return v
                            end
                        end
                    end
                    return false
                end,
            },
            {
                id = "Doku",
                test = function(h)
                    local m = h:FindFirstChild("lion")
                    return availableEffect(m)
                        and m:IsA("Model")
                        and armLinked(h, m, "Left Arm")
                        and armLinked(h, m, "Right Arm")
                        and m
                end,
            },
            {
                id = "Kamaki",
                test = function(h)
                    local m = h:FindFirstChild("arm2")
                    if not availableEffect(m) or not m:IsA("Model") then return false end
                    local l, r = m:FindFirstChild("Left Arm"), m:FindFirstChild("Right Arm")
                    local a, b = h:FindFirstChild("Left Arm"), h:FindFirstChild("Right Arm")
                    if not l or not r or not a or not b then return false end
                    local left, right = false, false
                    for _, w in ipairs(modelRecords[m] and modelRecords[m].welds or {}) do
                        if w.Name == "Weld" and w:IsA("Weld") then
                            if joint(w, l, a) then left = true end
                            if joint(w, r, b) then right = true end
                        end
                    end
                    return left and right and m
                end,
            },
            { id = "Global" },
        }
        local function sync()
            for _, skill in ipairs(skills) do
                skill.enabled = skillOn[skill.id] == true
                for _, s in ipairs(skillCfg) do
                    if s.id == skill.id then skill.speed = s.speed end
                end
            end
        end
        local function restore(value, state)
            if value.Parent and value.Value == state.applied then value.Value = state.original end
            changed[value] = nil
        end
        local function update()
            updateFrame = updateFrame + 1
            if #casts == 0 and not next(changed) then return end
            local h, root, folder = currentCharacter, currentRoot, currentFolder
            for effect, owner in pairs(effectOwners) do
                if not effect.Parent and owner.Parent ~= h then
                    if scriptEffects[owner] == effect then scriptEffects[owner] = nil end
                    effectOwners[effect] = nil
                end
            end
            local function freeCast(effect)
                for index = #casts, 1, -1 do
                    local cast = casts[index]
                    if
                        cast.Name == "flyjutsu"
                        and cast:IsA("LocalScript")
                        and number(castRecords[cast] and castRecords[cast].speed)
                        and not scriptEffects[cast]
                        and castSeen[cast] >= (effectSeen[effect] or updateFrame) - 1
                    then
                        return cast
                    end
                end
            end
            local selected, selectedEffect
            if h and skills[5].enabled then
                selected = 5
            elseif h then
                for i = 1, 4 do
                    local skill = skills[i]
                    local effect = skill.enabled and skill.test(h, root, folder)
                    if effect then
                        if not effectSeen[effect] then effectSeen[effect] = updateFrame end
                        if not effectOwners[effect] then
                            if freeCast(effect) then
                                selected, selectedEffect = i, effect
                                break
                            end
                        elseif not selected then
                            selected, selectedEffect = i, effect
                        end
                    end
                end
            end
            table.clear(matched)
            local skill = selected and skills[selected]
            if skill and skill.enabled then
                local owner = selectedEffect and effectOwners[selectedEffect]
                if selectedEffect and not owner then -- one cast per effect: a lingering effect never claims the next flyjutsu
                    owner = freeCast(selectedEffect)
                    if owner then
                        effectOwners[selectedEffect] = owner
                        scriptEffects[owner] = selectedEffect
                    end
                end
                for _, cast in ipairs(casts) do
                    if cast.Name == "flyjutsu" and cast:IsA("LocalScript") and (selected == 5 or cast == owner) then
                        local record = castRecords[cast]
                        local speed = record and record.speed
                        if number(speed) then
                            matched[speed] = true
                            local state = changed[speed]
                            if not state then
                                state = { original = number(record.original) and record.original.Value or speed.Value }
                                changed[speed] = state
                            end
                            state.applied, state.cast = skill.speed, cast
                            if selected ~= 5 then state.boundSkill = selected end
                            if speed.Value ~= skill.speed then speed.Value = skill.speed end
                        end
                    end
                end
            end
            for speed, state in pairs(changed) do
                if not matched[speed] then
                    local bound = state.boundSkill and skills[state.boundSkill]
                    if speed.Parent and state.cast and state.cast.Parent == h and bound and bound.enabled then
                        state.applied = bound.speed -- a confirmed cast stays sped up through brief effect gaps
                        if speed.Value ~= bound.speed then speed.Value = bound.speed end
                    else
                        restore(speed, state)
                    end
                end
            end
        end
        sync()
        watch(links, tag, RunService.Heartbeat, update)
        update()
        return {
            sync = function()
                sync()
                update()
            end,
            stop = function()
                disconnectList(links)
                disconnectList(characterLinks)
                disconnectList(folderLinks)
                for _, record in pairs(castRecords) do
                    disconnectList(record.links)
                end
                for _, record in pairs(modelRecords) do
                    disconnectList(record.links)
                end
                for speed, state in pairs(changed) do
                    pcall(restore, speed, state)
                end
            end,
        }
    end
    local skillModule
    local function reconcileSkills()
        local any = false
        for _, on in pairs(skillOn) do
            if on then any = true end
        end
        if any and not skillModule then
            local ok, module = pcall(startSkillSpeed)
            if ok then
                skillModule = module
            else
                hubError("Skill speed", module)
            end
        elseif not any and skillModule then
            skillModule.stop()
            skillModule = nil
        elseif skillModule then
            skillModule.sync()
        end
    end
    hub.Cleanup[#hub.Cleanup + 1] = function()
        if skillModule then
            skillModule.stop()
            skillModule = nil
        end
    end
    local skillCard = pages.PlayerTabs["Skill speed"]
    for _, s in ipairs(skillCfg) do
        skillCard:Toggle({
            Title = s.title,
            Desc = s.desc,
            Flag = "sk_" .. s.id:lower(),
            Default = false,
            Callback = function(on)
                skillOn[s.id] = on
                reconcileSkills()
            end,
            Slider = {
                Flag = "sk_" .. s.id:lower() .. "_speed",
                Min = 0,
                Max = 1000,
                Step = 5,
                Default = s.speed,
                Callback = function(v)
                    s.speed = v
                    if skillModule then skillModule.sync() end
                end,
            },
        })
    end

    ----- Graphics -----
    -- Each setting changes properties on matching objects and remembers the game's values; switching it off puts
    -- them back. New objects are handled as they appear.
    local Lighting = game:GetService("Lighting")
    local gfx = { on = {}, saved = {}, links = {}, scanning = 0 }
    local gfxKeys = {
        "disablePostEffects",
        "disableShadows",
        "lowMaterials",
        "hideDamageNumbers",
        "hideDecalsTextures",
        "simpleWater",
        "lowMeshDetail",
    }
    local function damageTarget(object)
        local name = object.Name:lower()
        if not (name:find("damage", 1, true) or name:find("dmg", 1, true) or name:find("hitnumber", 1, true)) then
            return
        end
        if object.Name:upper() == "DAMAGETRACKER" or object:FindFirstAncestor("DAMAGETRACKER") then return end -- Auto Perfect Block reads it
        if object:IsA("BillboardGui") or object:IsA("SurfaceGui") or object:IsA("ScreenGui") then return "Enabled" end
        if object:IsA("GuiObject") then return "Visible" end
    end
    local function wanted(object)
        local on, desired = gfx.on, nil
        local function want(property, value)
            desired = desired or {}
            desired[property] = value
        end
        if object == Lighting and on.disableShadows then want("GlobalShadows", false) end
        if on.disablePostEffects and object:IsA("PostEffect") then want("Enabled", false) end
        if object:IsA("BasePart") then
            if on.disableShadows then want("CastShadow", false) end
            if on.lowMaterials then
                want("Material", Enum.Material.Plastic)
                want("Reflectance", 0)
            end
            if on.lowMeshDetail and object:IsA("MeshPart") then
                want("RenderFidelity", Enum.RenderFidelity.Performance)
            end
        end
        if on.hideDecalsTextures and (object:IsA("Decal") or object:IsA("Texture")) then want("Transparency", 1) end
        if on.simpleWater and object:IsA("Terrain") then
            want("WaterWaveSize", 0)
            want("WaterWaveSpeed", 0)
            want("WaterReflectance", 0)
        end
        if on.hideDamageNumbers then
            local property = damageTarget(object)
            if property then want(property, false) end
        end
        return desired
    end
    local function restoreProperty(object, property)
        local saved = gfx.saved[object]
        if not saved or saved[property] == nil then return end
        local original = saved[property]
        saved[property] = nil
        if not next(saved) then gfx.saved[object] = nil end
        pcall(function()
            object[property] = original
        end)
    end
    local function gfxApply(object)
        local desired = wanted(object)
        local saved = gfx.saved[object]
        if saved then
            for property in pairs(saved) do
                if not desired or desired[property] == nil then restoreProperty(object, property) end
            end
        end
        if not desired then return end
        for property, value in pairs(desired) do
            local ok, current = pcall(function()
                return object[property]
            end)
            if ok and current ~= value then
                local s = gfx.saved[object] or {}
                if s[property] == nil then s[property] = current end
                gfx.saved[object] = s
                if not pcall(function()
                    object[property] = value
                end) then
                    restoreProperty(object, property)
                end
            end
        end
    end
    -- an object that left the game gets its own values back and is let go of (kept, every effect of a long session would
    -- stay in memory); one that only moved keeps its entry, one that comes back is handled as new
    function gfx.forget(object)
        if not gfx.saved[object] then return end
        task.defer(function()
            local saved = gfx.saved[object]
            if not saved or object:IsDescendantOf(game) then return end
            for property in pairs(saved) do
                restoreProperty(object, property)
            end
        end)
    end
    local function gfxAny()
        for _, key in ipairs(gfxKeys) do
            if gfx.on[key] then return true end
        end
        return false
    end
    local function gfxRoots()
        local roots = { workspace, Lighting, LocalPlayer.PlayerGui }
        return roots
    end
    local function gfxRefresh()
        gfx.scanning += 1
        local token = gfx.scanning
        disconnectList(gfx.links)
        if not gfxAny() then
            for object, saved in pairs(gfx.saved) do
                for property in pairs(saved) do
                    restoreProperty(object, property)
                end
            end
            return
        end
        for _, root in ipairs(gfxRoots()) do
            watch(gfx.links, "Graphics", root.DescendantAdded, gfxApply)
            watch(gfx.links, "Graphics", root.DescendantRemoving, gfx.forget)
        end
        task.spawn(function() -- in slices, so a big map does not freeze a frame
            pcall(gfxApply, Lighting)
            for object in pairs(gfx.saved) do -- settings switched off: put those values back first
                if token ~= gfx.scanning then return end
                pcall(gfxApply, object)
            end
            for _, root in ipairs(gfxRoots()) do
                for index, object in ipairs(root:GetDescendants()) do
                    if token ~= gfx.scanning or not hub.Running then return end
                    pcall(gfxApply, object)
                    if index % 400 == 0 then task.wait() end
                end
            end
        end)
    end
    hub.Cleanup[#hub.Cleanup + 1] = function()
        table.clear(gfx.on)
        gfx.scanning += 1
        disconnectList(gfx.links)
        for object, saved in pairs(gfx.saved) do
            for property in pairs(saved) do
                restoreProperty(object, property)
            end
        end
    end

    ----- FPS drop fixes -----
    -- Nothing is destroyed: objects are lifted out of the game (and put back) or have Enabled switched off (and back).
    local fixes = {}
    -- (transient: what it hides goes away by itself, so the list holds it weakly and lets the game's own removal free
    -- it; a long session of clone spam would otherwise keep every clone in memory)
    local transientFixes = { satoriFix = true, hideEffects = true }
    local fixOptions = { keepNear = false }
    local susanooRate = 100
    local function fixState(name)
        local state = fixes[name]
        if not state then
            local weak = transientFixes[name] and { __mode = "k" } or nil
            state = { links = {}, hidden = setmetatable({}, weak), props = setmetatable({}, weak) }
            fixes[name] = state
        end
        return state
    end
    local function hideObject(state, object)
        if state.hidden[object] or not object.Parent then return end
        state.hidden[object] = object.Parent
        object.Parent = nil
    end
    local function disableEnabled(state, object)
        if state.props[object] then return end
        local ok, current = pcall(function()
            return object.Enabled
        end)
        if not ok then return end
        local entry = { value = current }
        state.props[object] = entry
        pcall(function()
            object.Enabled = false
        end)
        entry.link = object:GetPropertyChangedSignal("Enabled"):Connect(function()
            if object.Enabled ~= false then
                entry.value = object.Enabled
                pcall(function()
                    object.Enabled = false
                end)
            end
        end)
    end
    local function stopFix(name)
        local state = fixes[name]
        if not state then return end
        fixes[name] = nil
        disconnectList(state.links)
        if state.restore then pcall(state.restore) end
        for object, entry in pairs(state.props) do
            if entry.link then entry.link:Disconnect() end
            pcall(function()
                object[entry.property or "Enabled"] = entry.value
            end)
        end
        for object, home in pairs(state.hidden) do
            if object.Parent == nil and (home == game or home:IsDescendantOf(game)) then
                pcall(function()
                    object.Parent = home
                end)
            end
        end
    end
    local function sliced(list, fn, alive)
        task.spawn(function()
            for index, object in ipairs(list) do
                if not alive() then return end
                pcall(fn, object)
                if index % 300 == 0 then task.wait() end
            end
        end)
    end
    -- A loaded ModuleScript's table: found in the client's memory (the game's own copy, by the script its function runs
    -- in), else by require
    local function moduleTable(module, key, extra)
        if getgc then
            local found
            pcall(function()
                for _, t in ipairs(getgc(true)) do
                    if
                        type(t) == "table"
                        and type(rawget(t, key)) == "function"
                        and (not extra or rawget(t, extra))
                    then
                        local ok, env = pcall(getfenv, rawget(t, key))
                        if ok and type(env) == "table" and rawget(env, "script") == module then
                            found = t
                            break
                        end
                    end
                end
            end)
            if found then return found end
        end
        local ok, t = pcall(require, module)
        return ok and type(t) == "table" and t or nil
    end
    -- Lightning mode (PlayerScripts.EFFECTS.lightningmode): while a character is in it, every 0.2 s its make() draws a
    -- 20-part LightningBolt (ReplicatedStorage.LightningBolt, parts in workspace.ClientEffects, moved every frame)
    -- between two random points by the root, with two SpotLights: about 100 neon parts and 10 lights a second for
    -- each player in the mode. The fix swaps make() for the same look at a third of the rate: a bolt every 0.6 s, 8
    -- parts, no lights. Modes already running when it is turned on keep the game's loop until they end.
    local function lightningMake(module, bolts)
        local purple, cyan = Color3.fromRGB(106, 0, 255), Color3.fromRGB(85, 255, 255)
        return function(character, mode)
            task.spawn(function()
                local root = character:WaitForChild("HumanoidRootPart", 10)
                local function active()
                    return root and character:IsDescendantOf(workspace) and mode.Value == "lightningmode"
                end
                while active() do
                    task.wait(0.6)
                    if not active() then break end
                    local ends = {}
                    for i = 1, 2 do
                        ends[i] = Instance.new("Attachment")
                        ends[i].Position = Vector3.new(math.random(-3, 3), math.random(-3, 3), math.random(-3, 3))
                        ends[i].Parent = root
                    end
                    pcall(function()
                        local bolt = bolts.new(ends[1], ends[2], 8)
                        local beam = module:FindFirstChild("Beam")
                        if beam then
                            bolt.CurveSize0, bolt.CurveSize1 = beam.CurveSize0, beam.CurveSize1
                        end
                        bolt.PulseSpeed, bolt.PulseLength = 12, 0.5
                        bolt.Thickness, bolt.FadeLength = 0.2, 0.25
                        local form = mode:FindFirstChild("form")
                        bolt.Color = (form and form.Value == 2) and purple or cyan
                    end)
                    task.delay(0.5, function()
                        ends[1]:Destroy()
                        ends[2]:Destroy()
                    end)
                end
            end)
        end
    end
    -- Thor and Thor Shiver (PlayerScripts.EFFECTS.thormodelightning / thormodelightning2): while a character's
    -- combat.KG.currentkg is "thor" / "thorshiver", every 0.3 s a 7-piece neon bolt (the module's Cylinder) is drawn
    -- from by the root and shrunk away over 10 frames. The fix: the same bolt every 0.6 s with 3 pieces
    local function thorMake(module, kg, color)
        return function(character)
            task.spawn(function()
                local root = character:WaitForChild("HumanoidRootPart", 10)
                local folder = workspace:FindFirstChild("ClientEffects")
                local template = module:FindFirstChild("Cylinder")
                local function active()
                    local combat = character:FindFirstChild("combat")
                    local kgFolder = combat and combat:FindFirstChild("KG")
                    local current = kgFolder and kgFolder:FindFirstChild("currentkg")
                    return root and folder and template and character.Parent and current and current.Value == kg
                end
                while active() do
                    task.wait(0.6)
                    if not active() then break end
                    local start = root.CFrame * CFrame.new(math.random(-2, 2), math.random(-2, 2), math.random(-2, 2))
                    local toward = start
                        * CFrame.Angles(math.random(-3, 3), math.random(1, 8) * math.pi / 4, 0)
                        * CFrame.new(0, 0, -120)
                    local aim = CFrame.new(start.Position, toward.Position)
                    task.spawn(function()
                        local pieces, last, width = {}, nil, 0.1
                        for step = 1, 4 do
                            width += 0.1
                            local point = step == 1 and aim
                                or aim * CFrame.new(math.random(-1, 1), math.random(-1, 1), -step)
                            if last then
                                local length = (last.Position - point.Position).Magnitude
                                local piece = template:Clone()
                                piece.Color, piece.Transparency = color, 0
                                piece.Anchored, piece.CanCollide = true, false
                                piece.Size = Vector3.new(width, length, width)
                                piece.CFrame = CFrame.new(last.Position, point.Position)
                                    * CFrame.new(0, 0, -length / 2)
                                    * CFrame.Angles(math.pi / 2, 0, 0)
                                piece.Parent = folder
                                pieces[#pieces + 1] = piece
                            end
                            last = point
                            task.wait()
                        end
                        for _ = 1, 10 do
                            task.wait()
                            for _, piece in ipairs(pieces) do
                                piece.Size += Vector3.new(-0.05, 0, -0.05)
                            end
                        end
                        for _, piece in ipairs(pieces) do
                            piece:Destroy()
                        end
                    end)
                end
            end)
        end
    end
    local fixStarters = {
        -- Lightning bolt fix: Shock Cloak (lightningmode), Thor and Thor Shiver get the lighter make(), and every
        -- lightning jutsu (chidori stream, lightning streams, renshiki...) draws its bolts with
        -- ReplicatedStorage.LightningBolt, which moves each bolt's parts UpdateRate (30) times a second: at 15 they
        -- cost half, the bolts move a little choppier
        lightningFix = function(state)
            local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
            local effects = scripts and scripts:FindFirstChild("EFFECTS")
            local boltModule = ReplicatedStorage:FindFirstChild("LightningBolt")
            local bolts = boltModule and moduleTable(boltModule, "new", "UpdateRate")
            local swaps = {
                lightningmode = bolts and function(module)
                    return lightningMake(module, bolts)
                end,
                thormodelightning = function(module)
                    return thorMake(module, "thor", Color3.fromRGB(94, 218, 255))
                end,
                thormodelightning2 = function(module)
                    return thorMake(module, "thorshiver", Color3.fromRGB(107, 87, 255))
                end,
            }
            local swapped = {}
            for name, build in pairs(swaps) do
                local module = effects and effects:FindFirstChild(name)
                local t = module and moduleTable(module, "make")
                if t then
                    swapped[t] = rawget(t, "make")
                    t.make = build(module)
                end
            end
            local rate = bolts and rawget(bolts, "UpdateRate")
            if bolts then bolts.UpdateRate = math.min(rate or 30, 15) end
            if next(swapped) == nil and not bolts then
                notify("Lightning bolt fix", "Couldn't find da lightning scripts", "triangle-alert", "warning")
                return
            end
            state.restore = function()
                for t, original in pairs(swapped) do
                    t.make = original
                end
                if bolts then bolts.UpdateRate = rate end
            end
        end,
        susanooFix = function(state, alive)
            local function check(model)
                if model.Parent and model:FindFirstChild("fullsusanoo") then
                    local humanoid = model:FindFirstChildOfClass("Humanoid")
                    if humanoid then hideObject(state, humanoid) end
                end
            end
            local function bind(folder)
                watch(state.links, "Susanoo fix", folder.DescendantAdded, function(object)
                    local model = object
                    while model.Parent and model.Parent ~= folder do
                        model = model.Parent
                    end
                    if model.Parent == folder then check(model) end
                end)
                sliced(folder:GetChildren(), check, alive)
            end
            local folder = workspace:FindFirstChild("npc")
            if folder then bind(folder) end
            watch(state.links, "Susanoo fix", workspace.ChildAdded, function(object)
                if object.Name == "npc" then bind(object) end
            end)
            -- players' full susanoos (fullsusanoo / fullsusanoox models: Raion, Satori, Sengoku, Kenichi, gaiden...)
            -- carry two emitters at 999 particles a second (fhead, ftorso): capped at susanooRate, put back when off
            local capped = setmetatable({}, { __mode = "k" })
            local function inSusanoo(object)
                local node = object.Parent
                for _ = 1, 8 do
                    if not node or node == workspace then return false end
                    if node.Name:sub(1, 11) == "fullsusanoo" then return true end
                    node = node.Parent
                end
                return false
            end
            local function cap(object)
                if object:IsA("ParticleEmitter") and object.Rate > susanooRate and inSusanoo(object) then
                    capped[object] = object.Rate
                    object.Rate = susanooRate
                end
            end
            watch(state.links, "Susanoo fix", workspace.DescendantAdded, function(object)
                pcall(cap, object)
            end)
            sliced(workspace:GetDescendants(), cap, alive)
            state.restore = function()
                for object, rate in pairs(capped) do
                    pcall(function()
                        object.Rate = rate
                    end)
                end
            end
        end,
        -- Outfit rebuild fix: the game rebuilds a character's whole outfit (ReplicatedStorage.custocharacter's make)
        -- on every mode, form or bloodline change, then walks the character 11 more times; one transformation sends
        -- several in a row. For other players' characters the calls are merged (the last one runs 0.5 s later) and a
        -- character over 150 studs away waits till it comes closer. Ur own character and clones are rebuilt as usual.
        outfitFix = function(state, alive)
            local module = ReplicatedStorage:FindFirstChild("custocharacter")
            local target = module and moduleTable(module, "make")
            if not target then
                notify("Outfit rebuild fix", "Couldn't find da outfit script", "triangle-alert", "warning")
                return
            end
            local original = rawget(target, "make")
            local pending = {}
            local function run(char)
                local args = pending[char]
                pending[char] = nil
                if args and char.Parent then pcall(original, table.unpack(args, 1, args.n)) end
            end
            local function near(char)
                local root = char:FindFirstChild("HumanoidRootPart")
                local camera = workspace.CurrentCamera
                return not (root and camera) or (root.Position - camera.CFrame.Position).Magnitude <= 150
            end
            local function due(char)
                if not pending[char] then return end
                if not char.Parent then
                    pending[char] = nil
                elseif not alive() or near(char) then
                    run(char)
                else
                    task.delay(1, due, char)
                end
            end
            local wrapper
            wrapper = function(owner, char, ...)
                if
                    not alive()
                    or owner == LocalPlayer
                    or typeof(char) ~= "Instance"
                    or char == LocalPlayer.Character
                    or not Players:GetPlayerFromCharacter(char)
                then
                    return original(owner, char, ...)
                end
                local first = pending[char] == nil
                pending[char] = table.pack(owner, char, ...)
                if first then task.delay(0.5, due, char) end
            end
            target.make = wrapper
            state.restore = function()
                if rawget(target, "make") == wrapper then target.make = original end
                for char in pairs(pending) do
                    task.spawn(run, char)
                end
            end
        end,
        satoriFix = function(state, alive)
            local function check(object)
                if
                    object.Parent
                    and object:IsA("Model")
                    and (object.Name == "enemyclone" or object.Name == "PClone")
                then
                    hideObject(state, object)
                end
            end
            watch(state.links, "Clone fix", workspace.DescendantAdded, check)
            sliced(workspace:GetDescendants(), check, alive)
        end,
        -- Hide effect parts: every client effect goes to workspace.ClientEffects. Parts there are hidden through
        -- LocalTransparencyModifier (the game's tweens of Transparency keep working, nothing is moved), particle
        -- emitters through a clear Transparency (Emit bursts too), lights, beams and trails switched off. "Keep
        -- effects near me" leaves what starts within 25 studs of u. Turned off, what is still there comes back.
        hideEffects = function(state, alive)
            local nearMe = fixOptions.keepNear
            local function positionOf(object)
                local node = object
                while node and node ~= workspace do
                    if node:IsA("BasePart") then return node.Position end
                    if node:IsA("Attachment") then return node.WorldPosition end
                    if node:IsA("Model") then
                        local ok, pivot = pcall(node.GetPivot, node)
                        if ok then return pivot.Position end
                    end
                    node = node.Parent
                end
            end
            local function check(object)
                if nearMe then
                    local root = rootPart()
                    local at = positionOf(object)
                    if root and at and (at - root.Position).Magnitude <= 25 then return end
                end
                if object:IsA("BasePart") then
                    state.props[object] =
                        { property = "LocalTransparencyModifier", value = object.LocalTransparencyModifier }
                    object.LocalTransparencyModifier = 1
                elseif object:IsA("ParticleEmitter") then
                    state.props[object] = { property = "Transparency", value = object.Transparency }
                    object.Transparency = NumberSequence.new(1)
                elseif object:IsA("Light") or object:IsA("Beam") or object:IsA("Trail") then
                    state.props[object] = { property = "Enabled", value = object.Enabled }
                    object.Enabled = false
                end
            end
            local function bind(folder)
                watch(state.links, "Hide effect parts", folder.DescendantAdded, function(object)
                    pcall(check, object)
                end)
                sliced(folder:GetDescendants(), check, alive)
            end
            local folder = workspace:FindFirstChild("ClientEffects")
            if folder then bind(folder) end
            watch(state.links, "Hide effect parts", workspace.ChildAdded, function(object)
                if object.Name == "ClientEffects" then bind(object) end
            end)
        end,
        disableClouds = function(state)
            local terrain = workspace.Terrain
            local function drop(object)
                if object.Name == "Clouds" and object.Parent == terrain then
                    disableEnabled(state, object)
                elseif object.Name == "sky" and object.Parent == workspace then
                    hideObject(state, object)
                end
            end
            local clouds, sky = terrain:FindFirstChild("Clouds"), workspace:FindFirstChild("sky")
            if clouds then drop(clouds) end
            if sky then drop(sky) end
            watch(state.links, "Disable clouds", terrain.ChildAdded, function(object)
                task.defer(function()
                    if fixes.disableClouds == state then drop(object) end
                end)
            end)
            watch(state.links, "Disable clouds", workspace.ChildAdded, function(object)
                task.defer(function()
                    if fixes.disableClouds == state then drop(object) end
                end)
            end)
        end,
        -- Disable rain: while it rains, the game drops 10+ parts every 0.3 s around u (more the further the camera
        -- is) into workspace.projectileparent.rain and moves each one down every frame; they go as they come in
        disableRain = function(state)
            local function bind(folder)
                watch(state.links, "Disable rain", folder.ChildAdded, function(drop)
                    task.defer(function()
                        if drop.Parent == folder then drop:Destroy() end
                    end)
                end)
                folder:ClearAllChildren()
            end
            local function bindParent(parent)
                local folder = parent:FindFirstChild("rain")
                if folder then bind(folder) end
                watch(state.links, "Disable rain", parent.ChildAdded, function(object)
                    if object.Name == "rain" then bind(object) end
                end)
            end
            local parent = workspace:FindFirstChild("projectileparent")
            if parent then bindParent(parent) end
            watch(state.links, "Disable rain", workspace.ChildAdded, function(object)
                if object.Name == "projectileparent" then bindParent(object) end
            end)
        end,
        -- No camera shake: the game's CameraShaker module works out each frame's shake in Update(); it still runs
        -- (so the shakes end as they should) but hands back no movement
        noCameraShake = function(state)
            local module = ReplicatedStorage:FindFirstChild("CameraShaker")
            local shaker = module and moduleTable(module, "Update", "ShakeOnce")
            if not shaker then
                notify("No camera shake", "Couldn't find da camera shaker", "triangle-alert", "warning")
                return
            end
            local original = rawget(shaker, "Update")
            local still = CFrame.new()
            local wrapper = function(self, ...)
                pcall(original, self, ...)
                return still
            end
            shaker.Update = wrapper
            state.restore = function()
                if rawget(shaker, "Update") == wrapper then shaker.Update = original end
            end
        end,
        -- Disable fog: the game tweens Lighting's Atmosphere to each area's fog (Lighting.Atmosphere.<area>); its
        -- density and haze are held at 0 and put back when off
        disableFog = function(state)
            local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
            if not atmosphere then return end
            local saved = { Density = atmosphere.Density, Haze = atmosphere.Haze }
            for property in pairs(saved) do
                local function clear()
                    if atmosphere[property] ~= 0 then atmosphere[property] = 0 end
                end
                watch(state.links, "Disable fog", atmosphere:GetPropertyChangedSignal(property), clear)
                clear()
            end
            state.restore = function()
                for property, value in pairs(saved) do
                    atmosphere[property] = value
                end
            end
        end,
        disableParticles = function(state, alive)
            local function check(object)
                if not object:IsA("ParticleEmitter") then return end
                if
                    object.Name == "dust3"
                    or (object.Name == "fire" and object.Parent and object.Parent.Name == "BLACKFLAMES")
                then
                    disableEnabled(state, object)
                    pcall(function()
                        object:Clear()
                    end)
                end
            end
            local function bind(folder)
                watch(state.links, "Disable particles", folder.DescendantAdded, check)
                sliced(folder:GetDescendants(), check, alive)
            end
            local folder = workspace:FindFirstChild("projectileparent")
            if folder then bind(folder) end
            watch(state.links, "Disable particles", workspace.ChildAdded, function(object)
                if object.Name == "projectileparent" then bind(object) end
            end)
        end,
    }
    local function setFix(name, on)
        stopFix(name)
        if not on then return end
        local state = fixState(name)
        local ok, err = pcall(fixStarters[name], state, function()
            return hub.Running and fixes[name] == state
        end)
        if not ok then
            hubError(name, err)
            stopFix(name)
        end
    end
    hub.Cleanup[#hub.Cleanup + 1] = function()
        for name in pairs(fixes) do
            stopFix(name)
        end
    end

    local GraphicsPage = Tabs.Visuals:Page("World")
    local gfxCard = GraphicsPage:Card({ Title = "Graphics", Icon = "sun-moon" })
    for _, item in ipairs({
        { "disablePostEffects", "Disable post effects", "Blur, bloom nd sun rays" },
        { "disableShadows", "Disable shadows", "Lighting nd part shadows" },
        { "lowMaterials", "Low materials", "Simpler surfaces" },
        { "hideDamageNumbers", "Hide damage numbers", "No floating dmg numbers" },
        { "hideDecalsTextures", "Hide decals / textures", "Plain surfaces" },
        { "simpleWater", "Simple water", "No waves or reflections" },
        { "lowMeshDetail", "Low mesh detail", "Cheaper meshes" },
    }) do
        gfxCard:Toggle({
            Title = item[2],
            Desc = item[3],
            Flag = "gx_" .. item[1]:lower(),
            Default = false,
            Callback = function(on)
                gfx.on[item[1]] = on or nil
                gfxRefresh()
            end,
        })
    end
    local fixCard = GraphicsPage:Card({ Title = "FPS drop fixes", Icon = "fan", Side = "Right" })
    -- (each fix's own option sits right under it, shown while the fix is on)
    local fixExtras = {
        hideEffects = {
            Title = "Keep effects near me",
            Desc = "Shows what starts within 25 studs",
            Flag = "fx_hidenear",
            Callback = function(on)
                fixOptions.keepNear = on
                if fixes.hideEffects then setFix("hideEffects", true) end
            end,
        },
    }
    -- Fixes: what other characters bring (susanoos, bolts, clones, outfits); Effects: jutsu effects nd the map
    local fixTabs = fixCard:Tabs({ "Fixes", "Effects" })
    for _, item in ipairs({
        { "Fixes", "susanooFix", "Susanoo FPS fix", "Full susanoos: npcs nd players" },
        { "Fixes", "lightningFix", "Lightning bolt fix", "Shock Cloak, thor nd lightning jutsus" },
        { "Fixes", "satoriFix", "Clone FPS fix", "Character clones: satori, genjutsus, clone jutsus" },
        {
            "Fixes",
            "outfitFix",
            "Outfit rebuild fix",
            "Others' mode changes: outfit rebuilt once, far ppl later",
        },
        { "Effects", "hideEffects", "Hide effect parts", "Jutsu nd combo effects, others' too" },
        { "Effects", "disableClouds", "Disable clouds", "Clouds nd sky" },
        { "Effects", "disableParticles", "Disable particles", "Dust nd black flames" },
        { "Effects", "disableRain", "Disable rain", "No rain drops" },
        { "Effects", "disableFog", "Disable fog", "Clear view in foggy areas" },
        { "Effects", "noCameraShake", "No camera shake", "Skills nd events don't shake da screen" },
    }) do
        local tab = fixTabs[table.remove(item, 1)]
        local flag = "fx_" .. item[1]:lower()
        tab:Toggle({
            Title = item[2],
            Desc = item[3],
            Flag = flag,
            Default = false,
            Callback = function(on)
                setFix(item[1], on)
            end,
        })
        local extra = fixExtras[item[1]]
        if extra then
            extra.Default = false
            extra.DependsOn = { Flag = flag, Mode = "Hide", Reason = "" }
            tab:Toggle(extra)
        end
    end
    pages.buildCamera(playerPage) -- Camera (FOV, FPS cap, 3D render) on Player › Main, under the Player card

    ----- Outfit -----
    -- Cloak and accessory slots through the same remote as the colours: startevent:FireServer(slot, "<prefix><number>").
    -- The slot values are read from statz.character (acc1 = cloak, acc2-acc4 = accessories); 0 = nothing worn.
    local outfitSlots = {
        { key = "cloak", title = "Cloak", slot = "acc1", prefix = "cloak", max = 362 },
        { key = "acc1", title = "Accessory #1", slot = "acc2", prefix = "access", max = 183 },
        { key = "acc2", title = "Accessory #2", slot = "acc3", prefix = "access", max = 183 },
        { key = "acc3", title = "Accessory #3", slot = "acc4", prefix = "access", max = 183 },
    }
    local function outfitNumber(prefix, raw)
        raw = tostring(raw or "")
        if raw == "" then return 0 end
        local n = tonumber(raw:match("^" .. prefix .. "(%d+)$")) or tonumber(raw:match("^(%d+)$"))
        if not n then return nil end
        n = math.max(0, math.floor(n))
        if prefix == "access" and n <= 1 then return 0 end -- the game's empty accessory is access1
        return n
    end
    local function currentOutfit(item)
        local st = statz()
        local folder = st and st:FindFirstChild("character")
        local value = folder and folder:FindFirstChild(item.slot)
        return value and value:IsA("ValueBase") and outfitNumber(item.prefix, value.Value) or nil
    end
    local function outfitValue(item, n)
        if n <= 0 then return item.prefix == "access" and "access1" or "" end
        return item.prefix .. n
    end
    local function sendOutfit(item, n)
        local remote = LocalPlayer:FindFirstChild("startevent")
        if not (remote and remote:IsA("RemoteEvent")) then return false end
        return pcall(function()
            remote:FireServer(item.slot, outfitValue(item, n))
        end)
    end
    -- Outfit: the four slots as boxes (what is on each: "#12", or None); click one to pick it (it stays lit), set its
    -- number, then Put on (or Take off: 0)
    local outfitCard = colorsPage:Card({ Title = "Outfit", Icon = "shirt", Side = "Right" })
    local pickedSlot, pick = 1, nil
    local slots = outfitCard:Slots({
        Count = #outfitSlots,
        Columns = 2,
        Empty = "None",
        Selectable = true,
        Default = 1,
        Callback = function(index)
            pick(index)
        end,
        Titles = { outfitSlots[1].title, outfitSlots[2].title, outfitSlots[3].title, outfitSlots[4].title },
        Get = function(index)
            local n = currentOutfit(outfitSlots[index])
            return n and n > 0 and ("#" .. n) or nil
        end,
    })
    local numberTouched = false -- (until you change it, it follows what the slot has)
    local number = outfitCard:Stepper({
        Title = outfitSlots[1].title,
        Min = 0,
        Max = outfitSlots[1].max,
        Default = currentOutfit(outfitSlots[1]) or 0,
        Callback = function()
            numberTouched = true
        end,
    })
    function pick(index)
        pickedSlot = index
        local item = outfitSlots[index]
        number:SetTitle(item.title)
        number:SetRange(0, item.max)
        number:Set(currentOutfit(item) or 0, true)
        numberTouched = false
    end
    local function putOn(n)
        local item = outfitSlots[pickedSlot]
        if sendOutfit(item, n) then
            notify("Outfit", item.title .. (n > 0 and (" #" .. n) or " taken off"), "shirt")
            task.delay(1, function()
                if hub.Running then slots:Refresh() end
            end) -- (the game saves it a moment later)
        else
            notify("Outfit", "Could not send it", "triangle-alert", "warning")
        end
    end
    local outfitRow = outfitCard:Row()
    outfitRow:Button({
        Title = "Put on",
        Style = "Primary",
        Callback = function()
            putOn(math.floor(number:Get() or 0))
        end,
    })
    outfitRow:Button({
        Title = "Take off",
        Callback = function()
            putOn(0)
            number:Set(0, true)
        end,
    })
    loop(
        "Outfit slots",
        2,
        whenVisible(outfitCard.frame, function()
            slots:Refresh()
            if not numberTouched then number:Set(currentOutfit(outfitSlots[pickedSlot]) or 0, true) end
        end)
    )
end

Window:SettingsTab({ Simple = true, Dock = true }) -- (Dock: Right / Bottom / Sidebar; its icon only in the dock)
Window.Config:LoadAutoLoad()
for index, fn in ipairs(hub.AfterAutoLoad or {}) do
    local ok, err = pcall(fn)
    if not ok then hubError("AfterAutoLoad " .. index, err) end
end
Window:Notify({
    Title = "Qustāh Shindo",
    Content = "Loaded · " .. placeName() .. " · RShift to toggle",
    Icon = "sparkles",
})
if hub.StartStats then hub.StartStats(Window, { Game = "shindo", Version = "v1.00", Started = hub.Started }) end
