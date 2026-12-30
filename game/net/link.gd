class_name NetLink
extends RefCounted
## The WebSocket to the server. In the page a worker holds it (web/src/link.js): it goes on when the thread of the game stands
## still, while the graphics card compiles or the tab is hidden. Without a page (the app, the editor, the tests) a thread holds it
## (`Wire`), with the same rules.

enum { CONNECTING, OPEN, CLOSED }

const PING := 2.0                ## s; the server closes a link that is silent for 30 s
const DEVELOPER := "http://127.0.0.1:5173"                   ## the `Origin` of the editor and the tests: the page of a developer
const APP := "app://io.github.edgarmeinart.kalkune"          ## … of the app (`K16_ORIGINS` of the server)

class Frame:
	var text: bool
	var data: PackedByteArray
	var at: int                  ## ms: when it came

	func _init(is_text: bool, bytes: PackedByteArray, now := 0) -> void:
		text = is_text
		data = bytes
		at = now

	## A frame that gets old: snapshot, shot, ricochet, cars, zombies (`land` breaks glass: it stays).
	func is_pose() -> bool:
		return not text and data.size() > 0 and data[0] in Wire.POSES


## One link of the app, on a thread of its own: it reads, answers and asks while the thread of the game stands still. The numbers
## are those of web/src/link.js.
##
## It speaks the WebSocket protocol itself (RFC 6455), not through WebSocketPeer. That class of the engine drops what came in the
## same moment as the end of the link, and the server ends a link straight after `stale`, `full` and `noroom`: the game would never
## read why it was refused.
class Wire:
	const STEP := 1000               ## µs between two looks at the socket
	const OLD := 3000                ## ms: an older pose, shot or ricochet that waits is dropped
	const SILENT := 180000           ## ms: a game that takes nothing for so long is gone
	const MOST := 32 << 20           ## bytes that wait
	const POSES: Array[int] = [2, 3, 5, 7, 8]
	const GUID := "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"      ## of the protocol
	const HEAD_MOST := 16384         ## bytes of the answer to the call
	enum { MORE, TEXT, BINARY, CLOSE = 8, ASK, ANSWER }      ## the kinds of a frame; the last two are the ping and the pong of the protocol

	var url := ""
	var origin := ""
	var ping_each := PING
	var tls: TLSOptions              ## for `wss`; null = the certificates of the system
	## All below: only with the lock.
	var lock := Mutex.new()
	var state := CONNECTING
	var ping := -1.0
	var why := ""
	var out: Array[Frame] = []       ## to the server
	var came: Array[Frame] = []      ## from the server, until the game takes them
	var bytes := 0
	var taken := 0                   ## ms: the last time that the game took them
	var ends := false                ## the game closed the link

	var _tcp := StreamPeerTCP.new()
	var _stream: StreamPeer          ## `_tcp`, or the TLS over it
	var _in := PackedByteArray()     ## what came and is no whole frame yet
	var _part := PackedByteArray()   ## a message that comes in pieces
	var _part_text := false
	var _rng := RandomNumberGenerator.new()
	var _trip := -1.0                ## ms: the newest round trip

	func run() -> void:
		var reason := _call()
		if reason != "":
			_end(reason)
			return
		lock.lock()
		state = OPEN
		lock.unlock()
		var asked := 0
		while true:
			lock.lock()
			var stop := ends
			var sends := out
			out = []
			var idle := Time.get_ticks_msec() - taken
			lock.unlock()
			var now := Time.get_ticks_msec()
			if stop or idle > SILENT:
				_put(CLOSE, PackedByteArray([0x03, 0xe8]))      # 1000
				_tcp.disconnect_from_host()
				_end("" if stop else "1000 the game stands still")
				return
			for f in sends:
				_put(TEXT if f.text else BINARY, f.data)
			if now - asked >= ping_each * 1000.0:
				asked = now
				_put(TEXT, JSON.stringify({"t": "ping", "c": Time.get_ticks_usec() / 1000.0}, "", false, true).to_utf8_buffer())
			var alive := _take()
			var got: Array[Frame] = []
			_trip = -1.0
			reason = _frames(got, now)
			if reason == "" and not alive:
				reason = "-1"
			var size := 0
			for f in got:
				size += f.data.size()
			lock.lock()
			if _trip >= 0.0:
				ping = _trip if ping < 0.0 else ping + (_trip - ping) * 0.3
			came.append_array(got)
			bytes += size
			if bytes > MOST:
				came = fresh(came, now)
				bytes = 0
				for f in came:
					bytes += f.data.size()
			var full := bytes > MOST
			lock.unlock()
			if full and reason == "":
				_put(CLOSE, PackedByteArray([0x03, 0xf1]))      # 1009: too much
				reason = "1009 too much waits"
			if reason != "":
				_tcp.disconnect_from_host()
				_end(reason)
				return
			OS.delay_usec(STEP)

	## The game closed the link.
	func _stops() -> bool:
		lock.lock()
		var stop := ends
		lock.unlock()
		return stop

	## Calls the server and asks for a WebSocket. "" = it is open, else why not.
	func _call() -> String:
		var secure := url.begins_with("wss://")
		var rest := url.get_slice("://", 1)
		var host := rest.get_slice("/", 0)
		var path := rest.substr(host.length())
		var port := 443 if secure else 80
		if host.contains(":"):
			port = int(host.get_slice(":", 1))
			host = host.get_slice(":", 0)
		var asked := IP.resolve_hostname_queue_item(host)
		while IP.get_resolve_item_status(asked) == IP.RESOLVER_STATUS_WAITING:
			if _stops():
				IP.erase_resolve_item(asked)
				return "-1"
			OS.delay_usec(STEP)
		var addresses := IP.get_resolve_item_addresses(asked)
		IP.erase_resolve_item(asked)
		for address: String in addresses:      # a name can have an address that nobody answers at (IPv6 of `localhost`)
			_tcp.disconnect_from_host()
			if _tcp.connect_to_host(address, port) != OK:
				continue
			while _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING:
				if _stops():
					return "-1"
				OS.delay_usec(STEP)
				_tcp.poll()
			if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				break
		if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return "-1"
		_tcp.set_no_delay(true)
		_stream = _tcp
		if secure:
			var safe := StreamPeerTLS.new()
			if safe.connect_to_stream(_tcp, host, tls) != OK:
				return "-1"
			while safe.get_status() == StreamPeerTLS.STATUS_HANDSHAKING:
				if _stops():
					return "-1"
				OS.delay_usec(STEP)
				safe.poll()
			if safe.get_status() != StreamPeerTLS.STATUS_CONNECTED:
				return "-1"
			_stream = safe
		var key := Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(16))
		var there := host if port == (443 if secure else 80) else "%s:%d" % [host, port]
		_stream.put_data(("GET %s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\nOrigin: %s\r\n\r\n"
			% [path if path else "/", there, key, origin]).to_ascii_buffer())
		var head := ""
		while true:
			var alive := _take()
			var end := _in.get_string_from_ascii().find("\r\n\r\n") if not _in.is_empty() else -1
			if end >= 0:
				head = _in.slice(0, end).get_string_from_ascii()
				_in = _in.slice(end + 4)
				break
			if not alive or _in.size() > HEAD_MOST or _stops():
				return "-1"
			OS.delay_usec(STEP)
		var lines := head.split("\r\n")
		if lines[0].get_slice(" ", 1) != "101":
			return "HTTP " + lines[0].get_slice(" ", 1)
		var sum := HashingContext.new()
		sum.start(HashingContext.HASH_SHA1)
		sum.update((key + GUID).to_ascii_buffer())
		var proof := Marshalls.raw_to_base64(sum.finish())
		for line in lines:
			if line.get_slice(":", 0).to_lower() == "sec-websocket-accept" and line.get_slice(":", 1).strip_edges() == proof:
				return ""
		return "-1"

	## Reads what the socket has. False = the other side is gone.
	func _take() -> bool:
		_tcp.poll()
		if _stream != _tcp:
			(_stream as StreamPeerTLS).poll()
		var n := _stream.get_available_bytes()
		if n > 0:
			var got := _stream.get_partial_data(n)
			if got[0] != OK:
				return false
			_in.append_array(got[1])
			return true
		return _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED and (_stream == _tcp or (_stream as StreamPeerTLS).get_status() == StreamPeerTLS.STATUS_CONNECTED)

	## The whole frames of `_in`, in their order, into `to`. "" = the link goes on, else the code and the words of its end.
	func _frames(to: Array[Frame], now: int) -> String:
		var at := 0
		var size := _in.size()
		var reason := ""
		while size - at >= 2:
			var n := _in[at + 1] & 0x7f
			var head := 2
			if n == 126:
				if size - at < 4:
					break
				n = _in[at + 2] << 8 | _in[at + 3]
				head = 4
			elif n == 127:
				if size - at < 10:
					break
				n = 0
				for i in 8:
					n = n << 8 | _in[at + 2 + i]
				head = 10
			var masked := _in[at + 1] & 0x80 != 0      # a server does not mask
			if masked:
				head += 4
			if n < 0 or n > MOST:
				reason = "1009 a frame of %d bytes" % n
				break
			if size - at < head + n:
				break
			var data := _in.slice(at + head, at + head + n)
			if masked:
				_mask(data, _in.slice(at + head - 4, at + head))
			var kind := _in[at] & 0x0f
			var last := _in[at] & 0x80 != 0
			at += head + n
			match kind:
				MORE:
					_part.append_array(data)
					if last:
						_whole(to, _part_text, _part, now)
						_part = PackedByteArray()
				TEXT, BINARY:
					if last:
						_whole(to, kind == TEXT, data, now)
					else:
						_part = data
						_part_text = kind == TEXT
				CLOSE:
					_put(CLOSE, data.slice(0, 2))
					reason = ("%d %s" % [data[0] << 8 | data[1], data.slice(2).get_string_from_utf8()]).strip_edges() if n >= 2 else "1005"
					break
				ASK:
					_put(ANSWER, data)
		if at > 0:
			_in = _in.slice(at)
		return reason

	## A whole message: the answer to the ping stays here, the game gets all others.
	func _whole(to: Array[Frame], text: bool, data: PackedByteArray, now: int) -> void:
		if text and data.slice(0, 11).get_string_from_utf8() == "{\"t\":\"pong\"":
			_trip = Time.get_ticks_usec() / 1000.0 - float(JSON.parse_string(data.get_string_from_utf8()).c)
		else:
			to.append(Frame.new(text, data, now))

	## One frame to the server. A client hides its bytes behind 4 random ones (the mask), as the protocol asks.
	func _put(kind: int, data: PackedByteArray) -> void:
		var n := data.size()
		var frame := PackedByteArray([0x80 | kind])
		if n < 126:
			frame.append(0x80 | n)
		elif n < 65536:
			frame.append_array([0x80 | 126, n >> 8, n & 0xff])
		else:
			frame.append(0x80 | 127)
			for i in 8:
				frame.append(n >> (56 - 8 * i) & 0xff)
		var key := PackedByteArray([0, 0, 0, 0])
		key.encode_u32(0, _rng.randi())
		var body := data.duplicate()
		_mask(body, key)
		frame.append_array(key)
		frame.append_array(body)
		_stream.put_data(frame)

	## Bytes xor the 4 bytes of `key`, 8 at a time.
	static func _mask(data: PackedByteArray, key: PackedByteArray) -> void:
		var wide := key.decode_u32(0) | key.decode_u32(0) << 32
		var n := data.size()
		var at := 0
		while at + 8 <= n:
			data.encode_s64(at, data.decode_s64(at) ^ wide)
			at += 8
		while at < n:
			data[at] ^= key[at & 3]
			at += 1

	func _end(reason: String) -> void:
		lock.lock()
		state = CLOSED
		why = reason
		lock.unlock()

	## `frames` without the poses that are too old at `now`.
	static func fresh(frames: Array[Frame], now: int) -> Array[Frame]:
		var out: Array[Frame] = []
		for f in frames:
			if not (f.is_pose() and f.at < now - OLD):
				out.append(f)
		return out

