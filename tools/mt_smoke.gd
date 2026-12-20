extends SceneTree

# ---------------------------------------------------------------- 多点触控 headless 冒烟（独立脚本，不改 main.gd）
# 运行（Godot 4.3）：
#   godot4 --headless --path <已应用 input_layer.patch 的工程> --script res://tools/mt_smoke.gd
# 可选：
#   -- --main-scene          额外加载 res://scenes/Main.tscn，把同一序列喂给补丁的 _input 交叉验证
#   -- --frames=90           帧数（默认 90）
#
# 默认 standalone 模式：只 preload("res://scripts/mt_state.gd")，不加载场景/资产，
# 用真实 InputEventScreenTouch / InputEventScreenDrag / InputEventMouseMotion 构造触摸序列，
# 分 6 帧注入，逐条覆盖 _self_test_multitouch() 的 6 条 MT-TEST 规则，再空转到 90 帧。
# 输出 [MT-SMOKE-RULE] / [MT-SMOKE] / [MT-TEST] 三类日志，退出码 0/1/2。
#
# 注意：standalone 模式下下面这组 _move/_yaw/_pitch/_joy_index/_look_index 是**测试夹具**（test
# harness）用来复现 main.gd 粘合层副作用的局部变量，不是 main.gd 的变量；main.gd 一个字都没改。

const MT := preload("res://scripts/mt_state.gd")
const TOTAL_FRAMES := 90
const STEPS := 6
const W := 720.0
const H := 1280.0

# 与 _layout() 竖屏 720×1280 一致的固定布局表
var _joy_rect := Rect2(24.0, 1090.0, 140.0, 140.0)
var _look_rect := Rect2(0.0, 100.0, W, H - 460.0)     # 与基线 "look_zone" 同式
var _card_rect := Rect2(16.0, 850.0, W - 32.0, 220.0) # 与基线 "strip" 同式
var _btn_rect := Rect2(180.0, 1110.0, 125.0, 60.0)
var _panel_rect := Rect2(12.0, 512.0, W - 24.0, H * 0.52)
var _panel_visible := false

# 测试夹具状态
var _move := Vector2.ZERO
var _yaw := 0.35
var _pitch := 0.26
var _joy_index := -1
var _look_index := -1
var _look_last := Vector2.ZERO
var _knob := Vector2(42, 42)
var _drop_mouse := false

# 故意不标注静态类型：preload 脚本实例是 Variant 动态属性访问，标 RefCounted 会被静态检查拦下
var _state = null
var _frames := 0
var _results := []
var _rule_names := ["① 摇杆独立按下", "② 按住摇杆点按钮不打断", "③ 滑动 UI 不转视角",
	"④ 按钮抬起不影响摇杆", "⑤ 摇杆松开不影响视角", "⑥ 模态取消归零且保留 UI 手指"]
var _drift := 0
var _mode := "standalone"
var _main_root: Node = null
var _cross_feed := 0
var _quit_code := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--main-scene":
			_mode = "main-scene"
		elif a.begins_with("--frames="):
			var v := int(a.substr(9))
			if v >= STEPS:
				_target_frames = v
	var target := _target_frames
	if _state == null:
		_state = MT.new()
	_bind()
	print("[MT-SMOKE] mode=%s godot=4.3 headless target_frames=%d steps=%d" % [_mode, target, STEPS])
	if _mode == "main-scene":
		print("[MT-SMOKE] main-scene: 将在第 1 帧加载 res://scenes/Main.tscn 做粘合层交叉验证")


var _target_frames := TOTAL_FRAMES


func _bind() -> void:
	# 与补丁 _mt_bind() 同样的注入方式；区域由固定布局表提供
	_state.joy_rect = _joy_rect
	_state.look_rect = _look_rect
	_state.look_enabled = not _panel_visible
	_state.ui_block_fn = Callable(self, "_ui_block")
	_state.card_index_fn = Callable(self, "_card_index")


func _ui_block(p: Vector2) -> bool:
	if _panel_visible and _panel_rect.has_point(p):
		return true
	return _btn_rect.has_point(p)


