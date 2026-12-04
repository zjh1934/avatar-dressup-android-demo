extends Node3D

# 写实捏人换装原型 · Godot 4 主场景（横屏）
#
# 人是「真实 3D 真人模型」：MakeHuman CC0 参数化人体网格
#   13,380 顶点 / 26,756 三角面 / 34 个真实 morph targets / 23 根骨骼蒙皮。
# 不是用代码拼出来的几何体。捏脸滑条直接驱动 glTF morph target 顶点位移。
# 生成脚本见 tools/build_human_glb.py，源资产与许可见 assets/models/README.md。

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

var _morph_mesh: MeshInstance3D
var _morph_index := {}
var _morph_count := 0
var _face_values := {}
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
var _panel: PanelContainer
var _panel_body: VBoxContainer
var _panel_mode := ""
var _sliders := {}
var _slot_labels := {}

# 17 个双向滑条 → 34 个真实 MakeHuman morph targets
var _face_defs := [
	{"k": "face_width", "n": "脸宽",   "neg": "face_width_narrow", "pos": "face_width_wide",  "cat": "face"},
	{"k": "face_fat",   "n": "脸颊",   "neg": "face_fat_thin",     "pos": "face_fat_full",   "cat": "face"},
	{"k": "face_age",   "n": "年龄感", "neg": "face_age_young",    "pos": "face_age_old",    "cat": "face"},
	{"k": "cheek",      "n": "颧骨",   "neg": "cheek_low",         "pos": "cheek_high",      "cat": "face"},
	{"k": "chin",       "n": "下颌",   "neg": "chin_narrow",       "pos": "chin_wide",       "cat": "face"},
	{"k": "chin_len",   "n": "下巴长", "neg": "chin_short",        "pos": "chin_long",       "cat": "face"},
	{"k": "nose_h",     "n": "鼻高",   "neg": "nose_short",        "pos": "nose_long",       "cat": "face"},
	{"k": "nose_w",     "n": "鼻宽",   "neg": "nose_thin",         "pos": "nose_wide",       "cat": "face"},
	{"k": "eye",        "n": "眼大小", "neg": "eye_small",         "pos": "eye_large",       "cat": "face"},
	{"k": "mouth",      "n": "嘴宽",   "neg": "mouth_narrow",      "pos": "mouth_wide",      "cat": "face"},
	{"k": "shoulder",   "n": "肩宽",   "neg": "shoulder_narrow",   "pos": "shoulder_wide",   "cat": "body"},
	{"k": "waist",      "n": "腰围",   "neg": "waist_thin",        "pos": "waist_thick",     "cat": "body"},
	{"k": "leg",        "n": "腿长",   "neg": "leg_short",         "pos": "leg_long",        "cat": "body"},
	{"k": "hip",        "n": "臀围",   "neg": "hip_narrow",        "pos": "hip_wide",        "cat": "body"},
	{"k": "bust",       "n": "胸围",   "neg": "bust_small",        "pos": "bust_large",      "cat": "body"},
	{"k": "muscle",     "n": "肌肉",   "neg": "muscle_low",        "pos": "muscle_high",     "cat": "body"},
	{"k": "belly",      "n": "腹部",   "neg": "belly_flat",        "pos": "belly_round",     "cat": "body"}
]

var _outfit_idx := 0
var _slot_states: Array = [0, 0, 0, 0]
var _parts := {}
var _part_mats := {}

var _outfits := [
	{"n": "城市通勤", "gear": Color8(200, 205, 210), "slots": [1, 1, 0, 0]},
	{"n": "周末卫衣", "gear": Color8(232, 228, 216), "slots": [2, 0, 1, 0]},
	{"n": "户外夹克", "gear": Color8(107, 97, 82),   "slots": [1, 2, 1, 1]},
	{"n": "夜行黑",   "gear": Color8(21, 24, 28),    "slots": [2, 2, 2, 2]},
	{"n": "奶油针织", "gear": Color8(138, 111, 92),  "slots": [1, 0, 0, 1]},
	{"n": "学院蓝",   "gear": Color8(58, 63, 82),    "slots": [0, 1, 1, 0]},
	{"n": "暖冬大衣", "gear": Color8(42, 33, 28),    "slots": [2, 2, 2, 1]},
	{"n": "沙漠行动", "gear": Color8(96, 84, 62),    "slots": [1, 2, 0, 2]}
]

