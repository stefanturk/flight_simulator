class_name Lines
extends RefCounted
## Everything that anybody says in the story, in one place.


static func _by_ally(sunny: Array, brakk: Array) -> Array:
	return sunny if Story.ally() == "sunny" else brakk


static func open(id: String) -> Array:
	match id:
		"favour": return [
			["tam", "Morning, {name}. Tam here, up in the tower. I keep the lights on and the kettle warm."],
			["tam", "Do an old friend a small favour? Something in the hills is sending a signal, and nobody here put it there. Go and have a look."]]
		"train": return [
			["sunny", "You must be {name}, Tam's pilot. I'm Sunny. I move things for the Free Sails, and I ask questions for free."],
			["sunny", "Your number belongs to a train. It runs along the floor of the long canyon, armoured from end to end, and nobody will say what it carries."],
			["sunny", "Shall we ask it?"]]
		"ship": return [
			["oren", "{name}. Commander Oren, of the Concord. I saw what you did to that train. Fine work."],
			["oren", "The Iron Pact is building a weapon. Those were pieces of it. The next load is under the guard of a black ship, here, above this world."],
			["oren", "Four shield generators, then the core. Sink it, and the Concord will remember the name {name}."]]
		"walker": return [
			["brakk", "You. The one who stops my trains. This is General Brakk, and I do not beg."],
			["brakk", "There is a machine walking toward a town here. It wears the colours of my Pact. It is not mine. My guns do nothing to it."],
			["brakk", "There are children in that town. Fly."]]
		"vault": return [
			["sunny", "Brakk and I are on one channel. That's how bad it is."],
			["brakk", "The orders inside that machine were signed by the Concord. By Commander Oren."],
			["sunny", "The plans for whatever they are building sit on the highest tower of this world. Steal them. After that... one of us should have them."],
			["brakk", "You choose which one. Choose well."]]
		"fall": return [
			["sand", "Are you {name}? Please, I have little time. My name is Sand. I drew those plans. I built the thing."],
			["sand", "They told me it was for breaking asteroids. It is called the Hammer. Oren knows that I talk to you. Come to the city and take me away from here. Please hurry."]]
		"duel": return [
			["sand", "The Hammer has one weak place, and only while it breathes. I can show you. But Oren hunts us, and will not stop."],
			["oren", "You have been a disappointment, {name}. I paid you well. Come up into the storm, and let us finish this like professionals."]]
		"hammer": return [
			["tam", "{name}, it's Tam. Come home. Come home now."],
			["tam", "There's a thing hanging over the bay, as long as a town, and it is pointing at us."],
			["sand", "It must breathe out between shots. Break the three coolers on its back, and the barrel stays open. Then fly up inside it."]] + _by_ally(
			[["sunny", "Every smuggler who owes me a favour is on the way. That is a lot of smugglers."]],
			[["brakk", "The Pact is coming. All of it. For once, on the right side."]])
		"echo": return [
			["sand", "I have been lying awake. I designed the barrel, the coolers, the ribs. I never designed the heart. They brought it to me in a box."],
			["noor", "And I know the writing on that box. Noor, by the way. I read stones. They dug it up on Xenokaos."],
			["sand", "Will you take one more flight for me? I need to know what I switched on."]]
		"seal": return [
			["noor", "The pieces were locked away from each other so that nobody could put them together. The last lock is under this ocean."],
			["oren", "This is Oren. Yes, I walked away from the storm. Listen, all of you. The raiders have a ship in the core. They were never raiders. They are its servants, and they are nearly done."],
			["sand", "If they get in first, it wakes on their terms. If we get in first..."],
			["noor", "Then at least there is somebody there to say no."]]
		"sleeper": return [
			["noor", "This is it. The oldest place there is. Every lane in the galaxy was built to lead away from here."],
			["brakk", "The Pact is with you."], ["sunny", "The Sails, too. Do not look so surprised, General."],
			["tam", "And one old man with a radio. Go on, {name}. Finish it."]]
	return []


