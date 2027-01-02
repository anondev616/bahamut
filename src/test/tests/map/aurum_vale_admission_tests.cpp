#include "harness/test_application.h"
#include "harness/test_player.h"

#include "actor/character_persistence.h"
#include "actor/character_state.h"
#include "ipc_structs.h"
#include "map/map_runtime_social.h"
#include "map_runtime.h"

#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace
{

constexpr std::array<std::uint32_t, 4> kMembers{ 0x100, 0x200, 0x300, 0x400 };
constexpr std::uint32_t                kLeader        = kMembers.front();
constexpr std::uint32_t                kExterior      = 147;
constexpr std::uint32_t                kAurum         = 245;
constexpr std::uint32_t                kWaspClass     = 2305401;
constexpr std::uint32_t                kDiremiteClass = 2301110;

bool Delegates(const std::vector<bahamut::test::ClientSendView>& sends, std::string_view function)
{
    std::vector<std::uint8_t> bytes(function.begin(), function.end());
    bytes.push_back(0);
    return std::any_of(sends.begin(), sends.end(), [&](const auto& send)
                       {
                           return send.opcode == 0x0130 &&
                                  std::search(send.payload.begin(), send.payload.end(), bytes.begin(), bytes.end()) != send.payload.end();
                       });
}

class ValeParty
{
public:
    explicit ValeParty(bool fourthEligible = true, bool fourthCombatLevel = true, bool dragoonOwner = false)
    : app(bahamut::test::ProductionMapStaticData())
    {
        constexpr std::array<std::uint32_t, 4> prerequisites{ 111411, 111611, 111811, 111411 };
        for (std::size_t index = 0; index < kMembers.size(); ++index)
        {
            bahamut::test::PlayerSpec spec;
            spec.sessionId      = kMembers[index];
            spec.name           = "Vale Member " + std::to_string(index + 1);
            spec.zoneId         = kExterior;
            spec.position       = { -368.258 + 0.5 * static_cast<double>(index), 247.853, 1403.380, 0.0 };
            spec.mainSkill      = static_cast<std::uint8_t>(bahamut::ClassId::Gla);
            spec.mainSkillLevel = index == 3 && !fourthCombatLevel ? 44 : 45;
            spec.gmLevel        = 0;
            // Explicitly seeded historical prior completion, never a quest
            // edit during admission or a claim of fresh character playability.
            if (index != 3 || fourthEligible)
            {
                spec.completedQuests = { prerequisites[index] };
            }
            const bool isDragoon = index == 0 && dragoonOwner;
            if (isDragoon)
            {
                spec.mainSkill = static_cast<std::uint8_t>(bahamut::ClassId::Lnc);
                spec.completedQuests.insert(spec.completedQuests.end(), { 111321, 111322, 111323 });
                spec.quests.push_back({ 111324, 1 });
            }
            auto character = bahamut::test::MakeTestCharacter(spec);
            if (isDragoon)
            {
                character.currentJob = bahamut::ClassId::Drg;
                REQUIRE(character.classLevels.SetLevelForClassId(bahamut::ClassId::Pug, 15));
                auto bag = std::find_if(character.itemPackages.begin(), character.itemPackages.end(), [](const auto& itemPackage)
                                        {
                                            return itemPackage.packageId == bahamut::map::kCharacterItemPackageNormal;
                                        });
                REQUIRE(bag != character.itemPackages.end());
                for (const auto itemId : { 8013504U, 8081804U, 8071404U })
                {
                    bahamut::map::CharacterInventoryItem item;
                    item.serverItemId = 0x500000 + itemId;
                    item.itemId       = itemId;
                    item.quantity     = 1;
                    item.quality      = 1;
                    bag->items.push_back(item);
                }
                // Explicit antecedents for the fourth pickup, persisted at
                // fixture registration just like an already played character.
                // SeedCharVar after login alone would leave the native outcome
                // transaction's database Prog different from its live value.
                character.vars.push_back({ "Quest[111324]Prog", 4, 0U });
                for (auto name : { "Drg0j4_Armet", "Drg0j4_Greaves", "Drg0j4_Gauntlets" })
                {
                    character.vars.push_back({ std::string("Quest[111324]Milestone:gear:") + name, 1, 0U });
                }
            }
            app.RegisterCharacter(std::move(character));
            players[index] = std::make_unique<bahamut::test::TestPlayer>(app, spec.sessionId);
            REQUIRE(players[index]->Login().succeeded);
            REQUIRE(players[index]->CompleteZoneIn().succeeded);
            if (isDragoon)
            {
                const auto persisted       = Persisted(spec.sessionId);
                const auto checkAntecedent = [&](const std::string& name, std::int32_t value)
                {
                    const auto found = std::find_if(persisted.vars.begin(), persisted.vars.end(), [&](const auto& var)
                                                    {
                                                        return var.name == name;
                                                    });
                    REQUIRE(found != persisted.vars.end());
                    REQUIRE(found->value == value);
                };
                checkAntecedent("Quest[111324]Prog", 4);
                for (auto name : { "Drg0j4_Armet", "Drg0j4_Greaves", "Drg0j4_Gauntlets" })
                {
                    checkAntecedent(std::string("Quest[111324]Milestone:gear:") + name, 1);
                }
            }
        }
        guide = bahamut::test::ProductionScriptActorId(kExterior, "Tristechambel");
        REQUIRE(guide != 0);
    }

    auto& Session(std::uint32_t id)
    {
        auto* session = app.Runtime().Sessions().GetSession(id);
        REQUIRE(session != nullptr);
        REQUIRE(session->character.has_value());
        return *session;
    }

    bahamut::map::CharacterCore Persisted(std::uint32_t id)
    {
        const auto loaded = bahamut::map::LoadCharacterCore(Session(id).character->id);
        REQUIRE(loaded.Succeeded());
        REQUIRE(loaded.character.has_value());
        return *loaded.character;
    }

    // Fixture placement deliberately preserves the current private instance.
    void Place(std::uint32_t id, double x, double y, double z)
    {
        auto& position = Session(id).character->position;
        position.x     = x;
        position.y     = y;
        position.z     = z;
    }

    void Sync(std::size_t count)
    {
        bahamut::ipc::PartySync sync;
        sync.sessionId    = kLeader;
        sync.ownerActorId = kLeader;
        sync.partyGroupId = 0xA045000ULL;
        sync.memberActorIds.assign(kMembers.begin(), kMembers.begin() + static_cast<std::ptrdiff_t>(count));
        REQUIRE(app.Runtime().Social().ProcessPartySync(sync).Succeeded());
    }

    void Ask()
    {
        const auto talk = players.front()->StartEvent(guide, "talkDefault", 1);
        INFO(talk.errorName);
        REQUIRE(talk.succeeded);
        REQUIRE(Delegates(talk.clientSends, "askExplainInstanceRaid"));
    }

    void Answer(bool yes)
    {
        auto result = players.front()->UpdateEvent(0, std::nullopt, { 0, 0, 0, 0, static_cast<std::uint8_t>(yes ? 1 : 0) });
        INFO(result.errorName);
        REQUIRE(result.succeeded);
    }

    void Arrive()
    {
        for (std::size_t index = 0; index < kMembers.size(); ++index)
        {
            auto& session = Session(kMembers[index]);
            REQUIRE(session.character->currentZoneId == kAurum);
            REQUIRE(session.character->currentPrivateArea == "AurumVale");
            CHECK(session.character->currentPrivateAreaType == 1);
            CHECK(session.character->gmLevel == 0);
            static_cast<void>(players[index]->DrainPendingSessionSends());
            REQUIRE(players[index]->CompleteZoneIn().succeeded);
            const auto director = players[index]->FindDirector("InstanceRaid/InstanceRaidAurumVale");
            REQUIRE(director != 0);
            const auto notice = players[index]->StartEvent(director, "raidPlayerNoticeEvent", 5);
            INFO(notice.errorName);
            REQUIRE(notice.succeeded);
            REQUIRE(Delegates(notice.clientSends, "startEvent"));
            REQUIRE(players[index]->UpdateEvent(director, 5).succeeded);
        }
    }

    void Tick()
    {
        players.front()->TickEventCoroutines(1000);
        players.front()->TickContentUpdate();
    }

    auto& Area()
    {
        auto& areas = Session(kLeader).contentAreas;
        REQUIRE(areas.size() == 1);
        return areas.front();
    }

    bahamut::test::TestApplication                            app;
    std::array<std::unique_ptr<bahamut::test::TestPlayer>, 4> players;
    std::uint32_t                                             guide = 0;
};

} // namespace

