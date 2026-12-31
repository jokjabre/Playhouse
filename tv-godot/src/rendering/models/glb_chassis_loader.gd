class_name GlbChassisLoader extends RefCounted
## Loads a preprocessed, texture-free .glb chassis mesh into a single-surface ArrayMesh
## containing only VERTEX, NORMAL, TEX_UV, TEX_UV2, COLOR, and INDEX so it plugs
## straight into CarChassisCatalog and CarMeshBuilder's MultiMesh pipeline.


class LoadedChassisAsset extends RefCounted:
	var mesh: ArrayMesh = null
	var albedo_tex: Texture2D = null
	var strobe_mask_tex: Texture2D = null
	var has_integrated_strobes: bool = false
	var wheel_mesh: ArrayMesh = null
	var wheel_albedo_tex: Texture2D = null


static func load_chassis_mesh(res_path: String) -> ArrayMesh:
	var asset := load_chassis_asset(res_path)
	return asset.mesh if asset != null else null


static func load_chassis_asset(res_path: String) -> LoadedChassisAsset:
	if res_path.is_empty():
		return null

	var root_node: Node = null
	var direct_mesh: Mesh = null

	# 1. Primary path: load Godot's imported resource (works inside exported PCKs).
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is PackedScene:
			root_node = (res as PackedScene).instantiate()
		elif res is Mesh:
			direct_mesh = res as Mesh

	# 2. Fallback path: parse loose unimported .glb bytes on disk.
	if root_node == null and direct_mesh == null and FileAccess.file_exists(res_path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(res_path)
		if not bytes.is_empty():
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var err: Error = doc.append_from_buffer(bytes, "", state)
			if err == OK:
				root_node = doc.generate_scene(state)
			else:
				push_warning("GlbChassisLoader: failed to parse %s (err=%d)" % [res_path, err])

	if root_node == null and direct_mesh == null:
		push_warning("GlbChassisLoader: missing or unreadable model at %s" % res_path)
		return null

	var out_verts := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var out_uvs := PackedVector2Array()
	var out_uv2s := PackedVector2Array()
	var out_colors := PackedColorArray()
	var out_indices := PackedInt32Array()
	var tex_out := {"albedo": null, "strobe": null}

	var w_verts := PackedVector3Array()
	var w_normals := PackedVector3Array()
	var w_uvs := PackedVector2Array()
	var w_uv2s := PackedVector2Array()
	var w_colors := PackedColorArray()
	var w_indices := PackedInt32Array()
	var w_tex_out := {"albedo": null, "strobe": null}

	if direct_mesh != null:
		_append_mesh(
			direct_mesh,
			Transform3D.IDENTITY,
			null,
			tex_out,
			out_verts,
			out_normals,
			out_uvs,
			out_uv2s,
			out_colors,
			out_indices
		)
	else:
		_collect_node_meshes(
			root_node,
			Transform3D.IDENTITY,
			tex_out,
			out_verts,
			out_normals,
			out_uvs,
			out_uv2s,
			out_colors,
			out_indices,
			w_tex_out,
			w_verts,
			w_normals,
			w_uvs,
			w_uv2s,
			w_colors,
			w_indices
		)
		root_node.free()

	if out_verts.is_empty() or out_indices.is_empty():
		push_warning("GlbChassisLoader: no geometry extracted from %s" % res_path)
		return null

	var has_strobe_verts: bool = false
	for i in range(out_uv2s.size()):
		if out_uv2s[i].x >= 6.5:
			has_strobe_verts = true
			break

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = out_normals
	arrays[Mesh.ARRAY_TEX_UV] = out_uvs
	arrays[Mesh.ARRAY_TEX_UV2] = out_uv2s
	arrays[Mesh.ARRAY_COLOR] = out_colors
	arrays[Mesh.ARRAY_INDEX] = out_indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var asset := LoadedChassisAsset.new()
	asset.mesh = mesh
	asset.albedo_tex = tex_out["albedo"] as Texture2D
	asset.strobe_mask_tex = tex_out["strobe"] as Texture2D
	asset.has_integrated_strobes = (asset.strobe_mask_tex != null) or has_strobe_verts

	if not w_verts.is_empty() and not w_indices.is_empty():
		var w_arrays: Array = []
		w_arrays.resize(Mesh.ARRAY_MAX)
		w_arrays[Mesh.ARRAY_VERTEX] = w_verts
		w_arrays[Mesh.ARRAY_NORMAL] = w_normals
		w_arrays[Mesh.ARRAY_TEX_UV] = w_uvs
		w_arrays[Mesh.ARRAY_TEX_UV2] = w_uv2s
		w_arrays[Mesh.ARRAY_COLOR] = w_colors
		w_arrays[Mesh.ARRAY_INDEX] = w_indices
		var w_mesh := ArrayMesh.new()
		w_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w_arrays)
		asset.wheel_mesh = w_mesh
		asset.wheel_albedo_tex = w_tex_out["albedo"] as Texture2D

	return asset


