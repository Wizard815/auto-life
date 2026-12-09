class_name LifeStories
extends LifeModule
## Story sifting (docs/08 part F; Ryan, Felt, Winnow): the world runs, then this picks the stories out of it, ranked by
## how rare they are. It reads people (their marks and memory) rather than the event log, so stories survive after
## old events roll off. Patterns:
##   nobody_to_lord   named from the crowd, and now a lord (founded a house or took a throne)
##   risen            named from the crowd (or low-born), now in a high post (rank 2 or more)
##   adopted          a commoner adopted into a noble house
##   turncoat         changed sides twice or more
##   betrayer         handed a town to the enemy
##   warlord          led hosts that sacked three towns or more
##   fallen_hero      a renowned person who fell in battle
##   last_of_house    a house that had three or more people and has none left alive
##   fate_turned      a fated event someone turned aside (the players changed history)
## score = weight x size x (1 + log(1 + renown)) / (1 + how many of that kind there already are): the rarer, the higher.
## Each week, a story that newly scores over "tell_above" goes into the chronicle once (event "story", major).
##
## Data "stories" (optional; without it the defaults below run): { weights: { kind: w }, tell_above: 6, every: 7 }
## API: top(n), about(agent_id), heard_at(place, n) (stories whose person is known there). Each story:
##   { id, kind, agent, house, name, score, size, lines: [their last memory lines] }

const WEIGHTS := { "nobody_to_lord": 10.0, "risen": 3.0, "adopted": 3.0, "turncoat": 2.0, "betrayer": 4.0, "warlord": 5.0,
	"fallen_hero": 2.0, "last_of_house": 3.0, "fate_turned": 6.0 }

signal story_found(story: Dictionary)


func _cfg() -> Dictionary:
	return data.get("stories", {})


func setup() -> void:
	s.stories_told = {}


func _weight(kind: String) -> float:
	return float(_cfg().get("weights", {}).get(kind, WEIGHTS.get(kind, 1.0)))


## Every story in the world now, best first.
func top(n := 10) -> Array:
	var found := _sift()
	return found.slice(0, n)


func about(agent_id: String) -> Array:
	return _sift().filter(func(x): return x.agent == agent_id)


## Stories the people of a place could tell: about people known there (renown heard there) or from there.
func heard_at(place: String, n := 5) -> Array:
	return _sift().filter(func(x): return x.agent == "" or w.agents.agent(x.agent).get("home", "") == place \
		or w.renown.renown_at(x.agent, place) >= 3.0).slice(0, n)


func _sift() -> Array:
	var raw := []
	var houses := {}
	for a: Dictionary in s.agents.values():
		if a.state == "faded":
			continue
		var h: String = a.get("house", "")
		if h != "":
			if not houses.has(h):
				houses[h] = { "all": 0, "alive": 0 }
			houses[h].all = int(houses[h].all) + 1
			if a.state != "dead":
				houses[h].alive = int(houses[h].alive) + 1
		var low: bool = a.get("origin", "") in ["crowd", "met"]
		if low and (a.get("founded", "") != "" or a.get("usurped", false)):
			raw.append(_story("nobody_to_lord", a, 3.0))
		elif low and int(a.get("rank", 0)) >= 2:
			raw.append(_story("risen", a, float(a.rank)))
		if a.get("adopted", false):
			raw.append(_story("adopted", a, 1.0))
		if int(a.get("sides", 0)) >= 2:
			raw.append(_story("turncoat", a, float(a.sides)))
		if int(a.get("betrayed", 0)) >= 1:
			raw.append(_story("betrayer", a, float(a.betrayed)))
		if int(a.get("sacked", 0)) >= 3:
			raw.append(_story("warlord", a, float(a.sacked) / 3.0))
		if a.state == "dead" and float(a.fame) >= 20.0 and a.memory.size() > 0 and str(a.memory[-1]).contains("fell"):
			raw.append(_story("fallen_hero", a, float(a.fame) / 20.0))
	for h: String in houses:
		if int(houses[h].all) >= 3 and int(houses[h].alive) == 0:
			raw.append({ "id": "last_of_house:" + h, "kind": "last_of_house", "agent": "", "house": h, "name": h, "size": float(houses[h].all) / 3.0,
				"fame": 0.0, "lines": [] })
	for e: Dictionary in s.events:
		if e.kind == "fate_turned":
			raw.append({ "id": "fate_turned:" + str(e.get("fate", "")), "kind": "fate_turned", "agent": "", "house": "", "name": e.text, "size": 1.0,
				"fame": 0.0, "lines": [e.text], "by": e.get("by", []) })
	var count := {}
	for x: Dictionary in raw:
		count[x.kind] = int(count.get(x.kind, 0)) + 1
	for x: Dictionary in raw:
		x.score = snappedf(_weight(x.kind) * float(x.size) * (1.0 + log(1.0 + float(x.fame))) / (1.0 + float(count[x.kind]) - 1.0), 0.01)
	raw.sort_custom(func(p, q): return float(p.score) > float(q.score))
	return raw


func _story(kind: String, a: Dictionary, size: float) -> Dictionary:
	return { "id": kind + ":" + a.id, "kind": kind, "agent": a.id, "house": a.get("house", ""), "name": a.get("name", a.id), "size": size,
		"fame": float(a.fame), "lines": a.memory.slice(-8) }


func daily() -> void:
	if w.day() % int(_cfg().get("every", 7)) != 5:
		return
	if not s.has("stories_told"):
		s.stories_told = {}
	for x: Dictionary in _sift():
		if float(x.score) < float(_cfg().get("tell_above", 6.0)):
			break
		if s.stories_told.has(x.id):
			continue
		s.stories_told[x.id] = w.day()
		var place: String = w.agents.agent(x.agent).get("at", "") if x.agent != "" else ""
		w.event("story", place, "a tale is told: %s (%s)" % [x.name, x.kind], { "story": x.id, "kind_of_story": x.kind, "agent": x.agent, "major": true })
		story_found.emit(x)
