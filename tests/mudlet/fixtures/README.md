# Fixture provenance

`surface-output.json` contains rendered test terrain for the GAME OUTPUT
loopback scenario. The ANSI strings include the single-space separator,
terminal escapes, margins and CRLF endings. The separate GMCP strings are
the map field of Room.Map. Both use synthetic geography.

- SBS at `8f606f3b891ad98d717ac53c678d82eda2491786` used the
  `tests/async/test_terminal_modes_runtime.py` harness with the production
  `display_map_room` and `AnsiString::term` functions. The test used an ANSI
  terminal, GMCP, the map toggle on, a radius of six and a white `@` on plains.
- New Duris at `13fecfb618296de74ccfddc2788d2c3bd0344b84` used
  `crates/screen-text/map.rs`, `duris_defs::overland_map` and
  `duris_defs::colour::to_terminal` on a radius-seven road through plains
  with a column of water four squares east. The GMCP copy uses the same
  indented map rows without the terminal separator.

The companion varies the order of the GMCP and text copies. Room names,
direction inputs, follower messages, delays and prompts are synthetic.
The test observes GAME OUTPUT after each received line, including the
interval between the map and the prompt. Run it with
`python3 scripts/mudlet_test.py run --scenario surface-output`.

`newduris-gmcp.json` was captured on 2026-12-04 from the Rust gateway and
SpacetimeDB module at `487847c5e6b5be5e64d35f2fdd8e2bd2cbea7c2a`. A private
loopback instance imported the pinned DurisWorld
`efb3757c069f1e67c22491239e1c2915241ad283` and the repository SQL fixtures,
using the golden harness seed and clock. A generated Human Sorcerer, Portmage,
supplied the reconnect packets and the text of six commands. Text retains line
breaks and prompts with terminal colors and protocol frames removed. The
`armor` snapshot and opened-door room come from the Rust affect-timer and
room-refresh harnesses in independent fixture sessions. Both passed. The
reconnect harness yielded its startup frames but its separate plain-text
equality assertion compared output containing decoded GMCP markers with a
non-GMCP client's output. This capture does not claim that assertion passed.

`newduris-wire` replays those packets in the native Mudlet Telnet decoder,
ignores SBS subscription advertisements, and splits the captured catalog
using the Rust pager format to exercise both forms of paging. The non-caster
sentence, ambiguous targets, combat prompts, damage text and ship transitions
are supplemental cases. Character creation, account data and credentials
never form part of the records.

Current capture (2026-11-10): `server-gmcp.json` records Duris
`08b98339dbfb6b2541f6647558428673c1735498`, with 26 source hashes and 12
phases. See [the server handoff](../../../docs/ongoing-projects/server-interface-handoff.md)
for the time/session/combat/item examples and their independent-session limits.

`protocol` adds synthetic ordering, large counter, staged/nested/hidden item,
quota and session/body/process cases. Its native pointer actions activate both
an item menu's contents request and a chat URL. No command or URL executes on
receipt. Private history retains validated snapshots. `protocol-wire` replays
the production Session, Time, combat and item records through real Telnet/GMCP,
rebasing their independent synthetic scope markers into a single test entry and
aligning the two top-level item revisions. It deliberately repeats a captured
hit to verify deduplication; it does not claim those independent producer phases
were one original server session. The legacy `server-wire` scenario continues
to verify shared interests and preparation; its interleaved `time` request is
explicit now that supporting peers no longer need background time commands.