static func _collect_node_meshes(
	node: Node,
	parent_xform: Transform3D,
	tex_out: Dictionary,
	out_verts: PackedVector3Array,
	out_normals: PackedVector3Array,
	out_uvs: PackedVector2Array,
	out_uv2s: PackedVector2Array,
	out_colors: PackedColorArray,
	out_indices: PackedInt32Array,
	w_tex_out: Dictionary = {},
	w_verts: PackedVector3Array = PackedVector3Array(),
	w_normals: PackedVector3Array = PackedVector3Array(),
	w_uvs: PackedVector2Array = PackedVector2Array(),
	w_uv2s: PackedVector2Array = PackedVector2Array(),
	w_colors: PackedColorArray = PackedColorArray(),
	w_indices: PackedInt32Array = PackedInt32Array(),
	in_wheel: bool = false
) -> void:
	var is_wheel_node: bool = in_wheel or node.name.to_lower() == "wheel"
	var local_xform: Transform3D = Transform3D.IDENTITY if (not in_wheel and is_wheel_node) else parent_xform
	if (not is_wheel_node or in_wheel) and node is Node3D:
		local_xform = local_xform * (node as Node3D).transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			if is_wheel_node:
				_append_mesh(
					mi.mesh,
					local_xform,
					mi,
					w_tex_out,
					w_verts,
					w_normals,
					w_uvs,
					w_uv2s,
					w_colors,
					w_indices
				)
			else:
				_append_mesh(
					mi.mesh,
					local_xform,
					mi,
					tex_out,
					out_verts,
					out_normals,
					out_uvs,
					out_uv2s,
					out_colors,
					out_indices
				)

	for child in node.get_children():
		_collect_node_meshes(
			child,
			local_xform,
			tex_out,
			out_verts,
			out_normals,
			out_uvs,
			out_uv2s,
			out_colors,
			out_indices,
			w_tex_out,
			w_verts,
			w_normals,
			w_uvs,
			w_uv2s,
			w_colors,
			w_indices,
			is_wheel_node
		)


static func _capture_surface_textures(mesh_inst: MeshInstance3D, mesh: Mesh, surf_idx: int, tex_out: Dictionary) -> void:
	var mat: Material = null
	if mesh_inst != null:
		mat = mesh_inst.get_surface_override_material(surf_idx)
	if mat == null:
		mat = mesh.surface_get_material(surf_idx)
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		if tex_out["albedo"] == null and bm.albedo_texture != null:
			tex_out["albedo"] = bm.albedo_texture
		if tex_out["strobe"] == null and bm.emission_texture != null:
			tex_out["strobe"] = bm.emission_texture


static func _append_mesh(
	mesh: Mesh,
	xform: Transform3D,
	mesh_inst: MeshInstance3D,
	tex_out: Dictionary,
	out_verts: PackedVector3Array,
	out_normals: PackedVector3Array,
	out_uvs: PackedVector2Array,
	out_uv2s: PackedVector2Array,
	out_colors: PackedColorArray,
	out_indices: PackedInt32Array
) -> void:
	var normal_basis: Basis = xform.basis.inverse().transposed()
	for surf_idx in range(mesh.get_surface_count()):
		_capture_surface_textures(mesh_inst, mesh, surf_idx, tex_out)
		var arr: Array = mesh.surface_get_arrays(surf_idx)
		if arr.is_empty():
			continue
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var v_count: int = verts.size()
		var base_offset: int = out_verts.size()
		var norms: Variant = arr[Mesh.ARRAY_NORMAL]
		var uvs: Variant = arr[Mesh.ARRAY_TEX_UV]
		var uv2s: Variant = arr[Mesh.ARRAY_TEX_UV2]
		var cols: Variant = arr[Mesh.ARRAY_COLOR]
		var idxs: Variant = arr[Mesh.ARRAY_INDEX]

		for i in range(v_count):
			out_verts.append(xform * verts[i])
			if norms is PackedVector3Array and (norms as PackedVector3Array).size() == v_count:
				out_normals.append((normal_basis * (norms as PackedVector3Array)[i]).normalized())
			else:
				out_normals.append(Vector3.UP)
			if uvs is PackedVector2Array and (uvs as PackedVector2Array).size() == v_count:
				out_uvs.append((uvs as PackedVector2Array)[i])
			else:
				out_uvs.append(Vector2.ZERO)
			if uv2s is PackedVector2Array and (uv2s as PackedVector2Array).size() == v_count:
				out_uv2s.append((uv2s as PackedVector2Array)[i])
			else:
				out_uv2s.append(Vector2.ZERO)
			if cols is PackedColorArray and (cols as PackedColorArray).size() == v_count:
				out_colors.append((cols as PackedColorArray)[i])
			else:
				out_colors.append(Color.WHITE)

		if idxs is PackedInt32Array and not (idxs as PackedInt32Array).is_empty():
			var idx_arr := idxs as PackedInt32Array
			for k in range(idx_arr.size()):
				out_indices.append(base_offset + idx_arr[k])
		else:
			for k in range(v_count):
				out_indices.append(base_offset + k)
