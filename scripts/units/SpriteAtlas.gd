extends RefCounted
## Pure lookup maths for the 8-way character sheets. No nodes, no state: easy to test headless.
## Sheet order: direction (sprite_spec.drawn_directions) -> animation -> frame.

## Clockwise as seen on screen, starting from "facing the viewer".
const DIRECTIONS: Array[String] = ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]


## Which of the 8 directions to draw, from a world-space facing and the camera basis.
static func direction_for(facing: Vector3, camera_basis: Basis) -> String:
	var right := Vector3(camera_basis.x.x, 0.0, camera_basis.x.z).normalized()
	var toward_viewer := right.cross(Vector3.UP)  # flat; stays valid at any tilt
	var flat := Vector3(facing.x, 0.0, facing.z)
	if flat.is_zero_approx():
		return DIRECTIONS[0]
	var angle := atan2(flat.dot(right), flat.dot(toward_viewer))
	return DIRECTIONS[posmod(roundi(angle / (PI / 4.0)), 8)]


## Resolves a screen direction to the drawn one: {"row": int, "flip": bool}.
static func resolve_drawn(spec: Dictionary, direction: String) -> Dictionary:
	var mirrored: Dictionary = spec.get("mirrored_directions", {})
	var flip := mirrored.has(direction)
	var drawn := String(mirrored.get(direction, direction))
	return {"row": maxi(0, (spec.get("drawn_directions", []) as Array).find(drawn)), "flip": flip}


## Animation table: id -> {"start", "frames", "fps", "loop", "hold_last"}.
static func build_animations(spec: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var start := 0
	for entry: Variant in spec.get("animations", []):
		var anim: Dictionary = entry
		var frames := int(anim.get("frames", 1))
		out[String(anim["id"])] = {
			"start": start,
			"frames": frames,
			"fps": float(anim.get("fps", 8.0)),
			"loop": bool(anim.get("loop", false)),
			"hold_last": bool(anim.get("hold_last", false)),
		}
		start += frames
	return out


static func frames_per_direction(spec: Dictionary) -> int:
	var total := 0
	for entry: Variant in spec.get("animations", []):
		total += int((entry as Dictionary).get("frames", 0))
	return total


static func frame_index(per_direction: int, row: int, anim_start: int, frame: int) -> int:
	return row * per_direction + anim_start + frame


## The upright billboard loses height when seen from above; stretching by this factor keeps the art undistorted.
static func height_compensation(camera_basis: Basis) -> float:
	var down := clampf(camera_basis.z.normalized().y, -1.0, 1.0)
	return 1.0 / maxf(sqrt(1.0 - down * down), 0.35)
