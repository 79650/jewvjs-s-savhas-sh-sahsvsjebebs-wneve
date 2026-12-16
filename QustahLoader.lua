-- Qustāh · Loader
-- One script for every game: it looks at the game u are in and runs that game's Qustāh script, the latest one, from
-- this repository (raw GitHub first, jsDelivr when raw fails). A game with no script of its own gets a notice.
-- Games: by universe (game.GameId, the same for every place of a game) or, when only that is known, by place id.

local repo = "https://raw.githubusercontent.com/79650/jewvjs-s-savhas-sh-sahsvsjebebs-wneve/refs/heads/main/"
-- (first match wins: Target Assist's own place comes before the Epic Minigames entry)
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

local entry = gameHere()
if not entry then
	local names = {}
	for _, e in ipairs(games) do names[#names + 1] = e.Name end
	notice("This game isn't supported. Qustāh works in: " .. table.concat(names, ", "))
	return
end
local source, problem = fetch(repo .. entry.Script)
if not source then
	notice(entry.Name .. ": could not download the script (" .. tostring(problem) .. ")")
	return
end
local chunk, compileError = loadstring(source, "=" .. entry.Script)
if not chunk then
	notice(entry.Name .. ": the script does not compile (" .. tostring(compileError) .. ")")
	return
end
local ran, runError = pcall(chunk)
if not ran then notice(entry.Name .. ": the script stopped with an error (" .. tostring(runError) .. ")") end
