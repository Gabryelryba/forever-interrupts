local stubs = require("wow_stubs")

local function Load(opts)
    local state = stubs.Install(opts)
    local ns = stubs.LoadAddon({})
    return ns, state
end

local function Equal(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: esperado %s, veio %s", label or "valor",
            tostring(expected), tostring(actual)), 2)
    end
end

local function Contains(list, needle, label)
    for _, line in ipairs(list) do
        if tostring(line):find(needle, 1, true) then return end
    end
    error(string.format("%s: nenhuma linha contém %q", label or "lista", needle), 2)
end

local T = {}

T["lê a versão do .toc e expõe o namespace global"] = function()
    local ns = Load()
    Equal(ns.version, "0.1.0", "version")
    Equal(_G.ForeverInterrupts, ns, "global")
end

T["ADDON_LOADED cria as SavedVariables com os padrões"] = function()
    local ns, state = Load()
    local loaded = false
    ns.On("LOADED", function() loaded = true end)
    stubs.FireEvent(state, "ADDON_LOADED", "OutroAddon")
    Equal(ns.db, nil, "ignora outro addon")
    stubs.FireEvent(state, "ADDON_LOADED", "ForeverInterrupts")
    Equal(loaded, true, "LOADED disparado")
    Equal(ForeverInterruptsDB.dbVersion, 1, "dbVersion")
    Equal(ForeverInterruptsDB.debugLog, false, "log desligado")
    Equal(type(ForeverInterruptsChar), "table", "char")
    Equal(state.registered.ADDON_LOADED, nil, "desregistra ADDON_LOADED")
end

T["padrões não sobrescrevem o que já foi salvo"] = function()
    local ns, state = Load({ db = { debugLog = true, log = { "antiga" } } })
    stubs.FireEvent(state, "ADDON_LOADED", "ForeverInterrupts")
    Equal(ns.db.debugLog, true, "debugLog salvo")
    Equal(ns.db.log[1], "antiga", "log salvo")
end

T["PLAYER_LOGIN imprime a versão e dispara READY"] = function()
    local ns, state = Load()
    local ready = false
    ns.On("READY", function() ready = true end)
    stubs.Login(state)
    Equal(ready, true, "READY")
    Contains(state.chat, "v0.1.0 loaded", "chat")
end

T["evento desconhecido não quebra o registro"] = function()
    local ns = Load({ unknownEvents = { FAKE_EVENT = true } })
    Equal(ns.RegisterEvent("FAKE_EVENT", function() end), false, "desconhecido")
    Equal(ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() end), true, "conhecido")
end

T["handler com erro não impede os outros"] = function()
    local ns, state = Load()
    local second = false
    ns.On("X", function() error("boom") end)
    ns.On("X", function() second = true end)
    ns.Fire("X")
    Equal(second, true, "segundo handler")
    Equal(#state.errors, 1, "erro reportado")
end

T["log só grava quando ligado e respeita o limite"] = function()
    local ns, state = Load()
    ns.Log("early", "antes do load")
    stubs.FireEvent(state, "ADDON_LOADED", "ForeverInterrupts")
    Equal(#ns.db.log, 0, "log desligado descarta")
    SlashCmdList.FOREVERINTERRUPTS("log on")
    ns.Log("x", "linha %d", 1)
    Contains(ns.db.log, "[x] linha 1", "log")
    ns.LOG_MAX = 3
    for i = 1, 10 do ns.Log("x", "n%d", i) end
    Equal(#ns.db.log, 3, "limite")
    SlashCmdList.FOREVERINTERRUPTS("log clear")
    Equal(#ns.db.log, 0, "clear")
    SlashCmdList.FOREVERINTERRUPTS("log off")
    ns.Log("x", "depois")
    Equal(#ns.db.log, 1, "off grava só a linha de desligamento")
    Contains(ns.db.log, "[log] disabled", "linha de desligamento")
end

T["/fint sem subcomando conhecido mostra a ajuda"] = function()
    local _, state = Load()
    stubs.Login(state)
    SlashCmdList.FOREVERINTERRUPTS("")
    Contains(state.chat, "commands: /fint", "ajuda")
    Contains(state.chat, "log", "lista o log")
end

return T
