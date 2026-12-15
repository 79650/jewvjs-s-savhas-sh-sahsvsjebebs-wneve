-- Qustah · Minigames
-- Highlights and helpers for the minigame maps, on the Qustah UI lib. Highlights are local overlays; Mines also
-- makes the mines opaque on this client and Balloon Platoon moves the mouse to the called balloon.
-- Also carries the hitbox expander (Hitbox tab).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- a second run replaces the first one
local env = getgenv and getgenv() or _G
if env.QustahMinigames then pcall(function() env.QustahMinigames:Destroy() end) end
for _, name in ipairs({ "QustahMapDebug", "QustahMinigames" }) do
    local old = playerGui:FindFirstChild(name)
    if old then old:Destroy() end
end

-- The UI lib: raw GitHub first, jsDelivr when raw fails (some connections get raw requests reset); a clear error when
-- neither works. (jsDelivr can be a few hours behind a new lib version, so it is only the fallback.)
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
    error("[Qustah Minigames] the UI lib could not be loaded:\n  " .. table.concat(problems, "\n  "), 0)
end
local Lib = loadLib()

----- Overlay -----
-- Adornments, highlights and the two top-centre panels live in their own ScreenGui, so they stay while the menu is hidden.

local overlay = Instance.new("ScreenGui")
overlay.Name = "QustahMinigames"
overlay.ResetOnSpawn = false
overlay.DisplayOrder = 100
overlay.IgnoreGuiInset = false
overlay.Parent = playerGui

local colors = {
    panel = Color3.fromRGB(15, 15, 21),
    stroke = Color3.fromRGB(64, 60, 96),
    text = Color3.fromRGB(234, 234, 242),
    muted = Color3.fromRGB(153, 153, 172),
    blue = Color3.fromRGB(64, 160, 255),
    red = Color3.fromRGB(255, 65, 80),
    orange = Color3.fromRGB(255, 155, 40),
    gold = Color3.fromRGB(255, 211, 65),
    nearest = Color3.fromRGB(120, 255, 150),
}
-- How the games draw (the Markers page writes here, the next pass draws with it): lines and distance tags on / off,
-- the glow's strength, the line width and a colour per meaning (team blocks and gold rings keep their own colours)
local markers = {
    lines = true, tags = true, glow = 0.5, width = 0.25,
    visibleOnly = false, pulse = false, rainbow = false, -- (Highlight extras, off at first)
    safe = Color3.fromRGB(60, 220, 120), danger = Color3.fromRGB(255, 70, 85), items = Color3.fromRGB(170, 120, 255),
}
local fontFamily = "rbxasset://fonts/families/Montserrat.json"
local padding = Vector3.new(0.06, 0.06, 0.06)

local function create(class, parent, props)
    local object = Instance.new(class)
    for key, value in pairs(props) do object[key] = value end
    object.Parent = parent
    return object
end

local function panelLabel(parent, y, height, size, weight, color)
    return create("TextLabel", parent, {
        Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, height), BackgroundTransparency = 1,
        FontFace = Font.new(fontFamily, weight), TextSize = size, TextColor3 = color, Text = "",
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
end

local function panel(width, height, title)
    local frame = create("Frame", overlay, {
        AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(width, height),
        BackgroundColor3 = colors.panel, BorderSizePixel = 0, Visible = false,
    })
    create("UICorner", frame, { CornerRadius = UDim.new(0, 10) })
    create("UIStroke", frame, { Color = colors.stroke, Thickness = 1 })
    panelLabel(frame, 6, 16, 10, Enum.FontWeight.Bold, colors.muted).Text = title
    return frame
end

local timerPanel = panel(220, 64, "TIMESTAMP TRACE")
local timerText = panelLabel(timerPanel, 24, 32, 24, Enum.FontWeight.Bold, colors.text)

local balloonPanel = panel(270, 96, "BALLOON POINTER")
local balloonText = panelLabel(balloonPanel, 26, 30, 22, Enum.FontWeight.Bold, colors.text)
local balloonNote = panelLabel(balloonPanel, 64, 18, 11, Enum.FontWeight.Medium, colors.muted)

----- In the map -----
-- A map lands in the workspace a few seconds before the players are teleported into it, and it can stay there after
-- they leave. A game counts as on only while you stand inside its map: the box around the map's parts (rotated parts
-- counted by their real extent), with some room around it. Measured again every 5 s while you are outside it and every
-- 15 s while inside, as parts can still be loading.

local boundsCache = setmetatable({}, { __mode = "k" }) -- map -> { min, max, at }
local boundsMargin = Vector3.new(20, 40, 20)

local function boundsOf(map)
    local cached = boundsCache[map]
    if cached and os.clock() - cached.at < (cached.inside and 15 or 5) then return cached end
    local low, high
    for _, part in ipairs(map:GetDescendants()) do
        if part:IsA("BasePart") then
            -- the world-space half extent of a rotated box: each axis takes its share of the three sides
            local cframe, size = part.CFrame, part.Size / 2
            local right, up, back = cframe.RightVector, cframe.UpVector, cframe.LookVector
            local half = Vector3.new(
                math.abs(right.X) * size.X + math.abs(up.X) * size.Y + math.abs(back.X) * size.Z,
                math.abs(right.Y) * size.X + math.abs(up.Y) * size.Y + math.abs(back.Y) * size.Z,
                math.abs(right.Z) * size.X + math.abs(up.Z) * size.Y + math.abs(back.Z) * size.Z)
            local position = cframe.Position
            local a, b = position - half, position + half
            low = low and Vector3.new(math.min(low.X, a.X), math.min(low.Y, a.Y), math.min(low.Z, a.Z)) or a
            high = high and Vector3.new(math.max(high.X, b.X), math.max(high.Y, b.Y), math.max(high.Z, b.Z)) or b
        end
    end
    cached = { at = os.clock(), min = low and low - boundsMargin, max = high and high + boundsMargin, inside = cached and cached.inside }
    boundsCache[map] = cached
    return cached
end

-- the map by its name, if you are inside it
local function mapWithYou(name)
    local map = workspace:FindFirstChild(name)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not map or not root then return nil end
    local bounds = boundsOf(map)
    if not bounds.min then return nil end
    local p, low, high = root.Position, bounds.min, bounds.max
    if p.X >= low.X and p.X <= high.X and p.Y >= low.Y and p.Y <= high.Y and p.Z >= low.Z and p.Z <= high.Z then
        bounds.inside = true
        return map
    end
    if bounds.inside then bounds.inside, bounds.at = false, 0 end -- left it: measure again next time
    return nil
end

-- Juggernaut: one player against everyone, named on the Juggernaut's health bar (PlayerGui.JugHealthGUI.Frame.Label,
-- its Health beside it): that player, or nil before one is chosen
local function juggernaut()
    local gui = player:FindFirstChildOfClass("PlayerGui")
    local bar = gui and gui:FindFirstChild("JugHealthGUI")
    local frame = bar and bar:FindFirstChild("Frame")
    local label, health = frame and frame:FindFirstChild("Label"), frame and frame:FindFirstChild("Health")
    if not (label and label:IsA("TextLabel")) then return nil end
    for _, each in ipairs(Players:GetPlayers()) do
        if each.Name == label.Text or each.DisplayName == label.Text then
            return each, health and health:IsA("TextLabel") and health.Text or nil
        end
    end
    return nil
end

----- Features -----
-- Each feature keeps its switch state, its marks (part or character -> adornment) and its status row.

local features = {}
local function feature(key)
    features[key] = features[key] or { on = false, marks = {}, dotRole = false } -- (false: dot colours not set yet)
    return features[key]
end

-- the status sits in the card's title row: muted while off, red on an error
local function statusColor(text)
    return text == "Off" and "muted" or (text:sub(1, 6) == "Error:" and "danger") or "text"
end
local function setStatus(item, text)
    if item.text == text then return end
    item.text = text
    if item.status then
        item.status:Set(text)
        item.status:SetColor(statusColor(text))
    end
end

