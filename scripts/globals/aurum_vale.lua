-- Aurum Vale entry and the private raid's armor collection boundary.
-- 1.21 [dev1212] admission/timers, superseded party cap by 1.22 [dev1362].
-- Client: InstanceRaidGuideAurumVale / NoQuestGuideBaseClass, raid row 6.
require('globals/interaction/content')

local rules =
{
    areaName = 'AurumVale',
    contentId = 6,
    directorPath = 'InstanceRaid/InstanceRaidAurumVale',
    contentPath = 'instances/dungeons/Aurum_Vale',
    zoneId = bahamut.zone.THE_AURUM_VALE,
    exteriorZone = bahamut.zone.COERTHAS_CENTRAL_LOWLANDS,
    minLevel = 45,
    minPartySize = 4,
    maxPartySize = 8,
    limitSeconds = 3600,
    timerSlot = 5,
    abandonSeconds = 900,
    failSeconds = 300,
    -- CALIBRATION: original 2012 entrance minimap registered to atlas 5500,
    -- with collision-floor verification. Never place arrivals on the gate.
    entry = { x = -686.000, y = 180.050, z = 1424.000, rot = 0, spawnType = 15 },
    -- CALIBRATION: return next to the original entrance guide.
    exit = { x = -368.258, y = 247.853, z = 1403.380, rot = -3.03, spawnType = 2 },
    -- Original Golden Pools southern gate: map layout 214, object 1479.
    gate = { x = -686.923, y = 171.343, z = 1359.910 },
    -- CALIBRATION: first terminal at the north bend with Vale Diremites in
    -- the 2012 Grade Six recording. The original floor is checked locally.
    terminal = { x = -670.250, y = 175.766, z = 1358.250 },
    activationRadius = 2.5,
    activationHeight = 3.0,
    wasps =
    {
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_WASP_1,
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_WASP_2,
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_WASP_3,
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_WASP_4,
    },
    diremites =
    {
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_DIREMITE_1,
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_DIREMITE_2,
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_DIREMITE_3,
        bahamut.battleNpcSpawn.THE_AURUM_VALE.VALE_DIREMITE_4,
    },
    prerequisites =
    {
        bahamut.quest.grandCompany.maelstrom.INTO_THE_DARK_LIMSA_LOMINSA,
        bahamut.quest.grandCompany.twinAdder.INTO_THE_DARK_GRIDANIA,
        bahamut.quest.grandCompany.immortalFlames.INTO_THE_DARK_ULDAH,
    },
}

local function completedDarkhold(player)
    for _, questId in ipairs(rules.prerequisites) do
        if player:hasCompletedQuest(questId) then return true end
    end

    return false
end

-- Native getPartyEntrants checks the ready human world party, including
-- leader, co-location, distance, current events and party scope. No trusts.
function rules.getEntrants(player)
    if player:getZoneId() ~= rules.exteriorZone or player:getPrivateArea() ~= nil then
        return nil, 'notAtEntrance'
    end

    local entrants = player:getPartyEntrants(rules.maxPartySize)
    if entrants == nil or #entrants + 1 < rules.minPartySize or #entrants + 1 > rules.maxPartySize then
        return nil, 'party'
    end

    local everyone = { player }
    for _, entrant in ipairs(entrants) do everyone[#everyone + 1] = entrant end

    local ids = {}
    local now = player:getServerTime()
    for _, member in ipairs(everyone) do
        if member:getLevel() < rules.minLevel or not (member:isDiscipleOfWar() or member:isDiscipleOfMagic()) then
            return nil, 'level'
        end

        if not completedDarkhold(member) then
            return nil, 'quest', member
        end

        if (member:getContentTimer(rules.timerSlot) or 0) > now then
            return nil, 'timer', member
        end

        if member ~= player then ids[#ids + 1] = member.actorId end
    end

    table.sort(ids)
    return ids
end

local function sameRoster(before, after)
    if before == nil or after == nil or #before ~= #after then return false end

    for index, actorId in ipairs(before) do
        if actorId ~= after[index] then return false end
    end

    return true
end

local function refuse(player, reason, member)
    if reason == 'quest' then
        player:sendGameMessage(getWorldMaster(), 52048, bahamut.messageType.SYSTEM, member, rules.contentId)
    elseif reason == 'timer' then
        player:sendMessage(bahamut.messageType.SYSTEM, '', string.format('%s is still waiting for the raid retry timer.', member:getName()))
    end

    player:sendGameMessage(getWorldMaster(), 52035, bahamut.messageType.SYSTEM, rules.contentId)
    player:endEvent()
end

function rules.offer(player)
    if player:getZoneId() ~= rules.exteriorZone or player:getPrivateArea() ~= nil then
        player:endEvent()
        return false
    end

    -- Original guide implements its own explanatory menu (choice 3 returns
    -- true, choice 4 false). The menu remains informative even for a solo
    -- player; acceptance still requires a native ready roster throughout.
    local before, beforeReason, beforeMember = rules.getEntrants(player)
    local enter = callClientFunction(player, 'askExplainInstanceRaid', rules.contentId,
        rules.minPartySize, rules.maxPartySize, rules.limitSeconds / 60, rules.minLevel)
    if enter ~= true and enter ~= 1 then
        player:endEvent()
        return false
    end

    local after, reason, member = rules.getEntrants(player)
    if not sameRoster(before, after) then
        refuse(player, reason or beforeReason, member or beforeMember)
        return false
    end

    player:endEvent()
    local area = player:getZone():createPartyContentArea(player, after, rules.maxPartySize,
        '/Area/PrivateArea/Occupancy/RaidDungeonSimple', rules.directorPath,
        rules.areaName, rules.directorPath, rules.zoneId)
    if area == nil then return false end

    local director = area:getContentDirector()
    player:addDirector(director)
    director:startDirector(false)
    player:setLoginDirector(director)
    player:sendGameMessage(getWorldMaster(), 52008, bahamut.messageType.SYSTEM, rules.contentId)
    player:kickEvent(director, 'raidPlayerNoticeEvent', true)

    local entry = rules.entry
    getWorldManager():changeZoneContent(player, area, entry.x, entry.y, entry.z, entry.rot, entry.spawnType)
    return true
end

function rules.warpOut(player)
    local exit = rules.exit
    getWorldManager():changeZone(player, nil, 0, exit.spawnType, exit.x, exit.y, exit.z, exit.rot, rules.exteriorZone)
end

function rules.runFor(player)
    local area = player:getPrivateArea()
    if player:getZoneId() ~= rules.zoneId or area == nil or area.name ~= rules.areaName then return nil end

    local live = getWorldManager():getPCInWorld(player:getName())
    if live == nil or live.actorId ~= player.actorId then return nil end

    local state = live:getContentState()
    if state == nil or state.zoneId ~= rules.zoneId or state.privateAreaName ~= rules.areaName or
        state.privateAreaType ~= 1 or state.directorPath ~= rules.directorPath or state.directorRunId == nil then
        return nil
    end

    local registry = Content:new({ name = rules.areaName })
    local run = registry:runOf({ runId = state.directorRunId })
    return run and not run.done and run or nil
end

function rules.canCollect(player, npc)
    local run = rules.runFor(player)
    return run ~= nil and run.firstGateOpened == true and npc.actorName == 'Drg0j4_Breeches' and
        npc.actorClassId == 1200164
end

Content.declare(rules.areaName, { script = rules.contentPath, noTrusts = true })
return rules
