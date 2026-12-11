extends Control
## 开始界面主控制器：提供「新世界」「加载存档」「退出」三个主选项与多存档管理弹窗。

const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const CHUNK_WORLD_SCENE_PATH := "res://scenes/chunk_world/chunk_world.tscn"
const DEFAULT_TREE_DENSITY: float = 0.68
const DEFAULT_GRASS_DENSITY: float = 0.62

@onready var new_world_btn: Button = $MainCenter/VBox/MenuCard/Buttons/NewWorldBtn
@onready var load_save_btn: Button = $MainCenter/VBox/MenuCard/Buttons/LoadSaveBtn
@onready var exit_btn: Button = $MainCenter/VBox/MenuCard/Buttons/ExitBtn
@onready var footer_label: Label = $MainCenter/VBox/FooterLabel

@onready var new_world_overlay: Control = $NewWorldOverlay
@onready var new_name_edit: LineEdit = $NewWorldOverlay/Center/Card/Content/NameEdit
@onready var new_seed_edit: LineEdit = $NewWorldOverlay/Center/Card/Content/SeedRow/SeedEdit
@onready var random_seed_btn: Button = $NewWorldOverlay/Center/Card/Content/SeedRow/RandomSeedBtn
@onready var new_error_label: Label = $NewWorldOverlay/Center/Card/Content/ErrorLabel
@onready var new_create_btn: Button = $NewWorldOverlay/Center/Card/Content/Actions/CreateBtn
@onready var new_cancel_btn: Button = $NewWorldOverlay/Center/Card/Content/Actions/CancelBtn

@onready var load_save_overlay: Control = $LoadSaveOverlay
@onready var save_count_label: Label = $LoadSaveOverlay/Center/Card/Content/Header/CountLabel
@onready var load_back_btn: Button = $LoadSaveOverlay/Center/Card/Content/Header/BackBtn
@onready var load_status_label: Label = $LoadSaveOverlay/Center/Card/Content/StatusLabel
@onready var save_list: VBoxContainer = $LoadSaveOverlay/Center/Card/Content/Scroll/SaveList

@onready var delete_confirm_overlay: Control = $DeleteConfirmOverlay
@onready var delete_message_label: Label = $DeleteConfirmOverlay/Center/Card/Content/MessageLabel
@onready var delete_confirm_btn: Button = $DeleteConfirmOverlay/Center/Card/Content/Actions/ConfirmBtn
@onready var delete_cancel_btn: Button = $DeleteConfirmOverlay/Center/Card/Content/Actions/CancelBtn

var _save := ChunkSave.new()
var _pending_delete_seed: int = 0


func _ready() -> void:
	# 从游戏内退出或异常切换回主菜单时，防御性确保进程未暂停且恢复默认窗口关闭行为。
	get_tree().paused = false
	get_tree().set_auto_accept_quit(true)

	new_world_btn.pressed.connect(_on_open_new_world)
	load_save_btn.pressed.connect(_on_open_load_saves)
	exit_btn.pressed.connect(_on_exit_pressed)

	random_seed_btn.pressed.connect(_on_random_seed_pressed)
	new_create_btn.pressed.connect(_on_create_world_confirmed)
	new_cancel_btn.pressed.connect(_close_new_world_dialog)
	new_name_edit.text_submitted.connect(func(_text: String) -> void: _on_create_world_confirmed())
	new_seed_edit.text_submitted.connect(func(_text: String) -> void: _on_create_world_confirmed())

	load_back_btn.pressed.connect(_close_load_save_dialog)
	delete_confirm_btn.pressed.connect(_on_delete_confirmed)
	delete_cancel_btn.pressed.connect(_close_delete_confirm)

	_refresh_footer_summary()
	new_world_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode != KEY_ESCAPE:
		return
	if delete_confirm_overlay.visible:
		_close_delete_confirm()
		get_viewport().set_input_as_handled()
	elif new_world_overlay.visible:
		_close_new_world_dialog()
		get_viewport().set_input_as_handled()
	elif load_save_overlay.visible:
		_close_load_save_dialog()
		get_viewport().set_input_as_handled()


func _refresh_footer_summary() -> void:
	var worlds := _save.list_worlds()
	if worlds.is_empty():
		footer_label.text = "尚无本地存档 · 点击「新世界」开始探索"
	else:
		var latest := worlds[0]
		var latest_name := String(latest.get("world_name", "世界 #%d" % int(latest["seed"])))
		footer_label.text = "已有 %d 个存档 · 最近：%s" % [worlds.size(), latest_name]