var state := CLOSED
var ping := -1.0                 ## ms, the smoothed round trip; −1 = no answer yet
var why := ""                    ## how the link ended: the code of the WebSocket, with the words of the server
var serial := 0                  ## counts the calls of `open` and `close`
var origin := DEVELOPER          ## what this build says that it is, without a page
var ping_each := PING            ## s; a test changes it
var tls: TLSOptions              ## for `wss`: null = the certificates of the system; a test has its own

var _page: JavaScriptObject      ## pageLink of link.js
var _wire: Wire
var _thread: Thread


func _init() -> void:
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface("kalkune").link


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _thread != null:      # no call of an own function here: the object has no reference any more
		_wire.lock.lock()
		_wire.ends = true
		_wire.lock.unlock()
		_thread.wait_to_finish()


func open(url: String) -> void:
	close()
	why = ""
	state = CONNECTING
	if _page:
		_page.open(url)
		return
	_wire = Wire.new()
	_wire.url = url
	_wire.origin = origin
	_wire.ping_each = ping_each
	_wire.tls = tls
	_wire.taken = Time.get_ticks_msec()
	_thread = Thread.new()
	_thread.start(_wire.run)


func close() -> void:
	serial += 1
	ping = -1.0
	if state == CLOSED:
		return
	state = CLOSED
	if _page:
		_page.close()
	else:
		_cut()


