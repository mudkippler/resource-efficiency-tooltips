-- Slash commands: /ret test prints the test spells as clickable links.

local T = dofile((arg[0]:match("^(.*)[/\\]") or ".") .. "/helpers.lua")
local ns = T.loadAddon()

-- Runs a /ret command and returns what it printed, lines joined with " | ".
local function Run(msg)
    local out, realPrint = {}, print
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        out[#out + 1] = table.concat(parts, " ")
    end
    SlashCmdList.RESOURCEEFFICIENCYTOOLTIPS(msg)
    print = realPrint
    return table.concat(out, " | ")
end

C_Spell = C_Spell or {}
C_Spell.GetSpellLink = function(id)
    if id == 10301 then return nil end -- a spell the client has no link for
    return "|cff71d5ff|Hspell:" .. id .. "|h[Spell " .. id .. "]|h|r"
end
local out = Run("test")
T.has("test: groups by reason", out, "Reactive, no numbers: ")
T.has("test: Blizzard as a link", out, "|Hspell:10187|h[Spell 10187]|h")
T.has("test: no link prints the ID", out, "#10301")
T.has("help lists /ret test", Run("help"), "/ret test")

C_Spell.GetSpellLink = function() error("no spell") end
T.has("test: a failing API prints IDs", Run("test"), "#10187")
C_Spell.GetSpellLink = nil

T.finish()
