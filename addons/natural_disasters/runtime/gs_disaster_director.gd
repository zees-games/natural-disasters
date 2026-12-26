class_name GSDisasterDirector
extends Node

## Decides when the next disaster happens and which one. A timer and a weighted draw, nothing
## more: every number is a cvar (`disaster_interval_min`, `_interval_max`, `_max_active`,
## `_kinds`, `_seed`, `_director_enabled`, `_director_frequency`, `_director_grace`,
## `_director_intensity_min`/`_max`, and `disaster_<kind>_weight`), read afresh each time
## it is used, so an operator retunes a running server.
##
## Runs only where its manager is the authority; on a client it idles, because the manager
## there is fed by the wire and starting anything would be refused anyway.

const CHANNEL := "disasters.director"
## The radius is never shrunk below this to fit a small map, metres.
const MIN_RADIUS := 20.0
## The furthest from a player the director moves a disaster's centre, metres.
const MAX_SCATTER := 25.0

## Where the manager is, resolved against this node's parent. Defaults to the first
## [GSDisasterManager] under it. A game that builds both in code can assign [member manager]
## directly instead.
@export var manager_ref: GSNodeRef

## How often it strikes: 2 is twice as often, 0 never. Multiplies the
## `disaster_director_frequency` cvar; a change rescales the wait already running.
@export_range(0.0, 10.0, 0.05, "or_greater") var frequency: float = 1.0

## Fired when a disaster is chosen, before it starts.
signal chosen(kind_id: StringName, wait: float)

var manager: GSDisasterManager = null
var last_choice: StringName = &""

## The wait, in seconds at frequency 1.
var _countdown: float = -1.0
## Round-start grace left; -1 until the first authoritative step reads it.
var _grace: float = -1.0
var _rng := RandomNumberGenerator.new()
var _seeded: bool = false


func _ready() -> void:
	if manager == null:
		if manager_ref == null:
			manager_ref = GSNodeRef.new()
			manager_ref.mode = GSNodeRef.Mode.DESCENDANT_OF_TYPE
			manager_ref.type_name = &"GSDisasterManager"
		var res := manager_ref.resolve(get_parent() if get_parent() != null else self)
		if res.ok:
			manager = res.value
		else:
			GSLog.warn(CHANNEL, "no disaster manager found", {"why": res.error.message})
	_rng.randomize()


func _physics_process(delta: float) -> void:
	step(delta)


## Seconds until the next draw, grace included, or -1 before the first is armed (INF while
## the frequency is 0).
func next_in() -> float:
	if _countdown < 0.0:
		return -1.0
	var f := effective_frequency()
	return maxf(_grace, 0.0) + _countdown / f if f > 0.0 else INF


## Makes the next draw happen after [param seconds] (never inside the grace).
func schedule_in(seconds: float) -> void:
	var f := effective_frequency()
	_countdown = maxf(seconds, 0.0) * (f if f > 0.0 else 1.0)


## [member frequency] times the `director_frequency` setting, never negative.
# hot-script: two multiplications, no bodies or particles.
func effective_frequency() -> float:
	if manager == null:
		return maxf(frequency, 0.0)
	return maxf(frequency, 0.0) * maxf(float(manager.value("director_frequency", 1.0)), 0.0)


## Call on the authority when a round starts or a map changes: ends what is running (unless
## [param stop_running] is false), starts the grace again and re-reads the map's bounds.
func round_started(stop_running: bool = true) -> void:
	_grace = -1.0
	_countdown = -1.0
	if manager == null:
		return
	manager.forget_bounds()
	if stop_running and manager.authority:
		manager.stop()


