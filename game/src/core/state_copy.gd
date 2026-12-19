class_name StateCopy
extends RefCounted
## An exact copy of an object's own state (every variable its script
## declares), and the way back: Admin Mode keeps one of the miner's whole
## simulation and of the climb's numbers when it is turned on, and puts them
## back when it is turned off (D-092). Arrays and dictionaries are copied
## deep; references to other objects (the feel, the world) are left alone,
## they are shared and never changed by playing.


static func capture(o: Object) -> Dictionary:
	var out := {}
	for p: Dictionary in o.get_property_list():
		if not (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v: Variant = o.get(p["name"])
		if v is Object:
			continue
		out[p["name"]] = _copy(v)
	return out


static func restore(o: Object, state: Dictionary) -> void:
	for key: String in state:
		o.set(key, _copy(state[key]))


static func _copy(v: Variant) -> Variant:
	if v is Array or v is Dictionary:
		return v.duplicate(true)
	match typeof(v):
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, \
				TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_COLOR_ARRAY:
			return v.duplicate()
	return v
