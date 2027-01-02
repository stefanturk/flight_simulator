extends Act
## Steal the plans from the highest tower, then choose: they go to Sunny or to the General.

var job := {}
var tower: Campaign.Site
var sunny: Campaign.Site
var brakk: Campaign.Site
var _again := 0.0
var _done := false


func begin() -> void:
	var towns := campaign.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form in ["", "peak"])
	for s: Campaign.Site in towns: if s.city and tower == null: tower = s
	if tower == null and not towns.is_empty(): tower = towns[0]
	towns.erase(tower)
	if tower: towns = campaign.closest(tower, towns, 2)
	if towns.size() > 0: sunny = towns[0]
	if towns.size() > 1: brakk = towns[1]
	for s in campaign.sites: if s.kind == "base" and s.form == "cloud": brakk = s # the General sits above the clouds


func busy() -> bool: return player.jobs.job == job and not job.is_empty()


func _take() -> void:
	job = {"kind": "heist", "loot": "plans", "to": tower, "from": sunny, "pay": 0, "story": self, "name": "Story:  The highest tower", "say": ""}
	player.jobs.take(job)


func _away() -> bool:
	return player.jobs.job == job and player.jobs.heist != null and player.jobs.heist.stage == Heist.AWAY


func marks() -> Array:
	return [[campaign.place(sunny) + Vector3(0, 70, 0), "Give them to Sunny"], [campaign.place(brakk) + Vector3(0, 70, 0), "Give them to Brakk"]] if _away() else []


func crashed() -> void: pass # the job sees to that


## Called by jobs.gd when you land with them.
func delivered() -> void:
	_done = true
	Story.tale.ally = "sunny" if job.from == sunny else "brakk"
	var mine := 2 if Story.ally() == "sunny" else 1
	Powers.regard[mine] = minf(float(Powers.regard[mine]) + 2.0, 6.0)
	Powers.regard[3 - mine] = float(Powers.regard[3 - mine]) - 1.0


func leave() -> void:
	super()
	if player.jobs.job == job and not job.is_empty() and not _done: player.jobs.drop()


func update(dt: float) -> String:
	if tower == null or sunny == null or brakk == null: return "done"
	if _done: return "done"
	if player.jobs.job != job or job.is_empty():
		_again -= dt
		if _again <= 0.0 and player.jobs.job.is_empty() and story.idle():
			_take()
			_again = 20.0
		return ""
	if _away(): job.from = sunny if campaign.place(sunny).length() < campaign.place(brakk).length() else brakk
	return ""
