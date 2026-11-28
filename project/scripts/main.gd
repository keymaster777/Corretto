extends Control
## Corretto: shows the sessions corretto_logger.sh has recorded. Holds the app's
## state (the session on screen, the logger's settings), loads sessions, and
## starts and stops the logger; the sidebar and pages in main.tscn present it
## (components/option_stepper.gd, pages/page.gd).

const Data := preload("res://scripts/data_store.gd")
const Sys := preload("res://scripts/sys_reader.gd")
const Fmt := preload("res://scripts/fmt.gd")
const Page := preload("res://pages/page.gd")

const DEFAULT_INTERVAL := 15
const DEFAULT_LENGTH := 3600
const MAX_ROWS := 50000
## The logger keeps this many sessions (corretto_logger.sh MAX_SESSIONS)
const MAX_SESSIONS := 5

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
var logger_pid := 0
## New Session pressed with MAX_SESSIONS saved: another press before this
## (ticks, ms) confirms
var confirm_new_until := 0

@onready var _pages: TabContainer = %Pages
@onready var _probe := %Probe
@onready var _length := %Length
@onready var _viewing := %Viewing
@onready var _session_button: Button = %SessionButton
@onready var _page_select := %PageSelect
@onready var _recording_label: Label = %RecordingLabel
@onready var _flash := %FlashBox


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
	var names := PackedStringArray()
	for i in _pages.get_tab_count():
		names.append(_pages.get_tab_title(i))
	_page_select.set_options(names, _pages.current_tab)
	_probe.grab_focus()
	live = sys.read()
	_show_live()

	await get_tree().process_frame
	logger_pid = _logger_pid()
	_scan_sessions(true)


# --- Input --------------------------------------------------------------------

## On the device gptokeyb turns the buttons into keys (corretto.gptk), as in
## PortMaster's other Godot 4.3 ports. The sidebar uses Godot's ui_* actions
## (arrows, Enter) with their joypad events taken out, so a button can't count
## twice if Godot sees the pad as well.
func _setup_input() -> void:
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			for e in InputMap.action_get_events(action):
				if e is InputEventJoypadButton or e is InputEventJoypadMotion:
					InputMap.action_erase_event(action, e)
	_add_action("m_page_next", [KEY_E])  # R1 / R2
	_add_action("m_page_prev", [KEY_Q])  # L1 / L2


func _add_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)


## Polled rather than taken from _input, so each press counts once.
func _process(_delta: float) -> void:
	var count := _pages.get_tab_count()
	if Input.is_action_just_pressed("m_page_next"):
		_pages.current_tab = (_pages.current_tab + 1) % count
	elif Input.is_action_just_pressed("m_page_prev"):
		_pages.current_tab = (_pages.current_tab + count - 1) % count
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


func _start_session() -> void:
	if logger_path.is_empty() or not FileAccess.file_exists(logger_path):
		_flash_message("Can't find the logger (corretto_logger.sh)", 4.0, true)
		return
	_write_conf()
	# Detached like Corretto.sh does it, so it outlives Corretto
	var cmd := "if command -v setsid >/dev/null 2>&1; then setsid sh \"$0\" \"$1\" </dev/null >/dev/null 2>&1 & " \
		+ "else nohup sh \"$0\" \"$1\" </dev/null >/dev/null 2>&1 & fi"
	OS.create_process("/bin/sh", ["-c", cmd, logger_path, data_dir])
	_flash_message("Session started: %s, probing every %d s" % [_length_text(), interval])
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
	var labels := PackedStringArray()
	for s in sessions:
		labels.append(_session_name(s))
	_viewing.set_options(labels, sessions.find(view))
	_load_view()


## "11/27 14:54", local time
static func _session_name(start: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(start + Time.get_time_zone_from_system().bias * 60)
	return "%d/%d %02d:%02d" % [d.month, d.day, d.hour, d.minute]


func _load_view() -> void:
	data.load_csv("%s/sessions/%d.csv" % [data_dir, view] if view > 0 else "")
	_show_session()


func _length_text() -> String:
	return _length.options[_length.index].to_lower() if length > 0 else "until power off"


# --- To the screen -------------------------------------------------------------

## What the pages show, for the session on screen (see pages/page.gd).
func _context() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var recording := view > 0 and view == _recording()
	var t0 := float(view) if view > 0 else now - 3600.0
	var t1 := now
	if data.size() > 0:
		t0 = minf(t0, data.ts[0])
		if recording:
			# The graphs span the whole session and fill in as it's recorded
			t1 = maxf(t0 + length, data.ts[-1]) if length > 0 else maxf(now, data.ts[-1])
		else:
			t1 = data.ts[-1]
	t1 = maxf(t1, t0 + 60.0)
	return {
		"data": data, "i0": 0, "i1": data.size(), "t0": t0, "t1": t1,
		"interval": interval, "live": live, "recording": recording,
		"stats": data.analyze(0, data.size()), "spans": data.spans(0, data.size()),
	}


## Updates the sidebar and the current page (the others catch up when shown).
func _show_session() -> void:
	var recording := _recording()
	_session_button.text = "Stop Session" if recording > 0 else "New Session"
	_session_button.theme_type_variation = &"StopButton" if recording > 0 else &"StartButton"
	_show_time_left()
	var page := _pages.get_current_tab_control() as Page
	if page:
		page.show_range(_context())


## "Recording, 54m left" over the session picker, while it shows the session
## being recorded.
func _show_time_left() -> void:
	_recording_label.visible = view > 0 and view == _recording()
	if length <= 0:
		_recording_label.text = "Recording, until power off"
	else:
		var left := float(view + length) - Time.get_unix_time_from_system()
		_recording_label.text = "Recording, %s left" % Fmt.dur(maxf(left, 0.0))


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


func _on_viewing_changed(index: int) -> void:
	view = sessions[index]
	_load_view()


func _on_session_button_pressed() -> void:
	if _recording() > 0:
		_stop_session()
	elif sessions.size() >= MAX_SESSIONS and Time.get_ticks_msec() > confirm_new_until:
		confirm_new_until = Time.get_ticks_msec() + 6000
		_flash_message("This replaces the oldest session, %s.\nPress again to start." % _session_name(sessions[0]), 6.0, true)
	else:
		confirm_new_until = 0
		_start_session()


func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _on_page_select_changed(index: int) -> void:
	_pages.current_tab = index


func _on_pages_tab_changed(tab: int) -> void:
	if is_node_ready():
		_page_select.index = tab
		_show_session()


func _on_live_timer_timeout() -> void:
	live = sys.read()
	_show_live()
	_show_time_left()
	# Notice a session ending (its length reached) while Corretto is open
	var pid := _logger_pid()
	if pid != logger_pid:
		logger_pid = pid
		_scan_sessions()


## Keeps a session being recorded up to date on screen.
func _on_reload_timer_timeout() -> void:
	if view > 0 and view == _recording():
		_load_view()
