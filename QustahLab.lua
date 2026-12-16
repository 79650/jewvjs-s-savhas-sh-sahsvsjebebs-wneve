-- Qustāh · Lab
-- A test window for a feature that may go into the Shindo hub later: the game's flashstep aimed where the camera
-- looks or at the nearest player, by key or on its own when a player comes close.
-- Keypad 9 shows / hides the window. Running it again replaces the old one.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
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

Window:SettingsTab({ Simple = true, Icon = false })