TEST_CASE("Aurum Vale accepts only a ready four-player party with every Into the Dark prerequisite",
          "[map][content][lua][database][party][aurum-vale]")
{
    bool        qualified    = true;
    bool        highLevel    = true;
    std::size_t count        = 4;
    bool        answer       = true;
    bool        changeRoster = false;
    bool        shouldEnter  = false;
    SECTION("The historical mixed-company four qualify")
    {
        shouldEnter = true;
    }
    SECTION("The speaker is alone")
    {
        count = 1;
    }
    SECTION("Three members cannot enter")
    {
        count = 3;
    }
    SECTION("One member lacks Into the Dark")
    {
        qualified = false;
    }
    SECTION("One member is level forty-four")
    {
        highLevel = false;
    }
    SECTION("Declining the original explanation menu admits nobody")
    {
        answer = false;
    }
    SECTION("A member leaves during the menu")
    {
        changeRoster = true;
    }
    ValeParty party(qualified, highLevel);
    if (count > 1)
    {
        party.Sync(count);
    }
    party.Ask();
    if (changeRoster)
    {
        party.Sync(3);
    }
    party.Answer(answer);
    if (!shouldEnter)
    {
        CHECK(party.Session(kLeader).contentAreas.empty());
        for (auto id : kMembers)
        {
            CHECK(party.Session(id).character->currentZoneId == kExterior);
        }
        return;
    }
    auto& area = party.Area();
    CHECK(area.parentZoneId == kAurum);
    CHECK(area.maxPartySize == 8);
    CHECK(area.participants.size() == 3);
    party.Arrive();
    party.Tick();
}

