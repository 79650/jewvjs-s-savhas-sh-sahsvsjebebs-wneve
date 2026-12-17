-- Qustāh · Lab
-- A test window for features that may go into the Shindo hub later: the game's flashstep aimed where the camera
-- looks, at the nearest player or the way u walk (by key or on its own when a player comes close), and the hub's
-- puppet jump with a "through stuns" option.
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
local stopPuppet -- (the puppet jump, stopped with the window)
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
        if stopPuppet then pcall(stopPuppet) end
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

----- Puppet jump: the hub's Puppet jump (Player › Movement) as it is, plus Through stuns. The hub's: after the
-- game's own two puppet jumps, more of them in the air (count, gap, speed), the way u walk seen from the camera.
-- The game refuses its own jump while u are hit, landing, in a slice / heavy, disabled, ragdolled, PlatformStand or
-- wall walking, nd then the hub's never starts; Through stuns jumps anyway (from the first one, as the game made
-- none). It still needs the puppet race.
local pj = { Count = 5, Speed = 200, Gap = 0.3, IgnoreLocks = true }

local function startPuppet()
    local p = player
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
    -- the game's own locks: it refuses its puppet jump while any of these is on
    local function stunned()
        if not h or not hum then return false end
        if hum.PlatformStand then return true end
        local c = h:FindFirstChild("combat")
        if not c or c:FindFirstChild("attacked") or c:FindFirstChild("landed") then return true end
        for _, name in ipairs({ "wallwalk", "ragdoll", "disable", "canrun", "canrunfromslice" }) do
            local v = c:FindFirstChild(name)
            if v and v.Value then return true end
        end
        return false
    end
    local function allowed()
        if not h or p.Character ~= h or not hum or not root or not animator or hum.Health <= 0 or root.Anchored then
            return false
        end
        if hum.FloorMaterial ~= Enum.Material.Air or h:FindFirstChild("stayonground") then return false end
        local fake = h:FindFirstChild("fakehealth")
        if fake and fake.Value <= 0 then return false end
        if not h:FindFirstChild("combat") then return false end
        -- (Through stuns: the game's own locks do not stop it)
        if stunned() and not pj.IgnoreLocks then return false end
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
        if not v or not v:IsA("LinearVelocity") or v.VelocityConstraintMode ~= Enum.VelocityConstraintMode.Plane then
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
        root.AssemblyLinearVelocity = Vector3.new(d.X * pj.Speed, q.Y, d.Z * pj.Speed)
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
                if state == Enum.HumanoidStateType.Landed or state == Enum.HumanoidStateType.Dead then landed() end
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
        local limit, gap = pj.Count, pj.Gap
        -- the first two air jumps are the game's own; when it is stunned it makes none, so (Through stuns) we do
        local gameJumps = used < 2 and not (pj.IgnoreLocks and stunned())
        if not alive or pending or gameJumps or used >= limit or os.clock() - last < gap or not allowed() then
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
                if other.Animation and other.Animation.AnimationId:match("%d+") == "9102156017" then other:Stop() end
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

local Puppet =
    puppetPage:Card({ Title = "Puppet jump", Icon = "rabbit", Desc = "Da hub's puppet jump, plus through stuns" })
Puppet:Toggle({
    Title = "Enabled",
    Desc = "Turn off da hub's Puppet jump while testin this",
    Flag = "lab_puppet",
    Default = false,
    Callback = function(on)
        if stopPuppet then
            pcall(stopPuppet)
            stopPuppet = nil
        end
        if on then
            local ok, stop = pcall(startPuppet)
            if ok then stopPuppet = stop end
        end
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
Puppet:Slider({
    Title = "Speed",
    Flag = "lab_puppetspeed",
    Min = 50,
    Max = 400,
    Default = pj.Speed,
    Callback = function(v)
        pj.Speed = v
    end,
})
Puppet:Stepper({
    Title = "Count",
    Flag = "lab_puppetcount",
    Min = 2,
    Max = 10,
    Default = pj.Count,
    Callback = function(v)
        pj.Count = v
    end,
})

Window:SettingsTab({ Simple = true, Icon = false })
