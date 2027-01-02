class_name Net
extends Node
## Two players on the same wifi. Press N on both Macs: they find each other by themselves.
## The host's game runs all enemies; the guest's enemies copy them. Each player's own game decides
## whether they were hit. Nothing leaves the local network.

const CALL := 47810 # the port for "is anybody there?"
const PLAY := 47811
const HELLO := "FLTSIM1"

const ON := false # playing with a friend is put away for now: true brings back the N key and its help
static var now: Net # the one real link; tests make their own

var state := "off" # off, looking, linked
var host := false
var duel := false
var player: Player
var campaign: Campaign
var friend: Unit # your friend's plane in your world
var friend_name := "Friend"
var port := PLAY
var auto_find := true
signal go_to(star: int) # the other player jumped
signal note(text: String)

var _id := 0
var _udp := PacketPeerUDP.new()
var _call_in := 0.0
var _send_in := 0.0
var _units_in := 0.0
var _slow_in := 0.0
var _peer_ready := false
var _shots := PackedFloat64Array()
var _gear_sent := ""
var _friend_gear: Dictionary = Gear.FIRST
var _friend_star := -1
var _friend_wait := 0.0
var _sites_ok := false


func linked() -> bool: return state == "linked"
func guest() -> bool: return state == "linked" and not host


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_id = randi() % 1000000000 + 1
	multiplayer.peer_connected.connect(_on_joined)
	multiplayer.peer_disconnected.connect(func(_p: int) -> void: _lost())
	multiplayer.server_disconnected.connect(_lost)
	multiplayer.connection_failed.connect(_retry)


func look() -> void:
	if state != "off": return
	state = "looking"
	_open()
	if auto_find:
		_udp = PacketPeerUDP.new()
		_udp.set_broadcast_enabled(true)
		if _udp.bind(CALL) != OK: note.emit("Another program is using the wifi link")
		_udp.set_dest_address("255.255.255.255", CALL)


func _open() -> void:
	host = true
	var p := ENetMultiplayerPeer.new()
	if p.create_server(port, 1) == OK: multiplayer.multiplayer_peer = p


func join(address: String) -> void:
	state = "looking"
	host = false
	if multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	var p := ENetMultiplayerPeer.new()
	if p.create_client(address, port) == OK: multiplayer.multiplayer_peer = p
	else: _retry()


func _retry() -> void:
	if state == "looking": _open()


func leave() -> void:
	if multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_udp.close()
	var was := state
	state = "off"
	_forget()
	if was == "linked": note.emit("You are flying alone")


func _lost() -> void:
	if state != "linked": return
	leave()
	note.emit("Your friend has left")


func _forget() -> void:
	_peer_ready = false
	_friend_star = -1
	_gear_sent = ""
	_sites_ok = false
	Galaxy.home_star = -1
	if is_instance_valid(friend) and player and friend in player.war.units: player.war.drop(friend)
	friend = null
	if campaign: campaign.alone_again()


func _on_joined(_p: int) -> void:
	state = "linked"
	_udp.close()
	note.emit("Your friend is here")
	if campaign: campaign.no_wing()
	if host: _welcome.rpc(Galaxy.here, duel)


# ------------------------------------------------------------------ worlds

## The game calls this each time a world is ready to fly in.
func attach(p: Player, c: Campaign) -> void:
	player = p
	campaign = c
	p.net = self
	friend = null
	_gear_sent = ""
	_sites_ok = false
	if not linked(): return
	c.no_wing()
	if host: _give_world()
	else:
		p.frame.advance(45.0, 30.0, p.flight.altitude)
		_ready_for_world.rpc()


func detach() -> void:
	player = null
	campaign = null
	friend = null
	_peer_ready = false


@rpc("authority", "reliable") func _welcome(star: int, as_duel: bool) -> void:
	duel = as_duel
	Galaxy.home_star = Galaxy.here # your own save keeps your own place
	if star != Galaxy.here: go_to.emit(star)
	else: _ready_for_world.rpc()


