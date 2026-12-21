class_name WeaponModel
extends RefCounted
## Procedural weapon meshes. Built pointing down -Z with the grip at the origin.
## If res://assets/weapons/<id>.glb (or .gltf) exists it is used instead — see README.
## Returned node has metadata: "muzzle" (Node3D), "mag" (Node3D or null), "eject" (Node3D).

static var _gm: StandardMaterial3D
static var _poly: StandardMaterial3D
static var _tan: StandardMaterial3D
static var _olive: StandardMaterial3D
static var _wood: StandardMaterial3D
static var _glass: StandardMaterial3D
static var _red: StandardMaterial3D


static func _mats() -> void:
	if _gm:
		return
	_gm = Mat.pbr("painted_metal", Color(0.11, 0.115, 0.12), 0.5, 0.75)
	_poly = Mat.pbr("fabric", Color(0.09, 0.09, 0.095), 0.85, 0.0, 3.0)
	_tan = Mat.pbr("fabric", Color(0.45, 0.39, 0.29), 0.8, 0.0, 3.0)
	_olive = Mat.pbr("painted_metal", Color(0.25, 0.27, 0.19), 0.7, 0.3)
	_wood = Mat.pbr("planks", Color(0.75, 0.6, 0.5), 0.6, 0.0, 0.5)
	_glass = Mat.solid(Color(0.05, 0.15, 0.2), 0.05, 1.0)
	_red = Mat.emissive(Color(1, 0.1, 0.05), 6.0)


