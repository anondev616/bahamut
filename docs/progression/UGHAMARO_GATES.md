# U’Ghamaro public blast doors

## U'Ghamaro restoration calibration

Only the two gates on the documented quest route are bound. The local, stable guard IDs below are **not recovered retail spawn identities**. They reuse existing Gateman/Gurneyman templates rather than creating an unrelated encounter. Original keeper-group death behavior is preserved; reaching the door, despawning a mob without combat, or killing a similarly named kobold at a different gate must not open it.

| Local gate | Calibrated public guard placements |
|---|---|
| Central Furnaces, layout 116 instance 1333 (spawn 891) | Gurneyman 137156, calibrated to entrance-side floor at (77,-11.954,-2941), verified by vertical collision intersection. Only this directly witnessed guard is required; nearby Gatemen are not added merely on the basis of species. |
| Northwestern dome, layout 116 instance 1095 (spawn 892) | Two Gurneymen, local spawns 137228 and 137152, occupy the existing front-side positions. Other guards further down the approach are not assigned by a live radius heuristic. |

The [December 2011 recording](https://www.youtube.com/watch?v=6APCNGyOPQw&t=371s) shows a Gurneyman outside the Primary Blast Door at 6:11 and the actual opening / named notification at 6:28. At [17:08](https://www.youtube.com/watch?v=6APCNGyOPQw&t=1028s), two distinct Gurneyman nameplates face the northwest door; it is still shut after the first XP award at 17:36, then its numbered opening notification appears at 17:48. Calibrating this north-up minimap against the original map puts the party at approximately (33.8,−3060) outside at 17:05 and (0.3,−3117) inside the room at 20:00. Neither shot supplies a packet-level original spawn ID. The localized client WorldMaster rows are 60043/60044 for the Primary Blast Door and 60045/60046 for 2605 (open/close); place-name rows 1132/1133 resolve those same respective door names.

The first respawn after a group clear shuts that gate. The existing 60-second spawn interval is server calibration, not a verified retail timer. Late viewers receive the actual open state in the original seven-argument DoorServer initialization, not an always-open tail. The quest itself is not consulted: a bystander and returning players observe the same local public event.

## Local real-client verification

Both public gate groups were defeated through ordinary gameplay in the stock 1.23b client on integrated server commit `143e54a9cf49a9d4f85e62c9f5ab51a3d1885916`, with the optional Trust module supporting combat. The initially closed gates sent native open animations after the corresponding keeper groups died. The character then physically passed through each open gate, and later closed-state packets were observed after respawn. This demonstrates the gate behavior on the integrated runtime; the isolated fork branch requires its own CI. It is not a retained retail-server packet capture or proof of original respawn timing.
