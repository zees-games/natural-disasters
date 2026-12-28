extends RefCounted

## natural-disasters' API level. The rule for bumping it is on [GSAddonApi].
##
## LEVEL rises by one for anything a game could call that did not exist before. OLDEST is
## raised to LEVEL when something a game could have called is removed or changes meaning,
## because every pack built before that no longer compiles against this addon.

# 1: everything: GSDisasterManager (register_kind, start, stop, receive, send_fn, snapshot),
#    GSDisasterDirector, GSDisasterKind and the four stock kinds, GSDisasterShake,
#    GSDisasterCvars and GSDisasterCommands.
# 2: GSDisasterPushes; GSDisasterManager.known_bodies, blast_bodies and native_impulses;
#    GSDisasterWind.full_wind.
# 3: GSDisasterDirector.frequency, round_started, effective_frequency and draw_overrides;
#    GSDisasterManager.bounds_fn, play_bounds, forget_bounds and ground_under; settings
#    director_frequency, director_grace and director_intensity_min/max.
# 4: GSDisasterPushes and GSDisasterManager.known_bodies are gone and blast_bodies returns nothing;
#    GameSpice Sim (GSSimDisasters) moves bodies and players.
const LEVEL := 4
const OLDEST := 4
