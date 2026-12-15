-- Qustah · Projectile Spy
-- Writes down everything that appears in workspace.projectileparent: each new object with everything inside it
-- (names, classes, values, the useful properties of parts, meshes, effects, movers and attributes), when it came,
-- who stood closest when it came and how long it stayed. The same kind of projectile again is only counted, not
-- written twice; the life of the first few of each kind is followed: values that change (touch, slowdown...),
-- properties and attributes that change, how it moves, what it touches, what is added or removed inside it.
-- While a projectile is out (and a few seconds after), the rest of the game is watched too: what is added to or
-- removed from the characters, your player and the workspace, values that change (a "slowdown" put on someone, a
-- counter going up), humanoid speed / health / state changes. The weather (rain) and your aim marker (…mouse) do not
-- count as projectiles for this. Each new kind is printed whole in the console, the full report is put on the clipboard as it grows
-- and kept in QustahSpy/projectiles.txt (when the executor can); F8 copies it again, F7 stops the spy.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local player = Players.LocalPlayer

-- a second run replaces the first one
local env = getgenv and getgenv() or _G
if env.QustahProjectileSpy then pcall(env.QustahProjectileSpy.Stop) end

local spy = { running = true, connections = {}, world = {} }
env.QustahProjectileSpy = spy

local maxUnique = 150                           -- different projectile kinds written out in full
local followPerKind = 3                         -- how many of each kind get their whole life written down
local maxLifeLines = 80                         -- lines per followed life
local followFor = 15                            -- seconds a life is followed at most
local settleTime = 0.15                         -- a new object fills itself in over a frame or two: look after this
local filePath = "QustahSpy/projectiles.txt"

