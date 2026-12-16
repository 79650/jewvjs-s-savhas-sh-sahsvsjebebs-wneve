-- Qustāh · Lab
-- A test window for features that may go into the Shindo hub later: fly, water walk, an aimed flashstep, the
-- equipped swords' heavy attack (cost, stamina, multiplier, rough damage) and the nearest player's state.
-- Keypad 9 shows / hides the window. Running it again replaces the old one.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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

-- Heavy attack multipliers from ReplicatedStorage.saber.powers: specdamage = k * (stat + k), the stat being
-- taijutsu ("t") or ninjutsu ("n"). Swords whose heavy uses its own numbers are not listed.
local heavyMultipliers = {
    asumablade = { 5, "t" },
    azarashiknife = { 1, "t" },
    batarang = { 1, "t" },
    beesword = { 0.84, "t" },
    boneblade = { 3.2, "t" },
    bonewhip = { 1.8, "t" },
    BOSSDROPapolstaff = { 6.6, "t" },
    BOSSDROPchocho = { 0, "t" },
    BOSSDROPfumesword = { 5.6, "t" },
    BOSSDROPHalloweenSword = { 1.44, "t" },
    BOSSDROPhappystaff = { 1.2, "t" },
    BOSSDROPkoramasword = { 0, "t" },
    BOSSDROPmarudaggers = { 0.5, "t" },
    BOSSDROPnunchuks = { 0.42, "t" },
    BOSSDROPNunoboko = { 3, "t" },
    BOSSDROPoctomace = { 6.6, "t" },
    BOSSDROPrenshikisword = { 1.4, "t" },
    BOSSDROPshieldsword = { 3, "t" },
    BOSSDROPslugstaff = { 6.6, "t" },
    bubbleflute = { 2.4, "t" },
    candycane = { 0.4, "t" },
    christmassword = { 4.4, "t" },
    claws = { 0.64, "t" },
    cleaver = { 2.4, "t" },
    customblade = { 3, "t" },
    customblade2 = { 1.2, "t" },
    diosenkoblade = { 2.2, "t" },
    dunessword = { 2.6, "t" },
    embersword = { 1.6, "t" },
    emberswordb = { 2.6, "t" },
    executioner = { 0.6, "t" },
    fan = { 2, "t" },
    flyingraijin = { 5, "t" },
    garian = { 0.4, "t" },
    gunbai = { 4, "t" },
    gunbai2 = { 1, "t" },
    halloweenbroomstick = { 0.6, "t" },
    hashiramasword = { 8, "t" },
    hazesword = { 1, "t" },
    hidan = { 3.6, "t" },
    hira = { 5.6, "t" },
    ichigo = { 7.4, "t" },
    inkart = { 4.4, "t" },
    kabuto = { 4.8, "t" },
    katana = { 3, "t" },
    kiba = { 2.8, "t" },
    kunai = { 1, "t" },
    kunaiblade = { 2.6, "t" },
    mifune = { 1.7, "t" },
    mirfune = { 1.7, "t" },
    monkeystaff = { 1.8, "t" },
    moonstaff = { 3.2, "t" },
    newyearsword = { 2.4, "t" },
    nimbussword = { 0.6, "t" },
    nuibari = { 2.4, "t" },
    obelisksword = { 1.7, "t" },
    ochosword = { 1, "t" },
    omoi = { 7.4, "t" },
    painrod = { 1, "t" },
    pikablade = { 7.4, "t" },
    PIKASWORD = { 5, "t" },
    raijinblade = { 3.2, "t" },
    renshikisword = { 1, "t" },
    renshikisword2 = { 1, "t" },
    renshikiswordgold = { 1, "t" },
    renshikiswordgold2 = { 1, "t" },
    riserblade = { 2.6, "t" },
    rykanblade = { 1.8, "t" },
    samehada = { 0.64, "t" },
    sandsword = { 1, "t" },
    sasukeb = { 2.8, "t" },
    sasukeb2 = { 7, "t" },
    sasukekusangi = { 0.8, "t" },
    savblade = { 1.3, "t" },
    scythenormal = { 4.8, "t" },
    scythenormalb = { 4.8, "t" },
    senbon = { 1, "t" },
    senbonhaku = { 1, "t" },
    shindairamensword = { 8, "t" },
    shindairengokusword = { 8, "t" },
    shindaisword = { 2.2, "t" },
    shindaiswordSS = { 2.2, "t" },
    shisui = { 4.4, "t" },
    shortscythe = { 3.2, "t" },
    SL2asumablade = { 5, "t" },
    SL2beesword = { 0.84, "t" },
    SL2cleaver = { 2.4, "t" },
    SL2executioner = { 0.6, "t" },
    SL2flyingraijin = { 5, "t" },
    SL2gunbai = { 2.2, "t" },
    SL2kiba = { 1.2, "t" },
    SL2nuibari = { 2.4, "t" },
    SL2ochosword = { 1, "t" },
    snowflake = { 1, "t" },
    soundflute = { 3, "t" },
    sparkystaff = { 6.6, "t" },
    spiritstaff = { 1.3, "t" },
    StormBreaker = { 1.2, "t" },
    sunstaff = { 7, "t" },
    tentailsword = { 8, "t" },
    thundersword = { 2.6, "t" },
    tobirama = { 4.4, "t" },
    Tyngen3staff = { 6.6, "t" },
    whitefang = { 5.2, "t" },
}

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
local function statz()
    return player:FindFirstChild("statz")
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
local movePage = tab:Page("Movement", { Compact = true })
local combatPage = tab:Page("Combat", { Compact = true })

