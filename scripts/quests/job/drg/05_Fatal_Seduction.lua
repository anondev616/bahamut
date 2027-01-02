-----------------------------------
-- Quest: Fatal Seduction
-- Quest ID: 111325
-- Quest Actor: Drg0j5
-- xivl-client-data:docs/quest-marker-rows.md (quest marker 11226401)
-- Seq 0: Defeat Stollenwurm in Coerthas Western Highlands as a Dragoon
-- Seq 1: Completed
-- xivl-captures:studies/elemen-quest-rewards-walkthroughs/derived/quest-walkthroughs.csv (111325)
-----------------------------------

---@type BahamutQuestEntity
local quest = Quest:new(bahamut.quest.job.dragoon.FATAL_SEDUCTION)

quest.settlement = 'native'

-- Reward owner: xivl-decomp:docs/script/job-action-grants.md.
quest.rewards =
{
    ['completion:event'] = { exp = 5340 },
    ['command:learned'] = { commands = { bahamut.action.RING_OF_TALONS } },
}

quest.canAcceptQuest = function(player)
    return quest:isUntaken(player) and quest:meetsLevelRequirement(player) and
        player:getJob() == bahamut.jobId.DRG and
        player:hasCompletedQuest(bahamut.quest.job.dragoon.DOUBLE_DRAGOON)
end

quest.canCompleteQuest = function()
    return false
end

quest.phases =
{
    [0] =
    {
        enpcs = { bahamut.enpcClass.ALBERIC },
        markers = { bahamut.journalMarker.fatalSeduction.STOLLENWURM },
    },
    [1] = {},
}

quest.onKillBNpc = function(player, activeQuest, bnpcClassId)
    if bnpcClassId ~= bahamut.bnpcClass.STOLLENWURM or
        player:getZoneId() ~= bahamut.zone.COERTHAS_WESTERN_HIGHLANDS or
        player:getJob() ~= bahamut.jobId.DRG or not quest:meetsLevelRequirement(player) or
        not bahamut.quest.isSameRun(quest, player, activeQuest, 0) then
        return
    end

    -- Native settlement cannot grant commands; learning an owned command is idempotent.
    for _, commandId in ipairs(quest.rewards['command:learned'].commands) do
        player:learnCommand(commandId)
    end

    quest:transition(player,
        {
            milestone = 'completion:event',
            prog = { from = 0, to = 1 },
            journal = { phase = 1 },
            cause = 'immediate',
            complete = true,
        }, activeQuest)
end

quest.offers =
{
    {
        [bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS] =
        {
            ['Alberic'] =
            {
                onSpawnGraphic = bahamut.questGraphic.AVAILABLE,
                onTrigger = quest:offerStep('processEventALBERICStart', 'Drg0j5'),
            },
        },
    },
}

quest.sections =
{
    {
        check = function(player, prog)
            return prog == 0
        end,

        [bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS] =
        {
            ['Alberic'] = quest:progressEvent('processEvent000_ALBERICS'),
        },
    },
}

return quest
