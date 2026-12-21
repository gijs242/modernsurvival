class_name ShopInteriors
extends RefCounted
## Gives every shop unit on De Liekeblom its own interior, so each room looks, sounds and plays differently:
##   bookshop     tall bookcases in a staggered maze, wood floor, warm lamps, a ticking clock -> close quarters
##   jeweller     dark panelled showroom, red carpet, spot-lit glass counters, a vault -> waist-high cover only
##   fashion      clothing rails and mannequins, fitting rooms, shop music -> soft cover (hides you, bullets pass)
##   phones       dark store, glowing screen wall, display islands -> a small room around central islands
##   photo        white studio with softboxes, red-lit darkroom in a corner -> bright room, dark corner
##   hardware     orange pallet racking, stacked pallets, buzzing tubes -> tall hard cover
##   looted       wrecked shop, barricade inside the door, failing light -> a one-way-in last stand
##   supermarket  chillers along the back wall, trolleys, stock (aisles come from liekeblom.gd) -> long lanes
## Each unit's floor is found by flood-filling a grid from its door, bounded by the real walls, so furniture
## adapts to the real (often odd-shaped) floor plan. Runs inside Dressing; boxes go into GameMap's merged
## meshes (a room costs a handful of draw calls). Colliders go into the nav bake, so enemies path round them.

const G := 0.5                 # floor grid (m)
const MAX_CELLS := 1800
const FLOOR_Y := 0.045         # just above the mall floor (y = 0.03)
const CEIL_Y := 3.12           # just below the suspended ceilings (3.2)

var dr: Dressing
var m: GameMap
var d: Dictionary
var rng := RandomNumberGenerator.new()
var segs: Array = []           # [Vector2 a, Vector2 b, bool solid]  solid = partition / outer wall (not a shop front)
var near: Array = []           # segs near the current unit
var cells := {}                # Vector2i -> true: free floor of the current unit
var cell_list: Array = []
var wall_d := {}               # Vector2i -> cells to the nearest wall
var occ := {}                  # Vector2i -> true: taken (furniture + walkway margin)
var door := Vector3.ZERO
var inward := Vector3.FORWARD
var side := Vector3.RIGHT
var centroid := Vector3.ZERO
var bodies := {}               # surface -> StaticBody3D
var mats := {}
var placed := 0


static func theme_of(s: Dictionary) -> String:
	match String(s.kind):
		"books": return "books"
		"jewelry": return "jewelry"
		"clothes": return "fashion"
		"mobile_phone": return "phones"
		"photo": return "photo"
		"supermarket": return "supermarket"
		"retail": return "hardware" if float(s.area_game) >= 90.0 else "looted"
	return ""


func run(dressing: Dressing) -> void:
	dr = dressing
	m = dr.m
	d = dr.d
	rng.seed = 9137
	for w in d.mall.walls:
		segs.append([Vector2(w.a[0], w.a[1]), Vector2(w.b[0], w.b[1]), String(w.kind) == "partition"])
	for w in d.mall.shell:
		segs.append([Vector2(w.a[0], w.a[1]), Vector2(w.b[0], w.b[1]), true])
	for s in d.mall.shops:
		var th := theme_of(s)
		if th == "" or s.door == null:
			continue
		door = Vector3(s.door[0], 0, s.door[1])
		inward = Vector3(s.inward[0], 0, s.inward[1]).normalized()
		side = Vector3(-inward.z, 0, inward.x)
		occ.clear()
		cells.clear()
		wall_d.clear()
		placed = 0
		if th != "supermarket":
			_flood()
			var small := cells.size() * G * G < 120.0
			_keep_clear(1.2 if small else 1.5, 2.2 if small else 2.6, 0.5 if small else 1.0)   # keep the doorway open
		call("_" + th, s)
		if Net.args.has("roomdump") and th == str(Net.args.roomdump):
			_dump()
		if Net.args.has("buildlog"):
			print("[rooms] %-12s floor %5.0f m2  pieces placed %d" % [th, cells.size() * G * G, placed])
		var rooms: Array = m.get_meta("rooms", [])
		rooms.append([th, door, inward])
		m.set_meta("rooms", rooms)


# ================================================================= floor finding
func _flood() -> void:
	var start := door + inward * 1.5
	near.clear()
	for sg in segs:
		if _seg_dist(Vector2(start.x, start.z), sg) < 40.0:
			near.append(sg)
	var k0 := _key(start)
	cells[k0] = true
	var q: Array = [k0]
	while not q.is_empty() and cells.size() < MAX_CELLS:
		var c: Vector2i = q.pop_back()
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if cells.has(n):
				continue
			var p := Vector2(n.x * G, n.y * G)
			var blocked := false
			for sg in near:
				if _seg_dist(p, sg) < 0.32:
					blocked = true
					break
			if blocked:
				continue
			cells[n] = true
			q.append(n)
	cell_list = cells.keys()
	centroid = Vector3.ZERO
	for k in cell_list:
		centroid += _cpos(k)
	centroid /= maxf(1.0, cell_list.size())
	# distance (in cells) from each cell to the room's edge
	var front: Array = []
	for k in cell_list:
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not cells.has(k + o):
				wall_d[k] = 0
				front.append(k)
				break
	while not front.is_empty():
		var nxt: Array = []
		for k in front:
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = k + o
				if cells.has(n) and not wall_d.has(n):
					wall_d[n] = int(wall_d[k]) + 1
					nxt.append(n)
		front = nxt


func _dump() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for k in cell_list:
		var l := _local(_cpos(k))
		lo = lo.min(l)
		hi = hi.max(l)
	var v := hi.y + 0.5
	while v > -1.0:
		var line := "%5.1f " % v
		var u := lo.x - 0.5
		while u < hi.x + 0.5:
			var k := _key(W(u, v))
			line += "#" if occ.has(k) else ("." if cells.has(k) else " ")
			u += 0.5
		print(line)
		v -= 0.5


func _seg_dist(p: Vector2, sg: Array) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1]))


func _key(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / G), roundi(p.z / G))


func _cpos(k: Vector2i) -> Vector3:
	return Vector3(k.x * G, 0, k.y * G)


## World point from shop coordinates: u along the shop front (metres), v inwards from the door.
func W(u: float, v: float) -> Vector3:
	return door + side * u + inward * v


func _local(p: Vector3) -> Vector2:
	var r := p - door
	return Vector2(r.dot(side), r.dot(inward))


