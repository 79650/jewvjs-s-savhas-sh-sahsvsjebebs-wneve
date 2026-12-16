-- Stop our previous versions (and the older Target scripts) before anything else.
do
    local previous = (getgenv and getgenv()) or _G
    for _, key in ipairs({"TargetShotSpyStop", "TargetAutoFireStop", "TargetSilentStop", "TargetLookStop"}) do
        if type(previous[key]) == "function" then pcall(previous[key]) end
    end
end
-- Target Assist recovery: clicks only; no firing remotes. In the foreground the real cursor is locked on the
-- target; with "Background shooting" on, while Roblox is unfocused, clicks go into Roblox only. With "Silent
-- aim" on, the camera stays yours: for the moment of each shot the game's scripts read the mouse as pointing at
-- the target (a hook on the mouse's Hit / Target / UnitRay, needs the executor's hookmetamethod).
-- Num5 toggles targeting + cursor lock + fire together. F8 unloads.
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local VirtualInput = game:GetService("VirtualInputManager")
local player = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

local libSources = {
    "https://raw.githubusercontent.com/79650/gwanjkcdsjawbdnjascdas-ui-lib/refs/heads/main/qustah-ui-lib/dist/qustah-ui-lib.lua",
    "https://cdn.jsdelivr.net/gh/79650/gwanjkcdsjawbdnjascdas-ui-lib@main/qustah-ui-lib/dist/qustah-ui-lib.lua",
}
local function loadLib()
    local problems = {}
    for _, url in ipairs(libSources) do
        local host = url:match("^https://([^/]+)")
        local downloaded, source = pcall(function() return game:HttpGet(url, true) end)
        if not downloaded or type(source) ~= "string" or #source == 0 then
            table.insert(problems, host .. ": download failed (" .. tostring(source) .. ")")
        else
            local chunk, compileError = loadstring(source)
            if not chunk then
                table.insert(problems, host .. ": does not compile (" .. tostring(compileError) .. ")")
            else
                local ran, lib = pcall(chunk)
                if ran and type(lib) == "table" then return lib end
                table.insert(problems, host .. ": failed to start (" .. tostring(lib) .. ")")
            end
        end
    end
    error("[Qustah Target Assist] the UI lib could not be loaded:\n  " .. table.concat(problems, "\n  "), 0)
end
local Lib = loadLib()


local running, focused = true, true
local state = {projectile = true, lucky = true, spot = false, hatch = false, black = false, fps = true, idle = false, quest = true, auto = false, rate = true, arrows = true, pets = false, background = true, silent = false, webhook = true, autoHatch = false, autoShinify = false, passThrough = false,
    nearAlerts = true, wallbangNearStop = true}
state.ui = {started=os.clock()}
function state.ui.label(element, message)
    if not element then return end
    message=tostring(message or "")
    if element._qustahText==message then return end
    element:Set(message)
    if type(element.SetVisible)=="function" then element:SetVisible(message~="") end
    element._qustahText=message
end
function state.ui.role(element, role)
    if not element or type(element.SetColor) ~= "function" then return end
    if element._qustahThemeRole == role then return end
    element:SetColor(role)
    element._qustahThemeRole = role
end
function state.ui.questComplete(level, progress)
    level=tonumber(level)
    return level~=nil and (level>10 or (level==10 and progress=="completed"))
end
function state.ui.progressRole(bar, value, maximum)
    if not bar then return end
    state.ui.role(bar, maximum > 0 and value >= maximum and "success" or "accent")
end
function state.ui.progress(bar, value, maximum)
    if not bar then return end
    maximum=math.max(1,maximum)
    local old,oldMax=bar:Get()
    if oldMax~=maximum then bar:SetMax(maximum) end
    if old~=value then bar:Set(value) end
end
local links, refs = {}, setmetatable({}, {__mode = "k"})
local originals = setmetatable({}, {__mode = "k"})
local projectileSpeed = 100 -- the slider's top, the default
local numericSaved = setmetatable({}, {__mode = "k"})
local function restoreNumeric(obj)
    local record = numericSaved[obj]
    if record then
        -- Preserve a newer game/server update instead of overwriting it.
        if obj.Parent and obj.Value == record.applied then obj.Value = record.original end
        numericSaved[obj] = nil
    end
end
local function restoreAllNumeric()
    for obj in pairs(numericSaved) do pcall(restoreNumeric, obj) end
end
local gui, statusLabel, questLabel, uiWindow
local questStatus = "Waiting"
local questWorldName = "none"
local questDetails = ""
local pressed, aiming = nil, nil
local cursorPoint, cursorError
local savedMouseBehavior, savedMouseIcon
local mouseOwned = false
local status, shots, inputError = "Starting...", 0, nil
local lastShotAt = os.clock() -- the last shot, or when auto fire was switched on
local buttons = {}
local spotFolder, spotFrom, spotRoot, spotMarker, spotBeam, spotTag
local spotKept -- the spot last marked: {world, range, position, floor}
local spotLabel
local spotStatus = "OFF"
local clearSpot = function() end
local updateButtons = function() end
local alert = function() end -- Discord alerts (set up with the Discord report)
local alerted = {} -- alert kinds already sent (each is sent once until it clears)
local postLine = function() end -- a short Discord line (set up with the Discord report)
local function clearAlert(kind) alerted[kind] = nil end
local aimSummary = function() return "Arrow tracing disabled" end
local restorePassable = function() end -- "Shoot through parts" (set up before the shooting loop)
local diamondReturn = function() end
local setupDiamondCard
local hatchStatus = "OFF"
local selectedEgg = "Crescent Egg" -- the default; the first egg on offer if this server has no Crescent Egg
local hatchLabel, hatchPriceLabel, eggDropdown
local hatchView = {opened = 0, spent = 0, lastPet = "—", counts = {}, sessionCounts = {}, started = os.clock()}
local hatchRemaining, hatchTotal, hatchBatches = 0, 0, 0
local hatchAmount, hatchBatchSize = 50, 50
local hatchReserve = 0
local lastRender, lastHeartbeat = os.clock(), os.clock()
local scan = {total = 0, inRange = 0, nearest = math.huge, mapped = false}
local cameraBind = "TargetLookCenter"
local performanceRestore = function() end
local setFPS = function() end
local blackGui
local idleStatus = "Waiting for idle"
local idlePulses = 0
local nativeInput = type(mouse1press) == "function" and type(mouse1release) == "function"