----- Movement › Fly: camera-aimed flight (WASD, Space up, LeftControl down) -----
local fly = { On = false, Speed = 80 }
local Fly = movePage:Card({ Title = "Fly", Icon = "plane", Desc = "WASD, Space up, Ctrl down" })
local flyToggle = Fly:Toggle({
    Title = "Enabled",
    Flag = "lab_fly",
    Default = false,
    Callback = function(on)
        fly.On = on
        if not on then
            local hum = humanoidOf(character())
            if hum then hum.PlatformStand = false end
        end
    end,
})
Fly:Keybind({
    Title = "Fly key",
    Flag = "lab_flykey",
    Default = Enum.KeyCode.X,
    Pressed = function()
        flyToggle:Set(not fly.On)
    end,
})
Fly:Slider({
    Title = "Speed",
    Flag = "lab_flyspeed",
    Min = 20,
    Max = 300,
    Default = fly.Speed,
    Step = 5,
    Callback = function(v)
        fly.Speed = v
    end,
})

local flyKeys = {
    [Enum.KeyCode.W] = Vector3.new(0, 0, -1),
    [Enum.KeyCode.S] = Vector3.new(0, 0, 1),
    [Enum.KeyCode.A] = Vector3.new(-1, 0, 0),
    [Enum.KeyCode.D] = Vector3.new(1, 0, 0),
}
connect(RunService.Heartbeat, function()
    if not (running and fly.On) then return end
    local root, hum = rootOf(character()), humanoidOf(character())
    local camera = workspace.CurrentCamera
    if not (root and hum and camera) then return end
    if UserInputService:GetFocusedTextBox() then
        root.AssemblyLinearVelocity = Vector3.zero
        return
    end
    local move = Vector3.zero
    for key, dir in pairs(flyKeys) do
        if UserInputService:IsKeyDown(key) then
            move += dir
        end
    end
    local look = camera.CFrame
    local direction = look:VectorToWorldSpace(move)
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
        direction += Vector3.yAxis
    end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
        direction -= Vector3.yAxis
    end
    if direction.Magnitude > 0 then direction = direction.Unit end
    hum.PlatformStand = true
    root.AssemblyLinearVelocity = direction * fly.Speed
    root.AssemblyAngularVelocity = Vector3.zero
    local flat = Vector3.new(look.LookVector.X, 0, look.LookVector.Z)
    if flat.Magnitude > 0.01 then root.CFrame = CFrame.lookAt(root.Position, root.Position + flat) end
end)

