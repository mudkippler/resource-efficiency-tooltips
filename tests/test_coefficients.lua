-- The coefficient line at the bottom of spell tooltips: labels, ordering, settings and Shift redraws.
-- Uses the real SpellCoefficients.lua, so the spell IDs below must stay in the data.

local T = dofile((arg[0]:match("^(.*)[/\\]") or ".") .. "/helpers.lua")
local ns = T.loadAddon()

local FIREBALL = { "Fireball", "30 Mana", "1.5 sec cast", "Hurls a fiery ball that causes 16 to 25 Fire damage and an additional 2 Fire damage over 4 sec." }
local function Show(spellID, rows) return T.show(rows or FIREBALL, spellID) end

T.has("default: shown without Shift", Show(133), "| Coefficient: |cffffffff42.9% Direct / 0% DoT|r")
-- Channels show the whole channel: each tick's coefficient times the ticks, duration / period.
T.has("Arcane Missiles rank 1: 3 triggered missiles", Show(5143), "Coefficient: |cffffffff85.8%|r")
T.has("Arcane Missiles rank 8: 5 triggered missiles", Show(25345), "Coefficient: |cffffffff143%|r")
T.has("Mind Flay: its own DoT, 3 ticks", Show(18807), "Coefficient: |cffffffff50.1%|r")
T.has("Drain Life: a health leech counts as a DoT, 5 ticks", Show(11700), "Coefficient: |cffffffff50%|r")
T.has("Siphon Life: not a channel, per tick", Show(18881), "Coefficient: |cffffffff5%|r")
T.has("Tranquility: its own HoT every 2 sec, 5 ticks", Show(9863), "Coefficient: |cffffffff33.5%|r")
T.has("Penance (heal): the first bolt at the start, 1 + 2 ticks", Show(402277), "Coefficient: |cffffffff57%|r")
-- Ground effects only link their damage spell from the description ("${$1279976m1*$d*...}"),
-- and tick with the channel's own periodic aura.
T.has("Blizzard: the quoted damage spell, 8 ticks", Show(10), "Coefficient: |cffffffff33.6%|r")
T.has("Blizzard rank 6: its own damage spell", Show(10187), "Coefficient: |cffffffff33.6%|r")
T.has("Rain of Fire: every 2 sec, 4 ticks", Show(11678), "Coefficient: |cffffffff33.2%|r")
T.has("Consecration: the 0% reference is skipped", Show(26573), "Coefficient: |cffffffff4.2%|r")
-- Damage and healing in one spell: the direct parts are labelled by side, not both "Direct".
T.has("Holy Shock: Damage and Heal", Show(20473), "Coefficient: |cffffffff42.9% Damage / 42.9% Heal|r")
-- Penance's spellbook spell has no duration; it takes the timing of the channel it quotes.
T.has("Penance: Damage and Heal, 3 bolts each", Show(402174), "Coefficient: |cffffffff57% Damage / 57% Heal|r")
ns.SPELL_COEFFICIENTS[999999990] = { { 5, "hot" }, { 30, "damage" }, { 10, "dot" } }
T.has("mixed: DoT and HoT keep their labels", Show(999999990), "Coefficient: |cffffffff30% Damage / 5% HoT / 10% DoT|r")
ns.SPELL_COEFFICIENTS[999999990] = nil

