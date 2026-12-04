extends Node3D

# 写实捏人换装 · 卡牌系统 v0.5.0
# 人 = MakeHuman CC0 参数化真人网格（13,380 顶点 / 34 morph / 23 骨骼蒙皮），
# 捏脸滑条直接驱动 glTF morph target 顶点位移，不是缩放、不是拼几何体。
#
# 卡片 = 合法 PNG + tEXt:avatarcard 内嵌完整角色数据（I 社式）：
#   17 组脸型/体型 morph 权重、肤色、发色、瞳色、妆容、10 个部位服装 ID、
#   上/下装/鞋颜色、材质光泽。读人物卡 = 重建整个人；读服装卡 = 只换搭配。
#   生成脚本 tools/build_cards.py，卡面来源见 assets/cards/README.md。

const MODEL_HUMAN := "res://assets/models/HumanRealistic.glb"
const MODEL_SOLDIER := "res://assets/models/Soldier.glb"
const MODEL_CESIUM := "res://assets/models/CesiumMan.glb"
const MODEL_FOX := "res://assets/models/Fox.glb"

const DESIGN_W := 1280.0
const DESIGN_H := 720.0

var _vw := DESIGN_W
var _vh := DESIGN_H

var _root: Node3D
var _holder: Node3D
var _model: Node3D
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _camera: Camera3D
var _body_mat: StandardMaterial3D

var _hair_mat: StandardMaterial3D
var _iris_mat: StandardMaterial3D
var _blush_mat: StandardMaterial3D
var _fill: DirectionalLight3D

var _morph_mesh: MeshInstance3D
var _morph_index := {}
var _morph_count := 0
var _is_human := false

var _fox_root: Node3D
var _fox_anim: AnimationPlayer
var _fox_t := 0.0
var _skel_t := 0.0

var _yaw := 0.35
var _pitch := 0.26
var _dist := 5.8
var _move := Vector2.ZERO
var _joy_index := -1
var _look_index := -1
var _look_last := Vector2.ZERO
var _joy_origin := Vector2(24.0, 556.0)
var _joy_radius := 58.0
var _knob: Panel
var _boost := false
var _last_anim := ""
var _portrait := false
var _smoke_printed := false

var _font: Font
var _current_model_path := MODEL_HUMAN

var _ui: CanvasLayer
var _hud_fps: Label
var _hud_meta: Label
var _parts := {}
var _part_mats := {}

const MORPH_ORDER := [
	"face_width_narrow", "face_width_wide",
	"face_fat_thin", "face_fat_full",
	"face_age_young", "face_age_old",
	"cheek_low", "cheek_high",
	"chin_narrow", "chin_wide",
	"chin_short", "chin_long",
	"nose_short", "nose_long",
	"nose_thin", "nose_wide",
	"eye_small", "eye_large",
	"mouth_narrow", "mouth_wide",
	"shoulder_narrow", "shoulder_wide",
	"waist_thin", "waist_thick",
	"leg_short", "leg_long",
	"hip_narrow", "hip_wide",
	"bust_small", "bust_large",
	"muscle_low", "muscle_high",
	"belly_flat", "belly_round"
]


func _ready() -> void:
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	get_viewport().size_changed.connect(_relayout)
	_vw = get_viewport().get_visible_rect().size.x
	_vh = get_viewport().get_visible_rect().size.y
	_font = load("res://assets/fonts/ui_zh.ttf") as Font

	for d in _face_defs:
		_face_values[String(d["k"])] = 0.5

	_build_world()
	_build_character(MODEL_HUMAN)
	_build_fox()
	_load_cards()
	_build_ui()
	if _cards.size() > 0:
		_activate_card(0)
	_apply_morphs()
	_apply_look()

	print("[SMOKE] _ready ok: model=%s bones=%d anims=%d morphs=%d cards=%d" % [
		_current_model_path.get_file(),
		_skeleton.get_bone_count() if _skeleton != null else 0,
		_anim.get_animation_list().size() if _anim != null else 0,
		_morph_count, _cards.size()
	])
	if _morph_count > 0:
		_morph_mesh.set_blend_shape_value(0, 0.0)
		print("[SMOKE] blend_shape_value called OK")


