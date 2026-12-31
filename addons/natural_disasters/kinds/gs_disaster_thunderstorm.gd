class_name GSDisasterThunderstorm
extends GSDisasterKind

## Rain, and lightning that comes down somewhere and hurts what is there.
##
## The authority draws the strikes (where one lands depends on what is under it, so no client
## can derive it) and sends each as one small message; every machine then draws the same bolt
## and hears the thunder late by the distance, as the weather does. About half the bolts are
## aimed at a player or a body inside the area, so a storm is a threat to somebody standing in
## it and not only to the ground.

## Strikes per second at intensity 1 and full strength.
const STRIKE_RATE := 0.22
const SOUND_SPEED := 343.0
const MAX_THUNDER_DELAY := 4.0
const SOUNDS := ["thunder_1", "thunder_2", "thunder_3"]


func _init() -> void:
	id = &"thunderstorm"
	display_name = "Thunderstorm"


func defaults() -> Dictionary:
	return {"intensity": 1.0, "duration": 90.0, "radius": 120.0, "weight": 3.0}


func server_start(ev: GSDisasterEvent, ctx: GSDisasterManager) -> void:
	var st := ctx.state(ev)
	st["charge"] = 0.35
	st["rng"] = ev.rng(11)


## Brings one bolt down now and returns where. Public so a game can call lightning on cue:
## [param aim] is a Vector3 to strike at (the bolt finds the ground under it), or null to
## draw a point as the storm would.
# native-twin: GSSimDisasters.strike
func strike(ev: GSDisasterEvent, ctx: GSDisasterManager, aim_at: Variant = null) -> Vector3:
	return ctx.strike(self, ev, aim_at)


func on_message(ev: GSDisasterEvent, msg: Dictionary, ctx: GSDisasterManager) -> void:
	if String(msg.get("t", "")) != "strike":
		return
	var p: Variant = msg.get("p", null)
	if not (p is Array) or (p as Array).size() != 3:
		return
	for v in p:
		if not (v is float or v is int) or not is_finite(float(v)):
			return
	var at := Vector3(float(p[0]), float(p[1]), float(p[2]))
	ctx.add_shake_pulse(at, 0.5 * clampf(ev.intensity, 0.3, 1.5))
	var view := ctx.view_of(ev)
	if view is GSDisasterStormView:
		(view as GSDisasterStormView).show_strike(at, int(msg.get("n", 0)))
	ctx.lightning_struck.emit(at, ctx.state(ev).get("target", null))


func make_view(_ev: GSDisasterEvent, _ctx: GSDisasterManager) -> GSDisasterView:
	return GSDisasterStormView.new()
