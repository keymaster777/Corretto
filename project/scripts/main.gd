extends Control
## Corretto: shows the sessions corretto_logger.sh has recorded. Holds the app's
## state (the session on screen, the logger's settings), loads sessions, and
## starts and stops the logger; the sidebar and pages in main.tscn present it
## (components/option_stepper.gd, pages/page.gd).

const Data := preload("res://scripts/data_store.gd")
const Sys := preload("res://scripts/sys_reader.gd")
const Fmt := preload("res://scripts/fmt.gd")
const Page := preload("res://pages/page.gd")
const GraphPanel := preload("res://components/graph_panel.gd")
const Palette := preload("res://scripts/palette.gd")

const DEFAULT_INTERVAL := 15
const DEFAULT_LENGTH := 3600
const MAX_ROWS := 50000
## Longest session name the keyboard takes
const MAX_NAME_LENGTH := 32
## The Home page's tab; the session's pages follow it
const HOME_TAB := 0
## Sessions compared with the viewed one at most: three on the graphs in all
const MAX_COMPARE := 2

var data_dir := ""
var logger_path := ""
var data := Data.new()
var sys := Sys.new()
var live := {}

## Logger settings, kept in logger.conf
var interval := DEFAULT_INTERVAL
var length := DEFAULT_LENGTH  # 0: until power off
## Saved sessions by start time (Unix s), oldest first, and the one on screen
var sessions: Array[int] = []
var view := 0
## The sessions overlaid on the viewed one's graphs, and their samples (in the
## same order), up to MAX_COMPARE
var compare: Array[int] = []
var cmp_data: Array[Data] = []
var logger_pid := 0
## True while Save Report steps through the pages
var _saving_report := false

@onready var _pages: TabContainer = %Pages
@onready var _probe := %Probe
@onready var _length := %Length
@onready var _session_button: Button = %SessionButton
@onready var _page_select := %PageSelect
@onready var _flash := %FlashBox
@onready var _overlay := %Overlay
@onready var _compare_bar: Control = %CompareBar
@onready var _view_bar: Control = %ViewBar
@onready var _home := %Home


func _ready() -> void:
	data_dir = OS.get_environment("CORRETTO_DATA")
	logger_path = OS.get_environment("CORRETTO_LOGGER")
	if data_dir.is_empty():
		data_dir = ProjectSettings.globalize_path("user://data")
	DirAccess.make_dir_recursive_absolute(data_dir + "/sessions")
	_setup_input()
	_read_conf()
	if not _probe.select_value(interval):
		interval = DEFAULT_INTERVAL
		_probe.select_value(interval)
	if not _length.select_value(length):
		length = DEFAULT_LENGTH
		_length.select_value(length)
	# The GPU page only on devices with a GPU busy % or temperature to read
	if sys.has_gpu():
		%GPU.set_sources(not sys.gpu_busy_file.is_empty(), not sys.gpu_temp_files.is_empty())
	else:
		var gpu: Node = %GPU
		_pages.remove_child(gpu)
		gpu.free()
	# The page stepper has the session's pages, not Home (index + 1 is the tab)
	var names := PackedStringArray()
	for i in range(1, _pages.get_tab_count()):
		names.append(_pages.get_tab_title(i))
	_page_select.set_options(names, 0)
	_show_sidebar_for_page()
	_probe.grab_focus()
	_overlay.session_list.compare_requested.connect(_on_session_compare_requested)
	_overlay.session_list.save_report_requested.connect(_on_save_report_requested)
	_home.view_requested.connect(_on_session_view_requested)
	_home.delete_requested.connect(_on_session_delete_requested)
	live = sys.read()
	_show_live()

	await get_tree().process_frame
	logger_pid = _logger_pid()
	_scan_sessions(true)
	if sessions.is_empty():
		_flash_message("Press New Session to start recording", 6.0)


# --- Input --------------------------------------------------------------------

## Under PortMaster, gptokeyb turns the buttons into keys (corretto.gptk), as in
## PortMaster's other Godot 4.3 ports. The sidebar uses Godot's ui_* actions
## (arrows, Enter) with their joypad events taken out, so a button can't count
## twice if Godot sees the pad as well.
##
## Under spruce there's no gptokeyb: launch.sh sets CORRETTO_INPUT=joypad and
## Godot reads the pad itself. The d-pad and left stick keep Godot's ui_*
## defaults; A (east, Godot's JOY_BUTTON_B) accepts, as in spruce's other apps.
var _joypad := false


