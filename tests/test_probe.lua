local stubs = require("wow_stubs")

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

local function Load(opts)
    local state = stubs.Install(opts)
    local ns = stubs.LoadAddon({})
    stubs.Login(state)
    return ns, state
end

local function Caster(guid, name, spell, notInterruptible)
    return { guid = guid, name = name, hostile = true,
        cast = { name = spell, text = "", icon = 136197, startMs = 1000, endMs = 3000,
            tradeSkill = false, castId = "c-" .. guid, notInterruptible = notInterruptible, spellId = 1234 } }
end

local fint = function(msg) SlashCmdList.FOREVERINTERRUPTS(msg) end

local T = {}

T["sem casts inimigos o veredito pede para repetir"] = function()
    local ns, state = Load()
    fint("probe 10")
    Equal(ns.Probe.Running(), true, "rodando")
    Contains(state.chat, "probe started for 10 s", "início")
    for _ = 1, 60 do stubs.Advance(state, 0.2) end
    Equal(ns.Probe.Running(), false, "terminou sozinha")
    Contains(state.chat, "enemy cast events by unit token: NONE", "sem eventos")
    Contains(state.chat, "nameplates: none seen", "sem placas")
    Contains(state.chat, "verdict: no enemy casts seen", "veredito")
    Equal(ns.db.probe.duration, 10, "relatório salvo")
end

T["evento de cast com info confirma o caminho por unit token"] = function()
    local ns, state = Load({ units = { nameplate3 = Caster("G1", "Scarlet Sorcerer", "Fireball", false) } })
    fint("probe")
    stubs.FireEvent(state, "NAME_PLATE_UNIT_ADDED", "nameplate3")
    stubs.FireEvent(state, "UNIT_SPELLCAST_START", "nameplate3", "cast-guid", 1234)
    local report = ns.Probe.Stop()
    Equal(report.stats.hostileStarts, 1, "eventos hostis")
    Equal(report.stats.startsWithInfo, 1, "com info")
    Equal(report.stats.niFalse, 1, "interrompível")
    Equal(report.stats.platesMax, 1, "placas")
    Equal(report.tokens[1], "nameplateN", "token agrupado")
    Contains(report.samples, "Scarlet Sorcerer [normal]", "amostra com o mob")
    Contains(report.samples, "Fireball", "amostra com o feitiço")
    Contains(state.chat, "enemy cast events by unit token: YES, 1", "resumo")
    Contains(state.chat, "notInterruptible flag: returned (interruptible 1, not interruptible 0", "flag")
    Contains(state.chat, "verdict: unit tokens work", "veredito")
end

T["leitura periódica acha cast sem evento e não conta duas vezes"] = function()
    local ns, state = Load({ units = { target = Caster("G2", "Boss", "Shadow Bolt Volley", true) } })
    fint("probe 30")
    stubs.Advance(state, 0.25)
    stubs.Advance(state, 0.25)
    stubs.Advance(state, 0.25)
    local report = ns.Probe.Stop()
    Equal(report.stats.pollCasts, 1, "um cast único")
    Equal(report.stats.niTrue, 1, "não interrompível")
    Equal(report.stats.hostileStarts, 0, "sem eventos")
    Contains(state.chat, "verdict: unit tokens work", "veredito")
end

T["canalização lê UnitChannelInfo"] = function()
    local units = { nameplate1 = { guid = "G3", name = "Priest", hostile = true,
        channel = { name = "Mind Flay", text = "", icon = 1, startMs = 0, endMs = 3000,
            tradeSkill = false, notInterruptible = false, spellId = 15407 } } }
    local ns, state = Load({ units = units })
    fint("probe")
    stubs.Advance(state, 0.25)
    local report = ns.Probe.Stop()
    Equal(report.stats.pollChannels, 1, "canal")
    Contains(report.samples, "channel(Mind Flay", "amostra")
end

T["sem info por token mas com combat log aponta a reserva"] = function()
    local ns, state = Load({ units = { nameplate2 = { guid = "G4", name = "Mage", hostile = true } } })
    fint("probe")
    stubs.FireEvent(state, "UNIT_SPELLCAST_START", "nameplate2")
    state.cleu = { 1, "SPELL_CAST_START", false, "G4", "Mage", 0x0a48, 0, "P1", "Me", 0, 0, 0, "Frostbolt", n = 13 }
    stubs.FireEvent(state, "COMBAT_LOG_EVENT_UNFILTERED")
    state.cleu = { 1, "SPELL_CAST_START", false, "P2", "Friend", 0x0511, 0, "G4", "Mage", 0, 0, 0, "Heal", n = 13 }
    stubs.FireEvent(state, "COMBAT_LOG_EVENT_UNFILTERED")
    local report = ns.Probe.Stop()
    Equal(report.stats.startsWithoutInfo, 1, "evento sem info")
    Equal(report.stats.cleuStarts, 1, "só o inimigo conta")
    Equal(report.stats.cleuNoSpellId, 1, "sem spell id")
    Contains(state.chat, "verdict: no cast info by unit token: use the combat log fallback", "veredito")
end

T["ignora o jogador e unidades amigáveis"] = function()
    local units = { party1target = { guid = "F", name = "Friend", hostile = false,
        cast = { name = "Heal", startMs = 1, endMs = 2 } } }
    local ns, state = Load({ units = units })
    fint("probe")
    stubs.FireEvent(state, "UNIT_SPELLCAST_START", "player")
    stubs.FireEvent(state, "UNIT_SPELLCAST_START", "party1target")
    local report = ns.Probe.Stop()
    Equal(report.stats.hostileStarts, 0, "nada hostil")
    Equal(report.stats.friendlyCastEvents, 1, "amigável contado à parte")
end

T["API ausente e evento desconhecido aparecem no resumo"] = function()
    local ns, state = Load({ missing = { "UnitThreatSituation" }, unknownEvents = { UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true } })
    fint("probe")
    ns.Probe.Stop()
    Contains(state.chat, "missing API: ", "linha de API")
    Contains(state.chat, "UnitThreatSituation", "API ausente")
    Contains(state.chat, "unknown events: UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "evento desconhecido")
end

T["parar desregistra os eventos e show repete o último resumo"] = function()
    local ns, state = Load()
    fint("probe")
    Equal(state.registered.UNIT_SPELLCAST_START, true, "registrado")
    fint("probe")
    Contains(state.chat, "probe already running", "segunda chamada")
    fint("probe stop")
    Equal(state.registered.UNIT_SPELLCAST_START, nil, "desregistrado")
    Equal(state.registered.COMBAT_LOG_EVENT_UNFILTERED, nil, "combat log desregistrado")
    state.chat = {}
    fint("probe show")
    Contains(state.chat, "last probe:", "show")
    Contains(state.chat, "verdict:", "show com veredito")
    state.chat = {}
    fint("probe stop")
    Contains(state.chat, "probe is not running", "stop parado")
end

T["conta o tempo em combate e limita as amostras"] = function()
    local ns, state = Load({ units = { target = Caster("G5", "Mob", "Bolt", false) } })
    ns.Probe.MAX_SAMPLES = 2
    fint("probe")
    state.combat = true
    for i = 1, 5 do
        stubs.FireEvent(state, "UNIT_SPELLCAST_STOP", "target", "c" .. i)
    end
    stubs.Advance(state, 1)
    local report = ns.Probe.Stop()
    Equal(#report.samples, 2, "amostras limitadas")
    Equal(report.stats.droppedSamples > 0, true, "descartes contados")
    Equal(report.combatTime, 1, "tempo em combate")
end

return T
