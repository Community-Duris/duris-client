# Local Mudlet testing — GUI/server connection audit

## PR #77 review — 2026-12-23

The first 2.20.4 candidate printed the mapper legend before its command,
held 128 rows when the last came from a note or mapper notice, and dropped
a script's `west` immediately before the silent `wlc` shortcut. Reproduced
in disposable 5.1.2 profiles and extended the loopback fixture.

All 80 `surface-output` checks passed with the revised package in isolated
Linux profiles. Reviewed the walking, timeout, link, limit and disconnect
captures on each build. The room text followed the colored map without
extra command rows. The Lua error logs were empty and both 5.x Errors
views were clean.

| Mudlet | Run under `~/.local/share/duris-client-dev/pr77-review/` |
| --- | --- |
| 4.19.1, portable Qt 5 build | `minimum/proof/minimum-surface-output-1798062332` |
| 5.0.1 | `focused501/20261223T214458Z-3f39200f-surface-output` |
| 5.1.2 | `suite/surface-output/20261223T214044Z-bd38db61-surface-output` |

Also reviewed the 5.1.2 console, chat and reinstall captures. The keyboard
replay (`keyboard/20261223T214338Z-9c50e6d4-surface-output`) passed 25 checks
with typed and keypad movement at sizes 9, 10 and 14. Live accounts and
physical desktop scaling were outside these runs.

## GAME OUTPUT surface movement — 2026-12-23

Tested **2.20.4** with both games' [rendered terrain fixtures](../../tests/mudlet/fixtures/README.md)
on loopback Telnet. The `surface-output` scenario passed 70 checks at
1366×768 on Mudlet 4.19.1 (portable Qt 5 build), 5.0.1 and 5.1.2. Each of
three queued moves published one complete room on its prompt. The SBS
example used 12 rows, the New Duris example 16. Checked the walk, timeout,
link and session checkpoints and the Lua error logs. The 5.x Errors
views were clean. Separate native key tests passed with typed `e` and
keypad 6, including sizes 9 and 14 on New Duris and 10 on SBS.

For a screen check, an isolated 1920×1200 Mudlet 5.1.2 profile started
with full scrollback and walked east 18 times. The loopback server used
the Rust map renderer on synthetic terrain and delivered a follower line
and a two-line prompt in separate writes, about 85 ms apart from the
first map data to the prompt. Both versions received every room.

| Client | GAME OUTPUT rows for 18 moves | Distinct vertical positions of the newest `@` |
| --- | ---: | ---: |
| 2.20.3 | 306 | 5 |
| 2.20.4 | 288 | 1 |

The 2.20.4 marker stayed at the same pixel in all 743 frames from the
starting room onward, sampled at 120 fps. The row count difference is
the 18 direction echoes. Room lengths were held constant. The check
does not require different room descriptions to occupy the same height.
The local comparison and measurements are under
`~/.local/share/duris-client-dev/surface-output-2.20.4/`.
Live game sessions and physical desktop scaling were not tested.

## PR #74 — wilderness centering — 2026-12-15

Tested **2.20.1** in isolated Mudlet 5.1.2 profiles. The original review
probe reproduced a lost early map, delayed setup hiding a visible map,
retired terrain returning after zone travel, a numeric payload poisoning
the cache and zoom repainting while paused.

After the fixes, `map-center` passed at 1280×720, 1366×768, 1920×1080
and 2732×1536 (2×). Manual and automatic grids matched. The measured
center stayed within one logical pixel across range, zoom, font and panel
changes. Reviewed checkpoints 01–14 and Errors at 1366×768 (723b941d).
The early map stayed visible after the banner, reentry cleared stale terrain,
a malformed update left the accepted grid intact, and resume applied the
saved font without displaying the ignored payload.

These checks use synthetic GMCP and virtual displays. Live gameplay,
physical display scaling and Mudlet 4.19.1 remain unverified.

## Issue #59 — GAME OUTPUT return to live text — 2026-12-04

Tested package **2.14.1** in disconnected profiles. With GAME OUTPUT split
and a draft in the main command line, one Ctrl+End, Ctrl+keypad End or
Ctrl+keypad Enter closed the split. Older lines remained available, new
lines followed at the bottom, and the draft stayed intact without sending a
game command. After repeated `ui off` / `ui on` cycles, the UI owned zero
output keys when hidden and five when shown. With the UI hidden, Ctrl+End
moved the input cursor to the end of the draft.

- **Linux, Mudlet 5.0.1 / Qt 6.10.2** — the offline `console` fixture passed
  with xdotool input under Xvfb. Reviewed the split, the single pane after
  Ctrl+End, new output at the bottom and the Errors view in
  `20261203T233207Z-83d6c989-console`. All three return-to-live keys ran.
  The existing F7 probe skipped the function-key portion of the search test.
- **Linux, Mudlet 4.19.1** — a separate portable profile on the tagged
  source build passed all three keys under Xvfb and restored native Ctrl+End
  with the UI hidden.
- **Windows, Mudlet 5.1.2** — a fresh portable profile on Windows build
  26300 passed the same checks using Win32 key messages on a private desktop.
  Extended-key flags distinguished the main and keypad keys.

## PR #49 maintenance review — 2026-11-13

Candidate 2.12.0 refreshed onto master. Verified and repaired retrospective
wrapped-chat matching, deletion of unrelated output, stale search-highlight
indices, pending gags ignoring the off toggle/session reset, and count-limited
matching windows that dropped bursts or text followed by intervening output.
The pre-fix real-Mudlet candidate deletes room text in
`/tmp/duris-maintenance-pr49-before/20261113T115037Z-8274e67c-extras`.

- Full offline suite **35/35 PASS**:
  `/tmp/duris-maintenance-pr49-suite/suite-results.json`.
- Final affected consumer rerun (after replacing count limits with the same
  three-second expiry):
  `/tmp/duris-maintenance-pr49-final-window/20261113T115707Z-d660bcc9-extras`.
  Passes both orders, wrapped deletion, named/anonymous/outgoing false matches,
  validated full presentations, older identical output, shifted-highlight
  cleanup, twelve-message bursts, intervening output, toggle and session reset.
- Inspected final `02-legend.png`, `06-gag-wrapped-and-search.png` and
  `errors-view.png`: readable legend and output, preserved surrounding lines,
  no Lua errors. Review recorded against this run.
- Legacy headers and terrain/glyph tables were checked against local Duris
  actcomm.c, actnew.c, actwiz.c, common.c and map.c. Fixtures now use the real
  nchat terminal format. Unmatched formats or bodies remain visible.
- Lua 5.1 build, 9 lint / 15 release / 11 controller tests, ruff, luacheck,
  workflow and release payload validation pass. Unchanged consumers reuse
  their valid full-suite results; final chat-gag changes have the focused rerun.
- Mudlet 5.0.1 / Qt 6.11.1 under WSL2/Xvfb. Live chat ordering, Mudlet 4.19.1
  and physical/cross-platform desktop behavior remain unverified.

## Room details, wilderness legend and chat gag — 2026-11-13

Candidate **2.12.0**, branch `branch/deferred-items` (the audit's deferred
items). The new `extras` scenario covers: the room tooltip (zone room,
wilderness with terrain only, unknown terrain number) and `ui debug`; that
`mapper legend` prints colour-coded categories with no raw `&` codes; and the
chat gag. The gag checks are: off by default; GMCP-first and text-first both
hide the GAME OUTPUT line while the main window and chat tab keep it; a line
from a different speaker is kept; one message hides only one line; ordinary
text is untouched; an expired GMCP copy hides nothing.

- Mudlet 5.0.1 under Xvfb: all **35/35** suite expectations pass. Focused run
  `20261112T234757Z-e11b8274-extras`; `02-legend.png` shows the legend in
  the profile palette, and the Errors view is empty.
- Package SHA-256 `51ba0c2a289cb48a701ee380c6285b9722b93a26f7ae10b78aa9cb7fe25a6402`.

Chat gag ordering and formats against a live Duris server are unverified; the
gag is opt-in for that reason.

## PR #48 maintenance review — 2026-11-13

Candidate 2.11.0 refreshed onto master. Fixed low-vitals latches surviving
session end and being disarmed by disabled/cooldown-blocked playback. A real
Mudlet regression fails before the fix at
`/tmp/duris-maintenance-pr48-before/20261113T114446Z-1e2a59fd-sound`.

- Full offline suite **34/34 PASS** at
  `/tmp/duris-maintenance-pr48-suite/suite-results.json`, including shared
  vitals/session/persistence/lifecycle consumers. The sound case verifies
  enable-while-low, cooldown retry without recovery, and new-session alerts.
- Inspected sound `20261113T114544Z-a651f4fc-sound` (`scenario.png`,
  `errors-view.png`): readable status/controls and no Lua errors; review recorded.
- Regenerated all four WAV files outside the checkout: byte-identical to the
  committed assets. Build, lint/release/controller tests (9/15/11), ruff,
  luacheck and release payload validation pass.
- Mudlet 5.0.1 / Qt 6.11.1 under WSL2/Xvfb. The first real media API request
  executes; later playback is recorded by the fixture. Audible output,
  Mudlet 4.19.1 media behavior and Windows/macOS audio remain unverified.

## PR #47 maintenance review — 2026-11-13

Candidate 2.10.0 refreshed onto master, package regenerated from merged sources.
The cast text patterns were checked against local Duris `src/net/sparser.c`.
No additional substantive defect was found. Full offline suite **33/33 PASS**:
`/tmp/duris-maintenance-pr47-suite/suite-results.json`. Inspected cast run
`20261113T114032Z-9f319034-cast` (`scenario.png`, `errors-view.png`): progress
fits the PREP slot at 1366x768 and the error view is clear; review recorded.
Build, 9 lint / 15 release / 11 controller tests, ruff, luacheck and release
payload validation pass. Environment remains Mudlet 5.0.1 / Qt 6.11.1 under
WSL2/Xvfb. Live casting and Mudlet 4.19.1 remain unverified.

## PR #46 maintenance review — 2026-11-13

Candidate 2.9.0 on refreshed master, including the diagnostic resource-count
fix. The report had omitted mirror/scan timers, capture/routing triggers and
the two F3 search keys held outside its primary resource arrays.

- Full real-Mudlet offline suite: **32/32** pass at
  `/tmp/duris-maintenance-pr46-suite/suite-results.json`, including handler
  cleanup/reinstall, protocol consumers and panel lifecycle.
- Final focused run `/tmp/duris-maintenance-pr46-final-lowhp/20261113T113645Z-bd42e8ae-lowhp`
  passes timer stop/restart and search-key hide/show count regressions.
  Inspected `scenario.png` and `errors-view.png`: readable report at 1366x768,
  no Lua errors; review recorded in the run directory.
- Lua 5.1 build, lint/release/controller tests (9/15/11), ruff, luacheck
  (zero warnings) and committed-package release validation pass.
- Environment: Mudlet 5.0.1 / Qt 6.11.1, WSL2/Xvfb. Live game, Mudlet 4.19.1
  and physical/cross-platform desktop behavior remain unverified.

## PR #45 maintenance review — 2026-11-13

Candidate 2.8.0 on `branch/chat-unread-group-leader`, including the visibility
fix: the selected CHAT tab used to drop unread counts while hidden. The new
`hidden-channel-unread` fixture reproduced the failure before the fix at
`/tmp/duris-maintenance-pr45-before/20261113T113024Z-76f08cba-chat`.

- Real Mudlet 5.0.1 / Qt 6.11.1 under WSL2/Xvfb: **32/32** offline cases pass
  at `/tmp/duris-maintenance-pr45-suite/suite-results.json`, including shared
  panel lifecycle, group, mapper and protocol consumers.
- Final chat rerun at `/tmp/duris-maintenance-pr45-final-chat/20261113T113311Z-e7abb4c8-chat`
  passes hidden/minimized/covered/UI-off handling, selective reveal, and layout
  reset while the UI is off. The final layout case also passes.
- Inspected chat `12-channel-unread.png` and `errors-view.png`, and crowded
  `01-full-group-room.png`; readable gold markers and leader crown at 1366x768,
  with no collected Lua errors. Reviews recorded against those run directories.
- Lua 5.1 package build, 9 lint tests, 15 release tests, 11 controller tests,
  ruff 0.14.10, luacheck 1.2.0 (zero warnings), release payload validation and
  workflow validation pass. Actionlint's obsolete ubuntu-26.04 label diagnostic
  was excluded; other checks remained enabled.
- Not run: live gameplay, Mudlet 4.19.1, Windows/macOS glyph rendering or
  physical desktop DPI. Offline success does not establish those claims.

## CI-only `console` failure: function keys on Qt 6.10 — 2026-11-13

From 2.7.0, CI's `console` scenario failed at "Shift+F3 twice then F3 lands on
the expected match"; it passed locally. Reproduced in a container matching CI
(`ubuntu:26.04`, the checksum-pinned Mudlet 5.0.1 `.deb`, Qt 6.10.2, plus
`xdg-utils`). Without `xdg-utils`, startup blocks on a Telnet-handler dialog.

- Xvfb's keymap is correct (`F3` keycode 69), and numpad, letters, arrows and
  Return reach Mudlet. No function key reached a `tempKey` binding: F3,
  Shift+F3 and an F7 probe all registered zero calls, whether the search box or
  GAME OUTPUT had focus. The same scenario passes with Mudlet 5.0.1 on Qt
  6.11.1 (local AppImage), so this belongs to the build, not the package.
- The scenario now sends an F7 probe first. Where function keys arrive, it
  asserts the real F3 navigation. Where they do not, it asserts that no search
  key arrived, records a visible skip, and checks the same older/older/newer
  navigation by calling the search directly. The CI summary lists skips and
  failure errors.
- README troubleshooting tells players to use Enter or ▲/▼ on affected builds.
- Also unverified: whether a Qt 6.10 Mudlet on a real desktop session (not Xvfb/xdotool) behaves the same.
## Sound alerts — 2026-11-13

Candidate **2.11.0**, branch `branch/sound-alerts` (LuminariGUI audit R1). The
new `sound` scenario makes one real `playSoundFile` table-form call. Mudlet's
`TMedia` accepted it and the Errors view stayed empty. It then records
playback to check: off-by-default, low HP/moves latch and cooldown, tell and
outgoing tell, chat only for tabs you are not reading, your own lines, the
alert banner, commands, tag-scoped stop, persistence across reload, and
corrupt saved values.

- Mudlet 5.0.1 under Xvfb: all **34/34** suite expectations pass. Focused run
  `20261112T225650Z-afebe686-sound`.
- Package SHA-256 `68f2b4b0842e4503ddd4d957c96ccca46132bd81a8e99a92a5ffbfd691623936`.

Audible output, Mudlet 4.19.1 media behavior and Windows/macOS audio are unverified.

## Spell-casting progress — 2026-11-13

Candidate **2.10.0**, branch `branch/cast-progress` (LuminariGUI audit R2). The
new `cast` scenario feeds the server's text lines through real triggers: chant,
silent and weave starts; the progress countdown; completion; a psionic abort; idle
expiry; session end; and a quoted line that must not match.

