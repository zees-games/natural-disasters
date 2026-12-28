class_name GSDisasterEarthquake
extends GSDisasterKind

## The ground moves: loose bodies are kicked about, players stumble, cameras shake, and the
## dust comes up. Strongest at the epicentre, nothing past `radius`.
##
## Bodies are kicked in short pulses rather than every frame: a quake is a series of jolts,
## and a constant tiny force just makes a body hum in place. Pulse times and directions come
## from the authority's own random stream; only their effect (physics) and the shake, a pure
## function of the record, are felt elsewhere.

const PULSE_INTERVAL := 0.14


func _init() -> void:
	id = &"earthquake"
	display_name = "Earthquake"


func defaults() -> Dictionary:
	return {"intensity": 1.0, "duration": 18.0, "radius": 90.0, "weight": 1.5}


func server_start(ev: GSDisasterEvent, ctx: GSDisasterManager) -> void:
	var st := ctx.state(ev)
	st["clock"] = 0.0
	st["rng"] = ev.rng(5)


## 0..1 by distance from the epicentre, squared so the edge is gentle.
# native-twin: GSSimDisasters.falloff
func _falloff(ev: GSDisasterEvent, at: Vector3) -> float:
	var native := GSDisasterEvent.native
	return native.call(&"falloff", ev, at) if native != null else 0.0  # perf-lint: allow dynamic_call a native class reached by name


# native-twin: GSSimDisasters.kind_shake
func shake_at(ev: GSDisasterEvent, at: Vector3) -> float:
	var native := GSDisasterEvent.native
	return native.call(&"kind_shake", self, ev, at) if native != null else 0.0  # perf-lint: allow dynamic_call a native class reached by name


func make_view(_ev: GSDisasterEvent, _ctx: GSDisasterManager) -> GSDisasterView:
	return GSDisasterQuakeView.new()
