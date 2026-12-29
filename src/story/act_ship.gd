extends Act
## The black ship: the raiders' great ship, waiting above this world. See war/capital.gd

var site: Campaign.Site


func begin() -> void:
	for s in campaign.sites: if s.kind == "capital" and s.visiting: site = s


func busy() -> bool: return false # the ship itself counts as trouble


func marks() -> Array:
	return [[campaign.place(site) + Vector3(0, 60, 0), "The black ship"]] if site and site.boss == null else []


func line() -> String:
	if site == null or site.boss == null: return super() + "      Find it"
	var ship := site.boss as Capital
	var n := ship._left()
	return super() + ("      %d shield generators left" % n if n > 0 else ("      GET OUT" if ship.fuse >= 0.0 else "      Fly in through an end, and shoot the core"))


func crashed() -> void: pass


func update(_dt: float) -> String:
	if site == null: return "done" # there was no room for it here
	return "done" if site.state in ["won", "friend"] else ""
