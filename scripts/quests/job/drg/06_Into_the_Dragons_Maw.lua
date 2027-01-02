-----------------------------------
-- Quest: Into the Dragon's Maw
-- Quest ID: 111326
-- Quest Actor: Drg0j6
-- xivl-client-data:docs/quest-marker-rows.md (quest markers 11226502 and 11226503)
-- xivl-captures:studies/elemen-quest-rewards-walkthroughs/derived/quest-walkthroughs.csv (111326)
-----------------------------------

---@type BahamutQuestEntity
local quest = Quest:new(bahamut.quest.job.dragoon.INTO_THE_DRAGONS_MAW,
    'Quest/SimpleQuestBattle/QuestDirectorDrg0j601')

quest.settlement = 'native'
quest.rewards =
{
    ['completion:event'] = { items = { { itemId = bahamut.item.DRACHEN_MAIL, quantity = 1 } } },
    ['command:learned'] = { commands = { bahamut.action.DRAGONFIRE_DIVE } },
}

local function eligible(player)
    return player:getJob() == bahamut.jobId.DRG and quest:meetsLevelRequirement(player)
end

quest.canAcceptQuest = function(player)
    return quest:isUntaken(player) and eligible(player) and
        player:hasCompletedQuest(bahamut.quest.job.dragoon.FATAL_SEDUCTION)
end

quest.canCompleteQuest = function()
    return false
end

local zone = bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS
local contentName = 'SimpleContentDrg0j601'
local dutyPost = { x = 604.10, y = 219.39, z = 561.96, rot = 1.57 }

quest.contentAreas =
{
    duel =
    {
        path = '/Area/PrivateArea/Content/PrivateAreaMasterSimpleContent',
        actor = 'Drg0j601',
        content = contentName,
        contentZoneId = zone,
        from = 'currentArea',
        maxPartySize = 8,
    },
}

quest.journalByProg = { [0] = 0, [20] = 2, [30] = 3 }
local markers = bahamut.journalMarker.intoTheDragonsMaw
quest.phases =
{
    [0] =
    {
        markers = { markers.DUTY_ENTRY },
        enpcs =
        {
            bahamut.enpcClass.ALBERIC,
            { enpc = bahamut.enpcClass.OBJECTIVE_TRIGGER, uniqueId = 'Drg0j6_Battle_Entry', icon = bahamut.questIcon.HIDE, talk = false, push = true },
        },
    },
    [2] = { enpcs = { bahamut.enpcClass.ALBERIC }, markers = { markers.ALBERIC_REPORT } },
    [3] = {},
}

local function inDuty(player)
    local area = player:getPrivateArea()
    return area ~= nil and area.name == contentName
end

-- As in Eye of the Dragon, only the starter receives credit.
quest.onEventStarted = function(player, actor, triggerName)
    local activeQuest = player:getQuest(quest.questId)
    if activeQuest == nil then
        -- A party member without the quest shares the director but not the credit.
        player:endEvent()
        return
    end

    -- questBaseRewardSeting lifts the loading veil noticeEvent armed.
    dismissNowLoadingVeil(player, activeQuest)
    player:endEvent()
    -- A helper who holds the quest owns no content area and waits for no win.
    if not player:ownsContentArea() or not bahamut.quest.isSameRun(quest, player, activeQuest, 0) then
        return
    end

    -- The content group skips the zone-in derive, so the rows are derived here.
    activeQuest:updateENpcs()

    local function stillWinning()
        return bahamut.quest.isSameRun(quest, player, activeQuest, 0) and inDuty(player) and eligible(player)
    end

    waitForSignal(bahamut.instance.outcomes[contentName].winSignal)
    if not stillWinning() then
        return
    end

    -- The noticeEvent stays open until the teardown.
    kickEventContinue(player, actor, 'noticeEvent', 'noticeEvent')
    if stillWinning() then
        quest:delegate(player, activeQuest, 'processEvent020')
    end

    if not stillWinning() then
        player:endEvent()
        return
    end

    -- Captured order on the Warrior win: the toast, its log line, then the journal line.
    player:sendUserData('attention', getWorldMaster(), '', bahamut.gameMessage.QUEST_OBJECTIVES_COMPLETE,
        quest.questId)
    player:sendGameMessage(getWorldMaster(), bahamut.gameMessage.QUEST_OBJECTIVES_COMPLETE,
        bahamut.messageType.SYSTEM, quest.questId)
    if quest:advanceTo(player, 20, 'duel:defeated') ~= 'applied' then
        player:endEvent()
        return
    end

    player:sendGameMessage(getWorldMaster(), bahamut.gameMessage.UNBOUND_FROM_DUTY, bahamut.messageType.SYSTEM)
    player:endEvent()
    player:getZone():contentFinished()
    getWorldManager():changeZone(player, nil, 0, 15, dutyPost.x, dutyPost.y, dutyPost.z, dutyPost.rot,
        zone)
