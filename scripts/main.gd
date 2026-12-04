extends Node3D

# 写实捏人换装原型 · Godot 4 主场景（横屏）
# 人 = 真实 glTF 模型（带 Skeleton3D + AnimationPlayer），不是程序化拼的几何体。
# 场景、光照、装备、UI 全部在这里构建，Main.tscn 只挂本脚本。

const MODEL_SOLDIER := "res://assets/models/Soldier.glb"
const MODEL_CESIUM := "res://assets/models/CesiumMan.glb"
const MODEL_FOX := "res://assets/models/Fox.glb"

const DESIGN_W := 1280.0
const DESIGN_H := 720.0

var _vw := DESIGN_W
var _vh := DESIGN_H

var _root: Node3D                 # 角色根节点：位置 / 朝向 / 体型缩放
var _holder: Node3D               # 模型容器：导入缩放
var _model: Node3D                # 当前人物模型实例
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _camera: Camera3D
var _body_mat: StandardMaterial3D

var _fox_root: Node3D
var _fox_anim: AnimationPlayer
var _fox_t := 0.0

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
var _smoke_printed := false

var _font: Font
var _current_model_path := MODEL_SOLDIER

var _ui: CanvasLayer
var _hud_fps: Label
var _hud_meta: Label
var _panel: PanelContainer
var _panel_body: VBoxContainer
var _panel_mode := ""
var _sliders := {}
var _slot_labels := {}

var _face := {}
var _outfit_idx := 0
var _slot_states: Array = [0, 0, 0, 0]
var _parts := {}                  # 挂到骨骼上的真实 3D 装备网格
var _part_mats := {}

# 15 个捏脸 / 体型滑条
var _face_defs := [
	{"k": "height",   "n": "身高",   "min": 0.86, "max": 1.16, "v": 1.00},
	{"k": "weight",   "n": "胖瘦",   "min": 0.82, "max": 1.28, "v": 1.00},
	{"k": "head",     "n": "头大小", "min": 0.80, "max": 1.25, "v": 1.00},
	{"k": "shoulder", "n": "肩宽",   "min": 0.82, "max": 1.25, "v": 1.00},
	{"k": "chest",    "n": "胸围",   "min": 0.85, "max": 1.20, "v": 1.00},
	{"k": "waist",    "n": "腰围",   "min": 0.85, "max": 1.20, "v": 1.00},
	{"k": "leg",      "n": "腿长",   "min": 0.86, "max": 1.18, "v": 1.00},
	{"k": "arm",      "n": "臂长",   "min": 0.86, "max": 1.18, "v": 1.00},
	{"k": "skin",     "n": "肤色",   "min": 0.00, "max": 1.00, "v": 0.40},
	{"k": "tone",     "n": "衣色",   "min": 0.00, "max": 1.00, "v": 0.25},
	{"k": "gear",     "n": "装备色", "min": 0.00, "max": 1.00, "v": 0.55},
	{"k": "metallic", "n": "金属感", "min": 0.00, "max": 1.00, "v": 0.30},
	{"k": "hat",      "n": "头饰大小", "min": 0.60, "max": 1.60, "v": 1.00},
	{"k": "cape",     "n": "披风长", "min": 0.60, "max": 1.70, "v": 1.00},
	{"k": "prop",     "n": "道具长", "min": 0.60, "max": 1.60, "v": 1.00}
]

var _outfits := [
	{"n": "城市通勤", "top": Color8(47, 74, 99),   "gear": Color8(200, 205, 210), "slots": [1, 1, 0, 0]},
	{"n": "周末卫衣", "top": Color8(184, 92, 72),  "gear": Color8(232, 228, 216), "slots": [2, 0, 1, 0]},
	{"n": "户外夹克", "top": Color8(76, 107, 74),  "gear": Color8(107, 97, 82),   "slots": [1, 2, 1, 1]},
	{"n": "夜行黑",   "top": Color8(30, 34, 40),   "gear": Color8(21, 24, 28),    "slots": [2, 2, 2, 2]},
	{"n": "奶油针织", "top": Color8(230, 214, 189),"gear": Color8(138, 111, 92),  "slots": [1, 0, 0, 1]},
	{"n": "学院蓝",   "top": Color8(111, 146, 184),"gear": Color8(58, 63, 82),    "slots": [0, 1, 1, 0]},
	{"n": "暖冬大衣", "top": Color8(140, 91, 75),  "gear": Color8(42, 33, 28),    "slots": [2, 2, 2, 1]},
	{"n": "沙漠行动", "top": Color8(176, 158, 118),"gear": Color8(96, 84, 62),    "slots": [1, 2, 0, 2]}
]

var _slot_names := ["头饰", "肩甲", "披风", "手持"]
var _slot_styles := ["无", "轻装", "重装"]