var _slot_names := ["头饰", "肩甲", "披风", "手持"]
var _slot_styles := ["无", "轻装", "重装"]

# ---- PNG 人物卡 / 服装卡系统 ----
# 卡面是独立 PNG/JPG 美术资产，UI 里点卡 → 3D 角色实时换装 / 换人。
# 同一套卡面也放在 unity/Assets/StreamingAssets/Cards 供正式引擎工程复用。
const CARD_DIR := "res://assets/cards/"
var _card_defs := [
	{"t": "char", "n": "都市·男", "img": "char_male.jpg",     "v": "human"},
	{"t": "char", "n": "备选角色", "img": "char_female.jpg",   "v": "cesium"},
	{"t": "outfit", "n": "炭灰风衣", "img": "outfit_trench.jpg",  "v": 0},
	{"t": "outfit", "n": "周末卫衣", "img": "outfit_hoodie.jpg",  "v": 1},
	{"t": "outfit", "n": "户外夹克", "img": "outfit_field.jpg",   "v": 2},
	{"t": "outfit", "n": "夜行黑",   "img": "outfit_leather.jpg", "v": 3},
	{"t": "outfit", "n": "奶油针织", "img": "outfit_knit.jpg",    "v": 4},
	{"t": "outfit", "n": "暖冬大衣", "img": "outfit_coat.jpg",    "v": 5}
]
var _card_buttons: Array = []
var _card_strip: PanelContainer
var _card_rect := Rect2()

# HumanRealistic.glb 里 morph targets 的固定顺序（与 tools/build_human_glb.py
# 的 MORPH_DEFS 一一对应）。按索引绑定，避免依赖 Godot 对 extras.targetNames
# 的命名策略；不同 Godot 版本可能把 morph 命名为 "Morph 0" 之类。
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
		_face_values[d["k"]] = 0.5

	_build_world()
	_build_character(MODEL_HUMAN)
	_build_fox()
	_build_ui()
	_apply_morphs()
	_apply_outfit(0)

	# CI headless 冒烟测试靠这行确认：真模型加载、骨骼数、动画段数、morph 数
	print("[SMOKE] _ready ok: model=%s bones=%d anims=%d morphs=%d" % [
		_current_model_path.get_file(),
		_skeleton.get_bone_count() if _skeleton != null else 0,
		_anim.get_animation_list().size() if _anim != null else 0,
		_morph_count
	])
	if _morph_count > 0:
		# 真调用一次，证明 set_blend_shape_value 可用（不是只看数量）
		_morph_mesh.set_blend_shape_value(0, 0.0)
		print("[SMOKE] blend_shape_value called OK")


# ---------------------------------------------------------------- 世界：写实城市街区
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
	var defs := [
		{"k": "hat",  "bones": ["head", "Head", "mixamorig:Head"],
		 "mesh": "sphere", "size": Vector3(0.34, 0.20, 0.34), "off": Vector3(0, 0.11, 0)},
		{"k": "pad",  "bones": ["l_shoulder", "r_shoulder", "LeftArm", "mixamorig:LeftArm"],
		 "mesh": "box", "size": Vector3(0.30, 0.16, 0.30), "off": Vector3(0, 0.10, 0)},
		{"k": "cape", "bones": ["spine1", "spine2", "Spine2", "mixamorig:Spine2"],
		 "mesh": "box", "size": Vector3(0.60, 0.78, 0.07), "off": Vector3(0, -0.18, -0.20)},
		{"k": "prop", "bones": ["r_hand", "l_hand", "RightHand", "mixamorig:RightHand"],
		 "mesh": "cylinder", "size": Vector3(0.05, 0.62, 0.05), "off": Vector3(0, -0.24, 0)}
	]
	for d in defs:
		var idx := _find_bone_any(d["bones"])
		if idx < 0:
			continue
		var ba := BoneAttachment3D.new()
		_skeleton.add_child(ba)
		ba.bone_idx = idx

		var part := MeshInstance3D.new()
		if d["mesh"] == "sphere":
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			part.mesh = sm
		elif d["mesh"] == "cylinder":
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
		mat.albedo_color = Color8(200, 205, 210)
		mat.metallic = 0.3
		mat.roughness = 0.55
		part.material_override = mat
		ba.add_child(part)
		_parts[d["k"]] = part
		_part_mats[d["k"]] = mat