----- Games -----
-- Every game's sync, by its key (the games table further down lists them). Each game's own helpers sit in a block of
-- their own, and all of them in this one: Luau allows 200 locals in a function, and the main chunk counts.
local sync = {}
local unloads = {} -- run on unload: the links the games keep open
do
    local blocks, mines, hide, timestamp = feature("blocks"), feature("mines"), feature("hide"), feature("timestamp")
    local cake, balloon, ring, gear = feature("cake"), feature("balloon"), feature("ring"), feature("gear")
    local shark, emerald, fishing = feature("shark"), feature("emerald"), feature("fishing")
    local dizzy, path, haunted = feature("dizzy"), feature("path"), feature("haunted")
    local outbreak, sword = feature("outbreak"), feature("sword")
    mines.saved = {} -- part -> { Transparency, LocalTransparencyModifier } before Mines made it opaque

    local function clearMarks(item, keep)
        for target, mark in pairs(item.marks) do
            if not (keep and keep[target]) then
                mark:Destroy()
                item.marks[target] = nil
            end
        end
    end

    local function box(item, part, color)
        local mark = item.marks[part]
        if not mark then
            mark = create("BoxHandleAdornment", overlay, { Adornee = part, AlwaysOnTop = true, ZIndex = 1, Transparency = 0.6 })
            item.marks[part] = mark
        end
        mark.Color3 = color
        mark.Size = part.Size + padding
    end

    -- "1 mine part", "3 mine parts"
    local function counted(n, one, many) return n .. " " .. (n == 1 and one or many) end

    -- a name over the part, seen through walls (no count limit)
    local function label(item, part, color, text)
        if item.marks[part] then
            item.marks[part].TextLabel.TextColor3 = color
            return
        end
        local billboard = create("BillboardGui", overlay, {
            Adornee = part, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(120, 18),
        })
        create("TextLabel", billboard, {
            Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = Font.new(fontFamily, Enum.FontWeight.Bold),
            TextSize = 13, TextColor3 = color, TextStrokeTransparency = 0.4, Text = text,
        })
        item.marks[part] = billboard
    end

    -- A Highlight (a glowing outline and fill) on a part or a model, in the Markers look: its glow, and seen through
    -- walls unless "Visible only" is on. Pulse and rainbow are animated by the loop below.
    local function highlight(item, target, color)
        local mark = item.marks[target]
        if not mark then
            mark = create("Highlight", overlay, { Adornee = target, OutlineTransparency = 0 })
            item.marks[target] = mark
        end
        mark.FillColor, mark.OutlineColor = color, color -- (its colour can change: a survivor turning zombie)
        mark.FillTransparency = 1 - markers.glow
        mark.DepthMode = markers.visibleOnly and Enum.HighlightDepthMode.Occluded or Enum.HighlightDepthMode.AlwaysOnTop
    end

    -- Pulse (the fill breathing) and rainbow (the colour going round), every frame while one of them is on; switched off,
    -- the next pass puts the plain look back
    local animation = RunService.RenderStepped:Connect(function()
        if not (markers.pulse or markers.rainbow) then return end
        local t = os.clock()
        local fill = 1 - markers.glow
        local wave = fill + (1 - fill) * 0.7 * (0.5 + 0.5 * math.sin(t * 4))
        local rainbow = Color3.fromHSV((t * 0.15) % 1, 0.75, 1)
        for _, item in pairs(features) do
            for _, mark in pairs(item.marks) do
                if mark.ClassName == "Highlight" then
                    if markers.pulse then mark.FillTransparency = wave end
                    if markers.rainbow then mark.FillColor, mark.OutlineColor = rainbow, rainbow end
                end
            end
        end
    end)
    table.insert(unloads, function() animation:Disconnect() end)

    -- A line (Beam) from you to a target part, for when it is off screen; line(state, nil) takes it away, so does
    -- switching lines off on the Markers page. Each user keeps its own state table.
    local function line(state, target, color)
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if not target or not root or not markers.lines then
            for _, object in pairs(state) do pcall(function() object:Destroy() end) end
            table.clear(state)
            return
        end
        if state.from and state.from.Parent == root and state.to and state.to.Parent == target then
            state.beam.Color = ColorSequence.new(color)
            state.beam.Width0, state.beam.Width1 = markers.width, markers.width
            return
        end
        for _, object in pairs(state) do pcall(function() object:Destroy() end) end
        state.from = create("Attachment", root, { Name = "QustahLineFrom" })
        state.to = create("Attachment", target, { Name = "QustahLineTo" })
        state.beam = create("Beam", root, {
            Name = "QustahLine", Attachment0 = state.from, Attachment1 = state.to, FaceCamera = true,
            Width0 = markers.width, Width1 = markers.width, LightEmission = 1, Color = ColorSequence.new(color),
            Transparency = NumberSequence.new(0.25),
        })
    end
    local beams = { cake = {}, emerald = {}, dizzy = {}, sprint = {}, gear = {}, crystal = {}, cola = {}, lanes = {}, hide = {} } -- one line state per game

    -- a part to stick a label or a line to: the part itself, a model's PrimaryPart, or its first part
    local function partOf(target)
        if target:IsA("BasePart") then return target end
        return (target:IsA("Model") and target.PrimaryPart) or target:FindFirstChildWhichIsA("BasePart", true)
    end

    -- how far a part is from you, in studs (huge while you have no character)
    local function distanceTo(part)
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        return (root and part) and (part.Position - root.Position).Magnitude or math.huge
    end

    -- the nearest of a list of parts
    local function nearestOf(parts)
        local best, bestDistance = nil, math.huge
        for _, part in ipairs(parts) do
            local distance = distanceTo(part)
            if distance < bestDistance then best, bestDistance = part, distance end
        end
        return best
    end

    -- Distance over parts, seen through walls ("Shark · 24 st"): entries = { { part, text, color }, ... }; the item's
    -- other texts go away
    local function tags(item, entries)
        item.tags = item.tags or {}
        if not markers.tags then entries = {} end
        local wanted = {}
        for _, entry in ipairs(entries) do
            local part, text, color = entry[1], entry[2], entry[3]
            wanted[part] = true
            local tag = item.tags[part]
            if not tag or not tag.Parent then
                tag = create("BillboardGui", overlay, {
                    Adornee = part, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(160, 16),
                    StudsOffset = Vector3.new(0, 3, 0),
                })
                create("TextLabel", tag, {
                    Name = "Text", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextSize = 12,
                    FontFace = Font.new(fontFamily, Enum.FontWeight.SemiBold), TextStrokeTransparency = 0.5,
                })
                item.tags[part] = tag
            end
            tag.Text.Text = text
            tag.Text.TextColor3 = color
        end
        for part, tag in pairs(item.tags) do
            if not wanted[part] then tag:Destroy() item.tags[part] = nil end
        end
    end
    local function studs(part)
        local distance = distanceTo(part)
        return distance < math.huge and (math.floor(distance + 0.5) .. " st") or ""
    end

    -- The objects under a root that pass test, found with one full scan when the root comes and then kept up to date as
    -- things are added and removed, so a big map is not searched again every pass. finder(root) gives the set (object ->
    -- true); finder(nil) lets go.
    local function collector(test)
        local state = { root = nil, found = {}, links = {} }
        return function(root)
            if state.root ~= root then
                for _, link in ipairs(state.links) do link:Disconnect() end
                table.clear(state.links)
                table.clear(state.found)
                state.root = root
                if root then
                    for _, object in ipairs(root:GetDescendants()) do
                        if test(object) then state.found[object] = true end
                    end
                    table.insert(state.links, root.DescendantAdded:Connect(function(object)
                        if test(object) then state.found[object] = true end
                    end))
                    table.insert(state.links, root.DescendantRemoving:Connect(function(object) state.found[object] = nil end))
                end
            end
            return state.found
        end
    end
    local function isPart(object) return object:IsA("BasePart") end

    do
        -- Block Hunt: just the blocks you go for, the other team's dropped ones (player.team, "red" / "blue"); both while the
        -- team is not known
        local blueBlocks, redBlocks = collector(isPart), collector(isPart)
        function sync.blocks()
            local hunt = workspace:FindFirstChild("Block Hunt")
            local team = player:FindFirstChild("team")
            team = team and team:IsA("ValueBase") and tostring(team.Value):lower() or nil
            local blue = blocks.on and team ~= "blue" and hunt and hunt:FindFirstChild("DroppedBlueBlocks") or nil
            local red = blocks.on and team ~= "red" and hunt and hunt:FindFirstChild("DroppedRedBlocks") or nil
            local wanted, count = {}, 0
            for _, source in ipairs({ { blueBlocks(blue), colors.blue }, { redBlocks(red), colors.red } }) do
                for part in pairs(source[1]) do
                    if not wanted[part] then
                        wanted[part] = true
                        count += 1
                        box(blocks, part, source[2])
                    end
                end
            end
            clearMarks(blocks, wanted)
            setStatus(blocks, not blocks.on and "Off" or ((blue or red) and counted(count, "block", "blocks")) or "Waiting for blocks")
        end
    end

    do
        local function restoreMines(keep)
            for part, values in pairs(mines.saved) do
                if not (keep and keep[part]) then
                    pcall(function()
                        part.Transparency = values[1]
                        part.LocalTransparencyModifier = values[2]
                    end)
                    mines.saved[part] = nil
                end
            end
        end

        -- Minefield March: the mines (map.mines) made visible, nothing drawn on them; given back when it goes off
        function sync.mines()
            local march = workspace:FindFirstChild("Minefield March")
            local map = march and march:FindFirstChild("map")
            local folder = map and map:FindFirstChild("mines")
            local shown, count = {}, 0
            if mines.on and folder then
                for _, part in ipairs(folder:GetDescendants()) do
                    if part:IsA("BasePart") then
                        shown[part] = true
                        count += 1
                        if not mines.saved[part] then mines.saved[part] = { part.Transparency, part.LocalTransparencyModifier } end
                        part.Transparency = 0
                        part.LocalTransparencyModifier = 0
                    end
                end
            end
            restoreMines(shown)
            setStatus(mines, not mines.on and "Off" or (folder and counted(count, "mine part", "mine parts")) or "Waiting for mines")
        end
    end

    do
        -- Ring Diver: the gold rings (RingGold in map.Rings) made visible on your screen: every part of them fully shown
        -- (their own transparency kept aside and given back when the switch goes off or the map leaves)
        local goldRings = collector(function(object) return object.Name == "RingGold" end)
        local shown = setmetatable({}, { __mode = "k" }) -- part -> its own Transparency
        local function hideAgain(keep)
            for part, old in pairs(shown) do
                if not (keep and keep[part]) then
                    pcall(function() part.Transparency = old end)
                    shown[part] = nil
                end
            end
        end
        table.insert(unloads, function() hideAgain() end)
        function sync.ring()
            local map = workspace:FindFirstChild("Ring Diver")
            local rings = map and map:FindFirstChild("Rings")
            local wanted, count = {}, 0
            for object in pairs(goldRings(ring.on and rings or nil)) do
                count += 1
                for _, part in ipairs(object:IsA("BasePart") and { object } or object:GetDescendants()) do
                    if part:IsA("BasePart") then
                        wanted[part] = true
                        if shown[part] == nil then shown[part] = part.Transparency end
                        part.Transparency = 0
                    end
                end
            end
            hideAgain(wanted)
            setStatus(ring, not ring.on and "Off" or (not rings and "Waiting for Ring Diver")
                or (count == 0 and "Waiting for RingGold") or (counted(count, "gold ring", "gold rings") .. " shown"))
        end
    end

    do
        -- Players listed in a Hide Hunt folder (Seekers / Hiders): children named after them, their characters, or String /
        -- ObjectValues pointing at them.
        local function playersIn(folder)
            local set = {}
            if not folder then return set end
            for _, other in ipairs(Players:GetPlayers()) do
                if folder:FindFirstChild(other.Name) then set[other] = true end
            end
            for _, object in ipairs(folder:GetDescendants()) do
                if object:IsA("StringValue") then
                    local who = Players:FindFirstChild(object.Value) or Players:GetPlayerByUserId(tonumber(object.Value) or 0)
                    if who then set[who] = true end
                elseif object:IsA("ObjectValue") and object.Value then
                    local who = object.Value:IsA("Player") and object.Value or Players:GetPlayerFromCharacter(object.Value)
                    if who then set[who] = true end
                elseif object:IsA("Model") then
                    local who = Players:GetPlayerFromCharacter(object)
                    if who then set[who] = true end
                end
            end
            return set
        end

        -- Hide Hunt: while you are a seeker, the hiders in a Highlight (danger colour) with how far they are
        function sync.hide()
            local map = workspace:FindFirstChild("Hide Hunt")
            local folder = map and map:FindFirstChild("Seekers")
            local seekers = hide.on and playersIn(folder) or {}
            local active = hide.on and seekers[player] == true
            -- the hiders are the ones in the map's Hiders folder; while it is missing or empty, everyone who is not a seeker
            local hiders = active and playersIn(map:FindFirstChild("Hiders")) or {}
            local listed = next(hiders) ~= nil
            local wanted, labels, count = {}, {}, 0
            if active then
                for _, other in ipairs(Players:GetPlayers()) do
                    local character = other.Character
                    local hider = other ~= player and (listed and hiders[other] or (not listed and not seekers[other]))
                    if hider and character and character:IsDescendantOf(workspace) then
                        count += 1
                        wanted[character] = true
                        highlight(hide, character, markers.danger)
                        local head = character:FindFirstChild("Head") or partOf(character)
                        if head then table.insert(labels, { head, studs(head), markers.danger }) end
                    end
                end
            end
            clearMarks(hide, wanted)
            tags(hide, labels)
            local heads = {}
            for _, entry in ipairs(labels) do table.insert(heads, entry[1]) end
            line(beams.hide, nearestOf(heads), markers.danger)
            setStatus(hide, not hide.on and "Off" or (not map and "Waiting for map") or (not folder and "Waiting for Seekers")
                or (not active and "Not a seeker")
                or counted(count, "hider", "hiders"))
        end
    end

    do
        local timerSource, timerLink
        local timerStand
        function sync.timestamp()
            -- every stand has its timer at Stand.Timer.timer.SurfaceGui.TextLabel. The nearest stand is looked for on every
            -- pass (4 stands, cheap): you may reach yours after the map comes, and another player's timer is never
            -- followed. The label's Text signal updates the panel in between.
            local map = workspace:FindFirstChild("Timestamp Trace")
            local source, stand = nil, nil
            local stands = map and map:FindFirstChild("Map1")
            stands = stands and stands:FindFirstChild("stands")
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            if timestamp.on and stands and root then
                local best = math.huge
                for _, candidate in ipairs(stands:GetChildren()) do
                    local label = candidate
                    for _, name in ipairs({ "Timer", "timer", "SurfaceGui", "TextLabel" }) do label = label and label:FindFirstChild(name) end
                    if label and label:IsA("TextLabel") then
                        local ok, pivot = pcall(function() return candidate:IsA("BasePart") and candidate.Position or candidate:GetPivot().Position end)
                        local distance = ok and (pivot - root.Position).Magnitude or math.huge
                        if not source or distance < best then source, stand, best = label, candidate, distance end
                    end
                end
            end
            timerStand = stand
            if source ~= timerSource then
                if timerLink then timerLink:Disconnect() timerLink = nil end
                timerSource = source
                if source then
                    timerText.Text = source.Text
                    timerLink = source:GetPropertyChangedSignal("Text"):Connect(function() timerText.Text = source.Text end)
                end
            end
            timerPanel.Visible = source ~= nil
            setStatus(timestamp, not timestamp.on and "Off" or (source and (timerStand.Name .. " · shown at the top") or "Waiting for timer"))
        end
        table.insert(unloads, function() if timerLink then timerLink:Disconnect() end end)
    end

    do
        -- "12", "Door 12", "House 12" -> 12
        local function numberOf(value)
            local text = tostring(value):match("^%s*(.-)%s*$"):lower()
            local number = text:match("^#?(%d+)$") or text:match("^door[%s_%-]*(%d+)$") or text:match("^house[%s_%-]*(%d+)$")
            return number and tonumber(number) or nil
        end

        -- Doors are the map's children with a SurfaceGui; the label text holds the number.
        local doorCache = { map = nil, at = -math.huge, items = {} }
        local function doorsFor(map)
            if doorCache.map == map and os.clock() - doorCache.at < 2 then return doorCache.items end
            local items = {}
            for _, child in ipairs(map:GetChildren()) do
                local surface = child:FindFirstChildWhichIsA("SurfaceGui")
                if surface then
                    local target = surface.Adornee or child
                    for _, label in ipairs(surface:GetDescendants()) do
                        if label:IsA("TextLabel") or label:IsA("TextButton") then
                            local number = numberOf((label.Text:gsub("<[^>]->", "")))
                            if number then
                                items[number] = items[number] or {}
                                items[number][target] = true
                            end
                        end
                    end
                end
            end
            doorCache = { map = map, at = os.clock(), items = items }
            return items
        end

        -- The cake is a Tool named after its door ("32"), in your hand or your backpack; while there is none, the game's
        -- cake counter (PlayerGui.cakecount.TextLabel)
        local function cakeNumber()
            for _, holder in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
                for _, tool in ipairs(holder and holder:GetChildren() or {}) do
                    local number = tool:IsA("Tool") and numberOf(tool.Name)
                    if number then return number end
                end
            end
            local counter = player:FindFirstChildOfClass("PlayerGui")
            counter = counter and counter:FindFirstChild("cakecount")
            counter = counter and counter:FindFirstChild("TextLabel")
            return counter and numberOf(counter.Text) or nil
        end

        function sync.cake()
            local map = workspace:FindFirstChild("Cake Delivery")
            local number = cake.on and map and cakeNumber() or nil
            local wanted = number and doorsFor(map)[number] or {}
            for target in pairs(wanted) do
                if target:IsDescendantOf(map) then highlight(cake, target, markers.safe) end
            end
            clearMarks(cake, map and wanted or nil)
            local count, door = 0, nil
            for target in pairs(cake.marks) do
                count += 1
                door = door or (target:IsA("BasePart") and target or target:FindFirstChildWhichIsA("BasePart", true))
            end
            line(beams.cake, door, markers.safe)
            tags(cake, door and { { door, "Door " .. tostring(number) .. " · " .. studs(door), markers.safe } } or {})
            setStatus(cake, not cake.on and "Off" or (not map and "Waiting for map") or (not number and "No cake yet")
                or (count == 0 and ("Door not found: " .. number)) or ("Target door: " .. number))
        end
    end

    -- the mouse moved to a screen point and clicked there (Balloon Platoon, Blast Mining)
    local function moveMouse(x, y)
        if type(mousemoveabs) == "function" and pcall(mousemoveabs, x, y) then return true end
        return pcall(function() game:GetService("VirtualInputManager"):SendMouseMoveEvent(x, y, game) end)
    end
    local function clickMouse(x, y) -- (pressed where the pointer was just put)
        if type(mouse1click) == "function" and pcall(mouse1click) then return true end
        return pcall(function()
            local input = game:GetService("VirtualInputManager")
            input:SendMouseButtonEvent(x, y, 0, true, game, 0)
            input:SendMouseButtonEvent(x, y, 0, false, game, 0)
        end)
    end

    do
        ----- Balloon Platoon -----
        -- Your area's colour (E .. Character.RoomNumber, else the nearest area) is watched; when it changes, the mouse moves
        -- to the balloon of that colour (Bloons.<colour>) once.
        local balloonColors = {
            Green = Color3.fromRGB(75, 220, 100), Teal = Color3.fromRGB(65, 220, 205), Magenta = Color3.fromRGB(245, 100, 220),
            Yellow = Color3.fromRGB(250, 220, 85), Blue = Color3.fromRGB(90, 160, 255), Red = Color3.fromRGB(255, 100, 110),
        }
        local balloonLinks = {}
        local boundColour, boundBloons, sourceText, lastTarget
        local balloonRevision, pointedRevision = 0, -1
        local clickRetried = -1 -- the revision whose click already got its second try
        local shotAt, shots, shotsRevision = 0, 0, -1 -- the last shot, and how many this colour got

        local function disconnectBalloon()
            for _, link in ipairs(balloonLinks) do link:Disconnect() end
            table.clear(balloonLinks)
            boundColour, boundBloons, sourceText, lastTarget = nil, nil, nil, nil
            balloonRevision += 1
        end

        -- the area's colour (its "colour" StringValue, e.g. "Yellow"): the colour's name, or nil while it is empty
        local function readBalloonColor()
            local value = boundColour:IsA("StringValue") and boundColour.Value or ""
            return balloonColors[value] and value or nil, value
        end

        local function tryBalloon()
            if not balloon.on or not boundColour or not boundBloons then return end
            local map = mapWithYou("Balloon Platoon") -- (also from the colour event: never while you are out of the map)
            if not map or not boundColour:IsDescendantOf(map) or not boundBloons:IsDescendantOf(map) then return end
            local target, raw = readBalloonColor()
            if raw ~= sourceText or target ~= lastTarget then
                sourceText, lastTarget = raw, target
                balloonRevision += 1
            end
            balloonText.Text = target or "Waiting for color"
            balloonText.TextColor3 = balloonColors[target] or colors.text
            if not target then balloonNote.Text = "Waiting for area color" return end
            if pointedRevision == balloonRevision then return end
            local camera = workspace.CurrentCamera
            if not camera then balloonNote.Text = "Waiting for camera" return end
            -- the balloons are named after their colour, several of each: the one on screen nearest its middle
            -- (viewport point: mouse input counts from the top of the game window, the top bar included)
            local object, point, any
            local middle, best = camera.ViewportSize / 2, math.huge
            for _, child in ipairs(boundBloons:GetChildren()) do
                local part = child.Name == target and (child:IsA("BasePart") and child or child:FindFirstChildWhichIsA("BasePart", true))
                if part and part.Transparency < 1 then
                    any = true
                    local at, onScreen = camera:WorldToViewportPoint(part.Position)
                    local off = (Vector2.new(at.X, at.Y) - middle).Magnitude
                    if onScreen and off < best then object, point, best = child, at, off end
                end
            end
            if not any then balloonNote.Text = "Waiting for " .. target .. " balloon" return end
            if not object then balloonNote.Text = "Target offscreen: " .. target return end
            local x, y = math.floor(point.X + 0.5), math.floor(point.Y + 0.5)
            if moveMouse(x, y) then
                pointedRevision = balloonRevision
                shotAt = os.clock()
                balloonNote.Text = "Pointer moved: " .. target
                if balloon.click then
                    -- a moment later (some executors move the pointer a frame late), still quick: the balloon moves off within
                    -- a second. A failed click points again once on the next pass.
                    local revision = balloonRevision
                    task.delay(0.03, function()
                        if revision ~= balloonRevision or not balloon.on then return end
                        if clickMouse(x, y) then
                            balloonNote.Text = "Clicked: " .. target
                        elseif clickRetried ~= revision then
                            clickRetried = revision
                            pointedRevision = -1
                            balloonNote.Text = "Click failed, trying again: " .. target
                            task.defer(tryBalloon)
                        else
                            balloonNote.Text = "Click failed: " .. target
                        end
                    end)
                end
            else
                balloonNote.Text = "Mouse input unavailable"
            end
        end

        local balloonArea -- the area in use, kept until the map leaves
        local function nearestBalloonArea(map)
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            if not root then return nil end
            local best, bestDistance = nil, math.huge
            for _, area in ipairs(map:GetChildren()) do
                if area.Name:match("^E%d+$") and area:FindFirstChild("colour") and area:FindFirstChild("Bloons") then
                    local distance = math.huge
                    for _, object in ipairs(area.Bloons:GetChildren()) do
                        local part = object:IsA("BasePart") and object or object:FindFirstChildWhichIsA("BasePart", true)
                        if part then distance = math.min(distance, (part.Position - root.Position).Magnitude) end
                    end
                    if distance == math.huge then
                        local model = area:FindFirstChild("map")
                        if not (model and model:IsA("Model")) then model = area:IsA("Model") and area or nil end
                        if model then distance = (model:GetPivot().Position - root.Position).Magnitude end
                    end
                    if distance < bestDistance then best, bestDistance = area, distance end
                end
            end
            return best
        end

        function sync.balloon()
            local map = workspace:FindFirstChild("Balloon Platoon")
            balloonPanel.Visible = balloon.on and map ~= nil
            balloonPanel.Position = UDim2.new(0.5, 0, 0, timerPanel.Visible and 90 or 16)
            if not balloon.on or not map then
                if boundColour or boundBloons then disconnectBalloon() end
                clearMarks(balloon)
                balloonArea = nil
                setStatus(balloon, not balloon.on and "Off" or "Waiting for map")
                return
            end
            -- your own area is "E" .. Character.RoomNumber; without it the nearest one, picked once per map (moving balloons
            -- could otherwise flip it between areas)
            local room = player.Character and player.Character:FindFirstChild("RoomNumber")
            local own = room and room:IsA("ValueBase") and map:FindFirstChild("E" .. tostring(room.Value))
            if own and own:FindFirstChild("colour") and own:FindFirstChild("Bloons") then
                balloonArea = own
            elseif not (balloonArea and balloonArea:IsDescendantOf(map)) then
                balloonArea = nearestBalloonArea(map)
            end
            local area = balloonArea
            local colour = area and area:FindFirstChild("colour")
            local bloons = area and area:FindFirstChild("Bloons")
            if colour ~= boundColour or bloons ~= boundBloons then
                disconnectBalloon()
                boundColour, boundBloons = colour, bloons
                if colour and bloons then
                    local function changed() task.defer(tryBalloon) end
                    if colour:IsA("StringValue") then table.insert(balloonLinks, colour:GetPropertyChangedSignal("Value"):Connect(changed)) end
                    table.insert(balloonLinks, bloons.ChildAdded:Connect(changed))
                end
            end
            if colour and bloons then
                setStatus(balloon, "Watching " .. area.Name)
                -- the arrow can miss a moving balloon: while the colour is still called (nobody hit it), shot again a
                -- moment later, three shots per colour at most
                if shotsRevision ~= balloonRevision then shotsRevision, shots = balloonRevision, 0 end
                if balloon.click and pointedRevision == balloonRevision and shots < 2 and os.clock() - shotAt > 0.9 then
                    shots += 1
                    pointedRevision = -1
                end
                tryBalloon()
                -- every balloon of the called colour glows in that colour
                local called = readBalloonColor()
                local wanted = {}
                for _, child in ipairs(called and bloons:GetChildren() or {}) do
                    local part = child.Name == called and partOf(child)
                    if part and part.Transparency < 1 then
                        wanted[child] = true
                        highlight(balloon, child, balloonColors[called])
                    end
                end
                clearMarks(balloon, wanted)
            else
                clearMarks(balloon)
                setStatus(balloon, "Waiting for your area")
                balloonText.Text, balloonText.TextColor3 = "Waiting for source", colors.text
                balloonNote.Text = "Nearest E1 / E2 / E3 area"
            end
        end
        table.insert(unloads, disconnectBalloon)
    end

    do
        ----- Gear Battle -----
        -- Every gear (a Tool or anything with a Handle) lying in map.ignore gets a box and a label with its name.

        local function spaced(name)
            return (name:gsub("_", " "):gsub("(%l)(%u)", "%1 %2"))
        end

        local function gearMark(part)
            local outline = create("BoxHandleAdornment", overlay, {
                Adornee = part, AlwaysOnTop = true, ZIndex = 1, Transparency = 0.6, Color3 = markers.items,
            })
            local billboard = create("BillboardGui", overlay, {
                Adornee = part, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(180, 18),
                StudsOffset = Vector3.new(0, 2.5, 0),
            })
            local name = create("TextLabel", billboard, {
                Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = Font.new(fontFamily, Enum.FontWeight.Bold),
                TextSize = 13, TextColor3 = colors.text, TextStrokeTransparency = 0.4, Text = "",
            })
            return {
                part = part, outline = outline, name = name,
                Destroy = function() outline:Destroy() billboard:Destroy() end,
            }
        end

        -- what else lands in map.ignore: shots and their effects, never a gear
        -- (names seen in rounds: gears are named after themselves, "Tactical Airstrike", "Luger", ...)
        local notGears = { projectile = true, effect = true, part = true, hit = true, bullet = true, rocket = true, handle = true }

        function sync.gear()
            local map = workspace:FindFirstChild("Gear Battle")
            local folder = map and map:FindFirstChild("map")
            folder = folder and folder:FindFirstChild("ignore")
            local wanted, count, parts = {}, 0, {}
            if gear.on and folder then
                for _, object in ipairs(folder:GetChildren()) do
                    -- a gear is a Tool, carries a Handle part, or is a pickup part named after its gear
                    local handle = object:FindFirstChild("Handle")
                    local part = handle and handle:IsA("BasePart") and handle
                        or (object:IsA("Tool") and object:FindFirstChildWhichIsA("BasePart", true))
                        or (object:IsA("BasePart") and not notGears[object.Name:lower()] and object)
                        or nil
                    if part then
                        wanted[object] = true
                        count += 1
                        table.insert(parts, part)
                        local mark = gear.marks[object]
                        if not mark or mark.part ~= part then
                            if mark then mark.Destroy() end
                            mark = gearMark(part)
                            gear.marks[object] = mark
                        end
                        mark.outline.Size = part.Size + padding
                        mark.outline.Color3 = markers.items
                        mark.name.Text = spaced(object.Name) .. " · " .. studs(part)
                    end
                end
            end
            for object, mark in pairs(gear.marks) do
                if not wanted[object] then
                    mark.Destroy()
                    gear.marks[object] = nil
                end
            end
            local nearest = nearestOf(parts)
            line(beams.gear, nearest, markers.items)
            setStatus(gear, not gear.on and "Off" or (not map and "Waiting for map") or (not folder and "Waiting for gears")
                or (count == 0 and "No gears yet") or (counted(count, "gear", "gears") .. " · next " .. studs(nearest)))
        end
    end

    -- Sharkbait boat boost: while you sit in your own boat (boats.boat_<you>), its speed itself is raised by the share
    -- picked ("Boat boost"): whatever in the boat sets its speed (a VehicleSeat's MaxSpeed, a mover's velocity or force,
    -- a motor hinge's speed) is kept at its own value times (1 + share), also each time the game writes it again. A boat
    -- with none of those is pushed on instead, every frame by that share of the way it went. All back as it was when you
    -- get out, the switch goes off or the share is 0.
    shark.boost = 0.15
    local driveProps = {
        VehicleSeat = "MaxSpeed", BodyVelocity = "Velocity", LinearVelocity = "VectorVelocity",
        BodyThrust = "Force", VectorForce = "Force", HingeConstraint = "AngularVelocity",
    }
    local driven = {} -- instance -> { prop, base, link }
    local drivenBoat, writing, boatHow = nil, false, nil
    local function setDrive(object, entry)
        writing = true
        pcall(function() object[entry.prop] = entry.base * (1 + shark.boost) end)
        writing = false
    end
    local function releaseBoat()
        for object, entry in pairs(driven) do
            entry.link:Disconnect()
            writing = true
            pcall(function() object[entry.prop] = entry.base end)
            writing = false
        end
        table.clear(driven)
        drivenBoat, boatHow = nil, nil
    end
    local function takeBoat(boat)
        releaseBoat()
        drivenBoat = boat
        for _, object in ipairs(boat:GetDescendants()) do
            local prop = driveProps[object.ClassName]
            local motor = object.ClassName ~= "HingeConstraint" or object.ActuatorType == Enum.ActuatorType.Motor
            if prop and motor then
                local entry = { prop = prop, base = object[prop] }
                entry.link = object:GetPropertyChangedSignal(prop):Connect(function()
                    if writing then return end
                    entry.base = object[prop]
                    setDrive(object, entry)
                end)
                driven[object] = entry
                setDrive(object, entry)
                boatHow = boatHow or (object.ClassName == "VehicleSeat" and "speed setting" or "motors")
            end
        end
        boatHow = boatHow or "push"
    end
    local boatPush
    local function pushBoat(dt)
        local map = workspace:FindFirstChild("Sharkbait")
        local boats = map and map:FindFirstChild("boats")
        local boat = boats and boats:FindFirstChild("boat_" .. player.Name)
        local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        local seat = humanoid and humanoid.SeatPart
        local riding = boat and seat and seat:IsDescendantOf(boat) and shark.boost > 0
        if not riding then
            if drivenBoat then releaseBoat() end
            return
        end
        if drivenBoat ~= boat then takeBoat(boat) end
        if boatHow ~= "push" then
            -- (a new share from the slider: written at once)
            for object, entry in pairs(driven) do
                local want = entry.base * (1 + shark.boost)
                if object[entry.prop] ~= want then setDrive(object, entry) end
            end
            return
        end
        local velocity = seat.AssemblyLinearVelocity
        local flat = Vector3.new(velocity.X, 0, velocity.Z)
        if flat.Magnitude < 2 then return end
        boat:PivotTo(boat:GetPivot() + flat * dt * shark.boost)
    end
    table.insert(unloads, function()
        if boatPush then boatPush:Disconnect() end
        releaseBoat()
    end)

    -- Sharkbait: the shark (Sharkbait.shark) in a Highlight (danger colour); nothing while you are the shark (a SharkScript in your
    -- character)
    function sync.shark()
        local map = workspace:FindFirstChild("Sharkbait")
        if shark.on and map and not boatPush then
            boatPush = RunService.Heartbeat:Connect(pushBoat)
        elseif not (shark.on and map) and boatPush then
            boatPush:Disconnect()
            boatPush = nil
            releaseBoat()
        end
        local target = map and map:FindFirstChild("shark")
        local isShark = player.Character ~= nil and player.Character:FindFirstChild("SharkScript") ~= nil
        local wanted = {}
        if shark.on and target and not isShark then
            wanted[target] = true
            highlight(shark, target, markers.danger)
        end
        clearMarks(shark, wanted)
        local body = wanted[target] and partOf(target)
        tags(shark, body and { { body, "Shark · " .. studs(body), markers.danger } } or {})
        local boosting = boatHow and (" · boat +" .. math.floor(shark.boost * 100 + 0.5) .. "% (" .. boatHow .. ")") or ""
        setStatus(shark, not shark.on and "Off" or (not map and "Waiting for map") or (isShark and "You're da shark")
            or (not target and ("Waiting for shark" .. boosting)) or ("Shark shown" .. boosting))
    end

    -- Manic Mining: every emerald (workspace["Manic Mining"].emerald, a Part) boxed (items colour), with a line to it.
    -- Only the map's own children are looked at: the map is full of blocks, so no deep search.
    function sync.emerald()
        local map = workspace:FindFirstChild("Manic Mining")
        local wanted, count, first = {}, 0, nil
        if emerald.on and map then
            for _, child in ipairs(map:GetChildren()) do
                if child.Name == "emerald" and child:IsA("BasePart") then
                    wanted[child] = true
                    count += 1
                    first = first or child
                    box(emerald, child, markers.items)
                end
            end
        end
        clearMarks(emerald, wanted)
        line(beams.emerald, first, markers.items)
        tags(emerald, first and { { first, "Emerald · " .. studs(first), markers.items } } or {})
        setStatus(emerald, not emerald.on and "Off" or (not map and "Waiting for map") or (count == 0 and "Waiting for emeralds")
            or (count == 1 and "1 emerald") or (count .. " emeralds"))
    end

    -- Fishing Frenzy: the sharks in every spot's LiveFish removed (locally) as they come
    fishing.removed = 0
    function sync.fishing()
        local map = workspace:FindFirstChild("Fishing Frenzy")
        local spots = map and map:FindFirstChild("Spots")
        if fishing.on and spots then
            for _, spot in ipairs(spots:GetChildren()) do
                local live = spot:FindFirstChild("LiveFish")
                for _, fish in ipairs(live and live:GetChildren() or {}) do
                    if fish.Name:find("Shark") then
                        fish:Destroy()
                        fishing.removed += 1
                    end
                end
            end
        end
        setStatus(fishing, not fishing.on and "Off" or (not map and "Waiting for map") or (not spots and "Waiting for fish")
            or (counted(fishing.removed, "shark", "sharks") .. " removed"))
    end

    ----- Highlight games -----
    local white = Color3.fromRGB(240, 240, 245) -- (survivors; the rest take the Markers colours)

    -- marks the given targets and clears the rest
    local function markOnly(item, targets, color)
        local wanted = {}
        for _, target in ipairs(targets) do
            wanted[target] = true
            highlight(item, target, color)
        end
        clearMarks(item, wanted)
        return #targets
    end

    local chosenIn = collector(function(object) return object.Name == "chosen" end)

    -- the other players' characters, for the player ESPs
    local function others()
        local list = {}
        for _, other in ipairs(Players:GetPlayers()) do
            local character = other.Character
            if other ~= player and character and character:IsDescendantOf(workspace) then table.insert(list, { other, character }) end
        end
        return list
    end

    -- Dizzying Decisions: the safe platform in map.plats (plat1-4; the "middle" you start on is none of them). The game
    -- shows it with a "dohighlight" value set to true and then spins the platforms, turning the value off again: the
    -- platform seen true last is kept and followed until another one turns true. Its value is watched, so a short reveal
    -- between two passes is not missed. Without any dohighlight values, the platforms without a "killCharacter" part.
    local reveal = { plats = nil, plat = nil, links = {} }
    local function watchReveal(plats)
        if reveal.plats == plats then return end
        for _, link in ipairs(reveal.links) do link:Disconnect() end
        table.clear(reveal.links)
        reveal.plats, reveal.plat = plats, nil
        if not plats then return end
        local function hook(flag)
            if flag.Name ~= "dohighlight" or not flag:IsA("ValueBase") then return end
            local function seen()
                if flag.Value == true and flag.Parent then
                    reveal.plat = flag.Parent
                    task.defer(function() if dizzy.on then pcall(sync.dizzy) end end)
                end
            end
            seen()
            table.insert(reveal.links, flag:GetPropertyChangedSignal("Value"):Connect(seen))
        end
        for _, object in ipairs(plats:GetDescendants()) do hook(object) end
        table.insert(reveal.links, plats.DescendantAdded:Connect(hook))
    end
    table.insert(unloads, function() watchReveal(nil) end)

    function sync.dizzy()
        local map = workspace:FindFirstChild("Dizzying Decisions")
        local plats = map and map:FindFirstChild("map")
        plats = plats and plats:FindFirstChild("plats")
        watchReveal(dizzy.on and plats or nil)
        local safe, flagged = {}, false
        if dizzy.on and plats then
            for _, plat in ipairs(plats:GetChildren()) do
                local flag = plat:FindFirstChild("dohighlight")
                if flag and flag:IsA("ValueBase") then flagged = true end
            end
            if flagged then
                if reveal.plat and reveal.plat.Parent == plats then table.insert(safe, reveal.plat) end
            else
                for _, plat in ipairs(plats:GetChildren()) do
                    if plat:FindFirstChild("killCharacter", true) == nil then table.insert(safe, plat) end
                end
            end
        end
        -- the whole platform glows (it turns as one model); the line goes to its Part
        local count = markOnly(dizzy, safe, markers.safe)
        local parts = {}
        for _, plat in ipairs(safe) do table.insert(parts, plat:FindFirstChild("Part") or partOf(plat)) end
        line(beams.dizzy, nearestOf(parts), markers.safe)
        setStatus(dizzy, not dizzy.on and "Off" or (not map and "Waiting for map") or (not plats and "Waiting for platforms")
            or (flagged and count == 0 and "Waiting for da reveal") or (count .. " safe"))
    end

    -- Only One Path: map.tiles; the real path's tiles carry no Script (the fake ones do), boxed in the safe colour (boxes
    -- have no count limit, a path is many tiles). A line on top of them joins them in walking order, bending where the
    -- path bends: it starts at an end of the path (a tile with one neighbour, the one nearest you when it is worked out)
    -- and goes from each tile to its nearest unused neighbour. Worked out once per set of tiles.
    local walk = { tiles = nil, count = 0, pieces = {} } -- the tiles the line was drawn for, and its attachments / beams
    local function dropWalk()
        for _, piece in ipairs(walk.pieces) do pcall(function() piece:Destroy() end) end
        walk.pieces, walk.tiles, walk.count = {}, nil, 0
    end
    table.insert(unloads, dropWalk)
    local function orderTiles(list)
        -- neighbours: closer than half again the usual gap between a tile and its nearest one
        local gaps = {}
        for _, tile in ipairs(list) do
            local best = math.huge
            for _, other in ipairs(list) do
                if other ~= tile then best = math.min(best, (other.Position - tile.Position).Magnitude) end
            end
            if best < math.huge then table.insert(gaps, best) end
        end
        table.sort(gaps)
        local reach = (gaps[math.max(1, math.ceil(#gaps / 2))] or 0) * 1.5
        local function neighbours(tile)
            local near = {}
            for _, other in ipairs(list) do
                if other ~= tile and (other.Position - tile.Position).Magnitude <= reach then table.insert(near, other) end
            end
            return near
        end
        local start, startDistance = nil, math.huge
        for _, tile in ipairs(list) do
            if #neighbours(tile) == 1 and distanceTo(tile) < startDistance then start, startDistance = tile, distanceTo(tile) end
        end
        start = start or nearestOf(list)
        local order, used, current = {}, {}, start
        while current do
            table.insert(order, current)
            used[current] = true
            local nextTile, nextDistance = nil, math.huge
            for _, other in ipairs(neighbours(current)) do
                local distance = (other.Position - current.Position).Magnitude
                if not used[other] and distance < nextDistance then nextTile, nextDistance = other, distance end
            end
            current = nextTile
        end
        return order
    end
    local function drawWalk(tiles, list)
        dropWalk()
        walk.tiles, walk.count = tiles, #list
        local previous
        for _, tile in ipairs(orderTiles(list)) do
            local point = create("Attachment", tile, { Name = "QustahPath", Position = Vector3.new(0, tile.Size.Y / 2 + 0.3, 0) })
            table.insert(walk.pieces, point)
            if previous then
                table.insert(walk.pieces, create("Beam", tile, {
                    Name = "QustahPath", Attachment0 = previous, Attachment1 = point, FaceCamera = true, LightEmission = 1,
                    Segments = 1, Transparency = NumberSequence.new(0.1),
                }))
            end
            previous = point
        end
    end
    function sync.path()
        local map = workspace:FindFirstChild("Only One Path")
        local tiles = map and map:FindFirstChild("map")
        tiles = tiles and tiles:FindFirstChild("tiles")
        local wanted, list = {}, {}
        if path.on and tiles then
            for _, tile in ipairs(tiles:GetChildren()) do
                if tile:IsA("BasePart") and not tile:FindFirstChild("Script") then
                    wanted[tile] = true
                    table.insert(list, tile)
                    box(path, tile, markers.safe)
                end
            end
        end
        clearMarks(path, wanted)
        if #list < 2 or not markers.lines then
            dropWalk()
        elseif walk.tiles ~= tiles or walk.count ~= #list then
            drawWalk(tiles, list)
        end
        for _, piece in ipairs(walk.pieces) do
            if piece:IsA("Beam") then
                piece.Color = ColorSequence.new(markers.safe)
                piece.Width0, piece.Width1 = markers.width, markers.width
            end
        end
        setStatus(path, not path.on and "Off" or (not map and "Waiting for map") or (not tiles and "Waiting for tiles")
            or counted(#list, "safe tile", "safe tiles"))
    end

    -- Haunted Hallways: the right door of each hallway (a "chosen" value of 3 next to the door's Part, one the game has
    -- not boxed itself with a SelectionBox), "Door" over it in the safe colour
    function sync.haunted()
        local map = workspace:FindFirstChild("Haunted Hallways")
        local doors = {}
        for object in pairs(chosenIn(haunted.on and map or nil)) do
            if object:IsA("ValueBase") and object.Value == 3 then
                local part = object.Parent and object.Parent:FindFirstChild("Part")
                if part and not part:FindFirstChild("SelectionBox") then table.insert(doors, part) end
            end
        end
        local wanted = {}
        for _, door in ipairs(doors) do
            wanted[door] = true
            label(haunted, door, markers.safe, "Door")
        end
        clearMarks(haunted, wanted)
        local count = #doors
        setStatus(haunted, not haunted.on and "Off" or (not map and "Waiting for map") or (count == 0 and "Waiting for doors")
            or counted(count, "door", "doors"))
    end

    -- Outbreak: zombies (a "myzcolor" in the character) in the danger colour, survivors white
    function sync.outbreak()
        local map = workspace:FindFirstChild("Outbreak")
        local wanted, zombies, total, labels = {}, 0, 0, {}
        if outbreak.on and map then
            for _, entry in ipairs(others()) do
                local character = entry[2]
                total += 1
                local zombie = character:FindFirstChild("myzcolor") ~= nil
                if zombie then zombies += 1 end
                wanted[character] = true
                highlight(outbreak, character, zombie and markers.danger or white)
                local head = zombie and (character:FindFirstChild("Head") or partOf(character))
                if head then table.insert(labels, { head, "Zombie · " .. studs(head), markers.danger }) end
            end
        end
        clearMarks(outbreak, wanted)
        tags(outbreak, labels)
        setStatus(outbreak, not outbreak.on and "Off" or (not map and "Waiting for map")
            or (counted(zombies, "zombie", "zombies") .. " · " .. counted(total - zombies, "survivor", "survivors")))
    end

    -- Solo Swordsman: every other player, in the danger colour
    function sync.sword()
        local map = workspace:FindFirstChild("Solo Swordsman")
        local characters = {}
        if sword.on and map then
            for _, entry in ipairs(others()) do table.insert(characters, entry[2]) end
        end
        local count = markOnly(sword, characters, markers.danger)
        setStatus(sword, not sword.on and "Off" or (not map and "Waiting for map") or counted(count, "player", "players"))
    end

    do
        -- Expedition Sprint: the speed boosts (the map's "SpeedBoost" parts) still ahead of you glow in the items colour, the
        -- nearest of them with a line and its distance. A boost counts as taken the moment you touch it (its Touched
        -- event) or stand on it; one you ran past (further from the finish, Goal.Goal, than you are) is left behind. Either
        -- way the line moves on to the next one at once.
        local sprint = feature("sprint")
        local boosts = collector(function(object) return object.Name == "SpeedBoost" and (object:IsA("BasePart") or object:IsA("Model")) end)
        local taken, touches, takenMap = {}, {}, nil -- boost -> true; part -> its Touched link; the map they belong to
        local function forget()
            for _, link in pairs(touches) do link:Disconnect() end
            table.clear(touches)
            table.clear(taken)
        end
        table.insert(unloads, forget)
        function sync.sprint()
            local map = workspace:FindFirstChild("Expedition Sprint")
            if not sprint.on or map ~= takenMap then
                forget()
                takenMap = sprint.on and map or nil
            end
            local wanted, left, total, open = {}, 0, 0, {}
            local goal = map and map:FindFirstChild("Goal")
            goal = goal and partOf(goal)
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            local toGoal = (goal and root) and (goal.Position - root.Position).Magnitude or nil
            for boost in pairs(boosts(sprint.on and map or nil)) do
                local part = partOf(boost)
                if part then
                    total += 1
                    if not touches[part] then
                        touches[part] = part.Touched:Connect(function(hit)
                            if player.Character and hit:IsDescendantOf(player.Character) then
                                taken[boost] = true
                                task.defer(function() if sprint.on then pcall(sync.sprint) end end)
                            end
                        end)
                    end
                    -- (standing on it counts too, in case the touch was missed)
                    if distanceTo(part) < part.Size.Magnitude / 2 + 3 then taken[boost] = true end
                    local behind = toGoal and (goal.Position - part.Position).Magnitude > toGoal + 5
                    if not taken[boost] and not behind then
                        left += 1
                        wanted[boost] = true
                        highlight(sprint, boost, markers.items)
                        table.insert(open, part)
                    end
                end
            end
            clearMarks(sprint, wanted)
            -- no boost left ahead: the line goes to the finish instead
            local nearest = nearestOf(open)
            local finish = sprint.on and not nearest and goal or nil
            line(beams.sprint, nearest or finish, nearest and markers.items or markers.safe)
            tags(sprint, (nearest and { { nearest, "Boost · " .. studs(nearest), markers.items } })
                or (finish and { { finish, "Finish · " .. studs(finish), markers.safe } }) or {})
            setStatus(sprint, not sprint.on and "Off" or (not map and "Waiting for map") or (total == 0 and "Waiting for boosts")
                or (left == 0 and ("No boosts ahead" .. (goal and (" · finish " .. studs(goal)) or ""))) or (counted(left, "boost", "boosts") .. " ahead · next " .. studs(nearest)))
        end
    end

    do
        -- Deforestation Dash: over every standing tree (rtree red, btree blue, a "hitsleft" value) the hits it has left,
        -- in its team's colour
        local forest = feature("forest")
        local swung = { axe = nil, link = nil, extra = 0 } -- the axe watched for Double hit, and the extra touches sent
        table.insert(unloads, function() if swung.link then swung.link:Disconnect() end end)
        function sync.forest()
            local map = workspace:FindFirstChild("Deforestation Dash")
            local entries, red, blue = {}, 0, 0
            if forest.on and map then
                for _, tree in ipairs(map:GetChildren()) do
                    local hits = (tree.Name == "rtree" or tree.Name == "btree") and tree:FindFirstChild("hitsleft")
                    local part = hits and hits:IsA("ValueBase") and (tree:FindFirstChild("trunk") or partOf(tree))
                    local left = part and tonumber(hits.Value) or 0
                    if left > 0 then
                        local isRed = tree.Name == "rtree"
                        if isRed then red += 1 else blue += 1 end
                        table.insert(entries, { part, counted(left, "hit", "hits"), isRed and colors.red or colors.blue })
                    end
                end
            end
            tags(forest, entries)
            -- Double hit: the axe in your hand is watched; each swing (its Activated) is followed a moment later by a
            -- second touch of its blade (Handle) on the nearest of your team's trees within reach (an executor's
            -- firetouchinterest), so one click counts twice if the game takes it
            local axe = forest.on and forest.double and map and player.Character and player.Character:FindFirstChild("Axe")
            if axe ~= swung.axe then
                if swung.link then swung.link:Disconnect() end
                swung.axe, swung.link = axe, nil
                if axe and axe:IsA("Tool") then
                    swung.link = axe.Activated:Connect(function()
                        task.delay(0.15, function()
                            local handle = axe:FindFirstChild("Handle")
                            local team = player:FindFirstChild("team")
                            local wantedName = team and team:IsA("ValueBase") and ((team.Value == "blue" and "btree") or "rtree")
                            if not handle or type(firetouchinterest) ~= "function" then return end
                            local best, bestDistance = nil, 10
                            for _, tree in ipairs(map:GetChildren()) do
                                local trunk = (tree.Name == (wantedName or tree.Name)) and (tree.Name == "rtree" or tree.Name == "btree")
                                    and tree:FindFirstChild("trunk")
                                local distance = trunk and (trunk.Position - handle.Position).Magnitude
                                if distance and distance < bestDistance then best, bestDistance = trunk, distance end
                            end
                            if best and pcall(firetouchinterest, handle, best, 0) then
                                pcall(firetouchinterest, handle, best, 1)
                                swung.extra += 1
                            end
                        end)
                    end)
                end
            end
            setStatus(forest, not forest.on and "Off" or (not map and "Waiting for map")
                or (red .. " red · " .. blue .. " blue trees" .. (forest.double and (" · " .. swung.extra .. " extra hits") or "")))
        end
    end

    do
        -- Bomberblox: the map is a grid of tiles ("x,y"), each with a Bomb model; a bomb is down while its Bomb part is
        -- seen. Its blast reaches its range ("range") of tiles each way, stopped by the edge or by a brick (which it breaks).
        -- Those tiles get a flat square in the danger colour.
        local bomber = feature("bomber")
        local steps = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
        local function bombOf(tile)
            local model = tile:FindFirstChild("Bomb")
            local part = model and model:FindFirstChild("Bomb")
            return model, part and part:IsA("BasePart") and part or nil
        end
        function sync.bomber()
            local map = workspace:FindFirstChild("Bomberblox")
            local tiles = map and map:FindFirstChild("Tiles")
            local danger, bombs, grid = {}, 0, {}
            if bomber.on and tiles then
                for _, tile in ipairs(tiles:GetChildren()) do
                    if tile.Name:match("^%d+,%d+$") then grid[tile.Name] = tile end
                end
                for name, tile in pairs(grid) do
                    local model, part = bombOf(tile)
                    if part and part.Transparency < 0.5 then
                        bombs += 1
                        danger[tile] = true
                        local range = model:FindFirstChild("range")
                        range = range and tonumber(range.Value) or 1
                        local x, y = name:match("^(%d+),(%d+)$")
                        for _, step in ipairs(steps) do
                            for i = 1, range do
                                local reached = grid[(tonumber(x) + step[1] * i) .. "," .. (tonumber(y) + step[2] * i)]
                                if not reached then break end
                                danger[reached] = true
                                if reached:FindFirstChild("Brick") then break end
                            end
                        end
                    end
                end
            end
            -- a tile's size: the gap between two neighbouring bombs
            local a = grid["1,1"] and select(2, bombOf(grid["1,1"]))
            local b = grid["1,2"] and select(2, bombOf(grid["1,2"]))
            local cell = (a and b) and (a.Position - b.Position).Magnitude or 4
            local wanted, count = {}, 0
            for tile in pairs(danger) do
                local _, part = bombOf(tile)
                if part then
                    wanted[tile] = true
                    count += 1
                    local mark = bomber.marks[tile]
                    if not mark then
                        mark = create("BoxHandleAdornment", overlay, { AlwaysOnTop = true, ZIndex = 1, Transparency = 0.5 })
                        bomber.marks[tile] = mark
                    end
                    mark.Adornee = part
                    mark.Color3 = markers.danger
                    mark.Size = Vector3.new(cell * 0.9, 0.3, cell * 0.9)
                    mark.CFrame = CFrame.new(0, -part.Size.Y / 2, 0)
                end
            end
            clearMarks(bomber, wanted)
            setStatus(bomber, not bomber.on and "Off" or (not tiles and "Waiting for map")
                or (bombs == 0 and "No bombs down") or (counted(bombs, "bomb", "bombs") .. " · " .. counted(count, "tile", "tiles") .. " in danger"))
        end
    end

    do
        -- Blast Mining: while a rock is up in your spot (Spots.<spot>, the one character.SpotRef names, else the nearest)
        -- and no bomb is, the mouse goes onto the rock and clicks (the axe in hand mines it). One click breaks a rock; one
        -- still there gets another a moment later, five at most. While a bomb is up it waits for the next rock.
        local mine = feature("mine")
        local clicker, lastClick, gap, mineState = nil, 0, 0.2, "Waiting for rock"
        local tries = setmetatable({}, { __mode = "k" }) -- rock -> clicks on it so far
        local function spotOf(map)
            local spots = map:FindFirstChild("Spots")
            if not spots then return nil end
            local ref = player.Character and player.Character:FindFirstChild("SpotRef")
            if ref and ref:IsA("ObjectValue") and ref.Value and ref.Value:IsDescendantOf(spots) then return ref.Value end
            if ref and ref:IsA("StringValue") and spots:FindFirstChild(ref.Value) then return spots[ref.Value] end
            local best, bestDistance = nil, math.huge
            for _, spot in ipairs(spots:GetChildren()) do
                local area = spot:FindFirstChild("Area")
                local distance = area and distanceTo(area) or math.huge
                if distance < bestDistance then best, bestDistance = spot, distance end
            end
            return best
        end
        -- a model's part by name while it can be seen
        local function shown(model, name)
            local part = model and model:FindFirstChild(name)
            return part and part:IsA("BasePart") and part.Transparency < 1 and part or nil
        end
        local function step()
            -- (a gap a little different each time: the game counts clicks at one steady interval as a macro)
            if os.clock() - lastClick < gap then return end
            local map = workspace:FindFirstChild("Blast Mining")
            local spot = map and spotOf(map)
            if not spot then mineState = "Spot not found" return end
            if shown(spot:FindFirstChild("Bomb"), "Handle") then mineState = "Bomb up, waiting" return end
            local model = spot:FindFirstChild("Rock")
            local rock = shown(model, "Rock")
            if not rock or (tries[model] or 0) >= 5 then mineState = "Waiting for rock" return end
            local camera = workspace.CurrentCamera
            local point, onScreen = camera:WorldToViewportPoint(rock.Position)
            if not onScreen then mineState = "Rock offscreen" return end
            lastClick, gap = os.clock(), 0.2 + math.random() * 0.15
            tries[model] = (tries[model] or 0) + 1
            local x, y = math.floor(point.X + 0.5), math.floor(point.Y + 0.5)
            mineState = (moveMouse(x, y) and clickMouse(x, y)) and "Mining" or "Mouse input unavailable"
        end
        table.insert(unloads, function() if clicker then clicker:Disconnect() end end)
        function sync.mine()
            local map = workspace:FindFirstChild("Blast Mining")
            if mine.on and map and not clicker then
                clicker = RunService.Heartbeat:Connect(step)
            elseif not (mine.on and map) and clicker then
                clicker:Disconnect()
                clicker, mineState = nil, "Waiting for rock"
            end
            setStatus(mine, not mine.on and "Off" or (not map and "Waiting for map") or mineState)
        end
    end

    do
        -- Kooky Karts: the traps on the track (track.walls.traps: bananas, gloves, fake item boxes) glow in the danger
        -- colour; the kinds switched on are disarmed on your side (no touch, no collide), given back when switched off
        local karts = feature("karts")
        karts.disarm = { banana = true, glove = true, fake = true }
        local disarmed = {} -- part -> { CanTouch, CanCollide } before
        local function kindOf(name)
            name = name:lower()
            return (name:match("^banana") and "banana") or (name:match("glove") and "glove")
                or (name:match("^fakeitembox") and "fake") or nil
        end
        local function rearm(keep)
            for part, was in pairs(disarmed) do
                if not keep[part] then
                    pcall(function() part.CanTouch, part.CanCollide = was[1], was[2] end)
                    disarmed[part] = nil
                end
            end
        end
        table.insert(unloads, function() rearm({}) end)
        function sync.karts()
            local map = workspace:FindFirstChild("Kooky Karts")
            local track = map and map:FindFirstChild("track")
            local walls = track and track:FindFirstChild("walls")
            local traps = walls and walls:FindFirstChild("traps")
            local wanted, keep, count, off = {}, {}, 0, 0
            if karts.on and traps then
                for _, trap in ipairs(traps:GetChildren()) do
                    local kind = kindOf(trap.Name)
                    if kind then
                        count += 1
                        wanted[trap] = true
                        highlight(karts, trap, markers.danger)
                        if karts.disarm[kind] then
                            off += 1
                            for _, part in ipairs(trap:IsA("BasePart") and { trap } or trap:GetDescendants()) do
                                if part:IsA("BasePart") then
                                    keep[part] = true
                                    if not disarmed[part] then disarmed[part] = { part.CanTouch, part.CanCollide } end
                                    part.CanTouch, part.CanCollide = false, false
                                end
                            end
                        end
                    end
                end
            end
            rearm(keep)
            clearMarks(karts, wanted)
            setStatus(karts, not karts.on and "Off" or (not map and "Waiting for map")
                or (counted(count, "trap", "traps") .. " · " .. off .. " disarmed"))
        end
    end

    -- Marks on a spot rather than on a part hang on the Terrain (its CFrame is the world's origin, so an Attachment's
    -- Position there is a world position); a game's value read by name, nil while it is missing
    local terrain = workspace.Terrain
    local function valueIn(parent, name)
        local object = parent and parent:FindFirstChild(name)
        if object and object:IsA("ValueBase") then return object.Value end
        return nil
    end

    do
        -- Tennis Turnover: your court is the one in map.gameplay naming you as p1 or p2 (its "player" value). A shot sets
        -- the court's targetpos (where the ball comes down) and timetotarget (its flight, in seconds); a shot coming your
        -- way (lastphit someone else) gets a ring on that spot and the seconds left over it, counted down every frame.
        local tennis = feature("tennis")
        local court, ring, anchor, label, ticker
        local shot = { at = 0, target = nil } -- when the court's target last changed, and to what
        local function courtOf(map)
            local gameplay = map:FindFirstChild("map")
            gameplay = gameplay and gameplay:FindFirstChild("gameplay")
            for _, each in ipairs(gameplay and gameplay:GetChildren() or {}) do
                for _, side in ipairs({ "p1", "p2" }) do
                    if valueIn(each:FindFirstChild(side), "player") == player.Name then return each end
                end
            end
            return nil
        end
        -- the ring and the seconds while a shot comes your way, every frame
        local function step()
            local target = court and valueIn(court, "targetpos")
            if typeof(target) ~= "Vector3" then
                ring.Visible, label.Enabled = false, false
                return
            end
            if target ~= shot.target then shot.target, shot.at = target, os.clock() end
            local left = (tonumber(valueIn(court, "timetotarget")) or 0) - (os.clock() - shot.at)
            local coming = target.Magnitude > 1 and valueIn(court, "lastphit") ~= player.Name and left > -0.3
            ring.Visible, label.Enabled = coming, coming
            if not coming then return end
            ring.CFrame = CFrame.new(target) * CFrame.Angles(math.rad(90), 0, 0)
            anchor.Position = target + Vector3.new(0, 3, 0)
            label.Text.Text = ("%.1f s"):format(math.max(left, 0))
        end
        local function stop()
            if not ticker then return end
            ticker:Disconnect()
            ring:Destroy()
            anchor:Destroy()
            label:Destroy()
            ticker, ring, anchor, label = nil, nil, nil, nil
        end
        table.insert(unloads, stop)
        function sync.tennis()
            local map = workspace:FindFirstChild("Tennis Turnover")
            court = tennis.on and map and courtOf(map) or nil
            if court and not ticker then
                ring = create("CylinderHandleAdornment", overlay, {
                    Adornee = terrain, AlwaysOnTop = true, ZIndex = 1, Radius = 3, InnerRadius = 2.2, Height = 0.3,
                    Transparency = 0.25, Visible = false,
                })
                anchor = create("Attachment", terrain, { Name = "QustahTennis" })
                label = create("BillboardGui", overlay, {
                    Adornee = anchor, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(80, 22), Enabled = false,
                })
                create("TextLabel", label, {
                    Name = "Text", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextSize = 16, Text = "",
                    FontFace = Font.new(fontFamily, Enum.FontWeight.Bold), TextColor3 = colors.text, TextStrokeTransparency = 0.4,
                })
                ticker = RunService.RenderStepped:Connect(step)
            elseif not court then
                stop()
            end
            if ring then ring.Color3 = markers.danger end
            setStatus(tennis, not tennis.on and "Off" or (not map and "Waiting for map") or (not court and "Waiting for ur court")
                or (ring.Visible and "Ball coming ur way") or ("Ur court: " .. court.Name))
        end
    end

    do
        -- Treacherous Tiles: a tile (Tiles.<n>) about to sink has its circlepart turned orange (170, 85, 0) some two
        -- seconds before; those tiles glow in the danger colour
        local treach = feature("treach")
        local function sinking(tile)
            local circle = tile:FindFirstChild("circlepart")
            if not (circle and circle:IsA("BasePart")) then return false end
            local color = circle.Color
            return color.R > 0.5 and color.G < 0.45 and color.B < 0.2
        end
        function sync.treach()
            local map = workspace:FindFirstChild("Treacherous Tiles")
            local tiles = map and map:FindFirstChild("Tiles")
            local wanted, count = {}, 0
            if treach.on and tiles then
                for _, tile in ipairs(tiles:GetChildren()) do
                    if sinking(tile) then
                        wanted[tile] = true
                        count += 1
                        highlight(treach, tile, markers.danger)
                    end
                end
            end
            clearMarks(treach, wanted)
            setStatus(treach, not treach.on and "Off" or (not tiles and "Waiting for tiles")
                or (count == 0 and "No tiles sinking") or (counted(count, "tile", "tiles") .. " about to sink"))
        end
    end

    do
        -- High Pressure: while hole N steams the game puts a wshks.shNk model in (the steam that kills); that model and the
        -- hole (shN) glow in the danger colour. The control panel's buttons go red the moment someone presses one, the
        -- steam follows some two seconds later: "Steam coming" until it does.
        local pressure = feature("pressure")
        local pressedAt, wasRed = 0, false
        function sync.pressure()
            local map = workspace:FindFirstChild("High Pressure")
            local steam = map and map:FindFirstChild("wshks")
            local wanted, holes = {}, {}
            if pressure.on and steam then
                for _, zone in ipairs(steam:GetChildren()) do
                    wanted[zone] = true
                    highlight(pressure, zone, markers.danger)
                    local n = zone.Name:match("^sh(%d+)k$")
                    local hole = n and map:FindFirstChild("sh" .. n)
                    if hole then
                        wanted[hole] = true
                        highlight(pressure, hole, markers.danger)
                        table.insert(holes, n)
                    end
                end
            end
            clearMarks(pressure, wanted)
            local panels = map and map:FindFirstChild("cpanels")
            local button = panels and panels:FindFirstChild("button1")
            local red = button ~= nil and button:IsA("BasePart") and button.Color.R > 0.6 and button.Color.G < 0.3
            if red and not wasRed then pressedAt = os.clock() end
            wasRed = red
            table.sort(holes)
            setStatus(pressure, not pressure.on and "Off" or (not steam and "Waiting for map")
                or (#holes > 0 and ("Steam: hole " .. table.concat(holes, ", ")))
                or ((red and os.clock() - pressedAt < 3) and "Steam coming!") or "No steam")
        end
    end

    do
        -- Hard-Pressed: map.presses.pressN carry "kills", true while the press comes down and crushes: those glow in the
        -- danger colour
        local pressed = feature("pressed")
        function sync.pressed()
            local map = workspace:FindFirstChild("Hard-Pressed")
            local inner = map and map:FindFirstChild("map")
            local presses = inner and inner:FindFirstChild("presses")
            local wanted, down = {}, 0
            if pressed.on and presses then
                for _, press in ipairs(presses:GetChildren()) do
                    local kills = valueIn(press, "kills")
                    if kills == true then
                        wanted[press] = true
                        highlight(pressed, press, markers.danger)
                        down += 1
                    end
                end
            end
            clearMarks(pressed, wanted)
            setStatus(pressed, not pressed.on and "Off" or (not presses and "Waiting for presses")
                or (down == 0 and "No press coming down") or (counted(down, "press", "presses") .. " coming down"))
        end
    end

    do
        -- Crystal Clear: the crystals ("gem" parts; the game moves them about its gem folders) that are up (their isup
        -- value) and seen glow in the items colour, with a line and the distance to the nearest
        local crystal = feature("crystal")
        local gems = collector(function(object) return object.Name == "gem" and object:IsA("BasePart") end)
        function sync.crystal()
            local map = workspace:FindFirstChild("Crystal Clear")
            local wanted, parts = {}, {}
            for gem in pairs(gems(crystal.on and map or nil)) do
                if gem.Transparency < 0.5 and valueIn(gem, "isup") ~= false then
                    wanted[gem] = true
                    table.insert(parts, gem)
                    highlight(crystal, gem, markers.items)
                end
            end
            clearMarks(crystal, wanted)
            local nearest = nearestOf(parts)
            line(beams.crystal, nearest, markers.items)
            tags(crystal, nearest and { { nearest, "Crystal · " .. studs(nearest), markers.items } } or {})
            setStatus(crystal, not crystal.on and "Off" or (not map and "Waiting for map")
                or (#parts == 0 and "Waiting for crystals") or (counted(#parts, "crystal", "crystals") .. " · next " .. studs(nearest)))
        end
    end

    do
        -- Desert Dehydration: the colas on the ground glow in the items colour, a line to the nearest: the BloxyCola tools
        -- in map.bloxycolas (beside the map's own mkeep part) and any one dropped (a BloxyCola tool left in the workspace).
        -- Nothing while you hold one.
        local cola = feature("cola")
        function sync.cola()
            local map = workspace:FindFirstChild("Desert Dehydration")
            local folder = map and map:FindFirstChild("bloxycolas")
            local backpack = player:FindFirstChildOfClass("Backpack")
            local holding = (backpack and backpack:FindFirstChild("BloxyCola"))
                or (player.Character and player.Character:FindFirstChild("BloxyCola"))
            local wanted, parts = {}, {}
            if cola.on and folder and not holding then
                for _, where in ipairs({ folder, workspace }) do
                    for _, object in ipairs(where:GetChildren()) do
                        local part = object.Name == "BloxyCola" and object:IsA("Tool") and partOf(object)
                        if part then
                            wanted[part] = true
                            table.insert(parts, part)
                            highlight(cola, part, markers.items)
                        end
                    end
                end
            end
            clearMarks(cola, wanted)
            local nearest = nearestOf(parts)
            line(beams.cola, nearest, markers.items)
            tags(cola, nearest and { { nearest, "Cola · " .. studs(nearest), markers.items } } or {})
            setStatus(cola, not cola.on and "Off" or (not map and "Waiting for map") or (holding and "Got a cola")
                or (not folder and "Waiting for colas") or (#parts == 0 and "No colas on da ground")
                or (counted(#parts, "cola", "colas") .. " · next " .. studs(nearest)))
        end
    end

    do
        -- Bullet Evasion: a line in the danger colour from every bullet (map.bullets) along where it is going: the way it
        -- moved since the last frame, or before it flies, straight out from the middle of its ring (bulletrings.*.middle).
        -- Drawn every frame while the map is up.
        local bullets = feature("bullets")
        local pathLength = 60
        local trails = {} -- bullet -> { from, to, beam, last, way }
        local middles, drawer = {}, nil
        local function dropTrail(bullet)
            local trail = trails[bullet]
            for _, key in ipairs({ "beam", "from", "to" }) do pcall(function() trail[key]:Destroy() end) end
            trails[bullet] = nil
        end
        local function outward(position)
            local best, bestDistance = nil, math.huge
            for _, middle in ipairs(middles) do
                local distance = (middle.Position - position).Magnitude
                if distance < bestDistance then best, bestDistance = middle, distance end
            end
            local out = best and (position - best.Position) * Vector3.new(1, 0, 1)
            return out and out.Magnitude > 0.1 and out.Unit or nil
        end
        local function draw()
            local map = workspace:FindFirstChild("Bullet Evasion")
            local folder = map and map:FindFirstChild("bullets")
            local seen = {}
            for _, bullet in ipairs(folder and folder:GetChildren() or {}) do
                local part = partOf(bullet)
                if part and part.Transparency < 0.9 then
                    seen[bullet] = true
                    local trail = trails[bullet]
                    if not trail or trail.from.Parent ~= part then
                        if trail then dropTrail(bullet) end
                        local from = create("Attachment", part, { Name = "QustahPathFrom" })
                        local to = create("Attachment", terrain, { Name = "QustahPathTo" })
                        trail = { from = from, to = to }
                        trail.beam = create("Beam", terrain, {
                            Name = "QustahPath", Attachment0 = from, Attachment1 = to, FaceCamera = true, LightEmission = 1,
                            Transparency = NumberSequence.new(0.15, 0.85),
                        })
                        trails[bullet] = trail
                    end
                    local position = part.Position
                    local moved = trail.last and position - trail.last
                    trail.last = position
                    if moved and moved.Magnitude > 0.01 then trail.way = moved.Unit end
                    local way = trail.way or outward(position) or part.CFrame.LookVector
                    trail.to.Position = position + way * pathLength
                    trail.beam.Color = ColorSequence.new(markers.danger)
                    trail.beam.Width0, trail.beam.Width1 = markers.width, markers.width
                end
            end
            for bullet in pairs(trails) do
                if not seen[bullet] then dropTrail(bullet) end
            end
        end
        local function stop()
            if drawer then drawer:Disconnect() end
            drawer = nil
            for bullet in pairs(trails) do dropTrail(bullet) end
        end
        table.insert(unloads, stop)
        function sync.bullets()
            local map = workspace:FindFirstChild("Bullet Evasion")
            if bullets.on and map then
                table.clear(middles)
                for _, object in ipairs((map:FindFirstChild("bulletrings") or map):GetDescendants()) do
                    if object.Name == "middle" and object:IsA("BasePart") then table.insert(middles, object) end
                end
                if not drawer then drawer = RunService.RenderStepped:Connect(draw) end
            else
                stop()
            end
            local count = 0
            for _ in pairs(trails) do count += 1 end
            setStatus(bullets, not bullets.on and "Off" or (not map and "Waiting for map")
                or (count == 0 and "No bullets yet") or (counted(count, "bullet", "bullets") .. " tracked"))
        end
    end

    do
        -- Blow Dryer Battle: a dryer's push reaches you as a mover put in your character (BodyVelocity and the like) or as
        -- speed. Every frame the movers go and your sideways speed past a walk is cut to the share you keep (the
        -- "Knockback kept" slider); jumping and falling are left alone.
        local dryer = feature("dryer")
        dryer.keep = 0.2
        local movers = {
            BodyVelocity = true, BodyForce = true, BodyThrust = true, BodyPosition = true,
            LinearVelocity = true, VectorForce = true, AlignPosition = true,
        }
        local guard, blocked, lastCut = nil, 0, 0
        local function step()
            local character = player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            if not root or not humanoid or dryer.keep >= 1 then return end
            local cut = false
            for _, object in ipairs(character:GetDescendants()) do
                if movers[object.ClassName] and object.Name:sub(1, 6) ~= "Qustah" then
                    object:Destroy()
                    cut = true
                end
            end
            local velocity = root.AssemblyLinearVelocity
            local flat = Vector3.new(velocity.X, 0, velocity.Z)
            local limit = humanoid.WalkSpeed * 1.25 + 2
            if flat.Magnitude > limit then
                local walk = flat.Unit * limit
                local kept = walk + (flat - walk) * dryer.keep
                root.AssemblyLinearVelocity = Vector3.new(kept.X, velocity.Y, kept.Z)
                cut = true
            end
            -- (one push is many frames: counted once per half second)
            if cut and os.clock() - lastCut > 0.5 then blocked += 1 end
            if cut then lastCut = os.clock() end
        end
        table.insert(unloads, function() if guard then guard:Disconnect() end end)
        function sync.dryer()
            local map = workspace:FindFirstChild("Blow Dryer Battle")
            if dryer.on and map and not guard then
                guard, blocked = RunService.Heartbeat:Connect(step), 0
            elseif not (dryer.on and map) and guard then
                guard:Disconnect()
                guard = nil
            end
            setStatus(dryer, not dryer.on and "Off" or (not map and "Waiting for map") or (dryer.keep >= 1 and "Kept at 100%, nothing cut")
                or (blocked == 0 and "No pushes yet") or (counted(blocked, "push", "pushes") .. " cut"))
        end
    end

    -- an executor's way to run a GUI button's own handlers (the game's LocalScript listens to them): false without one
    local function pressButton(button)
        if type(getconnections) ~= "function" then return false end
        local fired = false
        for _, signal in ipairs({ "MouseButton1Down", "MouseButton1Click", "Activated" }) do
            local ok, connections = pcall(getconnections, button[signal])
            for _, connection in ipairs(ok and connections or {}) do
                if pcall(function() connection:Fire() end) then fired = true end
            end
        end
        return fired
    end

    do
        -- Rampant Rhythms: the game scores you on your own machine and sends it in (the map's SubmitResult remote) when
        -- the song ends. While you are in the round, the score from the slider (a few points off at random, so no two
        -- rounds match, never past the best score ever, 1395) is sent every half second, past the game's own; it stops
        -- when you leave the round.
        local rhythm = feature("rhythm")
        rhythm.score = 950
        local bestScore = 1395 -- the game's best score ever: never more than that
        local sender, sent, picked = nil, 0, nil
        local function stop()
            if sender then sender:Disconnect() end
            sender, picked = nil, nil
        end
        table.insert(unloads, stop)
        local last = 0
        local function step()
            local map = workspace:FindFirstChild("Rampant Rhythms")
            local remote = map and map:FindFirstChild("SubmitResult")
            local inround = player:FindFirstChild("inround")
            if not (remote and inround and inround.Value) or os.clock() - last < 0.5 then return end
            last = os.clock()
            picked = picked or math.min(rhythm.score + math.random(-25, 25), bestScore)
            if pcall(function() remote:FireServer(picked) end) then sent += 1 end
        end
        function sync.rhythm()
            local map = workspace:FindFirstChild("Rampant Rhythms")
            if rhythm.on and map and not sender then
                sent = 0
                sender = RunService.Heartbeat:Connect(step)
            elseif not (rhythm.on and map) then
                stop()
            end
            local remote = map and map:FindFirstChild("SubmitResult")
            setStatus(rhythm, not rhythm.on and "Off" or (not map and "Waiting for map") or (not remote and "Remote not found")
                or (sent == 0 and "Waiting for da round") or ("Sending " .. picked .. " · " .. counted(sent, "time", "times")))
        end
    end

    do
        -- Pivot Paintings: your area (Areas.N, the one nearest you) has tiles (D2.Tiles.M) turned by clicking them (a
        -- ClickDetector); each counts its turns in "rotations" and sits right at a multiple of four. Every tile not yet
        -- right is clicked, one click at a time a moment apart, waiting for the turn to land before clicking it again.
        local pivot = feature("pivot")
        local ticker, area, nextAt, left, waiting = nil, nil, 0, 0, nil
        local function areaOf(map)
            local best, bestDistance = nil, math.huge
            for _, each in ipairs(map.Areas:GetChildren()) do
                local distance = distanceTo(partOf(each))
                if distance < bestDistance then best, bestDistance = each, distance end
            end
            return best
        end
        local function click(tile)
            local detector = tile:FindFirstChildOfClass("ClickDetector")
            if detector and type(fireclickdetector) == "function" and pcall(fireclickdetector, detector) then return true end
            local part = partOf(tile)
            local camera = workspace.CurrentCamera
            local point, onScreen = camera:WorldToViewportPoint(part and part.Position or Vector3.new())
            local x, y = math.floor(point.X + 0.5), math.floor(point.Y + 0.5)
            return part ~= nil and onScreen and moveMouse(x, y) and clickMouse(x, y)
        end
        local function step()
            local tiles = area and area:FindFirstChild("D2") and area.D2:FindFirstChild("Tiles")
            if not tiles then return end
            local wrong = {}
            for _, tile in ipairs(tiles:GetChildren()) do
                local turns = tonumber(valueIn(tile, "rotations"))
                if turns and turns % 4 ~= 0 then table.insert(wrong, tile) end
            end
            left = #wrong
            -- (the last clicked tile: clicked again only once its count moved, or after a second without)
            if waiting and waiting.tile.Parent and valueIn(waiting.tile, "rotations") == waiting.turns
                and os.clock() - waiting.at < 1 then return end
            waiting = nil
            if #wrong == 0 or os.clock() < nextAt then return end
            local tile = wrong[1]
            nextAt = os.clock() + 0.15 + math.random() * 0.15
            if click(tile) then
                waiting = { tile = tile, turns = valueIn(tile, "rotations"), at = os.clock() }
            end
        end
        local function stop()
            if ticker then ticker:Disconnect() end
            ticker, area, waiting = nil, nil, nil
        end
        table.insert(unloads, stop)
        function sync.pivot()
            local map = workspace:FindFirstChild("Pivot Paintings")
            if pivot.on and map and map:FindFirstChild("Areas") then
                area = areaOf(map)
                if not ticker then ticker = RunService.Heartbeat:Connect(step) end
            else
                stop()
            end
            setStatus(pivot, not pivot.on and "Off" or (not map and "Waiting for map") or (not area and "Area not found")
                or (left == 0 and ("Solved · area " .. area.Name)) or (counted(left, "tile", "tiles") .. " to turn · area " .. area.Name))
        end
    end

    do
        -- Eagle Observation: the animals fly by one at a time (a "Clone" model put in the map); an eagle has wings
        -- (RightWing), a wolf none. Each eagle is counted the moment it comes, next to the count on your own counter
        -- (Counter.SGUI.Count), and Space is pressed once for it, the way the game counts. A new round's map starts again
        -- from zero; switched on mid round, the eagles before are missed (the status says so).
        local eagle = feature("eagle")
        local watched, added, eagles, late = nil, nil, 0, false
        local function pressSpace()
            local sent = pcall(function()
                local input = game:GetService("VirtualInputManager")
                input:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
                task.delay(0.05, function()
                    pcall(function() input:SendKeyEvent(false, Enum.KeyCode.Space, false, game) end)
                end)
            end)
            if sent then return true end
            if type(keypress) == "function" and pcall(keypress, 0x20) then
                task.delay(0.05, function() if type(keyrelease) == "function" then pcall(keyrelease, 0x20) end end)
                return true
            end
            return false
        end
        local function stop()
            if added then added:Disconnect() end
            added, watched = nil, nil
        end
        table.insert(unloads, stop)
        function sync.eagle()
            local map = workspace:FindFirstChild("Eagle Observation")
            if eagle.on and map and watched ~= map then
                stop()
                watched, eagles = map, 0
                local running = map:FindFirstChild("running")
                late = running ~= nil and running.Value == true
                added = map.ChildAdded:Connect(function(child)
                    if child.Name ~= "Clone" then return end
                    task.spawn(function()
                        task.wait() -- (its parts come with it, a frame later)
                        if not child:FindFirstChild("RightWing", true) then return end
                        eagles += 1
                        pressSpace()
                        sync.eagle()
                    end)
                end)
            elseif not (eagle.on and map) then
                stop()
            end
            local counter = map and map:FindFirstChild("Counter")
            local shown = counter and counter:FindFirstChild("Count", true)
            local yours = shown and shown:IsA("TextLabel") and (" · ur count " .. shown.Text) or ""
            setStatus(eagle, not eagle.on and "Off" or (not map and "Waiting for map")
                or ("Eagles: " .. eagles .. yours .. (late and " (switched on late)" or "")))
        end
    end

    -- Team ESP for the team fights: the map lists both teams (teamred / teamblue, a BoolValue per player, true while
    -- still in); your side is the one with your name. Enemies still in glow in the danger colour, teammates blue; in
    -- Freeze Affray a frozen teammate (false) glows orange with "Frozen" over them, to thaw.
    local function teamEsp(key, mapName, frozen)
        local item = feature(key)
        sync[key] = function()
            local map = workspace:FindFirstChild(mapName)
            local red, blue = map and map:FindFirstChild("teamred"), map and map:FindFirstChild("teamblue")
            local mine = (red and red:FindFirstChild(player.Name) and red) or (blue and blue:FindFirstChild(player.Name) and blue)
            local wanted, entries, enemies, mates, iced = {}, {}, 0, 0, 0
            for _, side in ipairs(item.on and { red, blue } or {}) do
                for _, entry in ipairs(side:GetChildren()) do
                    local other = entry.Name ~= player.Name and Players:FindFirstChild(entry.Name)
                    local character = other and other.Character
                    local ours = side == mine
                    if character and entry:IsA("BoolValue") and (entry.Value or (ours and frozen)) then
                        local color = (not entry.Value and colors.orange) or (ours and colors.blue) or markers.danger
                        wanted[character] = true
                        highlight(item, character, color)
                        if not entry.Value then
                            iced += 1
                            local head = character:FindFirstChild("Head")
                            if head then table.insert(entries, { head, "Frozen · " .. studs(head), colors.orange }) end
                        elseif ours then
                            mates += 1
                        else
                            enemies += 1
                        end
                    end
                end
            end
            clearMarks(item, wanted)
            tags(item, entries)
            setStatus(item, not item.on and "Off" or (not map and "Waiting for map") or (not mine and "Waiting for teams")
                or (counted(enemies, "enemy", "enemies") .. " · " .. counted(mates, "teammate", "teammates")
                    .. (iced > 0 and (" · " .. iced .. " frozen") or "")))
        end
    end
    do
        -- Juggernaut: the player named on the Juggernaut's health bar glows in the danger colour, their health and
        -- distance over them; when it is you, the status says so
        local jugg = feature("jugg")
        function sync.jugg()
            local map = workspace:FindFirstChild("Juggernaut")
            local target, health = juggernaut()
            local character = jugg.on and map and target and target ~= player and target.Character
            local wanted, entries = {}, {}
            if character then
                wanted[character] = true
                highlight(jugg, character, markers.danger)
                local head = character:FindFirstChild("Head")
                if head then
                    table.insert(entries, { head, "Juggernaut · " .. (health and (health .. " HP · ") or "") .. studs(head), markers.danger })
                end
            end
            clearMarks(jugg, wanted)
            tags(jugg, entries)
            setStatus(jugg, not jugg.on and "Off" or (not map and "Waiting for map") or (not target and "No Juggernaut yet")
                or (target == player and "Ur da Juggernaut") or (target.DisplayName .. (health and (" · " .. health .. " HP") or "")))
        end
    end
    teamEsp("castle", "Castle Clash")
    teamEsp("flintlock", "Flintlock Fight")
    teamEsp("freeze", "Freeze Affray", true)

    do
        -- Lane Jumping: the cars (carspawns.carN, made and taken all round long) kill on touch. On your side every car is
        -- made untouchable and see-through to walk on (CanTouch / CanCollide off) the moment it comes, so you walk through
        -- them; a line to the goal (Goal.Goal). The cars keep their own values back when the switch goes off.
        local lanes = feature("lanes")
        local added, shielded = nil, setmetatable({}, { __mode = "k" }) -- car -> its CanTouch / CanCollide
        local function shield(car)
            if not (car:IsA("BasePart") and car.Name:match("^car%d+$")) or shielded[car] then return end
            shielded[car] = { CanTouch = car.CanTouch, CanCollide = car.CanCollide }
            car.CanTouch, car.CanCollide = false, false
        end
        local function unshield()
            for car, old in pairs(shielded) do
                pcall(function() car.CanTouch, car.CanCollide = old.CanTouch, old.CanCollide end)
                shielded[car] = nil
            end
        end
        local function stop()
            if added then added:Disconnect() end
            added = nil
            unshield()
        end
        table.insert(unloads, stop)
        function sync.lanes()
            local map = workspace:FindFirstChild("Lane Jumping")
            local cars = map and map:FindFirstChild("carspawns")
            if lanes.on and cars then
                for _, car in ipairs(cars:GetChildren()) do shield(car) end
                if not added then added = cars.ChildAdded:Connect(shield) end
            else
                stop()
            end
            local goal = lanes.on and map and map:FindFirstChild("Goal")
            goal = goal and (goal:FindFirstChild("Goal") or partOf(goal))
            line(beams.lanes, goal, markers.items)
            local count = 0
            for _ in pairs(shielded) do count += 1 end
            setStatus(lanes, not lanes.on and "Off" or (not cars and "Waiting for map")
                or (counted(count, "car", "cars") .. " passable" .. (goal and (" · goal " .. studs(goal)) or "")))
        end
    end

    do
        -- Train Trouble: a post (leftpost / rightpost, put in the map the moment it comes, some 1.5 s before it reaches
        -- you, still deep in the fog) glows in the danger colour with its side and distance over it, the status says which
        -- way to go; marked the moment it is added, not at the next pass. No fog: the fog lifted on your screen while the
        -- map is up (put back after).
        local train = feature("train")
        train.clear = false
        local added, fogBack = nil, nil
        local Lighting = game:GetService("Lighting")
        local function clearFog(on)
            if on then
                fogBack = fogBack or { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart, haze = {} }
                Lighting.FogEnd, Lighting.FogStart = 100000, 100000
                for _, haze in ipairs(Lighting:GetChildren()) do
                    if haze:IsA("Atmosphere") then
                        if fogBack.haze[haze] == nil then fogBack.haze[haze] = haze.Density end
                        haze.Density = 0
                    end
                end
            elseif fogBack then
                Lighting.FogEnd, Lighting.FogStart = fogBack.FogEnd, fogBack.FogStart
                for haze, density in pairs(fogBack.haze) do pcall(function() haze.Density = density end) end
                fogBack = nil
            end
        end
        local function stop()
            if added then added:Disconnect() end
            added = nil
            clearFog(false)
        end
        table.insert(unloads, stop)
        function sync.train()
            local map = workspace:FindFirstChild("Train Trouble")
            if train.on and map and not added then
                added = map.ChildAdded:Connect(function(child)
                    if child.Name == "leftpost" or child.Name == "rightpost" then task.defer(sync.train) end
                end)
            elseif not (train.on and map) and added then
                stop()
            end
            clearFog(train.on and map ~= nil and train.clear)
            local wanted, entries, nearest, nearestDistance = {}, {}, nil, math.huge
            for _, post in ipairs(train.on and map and map:GetChildren() or {}) do
                local side = (post.Name == "leftpost" and "Left") or (post.Name == "rightpost" and "Right")
                local part = side and partOf(post)
                if part then
                    wanted[post] = true
                    highlight(train, post, markers.danger)
                    table.insert(entries, { part, side .. " post · " .. studs(part), markers.danger })
                    local distance = distanceTo(part)
                    if distance < nearestDistance then nearest, nearestDistance = side, distance end
                end
            end
            clearMarks(train, wanted)
            tags(train, entries)
            setStatus(train, not train.on and "Off" or (not map and "Waiting for map") or (not nearest and "No posts")
                or (nearest == "Left" and "Post on da left, go right!") or "Post on da right, go left!")
        end
    end

    do
        -- Undead Aboard: the zombies (Hostile models in the map) glow in the danger colour (the 20 nearest: Roblox shows
        -- no more than 31 glows at once) and get a bigger root on your side, so your hits land from further off: Size studs
        -- a side, see-through, walked through. A zombie that dies (no health, or its body falls apart: the root joint gone)
        -- gets its root back and stops glowing; so do all of them when the switch goes off.
        local undead = feature("undead")
        undead.size = 10
        local grown = {} -- root -> the values it had
        local function giveBack(root)
            local old = grown[root]
            grown[root] = nil
            pcall(function()
                root.Size, root.Transparency, root.CanCollide, root.Color = old.Size, old.Transparency, old.CanCollide, old.Color
            end)
        end
        table.insert(unloads, function() for root in pairs(grown) do giveBack(root) end end)
        function sync.undead()
            local map = workspace:FindFirstChild("Undead Aboard")
            local wanted, count = {}, 0
            if undead.on and map then
                for _, zombie in ipairs(map:GetChildren()) do
                    local humanoid = zombie.Name == "Hostile" and zombie:FindFirstChildOfClass("Humanoid")
                    local root = humanoid and zombie:FindFirstChild("HumanoidRootPart")
                    local torso = zombie:FindFirstChild("LowerTorso")
                    local standing = torso == nil or torso:FindFirstChild("Root") ~= nil
                    if root and humanoid.Health > 0 and standing then
                        wanted[root] = true
                        count += 1
                        if not grown[root] then
                            grown[root] = { Size = root.Size, Transparency = root.Transparency, CanCollide = root.CanCollide, Color = root.Color }
                        end
                        local side = undead.size
                        root.Size = Vector3.new(side, side, side)
                        root.Transparency, root.CanCollide, root.Color = 0.8, false, markers.danger
                    end
                end
            end
            for root in pairs(grown) do
                if not wanted[root] then giveBack(root) end
            end
            local living = {}
            for root in pairs(wanted) do table.insert(living, { root.Parent, distanceTo(root) }) end
            table.sort(living, function(a, b) return a[2] < b[2] end)
            local glowing = {}
            for i = 1, math.min(#living, 20) do
                glowing[living[i][1]] = true
                highlight(undead, living[i][1], markers.danger)
            end
            clearMarks(undead, glowing)
            setStatus(undead, not undead.on and "Off" or (not map and "Waiting for map")
                or (count == 0 and "No zombies yet") or (counted(count, "zombie", "zombies") .. " · " .. undead.size .. " studs"))
        end
    end

    do
        -- Nudge and Budge: the block moves while you press the Left and Right buttons of the game's bar (PlayerGui.BarGui)
        -- in turn; while the round runs (the map's "running") they are pressed for you at the "Presses a second" rate,
        -- each gap a little off at random
        local nudge = feature("nudge")
        nudge.rate = 8
        local ticker, nextAt, side, presses, broken = nil, 0, "Left", 0, false
        local function step()
            local map = workspace:FindFirstChild("Nudge and Budge")
            local bar = player.PlayerGui:FindFirstChild("BarGui")
            local button = bar and bar:FindFirstChild(side, true)
            if not (map and valueIn(map, "running") and button) or os.clock() < nextAt then return end
            nextAt = os.clock() + (1 / nudge.rate) * (0.8 + math.random() * 0.4)
            if pressButton(button) then
                presses += 1
                side = side == "Left" and "Right" or "Left"
            else
                broken = true
            end
        end
        local function stop()
            if ticker then ticker:Disconnect() end
            ticker = nil
        end
        table.insert(unloads, stop)
        function sync.nudge()
            local map = workspace:FindFirstChild("Nudge and Budge")
            if nudge.on and map and not ticker then
                presses, broken = 0, false
                ticker = RunService.Heartbeat:Connect(step)
            elseif not (nudge.on and map) then
                stop()
            end
            setStatus(nudge, not nudge.on and "Off" or (not map and "Waiting for map")
                or (broken and "Executor can't press buttons") or (presses == 0 and "Waiting for da round")
                or (counted(presses, "press", "presses")))
        end
    end
end

----- Games -----
-- Everything about a game in one entry: its key (its state and its sync, sync[key], which runs while the map is up),
-- its map (also the card title) and the card's switch. The list order is the card order. A new game = its sync in the
-- block above + one entry here.

-- The team fights' own hitbox (their cards, read by the Hitbox expander further down): per map, on, the body part and
-- the size. While one is on and you are in its map, the expander takes it over: only the other team's players still in
-- (the map's teamred / teamblue lists) get a hitbox, on that part and at that size, whatever the Hitbox tab says (its look
-- stays), even with the tab's Enabled off; out of the map the tab's own settings are back.
local teamHitboxes = {} -- map name -> { on, part, size, juggernaut }
local function teamHitboxCard(mapName, juggernautRule)
    local config = { on = false, part = "Head", size = 5, juggernaut = juggernautRule }
    teamHitboxes[mapName] = config
    return function(card)
        local key = mapName:gsub("%W", "")
        card:Toggle({ Title = "Hitbox", Desc = juggernautRule and "Bigger Juggernaut (everyone else when it's u)"
            or "Bigger enemies, ur team left out", Flag = key .. "Hitbox",
            Callback = function(on) config.on = on end })
        card:Dropdown({ Title = "Part", Flag = key .. "HitboxPart", Items = { "Head", "Root", "Torso" }, Default = "Head",
            Callback = function(choice) config.part = choice end })
        card:Slider({ Title = "Size", Flag = key .. "HitboxSize", Min = 5, Max = 20, Default = 5, Suffix = " st",
            Callback = function(value) config.size = value end })
    end
end

local games = {
    { key = "blocks", map = "Block Hunt",
        switch = "Block X-ray", desc = "Da other team's blocks visible through walls" },
    { key = "mines", map = "Minefield March",
        switch = "Show mines", desc = "Mines made visible" },
    { key = "hide", map = "Hide Hunt",
        switch = "Show hiders", desc = "See hiders while ur a seeker" },
    { key = "timestamp", map = "Timestamp Trace",
        switch = "Timer display", desc = "Stand timer displayed on da screen" },
    { key = "cake", map = "Cake Delivery",
        switch = "Target door", desc = "Highlights door matching da cake ur holding" },
    { key = "balloon", map = "Balloon Platoon",
        switch = "Balloon pointer", desc = "Called balloons glow, aims at da one on ur screen",
        extra = function(card)
            local click = card:Toggle({ Title = "Click", Desc = "Also shoots, again if da arrow missed", Flag = "balloonClick",
                Callback = function(on) features.balloon.click = on end })
            features.balloon.click = click.Value == true
        end },
    { key = "ring", map = "Ring Diver",
        switch = "Gold rings", desc = "Gold rings made visible" },
    { key = "gear", map = "Gear Battle",
        switch = "Show gears", desc = "Gear names on da map, a line to da nearest one" },
    { key = "shark", map = "Sharkbait",
        switch = "Show shark", desc = "Shark highlighted + how far it is",
        extra = function(card)
            card:Slider({ Title = "Boat boost", Flag = "sharkBoost", Min = 0, Max = 50, Default = 15, Suffix = "%",
                Callback = function(value) features.shark.boost = value / 100 end })
        end },
    { key = "emerald", map = "Manic Mining",
        switch = "Show emeralds", desc = "Emerald boxed + a line to it" },
    { key = "dizzy", map = "Dizzying Decisions",
        switch = "Safe platform", desc = "Da right platform glows + a line" },
    { key = "path", map = "Only One Path",
        switch = "Safe path", desc = "Real tiles boxed, a line along da path" },
    { key = "haunted", map = "Haunted Hallways",
        switch = "Right doors", desc = "\"Door\" over da right doors" },
    { key = "outbreak", map = "Outbreak",
        switch = "Show zombies", desc = "Zombies glow wit distance, survivors white" },
    { key = "sword", map = "Solo Swordsman",
        switch = "Show players", desc = "Every player glows thru walls" },
    { key = "fishing", map = "Fishing Frenzy",
        switch = "Remove sharks", desc = "Sharks gone from da water" },
    { key = "sprint", map = "Expedition Sprint",
        switch = "Show boosts", desc = "Boosts ahead glow, a line to da nearest one" },
    { key = "forest", map = "Deforestation Dash",
        switch = "Tree hits", desc = "Hits left ova every tree, in its team colour",
        extra = function(card)
            card:Toggle({ Title = "Double hit", Desc = "Each swing hits ur tree twice (touch)", Flag = "forestDouble",
                Callback = function(on) features.forest.double = on end })
        end },
    { key = "bomber", map = "Bomberblox",
        switch = "Blast zones", desc = "Tiles a bomb will hit glow red" },
    { key = "mine", map = "Blast Mining",
        switch = "Auto mine", desc = "Clicks da rocks in ur spot, waits out da bombs" },
    { key = "karts", map = "Kooky Karts",
        switch = "Trap shield", desc = "Traps glow red, da ones picked below do nothing to u",
        extra = function(card)
            for _, kind in ipairs({ { "banana", "Bananas" }, { "glove", "Gloves" }, { "fake", "Fake item boxes" } }) do
                card:Toggle({ Title = kind[2], Flag = "karts_" .. kind[1], Default = true, Callback = function(on)
                    features.karts.disarm[kind[1]] = on
                    features.karts.dirty = true
                end })
            end
        end },
    { key = "tennis", map = "Tennis Turnover",
        switch = "Ball landing", desc = "A ring where da ball comes down + seconds left" },
    { key = "treach", map = "Treacherous Tiles",
        switch = "Sinking tiles", desc = "Tiles about to sink glow red" },
    { key = "pressure", map = "High Pressure",
        switch = "Steam holes", desc = "Steaming holes glow red, a heads-up when steam is coming" },
    { key = "pressed", map = "Hard-Pressed",
        switch = "Press warning", desc = "Presses coming down glow red" },
    { key = "crystal", map = "Crystal Clear",
        switch = "Show crystals", desc = "Crystals glow, a line to da nearest one" },
    { key = "cola", map = "Desert Dehydration",
        switch = "Show colas", desc = "Colas glow, a line to da nearest one" },
    { key = "bullets", map = "Bullet Evasion",
        switch = "Bullet paths", desc = "A red line where every bullet is going" },
    { key = "dryer", map = "Blow Dryer Battle",
        switch = "Anti knockback", desc = "Da dryers barely push u",
        extra = function(card)
            card:Slider({ Title = "Knockback kept", Flag = "dryerKeep", Min = 0, Max = 100, Default = 20, Suffix = "%",
                Callback = function(value) features.dryer.keep = value / 100 end })
        end },
    { key = "rhythm", map = "Rampant Rhythms",
        switch = "Auto score", desc = "Sends da score u pick, no keys needed (remote)",
        extra = function(card)
            card:Slider({ Title = "Score", Flag = "rhythmScore", Min = 500, Max = 1395, Default = 950,
                Callback = function(value) features.rhythm.score = value end })
        end },
    { key = "eagle", map = "Eagle Observation",
        switch = "Auto count", desc = "Counts da eagles 4 u (Space per eagle), wolves left out" },
    { key = "castle", map = "Castle Clash",
        switch = "Team ESP", desc = "Enemies red, ur team blue", extra = teamHitboxCard("Castle Clash") },
    { key = "flintlock", map = "Flintlock Fight",
        switch = "Team ESP", desc = "Enemies red, ur team blue", extra = teamHitboxCard("Flintlock Fight") },
    { key = "freeze", map = "Freeze Affray",
        switch = "Team ESP", desc = "Enemies red, ur team blue, frozen teammates orange", extra = teamHitboxCard("Freeze Affray") },
    { key = "jugg", map = "Juggernaut",
        switch = "Juggernaut ESP", desc = "Da Juggernaut glows, health + distance over them",
        extra = teamHitboxCard("Juggernaut", true) },
    { key = "lanes", map = "Lane Jumping",
        switch = "Car shield", desc = "Cars can't touch u, walk right through, a line to da goal" },
    { key = "train", map = "Train Trouble",
        switch = "Post warning", desc = "Posts glow da moment they come, which side to dodge to",
        extra = function(card)
            card:Toggle({ Title = "No fog", Desc = "Lifts da fog on ur screen", Flag = "trainFog",
                Callback = function(on)
                    features.train.clear = on
                    features.train.dirty = true
                end })
        end },
    { key = "undead", map = "Undead Aboard",
        switch = "Zombie hitbox", desc = "Zombies glow + bigger 4 ur hits",
        extra = function(card)
            card:Slider({ Title = "Size", Flag = "undeadSize", Min = 4, Max = 20, Default = 10, Suffix = " st",
                Callback = function(value) features.undead.size = value end })
        end },
    { key = "pivot", map = "Pivot Paintings",
        switch = "Auto solve", desc = "Turns ur tiles till da painting is right" },
    { key = "nudge", map = "Nudge and Budge",
        switch = "Auto push", desc = "Presses Left / Right 4 u",
        extra = function(card)
            card:Slider({ Title = "Presses a second", Flag = "nudgeRate", Min = 2, Max = 20, Default = 8,
                Callback = function(value) features.nudge.rate = value end })
        end },
}
for _, game in ipairs(games) do feature(game.key) end -- (a game without a state of its own yet gets one)

-- A switched-on game only scans while its map is in the workspace. One more pass runs after the map leaves or the
-- switch changes (dirty), so its marks are cleared; the rest of the time it costs a FindFirstChild.
-- set further down: the window (footer), the Minigames tab (sidebar dot) and the strip on top of its page
local Window, miniTab, master
-- Every live dot has the same three looks: green, orange, hidden / grey. Games: green while you are in a game's map,
-- orange while one of the maps is loaded, grey with none. Hitbox: green while someone is expanded, orange while it is
-- on with no one in range, grey when it is off or no one else is in the server. activity holds "live", "waiting" or nil for the games and the hitbox.
local activity = { games = nil, hitbox = nil }
-- the avatar dot on the sidebar profile card: green and pulsing if either is live, orange if either waits
local function updateDot()
    if not Window then return end
    local games, hitbox = activity.games, activity.hitbox
    local state = ((games == "live" or hitbox == "live") and "live") or ((games == "waiting" or hitbox == "waiting") and "waiting") or "idle"
    Window:SetProfileStatus(state)
end
-- a sidebar tab's dot from a state ("live" / "waiting" / nil) and what it means on hover, redrawn only when it changes
local startToasts = true -- Settings › Notifications: the "Started" toast when a game's helper starts
local function tabDot(tab, state, tip)
    if not tab or (tab._qState == state and tab._qTip == tip) then return end
    tab._qState, tab._qTip = state, tip
    tab:SetActive(state ~= nil, state == "waiting" and "warning" or "live", tip)
end

-- You are in a game when its map has you inside its bounds, or when the game says so (workspace.WorkspaceVals.mname is
-- this game and player.inround is on); either one is enough, so the helpers never wait on the other
local function playingIn(name)
    if not workspace:FindFirstChild(name) then return false end
    local vals = workspace:FindFirstChild("WorkspaceVals")
    local current, inround = vals and vals:FindFirstChild("mname"), player:FindFirstChild("inround")
    if current and current:IsA("ValueBase") and inround and inround:IsA("ValueBase")
        and current.Value == name and inround.Value == true then
        return true
    end
    return mapWithYou(name) ~= nil
end

local closed = false -- set on unload: a refresh still queued then does nothing
local function refresh()
    if closed then return end
    local anyLive, anyWaiting = false, false
    local here -- the game whose map you are in, switched on or not (shown in the footer)
    for _, game in ipairs(games) do
        local item = features[game.key]
        local inside = playingIn(game.map)
        if inside and not here then here = game.map end
        local up = item.on and inside
        if up then
            item.dirty = false
            item.ran = true -- (it may have drawn something, even if it fails below: cleaned up when you leave)
            local ok, err = pcall(sync[game.key])
            item.failed = not ok
            if not ok then setStatus(item, "Error: " .. tostring(err):sub(1, 60)) end
        else
            if item.ran or item.dirty then
                -- left the map (or switched): one pass as if switched off, which clears its marks and panels
                item.dirty, item.ran = false, false
                local on = item.on
                item.on = false
                pcall(sync[game.key])
                item.on = on
            end
            setStatus(item, not item.on and "Off"
                or (workspace:FindFirstChild(game.map) and "Waiting for teleport" or "Waiting for map"))
        end
        local live = up and not item.failed
        if not up then item.failed = false end
        -- the card dot follows the game itself, switched on or not: grey while its map is not here, orange once the
        -- map is loaded, green while you are in it (red when its helper fails)
        local role = (item.failed and "danger") or (inside and "success")
            or (workspace:FindFirstChild(game.map) and "warning") or nil
        if item.card and item.dotRole ~= role then
            item.dotRole = role
            item.card:SetDot(role)
            -- the strip's dot (lit while switched on) takes the same colour; the accent while the map is not here
            if master then master:SetColor(game.key, (role == "success" and "live") or role or "accent") end
        end
        if role == "warning" then anyWaiting = anyWaiting or game.map end
        if live and not item.live and Window and startToasts then
            pcall(function() Window:Notify({ Title = game.map, Content = "Started", Color = "success", Duration = 3 }) end)
        end
        item.live = live
        if role == "success" then anyLive = anyLive or game.map end
    end
    activity.games = (anyLive and "live") or (anyWaiting and "waiting") or nil
    tabDot(miniTab, activity.games, (anyLive and ("Playing " .. anyLive)) or (anyWaiting and (anyWaiting .. " map loaded")) or nil)
    if Window then Window:SetStatusNote(here) end
    updateDot()
end

----- Hitbox -----
-- Hitbox expander. Expanded parts keep their original values for the game's own scripts
-- (reads return the original; writes are kept and the expanded value stays) where the executor has hookmetamethod.

----- Hitbox settings -----
-- Mirrors the flags; the element callbacks write here and call update().

local settings = {
    enabled = false, size = 5, transparency = 0.75, color = Color3.fromRGB(255, 221, 175),
    parts = { Root = true }, mode = "Everyone", picked = {}, range = 500,
    ignoreTeam = false, ignoreDead = true, ignoreShield = true,
    method = "Resize", showBox = true, outline = true, onlyIn = {},
    visibleOnly = false, teamColor = false,
}

-- body part choices -> the part names in R6 and R15 characters
local partNames = {
    Head = { "Head" },
    Root = { "HumanoidRootPart" },
    Torso = { "Torso", "UpperTorso", "LowerTorso" },
    Arms = { "Left Arm", "Right Arm", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand" },
    Legs = { "Left Leg", "Right Leg", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" },
}

----- Hooks -----
-- The game's own scripts read the original Size / Transparency / CanCollide / Massless / Color of an expanded part, and
-- what they write to it is kept as the new original while the expanded value stays. Only parts in `real` are touched;
-- every other read and write goes straight through. Weak keys: a removed character's parts drop out on their own.

local real = setmetatable({}, { __mode = "k" })   -- part -> the values the game believes it has
local forced = setmetatable({}, { __mode = "k" }) -- part -> the values we keep on it
local hooks = { installed = false, supported = type(hookmetamethod) == "function" and type(checkcaller) == "function" }
local wrap = type(newcclosure) == "function" and newcclosure or function(fn) return fn end

local function installHooks()
    if hooks.installed or not hooks.supported then return hooks.installed end
    local oldIndex, oldNewIndex
    local ok = pcall(function()
        oldIndex = hookmetamethod(game, "__index", wrap(function(self, key)
            if not checkcaller() then
                local values = real[self]
                if values then
                    local value = values[key]
                    if value ~= nil then return value end -- (false is a value too)
                end
            end
            return oldIndex(self, key)
        end))
        oldNewIndex = hookmetamethod(game, "__newindex", wrap(function(self, key, value)
            if not checkcaller() then
                local values = real[self]
                if values and values[key] ~= nil then
                    values[key] = value
                    local keep = forced[self]
                    if keep and keep[key] ~= nil then return oldNewIndex(self, key, keep[key]) end
                end
            end
            return oldNewIndex(self, key, value)
        end))
        hooks.index, hooks.newindex = oldIndex, oldNewIndex
    end)
    if not ok and oldIndex then
        -- __index went in but __newindex failed: take __index back out, so nothing is left half on
        pcall(hookmetamethod, game, "__index", oldIndex)
    end
    hooks.installed = ok
    return ok
end

local function removeHooks()
    if not hooks.installed then return true end
    local indexBack = pcall(hookmetamethod, game, "__index", hooks.index)
    local newIndexBack = pcall(hookmetamethod, game, "__newindex", hooks.newindex)
    hooks.installed = not (indexBack and newIndexBack)
    return not hooks.installed
end

----- Expanding -----
-- Two methods. Resize makes the body part itself bigger (around its own centre). Proxy welds a part of our own, of the
-- hitbox size, at the middle of the body (the root), so the real part keeps its size and look, the game's scripts have
-- nothing of theirs to put back, and whatever parts are picked the hitbox is exactly Size, not stretched to the head and
-- the feet.
-- The player keeps their normal look: a resized part is hidden and a copy of it at its own size stands in its place.
-- What is drawn: one shape per player around all of their hit parts (several parts do not stack boxes on each other),
-- as a box or as a solid part, with an outline if wanted.

local owned = {} -- player -> { [part] = entry } with entry = { proxy, box, outline }
local fought = setmetatable({}, { __mode = "k" }) -- part -> how often the game undid our values (the root falls back to the torso)
local propertyNames = { "Size", "Transparency", "CanCollide", "Massless", "Color" }
local faces = setmetatable({}, { __mode = "k" }) -- head -> { decal, transparency }: the face as it was
local rootFallback = 3 -- the root moves to the torso after the game undid it this often
-- While a character is being built, Roblox and the server set its parts' sizes themselves a few times: what changes in
-- the first seconds after a part was resized is put back, but not counted as the game undoing it.
local settle = 3
local resizedAt = setmetatable({}, { __mode = "k" }) -- part -> when it was first resized

-- writes the values we keep. `before` is what we kept last time: the part no longer having that is the game's doing
-- (a part that merely does not have a new setting yet, like a new size, is not)
local function enforce(part, keep, before)
    local undone = false
    for key, value in pairs(keep) do
        local current = part[key]
        if current ~= value then
            if before and before[key] ~= nil and current ~= before[key] then undone = true end
            part[key] = value
        end
    end
    if undone and os.clock() - (resizedAt[part] or 0) > settle then
        -- one count per pass, however many properties the game put back at once
        fought[part] = (fought[part] or 0) + 1
        -- the game undoes it: hide our values from its scripts when the executor can, unless turned off by hand
        if not hooks.turnedOff and hooks.supported and not hooks.installed and installHooks() and Window then
            pcall(function() Window:SetFlag("hideHitbox", true) end)
        end
    end
end

-- the team fight whose own hitbox is on while you are in its map (its config with its name), worked out once per update
local special

local function hitboxSize()
    local size = special and special.size or settings.size
    return Vector3.new(size, size, size)
end

local function resizePart(part)
    local values = real[part]
    if not values then
        values = {}
        for _, key in ipairs(propertyNames) do
            local ok, value = pcall(function() return part[key] end)
            if ok then values[key] = value end
        end
        local face = part.Name == "Head" and part:FindFirstChildOfClass("Decal")
        if face then faces[part] = { decal = face, transparency = face.Transparency } end
        real[part] = values
        resizedAt[part] = os.clock()
    end
    local keep = {
        Size = hitboxSize(),
        Transparency = 1, -- (the stand-in shows the part at its own size; the hitbox is drawn by the player's shape)
        CanCollide = false, -- (a solid big part would block everyone around it)
        Massless = part.Name ~= "HumanoidRootPart" or values.Massless,
    }
    for key in pairs(keep) do
        if values[key] == nil then keep[key] = nil end -- (a property this part does not have)
    end
    local before = forced[part]
    forced[part] = keep
    enforce(part, keep, before)
    local face = faces[part]
    if face then face.decal.Transparency = 1 end
end

-- The stand-in: a copy of the body part at its own size, welded to it, in the camera (the game's scripts never see it).
-- Only its look is kept: meshes, the face and textures; no joints, no attachments, no scripts. The copies of a player
-- sit in one model of their own with a Humanoid and the character's clothes: Roblox dresses body parts by their name
-- next to a Humanoid, so the copies keep the shirt and pants. That Humanoid has no root part and runs no states.
local looks = setmetatable({}, { __mode = "k" }) -- resized part -> its stand-in
local lookClasses = { "DataModelMesh", "Decal", "Texture", "SurfaceAppearance" }
local clothingClasses = { "Shirt", "Pants", "ShirtGraphic", "BodyColors" }
local lookModels = {} -- player -> { model, character }

local function dropLookModel(target)
    local entry = lookModels[target]
    if entry then pcall(function() entry.model:Destroy() end) lookModels[target] = nil end
end

local function lookModel(target, character)
    local entry = lookModels[target]
    if entry and entry.character == character and entry.model.Parent then return entry.model end
    dropLookModel(target)
    local camera = workspace.CurrentCamera
    if not camera then return nil end
    local model = Instance.new("Model")
    model.Name = "QustahLook"
    local humanoid = Instance.new("Humanoid")
    pcall(function()
        humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
        humanoid.EvaluateStateMachine = false
        humanoid.BreakJointsOnDeath = false
        humanoid.RequiresNeck = false
        local rig = character:FindFirstChildOfClass("Humanoid")
        if rig then humanoid.RigType = rig.RigType end
    end)
    humanoid.Parent = model
    for _, child in ipairs(character:GetChildren()) do
        for _, class in ipairs(clothingClasses) do
            if child:IsA(class) then
                pcall(function() child:Clone().Parent = model end)
                break
            end
        end
    end
    model.Parent = camera
    lookModels[target] = { model = model, character = character }
    return model
end

local function makeLook(part, target)
    local values = real[part]
    if not values or (values.Transparency or 0) >= 1 then return end -- (an invisible part, like the root)
    local model = lookModel(target, part.Parent)
    if not model then return end
    local ok, look = pcall(function() return part:Clone() end)
    if not ok or not look then return end
    for _, child in ipairs(look:GetChildren()) do
        local wanted = false
        for _, class in ipairs(lookClasses) do if child:IsA(class) then wanted = true break end end
        if not wanted then child:Destroy() end
    end
    local face = faces[part]
    local copiedFace = face and look:FindFirstChildOfClass("Decal")
    if copiedFace then copiedFace.Transparency = face.transparency end
    look.Size, look.Transparency = values.Size, values.Transparency -- (the name stays: the clothes go on by name)
    if values.Color then look.Color = values.Color end
    look.Anchored, look.CanCollide, look.CanQuery, look.CanTouch, look.Massless = false, false, false, false, true
    look.CFrame = part.CFrame
    local weld = Instance.new("WeldConstraint")
    weld.Part0, weld.Part1 = part, look
    weld.Parent = look
    look.Parent = model
    looks[part] = look
end

local function unresize(part)
    local values = real[part]
    if looks[part] then pcall(function() looks[part]:Destroy() end) looks[part] = nil end
    forced[part] = nil
    real[part] = nil
    if not values then return end
    pcall(function()
        for _, key in ipairs(propertyNames) do
            if values[key] ~= nil then part[key] = values[key] end
        end
        local face = faces[part]
        if face then face.decal.Transparency = face.transparency end
    end)
    faces[part] = nil
end

local function makeProxy(part)
    local middle = part.Parent and part.Parent:FindFirstChild("HumanoidRootPart") or part
    local proxy = Instance.new("Part")
    proxy.Name = part.Name .. "Hitbox"
    proxy.Massless = true
    proxy.CanTouch = true
    proxy.CanQuery = true
    proxy.Anchored = false
    proxy.CFrame = middle.CFrame
    local weld = Instance.new("WeldConstraint")
    weld.Part0, weld.Part1 = proxy, middle
    weld.Parent = proxy
    proxy.Parent = part.Parent -- in the character, so a hit on it counts as a hit on the player
    return proxy
end

local function adornment(className, entry, key)
    local item = entry[key]
    if not item or not item.Parent then
        item = Instance.new(className)
        item.Name = "QustahHitbox"
        item.Parent = overlay
        entry[key] = item
    end
    return item
end

local function drop(entry, key)
    if entry[key] then pcall(function() entry[key]:Destroy() end) end
    entry[key] = nil
end

local function expand(target, part)
    owned[target] = owned[target] or {}
    local entry = owned[target][part]
    if entry and entry.method ~= settings.method then
        -- switched methods: start this part over
        if entry.method == "Resize" then unresize(part) end
        drop(entry, "proxy")
        entry = nil
    end
    if not entry then
        entry = { method = settings.method }
        owned[target][part] = entry
    end

    local hit -- the part that takes the hits
    if settings.method == "Proxy" then
        if not entry.proxy or not entry.proxy.Parent then entry.proxy = makeProxy(part) end
        hit = entry.proxy
        hit.Size = hitboxSize()
        hit.CanCollide = false
        hit.Transparency = 1 -- (drawn by the player's shape)
    else
        resizePart(part)
        if not (looks[part] and looks[part].Parent) then makeLook(part, target) end
        hit = part
    end
    return hit
end

-- A player's value of the game's own (inround, team), or nil
local function valueOf(parent, name)
    local object = parent and parent:FindFirstChild(name)
    if object and object:IsA("ValueBase") then return object.Value end
    return nil
end

-- Team colour: in a team round, the colour of the player's team ("red" / "blue"); nil otherwise
local function teamColorOf(target)
    if valueOf(workspace:FindFirstChild("WorkspaceVals"), "teamGame") ~= true or valueOf(target, "inround") ~= true then return nil end
    local team = valueOf(target, "team")
    return type(team) == "string" and colors[team:lower()] or nil
end

-- One shape per player around all of their hit parts: a part of our own in the camera, welded to the character's root
-- (re-placed on every update, as the limbs move). Drawn as a box or as the part itself, with the outline around it.
local shapes = {} -- player -> { part, weld, box, outline }
local function dropShape(target)
    local shape = shapes[target]
    if not shape then return end
    drop(shape, "box") drop(shape, "outline")
    pcall(function() shape.part:Destroy() end)
    shapes[target] = nil
end

local function drawShape(target, hits)
    local character = target.Character
    local anchor = character and character:FindFirstChild("HumanoidRootPart") or hits[1]
    local camera = workspace.CurrentCamera
    if not anchor or not camera then dropShape(target) return end
    -- the box around every hit part, in the anchor's space
    local low, high
    for _, hit in ipairs(hits) do
        local centre = anchor.CFrame:PointToObjectSpace(hit.Position)
        local half = hit.Size / 2
        local a, b = centre - half, centre + half
        low = low and Vector3.new(math.min(low.X, a.X), math.min(low.Y, a.Y), math.min(low.Z, a.Z)) or a
        high = high and Vector3.new(math.max(high.X, b.X), math.max(high.Y, b.Y), math.max(high.Z, b.Z)) or b
    end
    local shape = shapes[target]
    if shape and (not shape.part.Parent or shape.weld.Part0 ~= anchor) then dropShape(target) shape = nil end
    if not shape then
        local part = Instance.new("Part")
        part.Name = "QustahHitbox"
        part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, false, true
        part.CastShadow = false
        part.Material = Enum.Material.SmoothPlastic
        part.CFrame = anchor.CFrame
        local weld = Instance.new("Weld")
        weld.Part0, weld.Part1 = anchor, part
        weld.Parent = part
        part.Parent = camera
        shape = { part = part, weld = weld }
        shapes[target] = shape
    end
    local size = high - low
    local color = settings.teamColor and teamColorOf(target) or settings.color
    shape.part.Size = size
    shape.weld.C0 = CFrame.new((low + high) / 2)
    shape.part.Color = color
    shape.part.Transparency = settings.showBox and 1 or settings.transparency -- (Draw as Part: the shape itself)
    if settings.showBox then
        local box = adornment("BoxHandleAdornment", shape, "box")
        box.Adornee = shape.part
        box.Size = size
        box.Color3 = color
        box.Transparency = settings.transparency
        box.AlwaysOnTop = false
        box.ZIndex = 0
    else
        drop(shape, "box")
    end
    if settings.outline then
        local outline = adornment("SelectionBox", shape, "outline")
        outline.Adornee = shape.part
        outline.Color3 = color
        outline.LineThickness = 0.04
        outline.SurfaceTransparency = 1
    else
        drop(shape, "outline")
    end
end

local function restore(part, entry)
    if not entry or entry.method == "Resize" then unresize(part) end
    if entry then drop(entry, "proxy") end
end

local function restorePlayer(target)
    for part, entry in pairs(owned[target] or {}) do restore(part, entry) end
    owned[target] = nil
    dropShape(target)
    dropLookModel(target)
end

-- every frame, the resized parts get their values back if the game changed them (cheap: only parts we resized)
-- (an error in the per-frame pass goes to Settings › Info › Errors - at most once a second, not every frame)
local lastHeartbeatReport = 0
local heartbeat = RunService.Heartbeat:Connect(function()
    for part, look in pairs(looks) do
        local values = real[part]
        if values and values.Transparency ~= nil and look.Transparency ~= values.Transparency then look.Transparency = values.Transparency end
    end
    for part, keep in pairs(forced) do
        local ok, err = pcall(enforce, part, keep, keep)
        if not ok and Window and os.clock() - lastHeartbeatReport > 1 then
            lastHeartbeatReport = os.clock()
            Window:ReportError("Hitbox", tostring(err))
        end
    end
end)

----- Who -----

-- The game has no Roblox Teams: while WorkspaceVals.teamGame is on, a teammate is a player in the round whose "team"
-- value ("red" / "blue") is yours, the same rule the game uses for its own teammate marks.
local function isTeammate(target)
    if valueOf(workspace:FindFirstChild("WorkspaceVals"), "teamGame") ~= true then return false end
    if valueOf(player, "inround") ~= true or valueOf(target, "inround") ~= true then return false end
    local mine = valueOf(player, "team")
    return type(mine) == "string" and mine ~= "" and valueOf(target, "team") == mine
end

local function isAlive(character)
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    return humanoid ~= nil and humanoid.Health > 0
end

local function distanceTo(character)
    local mine = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local theirs = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
    if not mine or not theirs then return nil end
    return (mine.Position - theirs.Position).Magnitude
end

-- Visible only: on screen, and a ray from the camera reaches the character's root (or head) before anything else.
-- (Our own parts sit in the camera and are left out; so are you and the target.)
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
local function inSight(character)
    local camera = workspace.CurrentCamera
    local part = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
    if not camera or not part then return false end
    local _, onScreen = camera:WorldToViewportPoint(part.Position)
    if not onScreen then return false end
    local from = camera.CFrame.Position
    sightParams.FilterDescendantsInstances = { camera, character, player.Character }
    return workspace:Raycast(from, part.Position - from, sightParams) == nil
end

-- whether you stand in one of the games chosen under Games (nil: none chosen); worked out once per update
local insideChosen

-- false and the reason when this player gets no hitbox
-- in a team fight with its own hitbox on: the other team's players still in (true in the map's team list)
local function enemyInFight(target)
    local map = workspace:FindFirstChild(special.map)
    local red, blue = map and map:FindFirstChild("teamred"), map and map:FindFirstChild("teamblue")
    local mine = (red and red:FindFirstChild(player.Name) and red) or (blue and blue:FindFirstChild(player.Name) and blue)
    local other = mine and (mine == red and blue or red)
    local entry = other and other:FindFirstChild(target.Name)
    return entry ~= nil and entry.Value == true
end

-- in Juggernaut: the Juggernaut; when it is you, everyone else in the round
local function enemyOfJuggernaut(target)
    local chosen = juggernaut()
    if chosen == player then return valueOf(target, "inround") == true end
    return chosen == target
end

local function hitboxFor(target)
    local character = target.Character
    if special then
        if not character or not character.Parent then return false, "no character" end
        local enemy = special.juggernaut and enemyOfJuggernaut(target) or (not special.juggernaut and enemyInFight(target))
        if not enemy then return false, "not an enemy in " .. special.map end
        if settings.ignoreShield and character:FindFirstChildOfClass("ForceField") then return false, "force field" end
        if not isAlive(character) then return false, "dead" end
        return true
    end
    if not settings.enabled then return false, "off" end
    if not character or not character.Parent then return false, "no character" end
    -- while you are in a round, only the players in it (not the ones waiting in the lobby or watching)
    if valueOf(player, "inround") == true and valueOf(target, "inround") ~= true then return false, "not in the round" end
    if settings.ignoreDead and not isAlive(character) then return false, "dead" end
    if settings.ignoreShield and character:FindFirstChildOfClass("ForceField") then return false, "force field" end
    if settings.ignoreTeam and isTeammate(target) then return false, "teammate" end
    if settings.mode ~= "Everyone" and settings.picked[target.UserId] ~= true then return false, "not picked" end
    if insideChosen == false then return false, "not in a chosen game" end
    if settings.range < 1000 then
        local distance = distanceTo(character)
        if not distance then return false, "distance unknown" end
        if distance > settings.range then return false, "out of range" end
    end
    if settings.visibleOnly and not inSight(character) then return false, "out of sight" end
    return true
end

local function chosenParts(character)
    local list = {}
    local function add(name)
        local part = character:FindFirstChild(name)
        if part and part:IsA("BasePart") then list[part] = true return true end
        return false
    end
    for choice, on in pairs(special and { [special.part] = true } or settings.parts) do
        if on then
            for _, name in ipairs(partNames[choice] or {}) do
                local part = character:FindFirstChild(name)
                -- a root the game keeps undoing is swapped for the torso
                if choice == "Root" and part and settings.method == "Resize" and (fought[part] or 0) >= rootFallback then
                    if not add("Torso") then add("UpperTorso") end
                else
                    add(name)
                end
            end
        end
    end
    return list
end

local expandedCount = 0
local function updatePlayer(target)
    local character = target.Character
    local yes, reason = hitboxFor(target)
    if not yes then
        if owned[target] then restorePlayer(target) end
        return false, reason
    end
    local wanted = chosenParts(character)
    for part, entry in pairs(owned[target] or {}) do
        if not wanted[part] or not part:IsDescendantOf(character) then
            restore(part, entry)
            owned[target][part] = nil
        end
    end
    if next(wanted) == nil then dropShape(target) return false, "no parts found" end
    local hits = {}
    for part in pairs(wanted) do table.insert(hits, expand(target, part)) end
    drawShape(target, hits)
    return true
end

----- Update -----

local hitboxTab
local hitboxClosed = false -- set on unload: delayed updates still queued then do nothing
local inRange -- the Targets card's header text: how many players have a hitbox right now
local playerList -- the Targets card's list: a dot per player (hitbox or not) and the reason when not

-- nobody else in the server: nothing to wait for, so the count and the dots are grey, as when it is off
local function aloneInServer() return #Players:GetPlayers() <= 1 end

local function showCount()
    if not inRange then return end
    if (settings.enabled or special) and aloneInServer() then
        inRange:Set("No one here")
        inRange:SetColor("muted")
    elseif special then
        inRange:Set(expandedCount .. " enemies · " .. special.map)
        inRange:SetColor(expandedCount > 0 and "live" or "warning")
    elseif not settings.enabled then
        inRange:Set("Off")
        inRange:SetColor("muted")
    else
        inRange:Set(expandedCount .. " in range")
        inRange:SetColor(expandedCount > 0 and "live" or "warning")
    end
end

local function update()
    if hitboxClosed then return end
    special = nil
    for mapName, config in pairs(teamHitboxes) do
        if config.on and playingIn(mapName) then
            special = { map = mapName, part = config.part, size = config.size, juggernaut = config.juggernaut }
            break
        end
    end
    if not settings.enabled and not special and next(owned) == nil then
        -- off and nothing left to put back: no scan
        activity.hitbox = nil
        tabDot(hitboxTab, nil)
        expandedCount = 0
        showCount()
        if playerList then
            for _, target in ipairs(Players:GetPlayers()) do playerList:Mark(target, nil) end
        end
        updateDot()
        return
    end
    expandedCount = 0
    insideChosen = nil
    if next(settings.onlyIn) then
        insideChosen = false
        for name in pairs(settings.onlyIn) do
            if mapWithYou(name) then insideChosen = true break end
        end
    end
    for _, target in ipairs(Players:GetPlayers()) do
        if target ~= player then
            local ok, expanded, reason = pcall(updatePlayer, target)
            if ok and expanded then
                expandedCount += 1
            elseif not ok and Window then
                Window:ReportError("Hitbox", tostring(expanded))
            end
            if playerList then
                if ok then playerList:Mark(target, expanded, not expanded and reason or nil) else playerList:Mark(target, false, "error") end
            end
        end
    end
    -- green while someone is actually expanded, orange while on with no one in range (grey with no one in the server)
    activity.hitbox = (expandedCount > 0 and "live") or ((settings.enabled or special) and not aloneInServer() and "waiting") or nil
    local tip
    if activity.hitbox == "live" then
        tip = special and (expandedCount .. (expandedCount == 1 and " enemy" or " enemies") .. " · " .. special.map)
            or ("On · " .. expandedCount .. " in range")
    elseif activity.hitbox == "waiting" then
        local others = #Players:GetPlayers() - 1
        tip = "On · no one in range (" .. others .. (others == 1 and " player" or " players") .. " here)"
    end
    tabDot(hitboxTab, activity.hitbox, tip)
    showCount()
    updateDot()
end

-- players and characters: picked up at once; a short loop catches the rest (deaths, shields, team changes)
local links = {}
local playerLinks = {} -- player -> CharacterAdded link, dropped when the player leaves
local function watch(target)
    if target == player then return end
    playerLinks[target] = target.CharacterAdded:Connect(function()
        pcall(restorePlayer, target) -- the old character's boxes and outlines
        task.delay(0.3, update)
    end)
end
for _, target in ipairs(Players:GetPlayers()) do watch(target) end
table.insert(links, Players.PlayerAdded:Connect(function(target) watch(target) task.defer(update) end))
table.insert(links, Players.PlayerRemoving:Connect(function(target)
    if playerLinks[target] then playerLinks[target]:Disconnect() playerLinks[target] = nil end
    restorePlayer(target)
    task.defer(update) -- (the last one leaving turns the count grey)
end))

----- Window -----

local alive = true
local mapLinks = {} -- workspace ChildAdded / ChildRemoved, see the end of the file
Window = Lib:CreateWindow({
    Title = "Qustāh",
    Version = "Minigames",
    Folder = "QustahMinigames",
    Size = Vector2.new(600, 460),
    DockSide = "Side",
    PageTabs = "Sidebar", -- (a tab's pages under it in the sidebar while it is open: Games / Markers, Settings' pages)
    Blur = true,
    BlurSize = 20,
    Texture = "Marble",
    EdgeGradient = false,
    BackgroundTransparency = 0.05,
    ToggleKey = Enum.KeyCode.KeypadEight,
    ResetButtons = false,
    OnClose = function()
        alive = false
        for _, item in pairs(features) do item.on, item.dirty = false, true end
        pcall(refresh) -- clears the marks and gives the mines their transparency back
        closed = true
        for _, unload in ipairs(unloads) do unload() end
        for _, link in ipairs(mapLinks) do link:Disconnect() end
        hitboxClosed = true
        for _, link in ipairs(links) do link:Disconnect() end
        for _, link in pairs(playerLinks) do link:Disconnect() end
        heartbeat:Disconnect()
        for target in pairs(owned) do restorePlayer(target) end
        removeHooks()
        overlay:Destroy()
        if env.QustahMinigames then env.QustahMinigames = nil end
    end,
})
env.QustahMinigames = Window

miniTab = Window:Tab({ Title = "Minigames" })
local Page = miniTab:Page("Games", { Compact = true })
-- on top: how many games are switched on, a dot per game (lit while it is on), and every game on / off at once
do
    local list = {}
    for _, game in ipairs(games) do list[#list + 1] = { Flag = game.key, Title = game.map } end
    master = Page:Card({ Wide = true }):MasterSwitch({ Items = list })
end

-- one card per game, in the list order: its live status in the title row, the switch, any extra settings
for _, game in ipairs(games) do
    local item = features[game.key]
    local card = Page:Card({ Title = game.map })
    item.card = card
    local switch = card:Toggle({
        Title = game.switch, Desc = game.desc, Flag = game.key,
        Callback = function(on)
            item.on = on
            item.dirty = true
            refresh()
        end,
    })
    item.on = switch.Value == true
    if game.extra then game.extra(card) end
    item.status = card:HeaderText({ Text = item.text or "Off", Color = statusColor(item.text or "Off") })
end

-- Markers: how every game draws. A change redraws at once (refresh), the marks keep their place.
do
    local markersPage = miniTab:Page("Markers", { Compact = true })
    local function set(key, convert)
        return function(value)
            markers[key] = convert and convert(value) or value
            refresh()
        end
    end
    local draw = markersPage:Card({ Title = "Markers", Side = "Left", Icon = "navigation" })
    draw:Toggle({ Title = "Lines", Desc = "A line from u to da target", Flag = "markerLines", Default = true, Callback = set("lines") })
    draw:Toggle({ Title = "Distance tags", Desc = "\"Shark · 24 st\" over targets", Flag = "markerTags", Default = true,
        Callback = set("tags") })
    draw:Slider({ Title = "Glow", Flag = "markerGlow", Min = 0, Max = 100, Default = 50, Suffix = "%",
        Icons = { From = "minus", To = "plus" }, Callback = set("glow", function(value) return value / 100 end) })
    draw:Slider({ Title = "Line width", Flag = "markerWidth", Min = 1, Max = 10, Default = 2, Icons = { From = "minus", To = "plus" },
        Callback = set("width", function(value) return value / 8 end) })
    local paint = markersPage:Card({ Title = "Colours", Side = "Right", Icon = "palette" })
    paint:ColorPicker({ Title = "Safe", Desc = "Platforms, paths, doors", Flag = "markerSafe", Default = markers.safe, Callback = set("safe") })
    paint:ColorPicker({ Title = "Danger", Desc = "Shark, zombies, players", Flag = "markerDanger", Default = markers.danger,
        Callback = set("danger") })
    paint:ColorPicker({ Title = "Items", Desc = "Gears, emeralds", Flag = "markerItems", Default = markers.items, Callback = set("items") })
    -- extras for the glowing ones (shark, zombies, players, platforms), all off at first
    local glow = markersPage:Card({ Title = "Highlight", Side = "Left", Icon = "sparkles" })
    glow:Toggle({ Title = "Visible only", Desc = "Hidden behind walls", Flag = "markerVisible", Callback = set("visibleOnly") })
    glow:Toggle({ Title = "Pulse", Desc = "Da glow breathes", Flag = "markerPulse", Callback = set("pulse") })
    glow:Toggle({ Title = "Rainbow", Desc = "Colours go round", Flag = "markerRainbow", Callback = set("rainbow") })
end

hitboxTab = Window:Tab({ Title = "Hitbox" })
local Page = hitboxTab:Page("Hitbox", { Compact = true })
local function set(key) return function(value) settings[key] = value update() end end

local main = Page:Card({ Title = "Hitbox", Side = "Left", Icon = "box-expand", Compact = true })
local mainTabs = main:Tabs({ "Main", "Look" })
local general, look = mainTabs.Main, mainTabs.Look
general:Toggle({ Title = "Enabled", PillTitle = "Hitbox", Desc = "Right click to set a key", Flag = "enabled", Default = false, Bind = Enum.KeyCode.KeypadFive, Callback = set("enabled") })
general:Slider({ Title = "Size", Flag = "size", Min = 2, Max = 50, Default = 5, Suffix = " st", Icons = { From = "minus", To = "plus" },
    Callback = function(value, dragging)
        settings.size = value
        if not dragging then update() end
    end })
general:Dropdown({ Title = "Games", NoneText = "All", Flag = "onlyIn", Multi = true,
    Items = (function()
        local names = {}
        for _, game in ipairs(games) do table.insert(names, game.map) end
        return names
    end)(), Default = {}, Callback = function(list)
        settings.onlyIn = {}
        for _, name in ipairs(list or {}) do settings.onlyIn[name] = true end
        update()
    end })
general:Segment({ Title = "Method", Flag = "method", Items = { "Resize", "Proxy" }, Default = "Resize", Style = "Pills", Callback = set("method") })
look:Segment({ Title = "Draw as", Flag = "draw", Items = { "Box", "Part" }, Default = "Box", Style = "Pills",
    Callback = function(choice) settings.showBox = choice ~= "Part" update() end })
look:Toggle({ Title = "Outline", Flag = "outline", Default = true, Callback = set("outline") })
look:ColorPicker({ Title = "Colour", Flag = "color", Default = settings.color, Callback = set("color") })
look:Toggle({ Title = "Team colour", Desc = "Red / blue in team rounds", Flag = "teamColor", Callback = set("teamColor") })
look:Slider({ Title = "Transparency", Flag = "transparency", Min = 0, Max = 100, Default = 75, Suffix = "%", Icons = { From = "minus", To = "plus" },
    Callback = function(value, dragging)
        settings.transparency = value / 100
        if not dragging then update() end
    end })
-- on by default: while on, every property read of the game's own scripts passes the hook (small, but not zero)
local hide = look:Toggle({ Title = "Hide from the game", Desc = "Turns on when game resets da size", Flag = "hideHitbox", Default = true,
    Callback = function(on)
        if on then
            hooks.turnedOff = false
            installHooks()
        else
            if hooks.installed then hooks.turnedOff = true end -- (turned off by hand: no automatic turning on again)
            removeHooks()
        end
    end })
if not hooks.supported then hide:Lock("Needs hookmetamethod") end
if hide.Value then installHooks() end -- (on from the start, also when the saved value is not replayed)

local parts = Page:Card({ Title = "Parts", Side = "Left", Icon = "boxes", Collapsible = false })
parts:Dropdown({ Title = "Body parts", Flag = "parts", Multi = true, Items = { "Head", "Root", "Torso", "Arms", "Legs" }, Default = { "Root" },
    Callback = function(list)
        settings.parts = {}
        for _, name in ipairs(list or {}) do settings.parts[name] = true end
        update()
    end })

local targets = Page:Card({ Title = "Targets", Side = "Right", Icon = "target-in-sight" })
inRange = targets:HeaderText({ Text = "0 in range" })
targets:Segment({ Title = "Who", Flag = "mode", Items = { "Everyone", "Picked" }, Default = "Everyone", Style = "Pills", Callback = set("mode") })
targets:Dropdown({ Title = "Ignore", Flag = "ignore", Multi = true, Items = { "Teammates", "Dead", "Force field" },
    Default = { "Dead", "Force field" }, Callback = function(list)
        local on = {}
        for _, name in ipairs(list or {}) do on[name] = true end
        settings.ignoreTeam, settings.ignoreDead, settings.ignoreShield = on.Teammates == true, on.Dead == true, on["Force field"] == true
        update()
    end })
targets:Toggle({ Title = "Visible only", Flag = "visibleOnly", Callback = set("visibleOnly") })
targets:Slider({ Title = "Range", Flag = "range", Min = 25, Max = 1000, Default = 500, Suffix = " st", Labels = { [1000] = "No limit" },
    Callback = function(value, dragging)
        settings.range = value
        if not dragging then update() end
    end })
playerList = targets:PlayerList({ Title = "Players", Flag = "picked", Multi = true, Height = 100, Callback = function(ids)
    settings.picked = {}
    for _, id in ipairs(ids or {}) do settings.picked[id] = true end
    update()
end, OnClick = function(target)
    -- a click while it is on Everyone: switches to Picked with that player alone
    if settings.mode ~= "Everyone" then return false end
    playerList:Set({ target.UserId })
    Window:SetFlag("mode", "Picked")
    return true
end })

Window:SettingsTab({ Simple = true, Icon = false, -- (no icons in the sidebar)
    Behaviour = function(section)
        section:Toggle({ Title = "Game start notifications", Desc = "A toast when a helper starts",
            Flag = "startToasts", Default = true, Callback = function(on) startToasts = on end })
    end })

-- a map that appears or leaves is picked up at once, not on the next tick
local isMap = {}
for _, game in ipairs(games) do isMap[game.map] = true end
for _, signal in ipairs({ workspace.ChildAdded, workspace.ChildRemoved }) do
    table.insert(mapLinks, signal:Connect(function(child)
        if alive and isMap[child.Name] then task.defer(refresh) end
    end))
end

task.spawn(function()
    while alive do
        task.wait(0.5)
        if alive then refresh() end
    end
end)

update()
task.spawn(function()
    while alive do
        task.wait(0.3)
        if alive then update() end
    end
end)