@rpc("any_peer", "reliable") func _ready_for_world() -> void:
	_peer_ready = true
	_give_world()


func _give_world() -> void:
	if not host or not _peer_ready or campaign == null: return
	var list := []
	for s in campaign.sites:
		var gone := []
		for u in s.guards + s.raiders:
			if is_instance_valid(u) and u.alive and u.falling < 0.0: continue
			gone.append(u.tag if is_instance_valid(u) else -1)
		var tags := {}
		for u in player.war.units: if u.alive and u.falling < 0.0: tags[u.tag] = true
		list.append([s.kind, s.title, s.dir, s.height, s.state, s.wave, not s.guards.is_empty() or s.boss != null, tags.keys()])
	_world.rpc(Galaxy.here, list, player.war.locals_hostile)
	_peer_ready = false


@rpc("authority", "reliable") func _world(star: int, list: Array, hostile: bool) -> void:
	if campaign == null or star != Galaxy.here: return
	campaign.copy_sites(list, hostile)
	_sites_ok = true


## Tell the other player where we are going.
func jump(star: int) -> void:
	if linked(): _go.rpc(star)

@rpc("any_peer", "reliable") func _go(star: int) -> void: go_to.emit(star)


func set_duel(on: bool) -> void:
	duel = on
	_set_duel.rpc(on)
	_teams()

@rpc("any_peer", "reliable") func _set_duel(on: bool) -> void:
	duel = on
	_teams()
	note.emit("Duel: you against each other" if on else "Friends: you fly together")

func _teams() -> void:
	if is_instance_valid(friend): friend.team = Unit.Team.RAIDERS if duel else Unit.Team.YOU


# ------------------------------------------------------------------ what the host tells the guest

func site_event(what: String, index: int) -> void:
	if linked() and host: _site_event.rpc(Galaxy.here, what, index)

@rpc("authority", "reliable") func _site_event(star: int, what: String, index: int) -> void:
	if campaign and _sites_ok and star == Galaxy.here: campaign.copy_event(what, index)

func died(u: Unit) -> void:
	if linked() and host and u.tag >= 0: _died.rpc(Galaxy.here, u.tag)

@rpc("authority", "reliable") func _died(star: int, tag: int) -> void:
	if player == null or star != Galaxy.here: return
	var u := player.war.tagged(tag)
	if u and u.alive and u.falling < 0.0: player.war.end_unit(u, Unit.Team.RAIDERS)

## A round fired by the host's enemies: collected, then sent a few times a second.
func shot(from: Vector3, v: Vector3, team: int, hurt: float, fuse: float, size: float) -> void:
	if not (linked() and host) or _friend_star != Galaxy.here: return
	var p := _out(from)
	var w := player.frame.dir_to_planet(v)
	_shots.append_array(PackedFloat64Array([p[0], p[1], p[2], w.x, w.y, w.z, team, hurt, fuse, size]))

@rpc("authority", "unreliable") func _rounds(star: int, a: PackedFloat64Array) -> void:
	if player == null or star != Galaxy.here: return
	for i in range(0, a.size() - 9, 10):
		player.war.rounds.append([player.frame.to_world(a[i], a[i + 1], a[i + 2]), player.frame.dir_to_world(Vector3(a[i + 3], a[i + 4], a[i + 5])), 0.0, int(a[i + 6]), a[i + 7], a[i + 8], a[i + 9]])

## Missiles: goal is a unit's tag, -2 the friend, -3 whoever sends this, -1 nothing.
func missile(m: War.Missile) -> void:
	if not linked() or _friend_star != Galaxy.here or m.wing or m.copy: return
	if m.team != Unit.Team.YOU and not host: return
	var goal := -1
	if m.at_you: goal = -3
	elif m.target: goal = -2 if m.target == friend else (m.target as Unit).tag
	_missile.rpc(Galaxy.here, _out(m.pos), player.frame.dir_to_planet(m.vel), m.team, goal, m.wet)