Historical Captain's Table capture (2026-10-23) used Duris
`e86bf7f24c52449b1260bb378443efafd1d9c491` (merged server PR #304).
The harness executes the production slot status/description/weight and crew
stamina helpers, not duplicate formulas. The captured ship occupies all 16
slots and includes contraband, damage 100, timers and negative stamina.
`ship-bridge.lua` additionally covers keyed packet ordering, duplicate `**`
designations, unseen target versus automation, literal markup-like names and
late text after departure. Source hashes are embedded in the JSON provenance.

These files belong to the test companion, never the distributable package.
They exercise actual Mudlet events, text triggers, widgets, aliases and HTTP.
Most scenarios inject events directly. `server-wire` additionally exercises
real loopback Telnet negotiation, GMCP decoding and disconnects in Mudlet.
Its supplemental spell text and preparation snapshots are synthetic, matching
Duris `7d722a314` and the
[spell preparation contract](https://github.com/LuminariMUD/Duris/pull/649).
The replay gates these snapshots on the client's support and subscription
messages. These tests do not establish production gameplay coverage.

Payload fields were checked on 2026-10-14 against Duris server revision
`d27e2b5ec5431d6489acd6258c264dcb1aeec29a` (`src/core/json_utils.c`,
`src/net/gmcp.c`, `src/cmd/actinf.c`) and website revision
`f5efe2394d0a0ce9cbc99191316449fe266b6d56` for zone map shape.
The information scenario also includes observed live inventory naming and
empty-equipment messages. The map is invented test geography in the production
API's nodes/edges shape; no actual world data is needed for offline tests.

The MOBS portion of `information` uses the Bullywug Hut names and vnums from
[issue #51](https://github.com/LuminariMUD/duris-client/issues/51) with synthetic
room selectors. X11 pointer clicks reach the rendered rows and their menu
entries. The companion records the resulting game commands locally.
`server-wire` also sends an NPC snapshot modeled on
[Duris #1324](https://github.com/LuminariMUD/Duris/pull/1324) to exercise
decoding both a room selector and an explicitly unavailable target. It opens
the linked row by mouse and checks that Telnet WONT GMCP clears the list and
closes the mob menu while the socket remains connected.

For PLAYERS, `server-wire` models the opposing human and selector from
Duris's [native racewar harness](https://github.com/LuminariMUD/Duris/blob/77c0ce2865ade168cae34d52408d2a58ce36c9cf/tests/async/test_room_target_selectors.py#L56).
Native row and menu clicks check the Look command recorded by Mudlet.
The loopback packets exercise JSON null, absent selectors, name-based
Consent, refreshed ordinals and cleanup when GMCP stops.

`lowhp` reproduces the original manual fixture. Other scenarios exercise state
transitions, not just fully populated panels. Login querying is suppressed in
ordinary fixtures and separately observed in `login`. `send` is recorded only
in the offline companion. Downloads are restricted to its loopback map server.
The live profile never imports this companion.

`health-identity` uses synthetic combat prompts matching
`src/net/prompt.c` and target snapshots matching `src/net/gmcp.c` at Duris
revision `dc1457f722c4f42d5d11fc39c96fb67859a94de8` (checked 2026-11-01;
both owning files are unchanged in the inspected checkout). It reproduces
late player identity leaving guessed self health in the tank bar, and adds
adversarial names containing prompt delimiters and capital-`E` conditions.
Healthy-player/critical-pet and injured-player/healthy-pet cases assert real
player fill geometry, color, labels, and HP state independently of tank and
enemy updates. Optional `Combat.Update.tank` packets and assist notifications
are constructed compatibility inputs; the current server's legacy
`Combat.Update` serializer emits the target and optional round, not a tank.
The scenario also covers tank replacement/partial packets/clears, exact
assisted group members, group health refresh, explicit enemy death, text
death/flee followed by group updates, and session reset. These are offline
regressions, not a captured live incident.

`vamp-overheal` replays synthetic `Char.Vitals`, `Group.Status`, and
`Combat.Update` snapshots matching Duris server revision
`787baebbc57f15452afd4f2c32da1c07a38294ec` (checked 2026-10-31).
`src/core/utils.h` defines the ordinary 1.1–2.5x `VAMPPERCENT` range;
`src/combat/fight.c:vamp()` publishes the resulting HP via GMCP.
`src/core/json_utils.c:json_build_char_vitals()` and `src/net/gmcp.c` send
actual HP, normal maximum HP, and target percentages without an upper clamp.
The fixture checks all four HP fills at 110%, 150%, and 250%, preserved
numeric labels/state/GMCP, replacement group rows, and recovery through
normal, zero, negative, and healed HP. It checks real rendered widths with
one pixel of rounding tolerance. No live game connection is made.

`time` replays synthetic text matching `do_time()` at Duris server revision
`bca944c4e4146a5b91b6b3fdd7c745587ded1e3d`, `src/cmd/actinf.c:7009-7085`
(checked 2026-10-28). It checks the current four-line reply, manual requests,
actual time-display clicks, staff/notice visibility, missing/partial replies,
and disconnect/new-session timer ownership. Unlike the ordinary send recorder,
this disconnected fixture also calls native `send` to exercise
`sysDataSendRequest`; command-line requests use native `expandAlias`.
Visibility assertions read the displayed `ArjUI_Console`, because route-all
removes even visible output from `main`. No live game connection is made.
It also checks manual/HUD requests before the delayed login query fires, all
24 query hours and the nine color-stripped `astralMsgs` from
`src/world/weather.c:103-214`. `connections` uses the real bordered header
from `src/account/account.c:770-785`, alongside ordinary menu mentions and
incomplete sequences that must preserve state and timers.

`split` uses synthetic bids and color-stripped `do_dice()` results from the
same server revision, `src/economy/tradeskill.c:2537-2591`. It exercises the
real aliases/triggers and saved `arjauto.json`, including foreign/wrong-size,
out-of-order, duplicate and invalid results, rejection retries, paid/free
awards and session cancellation. Exhaustive enumeration of the 10,000
two-die inputs checks equal ticket and bidder probabilities for 120 tickets.

`map-colors` uses invented diagnostic glyphs with the actual Duris color
contract, checked on 2026-10-22 against server revision
`ca548bae11cab98490fd5e4e954785630b3a07da`, `src/net/ansi.c`
(`AnsiString::set`, `put_ansi`, `AnsiString::ansi`) and `src/world/map.c`
(`display_map_room`). Combined codes are background first; foreground-only
codes clear the background, background-only codes clear the foreground, and
LF resets both. Real map glyphs include `&=bB ` water followed by `&+g.`
plains: the latter must not inherit the blue background. The scenario checks
rendered character colors in Mudlet, synthetic movement/look GMCP redraws,
and later ordinary console output. It is not a captured live session or a
reconstruction of the report's exact map.

`server-gmcp.json` contains all eleven consumed packages emitted by production
Duris serializers against isolated world/mechanics fixtures. Its provenance
includes the server commit and hashes of the modified source and test harness.
Refresh it after server protocol changes, then run the wire scenario:

```bash
python3 scripts/capture_server_gmcp.py --server /path/to/duris
python3 scripts/mudlet_test.py run --scenario server-wire
```

Generation requires the server's native build dependencies. Ordinary client
tests use the checked-in JSON and require no server checkout. The loopback
server offers GMCP, records Core.Hello/Supports, writes frames in fragments,
and sends populated and empty snapshots plus a custom Telnet-GA prompt.
It also models Duris's two-token Supports and Subscribe buckets. The scenario
exhausts the opening Supports budget, delays the spell catalog until the
login time query, and reinstalls the package on a socket with active interests.
The fixture never reads credentials or connects to a game server.

`persistence` injects a short write and a failed close into each profile
writer. It checks that the failure is reported and the previous settings,
commands, login automation, rescue list and bid scores still reload. The
`layout` scenario exercises replacement and backup recovery on the same write
path, and checks that migration leaves the v1 layout available for rollback.

`assertion-error`, `timer-error` and `event-error` deliberately fail. A zero
exit code from any of them is a harness regression. Readiness/profile/candidate
failure injection is provided by the controller's `--fault` options.

`profile.xml` is a minimal allowlist of settings exported from the manually
created offline profile. It includes a passive Lua command alias for supported
`installPackage()` calls. Every ordinary run copies it to a new external
configuration root before starting Mudlet; no player profile is copied.

The issue #3 `connections` additions (2026-10-22) are constructed ship cases
checked against `json_build_ship_info()` at server revision
`ca548bae11cab98490fd5e4e954785630b3a07da`: four condition arcs, crew/chiefs,
integer skills and signed modifiers, unsorted numeric weapon slots, damage,
ammo/timer status and cargo invoice/contraband fields. They also intentionally
test omitted fields, unknown maxima, long names, empty lists and replacement.
They do not refresh `server-gmcp.json` or establish a live-game comparison.

The #26 time/session/combat/item contract capture is described in
[the server handoff](../../../docs/ongoing-projects/server-interface-handoff.md).
Its new contract phases supplement the existing eleven-package populated/clear
fixtures; they do not establish client adoption or live gameplay coverage.
