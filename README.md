<p align="center">
  <img src="docs/assets/new-duris-header.png" alt="Duris — Arjinius Client: a Mudlet interface, illustrated with a bronze-lit fortress and an ancient map" width="100%">
</p>

<p align="center">
  <a href="https://github.com/Community-Duris/duris-client/releases/latest"><img src="https://img.shields.io/github/v/release/Community-Duris/duris-client?style=for-the-badge&amp;color=d4a855&amp;labelColor=16140f&amp;label=release" alt="Latest release"></a>
  <a href="https://www.mudlet.org/download/"><img src="https://img.shields.io/badge/Mudlet-4.19.1%2B-8c6e46?style=for-the-badge&amp;labelColor=16140f" alt="Requires Mudlet 4.19.1 or newer"></a>
  <a href="src/scripts/"><img src="https://img.shields.io/badge/code-Lua-7090c0?style=for-the-badge&amp;labelColor=16140f&amp;logo=lua&amp;logoColor=white" alt="Written in Lua"></a>
  <a href="src/scripts/ArjUI.lua"><img src="https://img.shields.io/badge/UI-Geyser-b89970?style=for-the-badge&amp;labelColor=16140f" alt="Built with Geyser"></a>
</p>
<p align="center">
  <a href="#new-duris--arjinius-client"><img src="https://img.shields.io/badge/scope-client_UI-8c6e46?style=for-the-badge&amp;labelColor=16140f" alt="Client-side UI package"></a>
  <a href="#install"><img src="https://img.shields.io/badge/GMCP-required-70b0c0?style=for-the-badge&amp;labelColor=16140f" alt="GMCP required"></a>
  <a href="#build-and-contribute"><img src="https://img.shields.io/badge/build-Python_3-7090c0?style=for-the-badge&amp;labelColor=16140f&amp;logo=python&amp;logoColor=white" alt="Build with Python 3"></a>
  <a href="https://github.com/Community-Duris/duris-client/releases/latest/download/duris-client.mpackage"><img src="https://img.shields.io/badge/download-.mpackage-d4a855?style=for-the-badge&amp;labelColor=16140f" alt="Download the Mudlet package"></a>
</p>

# New Duris · Arjinius Client

**The world in view. Your adventure at the center.**

