extends RefCounted

## The disasters selftest's section on the native pushes: the same storms in script and in Rust must leave every body and
## person the same.

var _suite: Node = null


## Only a build server may run without the library, and never when GS_SIM_REQUIRE_NATIVE=1 or --require-native asks.
func _waived(native_class: StringName) -> bool:
	if OS.get_environment("GS_SIM_REQUIRE_NATIVE") == "1" or "--require-native" in OS.get_cmdline_user_args():
		return false
	return OS.has_environment("CI") and not ClassDB.class_exists(native_class)


## Every stock kind over the same bodies and people; what each ends up with.
func _storm_of_all(in_rust: bool, kind: GSDisasterKind = null) -> Dictionary:
	GSDisasterPushes.native = in_rust
	# Every storm starts at the same point of a frame, or the frames after it hold a different number of physics steps.
	await _suite._frames(2)
	var w: Dictionary = _suite._world()
	var m: GSDisasterManager = w["manager"]
	m.set_physics_process(false)
	if kind != null:
		m.unregister_kind(kind.id)
		m.register_kind(kind)
	var balls: Array[RigidBody3D] = []
	var people: Array[Node3D] = []
	for i in 24:
		var at := Vector3(i % 6 * 9.0 - 20.0, 30.0 + i, i / 6 * 11.0 - 15.0)
		var ball: RigidBody3D = _suite._ball(w["root"], at, 1.0 + 0.7 * i)
		ball.linear_velocity = Vector3(i * 2.0, -i, 3.0)
		if i % 5 == 0:
			ball.set_meta(GSDisasterWind.SCALE_META, 2.5)
		balls.append(ball)
		people.append(_suite._player(w["root"], Vector3(at.x, 1.0, at.z)))
	balls[7].set_meta(GSDisasterManager.IMMUNE_META, true)
	for id: StringName in [&"wind", &"earthquake", &"tornado", &"thunderstorm", &"blizzard"]:
		m.start(id, {"origin": Vector3(1.0, 0.0, 2.0), "heading": 0.7, "seed": 91, "duration": 20.0, "radius": 45.0})
	var storm := m.active()[3]
	for i in 60:
		m.step(0.05)
	(m.get_kind(storm.kind) as GSDisasterThunderstorm).strike(storm, m, balls[9].position)
	await _suite._frames(2)
	var out := {"native": m.native_impulses(), "balls": [], "people": []}
	for ball in balls:
		out["balls"].append(ball.linear_velocity)
	for p in people:
		out["people"].append([p.pushed, p.pushes, p.hp])
	w["root"].queue_free()
	await _suite._frames(1)
	GSDisasterPushes.native = true
	return out


## A game's kind that answers its own wind.
class StillWind extends GSDisasterWind:
	func wind_at(_ev: GSDisasterEvent, _at: Vector3) -> Vector3:
		return Vector3.ZERO


func run(suite: Node) -> void:
	_suite = suite
	var script := await _storm_of_all(false)
	var rust := await _storm_of_all(true)
	var loaded := ClassDB.class_exists(GSDisasterPushes.NATIVE_CLASS)
	_suite._check(loaded or _waived(GSDisasterPushes.NATIVE_CLASS), "GameSpice Sim is loaded, or both storms were the script's")
	_suite._check((int(rust["native"]) > 0) == loaded and int(script["native"]) == 0,
		"the bodies are pushed natively exactly when that is loaded and on (%d)" % rust["native"])
	for key: String in ["balls", "people"]:
		for i in (script[key] as Array).size():
			if script[key][i] != rust[key][i]:
				print("  %s %d: script %s, native %s" % [key, i, script[key][i], rust[key][i]])
	_suite._check(rust["balls"] == script["balls"], "every body ends with the velocity the script gives it")
	_suite._check(rust["people"] == script["people"], "every person gets the script's pushes and damage")
	var own := await _storm_of_all(true, StillWind.new())
	var own_script := await _storm_of_all(false, StillWind.new())
	_suite._check(own["balls"] == own_script["balls"] and own["balls"] != rust["balls"],
		"a kind whose script overrides its wind keeps it")
