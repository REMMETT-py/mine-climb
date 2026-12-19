class_name NetHttp
extends Node
## The one way the game talks HTTPS to its server. Each call gets its own
## HTTPRequest, freed when it answers. `done` is called with the status code
## (0 when the server could not be reached) and the parsed JSON body (or the
## raw text when it is not JSON, or null when empty).
## Tests replace this node with MockHttp, which answers without a network.

const TIMEOUT := 15.0


func send(method: int, url: String, headers: PackedStringArray, body: String, done: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	req.use_threads = true
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray) -> void:
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			code = 0
		if done.is_valid():
			done.call(code, parse(raw.get_string_from_utf8())))
	if req.request(url, headers, method, body) != OK:
		req.queue_free()
		if done.is_valid():
			done.call.call_deferred(0, null)


static func parse(text: String) -> Variant:
	if text.strip_edges() == "":
		return null
	var json := JSON.new()
	if json.parse(text) == OK:
		return json.data
	return text
