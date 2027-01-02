-- Content: SimpleContentDrg0j601
local simpleQuestDuty = require('globals/simple_quest_duty')
local targets = bahamut.battleNpcSpawn.COERTHAS_CENTRAL_HIGHLANDS

local content = simpleQuestDuty(
    {
        name = 'SimpleContentDrg0j601',
        questId = bahamut.quest.job.dragoon.INTO_THE_DRAGONS_MAW,
        battleProg = 0,
        retryPhase = 0,
        enemyName = bahamut.displayName.ESTINIEN_WYRMBLOOD,
        boundary = { x = 610, z = 562 },
        eject = { x = 596, y = 219.39, z = 562, rot = 1.57 },
        targets = { targets.ESTINIEN, targets.GREYWINE },
    })

return content
