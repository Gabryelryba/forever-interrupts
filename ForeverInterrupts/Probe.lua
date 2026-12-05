-- Sonda da API de casts (/fint probe): por um tempo, registra o que o cliente
-- do Forever expõe sobre os casts dos mobs e, no fim, imprime um resumo que
-- decide a fonte dos casts (unit token ou combat log; decisão 7 do plano).
-- O detalhe fica em ForeverInterruptsDB.probe, gravado no /reload ou logout.
local _, ns = ...

local Probe = {}
ns.Probe = Probe

Probe.DEFAULT_SECONDS = 60
Probe.MAX_SECONDS = 600
Probe.MAX_SAMPLES = 200
Probe.MAX_PLATES = 40
Probe.POLL_INTERVAL = 0.2

-- Funções da API que o addon pretende usar. Caminhos com ponto = tabela.campo.
Probe.API = {
    "UnitCastingInfo", "UnitChannelInfo", "UnitThreatSituation", "UnitDetailedThreatSituation",
    "UnitClassification", "UnitCanAttack", "UnitAffectingCombat",
    "C_NamePlate.GetNamePlates", "C_NamePlate.GetNamePlateForUnit",
    "IsSpellInRange", "C_Spell.IsSpellInRange", "GetSpellCooldown", "C_Spell.GetSpellCooldown",
    "GetSpellInfo", "C_Spell.GetSpellInfo", "IsSpellKnown", "IsPlayerSpell",
    "CombatLogGetCurrentEventInfo", "RegisterUnitWatch", "InCombatLockdown",
}

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "UNIT_SPELLCAST_INTERRUPTIBLE",
}
local OTHER_EVENTS = {
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "COMBAT_LOG_EVENT_UNFILTERED",
}
Probe.EVENTS = {}
for _, e in ipairs(CAST_EVENTS) do Probe.EVENTS[#Probe.EVENTS + 1] = e end
for _, e in ipairs(OTHER_EVENTS) do Probe.EVENTS[#Probe.EVENTS + 1] = e end

local run       -- sonda em andamento (nil quando parada)
local handlers = {}
local ticker    -- frame com OnUpdate: tempo da sonda e leitura periódica dos tokens

local function Has(path)
    local value = _G
    for part in path:gmatch("[^%.]+") do
        if type(value) ~= "table" then return false end
        value = value[part]
    end
    return type(value) == "function"
end

local function Hostile(unit)
    return UnitCanAttack ~= nil and UnitExists ~= nil and UnitExists(unit)
        and UnitCanAttack("player", unit) == true
end

local function Sample(fmt, ...)
    if not run then return end
    local ok, line = pcall(string.format, fmt, ...)
    if not ok then line = tostring(fmt) end
    line = string.format("%.1f ", run.elapsed) .. line
    if #run.samples < Probe.MAX_SAMPLES then
        run.samples[#run.samples + 1] = line
    else
        run.stats.droppedSamples = run.stats.droppedSamples + 1
    end
    ns.Log("probe", "%s", line)
end

local function Count(key, n)
    run.stats[key] = (run.stats[key] or 0) + (n or 1)
end

-- Registra o campo notInterruptible: 8º retorno de UnitCastingInfo,
-- 7º de UnitChannelInfo.
local function CountInterruptible(value)
    if value == true then Count("niTrue")
    elseif value == false then Count("niFalse")
    else Count("niOther") end
end

-- Lê o cast atual de um token. Devolve "cast"/"channel", o nome, o início e os retornos em texto.
local function ReadCast(unit)
    if UnitCastingInfo then
        local r = { pcall(UnitCastingInfo, unit) }
        if r[1] and r[2] then
            return "cast", r[2], r[5], ns.Join(unpack(r, 2, 10)), r[9]
        end
    end
    if UnitChannelInfo then
        local r = { pcall(UnitChannelInfo, unit) }
        if r[1] and r[2] then
            return "channel", r[2], r[5], ns.Join(unpack(r, 2, 9)), r[8]
        end
    end
    return nil
end

local function UnitLabel(unit)
    local name = UnitName and UnitName(unit) or "?"
    local class = UnitClassification and UnitClassification(unit) or "?"
    return string.format("%s [%s]", tostring(name), tostring(class))
end

---------------------------------------------------------------------------
-- Eventos
---------------------------------------------------------------------------

local function OnCastEvent(event, unit, ...)
    if not run or unit == "player" then return end
    if not Hostile(unit) then
        Count("friendlyCastEvents")
        return
    end
    run.tokens[unit:gsub("%d+$", "N")] = true
    local args = ns.Join(...)
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        Count("hostileStarts")
        local kind, name, _, returns, ni = ReadCast(unit)
        if kind then
            Count("startsWithInfo")
            CountInterruptible(ni)
            Sample("%s %s %s args(%s) -> %s(%s)", event, unit, UnitLabel(unit), args, kind, returns)
        else
            Count("startsWithoutInfo")
            Sample("%s %s %s args(%s) -> no cast info", event, unit, UnitLabel(unit), args)
        end
    else
        Count("hostileOtherEvents")
        Sample("%s %s %s args(%s)", event, unit, UnitLabel(unit), args)
    end
end

local function OnPlate(event, unit)
    if not run then return end
    if event == "NAME_PLATE_UNIT_ADDED" then
        Count("platesAdded")
        run.plates[unit or "?"] = true
    else
        run.plates[unit or "?"] = nil
    end
    local n = 0
    for _ in pairs(run.plates) do n = n + 1 end
    if n > run.stats.platesMax then run.stats.platesMax = n end
end

local function HostileFlags(flags)
    local hostile = COMBATLOG_OBJECT_REACTION_HOSTILE or 0x40
    return type(flags) == "number" and math.floor(flags / hostile) % 2 == 1
end

local function OnCombatLog()
    if not run or not CombatLogGetCurrentEventInfo then return end
    local _, sub, _, srcGUID, srcName, srcFlags, _, _, dstName, _, _, spellId, spellName =
        CombatLogGetCurrentEventInfo()
    if sub ~= "SPELL_CAST_START" or not HostileFlags(srcFlags) then return end
    Count("cleuStarts")
    if spellId == 0 or spellId == nil then Count("cleuNoSpellId") end
    if run.stats.cleuStarts <= 30 then
        Sample("CLEU SPELL_CAST_START %s (%s) -> %s spell %s %s", tostring(srcName), tostring(srcGUID),
            tostring(dstName), tostring(spellId), tostring(spellName))
    end
end

---------------------------------------------------------------------------
-- Leitura periódica dos tokens: pega casts mesmo se os eventos não vierem.
---------------------------------------------------------------------------

Probe.POLL_TOKENS = { "target", "focus", "mouseover" }
for i = 1, Probe.MAX_PLATES do Probe.POLL_TOKENS[#Probe.POLL_TOKENS + 1] = "nameplate" .. i end

function Probe.Poll()
    if not run then return end
    for _, unit in ipairs(Probe.POLL_TOKENS) do
        if Hostile(unit) then
            local kind, name, startMs, returns, ni = ReadCast(unit)
            if kind then
                local key = tostring(UnitGUID and UnitGUID(unit)) .. ":" .. tostring(name) .. ":" .. tostring(startMs)
                if not run.seen[key] then
                    run.seen[key] = true
                    Count("pollCasts")
                    if kind == "channel" then Count("pollChannels") end
                    CountInterruptible(ni)
                    Sample("poll %s %s -> %s(%s)", unit, UnitLabel(unit), kind, returns)
                end
            end
        end
    end
end

local function OnUpdate(_, elapsed)
    if not run then return end
    run.elapsed = run.elapsed + elapsed
    if ns.InCombat() then run.combatTime = run.combatTime + elapsed end
    run.sincePoll = run.sincePoll + elapsed
    if run.sincePoll >= Probe.POLL_INTERVAL then
        run.sincePoll = 0
        Probe.Poll()
    end
    if run.elapsed >= run.duration then Probe.Stop() end
end

---------------------------------------------------------------------------
-- Início, fim e resumo
---------------------------------------------------------------------------

function Probe.Running()
    return run ~= nil
end

function Probe.Start(seconds)
    if run then
        ns.Printf("probe already running: %.0f of %.0f s. /fint probe stop to finish now.", run.elapsed, run.duration)
        return false
    end
    seconds = math.max(5, math.min(Probe.MAX_SECONDS, tonumber(seconds) or Probe.DEFAULT_SECONDS))
    run = {
        duration = seconds, elapsed = 0, sincePoll = 0, combatTime = 0,
        samples = {}, seen = {}, plates = {}, tokens = {}, api = {}, events = {},
        stats = { platesMax = 0, droppedSamples = 0, hostileStarts = 0, startsWithInfo = 0,
            startsWithoutInfo = 0, pollCasts = 0, cleuStarts = 0, niTrue = 0, niFalse = 0, niOther = 0 },
    }
    for _, path in ipairs(Probe.API) do run.api[path] = Has(path) end
    for _, event in ipairs(Probe.EVENTS) do
        local fn
        if event == "COMBAT_LOG_EVENT_UNFILTERED" then fn = OnCombatLog
        elseif event:find("^NAME_PLATE") then fn = OnPlate
        else fn = OnCastEvent end
        handlers[event] = fn
        run.events[event] = ns.RegisterEvent(event, fn)
    end
    -- Placas que já estavam na tela.
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if ok and type(plates) == "table" then run.stats.platesAtStart = #plates end
    end
    ticker:Show()
    ns.Printf("probe started for %d s. Fight mobs that cast spells (with enemy nameplates on, key V).", seconds)
    ns.Log("probe", "started %d s", seconds)
    return true
end

local function Missing(api)
    local list = {}
    for _, path in ipairs(Probe.API) do
        if not api[path] then list[#list + 1] = path end
    end
    return list
end

-- Linhas do resumo a partir do relatório salvo.
function Probe.Summary(report)
    local s = report.stats
    local lines = {}
    local function Add(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end
    Add("probe: %.0f s, %.0f s in combat.", report.elapsed, report.combatTime)
    if s.hostileStarts > 0 then
        Add("enemy cast events by unit token: YES, %d (with cast info: %d, without: %d).",
            s.hostileStarts, s.startsWithInfo, s.startsWithoutInfo)
    else
        Add("enemy cast events by unit token: NONE seen.")
    end
    Add("enemy casts found by reading UnitCastingInfo/UnitChannelInfo: %d.", s.pollCasts)
    if s.niTrue + s.niFalse > 0 then
        Add("notInterruptible flag: returned (interruptible %d, not interruptible %d, other %d).",
            s.niFalse, s.niTrue, s.niOther)
    elseif s.niOther > 0 then
        Add("notInterruptible flag: NOT returned (%d casts without it).", s.niOther)
    end
    if s.platesMax > 0 or (s.platesAtStart or 0) > 0 then
        Add("nameplates: up to %d at once.", math.max(s.platesMax, s.platesAtStart or 0))
    else
        Add("nameplates: none seen. Turn enemy nameplates on (V) and run again.")
    end
    Add("combat log SPELL_CAST_START from enemies: %d%s.", s.cleuStarts,
        (s.cleuNoSpellId or 0) > 0 and string.format(" (%d without spell id)", s.cleuNoSpellId) or "")
    local missing = Missing(report.api)
    Add("missing API: %s.", #missing > 0 and table.concat(missing, ", ") or "none")
    local dead = {}
    for _, event in ipairs(Probe.EVENTS) do
        if report.events[event] == false then dead[#dead + 1] = event end
    end
    if #dead > 0 then Add("unknown events: %s.", table.concat(dead, ", ")) end
    Add("verdict: %s", Probe.Verdict(report))
    return lines
end

function Probe.Verdict(report)
    local s = report.stats
    if s.startsWithInfo > 0 or s.pollCasts > 0 then
        return "unit tokens work: use UnitCastingInfo/UnitChannelInfo (combat log not needed)."
    elseif s.cleuStarts > 0 then
        return "no cast info by unit token: use the combat log fallback (H2.2)."
    end
    return "no enemy casts seen: fight a caster mob and run the probe again."
end

function Probe.Stop()
    if not run then return nil end
    ticker:Hide()
    for event, fn in pairs(handlers) do ns.UnregisterEvent(event, fn) end
    handlers = {}
    local tokens = {}
    for token in pairs(run.tokens) do tokens[#tokens + 1] = token end
    table.sort(tokens)
    local report = {
        version = ns.version,
        date = date and date("%Y-%m-%d %H:%M:%S") or nil,
        duration = run.duration, elapsed = run.elapsed, combatTime = run.combatTime,
        api = run.api, events = run.events, stats = run.stats, tokens = tokens, samples = run.samples,
    }
    run = nil
    report.summary = Probe.Summary(report)
    if ns.db then ns.db.probe = report end
    for _, line in ipairs(report.summary) do ns.Print(line) end
    ns.Print("details saved to ForeverInterruptsDB.probe on /reload or logout.")
    ns.Log("probe", "finished: %s", report.summary[#report.summary])
    return report
end

ticker = CreateFrame("Frame")
ticker:Hide()
ticker:SetScript("OnUpdate", OnUpdate)

-- /fint probe [segundos] | stop | show
ns.Commands.Register("probe", function(rest)
    local action = (rest or ""):lower()
    if action == "stop" then
        if not Probe.Stop() then ns.Print("probe is not running.") end
    elseif action == "show" then
        local report = ns.db and ns.db.probe
        if not report then ns.Print("no probe result yet. Use /fint probe.") return end
        ns.Printf("last probe: %s (v%s)", tostring(report.date), tostring(report.version))
        for _, line in ipairs(report.summary or {}) do ns.Print(line) end
    else
        Probe.Start(tonumber(action))
    end
end)
