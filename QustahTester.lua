-- Qustah · Tester
-- A small window to try what the client can change: the key lock during skills, cooldowns, hyper armour, the
-- humanoid, invisible hitboxes, and any value on your character or your player (statz...) by hand. A value can be
-- set once or locked: a locked value is put back ten times a second, also after a respawn. Everything here is only
-- on your side; whether the game takes it is what the test is for. Keypad 8 shows / hides the window.

local Players = game:GetService("Players")
local player = Players.LocalPlayer

-- a second run replaces the first one
local env = getgenv and getgenv() or _G
if env.QustahTester then pcall(function() env.QustahTester:Destroy() end) end

-- The UI lib: raw GitHub first, jsDelivr when raw fails; a clear error when neither works.
local libSources = {
    "https://raw.githubusercontent.com/79650/gwanjkcdsjawbdnjascdas-ui-lib/refs/heads/main/qustah-ui-lib/dist/qustah-ui-lib.lua",
    "https://cdn.jsdelivr.net/gh/79650/gwanjkcdsjawbdnjascdas-ui-lib@main/qustah-ui-lib/dist/qustah-ui-lib.lua",
}
local function loadLib()
    local problems = {}
    for _, url in ipairs(libSources) do
        local host = url:match("^https://([^/]+)")
        -- (?t=, new each time: skips the 5-minute cache, so a fresh lib push is picked up at once)
        local downloaded, source = pcall(function() return game:HttpGet(url .. "?t=" .. os.time(), true) end)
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
    error("[Qustah Tester] the UI lib could not be loaded:\n  " .. table.concat(problems, "\n  "), 0)
end
local Lib = loadLib()

local running = true
local function character() return player.Character end
local function statz() return player:FindFirstChild("statz") end
local function find(root, names)
    local node = root
    for _, name in ipairs(names) do
        node = node and node:FindFirstChild(name)
    end
    return node
end

