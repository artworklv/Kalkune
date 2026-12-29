class_name ProbeDoor
extends Node
## The door of the tests into a run without a page (`Probe.door`): a port that only this computer reaches. A tool sends lines of
## JSON, {"do": name, "text": words}, and gets a line for each: {"answer": words}, or {"fault": why}. `name` is "k16"
## (core/probe.gd), "debug" (net/debug.gd) or "town" (territory/tour.gd); `words` and the answer are what the page takes and
## gives there (tools/native.mjs). A release build never makes this node.

## Only programs of this computer can connect: the address of the loopback, never one of a network.
const HOST := "127.0.0.1"
const LONGEST := 1 << 20      ## bytes of a line

var commands: Dictionary[String, Callable] = {}      ## name -> func(words: String) -> String
var port := 0                                        ## where it listens; 0 = it does not

var _server := TCPServer.new()
var _links: Array[StreamPeerTCP] = []
var _texts: Dictionary[StreamPeerTCP, PackedByteArray] = {}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # a tool asks also while the game stands


## Listens at `wanted`, or at a free port for 0. The line `probe: 127.0.0.1:<port>` of the log tells the tool where.
func open(wanted: int) -> bool:
	if _server.listen(wanted, HOST) != OK:
		push_warning("probe: the port %d is not free" % wanted)
		return false
	port = _server.get_local_port()
	print("probe: %s:%d" % [HOST, port])
	return true


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		var link := _server.take_connection()
		_links.append(link)
		_texts[link] = PackedByteArray()
	for link: StreamPeerTCP in _links.duplicate():
		link.poll()
		if link.get_status() != StreamPeerTCP.STATUS_CONNECTED or not _read(link):
			link.disconnect_from_host()
			_links.erase(link)
			_texts.erase(link)


## False = the link ends: the other side is not a tool of ours. A browser cannot be one: its first line is never JSON.
func _read(link: StreamPeerTCP) -> bool:
	var n := link.get_available_bytes()
	if n <= 0:
		return true
	var text := _texts[link]
	text.append_array(link.get_data(n)[1])
	var end := text.find(10)
	while end >= 0:
		var json := JSON.new()      # it tells a line that is not JSON without a fault in the log
		var ask: Variant = json.data if json.parse(text.slice(0, end).get_string_from_utf8()) == OK else null
		text = text.slice(end + 1)
		if not (ask is Dictionary and ask.get("do") is String and ask.get("text") is String):
			return false
		link.put_data((JSON.stringify(answer(ask.do, ask.text)) + "\n").to_utf8_buffer())
		end = text.find(10)
	_texts[link] = text
	return text.size() <= LONGEST


func answer(title: String, words: String) -> Dictionary:
	if not commands.has(title):
		return {"fault": "no command %s (yet)" % title}
	return {"answer": commands[title].call(words)}


func _exit_tree() -> void:
	_server.stop()