func _tex_mat(path: String, uv: Vector3, tint: Color = Color(1, 1, 1, 1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path) as Texture2D
	m.albedo_color = tint
	m.uv1_scale = uv
	m.roughness = 0.85
	return m


func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	if mat != null:
		mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_world() -> void:
	# 黄昏城市天空 + 暖雾
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color8(52, 62, 96)
	sky_mat.sky_horizon_color = Color8(224, 138, 92)
	sky_mat.ground_bottom_color = Color8(28, 30, 38)
	sky_mat.ground_horizon_color = Color8(96, 74, 74)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_color = Color8(160, 170, 190)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color8(196, 132, 96)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-22, 34, 0)
	sun.light_color = Color8(255, 198, 148)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)

	var asphalt := _tex_mat("res://assets/world/asphalt.jpg", Vector3(14, 14, 1))
	var sidewalk := _tex_mat("res://assets/world/sidewalk.jpg", Vector3(8, 2, 1))
	var glass := _tex_mat("res://assets/world/glass_facade.jpg", Vector3(2, 4, 1))
	glass.metallic = 0.25
	glass.roughness = 0.35
	var brick := _tex_mat("res://assets/world/brick_wall.jpg", Vector3(2, 3, 1))

	# 柏油路面
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 90)
	ground.mesh = plane
	ground.material_override = asphalt
	add_child(ground)

	# 两侧人行道
	for sx in [-1.0, 1.0]:
		var walk := _box(self, Vector3(5.0, 0.18, 90), Vector3(float(sx) * 10.5, 0.09, 0), sidewalk)
		_box(self, Vector3(0.25, 0.30, 90), Vector3(float(sx) * 8.0, 0.15, 0), null).material_override = brick

	# 车道虚线与斑马线
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color8(224, 206, 138)
	line_mat.roughness = 1.0
	for z in range(-36, 37, 6):
		_box(self, Vector3(0.18, 0.02, 2.4), Vector3(0, 0.02, float(z)), line_mat)
	var zebra := StandardMaterial3D.new()
	zebra.albedo_color = Color8(226, 226, 220)
	for i in range(7):
		_box(self, Vector3(1.1, 0.02, 0.45), Vector3(-4.2 + float(i) * 1.4, 0.02, 12.0), zebra)

	# 临街建筑：玻璃幕墙 / 砖墙交替，带真实窗格贴图
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204
	for side in [-1.0, 1.0]:
		for i in range(6):
			var z := -26.0 + float(i) * 10.0
			var h := rng.randf_range(8.0, 19.0)
			var w := rng.randf_range(5.5, 8.0)
			var d := rng.randf_range(5.0, 8.0)
			var x := float(side) * (15.0 + d * 0.5)
			var mat: Material = glass if (i + int(side)) % 2 == 0 else brick
			var b := _box(self, Vector3(d, h, w), Vector3(x, h * 0.5, z), mat)
			# 屋顶压檐
			_box(self, Vector3(d + 0.4, 0.35, w + 0.4), Vector3(x, h + 0.17, z), null).material_override = brick
			# 底层商铺灯箱
			var shop := StandardMaterial3D.new()
			shop.albedo_color = Color8(220, 150 - i * 8, 80)
			shop.emission_enabled = true
			shop.emission = Color8(220, 150 - i * 8, 80)
			shop.emission_energy_multiplier = 0.6
			_box(self, Vector3(0.12, 1.1, w * 0.7), Vector3(x - float(side) * (d * 0.5 + 0.07), 1.8, z), shop)

	# 路灯（发光灯泡）
	for i in range(8):
		var z := -28.0 + float(i) * 8.0
		for sx in [-1.0, 1.0]:
			var px := float(sx) * 8.8
			var pole := StandardMaterial3D.new()
			pole.albedo_color = Color8(48, 52, 58)
			pole.metallic = 0.6
			_box(self, Vector3(0.12, 4.2, 0.12), Vector3(px, 2.1, z), pole)
			var lamp := StandardMaterial3D.new()
			lamp.albedo_color = Color8(255, 214, 160)
			lamp.emission_enabled = true
			lamp.emission = Color8(255, 200, 140)
			lamp.emission_energy_multiplier = 2.2
			var bulb := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.22
			sm.height = 0.44
			bulb.mesh = sm
			bulb.material_override = lamp
			bulb.position = Vector3(px, 4.3, z)
			add_child(bulb)

	# 路边停放车辆（车身 + 车顶 + 车灯）
	for i in range(5):
		var z := -22.0 + float(i) * 11.0
		var sx := -1.0 if i % 2 == 0 else 1.0
		var car_mat := StandardMaterial3D.new()
		car_mat.albedo_color = Color8(30 + i * 18, 38 + i * 12, 48 + i * 8)
		car_mat.metallic = 0.55
		car_mat.roughness = 0.35
		_box(self, Vector3(1.9, 0.75, 4.2), Vector3(float(sx) * 6.6, 0.42, z), car_mat)
		_box(self, Vector3(1.6, 0.6, 2.2), Vector3(float(sx) * 6.6, 1.08, z - 0.2), car_mat)
		var lamp := StandardMaterial3D.new()
		lamp.emission_enabled = true
		lamp.emission = Color8(255, 120, 80)
		lamp.emission_energy_multiplier = 1.5
		_box(self, Vector3(0.25, 0.16, 0.08), Vector3(float(sx) * 6.6, 0.5, z - 2.12), lamp)

	# 远景天际线：写实城市街景大平面（无光照，避免发灰）
	var backdrop := MeshInstance3D.new()
	var bp := PlaneMesh.new()
	bp.size = Vector2(110, 42)
	backdrop.mesh = bp
	var bmat := StandardMaterial3D.new()
	bmat.albedo_texture = load("res://assets/world/city_backdrop.jpg") as Texture2D
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	backdrop.material_override = bmat
	backdrop.position = Vector3(0, 18, -48)
	add_child(backdrop)

	_camera = Camera3D.new()
	_camera.fov = 58
	_camera.current = true
	add_child(_camera)

	# 正面补光：从相机侧打一盏不投影的冷色方向光，避免人物在夕阳逆光里变黑剪影。
	# 用静态方向光而非跟随相机的点光：headless dummy 渲染器下移动光源会刷无效 mesh 警告。
	_fill = DirectionalLight3D.new()
	_fill.light_color = Color8(210, 226, 245)
	_fill.light_energy = 0.95
	_fill.shadow_enabled = false
	_fill.rotation_degrees = Vector3(-18, -150, 0)
	add_child(_fill)


# ---------------------------------------------------------------- 人物（真 3D 真人模型）
func _build_character(path: String) -> void:
	_current_model_path = path
	_is_human = (path == MODEL_HUMAN)
	_morph_mesh = null
	_morph_index.clear()
	_morph_count = 0
	_parts.clear()
	_part_mats.clear()
	_last_anim = ""
	if _root != null and is_instance_valid(_root):
		_root.queue_free()

	_root = Node3D.new()
	add_child(_root)
	_holder = Node3D.new()
	_root.add_child(_holder)

	var packed: PackedScene = load(path)
	if packed == null:
		push_error("模型加载失败: " + path)
		return
	_model = packed.instantiate()
	_holder.add_child(_model)

	_skeleton = _find_of_type(_model, "Skeleton3D") as Skeleton3D
	_anim = _find_of_type(_model, "AnimationPlayer") as AnimationPlayer

	# 找带 blend shapes 的网格（Godot 从 glTF morph targets 导入）
	var meshes := _collect_of_type(_model, "MeshInstance3D")
	for mi in meshes:
		var m := mi as MeshInstance3D
		# MeshInstance3D.get_blend_shape_count() 是 Godot 4 的稳定 API，
		# 不依赖 Mesh 基类的 get_blend_shape_name 静态类型推断
		if m.get_blend_shape_count() > 0:
			_morph_mesh = m
			_morph_count = m.get_blend_shape_count()
			break
	if _morph_mesh != null:
		# 按 HumanRealistic.glb 里 morph targets 的固定顺序绑定索引
		for i in range(MORPH_ORDER.size()):
			if i < _morph_count:
				_morph_index[MORPH_ORDER[i]] = i
		print("[HUMAN] blend shapes=%d mapped=%d" % [_morph_count, _morph_index.size()])

	var first_mesh: MeshInstance3D = null
	if meshes.size() > 0:
		first_mesh = meshes[0] as MeshInstance3D
	if first_mesh != null:
		var src := first_mesh.get_active_material(0)
		if src is StandardMaterial3D:
			_body_mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
		else:
			_body_mat = StandardMaterial3D.new()
		if _is_human:
			_body_mat.albedo_color = Color(1, 1, 1, 1)   # 保持皮肤贴图原色
		else:
			_body_mat.albedo_color = Color8(232, 184, 155)
		first_mesh.material_override = _body_mat

	if _anim != null:
		var names := _anim.get_animation_list()
		if names.size() > 0:
			_anim.play(names[0], 0.2)

	_build_attachments()
	if _is_human:
		_build_head_props()
	_root.position = Vector3(0, 0, 6)