----- locks: things put back every 0.1 s while on -----
local locks = {}                                -- [key] = { label, apply = function() end }
local lockLabel
local function refreshLockLabel()
    if not lockLabel then return end
    local names = {}
    for _, lock in pairs(locks) do names[#names + 1] = lock.label end
    table.sort(names)
    lockLabel:Set(#names > 0 and table.concat(names, "\n") or "Nothing locked")
end
local function setLock(key, label, apply)
    locks[key] = apply and { label = label, apply = apply } or nil
    refreshLockLabel()
end
task.spawn(function()
    while running do
        for _, lock in pairs(locks) do pcall(lock.apply) end
        task.wait(0.1)
    end
end)

-- text typed in a box -> the value's own type (nil: it cannot be read as that type)
local function parse(object, text)
    if object:IsA("BoolValue") then
        local t = text:lower()
        if t == "true" or t == "1" or t == "on" then return true end
        if t == "false" or t == "0" or t == "off" then return false end
        return nil
    end
    if object:IsA("IntValue") then local n = tonumber(text) return n and math.floor(n) end
    if object:IsA("NumberValue") then return tonumber(text) end
    if object:IsA("StringValue") then return text end
    if object:IsA("Vector3Value") then
        local x, y, z = text:match("([%-%d%.]+)%s*,%s*([%-%d%.]+)%s*,%s*([%-%d%.]+)")
        return x and Vector3.new(tonumber(x), tonumber(y), tonumber(z))
    end
    if object:IsA("Color3Value") then
        local r, g, b = text:match("(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
        return r and Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
    end
    return nil
end
local function show(v)
    if typeof(v) == "Instance" then return v:GetFullName() end
    if typeof(v) == "Color3" then return string.format("%d, %d, %d", math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5)) end
    if typeof(v) == "Vector3" then return string.format("%.2f, %.2f, %.2f", v.X, v.Y, v.Z) end
    return tostring(v)
end

----- Window -----
local Window
Window = Lib:CreateWindow({
    Title = "Qustāh",
    Version = "Tester",
    Folder = "QustahTester",
    Size = Vector2.new(640, 460),
    DockSide = "Side",
    PageTabs = "Sidebar",
    Blur = true,
    BlurSize = 20,
    BackgroundTransparency = 0.05,
    ToggleKey = Enum.KeyCode.KeypadEight,
    ResetButtons = false,
    OnClose = function()
        running = false
        locks = {}
        if env.QustahTester == Window then env.QustahTester = nil end
    end,
})
env.QustahTester = Window

local tab = Window:Tab({ Title = "Tester" })
local combatPage = tab:Page("Combat", { Compact = true })
local valuesPage = tab:Page("Values", { Compact = true })
local bodyPage = tab:Page("Humanoid", { Compact = true })

----- Combat -----
local Skills = combatPage:Card({ Title = "Skills", Icon = "zap", Desc = "Kept as set while on" })
Skills:Toggle({ Title = "No key lock", Desc = "combat.disablekeys stays false durin skills", Callback = function(on)
    setLock("disablekeys", "combat.disablekeys = false", on and function()
        local v = find(character(), { "combat", "disablekeys" })
        if v and v.Value ~= false then v.Value = false end
    end)
end })
Skills:Toggle({ Title = "weapon.on stays off", Desc = "The other flag that goes true durin a skill", Callback = function(on)
    setLock("weaponon", "weapon.on = false", on and function()
        local v = find(character(), { "weapon", "on" })
        if v and v.Value ~= false then v.Value = false end
    end)
end })
Skills:Toggle({ Title = "No cooldowns", Desc = "Every statz.keys.*.cooldown back to 0", Callback = function(on)
    setLock("cooldowns", "statz.keys.*.cooldown = 0", on and function()
        local keys = statz() and statz():FindFirstChild("keys")
        for _, key in ipairs(keys and keys:GetChildren() or {}) do
            local cd = key:FindFirstChild("cooldown")
            if cd and cd:IsA("ValueBase") and cd.Value ~= 0 then cd.Value = 0 end
        end
    end)
end })
Skills:Toggle({ Title = "Keep hyper armour", Desc = "combat.hyperarmour put back when the game takes it", Callback = function(on)
    setLock("hyperarmour", "combat.hyperarmour kept", on and function()
        local combat = character() and character():FindFirstChild("combat")
        if combat and not combat:FindFirstChild("hyperarmour") then
            local v = Instance.new("IntValue")
            v.Name = "hyperarmour"
            v.Parent = combat
        end
    end)
end })

-- the cooldown of every key, read twice a second
local Cooldowns = combatPage:Card({ Title = "Cooldowns", Icon = "timer", Side = "Right", Desc = "statz.keys" })
local cdRows = {}
local cdEmpty = Cooldowns:Label("No keys yet")
task.spawn(function()
    while running do
        local keys = statz() and statz():FindFirstChild("keys")
        local list = keys and keys:GetChildren() or {}
        table.sort(list, function(a, b) return a.Name < b.Name end)
        for _, key in ipairs(list) do
            local cd = key:FindFirstChild("cooldown")
            if cd and cd:IsA("ValueBase") then
                if not cdRows[key.Name] then cdRows[key.Name] = Cooldowns:Info({ Title = key.Name:upper(), Value = "-" }) end
                cdRows[key.Name]:Set(tostring(cd.Value))
            end
        end
        cdEmpty:Set(next(cdRows) and "" or "No keys yet")
        task.wait(0.5)
    end
end)

-- invisible hitboxes (Transparency 1 with an owner) shown in red, others' only or all
local Hitboxes = combatPage:Card({ Title = "Hitboxes", Icon = "box", Desc = "Only on ur screen" })
local hitboxMode = "Off"
local shown = setmetatable({}, { __mode = "k" })
Hitboxes:Segment({ Title = "Show", Items = { "Off", "Others", "All" }, Default = "Off", Callback = function(v)
    hitboxMode = v
    if v == "Off" then
        for part, old in pairs(shown) do pcall(function() part.Transparency, part.Color = old[1], old[2] end) end
        shown = setmetatable({}, { __mode = "k" })
    end
end })
task.spawn(function()
    while running do
        local folder = workspace:FindFirstChild("projectileparent")
        if hitboxMode ~= "Off" and folder then
            for _, part in ipairs(folder:GetChildren()) do
                local owner = part:FindFirstChild("owner")
                if part:IsA("BasePart") and owner and not shown[part] and part.Transparency >= 1
                    and (hitboxMode == "All" or owner.Value ~= character()) then
                    shown[part] = { part.Transparency, part.Color }
                    part.Transparency, part.Color = 0.75, Color3.fromRGB(255, 60, 60)
                end
            end
        end
        task.wait(0.05)
    end
end)

----- Values: any value on your character or player -----
local Editor = valuesPage:Card({ Title = "Value editor", Icon = "sliders-horizontal", Desc = "Character nd player (statz, keys...)" })
local entries, selected = {}, nil               -- [label] = { root = "char" | "player", names = {...} }
local function rootOf(entry) return entry.root == "char" and character() or player end
local function objectOf(entry) return entry and find(rootOf(entry), entry.names) end
local function scan()
    entries = {}
    local labels = {}
    local function walk(root, tag)
        if not root then return end
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("ValueBase") and not d:IsA("ObjectValue") then
                local names, node = {}, d
                while node and node ~= root do table.insert(names, 1, node.Name) node = node.Parent end
                local label = tag .. ": " .. table.concat(names, ".")
                if not entries[label] then
                    entries[label] = { root = tag == "Character" and "char" or "player", names = names }
                    labels[#labels + 1] = label
                end
            end
        end
    end
    walk(character(), "Character")
    walk(player, "Player")
    table.sort(labels)
    return labels
end
local current = Editor:Info({ Title = "Now", Value = "-" })
local picker = Editor:Dropdown({ Title = "Value", Items = scan(), Search = true, Callback = function(label)
    selected = entries[label] and label or nil
    local object = objectOf(entries[label])
    current:Set(object and (object.ClassName .. " = " .. show(object.Value)) or "-")
end })
local typed = ""
Editor:Input({ Title = "New value", Placeholder = "true / 0 / text / 1, 2, 3", Finished = false, Callback = function(text) typed = text end })
local row = Editor:Row({ Gap = 4 })
row:Button({ Title = "Set once", Callback = function()
    local object = objectOf(entries[selected])
    if not object then return Window:Toast({ Text = "Pick a value first", Color = "warning" }) end
    local v = parse(object, typed)
    if v == nil then return Window:Toast({ Text = "Not a " .. object.ClassName .. ": " .. typed, Color = "warning" }) end
    local ok, err = pcall(function() object.Value = v end)
    Window:Toast({ Text = ok and (selected .. " = " .. show(v)) or tostring(err), Color = ok and "success" or "danger" })
end })
row:Button({ Title = "Lock", Callback = function()
    local entry = entries[selected]
    local object = objectOf(entry)
    if not object then return Window:Toast({ Text = "Pick a value first", Color = "warning" }) end
    local v = parse(object, typed)
    if v == nil then return Window:Toast({ Text = "Not a " .. object.ClassName .. ": " .. typed, Color = "warning" }) end
    setLock("value:" .. selected, selected .. " = " .. show(v), function()
        local o = objectOf(entry)
        if o and o.Value ~= v then o.Value = v end
    end)
end })
row:Button({ Title = "Unlock", Callback = function()
    if selected then setLock("value:" .. selected, nil, nil) end
end })
Editor:Button({ Title = "Scan again", Size = "Small", Callback = function()
    picker:SetItems(scan(), true)
    Window:Toast({ Text = "Values listed again" })
end })
-- the picked value, read again twice a second
task.spawn(function()
    while running do
        local object = objectOf(entries[selected])
        if object then current:Set(object.ClassName .. " = " .. show(object.Value)) end
        task.wait(0.5)
    end
end)

local Locked = valuesPage:Card({ Title = "Locked", Icon = "lock", Side = "Right", Desc = "Put back every 0.1 s" })
lockLabel = Locked:Label("Nothing locked")
Locked:Button({ Title = "Unlock all", Size = "Small", Callback = function()
    locks = {}
    refreshLockLabel()
end })

----- Humanoid -----
local Body = bodyPage:Card({ Title = "Humanoid", Icon = "person-standing", Desc = "Locked while the switch is on" })
local function humanoid() return character() and character():FindFirstChildOfClass("Humanoid") end
for _, spec in ipairs({ { "WalkSpeed", 0, 300, 16 }, { "JumpPower", 0, 300, 50 } }) do
    local prop, value, on = spec[1], spec[4], false
    local function apply()
        local h = humanoid()
        if h and h[prop] ~= value then h[prop] = value end
    end
    Body:Toggle({ Title = prop, Slider = { Min = spec[2], Max = spec[3], Default = spec[4], Callback = function(v)
        value = v
        if on then setLock("hum:" .. prop, prop .. " = " .. v, apply) end
    end }, Callback = function(state)
        on = state
        setLock("hum:" .. prop, prop .. " = " .. value, state and apply or nil)
    end })
end
Body:Toggle({ Title = "No PlatformStand", Desc = "Stand up when knocked down", Callback = function(on)
    setLock("platformstand", "PlatformStand = false", on and function()
        local h = humanoid()
        if h and h.PlatformStand then h.PlatformStand = false end
    end)
end })
Body:Toggle({ Title = "Root never anchored", Desc = "When a skill freezes u in place", Callback = function(on)
    setLock("anchored", "HumanoidRootPart.Anchored = false", on and function()
        local root = character() and character():FindFirstChild("HumanoidRootPart")
        if root and root.Anchored then root.Anchored = false end
    end)
end })

Window:SettingsTab({ Simple = true, Icon = false })
