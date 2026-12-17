-- Qustah · Spy
-- Writes down what the minigames QustahMinigames has no helper for hold (their map, values, scripts, what they put on
-- you), once per game: the first round you play it, a few seconds in, then what happens during that round. The game's
-- own minigame list says which games there are. The reports are kept (QustahSpy/spied.json), shown in a console that
-- copies, and a game already spied is not spied again.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local player = Players.LocalPlayer

-- a second run replaces the first one
local env = getgenv and getgenv() or _G
if env.QustahSpy then pcall(function() env.QustahSpy:Destroy() end) end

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
    error("[Qustah Spy] the UI lib could not be loaded:\n  " .. table.concat(problems, "\n  "), 0)
end
local Lib = loadLib()

----- Reading the game -----

local function valueOf(parent, name)
    local object = parent and parent:FindFirstChild(name)
    if object and object:IsA("ValueBase") then return object.Value end
    return nil
end

-- The round as the game tells it: the minigame's name (WorkspaceVals.mname), whether a round runs (roundon) and
-- whether you are in it (player.inround)
local function roundState()
    local vals = workspace:FindFirstChild("WorkspaceVals")
    local name = valueOf(vals, "mname")
    name = type(name) == "string" and name ~= "" and name or nil
    return name, valueOf(vals, "roundon") == true, valueOf(player, "inround") == true
end

----- Reports -----
-- A report is lines of text: the round values, then the game's own check (the paths the hub reads) or, for a game the
-- hub does not know yet, a tree of its map; your character's and PlayerGui's children close every report.

local function describe(object)
    local ok, text = pcall(function()
        if object:IsA("ValueBase") then return " = " .. tostring(object.Value) end
        if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then return " = \"" .. object.Text .. "\"" end
        if object:IsA("BasePart") then return (" [%s, T%.2f]"):format(object.BrickColor.Name, object.Transparency) end
        return ""
    end)
    return ok and text or ""
end
local function path(root, ...)
    local object = root
    for _, name in ipairs({ ... }) do object = object and object:FindFirstChild(name) end
    return object
end
local function count(root, test)
    local n = 0
    for _, d in ipairs(root and root:GetDescendants() or {}) do if test(d) then n += 1 end end
    return n
end
local function far(object)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local ok, position = pcall(function() return object:IsA("BasePart") and object.Position or object:GetPivot().Position end)
    return (root and ok) and math.floor((position - root.Position).Magnitude) .. " st" or "?"
end