static func _box(p: Node3D, m: Material, s: Vector3, pos: Vector3, rx := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation.x = rx
	p.add_child(mi)
	return mi


static func _cyl(p: Node3D, m: Material, r: float, length: float, pos: Vector3, seg := 14) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation.x = PI / 2
	p.add_child(mi)
	return mi


static func build(id: String) -> Node3D:
	_mats()
	var custom := _custom(id)
	if custom:
		return custom
	var g := Node3D.new()
	g.name = id
	var muzzle := Node3D.new()
	var eject := Node3D.new()
	var mag: Node3D = null
	match id:
		"pistol":
			var model := _gltf("res://assets/props/service_pistol/service_pistol.gltf")
			if model:
				# Poly Haven service pistol: the file holds two variants side by side plus loose parts.
				# Keep the wood-grip variant (*_b, offset +0.15 m in Y), barrel along +X.
				for c in model.get_children():
					var n := String(c.name)
					if not n.ends_with("_b") and n != "service_pistol_magazine_loaded":
						c.queue_free()
				var mg: Node3D = model.get_node_or_null("service_pistol_magazine_loaded")
				if mg:
					mg.position = Vector3(-0.012, 0.142, 0)
					mg.rotation.z = 0.22
					mag = mg
				model.rotation.y = PI / 2
				model.position = Vector3(0, -0.15, 0.0)
				g.add_child(model)
				muzzle.position = Vector3(0, 0.062, -0.18)
			else:
				_box(g, _gm, Vector3(0.034, 0.036, 0.2), Vector3(0, 0.055, -0.06))
				_box(g, _poly, Vector3(0.032, 0.03, 0.17), Vector3(0, 0.026, -0.05))
				_box(g, _poly, Vector3(0.03, 0.11, 0.045), Vector3(0, -0.03, 0.02), 0.25)
				muzzle.position = Vector3(0, 0.055, -0.17)
			mag = Node3D.new()
			eject.position = Vector3(0.02, 0.06, -0.03)
		"smg":
			_box(g, _poly, Vector3(0.05, 0.07, 0.34), Vector3(0, 0.04, -0.1))
			_cyl(g, _gm, 0.014, 0.12, Vector3(0, 0.05, -0.32))
			_box(g, _poly, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.04, 0.0), 0.2)
			_box(g, _gm, Vector3(0.02, 0.02, 0.24), Vector3(0, 0.085, -0.12))
			_box(g, _poly, Vector3(0.04, 0.05, 0.18), Vector3(0, 0.03, 0.17))
			_box(g, _gm, Vector3(0.03, 0.035, 0.05), Vector3(0, 0.11, -0.05))
			_box(g, _glass, Vector3(0.022, 0.022, 0.005), Vector3(0, 0.11, -0.076))
			mag = _box(g, _gm, Vector3(0.026, 0.16, 0.035), Vector3(0, -0.06, -0.12), 0.05)
			muzzle.position = Vector3(0, 0.05, -0.39)
			eject.position = Vector3(0.03, 0.06, -0.06)
		"shotgun":
			_box(g, _gm, Vector3(0.05, 0.07, 0.3), Vector3(0, 0.04, -0.05))
			_cyl(g, _gm, 0.016, 0.6, Vector3(0, 0.065, -0.45))
			_cyl(g, _gm, 0.014, 0.5, Vector3(0, 0.032, -0.42))
			var pump := _box(g, _poly, Vector3(0.055, 0.05, 0.18), Vector3(0, 0.032, -0.4))
			g.set_meta("pump", pump)
			_box(g, _poly, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.04, 0.05), 0.2)
			_box(g, _wood, Vector3(0.045, 0.08, 0.3), Vector3(0, 0.0, 0.25))
			muzzle.position = Vector3(0, 0.065, -0.76)
			eject.position = Vector3(0.03, 0.06, -0.08)
		"ar", "dmr":
			var furn := _tan if id == "dmr" else _poly
			_box(g, _gm, Vector3(0.05, 0.065, 0.3), Vector3(0, 0.045, -0.06))
			_box(g, furn, Vector3(0.055, 0.06, 0.26), Vector3(0, 0.045, -0.33))
			_cyl(g, _gm, 0.012, 0.36 if id == "dmr" else 0.2, Vector3(0, 0.05, -0.6 if id == "dmr" else -0.54))
			_box(g, _gm, Vector3(0.024, 0.02, 0.06), Vector3(0, 0.05, -0.78 if id == "dmr" else -0.64))
			_box(g, furn, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.03, 0.03), 0.25)
			_box(g, furn, Vector3(0.045, 0.08, 0.22), Vector3(0, 0.03, 0.2))
			_box(g, _gm, Vector3(0.022, 0.012, 0.36), Vector3(0, 0.083, -0.15))
			if id == "dmr":
				_cyl(g, _gm, 0.024, 0.28, Vector3(0, 0.12, -0.1), 18)
				_cyl(g, _gm, 0.03, 0.06, Vector3(0, 0.12, -0.27), 18)
				_cyl(g, _gm, 0.028, 0.05, Vector3(0, 0.12, 0.05), 18)
				_box(g, _gm, Vector3(0.02, 0.04, 0.02), Vector3(0, 0.098, -0.18))
				_box(g, _gm, Vector3(0.02, 0.04, 0.02), Vector3(0, 0.098, -0.03))
				mag = _box(g, _gm, Vector3(0.03, 0.09, 0.07), Vector3(0, -0.03, -0.1))
				muzzle.position = Vector3(0, 0.05, -0.82)
			else:
				_box(g, _gm, Vector3(0.04, 0.045, 0.07), Vector3(0, 0.11, -0.06))
				_box(g, _glass, Vector3(0.028, 0.028, 0.004), Vector3(0, 0.115, -0.096))
				_box(g, _red, Vector3(0.004, 0.004, 0.002), Vector3(0, 0.118, -0.03))
				mag = _box(g, _gm, Vector3(0.028, 0.15, 0.06), Vector3(0, -0.06, -0.1), 0.18)
				muzzle.position = Vector3(0, 0.05, -0.68)
			eject.position = Vector3(0.03, 0.06, -0.05)
		"lmg":
			_box(g, _gm, Vector3(0.07, 0.1, 0.4), Vector3(0, 0.05, -0.05))
			_box(g, _poly, Vector3(0.07, 0.07, 0.25), Vector3(0, 0.04, -0.38))
			_cyl(g, _gm, 0.016, 0.42, Vector3(0, 0.055, -0.68))
			mag = _box(g, _olive, Vector3(0.12, 0.12, 0.13), Vector3(0.0, -0.06, -0.1))
			_box(g, _poly, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.04, 0.12), 0.25)
			_box(g, _poly, Vector3(0.05, 0.1, 0.24), Vector3(0, 0.03, 0.3))
			_box(g, _gm, Vector3(0.012, 0.18, 0.012), Vector3(0.02, -0.05, -0.62))
			_box(g, _gm, Vector3(0.012, 0.18, 0.012), Vector3(-0.02, -0.05, -0.62))
			_box(g, _gm, Vector3(0.04, 0.045, 0.07), Vector3(0, 0.13, -0.06))
			muzzle.position = Vector3(0, 0.055, -0.9)
			eject.position = Vector3(0.04, 0.06, -0.05)
		"launcher":
			_cyl(g, _olive, 0.055, 1.0, Vector3(0, 0.08, -0.15), 18)
			_cyl(g, _gm, 0.06, 0.06, Vector3(0, 0.08, -0.65), 18)
			_cyl(g, _gm, 0.06, 0.06, Vector3(0, 0.08, 0.35), 18)
			_box(g, _poly, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.02, 0.0), 0.2)
			_box(g, _poly, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.02, -0.3))
			_box(g, _gm, Vector3(0.04, 0.06, 0.1), Vector3(-0.07, 0.12, -0.1))
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.05
			cm.height = 0.16
			cone.mesh = cm
			cone.material_override = _olive
			cone.rotation.x = -PI / 2
			cone.position = Vector3(0, 0.08, -0.72)
			g.add_child(cone)
			mag = cone
			muzzle.position = Vector3(0, 0.08, -0.7)
			eject.position = Vector3(0, 0.08, 0.4)
		"knife":
			_box(g, Mat.solid(Color(0.1, 0.09, 0.08), 0.8), Vector3(0.025, 0.03, 0.12), Vector3.ZERO)
			_box(g, Mat.solid(Color(0.6, 0.6, 0.62), 0.25, 1.0), Vector3(0.006, 0.035, 0.18), Vector3(0, 0.004, -0.15))
		"designator":
			_box(g, _poly, Vector3(0.12, 0.08, 0.16), Vector3(0, 0.04, -0.05))
			_cyl(g, _gm, 0.03, 0.08, Vector3(0.03, 0.05, -0.16))
			_cyl(g, _gm, 0.03, 0.08, Vector3(-0.03, 0.05, -0.16))
			_box(g, _red, Vector3(0.01, 0.01, 0.01), Vector3(0.045, 0.085, -0.02))
			muzzle.position = Vector3(0, 0.05, -0.2)
	g.add_child(muzzle)
	g.add_child(eject)
	g.set_meta("muzzle", muzzle)
	g.set_meta("eject", eject)
	g.set_meta("mag", mag)
	g.set_meta("grip_r", Vector3.ZERO)
	if mag:
		g.set_meta("mag_pos", mag.position)
	return g