func _ready() -> void:
	# 强制横屏（项目设置 + 运行时双保险）
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	get_viewport().size_changed.connect(_relayout)

	_vw = get_viewport().get_visible_rect().size.x
	_vh = get_viewport().get_visible_rect().size.y

	# 打包中文字体子集，避免 Godot 内置字体把中文显示成方块
	_font = load("res://assets/fonts/ui_zh.ttf") as Font

	for d in _face_defs:
		_face[d["k"]] = d["v"]

	_build_world()
	_build_character(MODEL_SOLDIER)
	_build_fox()
	_build_ui()
	_apply_face()
	_apply_outfit(0)

	# CI headless 冒烟测试靠这两行确认 _ready/_process 真的跑过，
	# 顺便把模型骨骼数与动画数打进日志（证明是带动画的真 3D 模型）。
	print("[SMOKE] _ready ok: model=%s bones=%d anims=%d" % [
		_current_model_path,
		_skeleton.get_bone_count() if _skeleton != null else 0,
		_anim.get_animation_list().size() if _anim != null else 0
	])


# ---------------------------------------------------------------- 世界
func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_color = Color8(150, 175, 195)
	env.ambient_light_energy = 0.65
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 38, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color8(141, 154, 118)
	ground_mat.roughness = 1.0
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	ground.material_override = ground_mat
	add_child(ground)

	var path_mat := StandardMaterial3D.new()
	path_mat.albedo_color = Color8(200, 189, 163)
	var path_mesh := MeshInstance3D.new()
	var pp := PlaneMesh.new()
	pp.size = Vector2(4, 48)
	path_mesh.mesh = pp
	path_mesh.position = Vector3(0, 0.012, 0)
	path_mesh.material_override = path_mat
	add_child(path_mesh)

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color8(107, 81, 56)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color8(79, 122, 72)
	var leaf_mat2 := StandardMaterial3D.new()
	leaf_mat2.albedo_color = Color8(95, 139, 78)
	var trunk_geo := CylinderMesh.new()
	trunk_geo.top_radius = 0.16
	trunk_geo.bottom_radius = 0.23
	trunk_geo.height = 2.1
	var leaf_geo := CylinderMesh.new()
	leaf_geo.top_radius = 0.0
	leaf_geo.bottom_radius = 1.05
	leaf_geo.height = 2.5

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204
	for i in range(20):
		var tx := rng.randf_range(-26.0, 26.0)
		var tz := rng.randf_range(-26.0, 26.0)
		if absf(tx) < 3.5:
			tx += 5.0 if tx >= 0.0 else -5.0
		var t := MeshInstance3D.new()
		t.mesh = trunk_geo
		t.material_override = trunk_mat
		t.position = Vector3(tx, 1.05, tz)
		add_child(t)
		var c := MeshInstance3D.new()
		c.mesh = leaf_geo
		c.material_override = leaf_mat2 if i % 3 == 0 else leaf_mat
		c.position = Vector3(tx, 3.0, tz)
		c.scale = Vector3.ONE * rng.randf_range(0.8, 1.3)
		add_child(c)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color8(185, 176, 160)
	var wall_geo := BoxMesh.new()
	wall_geo.size = Vector3(58, 2.6, 0.5)
	for spec in [[Vector3(0, 1.3, -29), Vector3(1, 1, 1)], [Vector3(-29, 1.3, 0), Vector3(0.5, 2.6, 58)], [Vector3(29, 1.3, 0), Vector3(0.5, 2.6, 58)]]:
		var w := MeshInstance3D.new()
		var g := BoxMesh.new()
		g.size = spec[1]
		w.mesh = g
		w.material_override = wall_mat
		w.position = spec[0]
		add_child(w)

	_camera = Camera3D.new()
	_camera.fov = 58
	_camera.current = true
	add_child(_camera)


# ---------------------------------------------------------------- 人物（真 3D 模型）
func _build_character(path: String) -> void:
	_current_model_path = path
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_parts.clear()
	_part_mats.clear()
	_last_anim = ""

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

	# 取身体材质副本，保留原贴图，只改 albedo 色调
	var mi := _find_of_type(_model, "MeshInstance3D") as MeshInstance3D
	if mi != null:
		var src := mi.get_active_material(0)
		if src is StandardMaterial3D:
			_body_mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
		else:
			_body_mat = StandardMaterial3D.new()
		_body_mat.albedo_color = Color8(232, 184, 155)
		mi.material_override = _body_mat

	if _anim != null:
		var names := _anim.get_animation_list()
		if names.size() > 0:
			_anim.play(names[0], 0.2)

	_build_attachments()
	_root.position = Vector3(0, 0, 6)


