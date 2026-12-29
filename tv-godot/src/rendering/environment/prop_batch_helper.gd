class_name PropBatchHelper extends RefCounted
## Hybrid Procedural + Native .glb/.tscn Prop Pipeline & Batching Utility (F6).
## Provides cached asset loading, automatic `world_prop.gdshader` see-through injection,
## single-draw-call MultiMeshInstance3D extraction, merged static ArrayMesh builders,
## and standardized 0/1/2 RenderQualityProfile detail-tier toggling.

const WORLD_PROP_SHADER_PATH: String = "res://src/rendering/shaders/world_prop.gdshader"
const PROPS_ASSET_ROOT: String = "res://assets/props/"
const DETAIL_LOW: int = 0
const DETAIL_MEDIUM: int = 1
const DETAIL_HIGH: int = 2

static var _resource_cache: Dictionary[String, Resource] = {}
static var _world_prop_shader: Shader = null


static func clear_cache() -> void:
	_resource_cache.clear()


static func get_world_prop_shader() -> Shader:
	if _world_prop_shader == null:
		_world_prop_shader = load(WORLD_PROP_SHADER_PATH) as Shader
	return _world_prop_shader


static func load_prop_resource(resource_path: String) -> Resource:
	var clean_path: String = resource_path.strip_edges()
	if clean_path.is_empty():
		return null
	if _resource_cache.has(clean_path):
		return _resource_cache[clean_path]
	if not ResourceLoader.exists(clean_path):
		return null
	var res: Resource = ResourceLoader.load(clean_path)
	if res != null:
		_resource_cache[clean_path] = res
	return res


