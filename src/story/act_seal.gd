extends "res://src/story/act_steps.gd"
## The way into the core is locked from the outside, and the lock is under the sea.


func begin() -> void:
	steps = [{"do": "dive", "name": "The first lock"}, {"do": "dive", "name": "The second lock", "seed": 5}, {"do": "down", "foes": 5}]
	talk = {
		0: [["noor", "It moved. Ten thousand years, and it moved as if it had been oiled yesterday."]],
		1: [["noor", "Open. The lane to the core is open. I have wanted to say that all my life, and now I wish I had not."], ["sand", "The raiders followed us. Of course they did."]]}