static func _gltf(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate()


## Custom weapon model: res://assets/weapons/<id>.glb|.gltf (made by tools/convert_weapons.py, or your own).
## Convention: barrel down -Z, +Y up, metres, origin on the sight line above the grip.
## Optional child nodes: Muzzle, Mag, Eject, GripR, GripL. Materials named gun_metal / gun_polymer / gun_wood
## are replaced with the game's PBR gun materials.
static var _gun_mats := {}
static var _reticle: ImageTexture


## EOTech-style holographic reticle: 65 MOA ring with a centre dot.
static func _reticle_tex() -> ImageTexture:
	if _reticle:
		return _reticle
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5).length()
			var a := 0.0
			a = max(a, clamp(1.0 - abs(d - 52.0) / 3.0, 0.0, 1.0))
			a = max(a, clamp(1.0 - d / 4.0, 0.0, 1.0))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_reticle = ImageTexture.create_from_image(img)
	return _reticle

## Gun finishes. The converted models are low-poly with flat faces, so they get clean finishes with only a
## faint stipple in the normals (a strong normal map makes flat faces look crumpled) and roughness variation
## so highlights break up along the receiver.
static func _gun_mat(kind: String) -> StandardMaterial3D:
	if _gun_mats.has(kind):
		return _gun_mats[kind]
	var m := StandardMaterial3D.new()
	var pm := "res://assets/textures/painted_metal/"
	match kind:
		"gun_polymer":
			m.albedo_color = Color(0.068, 0.068, 0.072)
			m.roughness = 0.68
			m.metallic = 0.0
			m.normal_enabled = true
			m.normal_texture = load(pm + "normal.jpg")
			m.normal_scale = 0.12
			m.uv1_scale = Vector3.ONE * 9.0
		"gun_wood":
			m = Mat.pbr("planks", Color(0.78, 0.56, 0.4), 0.5).duplicate()
			m.normal_scale = 0.35
			m.uv1_scale = Vector3.ONE * 2.0
		"gun_sight":
			m.albedo_color = Color(0.05, 0.05, 0.05)
			m.roughness = 0.5
			m.metallic = 0.5
		_:
			# parkerised / anodised steel: dark, a little metallic, satin
			m.albedo_color = Color(0.055, 0.057, 0.062)
			m.metallic = 0.72
			m.roughness = 0.4
			m.roughness_texture = load(pm + "roughness.jpg")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
			m.normal_enabled = true
			m.normal_texture = load(pm + "normal.jpg")
			m.normal_scale = 0.08
			m.uv1_scale = Vector3.ONE * 3.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_gun_mats[kind] = m
	return m


