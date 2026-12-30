class_name FighterInput extends RefCounted
## Everything a fighter can be told to do for one physics tick.
## Players, bots and (later) remote players all just fill one of these in, so the
## physics never knows or cares who is driving. This is what a client would send.

const ATTACK := 1
const PUNCH := 2
const HEADBUTT := 4
const GRAB_LEFT := 8
const GRAB_RIGHT := 16
const JUMP := 32
const DROP := 64

var move := Vector2.ZERO ## World-space direction on the ground: x = X, y = Z.
var aim_yaw := 0.0
var aim_pitch := 0.0 ## Positive looks up.
var buttons := 0


func down(button: int) -> bool:
	return buttons & button != 0


func press(button: int, on := true) -> void:
	buttons = (buttons | button) if on else (buttons & ~button)


func aim_dir() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.RIGHT, aim_pitch).rotated(Vector3.UP, aim_yaw)


## 7 bytes per tick, small enough to send unreliable at 60 Hz.
func to_bytes() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(7)
	b.encode_s8(0, int(clampf(move.x, -1, 1) * 127))
	b.encode_s8(1, int(clampf(move.y, -1, 1) * 127))
	b.encode_s16(2, int(wrapf(aim_yaw, -PI, PI) / PI * 32767))
	b.encode_s16(4, int(clampf(aim_pitch / PI, -1, 1) * 32767))
	b.encode_u8(6, buttons)
	return b


func from_bytes(b: PackedByteArray) -> void:
	if b.size() != 7:
		return
	move = Vector2(b.decode_s8(0), b.decode_s8(1)).limit_length(127.0) / 127.0
	aim_yaw = b.decode_s16(2) / 32767.0 * PI
	aim_pitch = b.decode_s16(4) / 32767.0 * PI
	buttons = b.decode_u8(6)
