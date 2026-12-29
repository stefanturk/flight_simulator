class_name Pilot
extends RefCounted
## The test pilot: set manoeuvres for pictures and for the full-lap check.


static func get_pilot(what: String, pl: Player) -> Callable:
	var f := pl.flight
	match what:
		"low": # skim the ground or sea
			return func(p: Player) -> void: _hold(p.flight, maxf(p.flight.ground, p.flight.water) + 9.0)
		"skim":
			return func(p: Player) -> void: _hold(p.flight, p.flight.water + 4.0)
		"level":
			var h := [NAN]
			return func(p: Player) -> void:
				if is_nan(h[0]): h[0] = p.flight.altitude
				_hold(p.flight, h[0])
		"look": # hang in the air beside whatever the story points at: near=, side=, over=, aim=
			var o := {}
			for x in OS.get_cmdline_user_args(): if "=" in x: o[x.get_slice("=", 0)] = x.get_slice("=", 1)
			return func(p: Player) -> void:
				if p.story == null or p.story.act == null or not p.story.act.ready_ or p.story.act.marks().is_empty():
					_hold(p.flight, maxf(p.flight.ground, 0.0) + 700.0)
					return
				if o.has("beam"): # the sixth act, once the light burns
					var fall: Node = p.story.act
					if fall.stage == 0:
						fall.go(1)
						fall.began = p.war.clock - 3.0
				var m: Vector3 = p.campaign.place(p.story.act.city) + Vector3(0, 40, 0) if o.has("beam") else p.story.act.marks()[0][0]
				p.hull = 100.0
				var turn := float(o.get("side", "0")) * PI / 180.0
				var to := m + Vector3(sin(turn), 0, cos(turn)) * float(o.get("near", "600"))
				if to.distance_to(p.war.me()) > 6.0:
					p.frame.advance(to.x, to.z, 0.0)
					p.flight.altitude = maxf(m.y + float(o.get("over", "0")), maxf(p.flight.ground, 0.0) + 30.0)
				var way := (Vector3(-sin(turn), 0, -cos(turn)) * float(o.get("near", "600")) + Vector3(0, float(o.get("aim", "0")) - float(o.get("over", "0")), 0)).normalized()
				p.flight.basis = Basis.looking_at(way, Vector3.UP)
				p.flight.vel = way * 150.0
				p.flight.mode = Flight.Mode.FLY
		"street": # stand beside the first street of the nearest town, to look at people and cars: x=, z=, up=, turn=, tilt=
			var o := {}
			for x in OS.get_cmdline_user_args(): if "=" in x: o[x.get_slice("=", 0)] = x.get_slice("=", 1)
			return func(p: Player) -> void:
				var s := p.campaign.sites[0]
				for q in p.campaign.sites: if p.campaign.place(q).length() < p.campaign.place(s).length(): s = q
				var axes := p.frame.basis() * p.campaign._axes(s)
				var to := p.campaign.place(s) + axes * Vector3(float(o.get("x", "57")), 0, float(o.get("z", "60")))
				p.frame.advance(to.x, to.z, 0.0)
				p.flight.altitude = s.height + float(o.get("up", "3"))
				p.flight.basis = Basis(Vector3.UP, atan2(axes.z.x, axes.z.z) + float(o.get("turn", "0")) * PI / 180.0) * Basis(Vector3.RIGHT, float(o.get("tilt", "0")) * PI / 180.0)
				p.flight.vel = Vector3.ZERO
				p.flight.mode = Flight.Mode.FLY
				p.hull = 100.0
				p.ship.visible = false
		"canyon": # along the canyon, close behind whatever runs there
			return func(p: Player) -> void:
				var g := p.gorge
				if g == null or p.flight.mode == Flight.Mode.WRECKED: return
				var u: float = float(g.where()[2]) / Gorge.STRIDE
				var x := g._spline(minf(u + 1.6, Gorge.POINTS - 1.0))
				var d: Vector3 = x[0]
				var r := p.frame.radius + float(x[1]) + 52.0
				var to := (p.frame.to_world(float(d.x) * r, float(d.y) * r, float(d.z) * r) - p.war.me()).normalized()
				var side := (p.flight.basis * Vector3.FORWARD).cross(to).y
				p.flight.basis = p.flight.basis.slerp(Basis.looking_at(to, Vector3.UP) * Basis(Vector3.BACK, clampf(side * 3.0, -1.0, 1.0)), 0.07).orthonormalized()
				p.flight.vel = to * 118.0
				p.flight.throttle = 0.6
				p.guns.firing = p.story != null and p.story.act != null and p.story.act.stage == 1 and fmod(p.time, 3.0) < 1.6
		"boost":
			var h2 := f.altitude
			return func(p: Player) -> void:
				_hold(p.flight, h2)
				p.flight.throttle = 1.0
				p.flight.faster = p.time > 0.6
		"great_side", "great_front", "great_mouth", "great_core", "great_blow": # pictures of the great ship
			var done := [false]
			return func(p: Player) -> void:
				var b := p.war.big
				if b == null: return
				if not done[0]:
					done[0] = true
					var at: Vector3 = {"great_side": Vector3(520, 200, 700), "great_front": Vector3(-330, 90, -900), "great_mouth": Vector3(0, 6, 760), "great_core": Vector3(24, 0, 330), "great_blow": Vector3(1050, 160, -900)}[what]
					if what in ["great_mouth", "great_core", "great_blow"]:
						for g in b.gens: p.war.hurt_unit(g, 999.0, 0)
						b.open = 0.99
					b.bring(at, 110.0)
					if what == "great_front" or what == "great_side" or what == "great_blow":
						p.flight.basis = Basis.looking_at((b.position + b.basis * Vector3(0, 0, -100.0 if what != "great_blow" else 0.0) - p.war.me()).slide(Vector3.UP).normalized())
						p.flight.vel = -p.flight.basis.z * 110.0
						p._look = p.flight.basis
					if what == "great_blow":
						b.core.safe = false
						p.war.hurt_unit(b.core, 999.0, 0)
				if what == "great_blow" and b.core.alive == false and not b.dead: b.core.died = minf(b.core.died, p.war.clock - 11.4)
				_hold(p.flight, p.flight.altitude)
		"moon_far", "moon_mouth", "moon_in":
			var ready := [false]
			return func(p: Player) -> void:
				if not ready[0] and p.hollow:
					ready[0] = true
					var h := p.hollow
					var from: Vector3 = {"moon_far": Vector3(1500, -300, 5200), "moon_mouth": Vector3(40, 60, 2900), "moon_in": Vector3(0, 30, 1500)}[what]
					for i in 4:
						h.update(0.0, p)
						var t := h.position + h.basis * from
						p.frame.advance(t.x, t.z, 0.0)
						p.flight.altitude = t.y
					h.update(0.0, p)
					var way := h.position - Vector3(0, p.flight.altitude, 0)
					p.flight.basis = Basis.looking_at(way.slide(Vector3.UP).normalized())
					p.flight.vel = -p.flight.basis.z * 130.0
					p._look = p.flight.basis
				_hold(p.flight, p.flight.altitude)
		"beast", "beast_near": # over the serpent's ring, looking at its leap
			var begun := [false]
			return func(p: Player) -> void:
				var b := p.war.beast
				if b and not begun[0]:
					begun[0] = true
					p.war.clock = Leviathan.ROUND * (PI / 6.0 + 0.15 - 0.15) / Leviathan.SPEED # the nose near the top of a leap in a few seconds
					var top := Leviathan.path(p.war.clock * Leviathan.SPEED - 60.0, p.frame.radius)
					var from := top * (0.35 if what == "beast" else 0.72)
					from.y = 190.0 if what == "beast" else 150.0
					if what == "beast_near": # ahead of it and a little inside, looking back at its face
						var nose := p.war.clock * Leviathan.SPEED + 150.0
						top = Leviathan.path(nose - 40.0, p.frame.radius)
						from = Leviathan.path(nose + 330.0, p.frame.radius) * 0.93
						from.y = top.y - 5.0
					for i in 4:
						p.campaign.update(0.0)
						var w := b.position + b.basis * from
						p.frame.advance(w.x, w.z, 0.0)
						p.flight.altitude = w.y
					p.campaign.update(0.0)
					var way := (b.position + b.basis * top - Vector3(0, p.flight.altitude, 0)).slide(Vector3.UP).normalized()
					p.flight.basis = Basis.looking_at(way)
					p.flight.vel = way * (100.0 if what == "beast" else 85.0)
					p._look = p.flight.basis
				_hold(p.flight, p.flight.altitude)
		"gates_far", "gates_in", "warden_far", "warden_near", "warden_eye", "warden_end", "odd_far", "odd_near": # pictures of the newer things
			var up_ := [false]
			return func(p: Player) -> void:
				if not up_[0]:
					var node: Node3D = null
					var from := Vector3.ZERO
					var look := Vector3.ZERO
					if what.begins_with("gates") and p.gates:
						node = p.gates._rings[0]
						from = Vector3(-260, 60, -900) if what == "gates_far" else Vector3(6, 4, -330)
						look = Vector3(0, 0, 900)
					elif what.begins_with("odd") and p.oddity:
						node = p.oddity
						from = Vector3(500, 60, 900) if what == "odd_far" else Vector3(150, 90, 420)
					elif what.begins_with("warden") and p.war.warden:
						node = p.war.warden
						from = {"warden_far": Vector3(700, -250, 2300), "warden_near": Vector3(500, 120, 1150), "warden_eye": Vector3(-250, 60, 900), "warden_end": Vector3(500, 0, 2000)}[what]
						var w := p.war.warden
						if what in ["warden_eye", "warden_end"]:
							for u in w.seals: p.war.hurt_unit(u, 9999.0, 0)
							for u in w.seals: u.died -= 5.0
						if what == "warden_end":
							w.eye.safe = false
							p.war.hurt_unit(w.eye, 9999.0, 0)
						else: w.eye.born -= 5.0
					if node == null: return
					up_[0] = true
					for i in 4:
						if p.gates: p.gates.update(0.0, p)
						if p.oddity: p.oddity.update(0.0, p)
						p.campaign.update(0.0)
						var w := node.position + node.global_basis.orthonormalized() * from
						p.frame.advance(w.x, w.z, 0.0)
						p.flight.altitude = w.y
					if p.gates: p.gates.update(0.0, p)
					if p.oddity: p.oddity.update(0.0, p)
					p.campaign.update(0.0)
					var way := (node.position + node.global_basis.orthonormalized() * look - Vector3(0, p.flight.altitude, 0)).slide(Vector3.UP).normalized()
					p.flight.basis = Basis.looking_at(way)
					p.flight.vel = way * 100.0
					p._look = p.flight.basis
				_hold(p.flight, p.flight.altitude)
		"storm": # lightning ahead, again and again
			var h3 := f.altitude
			return func(p: Player) -> void:
				if p.storm and int(p.time * 60.0) % 40 == 0:
					var ahead := (-p._look.z).slide(Vector3.UP).normalized().rotated(Vector3.UP, sin(p.time * 2.3) * 0.45)
					p.storm.strike(ahead * (1300.0 + 1500.0 * absf(sin(p.time * 5.0))))
				_hold(p.flight, h3 if h3 < 1300.0 else 400.0)
		"halo_far", "halo_near": # pictures of the great ring
			var set_ := [false]
			return func(p: Player) -> void:
				if not set_[0] and p.halo:
					set_[0] = true
					for i in 4:
						p.halo.update(0.0, p)
						var t := p.halo.position + p.halo.basis * (Vector3(900, -1500, 9000) if what == "halo_far" else Vector3(0, -300, 1500))
						p.frame.advance(t.x, t.z, 0.0)
						p.flight.altitude = maxf(t.y, 500.0)
					p.halo.update(0.0, p)
					p.flight.basis = Basis.looking_at((-p.halo.basis.z).slide(Vector3.UP).normalized())
					p.flight.vel = -p.flight.basis.z * 130.0
					p._look = p.flight.basis
				_hold(p.flight, p.flight.altitude)
		"see_birds", "see_rays": # flies toward the nearest flock, for pictures
			return func(p: Player) -> void:
				var best: SkyLife.Group = null
				for g in p.sky_life.groups:
					if g.ray == (what == "see_rays") and g.node.visible and (best == null or g.node.position.length() < best.node.position.length()): best = g
				if best == null: return
				if not best.has_meta(&"met"):
					best.set_meta(&"met", true)
					var b := best.node.position
					var off := Vector3(8, 0, 95) if what == "see_rays" else Vector3(16, 0, 150)
					p.frame.advance(b.x + off.x, b.z + off.z, 0.0)
					p.flight.altitude = best.height + (9.0 if what == "see_rays" else 4.0)
					best.way = p.frame.dir_to_planet(Vector3(0.15, 0, -1).normalized())
					p.flight.basis = Basis.IDENTITY
					p._look = Basis.IDENTITY
					p.flight.vel = Vector3(0, 0, -30 if what == "see_rays" else -90)
				_hold(p.flight, best.height + (9.0 if what == "see_rays" else 4.0))
		"turn":
			return func(p: Player) -> void:
				p.flight.turn = 1.0
				p.flight.pitch = 0.5
		"seacrash":
			return func(p: Player) -> void:
				p.flight.pitch = -0.4 if p.flight.forward().y > -0.2 else 0.0
				if p.flight.altitude < p.flight.water + 3.0: p.flight.wreck("Too fast for the water")
		"odd0", "odd1", "odd0_near", "odd1_near": # beside the thickest stand of this world's strange plants
			var spot := {"n": 0}
			return func(p: Player) -> void:
				spot.n += 1
				if spot.n == 30 or spot.n == 60:
					var k := int(what[3])
					var best: PlanetTerrain.Tile = null
					for t in p.terrain._wood_shown:
						if t.groves.size() > 2 + k and (best == null or t.groves[2 + k].list.size() > best.groves[2 + k].list.size()): best = t
					if best == null or best.groves[2 + k].list.is_empty():
						print("  no strange plants near here")
						return
					var g := best.groves[2 + k].list
					var i := 0
					for j in range(0, g.size(), 16): if g[j + 14] > g[i + 14]: i = j # its tallest
					var fa: Array = PlanetTerrain.FACES[best.face]
					var d: Vector3 = (fa[0] + fa[1] * (best.u + (g[i + 12] * 2.0 - 1.0) * best.half) + fa[2] * (best.v + (g[i + 13] * 2.0 - 1.0) * best.half)).normalized()
					var at := p.frame.to_world(d.x * p.frame.radius, d.y * p.frame.radius, d.z * p.frame.radius)
					var back := 90.0 if what.ends_with("near") else 230.0
					p.frame.advance(at.x + 9.0, at.z + back, 0.0)
					p.flight.basis = Basis.IDENTITY
					p._look = Basis.IDENTITY
					p.flight.vel = Vector3(0, 0, -12)
					print("  %s: %d here, %.0f m tall" % [p.terrain.strange[k].kind, g.size() / 16, p.terrain.strange[k].size_of(g[i + 14])])
				p.flight.vel = p.flight.vel.normalized() * 12.0
				if spot.n > 30 and p.flight.ground > 0.0: p.flight.altitude = p.flight.ground + (24.0 if what.ends_with("near") else 70.0)
		"reef": # explore just above the sea floor
			return func(p: Player) -> void:
				p.flight.throttle = 0.25
				_hold(p.flight, minf(p.flight.ground + 20.0, -9.0))
		"crash": # fly into the ground ahead
			return func(p: Player) -> void: p.flight.pitch = -0.5 if p.flight.forward().y > -0.35 else 0.0
		"trees": # low through the forest until something gives
			return func(p: Player) -> void: _hold(p.flight, p.flight.ground + 9.0)
		"stall":
			return func(p: Player) -> void:
				p.flight.slower = true
				p.flight.pitch = 1.0
		"shoot":
			return func(p: Player) -> void:
				_hold(p.flight, maxf(p.flight.water, p.flight.ground) + 60.0)
				p.look_yaw = 0.35
				p.look_pitch = -0.12
				p.guns.firing = true
		"fight": # hunts whatever is marked, dodges missiles, stays out of the ground
			return func(p: Player) -> void:
				var fl := p.flight
				var u: Unit = p.war.mark
				if u == null:
					var near := 1e9
					for o in p.war.alive():
						if p.war.hostile(0, o.team) and o.pos.distance_to(p.war.me()) < near:
							near = o.pos.distance_to(p.war.me())
							u = o
				var low := maxf(fl.ground, fl.water) + 180.0
				fl.throttle = 0.6
				p.guns.firing = false
				if u == null:
					_hold(fl, maxf(low, 700.0))
					fl.turn = 0.0
					return
				var to := p.war.lead_for(u)
				var way := to.normalized()
				var l := fl.basis.transposed() * way
				var over := fl.altitude - maxf(fl.ground, fl.water)
				var flat := Vector2(u.pos.x, u.pos.z).length()
				fl.turn = clampf(l.x * 4.0 if l.z < 0.0 else signf(l.x), -1.0, 1.0)
				var nose := clampf(way.y, -0.6, 0.6) if l.z < -0.5 else 0.0
				if u.spec.move != "air":
					if l.z > -0.7 or flat < 420.0: # past it: run out level, then come round again
						nose = clampf((maxf(fl.ground, fl.water) + 420.0 - fl.altitude) * 0.004, -0.2, 0.4)
						if flat < 1300.0: fl.turn = 0.0
				if over < 130.0 - fl.vel.y * 2.6: nose = 0.35 # never into the ground
				elif over > 2600.0: nose = minf(nose, -0.15)
				fl.pitch = clampf((nose - fl.forward().y) * 5.0 - fl.omega.x * 0.4, -1.0, 1.0)
				if absf(fl.turn) > 0.9 and absf(fl.bank()) > 0.9 and over > 150.0 and fl.forward().y < 0.12: fl.pitch = 0.8 # pull through the turn
				p.guns.firing = to.length() < 1300.0 and p.aim.angle_to(to) < 0.13
				if p.war.lock >= 1.0 and fmod(p.time, 3.0) < 0.02: p.war.fire_missile()
				var m := p.war.incoming()
				if not m.is_empty() and m[0].pos.distance_to(p.war.me()) < 900.0: p.war.drop_flares()
		"play": # plays by itself: from town to town, fighting, with every kind of gun, bombs, and dives
			var fight := get_pilot("fight", pl)
			var o := {"town": 0, "gun": -1.0, "bomb": 0.0, "since": 0.0}
			return func(p: Player) -> void:
				var fl := p.flight
				if p.time > o.gun: # another gun every twelve seconds
					o.gun = p.time + 12.0
					var kinds := Gear.FAMILIES.keys() + ["laser"]
					var k: String = kinds[int(p.time / 12.0) % kinds.size()]
					var g: Dictionary = (Gear.LASER if k == "laser" else Gear.FAMILIES[k]).duplicate()
					if k != "laser": g.family = k
					if not g.has("color"): g.color = [1.0, 0.5, 0.2]
					if not g.has("name"): g.name = k
					p.guns.use(g)
				var foe := p.war.nearest_foe(4500.0, false, true)
				if foe and p.war.mark == null and p.time - float(o.since) > 25.0: foe = null # cannot find it: on to the next town
				if foe:
					fight.call(p)
					if p.war.bombs.aim and p.time > float(o.bomb):
						o.bomb = p.time + 4.0
						p.war.bombs.drop()
					if p.war.mark: o.since = p.time
					return
				o.since = p.time - 20.0 if p.time - float(o.since) > 25.0 else o.since
				p.guns.firing = false
				if p.campaign == null or p.campaign.sites.is_empty():
					_hold(fl, maxf(fl.ground, fl.water) + 400.0)
					return
				var s: Campaign.Site = p.campaign.sites[int(o.town) % p.campaign.sites.size()]
				var to := p.campaign.place(s) - p.war.me()
				var flat := Vector2(to.x, to.z).length()
				if flat < 1200.0:
					o.town += 1
					p.set_meta("towns", int(p.get_meta("towns", 0)) + 1)
				var l := fl.basis.transposed() * to.normalized()
				fl.turn = clampf(l.x * 3.0 if l.z < 0.0 else signf(l.x), -1.0, 1.0)
				fl.throttle = 0.8
				fl.faster = flat > 4000.0
				_hold(fl, maxf(maxf(fl.ground, fl.water) + 260.0, s.height + (760.0 if s.city else 300.0)))
				if fl.altitude - maxf(fl.ground, fl.water) < 140.0: fl.pitch = 0.9
		"hurt", "dying": # badly hit, for pictures
			return func(p: Player) -> void:
				if p.time < 0.1:
					p.hull = 34.0 if what == "hurt" else 15.0
					p.flight.pull = 1.0
				_hold(p.flight, 900.0)
		"down": # a plane shot down ahead of you, for pictures
			return func(p: Player) -> void:
				_hold(p.flight, 900.0)
				if p.time > 1.0 and not p.has_meta("shot"):
					p.set_meta("shot", true)
					for i in 2:
						var d := p.frame.dir_to_planet(p.war.me() + Vector3(-60.0 + i * 100.0, 30.0 + i * 25.0, -220.0 - i * 90.0) + Vector3(0, p.frame.radius, 0))
						var u := p.war.add("fighter", Unit.Team.RAIDERS, [float(d.x), float(d.y), float(d.z)], p.flight.vel, Campaign.RAIDER, Campaign.RAIDER_GLOW)
						u._pv = p.frame.basis().transposed() * p.flight.vel
						p.set_meta("u%d" % i, u)
				if p.time > 1.25 and not p.has_meta("hit"):
					p.set_meta("hit", true)
					for i in 2:
						var u: Unit = p.get_meta("u%d" % i)
						p.war.fx.boom("air", u.pos, 0.75)
						u.falling = 9.0
						u.smoke = p.war.fx.trail(3.0, 6.0, Color(0.05, 0.045, 0.045, 0.9), 2.0)
		"guns": # fires one kind of gun after another, for pictures
			return func(p: Player) -> void:
				_hold(p.flight, 700.0)
				if not p.has_meta("armed"):
					p.set_meta("armed", true)
					var fam: String = p.get_meta("gun", "cannon")
					var g: Dictionary = Gear.FAMILIES.get(fam, Gear.FAMILIES.cannon).duplicate()
					g.family = fam if Gear.FAMILIES.has(fam) else "cannon"
					g.name = "Quiet Cannons" if fam == "quiet" else "Plain Guns"
					g.color = [[1.0, 0.45, 0.12], [0.2, 1.0, 0.45], [0.3, 0.6, 1.0], [1.0, 0.25, 0.8]][absi(hash(fam)) % 4]
					if fam == "laser": g = Gear.LASER
					p.guns.use(g)
				p.guns.firing = p.time > 1.0
		"topple": # shells rain on the first town, for pictures
			return func(p: Player) -> void:
				_hold(p.flight, p.get_meta("high", 560.0))
				var s: Campaign.Site = p.campaign.sites[0]
				var n := int(p.time * 2.0)
				if s.node and p.time > 2.0 and n != p.get_meta("felled", -1):
					p.set_meta("felled", n)
					var best := -1
					for i in s.solids.size():
						if s.solids[i][5] < 0.0 and (best < 0 or s.solids[i][3] > s.solids[best][3]): best = i
					if best >= 0: p.campaign.fell(s, best)
		"blast": # things blowing up against the sky and over the land, for pictures
			return func(p: Player) -> void:
				_hold(p.flight, 900.0)
				if p.time > 1.5 and not p.has_meta("bang"):
					p.set_meta("bang", true)
					for i in 3: p.war.fx.boom("air", p.war.me() + Vector3([-70, 40, 10][i], [35, 60, -30][i], [-260, -330, -200][i]) + p.flight.vel * 1.0, [1.0, 1.9, 1.0][i])
		"loop": # half a loop, then let go: for pictures upside down
			return func(p: Player) -> void:
				p.flight.pitch = 1.0 if p.time > 0.5 and not p.has_meta("over") else 0.0
				if p.flight.basis.y.y < -0.97: p.set_meta("over", true)
		"roll":
			return func(p: Player) -> void:
				if p.time > 1.6 and p.time < 1.65:
					p.flight.barrel_roll(1.0)
		"dive":
			return func(p: Player) -> void:
				p.flight.throttle = 0.35
				p.flight.pitch = -1.0 if p.flight.forward().y > -0.7 and p.flight.altitude > 0.0 else (0.6 if p.flight.altitude < -14.0 and p.flight.forward().y < 0.05 else 0.0)
		"land": # settle onto the ground and stop
			return func(p: Player) -> void:
				var fl := p.flight
				fl.slower = fl.vel.length() > 78.0 or fl.mode == Flight.Mode.LANDED
				fl.faster = fl.vel.length() < 72.0 and fl.mode != Flight.Mode.LANDED
				if fl.mode != Flight.Mode.LANDED:
					# come down steadily, then almost level off just above the ground
					var up := fl.altitude - fl.ground
					var sink := -clampf(up * 0.16, 2.0, 12.0)
					fl.pitch = clampf(((sink - fl.vel.y) * 0.02 - fl.omega.x * 0.5) * 3.0, -1.0, 1.0)
				else:
					fl.pitch = 0.0
		"hover": # hangs still in the air, to measure one view
			return func(p: Player) -> void:
				p.flight.vel = Vector3(0, 0, -0.01)
				p.flight.omega = Vector3.ZERO
				p.flight.basis = Basis.IDENTITY
		"parked": # standing on the runway of the first town
			var down := [false]
			return func(p: Player) -> void:
				if down[0] or p.campaign == null or p.flight.ground < 2.0: return
				down[0] = true
				p.flight.altitude = p.flight.ground + 1.0
				p.flight.vel = Vector3.ZERO
				p.flight.mode = Flight.Mode.LANDED
		"train": # beside a train, looking along it, for pictures
			return func(p: Player) -> void:
				if p.rail == null or p.rail.trains.is_empty(): return
				var t: Railway.Train = p.rail.trains[mini(int(p.get_meta("train", 0)), p.rail.trains.size() - 1)]
				if p.time > 0.06 and p.time < 0.5:
					for l in p.rail.links: l.world.clear()
					var a := p.rail.along(t.link, t.u)
					var way: Vector3 = a[1] * t.way
					var to: Vector3 = a[0] - way * float(p.get_meta("back", 95.0)) + a[3] * float(p.get_meta("side", 26.0)) + a[2] * float(p.get_meta("rise", 9.0))
					p.frame.advance(to.x, to.z, p.flight.altitude)
					for l in p.rail.links: l.world.clear()
					p.flight.altitude = to.y
					p.flight.basis = Basis.looking_at(way.slide(Vector3.UP).normalized() - a[3] * 0.12, Vector3.UP)
					p._look = p.flight.basis
					p.flight.vel = way * maxf(t.speed, 30.0)
				_hold(p.flight, p.flight.altitude)
		"road", "balloon", "airship", "police": # beside civilian life, for pictures
			return func(p: Player) -> void:
				var sky := p.skyway
				if sky == null or sky.links.is_empty() or p.folk == null: return
				var l := sky.links[0]
				if p.time > 0.06 and p.time < 0.35:
					var to := Vector3.ZERO
					var way := Vector3.FORWARD
					if what == "road":
						var a := sky.along(l, l.cursor * l.step)
						to = a[0] + a[3] * 9.0 + a[2] * 9.0
						way = a[1]
					elif what == "airship":
						var x := p.folk.ships[0]
						x.u = clampf(l.cursor * l.step + x.way * 200.0, 0.0, l.long)
						p.folk._step_air(0.0)
						to = x.pos + x.rot * Vector3(75, -10, 150)
						way = x.rot * Vector3(-0.42, 0.02, -1)
					elif what == "balloon":
						var best := 1e9
						for b in p.folk.balloons:
							if b.pos.y > -1e5 and b.pos.length() < best:
								best = b.pos.length()
								to = b.pos + Vector3(16, 2, 85)
						way = Vector3(0, 0.02, -1)
					else:
						p.law.heat = 3.0
						p.law.wanted = true
						p.law._more = 1e9
						to = Vector3(0, p.flight.altitude, 0)
						if p.time > 0.3 and p.law.police.is_empty():
							for i in 2:
								p.law._send(p, i)
								var u := p.law.police[-1]
								var q := p.frame.dir_to_planet(Vector3(-24 + i * 44, p.flight.altitude + p.frame.radius + 6, -62 - i * 30))
								u.at = [float(q.x), float(q.y), float(q.z)]
								u.vel = p.flight.vel
								u._pv = p.frame.basis().transposed() * p.flight.vel
								u._pr = p.frame.basis().transposed() * p.flight.basis
					p.frame.advance(to.x, to.z, 0.0)
					p.flight.altitude = to.y
					p.flight.basis = Basis.looking_at(way.normalized())
					p.flight.vel = way.normalized() * (95.0 if what != "balloon" else 70.0)
					p._look = p.flight.basis
				_hold(p.flight, p.flight.altitude)
		"lanterns", "whale", "slab", "dough", "bridge", "lift": # beside something, for pictures
			return func(p: Player) -> void:
				var x := p.secrets
				if x == null: return
				var to := Vector3.INF
				var way := Vector3.FORWARD
				var s := p.campaign.sites[0]
				if what == "whale":
					if x.whale_state == "away" and p.time > 0.2: x.call_whale(p)
					if x.whale_state == "here":
						if p.time < 0.4: x._whale_for = 5.0
						to = x._whale_at - x._whale_way * 120.0 - x._whale_way.cross(Vector3.UP) * 75.0 + Vector3(0, 14, 0)
						way = x._whale_way.rotated(Vector3.UP, 0.25)
				elif p.time > 0.1 and p.time < 0.5:
					if what == "lanterns":
						s.state = "friend"
						p.war.locals_hostile = false
						to = s.node.position + s.node.basis.z * 520.0 + Vector3(0, 230, 0)
						way = -s.node.basis.z
					elif what == "slab" and not x.slab_at.is_empty():
						to = x.slab.position + x.slab.basis.z * 170.0 + x.slab.basis.x * 40.0
						way = -x.slab.basis.z
					elif what == "dough" and not x.dough_at.is_empty():
						way = -x.doughnut.basis.z
						to = x.doughnut.position - way * 125.0 + x.doughnut.basis.x * 14.0
					elif what == "bridge" and not s.bridges.is_empty():
						var b: Dictionary = s.bridges[0]
						way = s.node.basis * ((b.b as Vector3) - (b.a as Vector3)).cross(Vector3.UP).normalized()
						to = s.node.transform * (((b.a as Vector3) + (b.b as Vector3)) * 0.5) - way * 90.0 + Vector3(0, 22, 0)
					elif what == "lift" and p.lift:
						to = p.lift.position + Vector3(260, 150, 520)
						way = (p.lift.position + Vector3(0, 190, 0) - to).normalized()
				if to.is_finite():
					p.frame.advance(to.x, to.z, 0.0)
					if what == "whale": x._whale_at -= Vector3(to.x, 0, to.z)
					p.flight.altitude = to.y
					p.flight.basis = Basis.looking_at(way.normalized())
					p.flight.vel = way.normalized() * 40.0
					p._look = p.flight.basis
				_hold(p.flight, p.flight.altitude)
		"field": # takes a hit on the force field, for pictures
			return func(p: Player) -> void:
				_hold(p.flight, 300.0)
				p.field = p.field_most
				if int(p.time * 60.0) % 12 == 5: p.hurt(3.0, p.war.me() + Vector3(30, 12, 25))
		"space": # nose slightly down, looking back at the planet
			return func(p: Player) -> void: p.flight.pitch = clampf((-0.5 - p.flight.forward().y) * 4.0, -1.0, 1.0)
		"lap": # climb, cruise once around the planet, and come back down where it started
			return func(p: Player) -> void:
				var fl := p.flight
				var whole := TAU * p.frame.radius
				var done := p.lap > whole * 0.985
				fl.faster = not done
				fl.slower = done and fl.vel.length() > 200.0
				_hold(fl, 1500.0 if done else 17000.0)
	return func(_p: Player) -> void: pass


static func _hold(f: Flight, h: float) -> void:
	var climb := clampf((h - f.altitude) * 0.02 - f.vel.y * 0.012, -0.5, 0.6)
	f.pitch = clampf((climb - f.forward().y) * 5.0, -1.0, 1.0)