func _build_head_props() -> void:
	# 真人模型的可拆配件：短发壳 + 双眼球。主体仍是 MakeHuman 真人网格，
	# 这里只是 MakeHuman 系统资产里 hair / eyes proxy 的极简替身。
	if _skeleton == null:
		return
	var idx := _find_bone_any(["head", "Head", "mixamorig:Head"])
	if idx < 0:
		return
	var ba := BoneAttachment3D.new()
	_skeleton.add_child(ba)
	ba.bone_idx = idx

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color8(42, 32, 28)
	hair_mat.roughness = 0.9
	var hair := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.5
	hs.height = 1.0
	hair.mesh = hs
	hair.scale = Vector3(0.235, 0.205, 0.235)
	hair.position = Vector3(0, 0.075, -0.012)
	hair.material_override = hair_mat
	ba.add_child(hair)

	var white := StandardMaterial3D.new()
	white.albedo_color = Color8(238, 236, 230)
	white.roughness = 0.35
	var iris := StandardMaterial3D.new()
	iris.albedo_color = Color8(58, 40, 30)
	iris.roughness = 0.3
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
		pupil.material_override = iris
		ba.add_child(pupil)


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


# ---------------------------------------------------------------- 横屏 UI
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

	_hud_meta = _label("写实真人 · 城市街区 · PNG 卡片 · com.yuanbao.avatardressup · v0.4.0 · 固定签名", 13, Color8(180, 205, 220))
	_hud_meta.position = Vector2(16, 10)
	base.add_child(_hud_meta)

	_hud_fps = _label("-- FPS", 15, Color8(143, 227, 192))
	_hud_fps.position = Vector2(_vw - 120, 10)
	base.add_child(_hud_fps)

	var hint := _label("左摇杆走动 · 右侧拖动转视角 · 捏脸自动拉近脸部特写", 13, Color8(225, 238, 245))
	hint.position = Vector2(_vw * 0.5 - 250, 36)
	base.add_child(hint)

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

	var btn_defs := [
		{"t": "动作", "cb": "_on_action"},
		{"t": "捏脸", "cb": "_on_face"},
		{"t": "换装", "cb": "_on_outfit"},
		{"t": "角色", "cb": "_on_swap"}
	]
	for i in range(btn_defs.size()):
		var b := Button.new()
		b.text = btn_defs[i]["t"]
		b.position = Vector2(_vw - 356 + i * 88, _vh - 78)
		b.size = Vector2(82, 58)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(Callable(self, btn_defs[i]["cb"]))
		base.add_child(b)

	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 76)
	_panel.size = Vector2(310, _vh - 170)
	_panel.add_theme_stylebox_override("panel", _stylebox(Color8(14, 24, 32, 225), 12))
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


func _build_card_strip(base: Control) -> void:
	# 横屏底部：人物卡 + 服装卡，横向滚动，点卡即换装 / 换角色
	_card_strip = PanelContainer.new()
	_card_strip.add_theme_stylebox_override("panel", _stylebox(Color8(10, 18, 26, 220), 12))
	base.add_child(_card_strip)

	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_strip.add_child(outer)
	outer.add_child(_label("人物卡 / 服装卡 · 点卡即换（卡面为独立 PNG 资产）", 11, Color8(143, 227, 192)))

	var scroll_cards := HScrollContainer.new()
	scroll_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll_cards)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_cards.add_child(row)

	for i in range(_card_defs.size()):
		var d: Dictionary = _card_defs[i]
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(100, 138)
		b.size = Vector2(100, 138)
		b.mouse_filter = Control.MOUSE_FILTER_STOP

		var tex := TextureRect.new()
		tex.texture = load(CARD_DIR + d["img"]) as Texture2D
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.position = Vector2(2, 0)
		tex.size = Vector2(96, 112)
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tex)

		var name_l := _label(d["n"], 11, Color8(232, 240, 246))
		name_l.position = Vector2(0, 114)
		name_l.size = Vector2(100, 20)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(name_l)

		if d["t"] == "outfit":
			b.pressed.connect(_on_card_outfit.bind(int(d["v"]), i))
		else:
			b.pressed.connect(_on_card_char.bind(String(d["v"]), i))
		row.add_child(b)
		_card_buttons.append(b)

		# 人物卡与服装卡之间加一个分隔
		if i == 1:
			var sep := VSeparator.new()
			sep.custom_minimum_size = Vector2(12, 120)
			row.add_child(sep)

	_relayout_cards()
	print("[CARDS] loaded=%d" % _card_buttons.size())


