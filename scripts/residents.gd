class_name Residents
extends RefCounted
# What residents say about the mayor's decisions: the words only. When they
# speak and what it does to happiness is in simulation.gd (Residents' reactions);
# the numbers are Settings.REACTIONS. Quotes are picked from the place and the
# month, never with the town's random numbers, so they don't change how it grows.
# {what} is the building's name, {company} the company's.

const QUOTES := {
	"industry": [
		"Lovely. I bought this house for the view, and now the view is a warehouse.",
		"Jobs are good. Lorries at six in the morning are not.",
		"Will there be a fence? Please say there'll be a fence.",
		"My kids will grow up thinking diesel is the smell of home.",
		"At least I can walk to work now. Wheezing, but walking.",
	],
	"coal": [
		"Coal? In this day and age? Next door to me?",
		"My washing comes in greyer than it went out.",
		"I moved here for the sea air.",
		"Cheap power, they say. Nobody mentioned my lungs.",
		"I've started a group chat about it. It's very angry.",
	],
	"gas": [
		"Cleaner than coal, I suppose. That's not saying much.",
		"Does it hum? It looks like it hums.",
		"We were promised a park on that land.",
		"Fine, but if it goes bang I'm writing to the mayor.",
	],
	"nuclear": [
		"I've bought iodine tablets. Just in case.",
		"Very clean, they say. Very close, I say.",
		"My neighbour says it's perfectly safe. He also says the moon landing was faked.",
		"I don't glow yet. I'll let you know.",
	],
	"rubbish": [
		"You can smell it from the school gates.",
		"The seagulls have never been happier. Or bigger.",
		"I wanted the rubbish gone. I didn't want it here.",
		"On a hot day it's like living in a bin.",
	],
	"airport": [
		"I can read the airline names from my garden.",
		"We used to have conversations. Now we wait for the gaps.",
		"Handy for holidays. Not so handy for sleep.",
		"Every three minutes. Every three minutes!",
	],
	"motorway": [
		"The kids can't cross to the park any more.",
		"It's like living by the sea, if the sea were lorries.",
		"Eight lanes of noise, and not one of them stops here.",
		"Quicker to the city. Slower to get to sleep.",
	],
	"stadium": [
		"Lovely on match days, if you like singing at midnight.",
		"Parking is going to be a nightmare.",
		"I'll hear every goal from my kitchen.",
	],
	"data_centre": [
		"It hums. All night. In B flat.",
		"A giant shed full of computers, and it has better air conditioning than my flat.",
		"They said it would bring jobs. I've counted eleven.",
		"The lights never go off. Neither does the noise.",
		"My house price has dropped. Their share price hasn't.",
	],
	"chip_factory": [
		"What's in the water? Nobody will say.",
		"The clean room is clean. The air outside isn't.",
		"Very high-tech. Very smelly.",
		"My cat won't go out the back any more.",
	],
	"launch_site": [
		"Saturday's launch set off every car alarm in the street.",
		"The kids think it's brilliant. The dog thinks it's the end of the world.",
		"It took three tries to get off the ground. My windows only took one.",
		"I didn't move to the seaside to wear ear defenders.",
	],
	"gigafactory": [
		"Jobs at last! Though the lorries never stop.",
		"My son's got an interview there. I'll put up with the traffic.",
		"They say it'll be finished in six months. Which six months?",
		"Hundreds of jobs, and a car park the size of a town.",
	],
	"campus": [
		"Free food for the staff, I hear. Not for us, mind.",
		"My rent went up the week they announced it.",
		"Bikes everywhere. Very colourful bikes.",
		"My daughter wants to work there. So does everyone's daughter.",
	],
	"park": [
		"Somewhere for the kids at last!",
		"I'll be walking the dog there every morning.",
		"Trees! Actual trees!",
		"Benches, grass and no lorries. Perfect.",
	],
	"school": [
		"No more forty-minute school run.",
		"The kids can walk there. They're less pleased than I am.",
		"A good school nearby puts thousands on the house.",
		"About time. The last one was bursting.",
	],
	"hospital": [
		"My mum feels much safer with it round the corner.",
		"No more hour-long drive to A&E.",
		"Sirens at night, but I'll take it.",
		"I hope I never need it. Glad it's there.",
	],
	"police": [
		"Feels safer walking home now.",
		"Fewer bikes nicked, I hope.",
		"Somebody might finally answer next door's car alarm.",
	],
	"fire": [
		"I'll sleep easier. Unless the siren goes.",
		"Good. That chip shop was always one fryer from disaster.",
		"The kids love waving at the engines.",
	],
	"library": [
		"Somewhere quiet at last.",
		"Free books and free wifi. What more do you want?",
		"My gran goes every day. She says it's for the books. It's for the gossip.",
	],
	"transport": [
		"I can leave the car at home now.",
		"Fifteen minutes to work instead of forty.",
		"Finally, a way to get about that isn't my brother-in-law.",
	],
	"lost_good": [
		"They've knocked down our {what}. Why?",
		"Where are we meant to go now?",
		"We campaigned for that {what}. Twice.",
		"Gone, just like that. Thanks for nothing.",
	],
	"gone_bad": [
		"The {what}'s gone! I'm opening a bottle.",
		"I can open my windows again.",
		"Best thing the council's done in years.",
		"Good riddance.",
	],
	"no_jobs": [
		"We needed those jobs. My lad's been out of work a year.",
		"Turned down {company}? With all these people out of work?",
		"Fine, I'll keep commuting two hours each way.",
		"Another chance off to the next town.",
	],
	"no_relief": [
		"Good. We don't need another one of those.",
		"Sensible. The grid can barely cope as it is.",
		"Let {company} go and bother someone else.",
		"Glad someone said no for once.",
	],
	"no_shrug": [
		"Shame. Still, it's not as if we're short of work.",
		"Mixed feelings. Jobs are nice; traffic isn't.",
		"I'm sure {company} will cope.",
		"Can't say I'll miss them.",
	],
	"power_yes": [
		"So my bill goes up so a chatbot can write poems?",
		"More power for the robots. Lovely.",
		"I asked it why my bill went up. It apologised beautifully.",
		"Will it at least answer my complaint about the bill?",
	],
	"power_no": [
		"Good. Let the robots turn their own lights off.",
		"Finally, someone thinking about our bills.",
		"It asked very nicely. The answer is still no.",
	],
	"musk_gave_in": [
		"So I pay full tax and he doesn't?",
		"One grumpy post and the council folds.",
		"Must be nice to get a tax cut by posting about it.",
		"I'll threaten to leave too. Will that work for me?",
	],
	"musk_stood_firm": [
		"Good. Everyone pays their share.",
		"He'll stay. They always say they'll leave.",
		"First time I've agreed with the council in years.",
		"He can post about it all he likes.",
	],
	"takeover": [
		"The empty halls had gone quiet. Now they hum again.",
		"At least something's using them.",
		"The jobs are back. So's the noise.",
	],
}