func _setup_input() -> void:
	_joypad = OS.get_environment("CORRETTO_INPUT") == "joypad"
	if _joypad:
		for action in ["ui_accept", "ui_cancel"]:
			for e in InputMap.action_get_events(action):
				if e is InputEventJoypadButton:
					InputMap.action_erase_event(action, e)
		_add_action("ui_accept", [_joy_button(JOY_BUTTON_B)])
		_add_action("ui_cancel", [_joy_button(JOY_BUTTON_A)])
	else:
		for action in InputMap.get_actions():
			if String(action).begins_with("ui_"):
				for e in InputMap.action_get_events(action):
					if e is InputEventJoypadButton or e is InputEventJoypadMotion:
						InputMap.action_erase_event(action, e)
	_add_action("m_page_next", [_key(KEY_E)])  # R1 / R2 under gptokeyb
	_add_action("m_page_prev", [_key(KEY_Q)])  # L1 / L2 under gptokeyb
	if _joypad:
		_add_action("m_page_next", [_joy_button(JOY_BUTTON_RIGHT_SHOULDER), _joy_axis(JOY_AXIS_TRIGGER_RIGHT)])
		_add_action("m_page_prev", [_joy_button(JOY_BUTTON_LEFT_SHOULDER), _joy_axis(JOY_AXIS_TRIGGER_LEFT)])
	# Select: C under gptokeyb
	_add_action("m_select", [_joy_button(JOY_BUTTON_BACK)] if _joypad else [_key(KEY_C)])