func _build_attachments() -> void:
	if _skeleton == null:
		return
	# 四类装备都是真实 MeshInstance3D，挂到骨骼上，随动画一起摆
	var defs := [
		{"k": "hat", "bone": "Head", "mesh": "sphere", "size": Vector3(0.52, 0.30, 0.52), "off": Vector3(0, 0.28, 0)},
		{"k": "pad", "bone": "LeftArm", "mesh": "box", "size": Vector3(0.42, 0.22, 0.42), "off": Vector3(0, 0.18, 0)},
		{"k": "cape", "bone": "Spine2", "mesh": "box", "size": Vector3(0.86, 1.15, 0.10), "off": Vector3(0, -0.25, -0.34)},
		{"k": "prop", "bone": "RightHand", "mesh": "cylinder", "size": Vector3(0.07, 0.90, 0.07), "off": Vector3(0, -0.35, 0)}
	]
	for d in defs:
		var idx := _find_bone_like(d["bone"])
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


func _find_bone_like(fragment: String) -> int:
	if _skeleton == null:
		return -1
	var direct := _skeleton.find_bone(fragment)
	if direct >= 0:
		return direct
	for i in range(_skeleton.get_bone_count()):
		var bn := _skeleton.get_bone_name(i)
		if bn.contains(fragment):
			return i
	return -1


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

	_hud_meta = _label("Avatar DressUp  ·  com.yuanbao.avatardressup  ·  v0.2.0  ·  签名固定", 13, Color8(180, 205, 220))
	_hud_meta.position = Vector2(16, 10)
	base.add_child(_hud_meta)

	_hud_fps = _label("-- FPS", 15, Color8(143, 227, 192))
	_hud_fps.position = Vector2(_vw - 120, 10)
	base.add_child(_hud_fps)

	var hint := _label("左摇杆走动 · 右侧拖动转视角 · 右下切动作 / 捏脸 / 换装", 13, Color8(225, 238, 245))
	hint.position = Vector2(_vw * 0.5 - 230, 36)
	base.add_child(hint)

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

	# 右下按钮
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

	# 左侧滑出面板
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


func _clear_panel() -> void:
	for c in _panel_body.get_children():
		_panel_body.remove_child(c)
		c.queue_free()
	_sliders.clear()
	_slot_labels.clear()


