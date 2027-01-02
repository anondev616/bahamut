-- Pure admission policy: native party/readiness is deliberately tested
-- separately by aurum_vale_admission_tests.cpp.
dofile('scripts/enum/zone.lua')
dofile('scripts/enum/quest.lua')
dofile('scripts/enum/battle_npc_spawn.lua')
dofile('scripts/enum/message_type.lua')

describe('Aurum Vale historical admission policy', function()
    local rules = require('globals/aurum_vale')

    local function member(id, quest, level, magic, timer)
        return
        {
            actorId = id,
            getName = function() return 'Member ' .. id end,
            getLevel = function() return level or 45 end,
            isDiscipleOfWar = function() return not magic end,
            isDiscipleOfMagic = function() return magic == true end,
            hasCompletedQuest = function(_, questId) return questId == quest end,
            getContentTimer = function(_, slot)
                assert(slot == 5)
                return timer or 0
            end,
            getServerTime = function() return 100 end,
        }
    end

    local function leader(entrants)
        local player = member(1, 111411)
        player.getZoneId = function() return 147 end
        player.getPrivateArea = function() return nil end
        player.getPartyEntrants = function(_, max)
            assert(max == 8)
            return entrants
        end
        return player
    end

    it('admits all three prior GC variants and a bounded ready four-to-eight party', function()
        local entrants = { member(2, 111611), member(3, 111811, 45, true), member(4, 111411) }
        local ids = rules.getEntrants(leader(entrants))
        assert(ids and #ids == 3 and ids[3] == 4)
        for index = 5, 8 do
            entrants[#entrants + 1] = member(index, 111411)
        end

        ids = rules.getEntrants(leader(entrants))
        assert(ids and #ids == 7 and ids[7] == 8)
        entrants[#entrants + 1] = member(9, 111411)
        assert(rules.getEntrants(leader(entrants)) == nil)
    end)

    it('refuses an unready or too-small roster', function()
        assert(rules.getEntrants(leader(nil)) == nil)
        assert(rules.getEntrants(leader({})) == nil)
        assert(rules.getEntrants(leader({ member(2, 111611), member(3, 111811) })) == nil)
    end)

    it('refuses if any member is below level, is not combat class, lacks completion or is locked out', function()
        local function validWith(candidate)
            return rules.getEntrants(leader({ member(2, 111611), member(3, 111811), candidate }))
        end
        assert(validWith(member(4, 111411)) ~= nil)
        assert(validWith(member(4, 111411, 44)) == nil)
        assert(validWith(member(4, 0)) == nil)
        assert(validWith(member(4, 111411, 45, false, 101)) == nil)
        assert(validWith(member(4, 111411, 45, false, 100)) ~= nil)
        local crafter = member(4, 111411)
        crafter.isDiscipleOfWar = function() return false end
        assert(validWith(crafter) == nil)
    end)
end)
