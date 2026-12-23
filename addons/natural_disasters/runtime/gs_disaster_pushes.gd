class_name GSDisasterPushes
extends RefCounted

## What the running disasters do to bodies and people, through GameSpice Sim's GSSimDisasters when that is loaded: all
## events over all bodies in one call. Each kind's `server_tick` is the reference, and what runs without it or when a
## game's script overrides part of it.

const NATIVE_CLASS := &"GSSimDisasters"
## A manager whose script overrides one of these keeps the pushes, the list or the search of its bodies in script.
const PUSH_HOOKS: PackedStringArray = ["impulse_body"]
const LIST_HOOKS: PackedStringArray = ["bodies"]
const SCAN_HOOKS: PackedStringArray = ["_collect_bodies"]
const WIND_HOOKS: PackedStringArray = ["server_tick", "wind_at", "full_wind", "gust", "push_accel"]
const TORNADO_HOOKS: PackedStringArray = ["server_tick", "centre", "core_radius", "flow_at"]
const QUAKE_HOOKS: PackedStringArray = ["server_tick", "_falloff"]

enum Runs { IN_SCRIPT, WIND, TORNADO, QUAKE }

## The slot of a quake between two jolts: nothing to do, and done.
const IDLE := -1

## Off: every kind ticks in script.
static var native := true

var _kernel: RefCounted = null
var _asked: bool = false
var _pushes_itself: bool = false
var _lists_itself: bool = false
var _scans_itself: bool = false
var _runs: Dictionary[GSDisasterKind, int] = {}
## Event id to its slot in the kernel, for the events of this step whose bodies are pushed and whose people are not yet.
var _slots: Dictionary[int, int] = {}


## Impulses given natively since the kernel was made; 0 without one.
func impulses() -> int:
	return int(_kernel.call(&"impulses")) if _kernel != null else 0  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## The authority's tick of [code]running[at][/code]. False when it is the kind's own `server_tick` that must run.
func tick(ctx: GSDisasterManager, running: Array[GSDisasterEvent], at: int, delta: float) -> bool:
	if at == 0:
		_slots.clear()
	if not _ready_for(ctx):
		return false
	var ev := running[at]
	if not _slots.has(ev.id) and not _push_bodies(ctx, running, at, delta):
		return false
	var slot := _slots[ev.id]
	_slots.erase(ev.id)
	if slot != IDLE:
		_push_players(ctx, ev, slot, delta)
	return true


## Lightning at [param strike] throws the bodies within [param reach]. False when the caller must.
func blast(ctx: GSDisasterManager, strike: Vector3, reach: float, intensity: float) -> bool:
	if not _ready_for(ctx):
		return false
	var in_tree := _checks_tree(ctx)
	_kernel.call(&"blast", _bodies_of(ctx), in_tree, strike, reach, intensity)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	return true


## Whether [method loose_bodies] may search the world for [param ctx].
func scans(ctx: GSDisasterManager) -> bool:
	_ask(ctx)
	return not _scans_itself and _load()


## [param grouped] and every other body under [param host], without the frozen and the immune.
func loose_bodies(host: Node, grouped: Array[RigidBody3D]) -> Array[RigidBody3D]:
	return _kernel.call(&"loose_bodies", host, grouped)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


func _load() -> bool:
	if not native:
		_kernel = null
	elif _kernel == null and ClassDB.class_exists(NATIVE_CLASS):
		_kernel = ClassDB.instantiate(NATIVE_CLASS)
	return _kernel != null


func _ready_for(ctx: GSDisasterManager) -> bool:
	_ask(ctx)
	return not _pushes_itself and _load()


func _ask(ctx: GSDisasterManager) -> void:
	if _asked:
		return
	_asked = true
	_pushes_itself = GSNativeHooks.overridden(ctx, GSDisasterManager, PUSH_HOOKS, "disaster pushes")
	_lists_itself = GSNativeHooks.overridden(ctx, GSDisasterManager, LIST_HOOKS, "disaster body list")
	_scans_itself = GSNativeHooks.overridden(ctx, GSDisasterManager, SCAN_HOOKS, "disaster body search")


func _runs_as(kind: GSDisasterKind) -> int:
	if not _runs.has(kind):
		_runs[kind] = _sort_of(kind)
	return _runs[kind]


static func _sort_of(kind: GSDisasterKind) -> int:
	if kind is GSDisasterWind:
		return Runs.IN_SCRIPT if GSNativeHooks.overridden(kind, GSDisasterWind, WIND_HOOKS, "wind") else Runs.WIND
	if kind is GSDisasterTornado:
		return Runs.IN_SCRIPT if GSNativeHooks.overridden(kind, GSDisasterTornado, TORNADO_HOOKS, "tornado") \
			else Runs.TORNADO
	if kind is GSDisasterEarthquake:
		return Runs.IN_SCRIPT if GSNativeHooks.overridden(kind, GSDisasterEarthquake, QUAKE_HOOKS, "earthquake") \
			else Runs.QUAKE
	return Runs.IN_SCRIPT