@rpc("any_peer", "reliable") func _missile(star: int, at: Array, v: Vector3, team: int, goal: int, wet: bool) -> void:
	if player == null or star != Galaxy.here: return
	var w := player.war
	var target: Unit = friend if goal == -3 else (w.tagged(goal) if goal >= 0 else null)
	w.copying = true
	var vel := player.frame.dir_to_world(v)
	var m := w.launch(player.frame.to_world(at[0], at[1], at[2]), vel, Vector3.ZERO, team, target, goal == -2)
	w.copying = false
	m.wet = wet
	if goal == -1:
		m.fooled = true
		m.bait = m.pos + vel.normalized() * 6000.0


# ------------------------------------------------------------------ hits

func hit_unit(u: Unit, much: float) -> void: # the guest hit something the host owns
	_hit_unit.rpc(Galaxy.here, u.tag, much)

@rpc("any_peer", "reliable") func _hit_unit(star: int, tag: int, much: float) -> void:
	if player == null or star != Galaxy.here or not host: return
	var u := player.war.tagged(tag)
	if u == null: return
	if u.kind == "core" and player.war.big and player.war.big.open > 0.5: u.safe = false
	player.war.hurt_unit(u, clampf(much, 0.0, 200.0), Unit.Team.YOU)

func hit_friend(much: float) -> void: # in a duel
	if duel: _hit_you.rpc(Galaxy.here, much)

@rpc("any_peer", "reliable") func _hit_you(star: int, much: float) -> void:
	if player and duel and star == Galaxy.here and is_instance_valid(friend): player.hurt(clampf(much, 0.0, 200.0), friend.pos)


# ------------------------------------------------------------------ steady stream

func _out(p: Vector3) -> Array: # world to planet, 64-bit
	var f := player.frame
	var y := float(p.y) + f.radius
	var o := [0.0, 0.0, 0.0]
	for i in 3: o[i] = f.ex[i] * p.x + f.ey[i] * y + f.ez[i] * p.z
	return o


func _process(dt: float) -> void:
	if state == "looking" and auto_find: _find(dt)
	if state != "linked" or player == null: return
	_friend_wait += dt
	_send_in -= dt
	if _send_in <= 0.0:
		_send_in = 0.04
		_send_me()
	if not host: return
	if not _shots.is_empty():
		_rounds.rpc(Galaxy.here, _shots.slice(0, 120))
		_shots = _shots.slice(120)
	_units_in -= dt
	if _units_in <= 0.0:
		_units_in = 0.08
		var a := PackedFloat64Array()
		for u in player.war.units:
			if u.tag < 0 or not u.alive or u.falling >= 0.0: continue
			var q := u._pr.orthonormalized().get_rotation_quaternion()
			a.append_array(PackedFloat64Array([u.tag, u.at[0], u.at[1], u.at[2], q.x, q.y, q.z, q.w, u._pv.x, u._pv.y, u._pv.z, u.hp, u.turret.rotation.y if u.turret else 0.0, u.barrel.rotation.x if u.barrel else 0.0]))
			if a.size() >= 140:
				_units.rpc(Galaxy.here, a)
				a = PackedFloat64Array()
		if not a.is_empty(): _units.rpc(Galaxy.here, a)
	_slow_in -= dt
	if _slow_in <= 0.0:
		_slow_in = 1.0
		_slow.rpc(Galaxy.here, player.war.locals_hostile, player.war.clock)


@rpc("authority", "reliable") func _slow(star: int, hostile: bool, clock: float) -> void:
	if player == null or star != Galaxy.here: return
	player.war.locals_hostile = hostile
	if player.war.beast: player.war.beast.lag = clock - player.war.clock
	if player.war.warden: player.war.warden.lag = clock - player.war.clock