## Where the front sight really is, from the model's own geometry, for guns aimed over iron sights.
## Slices every triangle with the gun's centre plane (x = 0), takes the highest point in the front-sight zone
## as the front sight, and works out how far the gun must tilt nose-up so that nothing between the eye and
## the front sight (rear sight, hammer, top cover, carry handle) pokes above the line of sight.
## Returns {"front": Vector3, "tilt": float} in gun space, or {} for guns without irons. Cached per id.
## Optics on guns with iron sights sit this far above the irons (a riser mount), so the irons stay visible below.
const OPTIC_RISE := 0.03
const IRONS := {"pistol": [0.84, 1.0], "m9": [0.84, 1.0], "m1911": [0.84, 1.0], "ak47": [0.78, 0.96], "mosin": [0.88, 1.0],
	"l85": [0.55, 0.9], "g3a3": [0.8, 0.96], "mg250": [0.72, 0.95], "lmg": [0.8, 1.0], "shotgun": [0.88, 1.0]}
static var _calib := {}

static func sight_calib(id: String, gun: Node3D, eye_relief: float) -> Dictionary:
	var key := "%s:%.3f" % [id, eye_relief]
	if _calib.has(key):
		return _calib[key]
	var out := {}
	if IRONS.has(id) and gun.has_meta("custom"):
		var pts := PackedVector3Array()
		var zmin := INF
		var zmax := -INF
		for n in gun.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.is_in_group("att"):
				continue
			var xf := mi.transform
			var par := mi.get_parent()
			while par and par != gun:
				xf = (par as Node3D).transform * xf
				par = par.get_parent()
			for si in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(si)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var w := PackedVector3Array()
				w.resize(v.size())
				for i in v.size():
					w[i] = xf * v[i]
					zmin = min(zmin, w[i].z)
					zmax = max(zmax, w[i].z)
				var tri := idx.size() if idx.size() > 0 else w.size()
				for t in range(0, tri, 3):
					var a: Vector3 = w[idx[t] if idx.size() > 0 else t]
					var b: Vector3 = w[idx[t + 1] if idx.size() > 0 else t + 1]
					var c: Vector3 = w[idx[t + 2] if idx.size() > 0 else t + 2]
					for e in [[a, b], [b, c], [c, a]]:
						var p: Vector3 = e[0]
						var q: Vector3 = e[1]
						if abs(p.x) < 0.0005:
							pts.append(p)
						elif p.x * q.x < 0.0:
							pts.append(p.lerp(q, p.x / (p.x - q.x)))
		if pts.size() > 0:
			var r: Array = IRONS[id]
			var length := zmax - zmin
			var z_front: float = zmax - float(r[1]) * length      # zone along the gun, 0 = butt, 1 = muzzle
			var z_back: float = zmax - float(r[0]) * length
			var front := Vector3(0, -INF, 0)
			for p in pts:
				if p.z >= z_front and p.z <= z_back and p.y > front.y:
					front = p
			# tilt: every point between the front sight and the eye must stay below the line through the front sight
			var tilt := 0.0
			for p in pts:
				if p.z > front.z + 0.01 and p.z < eye_relief - 0.03:
					tilt = max(tilt, (p.y - front.y) / (p.z - front.z))
			out = {"front": Vector3(0, front.y, front.z), "tilt": atan(min(tilt, 0.12))}
	_calib[key] = out
	return out