func _build_attachments() -> void:
	if _skeleton == null:
		return
	# 10 个独立部位，全部挂在共享骨架上，随骨骼动画摆动
	for d in _slot_defs:
		var idx := _find_bone_any([String(d["bone"])])
		if idx < 0:
			continue
		var ba := BoneAttachment3D.new()
		_skeleton.add_child(ba)
		ba.bone_idx = idx

		var part := MeshInstance3D.new()
		var shape := String(d["shape"])
		if shape == "sphere":
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			part.mesh = sm
		elif shape == "cylinder":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.5
			cm.bottom_radius = 0.5
			cm.height = 1.0
			part.mesh = cm
		else:
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE
			part.mesh = bm
		part.scale = d["size"]
		part.position = d["off"]

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color8(120, 130, 140)
		mat.metallic = 0.2
		mat.roughness = 0.7
		part.material_override = mat
		ba.add_child(part)
		_parts[String(d["k"])] = part
		_part_mats[String(d["k"])] = mat

		# 鞋 / 手套这类成对部位，在镜像骨骼上再挂一份
		if String(d["k"]) == "shoes" or String(d["k"]) == "gloves":
			var mirror_bone := "r_foot" if String(d["k"]) == "shoes" else "r_hand"
			var mi := _find_bone_any([mirror_bone])
			if mi >= 0:
				var ba2 := BoneAttachment3D.new()
				_skeleton.add_child(ba2)
				ba2.bone_idx = mi
				var part2 := MeshInstance3D.new()
				part2.mesh = part.mesh
				part2.scale = d["size"]
				part2.position = d["off"]
				part2.material_override = mat
				ba2.add_child(part2)
				_parts[String(d["k"]) + "_r"] = part2


func _build_head_props() -> void:
	if _skeleton == null:
		return
	var idx := _find_bone_any(["head", "Head", "mixamorig:Head"])
	if idx < 0:
		return
	var ba := BoneAttachment3D.new()
	_skeleton.add_child(ba)
	ba.bone_idx = idx

	# 发壳：只盖头顶，不再是个整球把脸糊住
	_hair_mat = StandardMaterial3D.new()
	_hair_mat.albedo_color = Color8(42, 32, 28)
	_hair_mat.roughness = 0.9
	var hair := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.5
	hs.height = 1.0
	hair.mesh = hs
	hair.scale = Vector3(0.235, 0.115, 0.245)
	hair.position = Vector3(0, 0.115, -0.020)
	hair.material_override = _hair_mat
	ba.add_child(hair)

	# 眼白 + 可换瞳色
	var white := StandardMaterial3D.new()
	white.albedo_color = Color8(238, 236, 230)
	white.roughness = 0.35
	_iris_mat = StandardMaterial3D.new()
	_iris_mat.albedo_color = Color8(58, 40, 30)
	_iris_mat.roughness = 0.30
	for sx in [-1.0, 1.0]:
		var ox := float(sx) * 0.033
		var eye := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 0.5
		es.height = 1.0
		eye.mesh = es
		eye.scale = Vector3(0.028, 0.020, 0.020)
		eye.position = Vector3(ox, 0.034, 0.113)
		eye.material_override = white
		ba.add_child(eye)
		var pupil := MeshInstance3D.new()
		var ps := SphereMesh.new()
		ps.radius = 0.5
		ps.height = 1.0
		pupil.mesh = ps
		pupil.scale = Vector3(0.012, 0.012, 0.010)
		pupil.position = Vector3(ox, 0.034, 0.128)
		pupil.material_override = _iris_mat
		ba.add_child(pupil)

	# 腮红 / 口红：按妆容滑条改色与浓度
	_blush_mat = StandardMaterial3D.new()
	_blush_mat.albedo_color = Color8(214, 108, 108, 255)
	for sx in [-1.0, 1.0]:
		var cheek := MeshInstance3D.new()
		var cs := SphereMesh.new()
		cs.radius = 0.5
		cs.height = 1.0
		cheek.mesh = cs
		cheek.scale = Vector3(0.055, 0.030, 0.012)
		cheek.position = Vector3(float(sx) * 0.072, -0.012, 0.098)
		cheek.material_override = _blush_mat
		ba.add_child(cheek)


func _find_bone_any(candidates: Array) -> int:
	if _skeleton == null:
		return -1
	for nm in candidates:
		var i := _skeleton.find_bone(nm)
		if i >= 0:
			return i
	for i in range(_skeleton.get_bone_count()):
		var bn := _skeleton.get_bone_name(i)
		for nm in candidates:
			if bn.contains(nm):
				return i
	return -1


func _collect_of_type(node: Node, type_name: String) -> Array:
	var out := []
	for c in node.get_children():
		if c.is_class(type_name):
			out.append(c)
		out.append_array(_collect_of_type(c, type_name))
	return out


func _find_of_type(node: Node, type_name: String) -> Node:
	for c in node.get_children():
		if c.is_class(type_name):
			return c
		var r := _find_of_type(c, type_name)
		if r != null:
			return r
	return null


# ---------------------------------------------------------------- 场景里会动的第二只模型
func _build_fox() -> void:
	var packed: PackedScene = load(MODEL_FOX)
	if packed == null:
		return
	_fox_root = Node3D.new()
	_fox_root.scale = Vector3.ONE * 0.012
	add_child(_fox_root)
	var fox: Node3D = packed.instantiate()
	_fox_root.add_child(fox)
	_fox_anim = _find_of_type(fox, "AnimationPlayer") as AnimationPlayer
	if _fox_anim != null:
		var names := _fox_anim.get_animation_list()
		if names.has("Walk"):
			_fox_anim.play("Walk", 0.3)
		elif names.size() > 0:
			_fox_anim.play(names[0], 0.3)
	_fox_root.position = Vector3(-7, 0, -6)


func _drive_rig(delta: float, moving: bool) -> void:
	if _skeleton == null:
		return
	_skel_t += delta * (7.5 if _boost else 4.6)
	var amp := 0.52 if moving else 0.035
	var sw := sin(_skel_t) * amp
	var axis := Vector3(1, 0, 0)
	_set_bone_rot("l_upperleg", Quaternion(axis, sw))
	_set_bone_rot("r_upperleg", Quaternion(axis, -sw))
	_set_bone_rot("l_knee", Quaternion(axis, maxf(0.0, -sw) * 0.75))
	_set_bone_rot("r_knee", Quaternion(axis, maxf(0.0, sw) * 0.75))
	_set_bone_rot("l_shoulder", Quaternion(axis, -sw * 0.65))
	_set_bone_rot("r_shoulder", Quaternion(axis, sw * 0.65))
	_set_bone_rot("l_elbow", Quaternion(axis, maxf(0.0, sw) * 0.35))
	_set_bone_rot("r_elbow", Quaternion(axis, maxf(0.0, -sw) * 0.35))
	_set_bone_rot("spine2", Quaternion(Vector3(0, 1, 0), sin(_skel_t * 0.5) * 0.045))
	var breath := 1.0 + sin(_skel_t * 0.8) * (0.012 if moving else 0.006)
	_set_bone_scale("spine1", Vector3(1.0, breath, 1.0))


