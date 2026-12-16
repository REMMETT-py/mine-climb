class_name Units
extends RefCounted
## World scale for the whole game. One place, so nothing else hard-codes it.
## Default view is 24 m x 13.5 m, drawn on a 1920 x 1080 canvas (docs/GDD.md).

const PX_PER_M: float = 80.0
const VIEW_W_M: float = 24.0
const VIEW_H_M: float = 13.5
const VIEW_W_PX: int = 1920
const VIEW_H_PX: int = 1080


static func m(metres: float) -> float:
	return metres * PX_PER_M


static func to_m(pixels: float) -> float:
	return pixels / PX_PER_M
