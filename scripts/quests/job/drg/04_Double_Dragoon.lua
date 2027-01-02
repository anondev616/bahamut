-----------------------------------
-- Quest: Double Dragoon
-- Quest ID: 111324
-- Quest Actor: Drg0j4
-----------------------------------

---@type BahamutQuestEntity
local quest = Quest:new(bahamut.quest.job.dragoon.DOUBLE_DRAGOON)
local highlands = bahamut.zone.COERTHAS_CENTRAL_HIGHLANDS
local markers = bahamut.journalMarker.doubleDragoon
local chests =
{
    { zone = bahamut.zone.NORTHERN_THANALAN, name = 'Drg0j4_Armet',     item = bahamut.item.DRACHEN_ARMET,     marker = markers.ARMET },
    { zone = bahamut.zone.MOR_DHONA,         name = 'Drg0j4_Greaves',   item = bahamut.item.DRACHEN_GREAVES,   marker = markers.GREAVES },
    { zone = bahamut.zone.UGHAMARO_MINES,    name = 'Drg0j4_Gauntlets', item = bahamut.item.DRACHEN_GAUNTLETS, marker = markers.GAUNTLETS },
    {
        zone = bahamut.zone.THE_AURUM_VALE,
        name = 'Drg0j4_Breeches',
        item = bahamut.item.DRACHEN_BREECHES,
        marker = markers.BREECHES,
        canCollect = function(player, npc)
            local area = player:getPrivateArea()
            return area ~= nil and area.name == 'AurumVale' and area.type == 1 and
                require('globals/aurum_vale').canCollect(player, npc)
        end,
    },
}

quest.settlement = 'native'
quest.rewards = { ['completion:event'] = { exp = 5340 } }

local function eligible(player)
    return player:getJob() == bahamut.jobId.DRG and quest:meetsLevelRequirement(player)
end

quest.canAcceptQuest = function(player)
    return quest:isUntaken(player) and eligible(player) and
        player:hasCompletedQuest(bahamut.quest.job.dragoon.UNFADING_SCARS)
end

quest.canCompleteQuest = function()
    return false
end

quest.offers =
{
    {
        [highlands] =
        {
            ['Alberic'] =
            {
                onSpawnGraphic = bahamut.questGraphic.AVAILABLE,
                onTrigger = quest:offerStep('processEvent_ALBERIC_Start', 'Drg0j4'),
            },
        },
    },
}

local function meeting(player, npc, activeQuest)
    if not eligible(player) then
        player:endEvent()
        return
    end

    local answer = quest:delegate(player, activeQuest, 'contentsJoinAskInBasaClass')
    if answer ~= 1 or not eligible(player) or not bahamut.quest.isSameRun(quest, player, activeQuest, 0) then
        player:endEvent()
        return
    end

    quest:delegate(player, activeQuest, 'processEvent_NQ_Drg0j410')
    player:endEvent()
    if eligible(player) and bahamut.quest.isSameRun(quest, player, activeQuest, 0) then
        quest:advanceTo(player, 1, 'meeting:finished')
    end
end

quest.phases =
{
    [0] =
    {
        markers = { markers.MEETING },
        enpcs =
        {
            bahamut.enpcClass.ALBERIC,
            { enpc = bahamut.enpcClass.OBJECTIVE_TRIGGER, uniqueId = 'Drg0j4_Meeting', icon = bahamut.questIcon.HIDE, talk = false, push = true },
        },
    },
}

local collection = require('globals/job_armor')(quest,
    {
        job = bahamut.jobId.DRG,
        firstProg = 1,
        phase = 1,
        chests = chests,
        chestClass = bahamut.enpcClass.DRACHEN_CHEST,
        giverClass = bahamut.enpcClass.ALBERIC,
        giverZone = highlands,
        giverName = 'Alberic',
        guidanceEvent = 'processEvent_ALBERIC_Guidance',
        retryCompletionAtGiver = true,
    })

quest.sections =
{
    {
        check = function(player, prog) return prog == 0 end,
        [highlands] =
        {
            ['Alberic'] = quest:progressEvent('processEvent_ALBERIC_Hint'),
            ['Drg0j4_Meeting'] = { onPush = meeting },
        },
    },
    collection,
}

return quest