- Mudlet 5.0.1 under Xvfb: all **33/33** suite expectations pass. Focused run
  `20261112T225010Z-3686747d-cast`; `05-session-end-clears.png` shows
  `lightning … ****` fitting the PREP box at 1366×768. The Errors view is empty.
- Package SHA-256 `9ef13cd6247b2bbe398ae299faa68d4041e70004cb1d70f3348083f60473dbf8`.

Live Duris casting (skill-roll gaps between `Casting:` lines, lag) is unverified.

## ui debug diagnostic report — 2026-11-13

Candidate **2.9.0**, branch `branch/ui-debug-report` (LuminariGUI audit R5).
`lowhp` checks the report: package and Mudlet versions, GMCP ages, `never` for
messages that never arrived, artwork, resource counts, and that `ui debug` prints it.

- Mudlet 5.0.1 under Xvfb: all **32/32** suite expectations pass. Focused run
  `20261112T224500Z-600a4552-lowhp`; `scenario.png` shows the report in
  GAME OUTPUT and the Errors view is empty.
- Package SHA-256 `b3ce9fda82ce720417db10d8bc069fdb23eae7ec9e205f4aa898c3ec9c6dc0b4`.

`getConfig("enableGMCP")` and the other probes are wrapped in `pcall` and show
`unknown` where unavailable. Their output on Mudlet 4.19.1 is unverified.

## Chat unread markers and group leader — 2026-11-13

Candidate **2.8.0**, branch `branch/chat-unread-group-leader` (LuminariGUI
audit R3/R4). `chat` adds a `channel-unread` step: hidden tabs are counted and the
active tab is not, opening a tab clears its marker, large counts stay compact,
and TELLS reflects unread private messages. `crowded` checks the leader crown
and the rank/level/class tooltips, including an NPC with no class.

- Mudlet 5.0.1 under Xvfb in WSL2/Ubuntu 24.04: all **32/32** suite
  expectations pass (`--jobs 3`). Focused runs
  `20261112T223922Z-4479b2e4-chat` and `20261112T223950Z-f717bb40-crowded`.
- Inspected `11-channel-unread.png`: gold `•ROOM`/`•GUILD`/`•GROUP` fit at
  1366×768, though a numeric `GROUP 99+` did not, hence the bullet. Inspected
  `01-full-group-room.png`: ♔ precedes the leader. Errors views are empty.
- Package SHA-256 `3390b1ab4501e49e95e14d769b9daabe99702a299d1bf9452bf803d9cf18335a`.

Live Duris, Mudlet 4.19.1, native Windows/macOS and desktop DPI remain unverified;
the ♔ glyph depends on the platform font.

## Issue #36 GEAR resync, combat flag and Items retry — 2026-11-11

Candidate **2.6.1**, branch `fix/issue-36-gear-resync-combat-retry` based on
`ee8d9a2`. The `protocol` fixture adds assertions for: sub-tab switches sending
no `Char.Items.Get`; a new top-level revision keeping the other completed list
visible and unlinked; skipping one invalid item row; a GEAR click restarting an
exhausted Items subscription; and a late reply to the client's own Combat
unsubscribe not setting the stopped flag.

- Mudlet 5.0.1 AppImage (reinstalled from the release asset, SHA-256 checked)
  under Xvfb in WSL2/Ubuntu 24.04: all **31/31** suite expectations pass, with
  `protocol` run `20261111T132342Z-d6bccb3a-protocol` under
  `~/.local/share/duris-client-dev/runs/protocol/`.
- Inspected `07-expire-item-scope.png` (kept row renders) and the Errors view
  (no errors). 11 controller tests and 15 release tests pass.
- Package SHA-256 `e74a612679502866ed7752d1eda8fa452e9ffa53bac4a7a2527f180ea0292781`.

Live Duris, Mudlet 4.19.1, native Windows/macOS and desktop DPI remain unverified.

## Versioned interfaces — 2026-11-10

Candidate **2.6.0**, branch `branch/gmcp-interface-adoption` based on
`e4f6cc694ec509c9ebc96bfdb5c52e89c3bf43b1`, implements the
[GMCP adoption](gmcp-interface-adoption.md). The package has been rebuilt;
this qualification performs no release publication or production operation.

- Primary **Mudlet 5.0.1 / Qt 6.11.1**, isolated WSL/Xvfb: all **31 suite
  expectations pass**, including six deliberately failing/isolation cases and
  verified normal shutdown/cleanup. Evidence:
  `~/.local/share/duris-client-dev/gmcp-adoption-final-package-20261110/suite-results.json`.
- Final small clock-availability/caption and stopped-counter refinements were
  tested separately on the final archive with `protocol` **54 assertions**,
  `protocol-wire` **15**, and legacy `time` **107**. Run IDs respectively:
  `20261110T145128Z-8bd89af9-protocol`,
  `20261110T145128Z-4891da13-protocol-wire`,
  `20261110T145128Z-b726b1c1-time`, under
  `~/.local/share/duris-client-dev/runs/`.
- Inspected gear/empty/unavailable, item-action and nested Contents/Back,
  chat click and private-history, independent HP, process/body, account/unknown
  clock, disconnect and Errors captures. Final screenshot names include
  `03-paged-items.png`, `04-item-actions-after-input.png`, `06-nested-items.png`,
  `08-chat-links-after-input.png`, `09-tell-history.png`,
  `10-process-and-body.png`, `11-quota-and-menu.png`, `02-producer-contracts.png`,
  `03-disconnect.png`, and `errors-view.png`. The final warrior fixture includes
  the server's `usesMana:false`; an earlier synthetic omission produced a Geyser
  zero-mana diagnostic and was corrected. No Lua errors are present in the final
  affected runs. Archive entries are compared byte-for-byte with the candidate
  used by each final focused run, ignoring ZIP timestamps.
- **11 controller tests**, **15 release tests**, Lua 5.1/XML and release-payload
  checks pass. `python3 scripts/release.py --output
  /tmp/duris-client-gmcp-release-2.6.0` validates locally without publishing.
- Optional **Mudlet 5.1.1 / Qt 6.11.3** passes the focused new-interface
  scenario with **54 assertions**, final run
  `20261110T145528Z-2f930c83-protocol`, also matching the final package payload.
  Its exploratory full-suite ship-scroll and scenic Panels-click
  failures also reproduce on untouched 2.5.3; the same scenarios pass on 5.0.1.
  These existing compatibility limits are recorded, not weakened or hidden.

Locally reviewed archive SHA-256:
`a7ccda932b2d32b2e5872e8ef7f6094ac2919963b02132013d76cac3e7bd2699`.
A later review commit keeps legacy bootstrap state on the first Session
snapshot, stops the item-menu separator sending an empty command, lets an
explicit GEAR refresh resync without complete views, renders unsnapshotted chat
text literally and keeps stored times in private history replay. Those changes
and their added `protocol` assertions passed CI's offline Mudlet suite before
the merge. After the merge, master `a79c628` passed `protocol` (58 assertions),
`protocol-wire` (15), `server-wire` (46), `chat` (17), `controls` (144),
`connections` (110), `group-render` (102) and `layout` (183) locally on Mudlet
5.0.1 with clean Errors views. Only the `protocol` tell-history and `chat` tell
screenshots were inspected; the full suite was not rerun locally.
The native validation checkout is disposable; all run candidates, source diffs,
fixture hashes, transport logs and screenshots remain in the evidence roots.

This is offline/loopback qualification. Production gameplay, an actual new
copyover journey, Mudlet 4.19.1 and native desktop DPI remain unverified. URL
activation captures the exact native callback rather than opening an OS browser.

## Sequential PR integration — 2026-11-01

The map palette package advances to **2.4.4**, retaining the **2.4.3** HP
ownership fix and its separate changelog entry. Both runtime PRs originally
claimed 2.4.3; rebuilding the combined sources at a new patch version prevents
reuse of a published version or loss of the first fix. The earlier 2.4.3 map
captures and qualification JSON below retain their original candidate identities.

Fresh qualification at source `af9e9aa7413ad8e5d672332f23b5e2e426ef286a`,
on Mudlet 5.0.1 / Qt 6.11.1 with isolated WSL2/Xvfb profiles:

- All **27 suite expectations pass**, including deliberate errors, isolation
  faults, normal shutdown and cleanup, in
  `~/.local/share/duris-client-dev/pr-review-20261101-combined/suite-results.json`.
- `map-colors/20261101T134947Z-f05c1a16-map-colors` passes **121 assertions**;
  `health-identity/20261101T134911Z-2f8aeb35-health-identity` passes **219**;
  `server-wire/20261101T135109Z-0a2eb576-server-wire` passes **27**.
  These paths are relative to the suite root above. Reviewed palette/marker,
  independent player/pet health, populated/clear wire and Errors-view captures.
- Eleven controller tests, fifteen release tests, Lua 5.1/XML and committed
  release-payload validation pass. The canonical 2.4.4 package payload SHA-256 is
  `5dccaf60f9301d2eba677bb1f711b6325fa9a1b61b450bcd26ac2c8560d17287`.

The HP-only 2.4.3 package separately passes all 27 suite expectations in
`pr-review-20261101-health/suite-results.json` under the development root above,
with 219 health-identity assertions. After integrating the refreshed contract
fixtures, wire run `pr-review-20261101-health-integrated/20261101T134813Z-8670167b-server-wire`
passes all 27 assertions. Affected owner-state and Errors-view captures were
reviewed. No additional runtime defect was found during the review.

The live-game, Mudlet 4.19.1 runtime, native Windows/macOS and physical DPI/input
limits of the earlier checks remain unchanged. No live player profile was used.

## Wilderness ANSI palette — 2026-11-01

