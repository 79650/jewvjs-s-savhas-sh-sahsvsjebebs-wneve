-- Qustāh · Lab
-- A test window for features that may go into the Shindo hub later: the game's flashstep aimed where the camera
-- looks, at the nearest player or the way u walk (by key or on its own when a player comes close), and a puppet
-- jump that works from the first jump in the air and through the game's locks.
-- Keypad 9 shows / hides the window. Running it again replaces the old one.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer

-- a second run replaces the first one
local env = getgenv and getgenv() or _G
if env.QustahLab then pcall(function()
    env.QustahLab:Destroy()
end) end

-- The UI lib: raw GitHub first, jsDelivr when raw fails; a clear error when neither works.
local libSources = {
    "https://raw.githubusercontent.com/79650/gwanjkcdsjawbdnjascdas-ui-lib/refs/heads/main/qustah-ui-lib/dist/qustah-ui-lib.lua",
    "https://cdn.jsdelivr.net/gh/79650/gwanjkcdsjawbdnjascdas-ui-lib@main/qustah-ui-lib/dist/qustah-ui-lib.lua",
}
local function loadLib()
    local problems = {}
    for _, url in ipairs(libSources) do
        local host = url:match("^https://([^/]+)")
        local downloaded, source = pcall(function()
            return game:HttpGet(url, true)
        end)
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
    error("[Qustah Lab] the UI lib could not be loaded:\n  " .. table.concat(problems, "\n  "), 0)
end
local Lib = loadLib()

