-- Comandos de chat: /fint <subcomando>.
local _, ns = ...

local Commands = {}
ns.Commands = Commands

local handlers = {}

-- Registra um subcomando: /fint <name> [args].
function Commands.Register(name, fn)
    handlers[name] = fn
end

local function PrintHelp()
    local names = {}
    for name in pairs(handlers) do names[#names + 1] = name end
    table.sort(names)
    ns.Print("commands: /fint [" .. table.concat(names, " | ") .. "]")
end

function Commands.Run(msg)
    local name, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    name = (name or ""):lower()
    if name == "" then name = "toggle" end
    local fn = handlers[name]
    if fn then fn(rest) else PrintHelp() end
end

Commands.Register("help", PrintHelp)

-- /fint log on|off|clear|show [n]: log de depuração salvo nas SavedVariables.
Commands.Register("log", function(rest)
    local action, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    action = (action or ""):lower()
    if not ns.db then return end
    if action == "on" then
        ns.db.debugLog = true
        ns.Log("log", "enabled (v%s)", tostring(ns.version))
        ns.Print("debug log on. It is saved on /reload or logout.")
    elseif action == "off" then
        ns.Log("log", "disabled")
        ns.db.debugLog = false
        ns.Print("debug log off.")
    elseif action == "clear" then
        ns.db.log = {}
        ns.Print("debug log cleared.")
    elseif action == "show" then
        local log = ns.db.log or {}
        local n = tonumber(arg) or 15
        for i = math.max(1, #log - n + 1), #log do ns.Print(log[i]) end
        if #log == 0 then ns.Print("debug log is empty.") end
    else
        ns.Printf("debug log is %s, %d lines. Use: /fint log on | off | clear | show [n]",
            ns.LogEnabled() and "on" or "off", #(ns.db.log or {}))
    end
end)

SLASH_FOREVERINTERRUPTS1 = "/fint"
SlashCmdList.FOREVERINTERRUPTS = Commands.Run