# hot-script: constant work per tick, no loop over bodies or particles.
func step(delta: float) -> void:
	if manager == null or not manager.authority:
		return
	if not bool(manager.value("director_enabled", true)):
		return
	_seed_once()
	if _grace < 0.0:
		_grace = maxf(float(manager.value("director_grace", 30.0)), 0.0)
	if _countdown < 0.0:
		_countdown = _draw_gap()
		return
	if _grace > 0.0:
		_grace = maxf(_grace - delta, 0.0)
		return
	var f := effective_frequency()
	_countdown -= delta * f
	if f <= 0.0 or _countdown > 0.0:
		return
	if manager.active_count() >= int(manager.value("max_active", 1)):
		_countdown = 5.0 * f
		return
	var id := choose()
	if id == &"":
		_countdown = _draw_gap()
		return
	var wait := _draw_gap()
	chosen.emit(id, wait)
	var res := manager.start(id, draw_overrides(id))
	if not res.ok:
		GSLog.warn(CHANNEL, "could not start the chosen disaster", {"kind": id, "why": res.error.message})
	last_choice = id
	_countdown = wait


## A kind drawn by weight from those allowed and not already running, or empty when none is.
func choose() -> StringName:
	var allowed := PackedStringArray()
	for part in String(manager.value("kinds", "")).split(",", false):
		allowed.append(part.strip_edges().to_lower())
	var pool: Array[StringName] = []
	var weights: Array[float] = []
	var total := 0.0
	for id_text in manager.kind_ids():
		var id := StringName(id_text)
		if not allowed.is_empty() and not allowed.has(id_text):
			continue
		if manager.is_active(id):
			continue
		var w := float(manager.settings_for(id).get("weight", 1.0))
		if w <= 0.0:
			continue
		pool.append(id)
		weights.append(w)
		total += w
	if pool.is_empty():
		return &""
	var roll := _rng.randf() * total
	for i in pool.size():
		roll -= weights[i]
		if roll <= 0.0:
			return pool[i]
	return pool[pool.size() - 1]


## The random part of one disaster: where (near a player, else on the map), which way, how
## strong, and a radius no larger than the play area. No map has to set anything up.
# hot-script: runs once when a disaster starts, not per tick.
func draw_overrides(id: StringName) -> Dictionary:
	var s := manager.settings_for(id)
	var lo := maxf(float(manager.value("director_intensity_min", 0.7)), 0.0)
	var hi := maxf(float(manager.value("director_intensity_max", 1.25)), lo)
	var area := manager.play_bounds()
	var radius := float(s.get("radius", 80.0))
	var span := Vector2(area.size.x, area.size.z).length() * 0.5
	if span > 0.0:
		radius = minf(radius, maxf(span, MIN_RADIUS))
	var origin := manager.pick_origin(_rng)
	if not manager.origin_fn.is_valid() and not manager.players().is_empty():
		var reach := minf(radius * 0.35, MAX_SCATTER) * sqrt(_rng.randf())
		var angle := _rng.randf() * TAU
		var at := origin + Vector3(cos(angle), 0.0, sin(angle)) * reach
		if area.size.x > 0.0 and area.size.z > 0.0:
			at.x = clampf(at.x, area.position.x, area.end.x)
			at.z = clampf(at.z, area.position.z, area.end.z)
		at.y = manager.ground_under(at + Vector3.UP * 3.0, origin.y)
		origin = at
	return {
		"origin": origin,
		"radius": radius,
		"intensity": float(s.get("intensity", 1.0)) * _rng.randf_range(lo, hi),
		"heading": _rng.randf() * TAU,
		"seed": _rng.randi(),
	}


func _draw_gap() -> float:
	var lo := float(manager.value("interval_min", 120.0))
	var hi := maxf(float(manager.value("interval_max", 300.0)), lo)
	return _rng.randf_range(lo, hi)


func _seed_once() -> void:
	if _seeded:
		return
	_seeded = true
	var s := int(manager.value("seed", 0))
	if s != 0:
		_rng.seed = s


func describe() -> String:
	return "GSDisasterDirector next in %.0f s, last %s" % [_countdown, last_choice]
