class_name LowPoly
## Helpers for flat-shaded low-poly meshes and cached materials.

static var _mats := {}
static var _meshes := {}


static func mat(color: Color, glow := 0.0, metal := 0.0) -> StandardMaterial3D:
	var key := [color, glow, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.85 - metal * 0.5
		m.metallic = metal * 0.4
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


## Gives every triangle its own normal, which is what makes it look faceted.
static func flat(mesh: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(mesh, 0)
	st.deindex()
	var src := st.commit_to_arrays()
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, verts.size(), 3):
		var n := (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i])
		if n.length_squared() < 1e-12:
			continue
		n = n.normalized()
		for k in 3:
			out.set_normal(n)
			out.add_vertex(verts[i + k])
	return out.commit()


static func ball(segments := 10, rings := 6) -> ArrayMesh:
	var key := "ball%d_%d" % [segments, rings]
	if not _meshes.has(key):
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = segments
		s.rings = rings
		_meshes[key] = flat(s)
	return _meshes[key]


static func tube(top := 1.0, bottom := 1.0, sides := 8) -> ArrayMesh:
	var key := "tube%f_%f_%d" % [top, bottom, sides]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.top_radius = top
		c.bottom_radius = bottom
		c.height = 1.0
		c.radial_segments = sides
		c.rings = 1
		_meshes[key] = flat(c)
	return _meshes[key]


static func capsule(radius: float, height: float) -> ArrayMesh:
	var key := "cap%f_%f" % [radius, height]
	if not _meshes.has(key):
		var c := CapsuleMesh.new()
		c.radius = radius
		c.height = height
		c.radial_segments = 8
		c.rings = 3
		_meshes[key] = flat(c)
	return _meshes[key]


static func ring(inner: float, outer: float) -> ArrayMesh:
	var key := "ring%f_%f" % [inner, outer]
	if not _meshes.has(key):
		var t := TorusMesh.new()
		t.inner_radius = inner
		t.outer_radius = outer
		t.rings = 12
		t.ring_segments = 6
		_meshes[key] = flat(t)
	return _meshes[key]


static func cube() -> BoxMesh:
	if not _meshes.has("cube"):
		_meshes["cube"] = BoxMesh.new()
	return _meshes["cube"]


## Adds a mesh to a parent. `size` scales a unit mesh (radius for balls and tubes).
static func add(parent: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO,
		size := Vector3.ONE, rot_deg := Vector3.ZERO, glow := 0.0, metal := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat(color, glow, metal)
	m.position = pos
	m.rotation_degrees = rot_deg
	m.scale = size
	parent.add_child(m)
	return m
