class_name NetLink
extends RefCounted
## The WebSocket to the server. In the page a worker holds it (web/src/link.js): it goes on when the thread of the game stands
## still, while the graphics card compiles or the tab is hidden. In the editor and in the tests it is a WebSocketPeer.

enum { CONNECTING, OPEN, CLOSED }

const PING := 2.0                ## s; the server closes a link that is silent for 30 s

class Frame:
	var text: bool
	var data: PackedByteArray

	func _init(is_text: bool, bytes: PackedByteArray) -> void:
		text = is_text
		data = bytes

var state := CLOSED
var ping := -1.0                 ## ms, the smoothed round trip; −1 = no answer yet
var why := ""                    ## how the link ended: the code of the WebSocket, with the words of the server
var serial := 0                  ## counts the calls of `open` and `close`

var _page: JavaScriptObject      ## pageLink of link.js
var _peer: WebSocketPeer
var _asked := 0


func _init() -> void:
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface("kalkune").link


func open(url: String) -> void:
	close()
	why = ""
	state = CONNECTING
	if _page:
		_page.open(url)
		return
	_peer = WebSocketPeer.new()
	_peer.inbound_buffer_size = 4 << 20      # `welcome` of a full game has some 100 KB
	_peer.outbound_buffer_size = 1 << 20
	_peer.max_queued_packets = 8192
	_peer.handshake_headers = ["Origin: http://127.0.0.1:5173"]
	var err := _peer.connect_to_url(url)
	if err != OK:
		push_warning("net: %s: %s" % [url, error_string(err)])
		_peer = null
		state = CLOSED


func close() -> void:
	serial += 1
	ping = -1.0
	if state == CLOSED:
		return
	state = CLOSED
	if _page:
		_page.close()
	elif _peer:
		_peer.close()
		_peer = null


func send_text(text: String) -> void:
	if state != OPEN:
		return
	if _page:
		_page.text(text)
	else:
		_peer.send_text(text)


func send(data: PackedByteArray) -> void:
	if state != OPEN:
		return
	if _page:
		_page.data(Marshalls.raw_to_base64(data))      # the engine gives no bytes to JavaScript
	else:
		_peer.send(data)


## What came since the last call, in its order; `state` and `ping` are new after it.
func frames() -> Array[Frame]:
	return _of_page() if _page else _of_peer()


func _of_page() -> Array[Frame]:
	var out: Array[Frame] = []
	if state == CLOSED:
		return out
	while true:
		var batch: Variant = _page.take()
		if batch == null:
			break
		var bytes := JavaScriptBridge.js_buffer_to_packed_byte_array(batch)
		var at := 0
		while at < bytes.size():
			var n := bytes.decode_u32(at)
			out.append(Frame.new(bytes[at + 4] == 1, bytes.slice(at + 5, at + 5 + n)))
			at += 5 + n
	var now: int = _page.state()             # of WebSocket: 0 connecting, 1 open, 2 closing, 3 closed
	state = CONNECTING if now == 0 else OPEN if now == 1 else CLOSED
	ping = _page.ping()
	if state == CLOSED:
		why = str(_page.why())
	return out


func _of_peer() -> Array[Frame]:
	var out: Array[Frame] = []
	if _peer == null:
		return out
	_peer.poll()
	while _peer.get_available_packet_count() > 0:
		var data := _peer.get_packet()
		var text := _peer.was_string_packet()
		if text and data.slice(0, 11).get_string_from_utf8() == "{\"t\":\"pong\"":
			var trip := Time.get_ticks_usec() / 1000.0 - float(JSON.parse_string(data.get_string_from_utf8()).c)
			ping = trip if ping < 0.0 else ping + (trip - ping) * 0.3
		else:
			out.append(Frame.new(text, data))
	match _peer.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			state = OPEN
			if Time.get_ticks_msec() - _asked > PING * 1000.0:
				_asked = Time.get_ticks_msec()
				_peer.send_text(JSON.stringify({"t": "ping", "c": Time.get_ticks_usec() / 1000.0}, "", false, true))
		WebSocketPeer.STATE_CLOSED:
			state = CLOSED
			why = ("%d %s" % [_peer.get_close_code(), _peer.get_close_reason()]).strip_edges()
			_peer = null
	return out