## Yaw that turns an object's -Z (its front) to face along `dir`.
func _yaw_to(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


## Nearest wall to p: [closest point (Vector3), normal pointing into the room (Vector3)].
func _nearest_wall(p: Vector3) -> Array:
	var best := INF
	var cp := Vector2.ZERO
	var p2 := Vector2(p.x, p.z)
	for sg in near:
		if not sg[2]:
			continue                                  # back onto solid walls, not the shop windows
		var c := Geometry2D.get_closest_point_to_segment(p2, sg[0], sg[1])
		var dd := p2.distance_to(c)
		if dd < best:
			best = dd
			cp = c
	var n := (p2 - cp).normalized()
	return [Vector3(cp.x, 0, cp.y), Vector3(n.x, 0, n.y)]


# ================================================================= placement
func _rect_points(c: Vector3, sx: float, sz: float, yaw: float, grow: float, back_slack := 0.0) -> Array:
	var b := Basis(Vector3.UP, yaw)
	var out: Array = []
	var hx := sx * 0.5 + grow
	var z0 := -sz * 0.5 - grow
	var z1 := sz * 0.5 + grow - back_slack       # +Z is the object's back
	var nx := maxi(1, ceili(hx * 2.0 / 0.25))
	var nz := maxi(1, ceili((z1 - z0) / 0.25))
	for i in nx + 1:
		for j in nz + 1:
			out.append(c + b.x * (-hx + hx * 2.0 * i / nx) + b.z * (z0 + (z1 - z0) * j / nz))
	return out


## Does a footprint sx * sz (object X, Z) fit: on this unit's floor, clear of walls, and a walkway away from
## everything placed so far? `back_slack` lets the back of a wall unit stand closer to the wall than the grid.
func fits(c: Vector3, sx: float, sz: float, yaw: float, gap := 0.5, back_slack := 0.0) -> bool:
	if cells.is_empty():
		return true
	for p in _rect_points(c, sx, sz, yaw, 0.0, back_slack):
		if not cells.has(_key(p)):
			return false
	for p in _rect_points(c, sx, sz, yaw, gap, back_slack):
		if occ.has(_key(p)):
			return false
	return true


func take(c: Vector3, sx: float, sz: float, yaw: float, gap := 0.5) -> void:
	for p in _rect_points(c, sx, sz, yaw, gap):
		occ[_key(p)] = true
	placed += 1


func _keep_clear(half_w: float, depth: float, extra := 0.0) -> void:
	var v := -0.5
	while v <= depth:
		var u := -half_w - extra
		while u <= half_w + extra:
			occ[_key(W(u, v))] = true
			u += 0.25
		v += 0.25


## Find a place for a footprint and claim it. Modes:
##   "wall"   back against a wall, facing into the room
##   "middle" as far from the walls as possible      "back"  far from the door
##   "any"    anywhere
## `align` = "frame" (square to the shop front) or "wall". Returns {"p": Vector3, "yaw": float} or {}.
func put(sx: float, sz: float, mode := "any", gap := 0.5, tries := 90) -> Dictionary:
	if cell_list.is_empty():
		return {}
	var cands: Array = []
	for i in tries:
		var k: Vector2i = cell_list[rng.randi() % cell_list.size()]
		if occ.has(k):
			continue
		var p := _cpos(k)
		var wd: int = wall_d.get(k, 0)
		var score := rng.randf() * 0.5
		match mode:
			"wall":
				if wd > 1:
					continue
				score += 0.0
			"middle":
				score += wd
			"back":
				score += _local(p).y * 0.6
			"front":
				score -= _local(p).y * 0.6
		cands.append([score, p, wd])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var frame_yaw := _yaw_to(-inward)
	for cd in cands:
		var p: Vector3 = cd[1]
		if mode == "wall":
			var nw := _nearest_wall(p)
			var n: Vector3 = nw[1]
			var c: Vector3 = (nw[0] as Vector3) + n * (sz * 0.5 + 0.13)
			var yaw := _yaw_to(n)
			if fits(c, sx, sz, yaw, gap, 0.3):
				take(c, sx, sz, yaw, gap)
				return {"p": c, "yaw": yaw}
		else:
			for yaw in [frame_yaw, frame_yaw + PI / 2.0]:
				if fits(p, sx, sz, yaw, gap):
					take(p, sx, sz, yaw, gap)
					return {"p": p, "yaw": yaw}
	return {}


## put() with the longest length from `lengths` that fits; the result also carries "L".
func put_len(lengths: Array, sz: float, mode := "any", gap := 0.5) -> Dictionary:
	for L in lengths:
		var r := put(float(L), sz, mode, gap)
		if not r.is_empty():
			r["L"] = float(L)
			return r
	return {}


# ================================================================= room shell: floor, wall lining, ceiling, lights
## Floor covering, ceiling and wall lining in this unit's own materials, so the room itself differs.
func shell(floor_mat: Material, wall_mat: Material, ceil_mat: Material, skirting: Material = null) -> void:
	# floor + ceiling: quads on a grid square to the shop front, wherever the floor is
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for k in cell_list:
		var l := _local(_cpos(k))
		lo = lo.min(l)
		hi = hi.max(l)
	var b := Basis.looking_at(-inward, Vector3.UP)
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	q.orientation = PlaneMesh.FACE_Y
	var qc := QuadMesh.new()
	qc.size = Vector2(0.5, 0.5)
	qc.orientation = PlaneMesh.FACE_Y
	qc.flip_faces = true
	var u := lo.x - 0.5
	while u <= hi.x + 0.5:
		var v := lo.y - 0.5
		while v <= hi.y + 0.5:
			var p := W(u, v)
			if cells.has(_key(p)):
				if floor_mat:
					m._merge_add(floor_mat, q, Transform3D(b, p + Vector3(0, FLOOR_Y, 0)))
				if ceil_mat:
					m._merge_add(ceil_mat, qc, Transform3D(b, p + Vector3(0, CEIL_Y, 0)))
			v += 0.5
		u += 0.5
	if wall_mat == null:
		return
	# wall lining: along each solid wall, on the room side, wherever the room is behind it
	for sg in near:
		if not sg[2]:
			continue
		var a: Vector2 = sg[0]
		var bb: Vector2 = sg[1]
		var L := a.distance_to(bb)
		if L < 0.3:
			continue
		var dir := (bb - a) / L
		var nrm := Vector2(-dir.y, dir.x)
		for sd: float in [1.0, -1.0]:
			var run_start := -1.0e9
			var t := 0.0
			while t <= L + 0.001:
				var probe := a + dir * minf(t, L) + nrm * sd * 0.55
				var inside := cells.has(Vector2i(roundi(probe.x / G), roundi(probe.y / G)))
				if inside and run_start < -1.0e8:
					run_start = -0.15 if t <= 0.001 else t - 0.25     # at a wall's end, run into the corner
				if (not inside or t >= L) and run_start > -1.0e8:
					var t1 := (L + 0.15) if (inside and t >= L) else t - 0.25
					if t1 - run_start > 0.4:
						_lining(wall_mat, skirting, a + dir * run_start, a + dir * t1, nrm * sd)
					run_start = -1.0e9
				t += 0.5


func _lining(mat: Material, skirting: Material, a: Vector2, b: Vector2, n: Vector2) -> void:
	var L := a.distance_to(b)
	var mid := (a + b) * 0.5 + n * 0.11
	var dir := (b - a) / L
	var basis := Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(n.x, 0, n.y))
	var bm := BoxMesh.new()
	bm.size = Vector3(L, CEIL_Y - 0.05, 0.03)
	m._merge_add(mat, bm, Transform3D(basis, Vector3(mid.x, (CEIL_Y - 0.05) * 0.5 + 0.03, mid.y)))
	if skirting:
		var sk := BoxMesh.new()
		sk.size = Vector3(L, 0.12, 0.05)
		m._merge_add(skirting, sk, Transform3D(basis, Vector3(mid.x, 0.09, mid.y) + Vector3(n.x, 0, n.y) * 0.02))