A custom [Mudlet](https://www.mudlet.org/) interface for [New Duris](https://www.newduris.com/) and [Duris](https://duris.sbs/), with a bronze-and-charcoal frame, live character information, integrated maps, and organized chat. Its three-column layout keeps the game console central while room, group, and combat details stay within reach.

Community Duris publishes this build for New Duris. Arjinius / Arjin created the client and [LuminariMUD/duris-client](https://github.com/LuminariMUD/duris-client) maintains the upstream package.

**[Install](#install)** · **[Features](#features)** · **[Commands](#commands)** · **[How it works](#how-it-works)** · **[Design](docs/DESIGN.md)** · **[Build and contribute](#build-and-contribute)**

## Install

You need **Mudlet 4.19.1 or newer** and **GMCP enabled** in both the Mudlet profile and the game. For New Duris, use `mud.newduris.com` on port **4501** with TLS or port **4500** with Telnet. Use a separate Mudlet profile for each game. The client recognizes `mud.duris.sbs` and `mud.newduris.com` and uses the matching HTTPS wiki for maps by default. For a proxy, a local server or another hostname, select `ui game sbs` or `ui game newduris`; the client says so when it connects to a host it does not recognize. `ui game auto` restores hostname detection. When a profile is shared, each game has its own automation and custom commands, and both stay idle until a game is known. Returning to the New Duris roster clears character actions. The SBS stat roller stays inactive on New Duris. On New Duris, open SPELLS to read the catalog and type your preparation command (such as `memorize` or `pray`) to populate INTERFACE. A damage total marked with `*` can represent partial displayed damage. `ui damage` explains its source.

If your game is reachable and its map API is blocked, click **ND / SBS** in MAP and choose the other map source. The choice is saved per profile and reloads the current zone. **Auto** follows the selected game. Room IDs and layouts can differ between the two sites.

1. **[Download duris-client.mpackage](https://github.com/Community-Duris/duris-client/releases/latest/download/duris-client.mpackage)** from the [latest release](https://github.com/Community-Duris/duris-client/releases/latest). Each release lists its changes and a SHA-256 checksum; you do not need to build it yourself.
2. Open your Duris profile in Mudlet.
3. Open **Package Manager** (`Alt+O`), choose **Install New Package**, and select the downloaded `.mpackage`. See the [Mudlet Package Manager guide](https://wiki.mudlet.org/w/Manual:Package_Manager) for details.
4. Reconnect and enter the game so fresh character and room data can populate the interface.

The package is named **Arjinius Client** inside Mudlet. For updates, download the `.mpackage` from the [latest release](https://github.com/Community-Duris/duris-client/releases/latest), replace your installed copy through Package Manager, and reconnect. See [`CHANGELOG.md`](CHANGELOG.md) for what changed.

**Extra HP and MP bars covering CHAT?** New Mudlet profiles can include a second interface called `mudlet-base-ui`. The client asks compatible versions to step aside automatically. If bars remain, type `baseui hide` in Mudlet. Keep GMCP enabled. Use `baseui show` to bring the starter dock back. Reset Layout only moves Duris panels.

## Features

| At a glance | What the client provides |
| --- | --- |
| **A cohesive interface** | A dark fantasy frame, percentage-based layout, central game console, and Mudlet's native command line. |
| **Character and quests** | HP, mana, movement, progress toward the next level, position, character identity, coins, and active bartender quest details. Non-mana classes show **MP n/a**. |
| **Zone and wilderness maps** | Zone layouts from the Duris map API and wilderness maps from GMCP, with zoom controls, room tooltips, and a current-position marker. |
| **Walking on the surface** | GAME OUTPUT shows the text map and room response together. Bare directions such as `e`, `southwest` and numpad moves leave no extra rows in wilderness output. Mudlet's main window and log retain commands according to your echo settings. |
| **Room awareness** | Clickable exits, distinct closed/locked exit styles, MOBS and ITEMS tabs in ROOM, a separate PLAYERS panel, plus NPC annotations showing whom they are fighting. |
| **Combat and groups** | Target health and position, a prompt-derived tank display, affects, a per-fight damage counter, group size/capacity, moves per member, the most hurt member highlighted, and dimmed **AWAY** markers for members outside your room. |
| **Chat that stays organized** | **ALL / TELLS / NCHAT / ROOM / GUILD / GROUP**, with timestamps, individual tell windows, contact history for the current session, and alignment-colored nchat/jchat senders. |
| **Useful details nearby** | Inventory, equipment, who-list, and ship panels; context menus for common actions; in-game time; links to the world map and current zone's wiki page. |
| **Text intelligence** | Aligned, color-coded `scan` output with a per-direction summary; `+exp` notices with a kills-to-level estimate; banners when sanctuary, rage, war cry, or stone skin drop, when you are disarmed or scryed, and when a skill improves. |
| **Automation** | Auto-stand is on by default. Use `auto autoStand off` to turn it off. Your saved setting takes precedence. Auto-group on consent, auto-rescue for a list of names, auto-assist, re-rage, re-wield after disarm, auto-loot, bard song restart, follower traps, stat reroller, and ship hotkeys are off by default. Use `auto <name> on` to enable them. Repeat timers have separate start/stop commands. Type `auto` for help. |
| **Utility aliases** | Container, corpse, door, potion, bash-by-race, flee-stab, rebash-after-lag, hold-and-use wands, one-line identify, group casting, loot split by bidscore, ship orders and dock runs. Type `auto` for the list. |
| **Music player** | 15 original Duris tracks (about 72 minutes) in a small player at the top right of the frame: previous, play/pause, next and the track name. Shuffle is on by default. Click the name for the track list, shuffle, volume and your music folder, where you can add your own. Nothing plays until you press play. |
| **Numpad movement** | 8/2/4/6 move, 7/9/1/3 diagonals, `-` up, `+` down, 5 look, `/` scan, 0 flee. Turn off with `ui set keypad off`. |

Guild `gcc` messages route to **GUILD**, group `gsay` to **GROUP**, and `jchat` to **NCHAT**. `petition` and `wizmsg` appear in **ALL** with distinct colors. Tell windows and their history are session-only.

## Commands

Type these into the Mudlet command input:

| Command | Purpose |
| --- | --- |
| `ui on` | Show the interface, retaining its state and widgets. |
| `ui off` | Hide the interface and restore Mudlet's main output area; the native command line stays available. |
| `ui layout` | Show panel IDs and saved states. `ui layout unlock` enables title dragging and border resizing; `ui layout lock` prevents movement. |
| `ui layout reset` | Restore every dashboard panel and the default tabs without clearing game state or scrollback. The fixed **Reset layout** button does the same. |
| `ui panel <id> <action>` | Actions: `show`, `hide`, `minimize`, `restore`, `maximize`, `dock`, `float`, `lock`, `unlock`. Right-click a panel title or use the fixed **Panels** button for mouse controls. |
| `ui help` | List commands and numpad keys. |
| `ui debug` | Print a diagnostic report for bug reports: versions, connection, server features, how recently each GMCP message arrived, running triggers/timers and artwork. |
| Ctrl+End | Return GAME OUTPUT to live text and keep scrollback. Keypad End (Num Lock off) and keypad Enter also work with Ctrl. |
| GAME OUTPUT search box | Type in the box next to the room name and press Enter. Enter or ▲ (Shift+F3) finds the next older match, ▼ (F3) the next newer one. Mudlet's own search box only searches the hidden main window. |
| `ui find <text>` | List the latest GAME OUTPUT lines containing the text. Click one to scroll back to it. |
| **Panels → Text size** | Pick a panel or CHARACTER tab by name, then click a size or **Reset**. CHARACTER sets the base size for its tabs. A tab can have its own override. Reset that tab to follow CHARACTER again. ROOM covers MOBS and ITEMS, GEAR covers INV and EQ, and CHAT covers its channel tabs. PRIVATE TELLS sets conversation history. MAP sets the area and clock text, and WILDERNESS sets the grid at normal map zoom. |
| `ui font <panel> <size>` | For example, `ui font chat 14` or `ui font tank / buffs 12`. Sizes run from 7 to 24. Use `+`, `-`, or `reset` in place of a number. `ui font list` prints names and saved sizes. |
| `ui font <size>` | Set the GAME OUTPUT text size from 7 to 24 (default 10). `ui font +` and `ui font -` step by one, `ui font reset` restores the default, and `ui font` shows the current size. The **A▼** / **A▲** buttons next to **Reset layout** do the same. The size is saved. |
| `ui set chatGag on\|off` | Hide matched chat copies in GAME OUTPUT, including wrapped lines; CHAT and Mudlet's log retain them. Off by default. |
| `ui sound` | Sound alerts, off by default. `ui sound on\|off`. `ui sound <tell\|chat\|lowhp\|lowmove\|alert> on\|off` toggles one sound. `ui sound test <name>` plays it. `ui sound stop` stops playback. `ui sound volume <0-100>`. `ui sound hp\|moves <alert%> <reset%>` sets when the low-health/low-movement sound plays and re-arms. |
| `ui music` | Music player status and track list. `ui music play\|pause\|stop\|next\|prev`, `ui music <number>` plays that track, `ui music volume <0-100>` (0 stops and mutes music, positive volume applies from the next track), `ui music shuffle on\|off`, `ui music show\|hide`. `ui music folder` opens your music folder; `ui music rescan` picks up new files. |
| `ui damage` | Session damage report (total, hits, damage per second, current fight). `ui damage reset` clears it. Clicking the **DMG** counter in the target panel shows the same report. |
| `ui set` | List the toggles below. `ui set <name> on` or `off` changes one and remembers it. |
| `ui set compactHeader on` / `off` | Choose a quiet gradient (`on`) or the Stormwatch panorama (`off`, default). Both retain the slim frame and expanded panel workspace. |
| `auto` | ArjAuto help: automation toggles (`auto set`, `auto <name> on\|off`), variables (`vars`), and the utility aliases. |
| `mapper` | Show mapper help. |
| `mapper on` / `mapper off` | Enable or pause mapper updates. |
| `mapper status` | Show the current map mode, room, zone, and cache statistics. |
| `mapper debug` | Inspect current room, exit, and cached zone data. |
| `mapper legend` | Show what the wilderness map symbols mean (the game's defaults, in your colours). |
| `mapper reload` | Clear cached zone layouts; move or use `look` to request fresh room data and reload the map. |
| `mapper size 14` | Set zone room size; accepts integers from **8–20**. |
| `/mapreload` | An additional shortcut to clear the map cache. |

Toggles for `ui set`: `compactHeader` (off by default), `keypad` (numpad keys), `chatTimestamps`, `damageTracker`, `scanFormat`, `alerts`, `expTracker` (the latter six default to on), and `timestamps` (the time each GAME OUTPUT line arrived; off by default). All are saved to `arjui_settings.json` in your Mudlet profile folder. Changing the presentation preserves your output history, selected tabs, and live state; the saved mode also applies after reopening Mudlet.

Panel IDs are `map`, `room`, `output`, `character`, `players`, `chat`,
`vitals`, `tank`, and `target`. Existing conversations also use `tell:<name>`.
Private windows share move/resize and minimize/maximize controls, retain drafts
and history through reset, and start closed after reset. Their geometry and
history remain session-only.

In CHARACTER, GEAR contains INV and EQ. SPELLS has INTERFACE, which shows
your class's preparation list (`memorize`, `pray`, `commune`, ...), and SPELLS, the
master list of known spells. A primary click on INTERFACE runs the command and can
resume preparation. VITALS shows the estimated time remaining next to position on
servers that publish spell preparation over GMCP.

Panels start locked in their named home positions. Unlock to move or resize them;
adjusting a panel makes it float. **Dock** returns it home. Only one panel can
maximize at a time; **Restore** returns its previous state. Game output cannot
be hidden or minimized independently. Dashboard choices are saved in
`arjui_layout_v2.json` in this profile and survive reconnects and restarts.
The original `arjui_layout.json` remains available if you roll back. A reset
restores defaults even while `ui off`, without turning the UI on.

Use the map's **+ / −** controls to zoom. Click the active **STATS**, **INV**, **EQ**, **WHO**, or **SHIP** tab to send `score`, `inv`, `eq`, `who`, or `look ship` and refresh the corresponding information.

## How it works

Three Lua scripts run inside Mudlet. **ArjUI** builds the Geyser interface and processes live game information. **ArjMapper** uses the map area provided by ArjUI, combining room data with downloaded zone layouts or the server's wilderness map. **ArjAuto** holds the automation toggles and utility aliases; it reads ArjUI's live state (combat, position, group, ship) to decide when to act.

```mermaid
flowchart TB
    accTitle: Duris client data flow
    accDescr: The server supplies GMCP and game text to ArjUI. ArjMapper combines room GMCP with zone layouts from the web API and renders maps inside ArjUI. ArjAuto reads live state and sends commands for enabled behaviors and invoked utility aliases.
    server["Duris server"]
    wiki["Duris web API"]

    subgraph mudlet["Mudlet · Arjinius Client"]
        direction TB
        gmcp["GMCP events"]
        text["Game text and prompts"]
        ui["ArjUI.lua<br/>Interface and live state"]
        mapper["ArjMapper.lua<br/>Zone cache and map rendering"]
        auto["ArjAuto.lua<br/>Opt-in automation and utility aliases"]
        panels["Console · vitals · room · group<br/>combat · chat · character tabs"]
        maps["Zone and wilderness views<br/>inside ArjUI's map area"]

        gmcp -->|"Character, room, combat, group, chat, quest"| ui
        text -->|"Console, WHO and legacy fallback"| ui
        gmcp -->|"Room.Info · Room.Map"| mapper
        ui --> panels
        ui -.->|"Provides map container"| mapper
        mapper --> maps
        ui -->|"Live state"| auto
    end

    server --> gmcp
    server --> text
    wiki -->|"HTTPS zone layout JSON"| mapper
    auto -->|"Game commands"| server

    classDef source fill:#211b14,stroke:#d4a855,color:#f0dfbf,stroke-width:2px
    classDef transport fill:#14202a,stroke:#7090c0,color:#dce7f5
    classDef script fill:#302519,stroke:#d4a855,color:#fff0d4,stroke-width:2px
    classDef surface fill:#18241d,stroke:#7da68b,color:#e1f0e6
    class server,wiki source
    class gmcp,text transport
    class ui,mapper,auto script
    class panels,maps surface
    style mudlet fill:transparent,stroke:#8c6e46
    linkStyle default stroke:#8c6e46,stroke-width:1.5px
```

Most live panels use GMCP. Supporting servers supply the clock, explicit session/body transitions, outgoing applied-damage events and owner inventory/equipment snapshots. GEAR item links open normal actions or request a container's direct contents; expired selectors never become keyword targets. Chat tabs and private history retain validated server URL links and recipient colors. Older servers keep the text/prompt fallback for time, tank and gear, and the legacy damage-round/text source. WHO still captures game text. Several display helpers were adapted from the community "lielz scripts" collection; see [`docs/ongoing-projects/lielz-port.md`](docs/ongoing-projects/lielz-port.md). Zone layouts come from the selected game's `/api/wiki/zones/{zoneId}/map-data` endpoint and are cached in memory for that world. The mapper listens to `Room.Info` and `Room.Map` directly.

See the [design guide](docs/DESIGN.md) for panel proportions, visual conventions, interactions, data sources, and lifecycle behavior.

## Troubleshooting and current limits

- **Reporting a bug:** run `ui debug`, then select its lines in GAME OUTPUT, right-click and choose Copy, and paste them into the report.
- **Empty vitals or room panels:** run `ui debug`. Check that it reports `GMCP setting: on` and which GMCP messages show `never`, then reconnect and enter the game. Initial character setup uses `Char.Status` on login.
- **Blank or stale zone map:** run `mapper status` and `mapper debug`, check access to the Duris website, then try `mapper reload` followed by `look`.
- **Missing gear or clock information:** enable GMCP and open GEAR to subscribe to owner items. The clock subscribes automatically. An unavailable item view differs from an empty one; normal visibility and access rules still apply. Older servers and WHO depend on recognized text/prompt formats.
- **Damage counter has an asterisk:** the event history is incomplete after interruption, hotboot or quota removal. Re-enabling `ui set damageTracker on` explicitly requests future events; it does not replay lost hits. Reset the counters after restoring the stream to start a new baseline.
- **Older GAME OUTPUT text runs past the right edge.** Mudlet wraps each row when it arrives. Enlarging the font, enabling timestamps or narrowing the panel can put part of an earlier row out of view. Maximize GAME OUTPUT from its title menu or return to the earlier size to read it. Fresh output uses the current panel width.
- **GAME OUTPUT stays split after Ctrl+Enter:** Mudlet’s hint refers to its main window. Press **Ctrl+End** or middle-click inside GAME OUTPUT. While the Duris UI is shown, Ctrl+End returns to live output even in a multi-line draft. With `ui off`, it moves the cursor to the end of the input again.
- **Ctrl+C / Ctrl+Insert do not copy text selected in GAME OUTPUT, chat or another panel:** select the text, then right-click and choose Copy. Mudlet releases up to 5.1.2 send the keyboard shortcut to the main window only. Mudlet has [fixed this](https://github.com/Mudlet/Mudlet/pull/12845) for its next release, planned as 5.2.0; current public test builds already include the fix. Copying selected command-line text with the keyboard works in every version.
- **F3 / Shift+F3 do nothing in the GAME OUTPUT search:** some Mudlet builds do not pass function keys to scripts. This was seen with the Ubuntu 26.04 Mudlet 5.0.1 package (Qt 6.10); Qt 6.11 builds work. Press Enter in the search box, or click ▲ / ▼.
- **No music or a track does not play:** put audio files in your profile's `arjui_music` folder (`ui music folder` opens it), then run `ui music rescan`. MP3 works in every supported Mudlet; Ogg may not play in Mudlet 4.x on Windows. Mudlet 4.19.1 has no pause, so pause there stops the track and play starts it again from the beginning. If you replace a file with the same name, Mudlet may keep playing its cached copy. Give the replacement a new filename and rescan.
- **Need to restore the main console:** use `ui off`; `ui on` shows the existing interface again without rebuilding it.

The **SHIP** tab opens the **Captain's Table**: spatial armor/internal gauges, actual/ordered helm instruments, arc badges, a numbered manifest, crew watch and a contact bearing glass. Resize or maximize Character for the expanded composition. Narrow frames stack the sections; **Plot** expands the bearing glass locally. **Details** retains the complete selectable ledger, and **Copy** exports it. Your Bridge/Details preference is remembered. Ship data stays session-local.

Markers and badges inspect locally. **Look ship**, **Look crew** and **Contacts** each send their named reference command once. Timers are server counters; timer-ready does not mean a weapon can fire. The contact plot uses reported bearing/range, including altitude, with north at the top; X/Y remain tactical coordinates around our 50/50 reference. Updated servers supply weight/load, orders and richer slot/stamina/target facts. Older servers remain usable with unavailable facts shown as unknown. Quest-map rendering remains unimplemented. The [Captain's Table plan](docs/ongoing-projects/plan-ship-bridge.md) records qualification and remaining limits.

## Build and contribute

**Edit `src/`; build the package from those sources.** The build uses Python 3's standard library. It also runs a Lua syntax check when a supported `luac` executable is on your `PATH`.

```bash
# Assemble the installable package at the repository root
python3 build.py

# Syntax-check the Lua scripts only (install luac to make this check effective)
python3 build.py --check

# Write the package to another location
python3 build.py -o /tmp/duris-client.mpackage
```

| Path | Role |
| --- | --- |
| [`src/scripts/ArjUI.lua`](src/scripts/ArjUI.lua) | UI construction, GMCP handlers, text capture, chat, and commands. |
| [`src/scripts/ArjMapper.lua`](src/scripts/ArjMapper.lua) | Zone layout downloads, caching, wilderness rendering, and map controls. |
| [`src/scripts/ArjAuto.lua`](src/scripts/ArjAuto.lua) | Automation toggles, variables, utility aliases, ship hotkeys, loot split. Settings persist in `arjauto.json`. |
| [`src/package.xml`](src/package.xml) | Mudlet XML skeleton with `@@SCRIPT:Name@@` placeholders. |
| [`src/config.lua`](src/config.lua) | Package metadata. The build injects its version. |
| [`src/assets/`](src/assets/) | Images copied into the package unchanged. |
| [`VERSION`](VERSION) | Version source for packaged metadata and `ArjUI.VERSION`. |
| [`build.py`](build.py) | Injects Lua and version values, escapes script text, validates XML, and writes the package archive. |
| [`duris-client.mpackage`](duris-client.mpackage) | Committed build output; releases attach a copy built from the tag. |
| [`CHANGELOG.md`](CHANGELOG.md) | Release notes per version; the release workflow reads it. |
| [`scripts/`](scripts/) and [`tests/mudlet/`](tests/mudlet/) | Real Mudlet offline test controller, scenarios, fixtures, and review tooling. |
| [`docs/DESIGN.md`](docs/DESIGN.md) | Interface layout, visual conventions, interactions, architecture, and state ownership. |
| [`.github/workflows/`](.github/workflows/) | Pushes to `master` run build and offline runtime checks, then automatically publish any unreleased `VERSION`. See [`docs/RELEASING.md`](docs/RELEASING.md). |

When changing the package, bump `VERSION` (semantic versioning, see [`docs/RELEASING.md`](docs/RELEASING.md)), rebuild, and include the generated `.mpackage` with the source change. Let the build insert version strings; do not hand-edit the archive. Use Mudlet/Geyser APIs without external Lua dependencies, and preserve the dark fantasy style and percentage-based layout.

Repository-only documentation changes do not require a package version bump or rebuild.

**Validation has separate layers:** `--check` checks Lua syntax only and skips that check with a warning if `luac` is absent. A full build also validates the assembled XML. For runtime changes, run `python3 scripts/mudlet_suite.py` with the [Linux prerequisites](docs/LINUX_DEVELOPMENT.md#automated-offline-tests), then inspect and record review of its screenshots and Errors view. The suite runs offline scenarios in real Mudlet **5.0+**; a zero exit code establishes automated behavior, not visual approval. Live-server checks use a separate profile, and the declared **4.19.1** minimum needs separate manual verification.

Read [`AGENTS.md`](AGENTS.md) for repository guidance and the [documentation index](docs/README.md) for design, testing, protocol fixtures, and implementation history. The imported [Mudlet reference documents](docs/README.md#imported-reference-material) are background references from LuminariGUI; their project-specific architecture and MSDP instructions do not describe this package.

See [CONTRIBUTING.md](CONTRIBUTING.md) for the contribution workflow and [SUPPORT.md](SUPPORT.md) for help and bug reports. Participation follows our [Code of Conduct](CODE_OF_CONDUCT.md). Report security concerns through the private channel in [SECURITY.md](SECURITY.md).

## Credits and links

Originally created by **[Arjinius / Arjin](https://github.com/Arjinius)**. Development is maintained in **[LuminariMUD/duris-client](https://github.com/LuminariMUD/duris-client)**. Additional display helpers and automation derive from the community lielz scripts archive, and the Mudlet reference documents come from LuminariGUI.

**License status:** the project has no declared license. Existing credits are preserved and no new license is introduced; see [LICENSE.md](LICENSE.md).

[New Duris](https://www.newduris.com/) · [World map](https://www.newduris.com/wiki/map) · [Mudlet](https://www.mudlet.org/)