func _add_action(action: String, events: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for e in events:
		InputMap.action_add_event(action, e)


func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e


func _joy_button(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


func _joy_axis(a: JoyAxis) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = 1.0
	return e


## Select+Start quits, which gptokeyb does under PortMaster.
func _joypad_quit_pressed() -> bool:
	for id in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(id, JOY_BUTTON_BACK) and Input.is_joy_button_pressed(id, JOY_BUTTON_START):
			return true
	return false


## Polled rather than taken from _input, so each press counts once.
func _process(_delta: float) -> void:
	if _joypad and _joypad_quit_pressed():
		get_tree().quit()
		return
	# The overlay window has the focus; keep the pad off the pages and sidebar
	if _overlay.is_open() or _saving_report:
		return
	# The session's pages: L/R step through them, Select opens the compare
	# overlay, B goes back Home. On Home, Show in its session list is the way in.
	if _pages.current_tab != HOME_TAB:
		var count := _pages.get_tab_count() - 1
		var at := _pages.current_tab - 1
		if Input.is_action_just_pressed("m_page_next"):
			_pages.current_tab = 1 + (at + 1) % count
		elif Input.is_action_just_pressed("m_page_prev"):
			_pages.current_tab = 1 + (at + count - 1) % count
		elif Input.is_action_just_pressed("m_select"):
			_open_compare()
		elif Input.is_action_just_pressed("ui_cancel"):
			_go_home()
	# Something in the sidebar always has the focus, even after a tap elsewhere
	if get_viewport().gui_get_focus_owner() == null:
		_probe.grab_focus()


# --- Logger -------------------------------------------------------------------

func _read_conf() -> void:
	var f := FileAccess.open(data_dir + "/logger.conf", FileAccess.READ)
	if f == null:
		return
	while not f.eof_reached():
		var kv := f.get_line().strip_edges().split("=")
		if kv.size() == 2 and kv[1].is_valid_int():
			match kv[0]:
				"interval": interval = kv[1].to_int()
				"length": length = kv[1].to_int()


func _write_conf() -> void:
	var f := FileAccess.open(data_dir + "/logger.conf", FileAccess.WRITE)
	if f:
		f.store_string("interval=%d\nlength=%d\nmax_rows=%d\n" % [interval, length, MAX_ROWS])


## The running logger's pid, or 0.
func _logger_pid() -> int:
	var s := Sys.read_line(data_dir + "/logger.pid")
	if not s.is_valid_int():
		return 0
	var pid := s.to_int()
	var f := FileAccess.open("/proc/%d/cmdline" % pid, FileAccess.READ)
	if f == null:
		return 0
	var bytes := PackedByteArray()
	for i in 512:
		var b := f.get_8()
		if f.eof_reached():
			break
		bytes.append(32 if b == 0 else b)
	return pid if bytes.get_string_from_utf8().contains("corretto_logger") else 0


## The session being recorded, or 0. The logger always records the newest.
func _recording() -> int:
	return sessions[-1] if logger_pid > 0 and not sessions.is_empty() else 0


## Asks for the new session's name, then starts it (_on_session_named).
func _ask_session_name() -> void:
	var keyboard = _overlay.keyboard
	# Still connected if the last keyboard was dismissed with back instead of
	# Enter (the disconnect only happens once a name comes in)
	if not keyboard.keyboard_result.is_connected(_on_session_named):
		keyboard.keyboard_result.connect(_on_session_named)
	var now := int(Time.get_unix_time_from_system())
	keyboard.setup("Session name", _session_date(now), false, MAX_NAME_LENGTH)


func _on_session_named(session_name: String) -> void:
	_overlay.keyboard.keyboard_result.disconnect(_on_session_named)
	# The keyboard takes no blank name; this covers one that does
	session_name = session_name.strip_edges()
	if not session_name.is_empty():
		_start_session(session_name)


## The logger names the session (sessions/<start>.name) once it has its start.
func _start_session(session_name: String) -> void:
	if logger_path.is_empty() or not FileAccess.file_exists(logger_path):
		_flash_message("Can't find the logger (corretto_logger.sh)", 4.0, true)
		return
	_write_conf()
	# Detached like Corretto.sh does it, so it outlives Corretto
	var cmd := "if command -v setsid >/dev/null 2>&1; then setsid sh \"$0\" \"$1\" \"$2\" </dev/null >/dev/null 2>&1 & " \
		+ "else nohup sh \"$0\" \"$1\" \"$2\" </dev/null >/dev/null 2>&1 & fi"
	OS.create_process("/bin/sh", ["-c", cmd, logger_path, data_dir, session_name])
	_flash_message("Started %s: %s, probing every %d s" % [session_name, _length_text(), interval])
	get_tree().create_timer(1.0).timeout.connect(_after_logger_change.bind(true))


func _stop_session() -> void:
	# TERM rather than OS.kill's KILL, so the logger removes its pid file
	OS.execute("/bin/sh", ["-c", "kill %d" % logger_pid])
	_flash_message("Session stopped")
	get_tree().create_timer(1.0).timeout.connect(_after_logger_change.bind(false))


func _after_logger_change(show_newest: bool) -> void:
	logger_pid = _logger_pid()
	_scan_sessions(show_newest)


# --- Sessions -----------------------------------------------------------------

## Finds the saved sessions and shows `view`, or the newest.
func _scan_sessions(show_newest := false) -> void:
	sessions.clear()
	for f in DirAccess.get_files_at(data_dir + "/sessions"):
		if f.get_extension() == "csv" and f.get_basename().is_valid_int():
			sessions.append(f.get_basename().to_int())
	sessions.sort()
	if show_newest or not sessions.has(view):
		view = sessions[-1] if not sessions.is_empty() else 0
	compare = compare.filter(func(c: int) -> bool: return c != view and sessions.has(c))
	_load_view()


## The session list's rows, newest first (see components/session_list/).
func _session_entries() -> Array:
	var entries := []
	var recording := _recording()
	for i in range(sessions.size() - 1, -1, -1):
		var start := sessions[i]
		entries.append({
			"start": start, "name": _session_name(start), "details": _session_details(start),
			"recording": start == recording, "viewing": start == view,
			"comparing": compare.has(start),
		})
	return entries


## "11/27 14:54 · 1h 02m · recording": its date (unless that's its name), how
## long it ran, and whether it's being recorded.
func _session_details(start: int) -> String:
	# An unnamed session is already shown by its date
	var date := _session_date(start)
	var details := PackedStringArray([date] if _session_name(start) != date else [])
	var ran := _session_length(start)
	if ran > 0.0:
		details.append(Fmt.dur(ran))
	if start == _recording():
		details.append("recording")
	return " · ".join(details)


## How long the session has run, from the timestamp on its last row. Only the
## end of the file is read, as a session can run to thousands of rows.
func _session_length(start: int) -> float:
	if start == _recording():
		return Time.get_unix_time_from_system() - start
	var f := FileAccess.open("%s/sessions/%d.csv" % [data_dir, start], FileAccess.READ)
	if f == null:
		return 0.0
	var size := f.get_length()
	f.seek(maxi(size - 512, 0))
	var lines := f.get_buffer(mini(size, 512)).get_string_from_utf8().strip_edges().split("\n")
	var ts := lines[-1].get_slice(",", 0)
	return maxf(ts.to_float() - start, 0.0) if ts.is_valid_int() else 0.0


func _delete_session(start: int) -> void:
	var session_name := _session_name(start)
	if start == _recording():
		# TERM, so it removes its pid file; it would also stop at its next
		# sample on finding its file gone
		OS.execute("/bin/sh", ["-c", "kill %d" % logger_pid])
		logger_pid = 0
	DirAccess.remove_absolute("%s/sessions/%d.csv" % [data_dir, start])
	DirAccess.remove_absolute("%s/sessions/%d.name" % [data_dir, start])
	_flash_message("Deleted " + session_name)
	_scan_sessions()


## The name given when it started (sessions/<start>.name), or its start date.
func _session_name(start: int) -> String:
	var session_name := Sys.read_line("%s/sessions/%d.name" % [data_dir, start]).strip_edges()
	return session_name if not session_name.is_empty() else _session_date(start)


## "11/27 14:54", local time
static func _session_date(start: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(start + Time.get_time_zone_from_system().bias * 60)
	return "%d/%d %02d:%02d" % [d.month, d.day, d.hour, d.minute]


func _load_view() -> void:
	cmp_data.clear()
	for c in compare:
		var cd := Data.new()
		cd.load_csv("%s/sessions/%d.csv" % [data_dir, c])
		cmp_data.append(cd)
	data.load_csv("%s/sessions/%d.csv" % [data_dir, view] if view > 0 else "")
	_show_session()
	_refresh_session_lists()


## The Home page's session list, and the compare overlay's when it's open.
func _refresh_session_lists() -> void:
	var entries := _session_entries()
	_home.set_sessions(entries)
	_overlay.session_list.refresh(entries)


func _length_text() -> String:
	return _length.options[_length.index].to_lower() if length > 0 else "until power off"


# --- Report -------------------------------------------------------------------

## Each page's size in a report, in pixels: wider than on screen, for more
## detail in the graphs
const REPORT_PAGE_SIZE := Vector2i(960, 480)
## Gaps between the pages in a report, and between its two sessions while
## comparing, in report pixels
const REPORT_GAP := 8
const REPORT_SECTION_GAP := 32

## Saves the viewed session's pages, stacked top to bottom, as one PNG in
## reports/ next to data/. While comparing, the graphs have the compared
## session overlaid, and its stat cards follow, page by page. The pages are drawn off screen
## (_ReportView) at REPORT_PAGE_SIZE while a status overlay covers the app.
func _save_report() -> void:
	if view == 0:
		_flash_message("No session to report on", 3.0, true)
		return
	_saving_report = true
	# The pages a report has (not Home)
	var pages: Array[int] = []
	for i in _pages.get_tab_count():
		if (_pages.get_child(i) as Page).in_report:
			pages.append(i)
	var total := pages.size() * (1 + compare.size())
	_overlay.show_status("Building report", "Page 1 of %d" % total)
	# Low processor mode only draws a frame when something changes, so the
	# frames waited on below could be seconds apart
	var low_processor := OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false

	var rv := _ReportView.new(REPORT_PAGE_SIZE, %Background.color, $Layer/UI.theme, _view_bar, _compare_bar)
	add_child(rv.viewport)
	var sections: Array = []
	var done := 0
	# The viewed session's pages, the compared ones overlaid on the graphs
	var shots: Array[Image] = []
	for i in pages:
		_overlay.show_status("Building report", "Page %d of %d" % [done + 1, total])
		rv.set_bars(_session_name(view), _session_details(view), view == _recording(), _compare_names())
		rv.set_heading("")
		var page := _report_page(rv, i)
		page.show_range(_context_for(view, data, compare, cmp_data))
		shots.append(await _report_grab(rv, false))
		done += 1
	sections.append(shots)
	# Then just each compared session's stat cards, page by page: its lines
	# are already on the graphs above
	for k in compare.size():
		shots = []
		for i in pages:
			_overlay.show_status("Building report", "Page %d of %d" % [done + 1, total])
			rv.set_bars("", "", false, PackedStringArray())
			rv.set_heading("%s · %s" % [_session_name(compare[k]), _pages.get_tab_title(i)])
			var page := _report_page(rv, i)
			page.show_range(_context_for(compare[k], cmp_data[k], [], []))
			for n in Page._all(page):
				if n is GraphPanel:
					n.hide()
			var shot := await _report_grab(rv, true)
			if shot:
				shots.append(shot)
			done += 1
		sections.append(shots)
	rv.viewport.queue_free()
	OS.low_processor_usage_mode = low_processor

	var report := _stack(sections)
	var dir := data_dir.get_base_dir() + "/reports"
	DirAccess.make_dir_recursive_absolute(dir)
	var title := "_vs_".join(PackedStringArray([_session_name(view)]) + _compare_names())
	var file := "%s_%s.png" % [_file_safe(title),
		Time.get_datetime_string_from_system(false, false).replace(":", "").replace("-", "").replace("T", "-")]
	var err := report.save_png(dir + "/" + file)
	_overlay.hide_status()
	_saving_report = false
	if err == OK:
		_flash_message("Report saved: reports/" + file, 4.0)
	else:
		_flash_message("Couldn't save the report (%s)" % error_string(err), 4.0, true)


## A fresh copy of page i in the report view, its graphs set up for this
## device's sources.
func _report_page(rv: _ReportView, i: int) -> Page:
	var page: Page = rv.set_page(load(_pages.get_child(i).scene_file_path))
	if page.has_method("set_sources"):
		page.set_sources(not sys.gpu_busy_file.is_empty(), not sys.gpu_temp_files.is_empty())
	return page


## The report view once it has drawn the page: the whole view, or with
## to_content just down to the page's last visible part (null when nothing's
## left showing, such as the GPU page with its graphs hidden).
func _report_grab(rv: _ReportView, to_content: bool) -> Image:
	# One frame to lay the page out and draw, one more for anything it queued
	# while drawing
	for f in 2:
		await RenderingServer.frame_post_draw
	return rv.grab_to_content() if to_content else rv.grab()


## The sections' shots stacked top to bottom, with a rule between sections.
func _stack(sections: Array) -> Image:
	var width := 0
	var height := REPORT_SECTION_GAP * (sections.size() - 1)
	for shots in sections:
		height += REPORT_GAP * (shots.size() - 1)
		for shot in shots:
			width = maxi(width, shot.get_width())
			height += shot.get_height()
	var report := Image.create(width, height, false, Image.FORMAT_RGBA8)
	report.fill(%Background.color)
	var y := 0
	for shots in sections:
		for shot in shots:
			report.blit_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), Vector2i(0, y))
			y += shot.get_height() + REPORT_GAP
		y += REPORT_SECTION_GAP - REPORT_GAP
		if y < height:
			report.fill_rect(Rect2i(0, y - REPORT_SECTION_GAP / 2 - 1, width, 2), Color(0.22, 0.74, 0.97))
	return report


## The off-screen view a report's pages are drawn in: a SubViewport (never on
## screen) holding the background, copies of the view and compare bars and one
## page.
class _ReportView:
	var viewport := SubViewport.new()
	var _box := VBoxContainer.new()
	var _view_bar: Control
	var _bar: Control
	var _heading := Label.new()
	var _page: Node

	## view_bar, bar: the app's view and compare bars, copied for the pages'
	## (main.tscn's ViewBar and CompareBar)
	func _init(size: Vector2i, bg: Color, theme: Theme, view_bar: Control, bar: Control) -> void:
		viewport.size = size
		viewport.disable_3d = true
		viewport.gui_disable_input = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var root := Control.new()
		root.theme = theme
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		viewport.add_child(root)
		var back := ColorRect.new()
		back.color = bg
		back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(back)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "top", "right", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 10)
		root.add_child(margin)
		_box.add_theme_constant_override("separation", 6)
		margin.add_child(_box)
		_view_bar = view_bar.duplicate()
		_box.add_child(_view_bar)
		_bar = bar.duplicate()
		_box.add_child(_bar)
		_heading.theme_type_variation = &"GraphTitle"
		_box.add_child(_heading)

	## The view bar for session a (its details, and whether it's recording),
	## or the compare bar for a and the compared sessions when there are any;
	## neither when a is "".
	func set_bars(a: String, details: String, recording: bool, compared: PackedStringArray) -> void:
		_view_bar.visible = not a.is_empty() and compared.is_empty()
		_bar.visible = not a.is_empty() and not compared.is_empty()
		fill_view_bar(_view_bar, a, details, recording)
		fill_compare_bar(_bar, a, compared)

	## Names the viewed session (a) and the compared ones on a compare bar
	## (main.tscn's CompareBar, or a copy); the second compared one's part
	## only shows when there is one.
	static func fill_compare_bar(bar: Control, a: String, compared: PackedStringArray) -> void:
		(bar.get_node("Row/CompareA") as Label).text = a
		for k in 2:
			var named := k < compared.size()
			var suffix: String = ["B", "C"][k]
			(bar.get_node("Row/Compare" + suffix) as Label).text = compared[k] if named else ""
			for part in ["Vs", "Swatch", "Compare"]:
				bar.get_node("Row/%s%s" % [part, suffix]).visible = named

	## A line over the page (hidden when "").
	func set_heading(text: String) -> void:
		_heading.text = text
		_heading.visible = not text.is_empty()

	## Replaces the page with a new one from scene, and returns it.
	func set_page(scene: PackedScene) -> Node:
		if _page:
			_box.remove_child(_page)
			_page.queue_free()
		_page = scene.instantiate()
		_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_box.add_child(_page)
		return _page

	## Names the session on a view bar (main.tscn's ViewBar, or a copy), with its
	## details, and the blinking light and green while it's recording.
	static func fill_view_bar(bar: Control, session_name: String, details: String, recording: bool) -> void:
		(bar.get_node("Row/ViewName") as Label).text = session_name
		var details_label := bar.get_node("Row/ViewDetails") as Label
		details_label.text = details
		details_label.theme_type_variation = &"Recording" if recording else &"Hint"
		(bar.get_node("Row/ViewRecDot") as Control).visible = recording

	func grab() -> Image:
		var img := viewport.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		return img

	## grab() cut off below the page's last visible part, or null when none
	## of the page shows.
	func grab_to_content() -> Image:
		var bottom := 0.0
		for c in _page.get_children():
			if c is Control and c.visible:
				bottom = maxf(bottom, c.get_global_rect().end.y)
		if bottom <= 0.0:
			return null
		var img := grab()
		var h := mini(ceili(bottom) + 10, img.get_height())
		return img.get_region(Rect2i(0, 0, img.get_width(), h))


