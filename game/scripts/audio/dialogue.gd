extends Node
## Voiced lines with subtitles (autoload "Dialogue"). Lines live in res://data/dialogue.json
## (see docs/DIALOGUE.md). One voice channel: lines never overlap, so no speaker ever talks
## over themself. A busy channel queues comms and boss lines, drops stale barks, and a
## higher-priority line (a boss intro) cuts in over a lower one (a bark).
##
##   Dialogue.play("curfew_warning")      # by id; returns false if it could not play/queue
##   Dialogue.play_group("bark_bite_")    # a random line whose id starts with the prefix
##   Dialogue.start_menu_banter()         # Nia and Sol chat while the main menu idles
##
## Subtitles: a bottom-centre label on its own CanvasLayer (menu and game), the speaker's
## name in their colour. Off when Settings.subtitles is false.

signal line_started(id: String)
signal line_finished(id: String)

const DATA := "res://data/dialogue.json"
const BARK_MAX_WAIT := 1.5 # a queued bark older than this is dropped, it would be stale
const QUEUE_MAX_WAIT := 20.0
const BANTER_IDLE := 9.0 # seconds without input before the menu banter starts
const BANTER_GAP := Vector2(22.0, 36.0) # seconds between two menu exchanges

var lines := {} # id -> Dictionary
var speakers := {}
var current := {} # the line playing now ({} when free)
var queue: Array = [] # [{line, at}]
var _player: AudioStreamPlayer
var _ends_at := 0 # msec when the current line is over (audio and subtitle)
var _last := {} # id -> msec last played (cooldowns)
var _layer: CanvasLayer
var _panel: PanelContainer
var _label: RichTextLabel
var _sub_fade := 0.0
var _banter := false
var _banter_next := 0 # msec
var _banter_idx := 0
var _last_input := 0 # msec
## Faces (face_anim.gd): mouth envelopes of the voiced clips (data/voice_env.json, 30 per second,
## 0..15 each; tools/build_voice_env.py) and when the current line started.
const ENV_DATA := "res://data/voice_env.json"
var _env := {} # audio path -> PackedByteArray
var _env_rate := 30.0
var _started := 0 # msec
var _line_secs := 0.0
var _has_audio := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load("res://scripts/settings.gd").ensure_buses()
	_load()
	_load_env()
	_player = AudioStreamPlayer.new()
	_player.bus = "Voice"
	add_child(_player)
	_build_subtitles()


func _load() -> void:
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f == null:
		push_error("Dialogue: cannot open " + DATA)
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		push_error("Dialogue: bad JSON in " + DATA)
		return
	speakers = d.get("speakers", {})
	for l in d.get("lines", []):
		lines[l.id] = l