ns.db.coefficientsShiftOnly = true
T.has("Shift-only, Shift up: no line", Show(133), "dmg/mana", "Coefficient:")
-- A chat link (ItemRefTooltip) isn't redrawn when Shift changes, so Shift-only parts show anyway.
local link = T.show(FIREBALL, 133, ItemRefTooltip)
T.has("chat link, Shift up: coefficient shown anyway", link, "| Coefficient: |cffffffff42.9% Direct / 0% DoT|r")
T.has("chat link: efficiency too", link, "dmg/mana")
T.shift = true
T.has("Shift-only, Shift down: last line", Show(133), "| Coefficient: |cffffffff42.9% Direct / 0% DoT|r")
T.has("Pyroblast: Direct and DoT", Show(11366), "Coefficient: |cffffffff100% Direct / 15% DoT|r")
T.has("Immolate: Direct first although the DoT is effect 0", Show(348), "Coefficient: |cffffffff20% Direct / 13% DoT|r")
T.has("Regrowth: Direct and HoT", Show(8936), "Coefficient: |cffffffff28.6% Direct / 7.1% HoT|r")
T.has("two direct parts keep effect order (Consecration)", Show(1280345), "Coefficient: |cffffffff0% Direct / 4.2% Direct|r")
T.has("one part: no label (Greater Heal)", Show(2060), "Coefficient: |cffffffff85.7%|r")
T.has("weapon-only spell (Charge): no line", Show(100), nil, "Coefficient:")
T.has("unknown spell: no line", Show(999999999), nil, "Coefficient:")
T.has("no spell ID: no line", Show(nil), nil, "Coefficient:")
T.shift = false

ns.db.coefficientsShiftOnly = false
T.has("always mode (Corruption)", Show(172), "Coefficient: |cffffffff20%|r")
T.has("spell without cost or cast line still gets it", Show(172, { "Corruption", "Corrupts the target." }), "Coefficient: |cffffffff20%|r")

-- Processing twice (the macro hook after the post-call) mustn't add a second line.
T.actions[1], T.macroSpells[7] = { "macro", 7 }, { 133 }
T.setTip(FIREBALL)
T.postCall(GameTooltip, { id = 133 })
T.hooks.SetAction(GameTooltip, 1)
local _, count = T.dump():gsub("Coefficient:", "")
T.check("second pass adds no second line", count, 1)

ns.db.coefficients = false
T.has("coefficients off", Show(133), "dmg/mana", "Coefficient:")
ns.db.coefficients, ns.db.efficiency, ns.db.dps = true, false, false
T.has("only coefficients on", Show(133), "Coefficient:", "dmg/mana")
ns.db.efficiency, ns.db.dps = true, true

-- Shift redraws through the owner's UpdateTooltip; releasing it redraws without the line.
ns.db.coefficientsShiftOnly = true
T.check("MODIFIER_STATE_CHANGED registered", T.events.MODIFIER_STATE_CHANGED, true)
local redraws = 0
T.owner = { UpdateTooltip = function() redraws = redraws + 1; Show(133) end }
Show(133)
T.shift = true
T.onEvent(nil, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
T.has("Shift press redraws with the line", T.dump(), "Coefficient:")
T.shift = false
T.onEvent(nil, "MODIFIER_STATE_CHANGED", "LSHIFT", 0)
T.has("Shift release redraws without it", T.dump(), nil, "Coefficient:")
T.onEvent(nil, "MODIFIER_STATE_CHANGED", "LCTRL", 1)
T.check("Ctrl doesn't redraw", redraws, 2)
T.setTip({ "Linen Cloth", "Trade Goods" })
T.onEvent(nil, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
T.check("no redraw once the tooltip shows an item", redraws, 2)
T.owner = nil

-- Saved settings: up to 0.1.4 coefficients needed Shift by default, and every default is saved,
-- so ADDON_LOADED turns it off once for existing users and then leaves their choice alone.
local frame = { UnregisterEvent = function() end }
local function Load(saved)
    ResourceEfficiencyTooltipsDB = saved
    T.onEvent(frame, "ADDON_LOADED", "ResourceEfficiencyTooltips")
    return ResourceEfficiencyTooltipsDB
end
local db = Load({ efficiency = true, coefficients = true, coefficientsShiftOnly = true, notesShiftOnly = true })
T.check("old settings: coefficients no longer Shift-only", db.coefficientsShiftOnly, false)
T.check("old settings: notes keep their Shift setting", db.notesShiftOnly, true)
T.check("old settings: version saved", db.settingsVersion, 2)
db = Load({ coefficientsShiftOnly = true, settingsVersion = 2 })
T.check("current settings: Shift-only kept", db.coefficientsShiftOnly, true)
db = Load(nil)
T.check("new install: default", db.coefficientsShiftOnly, false)
T.check("new install: version saved", db.settingsVersion, 2)

T.finish()