TEST_CASE("Aurum Vale's first gate waits for the Wasps and a living admitted player at the terminal",
          "[map][content][lua][database][party][aurum-vale]")
{
    ValeParty party;
    party.Sync(4);
    party.Ask();
    party.Answer(true);
    party.Arrive();
    party.Tick();

    auto&                      area = party.Area();
    std::vector<std::uint32_t> wasps;
    std::vector<std::uint32_t> diremites;
    std::uint32_t              gate = 0;
    for (const auto& actor : area.spawnedActors)
    {
        if (actor.actorClassId == kWaspClass)
        {
            wasps.push_back(actor.actorId);
        }
        if (actor.actorClassId == kDiremiteClass)
        {
            diremites.push_back(actor.actorId);
        }
        if (actor.uniqueId == "Aurum_Golden_Pools_South_Barrier")
        {
            gate = actor.actorId;
        }
    }
    REQUIRE(wasps.size() == 4);
    REQUIRE(diremites.size() == 4);
    REQUIRE(gate != 0);
    auto gateOpen = [&]()
    {
        const auto& actors = party.Area().spawnedActors;
        const auto  it     = std::find_if(actors.begin(), actors.end(), [gate](const auto& actor)
                                          {
                                         return actor.actorId == gate;
                                          });
        REQUIRE(it != actors.end());
        return it->mapObjectOpen;
    };
    CHECK_FALSE(gateOpen());

    // Position fixture isolates the physical terminal trigger. This is not a
    // graphical route pass and does not edit the quest, mobs, or gate state.
    auto&      leader          = party.Session(kLeader);
    const auto entrance        = leader.character->position;
    leader.character->position = { -670.25, 175.766, 1358.25, 0.0 };
    party.Tick();
    CHECK_FALSE(gateOpen());
    leader.character->position = entrance;

    for (auto wasp : wasps)
    {
        REQUIRE(party.app.Runtime().DamageMob(wasp, kLeader, 100000).Succeeded());
    }
    party.Tick();
    CHECK_FALSE(gateOpen());
    leader.character->position = { -670.25, 175.766, 1358.25, 0.0 };
    party.Tick();
    CHECK(gateOpen());
    for (auto diremite : diremites)
    {
        const auto* mob = party.app.Runtime().Mobs().Get(diremite);
        REQUIRE(mob != nullptr);
        CHECK(mob->hp > 0);
    }
}

