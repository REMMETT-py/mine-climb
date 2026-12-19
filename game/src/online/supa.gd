class_name Supa
extends RefCounted
## Where the game's server is, and the one key it may carry (D-015, D-075).
## The publishable key is public by design: every table is guarded by row
## level security, so the key only opens what the policies allow.

const URL := "https://mrdnjxzlezuwhkumvqqc.supabase.co"
const KEY := "sb_publishable_KyElEmWFEVB31AN2lml0rw_JhfeLFMP"


static func rest(path: String) -> String:
	return URL + "/rest/v1/" + path


static func auth(path: String) -> String:
	return URL + "/auth/v1/" + path


static func realtime_url() -> String:
	return URL.replace("https://", "wss://") + "/realtime/v1/websocket?apikey=" + KEY + "&vsn=1.0.0"


## Headers for a request; `token` is the player's access token, or "" for none.
static func headers(token := "", extra: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var h := PackedStringArray(["apikey: " + KEY, "Content-Type: application/json"])
	if token != "":
		h.append("Authorization: Bearer " + token)
	h.append_array(extra)
	return h