func _on_open_new_world() -> void:
	load_save_overlay.hide()
	delete_confirm_overlay.hide()
	new_name_edit.text = ""
	new_seed_edit.text = ""
	new_error_label.text = ""
	new_error_label.hide()
	new_world_overlay.show()
	new_name_edit.grab_focus()


func _close_new_world_dialog() -> void:
	new_world_overlay.hide()
	new_world_btn.grab_focus()


func _on_random_seed_pressed() -> void:
	new_seed_edit.text = str(_save.draw_unused_seed())
	new_error_label.hide()


func _show_new_world_error(message: String) -> void:
	new_error_label.text = message
	new_error_label.show()


func _on_create_world_confirmed() -> void:
	var raw_seed := new_seed_edit.text.strip_edges()
	var chosen_seed := 0
	if raw_seed.is_empty():
		chosen_seed = _save.draw_unused_seed()
	else:
		if not raw_seed.is_valid_int():
			_show_new_world_error("种子必须是 1～2147483647 之间的正整数。")
			return
		var parsed := int(raw_seed)
		if parsed <= 0 or parsed > 2147483647:
			_show_new_world_error("种子范围须为 1～2147483647。")
			return
		if _save.world_exists(parsed):
			_show_new_world_error("种子 %d 的存档已存在，请更换种子或直接从加载存档进入。" % parsed)
			return
		chosen_seed = parsed

	var world_title := new_name_edit.text.strip_edges()
	if _save.open_world(chosen_seed, chosen_seed, DEFAULT_TREE_DENSITY, DEFAULT_GRASS_DENSITY, world_title) != OK:
		_show_new_world_error(_save.last_error)
		return
	if _save.save_default_seed(chosen_seed) != OK:
		_show_new_world_error(_save.last_error)
		return
	get_tree().change_scene_to_file(CHUNK_WORLD_SCENE_PATH)


func _on_open_load_saves() -> void:
	new_world_overlay.hide()
	delete_confirm_overlay.hide()
	load_status_label.text = ""
	load_status_label.hide()
	_rebuild_save_list()
	load_save_overlay.show()
	load_back_btn.grab_focus()


func _close_load_save_dialog() -> void:
	load_save_overlay.hide()
	_refresh_footer_summary()
	load_save_btn.grab_focus()


func _rebuild_save_list() -> void:
	for child in save_list.get_children():
		save_list.remove_child(child)
		child.queue_free()

	var worlds := _save.list_worlds()
	save_count_label.text = "共 %d 个存档" % worlds.size()
	if worlds.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "\n暂无可加载的世界存档。\n请返回主菜单选择「新世界」创建。"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", Color(0.68, 0.76, 0.75, 1.0))
		save_list.add_child(empty_lbl)
		return

	for entry: Dictionary in worlds:
		save_list.add_child(_make_save_row(entry))


