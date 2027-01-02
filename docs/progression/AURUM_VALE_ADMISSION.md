# Aurum Vale admission and the Double Dragoon first-room route

Scope: genuine 1.23b party entry through Sir Tristechambel and the first
Golden Pools field required to reach the Drachen Breeches. This is not a
complete Aurum Vale restoration or a claim of exact combat difficulty.

## Period sources and original client contracts

- Square Enix [1.21 dev1212 English](https://forum.square-enix.com/ffxiv/threads/39024-patch1.21-Patch-1.21-Notes?p=580993&viewfull=1)
  and [Japanese](https://forum.square-enix.com/ffxiv/threads/39020-patch1.21-1.21%E3%83%91%E3%83%83%E3%83%81%E3%83%8E%E3%83%BC%E3%83%88?p=580886&viewfull=1):
  active combat class level 45+, a completed company variant of Into the Dark,
  60-minute run; after failure 5-minute delay and after voluntary departure
  or clear 15-minute delay. [1.22 dev1362](https://forum.square-enix.com/ffxiv/threads/43599-patch1.22-Patch-1.22-Notes?p=660455&viewfull=1)
  changes the party limits from eight to four–eight.
- xivl-captures: `studies/elemen-instanced-content-entry-rules/derived/instanced-content-entry-rules.csv`
  row 2 independently records those conditions, location Coerthas (33,35),
  raid-list row 6. Client English `instanceRaidGuideAurumVale.csv` row 18
  specifies the prior completion for each member.
- xivl-client-scripts revision `784fae9983cb91a3367bb1ee0833d2965f6224a6`,
  `docs/content-director-ui-contracts.md` 879–901. Original
  `InstanceRaidGuideAurumVale` derives NoQuestGuideBaseClass; its explanatory
  menu uses `askExplainInstanceRaid(6, 4, 8, 60, 45)`. Its Enter option returns
  true, its leave option false; no fabricated menu or extra confirmation.
  Original director `InstanceRaid/InstanceRaidAurumVale` inherits the
  native countdown and `startEvent`. The original expressly permits
  scene key `none` for its loading fade. Timer slot 5 independently follows
  xivl-client-scripts `docs/myplayer-timer-consumers.md`.
- XIVLegacy open-entry [PR 302](https://github.com/tagban/xivlegacy-server/pull/302)
  independently confirms Tristechambel class 1001955, the native guide
  talk, raid-list row 6 and zone245. It is a 1.21-era approximation using a
  generic guide; its prompt and single-player gate are not copied here.
  Current reference revision `df558046775dee4072779cfee7ae0ec5868c1531` has
  `common/sql/data/server_battlenpc_spawn_locations.sql` rows 3023–3026
  (group 30004 Wasps) and rows 3001–3004 (group 30001 Diremites).
  Its group/pool tables provide classes 2305401/2301110 and
  HP 3784/4003. These source-placed locations are calibrations, not exact
  recovered 1.23b spawn packets.
- [2012 Grade Six full run](https://www.youtube.com/watch?v=60ts_O2KetA):
  00:11 starts along the southwestern entrance spur; 00:19–37 the party
  enters the eastern round room, kills Vale Wasps Lv53 with four succession
  XP awards; 00:46–58 at the northern turn, live Lv54 Vale Diremites are
  controlled while the blue terminal is activated; 00:58 first magitek
  field deactivates; ~01:03 party continues west into the yellow chamber.
  Four Wasps as necessary objective is the best supported reconstruction
  of this segment. Diremites are not a mandatory additional objective.
  [2012 Dragoon guide](https://forum.square-enix.com/ffxiv/threads/39336-Guide-Dragoon-Job-Quests?p=584532&viewfull=1)
  describes the first gate, yellow chamber and right/northeast hall
  toward the chest. [2012 Japanese raid guide](https://wikiwiki.jp/ff14n/旧データ/インスタンスレイド/オーラムヴェイル霧中行軍#i225c31d)
  independently describes enemy clearance before terminal activation.

## Grounded positions and private scope

The original 1.23b atlas 5500 registration against the historical video
produced entry approximately (-687.5, 1424.5) X/Z, normalized correlation
0.810 at scale 1.055. The actual original collision floor at that point
is 180.0. Use inset entry (-686, 180.05, 1424) rather than the southern
barrier's coordinate (which the reference server uses as entry). The
blue terminal's video alignment at 00:53 and 00:58 is approximately
(-670.25, 1358.25), correlation .722–.73, original collision floor
175.766, nearest canonical nav 176.311. Local authored gate row 910 is
original layout 214 object 1479, at (-686.923, 171.343, 1359.910),
about 17 units west of the terminal. All eight mob proposed points were
grounded on the local archived CORRECT zone245 navmesh, SHA256
`5cc549f7ea7b93435853e93b6e0d4cbc19bf0eea936d118666297422e086b99c`;
Y adjusted modestly where necessary. Skill-list and aggro choices reuse
local race analogues, not a verified original action frequency table.

The base server streams public script actors outside a private area only.
AurumVale uses native party content instance (zone245/private type 1), with
a separate gate state per content actor, layout replay 214/1479, and living
admitted participants only. A gated chest must belong to the claimant's
live run and its first gate must actually have been opened. The independent
armor workstream handles that quest's private static chest/quest gate and
per-player item/reward progression. No Q4 state is granted by admission.

At the time of this work, current Bahamut's three Into the Dark scripts
`scripts/quests/grand_company/{maelstrom,twin_adder,immortal_flames}/Into_the_Dark_*.lua`
are headers with no playable logic. The historical prerequisite is not
waived or fabricated; test fixtures explicitly seed a completed variant
before testing admission, and a fresh natural chain requires restoring
those actual quests. The existing Darkhold admission and raid are unchanged.

The first-room reconstruction does not establish the later bosses, poison
pool behavior, optional reward loot, all waves, or timing needed for a full
Aurum Vale clear. Canonical nav path queries remain partial between some
rooms (including towards the chest), so a real graphical route is not
proven by static grounding or native admission tests alone.
