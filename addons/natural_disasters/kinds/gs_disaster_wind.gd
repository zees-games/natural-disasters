class_name GSDisasterWind
extends GSDisasterKind

## A steady gusting wind that shoves everything one way: `wind` (dust and leaves in the air)
## and `blizzard` (the same wind with driven snow and a white-out) are one class.
##
## Strength is `10 m/s` per unit of intensity, gusting between 30 % and 100 % of that on a
## fixed pair of slow sines seeded by the event, so every machine gusts together and
## [method wind_at] answers the same on all of them. It falls to nothing beyond `radius`.

## Body meta: multiplies the push, a stand-in for drag area (a van catches more than a ball).
const SCALE_META := &"disaster_wind_scale"

## True for the blizzard variant: snow and a white-out rather than dust.
var snow: bool = false


func _init(p_snow: bool = false) -> void:
	snow = p_snow
	id = &"blizzard" if snow else &"wind"
	display_name = "Blizzard" if snow else "Heavy wind"


func defaults() -> Dictionary:
	if snow:
		return {"intensity": 1.0, "duration": 100.0, "radius": 150.0, "weight": 2.0}
	return {"intensity": 1.0, "duration": 60.0, "radius": 150.0, "weight": 2.0}


## Gust factor 0.3..1 at time [param t].
# native-twin: GSSimDisasters.gust
static func gust(ev: GSDisasterEvent, t: float) -> float:
	var native := GSDisasterEvent.native
	return native.call(&"gust", ev, t) if native != null else 0.0  # perf-lint: allow dynamic_call a native class reached by name


## The wind now, before it fades at the rim.
# native-twin: GSSimDisasters.full_wind
static func full_wind(ev: GSDisasterEvent) -> Vector3:
	var native := GSDisasterEvent.native
	return native.call(&"full_wind", ev) if native != null else Vector3.ZERO  # perf-lint: allow dynamic_call a native class reached by name


# native-twin: GSSimDisasters.kind_wind
func wind_at(ev: GSDisasterEvent, at: Vector3) -> Vector3:
	var native := GSDisasterEvent.native
	return native.call(&"kind_wind", self, ev, at) if native != null else Vector3.ZERO  # perf-lint: allow dynamic_call a native class reached by name


## Acceleration the wind gives a body moving at [param v]: [param gain] per m/s of wind, capped
## at [param cap] m/s^2, fading to nothing once the body moves with the wind. Never a pull toward
## the wind's velocity, so a body's speed against the wind is not braked beyond that push.
# native-twin: GSSimDisasters.push_accel
static func push_accel(w: Vector3, v: Vector3, gain: float, cap: float) -> Vector3:
	var native := GSDisasterEvent.native
	return native.call(&"push_accel", w, v, gain, cap) if native != null else Vector3.ZERO  # perf-lint: allow dynamic_call a native class reached by name


func shake_at(_ev: GSDisasterEvent, _at: Vector3) -> float:
	return 0.0


func make_view(_ev: GSDisasterEvent, _ctx: GSDisasterManager) -> GSDisasterView:
	var v := GSDisasterWindView.new()
	v.snow = snow
	return v
