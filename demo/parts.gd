extends RefCounted
## Small shared mesh library. All geometry is generated locally.

var materials := {}
var meshes := {}
var low_detail := OS.has_feature("web")


func paint(rgb: String, metal := 0.0, rough := 0.42, glow := 0.0) -> StandardMaterial3D:
	var key := [rgb, metal, rough, glow]
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(rgb)
		m.roughness = rough
		m.metallic = metal
		if glow > 0:
			m.emission_enabled = true
			m.emission = Color(rgb)
			m.emission_energy_multiplier = glow
		materials[key] = m
	return materials[key]


func instance(parent: Node3D, mesh: Mesh, position: Vector3, material: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = material
	item.position = position
	parent.add_child(item)
	return item


func oval(parent: Node3D, p: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	if not meshes.has("sphere"):
		var m := SphereMesh.new()
		m.height = 2.0
		m.radius = 1.0
		m.radial_segments = 18 if low_detail else 48
		m.rings = 10 if low_detail else 24
		meshes["sphere"] = m
	var part := instance(parent, meshes["sphere"], p, mat)
	part.scale = radii
	return part


func tube(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material,
		top_radius := -1.0) -> MeshInstance3D:
	if top_radius < 0:
		top_radius = r
	var length := (b - a).length()
	var key := ["tube", r, top_radius, length]
	if not meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top_radius
		m.bottom_radius = r
		m.height = length
		m.radial_segments = (48 if r > 0.5 else 14) if low_detail else (96 if r > 0.5 else 32)
		meshes[key] = m
	var part := instance(parent, meshes[key], (a + b) * 0.5, mat)
	part.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	return part


func ring(parent: Node3D, p: Vector3, r: float, width: float, mat: Material) -> MeshInstance3D:
	var key := ["ring", r, width]
	if not meshes.has(key):
		var m := TorusMesh.new()
		m.inner_radius = r - width
		m.outer_radius = r + width
		m.rings = (64 if r > 0.5 else 26) if low_detail else (128 if r > 0.5 else 64)
		m.ring_segments = 8
		meshes[key] = m
	return instance(parent, meshes[key], p, mat)


func block(parent: Node3D, p: Vector3, size: Vector3, bevel: float, mat: Material) -> MeshInstance3D:
	var key := ["block", size, bevel]
	if not meshes.has(key):
		if bevel < 0.0025:
			var box := BoxMesh.new()
			box.size = size
			meshes[key] = box
		else:
			meshes[key] = _rounded_box(size * 0.5, bevel)
	return instance(parent, meshes[key], p, mat)


## Subdivide just the edge bands. Project each vertex onto the Minkowski sum
## of an inner box and a sphere for consistent highlights around the corners.
func _rounded_box(half: Vector3, bevel: float) -> ArrayMesh:
	var r := clampf(bevel, 0.00001, half[half.min_axis_index()] * 0.999)
	var core := half - Vector3.ONE * r
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var N := 2 if low_detail else 5
	var count := 2 * (N + 1)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			for i in count:
				for j in count:
					var point := Vector3.ZERO
					point[axis] = half[axis] * side
					point[u] = (-half[u] + i * r / N if i <= N else
						core[u] + (i - N - 1) * r / N)
					point[v] = (-half[v] + j * r / N if j <= N else
						core[v] + (j - N - 1) * r / N)
					var nearest := point.clamp(-core, core)
					var normal := (point - nearest).normalized()
					var k := vertices.size()
					vertices.append(nearest + normal * r)
					normals.append(normal)
					if i > 0 and j > 0:
						var x := k - count if side > 0 else k - 1
						var y := k - 1 if side > 0 else k - count
						indices.append_array([k, y, k-count-1, k, k-count-1, x])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