do
    local watchdog = {modules = {}, enabled = true}
    env.QustahWatchdog = watchdog
    function watchdog:Call(name, fn)
        local r = self.modules[name] or {calls=0, errors=0, streak=0, recoveries=0}
        self.modules[name] = r
        if r.busy then return true end
        r.busy = true; r.calls += 1; r.last = os.clock()
        local ok, err = pcall(fn)
        r.busy = false
        if ok then
            if r.streak > 0 then r.recoveries += 1 end
            r.streak = 0; r.lastOK = os.clock()
        else
            r.errors += 1; r.streak += 1; r.error = tostring(err)
        end
        return ok, err
    end
    function watchdog:Report()
        local lines = {}; for name,r in pairs(self.modules) do
            lines[#lines+1] = string.format("%s | %s | errors %d | recovered %d", name,
                r.busy and "Running" or r.streak > 0 and "Retry next tick" or "OK", r.errors, r.recoveries)
            if r.streak > 0 then lines[#lines+1] = "  " .. string.sub(r.error or "Unknown",1,120) end
        end
        table.sort(lines); return #lines > 0 and table.concat(lines,"\n") or "Waiting for modules..."
    end
end
local function connect(signal, fn)
    links[#links + 1] = signal:Connect(fn)
end
local function text(message)
    if status == message then return end
    status = message
    if statusLabel then statusLabel:Set(message) end
end
local function release()
    local held = pressed
    pressed = nil
    if not held then return end
    pcall(function()
        if held.native then mouse1release()
        else VirtualInput:SendMouseButtonEvent(held.point.X, held.point.Y, 0, false, game, 0) end
    end)
end
local function acquireCursor()
    if not mouseOwned then
        savedMouseBehavior = Input.MouseBehavior
        savedMouseIcon = Input.MouseIconEnabled
        mouseOwned = true
    end
    if Input.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
        Input.MouseBehavior = Enum.MouseBehavior.LockCenter
    end
    if not Input.MouseIconEnabled then Input.MouseIconEnabled = true end
end
local function freeCursor()
    -- Return control exactly once. Never force Default on every idle frame:
    -- Roblox must be able to select its own RMB/first-person/shift-lock mode.
    if not mouseOwned then return end
    mouseOwned = false
    local behavior, icon = savedMouseBehavior, savedMouseIcon
    savedMouseBehavior, savedMouseIcon = nil, nil
    pcall(function()
        Input.MouseBehavior = behavior
        Input.MouseIconEnabled = icon
    end)
end
local function aimPoint(part)
    local camera = workspace.CurrentCamera
    if not camera or not part or not part.Parent then return end
    -- GetMouseLocation and actual input use client viewport coordinates.
    -- Do not subtract the GUI inset via WorldToScreenPoint here.
    local point, visible = camera:WorldToViewportPoint(part.Position)
    if visible and point.Z > 0 then return Vector2.new(point.X, point.Y) end
end
-- Shooting while Roblox is unfocused (Background shooting on): the real cursor is not Roblox's then, so it is
-- neither locked nor clicked (a native click would land in whatever window is in front).
local function backgroundMode()
    return state.background and not focused
end

-- Silent aim. The hooks are put in the first time the option is switched on and stay until unload, but they
-- answer for the game only while a shot is out (from the click until a moment after its release); the rest of
-- the time, and for this script, everything reads the real values. What the game asks during a shot is also
-- counted, to show how the bow aims:
--   * a mouse's Hit, Target, UnitRay (and Origin, X, Y, only counted) -> the target;
--   * Camera:ViewportPointToRay / ScreenPointToRay -> a ray from the camera to the target.
local silentTarget -- the part the shot is for, while a shot is out
local silentUntil = 0
local shotOut = false -- a cheap first test for the hooks
local silentHook, silentCallHook -- the original __index / __namecall, once the hooks are in
local silentProblem
local silentReads = {} -- what the game read during the last silent shot: name -> times
local silentReady -- (set below, with its helpers in their own scope)
do
    local mouseClasses = {PlayerMouse = true, Mouse = true}
    local function silentRay(target)
        local camera = workspace.CurrentCamera
        local from = camera and camera.CFrame.Position or target.Position
        local direction = target.Position - from
        if direction.Magnitude > 0.001 then return from, direction end
    end
    local function noteRead(name)
        silentReads[name] = (silentReads[name] or 0) + 1
    end
    silentReady = function()
        if silentHook then return true end
        if type(hookmetamethod) ~= "function" or type(checkcaller) ~= "function" then
            silentProblem = "this executor has no hookmetamethod / checkcaller"
            return false
        end
        local wrap = type(newcclosure) == "function" and newcclosure or function(fn) return fn end
        local index, namecall
        local ok, err = pcall(function()
            index = hookmetamethod(game, "__index", wrap(function(self, key)
                if shotOut and os.clock() < silentUntil and not checkcaller() and type(key) == "string"
                    and mouseClasses[index(self, "ClassName")] then
                    local target = silentTarget
                    noteRead("mouse." .. key)
                    if target and target.Parent and (key == "Hit" or key == "Target" or key == "UnitRay") then
                        local from, direction = silentRay(target)
                        if from then
                            if key == "Hit" then return CFrame.lookAt(target.Position, target.Position + direction) end
                            if key == "Target" then return target end
                            return Ray.new(from, direction.Unit)
                        end
                    end
                end
                return index(self, key)
            end))
            if type(getnamecallmethod) == "function" then
                namecall = hookmetamethod(game, "__namecall", wrap(function(self, ...)
                    if shotOut and os.clock() < silentUntil and not checkcaller() then
                        local method = getnamecallmethod()
                        if method == "ViewportPointToRay" or method == "ScreenPointToRay" or method == "GetMouseLocation"
                            or method == "Raycast" or method == "FireServer" or method == "InvokeServer" then
                            noteRead(index(self, "ClassName") .. ":" .. method)
                            local target = silentTarget
                            if target and target.Parent and (method == "ViewportPointToRay" or method == "ScreenPointToRay") then
                                local from, direction = silentRay(target)
                                if from then return Ray.new(from, direction.Unit) end
                            end
                        end
                    end
                    return namecall(self, ...)
                end))
            end
        end)
        if not ok or type(index) ~= "function" then
            silentProblem = "hook failed: " .. tostring(err)
            return false
        end
        silentHook, silentCallHook = index, namecall
        silentProblem = nil
        return true
    end
end
-- a silent shot: the hooks answer from now until a moment after the button goes up (see the shooting loop)
local function silentShot(part)
    silentTarget, silentUntil = part, os.clock() + 1
    table.clear(silentReads)
    shotOut = true
end
local function silentDone()
    silentUntil = os.clock() + 0.3
    task.delay(0.35, function() if os.clock() >= silentUntil then shotOut = false end end)
end
local function silentReport()
    local list = {}
    for name, times in pairs(silentReads) do list[#list + 1] = name .. " x" .. times end
    table.sort(list)
    return #list > 0 and table.concat(list, ", ") or "nothing read (the bow may aim on the server or by another way)"
end
local function silentMode()
    return state.silent and silentHook ~= nil
end
-- A spot on the screen that no clickable game menu covers: the centre, else a 7 x 7 grid over the screen.
local function menuAt(x, y)
    local inset = GuiService:GetGuiInset()
    for _, object in ipairs(player.PlayerGui:GetGuiObjectsAtPosition(x - inset.X, y - inset.Y)) do
        if object.Visible and (object.Active or object:IsA("GuiButton") or object:IsA("TextBox")) then return true end
    end
    return false
end
local function freeSpot()
    local camera = workspace.CurrentCamera
    if not camera then return end
    local size = camera.ViewportSize
    if not menuAt(size.X / 2, size.Y / 2) then return size / 2 end
    for row = 1, 7 do
        for column = 1, 7 do
            local x, y = size.X * column / 8, size.Y * row / 8
            if not menuAt(x, y) then return Vector2.new(x, y) end
        end
    end
end
local function press(point)
    -- Movement and its confirmation happen before pressing, across render frames.
    -- In the background only Roblox's own input gets the click: the in-game mouse is moved onto the target
    -- first, so a bow that aims at the mouse (Mouse.Hit) aims there too.
    -- (a silent shot never uses the real mouse button: the real cursor may be on a menu)
    local native = nativeInput and not backgroundMode() and not silentMode()
    pressed = {point = point, native = native}
    if native then mouse1press()
    else
        if backgroundMode() and not silentMode() then VirtualInput:SendMouseMoveEvent(point.X, point.Y, game) end
        VirtualInput:SendMouseButtonEvent(point.X, point.Y, 0, true, game, 0)
    end
end
local function restoreFlags()
    for obj, value in pairs(originals) do
        if obj.Parent then pcall(function() obj.Value = value end) end
    end
    table.clear(originals)
end
local function stop()
    if not running then return end
    running = false
    if state.chestReturn then pcall(state.chestReturn) end
    pcall(diamondReturn)
    alert("unload", "Stopped", "Target Assist was unloaded (F8, Unload or the window closed).")
    if env.QustahReportingInfrastructure then env.QustahReportingInfrastructure:Close() end
    release()
    restorePassable()
    silentTarget, shotOut = nil, false
    if silentHook then pcall(hookmetamethod, game, "__index", silentHook) end
    if silentCallHook then pcall(hookmetamethod, game, "__namecall", silentCallHook) end
    for _, connection in ipairs(links) do connection:Disconnect() end
    table.clear(links)
    restoreFlags()
    restoreAllNumeric()
    performanceRestore()
    clearSpot()
    if blackGui then blackGui:Destroy(); blackGui = nil end
    aiming = nil
    RunService:UnbindFromRenderStep(cameraBind)
    freeCursor()
    if uiWindow then uiWindow:Destroy()
    elseif gui then gui:Destroy() end
    if env.TargetLookStop == stop then env.TargetLookStop = nil end
end
env.TargetLookStop = stop

-- Release previous synthetic input without changing the game's input handlers.
if type(mouse1release) == "function" then pcall(mouse1release) end
pcall(function()
    local point = Input:GetMouseLocation()
    VirtualInput:SendMouseButtonEvent(point.X, point.Y, 0, false, game, 0)
end)

-- Target spawns, kept per world as they come and go (workspace.aimlgnore.targetspawns.WorldN), so the loops
-- look at a few dozen parts instead of walking the whole map each time.
local spawnsByWorld = {} -- world folder -> {spawn part = true}
local spawnWorld = setmetatable({}, {__mode = "k"}) -- spawn part -> its world folder
local function worldOf(obj)
    local node = obj.Parent
    while node and node ~= workspace do
        local parentNode = node.Parent
        if parentNode and parentNode.Name == "targetspawns" and node.Name:match("^World%d+$")
            and parentNode.Parent and parentNode.Parent.Name == "aimlgnore" then
            return node
        end
        node = parentNode
    end
end
local function noteSpawn(obj)
    if obj.Name ~= "TargetSpawn" or not obj:IsA("BasePart") then return end
    local world = worldOf(obj)
    if not world then return end
    local set = spawnsByWorld[world]
    if not set then set = {}; spawnsByWorld[world] = set end
    set[obj] = true
    spawnWorld[obj] = world
end
local function forgetSpawn(obj)
    local world = spawnWorld[obj]
    if not world then return end
    spawnWorld[obj] = nil
    local set = spawnsByWorld[world]
    if set then
        set[obj] = nil
        if next(set) == nil then spawnsByWorld[world] = nil end
    end
end
local function worldFolder(root)
    if not root then return end
    local best, nearest = nil, math.huge
    for world, set in pairs(spawnsByWorld) do
        if world.Parent then
            for spawn in pairs(set) do
                -- Dead spawns still identify the current area's geography.
                local distance = (root.Position - spawn.Position).Magnitude
                if distance < nearest then best, nearest = world, distance end
            end
        end
    end
    return best
end
local function weapon()
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or humanoid.Health <= 0 then return end
    for _, tool in ipairs(character:GetChildren()) do
        if tool:IsA("Tool") then
            local range = tool:FindFirstChild("Range")
            local fire = tool:FindFirstChild("FirePart")
            if range and (range:IsA("IntValue") or range:IsA("NumberValue"))
                and range.Value > 0 and range.Value < math.huge
                and fire and fire:IsA("BasePart") then
                -- Range.Value is measured in studs; do not cap the selection range.
                return tool, root, range.Value, fire
            end
        end
    end
end
local function noteRef(obj)
    if obj.Name == "targetref" and obj:IsA("ObjectValue") then refs[obj] = true end
end
connect(workspace.DescendantAdded, function(obj) noteRef(obj); noteSpawn(obj) end)
connect(workspace.DescendantRemoving, function(obj) refs[obj] = nil; forgetSpawn(obj) end)
for _, obj in ipairs(workspace:GetDescendants()) do noteRef(obj); noteSpawn(obj) end

local function centerPart(model)
    local best, highest = nil, -math.huge
    for _, part in ipairs(model:GetDescendants()) do
        local number = tonumber(part.Name)
        if part:IsA("BasePart") and number and part.Name:match("^%d+$") and number > highest then
            best, highest = part, number
        end
    end
    return best
end
-- The part a spawn's target is drawn with: every targetref pointing at the spawn is tried, each walked up to its
-- model, until one gives a numbered part (a ref may point at the spawn before its model is filled in).
local function displayPart(spawn)
    for ref in pairs(refs) do
        if ref.Value == spawn then
            local node = ref.Parent
            for _ = 1, 5 do
                if not node or node == workspace then break end
                local part = centerPart(node)
                if part then return part end
                if node:IsA("Model") then break end
                node = node.Parent
            end
        end
    end
end
local function chooseTarget(world, root, range)
    local best, bestSpawn, nearest = nil, nil, math.huge
    scan = {total = 0, inRange = 0, nearest = math.huge, mapped = false}
    for spawn in pairs(spawnsByWorld[world] or {}) do
        scan.total = scan.total + 1
        local distance = (spawn.Position - root.Position).Magnitude
        scan.nearest = math.min(scan.nearest, distance)
        local hp = spawn:FindFirstChild("hitpoints")
        local dead = hp and (hp:IsA("IntValue") or hp:IsA("NumberValue")) and hp.Value <= 0
        -- Missing hitpoints/targetref is not a reason to hide a spawn.
        if not dead and distance <= range then
            scan.inRange = scan.inRange + 1
            if distance < nearest then
                bestSpawn, nearest = spawn, distance
            end
        end
    end
    if bestSpawn then
        best = displayPart(bestSpawn)
        scan.mapped = best ~= nil
        best = best or bestSpawn
    end
    return best, bestSpawn
end

-- Native cursor lock is continuous, including reloads and manual-fire mode.
-- With the camera looking at the part center, the locked cursor is at that point.
-- In the background the camera is turned the same way without the cursor lock; Heartbeat does it too, as
-- Roblox stops drawing (and so stops render steps) when its window is minimized.
local function aimCamera(target, camera)
    local from = camera.CFrame.Position
    if (target.Position - from).Magnitude > 0.001 then
        camera.CFrame = CFrame.lookAt(from, target.Position)
    end
end
local function aimFailed(err)
    inputError = tostring(err)
    aiming = nil
    release()
    freeCursor()
end
RunService:BindToRenderStep(cameraBind, Enum.RenderPriority.Last.Value + 2, function()
    if not running then return end
    local target, camera = aiming, workspace.CurrentCamera
    if state.auto and not silentMode() and (focused or state.background) and target and target.Parent and camera then
        local ok, err = pcall(function()
            if focused then acquireCursor() else freeCursor() end
            aimCamera(target, camera)
            cursorPoint = aimPoint(target)
            if cursorPoint then cursorError = (Input:GetMouseLocation() - cursorPoint).Magnitude end
        end)
        if not ok then aimFailed(err) end
    else
        freeCursor()
    end
end)
connect(RunService.Heartbeat, function()
    if not running or not state.auto or not backgroundMode() or silentMode() then return end
    local target, camera = aiming, workspace.CurrentCamera
    if target and target.Parent and camera then
        local ok, err = pcall(aimCamera, target, camera)
        if not ok then aimFailed(err) end
    end
end)

-- A local value switched on is kept true; switched off, it gets back the value it had before (a pass you really
-- own stays on).
local function flag(name, on)
    local obj = player:FindFirstChild(name)
    if not obj or not obj:IsA("BoolValue") then return end
    if on then
        if originals[obj] == nil then originals[obj] = obj.Value end
        if not obj.Value then obj.Value = true end
    elseif originals[obj] ~= nil then
        local original = originals[obj]
        originals[obj] = nil
        if obj.Value ~= original then obj.Value = original end
    end
end
-- the value the game gave, whatever this script has set locally
local function realFlag(name)
    local obj = player:FindFirstChild(name)
    if not obj or not obj:IsA("BoolValue") then return false end
    if originals[obj] ~= nil then return originals[obj] end
    return obj.Value
end
local function applyNumeric()
    local tool = weapon()
    local projectile = tool and tool:FindFirstChild("ProjectileSpeed")
    local wanted = {}
    if state.projectile and projectile and (projectile:IsA("IntValue") or projectile:IsA("NumberValue")) then
        wanted[projectile] = projectileSpeed
    end
    for obj in pairs(numericSaved) do
        if not wanted[obj] then restoreNumeric(obj) end
    end
    for obj, setting in pairs(wanted) do
        local record = numericSaved[obj]
        if not record then
            record = {original = obj.Value}
            numericSaved[obj] = record
        elseif obj.Value ~= record.applied then
            -- Preserve fresh values supplied by the game as the restoration baseline.
            record.original = obj.Value
        end
        local value = setting
        if value == value and value > -math.huge and value < math.huge then
            if obj:IsA("IntValue") then value = math.floor(value + 0.5) end
            record.applied = value
            if obj.Value ~= value then obj.Value = value end
        end
    end
end
local function applyFlags()
    applyNumeric()
    flag("+30% Fire Rate", state.rate)
    flag("Infinite Arrows", state.arrows)
    flag("Lucky Eggs", state.lucky)
end

-- (own scope: see the 200-local note at the menu)
do
    -- Reversible visual reductions. Never suspend 3D rendering or change physics,
    -- target parts, collision, raycasts, textures, scripts, or projectile timing.
    -- Roblox's saved graphics quality is left alone: it outlives the session, so a crash or leaving without F8
    -- would keep it lowered.
    local profiler = {enabled = true, stats = {}, fps = 0, averageFPS = nil, averagePing = nil, mode = "Balanced", tier = "Balanced"}
    env.QustahPerformance = profiler
    function profiler:Record(name, elapsed)
        if not self.enabled then return end
        local r = self.stats[name]
        if not r then r = {count = 0, total = 0, peak = 0}; self.stats[name] = r end
        local ms = elapsed * 1000
        r.count += 1; r.total += ms; r.peak = math.max(r.peak, ms); r.last = ms
    end
    function profiler:Call(name, fn)
        if not self.enabled then return env.QustahWatchdog:Call(name, fn) end
        local start = os.clock()
        local ok, err = env.QustahWatchdog:Call(name, fn)
        self:Record(name, os.clock() - start)
        return ok, err
    end
    function profiler:Reset() table.clear(self.stats) end
    function profiler:Report()
        local out = {string.format("FPS: %.0f | %s / %s", self.fps, self.mode, self.tier),
            "Average / peak elapsed ms (yielding tasks may include waits)"}
        local names = {}; for name in pairs(self.stats) do names[#names + 1] = name end
        table.sort(names, function(a,b) return self.stats[a].total > self.stats[b].total end)
        for _, name in ipairs(names) do
            local r = self.stats[name]
            out[#out + 1] = string.format("%s: %.3f / %.3f ms | %d calls", name, r.total/r.count, r.peak, r.count)
        end
        return table.concat(out, "\n")
    end
    local performanceSaved = setmetatable({}, {__mode = "k"})
    local performanceGeneration = 0
    local Lighting = game:GetService("Lighting")
    local function reduceProperty(obj, key, wanted)
        local ok, old = pcall(function() return obj[key] end)
        if not ok or old == wanted then return end
        local record = performanceSaved[obj]
        if not record then record = {}; performanceSaved[obj] = record end
        if not record[key] then record[key] = {old = old, applied = wanted} end
        pcall(function() obj[key] = wanted end)
    end
    local function preserveDetail(obj)
        local node = obj
        while node and node ~= workspace do
            local name = node.Name:lower()
            if name == "target" or name == "targetspawns" or name == "aimlgnore"
                or (node:IsA("Model") and node:FindFirstChildOfClass("Humanoid")) then return true end
            node = node.Parent
        end
        return false
    end
    local function reduceVisual(obj)
        if spotFolder and (obj == spotFolder or obj:IsDescendantOf(spotFolder)) then return end
        if not running or not state.fps then return end
        -- Keep UI blur intact in every FPS Booster mode.
        if obj:IsA("BlurEffect") then return end
        if obj:IsA("BasePart") then
            reduceProperty(obj, "CastShadow", false)
            reduceProperty(obj, "Reflectance", 0)
        elseif obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam")
            or obj:IsA("Fire") or obj:IsA("Smoke") or obj:IsA("Sparkles")
            or obj:IsA("PostEffect") then
            reduceProperty(obj, "Enabled", false)
        elseif profiler.tier == "Aggressive" then
            if obj:IsA("Light") then
                reduceProperty(obj, "Enabled", false)
            elseif (obj:IsA("Decal") or obj:IsA("Texture")) and not preserveDetail(obj) then
                reduceProperty(obj, "Transparency", 1)
            end
        end
    end
    performanceRestore = function()
        performanceGeneration = performanceGeneration + 1
        for obj, record in pairs(performanceSaved) do
            for key, saved in pairs(record) do
                pcall(function()
                    -- Do not overwrite a newer property change made by the game.
                    if obj[key] == saved.applied then obj[key] = saved.old end
                end)
            end
        end
        table.clear(performanceSaved)
    end
    setFPS = function(enabled)
        state.fps = enabled
        if not enabled then performanceRestore(); return end
        performanceGeneration = performanceGeneration + 1
        local generation = performanceGeneration
        reduceProperty(Lighting, "GlobalShadows", false)
        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            reduceProperty(terrain, "Decoration", false)
            reduceProperty(terrain, "WaterReflectance", 0)
            reduceProperty(terrain, "WaterWaveSize", 0)
            reduceProperty(terrain, "WaterWaveSpeed", 0)
        end
        task.spawn(function()
            for _, root in ipairs({workspace, Lighting}) do
                if not running or not state.fps or generation ~= performanceGeneration then return end
                for i, obj in ipairs(root:GetDescendants()) do
                    if not running or not state.fps or generation ~= performanceGeneration then return end
                    reduceVisual(obj)
                    if i % 100 == 0 then task.wait() end
                end
            end
        end)
    end
    local function changeTier(tier)
        if tier==profiler.tier then return end
        if tier=="Balanced" then
            for obj,record in pairs(performanceSaved) do
                for key,saved in pairs(record) do
                    if (key=="Enabled" and obj:IsA("Light")) or (key=="Transparency" and (obj:IsA("Decal") or obj:IsA("Texture"))) then
                        pcall(function() if obj[key]==saved.applied then obj[key]=saved.old end end)
                        record[key]=nil
                    end
                end
                if not next(record) then performanceSaved[obj]=nil end
            end
        end
        profiler.tier=tier
        if state.fps then setFPS(true) end
    end
    function profiler:SetMode(mode)
        if mode ~= "Balanced" and mode ~= "Aggressive" and mode ~= "Adaptive" then return end
        self.mode = mode
        local tier = mode == "Aggressive" and "Aggressive" or "Balanced"
        if tier ~= self.tier then
            changeTier(tier)
        end
    end
    local frames, elapsed, low, high = 0, 0, 0, 0
    local totalFrames, totalTime, pingSum, pingSamples = 0, 0, 0, 0
    local samples, sampleIndex, recentFrames, recentTime = {}, 1, 0, 0
    connect(RunService.RenderStepped, function(dt)
        frames += 1; elapsed += dt
        if elapsed < 1 then return end
        profiler.fps = frames / elapsed
        totalFrames += frames; totalTime += elapsed
        profiler.averageFPS = totalFrames / totalTime
        local old=samples[sampleIndex]
        if old then recentFrames=recentFrames-old.frames; recentTime=recentTime-old.time end
        samples[sampleIndex]={frames=frames,time=elapsed}; sampleIndex=sampleIndex%60+1
        recentFrames=recentFrames+frames; recentTime=recentTime+elapsed
        profiler.recentFPS=recentFrames/math.max(recentTime,0.001)
        local ok, ping = pcall(function()
            return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if ok and type(ping) == "number" and ping >= 0 and ping < math.huge then
            pingSum += ping; pingSamples += 1
            profiler.averagePing = pingSum / pingSamples
            profiler.currentPing=ping
        else profiler.currentPing=nil end
        frames, elapsed = 0, 0
        if not state.fps or profiler.mode ~= "Adaptive" or not focused then low, high = 0, 0; return end
        low = profiler.fps < 45 and low + 1 or 0
        high = profiler.fps > 58 and high + 1 or 0
        local tier = profiler.tier
        if tier == "Balanced" and low >= 5 then tier = "Aggressive"
        elseif tier == "Aggressive" and high >= 15 then tier = "Balanced" end
        if tier ~= profiler.tier then
            low, high = 0, 0
            task.defer(function()
                if not running or not state.fps or profiler.mode ~= "Adaptive" then return end
                changeTier(tier)
            end)
        end
    end)
    connect(workspace.DescendantAdded, reduceVisual)
    connect(Lighting.DescendantAdded, reduceVisual)
end
-- Separate from bow callback activity; that alone does not prove engine input.
connect(player.Idled, function()
    if not running or not state.idle then return end
    local ok, err = pcall(function()
        local virtualUser = game:GetService("VirtualUser")
        virtualUser:CaptureController()
        virtualUser:ClickButton2(Vector2.new(0, 0))
    end)
    if ok then
        idlePulses = idlePulses + 1
        idleStatus = "Input sent (not verified)"
    else
        idleStatus = "Unavailable: " .. tostring(err)
    end
end)

local function make(class, props, parent)
    local obj = Instance.new(class)
    for key, value in pairs(props) do obj[key] = value end
    obj.Parent = parent
    return obj
end
local parent = player:WaitForChild("PlayerGui")
if type(gethui) == "function" then
    local ok, result = pcall(gethui)
    if ok and result then parent = result end
end
-- Hatch once: try the selected count, stop on completion or when the balance runs out.
-- The purchase protocol and client-side cost debit match GuiScript's normal buy.
local hatchJob, hatchNext = nil, 0
local hatchSpent = {} -- currency -> spent on eggs that opened
local hatchRun = 0
local petAPI
local hatchStorage = game:GetService("ReplicatedStorage")
-- An egg's price and its currency: crystals or coins (eggs priced in both, or in neither, such as Robux eggs,
-- are not offered).
local eggPrice -- (set below)
do
    local function priceValue(egg, name)
        local value = egg and egg:FindFirstChild(name)
        if value and (value:IsA("IntValue") or value:IsA("NumberValue")) and value.Value > 0 and value.Value < math.huge then
            return value.Value
        end
    end
    eggPrice = function(egg)
        local crystals, coins = priceValue(egg, "CrystalsPrice"), priceValue(egg, "CoinsPrice")
        if crystals and not coins then return crystals, "Crystals" end
        if coins and not crystals then return coins, "Coins" end
    end
end
-- your balance in a currency: Misc.<currency> (where the game keeps crystals), else leaderstats.<currency>
local function balanceValue(currency)
    local misc = player:FindFirstChild("Misc")
    local value = misc and misc:FindFirstChild(currency)
    if not value then
        local stats = player:FindFirstChild("leaderstats")
        value = stats and stats:FindFirstChild(currency)
    end
    if value and (value:IsA("IntValue") or value:IsA("NumberValue")) then return value end
end
-- every egg on offer for coins or crystals: coin eggs first, then crystal eggs, each cheapest first
local function eligibleEggs()
    local eggs = hatchStorage:FindFirstChild("Eggs")
    local result, sortKey = {}, {}
    if not eggs then return result end
    for _, egg in ipairs(eggs:GetChildren()) do
        local price, currency = eggPrice(egg)
        if price then
            result[#result + 1] = egg.Name
            sortKey[egg.Name] = {currency == "Coins" and 0 or 1, price}
        end
    end
    table.sort(result, function(a, b)
        local ka, kb = sortKey[a], sortKey[b]
        if ka[1] ~= kb[1] then return ka[1] < kb[1] end
        if ka[2] ~= kb[2] then return ka[2] < kb[2] end
        return a < b
    end)
    return result
end
local function hatchText(message)
    if hatchStatus == message then return end
    hatchStatus = message
    local display=message
    if message:match("^OFF") or message:match("^Ready:") or message:match("^Selected amount:") then display="" end
    state.ui.label(hatchLabel,display)
    if hatchView.refresh then hatchView.refresh() end
end
local function resetHatch(on)
    hatchRun = hatchRun + 1
    state.hatch = on == true
    hatchBatchSize = state.hatch and hatchAmount or 0
    hatchRemaining = hatchBatchSize
    hatchView.opened, hatchView.spent, hatchView.lastPet = 0, 0, "—"
    hatchView.size = state.hatch and hatchBatchSize or nil
    hatchView.counts, hatchView.started = {}, os.clock()
    hatchText(state.hatch and string.format("Ready: 0 / %d", hatchBatchSize) or "OFF | Progress reset")
    if hatchView.refresh then hatchView.refresh() end
end
-- why the last batch stopped: "done", "storage", "balance" or "failed" (auto hatch only goes on after the first
-- three)
local hatchEnd
local function finishHatch(message, why)
    state.hatch = false
    hatchRemaining = 0
    hatchEnd = why or "failed"
    if hatchEnd == "failed" and state.autoHatch then
        state.autoHatch = false
        alert("hatchFailed", "Auto hatch stopped", message .. "\nAuto hatch was switched off; switch it on again when it is fixed.")
    end
    updateButtons()
    hatchText(message)
end
local function updateHatchPrice()
    local eggs = hatchStorage:FindFirstChild("Eggs")
    local price, currency = eggPrice(eggs and eggs:FindFirstChild(selectedEgg))
    local unit = currency and currency:lower()
    local function fmt(n)
        return (string.format("%.0f", n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
    end
    local size = hatchView.size or hatchAmount
    local opened = hatchView.opened
    local text = ""
    if hatchView.details then
        local values=price and {
            fmt(price), fmt(hatchView.spent+math.max(0,size-opened)*price),
            fmt(hatchView.spent), fmt(math.max(0,size-opened)*price),
        } or {"—","—","—","—"}
        for i,element in ipairs(hatchView.details) do state.ui.label(element,values[i]) end
        state.ui.label(hatchView.lastLabel,hatchView.lastPet~="—" and tostring(hatchView.lastPet) or "")
    end
    if hatchView.bar then
        local oldValue, oldMax = hatchView.bar:Get()
        if oldMax ~= size then hatchView.bar:SetMax(size) end
        if oldValue ~= opened then hatchView.bar:Set(opened) end
        state.ui.progressRole(hatchView.bar,opened,size)
    end
    -- Label elements expose Set, not Roblox Instance properties.
    if not hatchView.bar then
        text = text .. string.format("\nOpening progress: %d / %d (%d%%)", opened, size, math.floor(opened / size * 100 + 0.5))
    end
    if hatchPriceLabel then
        if type(hatchPriceLabel.SetVisible)=="function" then hatchPriceLabel:SetVisible(text ~= "") end
        if hatchPriceLabel._priceText ~= text then
            hatchPriceLabel._priceText = text
            hatchPriceLabel:Set(text)
        end
    end
end
hatchView.refresh = updateHatchPrice
-- the game's pet module (ReplicatedStorage.PetFunctions), or nil
local function pets()
    if not petAPI then
        local module = hatchStorage:FindFirstChild("PetFunctions")
        if not module then return nil end
        local ok, result = pcall(require, module)
        if not ok or type(result) ~= "table" or type(result.GetPetData) ~= "function" then return nil end
        petAPI = result
    end
    return petAPI
end
-- your pets, as the game keeps them: {id, kind, ?, "s" shiny / "n", name, trait, trait}
local function petData()
    local api = pets()
    if not api then return nil end
    local ok, data = pcall(api.GetPetData, player)
    return ok and type(data) == "table" and data or nil
end
local function freePetSlots()
    local data = petData()
    if not data then return nil end
    -- (the pass the game gave, not the local value this script may have switched on)
    local capacity = 100
    return capacity - #data
end
local function hatchStep()
    -- An already-sent request cannot be recalled. Keep it isolated after OFF,
    -- and never apply its progress to a later ON run.
    if hatchJob then
        if not hatchJob.done then
            if os.clock() - hatchJob.started >= 15 then
                if state.hatch then finishHatch("Request pending >15s. Stopped; no retry.") end
            elseif state.hatch then
                hatchText(hatchJob.run == hatchRun and string.format("Opening %d / %d...",
                    hatchBatchSize + 1 - hatchRemaining, hatchBatchSize) or "Waiting for previous request to finish")
            end
            return
        end
        local finished = hatchJob
        hatchJob = nil
        if finished.ok and type(finished.result) == "table" and type(finished.result[2]) == "string" then
            hatchTotal = hatchTotal + 1
            local petName = finished.result[2]
            hatchView.sessionCounts[petName] = (hatchView.sessionCounts[petName] or 0) + 1
            clearAlert("hatchError"); clearAlert("hatchFailed")
            hatchSpent[finished.currency] = (hatchSpent[finished.currency] or 0) + finished.price
            if finished.run == hatchRun and state.hatch then
                hatchRemaining = math.max(0, hatchRemaining - 1)
                hatchView.opened = hatchView.opened + 1
                hatchView.spent = hatchView.spent + finished.price
                hatchView.lastPet = finished.result[2]
                hatchView.counts[petName] = (hatchView.counts[petName] or 0) + 1
                if hatchRemaining == 0 then
                    hatchBatches = hatchBatches + 1
                    finishHatch(string.format("Done: %d / %d | Stopped", hatchBatchSize, hatchBatchSize), "done")
                    return
                end
                hatchText(string.format("Opened %d / %d | %s", hatchBatchSize - hatchRemaining,
                    hatchBatchSize, finished.result[2]))
            end
        else
            -- The local debit is taken back unless the game has set the balance since (its value wins).
            local balance = finished.balance
            if balance and balance.Parent and balance.Value == finished.after then
                balance.Value = finished.after + finished.price
            end
            inputError = "Hatch response uncertain: " .. tostring(finished.result)
            if finished.run == hatchRun and state.hatch then finishHatch("Request rejected / uncertain. Stopped.") end
            return
        end
    end
    if not running or not state.hatch then return end
    if hatchRemaining <= 0 then finishHatch("Stopped | Enable to start a new run", "done"); return end
    updateHatchPrice()
    if os.clock() < hatchNext then return end
    local eggs = hatchStorage:FindFirstChild("Eggs")
    local egg = eggs and eggs:FindFirstChild(selectedEgg)
    local price, currency = eggPrice(egg)
    if not price then finishHatch("Selected egg unavailable | Stopped"); return end
    local remote = hatchStorage:FindFirstChild("ClientFunction")
    if not remote or not remote:IsA("RemoteFunction") then finishHatch("Remote unavailable | Stopped"); return end
    -- Crystals are always found (Misc.Crystals); a coin balance the game keeps elsewhere is left to the server's
    -- answer: no local check, no local debit.
    local balance = balanceValue(currency)
    if not balance and currency == "Crystals" then finishHatch("Crystal balance unavailable | Stopped"); return end
    if balance and state.autoHatch and balance.Value-price<hatchReserve then
        finishHatch("Reserve reached", "balance"); return
    end
    if balance and balance.Value < price then
        finishHatch(string.format("%s too low | Opened %d / %d; stopped", currency,
            hatchBatchSize - hatchRemaining, hatchBatchSize), "balance"); return
    end
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then finishHatch("Character unavailable | Stopped"); return end
    local gameGui = player.PlayerGui:FindFirstChild("GameGui")
    local shop = gameGui and gameGui:FindFirstChild("ShopGui")
    if shop and shop.Visible then hatchText("Close the game shop to hatch"); return end
    local slots = freePetSlots()
    if not slots then finishHatch("Pet inventory unavailable | Stopped"); return end
    if slots <= 0 then
        finishHatch("Pet storage full | Stopped", "storage")
        alert("storage", "Pet storage full", "Eggs stopped opening: the pet storage is full.")
        return
    end
    local job = {started = os.clock(), done = false, egg = selectedEgg, run = hatchRun, price = price, currency = currency}
    hatchJob = job
    hatchNext = os.clock() + 3.5
    -- Native GuiScript debits local cost before invoking this single-egg call.
    if balance then
        balance.Value = balance.Value - price
        job.balance, job.after = balance, balance.Value
    end
    task.spawn(function()
        job.ok, job.result = pcall(function() return remote:InvokeServer("purchaseegg", job.egg) end)
        job.done = true
    end)
    hatchText(string.format("Opening %d / %d...", hatchBatchSize + 1 - hatchRemaining, hatchBatchSize))
end

local refreshSpot, spotText -- (set below)
-- (own scope: see the 200-local note at the menu)
do
    -- Coverage guide. Search circle intersections on the current height plane,
    -- then ground-check the best candidates and recount real 3D distances.
    local function coverageAt(position, points, range)
        local count, r2 = 0, range * range
        for _, point in ipairs(points) do
            local dx, dy, dz = position.X - point.X, position.Y - point.Y, position.Z - point.Z
            if dx * dx + dy * dy + dz * dz <= r2 + 0.000001 then count = count + 1 end
        end
        return count
    end
    local function circleCrossings(a, b)
        local dx, dz = b.x - a.x, b.z - a.z
        local d2 = dx * dx + dz * dz
        if d2 < 0.000001 then return end
        local d = math.sqrt(d2)
        if d > a.r + b.r + 0.000001 or d < math.abs(a.r - b.r) - 0.000001 then return end
        local along = (a.r * a.r - b.r * b.r + d2) / (2 * d)
        local h2 = a.r * a.r - along * along
        if h2 < -0.000001 then return end
        local h = math.sqrt(math.max(0, h2))
        local x, z = a.x + along * dx / d, a.z + along * dz / d
        return {x = x - h * dz / d, z = z + h * dx / d},
            {x = x + h * dz / d, z = z - h * dx / d}
    end
    spotText = function(message, current,best,total,change)
        spotStatus = message
        if state.ui.spotTileRow then state.ui.spotTileRow.Visible=current~=nil and state.spot end
        if state.ui.spotMetrics then
            for i,element in ipairs(state.ui.spotMetrics) do
                local v=({current,best,total})[i]
                state.ui.label(element,v and tostring(v) or "")
                state.ui.role(element,i==2 and "accent" or "text")
            end
        end
        state.ui.label(spotLabel,change or message)
        if state.spotCoverage then state.spotCoverage:SetVisible(state.spot and spotKept~=nil) end
        if state.ui.spotButton then state.ui.spotButton:SetVisible(state.spot and spotKept~=nil) end
    end
    clearSpot = function()
        spotKept = nil
        if spotFrom then spotFrom:Destroy() end
        if spotFolder then spotFolder:Destroy() end
        spotFolder, spotFrom, spotRoot, spotMarker, spotBeam, spotTag = nil, nil, nil, nil, nil, nil
        spotText("")
        if state.spotCoverage then state.spotCoverage:Set(0) end
    end
    local function groundCandidate(x, z, root, height, params)
        local result = workspace:Raycast(Vector3.new(x, root.Position.Y + 8, z), Vector3.new(0, -32, 0), params)
        if not result or result.Normal.Y < 0.7 then return end
        local position = result.Position + Vector3.new(0, height, 0)
        if math.abs(position.Y - root.Position.Y) > 12 then return end
        -- Discard a low ceiling directly above the proposed standing point.
        if workspace:Raycast(result.Position + Vector3.new(0, 0.15, 0),
            Vector3.new(0, height + 1.8, 0), params) then return end
        return position, result.Position
    end
    local function findSpot(points, root, range, params)
        local origin = root.Position
        local ground = workspace:Raycast(origin, Vector3.new(0, -16, 0), params)
        local height = ground and math.clamp(origin.Y - ground.Position.Y, 1, 8) or 3
        if coverageAt(origin,points,range)==#points then
            local pos,floor=groundCandidate(origin.X,origin.Z,root,height,params)
            if pos and coverageAt(pos,points,range)==#points then return pos,floor,#points end
        end
        local candidates, seen, work = {}, {}, 0
        local cancelled = false
        local function consider(x, z)
            if cancelled then return end
            if not running or not state.spot or not root.Parent then cancelled = true; return end
            local key = string.format("%.1f:%.1f", x, z)
            if seen[key] then return end
            seen[key] = true
            local pos = Vector3.new(x, origin.Y, z)
            local count = coverageAt(pos, points, range)
            local distance = (pos - origin).Magnitude
            local record = {x = x, z = z, count = count, distance = distance}
            local at = #candidates + 1
            for i, old in ipairs(candidates) do
                if count > old.count or (count == old.count and distance < old.distance) then at = i; break end
            end
            if at <= 32 then
                table.insert(candidates, at, record)
                if #candidates > 32 then table.remove(candidates) end
            end
            work = work + 1
            if work % 40 == 0 then task.wait() end
        end
        consider(origin.X, origin.Z)
        local circles = {}
        local seeds = math.min(#points, 128)
        for i = 1, seeds do
            local point = points[math.floor((i - 1) * #points / seeds) + 1]
            local dy = point.Y - origin.Y
            if math.abs(dy) <= range then
                local radius = math.sqrt(math.max(0, range * range - dy * dy))
                circles[#circles + 1] = {x = point.X, z = point.Z, r = radius}
                consider(point.X, point.Z)
            end
        end
        for i = 1, #circles do
            for j = i + 1, #circles do
                if cancelled then return end
                local a, b = circleCrossings(circles[i], circles[j])
                if a then consider(a.x, a.z); consider(b.x, b.z) end
            end
        end
        if cancelled then return end
        local best, bestGround, bestCount, bestDistance = nil, nil, -1, math.huge
        for _, candidate in ipairs(candidates) do
            if not running or not state.spot then return end
            local pos, floor = groundCandidate(candidate.x, candidate.z, root, height, params)
            if pos then
                local count, distance = coverageAt(pos, points, range), (pos - origin).Magnitude
                if count > bestCount or (count == bestCount and distance < bestDistance) then
                    best, bestGround, bestCount, bestDistance = pos, floor, count, distance
                end
            end
        end
        return best, bestGround, bestCount
    end
    local function showSpot(root, floor, caption)
        if spotRoot ~= root or not spotFolder or not spotFolder.Parent then
            clearSpot()
            spotFolder = Instance.new("Folder")
            spotFolder.Name = "QustahSpotGuide"
            spotRoot = root
            spotMarker = make("Part", {Name = "BestSpot", Anchored = true, CanCollide = false,
                CanTouch = false, CanQuery = false, Size = Vector3.new(2.5, 0.15, 2.5),
                Color = Color3.fromRGB(100, 220, 180), Material = Enum.Material.Neon,
                Transparency = 0.15}, spotFolder)
            local to = make("Attachment", {}, spotMarker)
            spotFrom = make("Attachment", {Name = "QustahSpotFrom"}, root)
            spotBeam = make("Beam", {Name = "SpotLine", Attachment0 = spotFrom, Attachment1 = to,
                FaceCamera = true, Width0 = 0.18, Width1 = 0.18, LightEmission = 1,
                Color = ColorSequence.new(Color3.fromRGB(100, 220, 180)),
                Transparency = NumberSequence.new(0.2)}, spotFolder)
            local tag = make("BillboardGui", {Adornee = spotMarker, Size = UDim2.fromOffset(260, 50),
                StudsOffset = Vector3.new(0, 2.5, 0), AlwaysOnTop = true}, spotFolder)
            spotTag = make("TextLabel", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
                TextColor3 = Color3.fromRGB(160, 255, 215), TextStrokeTransparency = 0.25,
                Font = Enum.Font.GothamBold, TextSize = 13, TextWrapped = true}, tag)
            spotFolder.Parent = workspace
        end
        spotMarker.Position = floor + Vector3.new(0, 0.12, 0)
        spotTag.Text = caption
    end
    refreshSpot = function()
        if not state.spot or not running then clearSpot(); return end
        local tool, root, range = weapon()
        local world = root and worldFolder(root)
        if not tool or not world then clearSpot(); spotText("Equip a bow near a world"); return end
        local points = {}
        for spawn in pairs(spawnsByWorld[world] or {}) do points[#points + 1] = spawn.Position end
        table.sort(points,function(a,b)
            if a.X~=b.X then return a.X<b.X end
            if a.Z~=b.Z then return a.Z<b.Z end
            return a.Y<b.Y
        end)
        if #points == 0 then clearSpot(); spotText("No target spawns found"); return end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.IgnoreWater = true
        params.RespectCanCollide = true
        local excluded = {player.Character}
        for _, obj in ipairs({workspace:FindFirstChild("aimlgnore"), spotFolder}) do
            if obj then excluded[#excluded + 1] = obj end
        end
        params.FilterDescendantsInstances = excluded
        local position, floor, count = findSpot(points, root, range, params)
        if not running or not state.spot then return end
        local current, currentRoot, currentRange = weapon()
        if current ~= tool or currentRoot ~= root or currentRange ~= range or worldFolder(root) ~= world then return end
        -- The marked spot stays while nothing better is found (equal spots no longer swap as you walk towards one,
        -- since ties go to the nearest); it is recounted, as spawns come and go.
        local kept = spotKept
        if kept and kept.world == world and kept.range == range then
            local checked, checkedFloor = groundCandidate(kept.position.X,kept.position.Z,root,math.clamp(kept.position.Y-kept.floor.Y,1,8),params)
            if checked then
                local keptCount = coverageAt(checked, points, range)
                if not position or keptCount >= count then position, floor, count = checked, checkedFloor, keptCount end
            end
        end
        if not position then clearSpot(); spotText("No nearby-floor spot found"); return end
        local now = coverageAt(root.Position, points, range)
        local distance = (position - root.Position).Magnitude
        local message = string.format("<b>Current</b> %d    <b>Best</b> %d    <b>Total</b> %d\n%s%d targets · %.0f st away",now,count,#points,count>=now and "+" or "",count-now,distance)
        showSpot(root, floor, string.format("Best spot · %d targets",count))
        if state.spotCoverage then
            local oldValue,oldMax=state.spotCoverage:Get()
            local maximum=math.max(1,count,now)
            if oldMax~=maximum then state.spotCoverage:SetMax(maximum) end
            if oldValue~=now then state.spotCoverage:Set(now) end
        end
        spotKept = {world = world, range = range, position = position, floor = floor}
        spotText(message,now,count,#points,string.format("%+d targets · %.0f st away",count-now,distance))
    end
end

-- Read-only reporting infrastructure (separate scope; no gameplay controls).
do
    local service = {closed=false, debug=false, errors={}, profiles={}, connections={}, cache={}, holder=nil}
    local old = env.QustahReportingInfrastructure
    if type(old)=="table" and type(old.Close)=="function" then pcall(old.Close, old) end
    function service:Error(label, err)
        local entry={time=os.time(), module=label, message=tostring(err)}
        self.errors[#self.errors+1]=entry
        if #self.errors>50 then table.remove(self.errors,1) end
        if self.debug then warn("[Qustah reporting] "..label..": "..entry.message) end
    end
    function service:SetDebug(on) self.debug=on==true end
    function service:Run(label, fn)
        local start=os.clock()
        local ok, result=pcall(fn)
        local elapsed=(os.clock()-start)*1000
        local p=self.profiles[label] or {count=0,total=0,peak=0,errors=0}
        self.profiles[label]=p; p.count+=1; p.total+=elapsed; p.peak=math.max(p.peak,elapsed); p.last=elapsed
        if not ok then p.errors+=1; self:Error(label,result) end
        return ok,result
    end
    function service:Connect(signal, fn)
        if self.closed then return end
        local c=signal:Connect(fn); self.connections[#self.connections+1]=c; return c
    end
    function service:ClearCache()
        for _,c in ipairs(self.cacheLinks or {}) do c:Disconnect() end
        self.cacheLinks={}; table.clear(self.cache); self.holder=nil
    end
    function service:Read(name)
        if self.closed then return nil end
        local holder=player:FindFirstChild("Misc")
        if holder~=self.holder then
            self:ClearCache(); self.holder=holder
            if holder then
                self.cacheLinks={holder.ChildAdded:Connect(function(v) self.cache[v.Name]=nil end),holder.ChildRemoved:Connect(function(v) self.cache[v.Name]=nil end)}
            end
        end
        if not holder then return nil end
        local v=self.cache[name]
        if not v or v.Parent~=holder or v.Name~=name then
            v=holder:FindFirstChild(name)
            if not v or not v:IsA("ValueBase") then self.cache[name]=nil; return nil end
            self.cache[name]=v
        end
        local value=v.Value
        if type(value)=="number" and (value~=value or math.abs(value)==math.huge) then return nil end
        return value
    end
    function service:Close()
        if self.closed then return end
        self.closed=true; self:ClearCache()
        for _,c in ipairs(self.connections) do c:Disconnect() end
        table.clear(self.connections)
    end
    env.QustahReportingInfrastructure=service
end

-- Minimal Discord report: one message, edited every 60 seconds.
local HttpService = game:GetService("HttpService")
-- Discord webhooks: none are written in this file. The Reports page has a box for each (report, collection
-- report); what is typed there is saved at once to QustahTargetAssist/webhooks.json and read back on every start, so
-- no config has to be made for it.
state.webhookConfig = { main = "", chest = "" }
do
    local file = "QustahTargetAssist/webhooks.json"
    pcall(function()
        if isfile and isfile(file) then
            local saved = HttpService:JSONDecode(readfile(file))
            for _, key in ipairs({ "main", "chest" }) do
                if type(saved) == "table" and type(saved[key]) == "string" then state.webhookConfig[key] = saved[key] end
            end
        end
    end)
    function state.saveWebhooks()
        pcall(function()
            if makefolder and not (isfolder and isfolder("QustahTargetAssist")) then makefolder("QustahTargetAssist") end
            writefile(file, HttpService:JSONEncode(state.webhookConfig))
        end)
    end
end
local webhookUrl = state.webhookConfig.main
local httpRequest = (syn and syn.request) or (http and http.request) or http_request or request or (fluxus and fluxus.request)
state.ui.webhookGate={}
function state.ui.webhookReady(url)
    local id=url:match("/webhooks/(%d+)")
    return not id or os.clock()>=(state.ui.webhookGate[id] or 0)
end
function state.ui.webhookPause(url,seconds)
    local id=url:match("/webhooks/(%d+)")
    if id then state.ui.webhookGate[id]=math.max(state.ui.webhookGate[id] or 0,os.clock()+seconds) end
end
local webhookStatus = webhookUrl~="" and "Not sent yet" or "Webhook config missing"
local sendReport, grouped, webhookText -- (set below)
-- (own scope: see the 200-local note at the menu)
do
    local function numberValue(value)
        return value and (value:IsA("IntValue") or value:IsA("NumberValue")) and value or nil
    end
    local function miscValue(name)
        return env.QustahReportingInfrastructure:Read(name)
    end
    local function damageValue()
        local misc = player:FindFirstChild("Misc")
        return misc and numberValue(misc:FindFirstChild("Damage"))
    end
    -- the tracked numbers: {name, read() -> number or nil, spent currency or nil}
    local tracked = {
        {name = "Coins", read = function() return miscValue("Coins") end, currency = "Coins"},
        {name = "Crystals", read = function() return miscValue("Crystals") end, currency = "Crystals"},
        {name = "Total damage", read = function() local v = damageValue(); return v and v.Value end},
    }
    local reportStart = {clock = os.clock(), values = {}, spent = {}}
    local function snapshot()
        local values, spent = {}, {}
        for _, item in ipairs(tracked) do values[item.name] = item.read() end
        for currency, amount in pairs(hatchSpent) do spent[currency] = amount end
        return values, spent
    end
    reportStart.values, reportStart.spent = snapshot()
    grouped = function(n)
        local sign, whole, rest = string.format("%.0f",n):match("^(-?)(%d+)(.*)$")
        if not whole then return tostring(n) end
        return sign .. whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "") .. rest
    end
    local function earned(item, now, nowSpent, from)
        local a, b = from.values[item.name], now[item.name]
        if not a or not b then return nil end
        local cost = item.currency and ((nowSpent[item.currency] or 0) - (from.spent[item.currency] or 0)) or 0
        return b - a + cost
    end
    webhookText = function(message)
        webhookStatus = message
        if message:match("^Updated") then state.ui.mainLastUpdate=os.date("%H:%M:%S"); state.ui.mainLastAt=os.clock() end
        if state.ui.refreshConnection then state.ui.refreshConnection() end
    end
    local messageId, busy
    local simpleReport = false
    local function safeReportError(value)
        local result = tostring(value or "Unknown error")
        result = result:gsub("https?://[^%s\"']+", "[URL]")
        return result:sub(1, 1200)
    end
    local function reportFailure(message, detail)
        webhookText(message)
        warn("[Qustah Main Webhook] " .. message .. ": " .. safeReportError(detail))
    end
    local idFile="Qustah_report_"..player.UserId.."_"..(webhookUrl:match("/webhooks/(%d+)") or "main")..".txt"
    local function persistId()
        if type(writefile)=="function" then pcall(writefile,idFile,messageId or "") end
    end
    if type(readfile)=="function" then
        local ok,id=pcall(readfile,idFile)
        if ok and type(id)=="string" and id:match("^%d+$") then messageId=id end
    end
    local lastSignature, nextReport, avatarCache, avatarNext = nil, 0, nil, 0
    local function headerValue(response, name)
        for k,v in pairs(response.Headers or response.headers or {}) do
            if tostring(k):lower() == name:lower() then return tonumber(v) end
        end
    end
    local function bar(current, maximum, color, description)
    local pct=math.clamp(current/math.max(maximum,1)*100,0,100)
    local cfg={type="bar",data={labels={""},datasets={{data={pct},backgroundColor=color,borderRadius=8,borderSkipped=false,barThickness=18},{data={100-pct},backgroundColor="#43464e",borderRadius=8,borderSkipped=false,barThickness=18}}},options={indexAxis="y",animation=false,responsive=false,layout={padding=0},plugins={legend={display=false},tooltip={enabled=false},datalabels={display=false}},scales={x={stacked=true,display=false,min=0,max=100},y={stacked=true,display=false}}}}
    local chart="https://quickchart.io/chart?version=4&width=460&height=32&devicePixelRatio=2&backgroundColor=transparent&c="..HttpService:UrlEncode(HttpService:JSONEncode(cfg))
    return {type=12,items={{media={url=chart},description=description}}}
end

    local initialHatched = tonumber(miscValue("eggshatched"))
    local lastActivity, lastActivityAt = "Session started", os.time()
    local observed = {}
    local function observeActivity()
        local loc = player:FindFirstChild("location")
        local current = {world = loc and tostring(loc.Value), quests = tonumber(miscValue("questscompleted")), dungeons = tonumber(miscValue("dungeonscompleted")), hatched = tonumber(miscValue("eggshatched")), pets = miscValue("petdata")}
        local event
        if observed.world and current.world and observed.world ~= current.world then event = "Entered " .. current.world end
        if observed.hatched and current.hatched and current.hatched > observed.hatched then event = "Hatched " .. (current.hatched - observed.hatched) .. " pet(s)" end
        if observed.quests and current.quests and current.quests > observed.quests then
            event = "Quest completed (+" .. (current.quests - observed.quests) .. ")"
            clearAlert("questCompleted"); alert("questCompleted", "Quest Completed", event)
        end
        if observed.dungeons and current.dungeons and current.dungeons > observed.dungeons then event = "Dungeon completed" end
        if type(observed.pets) == "string" and type(current.pets) == "string" and observed.pets ~= current.pets then
            local old = {}
            for record in observed.pets:gmatch("[^=]+") do
                local id, kind, flag = record:match("^([^+]+)%+([^+]+)%+[^+]+%+([^+]+)%+")
                if id then old[id] = flag end
            end
            for record in current.pets:gmatch("[^=]+") do
                local id, kind, flag = record:match("^([^+]+)%+([^+]+)%+[^+]+%+([^+]+)%+")
                if id and flag == "s" and old[id] ~= "s" then event = "Shiny " .. kind .. " obtained" end
            end
        end
        if event then lastActivity, lastActivityAt = event, os.time() end
        for k,v in pairs(current) do observed[k] = v end
        if initialHatched == nil then initialHatched = current.hatched end
    end
    observeActivity()
    task.spawn(function()
        while running do
            task.wait(1)
            if running then pcall(observeActivity) end
        end
    end)
    local function compact(n)
        if type(n) ~= "number" then return "N/A" end
        for _, unit in ipairs({{1e12,"T"},{1e9,"B"},{1e6,"M"},{1e3,"K"}}) do
            if math.abs(n) >= unit[1] then return string.format("%.2f%s", n / unit[1], unit[2]) end
        end
        return tostring(math.floor(n))
    end
    -- Public in-server roster only. No external lookups or additional polling loop.
    local serverRoster = (function()
        local records = {}
        local function register(other, alreadyPresent)
            if other ~= player and not records[other] then
                records[other] = {since = os.clock(), partial = alreadyPresent}
            end
        end
        connect(Players.PlayerAdded, function(other) register(other, false) end)
        connect(Players.PlayerRemoving, function(other) records[other] = nil end)
        for _, other in ipairs(Players:GetPlayers()) do register(other, true) end
        local function duration(seconds)
            seconds = math.max(0, math.floor(seconds))
            if seconds >= 3600 then
                return string.format("%dh %02dm %02ds", math.floor(seconds/3600), math.floor(seconds/60)%60, seconds%60)
            end
            return string.format("%dm %02ds", math.floor(seconds/60), seconds%60)
        end
        local function movement(other, record)
            local character = other.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            if not root or not root:IsA("BasePart") or not humanoid then
                record.root, record.position = nil, nil
                return "Loading"
            end
            local position = root.Position
            local velocity = root.AssemblyLinearVelocity
            local moving = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 0.75
                or math.abs(velocity.Y) > 2
            if record.root == root and record.position then
                moving = moving or (position - record.position).Magnitude > 1.5
            end
            record.root, record.position = root, position
            if humanoid.Health <= 0 then return "Respawning" end
            return moving and "Moving" or "Still"
        end
        local function publicStats(other)
            local stats = other:FindFirstChild("leaderstats")
            if not stats then return nil end
            local values = {}
            for _, item in ipairs({{"Coins", "Coins"}, {"Crystals", "Crystals"}, {"Damage dealt", "DMG"}, {"Pets", "Pets"}}) do
                local obj = stats:FindFirstChild(item[1])
                if obj and (obj:IsA("IntValue") or obj:IsA("NumberValue") or obj:IsA("StringValue")) then
                    local n = tonumber(obj.Value)
                    if n and n == n and math.abs(n) < math.huge then
                        values[#values+1] = item[2] .. " " .. compact(n)
                    elseif obj:IsA("StringValue") and #obj.Value <= 16 and obj.Value:match("^%d[%d,%.]*[KMBT]?$" ) then
                        values[#values+1] = item[2] .. " " .. obj.Value
                    end
                end
            end
            return #values > 0 and table.concat(values, " · ") or nil
        end
        return function()
            local current = {}
            for _, other in ipairs(Players:GetPlayers()) do
                if other ~= player then
                    register(other, true)
                    current[#current+1] = other
                end
            end
            table.sort(current, function(a,b) return a.Name:lower() < b.Name:lower() end)
            if #current == 0 then return "\n\n**Other players** `None`" end
            local lines = {"\n\n**Other players** `" .. #current .. "`"}
            local now = os.clock()
            local limit = math.min(#current, 12)
            for i = 1, limit do
                local other = current[i]
                local record = records[other]
                local ok, status = pcall(movement, other, record)
                lines[#lines+1] = "`@" .. other.Name .. "` · " .. (ok and status or "Unknown") .. " · " .. (record.partial and "≥" or "") .. duration(now-record.since)
                local statsOK, stats = pcall(publicStats, other)
                if statsOK and stats then lines[#lines+1] = "-# " .. stats end
            end
            if #current > limit then lines[#lines+1] = "-# +" .. (#current-limit) .. " more players" end
            return table.concat(lines, "\n")
        end
    end)()
    sendReport = function(first)
        if busy or not running then return end
        if not state.webhook then
            if first then webhookText("Enable Webhook report first") end
            return
        end
        if os.clock() < nextReport or not state.ui.webhookReady(webhookUrl) then return end
        if webhookUrl=="" then webhookText("Webhook config missing"); return end
        if type(httpRequest) ~= "function" then webhookText("HTTP unsupported"); return end
        busy = true
        nextReport = os.clock() + 5
        local ok, err = pcall(function()
            local now, spent = snapshot()
            local elapsed = math.max(0, os.clock() - reportStart.clock)
            local function rate(item)
                local n = earned(item, now, spent, reportStart)
                return elapsed >= 60 and n and compact(n * 3600 / elapsed) or "N/A"
            end
            local raw = miscValue("petdata")
            local shiny = type(raw) == "string" and 0 or nil
            if shiny then
                for record in raw:gmatch("[^=]+") do
                    if record:match("^[^+]+%+[^+]+%+[^+]+%+s%+") then shiny += 1 end
                end
            end
            local count, hatched = tonumber(miscValue("numpets")), tonumber(miscValue("eggshatched"))
            if count == nil then
                local data = petData()
                if data then count = #data end
            end
            local capacity = 100
            local location = player:FindFirstChild("location")
            local worldName = location and tostring(location.Value) or ""
            local world = worldName:match("%d+")
            local quests = hatchStorage:FindFirstChild("Quests")
            local levels, progress, activeQuests = {}, "N/A", {}
            if quests then
                for _, q in ipairs(quests:GetChildren()) do
                    local target = q:FindFirstChild("Target")
                    local value = miscValue(q.Name)
                    if target and target:IsA("StringValue") and target.Value == worldName and type(value) == "string" then
                        local level, progressValue = value:match("^(%d+)=(.+)$")
                        level=tonumber(level)
                        if level then
                            levels[#levels+1] = math.min(10,level)
                            local done=tonumber(progressValue)
                            if level<=10 and done then activeQuests[q.Name]={level=level,done=done} end
                        end
                    end
                end
            end
            table.sort(levels)
            local quest = #levels > 0 and ("Lv. " .. levels[1] .. (#levels > 1 and levels[1] ~= levels[#levels] and ("-" .. levels[#levels]) or "")) or "N/A"
            local gui = player:FindFirstChild("PlayerGui")
            local gameGui = gui and gui:FindFirstChild("GameGui")
            local list = gameGui and gameGui:FindFirstChild("QuestList")
            local scroll = list and list:FindFirstChild("ScrollingFrame")
            local progressParts = {}
            local questInfo = gui and gui:FindFirstChild("MenuGui")
            local detail = questInfo and questInfo:FindFirstChild("QuestInfo")
            local detailMain = detail and detail:FindFirstChild("main")
            local detailFrame = detailMain and detailMain:FindFirstChild("questframe")
            for name, data in pairs(activeQuests) do
                local frame = scroll and scroll:FindFirstChild(name)
                local v = frame and frame:FindFirstChild("Progress", true)
                local desc = frame and frame:FindFirstChild("Description", true)
                local title = frame and frame:FindFirstChild("QuestName", true)
                local goal
                local matches = not title or not title:IsA("TextLabel") or tonumber(title.Text:match("(%d+)%s*$")) == data.level
                if matches then
                    if v and (v:IsA("TextLabel") or v:IsA("TextButton")) then
                        local amount = v.Text:match("/%s*([%d,]+)")
                        goal = amount and tonumber((amount:gsub(",", "")))
                    end
                    if not goal and desc and (desc:IsA("TextLabel") or desc:IsA("TextButton")) then
                        local amount = desc.Text:match("[Dd]estroy%s+([%d,]+)")
                        goal = amount and tonumber((amount:gsub(",", "")))
                    end
                end
                if not goal and detailFrame then
                    local detailName = detailFrame:FindFirstChild("name")
                    local detailDesc = detailFrame:FindFirstChild("description")
                    if detailName and detailName:IsA("TextLabel") and detailName.Text == name .. " " .. data.level
                        and detailDesc and detailDesc:IsA("TextLabel") then
                        local amount = detailDesc.Text:match("[Dd]estroy%s+([%d,]+)")
                        goal = amount and tonumber((amount:gsub(",", "")))
                    end
                end
                progressParts[#progressParts+1] = {name = name, done = data.done, goal = goal, value = tostring(data.done) .. "/" .. (goal and tostring(goal) or "?")}
            end
            table.sort(progressParts, function(a,b) return a.name < b.name end)
            local values = {}
            for _, part in ipairs(progressParts) do values[#values+1] = part.value end
            if #values > 0 then progress = table.concat(values, " | ") end
            local mode = "Idle"
            if inputError then mode = "Error"
            elseif hatchJob or state.hatch then mode = "Hatching"
            elseif (state.autoHatch or state.autoShinify) and count and count >= capacity then mode = "Inventory full"
            elseif state.auto and state.quest and questStatus:find("Start requested", 1, true) then mode = "Starting quest"
            elseif state.auto and os.clock() - lastShotAt < 5 then mode = "Farming targets"
            elseif state.auto then mode = "Waiting for target"
            elseif state.autoHatch then mode = "Waiting to hatch"
            elseif state.autoShinify then mode = "Shinify enabled" end
            local colors = { ["Farming targets"] = 0x57F287, Idle = 0xFEE75C, Hatching = 0xA78BFA, Error = 0xED4245, ["Starting quest"] = 0x5865F2, ["Inventory full"] = 0xF59E0B, ["Waiting for target"] = 0xFEE75C, ["Waiting to hatch"] = 0xA78BFA, ["Shinify enabled"] = 0xA78BFA }
            local rows = {
                {"Coins", compact(now.Coins)}, {"Crystals", compact(now.Crystals)},
                {"Damage", compact(now["Total damage"])}, {"Hatched", compact(hatched)},
                {"Pets", count and (tostring(count) .. "/" .. capacity) or "N/A"}, {"Shiny", compact(shiny)},
                {"Coins/h", rate(tracked[1])}, {"Crystals/h", rate(tracked[2])},
                {"World", world or "N/A"}, {"Quest", quest}, {"Progress", progress},
                {"Completed", compact(miscValue("questscompleted"))}, {"Equipped", compact(miscValue("numpetsequipped"))},
                {"Dungeons", compact(miscValue("dungeonscompleted"))},
                {"Uptime", string.format("%02dh %02dm", math.floor(elapsed/3600), math.floor(elapsed/60)%60)}, {"Status", mode},
            }
            local currentRows = {now.Coins, now.Crystals, now["Total damage"], hatched, count, shiny}
            local function text(content) return {type = 10, content = content} end
            local function separator() return {type = 14, divider = true, spacing = 1} end
            local heading = "# Qustāh Analytics V4\n**" .. player.DisplayName .. " (@" .. player.Name .. ")**\n-# **ARCHERY · WORLD " .. (world and string.format("%02d", tonumber(world)) or "--") .. "**"
            local header = text(heading .. "\n" .. string.rep("⠀", 34) .. "\u{200B}")
            if not avatarCache and os.clock() >= avatarNext then
            avatarNext = os.clock() + 60
            local avatarOK, avatar = pcall(function()
                local response = httpRequest({Url = "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=" .. player.UserId .. "&size=150x150&format=Png&isCircular=false", Method = "GET"})
                local result = HttpService:JSONDecode(response.Body)
                return result.data[1].imageUrl
            end)
            if avatarOK and type(avatar) == "string" and avatar:match("^https://") then
                avatarCache = avatar
            end
            end
            if avatarCache then
                header = {type = 9, components = {header}, accessory = {type = 11, media = {url = avatarCache}}}
            end
            local function signed(n)
                return type(n) == "number" and ((n > 0 and "+" or "") .. compact(n)) or "N/A"
            end
            local earnings = {}
            for i = 1, 3 do
                local label = i == 3 and "Damage" or tracked[i].name
                earnings[#earnings+1] = "**" .. label .. "** `" .. signed(earned(tracked[i], now, spent, reportStart)) .. "`"
            end
            earnings[#earnings+1] = "**Hatched** `" .. signed(hatched and initialHatched and (hatched - initialHatched)) .. "`"
            local activity = "-# **LAST ACTIVITY**\n**" .. lastActivity .. "**\n-# <t:" .. lastActivityAt .. ":R>"
            local serverInfo = (function()
                local kind = "Unknown"
                local ok, id, owner = pcall(function() return game.PrivateServerId, game.PrivateServerOwnerId end)
                if ok then
                    kind = id == "" and "Public" or (owner == 0 and "Reserved" or "Private")
                end
                local perf = env.QustahPerformance
                local fps = perf and perf.averageFPS
                local ping = perf and perf.averagePing
                local rosterOK, roster = pcall(serverRoster)
                return "## Server Information\n**Players** `" .. #Players:GetPlayers() .. " / " .. Players.MaxPlayers .. "`\n**Server type** `" .. kind .. "`\n**Average FPS / Ping** `" .. (fps and string.format("%.0f", fps) or "N/A") .. " / " .. (ping and string.format("%.0fms", ping) or "N/A") .. "`" .. (rosterOK and roster or "\n\n**Other players** `Unavailable`")
            end)()
            local totalStats = (function()
                local function fmt(v)
                    v = tonumber(v)
                    return v and grouped(v) or "N/A"
                end
                local targets = miscValue("targetsdestroyed") or miscValue("targetsbroken") or miscValue("totalTargets")
                return "## Total Statistics\n**Total Coins** `" .. fmt(now.Coins) .. "`\n**Total Crystals** `" .. fmt(now.Crystals) .. "`\n**Total Damage** `" .. fmt(now["Total damage"]) .. "`\n**Total Targets** `" .. fmt(targets) .. "`\n**Total Quests** `" .. fmt(miscValue("questscompleted")) .. "`"
            end)()
            local signature = table.concat({totalStats, serverInfo, heading, HttpService:JSONEncode(rows), HttpService:JSONEncode(currentRows), HttpService:JSONEncode(progressParts), table.concat(earnings, "\n"), activity, tostring(avatarCache)}, "\n")
            if not first and messageId and signature == lastSignature then return end
            local sections = {header, separator(), text("## Session Overview\n**Status** `" .. mode .. "`\n**Uptime** `" .. rows[15][2] .. "`\n**FPS** `" .. tostring(math.floor(env.QustahPerformance.fps or 0)) .. "`"), separator(), text("## Session Earnings\n" .. table.concat(earnings, "\n") .. "\n**Coins/h** `" .. rate(tracked[1]) .. "`\n**Crystals/h** `" .. rate(tracked[2]) .. "`")}
            table.insert(sections, 3, separator())
            table.insert(sections, 3, text(totalStats))
            if #progressParts > 0 then
                sections[#sections+1] = separator()
                sections[#sections+1] = text("## Quest Progress")
            for i, part in ipairs(progressParts) do
                if i > 6 then break end
                sections[#sections+1] = text("**" .. part.name .. "** `" .. part.value .. "`" .. (part.goal and part.goal > 0 and string.format(" · %.1f%%", math.clamp(part.done/part.goal*100,0,100)) or ""))
                if part.goal and part.goal > 0 then
                    sections[#sections+1] = bar(part.done, part.goal, "#57F287", "Quest progress")
                end
            end
            end
            sections[#sections+1] = separator()
            sections[#sections+1] = text("## Pet Storage\n**" .. (count ~= nil and (grouped(count) .. " / " .. capacity .. string.format(" · %.1f%%", count / capacity * 100)) or ("? / " .. capacity .. " · Waiting for inventory data")) .. "**")
            if count ~= nil then
                sections[#sections+1] = bar(count, capacity, "#38BDF8", "Pet storage")
            end
            sections[#sections+1] = separator()
            sections[#sections+1] = text(serverInfo)
            sections[#sections+1] = separator()
            sections[#sections+1] = text(activity .. "\n-# Last updated <t:" .. os.time() .. ":R> · Refresh 5s")
            local payload = {flags = 32768, components = {{type = 17, accent_color = colors[mode], components = sections}}, allowed_mentions = {parse = {}}}
            if not messageId then
                payload.username = "҂ ᆺ ~"
                payload.avatar_url = "https://media.discordapp.net/attachments/1531647971760803885/1580898764472979497/A50EFEAF-78CB-40D1-B066-17CA9AC4AF0A.jpg?"
            end
            local function removeMedia()
                local safeSections = {}
                for _, component in ipairs(sections) do
                    if component.type == 9 then
                        for _, child in ipairs(component.components or {}) do
                            safeSections[#safeSections+1] = child
                        end
                    elseif component.type ~= 12 then
                        safeSections[#safeSections+1] = component
                    end
                end
                payload.components[1].components = safeSections
            end
            if simpleReport then removeMedia() end
            local url = messageId and (webhookUrl .. "/messages/" .. messageId .. "?with_components=true") or (webhookUrl .. "?wait=true&with_components=true")
            for attempt = 1, 3 do
                local response = httpRequest({Url = url, Method = messageId and "PATCH" or "POST", Headers = {["Content-Type"] = "application/json"}, Body = HttpService:JSONEncode(payload)})
                local code = tonumber(response.StatusCode or response.Status)
                if code == 429 then
                    local decodedOK, decoded = pcall(HttpService.JSONDecode, HttpService, response.Body or "")
                    local retry = math.max(headerValue(response, "Retry-After") or 0, headerValue(response, "X-RateLimit-Reset-After") or 0, decodedOK and type(decoded) == "table" and tonumber(decoded.retry_after) or 0)
                    nextReport = os.clock() + math.max(5, retry + 0.5)
                    state.ui.webhookPause(webhookUrl,math.max(5,retry+0.5))
                    webhookText("Rate limited; waiting")
                    return
                elseif code and code >= 200 and code < 300 then
                    if not messageId then
                        messageId = HttpService:JSONDecode(response.Body).id
                        if not messageId then error("Missing message ID") end
                        persistId()
                    end
                    if headerValue(response, "X-RateLimit-Remaining") == 0 then
                        nextReport = math.max(nextReport, os.clock() + (headerValue(response, "X-RateLimit-Reset-After") or 5) + 0.5)
                    end
                    lastSignature = signature
                    webhookText((simpleReport and "Updated (text only) " or "Updated ") .. os.date("%H:%M"))
                    return
                elseif code == 400 and not simpleReport then
                    warn("[Qustah Main Webhook] Components rejected; retrying without images: " .. safeReportError(response.Body))
                    simpleReport = true
                    removeMedia()
                elseif code==404 and messageId then
                    messageId=nil; persistId(); lastSignature=nil; nextReport=os.clock()+5
                    webhookText("Message missing; recreating"); return
                else
                    nextReport = os.clock() + ((code == 401 or code == 403 or code == 404) and 300 or 30)
                    local reason = code == 401 and "Invalid webhook token"
                        or code == 403 and "Webhook forbidden"
                        or code == 404 and "Main webhook not found"
                        or "HTTP " .. tostring(code)
                    reportFailure(reason, response.Body)
                    return
                end
            end
            webhookText("Rate limited")
        end)
        busy = false
        if not ok then
            nextReport = os.clock() + 30
            reportFailure("Report failed", err)
        end
    end
    task.spawn(function()
        while running do
            if state.webhook then sendReport(false) end
            task.wait(1)
        end
    end)
end

-- Alerts: sent at once, each kind once until it clears (a shot after "no shots", a free pet slot after
-- "storage full", the balance under the goal again...). Optional mention: your Discord user ID.
local mentionId = ""
local crystalGoal = 0
alert = function(kind, title, description, wait)
    if not state.webhook or webhookUrl=="" or alerted[kind] or type(httpRequest) ~= "function" then return end
    alerted[kind] = true
    local mention = mentionId:match("^%d+$") and ("<@" .. mentionId .. ">") or nil
    local body = HttpService:JSONEncode({
        username = "҂ ᆺ ~", avatar_url = "https://media.discordapp.net/attachments/1531647971760803885/1580898764472979497/A50EFEAF-78CB-40D1-B066-17CA9AC4AF0A.jpg?",
        content = mention,
        allowed_mentions = {users = mention and {mentionId} or {}},
        embeds = {{title = title, description = tostring(description):sub(1, 3900), color = 0xE05050,
            footer = {text = os.date("%H:%M:%S")}}},
    })
    local function post()
        local ok, response = pcall(httpRequest, {Url = webhookUrl, Method = "POST",
            Headers = {["Content-Type"] = "application/json"}, Body = body})
        local code=ok and type(response)=="table" and tonumber(response.StatusCode or response.Status)
        if code==429 then
            local good,data=pcall(HttpService.JSONDecode,HttpService,response.Body or "")
            local retry=good and type(data)=="table" and tonumber(data.retry_after) or 5
            task.wait(math.max(5,retry or 5)+0.5)
            if running and state.webhook then
                ok,response=pcall(httpRequest,{Url=webhookUrl,Method="POST",Headers={["Content-Type"]="application/json"},Body=body})
                code=ok and type(response)=="table" and tonumber(response.StatusCode or response.Status)
            end
        end
        if not code or code<200 or code>=300 then
            alerted[kind]=nil; webhookText("Alert failed: "..tostring(code or "request error"))
        end
    end
    -- (on unload the request is made before returning: the script's threads end with it)
    if wait then post() else task.spawn(post) end
end
-- kicked or disconnected: Roblox shows its error prompt
connect(GuiService.ErrorMessageChanged, function(message)
    if type(message) == "string" and message ~= "" then
        alert("kicked", "Disconnected from the game", message, true)
    end
end)
task.spawn(function()
    local lastDamage,lastGain,wasActive=nil,os.clock(),false
    while running do
        local damage=tonumber(env.QustahReportingInfrastructure:Read("Damage"))
        local active=state.auto and not state.chestTrip and not (uiWindow and uiWindow.visible)
        if not active or not wasActive or damage==nil then
            lastGain=os.clock(); clearAlert("noProgress")
        elseif lastDamage~=nil and damage>lastDamage then
            if alerted.noProgress then postLine("Farm resumed · damage increasing") end
            lastGain=os.clock(); clearAlert("noProgress")
        elseif lastDamage~=nil and damage<lastDamage then
            lastGain=os.clock(); clearAlert("noProgress")
        elseif damage~=nil and lastDamage~=nil and os.clock()-lastGain>=60 and os.clock()-lastShotAt<60 then
            alert("noProgress","No damage increase for 60 seconds","Auto Aim/Fire is sending input, but the local damage counter is not increasing.")
        end
        lastDamage,wasActive=damage,active
        -- no shots for 60 seconds while auto fire is on
        if state.auto and os.clock() - lastShotAt >= 60 then
            alert("noShots", "No shots for 60 seconds", "Auto aim + fire is on but nothing was shot.\nStatus: " .. status)
        elseif not state.auto or os.clock() - lastShotAt < 60 then
            clearAlert("noShots")
        end
        -- the crystal goal
        local crystals = balanceValue("Crystals")
        if crystalGoal > 0 and crystals and crystals.Value >= crystalGoal then
            alert("goal", "Crystal goal reached", string.format("Crystals: %s (goal %s)", grouped(crystals.Value), grouped(crystalGoal)))
        elseif crystals and crystals.Value < crystalGoal then
            clearAlert("goal")
        end
        task.wait(10)
    end
end)

-- Auto shinify, as the game's Shinify button does it (GuiScript: ClientEvent:FireServer("shinifypet", petnum)
-- once the pet has 10 non-shiny of its kind). A kind is shinified when you have 10 or more non-shiny ones that
-- are not equipped (your equipped pets are never picked, nor counted); "Only these" limits the kinds and
-- "Never these" (Dragon by default) leaves kinds out. After
-- each request the script waits for your pet data to change; if it does not within 10 seconds, auto shinify
-- switches off and an alert says so. Each shinify is posted to Discord.
local shinifyOnly = {} -- kind names (lower case) -> true; empty = every kind
local shinifyNever = {dragon = true} -- kind names (lower case) never shinified (the "Never these pets" box)
local shinifyStatus = "OFF"
local shinifyLabel
local shinifyCount = 0
-- (own scope: see the 200-local note at the menu)
do
    local function shinifyText(message)
        shinifyStatus = message
        local display=message=="OFF" and "" or message
        state.ui.label(shinifyLabel,display)
    end
    -- the ids of your equipped pets (GetEquippedPets: ids, or pet records)
    local function equippedIds()
        local ids = {}
        local api = pets()
        local ok, list = false, nil
        if api and type(api.GetEquippedPets) == "function" then ok, list = pcall(api.GetEquippedPets, player) end
        if ok and type(list) == "table" then
            for _, item in pairs(list) do
                if type(item) == "number" then ids[item] = true
                elseif type(item) == "table" and type(item[1]) == "number" then ids[item[1]] = true end
            end
        end
        return ids, ok and type(list) == "table"
    end
    local pending
    local function counts(data, kind)
        local normal, shiny, ids = 0, 0, {}
        for _,p in ipairs(data) do
            if type(p)=="table" and p[2]==kind then
                if p[4]=="s" then shiny+=1; ids[p[1]]=true else normal+=1 end
            end
        end
        return normal, shiny, ids
    end
    local function confirmPending(data)
        if not pending or not data then return false end
        local normal, shiny, ids = counts(data,pending.kind)
        if (ids[pending.id] and not pending.oldIds[pending.id]) or (normal <= pending.normal-10 and shiny > pending.shiny) then
            shinifyCount += 1
            shinifyText(string.format("Shinified %s (%d so far)",pending.kind,shinifyCount))
            postLine(string.format("Shinified **%s** | shiny now: %d",pending.kind,shiny))
            pending=nil; clearAlert("shinify"); return true
        end
        shinifyText("Awaiting confirmation: "..pending.kind.." | no duplicate request")
        if os.clock()-pending.started >= 60 then
            alert("shinify","Shinify confirmation pending","No confirmed inventory change. No duplicate craft will be sent in this session.")
        end
        return false
    end
    local function shinifyStep()
        local data = petData()
        if pending then confirmPending(data); return end
        if not data then shinifyText("Pet data unavailable"); return end
        local equipped, known = equippedIds()
        if not known then shinifyText("Equipped pets unknown: not shinifying (to keep them safe)"); return end
        local groups = {}
        for _, pet in ipairs(data) do
            if type(pet) == "table" and type(pet[1]) == "number" and type(pet[2]) == "string" and pet[4] ~= "s"
                and not equipped[pet[1]] and not shinifyNever[pet[2]:lower()]
                and (next(shinifyOnly) == nil or shinifyOnly[pet[2]:lower()]) then
                local group = groups[pet[2]]
                if not group then group = {}; groups[pet[2]] = group end
                group[#group + 1] = pet[1]
            end
        end
        local kind, ids
        for name, list in pairs(groups) do
            if #list >= 10 and (not kind or #list > #ids) then kind, ids = name, list end
        end
        if not kind then shinifyText("Waiting: no kind has 10 non-shiny (unequipped) yet"); return end
        local remote = hatchStorage:FindFirstChild("ClientEvent")
        if not remote or not remote:IsA("RemoteEvent") then shinifyText("ClientEvent missing: stopped"); state.autoShinify = false; updateButtons(); return end
        local normal, shiny, oldIds = counts(data,kind)
        pending={kind=kind,id=ids[1],normal=normal,shiny=shiny,oldIds=oldIds,started=os.clock()}
        local ok, err = pcall(function() remote:FireServer("shinifypet", ids[1]) end)
        if not ok then shinifyText("Request uncertain: "..tostring(err)); return end
        shinifyText("Shinifying " .. kind .. "...")
        local deadline=os.clock()+10
        repeat
            task.wait(0.5)
            if not running then return end
            if confirmPending(petData()) then return end
        until os.clock() >= deadline
        shinifyText("Response delayed; checking inventory without resending")
    end
    task.spawn(function()
        while running do
            if state.autoShinify then
                local ok, err = env.QustahWatchdog:Call("Auto shinify",shinifyStep)
                if not ok then shinifyText("Error: " .. tostring(err)) end
                task.wait(2)
            else
                task.wait(1)
            end
        end
    end)
end

-- Nearby player alerts remain separate from the live roster in the main report.
local nearDistance = 50
state.wallbangNearDistance=50
-- (own scope: see the 200-local note at the menu)
do
    local function playerName(other)
        return other.DisplayName ~= other.Name and (other.DisplayName .. " (@" .. other.Name .. ")") or ("@" .. other.Name)
    end
    postLine = function(line)
        if not state.webhook or webhookUrl=="" or type(httpRequest) ~= "function" then return end
        local body = HttpService:JSONEncode({username = "҂ ᆺ ~", avatar_url = "https://media.discordapp.net/attachments/1531647971760803885/1580898764472979497/A50EFEAF-78CB-40D1-B066-17CA9AC4AF0A.jpg?", content = line,
            allowed_mentions = {parse = {}}})
        task.spawn(function()
            pcall(httpRequest, {Url = webhookUrl, Method = "POST", Headers = {["Content-Type"] = "application/json"}, Body = body})
        end)
    end
    connect(Players.PlayerRemoving, function(other)
        if other == player then return end
        clearAlert("near:" .. other.UserId)
    end)
    task.spawn(function()
        while running do
            local character = player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if state.nearAlerts and root then
                for _, other in ipairs(Players:GetPlayers()) do
                    if other ~= player then
                        local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
                        local distance = theirs and (theirs.Position - root.Position).Magnitude
                        local kind = "near:" .. other.UserId
                        if distance and distance <= nearDistance then
                            alert(kind, "Someone is near you", string.format("%s is %.0f studs away.", playerName(other), distance))
                        elseif not distance or distance > nearDistance * 1.2 then
                            -- (a little farther than the distance before it counts as gone: no repeats at the edge)
                            clearAlert(kind)
                        end
                    end
                end
            end
            task.wait(2)
        end
    end)
end

-- Auto hatch: whenever the selected egg's currency covers a whole batch plus the reserve you keep, a batch of
-- the selected size starts (the same as switching "Open selected amount" on). It waits while the pet storage is
-- full, and switches itself off when a batch fails (an alert says so).
do
    local function autoHatchCheck()
        if state.autoHatch and not state.hatch and not hatchJob then
            local eggs = hatchStorage:FindFirstChild("Eggs")
            local price, currency = eggPrice(eggs and eggs:FindFirstChild(selectedEgg))
            local balance = currency and balanceValue(currency)
            if not price then
                hatchText("Auto hatch: the selected egg is not on offer")
            elseif not balance then
                hatchText("Auto hatch: your " .. currency:lower() .. " balance is not visible to the script")
            elseif balance.Value >= hatchReserve + price * hatchAmount then
                local slots = freePetSlots()
                if slots and slots > 0 then
                    clearAlert("storage")
                    resetHatch(true)
                    updateButtons()
                elseif slots then
                    hatchText("Auto hatch: pet storage full, waiting")
                end
            else
                hatchText(string.format("Auto hatch: waiting for %s %s (batch %s + reserve %s)",
                    grouped(hatchReserve + price * hatchAmount), currency:lower(), grouped(price * hatchAmount), grouped(hatchReserve)))
            end
        end
    end
    local queued, lastCheck = false, -math.huge
    local function checkSoon()
        if queued or not running or not state.autoHatch or state.hatch or hatchJob then return end
        queued = true
        task.delay(math.max(0,0.2-(os.clock()-lastCheck)),function()
            queued = false
            if not running then return end
            lastCheck=os.clock()
            local ok, err = env.QustahWatchdog:Call("Auto hatch",autoHatchCheck)
            if not ok then hatchText("Auto hatch check: "..tostring(err)) end
        end)
    end
    local watched = {}
    local function refreshWatches()
        local misc=player:FindFirstChild("Misc")
        local wanted={}
        for _,name in ipairs({"Coins","Crystals"}) do local v=balanceValue(name); if v then wanted[v]=true end end
        if misc then for _,name in ipairs({"petdata","numpets"}) do local v=misc:FindFirstChild(name); if v and v:IsA("ValueBase") then wanted[v]=true end end end
        for v,c in pairs(watched) do if not wanted[v] then c:Disconnect(); watched[v]=nil end end
        for v in pairs(wanted) do if not watched[v] then watched[v]=v:GetPropertyChangedSignal("Value"):Connect(checkSoon) end end
    end
    task.spawn(function()
        while running do
            refreshWatches(); checkSoon(); task.wait(2)
        end
        for _,c in pairs(watched) do c:Disconnect() end
    end)
end

-- DIAMOND TP BEGIN: independent movement only; existing targeting/input/hooks are unchanged.
do
    local enabled, metallicEnabled = false, false
    local soloOnly = true
    local function hasOtherPlayers()
        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= player then return true end
        end
        return false
    end
    local function selected(kind)
        return (kind == "Diamond" and enabled) or
            ((kind == "Metallic" or kind == "Metallic Gold") and metallicEnabled)
    end
    local trip, label, lastWorld, diamondToggle, metallicToggle
    local visited = setmetatable({}, {__mode = "k"})
    local function show(message)
        local display=message
        if message=="OFF" or message=="Returned to saved position" or message=="Waiting for a verified selected target" then display=""
        elseif message=="Waiting for Auto aim + fire" then display="Auto Fire required"
        elseif message=="Rare target queued | Waiting for collection" then display="Queued"
        elseif message=="Paused | Other player in server" then display="Multiplayer pause"
        elseif message:match("^At ") then display=(message:match("^At (.-) |") or message).." target" end
        state.ui.label(label,display)
    end
    -- Observed palettes, indexed by the five numbered rings.
    local palettes = {
        Normal = {"FFFFFF", "000000", "FFFFFF", "FF0600", "FFB000"},
        Gold = {"EFB838", "533E12", "F1C35F", "B87B00", "FFD500"},
        Diamond = {"37D1EF", "114853", "5ED9F1", "0099B8", "00D5FF"},
    }
    local function classifyTarget(model)
        if not model or not model:IsA("Model") then return nil end
        local colors, material, center = {}, nil, nil
        for i = 1, 5 do
            local part = model:FindFirstChild(tostring(i), true)
            if not part or not part:IsA("MeshPart") then return nil end
            if not part.MeshId:match("2758805922$") then return nil end
            if part.Material ~= Enum.Material.SmoothPlastic and part.Material ~= Enum.Material.DiamondPlate then return nil end
            if material and material ~= part.Material then return nil end
            material = part.Material
            colors[i] = part.Color:ToHex():upper()
            if i == 5 then center = part end
        end
        for name, palette in pairs(palettes) do
            local matches = true
            for i = 1, 5 do
                if colors[i] ~= palette[i] then matches = false; break end
            end
            if matches then
                -- Metallic Diamond was not observed; do not assume it exists.
                if material == Enum.Material.DiamondPlate then
                    if name == "Diamond" then return nil end
                    return name == "Normal" and "Metallic" or "Metallic Gold", center
                end
                return name, center
            end
        end
    end
    local function hitpoints(model)
        local ref = model:FindFirstChild("targetref", true)
        local spawn = ref and ref:IsA("ObjectValue") and ref.Value
        local hp = spawn and spawn:FindFirstChild("hitpoints")
        if hp and (hp:IsA("IntValue") or hp:IsA("NumberValue")) then return hp end
    end
    local function livingRoot()
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if humanoid and humanoid.Health > 0 and root then return root end
    end
    diamondReturn = function()
        local previous = trip
        trip = nil
        if not previous then return end
        -- Do not send a newly respawned character to the old character's saved position.
        if previous.root == livingRoot() and previous.root.Parent and player:FindFirstChild("location")
            and player.location.Value==previous.world then
            local ok, err = pcall(function()
                previous.root.CFrame = previous.saved
                previous.root.AssemblyLinearVelocity = Vector3.zero
                previous.root.AssemblyAngularVelocity = Vector3.zero
            end)
            show(ok and "Returned to saved position" or ("Return failed: " .. tostring(err)))
        else show("Trip ended: character changed") end
    end
    local function step()
        -- Publish rare-target demand even while the shared collection movement is busy.
        -- Only one system may actually move the character at a time.
        state.rarePriority = trip ~= nil
        if trip and state.chestTrip then return end
        local root = livingRoot()
        local location = player:FindFirstChild("location")
        local worldName = location and location:IsA("StringValue") and location.Value
        if not worldName or not worldName:match("^World%d+$") then worldName = nil end
        if not worldName and trip then diamondReturn() end
        if worldName ~= lastWorld then
            if state.ui.rareCounts then state.ui.rareCounts() end
            -- A real world transfer must not teleport the player back across worlds.
            if trip then trip=nil; show("Trip ended: world changed") end
            table.clear(visited)
            lastWorld = worldName
        end
        if soloOnly and hasOtherPlayers() then
            if trip then diamondReturn() end
            if enabled or metallicEnabled then show("Paused | Other player in server") end
            return
        end
        if trip then
            local hp = hitpoints(trip.model)
            if not selected(trip.kind) or not state.auto or not root or root ~= trip.root
                or not trip.model.Parent or not trip.part.Parent
                or classifyTarget(trip.model) ~= trip.kind
                or (hp and hp.Value <= 0) or os.clock() >= trip.deadline then
                diamondReturn()
            else
                show(string.format("At %s | return in %.1fs max", trip.kind, math.max(0, trip.deadline - os.clock())))
            end
            return
        end
        if not enabled and not metallicEnabled then if state.ui.rareCounts then state.ui.rareCounts() end; return end
        if not state.auto then if state.ui.rareCounts then state.ui.rareCounts() end; show("Waiting for Auto aim + fire"); return end
        if not root then show("Waiting for character"); return end
        local world = worldName and workspace:FindFirstChild(worldName)
        if not world then show("Waiting for current world targets"); return end
        local chosen, chosenPart, chosenKind
        local diamondCount,metallicCount=0,0
        for _, model in ipairs(world:GetChildren()) do
            if model.Name == "target" then
                local kind, part = classifyTarget(model)
                local hp = hitpoints(model)
                if kind and (not hp or hp.Value>0) then
                    if kind=="Diamond" then diamondCount=diamondCount+1
                    elseif kind=="Metallic" or kind=="Metallic Gold" then metallicCount=metallicCount+1 end
                end
                if not kind or (hp and hp.Value <= 0) then
                    visited[model] = nil
                elseif selected(kind) and visited[model] ~= kind then
                    if not chosen then chosen, chosenPart, chosenKind = model, part, kind end
                end
            end
        end
        if state.ui.rareCounts then state.ui.rareCounts(diamondCount,metallicCount) end
        if not chosen then show("Waiting for a verified selected target"); return end
        state.rarePriority = true
        if state.chestTrip then
            show("Rare target queued | Waiting for collection")
            return
        end
        local saved = root.CFrame
        local away = saved.Position - chosenPart.Position
        -- Five studs away on the side the player came from; no camera or Mouse edits.
        if away.Magnitude < 0.001 then away = -chosenPart.CFrame.LookVector end
        local destination = chosenPart.Position + away.Unit * 5
        trip = {root = root, saved = saved, model = chosen, part = chosenPart, kind = chosenKind, world = worldName, deadline = os.clock() + 6}
        root.CFrame = CFrame.new(destination) * saved.Rotation
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        visited[chosen] = chosenKind
        show("At " .. chosenKind .. " | returns on target death/removal or after 6s")
    end
    setupDiamondCard = function(card)
        diamondToggle=card:Toggle({Title = "Diamond", Flag = "diamondTargetTP", Default = false, Bindable = false,
            Desc = "Current world; requires Auto Fire.",
            Callback = function(on)
                enabled = on == true
                if trip and not selected(trip.kind) then diamondReturn() end
                if not enabled and not metallicEnabled then show("OFF") end
            end})
        metallicToggle=card:Toggle({Title = "Metallic", Flag = "metallicTargetTP", Default = false, Bindable = false,
            Desc = "Includes Metallic Gold.",
            Callback = function(on)
                metallicEnabled = on == true
                if trip and not selected(trip.kind) then diamondReturn() end
                if not enabled and not metallicEnabled then show("OFF") end
            end})
        card:Toggle({Title = "Solo server only", Flag = "rareTPSoloOnly", Default = true, Bindable = false,
            Desc = "Pause when other players join.",
            Callback = function(on)
                soloOnly = on == true
                if soloOnly and hasOtherPlayers() then
                    if trip then diamondReturn() end
                    if enabled or metallicEnabled then show("Paused | Other player in server") end
                end
            end})
        local counts=card:Row({Widths={1,1}})
        local d=counts:Group({Title="Diamond"}):Label({Text="—"})
        local m=counts:Group({Title="Metallic"}):Label({Text="—"})
        for _,metric in ipairs({d,m}) do
            metric.Row.Font=Enum.Font.GothamMedium; metric.Row.TextSize=16
            metric.Row.TextXAlignment=Enum.TextXAlignment.Center; metric:SetColor("accent")
        end
        state.ui.rareCounts=function(a,b) state.ui.label(d,tostring(a or "—")); state.ui.label(m,tostring(b or "—")) end
        label = card:Label({Text = ""})
        state.ui.label(label,"")
    end
    task.spawn(function()
        while running do
            local ok, err = pcall(step)
            if not ok then
                enabled, metallicEnabled = false, false
                if diamondToggle then diamondToggle:Set(false,true) end
                if metallicToggle then metallicToggle:Set(false,true) end
                diamondReturn()
                state.rarePriority = false
                show("Target TP stopped: " .. tostring(err))
            end
            task.wait(0.2)
        end
    end)
end
-- DIAMOND TP END

uiWindow = Lib:CreateWindow({
    Title = "Qustāh", Version = "V4", Folder = "QustahTargetAssist",
    Size = Vector2.new(800, 525), DockSide = "Side", PageTabs = "Sidebar",
    Blur = true, BlurSize = 20, Texture = "Marble", EdgeGradient = false,
    BackgroundTransparency = 0.05, ToggleKey = Enum.KeyCode.KeypadEight,
    ResetButtons = false, OnClose = stop,
})
gui = uiWindow.gui
gui.DisplayOrder = 1000
local overlayOrder = gui.DisplayOrder - 1
blackGui = make("ScreenGui", {Name = "TargetBlackScreen", ResetOnSpawn = false,
    IgnoreGuiInset = true, DisplayOrder = overlayOrder, Enabled = state.black}, parent)
make("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
    BorderSizePixel = 0, Active = false}, blackGui)
make("TextLabel", {Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 1, -28),
    BackgroundTransparency = 1, Text = "Black screen: F4 to restore | F8 to unload",
    TextColor3 = Color3.fromRGB(125, 125, 125), TextSize = 12, Font = Enum.Font.Gotham}, blackGui)

local labels = {
    auto = "Auto Aim/Fire", quest = "Auto Quest", background = "Background shooting", silent = "Silent Aim", webhook = "Main report", autoHatch = "Auto hatch", autoShinify = "Auto Shinify", passThrough = "Wallbang",
    nearAlerts = "Nearby player", wallbangNearStop = "Pause near players",
    projectile = "Projectile Speed",
    rate = "+30% Fire Rate", arrows = "Infinite Arrows", lucky = "Lucky Eggs",
    black = "Black Screen", fps = "FPS Booster", idle = "Anti-idle", hatch = "Open batch", spot = "Best spot guide",
}
updateButtons = function()
    for key, element in pairs(buttons) do element:Set(state[key], true) end
end
local function option(card, key, desc)
    local element = card:Toggle({Title = labels[key], Desc = desc,
        Flag = key, Default = state[key], Bindable = key == "auto",
        Bind = key == "auto" and Enum.KeyCode.KeypadFive or nil,
        Callback = function(on)
            state[key] = on == true
            if key == "auto" and state.auto then lastShotAt = os.clock() end
            if key == "auto" and not state.auto then
                aiming = nil; release(); freeCursor()
            end
            if key == "silent" and on and not silentReady() then
                state.silent = false
                task.defer(updateButtons)
                text("Silent aim unavailable: " .. tostring(silentProblem))
            end
            if key == "silent" then aiming = nil; freeCursor() end
            if key == "black" then blackGui.Enabled = state.black end
            if key == "fps" then setFPS(state.fps) end
            if key == "hatch" then resetHatch(on) end
            if key == "spot" then
                if not on then clearSpot() else spotText("Calculating...") end
            end
            if key == "passThrough" and not on then restorePassable() end
            if key == "webhook" and state.ui.refreshConnection then state.ui.refreshConnection() end
            applyFlags()
        end,
    })
    buttons[key] = element
    return element
end
-- (the menu is built in its own scope: a Luau function, the main chunk too, holds at most 200 locals)
do
    local function buildUI()
    -- Layout, as in Qustah Minigames: a tab per area with its pages in the sidebar, cards in two columns, a short
    -- live status in each card's title row, and tabs inside the busier cards.
    -- RichText colours need explicit refresh; normal elements already use Theme.bind.
    local function themeHex(role)
        local theme = Lib.Theme
        if theme and type(theme.get) == "function" then
            local ok, color = pcall(theme.get, role)
            if ok and typeof(color) == "Color3" then
                return "#" .. color:ToHex()
            end
        end
        return ({success="#57F287", danger="#FF5C5C", muted="#9CA3AF", accent="#E6BA9A"})[role] or "#9CA3AF"
    end
    local function themeDot(role)
        return '<font color="' .. themeHex(role) .. '">●</font>'
    end
    local function onThemeChanged(callback)
        if Lib.Theme and type(Lib.Theme.onChange) == "function" then
            uiWindow.maid:give(Lib.Theme.onChange(callback))
        end
    end
    local function addCardDivider(card)
        if not card or card._qustahDivider then return end
        -- Use the UI library's native divider: scale-based width and normal card layout.
        if type(card.Divider) ~= "function" then return end
        local ok, divider = pcall(function() return card:Divider() end)
        if not ok or not divider then return end
        card._qustahDivider = divider
        local holder = divider.Row
        if not holder then return end
        -- Preserve theme binding, collapse behavior and automatic sizing.
        holder.Size = UDim2.new(1, 0, 0, 5)
        for _, line in ipairs(holder:GetChildren()) do
            if line:IsA("Frame") then
                line.AnchorPoint = Vector2.new(0, 0.5)
                line.Position = UDim2.new(0, 0, 0.5, 0)
                line.Size = UDim2.new(1, 0, 0, 1)
                line.BorderSizePixel = 0
                line.BackgroundTransparency = 0.45
            end
        end
    end
    -- A small invisible row adds breathing room below tracker headings.
    local function addHeaderGap(card)
        if not card.body or type(card._order) ~= "function" then return end
        local gap = Instance.new("Frame")
        gap.Name = "HeaderGap"
        gap.BackgroundTransparency = 1
        gap.BorderSizePixel = 0
        gap.Size = UDim2.new(1, 0, 0, 1)
        gap.LayoutOrder = card:_order()
        gap.Parent = card.body
    end
    do -- (each tab in its own scope)
    local farmTab = uiWindow:Tab({Title = "Farm"})
    local page = farmTab:Page("Shooting", {Compact = false})
    do -- Read-only overview across every world, independent of the selected farming world.
        local overview = farmTab:Page("Quests", {Compact = false})
        local worldLabels, worldHeaders, worldSlots, worldElements = {}, {}, {}, {}
        local worldCards = {
            {Name = "World1", Side = "Left", Title = "World 1"},
            {Name = "World2", Side = "Right", Title = "World 2"},
            {Name = "World3", Side = "Left", Title = "World 3"},
            {Name = "World4", Side = "Right", Title = "World 4"},
            {Name = "World5", Side = "Left", Title = "World 5"},
        }
        for _, info in ipairs(worldCards) do
            local card = overview:Card({Title = info.Title, Side = info.Side, Icon = "list-checks"})
            worldLabels[info.Name] = card:Label({Text = "Waiting for quest data..."})
            worldElements[info.Name]=card; worldSlots[info.Name]={}
            if type(card.HeaderText)=="function" then worldHeaders[info.Name]=card:HeaderText({Text="—"}) end
        end
        local summary=overview:Card({Title="Quest Summary",Side="Right",Icon="list-checks"})
        local summaryLabel=summary:Label({Text="Waiting for quest data..."})
        local summaryBar=type(summary.Progress)=="function" and summary:Progress({Title="Completed chains",Value=0,Max=1,Color="accent"})
        local dirty, structureDirty, watched, observedQuests, observedMisc = true, true, {}, nil, nil
        local function unwatch()
            for _,c in ipairs(watched) do c:Disconnect() end
            table.clear(watched)
        end
        uiWindow.maid:give(unwatch)
        local function mark() dirty = true end
        local function markStructure() dirty = true; structureDirty = true end
        local function watch(signal, fn) watched[#watched+1] = signal:Connect(fn or mark) end
        local function refreshQuestOverview()
            local quests = game:GetService("ReplicatedStorage"):FindFirstChild("Quests")
            local misc = player:FindFirstChild("Misc")
            if quests ~= observedQuests or misc ~= observedMisc then markStructure() end
            if not dirty then return end
            if structureDirty then
                unwatch(); observedQuests, observedMisc = quests, misc
                if quests then
                    watch(quests.DescendantAdded,markStructure); watch(quests.DescendantRemoving,markStructure)
                    for _,q in ipairs(quests:GetChildren()) do
                        local target=q:FindFirstChild("Target")
                        if target and target:IsA("StringValue") then watch(target:GetPropertyChangedSignal("Value")) end
                        if misc then
                            local v=misc:FindFirstChild(q.Name)
                            if v and v:IsA("StringValue") then watch(v:GetPropertyChangedSignal("Value")) end
                        end
                    end
                end
                if misc then watch(misc.ChildAdded,markStructure); watch(misc.ChildRemoved,markStructure) end
                structureDirty = false
            end
            local grouped, doneByWorld, knownByWorld = {}, {}, {}
            local totalDone,totalChains,totalKnown=0,0,0
            for name in pairs(worldLabels) do grouped[name] = {}; doneByWorld[name]=0; knownByWorld[name]=0 end
            if quests and misc then
                local list = quests:GetChildren()
                table.sort(list, function(a, b) return a.Name < b.Name end)
                for _, quest in ipairs(list) do
                    local target = quest:FindFirstChild("Target")
                    local world = target and target:IsA("StringValue") and target.Value
                    if grouped[world] then
                        local object = misc:FindFirstChild(quest.Name)
                        local raw = object and object:IsA("StringValue") and object.Value
                        local stage, progress
                        if raw then stage, progress = raw:match("^(%d+)=(.+)$") end
                        local role = "muted"
                        local level = tonumber(stage)
                        if level and level<1 then level=nil end
                        local complete=state.ui.questComplete(level,progress)
                        totalChains=totalChains+1
                        if level then knownByWorld[world]=knownByWorld[world]+1; totalKnown=totalKnown+1 end
                        if complete then
                            role = "success"
                            doneByWorld[world]=doneByWorld[world]+1; totalDone=totalDone+1
                        elseif level then
                            role = "danger"
                        end
                        grouped[world][#grouped[world] + 1] = {name=quest.Name, level=level,role=role}
                    end
                end
            end
            for name, element in pairs(worldLabels) do
                local rows=grouped[name]
                state.ui.label(element,(not quests or not misc) and "Waiting for quest data..." or (#rows==0 and "No quests found" or ""))
                for i,data in ipairs(rows) do
                    local slot=worldSlots[name][i]
                    if not slot then
                        local info=worldElements[name]:Info({Title="",Value="—"})
                        local dot=Instance.new("Frame")
                        dot.Name="QuestStatusDot"; dot.Size=UDim2.fromOffset(5,5)
                        dot.AnchorPoint=Vector2.new(0,0.5); dot.Position=UDim2.new(0,0,0.5,0)
                        dot.BorderSizePixel=0; dot.Parent=info.Row
                        local corner=Instance.new("UICorner"); corner.CornerRadius=UDim.new(1,0); corner.Parent=dot
                        local title=info.Row:FindFirstChild("Title")
                        if title then title.TextTruncate=Enum.TextTruncate.AtEnd end
                        slot={info=info,dot=dot}; worldSlots[name][i]=slot
                    end
                    if slot.name~=data.name then slot.info:SetTitle("   "..data.name); slot.name=data.name end
                    state.ui.label(slot.info,data.level and ("Lv. "..math.min(10,data.level)) or "—")
                    if slot.role~=data.role then
                        if Lib.Theme and type(Lib.Theme.bind)=="function" then
                            Lib.Theme.bind(slot.dot,"BackgroundColor3",data.role)
                        else slot.dot.BackgroundColor3=Color3.fromHex((themeHex(data.role):gsub("#",""))) end
                        state.ui.role(slot.info,data.role=="success" and "success" or "text")
                        slot.role=data.role
                    end
                    slot.info:SetVisible(true)
                end
                for i=#rows+1,#worldSlots[name] do worldSlots[name][i].info:SetVisible(false) end
                local head=worldHeaders[name]
                if head then
                    local count=#grouped[name]
                    local value=count>0 and (doneByWorld[name].." / "..count) or "—"
                    if head:Get()~=value then head:Set(value) end
                    local role=count>0 and doneByWorld[name]==count and "success" or "muted"
                    if head._qustahRole~=role then head._qustahRole=role; head:SetColor(role) end
                end
            end
            state.ui.label(summaryLabel,totalChains>0 and string.format("%d%% complete · %d unknown",math.floor(totalDone/totalChains*100+0.5),totalChains-totalKnown) or "Quest data unavailable")
            if summaryBar then
                state.ui.progressRole(summaryBar,totalDone,totalChains)
                state.ui.progress(summaryBar,totalDone,totalChains)
                summaryBar:SetVisible(totalChains>0)
            end
            dirty = false
        end
        -- Native Theme.bind updates quest dots without a refresh or list rebuild.
        refreshQuestOverview()
        task.spawn(function()
            while running do
                task.wait(1)
                if running then
                    local ok, err = env.QustahWatchdog:Call("Quest overview",refreshQuestOverview)
                    if not ok then
                        markStructure()
                        for _, element in pairs(worldLabels) do pcall(function() element:Set("Quest overview unavailable") end) end
                    end
                end
            end
        end)
    end


    do -- (cards in their own scopes too)
    local targeting = page:Card({Title = "Targeting", Side = "Left", Icon = "target-in-sight"})
    addCardDivider(targeting)
    local targetTabs = targeting:Tabs({"Main", "Modes"})
    local targetMain, targetMode = targetTabs.Main, targetTabs.Modes
    option(targetMain, "auto")
    option(targetMain, "silent", "Keeps camera control.")
    local aimState=targeting:Label({Text=""})
    state.ui.label(aimState,"")
    if type(targeting.WhileVisible)=="function" then targeting:WhileVisible(0.5,function()
        local display=state.auto and uiWindow.visible and "Menu open" or ""
        if state.auto and inputError and status:lower():find("error",1,true) then display="Input error" end
        state.ui.label(aimState,display)
    end) end
    option(targetMode, "passThrough", "Preserves ground collision.")
    option(targetMode, "wallbangNearStop")
    targetMode:Slider({Title="Pause distance",Flag="wallbangNearDistance",DependsOn={Flag="wallbangNearStop",Mode="Hide"},Min=10,Max=300,Step=5,Default=50,Suffix=" st",Callback=function(v)
        if type(v)=="number" and v>=10 and v<=300 then state.wallbangNearDistance=v end
    end})

    end
    do
    local diamondCard = page:Card({Title = "Rare Targets", Side = "Right", Icon = "navigation"})
    addCardDivider(diamondCard)
    setupDiamondCard(diamondCard)
    end
    do
        local chestPage = farmTab:Page("Collectibles", {Compact = false})
        local card = chestPage:Card({Title = "Chests", Side = "Left", Icon = "box"})
        addCardDivider(card)
        local tracker = chestPage:Card({Title = "Chest Tracker", Side = "Right", Icon = "clock"})
        addHeaderGap(tracker)
        local enabled, solo = false, true
        local entries, trip = {}, nil
        local pickups = {coins=false, crystals=false, retry=setmetatable({}, {__mode="k"}), nextScan=0, lastStatus="", nextKind="Coin", batchMode=true, tweenSpeed=2000, tweenService=game:GetService("TweenService")}
        local pickupCard = chestPage:Card({Title = "Pickups", Side = "Left", Icon = "navigation"})
        addCardDivider(pickupCard)
        local pickupTracker=chestPage:Card({Title="Pickup Tracker",Side="Right",Icon="navigation"})
        addHeaderGap(pickupTracker)
        local pickupHead=type(pickupTracker.HeaderText)=="function" and pickupTracker:HeaderText({Text="—",Color="accent"})
        local pickupCounts=pickupTracker:Row({Widths={1,1}})
        local coinTile=pickupCounts:Group({Title="Coins ready"})
        local crystalTile=pickupCounts:Group({Title="Crystals ready"})
        local coinCount=coinTile:Label({Text="—",Color=Color3.fromHex("EFC66F")})
        local crystalCount=crystalTile:Label({Text="—",Color=Color3.fromHex("69C9EF")})
        local function tintPickups()
            local base=Lib.Theme.get("text")
            coinCount:SetColor(Color3.fromHex("EFC66F"):Lerp(base,0.22))
            crystalCount:SetColor(Color3.fromHex("69C9EF"):Lerp(base,0.22))
        end
        tintPickups(); onThemeChanged(tintPickups)
        for _,metric in ipairs({coinCount,crystalCount}) do
            metric.Row.Font=Enum.Font.GothamMedium
            metric.Row.TextSize=17
            metric.Row.TextXAlignment=Enum.TextXAlignment.Center
        end
        local pickupProgress=type(pickupTracker.Progress)=="function" and pickupTracker:Progress({Title="Tour progress",Value=0,Max=1,Color="accent"})
        if pickupProgress then pickupProgress:SetVisible(false) end
        local pickupOutcome=pickupTracker:Label({Text=""})
        state.ui.label(pickupOutcome,"")
        local pickupStatus = pickupTracker:Label({Text=""})
        state.ui.label(pickupStatus,"")
        function pickups:show(text)
            self.lastStatus=text
            local display=text
            if text=="Waiting for pickups" or text=="Pickup tour finished" or text=="Pickup attempt finished" then display=""
            elseif text=="Paused | Rare targets first" then display="Paused · Rare target"
            elseif text=="Paused | Other player in server" then display="Multiplayer pause"
            elseif text=="Returning to farm spot" then display="Returning"
            elseif text:match("^Collecting World") then display=text:match("Crystal$") and "Collecting crystals" or "Collecting coins" end
            state.ui.label(pickupStatus,display)
        end
        function pickups:selected(kind)
            return (kind=="Coin" and self.coins) or (kind=="Crystal" and self.crystals)
        end
        function pickups:active() return self.coins or self.crystals end
        -- World 1 uses unnumbered pickup names; other worlds use a suffix.
        function pickups:matches(name, kind, world)
            return name == kind .. tostring(world) or (world == 1 and name == kind)
        end
        local rewards = {240,960,3840,6000}
        local status = card:Label({Text = ""})
        state.ui.label(status,"")
        local function show(s)
            local display=s
            if s=="OFF" or s=="Waiting for ready chest" or s:find(" collected | Returned",1,true) then display=""
            elseif s=="Waiting | Rare targets first" then display="Paused · Rare target"
            elseif s=="Paused | Other player in server" then display="Multiplayer pause" end
            state.ui.label(status,display)
        end
        local stats = {total=0, count=0, worlds={0,0,0,0}, messageId=nil}
        local statsFile = "Qustah_chest_stats_"..player.UserId..".json"
        local statsUrl = state.webhookConfig.chest or ""
        -- The Discord page owns the visual status, not the collection engine.
        state.ui.collection={status=statsUrl~="" and "Not sent yet" or "Webhook config missing"}
        local statsStatus={}
        function statsStatus:Set(message)
            state.ui.collection.status=tostring(message):gsub("^Chest report: ","")
            if state.ui.collection.status=="Updated" then state.ui.collection.lastUpdate=os.date("%H:%M:%S"); state.ui.collection.lastAt=os.clock() end
            if state.ui.collection.refresh then state.ui.collection.refresh() end
        end
        local storageOK = type(readfile)=="function" and type(writefile)=="function"
        local lastGoodStats
        local function saveStats()
            if not storageOK then return false end
            return pcall(function()
                local encoded=HttpService:JSONEncode(stats)
                if lastGoodStats then writefile(statsFile..".bak",lastGoodStats) end
                writefile(statsFile,encoded)
                lastGoodStats=encoded
            end)
        end
        if storageOK then
            local function readStats(path)
                local raw=readfile(path)
                local data=HttpService:JSONDecode(raw)
                assert(type(data)=="table" and type(data.total)=="number" and type(data.count)=="number" and type(data.worlds)=="table","Invalid collection stats")
                lastGoodStats=raw
                return data
            end
            local ok,data=pcall(readStats,statsFile)
            if not ok then ok,data=pcall(readStats,statsFile..".bak") end
            if ok and type(data)=="table" and type(data.total)=="number" and type(data.count)=="number" and type(data.worlds)=="table" then
                stats=data
                for i=1,4 do stats.worlds[i]=tonumber(stats.worlds[i]) or 0 end
                if type(stats.messageId)~="string" then stats.messageId=nil end
            end
        end
        -- Migrate existing chest statistics without resetting their totals or message ID.
        stats.worldAmounts=type(stats.worldAmounts)=="table" and stats.worldAmounts or {}
        for i=1,4 do stats.worldAmounts[i]=tonumber(stats.worldAmounts[i]) or stats.worlds[i]*rewards[i] end
        stats.pickups=type(stats.pickups)=="table" and stats.pickups or {}
        for _,kind in ipairs({"Coin","Crystal"}) do
            local data=type(stats.pickups[kind])=="table" and stats.pickups[kind] or {}
            data.count=tonumber(data.count) or 0
            data.amount=tonumber(data.amount) or 0
            data.known=tonumber(data.known) or 0
            data.worlds=type(data.worlds)=="table" and data.worlds or {}
            for i=1,5 do data.worlds[i]=tonumber(data.worlds[i]) or 0 end
            stats.pickups[kind]=data
        end
        local dirty, reportBusy, nextSend = true,false,0
        local reportEnabled=true
        state.ui.collection.enabled=function() return reportEnabled end
        state.ui.collection.setEnabled=function(on)
            reportEnabled=on==true
            if state.ui.collection.refresh then state.ui.collection.refresh() end
        end
        local function recordChest(e, amount)
            stats.total=stats.total+amount; stats.count=stats.count+1
            stats.worlds[e.world]=(stats.worlds[e.world] or 0)+1
            stats.worldAmounts[e.world]=stats.worldAmounts[e.world]+amount
            stats.lastWorld=e.world; stats.lastAmount=amount; stats.lastAt=os.time()
            stats.lastCollection={kind="Chest",world=e.world,amount=amount,at=stats.lastAt}
            dirty=true
            if not saveStats() then statsStatus:Set("Chest report: Local save unavailable") end
        end
        function pickups:record(t)
            if t.batch and not t.uiRecorded then t.batch.uiConfirmed=(t.batch.uiConfirmed or 0)+1 end
            t.uiRecorded=true
            local data=stats.pickups[t.kind]
            data.count=data.count+1
            data.worlds[t.world]=data.worlds[t.world]+1
            if t.amount then data.amount=data.amount+t.amount; data.known=data.known+1 end
            stats.lastCollection={kind=t.kind,world=t.world,amount=t.amount,at=os.time()}
            dirty=true
            if not saveStats() then statsStatus:Set("Chest report: Local save unavailable") end
        end
        local function updateChestReport()
            if statsUrl=="" or reportBusy or not dirty or os.clock()<nextSend or not state.ui.webhookReady(statsUrl) or type(httpRequest)~="function" then return end
            reportBusy=true; dirty=false; nextSend=os.clock()+5
            local ok,err=pcall(function()
                local lines={"```text", "WORLD     CHESTS    CRYSTALS"}
                for i=1,4 do
                    lines[#lines+1]=string.format("%-8s %7s %11s", "World "..i, grouped(stats.worlds[i]), grouped(stats.worldAmounts[i]))
                end
                lines[#lines+1]="```"
                local pickupLines={"```text", "WORLD      COINS  CRYSTALS"}
                local coin, crystal=stats.pickups.Coin,stats.pickups.Crystal
                for i=1,5 do
                    pickupLines[#pickupLines+1]=string.format("%-8s %7s %9s", "World "..i, grouped(coin.worlds[i]), grouped(crystal.worlds[i]))
                end
                pickupLines[#pickupLines+1]="```"
                local function pickupTotal(data)
                    local text="**"..grouped(data.count).."** pickups"
                    if data.known>0 then
                        text=text.."\n"..grouped(data.amount).." base reward ("..grouped(data.known).." known)"
                    end
                    return text
                end
                local last=stats.lastCollection or (stats.lastAt and {kind="Chest",world=stats.lastWorld,amount=stats.lastAmount,at=stats.lastAt})
                local lastText="None yet"
                if last and last.at then
                    local currency=last.kind=="Coin" and "Coins" or "Crystals"
                    lastText="World "..tostring(last.world).." · "..tostring(last.kind)
                    if last.amount then lastText=lastText.." · **+"..grouped(last.amount).." "..currency.."**" end
                    lastText=lastText.." · <t:"..tostring(last.at)..":R>"
                end
                local payload={content="",allowed_mentions={parse={}},embeds={{
                    title="World Chests",description="Chest Farm · World Pickups",color=0x57F287,
                    fields={
                        {name="Total Crystals",value="**"..grouped(stats.total).."**",inline=true},
                        {name="Chests collected",value="**"..grouped(stats.count).."**",inline=true},
                        {name="World breakdown",value=table.concat(lines,"\n"),inline=false},
                        {name="Coin pickups",value=pickupTotal(coin),inline=true},
                        {name="Crystal pickups",value=pickupTotal(crystal),inline=true},
                        {name="World pickups",value=table.concat(pickupLines,"\n"),inline=false},
                        {name="Last collected",value=lastText,inline=false}
                    },footer={text="Qustāh · Chest base rewards · Observed pickups"}
                }}}
                -- Components V2 cannot be reverted in-place; create a fresh embed once.
                local id=stats.messageId
                if stats.reportVersion==2 then id=nil end
                if not id then
                    payload.username = "҂ ᆺ ~"
                    payload.avatar_url = "https://media.discordapp.net/attachments/1531647971760803885/1580898764472979497/A50EFEAF-78CB-40D1-B066-17CA9AC4AF0A.jpg?"
                end
                local res=httpRequest({Url=id and (statsUrl.."/messages/"..id) or (statsUrl.."?wait=true"),Method=id and "PATCH" or "POST",Headers={["Content-Type"]="application/json"},Body=HttpService:JSONEncode(payload)})
                local code=tonumber(res.StatusCode or res.Status)
                if code==429 then
                    local good,b=pcall(HttpService.JSONDecode,HttpService,res.Body or "")
                    local delay=math.max(5,(good and type(b)=="table" and tonumber(b.retry_after) or 5)+0.5)
                    nextSend=os.clock()+delay; state.ui.webhookPause(statsUrl,delay)
                    dirty=true; statsStatus:Set("Chest report: Rate limited")
                elseif code==404 and id then
                    stats.messageId=nil; saveStats(); dirty=true
                elseif code and code>=200 and code<300 then
                    if not id then
                        local b=HttpService:JSONDecode(res.Body); assert(type(b.id)=="string","Missing message ID")
                        stats.messageId=b.id
                    end
                    stats.reportVersion=1
                    if not saveStats() then statsStatus:Set("Chest report: Save failed") else statsStatus:Set("Chest report: Updated") end
                else
                    dirty=true; nextSend=os.clock()+60; statsStatus:Set("Chest report: HTTP "..tostring(code))
                    warn("[Qustah Collection] HTTP "..tostring(code)..": "..tostring(res.Body or ""):gsub("https?://[^%s]+","[URL]"):sub(1,500))
                end
            end)
            if not ok then
                dirty=true; nextSend=os.clock()+30; statsStatus:Set("Chest report: Request failed")
                warn("[Qustah Collection] "..tostring(err):gsub("https?://[^%s]+","[URL]"):sub(1,500))
            end
            reportBusy=false
        end
        state.ui.collection.send=function()
            if reportEnabled then dirty=true; updateChestReport() end
        end
        task.spawn(function()
            while running and uiWindow.alive do
                if reportEnabled and (enabled or pickups:active() or stats.count>0 or stats.pickups.Coin.count>0 or stats.pickups.Crystal.count>0 or stats.messageId) then updateChestReport() end
                task.wait(5)
            end
        end)
        local function rootNow()
            local c = player.Character
            local h = c and c:FindFirstChildOfClass("Humanoid")
            return h and h.Health > 0 and c:FindFirstChild("HumanoidRootPart") or nil
        end
        local function ready(e)
            return e.label and e.label.Parent and e.touch and e.touch.Parent
                and e.label.Text:lower():match("^%s*get crystals%s*$") ~= nil
        end
        local function render(e)
            local value = e.label and e.label.Parent and e.label.Text or "Unavailable"
            local amount = e.amount and e.amount.Parent and e.amount.Value or rewards[e.world]
            local formatted = tostring(amount):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
            local isReady = ready(e) == true
            local minutes, seconds = value:match("^%s*(%d+):(%d%d)%s*$")
            local remaining = minutes and (tonumber(minutes)*60 + tonumber(seconds)) or nil
            local display = isReady and "Ready" or value
            local text = formatted .. " Crystals"
            if e.bar then
                if text ~= e.last then
                    e.last=text
                    local title=e.bar.Row and e.bar.Row:FindFirstChild("Title")
                    if title and title:IsA("TextLabel") then title.Text="World "..e.world.."  ·  "..text end
                end
            else
                text="World "..e.world.."  ·  "..text.."  |  "..display
                if text ~= e.last then e.last=text; e.row:Set(text) end
            end
            if e.bar and display ~= e.lastDisplay then
                e.lastDisplay=display
                local progress = isReady and 3600 or (remaining and math.clamp(3600-remaining,0,3600) or 0)
                local role = isReady and "success" or (remaining and "accent" or "muted")
                if role ~= e.lastRole then e.lastRole=role; e.bar:SetColor(role) end
                e.bar:Set(progress)
            end
        end
        function pickups:cancelMotion(t)
            if t.motion then t.motion:Cancel(); t.motion=nil end
        end
        function pickups:move(t, destination, phase)
            self:cancelMotion(t)
            local duration=math.max(1/60,(destination.Position-t.root.Position).Magnitude/self.tweenSpeed)
            t.motionPhase=phase
            t.motionDeadline=os.clock()+duration+2
            t.root.AssemblyLinearVelocity=Vector3.zero
            t.root.AssemblyAngularVelocity=Vector3.zero
            t.motion=self.tweenService:Create(t.root,TweenInfo.new(duration,Enum.EasingStyle.Linear),{CFrame=destination})
            t.motion:Play()
        end
        local function finishChest(reason, restore)
            local old=trip
            trip=nil
            if old and old.connection then old.connection:Disconnect(); old.connection=nil end
            if old and old.pickup then pickups:cancelMotion(old) end
            if old and old.root==rootNow() and old.root.Parent then
                pcall(function()
                    if restore and (not old.pickup or pickups:world()==old.node) then
                        old.root.CFrame=old.saved
                        old.root.AssemblyLinearVelocity=Vector3.zero
                        old.root.AssemblyAngularVelocity=Vector3.zero
                    end
                end)
            end
            state.chestTrip=false
            if reason then
                if old and old.pickup then pickups:show(reason) else show(reason) end
            end
        end
        local function returnChest(reason, immediate)
            local old=trip
            if not old or not old.pickup or immediate or reason==nil then
                finishChest(reason,true); return
            end
            if old.root~=rootNow() or pickups:world()~=old.node then
                finishChest(reason,false); return
            end
            if old.motionPhase=="returning" then return end
            if old.connection then old.connection:Disconnect(); old.connection=nil end
            old.returnReason=reason
            pickups:move(old,old.saved,"returning")
            pickups:show("Returning to farm spot")
        end
        state.chestReturn=returnChest
        card:Toggle({Title="Auto collect",Flag="autoWorldChest",Default=false,Callback=function(v)
            enabled=v==true
            if not enabled then
                if trip and not trip.pickup then returnChest("OFF") else show("OFF") end
            else show("Waiting for ready chest") end
        end})
        local collectionSettings=chestPage:Card({Title="Collection Settings",Side="Left",Icon="settings"})
        addCardDivider(collectionSettings)
        collectionSettings:Toggle({Title="Solo server only",Desc="Applies to chests and pickups.",Flag="worldChestSoloOnly",Default=true,Callback=function(v)
            solo=v==true
            if solo and #Players:GetPlayers()>1 then returnChest("Paused | Other player in server") end
        end})
        local function pickupToggle(kind, field, value)
            pickups[field]=value==true
            pickups.nextScan=0
            if trip and trip.pickup and not pickups:active() then returnChest("") end
            if not pickups:active() then pickups.resume=nil; pickups:show("") end
        end
        pickupCard:Toggle({Title="Auto collect coins",Flag="autoWorldCoins",Default=false,Callback=function(v) pickupToggle("Coin","coins",v) end})
        pickupCard:Toggle({Title="Auto collect crystals",Flag="autoWorldCrystals",Default=false,Callback=function(v) pickupToggle("Crystal","crystals",v) end})
        pickupCard:Slider({Title="Tween speed",Flag="worldPickupTweenSpeed",Min=500,Max=25000,Step=100,Default=2000,Suffix=" st/s",Callback=function(v)
            if type(v)=="number" and v>=500 and v<=25000 then pickups.tweenSpeed=v end
        end})
        pickupCard:Toggle({Title="Batch Collection",Desc="Finish the tour before returning.",Flag="worldPickupBatchMode",Default=true,Callback=function(v)
            pickups.batchMode=v==true
            if not pickups.batchMode then pickups.resume=nil end
        end})
        for i=1,4 do
            local entry={world=i,retry=0}
            entries[i]=entry
            local group=tracker:Group({})
            if type(group.Progress)=="function" then
                entry.bar=group:Progress({Title="World "..i,Value=0,Max=3600,
                    Format=function() return entry.lastDisplay or "Loading" end})
            else
                entry.row=group:Label({Text="World "..i.." · Loading..."})
            end
        end
        local function refresh()
            local folder=workspace:FindFirstChild("aimlgnore")
            for i,e in ipairs(entries) do
                local model=folder and folder:FindFirstChild("worldchest"..i)
                local touch=model and model:FindFirstChild("touch")
                if touch and not touch:IsA("BasePart") then touch=nil end
                local gui=touch and touch:FindFirstChild("BillboardGui")
                local label=gui and gui:FindFirstChild("TextLabel")
                if label and not label:IsA("TextLabel") then label=nil end
                if e.label~=label then
                    if e.connection then e.connection:Disconnect(); e.connection=nil end
                    e.label=label
                    if label then e.connection=label:GetPropertyChangedSignal("Text"):Connect(function()
                        if running then render(e) end
                    end) end
                end
                e.touch=touch
                local amount=model and model:FindFirstChild("Amount")
                e.amount=amount and amount:IsA("IntValue") and amount or nil
                render(e)
            end
        end
        -- The replicated pickup point is the source of truth, not the visual clone.
        function pickups:world()
            local location=player:FindFirstChild("location")
            local name=location and location:IsA("StringValue") and location.Value or nil
            local number=name and tonumber(name:match("^World(%d+)$"))
            if not number or number<1 or number>5 then return nil end
            local aim=workspace:FindFirstChild("aimlgnore")
            local folder=aim and aim:FindFirstChild("pickups")
            return folder and folder:FindFirstChild(name),number
        end
        local function refreshPickupTracker()
            local node,number=pickups:world()
            local heading=number and ("World "..number) or "—"
            if pickupHead and pickupHead:Get()~=heading then pickupHead:Set(heading) end
            local coins,crystals=0,0
            if node then
                for _,obj in ipairs(node:GetChildren()) do
                    local c=obj:FindFirstChild("Collectable")
                    local v=obj:FindFirstChild("CurrentPickup")
                    if obj:IsA("BasePart") and c and c:IsA("BoolValue") and c.Value and v and v:IsA("StringValue") then
                        if pickups:matches(v.Value,"Coin",number) then coins=coins+1
                        elseif pickups:matches(v.Value,"Crystal",number) then crystals=crystals+1 end
                    end
                end
            end
            state.ui.label(coinCount,node and tostring(coins) or "—")
            state.ui.label(crystalCount,node and tostring(crystals) or "—")
            local batch=trip and trip.pickup and trip.batch or (pickups.resume and pickups.resume.batch)
            if pickupProgress then
                local visible=pickups.batchMode and batch~=nil and (batch.uiTotal or 0)>0
                if visible then
                    local confirmed=batch.uiConfirmed or 0
                    local pending=0
                    for _ in pairs(batch.pending) do pending=pending+1 end
                    local inFlight=trip and trip.pickup and trip.batch==batch and trip.motionPhase~="returning" and not trip.uiFinished and 1 or 0
                    local processed=math.clamp(batch.uiTotal-pending-inFlight,0,batch.uiTotal)
                    if trip and trip.batch==batch and trip.motionPhase=="returning" and not pickups.resume and trip.returnReason=="Pickup tour finished" then processed=batch.uiTotal end
                    local failed=batch.uiFailed or 0
                    local skipped=math.max(0,processed-confirmed-failed)
                    state.ui.role(pickupProgress,confirmed==batch.uiTotal and "success" or "accent")
                    state.ui.progress(pickupProgress,processed,batch.uiTotal)
                    local result=confirmed.." collected"
                    if failed>0 then result=result.." · "..failed.." unconfirmed" end
                    if skipped>0 then result=result.." · "..skipped.." skipped" end
                    state.ui.label(pickupOutcome,result)
                else state.ui.label(pickupOutcome,"") end
                pickupProgress:SetVisible(visible)
            end
        end
        if type(pickupTracker.WhileVisible)=="function" then pickupTracker:WhileVisible(1,refreshPickupTracker) else refreshPickupTracker() end
        function pickups:step(root, previous)
            if state.rarePriority or not self:active() or (not previous and os.clock()<self.nextScan) then return false end
            if not previous then self.nextScan=os.clock()+1 end
            local node,number=self:world()
            if not node then self:show("Current world pickups unavailable"); return false end
            if previous and (previous.node~=node or previous.root~=root) then return false end
            local batch=previous and previous.batch
            if not previous and self.resume then
                local paused=self.resume
                self.resume=nil
                if self.batchMode and paused.root==root and paused.node==node then
                    batch=paused.batch
                end
            end
            if not batch then
                -- Snapshot ready pickups once per tour; respawns belong to the next tour.
                batch={points=node:GetChildren(),pending={},uiTotal=0,uiConfirmed=0}
                for _,obj in ipairs(batch.points) do
                    local c=obj:FindFirstChild("Collectable")
                    local v=obj:FindFirstChild("CurrentPickup")
                    if obj:IsA("BasePart") and c and c:IsA("BoolValue") and c.Value
                        and v and v:IsA("StringValue") and os.clock()>=(self.retry[obj] or 0)
                        and ((self.coins and self:matches(v.Value,"Coin",number)) or (self.crystals and self:matches(v.Value,"Crystal",number))) then
                        batch.pending[obj]=v.Value
                        batch.uiTotal=batch.uiTotal+1
                    end
                end
            end
            local kinds=self.nextKind=="Coin" and {"Coin","Crystal"} or {"Crystal","Coin"}
            for _,kind in ipairs(kinds) do
                if self:selected(kind) then
                    for _,obj in ipairs(batch.points) do
                        local collectable=obj:FindFirstChild("Collectable")
                        local current=obj:FindFirstChild("CurrentPickup")
                        if batch.pending[obj] and self:matches(batch.pending[obj],kind,number) and obj.Parent==node
                            and obj:IsA("BasePart") and collectable and collectable:IsA("BoolValue")
                            and current and current:IsA("StringValue") and current.Value==batch.pending[obj]
                            and collectable.Value and os.clock()>=(self.retry[obj] or 0) then
                            if state.rarePriority then return false end
                            if not root or self:world()~=node then return false end
                            if obj.Parent~=node or collectable.Parent~=obj or not collectable.Value
                                or current.Parent~=obj or current.Value~=batch.pending[obj] then return false end
                            local h=root.Parent:FindFirstChildOfClass("Humanoid")
                            if not h or h.Health<=0 then return false end
                            local amount=obj:FindFirstChild("Amount")
                            amount=amount and (amount:IsA("IntValue") or amount:IsA("NumberValue")) and amount.Value or nil
                            if amount and (amount<=0 or amount>=math.huge or amount~=amount) then amount=nil end
                            batch.pending[obj]=nil
                            local t={pickup=true,kind=kind,key=obj,object=obj,node=node,collectable=collectable,
                                current=current,pickupName=current.Value,root=root,saved=previous and previous.saved or root.CFrame,
                                batch=batch,world=number,amount=amount,
                                center=obj.Position+Vector3.new(0,1.5,0),confirmed=false}
                            state.chestTrip=true
                            trip=t
                            release()
                            t.connection=collectable:GetPropertyChangedSignal("Value"):Connect(function()
                                if trip==t and (t.arrived or (t.motionPhase=="outbound"
                                    and (t.root.Position-obj.Position).Magnitude<=4))
                                    and collectable.Parent==obj and not collectable.Value
                                    and self:world()==node and rootNow()==t.root then
                                    t.confirmed=true
                                end
                            end)
                            self:move(t,CFrame.new(t.center)*root.CFrame.Rotation,"outbound")
                            self.nextKind=kind=="Coin" and "Crystal" or "Coin"
                            self:show("Collecting World "..number.." "..kind)
                            return true
                        end
                    end
                end
            end
            if not previous then self:show("Waiting for pickups") end
            return false
        end
        function pickups:pauseForRare(old, retryCurrent)
            if self.batchMode and self:active() and old.root==rootNow() and self:world()==old.node then
                if retryCurrent and self:selected(old.kind) and old.object.Parent==old.node
                    and old.collectable.Parent==old.object and old.current.Parent==old.object
                    and old.collectable.Value and old.current.Value==old.pickupName then
                    old.batch.pending[old.key]=old.pickupName
                end
                self.resume={root=old.root,node=old.node,batch=old.batch}
            end
            returnChest("Paused | Rare targets first")
        end
        function pickups:advance(reason)
            local old=trip
            if not old or not old.pickup then return end
            if old.connection then old.connection:Disconnect(); old.connection=nil end
            self:cancelMotion(old)
            if not old.uiFinished then
                old.uiFinished=true
                if old.batch and not old.uiRecorded then old.batch.uiFailed=(old.batch.uiFailed or 0)+1 end
            end
            if state.rarePriority then self:pauseForRare(old,false); return end
            if self.batchMode and self:active() and old.root==rootNow() and self:world()==old.node
                and (not solo or #Players:GetPlayers()==1) and self:step(old.root,old) then return end
            returnChest(self.batchMode and (reason or "Pickup tour finished") or "Pickup attempt finished")
        end
        local function step()
            if not enabled and not pickups:active() and not trip then return end
            -- Complete the return even if a toggle was disabled during travel.
            if trip and trip.pickup and trip.motionPhase=="returning" then
                if trip.root~=rootNow() or pickups:world()~=trip.node then
                    finishChest("World or character changed",false)
                elseif trip.motion.PlaybackState==Enum.PlaybackState.Completed then
                    finishChest(trip.returnReason,false)
                elseif trip.motion.PlaybackState==Enum.PlaybackState.Cancelled or os.clock()>=trip.motionDeadline then
                    finishChest("Return interrupted",false)
                end
                return
            end
            if solo and #Players:GetPlayers()>1 then
                if trip then returnChest("Paused | Other player in server") end
                if enabled then show("Paused | Other player in server") end
                if pickups:active() then pickups:show("Paused | Other player in server") end
                return
            end
            if trip then
                if trip.root~=rootNow() then returnChest("Character changed"); return end
                if trip.pickup then
                    if not pickups:selected(trip.kind) then pickups:advance("Pickup tour finished"); return end
                    local now=os.clock()
                    if pickups:world()~=trip.node or trip.object.Parent~=trip.node
                        or trip.collectable.Parent~=trip.object or trip.current.Parent~=trip.object then
                        pickups.retry[trip.key]=now+30
                        pickups:advance("Pickup tour finished")
                        return
                    end
                    -- Keep an already confirmed pickup; otherwise yield immediately and
                    -- retry the interrupted point as part of the same saved tour.
                    if state.rarePriority and not (trip.confirmed or (trip.arrived and not trip.collectable.Value)) then
                        pickups:pauseForRare(trip,true)
                        return
                    end
                    if trip.motionPhase=="outbound" and not trip.confirmed then
                        if not trip.collectable.Value or trip.current.Value~=trip.pickupName then
                            pickups.retry[trip.key]=now+30
                            pickups:advance("Pickup tour finished"); return
                        elseif trip.motion.PlaybackState==Enum.PlaybackState.Completed then
                            -- A short linear sweep, using the same pickup speed slider.
                            trip.arrived=true
                            local look=trip.root.CFrame.LookVector
                            local flat=Vector3.new(look.X,0,look.Z)
                            if flat.Magnitude<0.001 then flat=Vector3.new(0,0,-1) end
                            trip.sweepCenter=CFrame.new(trip.center)*trip.root.CFrame.Rotation
                            pickups:move(trip,trip.sweepCenter+flat.Unit*5,"sweepForward")
                            return
                        elseif trip.motion.PlaybackState==Enum.PlaybackState.Cancelled or now>=trip.motionDeadline then
                            pickups.retry[trip.key]=now+30
                            pickups:advance("Pickup tour finished"); return
                        else return end
                    end
                    local changed=trip.confirmed or (trip.arrived and not trip.collectable.Value)
                    if not changed and trip.current.Value==trip.pickupName
                        and (trip.motionPhase=="sweepForward" or trip.motionPhase=="sweepBack") then
                        if trip.motion.PlaybackState==Enum.PlaybackState.Completed then
                            if trip.motionPhase=="sweepForward" then
                                pickups:move(trip,trip.sweepCenter,"sweepBack")
                                return
                            end
                            pickups:cancelMotion(trip)
                            trip.motionPhase="arrived"
                            trip.deadline=now+5
                        elseif trip.motion.PlaybackState==Enum.PlaybackState.Cancelled or now>=trip.motionDeadline then
                            pickups.retry[trip.key]=now+30
                            pickups:advance("Pickup tour finished"); return
                        else return end
                    end
                    if changed or (trip.deadline and now>=trip.deadline) or trip.current.Value~=trip.pickupName then
                        pickups.retry[trip.key]=now+(changed and 1 or 30)
                        if changed then pickups:record(trip) end
                        pickups:advance("Pickup tour finished")
                    end
                    return
                end
                local e=trip.entry
                if e.label and e.label.Parent and e.label.Text:match("^%s*%d+:%d%d%s*$") then
                    recordChest(e,trip.amount); e.retry=0; returnChest("World "..e.world.." collected | Returned"); return
                end
                if os.clock()>=trip.deadline or not e.touch or not e.touch.Parent then
                    e.retry=os.clock()+30; returnChest("Chest not confirmed | Retry in 30s")
                end
                return
            end
            local root=rootNow()
            if not root then
                if enabled then show("Waiting for character") end
                if pickups:active() then pickups:show("Waiting for character") end
                return
            end
            -- Let queued/active rare trips finish before taking the shared movement slot.
            if state.rarePriority then
                if pickups:active() then pickups:show("Paused | Rare targets first") end
                if enabled then show("Waiting | Rare targets first") end
                return
            end
            for _,e in ipairs(entries) do
                if enabled and ready(e) and os.clock()>=e.retry then
                    if state.rarePriority then return end
                    root=rootNow(); if not root then return end
                    state.chestTrip=true
                    trip={entry=e,root=root,saved=root.CFrame,deadline=os.clock()+8,amount=e.amount and e.amount.Parent and e.amount.Value or rewards[e.world]}
                    release()
                    root.CFrame=CFrame.new(e.touch.Position)*root.CFrame.Rotation
                    root.AssemblyLinearVelocity=Vector3.zero
                    root.AssemblyAngularVelocity=Vector3.zero
                    show("Collecting World "..e.world.." chest")
                    return
                end
            end
            pickups:step(root)
        end
        uiWindow.maid:give(function()
            returnChest()
            for _,e in ipairs(entries) do if e.connection then e.connection:Disconnect(); e.connection=nil end end
        end)
        task.spawn(function()
            local nextRefresh=0
            while running and uiWindow.alive do
                local ok,err=pcall(function()
                    if os.clock()>=nextRefresh then nextRefresh=os.clock()+1; refresh() end
                    step()
                end)
                if not ok then
                    if trip and trip.pickup then pickups.retry[trip.key]=os.clock()+30 end
                    returnChest("Collection error: "..tostring(err),true); task.wait(2)
                end
                task.wait(trip and 0.1 or 0.25)
            end
            returnChest()
            for _,e in ipairs(entries) do if e.connection then e.connection:Disconnect(); e.connection=nil end end
        end)
    end
    do
    local guide = page:Card({Title = "Best Farming Spot", Side = "Left", Icon = "navigation"})
    addCardDivider(guide)
    option(guide, "spot", "Marks the spot covering the most spawns in range")
    state.ui.spotMetrics={}
    local spotRow=guide:Row({Widths={1,1,1}})
    state.ui.spotTileRow=spotRow.body; spotRow.body.Visible=false
    for _,title in ipairs({"Current","Best","Total"}) do
        local tile=spotRow:Group({Title=title})
        local element=tile:Label({Text="—"})
        element.Row.Font=Enum.Font.GothamMedium; element.Row.TextSize=16
        element.Row.TextXAlignment=Enum.TextXAlignment.Center
        state.ui.spotMetrics[#state.ui.spotMetrics+1]=element
    end
    spotLabel = guide:Label({Text = ""})
    if type(guide.Progress)=="function" then
        state.spotCoverage=guide:Progress({Title="Coverage",Value=0,Max=1,Format=function(value,max) return string.format("%d%%",math.floor(value/max*100+0.5)) end})
    end
    state.ui.spotButton=guide:Button({Title="TP to best spot",Icon="navigation",Callback=function()
        if not state.spot or not spotKept or state.chestTrip then return end
        diamondReturn()
        local tool,root,range=weapon()
        local kept=spotKept
        if not tool or not root or worldFolder(root)~=kept.world or range~=kept.range then
            spotText("Spot expired; wait for refresh"); return
        end
        -- Restore local collision first, and verify the landing surface.
        restorePassable()
        local params=RaycastParams.new()
        params.FilterType=Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances={player.Character,spotFolder}
        params.RespectCanCollide=true; params.IgnoreWater=true
        local hit=workspace:Raycast(kept.position+Vector3.new(0,4,0),Vector3.new(0,-16,0),params)
        if not hit or hit.Normal.Y<0.7 or (hit.Position-kept.floor).Magnitude>2 then
            spotText("Landing surface changed; wait for refresh"); return
        end
        local height=math.clamp(kept.position.Y-kept.floor.Y,1,8)
        if workspace:Raycast(hit.Position+Vector3.new(0,0.15,0),Vector3.new(0,height+1.8,0),params) then
            spotText("Landing blocked"); return
        end
        aiming=nil; release(); freeCursor()
        root.CFrame=CFrame.new(hit.Position+Vector3.new(0,height,0))*root.CFrame.Rotation
        root.AssemblyLinearVelocity=Vector3.zero; root.AssemblyAngularVelocity=Vector3.zero
    end})
    spotText(state.spot and "Calculating..." or "")

    end
    do
    local boosts = page:Card({Title = "Bow Boosts", Side = "Right", Icon = "sparkles"})
    addCardDivider(boosts)
    local bowTab = boosts
    option(bowTab, "projectile", "Equipped bow's local speed; off restores it")
    bowTab:Slider({Title = "Speed", Flag = "projectileSpeed", DependsOn={Flag="projectile",Mode="Hide"}, Min = 1, Max = 100,
        Step = 1, Default = projectileSpeed, Icons = {From = "minus", To = "plus"}, Callback = function(value)
            if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then return end
            projectileSpeed = math.clamp(math.floor(value + 0.5), 1, 100)
            applyNumeric()
        end})
    option(bowTab, "rate")
    option(bowTab, "arrows")


    end
    do
    local quests = page:Card({Title = "Quests", Side = "Left", Icon = "list-checks"})
    addCardDivider(quests)
    option(quests, "quest", "Requires Auto Aim/Fire.")
    questLabel = quests:Label({Text = ""})
    state.ui.label(questLabel,"")

    end
    end
    do
    local petsTab = uiWindow:Tab({Title = "Pets"})
    local eggPage = petsTab:Page("Eggs", {Compact = false})
    local batch = eggPage:Card({Title = "Egg Settings", Side = "Left", Icon = "egg"})
    addCardDivider(batch)
    local autoTab = eggPage:Card({Title = "Hatching", Side = "Left", Icon = "egg"})
    addCardDivider(autoTab)
    local eggSignature
    local function refreshEggChoices()
        local list = eligibleEggs()
        local signature=table.concat(list,"\n")
        if signature~=eggSignature and eggDropdown and not hatchJob then
            eggSignature=signature; eggDropdown:SetItems(list, true)
        end
        -- (the selected egg stays while it is on offer and no request is out; else the first one)
        if not table.find(list, selectedEgg) and list[1] and not hatchJob then
            resetHatch(false)
            updateButtons()
            selectedEgg = list[1]
            if eggDropdown then eggDropdown:Set(selectedEgg, true) end
        end
        updateHatchPrice()
    end
    local eggChoices = eligibleEggs()
    eggSignature=table.concat(eggChoices,"\n")
    if not table.find(eggChoices, selectedEgg) and eggChoices[1] then selectedEgg = eggChoices[1] end
    eggDropdown = batch:Dropdown({Title = "Egg", Flag = "hatchEgg", Items = eggChoices,
        Default = selectedEgg, Callback = function(value)
            local name = type(value) == "table" and value[1] or value
            if type(name) ~= "string" or name == selectedEgg then return end
            if hatchJob then
                eggDropdown:Set(selectedEgg, true)
                hatchText("Wait for the current request before changing egg")
                return
            end
            resetHatch(false)
            updateButtons()
            selectedEgg = name
            updateHatchPrice()
            hatchText("Egg changed | Enable to start from zero")
        end})
    batch:Slider({Title = "Batch amount", Flag = "hatchAmount", Min = 1, Max = 100,
        Step = 1, Default = hatchAmount, Suffix = " eggs", Icons = {From = "minus", To = "plus"}, Callback = function(value)
            if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return end
            hatchAmount = math.clamp(math.floor(value + 0.5), 1, 100)
            updateHatchPrice()
            if hatchRemaining > 0 then
                hatchText(string.format("Current run: %d | Next start: %d eggs", hatchBatchSize, hatchAmount))
            else
                hatchText("")
            end
        end})
    option(batch, "lucky", "Server-side effect unverified.")
    option(autoTab, "hatch", "Open one batch; off cancels.")
    if type(batch.WhileVisible)=="function" then batch:WhileVisible(3,refreshEggChoices) end
    option(autoTab, "autoHatch", "A batch whenever the balance covers it + reserve")
    autoTab:Input({Title = "Keep in reserve", Flag = "hatchReserve", Placeholder = "0", Numeric = true,
        Callback = function(value)
            local n = tonumber(value)
            if n and n >= 0 and n < math.huge then hatchReserve = math.floor(n) end
        end})


    local hatchInfo = eggPage:Card({Title = "Batch Status", Side = "Right", Icon = "info"})
    addCardDivider(hatchInfo)
    hatchPriceLabel = hatchInfo:Label({Text = ""})
    if type(hatchPriceLabel.SetVisible)=="function" then hatchPriceLabel:SetVisible(false) end
    hatchView.details={}
    local costTitles={"Price / egg","Batch cost","Spent","Remaining"}
    for i=1,2 do
        local row=hatchInfo:Row({Widths={1,1}})
        for j=1,2 do
            local index=(i-1)*2+j
            local tile=row:Group({Title=costTitles[index]})
            local detail=tile:Label({Text="—"})
            detail.Row.Font=Enum.Font.GothamMedium; detail.Row.TextSize=14
            detail.Row.TextXAlignment=Enum.TextXAlignment.Center
            state.ui.role(detail,index==2 and "accent" or "text")
            hatchView.details[index]=detail
        end
    end
    hatchLabel = hatchInfo:Label({Text = ""})
    state.ui.label(hatchLabel,"")
    if type(hatchInfo.Progress) == "function" then
        hatchView.bar = hatchInfo:Progress({Title = "Progress", Value = 0, Max = hatchAmount, Color = "accent",
            Format = function(value, max) return string.format("%d / %d (%d%%)", value, max, math.floor(value / max * 100 + 0.5)) end})
    end
    hatchView.lastLabel=hatchInfo:Info({Title="Last pet",Value="—"})
    local storageGroup=eggPage:Card({Title="Pet Storage",Side="Right",Icon="box"})
    addCardDivider(storageGroup)
    local storageBar=type(storageGroup.Progress)=="function" and storageGroup:Progress({Title="Used slots",Value=0,Max=100,Format=function(value,max) return string.format("%d / %d",value,max) end})
    local storageLabel=storageGroup:Label({Text="Waiting for inventory"})
    local function refreshStorage()
        local slots=freePetSlots()
        if storageBar then
            storageBar:SetVisible(slots~=nil)
            if slots then
                state.ui.progress(storageBar,math.clamp(100-slots,0,100),100)
                state.ui.role(storageBar,slots<=0 and "danger" or "accent")
            end
        end
        state.ui.label(storageLabel,slots and (math.max(0,slots).." slots available") or "Inventory unavailable")
    end
    if type(storageGroup.WhileVisible)=="function" then storageGroup:WhileVisible(2,refreshStorage) else refreshStorage() end
    updateHatchPrice()

    local craftPage = petsTab:Page("Crafting", {Compact = false})
    local shinifyCard = craftPage:Card({Title = "Shinify", Side = "Left", Icon = "sparkles"})
    addCardDivider(shinifyCard)
    option(shinifyCard, "autoShinify", "Kinds with 10+ non-shiny; equipped pets never used")
    do
        -- Keep the same lower-case filter maps used by Auto Shinify.
        local knownPets = {dragon = "Dragon"}
        local function petChoices()
            local catalog = hatchStorage:FindFirstChild("Pets")
            if catalog then
                for _, pet in ipairs(catalog:GetChildren()) do
                    if pet:FindFirstChild("Rarity") then
                        knownPets[pet.Name:lower()] = pet.Name
                    end
                end
            end
            local list = {}
            for _, name in pairs(knownPets) do list[#list + 1] = name end
            table.sort(list, function(a, b) return a:lower() < b:lower() end)
            return list
        end
        local function applySelection(filter, selection)
            if type(selection)=="string" then
                local names={}
                for name in selection:gmatch("[^,;]+") do names[#names+1]=name:match("^%s*(.-)%s*$") end
                selection=names
            end
            if type(selection) ~= "table" then return end
            table.clear(filter)
            for _, name in ipairs(selection) do
                if type(name) == "string" and name ~= "" then
                    filter[name:lower()] = true
                end
            end
        end
        local choices = petChoices()
        local signature = table.concat(choices, "\n")
        local protected = shinifyCard:Dropdown({Title = "Protected Pets", Flag = "shinifyNever",
            Items = choices, Default = {knownPets.dragon}, Multi = true, Search = true,
            NoneText = "None", DragSelect = false,
            Callback = function(value) applySelection(shinifyNever, value) end})
        local allowed = shinifyCard:Dropdown({Title = "Allowed Pets", Flag = "shinifyOnly",
            Items = choices, Default = {}, Multi = true, Search = true,
            NoneText = "All", DragSelect = false,
            Callback = function(value) applySelection(shinifyOnly, value) end})
        -- Legacy text configs are normalized before the library resolves dropdown keys.
        local function migrateDropdown(element)
            local nativeSet=element.Set
            function element:Set(value,silent)
                if type(value)=="string" then
                    local list={}
                    for name in value:gmatch("[^,;]+") do
                        local key=name:match("^%s*(.-)%s*$"):lower()
                        if knownPets[key] then list[#list+1]=knownPets[key] end
                    end
                    if value~="" and #list==0 then return end
                    value=list
                end
                return nativeSet(self,value,silent)
            end
        end
        migrateDropdown(protected); migrateDropdown(allowed)
        local function refreshPetChoices()
            local list = petChoices()
            local nextSignature = table.concat(list, "\n")
            if signature == nextSignature then return end
            signature = nextSignature
            protected:SetItems(list, true)
            allowed:SetItems(list, true)
            applySelection(shinifyNever, protected:Get())
            applySelection(shinifyOnly, allowed:Get())
        end
        if type(shinifyCard.WhileVisible) == "function" then
            shinifyCard:WhileVisible(3, refreshPetChoices)
        end
    end
    shinifyLabel = shinifyCard:Label({Text = ""})
    state.ui.label(shinifyLabel,"")
    local craftCount=shinifyCard:Info({Title="Session crafts",Value="0"})
    local overviewCard=craftPage:Card({Title="Shinify Overview",Side="Right",Icon="list-checks"})
    addCardDivider(overviewCard)
    local readyOnly=false
    local petSearch=""
    overviewCard:Input({Title="Search",Placeholder="Pet name",Callback=function(v) petSearch=tostring(v or ""):lower() end})
    overviewCard:Toggle({Title="Ready only",Flag="shinifyOverviewReadyOnly",Default=false,Callback=function(v) readyOnly=v==true end})
    local overviewLabel=overviewCard:Label({Text="Waiting for inventory"})
    local overviewSlots={}
    local overviewSummary=overviewCard:HeaderText({Text="—"})
    local function getSlot(index)
        if not overviewSlots[index] then
            local bar=overviewCard:Progress({Title="Pet",Value=0,Max=10})
            local info=overviewCard:Info({Title="Pet",Value="Protected"})
            bar:SetVisible(false); info:SetVisible(false)
            overviewSlots[index]={bar=bar,info=info}
        end
        return overviewSlots[index]
    end
    local function refreshCraft()
        state.ui.label(craftCount,tostring(shinifyCount))
        local data=petData()
        local rows={}
        local message=""
        local readyCount=0
        if data then
            local api=pets()
            local ok,equipped=pcall(function() return api.GetEquippedPets(player) end)
            local ids,counts={},{}
            if ok and type(equipped)=="table" then
                for _,v in pairs(equipped) do local id=type(v)=="table" and v[1] or v; if type(id)=="number" or type(id)=="string" then ids[id]=true end end
                for _,p in ipairs(data) do
                    if type(p)=="table" and type(p[2])=="string" and p[4]~="s" and not ids[p[1]] then
                        counts[p[2]]=(counts[p[2]] or 0)+1
                    end
                end
                for name,count in pairs(counts) do
                    local protected=shinifyNever[name:lower()]
                    local blocked=protected or (next(shinifyOnly)~=nil and not shinifyOnly[name:lower()])
                    local ready=not blocked and count>=10
                    if ready then readyCount=readyCount+1 end
                    if (not readyOnly or ready) and name:lower():find(petSearch,1,true) then rows[#rows+1]={name=name,count=count,blocked=blocked,protected=protected,rank=ready and 1 or (blocked and 3 or 2)} end
                end
                table.sort(rows,function(a,b) if a.rank~=b.rank then return a.rank<b.rank end; if a.count~=b.count then return a.count>b.count end; return a.name<b.name end)
                if #rows==0 then message=petSearch~="" and "No matching pets" or (readyOnly and "No ready pets" or "No eligible copies") end
            else message="Equipped pet data unavailable" end
        else message="Inventory unavailable" end
        state.ui.label(overviewLabel,message)
        local heading=message~="" and #rows==0 and "—" or tostring(readyCount).." ready"
        if overviewSummary:Get()~=heading then overviewSummary:Set(heading) end
        state.ui.role(overviewSummary,readyCount>0 and "success" or "muted")
        for i,r in ipairs(rows) do
            local slot=getSlot(i)
            local role=r.rank==1 and "success" or "accent"
            if r.blocked then
                slot.bar:SetVisible(false)
                if slot.info.Title~=r.name then slot.info:SetTitle(r.name) end
                state.ui.label(slot.info,r.protected and "Protected" or "Not allowed")
                if slot.info._qustahRole~="muted" then slot.info:SetColor("muted"); slot.info._qustahRole="muted" end
                slot.info:SetVisible(true)
            else
                slot.info:SetVisible(false)
                if slot.bar.Title~=r.name then slot.bar:SetTitle(r.name) end
                state.ui.role(slot.bar,role)
                state.ui.progress(slot.bar,r.count,10)
                slot.bar:SetVisible(true)
            end
        end
        for i=#rows+1,#overviewSlots do
            overviewSlots[i].bar:SetVisible(false)
            overviewSlots[i].info:SetVisible(false)
        end
    end
    if type(overviewCard.WhileVisible)=="function" then overviewCard:WhileVisible(2,refreshCraft) else refreshCraft() end

    end
    do
    local discordTab = uiWindow:Tab({Title = "Discord"})
    local reportPage = discordTab:Page("Report", {Compact = false})
    local reportCard = reportPage:Card({Title = "Reports", Side = "Left", Icon = "send"})
    addCardDivider(reportCard)
    -- the webhooks: typed here, saved at once (state.saveWebhooks), no config needed
    local function webhookCheck(value)
        if value == "" then return nil end
        local ok = value:match("^https://[%w%.]*discord[%w]*%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
        return ok, ok and "Saved" or "Paste a Discord webhook link"
    end
    local function webhookInput(title, key)
        reportCard:Input({Title = title, Default = state.webhookConfig[key], Placeholder = "Discord webhook link", Align = "Left",
            Validate = webhookCheck,
            Callback = function(value)
                value = tostring(value or ""):match("^%s*(.-)%s*$")
                if value ~= "" and not webhookCheck(value) then return end
                state.webhookConfig[key] = value
                if key == "main" then
                    webhookUrl = value
                    webhookText(value ~= "" and "Not sent yet" or "Webhook config missing")
                end
                state.saveWebhooks()
            end})
    end
    webhookInput("Webhook", "main")
    webhookInput("Collection webhook", "chest")
    option(reportCard, "webhook", "Live updates every 5s.")
    reportCard:Toggle({Title="Collection report",Flag="chestStatsWebhook",Default=true,Callback=function(v)
        state.ui.collection.setEnabled(v)
    end})
    local manualBusy=false
    reportCard:Button({Title = "Send now", Icon = "send", Callback = function()
        if manualBusy then return end
        manualBusy=true
        task.spawn(function()
            local ok,err=pcall(function()
                if state.webhook then sendReport(true) end
                if running and state.ui.collection.enabled() then state.ui.collection.send() end
            end)
            manualBusy=false
            if not ok then warn("[Qustah Reports] "..tostring(err):gsub("https?://[^%s]+","[URL]")) end
        end)
    end})
    local connectionCard=reportPage:Card({Title="Connection",Side="Left",Icon="activity"})
    addCardDivider(connectionCard)
    local mainLabel=connectionCard:Label({Text="Main report · Not sent yet"})
    local mainAge=connectionCard:Info({Title="Last update",Value="—"})
    local collectionLabel=connectionCard:Label({Text="Collections · Not sent yet"})
    local collectionAge=connectionCard:Info({Title="Last update",Value="—"})
    local function reportLine(name,enabled,message,at)
        local role=not enabled and "muted" or (message:match("^Updated") and "accent" or
            ((message:find("failed") or message:find("HTTP") or message:find("missing") or message:find("not found") or message:find("Invalid") or message:find("forbidden")) and "danger" or "muted"))
        local value=not enabled and "Disabled" or (message:match("^Updated") and "Connected" or message)
        value=value:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")
        return themeDot(role)..' <b>'..name..'</b> · '..value
    end
    local function age(at)
        if not at then return "" end
        local n=math.max(0,math.floor(os.clock()-at))
        return n<60 and (n.."s ago") or (n<3600 and (math.floor(n/60).."m ago") or (math.floor(n/3600).."h ago"))
    end
    state.ui.refreshConnection=function()
        state.ui.label(mainLabel,reportLine("Main report",state.webhook,webhookStatus,state.ui.mainLastUpdate))
        local c=state.ui.collection
        state.ui.label(collectionLabel,reportLine("Collections",c.enabled(),c.status,c.lastUpdate))
        state.ui.label(mainAge,state.webhook and age(state.ui.mainLastAt) or "")
        state.ui.label(collectionAge,c.enabled() and age(c.lastAt) or "")
    end
    state.ui.collection.refresh=state.ui.refreshConnection
    onThemeChanged(state.ui.refreshConnection)
    state.ui.refreshConnection()
    if type(connectionCard.WhileVisible)=="function" then connectionCard:WhileVisible(1,state.ui.refreshConnection) end
    local alertCard = reportPage:Card({Title = "Alerts", Side = "Right", Icon = "bell"})
    addCardDivider(alertCard)
    option(alertCard, "nearAlerts", "An alert when someone comes close")
    alertCard:Slider({Title = "Near distance", Flag = "nearDistance", DependsOn={Flag="nearAlerts",Mode="Hide"}, Min = 10, Max = 300, Step = 5,
        Default = nearDistance, Suffix = " st", Icons = {From = "minus", To = "plus"}, Callback = function(value)
            if type(value) == "number" and value == value and value > 0 and value < math.huge then nearDistance = value end
        end})
    alertCard:Input({Title = "Crystal goal", Flag = "crystalGoal", Placeholder = "0 = off", Numeric = true,
        Callback = function(value)
            local n = tonumber(value)
            if n and n >= 0 and n < math.huge then crystalGoal = math.floor(n); clearAlert("goal") end
        end})
    alertCard:Input({Title = "Discord user ID", Flag = "mentionId", Placeholder = "optional",
        Validate = function(value)
            if value == "" then return nil end
            local ok = value:match("^%d+$") ~= nil
            return ok, ok and "Alerts will mention you" or "Digits only (Discord: Copy User ID)"
        end,
        Callback = function(value) mentionId = tostring(value or ""):match("^%s*(.-)%s*$") end})



    end
    do
    local performanceTab = uiWindow:Tab({Title = "Performance"})
    local performance = performanceTab:Page("Overview", {Compact = false})
    local visuals = performance:Card({Title = "Optimization", Side = "Left", Icon = "monitor"})
    addCardDivider(visuals)
    option(visuals, "fps", "Visual-only; off restores changes.")
    visuals:Dropdown({Title = "Optimization mode", Flag = "fpsBoosterMode", DependsOn={Flag="fps",Mode="Hide"}, Items = {"Balanced", "Aggressive", "Adaptive"}, Default = "Balanced",
        Callback = function(v) env.QustahPerformance:SetMode(type(v) == "table" and v[1] or v) end})
    option(visuals, "black", "F4 · menu stays usable.")
    option(visuals, "idle", "Virtual input when Roblox reports idle.")
    local statsCard=performance:Card({Title="Live Performance",Side="Right",Icon="activity"})
    local metrics={}
    local titles={"Current FPS","Average FPS","Current ping","Average ping"}
    for i=1,2 do
        local row=statsCard:Row({Widths={1,1}})
        for j=1,2 do
            local tile=row:Group({Title=titles[(i-1)*2+j]})
            local value=tile:Label({Text="—"})
            value:SetColor(j==1 and i==1 and "accent" or "text")
            value.Row.Font=Enum.Font.GothamMedium
            value.Row.TextSize=16
            value.Row.TextXAlignment=Enum.TextXAlignment.Center
            metrics[#metrics+1]=value
        end
    end
    local recentFPS=statsCard:Info({Title="Recent FPS (~60s)",Value="—"})
    local uptimeRow=statsCard:Info({Title="Uptime",Value="—"})
    local selectedProfile=statsCard:Info({Title="Optimization mode",Value="—"})
    local profileLabel=statsCard:Info({Title="Active profile",Value="—"})
    local function refreshPerformance()
        local p=env.QustahPerformance
        local seconds=math.max(0,math.floor(os.clock()-state.ui.started))
        local uptime=string.format("%dh %02dm",math.floor(seconds/3600),math.floor(seconds%3600/60))
        local values={p.fps and string.format("%.0f",p.fps) or "—",
            p.averageFPS and string.format("%.0f",p.averageFPS) or "—",
            p.currentPing and string.format("%.0f ms",p.currentPing) or "—",
            p.averagePing and string.format("%.0f ms",p.averagePing) or "—"}
        for i,element in ipairs(metrics) do state.ui.label(element,values[i]) end
        state.ui.label(recentFPS,p.recentFPS and string.format("%.0f",p.recentFPS) or "—")
        state.ui.label(uptimeRow,uptime)
        state.ui.label(selectedProfile,state.fps and tostring(p.mode) or "")
        state.ui.label(profileLabel,state.fps and p.mode=="Adaptive" and tostring(p.tier) or "")
        state.ui.role(selectedProfile,state.fps and "accent" or "muted")
        state.ui.role(profileLabel,state.fps and "accent" or "muted")
    end
    if type(statsCard.WhileVisible)=="function" then statsCard:WhileVisible(1,refreshPerformance) else refreshPerformance() end


    end
    uiWindow:SettingsTab({Simple = true, Icon = false})
    -- Only remove the library's built-in compact header rule on the Settings Menu card.
    for card in pairs(uiWindow._cards or {}) do
        if card.title == "Menu" then
            local heading = card.frame and card.frame:FindFirstChild("Heading")
            local rule = heading and heading:FindFirstChild("Rule")
            if rule and rule:IsA("Frame") then
                rule.Visible = false
            end
        end
    end
    end
    buildUI()
end
-- (the loops below in their own scope too, for the same 200-local limit)
do
    updateButtons()
    task.spawn(function()
        while running do
            local ok, err = env.QustahPerformance:Call("Hatch", hatchStep)
            if not ok then
                inputError = "Hatch: " .. tostring(err)
                finishHatch("Error: stopped")
                alert("hatchError", "Hatch error", tostring(err))
            end
            task.wait(0.25)
        end
    end)
    task.spawn(function()
        while running do
            if state.spot then
                local ok, err = env.QustahPerformance:Call("Best spot (elapsed)", refreshSpot)
                if not ok then clearSpot(); inputError = "Spot guide: " .. tostring(err); spotText("Guide error") end
            end
            task.wait(3)
        end
    end)
    connect(Input.WindowFocusReleased, function() focused = false; aiming = nil; release(); freeCursor() end)
    connect(Input.WindowFocused, function() focused = true end)
    connect(Input.InputBegan, function(input, processed)
        if processed then return end
        if input.KeyCode == Enum.KeyCode.F4 then
            state.black = not state.black
            blackGui.Enabled = state.black
            updateButtons()
        elseif input.KeyCode == Enum.KeyCode.F8 then
            stop()
        end
    end)

    -- Observe frame activity for diagnostics without requiring render events to fire.
    connect(RunService.RenderStepped, function() lastRender = os.clock() end)
    connect(RunService.Heartbeat, function() lastHeartbeat = os.clock() end)
    local function blocked()
        if uiWindow and uiWindow.visible then return true end
        if (not focused and not state.background) or Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return true end
        local gameGui = player.PlayerGui:FindFirstChild("GameGui")
        local shop = gameGui and gameGui:FindFirstChild("ShopGui")
        return shop and shop:IsA("GuiObject") and shop.Visible
    end
    -- Quest state is Misc[questName].Value: "level=notstarted", "level=count",
    -- or "level=completed". Matches LocalSetup.acceptquest; never alters rewards.
    local questRetries = setmetatable({}, {__mode = "k"})
    local function questText(message)
        questStatus = message
        state.ui.label(questLabel,(message=="OFF" or message=="Paused") and "" or message)
    end
    local function questStep()
        if not running or not state.quest then questText("OFF"); return end
        if not state.auto then questText("Paused"); return end
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not root or not humanoid or humanoid.Health <= 0 then questText("Waiting for character"); return end
        local world = worldFolder(root)
        questWorldName = world and world.Name or "none"
        if not world then questText("No nearby world found"); return end
        local storage = game:GetService("ReplicatedStorage")
        local quests = storage:FindFirstChild("Quests")
        local remote = storage:FindFirstChild("ClientEvent")
        local misc = player:FindFirstChild("Misc")
        local questval = misc and misc:FindFirstChild("questval")
        if not quests or not remote or not remote:IsA("RemoteEvent") or not questval
            or not (questval:IsA("IntValue") or questval:IsA("NumberValue")) then
            questText("Waiting for quest data"); return
        end
        local total, activeCount, completed, missing = 0, 0, 0, 0
        local pending, details = nil, {}
        for _, quest in ipairs(quests:GetChildren()) do
            local target = quest:FindFirstChild("Target")
            -- Use the game's world metadata, never guessed quest-name prefixes.
            if target and target:IsA("StringValue") and target.Value == world.Name then
                total = total + 1
                local value = misc:FindFirstChild(quest.Name)
                if value and value:IsA("StringValue") then
                    local level, progress = value.Value:match("^(%d+)=(.+)$")
                    details[#details + 1] = quest.Name .. ": " .. value.Value
                    if level and tonumber(level) >= 1 then
                        if state.ui.questComplete(level,progress) then completed=completed+1
                        elseif tonumber(progress) then activeCount = activeCount + 1
                        elseif progress == "completed" then -- intermediate stage awaiting transition
                        elseif progress == "notstarted" and not pending
                            and tonumber(level) <= 10 -- Never accept stage 11+ in any world.
                            and os.clock() >= (questRetries[value] or 0) then
                            pending = {value = value, level = level, name = quest.Name, old = value.Value}
                        elseif progress ~= "notstarted" then missing = missing + 1 end
                    else missing = missing + 1 end
                else
                    missing = missing + 1
                    details[#details + 1] = quest.Name .. ": missing local data"
                end
            end
        end
        questDetails = table.concat(details, " | ")
        if pending then
            -- One request per tick. Existing active quests, including quests from
            -- other worlds, are neither reset nor abandoned.
            local value = pending.value
            local active = pending.level .. "=0"
            questRetries[value] = os.clock() + 3
            value.Value = active
            questval.Value = questval.Value + 1
            local ok, err = pcall(function() remote:FireServer("startquest", pending.name) end)
            if not ok then
                if value.Parent and value.Value == active then
                    value.Value = pending.old
                    questval.Value = math.max(0,questval.Value - 1)
                end
                inputError = "Quest request: " .. tostring(err)
                questText(world.Name .. " | Request error")
            else
                questText(world.Name .. " | Start requested")
            end
        elseif total == 0 then
            questText(world.Name .. " | No matching quests")
        else
            questText(string.format("%s | %d active / %d done / %d waiting", world.Name,
                activeCount, completed, total - activeCount - completed))
        end
    end
    -- Separate from the bow's reload waits. Completion changes the state back to
    -- notstarted with the next level; only then is the next request sent.
    task.spawn(function()
        while running do
            local ok, err = env.QustahPerformance:Call("Quest", questStep)
            if not ok then inputError = "Quest: " .. tostring(err); questText("Error") end
            task.wait(0.5)
        end
    end)
    applyFlags()
    setFPS(state.fps)


    -- Range wallbang: independent of shooting; preserve support under the character.
    do
        local saved = {}
        local function restore(part)
            local old = saved[part]
            if not old then return end
            saved[part] = nil
            pcall(function()
                if part.CanCollide == false then part.CanCollide = old[1] end
                if part.CanQuery == false then part.CanQuery = old[2] end
                if part.CanTouch == false then part.CanTouch = old[3] end
            end)
        end
        restorePassable = function()
            for part in pairs(saved) do restore(part) end
        end
        local function protected(part, targets)
            local node = part
            while node and node ~= workspace do
                if targets[node] or node.Name:lower() == "target" or node.Name == "aimlgnore"
                    or (node:IsA("Model") and node:FindFirstChildOfClass("Humanoid")) then return true end
                node = node.Parent
            end
            return false
        end
        local function refresh()
            local tool, root, range = weapon()
            if not state.passThrough or not tool then restorePassable(); return end
            if state.wallbangNearStop then
                for _, other in ipairs(Players:GetPlayers()) do
                    if other ~= player then
                        local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
                        if theirs and (theirs.Position - root.Position).Magnitude <= state.wallbangNearDistance then
                            restorePassable()
                            scan.passLog = "Paused: nearby player"
                            return
                        end
                    end
                end
            end
            -- Previously opened parts are not queryable. Restore only possible floor candidates
            -- before the support rays, then keep the other opened parts in the saved set.
            local function boxDistance(part, position)
                local v = part.CFrame:PointToObjectSpace(position)
                local h = part.Size * 0.5
                return Vector3.new(math.max(0,math.abs(v.X)-h.X), math.max(0,math.abs(v.Y)-h.Y), math.max(0,math.abs(v.Z)-h.Z)).Magnitude
            end
            local floorCenter = root.Position - Vector3.new(0,6,0)
            for part in pairs(saved) do
                if not part.Parent or boxDistance(part,root.Position) > range
                    or boxDistance(part,floorCenter) <= 7 then restore(part) end
            end
            local excluded = {player.Character}
            if spotFolder then excluded[#excluded + 1] = spotFolder end
            local ray = RaycastParams.new()
            ray.FilterType = Enum.RaycastFilterType.Exclude
            ray.FilterDescendantsInstances = excluded
            ray.RespectCanCollide = true
            ray.IgnoreWater = true
            local floor = {}
            for _, x in ipairs({-2, 0, 2}) do
                for _, z in ipairs({-2, 0, 2}) do
                    local hit = workspace:Raycast(root.Position + Vector3.new(x, 0, z), Vector3.new(0, -12, 0), ray)
                    if hit then floor[hit.Instance] = true end
                end
            end
            local targets = {}
            for ref in pairs(refs) do
                local model = ref:FindFirstAncestorOfClass("Model")
                if model then targets[model] = true end
            end
            local overlap = OverlapParams.new()
            overlap.FilterType = Enum.RaycastFilterType.Exclude
            overlap.FilterDescendantsInstances = excluded
            local count = 0
            for part in pairs(saved) do
                if floor[part] or protected(part, targets) then restore(part)
                else
                    if part.CanCollide or part.CanQuery or part.CanTouch then
                        part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
                    end
                    count += 1
                end
            end
            for _, part in ipairs(workspace:GetPartBoundsInRadius(root.Position, range, overlap)) do
                if part:IsA("BasePart") and not saved[part] and not part:IsA("Terrain") and not floor[part] and not protected(part, targets) then
                    saved[part] = {part.CanCollide, part.CanQuery, part.CanTouch}
                    part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
                    count += 1
                end
            end
            scan.passLog = string.format("Range: %g | opened: %d", range, count)
        end
        local nextRefresh = 0
        connect(RunService.Heartbeat, function()
            if not running then return end
            if not state.passThrough then
                if next(saved) then restorePassable() end
                nextRefresh = 0
                return
            end
            if os.clock() < nextRefresh then return end
            nextRefresh = os.clock() + 0.1
            local ok, err = env.QustahPerformance:Call("Range refresh", refresh)
            if not ok then restorePassable(); inputError = "Range wallbang: " .. tostring(err) end
        end)
    end

    task.spawn(function()
        local nextShot = 0
        local aimedSince, aimedAt = 0, nil -- when the current target was first aimed at (the camera turns in a frame or two)
        while running do
            local ok, err = pcall(function()
                applyFlags()
                if state.chestTrip then aiming = nil; release(); freeCursor(); return end
                if not state.auto then text("Auto aim + fire OFF"); aiming = nil; release(); freeCursor(); return end
                local tool, root, range, fire = weapon()
                local world = worldFolder(root)
                if blocked() then text("Paused: focus / menu / typing"); aiming = nil; release(); return end
                if not tool then text("Equip your bow"); aiming = nil; release(); return end
                if not world then text("No world TargetSpawns found"); aiming = nil; release(); return end
                local startedScan = os.clock()
                local part, spawn = chooseTarget(world, root, range)
                env.QustahPerformance:Record("Target scan", os.clock() - startedScan)
                if not part then
                    local nearest = scan.nearest < math.huge and string.format("%.1f", scan.nearest) or "none"
                    text(string.format("Range: %g studs | Targets: %d\nNearest: %s studs", range, scan.total, nearest))
                    aiming = nil; release(); return
                end
                if aimedAt ~= part then aimedAt, aimedSince = part, os.clock() end
                aiming = part
                if os.clock() < nextShot then
                    text((silentMode() and "Silent aim" or backgroundMode() and "Background" or "Cursor LOCKED") .. " | Reloading"); return
                end
                -- The render callback keeps LockCenter active throughout this wait and reloads.
                -- (a new target gets 0.06 s for the camera to turn; one aimed at through the reload is ready at once)
                local settle = 0.06 - (os.clock() - aimedSince)
                if settle > 0 then task.wait(settle) end
                if not running or not state.auto or blocked() then release(); return end
                local current, currentRoot, currentRange = weapon()
                if current ~= tool or not part.Parent or spawnWorld[spawn] ~= world
                    or (spawn.Position - currentRoot.Position).Magnitude > currentRange then
                    aiming = nil; return
                end
                local silent, background = silentMode(), backgroundMode()
                local point
                if silent then
                    -- the camera stays where you look; the click goes into Roblox only, at a spot no game menu covers
                    -- (where it lands does not matter: the bow is told the target), so your cursor may sit on a menu
                    point = freeSpot()
                    if not point then text("Silent aim: the whole screen is covered by menus"); return end
                else
                    point = aimPoint(part)
                    if not point then text("Waiting for camera alignment"); return end
                end
                cursorPoint = point
                if silent then
                    cursorError = 0
                elseif background then
                    -- no cursor lock here: the camera must have turned onto the target (it is at the viewport's centre)
                    local camera = workspace.CurrentCamera
                    cursorError = (camera.ViewportSize / 2 - point).Magnitude
                    if cursorError > 3 then text("Background: turning to the target..."); return end
                else
                    cursorError = (Input:GetMouseLocation() - point).Magnitude
                    if Input.MouseBehavior ~= Enum.MouseBehavior.LockCenter or cursorError > 3 then
                        text("Locking actual cursor..."); return
                    end
                end
                if silent then silentShot(part) end
                local pressedAt = os.clock()
                press(point)
                task.wait(0.08)
                release()
                -- (the bow may read the mouse when the button goes up: the hook keeps answering a moment longer)
                if silent then silentDone() end
                shots = shots + 1
                lastShotAt = os.clock()
                clearAlert("error")
                -- The bow's own reload time, counted from the press (no upper cap: a slow bow is not clicked before it
                -- has reloaded), 30% shorter while the "+30% Fire Rate" value is on as the bow sees it (the pass, or
                -- the local switch), as the original script counted it; never under 0.56 s, plus a 0.02 s margin.
                local reload = tool:FindFirstChild("ReloadTime")
                local base = reload and (reload:IsA("IntValue") or reload:IsA("NumberValue")) and reload.Value or 1
                local rate = player:FindFirstChild("+30% Fire Rate")
                local boosted = rate and rate:IsA("BoolValue") and rate.Value
                local interval = boosted and base * 0.7 or base
                nextShot = pressedAt + math.max(0.56, interval) + 0.02
                text(string.format("%s | %g studs\n%d/%d targets in range",
                    silent and "Silent aim" or background and "Background shooting" or "Cursor LOCKED",
                    range, scan.inRange, scan.total))
            end)
            release()
            if not ok then
                release()
                state.auto = false
                aiming = nil
                freeCursor()
                inputError = tostring(err)
                updateButtons()
                warn("[Qustah] Input error: "..tostring(err)); text("Input error")
                alert("error", "Auto fire stopped by an error", inputError .. "\nAuto aim + fire was switched off.")
                warn("Target Assist: " .. inputError)
            end
            -- (during a reload the loop wakes when the bow is ready, not on the next 0.1 s tick)
            local untilReady = nextShot - os.clock()
            task.wait(state.auto and aiming and untilReady > 0 and math.min(0.1, untilReady) or 0.1)
        end
        aiming = nil
        release()
    end)
end