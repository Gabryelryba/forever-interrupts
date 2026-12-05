-- Forever Interrupts: núcleo do addon.
-- Namespace compartilhado, mensagens no chat, eventos (do jogo e internos),
-- SavedVariables com valores padrão e log de depuração.
local addonName, ns = ...

ns.name = addonName

-- Acesso global só para depuração no jogo (/dump ForeverInterrupts.version).
_G.ForeverInterrupts = ns

local function AddonMetadata(field)
    local getter = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return getter and getter(addonName, field) or nil
end

ns.version = AddonMetadata("Version") or "dev"

---------------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------------

local CHAT_PREFIX = "|cffd9534fForever Interrupts|r: "

function ns.Print(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end
    DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. table.concat(parts, " "))
end

function ns.Printf(fmt, ...)
    ns.Print(string.format(fmt, ...))
end

---------------------------------------------------------------------------
-- Chamada protegida: um handler com erro não impede os demais de rodar.
---------------------------------------------------------------------------

local function ReportError(err)
    local handler = geterrorhandler and geterrorhandler()
    if handler then
        handler(err)
    else
        ns.Print("|cffff4040error:|r " .. tostring(err))
    end
end

local function SafeCall(fn, ...)
    local args, count = { ... }, select("#", ...)
    xpcall(function() return fn(unpack(args, 1, count)) end, ReportError)
end
ns.SafeCall = SafeCall

-- Copia a lista antes de iterar, para que um handler possa se registrar ou
-- se remover durante o disparo sem pular ninguém.
local function Snapshot(list)
    local copy = {}
    for i, fn in ipairs(list) do copy[i] = fn end
    return copy
end

local function RemoveFrom(list, fn)
    for i = #list, 1, -1 do
        if list[i] == fn then table.remove(list, i) end
    end
end

---------------------------------------------------------------------------
-- Mensagens internas (ex.: "LOADED", "READY", "CASTS_CHANGED")
---------------------------------------------------------------------------

local listeners = {}

function ns.On(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Off(message, fn)
    if listeners[message] then RemoveFrom(listeners[message], fn) end
end

function ns.Fire(message, ...)
    local list = listeners[message]
    if not list then return end
    for _, fn in ipairs(Snapshot(list)) do
        SafeCall(fn, ...)
    end
end

---------------------------------------------------------------------------
-- Eventos do jogo
---------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

-- Registra fn(event, ...) para um evento do jogo. Retorna false se o cliente
-- não conhece o evento (eventos variam entre versões do cliente).
function ns.RegisterEvent(event, fn)
    if not eventHandlers[event] then
        local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then return false end
        eventHandlers[event] = {}
    end
    table.insert(eventHandlers[event], fn)
    return true
end

function ns.UnregisterEvent(event, fn)
    local list = eventHandlers[event]
    if not list then return end
    RemoveFrom(list, fn)
    if #list == 0 then
        eventHandlers[event] = nil
        eventFrame:UnregisterEvent(event)
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    for _, fn in ipairs(Snapshot(list)) do
        SafeCall(fn, event, ...)
    end
end)

---------------------------------------------------------------------------
-- SavedVariables
---------------------------------------------------------------------------

ns.DB_VERSION = 1

-- Configurações da conta (ForeverInterruptsDB).
ns.ACCOUNT_DEFAULTS = {
    dbVersion = ns.DB_VERSION,
    debugLog = false,          -- /fint log on: grava o log de depuração
    log = {},                  -- linhas do log (as mais recentes, até LOG_MAX)
}

-- Configurações do personagem (ForeverInterruptsChar).
ns.CHAR_DEFAULTS = {}

local function DeepCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = DeepCopy(v) end
    return copy
end

-- Preenche em `target` só as chaves que faltam, sem sobrescrever o que o
-- jogador já salvou.
function ns.ApplyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        local current = target[key]
        if current == nil then
            target[key] = DeepCopy(value)
        elseif type(value) == "table" and type(current) == "table" then
            ns.ApplyDefaults(current, value)
        end
    end
    return target
end

local function InitSavedVariables()
    if type(ForeverInterruptsDB) ~= "table" then ForeverInterruptsDB = {} end
    if type(ForeverInterruptsChar) ~= "table" then ForeverInterruptsChar = {} end
    ns.db = ns.ApplyDefaults(ForeverInterruptsDB, ns.ACCOUNT_DEFAULTS)
    ns.char = ns.ApplyDefaults(ForeverInterruptsChar, ns.CHAR_DEFAULTS)
    ns.db.dbVersion = ns.DB_VERSION
    if type(ns.db.log) ~= "table" then ns.db.log = {} end
    ns.FlushLog()
end

---------------------------------------------------------------------------
-- Log de depuração: fica em ForeverInterruptsDB.log, no arquivo de
-- SavedVariables (WTF\Account\<conta>\SavedVariables\ForeverInterrupts.lua),
-- gravado pelo jogo no /reload ou no logout. Liga com /fint log on.
---------------------------------------------------------------------------

ns.LOG_MAX = 600
local early = {} -- linhas de antes das SavedVariables carregarem

local function Stamp()
    local clock = (date and date("%H:%M:%S")) or ""
    local t = (GetTime and GetTime()) or 0
    return string.format("%s %.2f", clock, t)
end
ns.LogStamp = Stamp

function ns.LogEnabled()
    return ns.db ~= nil and ns.db.debugLog == true
end

local function Append(line)
    local log = ns.db.log
    log[#log + 1] = line
    while #log > ns.LOG_MAX do table.remove(log, 1) end
end

-- ns.Log("casts", "start %s", name). Não faz nada com o log desligado.
function ns.Log(category, fmt, ...)
    if ns.db and not ns.db.debugLog then return end
    local ok, msg = pcall(string.format, tostring(fmt), ...)
    if not ok then msg = tostring(fmt) end
    local line = Stamp() .. " [" .. tostring(category) .. "] " .. msg
    if ns.db then Append(line) else early[#early + 1] = line end
end

-- Linhas de antes do carregamento entram só se o log estiver ligado.
function ns.FlushLog()
    if ns.LogEnabled() then
        for _, line in ipairs(early) do Append(line) end
    end
    early = {}
end

---------------------------------------------------------------------------
-- Utilitários
---------------------------------------------------------------------------

function ns.InCombat()
    return InCombatLockdown ~= nil and InCombatLockdown() == true
end

-- Junta os valores de retorno numa string legível: "a, 1, true, nil".
function ns.Join(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do parts[i] = tostring((select(i, ...))) end
    return table.concat(parts, ", ")
end

---------------------------------------------------------------------------
-- Ciclo de vida
---------------------------------------------------------------------------

local function OnAddonLoaded(event, loadedName)
    if loadedName ~= addonName then return end
    ns.UnregisterEvent(event, OnAddonLoaded)
    InitSavedVariables()
    ns.Fire("LOADED")
end

local function OnPlayerLogin(event)
    ns.UnregisterEvent(event, OnPlayerLogin)
    ns.Printf("v%s loaded. /fint for commands.", ns.version)
    ns.Fire("READY")
end

ns.RegisterEvent("ADDON_LOADED", OnAddonLoaded)
ns.RegisterEvent("PLAYER_LOGIN", OnPlayerLogin)
