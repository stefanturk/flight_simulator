class_name Gear
extends RefCounted
## Weapons made from a number, so the same number always gives the same weapon. Each family has a quirk.
## Also the abilities that some great markets teach.

const FIRST := {"name": "Twin Cannons", "family": "cannon", "note": "steady and reliable", "every": 0.075, "speed": 950.0, "hurt": 5.0, "count": 1, "spread": 0.0, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 0.0, "size": 1.0, "color": [1.0, 0.49, 0.14]}
const FAMILIES := {
	"cannon": {"note": "steady and reliable", "nouns": ["Cannons", "Hammers", "Drums"], "every": 0.085, "speed": 1000.0, "hurt": 6.0, "count": 1, "spread": 0.002, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 0.0, "size": 1.0},
	"spinner": {"note": "spins up slowly, then pours out fire", "nouns": ["Rotary", "Whirl", "Saw"], "every": 0.034, "speed": 1050.0, "hurt": 3.6, "count": 1, "spread": 0.009, "drop": 1.0, "heat": 0.006, "spin": 1.1, "kick": 0.0, "size": 0.8},
	"scatter": {"note": "devastating close up, useless far away", "nouns": ["Scatterer", "Broom", "Hail"], "every": 0.42, "speed": 820.0, "hurt": 5.5, "count": 9, "spread": 0.026, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 1.6, "size": 0.9},
	"lance": {"note": "hits almost at once, but overheats", "nouns": ["Lance", "Needle", "Ray"], "every": 0.05, "speed": 4200.0, "hurt": 4.2, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.030, "spin": 0.0, "kick": 0.0, "size": 1.3},
	"rail": {"note": "one huge shot that shoves you backward", "nouns": ["Rail", "Spike", "Verdict"], "every": 1.05, "speed": 2700.0, "hurt": 62.0, "count": 1, "spread": 0.0, "drop": 0.15, "heat": 0.0, "spin": 0.0, "kick": 14.0, "size": 3.0},
	"pulse": {"note": "slow glowing bolts with a wide bite", "nouns": ["Pulser", "Heart", "Bloom"], "every": 0.20, "speed": 560.0, "hurt": 17.0, "count": 1, "spread": 0.004, "drop": 0.0, "heat": 0.012, "spin": 0.0, "kick": 0.4, "size": 3.4, "wide": 6.0},
	"swarm": {"note": "little darts that chase whatever is closest", "nouns": ["Swarm", "Hornets", "Pack"], "every": 0.15, "speed": 520.0, "hurt": 8.0, "count": 1, "spread": 0.035, "drop": 0.0, "heat": 0.0, "spin": 0.0, "kick": 0.0, "size": 1.0, "seek": 2.7},
	"flak": {"note": "shells that burst beside planes. Close is good enough", "nouns": ["Burster", "Popper", "Cracker"], "every": 0.5, "speed": 760.0, "hurt": 34.0, "count": 1, "spread": 0.006, "drop": 0.6, "heat": 0.0, "spin": 0.0, "kick": 1.2, "size": 2.0, "burst": 42.0},
	"arc": {"note": "lightning that jumps from one enemy to the next. Get close", "nouns": ["Arc", "Storm", "Fork"], "every": 0.11, "speed": 3000.0, "hurt": 8.0, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.02, "spin": 0.0, "kick": 0.0, "size": 1.0, "arc": 750.0},
}
## What shops and victories give: only kinds that feel different from each other. You start with cannons, and the laser covers the lances.
const DEALT := ["spinner", "scatter", "rail", "pulse", "swarm", "flak", "arc"]
const WORDS := ["Ember", "Hollow", "Glass", "Thunder", "Pale", "Iron", "Mirror", "Salt", "Violet", "Widow", "Comet", "Moth", "Tidal", "Quiet", "Royal", "Feral"]

