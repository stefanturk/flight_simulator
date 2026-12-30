extends Act
## An act made of the same steps as a mission, see errand.gd.

var steps: Array = []
var talk := {} # step number -> what is said when it is done
var step: Errand
var _at := 0
var _wait := 0.0


func busy() -> bool: return step != null and step.busy()
func marks() -> Array: return step.marks() if step and step.ready_ else []
func line() -> String: return super() + ("      " + step.line() if step and step.ready_ else "")


func crashed() -> void:
	if step: step.crashed()


func leave() -> void:
	super()
	if step:
		step.leave()
		step.queue_free()
		step = null


func _start(mine: Errand) -> void:
	await mine.begin()
	if is_instance_valid(mine): mine.ready_ = true


func update(dt: float) -> String:
	if step == null:
		_wait -= dt
		if _wait > 0.0: return ""
		if _at >= steps.size(): return "done"
		step = Errand.new()
		step.missions = player.missions
		step.story = story
		step.player = player
		step.war = war
		step.campaign = campaign
		step.frame = frame
		step.what = steps[_at]
		step.id = "%s %d" % [id, _at]
		add_child(step)
		_start(step)
		return ""
	if step.ready_ and step.update(dt) == "done":
		step.leave()
		step.queue_free()
		step = null
		if talk.has(_at): story.say(talk[_at])
		player.sound.chime(5)
		_at += 1
		_wait = 1.5
	return ""
