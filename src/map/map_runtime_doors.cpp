#include "map_runtime.h"
#include "map_runtime_internal.h"
#include "map_runtime_movement.h"

#include "actor/script/script_actor_init_params.h"
#include "actor/script/script_actors.h"
#include "actor/system_actor_spawn.h"
#include "log/log.h"
#include "protocol/game/c2s/0x0003_chat.h"
#include "protocol/game/s2c/0x00d9_play_bg_animation.h"

#include <algorithm>
#include <cmath>
#include <string>
#include <unordered_map>

namespace bahamut::map
{

void MapRuntimeMovement::ConfigureStrongholdGates()
{
    strongholdGates_.clear();
    const auto catalog = runtime_.luaRuntime_ ? runtime_.luaRuntime_->GetApproachDoorCatalog() : nullptr;
    if (!catalog)
    {
        return;
    }
    for (const auto& binding : catalog->guardedGates)
    {
        const auto& definitions = runtime_.forcedInstanceActorSpawn_;
        const auto  actor       = std::ranges::find(definitions, binding.uniqueId, &ScriptActorSpawnDefinition::uniqueId);
        if (actor == definitions.end())
        {
            continue; // Another map process owns this zone.
        }
        if (actor->spawnKind != kActorSpawnKindMapObjDoorServer || actor->actorClassId != 5900015 ||
            !actor->mapObjectProperties || !actor->privateAreaName.empty())
        {
            ShowErrorFmt("stronghold gate {} must be a public DoorServer", binding.uniqueId);
            continue;
        }
        PublicStrongholdGate gate{ actor->actorId, binding.openMessage, binding.closeMessage, binding.keepers, {}, false };
        SetStrongholdGateOpen(gate, false, false);
        const bool valid = std::ranges::all_of(binding.keepers, [&](std::uint32_t id)
                                               {
                                                   const auto keeper = runtime_.ambientMobDefinitions_.find(id);
                                                   return keeper != runtime_.ambientMobDefinitions_.end() && keeper->second.spawn.zoneId == actor->zoneId &&
                                                          keeper->second.privateAreaName.empty() && !keeper->second.contentInstanceId &&
                                                          keeper->second.sharedSlotKey.empty() && keeper->second.respawnTimeSeconds > 0;
                                               });
        if (!valid)
        {
            ShowErrorFmt("stronghold gate {} has an unavailable or incompatible keeper; remains closed", binding.uniqueId);
            continue;
        }
        strongholdGates_.push_back(std::move(gate));
    }
}

void MapRuntimeMovement::SetStrongholdGateOpen(PublicStrongholdGate& gate, bool open, bool broadcast)
{
    auto& definitions = runtime_.forcedInstanceActorSpawn_;
    auto  actor       = std::ranges::find(definitions, gate.actorId, &ScriptActorSpawnDefinition::actorId);
    if (actor == definitions.end() || !actor->mapObjectProperties)
    {
        return;
    }
    const auto properties    = *actor->mapObjectProperties;
    actor->encodedInitParams = BuildScriptActorInitParams(actor->classPath, actor->actorClassId, BuildDoorServerInitReturnParams(properties.layout, properties.instance, open));
    gate.open                = open;
    if (!broadcast)
    {
        return;
    }
    auto packet = protocol::map::BuildPlayBGAnimationPacket(actor->actorId, open ? "open" : "clos");
    if (!packet)
    {
        return;
    }
    for (const auto sessionId : runtime_.sessions_.SessionIds())
    {
        const MapSession* session = runtime_.sessions_.GetSession(sessionId);
        if (session && session->character && !session->character->currentContentInstanceId &&
            session->character->currentPrivateArea.value_or("").empty() &&
            std::ranges::find(session->streamedActorIds, actor->actorId) != session->streamedActorIds.end())
        {
            runtime_.AppendPendingSessionSends(sessionId, { *packet });
            auto notice = runtime_.SendGameMessage(sessionId, kWorldMasterActorId, kWorldMasterActorId, open ? gate.openMessage : gate.closeMessage, protocol::map::kMessageTypeSystem);
            if (notice.Succeeded())
            {
                runtime_.AppendPendingSessionSends(sessionId, std::move(notice.clientSends));
            }
        }
    }
}

void MapRuntimeMovement::OnGatekeeperDefeated(std::uint32_t id)
{
    for (auto& gate : strongholdGates_)
    {
        if (gate.open || std::ranges::find(gate.keepers, id) == gate.keepers.end())
        {
            continue;
        }
        // Open on the last battle KO. A temporarily absent live guard, including
        // a GM despawn, is not a kill; an already removed genuine corpse counts.
        const bool cleared = std::ranges::all_of(gate.keepers, [&](std::uint32_t member)
                                                 {
                                                     const auto& definition = runtime_.ambientMobDefinitions_.at(member);
                                                     const auto* guard      = runtime_.mobs_.Get(definition.spawn.actorId);
                                                     return gate.defeated.contains(member) || (guard && guard->currentAIState == MobAIState::Dead);
                                                 });
        if (cleared)
        {
            SetStrongholdGateOpen(gate, true, true);
        }
        return;
    }
}

bool MapRuntimeMovement::OnGatekeeperCorpseRemoved(std::uint32_t id, std::uint64_t generation, std::uint64_t nowMillis)
{
    for (auto& gate : strongholdGates_)
    {
        if (std::ranges::find(gate.keepers, id) == gate.keepers.end())
        {
            continue;
        }
        if (!gate.defeated.emplace(id, generation).second)
        {
            return true;
        }
        const auto& definition                                                                                         = runtime_.ambientMobDefinitions_.at(id);
        runtime_.ambientMobRuntimeStates_[runtime_detail::AmbientMobLifecycleKey(definition)].automaticRespawnDisabled = true;
        if (gate.defeated.size() == gate.keepers.size())
        {
            if (!gate.open)
            {
                SetStrongholdGateOpen(gate, true, true);
            }
            // Retail keeper groups do not start repopping while their partners still live.
            for (auto [member, memberGeneration] : gate.defeated)
            {
                runtime_.ScheduleAmbientMobRespawn(runtime_.ambientMobDefinitions_.at(member), nowMillis, memberGeneration);
            }
        }
        return true;
    }
    return false;
}

void MapRuntimeMovement::OnGatekeeperSpawned(std::uint32_t id)
{
    for (auto& gate : strongholdGates_)
    {
        if (!gate.defeated.erase(id))
        {
            continue;
        }
        if (gate.open)
        {
            gate.defeated.clear();
            SetStrongholdGateOpen(gate, false, true);
        }
        return;
    }
}

void MapRuntimeMovement::InvalidateApproachDoors()
{
    approachDoorsStale_ = true;
}

void MapRuntimeMovement::ResolveApproachDoorStates(const ApproachDoorCatalog& catalog)
{
    approachDoorsStale_ = false;
    approachDoors_.clear();
    approachDoorIndex_.clear();
    auto resolved = ResolveApproachDoors(catalog, *runtime_.scriptActorLookup_, runtime_.forcedInstanceActorSpawn_);
    if (!resolved.rejection.empty())
    {
        ShowErrorFmt("gamedata: approach door table refused: {}", resolved.rejection);
        return;
    }
    if (!resolved.skippedZones.empty())
    {
        auto&       zones = resolved.skippedZones;
        const auto  count = zones.size();
        std::string names;
        std::sort(zones.begin(), zones.end());
        zones.erase(std::unique(zones.begin(), zones.end()), zones.end());
        for (const auto zone : zones)
        {
            names += names.empty() ? std::to_string(zone) : "," + std::to_string(zone);
        }
        ShowInfoFmt("gamedata: approach doors skipped, zone not spawned here: count={}, zones={}", count, names);
    }
    for (auto& door : resolved.doors)
    {
        approachDoorIndex_.emplace(door.actorId, approachDoors_.size());
        approachDoors_.push_back({ door, false, -1 });
    }
}

void MapRuntimeMovement::TickApproachDoors(const std::int64_t nowMillis)
{
    const auto catalog = runtime_.luaRuntime_ ? runtime_.luaRuntime_->GetApproachDoorCatalog() : nullptr;
    if (!catalog || !runtime_.scriptActorLookup_)
    {
        return;
    }
    if (approachDoorsStale_)
    {
        ResolveApproachDoorStates(*catalog);
    }
    if (approachDoors_.empty())
    {
        return;
    }
    // A backward clock step restarts the scan rather than stalling it.
    if (nowMillis < nextApproachDoorScanMillis_ && nextApproachDoorScanMillis_ - nowMillis <= catalog->scanIntervalMillis)
    {
        return;
    }
    nextApproachDoorScanMillis_ = nowMillis + catalog->scanIntervalMillis;

    struct Viewer
    {
        MapSession* session = nullptr;
        std::size_t door    = 0;
        double      squared = 0;
        double      height  = 0;
    };

    std::vector<Viewer> viewers;
    for (const auto sessionId : runtime_.sessions_.SessionIds())
    {
        auto* session = runtime_.sessions_.GetSession(sessionId);
        if (!session)
        {
            continue;
        }
        // The stream list, not the zone, says what this client holds: it spans zone seams.
        const auto& streamed = session->streamedActorIds;
        std::erase_if(session->approachDoorMarks, [&](const ApproachDoorMark& mark)
                      {
                          return std::find(streamed.begin(), streamed.end(), mark.actorId) == streamed.end();
                      });
        // A link-dead client keeps its marks, so a door that moves meanwhile is corrected on return.
        if (!session->character || !session->character->currentPrivateArea.value_or("").empty() ||
            !session->zoneInComplete || session->pendingZoneIn || session->isLinkDead)
        {
            continue;
        }
        const auto& position = session->character->position;
        for (const auto actorId : streamed)
        {
            const auto found = approachDoorIndex_.find(actorId);
            if (found == approachDoorIndex_.end())
            {
                continue;
            }
            const auto&  placement = approachDoors_[found->second].placement;
            const double dx        = position.x - placement.x;
            const double dz        = position.z - placement.z;
            viewers.push_back({ session, found->second, dx * dx + dz * dz, std::abs(position.y - placement.y) });
        }
    }

    for (std::size_t index = 0; index < approachDoors_.size(); ++index)
    {
        auto&       door     = approachDoors_[index];
        const auto& rule     = door.placement.rule;
        bool        nearOpen = false;
        bool        nearHold = false;
        for (const auto& viewer : viewers)
        {
            if (viewer.door != index || viewer.height > rule.verticalTolerance)
            {
                continue;
            }
            nearOpen = nearOpen || viewer.squared <= rule.openRadius * rule.openRadius;
            nearHold = nearHold || viewer.squared <= rule.holdRadius * rule.holdRadius;
        }
        if (nearOpen)
        {
            door.open             = true;
            door.clearSinceMillis = -1;
        }
        else if (!door.open || nearHold)
        {
            door.clearSinceMillis = -1;
        }
        else if (door.clearSinceMillis < 0)
        {
            door.clearSinceMillis = nowMillis;
        }
        else if (nowMillis - door.clearSinceMillis >= rule.closeDelayMillis)
        {
            door.open             = false;
            door.clearSinceMillis = -1;
        }
    }

    for (const auto& viewer : viewers)
    {
        const auto& door  = approachDoors_[viewer.door];
        auto&       marks = viewer.session->approachDoorMarks;
        auto        mark  = std::find_if(marks.begin(), marks.end(), [&](const ApproachDoorMark& candidate)
                                         {
                                     return candidate.actorId == door.placement.actorId;
                                         });
        if (mark == marks.end())
        {
            marks.push_back({ door.placement.actorId, nowMillis, false });
            mark = std::prev(marks.end());
        }
        if (mark->open == door.open)
        {
            continue;
        }
        // A client about to drop the door is not worth opening it for.
        constexpr double removal = runtime_detail::kActorStreamRemovalRadiusYalms;
        if (door.open && viewer.squared > removal * removal)
        {
            continue;
        }
        // A backward clock step restarts the wait rather than muting the door.
        mark->seenSinceMillis = std::min(mark->seenSinceMillis, nowMillis);
        // 0x00D9 is dropped, not queued, by a client whose actor is not ready yet. CALIBRATION.
        if (nowMillis - mark->seenSinceMillis < catalog->settleMillis)
        {
            continue;
        }
        if (auto packet = protocol::map::BuildPlayBGAnimationPacket(door.placement.actorId, door.open ? "open" : "clos"))
        {
            std::vector<protocol::SubPacket> sends;
            sends.push_back(std::move(*packet));
            runtime_.AppendPendingSessionSends(viewer.session->sessionId, std::move(sends));
            mark->open = door.open;
        }
    }
}

} // namespace bahamut::map