@rpc("authority", "unreliable") func _units(star: int, a: PackedFloat64Array) -> void:
	if player == null or star != Galaxy.here: return
	for i in range(0, a.size() - 13, 14):
		var u := player.war.tagged(int(a[i]))
		if u == null: continue
		u.copy_at = [a[i + 1], a[i + 2], a[i + 3]]
		u.copy_rot = Basis(Quaternion(a[i + 4], a[i + 5], a[i + 6], a[i + 7]).normalized())
		u._pv = Vector3(a[i + 8], a[i + 9], a[i + 10])
		u.hp = a[i + 11]
		u.copy_gun = Vector2(a[i + 12], a[i + 13])


func _send_me() -> void:
	var f := player.flight
	var p := _out(Vector3(0, f.altitude, 0))
	var q := (player.frame.basis().transposed() * f.basis).orthonormalized().get_rotation_quaternion()
	var v := player.frame.dir_to_planet(f.vel)
	var a := player.frame.dir_to_planet(player.aim)
	var gone := f.mode == Flight.Mode.WRECKED
	_me.rpc(Galaxy.here, PackedFloat64Array([p[0], p[1], p[2], q.x, q.y, q.z, q.w, v.x, v.y, v.z, a.x, a.y, a.z, f.mode, 1.0 if player.guns.firing and not player.guns.jammed else 0.0, f.throttle + (1.0 if f.boosting else 0.0), player.hull if not gone else 0.0]))
	var all: Dictionary = player.guns.gear.duplicate()
	all.pilot = Galaxy.pilot
	var g := JSON.stringify(all)
	if g != _gear_sent:
		_gear_sent = g
		_gear.rpc(all)


@rpc("any_peer", "reliable") func _gear(g: Dictionary) -> void:
	if g.has("speed") and g.has("every") and g.has("color"): _friend_gear = g
	friend_name = String(g.get("pilot", "")).left(Title.LONGEST)
	if friend_name == "": friend_name = "Friend"
	if is_instance_valid(friend): friend.title = friend_name


@rpc("any_peer", "unreliable_ordered") func _me(star: int, a: PackedFloat64Array) -> void:
	_friend_star = star
	_friend_wait = 0.0
	if player == null or a.size() < 17: return
	var w := player.war
	if star != Galaxy.here:
		if is_instance_valid(friend) and friend in w.units: w.drop(friend)
		friend = null
		return
	var at := [a[0], a[1], a[2]]
	if not is_instance_valid(friend) or not friend in w.units:
		friend = w.add("friend", Unit.Team.YOU, at, Vector3.FORWARD, Color(0.25, 0.30, 0.38), Color(0.05, 0.45, 0.9))
		friend.title = friend_name
		friend.remote = true
		_teams()
		friend.copy_at = at.duplicate()
	var u := friend
	u.copy_at = at
	u.copy_rot = Basis(Quaternion(a[3], a[4], a[5], a[6]).normalized())
	u._pv = Vector3(a[7], a[8], a[9])
	u.copy_aim = Vector3(a[10], a[11], a[12])
	u.copy_mode = int(a[13])
	u.copy_fire = a[14] > 0.5
	u.copy_power = a[15]
	u.hp = a[16]
	u.gear = _friend_gear
	var here := u.copy_mode != Flight.Mode.WRECKED
	if u.alive and not here: w.fx.boom("air", u.pos, 1.6)
	u.alive = here
	u.visible = here


# ------------------------------------------------------------------ finding each other

func _find(dt: float) -> void:
	_call_in -= dt
	if _call_in <= 0.0:
		_call_in = 0.7
		_udp.put_packet(("%s %d" % [HELLO, _id]).to_utf8_buffer())
	while _udp.get_available_packet_count() > 0:
		var words := _udp.get_packet().get_string_from_utf8().split(" ")
		var from := _udp.get_packet_ip()
		if words.size() != 2 or words[0] != HELLO or not words[1].is_valid_int(): continue
		var other := int(words[1])
		if other != _id and other < _id and host: # the lower number hosts, the higher one joins
			note.emit("Found a friend, joining")
			join(from)