local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Projectile Spy", Text = text, Duration = 4 }) end)
end
local function connect(signal, fn)
    local c = signal:Connect(fn)
    spy.connections[#spy.connections + 1] = c
    return c
end

----- describing an object -----
local fmt
function fmt(v)
    local t = typeof(v)
    if t == "Vector3" then return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z) end
    if t == "Vector2" then return string.format("(%.2f, %.2f)", v.X, v.Y) end
    if t == "CFrame" then local p = v.Position return string.format("CFrame(%.2f, %.2f, %.2f)", p.X, p.Y, p.Z) end
    if t == "Color3" then return string.format("rgb(%d, %d, %d)", math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5)) end
    if t == "Instance" then return v:GetFullName() end
    if t == "NumberRange" then return string.format("%g..%g", v.Min, v.Max) end
    if t == "EnumItem" then return tostring(v.Name) end
    if t == "NumberSequence" then
        local k = v.Keypoints
        return string.format("Seq(%g -> %g, %d points)", k[1].Value, k[#k].Value, #k)
    end
    if t == "ColorSequence" then
        local k = v.Keypoints
        return "Seq(" .. fmt(k[1].Value) .. " -> " .. fmt(k[#k].Value) .. ")"
    end
    if t == "string" then return string.format("%q", v) end
    return tostring(v)
end

-- the properties worth knowing per kind of object (read safely: some are not there on every executor)
local wanted = {
    { "BasePart", { "Size", "Position", "Orientation", "AssemblyLinearVelocity", "AssemblyAngularVelocity", "Anchored",
        "CanCollide", "CanTouch", "CanQuery", "CollisionGroup", "Transparency", "Reflectance", "Color", "Material", "Massless",
        "CastShadow", "Locked" } },
    { "MeshPart", { "MeshId", "TextureID" } },
    { "SpecialMesh", { "MeshType", "MeshId", "TextureId", "Scale", "Offset", "VertexColor" } },
    { "Decal", { "Texture", "Transparency" } },
    { "Sound", { "SoundId", "Volume", "PlaybackSpeed", "Playing" } },
    { "ParticleEmitter", { "Texture", "Rate", "Lifetime", "Speed", "Enabled", "Size", "Transparency", "Color",
        "LightEmission", "LightInfluence", "SpreadAngle", "Rotation", "RotSpeed", "Acceleration", "Drag", "LockedToPart",
        "EmissionDirection", "Shape", "ZOffset", "TimeScale", "Orientation" } },
    { "Trail", { "Texture", "Lifetime", "Enabled", "Color", "Transparency", "WidthScale", "Attachment0", "Attachment1" } },
    { "Beam", { "Texture", "Width0", "Width1", "Enabled", "Color", "Transparency", "Attachment0", "Attachment1" } },
    { "Light", { "Brightness", "Range", "Color", "Enabled" } },
    { "BodyVelocity", { "Velocity", "MaxForce", "P" } },
    { "BodyPosition", { "Position", "MaxForce", "P", "D" } },
    { "BodyGyro", { "CFrame", "MaxTorque" } },
    { "BodyForce", { "Force" } },
    { "LinearVelocity", { "VectorVelocity", "MaxForce" } },
    { "AlignPosition", { "Position", "MaxForce", "Responsiveness" } },
    { "Attachment", { "Position", "Orientation" } },
    { "Explosion", { "BlastRadius", "BlastPressure", "Position" } },
    { "Fire", { "Size", "Heat", "Color" } },
    { "Smoke", { "Size", "Opacity", "RiseVelocity" } },
    { "BillboardGui", { "Size", "StudsOffset", "AlwaysOnTop", "Adornee" } },
    { "TextLabel", { "Text" } },
    { "Highlight", { "FillColor", "OutlineColor", "FillTransparency", "Adornee" } },
    { "JointInstance", { "Part0", "Part1" } },
    { "WeldConstraint", { "Part0", "Part1" } },
    { "Humanoid", { "Health", "MaxHealth", "WalkSpeed" } },
    { "BaseScript", { "Enabled" } },
    { "ModuleScript", {} },
    { "TouchTransmitter", {} },
}
local function propsOf(inst)
    local out = {}
    if inst:IsA("ValueBase") then
        local ok, v = pcall(function() return inst.Value end)
        out[#out + 1] = "Value = " .. (ok and fmt(v) or "?")
    end
    for _, entry in ipairs(wanted) do
        if inst:IsA(entry[1]) then
            for _, prop in ipairs(entry[2]) do
                local ok, v = pcall(function() return inst[prop] end)
                if ok and v ~= nil then out[#out + 1] = prop .. " = " .. fmt(v) end
            end
        end
    end
    local ok, attributes = pcall(function() return inst:GetAttributes() end)
    if ok then
        for name, v in pairs(attributes) do out[#out + 1] = "@" .. name .. " = " .. fmt(v) end
    end
    return out
end

-- the whole tree, one line per object, children indented
local function describe(inst, depth, lines)
    lines[#lines + 1] = string.rep("  ", depth) .. inst.Name .. " [" .. inst.ClassName .. "]"
    for _, prop in ipairs(propsOf(inst)) do lines[#lines + 1] = string.rep("  ", depth + 2) .. prop end
    for _, child in ipairs(inst:GetChildren()) do describe(child, depth + 1, lines) end
    return lines
end

-- what makes two projectiles "the same kind": their names and classes, not where they are
local function signature(inst)
    local parts = {}
    local function walk(o, depth)
        parts[#parts + 1] = depth .. o.Name .. ":" .. o.ClassName
        for _, c in ipairs(o:GetChildren()) do walk(c, depth + 1) end
    end
    walk(inst, 0)
    table.sort(parts)
    return table.concat(parts, "|")
end

local function positionOf(inst)
    if inst:IsA("BasePart") then return inst.Position end
    local part = inst:FindFirstChildWhichIsA("BasePart", true)
    return part and part.Position
end
-- the player standing closest to where it appeared (usually who fired it)
local function nearestPlayer(position)
    if not position then return "?" end
    local best, bestDistance = nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
        if root then
            local d = (root.Position - position).Magnitude
            if d < bestDistance then best, bestDistance = p, d end
        end
    end
    if not best then return "?" end
    return string.format("%s (%.0f studs%s)", best.Name, bestDistance, best == player and ", you" or "")
end

----- the report -----
local started = os.clock()
local header = {
    "Qustah Projectile Spy",
    "PlaceId " .. game.PlaceId .. " - JobId " .. game.JobId,
    "started " .. os.date("%Y-%m-%d %H:%M:%S"),
    "",
}
local kinds, order = {}, {}                     -- [signature] = { count, firstLines, lifetimes }
local total = 0

local function report()
    local lines = table.clone(header)
    lines[#lines + 1] = string.format("%d objects seen, %d kinds", total, #order)
    lines[#lines + 1] = ""
    for index, sig in ipairs(order) do
        local kind = kinds[sig]
        local life = "still there"
        if #kind.lifetimes > 0 then
            local sum = 0
            for _, t in ipairs(kind.lifetimes) do sum += t end
            life = string.format("stays %.2f s on average", sum / #kind.lifetimes)
        end
        lines[#lines + 1] = string.format("===== #%d  %s  x%d  (%s)", index, kind.name, kind.count, life)
        for _, line in ipairs(kind.lines) do lines[#lines + 1] = line end
        for n, life in ipairs(kind.lives) do
            lines[#lines + 1] = string.format("  -- life of #%d (%s):", n, life[1])
            for k = 2, #life do lines[#lines + 1] = "    " .. life[k] end
        end
        lines[#lines + 1] = ""
    end
    if #spy.world > 0 then
        lines[#lines + 1] = string.format("===== Elsewhere while projectiles were out (%d)", #spy.world)
        for _, line in ipairs(spy.world) do lines[#lines + 1] = "  " .. line end
    end
    return table.concat(lines, "\n")
end

-- the report goes to the file and the clipboard a second after the last change (so a burst writes once)
local saveQueued = false
local function save()
    if saveQueued then return end
    saveQueued = true
    task.delay(1, function()
        saveQueued = false
        if not spy.running then return end
        local text = report()
        pcall(function()
            if not writefile then return end
            if makefolder and isfolder and not isfolder("QustahSpy") then makefolder("QustahSpy") end
            writefile(filePath, text)
        end)
        if setclipboard then pcall(setclipboard, text) end
    end)
end

----- elsewhere: what changes in the rest of the game while a projectile is out -----
local maxWorldLines = 600
local windowAfter = 3                           -- seconds after a projectile is gone that changes still count
local activeUntil = 0
local lastSpawn = { at = 0, name = "?" }
local function background(inst) return inst.Name == "rain" or inst.Name:sub(-5) == "mouse" end
-- a projectile (not the weather nor the aim marker) opens the window; it stays open until a few seconds after it goes
local function openWindow(inst)
    if background(inst) then return end
    lastSpawn = { at = os.clock(), name = inst.Name }
    activeUntil = math.max(activeUntil, os.clock() + 5)
    local c
    c = inst.AncestryChanged:Connect(function(_, parent)
        if parent == nil then
            c:Disconnect()
            activeUntil = math.max(activeUntil, os.clock() + windowAfter)
        end
    end)
    spy.connections[#spy.connections + 1] = c
end
local function where(inst)
    local model = inst:FindFirstAncestorOfClass("Model")
    local who = model and Players:GetPlayerFromCharacter(model)
    if who then return "[" .. (who == player and "you" or who.Name) .. "] " .. inst:GetFullName():sub(#model:GetFullName() + 2) end
    return inst:GetFullName()
end
local function worldLog(text)
    if not spy.running or os.clock() > activeUntil or #spy.world >= maxWorldLines then return end
    local line = string.format("+%.2f s after %s  %s", os.clock() - lastSpawn.at, lastSpawn.name, text)
    spy.world[#spy.world + 1] = line
    print("[Projectile Spy] elsewhere: " .. line)
    save()
end
local function insideProjectiles(inst)
    local folder = workspace:FindFirstChild("projectileparent")
    return folder and (inst == folder or inst:IsDescendantOf(folder))
end

-- values and humanoid properties of one tree (a character, your player): changes are written while the window is open
local humanoidProps = { "WalkSpeed", "JumpPower", "JumpHeight", "Health", "MaxHealth", "PlatformStand", "Sit", "AutoRotate" }
local hooked = setmetatable({}, { __mode = "k" })
local function hookValue(d)
    if hooked[d] then return end
    hooked[d] = true
    if d:IsA("ValueBase") then
        local last = d.Value
        connect(d.Changed, function()
            local now = d.Value
            worldLog(string.format("value %s: %s -> %s", where(d), fmt(last), fmt(now)))
            last = now
        end)
    elseif d:IsA("Humanoid") then
        for _, prop in ipairs(humanoidProps) do
            local ok, last = pcall(function() return d[prop] end)
            if ok then
                connect(d:GetPropertyChangedSignal(prop), function()
                    local now = d[prop]
                    worldLog(string.format("%s.%s: %s -> %s", where(d), prop, fmt(last), fmt(now)))
                    last = now
                end)
            end
        end
        connect(d.StateChanged, function(old, new) worldLog(string.format("%s state: %s -> %s", where(d), old.Name, new.Name)) end)
    elseif d:IsA("BasePart") and d.Name == "HumanoidRootPart" then
        connect(d:GetPropertyChangedSignal("Anchored"), function() worldLog(string.format("%s.Anchored = %s", where(d), tostring(d.Anchored))) end)
    end
    connect(d.AttributeChanged, function(name) worldLog(string.format("%s @%s = %s", where(d), name, fmt(d:GetAttribute(name)))) end)
end
local function watchTree(root)
    hookValue(root)
    for _, d in ipairs(root:GetDescendants()) do hookValue(d) end
    connect(root.DescendantAdded, function(d) hookValue(d) end)
end
-- every character (now and when they respawn), your player (statz, backpack...)
local function watchPlayer(p)
    if p.Character then watchTree(p.Character) end
    connect(p.CharacterAdded, watchTree)
end
for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
connect(Players.PlayerAdded, watchPlayer)
watchTree(player)
-- anything added to or removed from the workspace (outside the projectiles) or your player
local function added(d)
    if insideProjectiles(d) or os.clock() > activeUntil then return end
    local extra = ""
    if d:IsA("ValueBase") then extra = "  Value = " .. fmt(d.Value) end
    worldLog(string.format("added %s [%s]%s", where(d), d.ClassName, extra))
end
local function removed(d)
    if insideProjectiles(d) or os.clock() > activeUntil then return end
    worldLog(string.format("removed %s [%s]", where(d), d.ClassName))
end
connect(workspace.DescendantAdded, added)
connect(workspace.DescendantRemoving, removed)
connect(player.DescendantAdded, added)
connect(player.DescendantRemoving, removed)

-- which player a part belongs to (a hit on someone), or nil
local function playerOf(part)
    local model = part and part:FindFirstAncestorOfClass("Model")
    return model and Players:GetPlayerFromCharacter(model)
end
local watchedProps = { "Size", "Transparency", "CanTouch", "CanCollide", "Anchored", "Color", "Enabled", "Rate" }

-- The life of one projectile, line by line ("+0.42 s  ..."): its values, properties and attributes as they change,
-- how it moves (every 0.1 s, when it moved), what it touches, what is added or removed inside it, when it goes.
local function followLife(inst, born, life, title)
    local conns = {}
    local done = false
    local function log(text)
        if done or #life >= maxLifeLines then return end
        life[#life + 1] = string.format("+%.2f s  %s", os.clock() - born, text)
        save()
    end
    local function rel(d) return d == inst and inst.Name or d:GetFullName():sub(#inst:GetFullName() + 2) end
    local function hook(signal, fn)
        local c = signal:Connect(fn)
        conns[#conns + 1] = c
        spy.connections[#spy.connections + 1] = c
    end
    local touched = {}
    local function watchOne(d)
        if d:IsA("ValueBase") then
            local last = d.Value
            hook(d.Changed, function()
                local now = d.Value
                log(string.format("value %s: %s -> %s", rel(d), fmt(last), fmt(now)))
                last = now
            end)
        end
        for _, prop in ipairs(watchedProps) do
            local ok, signal = pcall(function() return d:GetPropertyChangedSignal(prop) end)
            if ok and signal and not d:IsA("ValueBase") then
                hook(signal, function()
                    local okRead, v = pcall(function() return d[prop] end)
                    if okRead then log(string.format("%s.%s = %s", rel(d), prop, fmt(v))) end
                end)
            end
        end
        hook(d.AttributeChanged, function(name) log(string.format("%s @%s = %s", rel(d), name, fmt(d:GetAttribute(name)))) end)
        if d:IsA("BasePart") then
            hook(d.Touched, function(hit)
                if touched[hit] or #life >= maxLifeLines then return end
                touched[hit] = true
                local who = playerOf(hit)
                log(string.format("%s touched %s%s", rel(d), hit:GetFullName(), who and (" (player " .. who.Name .. ")") or ""))
            end)
        end
    end
    for _, d in ipairs(inst:GetDescendants()) do watchOne(d) end
    watchOne(inst)
    hook(inst.DescendantAdded, function(d)
        log(string.format("added %s [%s]  %s", rel(d), d.ClassName, table.concat(propsOf(d), ", ")))
        watchOne(d)
    end)
    hook(inst.DescendantRemoving, function(d) log(string.format("removed %s [%s]", rel(d), d.ClassName)) end)

    local function finish(reason)
        if done then return end
        log(reason)
        done = true
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        -- (the console gets the whole life too, once it is over)
        local body = {}
        for k = 2, #life do body[#body + 1] = "    " .. life[k] end
        print(string.format("[Projectile Spy] life of %s (%s):\n%s", title, life[1], table.concat(body, "\n")))
    end
    hook(inst.AncestryChanged, function(_, parent)
        if parent == nil then finish(string.format("gone (lived %.2f s)", os.clock() - born)) end
    end)
    -- movement: logged when it moved more than a stud since the last line
    task.spawn(function()
        local lastPos = positionOf(inst)
        local lastTime = os.clock()
        while not done and spy.running and os.clock() - born < followFor do
            task.wait(0.1)
            if done or not inst.Parent then break end
            local pos = positionOf(inst)
            if pos and lastPos and (pos - lastPos).Magnitude > 1 then
                local speed = (pos - lastPos).Magnitude / math.max(os.clock() - lastTime, 0.01)
                log(string.format("moved to %s (%.0f studs/s)", fmt(pos), speed))
                lastPos, lastTime = pos, os.clock()
            end
        end
        if not done and inst.Parent then finish(string.format("still there after %d s (no longer followed)", followFor)) end
    end)
end

local function record(inst)
    total += 1
    openWindow(inst)
    local born = os.clock()
    task.wait(settleTime)
    if not spy.running then return end
    local sig = signature(inst)
    local kind = kinds[sig]
    if not kind then
        if #order >= maxUnique then return end
        local lines = {
            string.format("  first seen %.1f s after start - near %s", born - started, nearestPlayer(positionOf(inst))),
        }
        describe(inst, 1, lines)
        kind = { name = inst.Name .. " [" .. inst.ClassName .. "]", count = 0, lines = lines, lifetimes = {}, lives = {} }
        kinds[sig] = kind
        order[#order + 1] = sig
        print(string.format("[Projectile Spy] new kind #%d: %s\n%s", #order, kind.name, table.concat(lines, "\n")))
    end
    kind.count += 1
    if #kind.lives < followPerKind then
        local life = { string.format("near %s", nearestPlayer(positionOf(inst))) }
        kind.lives[#kind.lives + 1] = life
        followLife(inst, born, life, string.format("#%d %s, %d/%d", table.find(order, sig), kind.name, #kind.lives, followPerKind))
    end
    -- how long it stays
    local gone
    gone = inst.AncestryChanged:Connect(function(_, parent)
        if parent == nil then
            gone:Disconnect()
            if #kind.lifetimes < 50 then kind.lifetimes[#kind.lifetimes + 1] = os.clock() - born end
            save()
        end
    end)
    spy.connections[#spy.connections + 1] = gone
    save()
end

----- watching -----
local function watch(folder)
    for _, child in ipairs(folder:GetChildren()) do task.spawn(record, child) end
    connect(folder.ChildAdded, function(child) task.spawn(record, child) end)
    notify("Watching projectileparent · F8 copy · F7 stop")
end
task.spawn(function()
    local folder = workspace:FindFirstChild("projectileparent") or workspace:WaitForChild("projectileparent", 30)
    if not spy.running then return end
    if folder then watch(folder) else notify("workspace.projectileparent not found") end
end)

connect(UserInputService.InputBegan, function(input, typing)
    if typing then return end
    if input.KeyCode == Enum.KeyCode.F8 then
        local text = report()
        if setclipboard then
            setclipboard(text)
            notify(string.format("Copied: %d objects, %d kinds", total, #order))
        else
            print(text)
            notify("No clipboard here: the report is in the console (F9)")
        end
    elseif input.KeyCode == Enum.KeyCode.F7 then
        spy.Stop()
    end
end)

function spy.Stop()
    if not spy.running then return end
    spy.running = false
    for _, c in ipairs(spy.connections) do pcall(function() c:Disconnect() end) end
    table.clear(spy.connections)
    pcall(function() if writefile then writefile(filePath, report()) end end)
    notify("Stopped · report kept" .. (writefile and (" in " .. filePath) or ""))
    if env.QustahProjectileSpy == spy then env.QustahProjectileSpy = nil end
end
