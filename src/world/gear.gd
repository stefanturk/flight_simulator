class_name Gear
extends RefCounted
## Weapons made from a number, so the same number always gives the same weapon. Each family has a quirk.
## Also the abilities you get for winning whole worlds.

const FIRST := {"name": "Twin Cannons", "family": "cannon", "note": "steady and reliable", "every": 0.075, "speed": 950.0, "hurt": 5.0, "count": 1, "spread": 0.0, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 0.0, "size": 1.0, "color": [1.0, 0.49, 0.14]}
const FAMILIES := {
	"cannon": {"note": "steady and reliable", "nouns": ["Cannons", "Hammers", "Drums"], "every": 0.085, "speed": 1000.0, "hurt": 6.0, "count": 1, "spread": 0.002, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 0.0, "size": 1.0},
	"spinner": {"note": "spins up slowly, then pours out fire", "nouns": ["Rotary", "Whirl", "Saw"], "every": 0.034, "speed": 1050.0, "hurt": 3.6, "count": 1, "spread": 0.009, "drop": 1.0, "heat": 0.006, "spin": 1.1, "kick": 0.0, "size": 0.8},
	"scatter": {"note": "devastating close up, useless far away", "nouns": ["Scatterer", "Broom", "Hail"], "every": 0.42, "speed": 820.0, "hurt": 5.5, "count": 9, "spread": 0.026, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 1.6, "size": 0.9},
	"lance": {"note": "hits almost at once, but overheats", "nouns": ["Lance", "Needle", "Ray"], "every": 0.05, "speed": 4200.0, "hurt": 4.2, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.030, "spin": 0.0, "kick": 0.0, "size": 1.3},
	"rail": {"note": "one huge shot that shoves you backward", "nouns": ["Rail", "Spike", "Verdict"], "every": 1.05, "speed": 2700.0, "hurt": 62.0, "count": 1, "spread": 0.0, "drop": 0.15, "heat": 0.0, "spin": 0.0, "kick": 14.0, "size": 3.0},
	"pulse": {"note": "slow glowing bolts with a wide bite", "nouns": ["Pulser", "Heart", "Bloom"], "every": 0.20, "speed": 560.0, "hurt": 17.0, "count": 1, "spread": 0.004, "drop": 0.0, "heat": 0.012, "spin": 0.0, "kick": 0.4, "size": 3.4, "wide": 6.0},
}
const WORDS := ["Ember", "Hollow", "Glass", "Thunder", "Pale", "Iron", "Mirror", "Salt", "Violet", "Widow", "Comet", "Moth", "Tidal", "Quiet", "Royal", "Feral"]

## Won whole worlds give one of these. The first three come from friends, the others from conquest.
const ABILITIES := {
	"skim": {"name": "Skim", "say": "Fly very low and the afterburner refills, even while it burns"},
	"sling": {"name": "Sling", "say": "Dive to build up charge, then pull level to be thrown forward"},
	"mender": {"name": "Mender", "say": "Your hull slowly heals itself in flight"},
	"echo": {"name": "Echo flares", "say": "Flares stun every enemy close by"},
	"long_burn": {"name": "Long burn", "say": "The afterburner lasts twice as long"},
	"phase": {"name": "Phase roll", "say": "Rounds pass through you while you roll"},
	"salvo": {"name": "Salvo", "say": "Missiles launch in pairs"},
	"graze": {"name": "Graze", "say": "Rounds that just miss you reload your missiles and flares"},
	"bend": {"name": "Bend", "say": "Your rounds curve toward whatever you have marked"},
	"spite": {"name": "Spite", "say": "Shots hit harder the more hurt you are"},
}

## Not made from numbers: these are only found.
const FOUND := {
	"banana": {"name": "Banana Split", "family": "scatter", "note": "two bunches at once, very slippery", "every": 0.5, "speed": 760.0, "hurt": 6.5, "count": 14, "spread": 0.03, "drop": 1.6, "heat": 0.0, "spin": 0.0, "kick": -2.0, "size": 2.2, "color": [1.0, 0.85, 0.1]},
	"disco": {"name": "Disco Ray", "family": "lance", "note": "never the same colour twice", "every": 0.06, "speed": 3000.0, "hurt": 5.2, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.022, "spin": 0.0, "kick": 0.0, "size": 1.8, "color": [1.0, 0.2, 0.8], "party": 1.0},
}


static func weapon(number: int, rank := 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var keys := FAMILIES.keys()
	var fam: String = keys[rng.randi() % keys.size()]
	var g: Dictionary = FAMILIES[fam].duplicate()
	var better := 1.0 + rank * 0.07
	g.family = fam
	g.every = float(g.every) * rng.randf_range(0.82, 1.2)
	g.hurt = float(g.hurt) * rng.randf_range(0.9, 1.25) * better
	g.speed = float(g.speed) * rng.randf_range(0.9, 1.15)
	g.count = maxi(int(roundf(int(g.count) * rng.randf_range(0.8, 1.35))), 1)
	var c := Color.from_hsv(rng.randf(), 0.78, 1.0)
	g.color = [c.r, c.g, c.b]
	g.name = "%s %s" % [WORDS[rng.randi() % WORDS.size()], g.nouns[rng.randi() % g.nouns.size()]]
	g.erase("nouns")
	return g
