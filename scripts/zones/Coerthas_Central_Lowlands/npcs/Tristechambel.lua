-- Sir Tristechambel, Aurum Vale's original public entrance guide.
local aurumVale = require('globals/aurum_vale')

---@type BahamutActorScript
local entity = {}

function entity.init(_npc)
    -- Existing InstanceRaidGuide NPC init shape. The original subclass loads
    -- its own text and uses no subclass-specific constructor arguments.
    return false, false, 0, 0, 0x1eb, 0x2
end

function entity.onEventStarted(player, _npc, triggerName)
    if triggerName ~= 'talkDefault' then
        player:endEvent()
        return
    end

    aurumVale.offer(player)
end

return entity