local running = true
local conns = {}
local function connect(signal, fn)
    conns[#conns + 1] = signal:Connect(fn)
end

local function character()
    return player.Character
end
local function rootOf(model)
    return model and model:FindFirstChild("HumanoidRootPart")
end
local function humanoidOf(model)
    return model and model:FindFirstChildOfClass("Humanoid")
end
local function combatOf(model)
    return model and model:FindFirstChild("combat")
end

-- the closest other player with a character, within maxDistance studs
local function nearestPlayer(maxDistance)
    local root = rootOf(character())
    if not root then return nil end
    local best, bestDistance = nil, maxDistance
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= player then
            local otherRoot = rootOf(other.Character)
            local hum = humanoidOf(other.Character)
            if otherRoot and hum and hum.Health > 0 then
                local distance = (otherRoot.Position - root.Position).Magnitude
                if distance < bestDistance then
                    best, bestDistance = other, distance
                end
            end
        end
    end
    return best, bestDistance
end

----- Window -----
local Window
Window = Lib:CreateWindow({
    Title = "Qustāh",
    Version = "Lab",
    Folder = "QustahLab",
    Size = Vector2.new(640, 460),
    DockSide = "Side",
    PageTabs = "Sidebar",
    Blur = true,
    BlurSize = 20,
    BackgroundTransparency = 0.05,
    ToggleKey = Enum.KeyCode.KeypadNine,
    ResetButtons = false,
    OnClose = function()
        running = false
        for _, c in ipairs(conns) do
            pcall(function()
                c:Disconnect()
            end)
        end
        if env.QustahLab == Window then env.QustahLab = nil end
    end,
})
env.QustahLab = Window

local tab = Window:Tab({ Title = "Lab" })
local movePage = tab:Page("Flashstep", { Compact = true })
local puppetPage = tab:Page("Puppet jump", { Compact = true })

----- Movement › Flashstep: the game's flashstep (a short step plus combat.update "flashstep" for the effect),
-- towards where the camera looks, the nearest player, or the way u walk (WASD; where u face when standing still).
-- Walls stop it like the game's own.
local step = { Mode = "Camera", Distance = 20 }
local Flash = movePage:Card({ Title = "Flashstep", Icon = "zap", Desc = "Steps u towards ur aim or da nearest player" })
local stepStatus = Flash:Label({ Text = "", Dot = "success", AutoHide = true })
local function flashstep(forced) -- forced: a player to step to (the auto step), whatever the mode
    local char = character()
    local root, combat = rootOf(char), combatOf(char)
    local camera = workspace.CurrentCamera
    if not (root and camera) then return end
    -- (the auto step goes all the way to them: it only fires inside its own trigger distance)
    local direction, reach = nil, forced and math.huge or step.Distance
    if forced or step.Mode == "Nearest" then
        local target, distance = forced, nil
        if forced then
            local forcedRoot = rootOf(forced.Character)
            distance = forcedRoot and (forcedRoot.Position - root.Position).Magnitude
        else
            target, distance = nearestPlayer(150)
        end
        local targetRoot = target and distance and rootOf(target.Character)
        if not targetRoot then
            stepStatus:Set("No player near")
            stepStatus:SetDot("warning")
            return
        end
        direction = targetRoot.Position - root.Position
        reach = math.min(reach, math.max(distance - 3, 0))
    elseif step.Mode == "Move" then
        local hum = humanoidOf(char)
        local moving = hum and hum.MoveDirection
        direction = (moving and moving.Magnitude > 0.01) and moving or root.CFrame.LookVector
    else
        direction = camera.CFrame.LookVector
    end
    direction = Vector3.new(direction.X, 0, direction.Z)
    if direction.Magnitude < 0.01 or reach < 0.05 then return end
    direction = direction.Unit
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { char, workspace:FindFirstChild("projectileparent") }
    params.RespectCanCollide = true
    params.IgnoreWater = true
    local hit = workspace:Blockcast(root.CFrame, root.Size * 0.96, direction * reach, params)
    if hit then reach = math.max(0, hit.Distance - 0.1) end
    if reach < 0.05 then return end
    local from = root.CFrame
    local to = CFrame.lookAt(from.Position + direction * reach, from.Position + direction * (reach + 1))
    root.CFrame = to
    local update = combat and combat:FindFirstChild("update")
    if update then pcall(function()
        update:FireServer("flashstep", { from, to })
    end) end
    stepStatus:Set(string.format("Stepped %.0f studs", reach))
    stepStatus:SetDot("success")
end
Flash:Segment({
    Title = "Towards",
    Items = { "Camera", "Nearest", "Move" },
    Default = step.Mode,
    Style = "Capsule",
    Callback = function(v)
        step.Mode = v
    end,
})
Flash:Slider({
    Title = "Distance",
    Flag = "lab_stepdist",
    Min = 5,
    Max = 40,
    Default = step.Distance,
    Step = 1,
    Suffix = " studs",
    Callback = function(v)
        step.Distance = v
    end,
})
Flash:Keybind({
    Title = "Step key",
    Flag = "lab_stepkey",
    Default = Enum.KeyCode.Z,
    Pressed = function()
        flashstep()
    end,
})

-- Auto step: when a player comes within the trigger distance, step to them on ur own (once per approach: they have
-- to leave the circle before it fires for them again), no more often than the wait
local auto = { On = false, Trigger = 20, Wait = 1, last = -math.huge, inside = {} }
Flash:Divider()
Flash:Toggle({
    Title = "Auto step",
    Desc = "Steps to a player once they get this close",
    Flag = "lab_autostep",
    Default = false,
    Callback = function(on)
        auto.On = on
        auto.inside = {}
    end,
})
Flash:Slider({
    Title = "When closer than",
    Flag = "lab_autotrigger",
    Min = 5,
    Max = 60,
    Default = auto.Trigger,
    Step = 1,
    Suffix = " studs",
    DependsOn = { Flag = "lab_autostep", Reason = "" },
    Callback = function(v)
        auto.Trigger = v
    end,
})
Flash:Slider({
    Title = "Wait between steps",
    Flag = "lab_autowait",
    Min = 0,
    Max = 5,
    Default = auto.Wait,
    Step = 0.1,
    Suffix = " s",
    DependsOn = { Flag = "lab_autostep", Reason = "" },
    Callback = function(v)
        auto.Wait = v
    end,
})
connect(RunService.Heartbeat, function()
    if not (running and auto.On) then return end
    local root = rootOf(character())
    if not root then return end
    local closest, closestDistance = nil, math.huge
    local now = {}
    for _, other in ipairs(Players:GetPlayers()) do
        local otherRoot = other ~= player and rootOf(other.Character)
        local hum = otherRoot and humanoidOf(other.Character)
        if hum and hum.Health > 0 then
            local distance = (otherRoot.Position - root.Position).Magnitude
            if distance <= auto.Trigger then
                now[other] = true
                -- (already next to them: nothing to step)
                if not auto.inside[other] and distance > 5 and distance < closestDistance then
                    closest, closestDistance = other, distance
                end
            end
        end
    end
    if closest and os.clock() - auto.last >= auto.Wait then
        auto.last = os.clock()
        now[closest] = true
        auto.inside = now
        flashstep(closest)
        return
    end
    -- players still in the circle keep their mark; the one waiting on the cooldown is not marked yet
    for other in pairs(auto.inside) do
        if not now[other] then auto.inside[other] = nil end
    end
end)

----- Puppet jump: the puppet race's air jumps. The game's own (StarterCharacterScripts.Animate): a couple of them,
-- only while moving, nd none while u are hit ("attacked"), landing, in a slice / heavy (canrunfromslice), canrun,
-- disabled, ragdolled, PlatformStand or wall walking. This one counts its own jumps from the first one in the air
-- (the game's own air jumps get the same push), jumps straight up when u stand still, nd can go through those locks.
-- It still needs the puppet race.
local pj =
    { On = false, Count = 5, Speed = 120, Gap = 0.25, IgnoreLocks = true, used = 0, last = -math.huge, gameJumps = 0 }
local puppetIds = { front = "13193731783", right = "13193698000", left = "13193705218", back = "13193769102" }
local jumpAnimationId = "9126997146"
local Puppet = puppetPage:Card({ Title = "Puppet jump", Icon = "rabbit", Desc = "Air jumps for da puppet race" })
local pjStatus = Puppet:Label({ Text = "", Dot = "warning", AutoHide = true })
Puppet:Toggle({
    Title = "Enabled",
    Desc = "Turn off da hub's Puppet jump while testin this",
    Flag = "lab_puppet",
    Default = false,
    Callback = function(on)
        pj.On = on
    end,
})
Puppet:Toggle({
    Title = "Through stuns",
    Desc = "Also when hit, landin, in a heavy, disabled or ragdolled",
    Flag = "lab_puppetlocks",
    Default = pj.IgnoreLocks,
    Callback = function(on)
        pj.IgnoreLocks = on
    end,
})
Puppet:Stepper({
    Title = "Jumps in da air",
    Flag = "lab_puppetcount",
    Min = 1,
    Max = 15,
    Default = pj.Count,
    Callback = function(v)
        pj.Count = v
    end,
})
Puppet:Slider({
    Title = "Speed",
    Flag = "lab_puppetspeed",
    Min = 40,
    Max = 400,
    Default = pj.Speed,
    Step = 10,
    Callback = function(v)
        pj.Speed = v
    end,
})
Puppet:Slider({
    Title = "Gap",
    Desc = "Shortest time between two jumps",
    Flag = "lab_puppetgap",
    Min = 0.05,
    Max = 1,
    Default = pj.Gap,
    Step = 0.05,
    Suffix = " s",
    Callback = function(v)
        pj.Gap = v
    end,
})

local function isPuppet()
    local s = player:FindFirstChild("statz")
    local race = s and s:FindFirstChild("race")
    return (race and race.Value == "puppet") or workspace:FindFirstChild("EggEvent") ~= nil
end
-- what makes the game refuse its own puppet jump
local function gameLocked(char, hum)
    if hum.PlatformStand then return true end
    local c = combatOf(char)
    if not c then return true end
    if c:FindFirstChild("attacked") or c:FindFirstChild("landed") then return true end
    for _, name in ipairs({ "wallwalk", "ragdoll", "disable", "canrun", "canrunfromslice" }) do
        local v = c:FindFirstChild(name)
        if v and v.Value then return true end
    end
    return false
end
-- what no jump can get past: dead, held in place, flying, or not in the air
local function canJump(char, hum, root)
    if hum.Health <= 0 or root.Anchored or char:FindFirstChild("stayonground") then return false end
    local fake = char:FindFirstChild("fakehealth")
    if fake and tonumber(fake.Value) and fake.Value <= 0 then return false end
    if root:FindFirstChild("flyattachment") or root:FindFirstChild("stick") then return false end
    return hum.FloorMaterial == Enum.Material.Air
end
-- the way u walk (flat) nd which of the game's four puppet dash animations fits it, seen from the camera
local function jumpDirection(hum)
    local move = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
    if move.Magnitude < 0.01 then return nil, nil end
    move = move.Unit
    local camera = workspace.CurrentCamera
    if not camera then return move, "front" end
    local forward = Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z)
    local right = Vector3.new(camera.CFrame.RightVector.X, 0, camera.CFrame.RightVector.Z)
    if forward.Magnitude < 0.01 or right.Magnitude < 0.01 then return move, "front" end
    local f, r = move:Dot(forward.Unit), move:Dot(right.Unit)
    if math.abs(f) >= math.abs(r) then return move, f >= 0 and "front" or "back" end
    return move, r > 0 and "right" or "left"
end
local loadedTracks = setmetatable({}, { __mode = "k" }) -- [animator] = { [id] = track }
local function playAnimation(animator, id, priority)
    local cache = loadedTracks[animator]
    if not cache then
        cache = {}
        loadedTracks[animator] = cache
    end
    local track = cache[id]
    if not track then
        local animation = Instance.new("Animation")
        animation.AnimationId = "rbxassetid://" .. id
        local ok, value = pcall(function()
            return animator:LoadAnimation(animation)
        end)
        animation:Destroy()
        if not ok then return end
        track = value
        cache[id] = track
    end
    track.Priority = priority
    track:Play()
end
-- the push itself: up (1.5x jump power, like the game) nd the way u walk at the set speed
local function puppetBoost(hum, root)
    local move = jumpDirection(hum)
    pj.baseJump = pj.baseJump or hum.JumpPower
    local v = root.AssemblyLinearVelocity
    local up = math.max(v.Y, pj.baseJump * 1.5)
    if move then
        root.AssemblyLinearVelocity = Vector3.new(move.X * pj.Speed, up, move.Z * pj.Speed)
    else
        root.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
    end
end
local function puppetJump(char, hum, root)
    local move, dir = jumpDirection(hum)
    pj.used = pj.used + 1
    pj.last = os.clock()
    -- like the game: 1.5x jump power for the jump, put back on landing
    pj.baseJump = pj.baseJump or hum.JumpPower
    hum.JumpPower = pj.baseJump * 1.5
    hum:ChangeState(Enum.HumanoidStateType.Jumping)
    puppetBoost(hum, root)
    local combat = combatOf(char)
    local update = combat and combat:FindFirstChild("update")
    if update then
        pcall(function()
            update:FireServer("puppetboost")
            local deflect = combat:FindFirstChild("deflect")
            if deflect and deflect.Value then update:FireServer("sublog") end
        end)
    end
    local animator = hum:FindFirstChildOfClass("Animator")
    if animator then
        if dir then playAnimation(animator, puppetIds[dir], Enum.AnimationPriority.Action4) end
        playAnimation(animator, jumpAnimationId, Enum.AnimationPriority.Action3)
    end
    pjStatus:Set(string.format("Jump %d / %d", pj.used, pj.Count))
    pjStatus:SetDot("success")
end

-- the game's own air jumps count too: it puts a "dbljump" value in the character for each one
local watchedCharacter
local function watchCharacter(char)
    if char == watchedCharacter then return end
    watchedCharacter = char
    if char then
        connect(char.ChildAdded, function(child)
            if child.Name == "dbljump" and char == watchedCharacter then
                pj.used = pj.used + 1
                pj.last = os.clock()
                pj.gameJumps = pj.gameJumps + 1
            end
        end)
    end
end
connect(RunService.Heartbeat, function()
    if not running then return end
    local char = character()
    watchCharacter(char)
    local hum = humanoidOf(char)
    -- back on the ground: the count starts over nd the jump power goes back
    if hum and hum.FloorMaterial ~= Enum.Material.Air and (pj.used > 0 or pj.baseJump) then
        if pj.baseJump and hum.JumpPower == pj.baseJump * 1.5 then hum.JumpPower = pj.baseJump end
        pj.used, pj.baseJump = 0, nil
        pjStatus:Set("")
    end
end)
connect(UserInputService.JumpRequest, function()
    if not (running and pj.On) or pj.pending then return end
    local char = character()
    local hum, root = humanoidOf(char), rootOf(char)
    if not (char and hum and root) or not isPuppet() or not canJump(char, hum, root) then return end
    if pj.used >= pj.Count or os.clock() - pj.last < pj.Gap then return end
    if gameLocked(char, hum) and not pj.IgnoreLocks then return end
    -- the game may answer this press itself (its first air jumps): then its jump just gets our push (same height nd
    -- speed as the rest), else this one is ours from start to end
    local gameBefore = pj.gameJumps
    pj.pending = true
    task.delay(0.05, function()
        pj.pending = false
        if not (running and pj.On) or character() ~= char then return end
        if pj.gameJumps ~= gameBefore then
            if hum.FloorMaterial == Enum.Material.Air then puppetBoost(hum, root) end
            pjStatus:Set(string.format("Jump %d / %d", pj.used, pj.Count))
            pjStatus:SetDot("success")
            return
        end
        if not canJump(char, hum, root) or pj.used >= pj.Count then return end
        puppetJump(char, hum, root)
    end)
end)

Window:SettingsTab({ Simple = true, Icon = false })
