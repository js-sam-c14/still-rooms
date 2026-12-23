extends StaticBody3D
## A still figure. Three hits and it drops. Looking at one makes it twitch.

var hp := 3
var dead := false
var noticed := false
var twitch := 0.0
var fall := 0.0
var flash_left := 0.0
var mats: Array[StandardMaterial3D] = []


func _process(delta: float) -> void:
	if twitch > 0.0 and not dead:
		twitch = maxf(twitch - delta, 0.0)
		rotation.y = sin(twitch * 46.0) * 0.12
	if flash_left > 0.0:
		flash_left = maxf(flash_left - delta, 0.0)
		if flash_left <= 0.0:
			for mat in mats:
				mat.emission_energy_multiplier = 0.0
	if dead:
		fall = minf(fall + delta * 1.8, 1.0)
		rotation.z = lerpf(0.0, PI * 0.46, fall)


func notice() -> void:
	if noticed or dead:
		return
	noticed = true
	twitch = 0.45


func damage() -> bool:
	if dead:
		return false
	hp -= 1
	flash_left = 0.12
	for mat in mats:
		mat.emission_enabled = true
		mat.emission = Color(0.847, 0.784, 0.69)
		mat.emission_energy_multiplier = 0.9
	if hp <= 0:
		dead = true
		collision_layer = 0
		collision_mask = 0
	return true
