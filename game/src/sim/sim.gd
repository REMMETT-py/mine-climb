class_name Sim
extends RefCounted
## Constants shared by the whole simulation. The simulation is deterministic:
## fixed steps, 64-bit floats, no randomness, no engine physics, and no
## trigonometry inside a step (docs/GDD.md section 2).

const HZ: int = 120
const DT: float = 1.0 / 120.0

## One input record per step: a bit field plus the aim angle.
const IN_LEFT: int = 1
const IN_RIGHT: int = 2
const IN_UP: int = 4
const IN_DOWN: int = 8
const IN_JUMP: int = 16
const IN_SWING: int = 32
const IN_ACTION: int = 64

## The aim angle is stored as an integer, 1024 units per full turn, 0 = right,
## counter-clockwise (y up). Quantised so replays are exact.
const AIM_UNITS: int = 1024


static func steps(seconds: float) -> int:
	return int(round(seconds * HZ))


static func approach(value: float, target: float, amount: float) -> float:
	if value < target:
		return minf(value + amount, target)
	return maxf(value - amount, target)
