class_name LifeMeetings
extends LifeModule
## Meetings: people get a name (and a memory) when a player or another special person deals with them (owner,
## 2026-12-08: "the person they interacted with gets a name and a mark about them"; "an officer helps a player, that
## officer can get promoted because of that").
##
## A meeting has a kind with a weight. Meeting someone from the crowd (a face the game keeps a key for: "the gate
## guard at the north gate") adds its weight to that face; a face whose weight reaches "name_at" becomes a named person, who
## remembers who met them. One big meeting (saved their life) names them at once; small ones (a chat, a trade) add up.
## Faces nobody meets again are forgotten after "forget_days". A face that got a name keeps it only while someone
## keeps them in mind: each meeting (or a named comrade fighting beside them, bond()) adds to their "ties", which fade
## each week ("ties_fade"). With ties under "keep_at", and no renown, post, family or notable item of their own,
## they go back into the crowd (the soldier you met once on a quest; the officer you keep meeting stays).
## Meeting a named person: both remember it, opinions move, and the kind's renown is a deed (more when the one they
## met is famous there), so an officer who fights beside a hero climbs toward the next empty seat (LifeRenown).
##
## Data "meetings": { name_at: 1.0, forget_days: 90, faces_per_place: 40, famous_bonus: 0.02, ties_fade: 0.15 (share a week),
##   keep_at: 0.3, kin: { spouse: 0.4, child: 0.3 } (a named face brings named kin; off without it),
##   kinds: { kind: { weight, fame, opinion, remember: true } } }
## API: meet(by, place, kind, face := "", agent_id := "", cls := "") -> agent id or "" (still a face).
## Events: "named" when a face becomes a person (minor, unless the kind is "major").

signal named(agent_id: String, by: String, kind: String)

const DEFAULT_KINDS := {
	"talk": { "weight": 0.15, "fame": 0.0, "opinion": 2.0 },
	"trade": { "weight": 0.25, "fame": 0.0, "opinion": 3.0 },
	"quest": { "weight": 0.6, "fame": 0.5, "opinion": 8.0 },
	"helped": { "weight": 1.0, "fame": 1.5, "opinion": 15.0, "feat": "helped_a_hero" },
	"fought_beside": { "weight": 1.2, "fame": 3.0, "opinion": 20.0, "feat": "fought_beside_a_hero" },
	"saved": { "weight": 2.0, "fame": 2.0, "opinion": 40.0, "major": true, "feat": "saved_by_a_hero" },
	"wronged": { "weight": 1.0, "fame": 0.0, "opinion": -30.0 } }


func _cfg() -> Dictionary:
	return data.get("meetings", {})


func _kind(k: String) -> Dictionary:
	return _cfg().get("kinds", DEFAULT_KINDS).get(k, DEFAULT_KINDS.get(k, {}))


func setup() -> void:
	s.faces = {}
	s.faced = {}


## Someone ("by": a player's character or any agent id) meets someone at a place. Give agent_id for a named person,
## or a face key for someone from the crowd (and their class, if the game knows it). Returns the named person's id,
## or "" while they are still a face.
func meet(by: String, place: String, kind: String, face := "", agent_id := "", cls := "") -> String:
	var kd := _kind(kind)
	if kd.is_empty():
		return ""
	if not s.has("faces"):
		setup()
	if agent_id == "" and face != "" and s.faced.has(face) and w.agents.alive(s.faced[face]):
		agent_id = s.faced[face]
	if agent_id == "":
		return _face(by, place, kind, kd, face, cls)
	var a := w.agents.agent(agent_id)
	if a.is_empty() or not w.agents.alive(agent_id):
		return ""
	_touch(a, by, kind, kd, place)
	return agent_id


func _face(by: String, place: String, kind: String, kd: Dictionary, face: String, cls: String) -> String:
	if face == "":
		face = "%s#%d" % [place, w.rng.randi() % 1000]
	if not s.faces.has(place):
		s.faces[place] = {}
	var row: Dictionary = s.faces[place]
	var f: Dictionary = row.get(face, { "weight": 0.0, "by": {} })
	f.weight = float(f.weight) + float(kd.get("weight", 0.2))
	f.by[by] = true
	f.last = w.day()
	row[face] = f
	_trim(row)
	if float(f.weight) < float(_cfg().get("name_at", 1.0)):
		return ""
	# Named now: someone from the crowd becomes a person, with this meeting as their first memory.
	row.erase(face)
	var c := cls
	if c == "" and s.get("people", {}).has(place):
		c = w.people._pick_class(place)
	var a: Dictionary = w.people.promote(place, c) if s.get("notables", {}).has(place) else {}
	if a.is_empty():
		var nm := w.new_name("", { "place": place })
		a = w.agents.add_agent({ "id": "met_%d" % w.new_id(), "name": nm if nm != "" else "PLACEHOLDER face", "role": "commoner",
			"faction": w.factions.owner_of(place), "home": place })
	a.origin = "met"
	a.ties = float(f.weight)
	s.faced[face] = a.id
	_kin(a, place)
	if not s.has("met_ids"):
		s.met_ids = []
	s.met_ids.append(a.id)
	for who: String in f.by:
		_touch(a, who, kind, kd, place)
	var by_name: String = w.agents.agent(by).get("name", by)
	w.event("named", place, "%s, met by %s at %s, now has a name" % [a.get("name", a.id), by_name, place],
		{ "agent": a.id, "by": by, "kind_of_meeting": kind, "major": kd.get("major", false) })
	named.emit(a.id, by, kind)
	return a.id


