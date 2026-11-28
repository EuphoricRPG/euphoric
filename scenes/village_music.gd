# village_music.gd - Scene music plus fog-of-war notification.
extends TileMapLayer

@export var source: AudioStream = null
@export var source_comment: String = ""
@export var enable_fog_of_war: bool = true
@export var fog_sight_range: int = 6

func _ready():
	if source:
		Audio.play_music(source)

	# FogOfWar is managed as a singleton on Camera2D — see scenes/fog_of_war.gd
	if enable_fog_of_war and FogOfWar.instance:
		FogOfWar.instance.call_deferred("refresh_for_new_scene")
