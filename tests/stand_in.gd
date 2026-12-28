extends Node
## A pretend friend for pictures and checks: joins the real link from inside the same game (option friend=1),
## because two copies of the game must not run at once. It flies just ahead of you and shoots.

var net: Net
var star := 0
var seen := 0 # packets sent
var follows := 0 # jumps it was told about


func _ready() -> void:
	name = "StandIn"
	star = Galaxy.here
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), get_path())
	net = Net.new()
	net.name = "Net"
	net.auto_find = false
	add_child(net)
	net.go_to.connect(func(s: int) -> void:
		star = s
		follows += 1)
	Net.now.auto_find = false
	Net.now.look()
	net.join("127.0.0.1")


func _process(_dt: float) -> void:
	var me := Net.now
	if not net.linked() or me.player == null: return
	var f := me.player.flight
	var ahead := (-f.basis.z).slide(Vector3.UP).normalized()
	var right := ahead.cross(Vector3.UP)
	var p := me._out(Vector3(0, f.altitude, 0) + ahead * 38.0 + right * 13.0 + Vector3.UP * 3.0)
	var q := (me.player.frame.basis().transposed() * f.basis.rotated(ahead, 0.35)).orthonormalized().get_rotation_quaternion()
	var v := me.player.frame.dir_to_planet(f.vel)
	var a := me.player.frame.dir_to_planet(ahead)
	net._me.rpc(star, PackedFloat64Array([p[0], p[1], p[2], q.x, q.y, q.z, q.w, v.x, v.y, v.z, a.x, a.y, a.z, 0, 1.0, 0.6, 100.0]))
	seen += 1
