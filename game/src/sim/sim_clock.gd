class_name SimClock
extends RefCounted
## Turns uneven rendered frames into a whole number of fixed simulation steps.
## The simulation never sees the frame time, only "step now".

const MAX_STEPS_PER_FRAME: int = 12   # below 10 frames per second the game slows down instead of spiralling

var _accumulator: float = 0.0


## Returns how many steps to run for a frame that took `delta` seconds.
func advance(delta: float) -> int:
	_accumulator += delta
	var steps := 0
	while _accumulator >= Sim.DT:
		_accumulator -= Sim.DT
		steps += 1
		if steps >= MAX_STEPS_PER_FRAME:
			_accumulator = 0.0
			break
	return steps


## How far the picture is between the last two steps (0 to 1), for smooth drawing.
func alpha() -> float:
	return _accumulator / Sim.DT