func _set_bone_rot(nm: String, q: Quaternion) -> void:
	var i := _skeleton.find_bone(nm)
	if i >= 0:
		_skeleton.set_bone_pose_rotation(i, q)


func _set_bone_scale(nm: String, sc: Vector3) -> void:
	var i := _skeleton.find_bone(nm)
	if i >= 0:
		_skeleton.set_bone_pose_scale(i, sc)


func _pick_anim(want: String, fallback: String) -> String:
	if _anim == null:
		return ""
	if _anim.has_animation(want):
		return want
	if _anim.has_animation(fallback):
		return fallback
	var names := _anim.get_animation_list()
	return names[0] if names.size() > 0 else ""


# ---------------------------------------------------------------- 卡片数据（I 社式：PNG tEXt 自带角色数据）
const CARD_MAGIC := "avatarcard"
var _cards: Array = []
var _active_card := -1
var _card_char_name := "自定义"
var _card_outfit_name := "自定义"

# 当前角色完整状态（读卡 / 捏脸 / 换装都写这里，再由 _apply_look 一次性重建外观）
var _look := {
	"morphs": {}, "skin": 0.40, "hair": 0.18, "iris": 0.30,
	"blush": 0.12, "lip": 0.10, "shadow": 0.10, "gloss": 0.35,
	"top": Color8(47, 74, 99), "bottom": Color8(38, 44, 52),
	"shoes": Color8(28, 30, 34), "slots": [1, 0, 1, 1, 1, 0, 0, 0, 0, 0]
}
var _face_values := {}

# I 社式分类：脸型 / 五官 / 身体
var _face_defs := [
	{"k":"face_width","n":"脸宽","neg":"face_width_narrow","pos":"face_width_wide","g":"脸型"},
	{"k":"face_fat","n":"脸颊","neg":"face_fat_thin","pos":"face_fat_full","g":"脸型"},
	{"k":"face_age","n":"年龄感","neg":"face_age_young","pos":"face_age_old","g":"脸型"},
	{"k":"cheek","n":"颧骨","neg":"cheek_low","pos":"cheek_high","g":"脸型"},
	{"k":"chin","n":"下颌","neg":"chin_narrow","pos":"chin_wide","g":"脸型"},
	{"k":"chin_len","n":"下巴长","neg":"chin_short","pos":"chin_long","g":"脸型"},
	{"k":"nose_h","n":"鼻高","neg":"nose_short","pos":"nose_long","g":"五官"},
	{"k":"nose_w","n":"鼻宽","neg":"nose_thin","pos":"nose_wide","g":"五官"},
	{"k":"eye","n":"眼大小","neg":"eye_small","pos":"eye_large","g":"五官"},
	{"k":"mouth","n":"嘴宽","neg":"mouth_narrow","pos":"mouth_wide","g":"五官"},
	{"k":"shoulder","n":"肩宽","neg":"shoulder_narrow","pos":"shoulder_wide","g":"身体"},
	{"k":"waist","n":"腰围","neg":"waist_thin","pos":"waist_thick","g":"身体"},
	{"k":"leg","n":"腿长","neg":"leg_short","pos":"leg_long","g":"身体"},
	{"k":"hip","n":"臀围","neg":"hip_narrow","pos":"hip_wide","g":"身体"},
	{"k":"bust","n":"胸围","neg":"bust_small","pos":"bust_large","g":"身体"},
	{"k":"muscle","n":"肌肉","neg":"muscle_low","pos":"muscle_high","g":"身体"},
	{"k":"belly","n":"腹部","neg":"belly_flat","pos":"belly_round","g":"身体"}
]

# 外观 / 妆容细项（对 I 社的肤色 / 发色 / 瞳色 / 眼影 / 腮红 / 口红 / 光泽）
var _look_defs := [
	{"k":"skin","n":"肤色"}, {"k":"hair","n":"发色"}, {"k":"iris","n":"瞳色"},
	{"k":"blush","n":"腮红"}, {"k":"lip","n":"口红"}, {"k":"shadow","n":"眼影"},
	{"k":"gloss","n":"材质光泽"}
]

# 10 个部位槽位（I 社式分部位换装）
var _slot_defs := [
	{"k":"hair","n":"发型","bone":"head","shape":"sphere","size":Vector3(0.225,0.14,0.235),"off":Vector3(0,0.105,-0.018),"col":"hair"},
	{"k":"hat","n":"帽子","bone":"head","shape":"cylinder","size":Vector3(0.30,0.16,0.30),"off":Vector3(0,0.20,0),"col":"top"},
	{"k":"top","n":"上衣","bone":"spine2","shape":"box","size":Vector3(0.62,0.66,0.34),"off":Vector3(0,0.02,0),"col":"top"},
	{"k":"bottom","n":"下装","bone":"pelvis","shape":"box","size":Vector3(0.52,0.48,0.34),"off":Vector3(0,-0.10,0),"col":"bottom"},
	{"k":"shoes","n":"鞋","bone":"l_foot","shape":"box","size":Vector3(0.20,0.12,0.30),"off":Vector3(0,-0.04,0),"col":"shoes"},
	{"k":"gloves","n":"手套","bone":"l_hand","shape":"sphere","size":Vector3(0.14,0.16,0.14),"off":Vector3(0,0,0),"col":"top"},
	{"k":"glasses","n":"眼镜","bone":"head","shape":"box","size":Vector3(0.26,0.055,0.05),"off":Vector3(0,0.035,0.125),"col":"shoes"},
	{"k":"acc","n":"饰品","bone":"spine2","shape":"sphere","size":Vector3(0.10,0.10,0.055),"off":Vector3(0,0.22,0.19),"col":"top"},
	{"k":"cape","n":"披风","bone":"spine2","shape":"box","size":Vector3(0.66,0.92,0.08),"off":Vector3(0,-0.22,-0.25),"col":"bottom"},
	{"k":"prop","n":"手持","bone":"r_hand","shape":"cylinder","size":Vector3(0.055,0.66,0.055),"off":Vector3(0,-0.28,0),"col":"shoes"}
]
var _slot_states: Array = [1, 0, 1, 1, 1, 0, 0, 0, 0, 0]
var _slot_styles := ["无", "轻装", "重装"]

# ---------------------------------------------------------------- 横屏 UI
var _card_strip: PanelContainer
var _card_rect := Rect2()
var _card_w := 88.0
var _card_gap := 6.0
var _card_pad := 8.0
var _card_buttons: Array = []
var _toast: Label
var _toast_t := 0.0
var _status: Label
var _panel: PanelContainer
var _panel_body: VBoxContainer
var _panel_mode := ""
var _sliders := {}
var _slot_labels := {}


