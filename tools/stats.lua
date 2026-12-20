-- Qustah usage stats. Bundled into the Luarmor builds only (the plain scripts have no stats and never send anything).
-- Reports: one "start" when the hub is up, a "ping" every few minutes with the features the player switched on, and
-- hub errors. Players are keyed by Roblox UserId; the server adds the country from the connection and never keeps an IP.
-- Every call is protected: a failure here must never reach the hub.
local URL, TOKEN = "@@URL@@", "@@TOKEN@@"
local PING_SECONDS = 300
local MAX_ERRORS = 20 -- per session

local function protected(fn, ...)
    local ok, a = pcall(fn, ...)
    return ok and a or nil
end

-- Window: the hub window (its Flags and Config.Defaults say what the player turned on); info: { Game, Version, Started }
return function(Window, info)
    return protected(function()
        if URL == "" or TOKEN == "" then return nil end
        local Players = game:GetService("Players")
        local HttpService = game:GetService("HttpService")
        local UserInputService = game:GetService("UserInputService")
        local player = Players.LocalPlayer
        local send = (syn and syn.request) or (http and http.request) or http_request or request
        if not player or type(send) ~= "function" then return nil end

        local sessionId = HttpService:GenerateGUID(false):gsub("[^%w]", "")
        local errors = 0

        local function platform()
            local keyboard = UserInputService.KeyboardEnabled
            if UserInputService.TouchEnabled and not keyboard then return "mobile" end
            if UserInputService.GamepadEnabled and not keyboard then return "console" end
            return "pc"
        end
        local function executorName()
            local name = protected(function()
                return (identifyexecutor())
            end)
            return type(name) == "string" and name:sub(1, 24) or "Unknown"
        end
        -- features the player turned on: boolean flags that are on and were not on by default (the ui settings are skipped)
        local function enabledFeatures()
            local list = {}
            protected(function()
                local defaults = Window.Config and Window.Config.Defaults or {}
                for flag, value in pairs(Window.Flags) do
                    if value == true and defaults[flag] ~= true and type(flag) == "string" and flag:sub(1, 3) ~= "ui " then
                        list[#list + 1] = flag
                    end
                end
            end)
            table.sort(list)
            while #list > 24 do list[#list] = nil end
            return list
        end
        local function post(body)
            task.spawn(protected, function()
                body.k, body.uid, body.sid, body.ver = TOKEN, player.UserId, sessionId, info.Version
                send({
                    Url = URL,
                    Method = "POST",
                    Headers = { ["Content-Type"] = "application/json" },
                    Body = HttpService:JSONEncode(body),
                })
            end)
        end

        post({
            t = "start",
            name = player.Name,
            plat = platform(),
            prem = player.MembershipType == Enum.MembershipType.Premium,
            age = player.AccountAge,
            exec = executorName(),
            game = info.Game,
            load = info.Started and (os.clock() - info.Started) or nil,
            feats = enabledFeatures(),
        })
        task.spawn(protected, function()
            while Window.alive ~= false do
                task.wait(PING_SECONDS)
                if Window.alive == false then break end
                post({ t = "ping", feats = enabledFeatures() })
            end
        end)

        -- every hub error goes through Window:ReportError; report it too, then let the original run
        local report = Window.ReportError
        if type(report) == "function" then
            Window.ReportError = function(self, where, message, ...)
                if errors < MAX_ERRORS then
                    errors = errors + 1
                    post({ t = "error", w = tostring(where):sub(1, 40), msg = tostring(message):sub(1, 240) })
                end
                return report(self, where, message, ...)
            end
        end
        return true
    end)
end
