-- Qustāh · Loader

local repo = "https://raw.githubusercontent.com/79650/jewvjs-s-savhas-sh-sahsvsjebebs-wneve/refs/heads/main/"
local games = {
	{ Name = "Shindo Life", GameIds = { 1511883870 }, Script = "QustahShindo.lua" },
	{ Name = "Target Assist", PlaceIds = { 12946369250 }, GameIds = { 12946369250 }, Script = "QustahTargetAssist.lua" },
	{ Name = "Epic Minigames", PlaceIds = { 277751860 }, Script = "QustahMinigames.lua" },
}

local StarterGui = game:GetService("StarterGui")
local function notice(text)
	pcall(function() StarterGui:SetCore("SendNotification", { Title = "Qustāh", Text = text, Duration = 8 }) end)
	warn("[Qustāh] " .. text)
end

-- raw GitHub, else jsDelivr (some connections get raw requests reset); ?t= skips the 5-minute cache of raw files
local function mirrorOf(url)
	return (url:gsub("^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/refs/heads/([^/]+)/", "https://cdn.jsdelivr.net/gh/%1/%2@%3/"))
end
local function fetch(url)
	local problems = {}
	for _, source in ipairs({ url, mirrorOf(url) }) do
		local ok, text = pcall(function() return game:HttpGet(source .. "?t=" .. os.time(), true) end)
		if ok and type(text) == "string" and #text > 0 then return text end
		problems[#problems + 1] = (source:match("^https://([^/]+)") or source) .. ": " .. (ok and "empty answer" or tostring(text))
	end
	return nil, table.concat(problems, "; ")
end

local function gameHere()
	for _, entry in ipairs(games) do
		if table.find(entry.GameIds or {}, game.GameId) or table.find(entry.PlaceIds or {}, game.PlaceId) then return entry end
	end
	return nil
end

-- after every teleport the loader runs again (once queued per server), so the next place opens its own script; the
-- scripts' own "re-execute after teleport" stays out of it while this is on (env.QustahLoaderQueued)
local env = (getgenv and getgenv()) or _G
local queue = (syn and syn.queue_on_teleport) or queue_on_teleport or (fluxus and fluxus.queue_on_teleport)
if queue and not env.QustahLoaderQueued then
	local self = repo .. "QustahLoader.lua"
	local code = ('local function get(url) local ok, text = pcall(function() return game:HttpGet(url .. "?t=" .. os.time(), true) end) '
		.. 'if ok and type(text) == "string" and #text > 0 then return text end end\n'
		.. 'if not game:IsLoaded() then game.Loaded:Wait() end\n'
		.. 'local source = get(%q) or get(%q) if source then loadstring(source)() end'):format(self, mirrorOf(self))
	env.QustahLoaderQueued = pcall(queue, code)
end

local entry = gameHere()
if not entry then
	notice("This game isn't supported.")
	return
end
local source, problem = fetch(repo .. entry.Script)
if not source then
	notice(entry.Name .. ": couldn't load the script (" .. tostring(problem) .. ")")
	return
end
local chunk, compileError = loadstring(source, "=" .. entry.Script)
if not chunk then
	notice(entry.Name .. ": the script failed to compile (" .. tostring(compileError) .. ")")
	return
end
local ran, runError = pcall(chunk)
if not ran then notice(entry.Name .. ": the script stopped with an error (" .. tostring(runError) .. ")") end
