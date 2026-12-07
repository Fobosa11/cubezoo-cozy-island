extends Node
## Autoload audio + haptics. BGM/ambient files are optional: if the user drops
## them into assets/audio they are picked up automatically, otherwise the game
## stays quiet (and the existing WAV SFX continue to work).

signal muted_changed(muted: bool)

const AUDIO_DIR: String = "res://assets/audio/"
const BGM_JAPAN: String = "res://assets/audio/bgm_japan.ogg"
const BGM_MEDIEVAL: String = "res://assets/audio/bgm_medieval.ogg"
const AMBIENT_NATURE: String = "res://assets/audio/ambient_nature.ogg"

var _muted: bool = false
var _era: String = ""
var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0
var _bgm_tween: Tween
var _streams: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_a = _make_player("BgmA", -80.0)
	_bgm_b = _make_player("BgmB", -80.0)
	_ambient = _make_player("Ambient", -80.0)
	for i: int in 3:
		_sfx_players.append(_make_player("Sfx%d" % i, -4.0))
	_cache_streams()


func _cache_streams() -> void:
	for name: String in ["bgm_japan.ogg", "bgm_medieval.ogg", "ambient_nature.ogg",
			"sfx_wind.wav", "sfx_ice_break.wav", "sfx_bonus.wav",
			"pop.wav", "merge.wav", "whoosh.wav"]:
		var path: String = AUDIO_DIR + name
		if ResourceLoader.exists(path):
			_streams[name] = load(path)


func set_era(era: String) -> void:
	if era == _era:
		return
	_era = era
	var next_path: String = BGM_JAPAN if era == "japan" else BGM_MEDIEVAL
	if not ResourceLoader.exists(next_path):
		_stop_bgm()
		_start_ambient()
		return
	var stream: AudioStream = load(next_path) as AudioStream
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	var incoming: AudioStreamPlayer = _bgm_b if _bgm_a.playing else _bgm_a
	var outgoing: AudioStreamPlayer = _bgm_a if incoming == _bgm_b else _bgm_b
	if incoming.stream != stream:
		incoming.stream = stream
	incoming.volume_db = -60.0
	incoming.play()
	if _bgm_tween != null:
		_bgm_tween.kill()
	_bgm_tween = create_tween().set_parallel(true)
	_bgm_tween.tween_property(incoming, "volume_db", -14.0, 1.0)
	if outgoing.playing:
		_bgm_tween.tween_property(outgoing, "volume_db", -60.0, 1.0)
	_bgm_tween.set_parallel(false)
	_bgm_tween.tween_callback(func() -> void:
		if outgoing.playing:
			outgoing.stop()
	)
	_start_ambient()


func _start_ambient() -> void:
	if _ambient.playing or not ResourceLoader.exists(AMBIENT_NATURE):
		return
	var stream: AudioStream = load(AMBIENT_NATURE) as AudioStream
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_ambient.stream = stream
	_ambient.volume_db = -20.0
	_ambient.play()


func _stop_bgm() -> void:
	if _bgm_tween != null:
		_bgm_tween.kill()
	for player: AudioStreamPlayer in [_bgm_a, _bgm_b]:
		if player.playing:
			player.stop()
		player.volume_db = -80.0


func toggle_mute() -> void:
	_muted = not _muted
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), _muted)
	muted_changed.emit(_muted)


func is_muted() -> bool:
	return _muted


func play_pop() -> void:
	_play_named("pop.wav", -8.0, randf_range(0.94, 1.06))


func play_merge(cascade_index: int = 0) -> void:
	_play_named("merge.wav", -6.0, 1.0 + 0.08 * float(cascade_index))


func play_reset() -> void:
	_play_named("whoosh.wav", -8.0, 0.9)


func play_wind() -> void:
	var name: String = "sfx_wind.wav" if _streams.has("sfx_wind.wav") else "whoosh.wav"
	_play_named(name, -6.0, 0.82)


func play_ice() -> void:
	var name: String = "sfx_ice_break.wav" if _streams.has("sfx_ice_break.wav") else "pop.wav"
	_play_named(name, -7.0, 1.18)


func play_bonus() -> void:
	var name: String = "sfx_bonus.wav" if _streams.has("sfx_bonus.wav") else "merge.wav"
	_play_named(name, -4.0, 1.12)


func vibrate_land() -> void:
	Input.vibrate_handheld(18)


func vibrate_shift() -> void:
	Input.vibrate_handheld(25)


func vibrate_merge() -> void:
	Input.vibrate_handheld(35)


func vibrate_combo() -> void:
	Input.vibrate_handheld(45)
	await get_tree().create_timer(0.085).timeout
	Input.vibrate_handheld(60)


func _play_named(name: String, volume_db: float, pitch: float) -> void:
	if _muted or not _streams.has(name):
		return
	var player: AudioStreamPlayer = _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	player.stream = _streams[name] as AudioStream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


func _make_player(player_name: String, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.volume_db = volume_db
	add_child(player)
	return player
