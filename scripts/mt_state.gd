# 多点触控 · 触摸屏归属状态机（v1.3.0，只管输入）
# 设计：Godot 的 InputEventScreenTouch/Drag 直连到 main.gd 的 _input。本类是纯逻辑，
# 不依赖 Godot 场景树，只在 main.gd 里被持有，便于 CI 用 Godot headless / 纯脚本单测。
#
# 归属优先级（按下时一次性定，之后拖动/抬起只看归属，不按位置重判）：
#   UI(按钮+面板) → CARD(卡片) → JOY(摇杆) → LOOK(转视角) → NONE
#
# 不变量：
#   1. 一根手指只能属于一个控件（_owner 表），已被占用的手势不转让给别的手指。
#   2. UI 手指的按下/拖动/抬起永远不写摇杆与视角，也不消费事件（交给 Godot GUI）。
#   3. 摇杆只在三处复位：摇杆手指自己抬起、系统取消、模态取消（面板打开/重布局）。
#   4. 有手指压在 UI 上时丢掉 Godot 从触摸合成的鼠标事件（_drop_mouse）。
extends RefCounted
# 由 main.gd 通过 const MT := preload("res://scripts/mt_state.gd") 持有，
# 刻意不注册 class_name，避免全局类污染与 CI 残留扫描误判。

const NONE := 0
const JOY := 1
const LOOK := 2
const UI := 3
const CARD := 4

var _owner := {}		# touch index -> kind(int)
var _ui_ids := {}		# 当前压在 UI 上的手指
var joy_owner := -1		# 占用摇杆的手指（-1 = 空闲）
var look_owner := -1	# 占用转视角的手指
var drop_mouse := false
var presses := 0		# 定位次数（自检用）
var releases := 0		# 抬起次数（自检用）
var rejected := 0		# 被拒绝的抢夺次数（自检用）
var joy_resets := 0		# 摇杆复位次数（自检用）

# 控件区域由 main.gd 注入（拿 _layout() 的实时结果），这样旋转/分辨率变化不用改本类
var joy_rect := Rect2()
var look_rect := Rect2()
var look_enabled := true
var ui_block_fn: Callable = Callable()	# func(p: Vector2) -> bool
var card_index_fn: Callable = Callable()	# func(p: Vector2) -> int


func classify(p: Vector2) -> int:
	if not ui_block_fn.is_null() and bool(ui_block_fn.call(p)):
		return UI
	if not card_index_fn.is_null() and int(card_index_fn.call(p)) >= 0:
		return CARD
	if joy_rect.has_point(p):
		return JOY
	if look_enabled and look_rect.has_point(p):
		return LOOK
	return NONE


# 按下。返回归属 kind；consume 告诉调用方要不要 set_input_as_handled
func press(idx: int, p: Vector2) -> Dictionary:
	if _owner.has(idx):
		return {"kind": int(_owner[idx]), "consume": int(_owner[idx]) != UI, "reassigned": false}
	var k := classify(p)
	if k == JOY and joy_owner >= 0 and joy_owner != idx:
		rejected += 1
		# 摇杆已被占用：忽略后来手指，且不写 _owner / 不改 joy_owner（不转让）
		return {"kind": JOY, "consume": true, "reassigned": false}
	if k == CARD and card_index_fn.is_null() == false and int(card_index_fn.call(p)) < 0:
		k = NONE
	_owner[idx] = k
	presses += 1
	var consume := true
	match k:
		JOY:
			if joy_owner < 0:
				joy_owner = idx
			else:
				rejected += 1
			consume = true
		LOOK:
			look_owner = idx
			consume = true
		UI:
			_ui_ids[idx] = true
			consume = false		# 让 Button 收到 pressed / released
		CARD:
			consume = true
		NONE:
			consume = false
	drop_mouse = not _ui_ids.is_empty()
	return {"kind": k, "consume": consume, "reassigned": true}


func drag(idx: int) -> Dictionary:
	var k: int = int(_owner.get(idx, NONE))
	return {"kind": k, "consume": k != UI and k != NONE}


# 抬起。返回 {"kind": 原归属, "joy_reset": 是否该复位摇杆, "consume": 是否消费}
func release(idx: int) -> Dictionary:
	var k: int = int(_owner.get(idx, NONE))
	if k == NONE:
		return {"kind": NONE, "joy_reset": false, "consume": false}
	_owner.erase(idx)
	releases += 1
	var joy_reset := false
	match k:
		JOY:
			if idx == joy_owner:
				joy_owner = -1
				joy_reset = true
				joy_resets += 1
		LOOK:
			if idx == look_owner:
				look_owner = -1
		UI:
			_ui_ids.erase(idx)
	drop_mouse = not _ui_ids.is_empty()
	return {"kind": k, "joy_reset": joy_reset, "consume": k != UI}


# 系统取消（来电 / 手势被系统收回）：按归属收尾，和正常抬起一致，但 UI 不消费
func cancel(idx: int) -> Dictionary:
	var r := release(idx)
	if r["kind"] == UI:
		r["consume"] = false
	return r


# 模态取消：面板打开 / 屏幕旋转。只保留 UI 手指（面板是 Button 树，仍要正常响应）；
# 取消游戏侧手势。返回需要调用方复位摇杆的手指列表。
func cancel_game_gestures() -> Array:
	var joy_reset_ids := []
	for i in _owner.keys():
		var k: int = int(_owner[i])
		if k == JOY or k == LOOK or k == CARD:
			if k == JOY:
				joy_reset_ids.append(int(i))
			_owner.erase(int(i))
	joy_owner = -1
	look_owner = -1
	return joy_reset_ids


func owner_of(idx: int) -> int:
	return int(_owner.get(idx, NONE))


func has_touch(idx: int) -> bool:
	return _owner.has(idx)


func touch_count() -> int:
	return _owner.size()


func ui_touch_count() -> int:
	return _ui_ids.size()


func dump() -> String:
	var s := []
	for i in _owner.keys():
		s.append("%d->%d" % [int(i), int(_owner[i])])
	return "{%s} joy=%d look=%d ui=%d drop=%s" % [", ".join(s), joy_owner, look_owner, _ui_ids.size(), str(drop_mouse)]