end

local function enterDuel(player, npc, activeQuest)
    if not eligible(player) then
        quest:delegate(player, activeQuest, 'processEventChuui2')
        player:endEvent()
        return
    end

    local entrants = quest:getContentEntrants(player, 'duel')
    if entrants == nil then
        player:sendMessage(bahamut.messageType.SYSTEM, '', 'Your party cannot enter this duty together.')
        player:endEvent()
        return
    end

    local answer = quest:delegate(player, activeQuest, 'contentsJoinAskInBasaClass')
    local cancelled = player:isSceneCancelled()
    if answer == 1 and not cancelled and eligible(player) and bahamut.quest.isSameRun(quest, player, activeQuest, 0) then
        quest:delegate(player, activeQuest, 'processEvent010')
        cancelled = player:isSceneCancelled()
    end

    player:endEvent()
    if answer == 1 and not cancelled and eligible(player) and bahamut.quest.isSameRun(quest, player, activeQuest, 0) then
        quest:enterContent(player, 'duel', dutyPost, entrants)
    end
end

local function reportVictory(player, npc, activeQuest)
    if not eligible(player) then
        quest:delegate(player, activeQuest, 'processEventChuui2')
        player:endEvent()
        return
    end

    local reward = quest.rewards['completion:event']
    if bahamut.questReward.check(player, reward) ~= bahamut.invError.SUCCESS then
        player:endEvent()
        return
    end

    quest:delegate(player, activeQuest, 'processEvent030')
    local cancelled = player:isSceneCancelled()
    player:endEvent()
    if cancelled or not eligible(player) or not bahamut.quest.isSameRun(quest, player, activeQuest, 20) or
        bahamut.questReward.check(player, reward) ~= bahamut.invError.SUCCESS then
        return
    end

    -- Native settlement owns the mail. Learning an owned command is idempotent on retry.
    player:learnCommand(quest.rewards['command:learned'].commands[1])
    quest:transition(player,
        {
            milestone = 'completion:event',
            prog = { from = 20, to = 30 },
            journal = { phase = 3 },
            cause = 'coroutineComplete',
            complete = true,
        }, activeQuest)
end

quest.offers =
{
    {
        [zone] =
        {
            ['Alberic'] =
            {
                onSpawnGraphic = bahamut.questGraphic.AVAILABLE,
                onTrigger = quest:offerStep('processEventALBERICStart', 'Drg0j6'),
            },
        },
    },
}

quest.sections =
{
    {
        check = function(player, prog) return prog == 0 end,
        [zone] =
        {
            ['Alberic'] = quest:progressEvent('processEventALBERICHint'),
            ['Drg0j6_Battle_Entry'] = { onPush = enterDuel },
        },
    },
    {
        check = function(player, prog) return prog == 20 end,
        [zone] =
        {
            ['Alberic'] = { onSpawnGraphic = bahamut.questGraphic.COMPLETE, onTrigger = reportVictory },
        },
    },
}

return quest