func _relayout_cards() -> void:
	if _card_strip == null:
		return
	# 左侧留摇杆，右侧留动作按钮，卡片栏居中
	_card_strip.position = Vector2(180, _vh - 180)
	_card_strip.size = Vector2(maxf(320.0, _vw - 540.0), 170)
	_card_rect = Rect2(_card_strip.position, _card_strip.size)
	_refresh_cards()


func _refresh_cards() -> void:
	for i in range(_card_buttons.size()):
		var b: Button = _card_buttons[i]
		if b == null or not is_instance_valid(b):
			continue
		var d: Dictionary = _card_defs[i]
		var selected := false
		if d["t"] == "outfit":
			selected = int(d["v"]) == _outfit_idx
		else:
			selected = (String(d["v"]) == "human" and _current_model_path == MODEL_HUMAN) or \
				(String(d["v"]) == "cesium" and _current_model_path == MODEL_CESIUM)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color8(20, 34, 44, 210) if selected else Color8(0, 0, 0, 0)
		sb.set_corner_radius_all(8)
		sb.set_border_width_all(2)
		sb.border_color = Color8(143, 227, 192, 255) if selected else Color8(70, 92, 108, 160)
		b.add_theme_stylebox_override("normal", sb)
		var hover := sb.duplicate() as StyleBoxFlat
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", sb)
		b.modulate = Color(1, 1, 1, 1) if selected else Color(0.80, 0.86, 0.90, 1)


func _on_card_outfit(i: int, _card_i: int) -> void:
	_on_preset(i)
	_refresh_cards()


func _on_card_char(which: String, _card_i: int) -> void:
	var path := MODEL_HUMAN if which == "human" else MODEL_CESIUM
	_build_character(path)
	_apply_morphs()
	_apply_outfit(_outfit_idx)
	_refresh_cards()


func _relayout() -> void:
	var s := get_viewport().get_visible_rect().size
	if s.x < 10 or s.y < 10:
		return
	_vw = s.x
	_vh = s.y
	_joy_origin = Vector2(24.0, _vh - 164.0)
	if _hud_fps != null:
		_hud_fps.position = Vector2(_vw - 120, 10)
	if _panel != null:
		_panel.size = Vector2(310, _vh - 170)
	_relayout_cards()


func _clear_panel() -> void:
	for c in _panel_body.get_children():
		_panel_body.remove_child(c)
		c.queue_free()
	_sliders.clear()
	_slot_labels.clear()


func _on_face() -> void:
	if _panel_mode == "face":
		_panel.visible = false
		_panel_mode = ""
		_portrait = false
		return
	_panel_mode = "face"
	_panel.visible = true
	_portrait = _is_human
	_clear_panel()
	_panel_body.add_child(_label("真·顶点级捏脸 · 34 个 MakeHuman morph targets", 12, Color8(127, 151, 168)))
	_panel_body.add_child(_label("脸部（滑条拉动时相机自动拉近）", 12, Color8(143, 227, 192)))
	for d in _face_defs:
		if d["cat"] == "face":
			_add_slider_row(d)
	_panel_body.add_child(_label("身体 / 体型", 12, Color8(143, 227, 192)))
	for d in _face_defs:
		if d["cat"] == "body":
			_add_slider_row(d)
	_panel_body.add_child(_label("滑条中点=中性；左右各驱动一个真实顶点位移目标", 11, Color8(240, 201, 135)))