----- Movement › Water walk: keeps u on top of the water (workspace.map.Water) instead of sinking -----
local water = { On = false }
local Water = movePage:Card({ Title = "Water walk", Icon = "waves", Side = "Right", Desc = "Stay on top of da water" })
Water:Toggle({
    Title = "Enabled",
    Flag = "lab_water",
    Default = false,
    Callback = function(on)
        water.On = on
    end,
})
local waterParams = OverlapParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
connect(RunService.Heartbeat, function()
    if not (running and water.On) or fly.On then return end
    local map = workspace:FindFirstChild("map")
    local waterFolder = map and map:FindFirstChild("Water")
    local root = rootOf(character())
    if not (waterFolder and root) then return end
    waterParams.FilterDescendantsInstances = { waterFolder }
    local parts = workspace:GetPartBoundsInBox(root.CFrame, Vector3.new(4, 8, 4), waterParams)
    for _, part in ipairs(parts) do
        if part.Name ~= "fallwater" then
            local top = part.Position.Y + part.Size.Y / 2
            -- (the game's own check: under water once the surface is above the root's height + 2.2)
            if top >= root.Position.Y + 2.2 - 3 then
                root.CFrame = root.CFrame + Vector3.new(0, top + 3 - root.Position.Y, 0)
                local v = root.AssemblyLinearVelocity
                root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, 0), v.Z)
            end
            break
        end
    end
end)

----- Movement › Flashstep: the game's flashstep (a short step plus combat.update "flashstep" for the effect),
-- towards where the camera looks or the nearest player. Walls stop it like the game's own.
local step = { Mode = "Camera", Distance = 20 }
local Flash = movePage:Card({ Title = "Flashstep", Icon = "zap", Desc = "Steps u towards ur aim or da nearest player" })
local stepStatus = Flash:Label({ Text = "", Dot = "success", AutoHide = true })
local function flashstep()
    local char = character()
    local root, combat = rootOf(char), combatOf(char)
    local camera = workspace.CurrentCamera
    if not (root and camera) then return end
    local direction, reach = nil, step.Distance
    if step.Mode == "Nearest" then
        local target, distance = nearestPlayer(150)
        local targetRoot = target and rootOf(target.Character)
        if not targetRoot then
            stepStatus:Set("No player near")
            stepStatus:SetDot("warning")
            return
        end
        direction = targetRoot.Position - root.Position
        reach = math.min(reach, math.max(distance - 3, 0))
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
    Items = { "Camera", "Nearest" },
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
Flash:Keybind({ Title = "Step key", Flag = "lab_stepkey", Default = Enum.KeyCode.Z, Pressed = flashstep })

----- Combat › Heavy: the equipped swords' heavy attack. Cost is the module's "stamina" value, paid from
-- combat.stamina2; the damage is the multiplier on ur mastery stat (the game adds bonuses on top, so it is rough).
local Heavy = combatPage:Card({ Title = "Heavy attack", Icon = "swords", Desc = "Ur swords' heavy, cost nd rough dmg" })
local staminaInfo = Heavy:Info({ Title = "Stamina", Value = "-" })
local swordRows = {}
for _, side in ipairs({ { "Right", "rightarmsword" }, { "Left", "leftarmsword" } }) do
    Heavy:Divider()
    swordRows[#swordRows + 1] = {
        key = side[2],
        name = Heavy:Info({ Title = side[1] .. " sword", Value = "-" }),
        cost = Heavy:Info({ Title = "Heavy cost", Value = "-" }),
        mult = Heavy:Info({ Title = "Multiplier", Value = "-" }),
        dmg = Heavy:Info({ Title = "Rough dmg", Value = "-" }),
    }
end
local function masteryOf(stat)
    local s = statz()
    local mastery = s and s:FindFirstChild("mastery")
    local value = mastery and mastery:FindFirstChild(stat)
    return value and tonumber(value.Value) or nil
