class_name LifeConsole
extends RefCounted
## Console commands for looking into and poking an Auto-Life world (optional add-on). With Limbo Console in the
## project (an autoload named LimboConsole), attach() registers them; without it, every command is still a plain
## method returning text, so a game's own debug screen or a test can call them.
##
##   al_date                      the date, day, and how many people and groups there are
##   al_advance <days>            runs the world forward
##   al_town <place>              who holds it, guards, unrest, ruin, keeper, the last things that happened there
##   al_who <name or id>          a person: role, side, post, renown (and where they're known), their last memories
##   al_stories [n]               the best stories in the world now
##   al_since <place> <day>       what happened at and near a place since a day ("while you were away")
##   al_fates / al_push <id> <n>  fated events and their hold; push one (negative turns it away)
##   al_risings                   each rising: fury, united, warlord, hosts, towns sacked
##   al_heard <who> <place>       how well a place knows a person
##   al_seal <who> <kind> <side>  give someone a seal
## Command words are debug text for developers, not shipped words.

var w: LifeWorld


func _init(world: LifeWorld = null) -> void:
	w = world


## Registers the commands with Limbo Console when it's there. Returns true if it was.
func attach(world: LifeWorld) -> bool:
	w = world
	var tree := Engine.get_main_loop() as SceneTree
	var console: Node = tree.root.get_node_or_null("LimboConsole") if tree != null else null
	if console == null:
		return false
	for c: Array in [[c_date, "al_date", "the date and the world's size"], [c_advance, "al_advance", "run the world forward n days"],
			[c_town, "al_town", "a town: owner, guards, unrest, latest events"], [c_who, "al_who", "a person by name or id"],
			[c_stories, "al_stories", "the best stories now"], [c_since, "al_since", "what happened near a place since a day"],
			[c_fates, "al_fates", "fated events and their hold"], [c_push, "al_push", "push a fate (negative turns it away)"],
			[c_risings, "al_risings", "monster risings"], [c_heard, "al_heard", "how well a place knows someone"],
			[c_seal, "al_seal", "give someone a seal"]]:
		console.register_command(c[0], c[1], c[2])
	return true


