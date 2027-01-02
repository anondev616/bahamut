local rules = require('globals/aurum_vale')
local director = Director:new(rules.directorPath)

function director.onEventStarted(player, thisDirector, eventName)
    if eventName ~= 'raidPlayerNoticeEvent' then
        player:endEvent()
        return
    end

    local run = rules.runFor(player)
    if run == nil then
        player:endEvent()
        return
    end

    -- InstanceRaidAurumVale inherits startEvent from InstanceRaidBaseClass.
    -- No verified opening scene key; the client's explicit "none" branch
    -- performs the loading fade and opens its native count-down widget.
    callClientFunction(player, 'startEvent', 'none', thisDirector, false,
        rules.contentId, run.startTime, run.startTime + rules.limitSeconds, 0)
    player:endEvent()
end

return director