func _load_env() -> void:
	var f := FileAccess.open(ENV_DATA, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return
	_env_rate = float(d.get("rate", 30))
	var clips: Dictionary = d.get("clips", {})
	for k in clips:
		var hex := String(clips[k])
		var b := PackedByteArray()
		b.resize(hex.length())
		for i in hex.length():
			b[i] = hex.unicode_at(i) - (48 if hex.unicode_at(i) < 58 else 87)
		_env[k] = b


## The loudness envelope of a clip (a voiced line, or a creature's hiss / grunt; face_anim.gd), 0..15
## per frame at `_env_rate`; empty when none was built.
func envelope(path: String) -> PackedByteArray:
	return _env.get(path, PackedByteArray())


var _mix_pos := -1.0 # mouth(): the playback position at the last mix, and when it moved (usec)
var _mix_at := 0


## How open `speaker`'s mouth is right now, 0..1 (face_anim.gd): 0 unless the line playing is theirs.
## A voiced line follows its clip's envelope; a subtitle-only line gets a syllable rhythm from its text.
func mouth(speaker: String) -> float:
	if current.is_empty() or String(current.get("speaker", "")) != speaker:
		return 0.0
	var t := (Time.get_ticks_msec() - _started) / 1000.0
	if _has_audio and _player.playing:
		# FIGHT SMOOTH 3: AudioServer.get_time_since_last_mix() takes the audio driver's lock, which the
		# mix thread holds while it fills a buffer: the main thread waited up to ~6 ms for it, every frame
		# a voiced line played (Sol's barks mid-fight). The playback position steps once a mix; our own
		# clock fills in between.
		var pos := _player.get_playback_position()
		var now := Time.get_ticks_usec()
		if pos != _mix_pos:
			_mix_pos = pos
			_mix_at = now
		t = pos + minf((now - _mix_at) / 1000000.0, 0.1)
	var env: PackedByteArray = _env.get(String(current.get("audio", "")), PackedByteArray())
	if _has_audio and not env.is_empty():
		var x := t * _env_rate
		var i := int(x)
		if i >= env.size() - 1:
			return 0.0 if i >= env.size() else env[i] / 15.0
		return lerpf(env[i], env[i + 1], x - i) / 15.0
	return syllables(String(current.get("text", "")), t, _line_secs)


## A plausible talking rhythm for `text` spoken over `secs`, at `t` s in: one opening per vowel group,
## each a little different, shut on spaces after punctuation and once the words run out.
static func syllables(text: String, t: float, secs: float) -> float:
	var talk := clampf(text.length() * 0.062, 0.4, maxf(secs - 0.15, 0.4))
	if t < 0.0 or t >= talk or text.is_empty():
		return 0.0
	var u := t / talk
	var ci := clampi(int(u * text.length()), 0, text.length() - 1)
	# a pause: the gap after a comma, full stop, dash or ellipsis
	var j := ci
	while j > 0 and text[j] == " ":
		j -= 1
	if text[ci] == " " and ",.;:!?-…".contains(text[j]):
		return 0.0
	var vowels := 0
	var prev := false
	for c in text.to_lower():
		var v := "aeiouy".contains(c)
		if v and not prev:
			vowels += 1
		prev = v
	vowels = maxi(vowels, 1)
	var x := u * vowels
	var k := fmod(x, 1.0)
	var amp := 0.55 + 0.45 * absf(sin(floorf(x) * 12.9898 + 1.7)) # each syllable its own size
	return amp * pow(sin(k * PI), 0.75)


func _build_subtitles() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_FULL_RECT)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(anchor)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -132
	anchor.add_child(_panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", 20)
	_label.add_theme_font_size_override("bold_font_size", 20)
	_label.add_theme_color_override("default_color", Color(0.95, 0.92, 0.88))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 5)
	_panel.add_child(_label)
	_panel.visible = false


# ---------------------------------------------------------------- API
func has_line(id: String) -> bool:
	return lines.has(id)


## Play a line by id. Returns true if it started or was queued.
func play(id: String) -> bool:
	if not lines.has(id):
		push_warning("Dialogue: no line '%s'" % id)
		return false
	var l: Dictionary = lines[id]
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -1000000)) < int(float(l.get("cooldown", 0)) * 1000.0):
		return false
	if not _audio().unlocked:
		return false # browsers: nothing before the first gesture
	var pr := int(l.get("priority", 1))
	if current.is_empty():
		_start(l)
		return true
	if pr > int(current.get("priority", 0)):
		_stop_current() # a boss intro beats a bark
		_start(l)
		return true
	if pr <= 1 and l.get("category", "") == current.get("category", ""):
		return false # one bark at a time; the moment has passed
	for q in queue:
		if q.line.id == id:
			return true
	queue.append({"line": l, "at": now})
	queue.sort_custom(func(a, b): return int(a.line.priority) > int(b.line.priority))
	_last[id] = now # the cooldown starts now, so a queued bark can't be re-queued
	return true


## Play a random line whose id starts with `prefix` (variants: bark_bite_1, bark_bite_2).
func play_group(prefix: String) -> bool:
	var ids := []
	var now := Time.get_ticks_msec()
	for id in lines:
		if id.begins_with(prefix) and now - int(_last.get(id, -1000000)) >= int(float(lines[id].get("cooldown", 0)) * 1000.0):
			ids.append(id)
	if ids.is_empty():
		return false
	var ok := play(ids.pick_random())
	if ok:
		for id in ids: # variants share the cooldown
			_last[id] = now
	return ok