func _add_slider_row(d: Dictionary) -> void:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lab := _label(d["n"], 12, Color8(195, 214, 224))
	lab.custom_minimum_size = Vector2(70, 0)
	h.add_child(lab)
	var s := HSlider.new()
	s.min_value = d["min"]
	s.max_value = d["max"]
	s.step = 0.01
	s.value = float(_face[d["k"]])
	s.custom_minimum_size = Vector2(150, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(_on_slider.bind(d["k"]))
	h.add_child(s)
	var val := _label("%.2f" % float(_face[d["k"]]), 11, Color8(143, 227, 192))
	val.custom_minimum_size = Vector2(38, 0)
	h.add_child(val)
	_panel_body.add_child(h)
	_sliders[d["k"]] = val


func _on_face() -> void:
	if _panel_mode == "face":
		_panel.visible = false
		_panel_mode = ""
		return
	_panel_mode = "face"
	_panel.visible = true
	_clear_panel()
	_panel_body.add_child(_label("捏脸 / 体型 · 15 项（骨骼缩放 + 材质 + 装备）", 12, Color8(127, 151, 168)))
	for d in _face_defs:
		_add_slider_row(d)
	_panel_body.add_child(_label("注：示例模型无 BlendShape，五官级捏脸需换写实角色资产", 11, Color8(240, 201, 135)))


func _on_outfit() -> void:
	if _panel_mode == "outfit":
		_panel.visible = false
		_panel_mode = ""
		return
	_panel_mode = "outfit"
	_panel.visible = true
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
	_panel_body.add_child(_label("独立槽位（点一下循环：无 / 轻装 / 重装）", 12, Color8(127, 151, 168)))
	for i in range(_slot_names.size()):
		var b := Button.new()
		b.text = _slot_names[i] + "：" + _slot_styles[_slot_states[i]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_slot.bind(i))
		_panel_body.add_child(b)
		_slot_labels[i] = b


func _on_slider(value: float, key: String) -> void:
	_face[key] = value
	if _sliders.has(key):
		_sliders[key].text = "%.2f" % value
	_apply_face()


func _on_preset(i: int) -> void:
	_outfit_idx = i
	_slot_states = (_outfits[i]["slots"] as Array).duplicate()
	_apply_outfit(i)
	if _panel_mode == "outfit":
		_render_outfit_panel()


func _on_slot(i: int) -> void:
	_slot_states[i] = (_slot_states[i] + 1) % 3
	_apply_outfit(_outfit_idx)
	if _slot_labels.has(i):
		_slot_labels[i].text = _slot_names[i] + "：" + _slot_styles[_slot_states[i]]


func _on_action() -> void:
	_boost = not _boost


func _on_swap() -> void:
	var next := MODEL_CESIUM if _current_model_path == MODEL_SOLDIER else MODEL_SOLDIER
	_build_character(next)
	_apply_face()
	_apply_outfit(_outfit_idx)


# ---------------------------------------------------------------- 捏脸 / 换装应用
func _apply_face() -> void:
	if _root == null:
		return
	_root.scale = Vector3(float(_face["weight"]), float(_face["height"]), float(_face["weight"]))

	if _body_mat != null:
		var light: float = 0.86 - float(_face["skin"]) * 0.30
		_body_mat.albedo_color = Color.from_hsv(0.07, 0.32, light)
		_body_mat.metallic = float(_face["metallic"]) * 0.35

	var keys := ["hat", "pad", "cape", "prop"]
	for k in _parts.keys():
		var part: MeshInstance3D = _parts[k]
		if part == null or not is_instance_valid(part):
			continue
		var base_scale := Vector3.ONE
		if k == "hat":
			base_scale = Vector3(0.52, 0.30, 0.52) * float(_face["hat"])
		elif k == "cape":
			base_scale = Vector3(0.86, 1.15 * float(_face["cape"]), 0.10)
		elif k == "prop":
			base_scale = Vector3(0.07, 0.90 * float(_face["prop"]), 0.07)
		elif k == "pad":
			base_scale = Vector3(0.42 * float(_face["shoulder"]), 0.22, 0.42)
		var j := keys.find(k)
		var boost := 1.0
		if j >= 0 and j < _slot_states.size() and _slot_states[j] == 2:
			boost = 1.25
		part.scale = base_scale * boost
		var m: StandardMaterial3D = _part_mats[k]
		if m != null:
			m.albedo_color = Color.from_hsv(fposmod(float(_face["gear"]) * 0.85, 1.0), 0.32, 0.35 + float(_face["tone"]) * 0.45)
			m.metallic = float(_face["metallic"])

	# 骨骼级捏脸：示例模型的动画若不写 scale，这些缩放会保留；
	# 若动画写 scale，每帧重新应用也能维持视觉效果。
	if _skeleton != null:
		_bone_scale("Head", Vector3.ONE * float(_face["head"]))
		_bone_scale("Spine2", Vector3(float(_face["chest"]), 1.0, float(_face["chest"])))
		_bone_scale("Hips", Vector3(float(_face["waist"]), 1.0, float(_face["waist"])))
		_bone_scale("LeftArm", Vector3(float(_face["shoulder"]), float(_face["arm"]), float(_face["shoulder"])))
		_bone_scale("RightArm", Vector3(float(_face["shoulder"]), float(_face["arm"]), float(_face["shoulder"])))
		_bone_scale("LeftUpLeg", Vector3(1.0, float(_face["leg"]), 1.0))
		_bone_scale("RightUpLeg", Vector3(1.0, float(_face["leg"]), 1.0))


func _bone_scale(fragment: String, sc: Vector3) -> void:
	var idx := _find_bone_like(fragment)
	if idx >= 0 and idx < _skeleton.get_bone_count():
		_skeleton.set_bone_pose_scale(idx, sc)


func _apply_outfit(i: int) -> void:
	var o: Dictionary = _outfits[i]
	if _body_mat != null:
		_body_mat.albedo_color = o["top"]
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
	_apply_face()


# ---------------------------------------------------------------- 动画 / 输入 / 主循环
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

	if _anim != null:
		var target := ""
		if moving:
			target = _pick_anim("Run" if _boost else "Walk", "Idle")
		else:
			target = _pick_anim("Idle", "Walk")
		if target != "" and target != _last_anim:
			_anim.play(target, 0.22)
			_last_anim = target

	# 每帧重新应用骨骼缩放，避免被动画轨道覆盖
	_apply_face()

	# 第三人称相机
	var target_pt := _root.position + Vector3(0, 1.15 * float(_face["height"]), 0)
	var horiz := _dist * cos(_pitch)
	_camera.position = target_pt + Vector3(sin(_yaw) * horiz, sin(_pitch) * _dist + 0.45, cos(_yaw) * horiz)
	_camera.look_at(target_pt + Vector3(0, 0.25, 0))

	# 狐狸在场景里来回跑，证明第二只模型也带骨骼动画
	if _fox_root != null:
		_fox_t += delta * 0.55
		_fox_root.position.x = -7.0 + sin(_fox_t) * 5.0
		_fox_root.rotation.y = 1.57 if cos(_fox_t) >= 0.0 else -1.57

	if _hud_fps != null:
		var suffix := " · RUN" if _boost else ""
		_hud_fps.text = str(int(Engine.get_frames_per_second())) + " FPS" + suffix
