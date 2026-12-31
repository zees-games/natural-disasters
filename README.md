![Natural Disasters banner](https://raw.githubusercontent.com/zees-games/natural-disasters/main/docs/banner.png)

Server-authoritative natural disasters for Godot 4.7+: thunderstorm, tornado, blizzard, wind and earthquake, plus a director that schedules them. Part of the [**GameSpice**](https://gamespice.net) family; `gs-core` is the only hard dependency, and `gs-server`'s console is used when present (duck-typed, never imported).

A disaster is a small record (`GSDisasterEvent`) that the authority sends once. Paths, gusts and shaking are deterministic functions of the record's seed and elapsed time, so clients draw the same funnel without a position ever being sent. The only per-event traffic afterwards is lightning strikes. Clients draw and never simulate.

## In game

Captured in [Fatal Contact](https://github.com/zees-games/game-fatal-contact) on its `dm_atrium` map.

| Thunderstorm | Tornado |
| --- | --- |
| ![Thunderstorm](https://raw.githubusercontent.com/zees-games/natural-disasters/main/docs/media/thunderstorm.gif) | ![Tornado](https://raw.githubusercontent.com/zees-games/natural-disasters/main/docs/media/tornado.gif) |
| **Blizzard** | **Wind** |
| ![Blizzard](https://raw.githubusercontent.com/zees-games/natural-disasters/main/docs/media/blizzard.gif) | ![Wind](https://raw.githubusercontent.com/zees-games/natural-disasters/main/docs/media/wind.gif) |
| **Earthquake** | |
| ![Earthquake](https://raw.githubusercontent.com/zees-games/natural-disasters/main/docs/media/earthquake.gif) | |

## Download / Getting started

This is a content pack for a GameSpice game, not a standalone download. Install [Godot 4.7+](https://godotengine.org/download), then let [gs-bootstrap](https://github.com/gamespice-platform/bootstrap) clone the game and link this pack into it:

```bash
git clone https://github.com/gamespice-platform/bootstrap.git
cd bootstrap
./bootstrap.sh
```

A ready-to-play bundle is not available yet; it is planned with the games' next release.

## What's in it

| What | Count | Which |
| --- | --- | --- |
| Addons (`provides.json`) | 1 | Natural Disasters |

## Using it

```gdscript
var disasters := GSDisasterManager.new()
disasters.authority = multiplayer.is_server()
disasters.send_fn = func(msg: Dictionary) -> void: my_broadcast(msg)   # authority only
disasters.damage_fn = func(target, amount, at, ev) -> void: target.hurt(amount)
add_child(disasters)

disasters.start(&"tornado", {"origin": Vector3(0, 0, 0), "duration": 60.0})   # returns a GSResult
```

On a client, feed every message the authority sent to `disasters.receive(msg)` (a `GSResult`; forged or malformed records are refused) and, when a player joins mid-disaster, call `disasters.send_snapshot(func(msg): send_to_that_peer(msg))` on the authority: it hands the callable one `start` per running disaster (`snapshot()` returns the same list). A host can set every hook in one line, `disasters.wire({"damage": ..., "push": ..., "send": ..., "bodies": ..., "players": ..., "origin": ...})` (a typo is `CODE_INVALID`), and `GSDisasterManager.damage_via(&"hurt")` / `push_via(&"add_push")` build the two hooks that just call a method on the target. `start` on a client and `receive` on the authority are both `CODE_FORBIDDEN`. gs-net is not imported: carry the dictionaries over whatever channel the game already has.

Nodes (all `GS`-prefixed, no autoloads, hosts found through `GSNodeRef`):

- `GSDisasterManager`: owns the disasters, the registry of kinds and the views. Hooks: `send_fn`, `damage_fn`, `player_push_fn`, `bodies_fn`, `players_fn`, `origin_fn`. Targets are found by group (`disaster_bodies`, `disaster_players`) or by the hooks; set meta `disaster_immune` to exempt a body. Duck methods on a target: `apply_disaster_push(dv)`, `apply_disaster_damage(amount, at)`, `take_damage(amount)`.
- `GSDisasterDirector`: schedules disasters on a seeded random interval, weighted by kind, honouring `max_active` and `kinds`.
- `GSDisasterShake`: camera shake through `h_offset`/`v_offset` only, never the transform.

Queries for a game's own physics: `wind_at(point)` (a vehicle can be pushed by it), `shake_at(point)`, `is_active(kind)`, `active()`. Lightning on cue: `get_kind(&"thunderstorm").strike(event, manager, at_point)`.

## Wiring it into a game (Fatal Contact)

Link `addons/natural_disasters` into the game's `addons/` (it needs `gs_core`; `gs_server` and `gs_sim` are optional). No map setup is needed.

Every machine adds one `GSDisasterManager` under the node the map is loaded into (or set its `world`) and one `GSDisasterShake`:

| Where | Wire |
|---|---|
| Authority (server or listen host) | `authority = true`, `send_fn` to broadcast to every client, `damage_fn`, `players_fn` (living players only), `player_push_fn`, and a `GSDisasterDirector` with `manager` set |
| Client | `authority = false`, `receive(msg)` for every message from the server, `players_fn` and `player_push_fn` if it predicts movement; no director needed (one would idle) |
| Late joiner | the authority calls `send_snapshot(func(msg): send_to(peer, msg))` once the peer has loaded the map |
| Round start and map change (authority) | `director.round_started()`: ends what is running, restarts the grace, re-measures the map |

| Game setting | Addon field |
|---|---|
| `sv_disasters` (0 by default) | `manager.config.director_enabled`, set to false until the toggle is on (the addon's own default is true); call `manager.stop()` when switching off |
| `sv_disasters_frequency` (1; 2 is twice as often) | `director.frequency`, live; multiplies the `disaster_director_frequency` cvar |

What the director does with no map setup: a random kind by weight, a random gap, heading and strength (`director_intensity_min`/`_max`, 0.7 to 1.25), centred near a random player on the ground under them, or anywhere on the map with nobody alive. The map's size comes from its static collision and meshes and caps the radius. A game that knows better sets `bounds_fn` or `origin_fn`. Nothing starts for `director_grace` seconds (30) after the director starts or `round_started()`.

## Registering your own disaster

Subclass `GSDisasterKind` (`id`, `defaults()`, `server_start/tick/end`, `make_view`, `shake_at`, `wind_at`) and call `manager.register_kind(kind)`; it returns `CODE_CONFLICT` for a taken id unless `replace` is true. A kind registered after a console is bound gets its cvars too. `stock_kinds = false` leaves the five stock kinds out. A game with its own weather (rain on a delivery route, say) registers a kind rather than forking.

## Native ticks

The addon needs [GameSpice Sim](https://github.com/gamespice-platform/sim): the manager's step, the pushes, the views' frames and the camera shake run there in one call a tick. Without it nothing moves. A kind, view or manager whose script overrides a step (`server_tick`, `wind_at`, `_falloff`, `shake_at`, `update_view`, `bodies`, `impulse_body`, `push_player`, `damage`) keeps it. `native_impulses()` counts the impulses given.

## Settings and cvars

Layered like the rest of the family: exported defaults, JSON file, environment (`DISASTERS_`), command line (`--disasters-`), then cvars on a bound console (`manager.bind_console(console)`), each named `disaster_<key>`: `director_enabled`, `director_frequency`, `director_grace`, `director_intensity_min`, `director_intensity_max`, `interval_min`, `interval_max`, `max_active`, `kinds`, `seed`, `affect_all_bodies`, `lightning_damage`, `tornado_damage`, `tornado_player_strength` (a player in the funnel is flung at this multiple of the flow), `tornado_player_lift` (extra upward share), `wind_push`, `wind_max_accel` (wind is a bounded push, never a pull toward the wind's speed; body meta `disaster_wind_scale` scales it per body), and per kind `<kind>_intensity`, `_duration`, `_radius`, `_weight`. Commands: `disaster <kind> [intensity] [duration] [radius]`, `disaster_stop [kind]`, `disaster_list`.

## Examples and tests

```bash
godot --headless --path . --import
timeout 300 godot --headless --path . res://examples/disasters_selftest.tscn
xvfb-run -a godot --path . res://examples/disasters_demo.tscn -- --kind tornado --shot out.png
```

The demo is interactive without `--shot` (keys 1 to 5 start a disaster, 0 stops).

## Status

- This addon is still a big work in progress and in development. A lot of it works, but it is not ready for general release or use yet.
- [GameSpice](https://gamespice.net) and the games together are now over 1.5 million lines of code as a whole. There is a lot to it, and that is a big part of why things take time.
- It is developed by one person right now, [gamemann](https://github.com/gamemann).
- Expect rough edges, crashes and breaking changes.
- Report problems on the [issue tracker](https://github.com/zees-games/natural-disasters/issues).

## Credits

| Asset | Author / source | License | Where |
| --- | --- | --- | --- |
| Models (example scene only) | Kenney, Nature Kit ([kenney.nl](https://kenney.nl)) | CC0 | `assets/kenney/nature/` |
| Sounds (Kenney has no thunder, so they are generated) | Synthesised by `tools/make_sounds.py` (numpy and ffmpeg, fixed seeds) | CC0 | `addons/natural_disasters/audio/` |
| Textures | Generated in code | none | in code |

Code is MIT (see `LICENSE`). The design was informed only by a public description of what such disasters do; no third-party code or assets were used.