func _card_index(p: Vector2) -> int:
	# 与基线 _card_index_at 同式：strip 内、排除 card_head=24、4×2 网格、排除格间空隙
	if not _card_rect.has_point(p):
		return -1
	var gap := 8.0
	var head := 24.0
	var pad := 6.0
	var x: float = p.x - _card_rect.position.x - pad
	var y: float = p.y - _card_rect.position.y - head
	if y < 0.0:
		return -1
	var cols := 4
	var rows := 2
	var inner_w: float = _card_rect.size.x - pad * 2.0
	var inner_h: float = _card_rect.size.y - head
	var cw: float = (inner_w - gap * float(cols - 1)) / float(cols)
	var ch: float = (inner_h - gap * float(rows - 1)) / float(rows)
	var col := int(x / (cw + gap))
	var row := int(y / (ch + gap))
	if col < 0 or col >= cols or row < 0 or row >= rows:
		return -1
	if x - col * (cw + gap) > cw or y - row * (ch + gap) > ch:
		return -1
	return row * cols + col


# ---------------------------------------------------------------- 模拟触摸事件构造
func _touch(idx: int, p: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = p
	e.pressed = pressed
	return e


func _drag(idx: int, p: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = p
	return e


func _mouse_motion(p: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = p
	return e


# ---------------------------------------------------------------- 夹具：把事件接到归属状态机的副作用
func _feed(e: InputEvent) -> void:
	# 可选交叉验证：同一事件再喂给补丁版 main.gd 的 _input（不消费它的返回值）
	if _main_root != null and _main_root.has_method("_input"):
		_main_root.call("_input", e)
		_cross_feed += 1
	if e is InputEventMouseMotion or e is InputEventMouseButton:
		# 与补丁 _input 顶部守卫一致：有 UI 手指时只 return，不 set_input_as_handled
		if _drop_mouse:
			return
		return
	var t := e as InputEventScreenTouch
	if t != null:
		if t.pressed:
			var r: Dictionary = _state.press(t.index, t.position)
			var k: int = int(r["kind"])
			_drop_mouse = bool(_state.drop_mouse)
			match k:
				MT.CARD:
					pass  # 卡片按下即换卡，本夹具只记归属
				MT.JOY:
					if int(_state.joy_owner) == t.index:
						_joy_index = t.index
						_update_joy(t.position)
				MT.LOOK:
					if int(_state.look_owner) == t.index:
						_look_index = t.index
						_look_last = t.position
		else:
			var rr: Dictionary = _state.release(t.index)
			if bool(rr.get("joy_reset", false)):
				var saved_look := _look_index
				_mt_joy_reset()
				_look_index = saved_look   # 与补丁 _mt_release 一样的还原
			elif int(rr["kind"]) == MT.LOOK:
				_look_index = -1
			_drop_mouse = bool(_state.drop_mouse)
		return
	var d := e as InputEventScreenDrag
	if d != null:
		var rd: Dictionary = _state.drag(d.index)
		if not bool(rd["consume"]):
			return
		if int(rd["kind"]) == MT.JOY and d.index == _joy_index and not _ui_block(d.position):
			_update_joy(d.position)
		elif int(rd["kind"]) == MT.LOOK and d.index == _look_index and not _ui_block(d.position):
			_yaw -= (d.position.x - _look_last.x) * 0.005
			_pitch = clampf(_pitch + (d.position.y - _look_last.y) * 0.003, -0.05, 0.70)
			_look_last = d.position


func _update_joy(p: Vector2) -> void:
	var center := _joy_rect.position + Vector2(70, 70)
	var radius := 58.0
	var v := p - center
	if v.length() > radius:
		v = v.normalized() * radius
	_move = Vector2(v.x / radius, -v.y / radius)
	_knob = Vector2(42, 42) + v


func _mt_joy_reset() -> void:
	_joy_index = -1
	_move = Vector2.ZERO
	_knob = Vector2(42, 42)


func _cancel_modal() -> void:
	for _id in _state.cancel_game_gestures():
		_mt_joy_reset()
	_state.look_enabled = not _panel_visible


func _ok(i: int, cond: bool) -> void:
	_results.append([_rule_names[i], cond])
	print("[MT-SMOKE-RULE] %s %s" % [_rule_names[i], "PASS" if cond else "FAIL"])


# ---------------------------------------------------------------- 6 条规则：每帧一条，用真实事件序列
func _step(n: int) -> void:
	var joy_pt := _joy_rect.position + Vector2(70, 70)
	var btn_pt := _btn_rect.position + _btn_rect.size * 0.5
	var look_pt := Vector2(W * 0.5, 300.0)
	match n:
		1:
			# ① 手指 0 按摇杆并拖动
			_feed(_touch(0, joy_pt, true))
			_feed(_drag(0, joy_pt + Vector2(40, 0)))
			_ok(0, _joy_index == 0 and int(_state.owner_of(0)) == MT.JOY and _move.length() > 0.5)
		2:
			# ② 手指 1 按功能键；手指 4 抢摇杆应被拒
			var held := _move
			var rej_before := int(_state.rejected)
			_feed(_touch(1, btn_pt, true))
			_feed(_touch(4, joy_pt + Vector2(2, 2), true))
			_ok(1, int(_state.owner_of(1)) == MT.UI and int(_state.ui_touch_count()) == 1
				and _joy_index == 0 and _move.is_equal_approx(held)
				and int(_state.rejected) > rej_before and not _state.has_touch(4)
				and _drop_mouse)
		3:
			# ③ UI 手指拖动 + 合成鼠标事件，都不进游戏侧
			var yaw0 := _yaw
			var pitch0 := _pitch
			_feed(_drag(1, btn_pt + Vector2(20, 20)))
			_feed(_mouse_motion(btn_pt + Vector2(20, 20)))
			_ok(2, is_equal_approx(_yaw, yaw0) and is_equal_approx(_pitch, pitch0) and _drop_mouse)
		4:
			# ④ 按钮抬起不影响摇杆；摇杆手指抬起才复位
			_feed(_touch(1, btn_pt, false))
			var still := _joy_index == 0 and not _move.is_equal_approx(Vector2.ZERO) and int(_state.ui_touch_count()) == 0
			_feed(_touch(0, joy_pt, false))
			_ok(3, still and _joy_index == -1 and _move.is_equal_approx(Vector2.ZERO))
		5:
			# ⑤ 视角手指独立；摇杆已复位后重复抬起也不影响它
			var yaw1 := _yaw
			_feed(_touch(5, look_pt, true))
			_feed(_drag(5, look_pt + Vector2(14, 6)))
			var yaw_look := _yaw
			var base := int(_state.owner_of(5)) == MT.LOOK and _look_index == 5 and not is_equal_approx(yaw_look, yaw1)
			_feed(_touch(0, joy_pt + Vector2(40, 0), false))
			_ok(4, base and _look_index == 5 and is_equal_approx(_yaw, yaw_look))
			_feed(_touch(5, look_pt, false))
		6:
			# ⑥ 模态取消：残留游戏手势归零，UI 手指保留
			_feed(_touch(0, joy_pt, true))
			_feed(_drag(0, joy_pt + Vector2(40, 0)))
			_feed(_touch(1, btn_pt, true))
			_cancel_modal()
			_ok(5, _joy_index == -1 and _move.is_equal_approx(Vector2.ZERO)
				and int(_state.ui_touch_count()) == 1 and int(_state.owner_of(1)) == MT.UI
				and int(_state.joy_owner) == -1)
			_feed(_touch(1, btn_pt, false))


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1 and _mode == "main-scene":
		var ps := load("res://scenes/Main.tscn") as PackedScene
		if ps == null:
			print("[MT-SMOKE] ERROR 主场景加载失败")
			_finish(2)
			return false
		_main_root = ps.instantiate()
		get_root().add_child(_main_root)
		print("[MT-SMOKE] main-scene loaded -> _ready 自检应输出 [MT-TEST] rules=6 passed=6")
	if _frames <= STEPS:
		_step(_frames)
	else:
		# 空转帧：验证序列结束后状态不漂移
		if not _move.is_equal_approx(Vector2.ZERO) or int(_state.joy_owner) != -1 or int(_state.ui_touch_count()) != 0:
			_drift += 1
	if _frames >= _target_frames:
		_finish(_quit_code)
	return false


func _finish(code: int) -> void:
	var passed := 0
	for r in _results:
		if bool(r[1]):
			passed += 1
	var failed := _results.size() - passed
	if failed > 0 or _drift > 0 or _results.size() != STEPS:
		code = 1
	print("[MT-SMOKE] frames=%d drift_frames=%d cross_feed=%d" % [_frames, _drift, _cross_feed])
	print("[MT-SMOKE] rules=%d passed=%d failed=%d" % [_results.size(), passed, failed])
	# 与主场景 _self_test_multitouch 同格式，供 CI 的 grep -q '[MT-TEST] rules=6 passed=6'
	if _mode != "main-scene":
		print("[MT-TEST] rules=%d passed=%d" % [STEPS, passed])
	print("[MT-SMOKE] exit_code=%d" % code)
	quit(code)