## name with anything but letters, digits, - and _ made _
static func _file_safe(name: String) -> String:
	var out := ""
	for c in name:
		out += c if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_" else "_"
	return out


# --- To the screen -------------------------------------------------------------

## What the pages show, for the session on screen (see pages/page.gd).
func _context() -> Dictionary:
	return _context_for(view, data, compare, cmp_data)


## What the pages show for session v (samples d), compared with the sessions
## in cs (their samples in cds, in the same order; none when empty).
func _context_for(v: int, d: Data, cs: Array, cds: Array) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var recording := v > 0 and v == _recording()
	var t0 := float(v) if v > 0 else now - 3600.0
	var t1 := now
	if d.size() > 0:
		t0 = minf(t0, d.ts[0])
		if recording:
			# The graphs span the whole session and fill in as it's recorded
			t1 = maxf(t0 + length, d.ts[-1]) if length > 0 else maxf(now, d.ts[-1])
		else:
			t1 = d.ts[-1]
	# The compared sessions start at the left too, and the graphs run until
	# the longest one ends, by time since start
	var cmp := []
	for k in cs.size():
		var c: int = cs[k]
		var cd: Data = cds[k]
		if cd.size() == 0:
			continue
		var cmp_t0 := minf(float(c), cd.ts[0])
		var cmp_end := now if c == _recording() else cd.ts[-1]
		t1 = maxf(t1, t0 + cmp_end - cmp_t0)
		cmp.append({"data": cd, "shift": t0 - cmp_t0, "color": Palette.COMPARE[k]})
	t1 = maxf(t1, t0 + 60.0)
	var ctx := {
		"data": d, "i0": 0, "i1": d.size(), "t0": t0, "t1": t1,
		"interval": interval, "live": live, "recording": recording,
		"stats": d.analyze(0, d.size()), "spans": d.spans(0, d.size()),
		"compare": cmp,
	}
	if not cmp.is_empty():
		ctx.elapsed_from = t0
	return ctx


