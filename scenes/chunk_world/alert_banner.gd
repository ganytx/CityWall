extends PanelContainer
## 主界面顶部居中的三级防线告警横幅：
## - tier 0：黑夜来袭 / 天亮散去提示（不覆盖活跃警报）
## - tier 1：一级警告（哨塔范围内设备受击 / 分领土城墙被击穿）
## - tier 2：二级警告（分基地受击或摧毁 / 哨塔范围内主领土城墙被击穿）
## - tier 3：三级警告（主基地正在遭受攻击）
## 同屏只保留最高优先级的当前有效警报，高阶过期后自动回落显示未过期的低阶警报。

class AlertSlot:
	var message: String = ""
	var remaining: float = 0.0
	var max_duration: float = 1.0


## 警报级别只决定外观和现有文字颜色。面板纹理由公共主题提供。
const TIER_STYLES: Array[StringName] = [&"AlertNight", &"AlertMinor", &"AlertMajor", &"AlertCritical"]

var _label: Label
var _slots: Dictionary[int, AlertSlot] = {}
var _flash_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 11)
	add_child(_label)
	hide()


## 推送一条指定等级（0~3）的告警，默认时长按警报等级递增。
func push_alert(tier: int, message: String) -> void:
	var clean := message.strip_edges()
	if clean.is_empty():
		return
	var clamped_tier := clampi(tier, 0, 3)
	var duration := 3.5
	if clamped_tier == 1:
		duration = 4.5
	elif clamped_tier == 2:
		duration = 5.5
	elif clamped_tier == 3:
		duration = 6.5
	var slot: AlertSlot = _slots.get(clamped_tier)
	if slot == null:
		slot = AlertSlot.new()
		_slots[clamped_tier] = slot
	slot.message = clean
	slot.remaining = duration
	slot.max_duration = duration
	_refresh_display()


func clear_alerts() -> void:
	_slots.clear()
	hide()


func advance(delta: float) -> void:
	if _slots.is_empty():
		return
	_flash_time += delta
	for tier: int in _slots.keys():
		var slot: AlertSlot = _slots[tier]
		slot.remaining -= delta
		if slot.remaining <= 0.0:
			_slots.erase(tier)
	_refresh_display()


func _refresh_display() -> void:
	var active_tier := -1
	for t in [3, 2, 1, 0]:
		if _slots.has(t):
			active_tier = t
			break
	if active_tier < 0:
		hide()
		return
	var slot: AlertSlot = _slots[active_tier]
	_label.text = slot.message
	var tier_style := TIER_STYLES[active_tier]
	if theme_type_variation != tier_style:
		theme_type_variation = tier_style
	# 警报等级沿用原有顺序。夜色、金色、橙色和珊瑚红分别配合四种深底，闪烁不改变字色。
	var text_col := get_theme_color(&"night", &"CityWallSkin")
	if active_tier == 1:
		text_col = get_theme_color(&"accent", &"CityWallSkin")
	elif active_tier == 2:
		text_col = get_theme_color(&"ember", &"CityWallSkin")
	elif active_tier == 3:
		text_col = get_theme_color(&"bad", &"CityWallSkin")
	# 最高级仍然闪烁。只调本节点的面板亮度，文字只受原有的结束淡出影响。
	self_modulate.a = 0.72 + 0.28 * absf(sin(_flash_time * 7.0)) if active_tier == 3 else 1.0
	_label.add_theme_color_override("font_color", text_col)
	modulate.a = clampf(slot.remaining / 0.5, 0.0, 1.0) if slot.remaining < 0.5 else 1.0
	show()