static func _custom(id: String) -> Node3D:
	for ext in ["glb", "gltf"]:
		var path := "res://assets/weapons/%s.%s" % [id, ext]
		if not ResourceLoader.exists(path):
			continue
		var root := Node3D.new()
		root.name = id
		var model := _gltf(path)
		root.add_child(model)
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for i in m.mesh.get_surface_count():
				var mat := m.mesh.surface_get_material(i)
				if mat and String(mat.resource_name).begins_with("gun_"):
					m.set_surface_override_material(i, _gun_mat(String(mat.resource_name).get_slice(".", 0)))
		var muzzle: Node3D = model.find_child("Muzzle", true, false)
		if muzzle == null:
			muzzle = Node3D.new()
			muzzle.position = Vector3(0, -0.03, -0.6)
			root.add_child(muzzle)
		var eject: Node3D = model.find_child("Eject", true, false)
		if eject == null:
			eject = Node3D.new()
			eject.position = Vector3(0.03, -0.02, -0.05)
			root.add_child(eject)
		var mag: Node3D = model.find_child("Mag", true, false)
		var gr: Node3D = model.find_child("GripR", true, false)
		var gl: Node3D = model.find_child("GripL", true, false)
		var ret: Node3D = model.find_child("Reticle", true, false)
		if ret:
			var dot := Sprite3D.new()
			dot.texture = _reticle_tex()
			dot.pixel_size = 0.00012
			dot.shaded = false
			dot.modulate = Color(3.0, 0.25, 0.15)
			dot.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
			dot.visible = false
			ret.add_child(dot)
			root.set_meta("reticle", dot)
		root.set_meta("muzzle", muzzle)
		root.set_meta("eject", eject)
		root.set_meta("mag", mag)
		root.set_meta("custom", true)
		root.set_meta("grip_r", gr.position if gr else Vector3(0, -0.08, 0))
		root.set_meta("grip_l", gl.position if gl else Vector3(0, -0.05, -0.3))
		if mag:
			root.set_meta("mag_pos", mag.position)
		return root
	return null


