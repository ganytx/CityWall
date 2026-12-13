extends Control
## 开始界面主控制器：管理存档弹窗、游玩手册和进入世界时的切换。

const Handbook = preload("res://scenes/main_menu/handbook.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const CHUNK_WORLD_SCENE_PATH := "res://scenes/chunk_world/chunk_world.tscn"
const DEFAULT_TREE_DENSITY: float = 0.68
const DEFAULT_GRASS_DENSITY: float = 0.62

@onready var new_world_btn: Button = $MainCenter/VBox/MenuCard/Buttons/NewWorldBtn
@onready var load_save_btn: Button = $MainCenter/VBox/MenuCard/Buttons/LoadSaveBtn
@onready var handbook_btn: Button = $MainCenter/VBox/MenuCard/Buttons/HandbookBtn
@onready var handbook: Handbook = $HandbookOverlay
@onready var exit_btn: Button = $MainCenter/VBox/MenuCard/Buttons/ExitBtn
@onready var footer_label: Label = $MainCenter/VBox/FooterLabel

@onready var new_world_overlay: Control = $NewWorldOverlay
@onready var new_name_edit: LineEdit = $NewWorldOverlay/Center/Card/Content/NameEdit
@onready var new_seed_edit: LineEdit = $NewWorldOverlay/Center/Card/Content/SeedRow/SeedEdit
@onready var random_seed_btn: Button = $NewWorldOverlay/Center/Card/Content/SeedRow/RandomSeedBtn
@onready var difficulty_row: HBoxContainer = $NewWorldOverlay/Center/Card/Content/Difficulty
var _difficulty_buttons: Array[Button] = []
var _difficulty: int = ChunkSave.Difficulty.NORMAL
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
var _entering_world: bool = false


func _ready() -> void:
	# 展示世界以 1152×648 原生 1:1 渲染至离屏视口，再平滑铺满主菜单背景以消除像素缩放闪烁。
	var backdrop_view := $WorldBackdropView as TextureRect
	var world_viewport := $WorldViewport as SubViewport
	if backdrop_view != null and world_viewport != null:
		backdrop_view.texture = world_viewport.get_texture()
	# 标题徽记和菜单控件读取同一套主题。纹理按原像素尺寸显示。
	$MainCenter/VBox/TitleBlock/TitleRow/BeaconMark.texture = get_theme_icon(&"beacon", &"CityWallSkin")
	# 从游戏内退出或异常切换回主菜单时，防御性确保进程未暂停且恢复默认窗口关闭行为。
	get_tree().paused = false
	get_tree().set_auto_accept_quit(true)

	new_world_btn.pressed.connect(_on_open_new_world)
	load_save_btn.pressed.connect(_on_open_load_saves)
	handbook_btn.pressed.connect(_open_handbook)
	handbook.back_button.pressed.connect(_close_handbook)
	exit_btn.pressed.connect(_on_exit_pressed)

	random_seed_btn.pressed.connect(_on_random_seed_pressed)
	# 三档直接并排展示，和工坊选中项复用同一套木框及高亮字体。
	for i in range(ChunkSave.DIFFICULTY_NAMES.size()):
		var option := Button.new()
		option.text = ChunkSave.DIFFICULTY_NAMES[i]
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.custom_minimum_size.y = 23
		option.add_theme_font_size_override("font_size", 11)
		option.pressed.connect(_select_difficulty.bind(i))
		difficulty_row.add_child(option)
		_difficulty_buttons.append(option)
	new_create_btn.pressed.connect(_on_create_world_confirmed)
	new_cancel_btn.pressed.connect(_close_new_world_dialog)
	new_name_edit.text_submitted.connect(func(_text: String) -> void: _on_create_world_confirmed())
	new_seed_edit.text_submitted.connect(func(_text: String) -> void: _on_create_world_confirmed())

	load_back_btn.pressed.connect(_close_load_save_dialog)
	delete_confirm_btn.pressed.connect(_on_delete_confirmed)
	delete_cancel_btn.pressed.connect(_close_delete_confirm)

	_refresh_footer_summary()
	new_world_btn.grab_focus()
	MusicManager.enter_menu()


func _unhandled_input(event: InputEvent) -> void:
	if _entering_world:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode != KEY_ESCAPE:
		return
	if delete_confirm_overlay.visible:
		_close_delete_confirm()
		get_viewport().set_input_as_handled()
	elif handbook.visible:
		_close_handbook()
		get_viewport().set_input_as_handled()
	elif new_world_overlay.visible:
		_close_new_world_dialog()
		get_viewport().set_input_as_handled()
	elif load_save_overlay.visible:
		_close_load_save_dialog()
		get_viewport().set_input_as_handled()


## 手册不接触展示世界或存档。隐藏整组主按钮，避免 Tab 在阅读中选中背后的退出按钮。
func _open_handbook() -> void:
	if _entering_world or new_world_overlay.visible or load_save_overlay.visible:
		return
	$MainCenter.hide()
	MusicManager.set_menu_dialog_open(true)
	handbook.open()


## 返回按钮和 Esc 共用出口，焦点和背景音乐一起恢复。
func _close_handbook() -> void:
	handbook.hide()
	$MainCenter.show()
	handbook_btn.grab_focus()
	MusicManager.set_menu_dialog_open(false)


func _refresh_footer_summary() -> void:
	var worlds := _save.list_worlds()
	if worlds.is_empty():
		footer_label.text = "暂无存档"
	else:
		var latest := worlds[0]
		var latest_name := String(latest.get("world_name", "世界 #%d" % int(latest["seed"])))
		footer_label.text = "存档 %d · 最近游玩 %s" % [worlds.size(), latest_name]


func _on_open_new_world() -> void:
	if _entering_world:
		return
	MusicManager.set_menu_dialog_open(true)
	load_save_overlay.hide()
	delete_confirm_overlay.hide()
	new_name_edit.text = ""
	new_seed_edit.text = ""
	_select_difficulty(ChunkSave.Difficulty.NORMAL)
	new_error_label.text = ""
	new_error_label.hide()
	new_world_overlay.show()
	new_name_edit.grab_focus()


func _close_new_world_dialog() -> void:
	new_world_overlay.hide()
	new_world_btn.grab_focus()
	if not _entering_world:
		MusicManager.set_menu_dialog_open(false)


func _select_difficulty(index: int) -> void:
	_difficulty = index
	for i in range(_difficulty_buttons.size()):
		var button := _difficulty_buttons[i]
		var selected := i == index
		var style := get_theme_stylebox(&"workshop_selected" if selected else &"workshop_row", &"CityWallSkin")
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", style if selected else get_theme_stylebox(&"workshop_hover", &"CityWallSkin"))
		button.add_theme_color_override("font_color", get_theme_color(&"accent" if selected else &"paper", &"CityWallSkin"))


func _on_random_seed_pressed() -> void:
	new_seed_edit.text = str(_save.draw_unused_seed())
	new_error_label.hide()


func _show_new_world_error(message: String) -> void:
	new_error_label.text = message
	new_error_label.show()


func _on_create_world_confirmed() -> void:
	if _entering_world:
		return
	var raw_seed := new_seed_edit.text.strip_edges()
	var chosen_seed := 0
	if raw_seed.is_empty():
		chosen_seed = _save.draw_unused_seed()
	else:
		if not raw_seed.is_valid_int():
			_show_new_world_error("请输入正整数种子")
			return
		var parsed := int(raw_seed)
		if parsed <= 0 or parsed > 2147483647:
			_show_new_world_error("种子范围 1～2147483647")
			return
		if _save.world_exists(parsed):
			_show_new_world_error("种子 %d 已有存档，请换种子或加载存档" % parsed)
			return
		chosen_seed = parsed

	var world_title := new_name_edit.text.strip_edges()
	if _save.open_world(chosen_seed, chosen_seed, DEFAULT_TREE_DENSITY, DEFAULT_GRASS_DENSITY, world_title, _difficulty) != OK:
		_show_new_world_error(_save.last_error)
		return
	if _save.save_default_seed(chosen_seed) != OK:
		_show_new_world_error(_save.last_error)
		return
	_transition_to_world(new_error_label)


func _on_open_load_saves() -> void:
	if _entering_world:
		return
	MusicManager.set_menu_dialog_open(true)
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
	if not _entering_world:
		MusicManager.set_menu_dialog_open(false)


func _rebuild_save_list() -> void:
	for child in save_list.get_children():
		save_list.remove_child(child)
		child.queue_free()

	var worlds := _save.list_worlds()
	save_count_label.text = "共 %d 个" % worlds.size()
	if worlds.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "\n暂无存档"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", get_theme_color(&"muted", &"CityWallSkin"))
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
	# 上次游玩的存档用青色描边，并保留文字标签便于辨认。
	row_panel.theme_type_variation = &"RecentSaveRow" if is_last else &"SaveRow"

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
		title_line.add_theme_color_override("font_color", get_theme_color(&"bad", &"CityWallSkin"))
	else:
		title_line.text = "【%s】%s%s" % [ChunkSave.DIFFICULTY_NAMES[int(entry["difficulty"])], world_title, badge]
		title_line.add_theme_color_override("font_color", get_theme_color(&"title", &"CityWallSkin"))
	title_line.clip_text = true
	info_box.add_child(title_line)

	# 存档条目按需创建。摘要、正常标题和异常提示分别从 CityWallSkin 取色。
	var meta_line := Label.new()
	meta_line.add_theme_font_size_override("font_size", 9)
	meta_line.add_theme_color_override("font_color", get_theme_color(&"muted", &"CityWallSkin"))
	var clock_text := _format_clock(float(entry["time_hours"]))
	var date_text := _format_unix_local(int(entry["updated_unix"]))
	var territory_size := int(entry["territory_area"])
	var area_text := "%d 格" % territory_size if territory_size >= 0 else "未知"
	# 将领土放在第二行开头，长种子和时间戳挤占空间时仍能读到。
	meta_line.text = "种子 %d · 第 %d 天 %s · %s\n领土 %s · 探索 %d 块 · 分基地 %d" % [
		target_seed,
		int(entry["day_count"]),
		clock_text,
		date_text,
		area_text,
		int(entry["explored_chunks"]),
		int(entry["sub_base_count"]),
	]
	meta_line.clip_text = true
	info_box.add_child(meta_line)

	var enter_btn := Button.new()
	enter_btn.text = "进入"
	enter_btn.custom_minimum_size = Vector2(46, 26)
	enter_btn.add_theme_font_size_override("font_size", 11)
	enter_btn.disabled = is_corrupt
	enter_btn.pressed.connect(func() -> void: _on_enter_world(target_seed))
	hbox.add_child(enter_btn)

	var del_btn := Button.new()
	del_btn.text = "删除"
	del_btn.custom_minimum_size = Vector2(44, 26)
	del_btn.add_theme_font_size_override("font_size", 11)
	del_btn.theme_type_variation = &"DangerButton"
	del_btn.pressed.connect(func() -> void: _on_request_delete_world(target_seed, world_title))
	hbox.add_child(del_btn)

	return row_panel


func _on_enter_world(target_seed: int) -> void:
	if _entering_world:
		return
	if _save.save_default_seed(target_seed) != OK:
		load_status_label.text = _save.last_error
		load_status_label.show()
		return
	_transition_to_world(load_status_label)


func _transition_to_world(error_label: Label) -> void:
	if _entering_world:
		return
	_entering_world = true
	_set_menu_interaction_disabled(true)
	await MusicManager.fade_out_for_transition_and_wait()
	var err: Error = get_tree().change_scene_to_file(CHUNK_WORLD_SCENE_PATH)
	if err != OK:
		_entering_world = false
		_set_menu_interaction_disabled(false)
		MusicManager.enter_menu()
		# 切场失败会留在原弹窗，重新启动 OP 时仍须维持轻声。
		MusicManager.set_menu_dialog_open(new_world_overlay.visible or load_save_overlay.visible)
		if error_label != null:
			error_label.text = "无法进入世界（%s）" % error_string(err)
			error_label.show()


func _set_menu_interaction_disabled(disabled: bool) -> void:
	new_world_btn.disabled = disabled
	load_save_btn.disabled = disabled
	handbook_btn.disabled = disabled
	exit_btn.disabled = disabled
	new_create_btn.disabled = disabled
	new_cancel_btn.disabled = disabled
	random_seed_btn.disabled = disabled
	for option in _difficulty_buttons:
		option.disabled = disabled
	load_back_btn.disabled = disabled
	delete_confirm_btn.disabled = disabled
	delete_cancel_btn.disabled = disabled
	for child in save_list.get_children():
		for btn in child.find_children("*", "Button", true, false):
			var row_btn := btn as Button
			if row_btn != null:
				row_btn.disabled = disabled


func _on_request_delete_world(target_seed: int, world_title: String) -> void:
	if _entering_world:
		return
	_pending_delete_seed = target_seed
	delete_message_label.text = "永久删除存档「%s」（种子 %d）？" % [world_title, target_seed]
	delete_confirm_overlay.show()
	delete_cancel_btn.grab_focus()


func _close_delete_confirm() -> void:
	_pending_delete_seed = 0
	delete_confirm_overlay.hide()
	if load_save_overlay.visible:
		load_back_btn.grab_focus()


func _on_delete_confirmed() -> void:
	if _entering_world:
		return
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
	if _entering_world:
		return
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
