class_name DayNightLighting
extends Node
## Day / night look for any 2.5D scene (camp or battle). Follows PartyManager.is_night and
## EventBus.time_of_day_changed, tweening the sun, ambient light, sky colour and the lights that
## only glow at night (camp fire, lanterns). Purely visual — gameplay effects of night live in
## combat_rules.json "night" / camp_rules.json.

@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment
## Lights scaled from 0 (day) to their editor energy (night), e.g. fire glow.
@export var night_lights: Array[Light3D] = []
## Lights dimmed by day_light_scale during the day (e.g. a fire that still burns by day).
@export var day_dim_lights: Array[Light3D] = []
@export var day_light_scale: float = 0.35
@export var follow_party: bool = true
@export var transition_time: float = 1.2

@export_group("Day")
@export var day_sun_energy: float = 1.1
@export var day_sun_color: Color = Color(1.0, 0.96, 0.88)
@export var day_ambient_color: Color = Color(0.85, 0.85, 0.9)
@export var day_ambient_energy: float = 0.6
@export var day_sky_color: Color = Color(0.55, 0.68, 0.78)

@export_group("Night")
@export var night_sun_energy: float = 0.25  ## moonlight
@export var night_sun_color: Color = Color(0.55, 0.65, 1.0)
@export var night_ambient_color: Color = Color(0.3, 0.36, 0.6)
@export var night_ambient_energy: float = 0.35
@export var night_sky_color: Color = Color(0.05, 0.07, 0.14)

var is_night: bool = false
var _base_energy: Dictionary = {}  # Light3D -> editor energy
var _tween: Tween


func _ready() -> void:
	for l in night_lights + day_dim_lights:
		if l:
			_base_energy[l] = l.light_energy
	var night := is_night
	if follow_party:
		var party := get_node_or_null("/root/PartyManager")
		if party:
			night = bool(party.is_night)
		var bus := get_node_or_null("/root/EventBus")
		if bus:
			bus.time_of_day_changed.connect(apply)
	apply(night, true)


## Registers lights built at runtime (their current energy becomes the night energy) and re-applies.
func set_lights(night_only: Array[Light3D], day_dimmed: Array[Light3D]) -> void:
	night_lights = night_only
	day_dim_lights = day_dimmed
	for l in night_lights + day_dim_lights:
		if l and not _base_energy.has(l):
			_base_energy[l] = l.light_energy
	apply(is_night, true)


## Switches to the night or day look (tweened unless instant).
func apply(night: bool, instant: bool = false) -> void:
	is_night = night
	if _tween:
		_tween.kill()
		_tween = null
	var env := world_environment.environment if world_environment else null
	var targets: Array = []  # [object, property, value]
	if sun:
		targets.append([sun, "light_energy", night_sun_energy if night else day_sun_energy])
		targets.append([sun, "light_color", night_sun_color if night else day_sun_color])
	if env:
		targets.append([env, "ambient_light_color", night_ambient_color if night else day_ambient_color])
		targets.append([env, "ambient_light_energy", night_ambient_energy if night else day_ambient_energy])
		targets.append([env, "background_color", night_sky_color if night else day_sky_color])
	for l in night_lights:
		if l:
			targets.append([l, "light_energy", float(_base_energy.get(l, 1.0)) if night else 0.0])
	for l in day_dim_lights:
		if l:
			var e := float(_base_energy.get(l, 1.0))
			targets.append([l, "light_energy", e if night else e * day_light_scale])
	if instant or transition_time <= 0.0 or not is_inside_tree():
		for t: Array in targets:
			(t[0] as Object).set(t[1], t[2])
		return
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	for t: Array in targets:
		_tween.tween_property(t[0], NodePath(t[1]), t[2], transition_time)