Original candidate **2.4.3** addresses [issue #17](https://github.com/LuminariMUD/duris-client/issues/17)
by resolving all sixteen Duris colors from the Mudlet profile's ANSI palette
on each map paint. Foregrounds and backgrounds share that palette. The
existing decimal renderer, color-state resets and warm dark map surface stay
in place. Literal angle brackets and unknown color codes remain visible.

The server's `src/world/map.c` defines the default zone marker as `&=wl^`
(black caret on a white background), and sends that colored map through
`Room.Map`. The previous mapper dimmed white backgrounds to RGB `60,60,60`.
Both city and road defaults use grey `+`; `mapglyphs` can customize a zone
glyph. The fixture therefore checks default zones, a custom white plus,
ordinary grey plus signs, neighboring terrain and the player separately.

Real **Mudlet 5.0.1 / Qt 6.11.1**, in isolated WSL2/Xvfb profiles, passes
**121 assertions** per focused run at 1366x768, physical 2732x1536 / Qt scale 2,
and 1280x720 with a customized saved ANSI palette. All sixteen foreground,
background and combined colors are compared with actual ANSI-decoded game
output; movement, `look` and both zoom directions preserve marker colors.
The customized profile's saved colors were checked after shutdown. Each
focused run shut down normally with no Lua errors. All map-step and Errors
captures were inspected.

All **26 offline suite expectations** pass on the final package, including
the deliberate errors and profile/candidate/readiness faults. The suite's
scenario and Errors-view overviews were inspected; the unchanged `vitals`
fixture still emits Geyser warnings for deliberate zero/missing maxima.
Controller tests (11), release tests (15), Lua 5.1/XML build and committed
release-payload validation pass. All final runtime archives have the same
canonical package payload as the committed 2.4.3 archive.

The released 2.4.2 baseline fails the new palette comparison. Original
captures: [before](../testing/issue-17/before-2.4.2.png),
[after](../testing/issue-17/after-2.4.3.png), and
[zone/custom/road/player markers at scale 2](../testing/issue-17/markers-scale2.png).
The [qualification JSON](../testing/issue-17/qualification.json) records
run paths, package/source identities, assertions and screenshot hashes.

These are offline GMCP updates and ANSI references. The reporter's original
`+` payload, fresh live gameplay, Mudlet 4.19.1, native Windows/macOS and
physical desktop DPI/input remain unverified. The profile ANSI names are
present in the 4.19.1 source; this is source compatibility evidence only.

## Slim frame and Stormwatch — 2026-10-25

Version **2.4.0**, runtime commit `89897e3`, is delivered for review in
[PR #22](https://github.com/LuminariMUD/duris-client/pull/22). Real pointer
baseline: title y=75 full / y=20 compact at logical 1366x716. Candidate: y=24
in both preferences, with 22px recovery buttons clear above the title band.
Top-edge dashboard/private gestures, real window resize, state persistence,
input/history, missing/corrupt assets and lifecycle/reopen pass.

All **23 offline suite expectations** pass using the complete 22/23 run plus
a focused correction/rerun for the obsolete map-height-growth assertion.
Enhanced scale-2 controls and final presentation captures replace those cases;
all package payloads match the delivered archive. Controller tests (11),
release tests (15), Lua/XML build and release-payload validation pass.

Reviewed scenic/quiet default, sparse and maximized layouts at physical
1280x720, 1366x768, 1920x1080, 2732x1536 (Qt scale 2), and 3440x1440.
Their actual logical client sizes, crop styles, screenshot dimensions and
source/payload hashes are in the [qualification JSON](../testing/issue-21/review-2026-10-25.json).
Affected maps, SHIP, crowded, layout and Errors captures were inspected.
The runner's fixed-screen ultrawide clipping was caught, repaired, marked
superseded and rerun with full 3440x1440 captures.

Hosted heads `28a619f` and `139011f` passed 22/23; the latter logged a drag
ending at y75 while the root was y24. Correcting the destination alone was
insufficient. The controller now waits for native drag-delivery acknowledgements
from the test companion after the press and before each next move/release, with a bounded timeout
and guaranteed mouse cleanup. The strict root assertion and package runtime
are unchanged. The pinned official .deb/Qt 6.10.2 full layout/restart replay
passes under a one-CPU limit at logical 1366x719, y24 in both modes. Inspected
captures and replay data are in the qualification JSON; consult live PR checks
for the subsequent hosted rerun.

[The maintained plan](plan-slim-frame-backdrop.md#delivery-and-final-qualification)
provides the full handoff and exact local run paths. Mudlet **4.19.1**, native
Windows/macOS, physical DPI/input and live gameplay remain **NOT RUN**.
No release, tag, merge or deployment was performed.


## Final integrated candidate — 2026-10-23

Version 2.1.2 carries every reviewed feature and the portable save/rollback/
backup recovery repair. All 21 final-package suite expectations pass, including
combined private unread/reveal, stationary map and Windows-semantics cases.
Current candidate/source/per-run hashes are in ../testing/issue-5/review-2026-10-23.json.
Top-level current SHIP qualification fields were recomputed for this exact tree;
parent and live/4.22 evidence remains explicitly historical. No native Windows,
minimum-version, physical-DPI/input or fresh live qualification is claimed.


## Integrated review completion — 2026-10-23

PR #12 now follows #10 in the preserved stack: #7 → #8 → #9 → #11 → #10 → #12.
Version 2.1.1 carries compact headers, SHIP and parent review repairs. Prior
stack notes are in [plan-stack-through-10.md](plan-stack-through-10.md).

All three original findings are valid and repaired through the existing
panelIsVisible rule: covered private tells remain unread through layout/open
requests, actual reveal clears the count and refreshes its indicator, and
maximized maps redraw despite saved hidden/minimized state. Deferred paints
check effective visibility again at callback time. Saved normal state survives
restore; room/map data continues to be accepted while covered. Removed the
duplicate header redraw path in favor of the existing accepted-data viewport
callback. No new timer or renderer was introduced.

Red/green runs reproduce covered unread loss, minimized-map miscentering and a
stale contact indicator. All 21 final-package Mudlet 5.0.1 expectations pass;
map/layout checkpoint-only follow-ups also pass and supply inspected covered,
revealed, normal/minimized/hidden maximize and Errors images. Local release
payload validation, 15 release tests and ten controller tests pass.
[Current source/payload, per-run archives and regression records](../testing/issue-5/review-2026-10-23.json).
Historical live/4.22/matrix proof retains its original identity; no fresh live,
minimum-version, hardware-DPI/input or other-OS qualification is claimed.


## Qualification evidence carry-forward — 2026-10-23

PR #10 remains documentation/evidence only relative to #11. Runtime source,
controller, VERSION and archive are byte-identical to that parent. The inherited
hidden-tell finding is fixed in the carried stack. Published reference text has
no trailing whitespace; the entire current PR diff passes git diff --check.

Parent 2.0.2 source/archive identities and offline 21-case proof are in
[review-2026-10-23.json](../testing/issue-3/review-2026-10-23.json), with the
fresh 115-assertion editor-capture run in editor-review-2026-10-23.json.
Historical live/4.22 evidence retains its original hashes under explicit
historical fields. It establishes the recorded ship facts and old archive,
not fresh qualification of the integrated dashboard. Earlier qualification
handoff is preserved in [plan-ship-qualification.md](plan-ship-qualification.md).
No release version bump or runtime rerun is needed for this evidence-only delta.


## 2026-10-22 - Issue #3 SHIP readability, 1.3.7


## Latest parent repair carry-forward — 2026-10-23

Current SHIP candidate is 2.0.2 and retains the portable save/rollback/recovery
and wilderness repaint repair from #8. All 21 final-package suite expectations
pass, including the new Windows-semantics fixture and SHIP scroll regression.
Current hashes and per-run archives are in ../testing/issue-3/review-2026-10-23.json.
The earlier 1280x720 SHIP check is reused only for unchanged renderer/geometry.


## Integrated SHIP review completion — 2026-10-23

PR #9 is stacked on #8, retaining #7 and both layout review repairs. Version
2.0.1 prevents a downgrade to the former standalone 1.3.7 candidate. The prior
layout handoff is preserved in [plan-issue-5.md](plan-issue-5.md).

All four existing review findings remain valid and addressed: authoritative
bridge departure stays empty; fresh zero Contacts navigation beats cached Info;
the manifest now identifies this integrated candidate; all 21 final-package
Mudlet suite expectations pass. The inherited hidden-tell defect is fixed by
#7 and retained. Integration exposed a one-row SHIP scroll drift (22 to 21);
the existing absolute scrollTo path repairs it, with the failing and passing
connection runs recorded. The 1280x720 connection case also passes 115 assertions.

Local build/release payload validation, 15 release and ten controller tests pass.
Weapon/refresh/Errors screenshots were inspected. Current source, archive and
per-run payload identities: [review record](../testing/issue-3/review-2026-10-23.json).
The old 1.3.7 live, 4.22 and size/DPI evidence is historical; the new combined
layout is not qualified by those captures. No live/minimum-version/hardware-DPI/
other-platform rerun is claimed. No merge or manual tag was performed.


## 2026-10-22 - Issue #3 SHIP readability, final 1.3.7 candidate

Ordered identity/navigation, condition, numeric-slot weapons, crew, equipment,
cargo and contacts replace the generic dump. Separate ammo/damage/timer status,
signed modifiers and honest units retain the available facts. Text fallback,
automation, zero/false, unknown maxima and state clearing survive.

Final archive SHA-256: `75f78b1b67df13425b6ba4da090b44d3b24229638177e75000ee5b944e97cbd3`.
Core `26663f2`, controller `d33a4e6`; review order PR #9, #11, #10.

- Eight controller checks and final **20/20** real-Mudlet suite expectations
  PASS under `/tmp/duris-issue3-navigation-suite`, including wire decoding,
  lifecycle/reopen, editor capture and expected deliberate failures/faults.
- A review assertion reproduced the Info-clear then empty-contacts display
  defect before the guard. `connections` and `server-wire` now verify the
  no-ship display; the separate text-only fixture starts with reset state.
- Fresh zero Contacts navigation also overrides optional cached Info fields;
  this regression failed before the two-line repair and passes after it.
- Repeated editor capture failures after passing behavior exposed a 0.3-second
  timing assumption. The separate controller PR waits up to five seconds using
  the existing readiness helper and application-exit check. Final suite passes.
- Original populated 1280x720, 1366x768, 1920x1080 and 2732x1536 scale-2 captures
  remain valid for the populated layout, whose inputs and formatting are
  unchanged by the empty-footer/navigation repairs. Exact final identities and
  the explicit reuse decision are in
  [review-followup.json](../testing/issue-3/review-followup.json); original run
  identities/screenshots stay in [offline-evidence.json](../testing/issue-3/offline-evidence.json).
- **4.22.0 / Qt 6.9.0 PASS**, all **115** assertions, fresh exact-archive import
  in a separate portable root through the connection dialog's Offline button.
  Departure and actual Errors-view screenshots were inspected; no Lua errors.
- **Final-archive live comparison PASS:** fresh profile, actual GallTest bridge
  packets and `look ship`/`look crew`; identity, navigation, four condition arcs,
  sail, passengers, crew/chiefs/skills/modifiers, stamina, repair, six weapons
  and silk cargo agree. Captures, decoded GMCP and reference/panel text are in
  [qualification.json](../testing/issue-3/qualification.json).
- Cargo is **5/70 crates**, whereas the reference's **80/165 load** is weight.
  Hull weight, set orders, exact timers and equipment damage are not supplied.
  Live equipment/contacts were empty; populated/damaged/no-ammo cases are offline.
- Published reference transcripts remove trailing line padding while retaining
  interior diagram alignment; untrimmed capture hashes remain in qualification.
- Real bridge departure clears state **and display**. Veridian was returned
  to the original Inn of Oceans (66899), quit and disconnected normally;
  owned desktops closed and temporary credentials removed. No ship state changed.
- Lua 5.1.5 syntax and release source/archive equality validation PASS.
  Environment: Ubuntu 24.04.4 WSL2, Mudlet 5.0.1 / Qt 6.11.1, Xvfb 96dpi,
  DejaVu Sans Mono. **4.19.1, physical desktop DPI and Windows/macOS unverified.**

Rich constructed fixtures and actual live packets retain distinct provenance;
the checked-in serializer JSON was not regenerated. The updated [plan](plan.md)
is the continuation reference. Hosted CI is separate from local qualification.

## Later review findings — 2026-10-23

The Windows replacement finding is valid: repeated saves now retain a backup
while replacing an existing destination, restore it on failed installation,
and can load it after interruption. The real-Mudlet fixture fails before this
repair and passes with simulated Windows destination semantics, rollback and
recovery. This is not native Windows runtime qualification.
Wilderness resize now repaints the last accepted payload; zone/session changes
retire it. The inactive private-frame menu placeholder is removed from this
dashboard-only parent. Registered private frames, commands and recovery are
implemented and tested in dependent #12; no feature is dropped from the stack.
Version 2.0.1, local release payload checks, 15 release/ten controller tests and
all 21 suite expectations pass. Current hashes/runs are in review-2026-10-23.json;
its predecessor record remains historical. Native-platform limits are unchanged.

## Integrated review repair — 2026-10-23

PR #8 now carries #7 (compact header and hidden-tell repair). Merge #7 before
#8; dependent branches will carry the combined runtime forward. Published
history is preserved through a merge, with no manual release tags.
The prior header plan is preserved in [plan-issue-4.md](plan-issue-4.md).

The map-over-maximized-output finding is valid. Covered dashboard frame trees
are hidden without changing saved normal state. The mapper checks effective
body visibility before event/deferred paints, retains accepted room updates,
and reveals the latest room when output is restored. No new timer or renderer
was introduced. The hidden-tell regression from #7 remains passing.

Local release validation, 15 release tests, ten controller tests and all 21
Mudlet 5.0.1 suite expectations pass after the affected maps rerun. That rerun
corrects a fixture assumption: compact geometry can grow without adding a full
blank text row. The regression checks Geyser's hidden OR auto_hidden state;
covered output, restored latest-room map, reset layout and Errors images were
inspected. [Current source/payload and per-run archive hashes](../testing/issue-5/review-2026-10-23.json)
identify the integrated package. Earlier manifests remain historical evidence;
no fresh live, 4.22, minimum-version, hardware-DPI or other-OS claim is made.


## Review follow-up — 2026-10-23

The inherited private-chat visibility finding is valid. `ui off` now clears the
visibility flag for every conversation, including contacts without a window.
Unread tells remain unread until that conversation is explicitly opened.
The extended command-path chat fixture fails on b055e15 and passes after repair.
Version 1.4.1 includes this fix and the rebuilt package.

Local release validation, 15 release tests, eight controller tests, and all
20 real Mudlet 5.0.1 suite expectations pass. The chat/reopen screenshot and
Errors view were inspected. Exact source/archive identities and run directories
are in [the review record](../testing/issue-4/review-2026-10-23.json).
Earlier matrix/live/4.22 captures retain their historical identities; their
unchanged compact-header geometry and enabled-map behavior are reused.
No new live/minimum-version/physical-DPI/platform qualification is claimed.

## 1.4.0 compact header — 2026-10-22

[Issue #4 / PR #7](https://github.com/LuminariMUD/duris-client/pull/7) adds the
saved `ui set compactHeader on|off` option. Full artwork remains the default;
compact mode uses the existing gradient and moves the root top from 10.5% to
2.8%. The [handoff plan](plan.md) records implementation and scope decisions.
The implementation was committed as `091d0a9` after merging master `72efad6`.

**PASS:** Lua 5.1.5 syntax for all three scripts, `python3 build.py --check`,
the version 1.4.0 build, eight controller unit tests, and local release-file
validation. `python3 scripts/mudlet_suite.py --root
/home/aiwithapex/.local/share/duris-client-dev/issue-4-final-suite --jobs 3` passed
all **20** registered expectations (14 positive scenarios and six intentional
failure/startup-fault cases). Every positive run closed normally, cleaned up
its processes, and recorded no Lua exceptions. Deliberate zero-maxima inputs
in `vitals` retain the existing Geyser guard warnings in the Errors view.

**PASS:** real Mudlet **5.0.1 / Qt 6.11.1**, Ubuntu 24.04 / WSL2, Xvfb/Openbox,
DejaVu Sans Mono. Inspected candidate, relevant scenario/checkpoints, reopened
profile and actual Errors-view images; used the controller's `review` command
for all positive scenarios and the size/scale runs. Full artwork, restored
artwork, intentional compact gradient, missing-art fallback, crowded groups,
long output, native key input and tabs remain usable. Compact mode preserves
widgets, scrollback, other settings and handler counts, stays hidden when
changed under `ui off`, and survives connection/style events, reinstall and
full profile restart. Populated zone maps recenter and retain hover targets;
wilderness maps recompute padding without a new map request or zoom reset.

The controls scenario checks both modes at the same actual font/scale. Its
physical window sizes and measured logical content geometry were:

- **1280x720, scale 1:** logical 1280x668; root height 579 -> 630 px;
  main console 446.9301 -> 486.2970 px (**+39.37 px**).
- **1366x768, scale 1:** logical 1366x716; root 620 -> 675 px;
  console 478.5780 -> 521.0325 px (**+42.45 px**).
- **1920x1080, scale 1:** logical 1920x1028; root 891 -> 970 px;
  console 687.7629 -> 748.7430 px (**+60.98 px**).
- **2732x1536, scale 2:** logical 1366x716; root 620 -> 675 px;
  console 478.5780 -> 521.0325 px (**+42.45 logical px**).

Root bottoms and widths remain stable; measured gains match the planned
7.7% root / 5.94363% console increase within widget rounding. At unchanged
font size, the compact checkpoints visibly show additional game-text rows.

**PASS:** a separate official Mudlet **4.22.0 / Qt 6.9.0** extracted AppImage
copy, isolated with `portable.txt` and the connection dialog's **Offline**
button. The real controls fixture passed default/legacy settings, full/compact
aliases, repeated changes, input and hidden/show behavior. The lifecycle
fixture passed uninstall/reinstall, native resize in compact mode, normal
save/close and a full process reopen; screenshots and Errors views reviewed.
No unsupported 5.x startup/isolation flags were passed to the 4.x executable.

**PASS — review regression:** the automated PR review found that layout's
direct wilderness renderer call could bypass `mapper off`, because Mudlet
still replaces `gmcp.Room.Map` while the package ignores its event. The new
`maps.lua` command-path sequence reproduced the failure before the fix, then
passed against the rebuilt archive in **5.0.1 and 4.22.0**. The repair gates
layout redraw on the existing mapper `state.enabled` flag. It preserves the
accepted display through full/compact changes, resize and hide/show while
paused; `mapper on` resumes accepting maps. No new state/cache is needed.
Final paused/resumed and Errors-view captures were inspected, and the required
20-case suite, eight controller tests and release validation passed again.

Evidence: [manifest and measured bounds](../testing/issue-4/evidence.json),
[full](../testing/issue-4/full-5.0.1.png),
[compact](../testing/issue-4/compact-5.0.1.png),
[Errors view](../testing/issue-4/errors-5.0.1.png), and
[4.22 reopened compact](../testing/issue-4/reopened-4.22.png), plus
[paused map in final 4.22 archive](../testing/issue-4/paused-map-4.22.png).
The final archive is SHA-256
`cf20f25c4605b3e67cdeaa070997ba3fcad30c02035702a4f4f5d493187b7dfc`,
with payload SHA-256
`8de8a5fc0aef8ebef20c8ac646856719096a75df460890520d3b6f78ef8d60ba`.
It passed the final 20-case suite and 4.22 maps scenario. Initial matrix,
4.22 controls/reopen and live checks used payload
`845104dcd0069f4466d1a3925e6901d5d50d6f1039959b74b2287321033e2046`.
Those results are retained with their own identities: the only subsequent
runtime change is the mapper-enabled guard, leaving geometry, settings,
styles, lifecycle and enabled-map rendering unchanged. Final 1366x768
controls also remeasured the same gain. Original positive-suite visuals are
reused for unchanged paths; final controls/maps and paused-state captures
have additional explicit reviews. The evidence file distinguishes every
candidate instead of relabeling older runs as final-archive checks.
Complete profiles, manifests, fixture hashes and original captures remain
outside the checkout under the per-run paths in the evidence file.

**NOT RUN:** Mudlet 4.19.1 (no local executable, and its official tagged
release currently exposes no downloadable binaries); physical desktop DPI
(scale-2/Xvfb is simulated). The declared minimum is unchanged; 4.22/5.x
results do not establish minimum-version compatibility.

**PASS — live:** after the user supplied credentials and confirmed
`mud.duris.sbs:7777`, a separate `Duris-Live-Header` profile imported the same
archive with no offline companion, command override or public-map restriction.
All automation stayed off. Actual Char.Status/Vitals and Room.Info arrived;
`look` showed real room text. A bounded full -> compact -> full comparison
passed **24 assertions**: real connection/data, off automation, widget/state,
tabs and handler preservation, expected 42.4545 px console gain, and full
geometry/artwork restoration while the socket remained connected. Inspected
all three live captures, footer hover and the actual clean Errors view.
The character returned to its account menu with `quit`; `0` disconnected
the account, then the dedicated desktop closed normally. No movement,
combat, ship-control commands or messages to other players were needed.

The initial local listener did not recognize the account and was disconnected
at its unconfirmed new-account prompt without creating an account. Earlier
remote attempts were closed by the host while navigating the login flow;
the final bounded comparison retained its connection and explicitly logged
out. Credentials remained in the ignored local `.env`; login prompts and
private live captures are outside the checkout. Only sanitized live bounds,
assertions and screenshot hashes are included in the evidence file. No
server/website source or configuration was changed.

## 1.3.6 wilderness map colors — 2026-10-22

[Issue #2 investigation and evidence](map-color-bleeding.md) records the
server color contract, reproduced 1.3.5 failure, fixed 1.3.6 result and
reviewed screenshots. The same diagnostic fixture fails in the original
archive and passes all 23 checks in real Mudlet **4.22.0**, using fresh
portable profiles and the connection dialog's Offline button.

Mudlet 5.0.1 passed all **20** suite expectations. Focused map-color checks
also passed at 1280×720, 1920×1080 and scale 2 / 2732×1536, with initial-map
and Errors-view captures inspected at each size. Source/package validation,
8 controller tests and 15 release tests passed. Movement/`look` coverage is
synthetic GMCP; live wilderness, 4.19.1 and physical desktop DPI remain
unverified. Hosted CI is separate from these local checks.

## 1.3.4 primary feed background — 2026-10-15

The primary output console and its surrounding panel now use opaque black,
matching the main Mudlet console's background in the test profile. The bronze
frame and secondary panel colors are preserved.

- `python3 build.py` passed Lua 5.1 syntax, XML validation and package assembly.
- `python3 scripts/mudlet_suite.py --root /home/staging/.local/share/duris-client-dev/runs/primary-background-1.3.4`
  passed **19/19 expectations** in Mudlet 5.0.1 (thirteen positive scenarios
  and six expected failures).
- Reviewed the `lowhp` scenario, `text` scenario and artwork fallback,
  `lifecycle` reopened fixture, and their Errors-view screenshots. The feed
  remains black, ANSI colors and wrapping are intact, and no Lua errors appear.
  Visual PASS notes are recorded for those three runs; other scenarios received
  automated checks only.
- Pixel comparison with the 1.3.3 `text/scenario.png` confirms the feed changed
  from RGB `(12,11,9)` to `(0,0,0)` at `(600,500)`. Panel padding at `(252,500)`
  and `(600,608)` is also `(0,0,0)` in the new text screenshot.
- `candidate-comparison.json` in that evidence root confirms all nineteen
  tested archives have the same payload as the rebuilt root package, whose
  SHA-256 is `44452b7da3a78fdee712a300a1a3c49ec86994acb339f75efcc1a13cfab82fa0`.

This visual fix was checked offline at 1366×768 under Xvfb. No live server
check was needed; Mudlet 4.19.1 and physical desktop DPI remain unverified.

## 1.3.3 connection audit — 2026-10-14

The client/server source audit and fixes cover all **eleven GMCP packages
consumed by this client**, their login/reconnect/empty-state lifecycles, the
existing text/command interfaces, and the HTTPS zone-map dependency. Client
candidate **1.3.3** is prepared for publication to this repository's `master`
at the user's request. The user is handling the server repository separately;
changes in `/home/staging/duris` remain uncommitted by this audit. No release,
production restart or binary replacement was performed. The 1.3.2 results
below are retained as historical evidence.

### Fixes and connection matrix

| Connection | Finding and resulting behavior | Verification |
| --- | --- | --- |
| Telnet GMCP / Core.Hello / Supports | Advertisement omitted maps, ships and quests in some paths. Advertise all eleven packages with the built version, renew on reconnect, use Supports.Add, release gmod registrations on uninstall. | Real Mudlet loopback negotiation; received Hello/Supports log; `connections`, `server-wire`, `lifecycle`. |
| Character login, linkdead reconnect, late negotiation, GMCP preference re-enable | Event-only state could remain empty until gameplay changed it. Server sends identity, vitals, affects, room, group, quest, combat and ship clearing; schedules a map refresh. Linkdead account reconnect calls the same helper. | Native contract exercises bootstrap/negotiation and checks all caller hooks; GMCP preference regression; client `login` and `connections`. |
| Char.Vitals | Publish immediately on combat start/stop, damage and vamp healing. Flag group observers even if the affected member does not use GMCP. | Native combat/group hooks, gameplay telemetry regressions, actual serialized vitals in `server-wire`; `vitals`. |
| Char.Status | Name/class/race and login detection agree with actual fields; color normalization retained. | Production serializer replay, `login`, `information`. |
| Char.Affects | Initial snapshot now includes active effects; empty updates replace old effects. | Production serializer replay of populated/empty lists; `combat`. |
| Room.Info | Mapper now reads abbreviated keys in `doors` and explicit `closed`; retains legacy `#` exit fallback. Room/area/door/player/NPC/item names are escaped once by cJSON rather than twice. | Native quote-escaping regression; actual `Gate of "Dawn"` over Telnet; `maps`, `connections`, room/group fixtures. |
| Room.Map | Ship passenger rendering no longer temporarily marks a Telnet descriptor as WebSocket. Map output stays in its negotiated transport. | Server framing/source guard, Telnet output regressions, actual Room.Map decoding in `server-wire`; zone/wilderness transitions in `maps`. |
| Group.Status | New members/observers receive data; leaving/disbanding clears the departing and last member, refreshes remaining members. `group` refresh works for Telnet while retaining normal text. `maxSize` reflects good/evil properties (default 13; CTF 5). | Executable group mutation/disband and configured-limit checks, serialized populated/empty groups, `crowded`. |
| Comm.Channel | Channel/message/sender shape matches the client; existing text fallbacks retained. | Production nchat serialization over Telnet plus eight text/channel forms and six tabs in `chat`. |
| Combat.Update | Server now publishes applied damage rounds and immediate target/start/end state. Client treats explicit null as authoritative even for bleeding targets; retains state when the field is absent. Once rounds are observed, queued final text damage cannot count again after GMCP end. Counter reset preserves stream detection; disabling streaming restores text fallback. | Native applied-damage publication and start/stop hooks; real round/null replay followed by delayed text; `combat`, `connections`. |
| Quest.Status | Active/empty payloads agree; display the complete server description without adding duplicate Ask/Kill prefixes. | Production quest serializer replay, `information`, quest-remaining regression. |
| Ship.Info | Per-descriptor hashes deliver unchanged ships to new bridge observers and track personalized bonuses. Bridge exit clears data. Client renders nested armor/hull, weapons, equipment and cargo and passes maxSpeed to automation. | Native observer join/leave/rejoin and personalized-speed tests; actual serializer replay; ship screenshot review. |
| Ship.Contacts | Server refreshes each recipient and sends empty contacts on docking/departure. Client takes heading/speed from the envelope, allegiance from `race`, and target lock from `you_targeting`. Empty GMCP lists retire old text contacts and target locks. | Native docking/observer tests, real populated/empty replay, `connections` asserts relative order heading 160 from bearing 70. |
| Account menu / disconnect / new character | Clear character, inventory/equipment/who, group, affects, quest, combat, ship and mapper state; cancel login queries, command timers, scan reports and pending map callbacks. Re-arm same-socket character login. Chat history and user preferences remain available. | `connections`, `login`, `lifecycle`, real socket disconnect in `server-wire`. |
| Text and outgoing commands | INV→`inv`, EQ→`eq`, WHO→`who`, STATS→`score`, SHIP→`look contacts`, time, movement and ship heading interfaces match server handlers. Telnet GA ends inventory/equipment capture even with a custom prompt. | Server command/ship-handler inspection; real custom-prompt replay; mouse/key and recorded-command fixtures in `information`, `controls`, `text`. |
| HTTPS zone map | Existing `https://duris.sbs/api/wiki/zones/<zone>/map-data` shape remains compatible; no website change needed. | Zone 228 returned HTTP 200 with successful TLS verification, 7 nodes/12 edges and room 22800; retained `map-api-228.json`. Loopback `maps` checks errors, timeouts, stale responses and recovery. |

The applied-damage boundary does not retain damage-type/critical metadata;
new rounds deliberately report `damageType: "unknown"` and do not infer a
critical hit. Optional fields the server does not send, such as player-list
alignment, remain optional. This audit does not add new protocol features
such as Quest.Map consumption or a WebSocket client.

### Reproducible evidence

Evidence root: `/home/staging/.local/share/duris-client-dev` (outside Git).

- `runs/connections-reviewed-1.3.3`: final rebuilt package suite: **19/19
  expectations passed** (thirteen positive scenarios and six expected failures).
  Screenshot review recorded PASS for all thirteen positive scenarios.
  Every retained candidate payload matches the root archive exactly;
  `candidate-comparison.json` records that check. Root archive SHA-256:
  `646ae303623718e544a4468e3614bb7bc569c2cab5afd6cc42f729c8e62c8946`.
- `runs/connections-final-1.3.3`: preceding suite passed all 19 expectations;
  actual screenshots reviewed for all thirteen positive scenarios. Final review
  subsequently added cancellation of the separate scan timer and retention of
  GMCP damage capability on manual counter reset, with regressions for both.
- `runs/connections-suite-1.3.3`: initial suite exposed the removed legacy `#`
  door fallback; restored and verified in `connections-map-retest` and later
  suites. The first expanded wire test also exposed a fixture console-name
  capitalization error; corrected before the passing runs.
- `tests/mudlet/fixtures/server-gmcp.json`: all eleven packages produced by the
  server executable contract test against isolated world/mechanics state.
  Includes source hashes and server commit; contains no live player data.
  `tests/mudlet/gmcp_server.py` replays them over a loopback socket, writes frames
  in fragments, and records the actual Mudlet handshake.
- Server native regressions passed: `test_gui_gmcp_contract.py`,
  `test_telemetry_combat_hooks.py`, `test_telemetry_group_hooks.py`,
  `test_gmcp_prompt_regressions.py`, `test_telnet_fragmentation_contract.py`,
  `test_telnet_output_runtime.py`, `test_json_utils_runtime.py` (13 cases),
  `test_telemetry_gameplay_hooks.py`, `test_racewar_admission.py`, and
  `test_world_quest_remaining_unloaded.py`.
- Eight client controller unit tests passed. Server `make -C src -j4` passed;
  final log: `/home/staging/duris/bin/gui-connection-build-final.log`.
  The quote regression failed before its fix; evidence is retained at
  `/home/staging/duris/bin/gui-gmcp-room-escaping-before.log`.
- Both worktrees pass `git diff --check`. Changed C/C++ lines were formatted
  with `scripts/format.sh`; whole-file `--check` still flags existing baseline
  drift in `account/account.c`, `cmd/actoth.c`, and `net/comm.c`. The same drift
  was confirmed in their HEAD versions. Unrelated whole-file formatting was
  deliberately left out of this connection fix.

```bash
# From /home/staging/duris
make -C src -j4
python3 tests/async/test_gui_gmcp_contract.py
python3 tests/async/test_telemetry_combat_hooks.py
python3 tests/async/test_telemetry_group_hooks.py

# From /home/staging/gui
python3 scripts/capture_server_gmcp.py --server /home/staging/duris
python3 build.py
python3 -m unittest discover -s tests/mudlet -p 'test_*.py'
python3 scripts/mudlet_suite.py
```

### Verification boundaries

These are source/build, executable server-function, and **real Mudlet 5.0.1
Telnet/GMCP integration** results. The loopback peer replays actual serializer
output; it does not boot a complete game world. The new server candidate has
not been exercised through a production gameplay session. Ship combat and
other unavailable live world states are not claimed as live passes. The
4.19.1 minimum and other platforms still need separate manual verification.

Both trees were clean at audit start. The server `.env` declares production;
PID 3429849 remains the original `bin/server/dms 7777` process started at
17:47:57 UTC. The built replacement is `bin/server/dms_new`. Applying it to
production is a separate operational action requiring owner permission under
[server AGENTS.md](/home/staging/duris/AGENTS.md): “Never run migrations, wipes,
or operational scripts against production without owner/user permission.”
Source fixes are ready for review; no production activation is included in
these results. No credentials, player files or environment files were edited.

## Historical 1.3.2 testing

Updated **2026-10-14**. The recorded 1.3.1 defects and additional defects found
by offline/live testing are fixed in **1.3.2**. All eleven offline scenarios and
six deliberate failure cases pass their automated expectations in real Mudlet
5.0.1. Screenshot review passed for the eleven positive scenarios and ten
additional size/scaling runs. Both the runtime and syntax/build workflows
passed on GitHub after publication.

The user's target is this installed Ubuntu/Mudlet environment. Coverage of
other Mudlet versions, physical displays and unavailable live game states is
listed explicitly; this is not a claim that every possible platform or game
state has passed. The [Linux guide](../LINUX_DEVELOPMENT.md#automated-offline-tests)
contains the reproducible operator commands.

## Candidate and environment

| Item | Recorded value |
| --- | --- |
| Starting source | `aebfd727844a57c974cdb6f329377646732a836a` plus the source/diff saved per run |
| Package | 1.3.2; root archive rebuilt from `src/`, with matching VERSION/changelog |
| Root archive SHA-256 | `8710d00927eec1d2418ca65d87e1adb10d33099fefeee38cdcc2deb7be7c574b` |
| Package payload SHA-256 | `68192e95cdabd172a27ba3c9126122c5b2e4dfcf246f74d117ee1c5c2a3694d1` |
| OS / client | Ubuntu 26.04.1 amd64; native Mudlet 5.0.1; Qt 6.10.2 build/runtime |
| Compiler / font | Lua 5.1.5; DejaVu Sans Mono 12 (also the local Consolas substitution) |
| Display | Xvfb/Openbox; 1280×720, 1366×768, 1920×1080 at scale 1; 2732×1536 at scale 2 |
| Server source | `d27e2b5ec5431d6489acd6258c264dcb1aeec29a` |
| Website source | `f5efe2394d0a0ce9cbc99191316449fe266b6d56` |
| Live endpoint | Confirmed running Duris listener at `74.208.126.44:7777`; test character Veridian |

The official Ubuntu Mudlet installer was checksum-verified:
`6ea43609e9d043e9272b67ddb356ba8b33894682453ddfb4d61c0406e5dc8b25`.
Every test requires a real Lua 5.1 compiler, validates ZIP/XML, all three
assembled scripts, both injected versions and source assets before import.

Build ZIP timestamps vary. Each manifest records its exact archive hash;
`payload_sha256` additionally identifies uncompressed filenames/content.
`artifacts/remediation/candidate-comparison.json` verifies that the final suite
and size-matrix archives contain the same package payload as the root archive.
The companion and fixtures never enter the player package.

## Evidence and how to reproduce

Evidence root: `/home/staging/.local/share/duris-client-dev` (outside Git).
These links refer to retained local directories on this workstation:

- [Final full suite](../../../.local/share/duris-client-dev/runs/final-reviewed-1.3.2):
  one fresh profile per scenario; `suite-results.json` records all 17 cases.
- [Final size/scaling matrix](../../../.local/share/duris-client-dev/runs/final-reviewed-matrix-1.3.2):
  `matrix-results.json`, manifests, checkpoints and screenshots.
- [Live and before/after evidence](../../../.local/share/duris-client-dev/artifacts/remediation):
  `live-final.json`, `live-extra.json`, `live-logout.json`, `live-fresh-errors.png` and
  `candidate-comparison.json`.
- [Original setup evidence](../../../.local/share/duris-client-dev/artifacts/setup-20261014T184545Z):
  the 1.3.1 baseline, including the first failing artwork/footer/input captures.

Each run retains its built archive, source diff, controller, fixture inputs,
manifest, results, readable report, main-console text, application logs and
actual screenshots. Filenames identify intermediate transitions, including
failures and recovery. Assertions and visual review are separate result fields.
The controller returns zero for automated success; overall status remains
`NOT RUN` until an actual review is recorded. A failed assertion/error/cleanup
cannot be promoted to a passing overall result by visual review.

```bash
python3 scripts/mudlet_test.py doctor
python3 -m unittest discover -s tests/mudlet -p 'test_*.py'
python3 scripts/mudlet_suite.py
python3 scripts/mudlet_test.py run --scenario maps --size 1280x720 --timeout 70
python3 scripts/mudlet_test.py run --scenario crowded --scale 2 --size 2732x1536
```

The suite never reads `.env`, connects to Duris or uses the public map service.
It uses a loopback map server and records attempted commands in a disconnected
profile. The separate live profile has no test companion, send override or map
override. Credentials were read privately from ignored `.env`; none are in the
repo, fixtures, reports or shared screenshots.

## Findings and fixes

All package findings below are fixed; evidence is in the named final scenario
and the retained earlier failing runs. Severity describes the original impact.

| ID / severity | Reproduction and observed failure | Fix and verification |
| --- | --- | --- |
| LINUX-001 / cosmetic | Linux import selected the gradient although the installed artwork existed: Windows backslashes made `io.open()` fail. | Preserve compatible separators; `lowhp` shows artwork, `text` verifies both missing-asset fallback and restoration. |
| LINUX-002 / layout | Custom and native command inputs both remained visible. Mudlet 5.0.1 rejects disabling its main command line. | Keep the native input, reclaim console space; keyboard/tab/control checks and all sizes show one main input. |
| LINUX-003 / cosmetic | Footer showed v1.0 while package/runtime were 1.3.1. | Render the build-injected version; final screenshots show 1.3.2. |
| LIFECYCLE-001 / high | Uninstall left UI, 17 UI event entries, 2 mapper handlers, 162 automation aliases and 71 triggers. Hide/show also reset state. | Own and cancel callbacks, aliases, triggers and download handlers; delete widgets where supported; preserve state on hide/show. `lifecycle` tests three hide/show cycles, pending actions/download, uninstall, replacement and full process reopen. Original `uninstall-before.json/png` retained. |
| GROUP-001 / layout | Twelve members overlapped and clipped into the players panel; a long NPC name lost its marker. Final screenshot review also found the scrolled viewport could stay beyond the remaining members after removal. | Scroll within the group panel using readable row heights, retain `*`, supply full-name tooltip, and hide departing widgets before deferred deletion to recompute scroll extents; `crowded` includes scrolling, removal and solo transitions at all sizes. |
| COMBAT-001 / state | A fight using GMCP left the source flag set, suppressing text damage in the next fight; mixed sources could double count. | Reset source at fight end and keep one source per fight; `combat` verifies both source orders and next-fight text fallback. |
| COMBAT-002 / runtime | Actual disengage sent `Combat.Update {target:null}`. Mudlet's truthy null sentinel caused a table-indexing error. | Require target/tank tables. `combat` decodes JSON null; live training-dummy disengage receives the real update with no Lua error. Earlier `live-combat-errors.txt` retained. |
| TEXT-001 / layout | Real long NPC/room text was clipped by a fixed 400-column console. | Use automatic wrapping; `text` verifies the ending across wrapped rows, with readable live room output and size checks. |
| INV-001 / data loss | Live inventory's bare names, capitalized names and `[2]` counts were discarded; deduplication could suppress identical items. | Retain nonempty item lines until the prompt, including repeats and empty completion; `information` and actual live inventory pass. |
| EQ-001 / stale state | Server's empty-equipment message has no normal capture header, leaving old equipment visible. | Clear on that message and show an explicit empty state; offline populated→empty transition and live EQ pass. |
| STATS-001 / state/command | Live class contained raw color codes, room text became stale, and STATS requested immortal `stat` help. | Normalize identity, refresh on room changes and request `score`; `information` plus live north/south movement pass. |
| ROOM-001 / runtime | Omitting optional area text fell back to a numeric zone ID and crashed color rendering. | Normalize the fallback to text; `lifecycle` includes that room payload. |
| MAP-001 / state/error | Repeated requests, unowned completion handlers and malformed/delayed responses could leave bad state or replace wilderness. | Deduplicate requests, validate nested data, bound waits to 15 seconds, cancel owned handlers, reject stale rendering. `maps` and pending-download uninstall pass. |
| MAP-002 / stale display | Failed new-zone fetch retained the previous map; CPU-time throttling could leave an idle client stale. | Show unavailable-map state and coalesce updates using wall time; malformed/503/schema/timeout/recovery checkpoints pass. |
| MAP-003 / hover/layout | Player marker intercepted room hover; fixed tooltip width/position could exceed a narrow map. | Decorative labels pass mouse events through; constrain tooltip width/position. Actual hover screenshots show the room ID/name within the map at 1280×720 and larger sizes. |
| SETUP-001 / environment | Default `generic_mapper` emitted unrelated prompt warnings in the baseline. | Sanitized offline profiles include only the candidate and test companion. Saved manual profile has the generic package removed. |

Harness defects were kept separate: the first chat fixture used the wrong
console-name capitalization; a menu click hit its header; uninstall checks ran
before Mudlet's deferred deletion; a long-line assertion ignored wrapping;
the saved companion could load before the package after replacement; a live
login helper initially accepted cached GMCP; and failure-message matching did
not account for wrapped lines. Each was corrected and rerun. The controller
also now fails if capture/reopen raises an exception after fixture assertions
have passed; a focused unit test guards that failure path.

The earlier manual desktop helper left an orphaned Xvfb holding its lock after
Mudlet exited. Its ownership was verified before stopping that process. Final
automated runs shut down normally, and the final process check found no Mudlet,
Openbox or Xvfb processes left behind. Download cancellation removes handlers
and timers; Mudlet may still finish the underlying transfer into its profile.

## Offline results

The final full suite is under `runs/final-reviewed-1.3.2/<scenario>/<run-id>`.
Every positive run completed normal shutdown, owned-process cleanup and Lua
error collection. Negative cases intentionally have `FAIL` run status and exit
1; the suite passes only when the expected failure is observed.

| Scenario | Automated result | Observed coverage |
| --- | --- | --- |
| lowhp | PASS | Candidate-only startup, background/version, 15% HP, mana/movement, two members, incoming text and off defaults |
| vitals | PASS | Full/zero/absent maxima, non-mana class, experience notice, coins and STATS |
| crowded | PASS | Twelve-member scrolling group, NPC/away/weakest markers, crowded NPC/item/player lists, removal and empty-room clearing |
| combat | PASS | Target/tank, affects/expiry, null target, fight reset, GMCP/text deduplication and fallback |
| chat | PASS | Eight incoming channel forms, all six tabs, wrapping/timestamps, outgoing tell history and private window |
| information | PASS | Mouse-driven INV/EQ/WHO/STATS/SHIP, actual-format inventory, empty gear, quest progress/clear, contact range ordering/removal |
| maps | PASS | Loopback requests/counts, zone/current room/doors/hover/zoom, wilderness, delayed responses, malformed JSON/nested schema, HTTP 503, timeout and reload recovery |
| controls | PASS | Native input, numpad on/off, representative aliases, every default-off toggle, enabled autoStand, selected context command, spam cancellation and persisted settings |
| login | PASS | One time query per login and renewal after a connection event |
| text | PASS | Artwork/fallback, scan format/summary, alert, ANSI and long-line wrapping |
| lifecycle | PASS | Hide/show state, resource deletion, pending-action cancellation, uninstall/reinstall, saved-profile full restart |
| assertion/timer/event failures | PASS (expected FAIL) | All three deliberate failures detected, with error evidence and clean shutdown |
| wrong profile/candidate/no readiness | PASS (expected FAIL) | No readiness accepted; bounded failure with diagnostic capture and clean shutdown |
| Controller unit tests | PASS | Eight tests, including old-version isolation rejection and failure after an initially passing fixture |

The additional matrix repeats startup/lowhp, crowded/empty room and maps at
1280×720, 1920×1080 and 2732×1536 scale 2; controls also repeat at scale 2.
Actual achieved dimensions are recorded in manifests. The ordinary full suite
uses 1366×768. Each invocation uses a clean profile; lowhp is therefore repeated
across independent launches. These are actual X/Qt mouse/key events, not a
physical keyboard or monitor test.

Visual review examines artwork/fallback, wrapping, contrast, input visibility,
scrolling, overlapping panels, map hover and state clearing. Narrow names and
area headings remain intentionally abbreviated/clipped within their panels,
with full-name tooltips; crowded consoles retain scrollable history. No pixel
baseline is automatically accepted or masked. Per-run review notes identify
the reviewed evidence. All 21 positive runs have recorded overall `PASS`.
The earlier `release-1.3.2` crowded run is retained with visual `FAIL`: its
`02-member-removal.png` exposed the scroll-extent defect despite passing state
assertions. Final removal screenshots at all four geometries show both members.
The final lifecycle run passed 319 assertions before restart and another 27
after reopening the saved profile.

## Live integration

`Duris-Live-Test` imported the rebuilt root archive with all automation off.
The listener was verified from the running local production service and bound
socket. No server/website code, game configuration or service was changed.
The live helper waits for a **new** Char.Status event after connection; cached
GMCP cannot count as a login. Final core checks passed **31 assertions**.

| Check | Result and limits |
| --- | --- |
| Transport/login/reconnect | PASS: real GMCP negotiation, Char.Status/Vitals/Affects, Room.Info and Quest.Status; multiple clean replacement/reconnect cycles |
| Inventory/EQ/WHO/STATS | PASS: actual responses captured, bare/capitalized/count items retained, empty gear shown, clean class text and player `score` command |
| Movement/room/zone map | PASS: north from room 22800 to 22801, refreshed STATS/room/exits, south back to 22800; actual public HTTPS zone map rendered |
| Training-dummy combat | PASS for attack/disengage and null-target clearing, with actual Combat.Update and no Lua errors. This dummy check does not establish a full multi-round combat stream. |
| Group/affects/quests | Solo/empty affects/inactive quest states observed; populated group, active affects and active quest progression NOT RUN live |
| Chat | Self-tell probe refused by server; no message sent to another player. Live Comm.Channel NOT RUN; synthetic routing passes. |
| Ships/wilderness | NOT RUN live: no test ship or known short wilderness route in the available state; corresponding offline fixtures pass |
| Errors and logout | `live-fresh-errors.png` and error capture clean in a new Mudlet process; normal `quit`/account-menu exit confirmed disconnected in starting room 22800; desktop closed normally |

## Compatibility, CI and remaining coverage

- **Primary target:** Ubuntu 26.04.1 / Mudlet 5.0.1 passed the exercised local
  behavior and rendering checks. Scale 2 is simulated in Xvfb; physical DPI,
  physical input, Windows and macOS remain **NOT RUN**.
- **Declared minimum 4.19.1:** **BLOCKED / not verified**. Its official GitHub
  release exposes no binary assets, and the attempted old official Linux
  AppImage URL was unavailable (the latest recorded request returned HTTP 403).
  See `minimum-version-attempt.json`. No unverified third-party binary was used.
  A compatible 4.19.1 installation and the manual portable/offline workflow
  are still needed; 5.x `--offline`/XDG startup is deliberately refused for 4.x.
- **Unavailable live states:** the table above remains open; synthetic
  fixtures do not substitute for live group/ship/wilderness/chat/active-quest
  and full combat checks. Quest-map rendering remains an unsupported feature.
- **Remote CI:** first push reached `master` at `66d5d69`. The first runtime
  [attempt](https://github.com/LuminariMUD/duris-client/actions/runs/38630930024)
  was rejected before jobs started: the job-level environment referenced
  `runner.temp`, which is unavailable in that expression context. Artifact
  setup now uses `$RUNNER_TEMP` inside a step and writes `$GITHUB_ENV`;
  the corrected [runtime run](https://github.com/LuminariMUD/duris-client/actions/runs/38631065544)
  at `e327e8a` **passed**, including all 17 scenario/fault expectations,
  eight controller checks, cleanup and artifact upload. The corresponding
  [syntax/build run](https://github.com/LuminariMUD/duris-client/actions/runs/38631065661)
  also **passed**. Runtime evidence is retained for 14 days as artifact
  `mudlet-runtime-e327e8a4d06542b824614f5b4cfea0179c2dd213` (ID `11925974054`);
  local API result snapshots are in `artifacts/remediation/ci-*.json`.
  `.github/workflows/mudlet-runtime.yml` pins Ubuntu 26.04, Mudlet 5.0.1 and its
  installer checksum, runs the same suite, bounds runtime and uploads evidence
  on failure. It supports manual dispatch and relevant push/PR changes.
  CI success means automated expectations passed; screenshot review remains
  explicit. The existing fast syntax/build workflow is retained.

The original seven-phase plan and 1.3.1 setup report remain in Git history at
[`aebfd72`](https://github.com/LuminariMUD/duris-client/blob/aebfd727844a57c974cdb6f329377646732a836a/docs/ongoing-projects/mudlet-local-testing.md).
Environment/baseline, repeatable execution, offline fixtures, triage and operator
documentation are implemented. Live/compatibility has the explicit limits
above; remote CI execution and evidence upload passed. No unresolved
reproduced defect currently blocks ordinary use in the tested primary target.

## Issue #5 dashboard chunk — 2026-10-22

Candidate 2.0.0 adds ten adjustable dashboard frames. Real Mudlet 5.0.1 / Qt
6.11.1, Xvfb 1366x768 scale 1: physical title drag, border resize, right-click
menu, reset button, all dashboard actions, off/on and profile restart pass.
The 21-case suite ran with 19 initial passes; fixes for hover dispatch and a
wrap-sensitive chat assertion passed targeted chat/maps reruns. Layout/lifecycle
also pass after restoring explicitly hidden frame bodies and clearing frame
menu registries. Ten Python controller tests pass. Inspected default,
resized, reset/menu, mixed-state and Errors-view images; no Lua errors.
See [candidate evidence](../testing/issue-5/dashboard-evidence.json) for hashes,
run paths and selected screenshots. Private chats, cached map redraw, full size/
scale matrix and 4.x qualification remain pending in the implementation plan.

## Issue #5 integration qualification — 2026-10-22

Candidate **2.1.0** completes private frame controls, fixed recovery, cached
map redraw and teardown ownership. **21/21** full-suite cases pass on real
Mudlet 5.0.1; all six additional layout/crowded size/scale cases pass. Targeted
final layout/bounds (121 + 31 reopen), lifecycle (332 + 27 reopen), controls and
maps pass after the last menu/heading changes; unaffected suite/matrix evidence
is reused. Ten controller and fifteen release tests pass, and local release
preparation confirms the committed candidate payload.

Real **Mudlet 4.22.0**, isolated extracted portable runtime, passes physical
pointer actions, private Send/input, right-click and fixed recovery menus,
reset and saved-profile reopening. Inspected default/crowded/private/map-maximize
and Errors screenshots on 5.0.1 and the 4.22 recovery/reopened/Errors captures.

Live `mud.duris.sbs:7777` (user-confirmed endpoint) authenticated, received fresh
identity/vitals/room GMCP and passed **35 layout assertions** with all automation
off. Reset retains game state/scrollback and off/on retains customization. Normal
quit/account disconnect completed, and the isolated desktop closed. Published
results contain aggregate checks only; credentials and live text/screenshots
are excluded. No server/website code or configuration changed.

[Exact candidate identities and reused evidence](../testing/issue-5/integration-evidence.json).
**4.19.1 remains unverified:** no official GitHub binary assets and no 4.19.1
entry in the current [official archive](https://www.mudlet.org/wp-content/files/?C=M%3BO%3DD);
the attempted old Linux URL returned 404. Physical DPI/input and Windows/macOS
also remain NOT RUN. This is the same minimum-version limit already recorded
for the incumbent package, not a new minimum-version claim.

## Issue #23 time-command gagging — 2026-10-28

Candidate **2.4.1** ends the silent login query at the current server's
`Current time is:` line. A three-second owned timer bounds missing/partial
replies; the next outgoing command also ends suppression so manual requests
and time-display clicks stay visible. The obsolete indented EST trigger is
removed. HUD parsing, staff timestamps and shutdown notices remain available.

The new `time` scenario fails on the original 2.4.0 package at
`current server reply completes silent query`. With the fix, all **58 assertions**
pass in real Mudlet, including native command-line/send events, physical HUD
clicks, visible-console output, missing/partial replies, and disconnect/new-session
timer cleanup. Values are synthetic and follow Duris `do_time()` at
`bca944c4e4146a5b91b6b3fdd7c745587ded1e3d`; no live login was used.

Validation:

- **24/24 suite cases pass on Mudlet 5.0.1 / Qt 6.11.1 and
  Mudlet 5.0.2 / Qt 6.11.3**, Xvfb 1366x768 scale 1, including expected negative/fault results,
  normal shutdown and owned-process cleanup.
- **11 controller tests and 15 release tests pass**. Lua/XML build and local
  release preparation validate the rebuilt committed package.
- Reviewed time-output checkpoints and Errors-view captures on both versions;
  manual/staff output, timeout recovery and pending-query HUD requests render
  correctly without Lua errors. Also inspected the 5.0.1 positive-scenario
  overview images and layout/reopen captures. Full DPI/platform qualification
  was not repeated; the existing 4.19.1 minimum-version limit remains.

Evidence roots below `~/.local/share/duris-client-dev/`:
`issue-23-before/20261028T203759Z-6cde4100-time` (baseline failure),
`issue-23-suite-5.0.1/` and `issue-23-suite/` (5.0.2). The time runs are
`20261028T204656Z-97bc4353-time` and `20261028T204238Z-ff3c9de5-time` respectively;
their visual reviews are recorded in `results.json`. Every suite candidate has
the same canonical package payload SHA-256:
`a347eeb71dbd031398348f633e8a851361e20f9a871f0872be2d0f74c836705a`.

Initial runs exposed an unrelated updater dialog preventing normal shutdown
and the local AppImage updating itself to 5.0.2. The controller now sets
Mudlet's supported `MUDLET_TEST_MODE=1` to skip updater checks. The original
cached 5.0.1 runtime was restored and the entire suite rerun successfully.
This changes only the disposable test process environment.

## PR #24 review follow-up — 2026-10-28

All five review findings were valid. The original-candidate observations are
preserved in `~/.local/share/duris-client-dev/pr24-adversarial-review/`
`20261028T212540Z-44dff5a2-time/review-observations.json`: four hidden early
manual reply lines, state/timer loss from a menu mention, premature paid awards
from foreign dice, unequal 120-ticket odds, and the unrecognized sunset.
The menu, dice and clock contracts at server revision
`bca944c4e4146a5b91b6b3fdd7c745587ded1e3d` remain unchanged in the inspected
server checkout at `b7498fb6ba3d714cd8a4370571022079e58d8150`.

The unreleased **2.4.1** candidate now cancels its delayed query when a manual
or physical HUD `time` request precedes it. It recognizes the complete server
account-menu header only immediately after its top border. Clock queries and
actual announcements agree on dawn 04–08, day 09–15, dusk 16–18 and night
19–03. Paid/free splits validate character, sides, next roll index and result
range; large splits use base-100 digits with rejection sampling. Disconnects
discard outstanding split rolls.

Local validation on **Mudlet 5.0.1 / Qt 6.11.1**, Xvfb 1366x768 scale 1:

- `python3 scripts/mudlet_suite.py --root ~/.local/share/duris-client-dev/pr24-fixes-suite --jobs 2`
  passed **25/25 cases**, including expected negative/fault results, normal
  shutdown and owned-process cleanup. Its summary is `suite-results.json`.
- Focused `python3 scripts/mudlet_test.py run --scenario <name>` runs passed
  **107 time**, **151 split** and **117 connections** assertions. Evidence:
  `pr24-fixes-time/20261028T213831Z-c7e97f5e-time`,
  `pr24-fixes-split/20261028T213850Z-41cb3317-split`, and
  `pr24-fixes-connections/20261028T213850Z-c802794b-connections`, under the same
  development root. Their reviewed output and Errors-view screenshots show
  visible early replies, correct clock labels and no Lua errors; review notes
  are recorded in each `results.json`. Unaffected full-suite screenshots were
  not all re-reviewed.
- Exhaustive enumeration of all 10,000 two-die inputs for 120 tickets gives
  each ticket **83** accepted inputs, each equal-score bidder **1,660**, and
  **40** rejected inputs. Actual aliases/triggers verify retry, persisted paid
  scores, unchanged free scores, and ignored interleaved/duplicate/invalid dice.
- `python3 -m unittest discover -s tests/mudlet -p 'test_*.py'` passed **11**
  controller tests; `python3 -m unittest discover -s tests/release -v` passed
  **15** release tests. `python3 build.py`,
  `python3 scripts/release.py --output /tmp/duris-pr24-release`, and
  `git diff --check` passed.

All 25 suite candidates and the three focused runs match the final committed
package's canonical payload SHA-256:
`31662c80cd8f75f62386eb173be6ece99d4cf650770e83d4300395be65e9b11c`.
The earlier dual-version suite above applies to the earlier candidate; the
review fixes were tested on 5.0.1. Live login, Mudlet 4.19.1, other platforms
and physical DPI were not requalified. No live game session was used.

## Vamp overheal HP-bar bounds — 2026-10-31

Candidate **2.4.2** enables Geyser's `strict` fill limit on the player, tank,
target, and dynamically created group HP gauges. Actual over-cap HP remains
in state, GMCP snapshots, numeric labels, and percentage text. The new
`vamp-overheal` scenario is registered in the full offline suite.

The regression fails against the original **2.4.1** package at
`target HP fill stays inside its gauge at 1100/1000`. Baseline evidence is
`vamp-hp-before/20261031T114659Z-8ba0ecf6-vamp-overheal` below
`~/.local/share/duris-client-dev/`. The fixed scenario checks real fill widths
on all four gauges at 110%, 150%, and 250%, including replacement group rows,
preserved actual values, and recovery through full, injured, zero, negative,
and healed HP. Its target zero-health check preserves the existing 1% sliver
until explicit death is reported.

Validation on **Mudlet 5.0.1 / Qt 6.11.1**, Xvfb scale 1:

- `python3 scripts/mudlet_suite.py --root ~/.local/share/duris-client-dev/vamp-hp-suite --jobs 2`
  passed **26/26 cases**, including deliberate negative/fault cases, normal
  shutdown, and process cleanup. The summary is `suite-results.json`.
- Focused `vamp-overheal` runs passed **210 assertions each** at **1366x768**
  and **1280x720**. Their evidence directories are
  `vamp-hp-fixed/20261031T114804Z-e5a500f3-vamp-overheal` and
  `vamp-hp-720/20261031T114850Z-78746109-vamp-overheal` under the same root.
  Reviewed their 250% HP, recovery/negative HP, and Errors-view screenshots;
  fills stay within their panels, labels retain actual values, group has no
  horizontal scrollbar, and no Lua errors appear. Both visual reviews are
  recorded in `results.json`. Also inspected the suite's combat and crowded
  scenario overview images; unaffected screenshots were not all re-reviewed.
- **11 controller tests and 15 release tests pass**. `python3 build.py`,
  Lua 5.1 fixture compilation, local release preparation, and
  `git diff --check` pass. The version, changelog, and rebuilt `.mpackage`
  accompany the fix.

The candidate package payload SHA-256 is
`ddbe0869a855c1941e87282e85855d2498abfef13c3d78c82b917e0e64a020a3`.
Live login, Mudlet 4.19.1, other platforms, and physical DPI were not
requalified. No live game session was used.

## Issue #25 health ownership — 2026-11-01

The primary player HP gauge already reads only `Char.Vitals`. The reproduced
fault is in the second, tank display: a prompt received before character
identity leaves a guessed **20%** self condition displayed after identity
arrives, despite player vitals being **800/1000**. The original **2.4.2**
candidate fails `late identity replaces guessed self condition with own vitals`
in `issue25-before/20261101T111647Z-94d5ebe1-health-identity` below
`~/.local/share/duris-client-dev/`. The exact original live incident was not
captured; these are source-grounded offline reproductions.

Candidate **2.4.3** marks the primary gauge `YOU HP` and labels the other
displays `You: <character>`, `Tank: <name>`, and `Target: <name>`. Self identity
is reconciled on every tank paint. Prompt captures stop at their delimiters
instead of greedily consuming another field or rejecting a capital `E` in a
condition. Tank changes clear the previous owner's health, same-owner partial
updates retain only applicable data, and unavailable HP says `HP unknown`.
An assisted group member uses exact names and current numeric HP; group
updates refresh that selection and fresh combat roles supersede it. A
combatant named `You` is not treated as the player without an actual identity
match, and incomplete numeric HP cannot reuse an older percentage/condition.

Validation before the PR #29 reset follow-up on **Mudlet 5.0.1 / Qt 6.11.1**, Xvfb scale 1:

- `python3 scripts/mudlet_suite.py --root ~/.local/share/duris-client-dev/issue25-reviewed-suite --jobs 2`
  passed **27/27 cases**, including the new `health-identity` scenario, existing
  vamp-overheal coverage, expected negative/fault results, normal shutdown,
  and owned-process cleanup. The summary is `suite-results.json`.
- Focused `health-identity` runs passed **199 assertions each** at **1366x768**
  and **1280x720**. Evidence roots are
  `issue25-reviewed/20261101T112630Z-ed18f493-health-identity` and
  `issue25-reviewed-720/20261101T112711Z-efee8542-health-identity` under the
  development directory above. Reviewed critical-pet/healthy-player,
  healthy-pet/injured-player, the named-`You` combatant, and Errors-view
  screenshots as recorded in each `results.json`. Labels fit the default
  panels, own fill/color stays independent, and no Lua errors appear.
- **11 controller and 15 release tests pass**. Lua 5.1 syntax/fixture checks,
  full package build, final local release preparation, and `git diff --check`
  pass. Version, changelog, design notes, fixture provenance, and rebuilt
  `.mpackage` accompany the fix.

All suite/focused candidates listed above match package payload SHA-256:
`d0d92a828b1c5b57eff4fea75387e95119b3fc64933bd1b4fd00b41b6b59e1ef`.
The earlier `issue25-suite`, `issue25-final`, and `issue25-720` runs cover the
initial candidate, before the final identity/partial-health review changes.
Live login, Mudlet 4.19.1, other platforms, and physical DPI were not
requalified. No server or website files were changed.

### PR #29 reset follow-up

Review identified a valid interaction with the new group refresh: text death
and flee handlers reset the tank to self but retained `assistTarget`, so the
next group snapshot could restore the previous assisted combatant. The
extended fixture fails on the first PR candidate at the owner assertion after
the death/group sequence. Evidence is
`issue25-review-reset-before/20261101T113740Z-ea828b69-health-identity` under
the development root above. Both reset handlers now discard the selection.

The final **2.4.3** candidate passes **27/27 suite cases** in
`issue25-reset-suite/suite-results.json` and **219 assertions each** at
1366x768 and 1280x720 in
`issue25-reset-fixed/20261101T113824Z-2f51876d-health-identity` and
`issue25-reset-720/20261101T113917Z-76b91750-health-identity` respectively.
Reviewed death/flee plus group-refresh, injured-player/healthy-pet, and
Errors-view captures on this package, with review notes in each `results.json`.
No owner restoration, clipping, or Lua errors appear. Local release preparation
and `git diff --check` pass. All final suite/focused candidates match payload:
`06dffb73bfedbe7192d2aee61d25f099f4051cf77ba7c3524d4a7dd5b48773cc`.
The live/minimum-version/platform limits above remain unchanged.

## Room tabs, spell interface and preparation estimate — 2026-11-04

Candidate **2.5.0** was built from client base e141619 plus the working-tree
changes. The spell preparation fixtures follow Duris 7d722a314 and
[server PR #649](https://github.com/LuminariMUD/Duris/pull/649).

Mudlet 5.0.1 and Qt 6.11.1 under Xvfb on WSL2 passed **27/27** offline
suite cases, including expected negative cases and saved layout migration
and reopen. See `/tmp/duris-client-2.5.0-final-suite/suite-results.json`.
The loopback Telnet case passed 37 assertions covering support and
subscription, spell output with a custom prompt, active and elapsed
estimates, pause, completion, invalidation, GMCP disable and disconnect.

The information scenario passed 35 assertions at each of 1280×720,
1366×768 and 1920×1080 at scale 1. Screenshot review covered MOBS, ITEMS,
INV, EQ, the COMMUNE reply, the position/countdown row and the Errors view.
The countdown states and Errors view were also reviewed in the wire run.
Review notes are in each run's `results.json` under the suite root,
`/tmp/duris-client-2.5.0-small` and `/tmp/duris-client-2.5.0-wide`.

Lua 5.1 checks, 11 controller tests, 15 release tests and local release
preparation passed. Package payload SHA-256 is
2f14fcfbbe9a75b6929302cab972b313ad84ff0b1553aa0c0e13bfb28a45d4e2.
Live Duris, Mudlet 4.19.1 and native desktop DPI remain unverified.

## PR #31 regression fixes — 2026-11-04

Candidate **2.5.1** passed **28/28** cases on Mudlet 5.0.1 under Xvfb in
WSL2, including the expected negative cases. The loopback wire case passed
46 assertions. It exercised a rate-limited Supports.Add, an intervening login
time query and unrelated custom prompts, a second add-on's interest update
during uninstall, and a fresh snapshot after reinstall on the same socket.
The persistence case passed 29 assertions, including injected short writes
and failed closes for settings, custom commands, and automation/bid scores.
Layout checks preserved the v1 layout for rollback and restored the migrated
ITEMS selection after a full profile restart.

Reviewed the spell interface, preparation estimate, layout/reopen and Errors
captures. The information case also passed at 1180×540 with both middle panels
aligned and clear of the bottom panels. Evidence is under
`/tmp/duris-pr31-2.5.1-verified` and `/tmp/duris-pr31-2.5.1-short-fixed`.
Lua 5.1 checks, 11 controller tests, 15 release tests and local release
preparation passed. Every suite case used package payload SHA-256
`5632743c12b0b1f2c2d4e1ea779326e71d352bf930d9aea4342f7600bfca7137`.
Live Duris, Mudlet 4.19.1 and native desktop DPI remain unverified.

## Issue #32 group-panel rendering — 2026-11-08

Candidate **2.5.2** passed **29/29** cases on Mudlet 5.0.1 (Qt 6.11.1) under
Xvfb in WSL2/Ubuntu 24.04, including the expected negative cases. The new
`group-render` case passed 98 assertions using structural work counts rather
than millisecond limits. Lua 5.1 checks, 11 controller tests, 15 release tests
and local release preparation passed. Package payload SHA-256 is
`cd443272b9524541aee98e500e11a4db9a4e4e8c2300b6d72fe2b751009898eb`.

Reran the issue's loopback wire harness against 2.5.1 and this change in one
session (three trials per case, 12-member snapshots, marker dispatch to console
append, milliseconds). Both runs passed all 32 assertions, including every
marker reaching the console:

| Case | 2.5.1 | 2.5.2 |
| --- | --- | --- |
| No group update | 5 / 0 / 1 | 4 / 0 / 0 |
| One snapshot | 29 / 32 / 70 | 1 / 2 / 0 |
| Five snapshots | 162 / 137 / 332 | 2 / 4 / 1 |
| Five snapshots, GROUP hidden | 96 / 101 / 109 | 8 / 9 / 7 |
| Twenty snapshots | 741 / 739 / 766 | 10 / 18 / 15 |
| Five snapshots, text bytes first | 177 / 145 / 170 | 3 / 3 / 1 |

`renderGroup` ran 16 times instead of 112, with a 0 ms median instead of 31 ms.
The handler dropped from a 31 ms median to below stopwatch resolution. These are
synthetic bursts on one machine, not a production PvP packet rate, and they
measure handler ordering rather than pixel presentation.

Reviewed the scrolled identical/changed bursts (rows 7–12 stay in place), 13
members, resize, reopen after shrink (clamped to the top), solo, regroup,
crowded and Errors captures. Evidence was retained only in the session scratch
directory. Live Duris, Mudlet 4.19.1, native Windows/macOS and desktop DPI
remain unverified. The separate server output ordering in Duris #823 is
unaffected.

## PR #33 adversarial review — 2026-11-08

Visual review found an inherited GROUP warning-color defect: Geyser's default
`echo` adds an inline white foreground that overrides the label stylesheet.
Passing `nocolor` in the existing cached label helper restores the weakest-member,
away, movement and posture colors without repainting unchanged labels. No new
rendering mechanism was needed.

The added HTML-output regression fails against the original PR in
`/tmp/duris-pr33-color-before/20261108T160455Z-f55649b1-group-render` and passes
all 102 assertions after the fix in
`/tmp/duris-pr33-final/group-render/20261108T160540Z-6d1d22b8-group-render`.
The final suite at `/tmp/duris-pr33-final` passed 28/29 expectations on its
first attempt. The `no-readiness` fault hit an Xvfb/Openbox startup failure;
its isolated rerun at `/tmp/duris-pr33-no-readiness-retry/20261108T160825Z-a5e6bfd2-lowhp`
produced the expected acknowledgment timeout, normal shutdown and cleanup,
completing all 29 expectations. The initial unmodified suite also passed 29/29.
Inspected the scrolled burst, resize, shrink, solo, crowded warning colors and
Errors-view captures on Mudlet 5.0.1 / Qt 6.11.1 under WSL2/Xvfb. Lua 5.1,
11 controller tests, 15 release tests and local release preparation pass.
The unreleased version remains **2.5.2**; the package was rebuilt.
Live Duris, Mudlet 4.19.1, native Windows/macOS and physical DPI were not tested.

## SHIP refresh after another panel is restored — 2026-11-08

With SHIP active and Output maximized, ship updates were accepted but not
painted, and restoring Output left SHIP stale until the next ship update. The
extended `ship-table` case failed on this check before the fix and passes 61
assertions after it. Unrelated panel actions do not repaint a current SHIP view.

Candidate **2.5.3** passed **29/29** cases on Mudlet 5.0.1 (Qt 6.11.1) under
Xvfb in WSL2/Ubuntu 24.04, including the expected negative cases. Lua 5.1
checks, 11 controller tests, 15 release tests and local release preparation
passed. Package payload SHA-256 is
`6ddbf55d6709ad0cfb196ec430e74794d4b0e86d6b0d7979d8147e67e6ada9c6`.
Reviewed the reveal and Errors captures. Live Duris, Mudlet 4.19.1, native
Windows/macOS and desktop DPI remain unverified.

## PR #34 adversarial review — 2026-11-08

Rebased the single SHIP follow-up onto merged PR #33, retaining its GROUP
warning-color fix and the project-local ablation skill. Combined both testing-log
sections and rebuilt the 2.5.3 package to resolve the binary conflict.

Two additional inherited defects were confirmed and fixed:

- Maximizing Character, then Output, then restoring Output without a ship update
  left wide cards and buttons clipped in the compact panel. `applyPanel` now marks
  the existing ship dirty flag when the actual applied Character width changes.
  No extra cache or repaint on unchanged unrelated panel actions is needed.
- SHIP critical/damaged/sound text was white because Geyser's inline foreground
  overrode its stylesheet. The existing cached label helper now uses `nocolor`.

The geometry regression fails in
`/tmp/duris-pr34-geometry-before/20261108T161202Z-4339492f-ship-table`; the separate
HTML-output regression fails in
`/tmp/duris-pr34-color-before/20261108T161308Z-f97ae992-ship-table`.
The fixed scenario passes 70 assertions in
`/tmp/duris-pr34-fixed/20261108T161452Z-bdf17ee9-ship-table`, including the original
unrelated-action no-repaint check. Inspected expanded damage colors, compact
reveal after maximize transfer, minimum panel and Errors screenshots.
Lua 5.1, full build, 11 controller tests, 15 release tests and committed-package
release validation pass. The final integrated suite at `/tmp/duris-pr34-verified`
passes all **29/29** expectations on the first attempt, including 70 SHIP and
102 GROUP assertions, lifecycle/reopen, loopback GMCP and deliberate failures.
Live Duris, Mudlet 4.19.1, native Windows/macOS and
physical DPI remain unverified.

## 2.6.2 ScrollBox panel fill (issue #37) — 2026-11-11

Mudlet has no ScrollBox stylesheet API (`Geyser.ScrollBox:setStyleSheet` is
commented out upstream), so the viewport takes the Qt palette: black under this
Xvfb profile, light grey on the reporter's desktop. Before the fix GROUP sampled
`srgb(0,0,0)` beside panels at `srgb(12,11,9)`. After the fix GROUP solo,
12-member scrolled and regrouped views sample `srgb(12,11,9)`, with no stray
scrollbars. A first attempt at a 100% fill added both scrollbars in the solo view
because of the ScrollBox frame, and the fill is now inset by 4 px. The SHIP bridge
(`ship-table`) and context menu (`controls`) were inspected the same way.
group-render, ship-table, ship-bridge, information, crowded and controls pass, and
the full suite passes **31/31**. A light desktop theme, native Windows/macOS and
Mudlet 4.19.1 remain unverified. Scrollbars keep the system style.


## 2.6.3 review fixes: player-owned pager and INTERFACE during discovery — 2026-11-11

Two findings from the 2.6.3 review. First, a typed `spells` or preparation
command left the server pager to the player, but its capture still expired
8 s after the prompt, so reading a page longer than that lost the reply. The
capture now waits without a timeout, ignores unrelated lines while it waits,
continues on Return, and is dropped on any other answer (`show_string` in
`src/net/modify.c` consumes that input). Second, an INTERFACE click while the
read-only list was still in flight was dropped. It now runs the learned command.
The `information` scenario adds `spell-player-pager` (8.5 s real wait) and
discovery-click checks. With either fix removed, its own check fails. The full
suite passes **31/31** under Mudlet 5.0.1/Xvfb with an empty Errors view.
Live Duris paging and Mudlet 4.19.1 remain unverified.

## 2.7.0 review fixes: idle echoes, wrapped links, trimmed search, F3 restart — 2026-11-11

Four findings from the 2.7.0 review, each with a `console` scenario check that
fails when its fix is removed:

1. Completed main-window echoes were mirrored only when the next server line,
   command, note or find arrived. A 0.25 s timer now flushes them.
2. Wrapped main rows were rebuilt with `decho`, which dropped link actions. They
   are now joined in a hidden scratch line with `copy`/`paste`, then appended. A
   real click on a wrapped link runs it, and continuation rows still carry the
   dashed timestamp.
3. GAME OUTPUT trimming left `outputSearch.row`, the highlight and `ui find`
   links on stale numbers. A real trim (`setConsoleBufferSize`, then 30 lines)
   now keeps the search on its line.
4. The `f3SearchEnabled` pause lived only in memory, and Mudlet saves profile
   settings on exit. A simulated restart now restores the user's setting.

`console` passes 61 assertions and the full suite passes **32/32** under Mudlet 5.0.1/Xvfb,
with empty Errors views. Live Duris, Mudlet 4.19.1 (which may lack
`getTimestamp`, `enableTimeStamps` or `f3SearchEnabled`) and native DPI remain unverified.

## 2.12.1 Mob Panel grouping and selectors — 2026-11-21

Mudlet 5.0.1 on Linux/Xvfb passed the 69-assertion `information` scenario and
all 35 offline suite expectations. Native pointer clicks on the two bullywug
rows sent each row's selector for Look, Consider, Kill, a custom command and a
custom spell. The scenario also covers identical names with different vnums,
same-template stacks, legacy keyword collisions, masked infravision, a cleared
room and an old menu callback after a selector changes.

Reviewed `03-mob-templates.png`, `05-mob-hunter-row-after-input.png`,
`14-mob-selector-refresh.png`, `16-mob-legacy-collision-after-input.png` and
`errors-view.png` in the `20261121T171810Z-2627502f-information` suite run.
Production Duris, Mudlet 4.19.1 and native desktop DPI remain unverified.

PR review added a loopback regression for Telnet WONT GMCP while the game
socket stays open. The Mudlet run reproduced the stale menu on
the original PR head. After the fix, Mudlet 5.0.1 decoded the room selectors,
opened the mob menu on a native click, then cleared the list and closed the
menu when GMCP stopped. Reviewed the menu, cleared list and empty Errors view
in `20261121T173151Z-7be4f1ff-server-wire`, and repeated the separate rows, combat
tag, menu and legacy views in `20261121T173105Z-6b698cec-information`.

## 2.12.2 PLAYERS room selectors under racewar

`server-wire` used native row and menu clicks in Mudlet 5.0.1/Xvfb. The
original package sent `look Enemy` and failed the regression. The rebuilt
package sent `look 3.Human` and passed all 62 assertions. The loopback run
also checked legacy Look by name, name-based Consent, JSON null, selector
replacement, queued Look callback invalidation, and GMCP shutdown. Reviewed
the player menus, refreshed snapshot and empty Errors view in
`20261121T174842Z-3d0df857-server-wire`.

Duris's native room-selector harness at
`77c0ce2865ade168cae34d52408d2a58ce36c9cf` passed. It confirms that the
opposing human resolves by ordinal under racewar when lookup by name fails.
Production Duris, Mudlet 4.19.1 and native desktop DPI remain unverified.

## 2.12.3 Game Output XP gauge (issue #55) — 2026-11-21

Mudlet 5.0.1 on Linux/Xvfb passed 62 assertions in the \`vitals\` scenario at
1280×720 and 1366×768. The replay covers login, XP gain and loss, recovery to
the same percentage, reconnect, partial vitals, level changes, a met threshold,
maximum mortal level and loss of GMCP. Same-level XP notices still print, and
XP rollover does not produce a false gain notice.

Reviewed both \`07-xp-gain.png\` screenshots, the full \`15-xp-threshold.png\` at
1280×720, \`16-xp-max-level.png\` at 1366×768 and the Errors views.
The full XP label fits above the room and search row. The only Geyser debug
messages also appear on 2.12.2 when the fixture sends zero maxima for the
HP, mana, move and tank gauges. No XP gauge or Lua errors were observed.
Live Duris, Mudlet 4.19.1 and native desktop DPI remain unverified.

PR #56 maintenance replay on November 22 passed 73 assertions at each window
size in `queue-56-cap` runs `20261122T150249Z-456cf949-vitals` and
`20261122T150249Z-c8bcb91e-vitals`. The added checks cover a Vitals update
with a changed XP threshold before a delayed Status packet, reaching maximum
level before Vitals refreshes, and matching Live Stats and Game Output labels
at maximum level and after GMCP is disabled.
Reviewed the gain, maximum-level and Errors screenshots. The four existing
zero-maxima Geyser debug messages remained the only entries.

## 2.13.0 Auto-stand default (2026-11-22)

The Mudlet 5.0.1 Linux/Xvfb `controls` scenario passed all 151 assertions.
A fresh profile sent one `stand` on the mighty bash message. Disabling
auto-stand stopped the command, re-enabling it restored the trigger, and a
saved `off` suppressed the command after reloading the settings.

Reviewed `01-automation-defaults.png`, `04-context-menu.png`, and the empty
Errors view in `20261122T090350Z-f58e1460-controls`. Live Duris and Mudlet
4.19.1 were unverified.

After updating to master, the `queue-57` run
`20261122T150947Z-5928dc41-controls` passed 171 assertions. Nine pairs
of quoted and standalone notifications exercised the incoming text triggers,
including the archived wall-kick and sweep forms. A saved profile without
`autoStand` kept its other settings and adopted the default. Reviewed the
automation and context-menu screenshots and the empty Errors view.

## 2.14.0 Music player (2026-11-22)

Mudlet 5.0.1 on Linux/Xvfb passed 79 music assertions at 1280×720 and
1920×1080. The real media API kept a bundled MP3 playing and restarted it
when reselected after two seconds. The isolated media fixtures covered
synchronous stop events, delayed events for the old playback, short starts
and decode failures, legacy finish and pause behavior, zero volume and
recovery, a missing local file, saved preferences, and teardown.

Reviewed the playing strip, title-click menu and Errors view in
`queue-58-final` runs `20261122T152225Z-3ccdb9b4-music` and
`20261122T152225Z-af210b65-music`. The legacy fixture models the 4.19.1
table-form query returning a boolean and checks the working positional query.
FFmpeg decoded all 15 bundled MP3s to completion. Audible playback, native
desktop DPI, Mudlet 4.19.1 and live Duris remain unverified.

## 2026-12-04 — keyboard copy from GAME OUTPUT (#60)

Duris 2.14.0, Linux/X11 under Xvfb, 1366×768. The `copy` scenario drags
over known text, sends each shortcut and checks the system clipboard against
the exact selection. The split buffer uses different text in the scrollback
and live panes so copying from the wrong pane fails.

| Mudlet build | GAME OUTPUT keyboard copy | Right-click Copy and both command-line shortcuts |
| --- | --- | --- |
| 4.19.1, 5.0.1 and 5.1.2 | Both shortcuts left the clipboard unchanged, including in split view | Passed |
| 5.1.0-ptb-2026-12-02-ee768ef | Passed for a partial line, a multi-line selection and both split panes | Passed |

The 4.19.1 run (`minimum-copy-1796341074`) used the tagged source at
`f5516c3`, Ubuntu 24.04 and a separate portable profile. It loaded the
committed package. Reviewed all seven input captures and the empty Lua error log.

Reviewed the 5.x input checkpoints and Errors views for runs
`20261203T233442Z-0f8d374d-copy`, `20261203T233330Z-5c38494f-copy` and
`20261203T233404Z-15fd2c6f-copy`. Rerun with
`python3 scripts/mudlet_test.py run --scenario copy --mudlet /path/to/mudlet`.
The fixture allows an unchanged clipboard on the named affected builds only.
An unexpected value, inconsistent shortcuts, or a failed fallback fails the run.

On Windows Server 2025, the same fixture ran against the committed 2.14.0
package with native mouse and keyboard input. Mudlet 5.1.2 kept the sentinel
in all four panel cases. The Windows public test build at `ee768ef` copied the
exact text in each case. Right-click Copy and both command-line shortcuts passed
on both builds. The [Windows run](https://github.com/LuminariMUD/duris-client/actions/runs/47229964313)
contains each clipboard result and the reviewed screenshots.

[Issue #60](https://github.com/LuminariMUD/duris-client/issues/60) remains open for the same checks on Linux and Windows when Mudlet ships the fix in a stable release.

## 2026-12-04 dual-game map selection

Mudlet 5.0.1 / Qt 6.11.1 passed the offline `worlds` and `maps` scenarios.
The map, both native wiki-button clicks and switched origin were checked in
`/tmp/duris-dual-world-proofs/20261203T224124Z-a10f9b3c-worlds`.
Visual review covered the two map checkpoints and the Errors view.
Existing map behavior passed in
`/tmp/duris-dual-map-proofs/20261203T224124Z-5665f2ca-maps`.
Authenticated live checks and the 4.19.1 qualification are tracked in the
[dual-game plan](dual-game-compatibility.md).

The character-lifetime candidate 2.16.0 passed all 18 `game-session`
assertions in `/tmp/duris-dual-session-final/20261203T225319Z-0b625de8-game-session`. The preceding run's world-settings, roster and
Errors captures were inspected. The test covers same-name re-entry, a second
character, pending room delivery, protocol resync, saved actions, disposal
of the private send window and suppression of the New Duris roller.

Mudlet 5.1.2 passed all 33 `newduris-wire` assertions in
`/tmp/duris-dual-wire-proofs/20261203T232504Z-436c842f-newduris-wire`. Reviewed catalog, named-action and Errors screenshots.
Both live test profiles also entered their respective games using hostname
detection over TLS. Final live and minimum-version evidence is tracked
in the [dual-game plan](dual-game-compatibility.md).

## 2026-12-04 live and minimum-version qualification

Two isolated live Mudlet 5.1.2 profiles exercised each game over verified TLS.
The final 2.17.1 archive was installed on both sockets. New Duris used its
native catalog/non-caster and text gear paths; SBS supplied scoped owner
items. Host selection, wiki-button destinations, walking, chat, time, training
dummy combat, rent and re-entry passed. Both games withdrew room actions
on their live off message and restored them with fresh packets. The
characters were rented at their original inns and disconnected. The public
SBS map API reset HTTPS from the test environment; New Duris returned a graph.
No live login, credentials or player transcripts are included in the repository.

A separate release-mode Mudlet 4.19.1 build from upstream tag
`f5516c367ab0` / Qt 5.15.13 passed `protocol-wire` (15),
`newduris-wire` (36) and `game-session` (21) in clean portable profiles.
The captures show the New Duris catalog in SPELLS and the SBS protocol
instruments. All three Errors collections were empty.

The follow-up 2.17.2 ship viewport change passed the existing 110-assertion
`connections` case. The first 5.0.1 and 5.1.2 confirmations were:
`/tmp/duris-dual-scroll-final501/20261204T002457Z-4704dbfd-connections`
and `/tmp/duris-dual-scroll-final512/20261204T002457Z-1f517682-connections`. The 5.1.2 result fixes the 22-to-26 scroll jump noted in the
earlier GMCP adoption log. See the [implementation handoff](dual-game-compatibility.md)
for the PR stack and the final verification record.

The 2.17.2 full-suite candidate was `e340b1a`. A subsequent local-variable rename passed pinned Luacheck and Ruff and produced identical stripped Lua 5.1 bytecode in all three scripts. Its isolated Linux reference
suite passed all 39 expectations (33 ordinary plus 6 intentional failures).
Review covered the 33 final screenshots and the map, account roster, rendered
spell catalog, SBS wire panels, ship scroll and Errors checkpoints. An early
reference run had checked the delayed mapper widget before startup completed.
The probe now waits for the actual widget within a bounded window. The
final installed-code check still requires all three scripts and the expected
profile and version.

The exact final ship correction also passed `connections` on Mudlet 4.19.1,
5.0.1 and 5.1.2 (110 assertions on each). On 4.19.1, `game-session` (21),
`newduris-wire` (36) and `protocol-wire` (15) passed again on 2.17.2. Both
live accounts were rented at their original inns and disconnected. The
standalone evidence archive for the stack is
`~/.local/share/duris-client-dev/dual-game-qualification-20261204/`.

## 2026-12-04 GAME OUTPUT text size and timestamp wrap (2.18.0)

Candidate `3fe8184` (PR #71), Mudlet 5.1.2 / Qt 6.11.3 under WSL2/Xvfb. The full
suite passed all 41 expectations (35 ordinary plus 6 intentional failures),
2285 assertions, with the four known 5.1.2 clipboard skips in `copy`. `font`
(33) and `console` (83) now measure wrapping from the rows of one long unbroken
line (`T.wrapWidth`), because `getColumnCount` is the widget's width and not
the wrap width: at size 10 it reports 94 while text wraps at 91.

- Throwaway runs printed a 400-character line at sizes 7-14, 16, 18, 20 and 24.
  Every screenshot shows complete rows, including the sizes where Geyser's wrap
  width is larger than `getColumnCount` (146 against 135 at size 7).
- Changing the size while the interface was hidden, maximized, floating at
  minimum size, and scrolled back kept the size, wrap and scroll position.
- With `ui set timestamps on`, master 2.17.2 drew 78 of a row's 91 characters;
  the candidate wraps at 78 and each row continues where the last one ended.
  `console` fails without the fix on its new 13-character check.
- Reviewed: the `font` checkpoints and empty Errors view, the timestamp
  before/after captures, and the header at 1366x768 with the music strip.
  The rest of the suite's screenshots were not reviewed again.
- Pinned Luacheck 1.2.0 and Ruff 0.14.10, the lint, release and controller
  unit tests, and `scripts/release.py` package validation passed.

Not run: Mudlet 4.19.1 (its tagged Geyser source has the same `setFontSize`
re-wrap and the same 13-character time column), a live game, and a physical
desktop's fonts and DPI. Evidence:
`~/.local/share/duris-client-dev/pr71-output-font-20261204/`.

## 2026-12-06 Named panel fonts and GAME OUTPUT wrapping (2.19.0)

The 2.18.0 package reproduced two distinct right-edge problems in offline Mudlet
5.1.2. With GAME OUTPUT maximized at 2732×1536 and Qt scale 2, its last
freshly printed cell disappeared at sizes 11, 14 and 16, both with and without
timestamps. A long description could still look complete when its final word
happened to wrap earlier. The screenshot shows the same full-width test row in
both packages, cropped at the scrollbar.

![Last-column marker in 2.18.0 and 2.19.0](../testing/panel-text-size/output-edge.png)

The 2.19.0 candidate at `7c05b54` passed **288 fresh-output right-edge checks**.
Each of the eight configurations below exercised all integers from 7 to 24
with timestamps on and off. The test routed room prose and colored Unicode,
printed a long unbroken link, and compared the actual first and last cell on
the same screenshot scanline. The full-width markers checked ASCII cell
visibility. The Unicode and link assertions checked text preservation.

- Mudlet 5.1.2, scale 1: 1366×768 docked and maximized, and 1280×720 minimum-width floating.
- Mudlet 5.1.2, scale 2: 2732×1536 maximized.
- Mudlet 5.0.1: 1920×1080 docked at scale 1 and 2732×1536 maximized at scale 2.
- Direct `ArjUI.console:setFontSize` in 5.1.2: Liberation Mono at 1440×900 docked, and DejaVu Sans Mono at 1920×1080 minimum-width floating.

**Retained scrollback still has its arrival-time breaks.** The survey printed a
full row at size 7 before changing the size, width and clock. At 1366×768
docked, the retained row exceeded the new wrap width in 35 of the 36
combinations. Fresh text passed in all 36. The font and layout controls leave
stored lines intact so timestamps, links and row-based searches keep their
targets. Widening GAME OUTPUT or restoring the earlier font size makes room
to read the older row.

The named-font fixture passed in both Mudlet versions. It physically clicked
through the chooser and verified independent settings, CHARACTER inheritance,
new and open tell windows, GROUP rows, SHIP text, save failure and restoration
after rebuilding the UI. The full 5.1.2 suite passed 42 cases, including six
expected failure cases and the four previously recorded clipboard skips.
Visual review covered the chooser, resized panels, right-edge captures, Errors
view and the final views of the 36 ordinary scenarios. These runs used Linux
Xvfb and offline profiles. Physical desktop DPI and Mudlet 4.19.1 were untested.

Release comparison and selected original captures are in the local evidence
directory `~/.local/share/duris-client-dev/panel-fonts-20261206/`. The
[Linux guide](../LINUX_DEVELOPMENT.md#automated-offline-tests) gives the sweep command.

The independent PR review reproduced a layout gap when dragging an enlarged
docked TANK panel. The layout scenario now verifies that GAME OUTPUT grows on
the drag and gives the space back on redock. It also checks that a compact
workspace still fits a whole GAME OUTPUT row at size 24 with both combat panels
set to 24. Reviewed the before/after drag captures and the editor error log in
offline Mudlet 5.1.2.

The wrap survey now requires all 36 ordered font and timestamp checkpoints and
verifies an existing physical row survives each change. The updated survey passed
at minimum floating width on Mudlet 5.1.2 (1280×720) and maximized on Mudlet 5.0.1
(2732×1536 at 2×). These rechecks used disposable Linux profiles. The new font
behavior was not run on 4.19.1, on a live server, or on a physical desktop.

The Ship Table scenario also reproduced a regression at SHIP size 24 in a
wide Bridge near its layout threshold. The fixed-size port armor gauge now
keeps the same two-line value and condition while the ledger and Details grow.
The regression failed before the fix in Mudlet 5.1.2 and passed after it in
5.0.1. The before/after renders also show the rear armor and hull conditions.

## 2026-12-10 MAP source selection

The `worlds` scenario used a disposable Mudlet 5.1.2 profile at 1280×720.
Native clicks opened **ND / SBS** and exercised all three map choices.
The simulated SBS profile connected by IP and immediately fetched New Duris
zone data without changing its game, character, or combat totals. Reloading
profile settings restored both choices. A late SBS response for the same
zone was discarded and its temporary file was removed. An alternate graph
without the current room displayed the missing-room status.

Reviewed the two header buttons, dropdown, alternate zone graph, missing-room
status, and Errors view. The controls and status fit at the tested size, and
the Errors view was empty. The local visual run is
`~/.local/share/duris-client-dev/map-api-selector-visual/20261210T200550Z-7f5fbd78-worlds`.
This run used loopback map responses. Live gameplay, physical desktop DPI,
and Mudlet 4.19.1 were untested for this change.


### PR #73 review and regressions

The original package left zone files after a timed-out request or an
uninstall, reused a pending download after a manual reload, and fetched
a newly selected source while the mapper was paused. Loopback regressions
reproduced these behaviors. The updated package passed `worlds`, `maps`,
and `lifecycle` in offline Mudlet 5.1.2. These cover each reload command,
pause/resume with a response in flight, source selection while paused,
late HTTP replies after timeout and uninstall, and persistence of game
and map choices through package reinstall. The map scenario declares the
request counts checked against real loopback traffic.

Reviewed frozen and resumed maps, timeout recovery, the source menu, and
the empty Lua Errors views. Runs are under
`~/.local/share/duris-client-dev/pr73-review-after-visual/`. Live gameplay
and Mudlet 4.19.1 were outside this review run.
