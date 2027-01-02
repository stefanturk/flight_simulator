extends "res://src/story/act_steps.gd"
## The heart of the Hammer was not built. It was dug up, here.


func begin() -> void:
	steps = [{"do": "scan", "n": 1, "look": "wreck", "name": "Oren's dig"}, {"do": "scan", "n": 2, "look": "stone", "name": "The stones they dug up", "foes": 3, "seed": 7}, {"do": "visit", "form": "sunken", "who": "the rubbings"}, {"do": "down", "foes": 3, "ace": "The foreman"}]
	talk = {
		0: [["sand", "This is where they brought me the heart. I asked where it came from. They said: do not ask."], ["noor", "There is writing under their machines. They drilled straight through it."]],
		1: [["noor", "It is a warning, {name}. The builders took something apart, and hid the pieces far away from each other. The Hammer's heart was one piece."], ["sand", "I plugged it in. I plugged it in, and it answered."], ["noor", "There is an old library here, in the city under the sea. They can read the last line. I cannot."]],
		2: [["noor", "The last line says: if you can read this, then we have failed. Close it again."], ["sand", "And there are Oren's people, on their way up to meet you."]]}