func _make_save_row(entry: Dictionary) -> PanelContainer:
	var target_seed := int(entry["seed"])
	var world_title := String(entry["world_name"])
	var is_last := bool(entry["is_last_played"])
	var is_corrupt := bool(entry["corrupt"])

	var row_panel := PanelContainer.new()
	var row_style := StyleBoxFlat.new()
	row_style.content_margin_left = 8.0
	row_style.content_margin_right = 8.0
	row_style.content_margin_top = 6.0
	row_style.content_margin_bottom = 6.0
	row_style.bg_color = Color(0.075, 0.112, 0.128, 0.94)
	row_style.border_width_left = 1
	row_style.border_width_top = 1
	row_style.border_width_right = 1
	row_style.border_width_bottom = 1
	row_style.border_color = Color(0.32, 0.78, 0.85, 0.85) if is_last else Color(0.45, 0.42, 0.34, 0.85)
	row_panel.add_theme_stylebox_override("panel", row_style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	row_panel.add_child(hbox)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 2)
	hbox.add_child(info_box)

	var title_line := Label.new()
	title_line.add_theme_font_size_override("font_size", 11)
	var badge := "  [上次游玩]" if is_last else ""
	if is_corrupt:
		title_line.text = "%s%s  (元数据异常)" % [world_title, badge]
		title_line.add_theme_color_override("font_color", Color(0.95, 0.56, 0.48, 1.0))
	else:
		title_line.text = "%s%s" % [world_title, badge]
		title_line.add_theme_color_override("font_color", Color(0.98, 0.91, 0.73, 1.0))
	title_line.clip_text = true
	info_box.add_child(title_line)

	var meta_line := Label.new()
	meta_line.add_theme_font_size_override("font_size", 9)
	meta_line.add_theme_color_override("font_color", Color(0.68, 0.80, 0.80, 1.0))
	var clock_text := _format_clock(float(entry["time_hours"]))
	var date_text := _format_unix_local(int(entry["updated_unix"]))
	meta_line.text = "种子 %d · 第 %d 天 %s · 探索 %d 块 · 分基地 %d · %s" % [
		target_seed,
		int(entry["day_count"]),
		clock_text,
		int(entry["explored_chunks"]),
		int(entry["sub_base_count"]),
		date_text,
	]
	meta_line.clip_text = true
	info_box.add_child(meta_line)

	var enter_btn := Button.new()
	enter_btn.text = "进入"
	enter_btn.custom_minimum_size = Vector2(46, 26)
	enter_btn.add_theme_font_size_override("font_size", 11)
	_apply_button_style(enter_btn, Color(0.95, 0.92, 0.79, 1.0))
	enter_btn.disabled = is_corrupt
	enter_btn.pressed.connect(func() -> void: _on_enter_world(target_seed))
	hbox.add_child(enter_btn)

	var del_btn := Button.new()
	del_btn.text = "删除"
	del_btn.custom_minimum_size = Vector2(44, 26)
	del_btn.add_theme_font_size_override("font_size", 11)
	_apply_button_style(del_btn, Color(0.96, 0.62, 0.56, 1.0))
	del_btn.pressed.connect(func() -> void: _on_request_delete_world(target_seed, world_title))
	hbox.add_child(del_btn)

	return row_panel


func _apply_button_style(btn: Button, font_col: Color) -> void:
	btn.add_theme_color_override("font_color", font_col)
	var normal := StyleBoxFlat.new()
	normal.content_margin_left = 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 3.0
	normal.content_margin_bottom = 3.0
	normal.bg_color = Color(0.095, 0.136, 0.150, 0.94)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.border_color = Color(0.62, 0.54, 0.38, 1.0)
	normal.anti_aliasing = false
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.152, 0.208, 0.220, 0.98)
	hover.border_color = Color(0.92, 0.71, 0.36, 1.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _on_enter_world(target_seed: int) -> void:
	if _save.save_default_seed(target_seed) != OK:
		load_status_label.text = _save.last_error
		load_status_label.show()
		return
	get_tree().change_scene_to_file(CHUNK_WORLD_SCENE_PATH)


func _on_request_delete_world(target_seed: int, world_title: String) -> void:
	_pending_delete_seed = target_seed
	delete_message_label.text = "将永久删除存档「%s」（种子 %d）及全部已建区块与设施数据，无法恢复。\n确定要删除吗？" % [world_title, target_seed]
	delete_confirm_overlay.show()
	delete_cancel_btn.grab_focus()


func _close_delete_confirm() -> void:
	_pending_delete_seed = 0
	delete_confirm_overlay.hide()
	if load_save_overlay.visible:
		load_back_btn.grab_focus()


func _on_delete_confirmed() -> void:
	var target_seed := _pending_delete_seed
	_pending_delete_seed = 0
	delete_confirm_overlay.hide()
	if target_seed <= 0:
		return
	if _save.delete_world(target_seed) != OK:
		load_status_label.text = _save.last_error
		load_status_label.show()
	else:
		load_status_label.hide()
	_rebuild_save_list()
	_refresh_footer_summary()


func _on_exit_pressed() -> void:
	get_tree().quit()


func _format_clock(time_hours: float) -> String:
	var total_minutes := int(floor(fposmod(time_hours, 24.0) * 60.0)) % (24 * 60)
	@warning_ignore("integer_division")
	var hh := total_minutes / 60
	var mm := total_minutes % 60
	return "%02d:%02d" % [hh, mm]


func _format_unix_local(unix_sec: int) -> String:
	if unix_sec <= 0:
		return "未知时间"
	var bias_sec := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var dt := Time.get_datetime_dict_from_unix_time(unix_sec + bias_sec)
	return "%02d-%02d %02d:%02d" % [
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]