func is_speaking() -> bool:
	return not current.is_empty()


func stop_all() -> void:
	queue.clear()
	_stop_current()


## Low blood: Sol grunts first, Nia nags if it stays low.
func on_player_hurt(frac: float) -> void:
	if frac < 0.3:
		if not play_group("bark_lowhp_") and frac < 0.2:
			play("nia_low_blood")


# ---------------------------------------------------------------- menu banter
func start_menu_banter() -> void:
	_banter = true
	_last_input = Time.get_ticks_msec()
	_banter_next = _last_input + int(BANTER_IDLE * 1000.0)


func stop_menu_banter() -> void:
	_banter = false
	if current.get("category", "") == "menu":
		stop_all()


func _menu_pairs() -> Array:
	var ids := []
	for id in lines:
		if id.begins_with("menu_lair_") and id.ends_with("a"):
			ids.append(id)
	ids.sort()
	return ids


func _input(event: InputEvent) -> void:
	if not _banter:
		return
	if event is InputEventMouseMotion and event.relative.length() < 4.0:
		return
	if event is InputEventJoypadMotion and absf(event.axis_value) < 0.5:
		return
	_last_input = Time.get_ticks_msec()
	if event.is_pressed() and current.get("category", "") == "menu":
		stop_all() # never talk over the player clicking
		_banter_next = _last_input + int(BANTER_IDLE * 1000.0)


func _banter_tick(now: int) -> void:
	if not current.is_empty() or not queue.is_empty() or now < _banter_next:
		return
	if now - _last_input < int(BANTER_IDLE * 1000.0):
		return
	var pairs := _menu_pairs()
	if pairs.is_empty():
		return
	var a: String = pairs[_banter_idx % pairs.size()]
	_banter_idx += 1
	if play(a):
		var b := a.left(a.length() - 1) + "b"
		if lines.has(b):
			queue.append({"line": lines[b], "at": _ends_at})
	_banter_next = now + int(randf_range(BANTER_GAP.x, BANTER_GAP.y) * 1000.0)


# ---------------------------------------------------------------- playback
func _audio() -> Node:
	return get_node("/root/Audio")


func _start(l: Dictionary) -> void:
	current = l
	var now := Time.get_ticks_msec()
	_last[l.id] = now
	var s = load(l.audio) if ResourceLoader.exists(l.audio) else null
	var secs := float(l.get("duration", 2.0))
	_has_audio = s != null
	if s != null:
		_player.stream = s
		_player.play()
		secs = maxf(secs, s.get_length())
	_ends_at = now + int(secs * 1000.0)
	_started = now
	_line_secs = secs
	_show_subtitle(l)
	line_started.emit(l.id)


func _stop_current() -> void:
	if current.is_empty():
		return
	var id: String = current.id
	_player.stop()
	current = {}
	_hide_subtitle()
	line_finished.emit(id)


func _show_subtitle(l: Dictionary) -> void:
	var sp: Dictionary = speakers.get(l.speaker, {"name": str(l.speaker).to_upper(), "color": "#ffffff"})
	_label.text = "[b][color=%s]%s[/color][/b]   %s" % [sp.color, sp.name, l.text]
	_panel.visible = subtitles_on()
	_panel.modulate.a = 1.0


func _hide_subtitle() -> void:
	_panel.visible = false


func subtitles_on() -> bool:
	return bool(load("res://scripts/settings.gd").subtitles)


func subtitle_text() -> String:
	return _label.get_parsed_text() if _panel.visible else ""


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not current.is_empty() and now >= _ends_at and not _player.playing:
		var id: String = current.id
		current = {}
		_hide_subtitle()
		line_finished.emit(id)
	if current.is_empty() and not queue.is_empty():
		while not queue.is_empty():
			var q: Dictionary = queue.pop_front()
			var wait := (now - int(q.at)) / 1000.0
			var limit := BARK_MAX_WAIT if int(q.line.priority) <= 1 else QUEUE_MAX_WAIT
			if q.line.category == "menu":
				limit = 3.0
			if wait <= limit:
				_start(q.line)
				break
	if _banter:
		_banter_tick(now)