func _body(surface: String) -> StaticBody3D:
	if surface == "":
		return dr.body
	if not bodies.has(surface):
		var b := StaticBody3D.new()
		b.collision_layer = Defs.L_WORLD
		b.collision_mask = 0
		b.set_meta("surface", surface)
		m.static_root.add_child(b)
		bodies[surface] = b
	return bodies[surface]


## Box standing on the floor at `c` (bottom centre), turned by `yaw`. Collides unless surface == "none".
func box(mt: Material, size: Vector3, c: Vector3, yaw := 0.0, surface := "", rot := Vector3.ZERO) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis.from_euler(rot)
	var xf := Transform3D(b, c + b * Vector3(0, size.y * 0.5, 0))
	var bm := BoxMesh.new()
	bm.size = size
	m._merge_add(mt, bm, xf)
	if surface == "none":
		return
	collider(size, xf, surface)


func collider(size: Vector3, xf: Transform3D, surface := "") -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = xf
	_body(surface).add_child(cs)


## Flat panel facing `facing`.
func panel(mt: Material, w: float, h: float, centre: Vector3, facing: Vector3) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var up := Vector3.UP if absf(facing.y) < 0.9 else -inward
	var b := Basis.looking_at(-facing, up)
	m._merge_add(mt, q, Transform3D(b, centre))


func cyl(mt: Material, r: float, h: float, c: Vector3, seg := 10) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	m._merge_add(mt, cm, Transform3D(Basis(), c + Vector3(0, h * 0.5, 0)))


func light(pos: Vector3, col: Color, energy: float, reach: float, spot_dir := Vector3.ZERO, flicker := false) -> void:
	var l: Light3D
	if spot_dir != Vector3.ZERO:
		var sp := SpotLight3D.new()
		sp.spot_range = reach
		sp.spot_angle = 30.0
		sp.spot_attenuation = 0.7
		l = sp
	else:
		var o := OmniLight3D.new()
		o.omni_range = reach
		o.omni_attenuation = 1.1
		l = o
	l.light_color = col
	l.light_energy = energy
	l.shadow_enabled = false
	m.static_root.add_child(l)
	if spot_dir != Vector3.ZERO:
		l.global_transform = Transform3D(Basis.looking_at(spot_dir, Vector3.FORWARD if absf(spot_dir.y) > 0.9 else Vector3.UP), pos)
	else:
		l.position = pos
	m.add_light(l, pos + Vector3(0, 0.12, 0))
	if flicker:
		m.flicker.append(m.lights.size() - 1)


