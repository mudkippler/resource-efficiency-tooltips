-- Generates the rows of ns.SPELL_COEFFICIENTS (ResourceEfficiencyTooltips/SpellCoefficients.lua).
-- Paste the output between "ns.SPELL_COEFFICIENTS = {" and "}".
--
-- One row per spell, one {percent,kind} per spell effect in EffectIndex order, with no spaces or
-- comments to keep the shipped file small:
--     [133]={{42.9,"damage"},{0,"dot"}},
-- kind:
--     damage  direct school damage      (Effect 2)
--     heal    direct heal               (Effect 10)
--     weapon  weapon damage, not spell power (Effect 7, 58, 64)
--     dot     periodic damage aura      (EffectAura 3, or 53 for a health leech: Drain Life)
--     hot     periodic heal aura        (EffectAura 8)
-- DifficultyID = 0 skips the raid difficulty copies of some effects (e.g. Flame Spear, Blast Wave).
-- A periodic trigger spell aura (EffectAura 23) does its damage or healing through the spell it
-- triggers, so that spell's effects are listed in the aura's place: Arcane Missiles (5143) fires
-- 7268 every second, which has the 28.6% coefficient. Mind Sear and Penance work the same way.
-- A spell with no damage or healing effects of its own whose description quotes another spell's
-- effect ($<id>m<n> or $<id>s<n>) with a coefficient gets that effect, in description order.
-- That's the only link the data has for ground effects and totems: Blizzard (10) is a dummy, an
-- area trigger and a periodic dummy aura, and its description reads "doing ${$1279976m1*$d*...}
-- Frost damage", so it gets 1279976's 4.2% per tick. Rain of Fire, Hurricane, Consecration and the
-- totems work the same way.
-- Channels give the whole channel, not one tick: their periodic parts (their own DoT or HoT, a
-- triggered missile, a quoted effect) are multiplied by the channel's ticks, duration / period,
-- plus one when the first tick lands at the start (Attributes_5 0x200, Penance). A channel is
-- Attributes_1 0x4 (at a target: Arcane Missiles, Mind Flay) or 0x40 (self or area: Blizzard,
-- Tranquility) with a duration. So Arcane Missiles (25345) is 5 x 28.6%, Blizzard (10) 8 x 4.2%
-- and Rain of Fire 4 x 8.3%, ticking every 2 sec. Penance's spellbook spell (402174) has no
-- duration; it takes the timing of the channel its description quotes ("every $402261t2 sec for
-- $402261d"): 1 + 2 / 1 = 3 bolts. Direct effects on a channel happen once and aren't multiplied.
WITH RECURSIVE
    -- Channeled spells, with their length in ms and 1 for an extra tick at the start.
    Channel (SpellID, Duration, Initial) AS (
        SELECT
            m.SpellID, d.Duration, CASE WHEN (m.Attributes_5 & 512) <> 0 THEN 1 ELSE 0 END
        FROM
            SpellMisc m
        INNER JOIN
            SpellDuration d ON d.ID = m.DurationIndex
        WHERE
            m.DifficultyID = 0
            AND (m.Attributes_1 & 68) <> 0
            AND d.Duration > 0
    ),
    -- Each step cuts the description after its next "$", so Rest starts with what follows one.
    DescriptionTail (SpellID, Pos, Rest) AS (
        SELECT
            s.ID, 0, s.Description_lang
        FROM
            Spell s
        WHERE
            s.Description_lang LIKE '%$%'
            AND EXISTS (SELECT 1 FROM SpellClassOptions sco WHERE sco.SpellID = s.ID)
            AND NOT EXISTS (
                SELECT 1 FROM SpellEffect se
                WHERE se.SpellID = s.ID AND se.DifficultyID = 0
                    AND (se.Effect IN (2, 7, 10, 58, 64) OR se.EffectAura IN (3, 8, 53, 23))
            )
        UNION ALL
        SELECT
            SpellID, Pos + 1, SUBSTR(Rest, INSTR(Rest, '$') + 1)
        FROM
            DescriptionTail
        WHERE
            INSTR(Rest, '$') > 0
    ),
    -- "1279976m1*$d..." -> RefID 1279976, RefType "m", RefIndex 1 (CAST keeps the leading digits).
    DescriptionToken (SpellID, Pos, RefID, RefType, RefIndex) AS (
        SELECT
            SpellID, Pos,
            CAST(Rest AS INTEGER),
            SUBSTR(Rest, LENGTH(CAST(Rest AS INTEGER)) + 1, 1),
            CAST(SUBSTR(Rest, LENGTH(CAST(Rest AS INTEGER)) + 2) AS INTEGER)
        FROM
            DescriptionTail
        WHERE
            Pos > 0
            AND Rest GLOB '[0-9]*'
    ),
    -- Effects quoted as $<id>m<n> or $<id>s<n>, at their first position.
    DescriptionRef (SpellID, Pos, RefID, RefIndex) AS (
        SELECT
            SpellID, MIN(Pos), RefID, RefIndex
        FROM
            DescriptionToken
        WHERE
            RefType IN ('m', 's')
            AND RefIndex > 0
        GROUP BY
            SpellID, RefID, RefIndex
    ),
    -- The channel whose ticks a spell's quoted effects come in: the spell itself, or for a channel
    -- with no duration of its own, the first channel its description quotes as $<id>d (Penance).
    Timing (SpellID, TimingID) AS (
        SELECT
            r.SpellID,
            COALESCE(
                (SELECT c.SpellID FROM Channel c WHERE c.SpellID = r.SpellID),
                (SELECT t.RefID FROM DescriptionToken t INNER JOIN Channel c ON c.SpellID = t.RefID
                    WHERE t.SpellID = r.SpellID AND t.RefType = 'd'
                        AND EXISTS (SELECT 1 FROM SpellMisc m WHERE m.SpellID = r.SpellID
                            AND m.DifficultyID = 0 AND (m.Attributes_1 & 68) <> 0)
                    ORDER BY t.Pos LIMIT 1)
            )
        FROM
            (SELECT DISTINCT SpellID FROM DescriptionRef) r
    ),
    -- A channel's ticks for quoted effects, from its periodic effect (Blizzard's dummy aura).
    TimingTicks (TimingID, Ticks) AS (
        SELECT
            c.SpellID, c.Duration / MAX(se.EffectAuraPeriod) + c.Initial
        FROM
            Channel c
        INNER JOIN
            SpellEffect se ON se.SpellID = c.SpellID AND se.DifficultyID = 0 AND se.EffectAuraPeriod > 0
        GROUP BY
            c.SpellID
    )
