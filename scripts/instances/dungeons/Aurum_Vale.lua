-- Aurum Vale's private admission lifecycle. The raid is not considered
-- cleared when a Dragoon collects equipment.
local rules = require('globals/aurum_vale')
local content = Instance:new({ name = rules.areaName, scope = 'privateArea' })

local function finish(starter, area, reason)
    local run = content:runOf(area)
    if run == nil or run.done then return end

    if run.lockoutArmed then
        starter:settleRaidLockout(rules.timerSlot, reason == 'abandon' and rules.abandonSeconds or rules.failSeconds)
    end

    local stillInside = content:ownerPresent(starter, area)
    content:clearRun(run)
    area:contentFinished()
    if stillInside then rules.warpOut(starter) end
end

function content.onCreate(starter, area, director)
    local run = content:begin(area,
        { ownerId = starter.actorId, startTime = starter:getServerTime(), firstGateOpened = false })
    local gate = area:spawnActor(5900016, 'Aurum_Golden_Pools_South_Barrier',
        rules.gate.x, rules.gate.y, rules.gate.z, 0)
    local terminal = area:spawnActor(1290003, 'Aurum_First_Magitek_Terminal',
        rules.terminal.x, rules.terminal.y, rules.terminal.z, 0)
    if gate == nil or terminal == nil then
        content:clearRun(run)
        area:contentFinished()
        return
    end

    run.gateActorId = gate.actorId
    director:addMember(terminal)

    -- The four Wasps are the opening defeat objective. The Diremites around
    -- the terminal may be slept: the original run activates with them alive.
    if not content:spawnTargets(run, area, director, rules.wasps) then
        content:clearRun(run)
        area:contentFinished()
        return
    end

    for _, spawnId in ipairs(rules.diremites) do
        local mob = content:spawnActive(area, spawnId)
        if mob == nil then
            content:clearRun(run)
            area:contentFinished()
            return
        end

        director:addMember(mob)
    end

    director:addMember(starter)
    director:addMember(director)
    director:startContentGroup()
end

function content.onUpdate(starter, area)
    local run = content:runOf(area)
    if run == nil or run.done then return end

    if not content:ownerPresent(starter, area) then
        finish(starter, area, 'abandon')
        return
    end

    if not run.lockoutArmed then
        if starter:armRaidLockout(rules.timerSlot, rules.abandonSeconds) ~= true then
            finish(starter, area, 'failed')
            return
        end

        run.lockoutArmed = true
    end

    if area.runElapsedSeconds >= rules.limitSeconds then
        finish(starter, area, 'failed')
        return
    end

    local living = false
    local terminalOccupied = false
    for player in area:getPlayers() do
        if player:getHP() > 0 then
            living = true
            local dx = player.positionX - rules.terminal.x
            local dz = player.positionZ - rules.terminal.z
            if math.abs(player.positionY - rules.terminal.y) <= rules.activationHeight and
                dx * dx + dz * dz <= rules.activationRadius * rules.activationRadius then
                terminalOccupied = true
            end
        end
    end

    if not living then
        finish(starter, area, 'failed')
        return
    end

    if not run.firstGateOpened and terminalOccupied and
        not content:targetsRemain(run, starter, content:mobsById(area:getMobs())) then
        local gate = starter:getActorInInstance(run.gateActorId)
        if gate == nil then
            finish(starter, area, 'failed')
            return
        end

        gate:playBgAnimation('hide', 5)
        run.firstGateOpened = true
        content:sendLine(area, bahamut.gameMessage.M52_TERMINAL_ACTIVATED_SOOTHING_WIND_FILLS)
    end
end

function content.onAbort(starter, area)
    finish(starter, area, 'abandon')
end

return content
