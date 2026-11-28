extends Node2D
class_name MonsterGump

## A visible overworld monster (an Ultima-style "gump").
##
## Evil monsters chase the hero when they get close; neutral monsters wander.
## Every gump has a finite lifespan and is deliberately slower than the hero so
## it can be outrun or stepped around.

signal caught_player(gump)
signal expired(gump)

const CONTACT_RADIUS := 20.0
const CONTACT_GRACE := 1.2
const FADE_IN_TIME := 0.35
const FADE_OUT_TIME := 3.0
const LOSE_INTEREST_DISTANCE := 22.0
const BOB_HEIGHT := 2.0

var enemy_id: String = ""
var enemy_data: Dictionary = {}
var alignment: String = "evil"
var hero: Node2D = null
var tilemap: TileMapLayer = null

var cell: Vector2i = Vector2i.ZERO
var lifespan: float = 25.0
var age: float = 0.0
var aggro_range: float = 8.0
var alive: bool = true

var move_interval: float = 0.65
var _move_clock: float = 0.0
var _facing: Vector2i = Vector2i.ZERO
var _rng: RandomNumberGenerator = null
var _sprite: Sprite2D = null
var _shadow: Sprite2D = null


func configure(
	p_enemy_id: String,
	p_data: Dictionary,
	p_alignment: String,
	p_hero: Node2D,
	p_tilemap: TileMapLayer,
	p_cell: Vector2i,
	p_lifespan: float,
	p_rng: RandomNumberGenerator,
	p_aggro_range: float
) -> void:
	enemy_id = p_enemy_id
	enemy_data = p_data
	alignment = p_alignment
	hero = p_hero
	tilemap = p_tilemap
	cell = p_cell
	lifespan = p_lifespan
	aggro_range = p_aggro_range
	_rng = p_rng if p_rng != null else RandomNumberGenerator.new()
	if p_rng == null:
		_rng.randomize()
	name = "MonsterGump"
	set_meta("enemy_id", enemy_id)
	set_meta("alignment", alignment)

	# Evil monsters are a little quicker than neutral wanderers, but both are
	# slower than the hero's 0.25 s grid step.
	if alignment == "evil":
		move_interval = _rng.randf_range(0.58, 0.72)
	else:
		move_interval = _rng.randf_range(0.85, 1.15)
	_move_clock = _rng.randf_range(0.15, move_interval)

	position = tilemap.map_to_local(cell)
	_build_visuals()


func _build_visuals() -> void:
	var texture: Texture2D = null
	var image_path := str(enemy_data.get("image", ""))
	if image_path != "" and ResourceLoader.exists(image_path):
		texture = load(image_path)
	if texture == null:
		texture = _placeholder_texture()

	_shadow = Sprite2D.new()
	_shadow.texture = _shadow_texture()
	_shadow.position = Vector2(0, 11)
	_shadow.modulate = Color(0, 0, 0, 0.3)
	_shadow.z_index = 1
	add_child(_shadow)

	_sprite = Sprite2D.new()
	_sprite.texture = texture
	_sprite.centered = true
	_sprite.z_index = 2
	add_child(_sprite)


func _placeholder_texture() -> Texture2D:
	# Keep encounters visible even if a bestiary image path is missing.
	var image := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.55, 0.1, 0.5, 0.9))
	return ImageTexture.create_from_image(image)


func _shadow_texture() -> Texture2D:
	var image := Image.create(22, 8, false, Image.FORMAT_RGBA8)
	for y in range(8):
		for x in range(22):
			var dx := (x - 10.5) / 10.5
			var dy := (y - 3.5) / 3.5
			if dx * dx + dy * dy <= 1.0:
				image.set_pixel(x, y, Color(0, 0, 0, 0.55))
	return ImageTexture.create_from_image(image)


func _process(delta: float) -> void:
	if not alive:
		return
	if not is_instance_valid(hero) or not is_instance_valid(tilemap):
		_expire()
		return

	age += delta
	lifespan -= delta
	if lifespan <= 0.0:
		_expire()
		return

	_update_visuals()

	# A short spawn grace prevents a monster from appearing on top of the hero
	# and immediately starting combat.
	if age >= CONTACT_GRACE and global_position.distance_to(hero.global_position) <= CONTACT_RADIUS:
		_catch_hero()
		return

	if global_position.distance_to(hero.global_position) > LOSE_INTEREST_DISTANCE * GameConstants.GRID_SIZE:
		_expire()
		return

	_move_clock -= delta
	if _move_clock <= 0.0:
		_step()
		_move_clock = move_interval * _rng.randf_range(0.9, 1.1)


func _update_visuals() -> void:
	var alpha := clampf(minf(age / FADE_IN_TIME, lifespan / FADE_OUT_TIME), 0.0, 1.0)
	modulate.a = alpha
	if _sprite:
		_sprite.position.y = -absf(sin(age * 4.0)) * BOB_HEIGHT
	if _shadow:
		_shadow.modulate.a = 0.3 * alpha


func _step() -> void:
	var direction := _choose_direction()
	if direction == Vector2i.ZERO:
		return
	var next_cell := cell + direction
	if not _is_cell_walkable(next_cell):
		return
	cell = next_cell
	_facing = direction
	var target := tilemap.map_to_local(cell)
	var tween := create_tween()
	tween.tween_property(self, "position", target, move_interval * 0.7) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _choose_direction() -> Vector2i:
	var hero_cell := _hero_cell()
	var should_chase := (
		alignment == "evil"
		and age >= CONTACT_GRACE
		and _cell_distance_squared(cell, hero_cell) <= aggro_range * aggro_range
	)

	if should_chase:
		var best := Vector2i.ZERO
		var best_distance := 1 << 30
		for direction in _shuffled_directions():
			var candidate := cell + direction
			if not _is_cell_walkable(candidate):
				continue
			var distance := _cell_distance_squared(candidate, hero_cell)
			if distance < best_distance:
				best_distance = distance
				best = direction
		# Take the step that closes the most distance. It is intentionally a
		# greedy chase: the hero is faster, so a straight pursuit is fair.
		if best != Vector2i.ZERO:
			return best

	# Neutral monsters (and evil ones that have not noticed the hero) meander.
	if _facing != Vector2i.ZERO and _rng.randf() < 0.62:
		var straight := cell + _facing
		if _is_cell_walkable(straight):
			return _facing

	for direction in _shuffled_directions():
		if _is_cell_walkable(cell + direction):
			return direction
	return Vector2i.ZERO


func _shuffled_directions() -> Array[Vector2i]:
	var directions: Array[Vector2i] = [
		Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP
	]
	for i in range(directions.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp := directions[i]
		directions[i] = directions[j]
		directions[j] = tmp
	return directions


func _is_cell_walkable(candidate: Vector2i) -> bool:
	if not is_instance_valid(tilemap):
		return false
	var tile_id := tilemap.get_cell_source_id(candidate)
	return tile_id >= 0 and not GameConstants.is_blocked(tile_id)


func _hero_cell() -> Vector2i:
	if not is_instance_valid(hero) or not is_instance_valid(tilemap):
		return cell
	return tilemap.local_to_map(tilemap.to_local(hero.global_position))


func _cell_distance_squared(a: Vector2i, b: Vector2i) -> int:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy


func _catch_hero() -> void:
	if not alive:
		return
	alive = false
	caught_player.emit(self)
	queue_free()


func _expire() -> void:
	if not alive:
		return
	alive = false
	expired.emit(self)
	queue_free()


## Removes the gump without emitting a caught/expired signal. Used when combat
## starts or when the overworld is being reset.
func despawn() -> void:
	alive = false
	queue_free()