func _stylebox(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	return sb


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _read_card_payload(path: String) -> Dictionary:
	# 遍历合法 PNG chunk，读 tEXt:avatarcard（base64 JSON）。
	# 这就是 I 社「图里藏着整个人」的做法，只是把隐写放在标准 tEXt 块而非 IEND 之后，
	# 好处是文件仍是 100% 合法 PNG，任何引擎都能正常导入成纹理。
	var d: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if d.size() < 24:
		return {}
	var off: int = 8
	while off + 8 <= d.size():
		var ln: int = (int(d[off]) << 24) | (int(d[off + 1]) << 16) | (int(d[off + 2]) << 8) | int(d[off + 3])
		var typ: String = d.slice(off + 4, off + 8).get_string_from_ascii()
		if typ == "tEXt" and off + 8 + ln <= d.size():
			var raw: PackedByteArray = d.slice(off + 8, off + 8 + ln)
			var z: int = -1
			for i in range(raw.size()):
				if raw[i] == 0:
					z = i
					break
			if z > 0 and raw.slice(0, z).get_string_from_ascii() == CARD_MAGIC:
				var b64: String = raw.slice(z + 1, raw.size()).get_string_from_ascii()
				var txt: String = Marshalls.base64_to_utf8(b64)
				var parsed: Variant = JSON.parse_string(txt)
				if parsed is Dictionary:
					return parsed
		off += 12 + ln
		if typ == "IEND":
			break
	return {}


const CARD_FILES := ["char_male.png", "char_female.png",
	"outfit_trench.png", "outfit_hoodie.png", "outfit_field.png",
	"outfit_leather.png", "outfit_knit.png", "outfit_coat.png"]


func _load_cards() -> void:
	_cards.clear()
	# 明文镜像：导出 APK 后 PNG 会被 Godot 重映射成导入纹理，
	# 此时 FileAccess 读不到原始 PNG 字节，逐卡回退到这份数据，读卡照样成立。
	var mirror := {}
	var txt: String = FileAccess.get_file_as_string("res://assets/cards/cards.json")
	var p: Variant = JSON.parse_string(txt)
	if p is Dictionary:
		for item in dict_get_cards(p):
			var it: Dictionary = item
			mirror[String(it.get("image", ""))] = it
	for f in CARD_FILES:
		var d: Dictionary = _read_card_payload("res://assets/cards/" + f)
		if d.has("id"):
			d["_src"] = "png"
			_cards.append(d)
		elif mirror.has(f):
			var src: Dictionary = mirror[f]
			var m: Dictionary = src.duplicate()
			m["_src"] = "json"
			_cards.append(m)
	# 按「人物卡在前、服装卡在后」排
	_cards.sort_custom(func(a, b):
		var ka: int = 0 if String(a.get("kind", "")) == "character" else 1
		var kb: int = 0 if String(b.get("kind", "")) == "character" else 1
		return ka < kb)
	print("[CARDS] loaded=%d (PNG tEXt 角色数据 / 明文回退)" % _cards.size())
	for c in _cards:
		print("[CARD] id=%s kind=%s name=%s morphs=%d slots=%d src=%s" % [
			String(c.get("id", "?")), String(c.get("kind", "?")),
			String(c.get("name", "?")), len_morphs(c), len_slots(c),
			String(c.get("_src", "png"))])



func len_morphs(c: Dictionary) -> int:
	var m: Dictionary = c.get("morphs", {})
	return m.size()


func len_slots(c: Dictionary) -> int:
	var s: Array = c.get("slots", [])
	return s.size()


func dict_get_cards(p: Variant) -> Array:
	var d: Dictionary = p
	return d.get("cards", [])

func _activate_card(i: int) -> void:
	if i < 0 or i >= _cards.size():
		return
	var c: Dictionary = _cards[i]
	_active_card = i
	var is_char: bool = String(c.get("kind", "")) == "character"

	# 人物卡：连脸型一起重建；服装卡：只换搭配，保留当前捏脸
	if is_char:
		var m: Dictionary = c.get("morphs", {})
		for k in m.keys():
			_face_values[String(k)] = clampf(float(m[k]), 0.0, 1.0)
		_look["skin"] = _rgb_to_skin(c.get("skin", [232, 186, 156]))
		_look["hair"] = _chan_v(c.get("hair", [38, 29, 25]), 0, 1.6)
		_look["iris"] = _chan_v(c.get("iris", [58, 40, 30]), 2, 2.2)
		_card_char_name = String(c.get("name", "?"))
	else:
		_card_outfit_name = String(c.get("name", "?"))

	_look["top"] = _arr_to_color(c.get("top", [47, 74, 99]))
	_look["bottom"] = _arr_to_color(c.get("bottom", [38, 44, 52]))
	_look["shoes"] = _arr_to_color(c.get("shoes", [28, 30, 34]))
	_look["gloss"] = clampf(float(c.get("gloss", 0.35)), 0.0, 1.0)
	_look["iris"] = _chan_v(c.get("iris", [58, 40, 30]), 2, 2.2)
	var mk: Dictionary = c.get("makeup", {})
	_look["blush"] = clampf(float(mk.get("blush", 0.12)), 0.0, 1.0)
	_look["lip"] = clampf(float(mk.get("lip", 0.10)), 0.0, 1.0)
	_look["shadow"] = clampf(float(mk.get("shadow", 0.10)), 0.0, 1.0)
	var sl: Array = c.get("slots", [])
	for j in range(_slot_states.size()):
		if j < sl.size():
			_slot_states[j] = clampi(int(sl[j]), 0, 2)
	_look["slots"] = _slot_states.duplicate()

	_apply_morphs()
	_apply_look()
	_refresh_cards()
	_refresh_status()
	_show_toast(("已读取【人物卡】%s → 脸型 / 肤色 / 体型 / 全套服装重建" if is_char else "已读取【服装卡】%s → 10 个部位搭配已换，脸型保留") % String(c.get("name", "?")))
	print("[CARD] activated=%d kind=%s name=%s top=%s" % [i, String(c.get("kind", "")), String(c.get("name", "")), str(_look["top"])])


func _arr_to_color(a: Variant) -> Color:
	var v: Array = a
	if v == null or v.size() < 3:
		return Color(0.3, 0.35, 0.4)
	return Color8(clampi(int(v[0]), 0, 255), clampi(int(v[1]), 0, 255), clampi(int(v[2]), 0, 255))


func _chan_v(a: Variant, idx: int, mult: float) -> float:
	var v: Array = a
	if v.size() <= idx:
		return 0.3
	return clampf(float(v[idx]) / 255.0 * mult, 0.0, 1.0)


func _rgb_to_skin(a: Variant) -> float:
	var v: Array = a
	if v == null or v.size() < 3:
		return 0.4
	return clampf((float(v[0]) + float(v[1]) + float(v[2])) / 765.0, 0.0, 1.0)


func _show_toast(s: String) -> void:
	if _toast != null:
		_toast.text = s
		_toast.visible = true
		_toast_t = 4.0


func _refresh_status() -> void:
	if _status == null:
		return
	var on: int = 0
	for s in _slot_states:
		if int(s) > 0:
			on += 1
	_status.text = "当前：%s  ·  %s  ·  %d/10 部位着装  ·  34 morph 顶点捏脸" % [
		_card_char_name, _card_outfit_name, on]


# ---------------------------------------------------------------- 完整外观重建
func _apply_look() -> void:
	if _body_mat != null:
		# 肤色：保留皮肤贴图细节，只做暖/冷与明暗偏移
		var s: float = float(_look["skin"])
		_body_mat.albedo_color = Color(0.72 + s * 0.5, 0.66 + s * 0.44, 0.60 + s * 0.40, 1.0)
		_body_mat.roughness = clampf(0.92 - float(_look["gloss"]) * 0.5, 0.15, 1.0)
		_body_mat.metallic = float(_look["gloss"]) * 0.22

	# 头发 / 瞳色 / 脸妆
	if _hair_mat != null:
		var h: float = float(_look["hair"])
		_hair_mat.albedo_color = Color.from_hsv(fposmod(0.06 + h * 0.10, 1.0), 0.42, 0.10 + h * 0.32)
	if _iris_mat != null:
		_iris_mat.albedo_color = Color.from_hsv(fposmod(0.03 + float(_look["iris"]) * 0.12, 1.0), 0.55, 0.16 + float(_look["iris"]) * 0.30)
	if _blush_mat != null:
		var b: float = float(_look["blush"])
		_blush_mat.albedo_color = Color8(
			150 + int(b * 90),
			70 + int(float(_look["lip"]) * 60),
			70 + int(b * 40), 255)

	# 10 个部位：颜色 / 可见性 / 轻重装尺寸
	for i in range(_slot_defs.size()):
		var d: Dictionary = _slot_defs[i]
		var k: String = String(d["k"])
		if not _parts.has(k):
			continue
		var part: MeshInstance3D = _parts[k] as MeshInstance3D
		if part == null or not is_instance_valid(part):
			continue
		var st: int = int(_slot_states[i]) if i < _slot_states.size() else 0
		part.visible = st > 0
		var boost: float = 1.25 if st == 2 else 1.0
		part.scale = (d["size"]) * boost
		var m: StandardMaterial3D = _part_mats[k] as StandardMaterial3D
		if m != null:
			var col: Color = _look["top"]
			var ck: String = String(d["col"])
			if ck == "bottom": col = _look["bottom"]
			elif ck == "shoes": col = _look["shoes"]
			elif ck == "hair" and _hair_mat != null: col = _hair_mat.albedo_color
			m.albedo_color = col
			m.roughness = clampf(0.95 - float(_look["gloss"]) * 0.65, 0.12, 1.0)
			m.metallic = float(_look["gloss"]) * 0.3
		# 左脚/左手之外的镜像件跟随同一状态
		var mk: String = k + "_r"
		if _parts.has(mk):
			var mp: MeshInstance3D = _parts[mk] as MeshInstance3D
			if mp != null and is_instance_valid(mp):
				mp.visible = part.visible
				mp.scale = part.scale
	_look["slots"] = _slot_states.duplicate()
	_apply_morphs()


func _apply_morphs() -> void:
	if _morph_mesh == null:
		return
	for d in _face_defs:
		var v: float = float(_face_values.get(String(d["k"]), 0.5))
		var neg_i: int = int(_morph_index.get(String(d["neg"]), -1))
		var pos_i: int = int(_morph_index.get(String(d["pos"]), -1))
		if neg_i >= 0:
			_morph_mesh.set_blend_shape_value(neg_i, clampf((0.5 - v) * 2.0, 0.0, 1.0))
		if pos_i >= 0:
			_morph_mesh.set_blend_shape_value(pos_i, clampf((v - 0.5) * 2.0, 0.0, 1.0))


# ---------------------------------------------------------------- 构建 UI
func _build_ui() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)
	var base := Control.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		var theme := Theme.new()
		theme.default_font = _font
		theme.default_font_size = 14
		base.theme = theme
	_ui.add_child(base)

	_hud_meta = _label("写实真人 · 城市街区 · PNG 数据卡 · com.yuanbao.avatardressup · v0.5.0 · 固定签名", 12, Color8(180, 205, 220))
	_hud_meta.position = Vector2(16, 8)
	base.add_child(_hud_meta)

	_hud_fps = _label("-- FPS", 15, Color8(143, 227, 192))
	_hud_fps.position = Vector2(_vw - 120, 8)
	base.add_child(_hud_fps)

	_status = _label("", 13, Color8(232, 240, 246))
	_status.position = Vector2(16, 32)
	base.add_child(_status)

	_toast = _label("", 15, Color8(255, 214, 140))
	_toast.position = Vector2(_vw * 0.5 - 320, 58)
	_toast.size = Vector2(640, 30)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.visible = false
	base.add_child(_toast)

	# 摇杆
	var joy := Panel.new()
	joy.position = _joy_origin
	joy.size = Vector2(140, 140)
	joy.add_theme_stylebox_override("panel", _stylebox(Color8(12, 24, 32, 130), 70))
	joy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.add_child(joy)
	_knob = Panel.new()
	_knob.size = Vector2(56, 56)
	_knob.position = Vector2(42, 42)
	_knob.add_theme_stylebox_override("panel", _stylebox(Color8(143, 227, 192, 220), 28))
	_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy.add_child(_knob)

	# 右下四个功能键
	var btn_defs := [
		{"t":"动作","cb":"_on_action"}, {"t":"捏脸","cb":"_on_face"},
		{"t":"换装","cb":"_on_outfit"}, {"t":"角色","cb":"_on_swap"}
	]
	for i in range(btn_defs.size()):
		var b := Button.new()
		b.text = String(btn_defs[i]["t"])
		b.position = Vector2(_vw - 356 + i * 88, _vh - 78)
		b.size = Vector2(82, 58)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(Callable(self, String(btn_defs[i]["cb"])))
		base.add_child(b)

	# 左侧滑出面板
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 76)
	_panel.size = Vector2(310, _vh - 170)
	_panel.add_theme_stylebox_override("panel", _stylebox(Color8(14, 24, 32, 228), 12))
	_panel.visible = false
	base.add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(scroll)
	_panel_body = VBoxContainer.new()
	_panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_panel_body)

	_build_card_strip(base)
	_refresh_status()


