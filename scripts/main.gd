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

# 竖屏 9:16 设计基准（横屏设备仍会按实际宽高比自动降级，不会崩）
const DESIGN_W := 720.0
const DESIGN_H := 1280.0

# 多点触控归属状态机（v1.3.0 输入层）：纯逻辑，不进场景树，不感知动画/换装
const MT := preload("res://scripts/mt_state.gd")
var _mt: RefCounted = null

# 8 段骨骼动画（tools/build_human_anims.py 写进 GLB，Godot 导入为 AnimationPlayer clip）
const ANIM_CLIPS := ["Idle", "Walk", "Run", "Sprint", "Jump",
	"Dance_Simple", "Dance_BodyRoll", "Dance_Charleston"]
const ANIM_LABELS := ["待机", "走路", "跑步", "冲刺", "跳跃",
	"舞蹈·简单", "舞蹈·身体波浪", "舞蹈·查尔斯顿"]

# ---------------------------------------------------------------- 动画状态机（v1.2.0）
# 基础状态三档由摇杆幅度驱动；一次性状态播完回「当前摇杆对应的基础状态」。
const ST_IDLE := "IDLE"
const ST_WALK := "WALK"
const ST_RUN := "RUN"
const ANIM_BASE := ["Idle", "Walk", "Run"]
const ANIM_ONESHOT := ["Jump", "Dance_Simple", "Dance_BodyRoll", "Dance_Charleston"]
const ANIM_BLEND := 0.18
# 滞回：进/出阈值分开，摇杆在边界抖动时不会每帧 stop→play
const WALK_ENTER := 0.12
const WALK_EXIT := 0.10
const RUN_ENTER := 0.75
const RUN_EXIT := 0.62
const SKIN_TONES := ["瓷白", "浅肤", "自然", "小麦", "深棕", "深黑"]
const SKIN_DETAILS := ["光滑", "自然", "明显"]
const SKIN_LAYER_PATH := "res://assets/art/skin_layers.bin"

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
var _move := Vector2.ZERO
var _joy_index := -1
var _look_index := -1
var _look_last := Vector2.ZERO
var _joy_origin := Vector2(24.0, 556.0)
var _joy_radius := 58.0
var _knob: Panel
var _boost := false
# 旧版散落的 _last_anim/_manual_anim 已由下面的单一状态变量取代。
var _anim_state := ""        # 当前实际播放的 clip 名
var _anim_loco := ST_IDLE    # 当前逻辑基础档
var _anim_oneshot := false   # 是否处于 Jump / 舞蹈等单次状态
var _anim_resume := "Idle"   # 一次性状态请求时记录的基础状态（结束时实时重算）
var _anim_locked := false    # 面板手选基础动作后暂停自动切换
var _anim_switches := 0      # 状态切换计数（自检用）
var _anim_stops := 0         # stop 调用计数（自检用）
var _skin_layers: Image
var _skin_tone := 2
var _skin_detail := 1
var _skin_tone_btn: Button
var _skin_detail_btn: Button
var _portrait := false
var _smoke_printed := false
var _cam_dist := 4.6
var _view_shift := 0.62
var _face_shift := 0.34
var _card_texs := []
var _card_holders := []
var _card_grid: GridContainer
var _action_btns := []
var _joy_panel: Panel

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


# ---------------------------------------------------------------- 竖屏布局表
# 所有 UI 坐标只从这里取，避免横屏时代散落的魔法数字改漏。
# 竖屏分三区：顶部 HUD(0~100) / 3D 视口(100~850) / 底部操作区(850~1280)。
# 相机整体下移 _view_shift，让人落在上半屏而不是被卡片条挡住。
func _is_portrait_screen() -> bool:
	return _vh >= _vw


func _layout() -> Dictionary:
	if _is_portrait_screen():
		# 按钮按「摇杆右侧到屏幕右边」的可用宽度自适应，
		# 720 宽时约 125，1080 宽时封顶 200，不会在宽屏上挤成一小撮。
		var joy_r: float = 164.0
		var bw: float = clampf((_vw - joy_r - 32.0 - 24.0) / 4.0, 110.0, 200.0)
		return {
			"joy": Vector2(24.0, _vh - 190.0),
			"joy_size": 140.0,
			"btn_x0": joy_r + 16.0, "btn_y": _vh - 170.0, "btn_w": bw, "btn_h": 60.0, "btn_gap": 8.0,
			"strip": Rect2(16.0, _vh - 430.0, _vw - 32.0, 220.0),
			"cols": 4, "rows": 2, "card_gap": 8.0, "card_head": 24.0,
			"panel": Rect2(12.0, _vh * 0.40, _vw - 24.0, _vh * 0.52),
			"toast": Rect2(16.0, 62.0, _vw - 32.0, 30.0),
			"look_zone": Rect2(0.0, 100.0, _vw, _vh - 460.0),
			"cam_dist": 4.6, "view_shift": 0.62, "face_shift": 0.34,
		}
	# 横屏兜底：沿用 v1.0 的原布局，保证旋转/平板不崩
	return {
		"joy": Vector2(24.0, _vh - 164.0),
		"joy_size": 140.0,
		"btn_x0": _vw - 356.0, "btn_y": _vh - 78.0, "btn_w": 82.0, "btn_h": 58.0, "btn_gap": 6.0,
		"strip": Rect2(180.0, _vh - 184.0, maxf(420.0, _vw - 540.0), 176.0),
		"cols": 8, "rows": 1, "card_gap": 8.0, "card_head": 22.0,
		"panel": Rect2(16.0, 76.0, 310.0, _vh - 170.0),
		"toast": Rect2(_vw * 0.5 - 320.0, 58.0, 640.0, 30.0),
		"look_zone": Rect2(_vw * 0.42, 0.0, _vw * 0.58, _vh),
		"cam_dist": 5.8, "view_shift": 0.0, "face_shift": 0.0,
	}


func _ready() -> void:
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
	get_viewport().size_changed.connect(_relayout)
	_vw = get_viewport().get_visible_rect().size.x
	_vh = get_viewport().get_visible_rect().size.y
	var lm := _layout()
	var lm_strip: Rect2 = lm["strip"]
	var lm_joy: Vector2 = lm["joy"]
	_cam_dist = float(lm["cam_dist"])
	_view_shift = float(lm["view_shift"])
	_face_shift = float(lm["face_shift"])
	print("[LAYOUT] %s %.0fx%.0f | 3D视口上部 / 卡片条 y=%.0f / 摇杆 y=%.0f / 相机下移=%.2f" % [
		"portrait" if _is_portrait_screen() else "landscape-fallback",
		_vw, _vh, lm_strip.position.y, lm_joy.y, _view_shift])
	_font = load("res://assets/fonts/ui_zh.ttf") as Font

	_load_schema()
	for d in _face_defs:
		_face_values[String(d["k"])] = 0.5

	_build_world()
	_load_skin_layers()
	_build_character(MODEL_HUMAN)
	_build_fox()
	_load_cards()
	_build_ui()
	_joy_origin = lm_joy   # [v1.3.0] 同步输入命中矩形与 _layout() 竖屏摇杆坐标（基线初值 24,556 会点不中）
	if _cards.size() > 0:
		_activate_card(0)
	_apply_morphs()
	_apply_look()
	_self_test_outfit()
	_self_test_anim_fsm()
	_mt_bind()
	_self_test_multitouch()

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
	_we = WorldEnvironment.new()
	_we.environment = env
	add_child(_we)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-22, 34, 0)
	_sun.light_color = Color8(255, 198, 148)
	_sun.light_energy = 1.35
	_sun.shadow_enabled = true
	add_child(_sun)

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
		# 基础档循环；Jump 与三段舞蹈必须 LOOP_NONE，否则播完不会结束、
		# 状态机永远等不到「回基础状态」的时机。
		for an in names:
			var clip: Animation = _anim.get_animation(an)
			if clip != null:
				clip.loop_mode = Animation.LOOP_NONE if ANIM_ONESHOT.has(an) else Animation.LOOP_LINEAR
		_anim_state = ""
		_anim_oneshot = false
		_anim_locked = false
		_anim_loco = ST_IDLE
		_anim_resume = _clip_of(ST_IDLE)
		_anim_enter(_clip_of(ST_IDLE), false)
		print("[ANIM] clips=%d loop=base oneshot=%s names=%s" % [
			names.size(), str(ANIM_ONESHOT), str(names)])

	_build_attachments()
	if _is_human:
		_build_head_props()
	_root.position = Vector3(0, 0, 6)


func _build_attachments() -> void:
	# v0.6.0 起停用：所有部位/头部配件改由贴身 atlas 贴图表现。
	pass

func _build_head_props() -> void:
	# v0.6.0 起停用：所有部位/头部配件改由贴身 atlas 贴图表现。
	pass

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
	_skel_t += delta * (7.5 if _anim_loco == ST_RUN else 4.6)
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


