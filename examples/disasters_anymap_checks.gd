extends RefCounted
## The director on a map with no setup of its own. Run by disasters_selftest.gd.


static func run(t: Node) -> void:
	t._section("the director on any map")
	var w: Dictionary = t._world()
	var root: Node3D = w["root"]
	var m: GSDisasterManager = w["manager"]
	m.config.interval_min = 10.0
	m.config.interval_max = 10.0
	m.config.seed = 5
	m.config.kinds = "earthquake"
	var director := GSDisasterDirector.new()
	director.manager = m
	root.add_child(director)
	director.set_physics_process(false)
	m.set_physics_process(false)
	await t._frames(2)

	director.step(0.1)
	t._check(is_equal_approx(director.next_in(), 40.0), "the grace is added to the first wait (%.1f s)" % director.next_in())
	director.frequency = 2.0
	t._check(is_equal_approx(director.next_in(), 35.0), "twice the frequency halves the gap, not the grace (%.1f s)" % director.next_in())
	m.config.director_frequency = 0.0
	for i in 200:
		director.step(0.5)
	t._check(m.active_count() == 0 and director.next_in() == INF, "frequency 0 never strikes")
	m.config.director_frequency = 1.0
	director.frequency = 1.0
	director.round_started()
	var early := 0
	for i in 79:
		director.step(0.5)
		early += m.active_count()
	t._check(early == 0, "nothing starts within the grace and the gap after a round start")
	for i in 3:
		director.step(0.5)
	t._check(m.active_count() == 1, "and then one does")
	director.round_started()
	t._check(m.active_count() == 0, "a new round ends what was running")

	var area := m.play_bounds()
	t._check(is_equal_approx(area.size.x, 1600.0) and is_equal_approx(area.end.y, 0.0), "the bounds are the map's own collision (%s)" % area)
	var intensities := {}
	var inside := true
	for i in 20:
		var o := director.draw_overrides(&"earthquake")
		intensities[snappedf(float(o["intensity"]), 0.001)] = true
		var at: Vector3 = o["origin"]
		inside = inside and area.grow(0.1).has_point(at) and float(o["intensity"]) >= 0.7 and float(o["intensity"]) <= 1.25
	t._check(inside and intensities.size() > 10, "random place on the map and random strength within range")

	var ledge := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30.0, 1.0, 30.0)
	shape.shape = box
	ledge.add_child(shape)
	ledge.position = Vector3(300.0, 49.5, 300.0)
	root.add_child(ledge)
	t._player(root, Vector3(300.0, 51.0, 300.0))
	await t._frames(2)
	var near := director.draw_overrides(&"earthquake")
	var spot: Vector3 = near["origin"]
	t._check(Vector2(spot.x - 300.0, spot.z - 300.0).length() <= GSDisasterDirector.MAX_SCATTER + 0.1, "near a player when there is one")
	t._check(is_equal_approx(m.pick_origin().y, 50.0), "on the ground under them, not at height 0 (%.2f)" % m.pick_origin().y)
	m.bounds_fn = func() -> AABB: return AABB(Vector3(280.0, 0.0, 280.0), Vector3(40.0, 60.0, 40.0))
	t._check(float(director.draw_overrides(&"earthquake")["radius"]) < 30.0, "a small map shrinks the radius")
	root.queue_free()
	t._done()