TEST_CASE("Aurum Vale's admitted Dragoon can collect the fourth piece only after the actual gate and settle exactly once",
          "[map][content][lua][database][party][aurum-vale][double-dragoon]")
{
    ValeParty party(true, true, true);
    party.Sync(4);
    party.Ask();
    party.Answer(true);
    party.Arrive();
    party.Tick();

    auto&      player = *party.players.front();
    const auto coffer = bahamut::test::ProductionScriptActorId(kAurum, "Drg0j4_Breeches", "AurumVale", 1);
    REQUIRE(coffer != 0);
    constexpr std::uint32_t item = 8051404;
    constexpr std::uint32_t qid  = 111324;
    constexpr auto          bag  = bahamut::map::kCharacterItemPackageNormal;
    REQUIRE(player.HasQuest(qid));
    CHECK(player.ItemCount(bag, item) == 0);

    // Fixture positions isolate server event authorization from navigating
    // the maze. Actual client traversal must be tested independently.
    party.Place(player.SessionId(), -678.0, 163.31, 1233.0);
    player.SeedStreamedActor(coffer);
    const auto denied = player.StartEvent(coffer, "talkDefault", 1);
    CHECK_FALSE(Delegates(denied.clientSends, "processEvent_getAF_info"));
    CHECK(player.ItemCount(bag, item) == 0);
    CHECK(player.HasQuest(qid));

    std::vector<std::uint32_t> wasps;
    for (const auto& actor : party.Area().spawnedActors)
    {
        if (actor.actorClassId == kWaspClass)
        {
            wasps.push_back(actor.actorId);
        }
    }
    REQUIRE(wasps.size() == 4);
    for (auto wasp : wasps)
    {
        REQUIRE(party.app.Runtime().DamageMob(wasp, kLeader, 100000).Succeeded());
    }
    party.Place(player.SessionId(), -670.25, 175.766, 1358.25);
    party.Tick();

    auto& other = *party.players[1];
    party.Place(other.SessionId(), -678.0, 163.31, 1233.0);
    const auto unrelated = other.StartEvent(coffer, "talkDefault", 1);
    CHECK_FALSE(Delegates(unrelated.clientSends, "processEvent_getAF_info"));
    CHECK(other.ItemCount(bag, item) == 0);

    const auto before = party.Persisted(player.SessionId()).classExperience.GetExperienceForClassId(bahamut::ClassId::Lnc);
    REQUIRE(before);
    party.Place(player.SessionId(), -678.0, 163.31, 1233.0);
    player.SeedStreamedActor(coffer);
    const auto talk = player.StartEvent(coffer, "talkDefault", 1);
    INFO(talk.errorName);
    REQUIRE(talk.succeeded);
    REQUIRE(Delegates(talk.clientSends, "processEvent_getAF_info"));
    REQUIRE(player.UpdateEvent().succeeded);
    CHECK(player.ItemCount(bag, item) == 1);
    const auto state = party.Persisted(player.SessionId());
    CHECK(std::find(state.completedQuests.begin(), state.completedQuests.end(), qid) != state.completedQuests.end());
    CHECK_FALSE(player.HasQuest(qid));
    const auto after = state.classExperience.GetExperienceForClassId(bahamut::ClassId::Lnc);
    REQUIRE(after);
    CHECK(*after == *before + 5340U);
    const auto retry = player.StartEvent(coffer, "talkDefault", 1);
    CHECK_FALSE(Delegates(retry.clientSends, "processEvent_getAF_info"));
    CHECK(player.ItemCount(bag, item) == 1);
    CHECK(party.Persisted(player.SessionId()).classExperience.GetExperienceForClassId(bahamut::ClassId::Lnc) == after);
}