end
local function refreshHeavy()
    local combat = combatOf(character())
    local stamina = combat and combat:FindFirstChild("stamina2")
    local now = stamina and tonumber(stamina.Value)
    staminaInfo:Set(now and string.format("%d / %d", now, stamina.MaxValue or now) or "-")
    local s = statz()
    local swords = s and s:FindFirstChild("sword")
    for _, row in ipairs(swordRows) do
        local value = swords and swords:FindFirstChild(row.key)
        local name = value and tostring(value.Value) or ""
        local powers = ReplicatedStorage:FindFirstChild("saber")
        powers = powers and powers:FindFirstChild("powers")
        local module = name ~= "" and powers and powers:FindFirstChild(name)
        row.name:Set(name ~= "" and name or "None")
        local costValue = module and module:FindFirstChild("stamina")
        local cost = costValue and tonumber(costValue.Value)
        row.cost:Set(cost and tostring(cost) or "-")
        row.cost:SetDot(cost and now and (now >= cost and "success" or "danger") or nil)
        local entry = heavyMultipliers[name]
        if entry then
            local stat = entry[2] == "n" and "ninjutsu" or "taijutsu"
            row.mult:Set(string.format("%g× %s", entry[1], stat))
            local level = masteryOf(stat)
            row.dmg:Set(level and string.format("≈ %d", math.floor(entry[1] * (level + entry[1]) + 0.5)) or "-")
        else
            row.mult:Set(module and "Own numbers" or "-")
            row.dmg:Set("-")
        end
    end
end

----- Combat › Target: the nearest player's state (health, blocking, ragdoll, stamina, race) -----
local Target =
    combatPage:Card({ Title = "Nearest player", Icon = "crosshair", Side = "Right", Desc = "Within 150 studs" })
local targetRows = {
    name = Target:Info({ Title = "Player", Value = "-" }),
    distance = Target:Info({ Title = "Distance", Value = "-" }),
    health = Target:Info({ Title = "Health", Value = "-" }),
    block = Target:Info({ Title = "Blocking", Value = "-" }),
    ragdoll = Target:Info({ Title = "Ragdolled", Value = "-" }),
    stamina = Target:Info({ Title = "Stamina", Value = "-" }),
    race = Target:Info({ Title = "Race", Value = "-" }),
}
local function yesNo(row, value)
    if value == nil then
        row:Set("-")
        row:SetDot()
    else
        row:Set(value and "Yes" or "No")
        row:SetDot(value and "danger" or "success")
    end
end
local function refreshTarget()
    local target, distance = nearestPlayer(150)
    local char = target and target.Character
    if not char then
        for _, row in pairs(targetRows) do
            row:Set("-")
            row:SetDot()
        end
        targetRows.name:Set("Nobody near")
        return
    end
    targetRows.name:Set(target.DisplayName)
    targetRows.distance:Set(string.format("%.0f studs", distance))
    local hum = humanoidOf(char)
    local fake = char:FindFirstChild("fakehealth")
    local health = fake and tonumber(fake.Value) or (hum and hum.Health)
    targetRows.health:Set(health and hum and string.format("%d / %d", health, hum.MaxHealth) or "-")
    local combat = combatOf(char)
    local deflect = combat and combat:FindFirstChild("deflect")
    local ragdoll = combat and combat:FindFirstChild("ragdoll")
    yesNo(targetRows.block, deflect and deflect.Value or nil)
    yesNo(targetRows.ragdoll, ragdoll and ragdoll.Value or nil)
    local stamina = combat and combat:FindFirstChild("stamina2")
    targetRows.stamina:Set(stamina and string.format("%d / %d", stamina.Value, stamina.MaxValue) or "-")
    local theirStatz = target:FindFirstChild("statz")
    local race = theirStatz and theirStatz:FindFirstChild("race")
    targetRows.race:Set(race and (tostring(race.Value):gsub("^%l", string.upper)) or "Hidden")
end

task.spawn(function()
    while running do
        pcall(refreshHeavy)
        pcall(refreshTarget)
        task.wait(0.25)
    end
end)

Window:SettingsTab({ Simple = true, Icon = false })