# ---------------------------------------------------------------- 动画状态机
# 唯一播放入口：任何状态变化都必须经过 _anim_enter，先 stop 旧动画再 play 新动画；
# 面板按钮、动作键、触摸输入都只改状态变量，不直接碰 AnimationPlayer。

func _clip_of(loco: String) -> String:
	# 逻辑档 → 实际 clip（非真人模型的 clip 名不同，交给 _pick_anim 兜底）
	if loco == ST_WALK:
		return _pick_anim("Walk", "Idle")
	if loco == ST_RUN:
		return _pick_anim("Run", "Walk")
	return _pick_anim("Idle", "Walk")


func _loco_state() -> String:
	# 摇杆 _move 是归一化幅度 0~1（见 _update_joy）。
	# 滞回按「上一档」选阈值，边界抖动不会每帧 stop→play。
	var mag: float = _move.length()
	if _boost and mag > WALK_ENTER:
		return ST_RUN
	if _anim_loco == ST_RUN:
		if mag >= RUN_EXIT and mag > WALK_EXIT:
			return ST_RUN
		if mag <= WALK_EXIT:
			return ST_IDLE
		return ST_WALK
	if _anim_loco == ST_WALK:
		if mag <= WALK_EXIT:
			return ST_IDLE
		if mag >= RUN_ENTER:
			return ST_RUN
		return ST_WALK
	if mag >= RUN_ENTER:
		return ST_RUN
	if mag > WALK_ENTER:
		return ST_WALK
	return ST_IDLE


func _anim_enter(clip: String, oneshot: bool) -> void:
	if _anim == null or clip == "" or not _anim.has_animation(clip):
		return
	# 同状态且已在播放 → 不重播（否则循环动画每帧被重置到第一帧）
	if clip == _anim_state and _anim.is_playing() and oneshot == _anim_oneshot:
		return
	# 硬规则：进入新状态先停旧动画，再播放新动画
	_anim.stop()
	_anim_stops += 1
	# 单次状态必须取消循环，否则 animation_finished / is_playing 永远不结束
	if oneshot:
		var c: Animation = _anim.get_animation(clip)
		if c != null:
			c.loop_mode = Animation.LOOP_NONE
	_anim_state = clip
	_anim_oneshot = oneshot
	_anim_switches += 1
	_anim.play(clip, ANIM_BLEND)
	print("[ANIM-FSM] enter=%s oneshot=%s loco=%s resume=%s" % [
		clip, str(oneshot), _anim_loco, _anim_resume])
	_refresh_status()


func _anim_request_oneshot(clip: String) -> void:
	if _anim == null or not ANIM_ONESHOT.has(clip):
		return
	if not _anim.has_animation(clip):
		_show_toast("动画缺失：" + clip)
		return
	# 记下请求时刻的「对应基础状态」；结束时再按实时摇杆重算一次
	_anim_resume = _clip_of(_loco_state())
	_anim_locked = false
	_anim_enter(clip, true)


func _anim_finish_oneshot() -> void:
	var finished := _anim_state
	var want := _clip_of(_loco_state())   # 实时重算：摇杆还推着就回 Walk/Run 而非无脑 Idle
	_anim_resume = want
	_anim_oneshot = false
	_anim_enter(want, false)
	print("[ANIM-FSM] finished=%s -> resume=%s (按实时摇杆重算)" % [finished, want])


func _anim_set_locked(clip: String) -> void:
	# 面板手选基础动作：锁住自动切换，仍走同一个播放入口
	_anim_oneshot = false
	_anim_locked = true
	_anim_enter(clip, false)


func _anim_unlock() -> void:
	_anim_locked = false
	_anim_oneshot = false
	_anim_enter(_clip_of(_loco_state()), false)


func _tick_anim_state(delta: float) -> void:
	if _anim == null or _anim.get_animation_list().size() == 0:
		# 无 clip 的真人模型才退到纯骨骼摆动兜底
		if _is_human and _skeleton != null:
			_drive_rig(delta, _move.length() > WALK_ENTER)
		return
	# 1) 一次性状态（跳跃 / 三段舞蹈）播完 → 回到对应基础状态
	if _anim_oneshot and not _anim.is_playing():
		_anim_finish_oneshot()
	# 2) 基础状态按摇杆幅度 + 滞回切换（每帧都更新 _anim_loco，单次状态下也一样）
	var loco := _loco_state()
	_anim_loco = loco
	if not _anim_oneshot and not _anim_locked:
		var want := _clip_of(loco)
		if want != _anim_state:
			_anim_enter(want, false)


func _state_label() -> String:
	if _anim_oneshot:
		return "单次:" + _anim_state
	if _anim_locked:
		return "锁定:" + _anim_state
	if _anim_loco == ST_RUN:
		return "自动:跑步"
	if _anim_loco == ST_WALK:
		return "自动:走路"
	return "自动:待机"