func _build_card_strip(base: Control) -> void:
	_card_strip = PanelContainer.new()
	_card_strip.add_theme_stylebox_override("panel", _stylebox(Color8(10, 18, 26, 225), 12))
	base.add_child(_card_strip)
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_strip.add_child(outer)
	outer.add_child(_label("人物卡 / 服装卡 · PNG 内嵌角色数据，点卡即重建（不是换张图）", 11, Color8(143, 227, 192)))
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", int(_card_gap))
	outer.add_child(row)

	for i in range(_cards.size()):
		var c: Dictionary = _cards[i]
		var holder := PanelContainer.new()
		holder.custom_minimum_size = Vector2(_card_w, 140)
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(holder)

		var inner := VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(inner)

		var tex := TextureRect.new()
		tex.texture = load("res://assets/cards/" + String(c.get("image", ""))) as Texture2D
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.custom_minimum_size = Vector2(_card_w - 4, 104)
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(tex)

		var nm := _label(String(c.get("name", "?")), 10, Color8(232, 240, 246))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(nm)
		var kind := _label("人物卡" if String(c.get("kind", "")) == "character" else "服装卡", 9, Color8(127, 151, 168))
		kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kind.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(kind)
		_card_buttons.append(holder)
	_relayout_cards()


func _relayout_cards() -> void:
	if _card_strip == null:
		return
	var strip_w: float = maxf(420.0, _vw - 540.0)
	_card_strip.position = Vector2(180, _vh - 184)
	_card_strip.size = Vector2(strip_w, 176)
	_card_rect = Rect2(_card_strip.position, _card_strip.size)
	if _toast != null:
		_toast.position = Vector2(_vw * 0.5 - 320, 58)
	_refresh_cards()