# Who said it: neighbours of a building, or anyone in town (for letters).
const NAMES := ["Maria", "Dev", "Priya", "Tom", "Aisha", "Jamal", "Grace", "Luis", "Mei", "Rosa",
	"Kenji", "Fatima", "Mike", "Sofia", "Nikhil", "Dolores", "Ben", "Hannah", "Omar", "Lucy",
	"Carlos", "Ngozi", "Pete", "Yuki", "Ana", "Ravi", "Ellie", "Marcus", "Ines", "Walt"]
const NEIGHBOURS := ["lives next door", "two streets away", "retired teacher", "nurse, across the road",
	"runs the corner shop", "has lived here 30 years", "moved in last year", "parent of three",
	"walks the dog past it", "works nights"]
const TOWNSFOLK := ["commuter", "bus driver", "student", "barista", "software engineer", "pensioner",
	"shop owner", "nurse", "plumber", "teacher"]
const TOWN_KEYS := ["no_jobs", "no_relief", "no_shrug", "power_yes", "power_no", "musk_gave_in", "musk_stood_firm"]


static func quotes(key: String, seed: int, what: String = "", company: String = "", count: int = 2) -> Array[String]:
	# A couple of different quotes, each with who said it: "Text" (Maria, lives next door).
	var bank: Array = QUOTES.get(key, [])
	var out: Array[String] = []
	if bank.is_empty():
		return out
	var who: Array = TOWNSFOLK if key in TOWN_KEYS else NEIGHBOURS
	var start := posmod(seed, bank.size())
	for k: int in mini(count, bank.size()):
		var text: String = bank[(start + k) % bank.size()]
		text = text.replace("{what}", what).replace("{company}", company)
		var name: String = NAMES[posmod(seed / 7 + k * 11, NAMES.size())]
		var role: String = who[posmod(seed / 3 + k * 5, who.size())]
		out.append("“%s” (%s, %s)" % [text, name, role])
	return out


static func headline(key: String, what: String, company: String) -> String:
	# The card's title: who's talking about what.
	match key:
		"lost_good", "gone_bad":
			return "The %s is gone" % what
		"no_jobs", "no_relief", "no_shrug":
			return "You turned down %s" % company
		"power_yes":
			return "You gave %s more power" % company
		"power_no":
			return "You said no to more power for %s" % company
		"musk_gave_in":
			return "You lowered the Tech zone tax for %s" % company
		"musk_stood_firm":
			return "You kept the Tech zone tax, whatever %s says" % company
		"takeover":
			return "%s moves into the empty halls" % company
	return "The new %s" % what


static func about(key: String, what: String, company: String) -> String:
	# The same, as a short phrase for the complaint: "like the new coal power plant".
	match key:
		"lost_good":
			return "losing the %s" % what
		"no_jobs", "no_relief", "no_shrug":
			return "turning down %s" % company
		"power_yes":
			return "more power for %s" % company
		"musk_gave_in":
			return "the tax cut for %s" % company
		"takeover":
			return "%s in the empty halls" % company
	return "the new %s" % what
