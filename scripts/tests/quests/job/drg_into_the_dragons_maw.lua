-----------------------------------
-- Spec: Into the Dragon's Maw
-----------------------------------

dofile('scripts/tests/helpers/walkthrough.lua')
dofile('scripts/tests/helpers/msq_sandbox.lua')
dofile('scripts/tests/helpers/content_sandbox.lua')
dofile('scripts/enum/actor_state.lua')
dofile('scripts/enum/actor_id.lua')
dofile('scripts/enum/quest.lua')
dofile('scripts/enum/class_name.lua')
dofile('scripts/enum/zone.lua')
dofile('scripts/enum/action.lua')
dofile('scripts/enum/enpc_class.lua')
dofile('scripts/enum/quest_icon.lua')
dofile('scripts/enum/quest_graphic.lua')
dofile('scripts/enum/journal_marker.lua')
dofile('scripts/enum/item.lua')
dofile('scripts/enum/inventory_location.lua')
dofile('scripts/enum/inv_error.lua')
dofile('scripts/enum/display_name.lua')
dofile('scripts/enum/battle_npc_spawn.lua')
dofile('scripts/data/instance_routes.lua')

describe("Into the Dragon's Maw", function()
    local questId = 111326
    local questPath = 'scripts/quests/job/drg/06_Into_the_Dragons_Maw.lua'
    local zone = bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS
    local contentName = 'SimpleContentDrg0j601'
    local directorPath = 'Quest/SimpleQuestBattle/QuestDirectorDrg0j601'
    local winSignal = 'drg0j6EnemiesDefeated'
    local progName = 'Quest[' .. questId .. ']Prog'
    local previous
    local quest

    before_each(function()
        previous = bahamut.quest._byQuestId[questId]
        quest = bahamut.test.msq.loadFixtureScript(questPath)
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
                if id == questId then return options.completed == true end

                assert(id == 111325)
                return options.prerequisite ~= false
            end,
            getClass = function() return options.class or 8 end,
            getJob = function() return options.job or 19 end,
            getClassLevel = function(_, classId)
                if classId == 2 then return options.pugilist or 15 end

                return options.level or 50
            end,
            getCharVar = function(_, name)
                if name == progName then return options.prog or 0 end

                return 0
            end,
            isSceneCancelled = function() return options.cancelled == true end,
            endEvent = function() end,
        }
    end

    it('requires Fatal Seduction, active Dragoon 50 and Pugilist 15', function()
        assert(quest.canAcceptQuest(candidate()))
        for _, options in ipairs(
            {
                { prerequisite = false }, { job = 0 }, { class = 2 },
                { level = 49 }, { pugilist = 14 }, { held = true }, { completed = true },
            }) do
            assert(not quest.canAcceptQuest(candidate(options)))
        end
    end)

    it('declares the duty, original journal markers and separate reward grant', function()
        local reward = quest.rewards['completion:event']
        assert(quest.settlement == 'native' and reward.commands == nil)
        assert(#reward.items == 1 and reward.items[1].itemId == 8032704 and reward.items[1].quantity == 1)
        local commands = quest.rewards['command:learned'].commands
        assert(#commands == 1 and commands[1] == 27268)
        assert(quest.canCompleteQuest() == false)
        local area = quest.contentAreas.duel
        assert(area.content == contentName and area.actor == 'Drg0j601' and area.contentZoneId == zone)
        assert(quest.phases[0].markers[1] == 11226502 and quest.phases[2].markers[1] == 11226503)
        assert(quest.journalByProg[0] == 0 and quest.journalByProg[20] == 2 and quest.journalByProg[30] == 3)
        local entry = quest.phases[0].enpcs[2]
        assert(entry.uniqueId == 'Drg0j6_Battle_Entry' and entry.push == true and entry.talk == false)
        assert(bahamut.instance.lookup[contentName] == 'Coerthas_Central_Highlands/Into_the_Dragons_Maw')
        assert(bahamut.instance.outcomes[contentName].winSignal == winSignal)
        assert(bahamut.battleNpcSpawn.COERTHAS_CENTRAL_HIGHLANDS.ESTINIEN == 143920)
        assert(bahamut.battleNpcSpawn.COERTHAS_CENTRAL_HIGHLANDS.GREYWINE == 143921)
    end)

    it('does not enter the duty after the invitation or intro is cancelled', function()
        local options = {}
        local player = candidate(options)
        local active = { isValid = function() return not options.stale end }
        local entered = 0
        quest.getContentEntrants = function() return { player } end
        quest.enterContent = function()
            entered = entered + 1
        end
        local trigger = quest.sections[1][zone].Drg0j6_Battle_Entry.onPush
        for _, cancelAt in ipairs({ 'contentsJoinAskInBasaClass', 'processEvent010' }) do
            options.cancelled = false
            quest.delegate = function(_, _, _, event)
                options.cancelled = event == cancelAt
                return 1
            end
            trigger(player, nil, active)
        end

        assert(entered == 0)
        options.cancelled = false
        quest.delegate = function(_, _, _, event)
            options.stale = event == 'processEvent010'
            return 1
        end
        trigger(player, nil, active)
        assert(entered == 0)
        options.stale = false
        quest.delegate = function() return 1 end
        trigger(player, nil, active)
        assert(entered == 1)
    end)

    it('refuses a cancelled, stale or wrong-job report and settles the mail once', function()
        local options = { prog = 20 }
        local player = candidate(options)
        local learned, settlements = 0, 0
        local active =
        {
            isValid = function() return not options.stale end,
            settle = function(_, spec)
                assert(learned == 1 and spec.complete and spec.prog.from == 20 and spec.prog.to == 30)
                assert(spec.rewards.commands == nil and spec.rewards.items[1].itemId == 8032704)
                settlements = settlements + 1
                options.stale = true
                options.prog = 30
                return 'applied'
            end,
        }
        player.getQuest = function() return active end
        player.learnCommand = function(_, commandId)
            assert(commandId == 27268)
            learned = learned + 1
        end
        local priorCheck = bahamut.questReward.check
        bahamut.questReward.check = function()
            return options.full and bahamut.invError.FULL or bahamut.invError.SUCCESS
        end
        local ok, err = pcall(function()
            local trigger = quest.sections[2][zone].Alberic.onTrigger
            options.full = true
            quest.delegate = function() error('full inventory should refuse before the scene') end
            trigger(player, nil, active)
            options.full = false
            quest.delegate = function() options.full = true end
            trigger(player, nil, active)
            options.full = false
            quest.delegate = function() options.cancelled = true end
            trigger(player, nil, active)
            options.cancelled = false
            quest.delegate = function() options.stale = true end
            trigger(player, nil, active)
            options.stale = false
            quest.delegate = function() options.job = 0 end
            trigger(player, nil, active)
            assert(learned == 0 and settlements == 0)
            options.job = 19
            quest.delegate = function() end
            trigger(player, nil, active)
            trigger(player, nil, active)
            assert(learned == 1 and settlements == 1)
        end)
        bahamut.questReward.check = priorCheck
        assert(ok, err)
    end)

    it('requires both exact duty targets, and removal alone is not a defeat', function()
        local env = setmetatable({ bahamut = setmetatable({}, { __index = bahamut }) }, { __index = _G })
        bahamut.test.content.load(env)
        env.require = function(name)
            assert(name == 'globals/simple_quest_duty')
            local chunk = assert(loadfile('scripts/globals/simple_quest_duty.lua'))
            setfenv(chunk, env)
            return chunk()
        end
        local area = { runId = 1 }
        local mobs, spawned, started = {}, {}, false
        env.getWorldManager = function()
            return
            {
                spawnBattleNpcById = function(id, actualArea)
                    assert(actualArea == area)
                    local mob =
                    {
                        actorId = id,
                        hp = 1,
                        changeState = function(_, state) assert(state == bahamut.actorState.ACTIVE) end,
                        getHP = function(self) return self.hp end,
                    }
                    mobs[id] = mob
                    spawned[#spawned + 1] = id
                    return mob
                end,
            }
        end
        local player =
        {
            actorId = 1,
            getQuest = function(_, id)
                assert(id == questId)
                return {}
            end,
            getActorInInstance = function(_, id) return mobs[id] end,
        }
        local director =
        {
            addMember = function() end,
            startContentGroup = function() started = true end,
        }
        local chunk = assert(loadfile('scripts/instances/quests/Coerthas_Central_Highlands/Into_the_Dragons_Maw.lua'))
        setfenv(chunk, env)
        local content = chunk()
        content.onCreate(player, area, director)
        assert(started and #spawned == 2 and spawned[1] == 143920 and spawned[2] == 143921)
        local run = content:runOf(area)
        assert(content:targetsRemain(run, player, mobs))
        mobs[143920].hp = 0
        local greywine = mobs[143921]
        mobs[143921] = nil
        assert(content:targetsRemain(run, player, {}), 'an absent second actor is not a KO')
        mobs[143921] = greywine
        greywine.hp = 0
        assert(not content:targetsRemain(run, player, {}))
    end)

    -- The native walkthrough uses fixture levels and predecessor completion only.
    it('accepts, defeats both duty enemies and awards the mail on the report', function()
        local p = bahamut.test.walkthrough.start(
            {
                zoneId = zone,
                mainSkill = bahamut.classId.PUG,
                level = 15,
                completed = { 111325 },
                gmLevel = 4,
            })
        p.last = p.player:sendChat('!setjob dragoon')
        p:expectSucceeded()
        p.last = p.player:sendChat('!setplayerlevel 50')
        p:expectSucceeded()
        local alberic = p.app:scriptActorId(zone, 'Alberic')
        local entry = p.app:scriptActorId(zone, 'Drg0j6_Battle_Entry')
        assert(alberic ~= 0 and entry ~= 0)
        p:trigger(alberic, 'talkDefault', 'talk'):expectSucceeded():expectDelegatedEvent('processEventALBERICStart')
        p:advanceEvent(0):expectSucceeded()
        p:assertNoQuest(questId)
        p:trigger(alberic, 'talkDefault', 'talk'):expectSucceeded():expectDelegatedEvent('processEventALBERICStart')
        p:advanceEvent(1):expectSucceeded()
        p:assertHasQuest(questId):assertPhase(questId, 0)
        p:trigger(entry, 'pushDefault', 'push'):expectSucceeded():expectDelegatedEvent('contentsJoinAskInBasaClass')
        p:advanceEvent(1):expectSucceeded():expectDelegatedEvent('processEvent010')
        p:advanceEvent():expectSucceeded()
        p:assertZone(zone):assertPrivateArea(contentName, 1)
        p.player:completeZoneIn()
        local director = p:findDirector(directorPath)
        p:trigger(director, 'noticeEvent', 5):expectSucceeded():expectDelegatedEvent('questBaseRewardSeting')
        p.last = p.player:updateEvent(director, 5)
        p:assertWaitSignal(winSignal)
        p:tickContentUpdate():drain()
        local function enemyId(member)
            return 1073741824 + zone * 524288 + 0x40000 + member
        end
        p:damageMob(enemyId(111), 60000)
        p:tickContentUpdate():drain()
        assert(p.player:getCharVar(progName) == 0, 'one defeat is not a duty win')
        p:damageMob(enemyId(110), 60000)
        for _ = 1, 11 do p:tickContentUpdate():drain() end

        p:trigger(director, 'noticeEvent', 5):expectSucceeded():expectDelegatedEvent('processEvent020')
        p:advanceEvent():expectSucceeded():expectEnd()
        p:assertPhase(questId, 2):assertZone(zone):assertPublicArea()
        p.player:completeZoneIn()
        assert(p.player:itemCount(bahamut.inventoryLocation.NORMAL, 8032704) == 0)
        p:trigger(alberic, 'talkDefault', 'talk'):expectSucceeded():expectDelegatedEvent('processEvent030')
        p:advanceEvent():expectSucceeded()
        p:assertNoQuest(questId)
        assert(p.player:itemCount(bahamut.inventoryLocation.NORMAL, 8032704) == 1)
    end)
end)