func _add_slider_row(d: Dictionary) -> void:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lab := _label(d["n"], 12, Color8(195, 214, 224))
	lab.custom_minimum_size = Vector2(70, 0)
	h.add_child(lab)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.value = float(_face_values[d["k"]])
	s.custom_minimum_size = Vector2(150, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(_on_slider.bind(d["k"]))
	h.add_child(s)
	var val := _label("%.2f" % float(_face_values[d["k"]]), 11, Color8(143, 227, 192))
	val.custom_minimum_size = Vector2(38, 0)
	h.add_child(val)
	_panel_body.add_child(h)
	_sliders[d["k"]] = val


func _on_outfit() -> void:
	if _panel_mode == "outfit":
		_panel.visible = false
		_panel_mode = ""
		_portrait = false
		return
	_panel_mode = "outfit"
	_panel.visible = true
	_portrait = false
	_render_outfit_panel()


func _render_outfit_panel() -> void:
	_clear_panel()
	_panel_body.add_child(_label("一键套装 · 8 套", 12, Color8(127, 151, 168)))
	for i in range(_outfits.size()):
		var b := Button.new()
		b.text = ("● " if i == _outfit_idx else "○ ") + _outfits[i]["n"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_preset.bind(i))
		_panel_body.add_child(b)
	_panel_body.add_child(_label("独立槽位（无 / 轻装 / 重装）", 12, Color8(127, 151, 168)))
	for i in range(_slot_names.size()):
		var b := Button.new()
		b.text = _slot_names[i] + "：" + _slot_styles[_slot_states[i]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_slot.bind(i))
		_panel_body.add_child(b)
		_slot_labels[i] = b


func _on_slider(value: float, key: String) -> void:
	_face_values[key] = value
	if _sliders.has(key):
		_sliders[key].text = "%.2f" % value
	_apply_morphs()


func _on_preset(i: int) -> void:
	_outfit_idx = i
	_slot_states = (_outfits[i]["slots"] as Array).duplicate()
	_apply_outfit(i)
	if _panel_mode == "outfit":
		_render_outfit_panel()
	_refresh_cards()


func _on_slot(i: int) -> void:
	_slot_states[i] = (_slot_states[i] + 1) % 3
	_apply_outfit(_outfit_idx)
	if _slot_labels.has(i):
		_slot_labels[i].text = _slot_names[i] + "：" + _slot_styles[_slot_states[i]]


func _on_action() -> void:
	_boost = not _boost


func _on_swap() -> void:
	# 写实真人（默认）→ 西装人形 → 军装人形 → 回到写实真人
	var next := MODEL_CESIUM
	if _current_model_path == MODEL_CESIUM:
		next = MODEL_SOLDIER
	elif _current_model_path == MODEL_SOLDIER:
		next = MODEL_HUMAN
	_build_character(next)
	_apply_morphs()
	_apply_outfit(_outfit_idx)
	_refresh_cards()


# ---------------------------------------------------------------- morph 捏脸 / 换装
func _apply_morphs() -> void:
	if _morph_mesh == null:
		return
	for d in _face_defs:
		var v := float(_face_values[d["k"]])
		var neg_i := int(_morph_index.get(d["neg"], -1))
		var pos_i := int(_morph_index.get(d["pos"], -1))
		if neg_i >= 0:
			_morph_mesh.set_blend_shape_value(neg_i, clampf((0.5 - v) * 2.0, 0.0, 1.0))
		if pos_i >= 0:
			_morph_mesh.set_blend_shape_value(pos_i, clampf((v - 0.5) * 2.0, 0.0, 1.0))


func _apply_outfit(i: int) -> void:
	var o: Dictionary = _outfits[i]
	for k in _part_mats.keys():
		var m: StandardMaterial3D = _part_mats[k]
		if m != null:
			m.albedo_color = o["gear"]
	var keys := ["hat", "pad", "cape", "prop"]
	for j in range(keys.size()):
		if _parts.has(keys[j]):
			var part: MeshInstance3D = _parts[keys[j]]
			if part != null and is_instance_valid(part):
				part.visible = _slot_states[j] > 0


# ---------------------------------------------------------------- 动画 / 输入 / 主循环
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


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var joy_rect := Rect2(_joy_origin, Vector2(140, 140))
		if t.pressed:
			if _card_rect.has_point(t.position):
				# 卡片栏交给 Button 自己处理，不抢占为转视角
				pass
			elif joy_rect.has_point(t.position):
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

	# 真人模型：代码驱动 23 根骨骼做待机 / 走路 / 加速
	# Soldier / CesiumMan：沿用 glTF 自带的 Idle / Walk / Run 动画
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

	# 第三人称 / 捏脸正面特写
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

	if _hud_fps != null:
		var suffix := " · RUN" if _boost else ""
		_hud_fps.text = str(int(Engine.get_frames_per_second())) + " FPS" + suffix