func _out(text: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var console: Node = tree.root.get_node_or_null("LimboConsole") if tree != null else null
	if console != null:
		console.info(text)
	else:
		print(text)


# Registered commands print; the text_* methods return the same text for tests and other screens.
func c_date() -> void: _out(text_date())
func c_advance(days: int) -> void: _out(text_advance(days))
func c_town(place: String) -> void: _out(text_town(place))
func c_who(who: String) -> void: _out(text_who(who))
func c_stories(n: int = 8) -> void: _out(text_stories(n))
func c_since(place: String, day: int) -> void: _out(text_since(place, day))
func c_fates() -> void: _out(text_fates())
func c_push(id: String, amount: float) -> void: _out(text_push(id, amount))
func c_risings() -> void: _out(text_risings())
func c_heard(who: String, place: String) -> void: _out(text_heard(who, place))
func c_seal(who: String, kind: String, faction: String) -> void: _out(text_seal(who, kind, faction))


func text_date() -> String:
	var alive: int = w.s.agents.values().filter(func(a): return a.state != "dead" and a.state != "faded").size()
	return "%s (day %d): %d named people, %d groups moving, %d events kept" % [w.date_string(), w.day(), alive, w.s.groups.size(), w.s.events.size()]


func text_advance(days: int) -> String:
	var before: int = w.s.events.size()
	w.advance_days(maxi(1, days))
	var lines := PackedStringArray([text_date()])
	for e: Dictionary in w.s.events.slice(maxi(before, w.s.events.size() - 400)):
		if e.get("major", false):
			lines.append("  %s  %s" % [e.date, e.text])
	return "\n".join(lines)


func text_town(place: String) -> String:
	if not w.s.settlements.has(place):
		return "no town '%s'" % place
	var st: Dictionary = w.s.settlements[place]
	var keeper := w.ambition.keeper(place)
	var head := "%s: held by %s, guards %d, unrest %.2f" % [place, st.owner, int(st.guards), float(st.unrest)]
	if w.factions.is_ruined(place):
		head += ", RUINED"
	if keeper != "":
		head += ", kept by " + str(w.agents.agent(keeper).get("name", keeper))
	var lines := PackedStringArray([head])
	for e: Dictionary in w.history.story_at(place, maxi(0, w.day() - 60), 0.3).slice(-8):
		lines.append("  %s  %s" % [e.date, e.text])
	return "\n".join(lines)


func find(who: String) -> Dictionary:
	if w.s.agents.has(who):
		return w.s.agents[who]
	var low := who.to_lower()
	for a: Dictionary in w.s.agents.values():
		if str(a.get("name", "")).to_lower().contains(low):
			return a
	return {}


func text_who(who: String) -> String:
	var a := find(who)
	if a.is_empty():
		return "nobody called '%s'" % who
	var known := []
	for r: String in a.get("known", {}):
		if float(a.known[r]) >= 0.3:
			known.append(r)
	var head := "%s (%s), %s of %s" % [a.get("name", a.id), a.id, a.get("role", ""), a.get("faction", "")]
	if str(a.get("title", "")) != "":
		head += ", " + str(a.title)
	head += ", at %s, %s; renown %.1f, known in: %s" % [a.get("at", ""), a.state, float(a.fame),
		", ".join(PackedStringArray(known)) if not known.is_empty() else "home only"]
	var lines := PackedStringArray([head])
	for s in w.seals.seals_of(a):
		lines.append("  seal: %s of %s" % [s.kind, s.faction])
	for x: Dictionary in w.stories.about(a.id):
		lines.append("  story: %s (%.1f)" % [x.kind, float(x.score)])
	for m in a.get("memory", []).slice(-6):
		lines.append("  " + str(m))
	return "\n".join(lines)


func text_stories(n: int) -> String:
	var lines := PackedStringArray()
	for x: Dictionary in w.stories.top(maxi(1, n)):
		lines.append("%-15s %6.1f  %s" % [x.kind, float(x.score), x.name])
	return "\n".join(lines) if not lines.is_empty() else "no stories yet"


func text_since(place: String, day: int) -> String:
	var lines := PackedStringArray()
	for e: Dictionary in w.history.story_at(place, day, 0.5):
		lines.append("%s  %s" % [e.date, e.text])
	for p: Dictionary in w.history.people_story(place, day).slice(0, 5):
		lines.append("  %s: %s" % [p.name, p.lines[-1]])
	return "\n".join(lines) if not lines.is_empty() else "nothing happened near %s" % place


func text_fates() -> String:
	var lines := PackedStringArray()
	for f: Dictionary in w.fate.fates():
		lines.append("%-20s %-9s %s  %-8s hold %.2f" % [f.id, f.tier, f.date, f.state, float(f.hold)])
	return "\n".join(lines) if not lines.is_empty() else "no fates in this world"


func text_push(id: String, amount: float) -> String:
	w.fate.push(id, amount, "console", "debug")
	return "%s: hold %.2f" % [id, w.fate.hold(id)]


func text_risings() -> String:
	var lines := PackedStringArray()
	for id: String in w.s.get("risings", {}):
		var r: Dictionary = w.s.risings[id]
		var state := ("UNITED at " + str(r.rally)) if r.united else "scattered"
		var lord: String = w.agents.agent(r.warlord).get("name", "-")
		var bands := w.risings.lairs_of(w.risings._def(id).get("faction", "")).size()
		lines.append("%s: fury %.1f, %s, warlord %s, hosts %d, towns sacked %d, bands now %d" % [id, float(r.fury), state, lord, int(r.hosts), int(r.sacked), bands])
	return "\n".join(lines) if not lines.is_empty() else "no risings in this world"


func text_heard(who: String, place: String) -> String:
	var a := find(who)
	if a.is_empty():
		return "nobody called '%s'" % who
	return "%s at %s: renown %.1f of %.1f (known %.0f%%)" % [a.get("name", a.id), place, w.renown.renown_at(a.id, place), float(a.fame),
		w.renown.known_at(a, place) * 100.0]


func text_seal(who: String, kind: String, faction: String) -> String:
	var a := find(who)
	if a.is_empty():
		return "nobody called '%s'" % who
	return "%s %s a %s seal of %s" % [a.get("name", a.id), "now holds" if w.seals.grant(a, kind, faction, "console") else "did not get", kind, faction]