static func create_world_prop_material(
	albedo_color: Color = Color(1.0, 1.0, 1.0, 1.0),
	albedo_tex: Texture2D = null,
	use_vertex_color: bool = false,
	roughness_val: float = 0.65,
	metallic_val: float = 0.05,
	material_style: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = get_world_prop_shader()
	mat.set_shader_parameter(&"albedo_color", albedo_color)
	if albedo_tex != null:
		mat.set_shader_parameter(&"albedo_tex", albedo_tex)
		mat.set_shader_parameter(&"use_albedo_tex", 1.0)
	else:
		mat.set_shader_parameter(&"use_albedo_tex", 0.0)
	mat.set_shader_parameter(&"use_vertex_color", 1.0 if use_vertex_color else 0.0)
	mat.set_shader_parameter(&"roughness_val", clampf(roughness_val, 0.0, 1.0))
	mat.set_shader_parameter(&"metallic_val", clampf(metallic_val, 0.0, 1.0))
	mat.set_shader_parameter(&"material_style", material_style)
	mat.set_shader_parameter(&"u_prop_fade", 1.0)
	return mat


## Converts any StandardMaterial3D / ORMMaterial3D into a sightline-aware world_prop ShaderMaterial
## while preserving albedo color, albedo texture, vertex colors, roughness, and metallic.
static func convert_material_to_world_prop(
	src_mat: Material,
	fallback_roughness: float = 0.65,
	fallback_metallic: float = 0.05
) -> ShaderMaterial:
	if src_mat is ShaderMaterial and (src_mat as ShaderMaterial).shader == get_world_prop_shader():
		return src_mat as ShaderMaterial

	var col: Color = Color(1.0, 1.0, 1.0, 1.0)
	var tex: Texture2D = null
	var use_vcol: bool = false
	var rough: float = fallback_roughness
	var metal: float = fallback_metallic

	if src_mat is BaseMaterial3D:
		var bm := src_mat as BaseMaterial3D
		col = bm.albedo_color
		tex = bm.albedo_texture
		use_vcol = bm.vertex_color_use_as_albedo
		rough = bm.roughness
		metal = bm.metallic

	return create_world_prop_material(col, tex, use_vcol, rough, metal)


## Recursively walks a prop scene tree and injects world_prop.gdshader onto all MeshInstance3D surfaces.
static func inject_world_prop_shader(
	root: Node,
	fallback_roughness: float = 0.65,
	fallback_metallic: float = 0.05
) -> int:
	if root == null:
		return 0
	var converted: int = 0
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.material_override != null:
			mi.material_override = convert_material_to_world_prop(
				mi.material_override,
				fallback_roughness,
				fallback_metallic
			)
			converted += 1
		elif mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for s in range(surf_count):
				var existing: Material = mi.get_active_material(s)
				var next_mat := convert_material_to_world_prop(
					existing,
					fallback_roughness,
					fallback_metallic
				)
				mi.set_surface_override_material(s, next_mat)
				converted += 1

	for child in root.get_children():
		converted += inject_world_prop_shader(child, fallback_roughness, fallback_metallic)
	return converted


static func instantiate_prop(
	resource_path: String,
	auto_inject_shader: bool = true
) -> Node3D:
	var res := load_prop_resource(resource_path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not (inst is Node3D):
		if inst != null:
			inst.free()
		return null
	var node := inst as Node3D
	if auto_inject_shader:
		inject_world_prop_shader(node)
	return node


static func extract_single_mesh(node_or_scene: Variant) -> Mesh:
	if node_or_scene is Mesh:
		return node_or_scene as Mesh
	if node_or_scene is MeshInstance3D:
		return (node_or_scene as MeshInstance3D).mesh
	if node_or_scene is PackedScene:
		var inst: Node = (node_or_scene as PackedScene).instantiate()
		var found: Mesh = _find_first_mesh(inst)
		if inst != null:
			inst.free()
		return found
	if node_or_scene is Node:
		return _find_first_mesh(node_or_scene as Node)
	return null


static func _find_first_mesh(node: Node) -> Mesh:
	if node == null:
		return null
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for child in node.get_children():
		var found := _find_first_mesh(child)
		if found != null:
			return found
	return null


static func create_multimesh_batch(
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: PackedColorArray = PackedColorArray(),
	material: Material = null,
	node_name: String = "PropMultiMesh"
) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors and i < colors.size():
			mm.set_instance_color(i, colors[i])

	mmi.multimesh = mm
	if material != null:
		mmi.material_override = material
	else:
		mmi.material_override = create_world_prop_material(
			Color(1.0, 1.0, 1.0, 1.0),
			null,
			mm.use_colors,
			0.62,
			0.06
		)
	return mmi


## Builds a single vertex-colored ArrayMesh from an array of box dictionaries:
## { "center": Vector3, "size": Vector3, "color": Color, "basis": Basis (optional) }
static func build_merged_box_mesh(boxes: Array[Dictionary]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box in boxes:
		var center: Vector3 = box.get("center", Vector3.ZERO)
		var size: Vector3 = box.get("size", Vector3.ONE)
		var color: Color = box.get("color", Color.WHITE)
		var basis: Basis = box.get("basis", Basis.IDENTITY)
		FinaleRigProvider._append_oriented_box(st, center, size, color, basis)
	return st.commit()


## Applies standardized 0 (low) / 1 (medium) / 2 (high) environment detail tiers.
static func apply_detail_tier(
	detail_level: int,
	tier1_nodes: Array[Node3D],
	tier2_nodes: Array[Node3D],
	clutter_multimeshes: Array[MultiMeshInstance3D] = []
) -> void:
	var tier: int = clampi(detail_level, DETAIL_LOW, DETAIL_HIGH)
	for n in tier1_nodes:
		if n != null:
			n.visible = (tier >= DETAIL_MEDIUM)
	for n in tier2_nodes:
		if n != null:
			n.visible = (tier >= DETAIL_HIGH)
	for mmi in clutter_multimeshes:
		if mmi == null or mmi.multimesh == null:
			continue
		var total: int = mmi.multimesh.instance_count
		if tier <= DETAIL_LOW:
			mmi.multimesh.visible_instance_count = 0
			mmi.visible = false
		elif tier == DETAIL_MEDIUM:
			mmi.visible = true
			mmi.multimesh.visible_instance_count = maxi(1, int(ceil(float(total) * 0.5))) if total > 0 else 0
		else:
			mmi.visible = true
			mmi.multimesh.visible_instance_count = -1
