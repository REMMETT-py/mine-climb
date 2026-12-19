extends Node
## A pretend server for the online tests: records every request and answers
## from a queue of canned replies (or 0, "no network", when the queue is empty).
## `hold = true` keeps requests waiting until `answer()` is called.

var calls: Array[Dictionary] = []
var replies: Array = []          # [[code, data], ...] used in order
var hold := false
var _waiting: Array = []


func send(method: int, url: String, headers: PackedStringArray, body: String, done: Callable) -> void:
	var parsed: Variant = NetHttp.parse(body)
	calls.append({"method": method, "url": url, "headers": headers, "body": parsed, "raw": body})
	var reply: Array = replies.pop_front() if not replies.is_empty() else [0, null]
	if hold:
		_waiting.append([done, reply])
	else:
		done.call(int(reply[0]), reply[1])


func answer() -> void:
	var now := _waiting.duplicate()
	_waiting.clear()
	for w: Array in now:
		(w[0] as Callable).call(int(w[1][0]), w[1][1])


func last() -> Dictionary:
	return calls[calls.size() - 1] if not calls.is_empty() else {}


func header(call: Dictionary, name: String) -> String:
	for h: String in call["headers"]:
		if h.to_lower().begins_with(name.to_lower() + ":"):
			return h.substr(h.find(":") + 1).strip_edges()
	return ""
