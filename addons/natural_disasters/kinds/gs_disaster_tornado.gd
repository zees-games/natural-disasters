class_name GSDisasterTornado
extends GSDisasterKind

## A funnel that travels, drags rigid bodies in and round and up, shoves players the same
## way, and hurts whatever is at its core.
##
## [b]The path is a function of the record and the time[/b] ([method centre]), so the funnel
## is in the same place on every machine without a position ever being sent: it crosses the
## area on its heading, swaying, and is centred on the origin halfway through. Bodies inside
## `radius` feel an inward pull, a swirl and, near the middle, lift; strength falls off to zero
## at the edge, so there is no wall to be thrown against and a player can always walk out.

const DAMAGE_INTERVAL := 0.5
## Bodies faster than this are left alone; a funnel that keeps accelerating a thing it has
## already thrown only makes it vanish.
const SPEED_CAP := 38.0


func _init() -> void:
	id = &"tornado"
	display_name = "Tornado"


func defaults() -> Dictionary:
	return {"intensity": 1.0, "duration": 75.0, "radius": 60.0, "weight": 2.0}


## Where the funnel's axis is at time [param t], on the ground plane of the event's origin.
# native-twin: GSSimDisasters.centre
static func centre(ev: GSDisasterEvent, t: float) -> Vector3:
	var native := GSDisasterEvent.native
	return native.call(&"centre", ev, t) if native != null else ev.origin  # perf-lint: allow dynamic_call a native class reached by name


## The funnel's core radius in metres: where it hurts rather than only moves.
static func core_radius(ev: GSDisasterEvent) -> float:
	return 3.0 + 2.0 * ev.intensity


## Velocity the funnel gives air at [param at]: inward, swirling, rising near the axis.
# native-twin: GSSimDisasters.flow_at
static func flow_at(ev: GSDisasterEvent, at: Vector3) -> Vector3:
	var native := GSDisasterEvent.native
	return native.call(&"flow_at", ev, at) if native != null else Vector3.ZERO  # perf-lint: allow dynamic_call a native class reached by name


func server_start(ev: GSDisasterEvent, ctx: GSDisasterManager) -> void:
	ctx.state(ev)["hurt_clock"] = 0.0


# native-twin: GSSimDisasters.kind_shake
func shake_at(ev: GSDisasterEvent, at: Vector3) -> float:
	var native := GSDisasterEvent.native
	return native.call(&"kind_shake", self, ev, at) if native != null else 0.0  # perf-lint: allow dynamic_call a native class reached by name


# native-twin: GSSimDisasters.kind_wind
func wind_at(ev: GSDisasterEvent, at: Vector3) -> Vector3:
	var native := GSDisasterEvent.native
	return native.call(&"kind_wind", self, ev, at) if native != null else Vector3.ZERO  # perf-lint: allow dynamic_call a native class reached by name


func make_view(_ev: GSDisasterEvent, _ctx: GSDisasterManager) -> GSDisasterView:
	return GSDisasterTornadoView.new()