## Updates the sidebar and the current page (the others catch up when shown).
func _show_session() -> void:
	var home := _pages.current_tab == HOME_TAB
	_compare_bar.visible = not compare.is_empty()
	_view_bar.visible = compare.is_empty() and view > 0 and not home
	if _view_bar.visible:
		_ReportView.fill_view_bar(_view_bar, _session_name(view), _session_details(view), view == _recording())
	if not compare.is_empty():
		_ReportView.fill_compare_bar(_compare_bar, _session_name(view), _compare_names())
	var recording := _recording()
	_session_button.text = "Stop Session" if recording > 0 else "New Session"
	_session_button.theme_type_variation = &"StopButton" if recording > 0 else &"StartButton"
	var page := _pages.get_current_tab_control() as Page
	if page:
		page.show_range(_context())


func _show_live() -> void:
	var page := _pages.get_current_tab_control() as Page
	if page:
		page.show_live(live)


func _flash_message(text: String, secs := 3.0, warn := false) -> void:
	_flash.add_message(text, secs, warn)


# --- Signals --------------------------------------------------------------------

func _on_probe_changed(_index: int) -> void:
	interval = _probe.value(DEFAULT_INTERVAL)
	_write_conf()
	_flash_message("Probing every %d s%s" % [interval, " from the next sample" if _recording() > 0 else ""])


