-----------------------------------
-- Spec: Fatal Seduction
-----------------------------------

dofile('scripts/tests/helpers/walkthrough.lua')
dofile('scripts/tests/helpers/msq_sandbox.lua')
dofile('scripts/enum/quest.lua')
dofile('scripts/enum/class_name.lua')
dofile('scripts/enum/zone.lua')
dofile('scripts/enum/bnpc_class.lua')
dofile('scripts/enum/npc_linkshell.lua')
dofile('scripts/enum/action.lua')
dofile('scripts/enum/inv_error.lua')
dofile('scripts/enum/enpc_class.lua')
dofile('scripts/enum/quest_graphic.lua')

describe('Fatal Seduction', function()
    local questId = 111325
    local path = 'scripts/quests/job/drg/05_Fatal_Seduction.lua'
    local previous
    local quest

    before_each(function()
        previous = bahamut.quest._byQuestId[questId]
        quest = bahamut.test.msq.loadFixtureScript(path)
    end)

    after_each(function()
        bahamut.quest._byQuestId[questId] = previous
    end)

    local function candidate(options)
        options = options or {}
        return
        {
            hasQuest = function() return options.held == true end,
            hasCompletedQuest = function(_, id)
                if id == questId then
                    return options.completed == true
                end

                assert(id == 111324)
                return options.prerequisite ~= false
            end,
            getClass = function() return options.class or 8 end,
            getJob = function() return options.job or 19 end,
            getClassLevel = function(_, classId)
                if classId == 2 then
                    return options.pugilist or 15
                end

                return options.level or 45
            end,
            getZoneId = function() return options.zone or 148 end,
            getCharVar = function() return options.prog or 0 end,
        }
    end

    it('requires the previous quest, active Dragoon 45 and Pugilist 15', function()
        assert(quest.canAcceptQuest(candidate()))
        for _, options in ipairs(
            {
                { prerequisite = false }, { job = 0 }, { class = 2 },
                { level = 44 }, { pugilist = 14 }, { held = true }, { completed = true },
            }) do
            assert(not quest.canAcceptQuest(candidate(options)))
        end
    end)

    it('rejects unrelated kills, wrong jobs and stale runs before learning or settling', function()
        local attempts = 0
        local owned =
        {
            isValid = function() return true end,
            settle = function() attempts = attempts + 1 end,
        }
        for _, options in ipairs(
            {
                { job = 0 }, { class = 2 }, { level = 44 }, { pugilist = 14 },
                { zone = 131 }, { prog = 1 },
            }) do
            quest.onKillBNpc(candidate(options), owned, 2102219)
        end

        quest.onKillBNpc(candidate(), owned, 2106207)
        quest.onKillBNpc(candidate(), { isValid = function() return false end }, 2102219)
        assert(attempts == 0)
    end)

    it('learns the command once and sends only EXP to native settlement', function()
        local commands = quest.rewards['command:learned'].commands
        assert(quest.settlement == 'native' and #commands == 1 and commands[1] == 27277)
        assert(quest.rewards['completion:event'].commands == nil)
        local valid = true
        local settlements, learns, learned = 0, 0, {}
        local options = {}
        local player = candidate(options)
        player.learnCommand = function(_, commandId)
            learns = learns + 1
            learned[commandId] = true
        end
        player.getQuest = function() return nil end
        local owned =
        {
            isValid = function() return valid end,
            settle = function(_, spec)
                settlements = settlements + 1
                assert(learned[27277] and spec.rewards.exp == 5340)
                assert(spec.rewards.commands == nil and spec.complete == true)
                assert(spec.milestone == 'completion:event' and spec.prog.from == 0 and spec.prog.to == 1)
                assert(spec.journal.phase == 1 and spec.cause == 'immediate')
                valid = false
                options.prog = 1
                return 'applied'
            end,
        }
        quest.onKillBNpc(player, owned, 2102219)
        quest.onKillBNpc(player, owned, 2102219)
        assert(settlements == 1 and learns == 1)
    end)

    it('can retry transient native settlement without duplicating the learned command', function()
        local valid = true
        local attempts, rewards, grants = 0, 0, 0
        local learned = false
        local options = {}
        local player = candidate(options)
        player.getQuest = function() return nil end
        player.learnCommand = function(_, commandId)
            assert(commandId == 27277)
            if not learned then
                grants = grants + 1
                learned = true
            end
        end
        local owned =
        {
            isValid = function() return valid end,
            settle = function(_, spec)
                attempts = attempts + 1
                assert(spec.rewards.exp == 5340 and spec.rewards.commands == nil)
                if attempts == 1 then return 'refused' end

                rewards = rewards + 1
                valid = false
                options.prog = 1
                return 'applied'
            end,
        }
        quest.onKillBNpc(player, owned, 2102219)
        assert(valid and grants == 1 and rewards == 0)
        quest.onKillBNpc(player, owned, 2102219)
        quest.onKillBNpc(player, owned, 2102219)
        assert(attempts == 2 and rewards == 1 and grants == 1)
    end)

    -- Fixture levels and the job are setup only; the offer and kill use the production runtime.
    it('accepts from Alberic and completes only a Dragoon kill with one command grant', function()
        local p = bahamut.test.walkthrough.start(
            {
                zoneId = bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS,
                mainSkill = bahamut.classId.PUG,
                level = 15,
                completed = { 111324 },
                gmLevel = 4,
            })
        local function chat(text)
            p.last = p.player:sendChat(text)
            p:expectSucceeded()
        end
        chat('!setjob dragoon')
        chat('!setplayerlevel 45')
        local alberic = p.app:scriptActorId(bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS, 'Alberic')
        assert(alberic ~= 0)
        p:trigger(alberic, 'talkDefault', 'talk'):expectSucceeded():expectDelegatedEvent('processEventALBERICStart')
        p:advanceEvent(0):expectSucceeded()
        p:assertNoQuest(questId)
        p:trigger(alberic, 'talkDefault', 'talk'):expectSucceeded():expectDelegatedEvent('processEventALBERICStart')
        p:advanceEvent(1):expectSucceeded()
        p:assertHasQuest(questId):assertPhase(questId, 0)
        local commands = quest.rewards['command:learned'].commands
        assert(#commands == 1 and commands[1] == 27277)
        assert(quest.rewards['completion:event'].exp == 5340)
        p:trigger(alberic, 'talkDefault', 'talk'):expectSucceeded():expectDelegatedEvent('processEvent000_ALBERICS')
        p:advanceEvent():expectSucceeded()

        assert(p.player:gotoZone(148))
        p.player:completeZoneIn()
        local function enemy(actorId, classId)
            p:registerMob({ actorId = actorId, classId = classId, zoneId = 148, hp = 100, hpMax = 100 })
            p:damageMob(actorId, 100):drain()
        end
        enemy(0x50080001, 2106207)
        p:assertHasQuest(questId)
        chat('!setjob lancer')
        enemy(0x50080002, 2102219)
        p:assertHasQuest(questId)
        chat('!setjob dragoon')
        enemy(0x50080003, 2102219)
        p:assertNoQuest(questId)
        enemy(0x50080004, 2102219)
        p:assertNoQuest(questId)
        chat('!addactions drg')
        local alreadyKnown = false
        for index = 1, #p.last.clientSends do
            local send = p.last.clientSends[index]
            if send.opcode == 0x0003 then
                local bytes = {}
                for offset = 0x25, 0x224 do
                    local value = send.payload[offset]
                    if value == nil or value == 0 then
                        break
                    end

                    bytes[#bytes + 1] = string.char(value)
                end

                alreadyKnown = alreadyKnown or table.concat(bytes):find('; 1 already known.', 1, true) ~= nil
            end
        end

        assert(alreadyKnown, 'Ring of Talons should be the single learned Dragoon command')
    end)
end)