## How a family looks and sounds: width and length of a round (m), brightness, white core, flash, sound, loudness.
const LOOKS := {
	"cannon": {"wide": 0.34, "long": 11.0, "bright": 12.0, "core": 0.6, "flash": 1.0, "sound": "gun", "loud": 0.35, "pitch": 1.0},
	"spinner": {"wide": 0.20, "long": 7.0, "bright": 14.0, "core": 0.8, "flash": 0.7, "sound": "gun_spinner", "loud": 0.27, "pitch": 1.0},
	"scatter": {"wide": 0.42, "long": 2.6, "bright": 13.0, "core": 0.5, "flash": 2.0, "sound": "gun_scatter", "loud": 0.6, "pitch": 1.0},
	"lance": {"wide": 0.24, "long": 240.0, "bright": 16.0, "core": 0.9, "flash": 0.8, "sound": "gun_lance", "loud": 0.3, "pitch": 1.0},
	"rail": {"wide": 0.8, "long": 170.0, "bright": 26.0, "core": 1.0, "flash": 3.6, "sound": "gun_rail", "loud": 0.85, "pitch": 1.0, "wake": 1.0},
	"pulse": {"wide": 2.3, "long": 3.1, "bright": 7.0, "core": 0.75, "flash": 1.5, "sound": "gun_pulse", "loud": 0.5, "pitch": 1.0, "throb": 1.0},
	"swarm": {"wide": 0.16, "long": 5.5, "bright": 7.0, "core": 1.3, "flash": 0.35, "sound": "gun_swarm", "loud": 0.4, "pitch": 1.0, "wake": 0.7, "twist": 1.6},
	"flak": {"wide": 0.95, "long": 3.0, "bright": 9.0, "core": 0.4, "flash": 2.4, "sound": "gun_flak", "loud": 0.7, "pitch": 1.0, "wake": 0.3},
	"arc": {"wide": 0.3, "long": 6.0, "bright": 16.0, "core": 0.9, "flash": 1.4, "sound": "gun_arc", "loud": 0.4, "pitch": 1.0},
}
## The first word of a name changes how the weapon looks and sounds, never how hard it hits.
const MOODS := {
	"Quiet": {"wide": 0.6, "bright": 0.28, "core": 0.0, "flash": 0.0, "sound": "gun_quiet", "loud": 0.7, "pitch": 1.0},
	"Thunder": {"wide": 1.3, "flash": 2.2, "loud": 1.35, "pitch": 0.68},
	"Ember": {"long": 0.8, "core": 0.3, "flash": 1.5, "pitch": 0.9, "wake": 0.35},
	"Hollow": {"core": 0.0, "wide": 1.3, "pitch": 0.8},
	"Glass": {"wide": 0.7, "long": 1.5, "core": 1.4, "pitch": 1.4},
	"Pale": {"core": 2.0, "bright": 0.8, "pitch": 1.12},
	"Iron": {"wide": 1.25, "long": 0.8, "pitch": 0.82},
	"Mirror": {"core": 2.0, "long": 1.4, "pitch": 1.25},
	"Violet": {"wide": 1.1, "throb": 1.0, "pitch": 1.06},
	"Widow": {"wide": 0.75, "long": 1.9, "flash": 0.5, "pitch": 1.3},
	"Comet": {"long": 1.7, "wake": 0.5, "pitch": 0.95},
	"Moth": {"long": 0.6, "throb": 1.0, "loud": 0.8, "pitch": 1.2},
	"Tidal": {"wide": 1.5, "bright": 0.8, "pitch": 0.75},
	"Royal": {"wide": 1.2, "bright": 1.3, "flash": 1.4, "pitch": 0.92},
	"Feral": {"flash": 1.7, "loud": 1.15, "pitch": 0.88},
}


static func look(g: Dictionary) -> Dictionary:
	var l: Dictionary = LOOKS.get(g.get("family", "cannon"), LOOKS.cannon).duplicate()
	var mood: Dictionary = MOODS.get(String(g.get("name", "")).get_slice(" ", 0), {})
	for k: String in mood:
		if k == "wake" and l.has("wake"): l[k] = maxf(l[k], mood[k])
		elif k in ["sound", "wake", "throb"]: l[k] = mood[k]
		else: l[k] = float(l[k]) * float(mood[k])
	return l


## Great markets teach these for money, each only one of them. Bend is learned on the hidden world.
const ABILITIES := {
	"skim": {"name": "Skim", "say": "Fly very low and the afterburner refills, even while it burns"},
	"sling": {"name": "Sling", "say": "Dive to build up charge, then pull level to be thrown forward"},
	"echo": {"name": "Echo flares", "say": "Flares stun every enemy close by"},
	"long_burn": {"name": "Long burn", "say": "The afterburner lasts twice as long"},
	"phase": {"name": "Phase roll", "say": "Rounds pass through you while you roll"},
	"salvo": {"name": "Salvo", "say": "Missiles launch in pairs"},
	"graze": {"name": "Graze", "say": "Rounds that just miss you reload your missiles and flares"},
	"bend": {"name": "Bend", "say": "Your rounds curve toward whatever you have marked"},
	"spite": {"name": "Spite", "say": "Shots hit harder the more hurt you are"},
}

## A solid beam. Every town sells it until you have one. Speed is what a friend's game sees.
const LASER := {"name": "Laser", "family": "lance", "note": "a solid beam that never misses what you point at. Let it cool", "every": 0.05, "speed": 5000.0, "hurt": 3.7, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.036, "spin": 0.0, "kick": 0.0, "size": 1.3, "color": [0.1, 1.0, 0.45], "beam": 1.0}

## One round, all the way to the horizon. Hold the trigger while it charges; then it has to cool.
const SNIPER := {"name": "Longshot", "family": "rail", "note": "hits what you can barely see. Hold Space to charge it, then let it cool for 6 seconds", "every": 6.0, "speed": 5200.0, "hurt": 320.0, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.0, "spin": 1.4, "charge": 1.4, "kick": 20.0, "size": 4.0, "reach": 8500.0, "help": 0.0045, "color": [0.75, 0.9, 1.0]}

## Not made from numbers: these are only found.
const FOUND := {
	"hulk": {"name": "Shardcaster", "family": "scatter", "note": "throws splinters of something harder than steel", "every": 0.5, "speed": 760.0, "hurt": 6.5, "count": 14, "spread": 0.03, "drop": 1.6, "heat": 0.0, "spin": 0.0, "kick": -2.0, "size": 2.2, "color": [0.3, 0.95, 1.0]},
	"orb": {"name": "Spectrum Ray", "family": "lance", "note": "it goes through every colour, and some that you cannot see", "every": 0.06, "speed": 3000.0, "hurt": 5.2, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.022, "spin": 0.0, "kick": 0.0, "size": 1.8, "color": [1.0, 0.2, 0.8], "party": 1.0},
	"probe": {"name": "Probe Ray", "family": "pulse", "note": "pulls you forward with every shot. Nobody knows how", "every": 0.22, "speed": 900.0, "hurt": 20.0, "count": 1, "spread": 0.0, "drop": 0.0, "heat": 0.01, "spin": 0.0, "kick": -3.0, "size": 3.8, "wide": 8.0, "color": [0.3, 1.0, 0.7]},
}


static func weapon(number: int, rank := 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var fam: String = DEALT[rng.randi() % DEALT.size()]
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