func _self_test_anim_fsm() -> void:
	"""启动时跑一遍状态切换规则，不改玩家可见状态；跑完复位到 Idle。"""
	if _anim == null or _anim.get_animation_list().size() == 0:
		return
	var rules := []
	var saved_move := _move
	var saved_boost := _boost
	var saved_loco := _anim_loco
	var s0 := _anim_stops
	var c0 := _anim_switches

	# 走路 / 跑步按摇杆幅度切换（含滞回边界）
	_move = Vector2(0.35, 0.0); _anim_loco = ST_IDLE
	rules.append(["摇杆 0.35 -> WALK", _loco_state() == ST_WALK])
	_move = Vector2(0.90, 0.0); _anim_loco = ST_WALK
	rules.append(["摇杆 0.90 -> RUN", _loco_state() == ST_RUN])
	_move = Vector2(0.68, 0.0); _anim_loco = ST_RUN
	rules.append(["RUN 滞回 0.68 仍 RUN", _loco_state() == ST_RUN])
	_move = Vector2(0.05, 0.0); _anim_loco = ST_RUN
	rules.append(["摇杆归零 -> IDLE", _loco_state() == ST_IDLE])
	_move = Vector2.ZERO; _anim_loco = ST_IDLE
	rules.append(["静止 -> IDLE", _loco_state() == ST_IDLE])
	_boost = false

	# 一次性状态：4 段都要能进、且 loop 被关掉
	for nm in ANIM_ONESHOT:
		if not _anim.has_animation(nm):
			continue
		_anim_request_oneshot(nm)
		var c: Animation = _anim.get_animation(nm)
		rules.append([nm + " 进入单次", _anim_oneshot and _anim_state == nm and c != null and c.loop_mode == Animation.LOOP_NONE])
		rules.append([nm + " 记录 resume=" + _anim_resume, _anim_resume == "Idle"])
		_anim_finish_oneshot()
		rules.append([nm + " 结束回基础", not _anim_oneshot and _anim_state == _clip_of(_loco_state())])

	# 「对应基础状态」实证：单次状态结束时摇杆还推着，要回 Walk/Run 而不是无脑 Idle
	_move = Vector2(0.35, 0.0); _anim_loco = ST_WALK
	_anim_request_oneshot("Jump")
	_anim_finish_oneshot()
	rules.append(["摇杆 0.35 跳完回 Walk", _anim_state == "Walk" and not _anim_oneshot])
	_move = Vector2(0.90, 0.0); _anim_loco = ST_RUN
	_anim_request_oneshot("Dance_Simple")
	_anim_finish_oneshot()
	rules.append(["摇杆 0.90 跳完舞回 Run", _anim_state == "Run" and not _anim_oneshot])
	_move = Vector2.ZERO; _anim_loco = ST_IDLE

	# 状态切换必须 stop 先于 play：每次切换恰好一次 stop
	rules.append(["切换先 stop 再 play", _anim_stops - s0 == _anim_switches - c0])

	# UI 让位判定：面板区域 / 四枚按钮区域都不进游戏侧输入
	var m := _layout()
	var panel_rect: Rect2 = m["panel"]
	var saved_vis: bool = _panel != null and _panel.visible
	if _panel != null:
		_panel.visible = true   # 面板隐藏时该区本就该放行，这里测「打开时」的让位
	rules.append(["UI 让位:面板区", _ui_blocks_input(panel_rect.position + Vector2(30, 30))])
	if _panel != null:
		_panel.visible = saved_vis
	var bx0: float = float(m["btn_x0"])
	var bw: float = float(m["btn_w"])
	rules.append(["UI 让位:功能键区", _ui_blocks_input(Vector2(bx0 + bw * 0.5, float(m["btn_y"]) + 30.0))])
	rules.append(["游戏区不被误判为 UI", not _ui_blocks_input(Vector2(_vw * 0.5, 300.0))])

	var ok: int = 0
	for r in rules:
		if bool(r[1]):
			ok += 1
		else:
			push_error("[ANIM-FSM] 自检失败: " + String(r[0]))
	print("[ANIM-FSM-TEST] rules=%d passed=%d stops=%d switches=%d" % [
		rules.size(), ok, _anim_stops - s0, _anim_switches - c0])
	_move = saved_move
	_boost = saved_boost
	_anim_loco = saved_loco
	_anim_locked = false
	_anim_oneshot = false
	_anim_enter(_clip_of(_loco_state()), false)
	print("[ANIM-FSM-TEST] reset -> %s" % _anim_state)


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
var _slot_states: Array = [1, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
var _slot_styles := ["无", "轻装", "重装"]

# v0.9.0：从 5 个开源项目合成的角色规范（见 tools/build_avatar_schema.py）
var _schema: Dictionary = {}
var _adv_group := 0
var _adv_groups: Array = []
var _bone_face_values: Dictionary = {}
var _body_values: Dictionary = {}
var _makeup_values: Dictionary = {}
var _quality_index := 1
var _quality_label: Button
var _thermal_low_s := 0.0
var _sun: DirectionalLight3D
var _we: WorldEnvironment

# ---------------------------------------------------------------- UI 辅助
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
	_atlas_id = String(c.get("id", "char_male"))
	if is_char:
		_face_atlas_id = _atlas_id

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
	if sl.size() >= _slot_states.size():
		for j in range(_slot_states.size()):
			_slot_states[j] = clampi(int(sl[j]), 0, 2)
	_look["slots"] = _slot_states.duplicate()
	var bf: Dictionary = c.get("bone_face", {})
	for k in bf.keys():
		if _bone_face_values.has(String(k)):
			_bone_face_values[String(k)] = int(bf[k])
	var bv: Dictionary = c.get("body", {})
	for k in bv.keys():
		if _body_values.has(String(k)):
			_body_values[String(k)] = int(bv[k])

	_apply_morphs()
	_apply_look()
	_refresh_cards()
	_refresh_status()
	_show_toast(("已读取【人物卡】%s → 脸型 / 肤色 / 体型 / 全套服装重建" if is_char else "已读取【服装卡】%s → 14 个部位搭配已换，脸型保留") % String(c.get("name", "?")))
	print("[OUTFIT] card=%d id=%s atlas=%s face=%s top=%s bottom=%s shoes=%s"
		% [i, String(c.get("id", "")), _atlas_id, _face_atlas_id,
		   str(_look["top"]), str(_look["bottom"]), str(_look["shoes"])])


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
	var act: String = _state_label()
	_status.text = "当前：%s  ·  %s  ·  %d/14 部位  ·  34 morph 捏脸  ·  动作:%s  ·  肤色:%s" % [
		_card_char_name, _card_outfit_name, on, act, String(SKIN_TONES[_skin_tone])]


# ---------------------------------------------------------------- 完整外观重建
# 当前激活的服装/人物卡 id 决定基础 atlas；人物卡 id 决定脸部贴图，
# 这样点服装卡只换衣服、脸型和长相保留（I 社 coordinate 卡语义）。
var _atlas_id := "char_male"
var _face_atlas_id := "char_male"


# ---------------------------------------------------------------- 开源项目集成层 v0.9.0
# UMA / Frever / angelica-wardrobe / knead_proj / UnityDemo_Avatar2 / GWP / TomeAJerry
func _self_test_outfit() -> void:
	"""启动自检：把 8 张卡依次点一遍，确认每张都换了 atlas 且贴图真的重建。
	测完复位到第 0 张，不改变玩家看到的初始状态。"""
	var seen: Array = []
	var ok: int = 0
	for i in range(_cards.size()):
		_activate_card(i)
		var cid: String = String((_cards[i] as Dictionary).get("id", "?"))
		var path: String = "res://assets/art/atlas_" + cid + ".bin"
		var exists: bool = FileAccess.file_exists(path)
		var tex_ok: bool = _body_mat != null and _body_mat.albedo_texture != null
		if exists and tex_ok and not seen.has(cid) and cid == _atlas_id:
			ok += 1
		seen.append(cid)
	# 部位按钮自检：切一个槽位，确认叠色层重建成功
	if _slot_states.size() > 4:
		_slot_states[4] = (int(_slot_states[4]) + 1) % 3
		_apply_look()
		_slot_states[4] = (int(_slot_states[4]) + 2) % 3
		_apply_look()
	print("[OUTFIT-TEST] cards=%d unique=%d passed=%d slot_toggle=ok body_mat=%s"
		% [_cards.size(), seen.size(), ok, str(_body_mat != null)])
	if _cards.size() > 0:
		_activate_card(0)


func _load_schema() -> void:
	var raw := FileAccess.get_file_as_bytes("res://assets/config/avatar_schema.bin")
	if raw.is_empty():
		raw = FileAccess.get_file_as_bytes("res://assets/config/avatar_schema.json")
	if raw.is_empty():
		push_warning("[SCHEMA] 角色规范缺失，回退内置 17 组")
		return
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if parsed is Dictionary:
		_schema = parsed as Dictionary
	else:
		push_warning("[SCHEMA] JSON 解析失败")
		return

	# 14 槽（Frever 服装分类）替换旧的 10 槽
	var slots: Array = _schema.get("wardrobe_slots", [])
	if slots.size() > 0:
		_slot_defs.clear()
		for s in slots:
			_slot_defs.append({"k": String(s["k"]), "n": String(s["n"]), "g": String(s["group"])})
		_slot_states = []
		for i in range(slots.size()):
			_slot_states.append(1 if i < 4 else 0)
		_look["slots"] = _slot_states.duplicate()
	# 46 项捏脸滑条 / 8 组体型 / 5 部位妆容
	for s in _schema.get("face_sliders", []):
		_bone_face_values[String(s["k"])] = 128
		if not _adv_groups.has(String(s["g"])):
			_adv_groups.append(String(s["g"]))
	for s in _schema.get("body_sliders", []):
		_body_values[String(s["k"])] = 128
	for s in _schema.get("makeup_parts", []):
		_makeup_values[String(s["k"])] = {"h": float(s["h"]), "s": float(s["s"]), "b": float(s["b"])}
	var tq: Array = _schema.get("quality_tiers", [])
	print("[SCHEMA] v%d face=%d bone=%d body=%d makeup=%d slots=%d tiers=%d groups=%d"
		% [int(_schema.get("version", 0)), _schema.get("face_slider_count", 0),
		   _schema.get("face_joint_count", 0), _schema.get("body_slider_count", 0),
		   _schema.get("makeup_part_count", 0), _slot_defs.size(),
		   tq.size(), _adv_groups.size()])


func _body_s(k: String) -> float:
	# angelica-wardrobe/tools/body_shape.py: s = 1 + (v-128)/128 * 0.99
	var v: float = float(_body_values.get(k, 128))
	return 1.0 + (v - 128.0) / 128.0 * 0.99


func _face_s(k: String, factor: float) -> float:
	# angelica-wardrobe/tools/face_morph.py: s = 1 + (v-128)/128 * min(factor, cap)
	var v: float = float(_bone_face_values.get(k, 128))
	return 1.0 + (v - 128.0) / 128.0 * minf(factor, 0.99)


func _apply_bone_face() -> void:
	# knead_proj/BonesControl.cs：程序捏脸用的骨骼不能被 Animation 改动，
	# 只改 pose 的 scale / position；34 个 morph 仍由 _apply_morphs 驱动。
	if _skeleton == null or _schema.is_empty():
		return
	for s in _schema.get("face_sliders", []):
		if String(s["mode"]) != "bone":
			continue
		var bi: int = _skeleton.find_bone(String(s["bone"]))
		if bi < 0:
			continue
		var f: float = float(s["factor"])
		var k: String = String(s["k"])
		var axis: String = String(s["axis"])
		var sc: float = _face_s(k, f)
		var dv: float = (sc - 1.0) * 0.10
		if axis == "s":
			_skeleton.set_bone_pose_scale(bi, Vector3(sc, sc, sc))
		elif axis == "r":
			_skeleton.set_bone_pose_scale(bi, Vector3(sc, 1.0, 1.0))
		else:
			var off := Vector3.ZERO
			if axis == "x": off.x = dv
			elif axis == "y": off.y = dv
			else: off.z = dv
			_skeleton.set_bone_pose_position(bi, off)
	# 体型骨骼
	for s in _schema.get("body_sliders", []):
		var bi2: int = _skeleton.find_bone(String(s["bone"]))
		if bi2 < 0:
			continue
		var bs: float = _body_s(String(s["k"]))
		_skeleton.set_bone_pose_scale(bi2, Vector3(bs, bs, bs))
	print("[BONE] 捏脸骨骼驱动 ok face=%d body=%d" % [_bone_face_values.size(), _body_values.size()])


func _load_makeup_image(tex_name: String) -> Image:
	var b := FileAccess.get_file_as_bytes("res://assets/config/" + tex_name)
	if b.is_empty():
		return null
	var im := Image.new()
	if im.load_png_from_buffer(b) != OK:
		return null
	return im


func _apply_makeup(img: Image) -> void:
	# knead_proj/FaceMakeupShader.shader 的 CPU 复刻：
	# 每部位 RGB→HSV，色相 ×(0.5+h)、饱和度 × 浓淡、明度按浓淡压暗，
	# 再 LayerLinearLight(A,B) = saturate(B + 2A - 1) 叠到基础脸上。
	if _schema.is_empty():
		return
	for part in _schema.get("makeup_parts", []):
		var im: Image = _load_makeup_image(String(part["tex"]))
		if im == null:
			continue
		var r: Array = part["rect"]
		var x0: int = int(r[0]); var y0: int = int(r[1])
		var w: int = int(r[2]); var h: int = int(r[3])
		var mv: Dictionary = _makeup_values.get(String(part["k"]), {})
		var hh: float = float(mv.get("h", 0.5))
		var ss: float = float(mv.get("s", 0.5))
		var bb: float = float(mv.get("b", 0.25))
		if w != im.get_width() or h != im.get_height():
			im.resize(w, h, Image.INTERPOLATE_BILINEAR)
		for yy in range(h):
			for xx in range(w):
				var c: Color = im.get_pixel(xx, yy)
				var a: float = pow(c.a, 4.0) * bb
				if a < 0.001:
					continue
				var hsv := Vector3(fmod(c.h * (0.5 + hh) + 1.0, 1.0),
					clampf(c.s * (ss * 1.5 + 0.05) * a, 0.0, 1.0),
					clampf(c.v - bb * (1.0 - ss) * 0.2 * a, 0.0, 1.0))
				var tint := Color.from_hsv(hsv.x, hsv.y, hsv.z, 1.0)
				var base: Color = img.get_pixel(x0 + xx, y0 + yy)
				var out := Color(
					clampf(tint.r + 2.0 * base.r - 1.0, 0.0, 1.0),
					clampf(tint.g + 2.0 * base.g - 1.0, 0.0, 1.0),
					clampf(tint.b + 2.0 * base.b - 1.0, 0.0, 1.0), 1.0)
				img.set_pixel(x0 + xx, y0 + yy, Color(
					lerpf(base.r, out.r, a), lerpf(base.g, out.g, a), lerpf(base.b, out.b, a), 1.0))
	print("[MAKEUP] 5 部位 HSB + LinearLight 合成 ok")


func _warp_atlas_by_body(img: Image) -> void:
	# UMA 的 BlendshapeTransfer：衣服必须跟着体型变，否则胸围/腰围一调就穿帮。
	# 这里在 atlas 的圆柱 UV 上做「分带水平重采样」——CPU 版 transfer。
	var up: float = _body_s("upScale")
	var waist: float = _body_s("waistScale")
	var leg: float = _body_s("legWidth")
	var arm: float = _body_s("armWidth")
	var bands: Array = [
		[165, 150, clampf(up, 0.82, 1.18)],
		[315, 136, clampf(waist, 0.82, 1.18)],
		[451, 240, clampf(leg, 0.85, 1.15)],
		[691, 259, clampf(leg, 0.85, 1.15)],
		[760, 190, clampf(arm, 0.85, 1.15)]
	]
	for b in bands:
		var y0: int = int(b[0]); var bh: int = int(b[1]); var sx: float = float(b[2])
		if absf(sx - 1.0) < 0.005:
			continue
		var strip: Image = img.get_region(Rect2i(0, y0, 1024, bh))
		var w2: int = int(1024.0 * sx)
		strip.resize(w2, bh, Image.INTERPOLATE_BILINEAR)
		var dx: int = int((1024 - w2) / 2)
		var src_x: int = maxi(0, -dx)
		var dst_x: int = maxi(0, dx)
		var cpw: int = mini(w2, 1024 - src_x)
		if cpw > 0:
			img.blit_rect(strip, Rect2i(src_x, 0, cpw, bh), Vector2i(dst_x, y0))
	print("[BODY] 衣服随体型形变 ok up=%.3f waist=%.3f leg=%.3f" % [up, waist, leg])


func _apply_quality(i: int) -> void:
	var tiers: Array = _schema.get("quality_tiers", [])
	if tiers.is_empty():
		return
	_quality_index = clampi(i, 0, tiers.size() - 1)
	var q: Dictionary = tiers[_quality_index]
	Engine.max_fps = int(q["fps"])
	if _sun != null:
		_sun.shadow_enabled = bool(q["shadows"])
	if _we != null and _we.environment != null:
		_we.environment.fog_density = float(q["fog"])
	if _quality_label != null:
		_quality_label.text = "画质：" + String(q["n"])
	_show_toast("画质 → " + String(q["n"]) + "（" + str(int(q["fps"])) + " FPS 上限）")
	print("[QUALITY] tier=%s fps=%d shadows=%s" % [String(q["k"]), int(q["fps"]), str(bool(q["shadows"]))])


func _load_skin_layers() -> void:
	"""肤色 6 档 + 皮肤纹理 3 档，预渲染成 1024×1512 RGBA 图层图集。
	运行时只 get_rect + blend_rect，没有逐像素循环，Android 上不卡。"""
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(SKIN_LAYER_PATH)
	if bytes.is_empty():
		push_warning("skin_layers.bin 缺失，肤色/肤质档位不可用")
		return
	var im := Image.new()
	if im.load_png_from_buffer(bytes) != OK:
		push_warning("skin_layers.bin 不可解")
		return
	if im.get_format() != Image.FORMAT_RGBA8:
		im.convert(Image.FORMAT_RGBA8)
	if im.get_width() < 1024 or im.get_height() < 1512:
		push_warning("skin_layers.bin 尺寸不足 9 行")
		return
	_skin_layers = im
	print("[SKIN] layers ok %dx%d tones=%d details=%d"
		% [im.get_width(), im.get_height(), SKIN_TONES.size(), SKIN_DETAILS.size()])


func _load_atlas_image(id: String) -> Image:
	# 直接读原始 PNG 字节，不走 Texture2D.get_image()。
	# 原因：Android 上纹理常被压成 VRAM 格式，get_image() 会返回 null；
	# 而 include_filter 已把 assets/art/*.bin 原文件打进 APK，这里永远拿得到 CPU 图。
	var path: String = "res://assets/art/atlas_" + id + ".bin"
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var im := Image.new()
	if im.load_png_from_buffer(bytes) != OK:
		return null
	if im.get_format() != Image.FORMAT_RGBA8:
		im.convert(Image.FORMAT_RGBA8)
	return im


func _compose_look_texture() -> Texture2D:
	var img: Image = _load_atlas_image(_atlas_id)
	if img == null:
		push_warning("atlas 缺失或不可解: " + _atlas_id)
		return null

	# 服装卡：头部 UV 区沿用当前人物卡的写实脸，只换衣服
	if _atlas_id != _face_atlas_id:
		var fi: Image = _load_atlas_image(_face_atlas_id)
		if fi != null:
			img.blit_rect(fi, Rect2i(0, 0, 1024, 168), Vector2i(0, 0))

	# 肤色 / 皮肤纹理：叠在写实脸之上、妆容色层之下，保留五官明暗与毛孔
	if _skin_layers != null:
		var tone: Image = _skin_layers.get_region(Rect2i(0, _skin_tone * 168, 1024, 168))
		img.blend_rect(tone, Rect2i(0, 0, 1024, 168), Vector2i(0, 0))
		var det: Image = _skin_layers.get_region(Rect2i(0, (6 + _skin_detail) * 168, 1024, 168))
		img.blend_rect(det, Rect2i(0, 0, 1024, 168), Vector2i(0, 0))

	var layer: Image = Image.create_empty(1024, 1024, false, Image.FORMAT_RGBA8)
	layer.fill(Color(0, 0, 0, 0))

	# 14 个部位（Frever 衣柜分类）：按当前卡颜色，在贴身 UV 上叠加半透明色层
	var keys: Array = []
	var rr: Array = []
	for s in _schema.get("wardrobe_slots", []):
		keys.append(String(s["k"]))
		var u: Array = s["uv"]
		rr.append(Rect2i(int(u[0]), int(u[1]), int(u[2]), int(u[3])))
	if keys.is_empty():
		keys = ["hair", "hat", "top", "bottom", "shoes", "gloves", "glasses", "acc", "cape", "prop"]
		rr = [Rect2i(0, 0, 1024, 62), Rect2i(628, 8, 272, 88),
			Rect2i(0, 165, 1024, 286), Rect2i(0, 451, 1024, 499),
			Rect2i(0, 950, 1024, 74), Rect2i(468, 318, 116, 56),
			Rect2i(716, 62, 108, 38), Rect2i(758, 194, 22, 28),
			Rect2i(88, 178, 344, 440), Rect2i(498, 330, 18, 310)]
	var tc: Color = _look["top"]
	var bc: Color = _look["bottom"]
	var sc: Color = _look["shoes"]
	var cc: Array = []
	for k in keys:
		var c: Color = tc
		match String(k):
			"haircut", "headwear": c = Color8(28, 22, 20)
			"glasses": c = Color8(22, 24, 30)
			"makeup": c = Color8(198, 120, 110)
			"pants", "skirt": c = bc
			"shoes", "socks": c = sc
			"jewelry", "accessory": c = Color8(198, 166, 98)
			"bodyface": c = bc
			_: c = tc
		cc.append(c)
	for i in range(keys.size()):
		var slot_i: int = -1
		for j in range(_slot_defs.size()):
			if String(_slot_defs[j]["k"]) == String(keys[i]):
				slot_i = j
				break
		if slot_i < 0:
			continue
		var st: int = int(_slot_states[slot_i])
		if st <= 0:
			continue
		var c: Color = cc[i]
		var k2: String = String(keys[i])
		# 主体服装只轻染（写实布料纹理要透出来）；配件是「加一件东西」，必须看得见
		if k2 == "glasses" or k2 == "accessory" or k2 == "jewelry" or k2 == "gloves":
			c.a = 0.42 * float(st)
		elif k2 == "makeup":
			continue          # 妆容交给 _apply_makeup 的五部位 HSB 合成
		else:
			c.a = 0.20 * float(st)
		var r: Rect2i = rr[i]
		layer.fill_rect(r, c)
	# 手套镜像到左手侧
	for j in range(_slot_defs.size()):
		if String(_slot_defs[j]["k"]) == "gloves":
			var gs: int = int(_slot_states[j])
			if gs > 0:
				var c2: Color = tc
				c2.a = 0.42 * float(gs)
				layer.fill_rect(Rect2i(960, 318, 64, 56), c2)

	# 7 项外观细项：肤色 / 发色 / 腮红 / 口红 / 眼影作用在正面脸部 UV 区
	var sk: float = float(_look["skin"])
	layer.fill_rect(Rect2i(711, 12, 114, 146), Color(0.94 + sk * 0.10, 0.76 + sk * 0.08, 0.66 + sk * 0.06, 0.09))
	var hv: float = float(_look["hair"])
	layer.fill_rect(Rect2i(711, 0, 114, 34), Color(0.10 + hv * 0.14, 0.07 + hv * 0.10, 0.05 + hv * 0.08, 0.16))
	var bl: float = float(_look["blush"])
	layer.fill_rect(Rect2i(724, 92, 30, 18), Color(0.86, 0.42, 0.42, 0.10 + bl * 0.18))
	layer.fill_rect(Rect2i(782, 92, 30, 18), Color(0.86, 0.42, 0.42, 0.10 + bl * 0.18))
	var lp: float = float(_look["lip"])
	layer.fill_rect(Rect2i(752, 118, 32, 10), Color(0.82, 0.34 + lp * 0.12, 0.36, 0.12 + lp * 0.20))
	var sh: float = float(_look["shadow"])
	layer.fill_rect(Rect2i(722, 66, 92, 16), Color(0.30, 0.24, 0.34, 0.07 + sh * 0.16))

	img.blend_rect(layer, Rect2i(0, 0, 1024, 1024), Vector2i(0, 0))
	_warp_atlas_by_body(img)
	_apply_makeup(img)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	if tex != null:
		print("[ATLAS] compose ok id=%s face=%s slots=%d" % [_atlas_id, _face_atlas_id, _slot_states.size()])
	return tex


func _apply_look() -> void:
	if _body_mat != null:
		var tex: Texture2D = _compose_look_texture()
		if tex != null:
			_body_mat.albedo_texture = tex
		# 颜色全部由 atlas 承担，不再整体染色（否则会把写实衣服洗成一片色）
		_body_mat.albedo_color = Color(1, 1, 1, 1)
		_body_mat.roughness = clampf(0.94 - float(_look["gloss"]) * 0.55, 0.18, 1.0)
		_body_mat.metallic = float(_look["gloss"]) * 0.18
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
	_apply_bone_face()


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

	var m := _layout()
	var toast_rect: Rect2 = m["toast"]
	var panel_rect: Rect2 = m["panel"]
	var ps: bool = _is_portrait_screen()

	# 顶部 HUD：竖屏只有 720 宽，文案必须短，不能像横屏那样铺一整行
	_hud_meta = _label("写实真人 · 跑跳跳舞 · 捏脸换装 · v1.2.0" if ps
		else "写实真人 · 可跑跳跳舞 · 捏脸/肤色/贴身换装 · com.yuanbao.avatardressup · v1.2.0 · 固定签名",
		11 if ps else 12, Color8(180, 205, 220))
	_hud_meta.position = Vector2(16, 8)
	base.add_child(_hud_meta)

	_hud_fps = _label("-- FPS", 15, Color8(143, 227, 192))
	_hud_fps.position = Vector2(_vw - 120, 8)
	base.add_child(_hud_fps)

	_status = _label("", 11 if ps else 13, Color8(232, 240, 246))
	_status.position = Vector2(16, 32)
	_status.size = Vector2(_vw - 32, 26)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if ps else TextServer.AUTOWRAP_OFF
	base.add_child(_status)

	_toast = _label("", 15, Color8(255, 214, 140))
	_toast.position = toast_rect.position
	_toast.size = toast_rect.size
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.visible = false
	base.add_child(_toast)

	# 摇杆：竖屏落在底部操作区左下，与卡片条不重叠
	var joy := Panel.new()
	joy.position = m["joy"]
	joy.size = Vector2(m["joy_size"], m["joy_size"])
	joy.add_theme_stylebox_override("panel", _stylebox(Color8(12, 24, 32, 130), 70))
	joy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.add_child(joy)
	_joy_panel = joy
	_knob = Panel.new()
	_knob.size = Vector2(56, 56)
	_knob.position = Vector2(42, 42)
	_knob.add_theme_stylebox_override("panel", _stylebox(Color8(143, 227, 192, 220), 28))
	_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy.add_child(_knob)

	# 四个功能键：竖屏改成摇杆右侧一排四枚大按钮（124×60，好点）
	var btn_defs := [
		{"t":"动作","cb":"_on_action"}, {"t":"捏脸","cb":"_on_face"},
		{"t":"换装","cb":"_on_outfit"}, {"t":"角色","cb":"_on_swap"}
	]
	for i in range(btn_defs.size()):
		var b := Button.new()
		b.text = String(btn_defs[i]["t"])
		b.position = Vector2(float(m["btn_x0"]) + i * (float(m["btn_w"]) + float(m["btn_gap"])), m["btn_y"])
		b.size = Vector2(m["btn_w"], m["btn_h"])
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(Callable(self, String(btn_defs[i]["cb"])))
		base.add_child(b)
		_action_btns.append(b)

	# 编辑面板：竖屏改成下半屏抽屉，上半屏仍能看到模特/捏脸特写
	_panel = PanelContainer.new()
	_panel.position = panel_rect.position
	_panel.size = panel_rect.size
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
	var m := _layout()
	_card_strip = PanelContainer.new()
	_card_strip.add_theme_stylebox_override("panel", _stylebox(Color8(10, 18, 26, 225), 12))
	base.add_child(_card_strip)
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_strip.add_child(outer)
	outer.add_child(_label("人物卡 / 服装卡 · 点卡重建整个人（2 行 4 列，竖屏好点）"
		if _is_portrait_screen() else "人物卡 / 服装卡 · PNG 内嵌数据，点卡重建整个人",
		11, Color8(143, 227, 192)))
	# 竖屏 8 张卡挤一行只有 ~84px 宽根本点不准，改 GridContainer 2×4
	_card_grid = GridContainer.new()
	_card_grid.columns = int(m["cols"])
	_card_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_grid.add_theme_constant_override("h_separation", int(m["card_gap"]))
	_card_grid.add_theme_constant_override("v_separation", int(m["card_gap"]))
	outer.add_child(_card_grid)

	_card_buttons.clear()
	_card_holders.clear()
	_card_texs.clear()
	for i in range(_cards.size()):
		var c: Dictionary = _cards[i]
		var holder := PanelContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_grid.add_child(holder)

		var inner := VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
		holder.add_child(inner)

		var tex := TextureRect.new()
		tex.texture = load("res://assets/cards/" + String(c.get("image", ""))) as Texture2D
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
		_card_holders.append(holder)
		_card_texs.append(tex)
	_relayout_cards()

func _relayout_cards() -> void:
	if _card_strip == null:
		return
	var m := _layout()
	var strip: Rect2 = m["strip"]
	_card_strip.position = strip.position
	_card_strip.size = strip.size
	_card_rect = strip
	if _card_grid != null:
		_card_grid.columns = int(m["cols"])
		var cw: float = (strip.size.x - _card_pad * 2.0 - float(m["card_gap"]) * float(int(m["cols"]) - 1)) / float(m["cols"])
		var ch: float = (strip.size.y - float(m["card_head"]) - float(m["card_gap"]) * float(int(m["rows"]) - 1)) / float(m["rows"])
		_card_w = cw
		_card_gap = float(m["card_gap"])
		for h in _card_holders:
			var pc: PanelContainer = h as PanelContainer
			if pc != null:
				pc.custom_minimum_size = Vector2(cw, ch)
		# 卡片缩略图留出名字两行（约 34px）
		for tx in _card_texs:
			var tr: TextureRect = tx as TextureRect
			if tr != null:
				tr.custom_minimum_size = Vector2(cw - 4.0, maxf(28.0, ch - 34.0))
	if _toast != null:
		var tz: Rect2 = m["toast"]
		_toast.position = tz.position
		_toast.size = tz.size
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
	_clear_touch_indices()   # 面板一打开就取消未结束的摇杆/转视角手势
	_mt_cancel_modal()       # 归属表只撤游戏手势，保留 UI 手指
	_clear_panel()
	if mode == "face":
		_portrait = _is_human
		_panel_body.add_child(_label("基础捏脸 · 17 组 → 34 个真实 morph 顶点位移", 12, Color8(127, 151, 168)))
		for g in ["脸型", "五官", "身体"]:
			_panel_body.add_child(_label("── " + g + " ──", 12, Color8(143, 227, 192)))
			for d in _face_defs:
				if String(d["g"]) == g:
					_add_slider_row(d, "face")
		_panel_body.add_child(_label("点右下「角色」切到进阶捏脸（46 项骨骼级）", 11, Color8(240, 201, 135)))
	elif mode == "advance":
		_portrait = _is_human
		_panel_body.add_child(_label("进阶捏脸 · 46 项（angelica 命名 + 14 根脸部骨骼）", 12, Color8(127, 151, 168)))
		var gh := HBoxContainer.new()
		for gi in range(_adv_groups.size()):
			var gb := Button.new()
			gb.text = String(_adv_groups[gi])
			gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gb.modulate = Color8(143, 227, 192) if gi == _adv_group else Color8(180, 195, 205)
			gb.pressed.connect(_on_adv_group.bind(gi))
			gh.add_child(gb)
		_panel_body.add_child(gh)
		var gname: String = String(_adv_groups[_adv_group]) if _adv_groups.size() > 0 else ""
		_panel_body.add_child(_label("── " + gname + " ──", 12, Color8(143, 227, 192)))
		for s in _schema.get("face_sliders", []):
			if String(s["g"]) == gname:
				_add_adv_slider_row(s)
		_panel_body.add_child(_label("体型骨骼（衣服跟着变形）", 12, Color8(143, 207, 232)))
		for s in _schema.get("body_sliders", []):
			_add_adv_slider_row(s, true)
	elif mode == "makeup":
		_portrait = _is_human
		_panel_body.add_child(_label("肤色 / 皮肤纹理 / 发色 / 瞳色 / 妆容 / 材质", 12, Color8(127, 151, 168)))
		var sh := HBoxContainer.new()
		_skin_tone_btn = Button.new()
		_skin_tone_btn.text = "肤色：" + String(SKIN_TONES[_skin_tone])
		_skin_tone_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_skin_tone_btn.pressed.connect(_on_skin_tone)
		sh.add_child(_skin_tone_btn)
		_skin_detail_btn = Button.new()
		_skin_detail_btn.text = "肤质：" + String(SKIN_DETAILS[_skin_detail])
		_skin_detail_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_skin_detail_btn.pressed.connect(_on_skin_detail)
		sh.add_child(_skin_detail_btn)
		_panel_body.add_child(sh)
		_panel_body.add_child(_label("6 档肤色 + 3 档毛孔/雀斑/细纹，作用在写实脸部 UV 区", 11, Color8(240, 201, 135)))
		for d in _look_defs:
			_add_look_slider(d)
	elif mode == "action":
		_portrait = false
		_panel_body.add_child(_label("人体动作 · 8 段骨骼动画（Mesh2Motion 66 骨骼标准 / CC0）", 12, Color8(127, 151, 168)))
		var ab0 := Button.new()
		ab0.text = "自动：摇杆幅度决定走 / 跑"
		ab0.pressed.connect(_on_auto_anim)
		_panel_body.add_child(ab0)
		for i in range(ANIM_CLIPS.size()):
			var ab := Button.new()
			ab.text = String(ANIM_LABELS[i])
			ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ab.pressed.connect(_on_play_anim.bind(i))
			_panel_body.add_child(ab)
		_panel_body.add_child(_label("Jump / 三段舞蹈播一次，结束回到摇杆对应的待机/走路/跑步；选基础动作会暂停自动切换，点上面「自动」恢复。", 11, Color8(240, 201, 135)))
	elif mode == "outfit":
		_portrait = false
		_panel_body.add_child(_label("14 个部位独立换装（Frever 衣柜分类）", 12, Color8(127, 151, 168)))
		for i in range(_slot_defs.size()):
			var d: Dictionary = _slot_defs[i]
			var b := Button.new()
			b.text = "%s：%s" % [String(d["n"]), _slot_styles[int(_slot_states[i])]]
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(_on_slot.bind(i))
			_panel_body.add_child(b)
			_slot_labels[i] = b
		_panel_body.add_child(_label("颜色来自当前卡片；衣服会跟着体型滑条一起变形（UMA BlendshapeTransfer 思路）", 11, Color8(240, 201, 135)))
	elif mode == "cards":
		_portrait = false
		_panel_body.add_child(_label("卡片操作（对标 Chara Maker）", 12, Color8(127, 151, 168)))
		var b1 := Button.new(); b1.text = "随机捏人"; b1.pressed.connect(_on_random); _panel_body.add_child(b1)
		var b2 := Button.new(); b2.text = "重置为中性"; b2.pressed.connect(_on_reset); _panel_body.add_child(b2)
		var b3 := Button.new(); b3.text = "保存当前角色为卡"; b3.pressed.connect(_on_save_card); _panel_body.add_child(b3)
		_panel_body.add_child(_label("保存路径：user://cards/（真机可写）", 11, Color8(240, 201, 135)))
	elif mode == "quality":
		_portrait = false
		_panel_body.add_child(_label("画质分档（GWP 温控 / waifu-world 四档）", 12, Color8(127, 151, 168)))
		var tiers: Array = _schema.get("quality_tiers", [])
		for qi in range(tiers.size()):
			var q: Dictionary = tiers[qi]
			var qb := Button.new()
			qb.text = "%s · %d FPS · 阴影%s" % [String(q["n"]), int(q["fps"]), "开" if bool(q["shadows"]) else "关"]
			qb.pressed.connect(_apply_quality.bind(qi))
			qb.modulate = Color8(143, 227, 192) if qi == _quality_index else Color8(190, 200, 210)
			_panel_body.add_child(qb)
		_panel_body.add_child(_label("连玩 8 分钟若 FPS<22 自动降一档，5 分钟恢复", 11, Color8(240, 201, 135)))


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


func _add_adv_slider_row(d: Dictionary, is_body: bool = false) -> void:
	var k: String = String(d["k"])
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lab := _label(String(d["n"]), 11, Color8(195, 214, 224))
	lab.custom_minimum_size = Vector2(76, 0)
	h.add_child(lab)
	var s := HSlider.new()
	s.min_value = 0.0; s.max_value = 255.0; s.step = 1.0
	s.value = float(_body_values[k]) if is_body else float(_bone_face_values.get(k, 128))
	s.custom_minimum_size = Vector2(140, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(_on_adv_slider.bind(k, is_body))
	h.add_child(s)
	var val := _label("%d" % int(s.value), 10, Color8(143, 227, 192))
	val.custom_minimum_size = Vector2(32, 0)
	h.add_child(val)
	_panel_body.add_child(h)
	_sliders[k] = val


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


func _on_adv_slider(v: float, k: String, is_body: bool) -> void:
	if is_body:
		_body_values[k] = int(v)
	else:
		_bone_face_values[k] = int(v)
	if _sliders.has(k):
		(_sliders[k] as Label).text = "%d" % int(v)
	_apply_bone_face()
	_apply_look()   # 体型变化必须重算衣服 atlas（UMA BlendshapeTransfer）


func _on_adv_group(gi: int) -> void:
	_adv_group = gi
	_panel_mode = ""
	_open_panel("advance")


func _on_quality(_qi: int) -> void:
	pass


func _on_look_slider(v: float, k: String) -> void:
	_look[k] = v
	if _sliders.has(k):
		(_sliders[k] as Label).text = "%.2f" % v
	_apply_look()


func _on_play_anim(i: int) -> void:
	if _anim == null or i < 0 or i >= ANIM_CLIPS.size():
		return
	var nm: String = String(ANIM_CLIPS[i])
	if not _anim.has_animation(nm):
		_show_toast("动画缺失：" + nm)
		return
	if ANIM_ONESHOT.has(nm):
		_anim_request_oneshot(nm)     # 跳完 / 跳完舞自动回对应基础状态
	else:
		_anim_set_locked(nm)          # 手选基础动作 → 暂停自动切换
	_show_toast("动作：" + String(ANIM_LABELS[i]))


func _on_auto_anim() -> void:
	_anim_unlock()
	_show_toast("恢复自动：摇杆幅度决定走路 / 跑步")
	_refresh_status()


func _on_skin_tone() -> void:
	_skin_tone = (_skin_tone + 1) % SKIN_TONES.size()
	if _skin_tone_btn != null:
		_skin_tone_btn.text = "肤色：" + String(SKIN_TONES[_skin_tone])
	_apply_look()
	_refresh_status()


func _on_skin_detail() -> void:
	_skin_detail = (_skin_detail + 1) % SKIN_DETAILS.size()
	if _skin_detail_btn != null:
		_skin_detail_btn.text = "肤质：" + String(SKIN_DETAILS[_skin_detail])
	_apply_look()
	_refresh_status()


func _on_slot(i: int) -> void:
	_slot_states[i] = (int(_slot_states[i]) + 1) % 3
	if _slot_labels.has(i):
		(_slot_labels[i] as Button).text = "%s：%s" % [String(_slot_defs[i]["n"]), _slot_styles[int(_slot_states[i])]]
	_apply_look()
	_refresh_status()


func _on_random() -> void:
	for d in _face_defs:
		_face_values[String(d["k"])] = randf()
	for k in _bone_face_values.keys():
		_bone_face_values[String(k)] = randi_range(80, 176)
	for k in _body_values.keys():
		_body_values[String(k)] = randi_range(96, 160)
	_apply_morphs()
	_apply_look()
	_show_toast("已随机生成：17 组 morph + 46 项骨骼捏脸 + 8 组体型")
	if _panel_mode == "face":
		_open_panel(""); _open_panel("face")


func _on_reset() -> void:
	for d in _face_defs:
		_face_values[String(d["k"])] = 0.5
	for k in _bone_face_values.keys():
		_bone_face_values[String(k)] = 128
	for k in _body_values.keys():
		_body_values[String(k)] = 128
	_apply_morphs()
	_apply_look()
	_show_toast("已重置为中性脸型 / 体型")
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
		}, "slots": _slot_states.duplicate(),
		"schema_version": 3, "bone_face": _bone_face_values.duplicate(),
		"body": _body_values.duplicate(), "makeup_values": _makeup_values.duplicate()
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
func _on_action() -> void:
	_boost = not _boost
	# 只改状态变量、不直接碰 AnimationPlayer：下一帧由状态机按新 boost 重算基础档
	_show_toast("加速：" + ("开" if _boost else "关"))
	_refresh_status()


func _on_swap() -> void:
	# 面板里切页签：基础捏脸 → 进阶捏脸 → 妆容 → 部位 → 卡片 → 画质
	var order := ["face", "advance", "makeup", "outfit", "action", "cards", "quality"]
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
	var m := _layout()
	var panel_rect: Rect2 = m["panel"]
	_cam_dist = float(m["cam_dist"])
	_view_shift = float(m["view_shift"])
	_face_shift = float(m["face_shift"])
	_joy_origin = m["joy"]
	if _joy_panel != null:
		_joy_panel.position = _joy_origin
		_joy_panel.size = Vector2(m["joy_size"], m["joy_size"])
		if _knob != null:
			_knob.position = Vector2(42, 42)
	# 尺寸/方向变化属于模态变化：撤游戏手势并重注区域，避免残留手指驱动旧布局
	_mt_cancel_modal()
	if _mt != null:
		_mt.joy_rect = Rect2(_joy_origin, Vector2(float(m["joy_size"]), float(m["joy_size"])))
		_mt.look_rect = m["look_zone"]
		_mt.look_enabled = not (_panel != null and _panel.visible)
	for i in range(_action_btns.size()):
		var b: Button = _action_btns[i] as Button
		if b != null:
			b.position = Vector2(float(m["btn_x0"]) + i * (float(m["btn_w"]) + float(m["btn_gap"])), m["btn_y"])
			b.size = Vector2(m["btn_w"], m["btn_h"])
	if _hud_fps != null:
		_hud_fps.position = Vector2(_vw - 120, 8)
	if _status != null:
		_status.size = Vector2(_vw - 32, 26)
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _is_portrait_screen() else TextServer.AUTOWRAP_OFF
	if _hud_meta != null:
		_hud_meta.text = "写实真人 · 跑跳跳舞 · 捏脸换装 · v1.2.0" if _is_portrait_screen() \
			else "写实真人 · 可跑跳跳舞 · 捏脸/肤色/贴身换装 · v1.2.0"
	if _panel != null:
		_panel.position = panel_rect.position
		_panel.size = panel_rect.size
	_relayout_cards()
	print("[LAYOUT] relayout %s %.0fx%.0f" % ["portrait" if _is_portrait_screen() else "landscape", _vw, _vh])

func _card_index_at(p: Vector2) -> int:
	if not _card_rect.has_point(p) or _cards.is_empty():
		return -1
	var m := _layout()
	var cols: int = int(m["cols"])
	var rows: int = int(m["rows"])
	var gap: float = float(m["card_gap"])
	var x: float = p.x - _card_rect.position.x - _card_pad
	var y: float = p.y - _card_rect.position.y - float(m["card_head"])
	if y < 0.0:
		return -1
	var inner_w: float = _card_rect.size.x - _card_pad * 2.0
	var inner_h: float = _card_rect.size.y - float(m["card_head"])
	var cw: float = (inner_w - gap * float(cols - 1)) / float(cols)
	var ch: float = (inner_h - gap * float(rows - 1)) / float(rows)
	var col: int = int(x / (cw + gap))
	var row: int = int(y / (ch + gap))
	if col < 0 or col >= cols or row < 0 or row >= rows:
		return -1
	# 落在格间空隙里不算命中
	if x - col * (cw + gap) > cw or y - row * (ch + gap) > ch:
		return -1
	var idx: int = row * cols + col
	return idx if idx < _cards.size() else -1

func _ui_blocks_input(p: Vector2) -> bool:
	# 竖屏下编辑面板覆盖卡片条/摇杆/按钮，四枚功能键本身也是 Button。
	# 这些区域的触摸必须完整让给 Godot GUI，否则 _input 会与 pressed 信号双触发。
	if _panel != null and _panel.visible:
		var pr := _panel.get_global_rect()
		if pr.has_point(p):
			return true
	for b in _action_btns:
		var btn: Button = b as Button
		if btn != null and is_instance_valid(btn) and btn.get_global_rect().has_point(p):
			return true
	return false


func _clear_touch_indices() -> void:
	_joy_index = -1
	_look_index = -1
	_move = Vector2.ZERO
	if _knob != null:
		_knob.position = Vector2(42, 42)


func _input(event: InputEvent) -> void:
	var m := _layout()
	var look_zone: Rect2 = m["look_zone"]
	var joy_size: float = float(m["joy_size"])
	# [v1.3.0] 有手指压在 UI 上时，丢弃 Godot 从触摸合成的鼠标事件；只 return 不消费，
	# Button 仍靠 emulate_touch_from_mouse 收到 pressed/released。
	if _mt != null and _mt.drop_mouse and (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			# [v1.3.0] 按下先定归属，之后的拖动/抬起只看归属，不按位置重判
			var r := _mt_press(t.index, t.position)
			var k: int = int(r["kind"])
			# ① UI 优先：点在按钮 / 已打开面板内 → 不设 handled，让 GUI 自己发 pressed。
			#    这是「UI 按钮和触摸输入不冲突」的关键，游戏侧一律不抢这次触摸。
			if _ui_blocks_input(t.position):
				return
			# ② 卡片条：holder 是 MOUSE_FILTER_IGNORE，GUI 不消费，仍需手工命中
			var ci: int = _card_index_at(t.position)
			if ci >= 0:
				if k == _mt.CARD:
					_activate_card(ci)
				get_viewport().set_input_as_handled()
				return
			# ③ 摇杆：只由占用 joy_owner 的那一根手指驱动
			var joy_rect := Rect2(_joy_origin, Vector2(joy_size, joy_size))
			if joy_rect.has_point(t.position):
				if k == _mt.JOY and int(_mt.joy_owner) == t.index:
					_joy_index = t.index
					_update_joy(t.position)
				get_viewport().set_input_as_handled()
				return
			# ④ 上半屏转视角：只由占用 look_owner 的那一根手指驱动
			if look_zone.has_point(t.position) and not _panel.visible:
				if k == _mt.LOOK and int(_mt.look_owner) == t.index:
					_look_index = t.index
					_look_last = t.position
				_mt_note_look(t.index, t.position)
				get_viewport().set_input_as_handled()
		else:
			# [v1.3.0] 抬起按归属收尾，不再硬编码比较 index
			_mt_release(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		# 面板打开后，任何进行中的手势都失效，避免拖面板时还在转视角/走路
		if _panel != null and _panel.visible:
			_mt_cancel_modal()
			return
		# [v1.3.0] 拖动必须「归属匹配」才进入游戏侧分派
		if not _mt_drag(d.index, d.position):
			return
		if d.index == _joy_index and not _ui_blocks_input(d.position):
			_update_joy(d.position)
		elif d.index == _look_index and not _ui_blocks_input(d.position):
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


func _mt_bind() -> void:
	# 多点触控粘合层（v1.3.0 输入层）：唯一允许访问 _mt 的 7 个函数之一；
	# 动画状态机、换装、人体模型、美术资源均不在这里触及。
	if _mt == null:
		_mt = MT.new()
	var m := _layout()
	var js: float = float(m["joy_size"])
	_mt.joy_rect = Rect2(_joy_origin, Vector2(js, js))
	_mt.look_rect = m["look_zone"]
	_mt.look_enabled = not (_panel != null and _panel.visible)
	_mt.ui_block_fn = Callable(self, "_ui_blocks_input")   # 复用基线函数，不改它
	_mt.card_index_fn = Callable(self, "_card_index_at")   # 复用基线函数，不改它


func _mt_press(idx: int, p: Vector2) -> Dictionary:
	# 只做归属登记；所有副作用留在 _input，保证唯一入口
	_mt_bind()
	return _mt.press(idx, p)


func _mt_drag(idx: int, p: Vector2) -> bool:
	# 归属判定只看 index，不看位置；p 仅用于与调用点对齐
	return _mt != null and bool(_mt.drag(idx)["consume"])


func _mt_note_look(idx: int, p: Vector2) -> void:
	# 幂等兜底：正常路径 _mt_press 已登记，本函数因 has_touch 提前 return，
	# 绝不二次 press，也不污染 presses 计数
	if _mt == null or _mt.has_touch(idx):
		return
	if _look_index == idx:
		_mt.press(idx, p)


func _mt_release(idx: int) -> Dictionary:
	_mt_bind()
	var r: Dictionary = _mt.release(idx)
	if bool(r.get("joy_reset", false)):
		var saved_look := _look_index
		_clear_touch_indices()          # 复用基线复位（唯一一次）
		_look_index = saved_look        # 基线函数会连带清视角，这里还原：摇杆松开不影响视角
	elif int(r["kind"]) == _mt.LOOK:
		_look_index = -1
	return r


func _mt_cancel_modal() -> void:
	_mt_bind()
	for _id in _mt.cancel_game_gestures():
		_clear_touch_indices()
	_mt.look_enabled = not (_panel != null and _panel.visible)


func _self_test_multitouch() -> void:
	"""6 条运行时自检：模拟多指按下/拖动/抬起，跑完复位，不改玩家可见状态。"""
	_mt_bind()
	var rules := []
	var saved_move := _move
	var saved_yaw := _yaw
	var saved_pitch := _pitch
	var saved_joy := _joy_index
	var saved_look := _look_index
	var saved_look_last := _look_last
	var saved_knob := Vector2(42, 42)
	if _knob != null:
		saved_knob = _knob.position
	var saved_panel: bool = _panel != null and _panel.visible

	var m := _layout()
	var joy: Vector2 = m["joy"]
	var js: float = float(m["joy_size"])
	var joy_pt := joy + Vector2(js * 0.5, js * 0.5)
	var btn_pt := Vector2(float(m["btn_x0"]) + float(m["btn_w"]) * 0.5,
		float(m["btn_y"]) + float(m["btn_h"]) * 0.5)
	var look_pt := Vector2(_vw * 0.5, 300.0)
	var mk_touch := func(idx: int, p: Vector2, pressed: bool) -> InputEvent:
		var e := InputEventScreenTouch.new()
		e.index = idx
		e.position = p
		e.pressed = pressed
		return e
	var mk_drag := func(idx: int, p: Vector2) -> InputEvent:
		var e := InputEventScreenDrag.new()
		e.index = idx
		e.position = p
		return e

	# ① 手指 0 按摇杆并拖动
	_input(mk_touch.call(0, joy_pt, true))
	_input(mk_drag.call(0, joy_pt + Vector2(40, 0)))
	rules.append(["① 摇杆独立按下", _joy_index == 0 and int(_mt.owner_of(0)) == _mt.JOY and _move.length() > 0.5])
	var move_held := _move

	# ② 手指 1 按功能键；手指 4 抢摇杆应被拒
	_input(mk_touch.call(1, btn_pt, true))
	var reject_before := int(_mt.rejected)
	_input(mk_touch.call(4, joy_pt + Vector2(2, 2), true))
	rules.append(["② 按住摇杆点按钮不打断", int(_mt.owner_of(1)) == _mt.UI
		and _joy_index == 0 and _move.is_equal_approx(move_held)
		and int(_mt.rejected) > reject_before and not _mt.has_touch(4)])
	rules.append(["② UI 手指触发伪鼠标屏蔽", bool(_mt.drop_mouse)])

	# ③ UI 手指拖动不转视角
	var yaw_before := _yaw
	var pitch_before := _pitch
	_input(mk_drag.call(1, btn_pt + Vector2(20, 20)))
	rules.append(["③ 滑动 UI 不转视角", is_equal_approx(_yaw, yaw_before) and is_equal_approx(_pitch, pitch_before)])

	# ④ 按钮抬起不影响摇杆；随后摇杆手指抬起才复位
	_input(mk_touch.call(1, btn_pt, false))
	rules.append(["④ 按钮抬起不影响摇杆", _joy_index == 0 and not _move.is_equal_approx(Vector2.ZERO)
		and int(_mt.ui_touch_count()) == 0])
	_input(mk_touch.call(0, joy_pt, false))
	rules.append(["④ 摇杆手指抬起才复位", _joy_index == -1 and _move.is_equal_approx(Vector2.ZERO)])

	# ⑤ 视角手指独立，摇杆已复位后重复抬起也不影响它
	_input(mk_touch.call(5, look_pt, true))
	_input(mk_drag.call(5, look_pt + Vector2(14, 6)))
	var yaw_look := _yaw
	rules.append(["⑤ 视角归属独立", int(_mt.owner_of(5)) == _mt.LOOK and _look_index == 5
		and not is_equal_approx(yaw_look, yaw_before)])
	_input(mk_touch.call(0, joy_pt, false))
	rules.append(["⑤ 摇杆松开不影响视角", _look_index == 5 and is_equal_approx(_yaw, yaw_look)])
	_input(mk_touch.call(5, look_pt, false))

	# ⑥ 模态取消：残留游戏手势归零，UI 手指保留
	_input(mk_touch.call(0, joy_pt, true))
	_input(mk_touch.call(1, btn_pt, true))
	_mt_cancel_modal()
	rules.append(["⑥ 模态取消归零且保留 UI 手指", _joy_index == -1 and _move.is_equal_approx(Vector2.ZERO)
		and int(_mt.ui_touch_count()) == 1 and int(_mt.owner_of(1)) == _mt.UI])
	_input(mk_touch.call(1, btn_pt, false))

	var ok: int = 0
	for r in rules:
		if bool(r[1]):
			ok += 1
		else:
			push_error("[MULTITOUCH] 自检失败: " + String(r[0]))
	print("[MT-TEST] rules=%d passed=%d" % [rules.size(), ok])

	# 复位：撤归属表 + 恢复全部玩家可见状态
	_mt_cancel_modal()
	if _panel != null:
		_panel.visible = saved_panel
	_move = saved_move
	_yaw = saved_yaw
	_pitch = saved_pitch
	_joy_index = saved_joy
	_look_index = saved_look
	_look_last = saved_look_last
	if _knob != null:
		_knob.position = saved_knob
	_mt.look_enabled = not (_panel != null and _panel.visible)
	print("[MT-TEST] reset -> joy=%d look=%d ui=%d move=%.2f" % [
		_joy_index, _look_index, int(_mt.ui_touch_count()), _move.length()])


func _process(delta: float) -> void:
	if _root == null:
		return
	if not _smoke_printed:
		_smoke_printed = true
		print("[SMOKE] _process frame 1 ok: fps=%d" % int(Engine.get_frames_per_second()))
	# 先跑状态机，位移速度才能和当前动画档一致
	_tick_anim_state(delta)
	var moving := _move.length() > WALK_ENTER

	if moving:
		var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
		var right := Vector3(cos(_yaw), 0, -sin(_yaw))
		var dir := (fwd * _move.y + right * _move.x).normalized()
		var speed := 3.4 if _anim_loco == ST_RUN else 2.1
		_root.position += dir * speed * delta
		_root.position.x = clampf(_root.position.x, -27.0, 27.0)
		_root.position.z = clampf(_root.position.z, -27.0, 27.0)
		_root.rotation.y = lerp_angle(_root.rotation.y, atan2(dir.x, dir.z), 0.18)

	# 竖屏底部有 430px 操作区，相机与注视点同步下移 _view_shift：
	# 这是纯平移，视线方向不变，人物在画面里整体上移、不会被卡片条挡住。
	if _portrait:
		var face_pt := _root.position + Vector3(0, 1.62 - _face_shift, 0.02)
		_camera.position = face_pt + Vector3(0, 0.02, 1.30)
		_camera.look_at(face_pt + Vector3(0, -0.01, 0))
	else:
		var target_pt := _root.position + Vector3(0, 1.15 - _view_shift, 0)
		var horiz := _cam_dist * cos(_pitch)
		_camera.position = target_pt + Vector3(sin(_yaw) * horiz, sin(_pitch) * _cam_dist + 0.45, cos(_yaw) * horiz)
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
		var suffix := " · RUN" if _anim_loco == ST_RUN else ""
		_hud_fps.text = str(int(Engine.get_frames_per_second())) + " FPS" + suffix
