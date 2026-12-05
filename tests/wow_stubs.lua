-- Stubs mínimos da API do WoW para carregar os arquivos do addon fora do jogo.
local M = {}

M.ADDON = "ForeverInterrupts"

-- Reinstala os globais e devolve o estado observável pelos testes.
--
-- opts.units = { [token] = { guid, name, hostile, dead, combat, level,
--     classification, cast = {name, text, icon, startMs, endMs, tradeSkill, castId,
--     notInterruptible, spellId}, channel = {name, text, icon, startMs, endMs,
--     tradeSkill, notInterruptible, spellId} } }
-- opts.missing = { "UnitChannelInfo", ... } remove globais da API.
-- opts.unknownEvents = { EVENT = true } faz RegisterEvent falhar.
function M.Install(opts)
    opts = opts or {}
    local state = { chat = {}, registered = {}, errors = {}, frames = {}, time = 100,
        combat = false, units = opts.units or {}, cleu = nil }

    DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg) table.insert(state.chat, msg) end,
    }

    state.unknownEvents = opts.unknownEvents
    CreateFrame = function(kind, name, parent, template)
        local frame = M.NewWidget(state, kind, parent)
        frame.template = template
        if name then _G[name] = frame end
        table.insert(state.frames, frame)
        return frame
    end
    UIParent = M.NewWidget(state, "Frame")
    GameTooltip = M.NewWidget(state, "GameTooltip")
    C_Timer = { After = function(_, fn) fn() end }
    GetTime = function() return state.time end
    InCombatLockdown = function() return state.combat end
    SlashCmdList = {}

    geterrorhandler = function()
        return function(err) table.insert(state.errors, err) end
    end

    C_AddOns = {
        GetAddOnMetadata = function(_, field)
            return field == "Version" and "0.1.0" or nil
        end,
    }

    ForeverInterruptsDB = opts.db
    ForeverInterruptsChar = opts.char
    _G.ForeverInterrupts = nil

    -- Unidades
    local function U(token) return state.units[token] end
    UnitExists = function(t) return U(t) ~= nil end
    UnitGUID = function(t) return U(t) and U(t).guid end
    UnitName = function(t) return U(t) and U(t).name end
    UnitLevel = function(t) return U(t) and (U(t).level or 60) end
    UnitClassification = function(t) return U(t) and (U(t).classification or "normal") end
    UnitCanAttack = function(_, t) return U(t) ~= nil and U(t).hostile == true end
    UnitIsDead = function(t) return U(t) ~= nil and U(t).dead == true end
    UnitAffectingCombat = function(t) return U(t) ~= nil and U(t).combat ~= false end
    UnitCastingInfo = function(t)
        local c = U(t) and U(t).cast
        if not c then return nil end
        return c.name, c.text, c.icon, c.startMs, c.endMs, c.tradeSkill, c.castId, c.notInterruptible, c.spellId
    end
    UnitChannelInfo = function(t)
        local c = U(t) and U(t).channel
        if not c then return nil end
        return c.name, c.text, c.icon, c.startMs, c.endMs, c.tradeSkill, c.notInterruptible, c.spellId
    end
    UnitThreatSituation = function() return nil end
    C_NamePlate = { GetNamePlates = function() return {} end }
    IsSpellInRange = function() return nil end
    GetSpellCooldown = function() return 0, 0, 1 end
    GetSpellInfo = function(id) return "Spell" .. tostring(id), nil, 136243, 1500, 0, 30, id end
    IsSpellKnown = function() return false end
    CombatLogGetCurrentEventInfo = function()
        if state.cleu then return unpack(state.cleu, 1, state.cleu.n or #state.cleu) end
    end
    COMBATLOG_OBJECT_REACTION_HOSTILE = 0x00000040

    for _, name in ipairs(opts.missing or {}) do _G[name] = nil end

    return state
end

-- Widget falso: aceita qualquer método. Setters comuns guardam o valor, getters
-- devolvem o que foi guardado, e métodos desconhecidos não fazem nada.
local Widget = {}

function Widget:SetScript(name, fn) self.scripts[name] = fn end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function Widget:RegisterEvent(event)
    if self.state.unknownEvents and self.state.unknownEvents[event] then
        error("Attempt to register unknown event \"" .. event .. "\"")
    end
    self.state.registered[event] = true
end
function Widget:UnregisterEvent(event) self.state.registered[event] = nil end
function Widget:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Widget:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Widget:IsShown() return self.shown end
function Widget:SetAttribute(key, value) self.attributes[key] = value end
function Widget:GetAttribute(key) return self.attributes[key] end
function Widget:SetText(text) self.text = text end
function Widget:GetText() return self.text end

local function Noop() end

function M.NewWidget(state, kind, parent)
    local w = { state = state, kind = kind, parent = parent, scripts = {}, attributes = {}, shown = true }
    -- Só nomes de método (com maiúscula) caem no Noop; campos ausentes ficam nil.
    return setmetatable(w, { __index = function(_, key)
        if Widget[key] then return Widget[key] end
        if type(key) == "string" and key:match("^%u") then return Noop end
        return nil
    end })
end

-- Carrega um arquivo do addon como o cliente faz: chunk(addonName, ns).
function M.LoadAddonFile(path, ns)
    local chunk = assert(loadfile(path))
    chunk(M.ADDON, ns)
    return ns
end

-- Carrega os arquivos na ordem do .toc, com o mesmo ns.
function M.LoadAddon(ns)
    ns = ns or {}
    for line in io.lines(M.ADDON .. "/" .. M.ADDON .. ".toc") do
        local file = line:match("^%s*([^#%s][^%s]*%.lua)%s*$")
        if file then M.LoadAddonFile(M.ADDON .. "/" .. file:gsub("\\", "/"), ns) end
    end
    return ns
end

-- Dispara um evento do jogo em todos os frames com OnEvent.
function M.FireEvent(state, event, ...)
    for _, frame in ipairs(state.frames) do
        local handler = frame.scripts.OnEvent
        if handler and state.registered[event] then handler(frame, event, ...) end
    end
end

-- ADDON_LOADED + PLAYER_LOGIN.
function M.Login(state)
    M.FireEvent(state, "ADDON_LOADED", M.ADDON)
    M.FireEvent(state, "PLAYER_LOGIN")
end

-- Avança o relógio e roda os OnUpdate dos frames visíveis.
function M.Advance(state, seconds)
    state.time = state.time + seconds
    for _, frame in ipairs(state.frames) do
        local fn = frame.scripts.OnUpdate
        if fn and frame.shown then fn(frame, seconds) end
    end
end

return M