func _on_length_changed(_index: int) -> void:
	length = _length.value(DEFAULT_LENGTH)
	_write_conf()
	if _recording() > 0:
		_flash_message("This session now runs " + _length_text())
	else:
		_flash_message("New sessions run " + _length_text())
	_show_session()


## The compared sessions' names, in order.
func _compare_names() -> PackedStringArray:
	var names := PackedStringArray()
	for c in compare:
		names.append(_session_name(c))
	return names


## Select on a session's pages: the compare overlay, with Save Report.
func _open_compare() -> void:
	_overlay.session_list.open(_session_entries(), compare[0] if not compare.is_empty() else 0)


## Show on the Home page: views the session and goes to its first page.
## Viewing a compared session swaps it with the viewed one, so the
## comparison stays.
func _on_session_view_requested(start: int) -> void:
	if start != view:
		var k := compare.find(start)
		if k >= 0:
			compare[k] = view
		view = start
		_load_view()
	_pages.current_tab = mini(1, _pages.get_tab_count() - 1)
	_page_select.grab_focus()


## Compares with the session, or stops comparing one already compared. Up
## to MAX_COMPARE, so three sessions in all.
func _on_session_compare_requested(start: int) -> void:
	_overlay.session_list.dismiss()
	if compare.has(start):
		compare.erase(start)
		_flash_message("Stopped comparing with " + _session_name(start))
	elif compare.size() >= MAX_COMPARE:
		_flash_message("You can compare up to three sessions at once", 3.0, true)
		return
	else:
		compare.append(start)
		_flash_message("Comparing with " + _session_name(start))
	_load_view()


