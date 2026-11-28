# Central audio entry point (autoloaded as `Audio`).
# Owns the single music player and creates short-lived players for sound effects.
extends Node

var _music_player: AudioStreamPlayer = null
var _current_music: AudioStream = null


func _ready() -> void:
	_ensure_music_bus()
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = "Music"
	add_child(_music_player)


func _ensure_music_bus() -> void:
	if AudioServer.get_bus_index("Music") != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, "Music")
	AudioServer.set_bus_send(index, "Master")


func play_music(stream: AudioStream, loop: bool = true) -> void:
	if stream == null:
		return
	_current_music = stream
	if stream is AudioStreamOggVorbis:
		stream.loop = loop
	elif stream is AudioStreamMP3:
		stream.loop = loop
	if _music_player.stream == stream:
		if not _music_player.playing:
			_music_player.play()
		return
	_music_player.stop()
	_music_player.stream = stream
	_music_player.play()


func stop_music() -> void:
	if _music_player:
		_music_player.stop()


# Restart the most recent track, e.g. after returning from combat.
func resume_music() -> void:
	if _current_music and _music_player and not _music_player.playing:
		_music_player.play()


func play_sfx(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