func _refresh_cards() -> void:
	for i in range(_card_buttons.size()):
		var h: PanelContainer = _card_buttons[i] as PanelContainer
		if h == null or not is_instance_valid(h):
			continue
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(8)
		sb.set_border_width_all(2)
		sb.bg_color = Color8(20, 44, 54, 235) if i == _active_card else Color8(0, 0, 0, 0)
		sb.border_color = Color8(143, 227, 192, 255) if i == _active_card else Color8(64, 86, 102, 170)
		h.add_theme_stylebox_override("panel", sb)
		h.modulate = Color(1, 1, 1, 1) if i == _active_card else Color(0.84, 0.88, 0.92, 1)


# ---------------------------------------------------------------- 面板：捏脸 / 妆容 / 部位 / 卡片
func _clear_panel() -> void:
	for c in _panel_body.get_children():
		_panel_body.remove_child(c)
		c.queue_free()
	_sliders.clear()
	_slot_labels.clear()


func _open_panel(mode: String) -> void:
	if _panel_mode == mode:
		_panel.visible = false
		_panel_mode = ""
		return
	_panel_mode = mode
	_panel.visible = true
	_clear_panel()
	if mode == "face":
		_portrait = _is_human
		_panel_body.add_child(_label("捏脸 · 17 组 → 34 个真实 morph 顶点位移", 12, Color8(127, 151, 168)))
		for g in ["脸型", "五官", "身体"]:
			_panel_body.add_child(_label("── " + g + " ──", 12, Color8(143, 227, 192)))
			for d in _face_defs:
				if String(d["g"]) == g:
					_add_slider_row(d, "face")
		_panel_body.add_child(_label("滑条中点 = 中性；左右各驱动一个顶点位移目标", 11, Color8(240, 201, 135)))
	elif mode == "makeup":
		_portrait = _is_human
		_panel_body.add_child(_label("肤色 / 发色 / 瞳色 / 妆容 / 材质", 12, Color8(127, 151, 168)))
		for d in _look_defs:
			_add_look_slider(d)
	elif mode == "outfit":
		_portrait = false
		_panel_body.add_child(_label("10 个部位独立换装（无 / 轻装 / 重装）", 12, Color8(127, 151, 168)))
		for i in range(_slot_defs.size()):
			var d: Dictionary = _slot_defs[i]
			var b := Button.new()
			b.text = "%s：%s" % [String(d["n"]), _slot_styles[int(_slot_states[i])]]
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(_on_slot.bind(i))
			_panel_body.add_child(b)
			_slot_labels[i] = b
		_panel_body.add_child(_label("颜色来自当前卡片，也可在「妆容」调光泽", 11, Color8(240, 201, 135)))
	elif mode == "cards":
		_portrait = false
		_panel_body.add_child(_label("卡片操作（对标 Chara Maker）", 12, Color8(127, 151, 168)))
		var b1 := Button.new(); b1.text = "随机捏人"; b1.pressed.connect(_on_random); _panel_body.add_child(b1)
		var b2 := Button.new(); b2.text = "重置为中性"; b2.pressed.connect(_on_reset); _panel_body.add_child(b2)
		var b3 := Button.new(); b3.text = "保存当前角色为卡"; b3.pressed.connect(_on_save_card); _panel_body.add_child(b3)
		_panel_body.add_child(_label("保存路径：user://cards/（真机可写）", 11, Color8(240, 201, 135)))