func _on_session_delete_requested(start: int) -> void:
	_delete_session(start)


func _on_session_button_pressed() -> void:
	if _recording() > 0:
		_stop_session()
	else:
		_ask_session_name()


func _on_save_report_requested() -> void:
	_overlay.session_list.dismiss()
	if not _saving_report:
		_save_report()


func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _on_page_select_changed(index: int) -> void:
	_pages.current_tab = index + 1


func _on_pages_tab_changed(tab: int) -> void:
	if is_node_ready():
		if tab != HOME_TAB:
			_page_select.index = tab - 1
		_show_sidebar_for_page()
		_show_session()


## Back to Home, with the focus on the viewed session in its list.
func _go_home() -> void:
	_pages.current_tab = HOME_TAB
	if not _home.focus_session(view):
		_session_button.grab_focus()


## The page stepper is only for a session's pages, not Home.
func _show_sidebar_for_page() -> void:
	_page_select.visible = _pages.current_tab != HOME_TAB


func _on_live_timer_timeout() -> void:
	live = sys.read()
	_show_live()
	# Notice a session ending (its length reached) while Corretto is open
	var pid := _logger_pid()
	if pid != logger_pid:
		logger_pid = pid
		_scan_sessions()


## Keeps a session being recorded up to date on screen.
func _on_reload_timer_timeout() -> void:
	var recording := _recording()
	if recording > 0 and (view == recording or compare.has(recording)):
		_load_view()