## The thread of the link ends: it looks at `ends` each ms.
func _cut() -> void:
	if _wire == null:
		return
	_wire.lock.lock()
	_wire.ends = true
	_wire.lock.unlock()
	_thread.wait_to_finish()
	_thread = null
	_wire = null


func send_text(text: String) -> void:
	if state != OPEN:
		return
	if _page:
		_page.text(text)
	else:
		_put(Frame.new(true, text.to_utf8_buffer()))


func send(data: PackedByteArray) -> void:
	if state != OPEN:
		return
	if _page:
		_page.data(Marshalls.raw_to_base64(data))      # the engine gives no bytes to JavaScript
	else:
		_put(Frame.new(false, data))


func _put(frame: Frame) -> void:
	_wire.lock.lock()
	_wire.out.append(frame)
	_wire.lock.unlock()


## What came since the last call, in its order; `state` and `ping` are new after it.
func frames() -> Array[Frame]:
	return _of_page() if _page else _of_wire()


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


func _of_wire() -> Array[Frame]:
	var out: Array[Frame] = []
	if _wire == null:
		return out
	var now := Time.get_ticks_msec()
	_wire.lock.lock()
	out = _wire.came
	_wire.came = []
	_wire.bytes = 0
	_wire.taken = now
	state = _wire.state
	ping = _wire.ping
	why = _wire.why
	_wire.lock.unlock()
	if state == CLOSED:
		_cut()
	# of a game that stood still for a minute the last seconds are enough: each second the server sends all poses
	if not out.is_empty() and out[0].at < now - Wire.OLD:
		out = Wire.fresh(out, now)
	return out