func _add_slider_row(d: Dictionary, tag: String) -> void:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lab := _label(String(d["n"]), 12, Color8(195, 214, 224))
	lab.custom_minimum_size = Vector2(70, 0)
	h.add_child(lab)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.value = float(_face_values.get(String(d["k"]), 0.5))
	s.custom_minimum_size = Vector2(150, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(_on_slider.bind(String(d["k"]), tag))
	h.add_child(s)
	var val := _label("%.2f" % s.value, 11, Color8(143, 227, 192))
	val.custom_minimum_size = Vector2(38, 0)
	h.add_child(val)
	_panel_body.add_child(h)
	_sliders[String(d["k"])] = val


func _add_look_slider(d: Dictionary) -> void:
	var k: String = String(d["k"])
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lab := _label(String(d["n"]), 12, Color8(195, 214, 224))
	lab.custom_minimum_size = Vector2(70, 0)
	h.add_child(lab)
	var s := HSlider.new()
	s.min_value = 0.0; s.max_value = 1.0; s.step = 0.01
	s.value = float(_look[k])
	s.custom_minimum_size = Vector2(150, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(_on_look_slider.bind(k))
	h.add_child(s)
	var val := _label("%.2f" % s.value, 11, Color8(143, 227, 192))
	val.custom_minimum_size = Vector2(38, 0)
	h.add_child(val)
	_panel_body.add_child(h)
	_sliders[k] = val


func _on_slider(v: float, k: String, _tag: String) -> void:
	_face_values[k] = v
	if _sliders.has(k):
		(_sliders[k] as Label).text = "%.2f" % v
	_apply_morphs()


func _on_look_slider(v: float, k: String) -> void:
	_look[k] = v
	if _sliders.has(k):
		(_sliders[k] as Label).text = "%.2f" % v
	_apply_look()


func _on_slot(i: int) -> void:
	_slot_states[i] = (int(_slot_states[i]) + 1) % 3
	if _slot_labels.has(i):
		(_slot_labels[i] as Button).text = "%s：%s" % [String(_slot_defs[i]["n"]), _slot_styles[int(_slot_states[i])]]
	_apply_look()
	_refresh_status()


func _on_random() -> void:
	for d in _face_defs:
		_face_values[String(d["k"])] = randf()
	_apply_morphs()
	_show_toast("已随机生成一套脸型 / 体型（17 组 morph）")
	if _panel_mode == "face":
		_open_panel(""); _open_panel("face")


func _on_reset() -> void:
	for d in _face_defs:
		_face_values[String(d["k"])] = 0.5
	_apply_morphs()
	_show_toast("已重置为中性脸型")
	if _panel_mode == "face":
		_open_panel(""); _open_panel("face")


func _on_save_card() -> void:
	var tc: Color = _look["top"]
	var bc: Color = _look["bottom"]
	var vals: Array = []
	for d in _face_defs:
		vals.append(float(_face_values.get(String(d["k"]), 0.5)))
	var out := {
		"id": "user_card", "kind": "character", "name": _card_char_name,
		"version": 1, "morphs": _face_values.duplicate(), "morph_values": vals,
		"skin": int(float(_look["skin"]) * 255), "look": {
			"gloss": _look["gloss"], "blush": _look["blush"], "lip": _look["lip"],
			"top": [tc.r * 255, tc.g * 255, tc.b * 255],
			"bottom": [bc.r * 255, bc.g * 255, bc.b * 255]
		}, "slots": _slot_states.duplicate()
	}
	DirAccess.make_dir_recursive_absolute("user://cards")
	var f: FileAccess = FileAccess.open("user://cards/my_avatar.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
		_show_toast("已保存到 user://cards/my_avatar.json（捏脸数据只留本机）")
	else:
		_show_toast("保存失败：本机存储不可写")


func _on_face() -> void: _open_panel("face")
func _on_outfit() -> void: _open_panel("outfit")
func _on_action() -> void: _boost = not _boost


func _on_swap() -> void:
	# 面板里切页签：捏脸 → 妆容 → 部位 → 卡片
	var order := ["face", "makeup", "outfit", "cards"]
	var next: String = order[0]
	if order.has(_panel_mode):
		var i: int = order.find(_panel_mode)
		next = order[(i + 1) % order.size()]
	_open_panel(next)


func _relayout() -> void:
	var s: Vector2 = get_viewport().get_visible_rect().size
	if s.x < 10 or s.y < 10:
		return
	_vw = s.x
	_vh = s.y
	_joy_origin = Vector2(24.0, _vh - 164.0)
	if _hud_fps != null:
		_hud_fps.position = Vector2(_vw - 120, 8)
	if _panel != null:
		_panel.size = Vector2(310, _vh - 170)
	_relayout_cards()


# ---------------------------------------------------------------- 输入：卡片命中修复
func _card_index_at(p: Vector2) -> int:
	if not _card_rect.has_point(p) or _cards.is_empty():
		return -1
	# 卡片栏内去掉标题行(约 22px)与左右内边距，按等宽格子命中
	var x: float = p.x - _card_rect.position.x - _card_pad
	var y: float = p.y - _card_rect.position.y
	if y < 20.0:
		return -1
	var inner_w: float = _card_rect.size.x - _card_pad * 2.0
	var n: int = _cards.size()
	var step: float = (inner_w - _card_gap * float(n - 1)) / float(n) + _card_gap
	var i: int = int(x / step)
	if i < 0 or i >= _cards.size():
		return -1
	return i


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			var ci: int = _card_index_at(t.position)
			if ci >= 0:
				_activate_card(ci)   # 直接命中，不依赖 Button 信号（安卓触摸必达）
				return
			var joy_rect := Rect2(_joy_origin, Vector2(140, 140))
			if joy_rect.has_point(t.position):
				_joy_index = t.index
				_update_joy(t.position)
			elif t.position.x > _vw * 0.42 and not _panel.visible:
				_look_index = t.index
				_look_last = t.position
		else:
			if t.index == _joy_index:
				_joy_index = -1
				_move = Vector2.ZERO
				if _knob != null:
					_knob.position = Vector2(42, 42)
			if t.index == _look_index:
				_look_index = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _joy_index:
			_update_joy(d.position)
		elif d.index == _look_index:
			_yaw -= (d.position.x - _look_last.x) * 0.005
			_pitch = clampf(_pitch + (d.position.y - _look_last.y) * 0.003, -0.05, 0.70)
			_look_last = d.position


func _update_joy(p: Vector2) -> void:
	var center := _joy_origin + Vector2(70, 70)
	var v := p - center
	if v.length() > _joy_radius:
		v = v.normalized() * _joy_radius
	_move = Vector2(v.x / _joy_radius, -v.y / _joy_radius)
	if _knob != null:
		_knob.position = Vector2(42, 42) + v


func _process(delta: float) -> void:
	if _root == null:
		return
	if not _smoke_printed:
		_smoke_printed = true
		print("[SMOKE] _process frame 1 ok: fps=%d" % int(Engine.get_frames_per_second()))
	var moving := _move.length() > 0.12

	if moving:
		var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
		var right := Vector3(cos(_yaw), 0, -sin(_yaw))
		var dir := (fwd * _move.y + right * _move.x).normalized()
		var speed := 3.4 if _boost else 2.1
		_root.position += dir * speed * delta
		_root.position.x = clampf(_root.position.x, -27.0, 27.0)
		_root.position.z = clampf(_root.position.z, -27.0, 27.0)
		_root.rotation.y = lerp_angle(_root.rotation.y, atan2(dir.x, dir.z), 0.18)

	if _is_human and _skeleton != null:
		_drive_rig(delta, moving)
	elif _anim != null:
		var target := ""
		if moving:
			target = _pick_anim("Run" if _boost else "Walk", "Idle")
		else:
			target = _pick_anim("Idle", "Walk")
		if target != "" and target != _last_anim:
			_anim.play(target, 0.22)
			_last_anim = target

	if _portrait:
		var face_pt := _root.position + Vector3(0, 1.62, 0.02)
		_camera.position = face_pt + Vector3(0, 0.02, 1.30)
		_camera.look_at(face_pt + Vector3(0, -0.01, 0))
	else:
		var target_pt := _root.position + Vector3(0, 1.15, 0)
		var horiz := _dist * cos(_pitch)
		_camera.position = target_pt + Vector3(sin(_yaw) * horiz, sin(_pitch) * _dist + 0.45, cos(_yaw) * horiz)
		_camera.look_at(target_pt + Vector3(0, 0.25, 0))

	if _fox_root != null:
		_fox_t += delta * 0.55
		_fox_root.position.x = -7.0 + sin(_fox_t) * 5.0
		_fox_root.rotation.y = 1.57 if cos(_fox_t) >= 0.0 else -1.57

	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and _toast != null:
			_toast.visible = false

	if _hud_fps != null:
		var suffix := " · RUN" if _boost else ""
		_hud_fps.text = str(int(Engine.get_frames_per_second())) + " FPS" + suffix