## A looping room sound (fridges, music, a clock...). Powered ones stop during a power cut.
func sound(name: String, pos: Vector3, vol_db: float, reach: float, powered := true) -> void:
	if Net.is_dedicated():
		return
	var path := "res://assets/sounds/%s.ogg" % name
	if not ResourceLoader.exists(path):
		return
	var st := (load(path) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	st.loop = true
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.bus = "World"
	p.volume_db = vol_db
	p.unit_size = 4.0
	p.max_distance = reach
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.autoplay = true
	p.position = pos
	m.static_root.add_child(p)
	if powered:
		m.room_sounds.append(p)


## Spread `n` ceiling lights over the room (furthest-point sampling over the floor cells).
func ceiling_lights(n: int, col: Color, energy: float, reach: float, flicker_last := false) -> void:
	var pts: Array = []
	for i in n:
		var best := Vector3.ZERO
		var best_d := -1.0
		for t in 60:
			var p := _cpos(cell_list[rng.randi() % cell_list.size()])
			var dmin := p.distance_to(door) * 0.5
			for q in pts:
				dmin = minf(dmin, p.distance_to(q))
			if dmin > best_d:
				best_d = dmin
				best = p
		pts.append(best)
		light(best + Vector3(0, CEIL_Y - 0.25, 0), col, energy, reach, Vector3.ZERO, flicker_last and i == n - 1)


func mat(key: String) -> Material:
	if mats.has(key):
		return mats[key]
	var r: Material
	match key:
		"wood_dark": r = Mat.pbr("planks", Color(0.38, 0.25, 0.17), 0.55, 0.0, 0.6)
		"wood_light": r = Mat.pbr("planks", Color(0.85, 0.7, 0.52), 0.6, 0.0, 0.6)
		"floor_oak": r = Mat.world("planks", Color(0.72, 0.52, 0.36), 0.5, 0.75, 0.0, 0.0)
		"floor_light_oak": r = Mat.world("planks", Color(0.95, 0.85, 0.72), 0.5, 0.7, 0.0, 0.0)
		"floor_concrete": r = Mat.world("concrete", Color(0.62, 0.62, 0.6), 0.35, 1.0, 0.0, 0.0)
		"floor_polished": r = Mat.world("concrete", Color(0.55, 0.56, 0.58), 0.4, 0.35, 0.0, 0.0)
		"carpet_red": r = Mat.world("fabric", Color(0.42, 0.06, 0.07), 1.2, 1.0, 0.0, 0.0)
		"carpet_grey": r = Mat.world("fabric", Color(0.22, 0.23, 0.26), 1.2, 1.0, 0.0, 0.0)
		"wall_green": r = Mat.world("plaster", Color(0.22, 0.32, 0.26), 0.35, 1.0, 0.0, 0.0)
		"wall_panel": r = Mat.world("planks", Color(0.3, 0.19, 0.13), 0.5, 0.5, 0.0, 0.0)
		"wall_blush": r = Mat.world("plaster", Color(0.95, 0.82, 0.8), 0.35, 1.0, 0.0, 0.0)
		"wall_graphite": r = Mat.world("plaster", Color(0.27, 0.29, 0.33), 0.35, 1.0, 0.0, 0.0)
		"wall_white": r = Mat.world("plaster", Color(1.0, 1.0, 1.0), 0.35, 1.0, 0.0, 0.0)
		"wall_block": r = Mat.world("concrete_wall", Color(0.75, 0.75, 0.72), 0.5, 1.0, 0.0, 0.8)
		"wall_stained": r = Mat.world("concrete_wall", Color(0.55, 0.52, 0.48), 0.5, 1.0, 0.0, 1.6)
		"ceil_dark": r = Mat.solid(Color(0.05, 0.05, 0.06), 0.9)
		"ceil_wood": r = Mat.world("planks", Color(0.5, 0.35, 0.24), 0.5, 0.8, 0.0, 0.0)
		"ceil_metal": r = Mat.world("corrugated", Color(0.6, 0.62, 0.64), 0.6, 0.8, 0.5, 0.0)
		"black_gloss": r = Mat.solid(Color(0.03, 0.03, 0.035), 0.15, 0.2)
		"brass": r = Mat.solid(Color(0.75, 0.58, 0.3), 0.3, 1.0)
		"gold": r = Mat.emissive(Color(1.0, 0.8, 0.35), 0.8)
		"chrome": r = Mat.solid(Color(0.75, 0.76, 0.78), 0.15, 1.0)
		"steel": r = Mat.pbr("painted_metal", Color(0.35, 0.4, 0.45), 0.5, 0.6)
		"orange_steel": r = Mat.pbr("painted_metal", Color(0.85, 0.38, 0.08), 0.5, 0.5)
		"white": r = Mat.solid(Color(0.88, 0.88, 0.86), 0.5)
		"plastic_white": r = Mat.solid(Color(0.92, 0.92, 0.9), 0.3)
		"vault": r = Mat.pbr("painted_metal", Color(0.45, 0.47, 0.5), 0.35, 0.8)
		"glass": r = _glass()
		"velvet": r = Mat.pbr("fabric", Color(0.08, 0.06, 0.12), 0.95, 0.0, 4.0)
		"spines": r = _tex_mat(_spines_tex(), 0.8)
		"products": r = _tex_mat(_products_tex(), 0.6)
		"screen": r = _screen_mat()
		"softbox": r = Mat.emissive(Color(1.0, 0.97, 0.92), 3.0)
		"chiller": r = Mat.emissive(Color(0.75, 0.88, 1.0), 1.6)
		"backdrop": r = Mat.solid(Color(0.82, 0.83, 0.85), 0.9)
		"cardboard": r = Mat.solid(Color(0.55, 0.42, 0.28), 0.9)
		"pallet": r = Mat.pbr("planks", Color(0.75, 0.62, 0.45), 0.8, 0.0, 1.0)
		"rubble": r = Mat.world("concrete", Color(0.7, 0.7, 0.68), 0.6, 1.0, 0.0, 0.0)
		"sandbag": r = Mat.pbr("burlap", Color(0.6, 0.52, 0.38), 0.95, 0.0, 1.5)
		"mannequin": r = Mat.solid(Color(0.86, 0.84, 0.8), 0.35)
		"curtain": r = Mat.pbr("fabric", Color(0.2, 0.22, 0.3), 0.95, 0.0, 3.0)
		_:
			if key.begins_with("cloth:"):
				r = Mat.pbr("fabric", Color.from_string(key.substr(6), Color.GRAY), 0.95, 0.0, 3.0)
			else:
				r = Mat.solid(Color.MAGENTA, 0.5)
	# own copy (Mat caches are shared map-wide), kept out of the sun's shadow maps: these rooms have ceilings
	r = r.duplicate()
	m.no_shadow[r] = true
	mats[key] = r
	return r


func _tex_mat(t: Texture2D, rough: float) -> StandardMaterial3D:
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = t
	sm.roughness = rough
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return sm


func _glass() -> StandardMaterial3D:
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.75, 0.85, 0.9, 0.22)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.05
	g.metallic = 0.3
	return g