static func close(id: String) -> Array:
	match id:
		"favour": return [
			["tam", "No markings. No name. Just a number stamped inside: K 26. That's no serial number, that's a railway line."],
			["tam", "It belongs to Kashuth, one jump from here. I know somebody there called Sunny. Say that I sent you."]]
		"train": return [
			["sunny", "Look at that. Ribs. Steel ribs as wide as a house. What do you need a ring that big for?"],
			["brakk", "That was a train of the Iron Pact, {name}. I am General Brakk. I will remember you."],
			["sunny", "Oh, lovely. New friends. Somebody from the Concord wants to talk to you at Loshuis. Very polite. I don't trust polite."]]
		"ship": return [
			["oren", "Magnificent. I will be in touch."],
			["tam", "I listened in, {name}. Funny thing. I know engines by ear, and that black ship had Concord engines."],
			["tam", "Why would they pay you to sink their own ship? Unless somebody aboard had seen too much. There's a call for help from Udkalios. Go carefully."]]
		"walker": return [
			["brakk", "You saved people who are not even yours. I was wrong about you. I do not say that twice."],
			["brakk", "My engineers are inside the wreck now. There are orders in its memory, with a signature. Meet me at Quikan. Bring your smuggler."]]
		"vault": return _by_ally([
			["sunny", "You chose me. Nobody ever chooses me. I'll make copies for everyone by the evening."],
			["brakk", "So. You trust a thief over a soldier. Then the Pact will look after itself."]], [
			["brakk", "A soldier's choice. You will not regret it."],
			["sunny", "The General? Really? After all we... fine. Fine! I know where I'm not wanted."]]) + [
			["sunny" if Story.ally() == "sunny" else "brakk", "The plans are signed by a Doctor Sand, who lives at Udrath. And is asking for you."]]
		"fall": return [
			["sand", "All those towers. I drew the thing that did this. I will help you break it, whatever it takes."],
			["sand", "Oren will come after us. There is a world of storms next to this one, Brathelin. We can hide there."]]
		"duel": return [
			["oren", "You think that this was about me? It has already left, {name}. Look at your star map. Look at where it is going."],
			["sand", "Oh no. It is going to your home."]]
		"hammer": return [
			["tam", "It's down. It's down! Can you hear them? The whole town is out on the runway."],
			["sand", "I am going to build bridges from now on. Only bridges."]] + _by_ally(
			[["sunny", "Best worst idea we ever had. Look in your hold, I left you something."]],
			[["brakk", "The Pact does not give medals to hired guns. So I am giving you a gun."]]) + [
			["tam", "The kettle's on, {name}. Go wherever you like. But come home sometimes."],
			["sand", "{name}? When the heart broke, something answered it. From very far away. From the core."]]
		"echo": return [
			["noor", "The builders did not vanish. They fought something, and they won, and then they ran and closed the doors behind them."],
			["sand", "And the Concord opened one, to have a bigger gun."],
			["noor", "The next piece is on Quithesk. All ocean. Beside the core. I will meet you there."]]
		"seal": return [
			["noor", "A new light on the star map, right in the middle. It has not been there since before we had stars to count."],
			["oren", "I sent people to die for a machine that I did not understand. I cannot ask you to forgive that."],
			["oren", "I can only tell you that their great ship is hollow. Five generators hold its gates shut, and the well inside is its heart."],
			["tam", "Get everything you can buy, {name}. Then go."]]
		"sleeper": return [
			["noor", "It is quiet. Not asleep. Quiet."],
			["sand", "All that light, and it only ever wanted to be put back together. We should have asked it why."],
			["brakk", "We should have shot it sooner. But well flown."],
			["sunny", "They are singing about {name} in ports I am not even allowed into."],
			["tam", "The kettle has been on for nine hours, {name}. Come home."]]
	return []