SELECT
    '[' || SpellID || ']={' || GROUP_CONCAT('{' || Percent || ',"' || Kind || '"}', ',') || '},' AS LuaRow
FROM (
    SELECT
        e.SpellID,
        -- 42.9 stays 42.9, 100.0 becomes 100
        CASE WHEN ROUND(e.Coefficient * e.Ticks * 100, 1) = CAST(ROUND(e.Coefficient * e.Ticks * 100, 1) AS INTEGER)
            THEN CAST(ROUND(e.Coefficient * e.Ticks * 100, 1) AS INTEGER)
            ELSE ROUND(e.Coefficient * e.Ticks * 100, 1)
        END AS Percent,
        CASE
            WHEN e.EffectAura IN (3, 53) THEN 'dot'
            WHEN e.EffectAura = 8 THEN 'hot'
            WHEN e.Effect = 10 THEN 'heal'
            WHEN e.Effect IN (7, 58, 64) THEN 'weapon'
            ELSE 'damage'
        END AS Kind
    FROM (
        -- The spell's own effects; a channel's own DoT or HoT ticks with its own period.
        SELECT
            se.SpellID, se.EffectIndex, 0 AS SubIndex,
            se.EffectBonusCoefficient AS Coefficient, se.Effect, se.EffectAura,
            CASE WHEN c.SpellID IS NOT NULL AND se.EffectAura IN (3, 8, 53) AND se.EffectAuraPeriod > 0
                THEN c.Duration / se.EffectAuraPeriod + c.Initial ELSE 1 END AS Ticks
        FROM
            SpellEffect se
        LEFT JOIN
            Channel c ON c.SpellID = se.SpellID
        WHERE
            se.DifficultyID = 0
            AND EXISTS (SELECT 1 FROM SpellClassOptions sco WHERE sco.SpellID = se.SpellID)
            AND (se.Effect IN (2, 7, 10, 58, 64) OR se.EffectAura IN (3, 8, 53))
        UNION ALL
        -- The effects of the spell a periodic trigger spell aura fires, in the aura's place, once
        -- per trigger in a channel.
        SELECT
            se.SpellID, se.EffectIndex, ts.EffectIndex + 1 AS SubIndex,
            ts.EffectBonusCoefficient, ts.Effect, ts.EffectAura,
            CASE WHEN c.SpellID IS NOT NULL AND se.EffectAuraPeriod > 0
                THEN c.Duration / se.EffectAuraPeriod + c.Initial ELSE 1 END
        FROM
            SpellEffect se
        INNER JOIN
            SpellEffect ts ON ts.SpellID = se.EffectTriggerSpell AND ts.DifficultyID = 0
        LEFT JOIN
            Channel c ON c.SpellID = se.SpellID
        WHERE
            se.DifficultyID = 0
            AND se.EffectAura = 23
            AND EXISTS (SELECT 1 FROM SpellClassOptions sco WHERE sco.SpellID = se.SpellID)
            AND (ts.Effect IN (2, 7, 10, 58, 64) OR ts.EffectAura IN (3, 8, 53))
        UNION ALL
        -- The effects a spell with none of its own quotes in its description, in the order quoted,
        -- once per tick of its channel.
        SELECT
            r.SpellID, r.Pos AS EffectIndex, 0 AS SubIndex,
            ts.EffectBonusCoefficient, ts.Effect, ts.EffectAura,
            COALESCE(tt.Ticks, 1)
        FROM
            DescriptionRef r
        INNER JOIN
            SpellEffect ts ON ts.SpellID = r.RefID AND ts.EffectIndex = r.RefIndex - 1 AND ts.DifficultyID = 0
        LEFT JOIN
            Timing t ON t.SpellID = r.SpellID
        LEFT JOIN
            TimingTicks tt ON tt.TimingID = t.TimingID
        WHERE
            -- A quoted effect with no coefficient (a healthstone, a poison) would only show 0%.
            ts.EffectBonusCoefficient > 0
            AND (ts.Effect IN (2, 7, 10, 58, 64) OR ts.EffectAura IN (3, 8, 53))
    ) e
    -- GROUP_CONCAT keeps this order, so each spell's effects stay in EffectIndex order.
    ORDER BY
        e.SpellID, e.EffectIndex, e.SubIndex
)
GROUP BY
    SpellID
ORDER BY
    SpellID;