## Pushes the bodies for [code]running[at][/code] and the events after it, up to the first that ticks in script, so a
## body gets its impulses in the script's order. False when that one is the first.
func _push_bodies(ctx: GSDisasterManager, running: Array[GSDisasterEvent], at: int, delta: float) -> bool:
	_kernel.call(&"clear")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var blowing := false
	for i in range(at, running.size()):
		var ev := running[i]
		var kind := ctx.get_kind(ev.kind)
		var sort := _runs_as(kind) if kind != null else int(Runs.IN_SCRIPT)
		if sort == Runs.IN_SCRIPT:
			break
		# A later event has not been aged by this step yet; what it does now is read at its age then.
		var age := ev.elapsed
		if i > at:
			ev.elapsed += delta
		if not ev.is_over():
			var slot := _add(ctx, ev, sort, delta)
			_slots[ev.id] = slot
			blowing = blowing or slot != IDLE
		ev.elapsed = age
	if blowing:
		var in_tree := _checks_tree(ctx)
		_kernel.call(&"push_bodies", _bodies_of(ctx), in_tree, delta)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	return _slots.has(running[at].id)


func _add(ctx: GSDisasterManager, ev: GSDisasterEvent, sort: int, delta: float) -> int:
	match sort:
		Runs.WIND:
			return _kernel.call(&"add_wind", ev.origin, ev.radius, GSDisasterWind.full_wind(ev),  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
				float(ctx.value("wind_push", 0.35)), float(ctx.value("wind_max_accel", 3.0)))
		Runs.TORNADO:
			var tuning := PackedFloat64Array([ev.intensity, ev.envelope(), GSDisasterTornado.SPEED_CAP,
				float(ctx.value("tornado_player_strength", 1.0)), float(ctx.value("tornado_player_lift", 1.8))])
			return _kernel.call(&"add_tornado", GSDisasterTornado.centre(ev, ev.elapsed), ev.radius, tuning)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var st := ctx.state(ev)
	st["clock"] = float(st["clock"]) + delta
	if float(st["clock"]) < GSDisasterEarthquake.PULSE_INTERVAL:
		return IDLE
	st["clock"] = 0.0
	return _kernel.call(&"add_quake", ev.origin, ev.radius, ev.intensity, ev.envelope(), st["rng"])  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## People are pushed and hurt by the manager's own methods, so a game's hooks and overrides see every one.
func _push_players(ctx: GSDisasterManager, ev: GSDisasterEvent, slot: int, delta: float) -> void:
	var hurts := ctx.get_kind(ev.kind) is GSDisasterTornado and _hurts_now(ctx.state(ev), delta)
	var people := ctx.players()
	if people.is_empty():
		return
	var reached: PackedInt32Array = _kernel.call(&"reach_players", slot, people, delta)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	if reached.is_empty():
		return
	var shoves: PackedVector3Array = _kernel.call(&"shoves")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var c := GSDisasterTornado.centre(ev, ev.elapsed) if hurts else Vector3.ZERO
	var core := GSDisasterTornado.core_radius(ev)
	var dps := float(ctx.value("tornado_damage", 12.0)) * ev.intensity if hurts else 0.0
	for i in reached.size():
		var p := people[reached[i]]
		if not is_instance_valid(p):
			continue
		ctx.push_player(p, shoves[i], ev)
		if hurts and Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() < core:
			ctx.damage(p, dps * GSDisasterTornado.DAMAGE_INTERVAL * ev.envelope(), p.global_position, ev)


static func _hurts_now(st: Dictionary, delta: float) -> bool:
	st["hurt_clock"] = float(st["hurt_clock"]) + delta
	if float(st["hurt_clock"]) < GSDisasterTornado.DAMAGE_INTERVAL:
		return false
	st["hurt_clock"] = 0.0
	return true


## The manager's own list may hold a body that has left the tree; a game's is taken as it is.
func _checks_tree(ctx: GSDisasterManager) -> bool:
	return not _lists_itself and not ctx.bodies_fn.is_valid()


## What [method GSDisasterManager.bodies] answers, before its filter: the kernel passes over what is gone.
func _bodies_of(ctx: GSDisasterManager) -> Array:
	if _lists_itself:
		return ctx.bodies()
	if not ctx.bodies_fn.is_valid():
		return ctx.known_bodies()
	var given: Variant = ctx.bodies_fn.call()
	return given if given is Array else ctx.bodies()
