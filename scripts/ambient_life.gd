class_name AmbientLife
extends Node3D
## Things that make the map feel lived-in (clients only, purely visual):
##  * smoke columns rising from fires in the town around the mall
##  * dust drifting in the light of the glass-roofed hall
##  * pigeons circling over the hall roof that scatter when shooting starts nearby
##  * burning barrels in the street (placed by Dressing, with collision) with flickering firelight
## Everything scales with the graphics preset; on Performance only one smoke column and no dust.

var game: Game
var quality := 2
var birds: Array = []          # {n: Node3D, wl: Node3D, wr: Node3D, a: float, r: float, h: float, spd: float, panic: float, ph: float}
var fires: Array = []          # {l: OmniLight3D, e: float, ph: float}
var roost := Vector3.ZERO
var _noise_seen := 0.0
var rng := RandomNumberGenerator.new()


func setup(p_game: Game, p_quality: int) -> void:
	game = p_game
	quality = p_quality
	rng.seed = 31337
	var map: GameMap = game.map
	roost = map.player_spawns[0] if not map.player_spawns.is_empty() else Vector3.ZERO
	_smoke_columns(map)
	if quality >= 1:
		_dust(roost)
	_birds()
	for p in map.get_meta("fires", []):
		_fire(p)


func _smoke_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Effects.textures().smoke
	m.albedo_color = col
	m.disable_receive_shadows = true
	return m


## Big slow smoke columns on the skyline, 120-260 m out, leaning with the wind.
func _smoke_columns(map: GameMap) -> void:
	var n := 1 if quality < 0 else (2 if quality == 0 else 4)
	for i in n:
		var a := 0.6 + i * 1.7 + rng.randf_range(-0.3, 0.3)
		var dist := rng.randf_range(120.0, 260.0)
		var p := roost + Vector3(cos(a), 0, sin(a)) * dist
		var ps := GPUParticles3D.new()
		ps.amount = 28
		ps.lifetime = 22.0
		ps.preprocess = 22.0
		ps.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 140, 120))
		ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 4.0
		pm.direction = Vector3(0.25, 1, 0.1)
		pm.spread = 8.0
		pm.initial_velocity_min = 3.0
		pm.initial_velocity_max = 4.5
		pm.gravity = Vector3(0.35, 0.0, 0.15)          # wind
		pm.damping_min = 0.02
		pm.damping_max = 0.05
		pm.scale_min = 1.0
		pm.scale_max = 1.4
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.35))
		sc.add_point(Vector2(1, 1.0))
		var sct := CurveTexture.new()
		sct.curve = sc
		pm.scale_curve = sct
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		var grad := Gradient.new()
		grad.set_color(0, Color(0.16, 0.14, 0.13, 0.0))
		grad.set_color(1, Color(0.5, 0.5, 0.52, 0.0))
		grad.add_point(0.08, Color(0.12, 0.11, 0.1, 0.85))
		grad.add_point(0.6, Color(0.32, 0.31, 0.31, 0.55))
		var gt := GradientTexture1D.new()
		gt.gradient = grad
		pm.color_ramp = gt
		ps.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2(14, 14)
		q.material = _smoke_mat(Color.WHITE)
		ps.draw_pass_1 = q
		ps.position = p
		add_child(ps)
		# the glow of the fire at its base, seen at dusk
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.45, 0.15)
		glow.light_energy = 2.0
		glow.omni_range = 18.0
		glow.position = p + Vector3(0, 3, 0)
		glow.distance_fade_enabled = true
		glow.distance_fade_begin = 200.0
		add_child(glow)


## Dust motes hanging in the air of the hall, catching the light.
func _dust(c: Vector3) -> void:
	var ps := GPUParticles3D.new()
	ps.amount = 160 if quality >= 2 else 70
	ps.lifetime = 12.0
	ps.preprocess = 12.0
	ps.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 12, 40))
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 3.5, 16)
	pm.direction = Vector3(0.3, 0.2, 0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.1
	pm.gravity = Vector3(0.0, -0.005, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.3
	pm.turbulence_noise_scale = 6.0
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 0.95, 0.85, 0.0))
	grad.set_color(1, Color(1, 0.95, 0.85, 0.0))
	grad.add_point(0.2, Color(1, 0.95, 0.85, 0.5))
	grad.add_point(0.8, Color(1, 0.95, 0.85, 0.5))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	ps.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.02)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Effects.textures().glow
	q.material = m
	ps.draw_pass_1 = q
	ps.position = c + Vector3(0, 3.5, 0)
	add_child(ps)


