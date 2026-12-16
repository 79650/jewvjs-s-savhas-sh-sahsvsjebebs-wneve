-- Qustāh · Loader

-- this file: queued after every teleport, so the next place opens its own script
local selfLink = "https://raw.githubusercontent.com/79650/jewvjs-s-savhas-sh-sahsvsjebebs-wneve/refs/heads/main/QustahLoader.lua"
local luarmor = "https://api.luarmor.net/files/v4/loaders/%s.lua"
local games = {
	{ Name = "Shindo Life", GameIds = { 1511883870 }, Script = "e20e6446b04d9fc65c6ef4794edc13f6" },
	{ Name = "Target Assist", PlaceIds = { 12946369250 }, Script = "dc28369473746902c3daad1d7c03828f" },
	{ Name = "Epic Minigames", PlaceIds = { 277751860 }, Script = "bf61b7b56b2be58038ca8176f714ef44" },
}

local StarterGui = game:GetService("StarterGui")
local function notice(text)
	pcall(function() StarterGui:SetCore("SendNotification", { Title = "Qustāh", Text = text, Duration = 8 }) end)
	warn("[Qustāh] " .. text)
end

-- jsDelivr copy of a raw GitHub file: used when raw fails (some connections get raw requests reset)
local function mirrorOf(url)
	return (url:gsub("^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/refs/heads/([^/]+)/", "https://cdn.jsdelivr.net/gh/%1/%2@%3/"))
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
	local code = ('local function get(url) local ok, text = pcall(function() return game:HttpGet(url .. "?t=" .. os.time(), true) end) '
		.. 'if ok and type(text) == "string" and #text > 0 then return text end end\n'
		.. 'if not game:IsLoaded() then game.Loaded:Wait() end\n'
		.. 'local source = get(%q) or get(%q) if source then loadstring(source)() end'):format(selfLink, mirrorOf(selfLink))
	env.QustahLoaderQueued = pcall(queue, code)
end

local entry = gameHere()
if not entry then
	notice("This game isn't supported.")
	return
end
local fetched, source = pcall(function() return game:HttpGet(luarmor:format(entry.Script), true) end)
if not (fetched and type(source) == "string" and #source > 0) then
	notice(entry.Name .. ": couldn't load the script (" .. tostring(fetched and "empty answer" or source) .. ")")
	return
end
local chunk, compileError = loadstring(source, "=" .. entry.Name)
if not chunk then
	notice(entry.Name .. ": the script failed to compile (" .. tostring(compileError) .. ")")
	return
end
local ran, runError = pcall(chunk)
if not ran then notice(entry.Name .. ": the script stopped with an error (" .. tostring(runError) .. ")") end