## Kin come along (research report #8, data "meetings.kin": { spouse: 0.4, child: 0.3 }): someone from the crowd who
## gets a name may bring a named spouse and a child, so a family is there to meet, inherit and mourn.
func _kin(a: Dictionary, place: String) -> void:
	var kc: Dictionary = _cfg().get("kin", {})
	if kc.is_empty() or not s.get("notables", {}).has(place) or str(a.get("spouse", "x")) != "":
		return
	var cls := str(a.get("class", ""))
	if w.rng.randf() < float(kc.get("spouse", 0.4)):
		var b: Dictionary = w.people.promote(place, cls, "" if str(a.faction) == "free" else str(a.faction), "", int(a.born) + w.rng.randi_range(-5, 5))
		if not b.is_empty() and b.id != a.id and str(b.get("spouse", "")) == "":
			b.gender = "female" if a.get("gender", "male") == "male" else "male"
			a.spouse = b.id
			b.spouse = a.id
			b.house = a.get("house", b.house)
			b.origin = "kin"
			w.agents.add_opinion(a.id, b.id, 30, "married", 3650)
			w.agents.add_opinion(b.id, a.id, 30, "married", 3650)
	if w.rng.randf() < float(kc.get("child", 0.3)) and w.history.year() - int(a.born) > 20:
		var c: Dictionary = w.people.promote(place, cls, "", str(a.get("house", "")), w.history.year() - w.rng.randi_range(1, 15))
		if not c.is_empty() and c.id != a.id:
			c.role = "child"
			c.origin = "kin"
			c.parents = [a.id] + ([a.spouse] if str(a.get("spouse", "")) != "" else [])
			a.children.append(c.id)
			if str(a.get("spouse", "")) != "":
				w.agents.agent(a.spouse).children.append(c.id)


func _touch(a: Dictionary, by: String, kind: String, kd: Dictionary, place: String) -> void:
	var by_a := w.agents.agent(by)
	if a.get("origin", "") == "met":
		a.ties = float(a.get("ties", 0.0)) + float(kd.get("weight", 0.2))
	var by_name: String = by_a.get("name", by)
	w.agents.remember(a, "%s: %s at %s" % [kind, by_name, place])
	var op := float(kd.get("opinion", 0.0))
	if not by_a.is_empty() and w.personality.on() and w.agents.opinion_reasons(a.id, by).is_empty():
		# First meeting: a first impression by personality (shared traits warm, opposites cool), once, as its own reason.
		var ch := w.personality.chemistry(a, by_a)
		if ch != 0.0:
			w.agents.add_opinion(a.id, by, ch, "personality", 3650)
			w.agents.add_opinion(by, a.id, ch, "personality", 3650)
	if op != 0.0:
		w.agents.add_opinion(a.id, by, op, "%s at %s" % [kind, place], 1800)
		if not by_a.is_empty():
			w.agents.add_opinion(by, a.id, op * 0.5, "%s at %s" % [kind, place], 1800)
	var fame := float(kd.get("fame", 0.0))
	if fame > 0.0:
		# Being seen beside someone famous here is worth more.
		var bonus := 1.0 + w.renown.renown_at(by, place) * float(_cfg().get("famous_bonus", 0.02))
		a.fame = float(a.fame) + fame * bonus
		a.deeds = int(a.get("deeds", 0)) + 1
		w.renown.heard_at(a, place)
		w.ambition.house_gain(a, fame * bonus)
	if kd.has("feat"):
		w.renown.feat(a, kd.feat, place, by_name)


## Two named people side by side (comrades, an officer and his soldier): it keeps a met person in mind.
func bond(a: Dictionary, b: Dictionary, weight := 0.3) -> void:
	for x: Dictionary in [a, b]:
		if not x.is_empty() and x.get("origin", "") == "met":
			x.ties = float(x.get("ties", 0.0)) + weight


func daily() -> void:
	if w.day() % 7 != 2 or not s.has("met_ids") or s.met_ids.is_empty():
		return
	var fade := float(_cfg().get("ties_fade", 0.15))
	var keep := float(_cfg().get("keep_at", 0.3))
	var still := []
	for id: String in s.met_ids:
		var a := w.agents.agent(id)
		if a.is_empty() or a.state in ["dead", "faded"]:
			continue
		a.ties = float(a.get("ties", 0.0)) * (1.0 - fade)
		var anchored: bool = float(a.fame) >= 1.0 or a.get("post", "") != "" or a.get("spouse", "") != "" \
			or not a.get("children", []).is_empty() or w.items.holds_any(id)
		if anchored:
			continue   # they stand on their own now: no longer only a face someone met
		if float(a.ties) < keep:
			a.state = "faded"
			w.people.note_faded(a)
			if s.notables.has(a.home):
				s.notables[a.home].erase(id)
			continue
		still.append(id)
	s.met_ids = still


## Faces fade: keep a place's list short, dropping the oldest ones nobody met again.
func _trim(row: Dictionary) -> void:
	var cap := int(_cfg().get("faces_per_place", 40))
	var forget := int(_cfg().get("forget_days", 90))
	for k: String in row.keys():
		if w.day() - int(row[k].last) > forget:
			row.erase(k)
	while row.size() > cap:
		var oldest := ""
		for k: String in row:
			if oldest == "" or int(row[k].last) < int(row[oldest].last):
				oldest = k
		row.erase(oldest)