## Book spines: random widths, heights and colours along a shelf.
func _spines_tex() -> ImageTexture:
	var w := 512
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.06, 0.05, 0.04))
	var pal := [Color(0.55, 0.1, 0.08), Color(0.1, 0.2, 0.42), Color(0.12, 0.32, 0.18), Color(0.8, 0.72, 0.55), Color(0.15, 0.13, 0.12),
		Color(0.85, 0.45, 0.1), Color(0.88, 0.86, 0.8), Color(0.42, 0.2, 0.35), Color(0.9, 0.78, 0.2)]
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var x := 0
	while x < w:
		var bw := r.randi_range(6, 16)
		var top := r.randi_range(4, 40)
		var c: Color = pal[r.randi() % pal.size()] * r.randf_range(0.75, 1.1)
		for xx in range(x, mini(x + bw - 1, w)):
			for y in range(top, h):
				var band := 1.0 if (y - top) % 40 > 5 else 1.35
				img.set_pixel(xx, y, c * band * (0.85 + 0.15 * sin(float(xx - x) / bw * PI)))
		x += bw
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Product facings: rows of boxes, bottles and cans with labels.
func _products_tex() -> ImageTexture:
	var w := 512
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.85, 0.85, 0.83))
	var pal := [Color(0.85, 0.15, 0.1), Color(0.1, 0.35, 0.75), Color(0.95, 0.8, 0.15), Color(0.15, 0.55, 0.25), Color(0.95, 0.5, 0.1),
		Color(0.9, 0.9, 0.9), Color(0.5, 0.15, 0.45), Color(0.25, 0.2, 0.15)]
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var x := 0
	while x < w:
		var bw := r.randi_range(14, 34)
		var top := r.randi_range(10, 50)
		var c: Color = pal[r.randi() % pal.size()]
		var lab: Color = (pal[r.randi() % pal.size()] as Color).lightened(0.4)
		for xx in range(x + 1, mini(x + bw - 1, w)):
			for y in range(top, h - 4):
				var rel := float(y - top) / (h - top)
				var col := lab if rel > 0.35 and rel < 0.6 else c
				img.set_pixel(xx, y, col * (0.8 + 0.2 * sin(float(xx - x) / bw * PI)))
		x += bw
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _screen_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
// shop screens: drifting colour fields and a grid of app icons
void fragment() {
	vec2 uv = UV;
	float t = TIME * 0.25;
	vec3 base = mix(vec3(0.04, 0.08, 0.25), vec3(0.3, 0.1, 0.45), 0.5 + 0.5 * sin(uv.x * 3.0 + t));
	base += vec3(0.1, 0.3, 0.6) * (0.5 + 0.5 * sin(uv.y * 5.0 - t * 1.7));
	vec2 g = fract(uv * vec2(6.0, 3.0));
	vec2 id = floor(uv * vec2(6.0, 3.0));
	float icon = step(0.18, g.x) * step(g.x, 0.82) * step(0.15, g.y) * step(g.y, 0.85);
	vec3 ic = 0.55 + 0.45 * cos(6.2831 * (id.x * 0.17 + id.y * 0.31 + vec3(0.0, 0.33, 0.67)) + t);
	ALBEDO = mix(base, ic, icon * 0.75) * 1.5;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	return sm


## A run of shelving: the unit plus product / book facings on its front (and back if free-standing).
func shelf_run(c: Vector3, length: float, height: float, depth: float, yaw: float, body_mat: Material, face_mat: Material, levels: int,
		surface := "wood", both_sides := true) -> void:
	box(body_mat, Vector3(length, height, depth), c, yaw, surface)
	var b := Basis(Vector3.UP, yaw)
	var sides := [-1.0, 1.0] if both_sides else [-1.0]       # -1 = the front (-Z)
	for sd: float in sides:
		var n: Vector3 = b.z * sd
		for lv in levels:
			var y := 0.25 + (height - 0.35) * (lv + 0.5) / levels
			panel(face_mat, length - 0.06, (height - 0.35) / levels * 0.8, c + n * (depth * 0.5 + 0.006) + Vector3(0, y, 0), n)


# ================================================================= themes
## Bookshop: wood floor, green walls, a staggered maze of 2.2 m bookcases (no straight lines through), warm lamps.
func _books(_s: Dictionary) -> void:
	shell(mat("floor_oak"), mat("wall_green"), mat("ceil_wood"), mat("wood_dark"))
	var case_mat := mat("wood_dark")
	var books := mat("spines")
	for i in 16:                                      # bookcases along the walls
		var r := put_len([2.0, 1.4, 1.0], 0.45, "wall", 0.15)
		if not r.is_empty():
			shelf_run(r.p, r.L, 2.3, 0.45, r.yaw, case_mat, books, 6, "wood", false)
	for i in 18:                                      # free-standing cases: short runs at both orientations = a maze
		var L := rng.randf_range(2.0, 3.2)
		var r := put(L, 0.5, "any", 0.55)
		if not r.is_empty():
			shelf_run(r.p, L, 2.2, 0.5, r.yaw, case_mat, books, 5)
	for i in 3:                                       # reading table and stools
		var r := put(1.4, 0.8, "middle", 0.6)
		if not r.is_empty():
			box(mat("wood_light"), Vector3(1.4, 0.76, 0.8), r.p, r.yaw, "wood")
			for j in 4:
				box(mat("cloth:%s" % ["8a1a14", "1a3366", "c8b88a", "2b5a30"][j]), Vector3(0.22, 0.05, 0.16),
					r.p + Vector3(rng.randf_range(-0.5, 0.5), 0.76 + j * 0.05, rng.randf_range(-0.2, 0.2)), rng.randf() * TAU, "none")
	ceiling_lights(4, Color(1.0, 0.68, 0.4), 1.0, 7.0)
	sound("room_clock", centroid + Vector3(0, 2.4, 0), -6.0, 16.0, false)


## Jeweller: dark wood panelling, red carpet, black ceiling, spot-lit glass counters, a vault.
func _jewelry(_s: Dictionary) -> void:
	shell(mat("carpet_red"), mat("wall_panel"), mat("ceil_dark"), mat("brass"))
	var vr := put(2.4, 0.4, "wall", 0.4)
	if not vr.is_empty():
		var b := Basis(Vector3.UP, vr.yaw)
		box(mat("vault"), Vector3(2.4, 2.6, 0.35), vr.p, vr.yaw, "metal")
		cyl(mat("chrome"), 0.3, 0.06, vr.p - b.z * 0.2 + Vector3(0, 1.3, 0))
		light(vr.p - b.z * 1.4 + Vector3(0, 2.9, 0), Color(0.7, 0.82, 1.0), 2.0, 5.0, Vector3.DOWN)
	var n := 0
	for i in 16:
		var mode := "wall" if i < 6 else "any"
		var r := put(1.8, 0.7, mode, 0.7)
		if r.is_empty():
			continue
		var c: Vector3 = r.p
		box(mat("black_gloss"), Vector3(1.8, 0.85, 0.7), c, r.yaw, "wood")
		box(mat("velvet"), Vector3(1.7, 0.03, 0.6), c + Vector3(0, 0.85, 0), r.yaw, "none")
		var bb := Basis(Vector3.UP, r.yaw)
		for j in 5:                                   # rings / watches on the velvet
			box(mat("gold"), Vector3(0.05, 0.03, 0.05), c + bb.x * (-0.6 + j * 0.3) + bb.z * rng.randf_range(-0.15, 0.15) + Vector3(0, 0.88, 0), rng.randf() * TAU, "none")
		box(mat("glass"), Vector3(1.75, 0.3, 0.65), c + Vector3(0, 0.88, 0), r.yaw, "glass")
		if n < 6:
			light(c + Vector3(0, CEIL_Y - 0.15, 0), Color(1.0, 0.9, 0.75), 3.0, 4.5, Vector3.DOWN)
		n += 1
	light(door + inward * 2.0 + Vector3(0, CEIL_Y - 0.25, 0), Color(1.0, 0.85, 0.7), 0.6, 7.0)
	sound("room_aircon", centroid + Vector3(0, 2.6, 0), -4.0, 14.0)


## Fashion: light oak floor, blush walls, clothing rails (soft cover), mannequins, fitting rooms, music.
func _fashion(_s: Dictionary) -> void:
	shell(mat("floor_light_oak"), mat("wall_blush"), null, mat("white"))
	var pal := ["2a2a2e", "8a1f1f", "1f3f7a", "c9c4b8", "6b5a3a", "2f5a3a", "d08a2a", "5a2a5a", "e0e0e0"]
	var chrome := mat("chrome")
	var fr := put(3.9, 1.3, "wall", 0.4)              # three fitting rooms in a row
	if not fr.is_empty():
		var b := Basis(Vector3.UP, fr.yaw)
		for k in 4:
			box(mat("white"), Vector3(0.06, 2.2, 1.3), fr.p + b.x * (-1.95 + k * 1.3), fr.yaw, "plaster")
		for k in 3:
			box(mat("curtain"), Vector3(1.2, 1.9, 0.04), fr.p + b.x * (-1.3 + k * 1.3) - b.z * 0.62 + Vector3(0, 0.2, 0), fr.yaw, "none")
	for i in 22:
		var L := rng.randf_range(1.4, 2.2)
		var r := put(L, 0.6, "any" if i > 4 else "wall", 0.55)
		if not r.is_empty():
			_rail(r.p, L, r.yaw + rng.randf_range(-0.1, 0.1), pal, chrome)
	for i in 7:
		var r := put(0.5, 0.5, "any", 0.45)
		if not r.is_empty():
			_mannequin(r.p, rng.randf() * TAU, pal)
	ceiling_lights(4, Color(0.97, 0.97, 1.0), 1.6, 8.0)
	var back := put(0.5, 0.5, "back", 0.0)
	if not back.is_empty():
		light(back.p + Vector3(0, CEIL_Y - 0.3, 0), Color(1.0, 0.5, 0.72), 1.0, 6.0)
	sound("room_muzak", centroid + Vector3(0, 2.8, 0), -3.0, 22.0)


func _rail(c: Vector3, L: float, yaw: float, pal: Array, chrome: Material) -> void:
	var b := Basis(Vector3.UP, yaw)
	for e: float in [-0.5, 0.5]:
		box(chrome, Vector3(0.04, 1.4, 0.04), c + b.x * L * e, yaw, "none")
		box(chrome, Vector3(0.04, 0.03, 0.5), c + b.x * L * e, yaw, "none")
	box(chrome, Vector3(L, 0.03, 0.03), c + Vector3(0, 1.38, 0), yaw, "none")
	var n := int(L / 0.09)
	var col: String = pal[rng.randi() % pal.size()]
	for i in n:
		if rng.randf() < 0.3:
			col = pal[rng.randi() % pal.size()]
		var x := -L * 0.5 + 0.06 + i * (L - 0.12) / maxf(1.0, n - 1)
		var long := rng.randf() < 0.3
		var gh := 0.95 if long else 0.65
		box(mat("cloth:" + col), Vector3(0.025, gh, 0.5), c + b.x * x + Vector3(0, 1.35 - gh, 0), yaw + rng.randf_range(-0.08, 0.08), "none")
	# one collider per rail: blocks sight and movement, but bullets pass through (fabric)
	collider(Vector3(L, 1.4, 0.5), Transform3D(b, c + Vector3(0, 0.7, 0)), "fabric")


func _mannequin(p: Vector3, yaw: float, pal: Array) -> void:
	var mm := mat("mannequin")
	var top := mat("cloth:" + str(pal[rng.randi() % pal.size()]))
	var legs := mat("cloth:" + str(pal[rng.randi() % pal.size()]))
	cyl(mat("chrome"), 0.18, 0.03, p)
	cyl(mat("chrome"), 0.015, 0.95, p)
	var b := Basis(Vector3.UP, yaw)
	box(legs, Vector3(0.32, 0.8, 0.2), p + Vector3(0, 0.2, 0), yaw, "none")
	box(top, Vector3(0.42, 0.55, 0.24), p + Vector3(0, 1.0, 0), yaw, "none")
	for sd: float in [-1.0, 1.0]:
		box(top, Vector3(0.1, 0.5, 0.11), p + b.x * 0.26 * sd + Vector3(0, 1.02, 0), yaw, "none", Vector3(0, 0, 0.12 * sd))
	box(mm, Vector3(0.1, 0.1, 0.1), p + Vector3(0, 1.55, 0), yaw, "none")
	var head := SphereMesh.new()
	head.radius = 0.105
	head.height = 0.25
	head.radial_segments = 12
	head.rings = 6
	m._merge_add(mm, head, Transform3D(b, p + Vector3(0, 1.75, 0)))
	collider(Vector3(0.45, 1.85, 0.3), Transform3D(b, p + Vector3(0, 0.93, 0)), "plaster")


## Phone shop: grey carpet, graphite walls, black ceiling; a glowing screen wall; display islands; blue light.
func _phones(_s: Dictionary) -> void:
	shell(mat("carpet_grey"), mat("wall_graphite"), mat("ceil_dark"), mat("plastic_white"))
	var scr := mat("screen")
	for i in 3:                                       # video walls
		var r := put_len([3.0, 2.4, 1.8, 1.2], 0.15, "wall", 0.3)
		if r.is_empty():
			continue
		var b := Basis(Vector3.UP, r.yaw)
		var L: float = r.L
		box(mat("black_gloss"), Vector3(L + 0.1, 1.5, 0.08), r.p + Vector3(0, 0.9, 0), r.yaw, "none")
		panel(scr, L - 0.1, 1.3, r.p + Vector3(0, 1.65, 0) - b.z * 0.05, -b.z)
		light(r.p - b.z * 1.0 + Vector3(0, 1.8, 0), Color(0.35, 0.5, 1.0), 1.0, 4.5)
	for i in 4:                                       # display islands with phones (cover)
		var r := put_len([2.2, 1.6, 1.2], 1.0, "middle" if i < 2 else "any", 0.6)
		if r.is_empty():
			continue
		var L: float = r.L
		box(mat("wood_light"), Vector3(L, 0.92, 1.0), r.p, r.yaw, "wood")
		var b := Basis(Vector3.UP, r.yaw)
		for j in int(L / 0.36):
			var pp: Vector3 = r.p + b.x * (-L * 0.5 + 0.25 + j * 0.36) + b.z * (0.2 if j % 2 == 0 else -0.2) + Vector3(0, 0.92, 0)
			box(mat("black_gloss"), Vector3(0.08, 0.01, 0.16), pp, r.yaw + 0.3, "none")
			panel(scr, 0.07, 0.15, pp + Vector3(0, 0.012, 0), Vector3.UP)
	for i in 4:                                       # accessory walls
		var r := put_len([2.2, 1.6, 1.0], 0.4, "wall", 0.4)
		if not r.is_empty():
			shelf_run(r.p, r.L, 2.0, 0.4, r.yaw, mat("plastic_white"), mat("products"), 4, "wood", false)
	var cr := put(1.8, 0.6, "front", 0.5)
	if not cr.is_empty():
		box(mat("plastic_white"), Vector3(1.8, 1.0, 0.6), cr.p, cr.yaw, "wood")
	ceiling_lights(2, Color(0.82, 0.9, 1.0), 1.5, 7.0)
	sound("room_tech", centroid + Vector3(0, 1.5, 0), -6.0, 14.0)


## Photo shop: polished concrete, white walls; counter + kiosks; studio sweep with softboxes; red darkroom.
func _photo(_s: Dictionary) -> void:
	shell(mat("floor_polished"), mat("wall_white"), null, mat("black_gloss"))
	# darkroom: a walled-off 3.6 x 3.6 m booth with a curtained door, lit red
	var dk := put(3.6, 3.6, "back", 0.3, 160)
	if not dk.is_empty():
		var b := Basis(Vector3.UP, dk.yaw)
		var c: Vector3 = dk.p
		box(mat("white"), Vector3(0.12, 2.6, 3.6), c + b.x * 1.8, dk.yaw, "plaster")
		box(mat("white"), Vector3(0.12, 2.6, 3.6), c - b.x * 1.8, dk.yaw, "plaster")
		box(mat("white"), Vector3(3.6, 2.6, 0.12), c + b.z * 1.8, dk.yaw, "plaster")
		box(mat("white"), Vector3(2.2, 2.6, 0.12), c - b.z * 1.8 - b.x * 0.7, dk.yaw, "plaster")
		box(mat("curtain"), Vector3(1.3, 2.3, 0.04), c - b.z * 1.8 + b.x * 1.15, dk.yaw, "none")
		box(mat("white"), Vector3(3.6, 0.06, 3.6), c + Vector3(0, 2.6, 0), dk.yaw, "none")
		box(mat("steel"), Vector3(1.6, 0.9, 0.6), c + b.z * 1.4, dk.yaw, "metal")
		light(c + Vector3(0, 2.4, 0), Color(1.0, 0.08, 0.04), 1.4, 4.0)
	# studio: background sweep against a wall, two softboxes and a camera on a tripod in front of it
	var st := put(3.2, 0.2, "wall", 0.3, 200)
	if not st.is_empty():
		var b := Basis(Vector3.UP, st.yaw)
		box(mat("backdrop"), Vector3(3.2, 2.7, 0.05), st.p, st.yaw, "none")
		box(mat("backdrop"), Vector3(3.2, 0.02, 2.2), st.p - b.z * 1.1, st.yaw, "none")
		take(st.p - b.z * 1.3, 3.2, 2.4, st.yaw, 0.2)
		for sd: float in [-1.0, 1.0]:
			var sb: Vector3 = st.p - b.z * 2.6 + b.x * sd * 1.7
			cyl(mat("black_gloss"), 0.02, 1.7, sb)
			var to: Vector3 = (st.p - sb).normalized()
			box(mat("black_gloss"), Vector3(0.7, 0.5, 0.25), sb + Vector3(0, 1.6, 0), _yaw_to(to), "none")
			panel(mat("softbox"), 0.62, 0.42, sb + Vector3(0, 1.85, 0) + to * 0.13, to)
		var tri: Vector3 = st.p - b.z * 3.6
		for k in 3:
			var a := k * TAU / 3.0
			box(mat("black_gloss"), Vector3(0.02, 1.45, 0.02), tri + Vector3(cos(a), 0, sin(a)) * 0.18, 0.0, "none", Vector3(sin(a) * 0.12, 0, -cos(a) * 0.12))
		box(mat("black_gloss"), Vector3(0.16, 0.11, 0.1), tri + Vector3(0, 1.42, 0), st.yaw, "none")
		light(st.p - b.z * 1.8 + Vector3(0, 2.7, 0), Color(1.0, 0.98, 0.95), 2.6, 7.0)
	var cr := put(2.4, 0.6, "front", 0.5)             # counter and print kiosks
	if not cr.is_empty():
		box(mat("wood_light"), Vector3(2.4, 1.0, 0.6), cr.p, cr.yaw, "wood")
	for k in 3:
		var r := put(0.6, 0.5, "wall", 0.4)
		if not r.is_empty():
			var b := Basis(Vector3.UP, r.yaw)
			box(mat("plastic_white"), Vector3(0.6, 1.3, 0.5), r.p, r.yaw, "metal")
			panel(mat("screen"), 0.4, 0.3, r.p + Vector3(0, 1.1, 0) - b.z * 0.26, -b.z)
	ceiling_lights(2, Color(1.0, 0.96, 0.9), 1.3, 7.0)
	sound("room_aircon", centroid + Vector3(0, 2.6, 0), -6.0, 12.0)


## Hardware store: bare concrete, block walls, metal roof deck; orange pallet racking and stacked pallets.
func _hardware(_s: Dictionary) -> void:
	shell(mat("floor_concrete"), mat("wall_block"), mat("ceil_metal"), null)
	for i in 6:
		var r := put_len([2.4, 1.8, 1.2], 0.9, "wall", 0.4)
		if not r.is_empty():
			_racking(r.p, r.L, r.yaw)
	for i in 10:
		var r := put(1.2, 0.9, "any", 0.6)
		if not r.is_empty():
			_pallet_stack(r.p, r.yaw)
	for i in 3:
		var r := put(0.8, 0.8, "any", 0.3)
		if not r.is_empty():
			dr.place(["metal_toolbox", "portable_generator", "barrel_03"][i % 3], r.p, rng.randf() * TAU, 1.0, "box")
	ceiling_lights(2, Color(0.9, 1.0, 0.93), 1.5, 8.0, true)
	sound("room_buzz", centroid + Vector3(0, 2.8, 0), -6.0, 12.0)


func _racking(c: Vector3, L: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var steel := mat("orange_steel")
	for e: float in [-0.5, 0.5]:
		for f: float in [-0.4, 0.4]:
			box(steel, Vector3(0.06, 2.4, 0.06), c + b.x * L * e + b.z * f, yaw, "none")
	for lv in 3:
		var y := 0.15 + lv * 0.8
		box(steel, Vector3(L, 0.06, 0.06), c + Vector3(0, y - 0.06, 0) - b.z * 0.42, yaw, "none")
		box(mat("pallet"), Vector3(L, 0.05, 0.9), c + Vector3(0, y, 0), yaw, "none")
		var n := int(L / 0.5)
		for i in n:
			if rng.randf() < 0.8:
				var s := Vector3(0.45, rng.randf_range(0.25, 0.6), rng.randf_range(0.4, 0.8))
				box(mat("cardboard"), s, c + b.x * (-L * 0.5 + 0.25 + i * 0.5) + Vector3(0, y + 0.05, 0), yaw + rng.randf_range(-0.1, 0.1), "none")
	collider(Vector3(L, 2.4, 0.9), Transform3D(b, c + Vector3(0, 1.2, 0)), "metal")


func _pallet_stack(c: Vector3, yaw: float) -> void:
	box(mat("pallet"), Vector3(1.2, 0.14, 0.9), c, yaw, "wood")
	var h := 0.14
	for i in rng.randi_range(2, 5):
		box(mat("sandbag") if rng.randf() < 0.5 else mat("cardboard"), Vector3(1.15, 0.28, 0.85), c + Vector3(0, h, 0), yaw + rng.randf_range(-0.05, 0.05), "wood")
		h += 0.28


## Looted shop: stained concrete, a sandbag barricade inside the door with a gap, overturned shelving and
## debris, a crate pile to fall back to, and a failing tube light -> a last stand with one way in.
func _looted(_s: Dictionary) -> void:
	shell(mat("floor_concrete"), mat("wall_stained"), null, null)
	occ.clear()
	_keep_clear(0.7, 1.2, 0.0)
	var by := _yaw_to(-inward)
	for k in 6:                                      # barricade across the room, 2.4 m inside, with a gap
		var u := -3.0 + k * 1.2
		if absf(u - 0.6) < 0.7:
			continue
		var c := W(u, 2.5)
		if fits(c, 1.1, 0.6, by, 0.0):
			take(c, 1.1, 0.6, by, 0.3)
			box(mat("sandbag"), Vector3(1.1, 0.5, 0.6), c, by + rng.randf_range(-0.1, 0.1), "dirt")
			box(mat("sandbag"), Vector3(1.0, 0.45, 0.55), c + Vector3(0, 0.5, 0), by + rng.randf_range(-0.15, 0.15), "dirt")
	_keep_clear(1.0, 3.3, 0.0)
	for i in 5:                                       # knocked-over shelving
		var r := put_len([2.0, 1.4], 0.9, "any", 0.55)
		if not r.is_empty():
			box(mat("white"), Vector3(2.0, 0.5, 0.9), r.p, r.yaw, "metal", Vector3(0, 0, rng.randf_range(-0.12, 0.12)))
			panel(mat("products"), 1.9, 0.3, r.p + Vector3(0, 0.51, 0), Vector3.UP)
	for i in 12:                                      # scattered stock and rubbish (no collision)
		var k: Vector2i = cell_list[rng.randi() % cell_list.size()]
		if not occ.has(k):
			dr.place(["cardboard_box_01", "plastic_crate_01", "trashbag"][rng.randi() % 3], _cpos(k), rng.randf() * TAU, rng.randf_range(0.8, 1.1), "")
	for i in 6:
		var k: Vector2i = cell_list[rng.randi() % cell_list.size()]
		box(mat("rubble"), Vector3(rng.randf_range(0.2, 0.5), 0.08, rng.randf_range(0.2, 0.5)), _cpos(k) + Vector3(0, FLOOR_Y, 0), rng.randf() * TAU, "none")
	var bc := put(1.8, 1.0, "back", 0.4)              # crate pile at the back
	if not bc.is_empty():
		var b := Basis(Vector3.UP, bc.yaw)
		dr.place("wooden_crate_01", bc.p - b.x * 0.45, bc.yaw, 1.0, "box")
		dr.place("wooden_crate_02", bc.p + b.x * 0.45, bc.yaw + 0.3, 1.0, "box")
	ceiling_lights(1, Color(0.9, 1.0, 0.92), 1.3, 7.5, true)
	sound("room_drip", centroid + Vector3(0, 1.0, 0), -4.0, 12.0, false)


## Supermarket: the aisles come from liekeblom.gd; this adds glowing chillers along the back,
## trolleys, stock on the floor, colder light and the hum of the fridges.
func _supermarket(s: Dictionary) -> void:
	var c := Vector3(s.center[0], 0, s.center[1])
	var depth: float = (c - door).dot(inward)
	var back_v := minf(depth * 2.0 - 1.2, 23.0)
	var yaw := _yaw_to(-inward)
	for k in range(-5, 6):
		var p := W(k * 2.6, back_v)
		box(mat("white"), Vector3(2.4, 2.1, 0.9), p, yaw, "metal")
		panel(mat("chiller"), 2.2, 1.5, p + Vector3(0, 1.05, 0) - inward * 0.46, -inward)
		panel(mat("products"), 2.2, 1.2, p + Vector3(0, 0.95, 0) - inward * 0.47, -inward)
	for k in 6:
		var p := W(rng.randf_range(-12.0, 12.0), rng.randf_range(4.5, 8.0))
		dr.place(["plastic_crate_01", "plastic_crate_02", "cardboard_box_01"][k % 3], p, rng.randf() * TAU, 1.0, "box")
	for k in 4:
		_trolley(W(rng.randf_range(-10.0, 10.0), rng.randf_range(5.5, 19.0)), rng.randf() * TAU)
	light(W(0.0, back_v - 2.0) + Vector3(0, 2.8, 0), Color(0.8, 0.9, 1.0), 1.4, 12.0)
	sound("room_fridge", W(0.0, back_v - 1.0) + Vector3(0, 1.2, 0), -2.0, 24.0)
	sound("room_muzak", W(0.0, 10.0) + Vector3(0, 2.8, 0), -10.0, 26.0)


func _trolley(p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var ch := mat("chrome")
	box(ch, Vector3(0.55, 0.02, 0.85), p + Vector3(0, 0.45, 0), yaw, "none")
	for sd: float in [-1.0, 1.0]:
		box(ch, Vector3(0.02, 0.5, 0.85), p + b.x * 0.27 * sd + Vector3(0, 0.45, 0), yaw, "none")
	box(ch, Vector3(0.55, 0.5, 0.02), p + b.z * 0.42 + Vector3(0, 0.45, 0), yaw, "none")
	box(ch, Vector3(0.55, 0.5, 0.02), p - b.z * 0.42 + Vector3(0, 0.45, 0), yaw, "none")
	box(ch, Vector3(0.5, 0.03, 0.03), p + b.z * 0.55 + Vector3(0, 1.0, 0), yaw, "none")
	box(mat("black_gloss"), Vector3(0.5, 0.06, 0.75), p, yaw, "none")
	collider(Vector3(0.6, 1.0, 0.95), Transform3D(b, p + Vector3(0, 0.5, 0)), "metal")
