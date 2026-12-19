class_name AccountRules
extends RefCounted
## Usernames and passwords, as the game checks them before asking the server
## (which checks them again, with the same lists: game/data/online/names.json,
## supabase/migrations/*_mc_accounts.sql, D-075).

const NAMES := "res://data/online/names.json"
const PASSWORD_MIN := 8

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NAMES))
		_data = parsed if parsed is Dictionary else {}
	return _data


## Why a name is refused ("length", "chars", "reserved", "rude"), or "" when it
## is fine. "taken" only the server knows.
static func name_problem(name: String) -> String:
	var d := data()
	if name.length() < int(d.get("min", 3)) or name.length() > int(d.get("max", 16)):
		return "length"
	for c in name:
		if not (c >= "a" and c <= "z") and not (c >= "A" and c <= "Z") and not (c >= "0" and c <= "9") and c != "_":
			return "chars"
	var low := name.to_lower()
	if low in d.get("reserved", []):
		return "reserved"
	var folded := fold(name)
	if folded in d.get("exact", []):
		return "rude"
	for w: String in d.get("contains", []):
		if folded.contains(w):
			return "rude"
	return ""


## Lower case, digits read as letters, everything else dropped.
static func fold(name: String) -> String:
	var from := "01345789@$!"
	var to := "oieastbgasi"
	var out := ""
	for c in name.to_lower():
		var i := from.find(c)
		if i >= 0:
			c = to[i]
		if c >= "a" and c <= "z":
			out += c
	return out


static func password_problem(password: String) -> String:
	return "short" if password.length() < PASSWORD_MIN else ""


## The address Supabase Auth keeps for a player: never shown, never mailed.
static func email_for(name: String) -> String:
	return name.to_lower() + "@" + str(data().get("email_domain", "players.mineclimb.invalid"))


static func is_admin_name(name: String) -> bool:
	return name.to_lower() == str(data().get("admin", ""))
