-- Armor-piece milestones retain the collected set independently of order.
return function(quest, armor)
    local firstProg = armor.firstProg
    local completeProg = firstProg + #armor.chests
    local function eligible(player)
        return player:getJob() == armor.job and quest:meetsLevelRequirement(player)
    end

    local function finishCollection(player, activeQuest, justApplied)
        -- A native milestone queued in this same completed coroutine is not
        -- yet exposed by getCharVar. Require every other persisted receipt;
        -- justApplied is only supplied after the distinct final transition
        -- succeeded, and native completion independently checks the new Prog.
        for _, chest in ipairs(armor.chests) do
            if chest.name ~= justApplied and quest:getCharVar(player, 'Milestone:gear:' .. chest.name) == 0 then
                return
            end
        end

        quest:transition(player,
            {
                milestone = 'completion:event',
                prog = { from = completeProg, to = completeProg + 1 },
                journal = { phase = armor.phase + 1 },
                cause = 'coroutineComplete',
                complete = true,
            }, activeQuest)
    end

    local collection =
    {
        check = function(player, prog) return prog >= firstProg and prog <= completeProg end,
        [armor.giverZone] = { [armor.giverName] = quest:progressEvent(armor.guidanceEvent) },
    }
    if armor.retryCompletionAtGiver then
        collection[armor.giverZone][armor.giverName] =
        {
            onTrigger = function(player, npc, activeQuest)
                -- Replay the real conversation to obtain a completed
                -- coroutine provenance before retrying native EXP settlement.
                quest:delegate(player, activeQuest, armor.guidanceEvent)
                local cancelled = player:isSceneCancelled()
                player:endEvent()
                if not cancelled and quest:getProg(player) == completeProg and eligible(player) and
                    bahamut.quest.isSameRun(quest, player, activeQuest, completeProg) then
                    finishCollection(player, activeQuest)
                end
            end,
        }
    end

    local actors = { armor.giverClass }
    local remaining = {}
    for _, chest in ipairs(armor.chests) do
        local milestone = 'gear:' .. chest.name
        local markerVar = 'Milestone:' .. milestone
        actors[#actors + 1] =
        {
            enpc = armor.chestClass,
            uniqueId = chest.name,
        }
        remaining[#remaining + 1] =
        {
            marker = chest.marker,
            when = function(player) return quest:getCharVar(player, markerVar) == 0 end,
        }
        local byZone = collection[chest.zone] or {}
        collection[chest.zone] = byZone
        byZone[chest.name] =
        {
            onTrigger = function(player, npc, activeQuest)
                local prog = quest:getProg(player)
                local function currentRun()
                    return eligible(player) and player:getZoneId() == chest.zone and
                        (chest.canCollect == nil or chest.canCollect(player, npc)) and
                        bahamut.quest.isSameRun(quest, player, activeQuest, prog)
                end
                if not currentRun() then
                    player:endEvent()
                    return
                end

                -- A refused final settlement leaves the collected set intact.
                -- A Dragoon may retry the completion at Alberic without
                -- replaying an already owned coffer reward.
                if prog == completeProg then
                    player:endEvent()
                    if not armor.retryCompletionAtGiver then
                        finishCollection(player, activeQuest)
                    end

                    return
                end

                if quest:getCharVar(player, markerVar) ~= 0 then
                    player:endEvent()
                    return
                end

                local reward = { items = { { itemId = chest.item, quantity = 1 } } }
                local bag = player:getItemPackage(bahamut.inventoryLocation.NORMAL)
                if not bag:hasItem(chest.item, 1) and
                    bahamut.questReward.check(player, reward) ~= bahamut.invError.SUCCESS then
                    player:endEvent()
                    return
                end

                quest:delegate(player, activeQuest, 'processEvent_getAF_info', chest.item)
                local cancelled = player:isSceneCancelled()
                player:endEvent()
                if cancelled or not currentRun() or quest:getCharVar(player, markerVar) ~= 0 then
                    return
                end

                bag = player:getItemPackage(bahamut.inventoryLocation.NORMAL)
                -- An interrupted grant can be acknowledged from the unique piece
                -- in the bag without granting it a second time.
                if not bag:hasItem(chest.item, 1) and
                    (bahamut.questReward.check(player, reward) ~= bahamut.invError.SUCCESS or
                        bahamut.questReward.grant(player, reward) ~= bahamut.invError.SUCCESS) then
                    return
                end

                if quest:transition(player,
                        {
                            milestone = milestone,
                            prog = { from = prog, to = prog + 1 },
                            journal = { phase = armor.phase },
                            cause = 'coroutineComplete',
                        }, activeQuest) ~= 'applied' then
                    return
                end

                if prog + 1 == completeProg then
                    finishCollection(player, activeQuest, chest.name)
                end
            end,
        }
    end

    quest.phases[armor.phase] = { enpcs = actors, markers = remaining }
    quest.phases[armor.phase + 1] = {}
    return collection
end