# ============================================================================ attachments
## Adds attachment meshes to a weapon node built by build(). Optics are centred on the sight line
## (y = 0 for converted models), so aiming down sights through them lines up exactly.
static func add_attachments(gun: Node3D, weapon: String, atts: Dictionary) -> void:
	if atts.is_empty():
		return
	_mats()
	var metal := _gun_mat("gun_metal")
	var poly := _gun_mat("gun_polymer")
	var custom := gun.has_meta("custom")
	var pistol: bool = Defs.WEAPONS.get(weapon, {}).get("pistol", false) or weapon == "pistol"
	var muzzle: Node3D = gun.get_meta("muzzle")
	var grip_l: Vector3 = gun.get_meta("grip_l", Vector3(0, -0.04, -0.3))
	var sight_y := (OPTIC_RISE if IRONS.has(weapon) else 0.0) if custom else 0.11
	var optic_z := -0.05 if pistol else -0.1
	for slot in atts:
		var id: String = atts[slot]
		var a := Node3D.new()
		a.name = "Att_" + slot
		gun.add_child(a)
		match id:
			"reddot":
				a.position = Vector3(0, sight_y, optic_z)
				_tube_z(a, metal, 0.017, 0.0025, 0.045, Vector3.ZERO)
				_box(a, metal, Vector3(0.022, 0.012 + (OPTIC_RISE if IRONS.has(weapon) else 0.0), 0.04), Vector3(0, -0.022 - (OPTIC_RISE * 0.5 if IRONS.has(weapon) else 0.0), 0))
				_box(a, metal, Vector3(0.008, 0.006, 0.012), Vector3(0.019, 0.0, 0.006))
				_lens(a, 0.015, Vector3(0, 0, -0.02))
				var rd := Sprite3D.new()
				rd.texture = _dot_tex()
				rd.pixel_size = 0.00004
				rd.shaded = false
				rd.no_depth_test = true
				rd.render_priority = 10
				rd.modulate = Color(4.0, 0.3, 0.15)
				rd.position = Vector3(0, 0, -0.018)
				a.add_child(rd)
			"holo":
				a.position = Vector3(0, sight_y, optic_z)
				_box(a, poly, Vector3(0.042, 0.016, 0.085), Vector3(0, -0.03, 0.01))
				if IRONS.has(weapon):
					_box(a, metal, Vector3(0.026, OPTIC_RISE, 0.06), Vector3(0, -0.038 - OPTIC_RISE * 0.5, 0.01))
				for x in [-0.019, 0.019]:
					_box(a, poly, Vector3(0.006, 0.042, 0.03), Vector3(x, -0.004, -0.02))
				_box(a, poly, Vector3(0.044, 0.006, 0.03), Vector3(0, 0.018, -0.02))
				_lens(a, 0.018, Vector3(0, 0, -0.02))
				var r := Sprite3D.new()
				r.texture = _reticle_tex()
				r.pixel_size = 0.00012
				r.shaded = false
				r.modulate = Color(3.0, 0.25, 0.15)
				r.position = Vector3(0, 0, -0.025)
				a.add_child(r)
			"acog":
				a.position = Vector3(0, sight_y, optic_z + 0.02)
				_cyl_z(a, metal, 0.019, 0.12, Vector3.ZERO)
				_cyl_z(a, metal, 0.023, 0.03, Vector3(0, 0, -0.07))
				_cyl_z(a, metal, 0.02, 0.02, Vector3(0, 0, 0.065))
				_box(a, metal, Vector3(0.03, 0.03, 0.08), Vector3(0, -0.03, 0))
				_lens(a, 0.02, Vector3(0, 0, -0.086))
			"sniper_scope":
				a.position = Vector3(0, sight_y, optic_z + 0.03)
				_cyl_z(a, metal, 0.015, 0.26, Vector3.ZERO)
				_cyl_z(a, metal, 0.025, 0.07, Vector3(0, 0, -0.15))
				_cyl_z(a, metal, 0.02, 0.05, Vector3(0, 0, 0.14))
				_box(a, metal, Vector3(0.02, 0.022, 0.02), Vector3(0, 0.02, 0))
				_box(a, metal, Vector3(0.022, 0.02, 0.02), Vector3(0.02, 0, 0))
				for z in [-0.06, 0.07]:
					_box(a, metal, Vector3(0.026, 0.035, 0.018), Vector3(0, -0.028, z))
				_lens(a, 0.024, Vector3(0, 0, -0.186))
			"suppressor":
				var len := 0.12 if pistol else 0.17
				a.position = muzzle.position + Vector3(0, 0, -len * 0.5)
				_cyl_z(a, metal, 0.017 if pistol else 0.02, len, Vector3.ZERO)
				_cyl_z(a, metal, 0.012, 0.01, Vector3(0, 0, -len * 0.5))
				muzzle.position += Vector3(0, 0, -len)
			"compensator":
				a.position = muzzle.position + Vector3(0, 0, -0.025)
				_cyl_z(a, metal, 0.016, 0.05, Vector3.ZERO)
				for k in 3:
					_box(a, _gun_mat("gun_polymer"), Vector3(0.034, 0.004, 0.006), Vector3(0, 0.0, -0.015 + k * 0.012))
				muzzle.position += Vector3(0, 0, -0.05)
			"foregrip":
				a.position = grip_l + Vector3(0, -0.055, 0)
				var c := MeshInstance3D.new()
				var cm := CapsuleMesh.new()
				cm.radius = 0.017
				cm.height = 0.1
				c.mesh = cm
				c.material_override = poly
				a.add_child(c)
				gun.set_meta("grip_l", grip_l + Vector3(0, -0.07, 0.01))
			"laser":
				var lp: Vector3 = (muzzle.position + Vector3(0.0, -0.035, 0.12)) if pistol else (grip_l + Vector3(0.028, 0.0, -0.04))
				a.position = lp
				_box(a, poly, Vector3(0.024, 0.024, 0.06), Vector3.ZERO)
				_box(a, Mat.emissive(Color(1, 0.05, 0.02), 8.0), Vector3(0.008, 0.008, 0.002), Vector3(0, 0, -0.031))
			"ext_mag":
				var mag: Node3D = gun.get_meta("mag")
				if mag:
					mag.scale.y *= 1.45
					mag.position.y -= 0.03
					gun.set_meta("mag_pos", mag.position)
				else:
					_box(a, metal, Vector3(0.03, 0.07, 0.06), Vector3(0, -0.12, -0.06))
	for n in gun.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if String(n.get_parent().name).begins_with("Att_") or String(n.get_parent().get_parent().name).begins_with("Att_"):
			n.add_to_group("att")


