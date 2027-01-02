extends "res://src/story/act_steps.gd"
## The way into the core is locked from the outside, and the lock is under the sea.


func begin() -> void:
	steps = [{"do": "visit", "form": "sunken", "who": "Noor's question"}, {"do": "dive", "name": "The first lock"}, {"do": "dive", "name": "The second lock", "seed": 5}, {"do": "down", "foes": 5}]
	talk = {
		0: [["noor", "The people down here have lived beside the locks for two hundred years, {name}, and never touched them. They will show you where."]],
		1: [["noor", "It moved. Ten thousand years, and it moved as if it had been oiled yesterday."]],
		2: [["noor", "Open. The lane to the core is open. I have wanted to say that all my life, and now I wish I had not."], ["sand", "The raiders followed us. Of course they did."]]}
