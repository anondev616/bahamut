dofile('scripts/tests/helpers/walkthrough.lua')
dofile('scripts/enum/zone.lua')
dofile('scripts/enum/class_name.lua')
dofile('scripts/enum/inventory_location.lua')
dofile('scripts/enum/item.lua')

dofile('scripts/tests/helpers/msq_sandbox.lua')
dofile('scripts/enum/quest.lua')
dofile('scripts/enum/journal_marker.lua')
dofile('scripts/enum/action.lua')
dofile('scripts/enum/enpc_class.lua')
dofile('scripts/enum/quest_icon.lua')
dofile('scripts/enum/quest_graphic.lua')
dofile('scripts/enum/inv_error.lua')

local function checkOffer(path, previous, level)
    local quest = bahamut.test.msq.loadFixtureScript(path)
    local job, rank, pugilist, done = 19, level, 15, true
    local player =
    {
        hasQuest = function() return false end,
        hasCompletedQuest = function(_, id) return id == previous and done end,
        getJob = function() return job end,
        getClass = function() return 8 end,
        getClassLevel = function(_, id) return id == 2 and pugilist or rank end,
    }
    assert(quest.canAcceptQuest(player))
    done = false
    assert(not quest.canAcceptQuest(player))
    done, rank = true, level - 1
    assert(not quest.canAcceptQuest(player))
    rank, pugilist = level, 14
    assert(not quest.canAcceptQuest(player))
    pugilist, job = 15, 0
    assert(not quest.canAcceptQuest(player))
end

describe('Drachen armor eligibility', function()
    it('requires Unfading Scars and Dragoon 45 for the armor hunt', function()
        checkOffer('scripts/quests/job/drg/04_Double_Dragoon.lua', 111323, 45)
    end)
end)

local highlands = bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS
local bag = bahamut.inventoryLocation.NORMAL

local function start(previous, level)
    local p = bahamut.test.walkthrough.start(
        {
            zoneId = highlands,
            mainSkill = bahamut.classId.PUG,
            level = 15,
            completed = { previous },
            gmLevel = 4,
        })
    p.last = p.player:sendChat('!setjob dragoon')
    p:expectSucceeded()
    p.last = p.player:sendChat('!setplayerlevel ' .. level)
    p:expectSucceeded()
    return p
end

local function interact(p, zone, name, kind)
    local actor = p.app:scriptActorId(zone, name)
    assert(actor ~= 0, name)
    return p:trigger(actor, kind .. 'Default', kind):expectSucceeded()
end