## Open-ended tube along Z (a sight housing you can look through).
static func _tube_z(p: Node3D, m: Material, r: float, wall: float, length: float, pos: Vector3) -> void:
	var outer := CylinderMesh.new()
	outer.top_radius = r
	outer.bottom_radius = r
	outer.height = length
	outer.radial_segments = 20
	outer.rings = 1
	outer.cap_top = false
	outer.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = outer
	var mm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mm
	mi.rotation.x = PI / 2
	mi.position = pos
	p.add_child(mi)
	# a thin rim ring at each end so the edge reads as solid
	for z in [-length * 0.5, length * 0.5]:
		var t := TorusMesh.new()
		t.inner_radius = r - wall
		t.outer_radius = r
		t.rings = 20
		t.ring_segments = 6
		var ri := MeshInstance3D.new()
		ri.mesh = t
		ri.material_override = m
		ri.rotation.x = PI / 2
		ri.position = pos + Vector3(0, 0, z)
		p.add_child(ri)


static var _dot_t: ImageTexture

## Red-dot reticle: a 2 MOA dot with a soft bloom.
static func _dot_tex() -> ImageTexture:
	if _dot_t:
		return _dot_t
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5).length()
			var a: float = clamp(1.0 - (d - 3.0) / 2.0, 0.0, 1.0) + 0.35 * exp(-d * d / 60.0)
			img.set_pixel(x, y, Color(1, 1, 1, clamp(a, 0.0, 1.0)))
	_dot_t = ImageTexture.create_from_image(img)
	return _dot_t


static func _cyl_z(p: Node3D, m: Material, r: float, length: float, pos: Vector3) -> MeshInstance3D:
	var mi := _cyl(p, m, r, length, pos, 20)
	return mi


static func _lens(p: Node3D, r: float, pos: Vector3) -> void:
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.3, 0.45, 0.5, 0.18)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.metallic = 0.9
	g.roughness = 0.02
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.002
	mi.mesh = cm
	mi.material_override = g
	mi.rotation.x = PI / 2
	mi.position = pos
	p.add_child(mi)


static func _dot(p: Node3D, r: float, pos: Vector3) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = Mat.emissive(Color(1.0, 0.08, 0.04), 10.0)
	mi.position = pos
	p.add_child(mi)