## Pigeons: a small flock circling over the hall. Gunfire or an explosion nearby makes them flap hard and climb.
func _birds() -> void:
	var body_m := StandardMaterial3D.new()
	body_m.albedo_color = Color(0.36, 0.37, 0.4)
	body_m.roughness = 0.9
	var wing_m := StandardMaterial3D.new()
	wing_m.albedo_color = Color(0.3, 0.31, 0.34)
	wing_m.roughness = 0.9
	wing_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := CapsuleMesh.new()
	body.radius = 0.06
	body.height = 0.3
	body.radial_segments = 6
	body.rings = 2
	var wing := BoxMesh.new()
	wing.size = Vector3(0.28, 0.01, 0.12)
	for i in (5 if quality < 1 else 9):
		var n := Node3D.new()
		var b := MeshInstance3D.new()
		b.mesh = body
		b.material_override = body_m
		b.rotation.x = PI / 2
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(b)
		var wl := Node3D.new()
		var wr := Node3D.new()
		for pair in [[wl, -1.0], [wr, 1.0]]:
			var w := MeshInstance3D.new()
			w.mesh = wing
			w.material_override = wing_m
			w.position = Vector3(0.14 * pair[1], 0, 0)
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(pair[0] as Node3D).add_child(w)
			n.add_child(pair[0])
		add_child(n)
		birds.append({"n": n, "wl": wl, "wr": wr, "a": rng.randf() * TAU, "r": rng.randf_range(9.0, 18.0), "h": rng.randf_range(13.0, 19.0),
			"spd": rng.randf_range(0.35, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0), "panic": 0.0, "ph": rng.randf() * TAU})


## Burning barrel: flames and smoke particles and a flickering firelight.
func _fire(p: Vector3) -> void:
	var flames := GPUParticles3D.new()
	flames.amount = 18 if quality >= 1 else 8
	flames.lifetime = 0.9
	flames.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 5, 4))
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, 0.6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1.0))
	sc.add_point(Vector2(1, 0.2))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var grad := Gradient.new()
	grad.set_color(0, Color(4.0, 2.2, 0.8, 0.9))
	grad.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	flames.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Effects.textures().glow
	q.material = m
	flames.draw_pass_1 = q
	flames.position = p + Vector3(0, 0.95, 0)
	add_child(flames)
	var smoke := GPUParticles3D.new()
	smoke.amount = 10 if quality >= 1 else 5
	smoke.lifetime = 5.0
	smoke.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 14, 8))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ParticleProcessMaterial.new()
	sm.direction = Vector3.UP
	sm.spread = 10.0
	sm.initial_velocity_min = 0.8
	sm.initial_velocity_max = 1.3
	sm.gravity = Vector3(0.2, 0.15, 0.0)
	sm.scale_min = 0.8
	sm.scale_max = 1.2
	var ssc := Curve.new()
	ssc.add_point(Vector2(0, 0.4))
	ssc.add_point(Vector2(1, 1.8))
	var ssct := CurveTexture.new()
	ssct.curve = ssc
	sm.scale_curve = ssct
	var sg := Gradient.new()
	sg.set_color(0, Color(0.1, 0.09, 0.08, 0.0))
	sg.set_color(1, Color(0.4, 0.4, 0.4, 0.0))
	sg.add_point(0.15, Color(0.12, 0.11, 0.1, 0.6))
	var sgt := GradientTexture1D.new()
	sgt.gradient = sg
	sm.color_ramp = sgt
	smoke.process_material = sm
	var sq := QuadMesh.new()
	sq.size = Vector2(1.2, 1.2)
	sq.material = _smoke_mat(Color.WHITE)
	smoke.draw_pass_1 = sq
	smoke.position = p + Vector3(0, 1.3, 0)
	add_child(smoke)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.22)
	l.light_energy = 1.6
	l.omni_range = 7.0
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 40.0
	l.distance_fade_length = 10.0
	l.position = p + Vector3(0, 1.4, 0)
	add_child(l)
	fires.append({"l": l, "e": 1.6, "ph": rng.randf() * 10.0})


func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for f in fires:
		var ph: float = f.ph
		(f.l as OmniLight3D).light_energy = f.e * (0.75 + 0.15 * sin(t * 13.0 + ph) + 0.1 * sin(t * 31.0 + ph * 2.0))
	# gunfire / explosions near the roost startle the birds
	var fx: Effects = game.fx if game else null
	if fx and fx.noise_t > _noise_seen:
		_noise_seen = fx.noise_t
		if Vector2(fx.noise_pos.x - roost.x, fx.noise_pos.z - roost.z).length() < 45.0:
			for b in birds:
				b.panic = rng.randf_range(4.0, 7.0)
	for b in birds:
		var panic: float = b.panic
		b.panic = maxf(0.0, panic - dt)
		var k := clampf(panic / 3.0, 0.0, 1.0)
		b.a += b.spd * dt * (1.0 + k * 1.6)
		var r: float = b.r + k * 10.0
		var h: float = b.h + k * 9.0 + sin(t * 0.4 + b.ph) * 1.2
		var pos := roost + Vector3(cos(b.a) * r, h, sin(b.a) * r)
		var n: Node3D = b.n
		var tangent := Vector3(-sin(b.a), 0, cos(b.a)) * signf(b.spd)
		n.global_position = n.global_position.lerp(pos, minf(1.0, dt * 3.0)) if n.global_position != Vector3.ZERO else pos
		n.look_at(n.global_position + tangent, Vector3.UP)
		n.rotation.z = -0.35 * signf(b.spd)                 # bank into the turn
		# flap: glide mostly, flap in bursts (constantly when panicking)
		var flap_on := k > 0.0 or sin(t * 0.7 + b.ph) > 0.2
		var flap := sin(t * (18.0 if k > 0.0 else 11.0) + b.ph) * (0.9 if flap_on else 0.08)
		(b.wl as Node3D).rotation.z = flap
		(b.wr as Node3D).rotation.z = -flap