-- the writer one report is built with: w(text), has(label, found), tree(object, depth, per child level, indent)
local function writer()
    local lines = {}
    local out = {}
    function out.w(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        table.insert(lines, table.concat(parts, " "))
    end
    function out.has(label, found)
        out.w("  " .. (found and "ok      " or "MISSING ") .. label)
        return found
    end
    function out.tree(object, depth, per, indent)
        indent = indent or "  "
        if not object then return end
        out.w(indent .. object.Name .. " (" .. object.ClassName .. ")" .. describe(object))
        if depth <= 0 then return end
        local shown, rest = 0, {}
        for _, child in ipairs(object:GetChildren()) do
            if shown < per then
                shown += 1
                out.tree(child, depth - 1, per, indent .. "  ")
            else
                rest[child.Name] = (rest[child.Name] or 0) + 1
            end
        end
        local list = {}
        for name, n in pairs(rest) do table.insert(list, name .. " x" .. n) end
        if #list > 0 then out.w(indent .. "  ... " .. table.concat(list, ", ")) end
    end
    out.lines = lines
    return out
end

-- every game QustahMinigames has a helper for, with what its helper reads
local checks = {}
local order = {} -- (the list order: the games table's)
local function check(name, fn) checks[name] = fn table.insert(order, name) end

check("Block Hunt", function(r, map)
    r.has("player.team" .. (player:FindFirstChild("team") and describe(player.team) or ""), player:FindFirstChild("team"))
    for _, name in ipairs({ "DroppedBlueBlocks", "DroppedRedBlocks" }) do
        local folder = r.has(name, map:FindFirstChild(name))
        if folder then
            r.w("    parts: " .. count(folder, function(d) return d:IsA("BasePart") end))
            r.tree(folder, 2, 3, "    ")
        end
    end
    r.tree(map, 1, 30)
end)
check("Minefield March", function(r, map)
    local mines = r.has("map.mines", path(map, "map", "mines"))
    if mines then r.tree(mines, 2, 3, "    ") end
end)
check("Hide Hunt", function(r, map)
    for _, name in ipairs({ "Seekers", "Hiders" }) do
        local folder = r.has(name, map:FindFirstChild(name))
        if folder then r.tree(folder, 2, 10, "    ") end
    end
end)
check("Timestamp Trace", function(r, map)
    local stands = r.has("Map1.stands", path(map, "Map1", "stands"))
    for i, stand in ipairs(stands and stands:GetChildren() or {}) do
        if i > 4 then r.w("    ... " .. (#stands:GetChildren() - 4) .. " more stands") break end
        local label = path(stand, "Timer", "timer", "SurfaceGui", "TextLabel")
        r.w(("    %s  %s  timer label: %s"):format(stand.Name, far(stand), label and ("\"" .. label.Text .. "\"") or "MISSING"))
    end
end)
check("Cake Delivery", function(r, map)
    -- the cake is a Tool named after its door ("20"), handed out ~10 s into the round
    local cake
    for _, holder in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
        for _, tool in ipairs(holder and holder:GetChildren() or {}) do
            if tool:IsA("Tool") and tool.Name:match("^%d+$") then cake = tool.Name end
        end
    end
    r.w(cake and ("  cake in hand: " .. cake) or "  no cake yet (handed out ~10 s in)")
    local doors = 0
    for _, child in ipairs(map:GetChildren()) do
        local surface = child:FindFirstChildWhichIsA("SurfaceGui")
        if surface then
            doors += 1
            if doors <= 4 then
                local texts = {}
                for _, l in ipairs(surface:GetDescendants()) do if l:IsA("TextLabel") then table.insert(texts, "\"" .. l.Text .. "\"") end end
                r.w(("    door %s (%s) texts=%s"):format(child.Name, child.ClassName, table.concat(texts, " ")))
            end
        end
    end
    r.has(doors .. " doors with a SurfaceGui", doors > 0 or nil)
end)
check("Balloon Platoon", function(r, map)
    local room = player.Character and player.Character:FindFirstChild("RoomNumber")
    r.has("Character.RoomNumber" .. (room and describe(room) or ""), room)
    for _, area in ipairs(map:GetChildren()) do
        if area.Name:match("^E%d+$") then
            local colour = area:FindFirstChild("colour")
            local bloons = area:FindFirstChild("Bloons")
            local names = {}
            for _, b in ipairs(bloons and bloons:GetChildren() or {}) do table.insert(names, b.Name) end
            r.w(("  area %s  %s  colour%s  Bloons: %s"):format(area.Name, far(area), colour and describe(colour) or " MISSING",
                bloons and table.concat(names, ", ") or "MISSING"))
        end
    end
end)
check("Ring Diver", function(r, map)
    local rings = r.has("Rings", map:FindFirstChild("Rings"))
    r.w("    RingGold: " .. count(rings, function(d) return d.Name == "RingGold" end))
    if rings then r.tree(rings, 2, 4, "    ") end
end)
check("Gear Battle", function(r, map)
    local ignore = r.has("map.ignore", path(map, "map", "ignore"))
    for _, object in ipairs(ignore and ignore:GetChildren() or {}) do
        r.w(("    %s (%s) Handle=%s Touch=%s Mesh=%s children=%d"):format(object.Name, object.ClassName,
            tostring(object:FindFirstChild("Handle") ~= nil), tostring(object:FindFirstChild("TouchInterest") ~= nil),
            tostring(object:FindFirstChild("Mesh") ~= nil), #object:GetChildren()))
    end
end)
check("Sharkbait", function(r, map)
    r.has("shark", map:FindFirstChild("shark"))
    r.w("  SharkScript in you (you're the shark): " .. tostring(player.Character and player.Character:FindFirstChild("SharkScript") ~= nil))
end)
check("Manic Mining", function(r, map)
    local n = 0
    for _, child in ipairs(map:GetChildren()) do
        if child.Name == "emerald" then
            n += 1
            r.w("    emerald " .. child.ClassName .. "  " .. far(child))
        end
    end
    r.has(n .. " emerald (direct children; placed a few seconds in)", n > 0 or nil)
end)
check("Dizzying Decisions", function(r, map)
    local plats = r.has("map.plats", path(map, "map", "plats"))
    for _, plat in ipairs(plats and plats:GetChildren() or {}) do
        local flag = plat:FindFirstChild("dohighlight")
        r.w(("    %s  dohighlight%s  killCharacter=%s  Part=%s"):format(plat.Name, flag and describe(flag) or ": none",
            tostring(plat:FindFirstChild("killCharacter", true) ~= nil), tostring(plat:FindFirstChild("Part") ~= nil)))
    end
end)
check("Only One Path", function(r, map)
    local tiles = r.has("map.tiles", path(map, "map", "tiles"))
    local real, fake = 0, 0
    for _, tile in ipairs(tiles and tiles:GetChildren() or {}) do
        if tile:FindFirstChild("Script") then fake += 1 else real += 1 end
    end
    r.w(("    tiles without Script (real): %d, with Script: %d"):format(real, fake))
end)
check("Haunted Hallways", function(r, map)
    local three, boxed = 0, 0
    for _, d in ipairs(map:GetDescendants()) do
        if d.Name == "chosen" and d:IsA("ValueBase") and d.Value == 3 then
            three += 1
            local part = d.Parent and d.Parent:FindFirstChild("Part")
            if part and part:FindFirstChild("SelectionBox") then boxed += 1 end
        end
    end
    r.has(("chosen = 3: %d (boxed by the game: %d)"):format(three, boxed), three > 0 or nil)
end)
check("Outbreak", function(r)
    local zombies, others = 0, 0
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= player and other.Character then
            if other.Character:FindFirstChild("myzcolor") then zombies += 1 else others += 1 end
        end
    end
    r.w(("    players with myzcolor (zombies): %d, without: %d"):format(zombies, others))
    r.w("    you: myzcolor=" .. tostring(player.Character and player.Character:FindFirstChild("myzcolor") ~= nil))
end)
check("Solo Swordsman", function(r, map) r.tree(map, 1, 20) end)
check("Fishing Frenzy", function(r, map)
    local spots = r.has("Spots", map:FindFirstChild("Spots"))
    local spot = spots and spots:GetChildren()[1]
    if spot then r.tree(spot:FindFirstChild("LiveFish"), 1, 10, "    ") end
end)
check("Expedition Sprint", function(r, map)
    r.has("SpeedBoost parts: " .. count(map, function(d) return d.Name == "SpeedBoost" end), true)
    r.has("Goal.Goal", path(map, "Goal", "Goal"))
end)
check("Deforestation Dash", function(r, map)
    local trees = 0
    for _, tree in ipairs(map:GetChildren()) do
        if (tree.Name == "rtree" or tree.Name == "btree") and tree:FindFirstChild("hitsleft") then trees += 1 end
    end
    r.has(trees .. " trees with hitsleft", trees > 0 or nil)
end)
check("Bomberblox", function(r, map)
    local tiles = r.has("Tiles", map:FindFirstChild("Tiles"))
    r.w("    tiles: " .. count(tiles, function(d) return d.Parent == tiles end))
    r.has("Tiles.1,1.Bomb.Bomb", tiles and path(tiles, "1,1", "Bomb", "Bomb"))
end)
check("Blast Mining", function(r, map)
    local ref = player.Character and player.Character:FindFirstChild("SpotRef")
    r.has("Character.SpotRef" .. (ref and describe(ref) or ""), ref)
    r.has("Spots", map:FindFirstChild("Spots"))
end)
check("Kooky Karts", function(r, map)
    local traps = r.has("track.walls.traps", path(map, "track", "walls", "traps"))
    if traps then r.tree(traps, 1, 10, "    ") end
end)
check("Tennis Turnover", function(r, map)
    local gameplay = r.has("map.gameplay", path(map, "map", "gameplay"))
    for _, court in ipairs(gameplay and gameplay:GetChildren() or {}) do
        local names = {}
        for _, side in ipairs({ "p1", "p2" }) do
            local who = path(court, side, "player")
            table.insert(names, who and who:IsA("ValueBase") and tostring(who.Value) or "-")
        end
        local mine = table.find(names, player.Name) and "  <- yours" or ""
        r.w(("    %s  players: %s  targetpos=%s%s"):format(court.Name, table.concat(names, " / "),
            tostring(court:FindFirstChild("targetpos") ~= nil), mine))
    end
end)
check("Treacherous Tiles", function(r, map)
    local tiles = r.has("Tiles", map:FindFirstChild("Tiles"))
    r.w("    tiles with a circlepart: " .. count(tiles, function(d) return d.Name == "circlepart" end))
end)
check("High Pressure", function(r, map)
    r.has("wshks", map:FindFirstChild("wshks"))
    r.has("cpanels.button1", path(map, "cpanels", "button1"))
    r.w("    holes: " .. count(map, function(d) return d.Parent == map and d.Name:match("^sh%d+$") ~= nil end))
end)
check("Hard-Pressed", function(r, map)
    local presses = r.has("map.presses", path(map, "map", "presses"))
    for _, press in ipairs(presses and presses:GetChildren() or {}) do
        local kills, ready = press:FindFirstChild("kills"), press:FindFirstChild("ready")
        r.w(("    %s  kills%s  ready%s"):format(press.Name, kills and describe(kills) or " MISSING", ready and describe(ready) or " MISSING"))
    end
end)
check("Crystal Clear", function(r, map)
    r.has("gem parts: " .. count(map, function(d) return d.Name == "gem" and d:IsA("BasePart") end), true)
end)
check("Desert Dehydration", function(r, map)
    local folder = r.has("bloxycolas", map:FindFirstChild("bloxycolas"))
    if folder then r.tree(folder, 2, 5, "    ") end
end)
check("Bullet Evasion", function(r, map)
    r.has("bullets", map:FindFirstChild("bullets"))
    r.w("    ring middles: " .. count(map:FindFirstChild("bulletrings"), function(d) return d.Name == "middle" end))
end)
check("Blow Dryer Battle", function(r, map)
    -- what pushes you: watched in the timeline ("you + ..." lines on your character's parts)
    r.tree(map, 1, 20)
end)
check("Rampant Rhythms", function(r, map)
    -- for the auto rhythm: which cubicle is yours, what its bases' guides show (the keys?), where the notes are
    local yours
    for _, cubicle in ipairs(map:GetChildren()) do
        local subtle = path(cubicle, "Base1", "SubtleGuide")
        if subtle and subtle.Enabled then yours = cubicle end
    end
    r.has("your cubicle (lit SubtleGuide)" .. (yours and (": " .. yours.Name .. " " .. far(yours)) or ""), yours)
    local cubicle = yours or map:FindFirstChild("Cubicle1")
    for lane = 1, 4 do
        local base = cubicle and cubicle:FindFirstChild("Base" .. lane)
        if base then
            local shows = {}
            for _, d in ipairs(base:GetDescendants()) do
                if d:IsA("TextLabel") or d:IsA("TextButton") then table.insert(shows, d.ClassName .. " \"" .. d.Text .. "\"") end
                if d:IsA("ImageLabel") or d:IsA("ImageButton") then table.insert(shows, d.ClassName .. " " .. d.Image) end
            end
            r.w(("    Base%d  size %s  %s  shows: %s"):format(lane, tostring(base.Size), far(base),
                #shows > 0 and table.concat(shows, ", ") or "nothing"))
        end
    end
    local nodes = map:FindFirstChild("Nodes")
    local near = 0
    for _, node in ipairs(nodes and nodes:GetChildren() or {}) do
        local base = cubicle and node:IsA("BasePart") and cubicle:FindFirstChild("Base" .. (node.Name:match("^n(%d)$") or ""))
        if base and (node.Position - base.Position).Magnitude < 150 then near += 1 end
    end
    r.w(("    Nodes: %d, within 150 st of their base: %d"):format(nodes and #nodes:GetChildren() or 0, near))
    r.w("    keys you press show in the timeline (\"you pressed ...\")")
end)
check("Eagle Observation", function(r, map)
    -- the animals fly by one at a time as a "Clone" model; an eagle has a RightWing, a wolf none
    r.has("running" .. describe(map:FindFirstChild("running") or map), map:FindFirstChild("running"))
    local shown = path(map, "Counter", "SGUI", "Count")
    r.has("Counter.SGUI.Count" .. (shown and describe(shown) or ""), shown)
    local clone = map:FindFirstChild("Clone")
    local kind = clone and (clone:FindFirstChild("RightWing", true) and "eagle (RightWing)" or "no RightWing (wolf?)")
    r.w(kind and ("    Clone now: " .. kind) or "    no Clone right now (one comes at a time)")
end)
-- the team fights: teamred / teamblue, a BoolValue per player (true while still in)
local function teams(r, map)
    for _, name in ipairs({ "teamred", "teamblue" }) do
        local side = r.has(name, map:FindFirstChild(name))
        if side then
            local mine = side:FindFirstChild(player.Name) and "  (yours)" or ""
            local values = count(side, function(d) return d.Parent == side and d:IsA("BoolValue") end)
            r.w(("    %d players, %d BoolValue%s"):format(#side:GetChildren(), values, mine))
        end
    end
end
check("Castle Clash", teams)
check("Flintlock Fight", teams)
check("Freeze Affray", function(r, map)
    teams(r, map)
    r.w("    a frozen player's value turns false")
end)
check("Juggernaut", function(r)
    local frame = path(player:FindFirstChildOfClass("PlayerGui"), "JugHealthGUI", "Frame")
    local label, health = frame and frame:FindFirstChild("Label"), frame and frame:FindFirstChild("Health")
    r.has("PlayerGui.JugHealthGUI.Frame.Label" .. (label and describe(label) or ""), label)
    r.has("PlayerGui.JugHealthGUI.Frame.Health" .. (health and describe(health) or ""), health)
end)
check("Lane Jumping", function(r, map)
    local spawns = r.has("carspawns", map:FindFirstChild("carspawns"))
    if spawns then r.w("    cars now: " .. count(spawns, function(d) return d.Parent == spawns end)) end
    local goal = path(map, "Goal", "Goal")
    r.has("Goal.Goal" .. (goal and ("  " .. far(goal)) or ""), goal)
end)
check("Train Trouble", function(r, map)
    -- the posts come and go during the round (leftpost / rightpost): watched in the timeline
    for _, name in ipairs({ "leftpost", "rightpost" }) do
        r.w(("    %s now: %d"):format(name, count(map, function(d) return d.Parent == map and d.Name == name end)))
    end
    local Lighting = game:GetService("Lighting")
    r.w(("    fog %d - %d, atmospheres: %d"):format(math.floor(Lighting.FogStart), math.floor(Lighting.FogEnd),
        count(Lighting, function(d) return d:IsA("Atmosphere") end)))
end)
check("Undead Aboard", function(r, map)
    local zombies = count(map, function(d) return d.Parent == map and d.Name == "Hostile" end)
    r.has("Hostile models: " .. zombies, zombies > 0)
    local zombie = map:FindFirstChild("Hostile")
    if zombie then
        r.has("Hostile.Humanoid", zombie:FindFirstChildOfClass("Humanoid"))
        r.has("Hostile.HumanoidRootPart", zombie:FindFirstChild("HumanoidRootPart"))
        r.has("Hostile.LowerTorso.Root", path(zombie, "LowerTorso", "Root"))
    end
end)
check("Pivot Paintings", function(r, map)
    local areas = r.has("Areas", map:FindFirstChild("Areas"))
    local nearest, best = nil, math.huge
    for _, area in ipairs(areas and areas:GetChildren() or {}) do
        local distance = tonumber((far(area):match("^%d+"))) or math.huge
        if distance < best then nearest, best = area, distance end
    end
    local tiles = nearest and path(nearest, "D2", "Tiles")
    r.has("your area's D2.Tiles" .. (nearest and ("  (area " .. nearest.Name .. ", " .. far(nearest) .. ")") or ""), tiles)
    for i, tile in ipairs(tiles and tiles:GetChildren() or {}) do
        if i > 4 then r.w("    ... " .. (#tiles:GetChildren() - 4) .. " more tiles") break end
        local turns = tile:FindFirstChild("rotations", true)
        r.w(("    %s  rotations%s  ClickDetector %s"):format(tile.Name, turns and describe(turns) or " MISSING",
            tile:FindFirstChildOfClass("ClickDetector") and "ok" or "MISSING"))
    end
end)
check("Nudge and Budge", function(r, map)
    r.has("running" .. describe(map:FindFirstChild("running") or map), map:FindFirstChild("running"))
    local bar = path(player:FindFirstChildOfClass("PlayerGui"), "BarGui")
    r.has("PlayerGui.BarGui", bar)
    for _, side in ipairs({ "Left", "Right" }) do
        r.has("BarGui ... " .. side, bar and bar:FindFirstChild(side, true))
    end
end)

-- a line as compared between rounds: its seconds, counts and numbers left out, so a timer or a count isn't "new"
local function shape(line)
    return (line:gsub("^%s*[%d%.]+ s  ", ""):gsub(" %(x%d+%)$", ""):gsub("%d+%.?%d*", "#"))
end

-- A game without a helper, as much as helps to make one: the map's tree, how many of each class, every value in it,
-- its scripts, what you can touch, click or use, and what the game itself marks (highlights, boxes, labels, texts).
local function survey(r, map)
    local function rel(object) return object:GetFullName():sub(#map:GetFullName() + 2) end
    -- lines alike but for their numbers (a hundred tiles, "Tiles.1,2.Bomb.range = 1") written once, the first of
    -- them with how many
    local function list(title, items, limit)
        local unique, first, counts = {}, {}, {}
        for _, item in ipairs(items) do
            local kind = shape(item)
            if not counts[kind] then
                table.insert(unique, kind)
                first[kind] = item
            end
            counts[kind] = (counts[kind] or 0) + 1
        end
        r.w(title .. " (" .. #items .. ")")
        for i, kind in ipairs(unique) do
            if i > limit then r.w("    ... " .. (#unique - limit) .. " more") break end
            r.w("    " .. first[kind] .. (counts[kind] > 1 and (" (x" .. counts[kind] .. ")") or ""))
        end
    end
    r.tree(map, 3, 8)
    local classes, values, scripts, touch, marks = {}, {}, {}, {}, {}
    for _, d in ipairs(map:GetDescendants()) do
        classes[d.ClassName] = (classes[d.ClassName] or 0) + 1
        if d:IsA("ValueBase") then table.insert(values, rel(d) .. describe(d))
        elseif d:IsA("LuaSourceContainer") then table.insert(scripts, rel(d) .. " (" .. d.ClassName .. ")")
        elseif d:IsA("ProximityPrompt") then table.insert(touch, rel(d) .. " prompt \"" .. d.ActionText .. "\"")
        elseif d:IsA("ClickDetector") then table.insert(touch, rel(d) .. " click")
        elseif d:IsA("TouchTransmitter") then table.insert(touch, rel(d.Parent) .. " touch")
        elseif d:IsA("Highlight") or d:IsA("SelectionBox") or d:IsA("BillboardGui") then table.insert(marks, rel(d) .. " (" .. d.ClassName .. ")")
        elseif d:IsA("TextLabel") and d.Text ~= "" then table.insert(marks, rel(d) .. " = \"" .. d.Text .. "\"") end
    end
    local counted = {}
    for class, n in pairs(classes) do table.insert(counted, { class, n }) end
    table.sort(counted, function(a, b) return a[2] > b[2] end)
    local top = {}
    for i = 1, math.min(10, #counted) do table.insert(top, counted[i][1] .. " " .. counted[i][2]) end
    r.w("classes: " .. table.concat(top, ", "))
    list("values", values, 40)
    list("scripts", scripts, 30)
    list("touch / click / prompt", touch, 30)
    list("marks and texts", marks, 30)
end

-- Every minigame of the game, by category, from its own list (ReplicatedStorage.MinigameCategories). The ones
-- QustahMinigames has a helper for (checks) are not spied on their own: the rest, targets, are.
local categories = {} -- game -> category
local targets = {}
do
    local ok, module = pcall(function()
        return require(game:GetService("ReplicatedStorage"):WaitForChild("MinigameCategories", 10))
    end)
    local list = ok and type(module) == "table" and module.MinigamesList
    if type(list) == "table" then
        local names = {}
        for category, games in pairs(list) do
            for _, name in ipairs(games) do
                categories[name] = category
                table.insert(names, name)
            end
        end
        table.sort(names, function(a, b)
            if categories[a] ~= categories[b] then return categories[a] < categories[b] end
            return a < b
        end)
        for _, name in ipairs(names) do if not checks[name] then table.insert(targets, name) end end
    end
end

-- names joined, the repeated ones once with how many: "Part (x3), Tool"
local function joined(names)
    local unique, counts = {}, {}
    for _, name in ipairs(names) do
        if not counts[name] then table.insert(unique, name) end
        counts[name] = (counts[name] or 0) + 1
    end
    for i, name in ipairs(unique) do
        if counts[name] > 1 then unique[i] = name .. " (x" .. counts[name] .. ")" end
    end
    return table.concat(unique, ", ")
end

-- one report for a game (the map is workspace[name])
local function build(name)
    local r = writer()
    local vals = workspace:FindFirstChild("WorkspaceVals")
    r.w("== " .. name .. "  " .. os.date("%Y-%m-%d %H:%M"))
    for _, key in ipairs({ "mname", "roundon", "roundended", "teamGame" }) do
        local object = vals and vals:FindFirstChild(key)
        r.w("WorkspaceVals." .. key .. (object and describe(object) or " MISSING"))
    end
    r.w("player.inround" .. (player:FindFirstChild("inround") and describe(player.inround) or " MISSING"))
    local map = workspace:FindFirstChild(name)
    if not map then
        r.w("  MISSING workspace[\"" .. name .. "\"]")
    elseif checks[name] then
        r.w("map " .. map.ClassName .. ", you're " .. far(map) .. " from it")
        local ok, err = pcall(checks[name], r, map)
        if not ok then r.w("  MISSING (spy error) " .. tostring(err)) end
    else
        r.w("no helper for this game yet - map " .. map.ClassName .. ", you're " .. far(map) .. " from it")
        survey(r, map)
    end
    -- what you carry: the things a game puts in your character or on your screen
    local carried = {}
    for _, child in ipairs(player.Character and player.Character:GetChildren() or {}) do
        if not child:IsA("Accessory") and not child:IsA("BasePart") then table.insert(carried, child.Name) end
    end
    r.w("your character: " .. joined(carried))
    local screens = {}
    for _, gui in ipairs(player:FindFirstChildOfClass("PlayerGui") and player.PlayerGui:GetChildren() or {}) do
        if not gui.Name:match("^Qustah") then table.insert(screens, gui.Name) end
    end
    r.w("PlayerGui: " .. joined(screens))
    return r.lines
end

----- Saved reports -----
-- QustahSpy/spied.json: game -> { time, report, timeline, rounds }. A game is spied every round; after its first one only
-- what is new joins its report and timeline. Every game also has its own QustahSpy/<game>.txt, the report with its
-- timeline, to open from the executor's workspace folder.

local saveFile = "QustahSpy/spied.json"
local spied = {}
pcall(function()
    if isfile and isfile(saveFile) then
        local data = HttpService:JSONDecode(readfile(saveFile))
        if type(data) == "table" then spied = data end
    end
end)
local function fileOf(name) return "QustahSpy/" .. name:gsub("[^%w%-_ ]", "_") .. ".txt" end
-- a game's whole text: its report, then its timeline when it has one
local function fullText(name)
    local saved = spied[name]
    if not saved then return nil end
    if saved.timeline and saved.timeline ~= "" then return saved.report .. "\n-- timeline --\n" .. saved.timeline end
    return saved.report
end
local function save(name)
    pcall(function()
        if makefolder and isfolder and not isfolder("QustahSpy") then makefolder("QustahSpy") end
        writefile(saveFile, HttpService:JSONEncode(spied))
        if name and spied[name] then writefile(fileOf(name), fullText(name)) end
    end)
end
local function lines(text)
    local list = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do table.insert(list, line) end
    return list
end
-- the lines of `fresh` not already somewhere in the text `known`
local function newOnly(known, fresh)
    local seen, out = {}, {}
    for _, line in ipairs(lines(known)) do seen[shape(line)] = true end
    for _, line in ipairs(fresh) do
        local key = shape(line)
        if not seen[key] then
            seen[key] = true
            table.insert(out, line)
        end
    end
    return out
end
local function copy(text)
    if setclipboard then return pcall(setclipboard, text) end
    return false
end

----- Timeline -----
-- While you are in a round: what is added to and taken from the map (only the top object, not each of its parts), the
-- values in it and on you that change, and what lands in your character or on your screen, each with the seconds since
-- the round started. Detailed adds, only reading: parts changing how they look or collide, the map's remotes firing to
-- you and the game's screen texts changing. Things that repeat are counted, not written again, so there is no line cap.
-- Kept with the report when the game was spied in that round.

-- games looked at again while the round runs (what is only there mid round): probe(name, fn(write, map, alive)),
-- write(key, text) puts a line in the timeline, alive() is false once the round's timeline is over
local probes = {}
local function probe(name, fn) probes[name] = fn end

probe("Rampant Rhythms", function(write, map, alive)
    -- the auto rhythm needs: which cubicle is yours once lit, and where the notes are and how they move near it
    local running = map:FindFirstChild("running")
    local waited = 0
    while alive() and waited < 30 and not (running and running.Value) do
        task.wait(0.5)
        waited += 0.5
    end
    task.wait(3)
    if not alive() then return end
    local yours
    for _, cubicle in ipairs(map:GetChildren()) do
        local subtle = path(cubicle, "Base1", "SubtleGuide")
        if subtle and subtle.Enabled then yours = cubicle end
    end
    write("rr cubicle", "probe: your cubicle " .. (yours and (yours.Name .. " " .. far(yours)) or "not lit"))
    if not yours then return end
    local bases = {}
    for lane = 1, 4 do bases[lane] = yours:FindFirstChild("Base" .. lane) end
    -- every visible n1-n4 part anywhere in the map, sampled five times a quarter second apart
    local last = {}
    for sample = 1, 5 do
        local seen, lines = 0, {}
        for _, d in ipairs(map:GetDescendants()) do
            local lane = d:IsA("BasePart") and tonumber(d.Name:match("^n(%d)$"))
            if lane and d.Transparency < 0.5 and bases[lane] then
                seen += 1
                local offset = d.Position - bases[lane].Position
                local moved = last[d] and (d.Position - last[d]).Magnitude or 0
                last[d] = d.Position
                if #lines < 4 then
                    table.insert(lines, ("%s in %s: %.1f st from Base%d (offset %.0f, %.0f, %.0f), moved %.1f"):format(d.Name,
                        d.Parent.Name, offset.Magnitude, lane, offset.X, offset.Y, offset.Z, moved))
                end
            end
        end
        write("rr sample " .. sample, ("probe %d: %d notes shown. %s"):format(sample, seen, table.concat(lines, " | ")))
        task.wait(0.25)
        if not alive() then return end
    end
    for lane, base in ipairs(bases) do
        local shows = {}
        for _, d in ipairs(base:GetDescendants()) do
            if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then table.insert(shows, "\"" .. d.Text .. "\"") end
        end
        write("rr base " .. lane, ("probe: Base%d at %s shows %s"):format(lane, tostring(base.Position),
            #shows > 0 and table.concat(shows, " ") or "no text"))
    end
end)

probe("Big Bomb Boom", function(write, map, alive)
    -- is the real detonator any different: each one's attributes and what it is made of, once someone picks
    task.wait(12)
    if not alive() then return end
    for _, room in ipairs(map:GetChildren()) do
        local ds = room:FindFirstChild("Ds")
        for _, d in ipairs(ds and ds:GetChildren() or {}) do
            local attributes = {}
            for key, value in pairs(d:GetAttributes()) do table.insert(attributes, key .. "=" .. tostring(value)) end
            local classes, parts = {}, 0
            for _, part in ipairs(d:GetDescendants()) do
                classes[part.ClassName] = (classes[part.ClassName] or 0) + 1
                if part:IsA("BasePart") then parts += 1 end
            end
            local list = {}
            for class, n in pairs(classes) do table.insert(list, class .. " " .. n) end
            table.sort(list)
            write("bbb " .. room.Name .. d.Name, ("probe: %s.Ds.%s attributes {%s} made of %s"):format(room.Name, d.Name,
                table.concat(attributes, ", "), table.concat(list, ", ")))
        end
    end
end)

local settings = { mode = "Auto", delay = 5, helpers = false, detailed = true, running = true }
local timeline = { links = {}, events = {}, id = 0 }
local function stopTimeline()
    for _, link in ipairs(timeline.links) do link:Disconnect() end
    timeline.links, timeline.name = {}, nil
    -- a new id ends the part scan
    timeline.id += 1
end
local function note(key, text)
    local seen = timeline.seen[key]
    if seen then
        seen.count += 1
        return
    end
    local event = { at = os.clock() - timeline.start, text = text or key, count = 1 }
    timeline.seen[key] = event
    table.insert(timeline.events, event)
end
local function rel(object, root)
    local ok, full = pcall(function() return object:GetFullName() end)
    if not ok then return object.Name end
    local prefix = root:GetFullName() .. "."
    return full:sub(1, #prefix) == prefix and full:sub(#prefix + 1) or full
end
-- a value or a text changing all the time (a timer): its first three changes, then a count
local function watchChanges(object, property, label)
    local changes = 0
    table.insert(timeline.links, object:GetPropertyChangedSignal(property):Connect(function()
        changes += 1
        local where = label()
        if changes <= 3 then note(where .. "#" .. changes, where .. " = " .. tostring(object[property]))
        else note(where .. "#more", where .. " kept changing") end
    end))
end
-- a text changing (a game's message): each different one written once, the ones only a number apart ("in 9 seconds",
-- "in 8 seconds") counted as one; past 20 different ones, a count
local function watchTexts(object, property, label)
    local kinds, count = {}, 0
    table.insert(timeline.links, object:GetPropertyChangedSignal(property):Connect(function()
        local value = tostring(object[property])
        local kind = shape(value)
        local where = label()
        if not kinds[kind] then
            kinds[kind] = true
            count += 1
        end
        if count <= 20 then note(where .. "=" .. kind, where .. " = " .. value)
        else note(where .. "#more", where .. " kept changing") end
    end))
end
-- the game's screens and values that are the same in every game (the lobby's timers, pass, shop, leaderboards,
-- level, music; your position and the like): left out of the timeline
local lobbyScreens = { "FrontGui", "GameGui.Objectives", "GameGui.LevelProgression", "GameGui.shopbutton",
    "GameGui.settingsbutton", "GameGui.winsneeded", "QuestMarkers", "MenuGui" }
local lobbyValues = { rnum = true, lastpos = true, hidechat = true, hideleaderboard = true, hidebackpack = true }
local function rgb(color)
    return ("%d,%d,%d"):format(math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
end
-- how a part looks and collides, to compare between scans
local looks = {
    { "Transparency", function(part) return ("%g"):format(math.floor(part.Transparency * 10 + 0.5) / 10) end },
    { "CanCollide", function(part) return part.CanCollide end },
    { "Color", function(part) return rgb(part.Color) end },
}
-- Detailed: every 0.5 s (2 s on a map of over 2500 parts) the map's parts (at most 8000) are compared with the last
-- scan, 400 a frame so the game
-- doesn't hitch; the map's remotes firing to you are counted
local function watchDetails(map)
    local id = timeline.id
    local function watchRemote(object)
        if not object:IsA("RemoteEvent") then return end
        table.insert(timeline.links, object.OnClientEvent:Connect(function(...)
            local where = rel(object, map)
            note("remote " .. where, "remote " .. where .. " fired (" .. select("#", ...) .. " args)")
        end))
    end
    for _, object in ipairs(map:GetDescendants()) do watchRemote(object) end
    table.insert(timeline.links, map.DescendantAdded:Connect(watchRemote))
    task.spawn(function()
        local known = setmetatable({}, { __mode = "k" })
        -- (a part changing all the time, a rainbow: its first three changes of each, then a count)
        local changes = setmetatable({}, { __mode = "k" })
        while timeline.id == id do
            local parts = {}
            for _, object in ipairs(map:GetDescendants()) do
                if object:IsA("BasePart") then
                    table.insert(parts, object)
                    if #parts >= 8000 then break end
                end
            end
            for i, part in ipairs(parts) do
                if timeline.id ~= id then return end
                local now = {}
                for k, look in ipairs(looks) do now[k] = look[2](part) end
                local was = known[part]
                if was then
                    for k, look in ipairs(looks) do
                        if was[k] ~= now[k] then
                            local where = rel(part, map)
                            changes[part] = changes[part] or {}
                            local count = (changes[part][k] or 0) + 1
                            changes[part][k] = count
                            if count <= 3 then
                                local change = look[1] .. " " .. tostring(was[k]) .. " -> " .. tostring(now[k])
                                note(where .. ": " .. change, where .. ": " .. change)
                            else
                                note(where .. ": " .. look[1] .. "#more", where .. ": " .. look[1] .. " kept changing")
                            end
                        end
                    end
                end
                known[part] = now
                if i % 400 == 0 then task.wait() end
            end
            task.wait(#parts > 2500 and 2 or 0.5)
        end
    end)
end
local function startTimeline(name)
    stopTimeline()
    timeline.name, timeline.start, timeline.events, timeline.seen = name, os.clock(), {}, {}
    local links = timeline.links
    local map = workspace:FindFirstChild(name)
    if probes[name] and map then
        local id = timeline.id
        local function alive() return timeline.id == id end
        task.spawn(function()
            local ok, err = pcall(probes[name], function(key, text) if alive() then note(key, text) end end, map, alive)
            if not ok and alive() then note("probe error", "probe failed: " .. tostring(err)) end
        end)
    end
    -- a value's changes; Detailed: a mark (a "!" over a part, a glow, a beam, sparks) switched on or off
    local function watchValue(object, map)
        if object:IsA("ValueBase") then
            watchChanges(object, "Value", function() return rel(object, map) end)
        elseif settings.detailed and (object:IsA("BillboardGui") or object:IsA("SurfaceGui") or object:IsA("Highlight")
            or object:IsA("Beam") or object:IsA("ParticleEmitter")) then
            watchChanges(object, "Enabled", function() return rel(object, map) .. ".Enabled" end)
        end
    end
    -- an object added or taken with its parts: only the object written, its parts (same moment) left out
    local fresh = setmetatable({}, { __mode = "k" })
    local alike = {} -- how many added / taken objects of each shape
    local function top(object)
        local now = os.clock()
        local parent = object.Parent
        local skip = parent and fresh[parent] and now - fresh[parent] < 1
        fresh[object] = now
        return not skip
    end
    local function watchMap(map)
        for _, object in ipairs(map:GetDescendants()) do watchValue(object, map) end
        table.insert(links, map.DescendantAdded:Connect(function(object)
            if top(object) then
                local where = rel(object, map)
                -- alike but for numbers (a stream of bullets "shells.x : 63", ": 64"): three written, the rest counted
                local key, kind = "+" .. where, "+" .. shape(where) .. object.ClassName
                if timeline.seen[key] or (alike[kind] or 0) < 3 then
                    if not timeline.seen[key] then alike[kind] = (alike[kind] or 0) + 1 end
                    note(key, "+ " .. where .. " (" .. object.ClassName .. ")")
                else
                    note(kind, "+ " .. shape(where) .. " (" .. object.ClassName .. ") more like these")
                end
            end
            watchValue(object, map)
        end))
        table.insert(links, map.DescendantRemoving:Connect(function(object)
            if top(object) then
                local where = rel(object, map)
                local key, kind = "-" .. where, "-" .. shape(where)
                if timeline.seen[key] or (alike[kind] or 0) < 3 then
                    if not timeline.seen[key] then alike[kind] = (alike[kind] or 0) + 1 end
                    note(key, "- " .. where)
                else
                    note(kind, "- " .. shape(where) .. " more like these")
                end
            end
        end))
        if settings.detailed then watchDetails(map) end
    end
    local map = workspace:FindFirstChild(name)
    if map then
        watchMap(map)
    else
        table.insert(links, workspace.ChildAdded:Connect(function(child)
            if child.Name == name and timeline.name == name then
                note("map", "map added")
                watchMap(child)
            end
        end))
    end
    -- the game's values on you (inround, team and the like)
    local function watchMine(object)
        if object:IsA("ValueBase") and not lobbyValues[object.Name] then
            watchChanges(object, "Value", function() return "your " .. object.Name end)
        end
    end
    for _, object in ipairs(player:GetChildren()) do watchMine(object) end
    table.insert(links, player.ChildAdded:Connect(function(object)
        if object:IsA("ValueBase") and not lobbyValues[object.Name] then note("your+" .. object.Name, "your " .. object.Name .. " added = " .. tostring(object.Value)) end
        watchMine(object)
    end))
    -- the keys and buttons you press (how the game is played: a rhythm game's keys), not while you type in a box
    local input = game:GetService("UserInputService")
    table.insert(links, input.InputBegan:Connect(function(event)
        if input:GetFocusedTextBox() then return end
        local kind = event.UserInputType
        if kind == Enum.UserInputType.Keyboard then
            note("key " .. event.KeyCode.Name, "you pressed " .. event.KeyCode.Name)
        elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.Touch then
            note("key " .. kind.Name, "you pressed " .. kind.Name)
        end
    end))
    if player.Character then
        -- something put in your parts to move you (a push, a knockback)
        local movers = { BodyVelocity = true, BodyForce = true, BodyThrust = true, BodyPosition = true, LinearVelocity = true,
            VectorForce = true, AlignPosition = true }
        table.insert(links, player.Character.DescendantAdded:Connect(function(object)
            if movers[object.ClassName] and object.Parent ~= player.Character then
                note("mover " .. object.ClassName, "you pushed: " .. object.ClassName .. " in " .. object.Parent.Name)
            end
        end))
        table.insert(links, player.Character.ChildAdded:Connect(function(child) note("you+" .. child.Name, "you + " .. child.Name .. " (" .. child.ClassName .. ")") end))
        table.insert(links, player.Character.ChildRemoved:Connect(function(child) note("you-" .. child.Name, "you - " .. child.Name) end))
    end
    local screen = player:FindFirstChildOfClass("PlayerGui")
    if screen then
        -- ours, or one of the lobby's screens
        local function ours(object)
            local where = rel(object, screen)
            if where:match("^Qustah") then return true end
            for _, prefix in ipairs(lobbyScreens) do
                if where == prefix or where:sub(1, #prefix + 1) == prefix .. "." then return true end
            end
            return false
        end
        table.insert(links, screen.ChildAdded:Connect(function(child)
            if not ours(child) then note("gui+" .. child.Name, "screen + " .. child.Name) end
        end))
        -- Detailed: the game's texts on your screen (timers, scores, what to do)
        if settings.detailed then
            local function watchText(object)
                if object:IsA("TextLabel") and not ours(object) then
                    watchTexts(object, "Text", function() return "screen " .. rel(object, screen) end)
                end
            end
            for _, object in ipairs(screen:GetDescendants()) do watchText(object) end
            table.insert(links, screen.DescendantAdded:Connect(watchText))
        end
    end
end
local function timelineText()
    local out = {}
    for _, event in ipairs(timeline.events) do
        table.insert(out, ("%5.1f s  %s%s"):format(event.at, event.text, event.count > 1 and (" (x" .. event.count .. ")") or ""))
    end
    if #out == 0 then table.insert(out, "(nothing changed)") end
    return table.concat(out, "\n")
end

----- Window -----

local Window
Window = Lib:CreateWindow({
    Title = "Qustāh",
    Version = "Spy",
    Folder = "QustahSpy",
    Size = Vector2.new(600, 460),
    DockSide = "Side",
    PageTabs = "Sidebar",
    Blur = true,
    BlurSize = 20,
    Texture = "Lines",
    EdgeGradient = false,
    BackgroundTransparency = 0.05,
    ToggleKey = Enum.KeyCode.KeypadSeven,
    ResetButtons = false,
    OnClose = function()
        settings.running = false
        stopTimeline()
        if env.QustahSpy == Window then env.QustahSpy = nil end
    end,
})
env.QustahSpy = Window

local spyTab = Window:Tab({ Title = "Spy" })
local livePage = spyTab:Page("Live", { Compact = true })
local consolePage = spyTab:Page("Console", { Compact = true })
local gamesPage = spyTab:Page("Games", { Compact = true })

local live = livePage:Card({ Title = "Round", Side = "Left" })
local liveText = live:HeaderText({ Text = "Lobby" })
local gameRow = live:Info({ Title = "Game", Value = "-" })
local roundRow = live:Info({ Title = "Round", Value = "-" })
local youRow = live:Info({ Title = "You", Value = "-" })
local stateRow = live:Info({ Title = "Spy", Value = "-" })
-- the seconds waited of the delay, while a new game waits to be spied; full once it is
local countdown = live:Progress({ Title = "Spying in", Value = 0, Max = settings.delay, Suffix = "s" })
-- the rounds you played, newest first: the game, how long, what Spy did
live:Divider({ Title = "Last rounds" })
local history = {}
local recentTable = live:Table({ Height = 130, Columns = { "Game", { Title = "Length", Width = 0.18, Align = "Right" }, { Title = "Spy", Width = 0.36 } },
    Items = {} })

local console = consolePage:Card({ Title = "Reports", Wide = true })
local log
-- Every line shown, so the filter can show them again: All, only the MISSING ones, or only the timelines (a game's
-- title line stays in every view, to tell whose lines they are)
local shown, filter = {}, "All"
local function passes(entry)
    return filter == "All" or entry.title or (filter == "Missing" and entry.missing) or (filter == "Timeline" and entry.timeline)
end
local function append(entry) if passes(entry) then log:Append(entry.text, entry.level) end end
console:Segment({ Title = "Show", Flag = "show", Items = { "All", "Missing", "Timeline" }, Default = "All",
    Callback = function(value)
        filter = value
        if not log then return end
        log:Clear()
        for _, entry in ipairs(shown) do append(entry) end
    end })
log = console:Console({ Title = "Console", Height = 300, MaxLines = 3000, Time = false })

-- text into the console, a line each: "ok" green, "MISSING" red, the title lines orange
local function show(text)
    local inTimeline = false
    for _, line in ipairs(type(text) == "table" and text or lines(text)) do
        local title = line:match("^== ") ~= nil
        if line:match("^%-%- timeline") then inTimeline = true end
        local entry = {
            text = line, title = title, missing = line:find("MISSING", 1, true) ~= nil, timeline = inTimeline,
            level = line:find("MISSING", 1, true) and "error" or (line:match("^%s*ok ") and "success")
                or ((title or line:match("^%-%- timeline")) and "warning") or "info",
        }
        table.insert(shown, entry)
        append(entry)
    end
    if #shown > 3000 then for _ = 1, #shown - 3000 do table.remove(shown, 1) end end
end

-- the games table: every game the hub knows, then the other ones spied
local board = gamesPage:Card({ Title = "Games", Wide = true })
local boardText = board:HeaderText({ Text = "" })
local table_, progress
-- the games to spy: every minigame without a helper, and with "Helper games" on the ones with one too
local function wanted()
    if not settings.helpers then return targets end
    local list = {}
    for _, name in ipairs(targets) do table.insert(list, name) end
    for _, name in ipairs(order) do table.insert(list, name) end
    return list
end
-- the games to spy, then the other ones spied by hand
local function rows()
    local list, seen = {}, {}
    local function add(name)
        if seen[name] then return end
        seen[name] = true
        local saved = spied[name]
        local status = saved and ("Spied" .. ((saved.rounds or 1) > 1 and (" x" .. saved.rounds) or "")) or "Not yet"
        if checks[name] then status = status .. " (has helper)" end
        table.insert(list, { name, categories[name] or "?", status, saved and saved.time or "" })
    end
    for _, name in ipairs(wanted()) do add(name) end
    for name in pairs(spied) do add(name) end
    return list
end
local function refreshBoard()
    local list, done = wanted(), 0
    for _, name in ipairs(list) do if spied[name] then done += 1 end end
    table_:SetItems(rows())
    boardText:Set(#targets > 0 and (done .. " / " .. #list .. " spied") or "Da game's list not found")
    boardText:SetColor(#targets > 0 and "muted" or "warning")
    if progress then
        progress:SetMax(math.max(#list, 1))
        progress:Set(done)
    end
end
table_ = board:Table({ Title = "Click a spied game: its report in da console, copied", Height = 300, Search = true,
    Columns = { "Game", { Title = "Category", Width = 0.18 }, { Title = "Status", Width = 0.24 }, { Title = "When", Width = 0.24 } },
    Items = {},
    OnRowClick = function(row)
        local text = fullText(row[1])
        if not text then return end
        show(text)
        copy(text)
        Window:Toast({ Text = row[1] .. " · report copied", Color = "success" })
        consolePage:Select()
    end,
})

-- spying one game: its report built, kept (its timeline comes when the round ends) and shown. A game spied before
-- gets only what is new, under the round it showed up in.
local round = { name = nil, start = 0, spied = false, asked = false, approved = false, first = false, fresh = 0, stopped = false }
local function spy(name, why)
    local report = build(name)
    local saved, stamp = spied[name], os.date("%Y-%m-%d %H:%M")
    local again = round.name == name and round.spied
    if round.name == name then round.spied = true end
    if not saved then
        spied[name] = { time = stamp, report = table.concat(report, "\n"), rounds = 1 }
        if round.name == name then round.first = true end
        show(report)
    else
        if not again then saved.rounds = (saved.rounds or 1) + 1 end
        saved.time = stamp
        local fresh = newOnly(saved.report, report)
        if round.name == name then round.fresh += #fresh end
        local title = "== " .. name .. " - round " .. saved.rounds
        if #fresh > 0 then
            local head = ("-- new in round %d (%s) --"):format(saved.rounds, stamp)
            saved.report = saved.report .. "\n" .. head .. "\n" .. table.concat(fresh, "\n")
            show(title .. "\n" .. head .. "\n" .. table.concat(fresh, "\n"))
        else
            show(title .. ": nothing new")
        end
    end
    save(name)
    refreshBoard()
    Window:Toast({ Text = name .. " · spied" .. (why and (" (" .. why .. ")") or ""), Color = "success" })
end

-- the round's timeline into its game's report: all of it the first time, after that only its new lines
local function keepTimeline()
    local name = round.name
    local saved = name and spied[name]
    if not (round.spied and saved) then return end
    local text = timelineText()
    if not saved.timeline or saved.timeline == "" or saved.timeline == "(nothing changed)" then
        saved.timeline = text
        show("== " .. name .. " - timeline\n-- timeline --\n" .. text)
    elseif text ~= "(nothing changed)" then
        local fresh = newOnly(saved.timeline, lines(text))
        round.fresh += #fresh
        if #fresh > 0 then
            local head = "-- round " .. saved.rounds .. " --"
            saved.timeline = saved.timeline .. "\n" .. head .. "\n" .. table.concat(fresh, "\n")
            show("== " .. name .. " - timeline, round " .. saved.rounds .. "\n-- timeline --\n" .. head .. "\n" .. table.concat(fresh, "\n"))
        end
    end
    save(name)
end

local controls = livePage:Card({ Title = "Spy", Side = "Right" })
progress = controls:Progress({ Title = "Games spied", Value = 0, Max = math.max(#targets, 1) })
controls:Segment({ Title = "Mode", Desc = "Every round spied, a new game asked about, or off", Flag = "mode", Items = { "Auto", "Ask", "Off" },
    Default = "Auto", Callback = function(mode) settings.mode = mode end })
controls:Toggle({ Title = "Helper games", Desc = "Da " .. #order .. " wit a helper too, to check dem", Flag = "helpers",
    Callback = function(on)
        settings.helpers = on
        if table_ then refreshBoard() end
    end })
controls:Toggle({ Title = "Detailed", Desc = "Part changes, remotes n screen texts too (only reads)", Flag = "detailed", Default = true,
    Callback = function(on) settings.detailed = on end })
controls:Slider({ Title = "Delay", Desc = "Seconds into da round (things appear late)", Flag = "delay", Min = 1, Max = 20, Default = 5,
    Suffix = " s", Callback = function(value)
        settings.delay = value
        countdown:SetMax(value)
    end })
-- while a round is spied: a green moving stripe with the game and the round's time (the loop shows and names it)
local spyingBar = controls:Progress({ Title = "Spying", Indeterminate = true, Color = "success" })
spyingBar:SetVisible(false)
-- the buttons side by side: Spy now the widest (Stop while spying), Forget all red and asking a second click
local buttons = controls:Row({ Gap = 6, Widths = { 0.44, 0.28, 0.28 } })
local spyButton = buttons:Button({ Title = "Spy now", Style = "Primary", Callback = function()
    local name, roundOn, inRound = roundState()
    if round.spied and not round.stopped and round.name == name then
        -- Stop: the timeline so far is kept, nothing more is written this round
        keepTimeline()
        stopTimeline()
        round.stopped = true
        Window:Toast({ Text = name .. " · spy stopped" })
        return
    end
    if not (name and roundOn and inRound) then
        Window:Toast({ Text = "Spy now works in a round", Color = "warning" })
        return
    end
    if round.stopped then
        round.stopped = false
        startTimeline(name)
    end
    spy(name, "by hand")
end })
buttons:Button({ Title = "Copy all", Style = "Outline", Callback = function()
    local all, seen = {}, {}
    for _, name in ipairs(wanted()) do
        if spied[name] then
            seen[name] = true
            table.insert(all, fullText(name))
        end
    end
    for name in pairs(spied) do if not seen[name] then table.insert(all, fullText(name)) end end
    if #all == 0 then
        Window:Toast({ Text = "Nothing spied yet", Color = "warning" })
        return
    end
    copy(table.concat(all, "\n\n"))
    Window:Toast({ Text = #all .. " reports copied", Color = "success" })
end })
buttons:Button({ Title = "Forget all", Style = "Danger", Confirm = "Sure?", Callback = function()
    for name in pairs(spied) do pcall(function() if delfile and isfile(fileOf(name)) then delfile(fileOf(name)) end end) end
    spied = {}
    save()
    refreshBoard()
    Window:Toast({ Text = "Forgot every game" })
end })

Window:SettingsTab({ Icon = false })
refreshBoard()

----- The round loop -----
-- Twice a second: the Round card; a new round starts its timeline; the game you are in is spied settings.delay seconds
-- into every round (Ask: a new game once you say so); when the round ends, its timeline joins the report.

local function endRound()
    local name = round.name
    if not round.stopped then keepTimeline() end
    local seconds = math.floor(os.clock() - round.start)
    local result = (round.spied and (round.first and "Spied + timeline" or (round.fresh > 0 and "New info" or "Nothing new")))
        or (checks[name] and not settings.helpers and "Has a helper")
        or (settings.mode == "Off" and "Spy off") or (round.asked and "Skipped") or "Too short"
    table.insert(history, 1, { name, ("%d:%02d"):format(seconds // 60, seconds % 60), result })
    if #history > 10 then table.remove(history) end
    recentTable:SetItems(history)
    stopTimeline()
    round.name = nil
end

local function ask(name)
    round.asked = true
    Window:Notify({ Title = name, Content = "A game not spied yet. Spy it?", Duration = 20, Buttons = {
        { Title = "Spy", Callback = function() if round.name == name then round.approved = true end end },
        { Title = "Skip" },
    } })
end

task.spawn(function()
    while settings.running do
        local name, roundOn, inRound = roundState()
        local playing = name and roundOn and inRound
        if round.name and round.name ~= (playing and name or nil) then endRound() end
        if playing and round.name ~= name then
            round.name, round.start, round.spied, round.asked, round.approved = name, os.clock(), false, false, false
            round.first, round.fresh, round.stopped = false, 0, false
            startTimeline(name)
        end
        gameRow:Set(name or "-")
        roundRow:Set(roundOn and "On" or "Off")
        roundRow:SetColor(roundOn and "success" or "muted")
        youRow:Set(inRound and "In round" or "Lobby")
        youRow:SetColor(inRound and "success" or "muted")
        local helper = name and (checks[name] and "" or " · no helper yet") or ""
        local left = math.max(0, math.ceil(round.start + settings.delay - os.clock()))
        if not playing then
            countdown:Set(0)
            liveText:Set(name and roundOn and "Round on · ur not in it" or "Lobby")
            liveText:SetColor("muted")
            stateRow:Set(name and (spied[name] and "Spied" or "Not yet") .. helper or "-")
        elseif round.spied then
            countdown:Set(settings.delay)
            liveText:Set(round.stopped and "In round · spy stopped" or "In round · spied, timeline on")
            liveText:SetColor("success")
            stateRow:Set("Spied " .. spied[name].time .. helper)
        elseif checks[name] and not settings.helpers then
            countdown:Set(0)
            liveText:Set("In round · has a helper")
            liveText:SetColor("muted")
            stateRow:Set("Not spied (has a helper)")
        elseif settings.mode == "Off" then
            countdown:Set(0)
            liveText:Set("In round · spy off")
            liveText:SetColor("muted")
            stateRow:Set("Not yet" .. helper)
        elseif settings.mode == "Ask" and not spied[name] and not round.approved then
            if not round.asked then ask(name) end
            countdown:Set(0)
            liveText:Set("In round · asked")
            liveText:SetColor("warning")
            stateRow:Set("Waiting for u" .. helper)
        else
            countdown:Set(math.clamp(settings.delay - left, 0, settings.delay))
            liveText:Set("In round · spying in " .. left .. " s")
            liveText:SetColor("warning")
            stateRow:Set("Spying soon" .. helper)
            if left <= 0 then spy(name) end
        end
        -- the stripe and Stop while this round is spied
        local running = (playing and round.spied and not round.stopped) == true
        if running then
            local seconds = math.floor(os.clock() - round.start)
            spyingBar:SetTitle(("Spying %s  -  %d:%02d"):format(name, seconds // 60, seconds % 60))
        end
        if running ~= round.showing then
            round.showing = running
            spyingBar:SetVisible(running)
            spyButton:SetTitle(running and "Stop" or "Spy now")
            spyButton:SetStyle(running and "Danger" or "Primary")
        end
        task.wait(0.5)
    end
end)