describe('Double Dragoon', function()
    local questId = 111324
    local prog = 'Quest[111324]Prog'
    local route =
    {
        { 190, 'Drg0j4_Greaves',   8081804 },
        { 137, 'Drg0j4_Gauntlets', 8071404 },
        { 173, 'Drg0j4_Armet',     8013504 },
    }

    local function acceptAndMeet()
        local p = start(111323, 45)
        interact(p, highlands, 'Alberic', 'talk'):expectDelegatedEvent('processEvent_ALBERIC_Start')
        p:advanceEvent(1):expectSucceeded():assertHasQuest(questId)
        interact(p, highlands, 'Drg0j4_Meeting', 'push'):expectDelegatedEvent('contentsJoinAskInBasaClass')
        p:advanceEvent(0):expectSucceeded():assertPhase(questId, 0)
        interact(p, highlands, 'Drg0j4_Meeting', 'push'):expectDelegatedEvent('contentsJoinAskInBasaClass')
        p:advanceEvent(1):expectSucceeded():expectDelegatedEvent('processEvent_NQ_Drg0j410')
        p:advanceEvent():expectSucceeded():assertPhase(questId, 1)
        return p
    end

    local function visit(p, chest)
        assert(p.player:gotoZone(chest[1]))
        p.player:completeZoneIn()
    end

    it('collects the three field pieces and retains ownership across reconnects', function()
        local p = acceptAndMeet()
        local before = p.player:observeQuestRewards(questId, 0, 8, true).experience
        for index, chest in ipairs(route) do
            visit(p, chest)
            assert(p.player:getCharVar(prog) == index, chest[2])
            interact(p, chest[1], chest[2], 'talk'):expectDelegatedEvent('processEvent_getAF_info')
            assert(p.player:itemCount(bag, chest[3]) == 0)
            p:advanceEvent():expectSucceeded()
            assert(p.player:itemCount(bag, chest[3]) == 1, chest[2])
            interact(p, chest[1], chest[2], 'talk'):expectNoDelegatedEvent('processEvent_getAF_info')
            assert(p.player:getCharVar(prog) == index + 1)
            assert(p.player:reconnect().succeeded)
            for held = 1, index do assert(p.player:itemCount(bag, route[held][3]) == 1) end

            assert(p.player:observeQuestRewards(questId, 0, 8, true).experience == before)
            p:assertHasQuest(questId)
        end

        assert(p.player:getCharVar(prog) == 4)
        assert(p.player:itemCount(bag, 8051404) == 0)

        -- The overworld journal area marker does not make this coffer public.
        assert(p.app:scriptActorId(135, 'Drg0j4_Gauntlets') == 0)
        assert(p.app:scriptActorId(245, 'Drg0j4_Breeches') == 0)
        local privateCoffer = p.app:scriptActorId(245, 'Drg0j4_Breeches', 'AurumVale', 1)
        assert(privateCoffer ~= 0)
        assert(p.player:gotoZone(245))
        p.player:completeZoneIn()
        p:assertPublicArea()
        p:trigger(privateCoffer, 'talkDefault', 'talk'):expectNoDelegatedEvent('processEvent_getAF_info')
        assert(p.player:getCharVar(prog) == 4)
        assert(p.player:itemCount(bag, 8051404) == 0)
        p:assertHasQuest(questId)
    end)

    it('retries a pending final settlement at Alberic without paying again', function()
        -- Establish the persisted precondition of a failed final EXP settlement;
        -- the actual talk/settlement below is the behavior under test.
        local pieces = { route[1], route[2], route[3], { 245, 'Drg0j4_Breeches', 8051404 } }
        local persisted = { [prog] = 5 }
        for _, chest in ipairs(pieces) do
            persisted['Quest[111324]Milestone:gear:' .. chest[2]] = 1
        end

        local p = bahamut.test.walkthrough.start(
            {
                zoneId = highlands,
                mainSkill = bahamut.classId.PUG,
                level = 15,
                completed = { 111323 },
                quests = { { id = questId, phase = 1 } },
                persistedVars = persisted,
                gmLevel = 4,
            })
        p.last = p.player:sendChat('!setjob dragoon')
        p:expectSucceeded()
        p.last = p.player:sendChat('!setplayerlevel 45')
        p:expectSucceeded()
        assert(p.player:getCharVar(prog) == 5)
        for _, chest in ipairs(pieces) do
            assert(p.player:getCharVar('Quest[111324]Milestone:gear:' .. chest[2]) == 1)
            p.last = p.player:sendChat('!additem ' .. chest[3] .. ' 1')
            p:expectSucceeded()
        end

        local before = p.player:observeQuestRewards(questId, 0, 8, true).experience
        interact(p, highlands, 'Alberic', 'talk'):expectDelegatedEvent('processEvent_ALBERIC_Guidance')
        p:advanceEvent():expectSucceeded()
        p:assertNoQuest(questId)
        local after = p.player:observeQuestRewards(questId, 0, 8, true)
        assert(after.completed and not after.active and after.experience == before + 5340)
        for _, chest in ipairs(pieces) do assert(p.player:itemCount(bag, chest[3]) == 1) end

        interact(p, highlands, 'Alberic', 'talk'):expectNoDelegatedEvent('processEvent_getAF_info')
        assert(p.player:observeQuestRewards(questId, 0, 8, true).experience == after.experience)
    end)

    it('refuses other jobs and a full bag; the same chest can succeed after retry', function()
        local p = acceptAndMeet()
        local chest = route[1]
        visit(p, chest)
        p.last = p.player:sendChat('!setjob pugilist')
        p:expectSucceeded()
        interact(p, chest[1], chest[2], 'talk'):expectNoDelegatedEvent('processEvent_getAF_info')
        assert(p.player:getCharVar(prog) == 1)
        p.last = p.player:sendChat('!setjob dragoon')
        p:expectSucceeded()
        p:fillBag(bahamut.item.CARBONIZED_MATTER)
        interact(p, chest[1], chest[2], 'talk'):expectNoDelegatedEvent('processEvent_getAF_info')
        assert(p.player:getCharVar(prog) == 1)
        assert(p.player:itemCount(bag, chest[3]) == 0)

        p.last = p.player:sendChat('!delitem ' .. bahamut.item.CARBONIZED_MATTER)
        p:expectSucceeded()
        interact(p, chest[1], chest[2], 'talk'):expectDelegatedEvent('processEvent_getAF_info')
        p:advanceEvent():expectSucceeded()
        assert(p.player:itemCount(bag, chest[3]) == 1)
        assert(p.player:getCharVar(prog) == 2)
        p:assertHasQuest(questId)
    end)
end)
