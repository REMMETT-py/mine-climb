class_name AimTable
extends RefCounted
## Direction vectors for the 1024 quantised aim angles, built once from a
## fixed polynomial using only + - * /. The C library's sin and cos may differ
## in the last bit between Windows, macOS and Linux; this table is identical
## everywhere, so aimed actions replay exactly on every machine.

const PI_EXACT: float = 3.141592653589793

static var _cos := PackedFloat64Array()
static var _sin := PackedFloat64Array()


static func _build() -> void:
	_cos.resize(Sim.AIM_UNITS)
	_sin.resize(Sim.AIM_UNITS)
	var eighth := Sim.AIM_UNITS >> 3
	for k in Sim.AIM_UNITS:
		var octant := k / eighth
		var r := k % eighth
		if (octant & 1) == 1:
			r = eighth - r
		var a := float(r) * (PI_EXACT / float(Sim.AIM_UNITS >> 1))   # 0 .. pi/4
		var c := _cos_poly(a)
		var s := _sin_poly(a)
		match octant:
			0: _cos[k] = c; _sin[k] = s
			1: _cos[k] = s; _sin[k] = c
			2: _cos[k] = -s; _sin[k] = c
			3: _cos[k] = -c; _sin[k] = s
			4: _cos[k] = -c; _sin[k] = -s
			5: _cos[k] = -s; _sin[k] = -c
			6: _cos[k] = s; _sin[k] = -c
			7: _cos[k] = c; _sin[k] = -s


## Taylor series, enough terms for full double precision on 0 .. pi/4.
static func _sin_poly(a: float) -> float:
	var a2 := a * a
	var term := a
	var total := a
	for n in range(1, 10):
		term = -term * a2 / float((2 * n) * (2 * n + 1))
		total += term
	return total


static func _cos_poly(a: float) -> float:
	var a2 := a * a
	var term := 1.0
	var total := 1.0
	for n in range(1, 10):
		term = -term * a2 / float((2 * n - 1) * (2 * n))
		total += term
	return total


## sin and cos of a small angle (|a| under about 1.2 rad), by the same
## polynomials: a swaying ring's arc (Glow Forest), identical everywhere.
static func sin_small(a: float) -> float:
	return _sin_poly(a)


static func cos_small(a: float) -> float:
	return _cos_poly(a)


static func cos_of(aim: int) -> float:
	if _cos.is_empty():
		_build()
	return _cos[aim & (Sim.AIM_UNITS - 1)]


static func sin_of(aim: int) -> float:
	if _sin.is_empty():
		_build()
	return _sin[aim & (Sim.AIM_UNITS - 1)]
