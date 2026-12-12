class_name LifeReactions
extends LifeModule
## Reactions, mood and bonds (Auto-Life Lite, docs/15-lite.md; any world may use it). Off without data "reactions":
## then it keeps no state and does nothing.
##
## The game says WHAT HAPPENED (react(kind, a, b)); the data says how much it moves feelings:
##   data "reactions": {
##     traits: ["greed", "bravery", "loyalty", "honor", "ambition"]   the traits "alike" compares (default: the core five)
##     alike_middle: 0.64                 how alike two random people are; "alike" entries push up above it, down below it
##     kinds: { <event kind>: [{
##        who: "a" | "both"               a's feelings, or a's and b's about each other
##        about: "mood" | "b"             a's mood, or a's opinion of b
##        value, why, why_bad (the reason when the value came out below 0)
##        hours | days | seconds          how long the reason lasts (seconds: divided by lite.hour_seconds)
##        minds: { <trait>: n }           only someone with one of these traits above n cares
##        alike: true                     value x (how alike a and b are - alike_middle)
##        jitter: n                       + a random -n..n (the world's seeded rng)
##        memory: "PLACEHOLDER %s ..."    a remembers it ("%s" = b's name, or the name the game gives)
##     }] }
##     mood: { repeat, cap }             how a repeated mood reason adds up (default: like data "opinions")
##     bonds: [{ id, both_at, either_below, mark }]   first that fits wins; else "neutral".
##        both_at: both opinions at least this; either_below: either opinion below this; mark: the pair carries this
##        mark (set by the game with mark(a, b, kind): a slot for bonds the game decides, e.g. a pair that fell in love)
##     leave: { mood_below, hours | days | seconds, with: <bond id>, with_mood_below }   who_leaves(): someone whose
##        mood stayed under mood_below that long goes; anyone bound to them by the bond "with" whose mood is under with_mood_below goes too
##     prune_days: 7                      expired reasons are dropped this often (keeps saves small)
##   }
## Opinions are LifeAgents' (timed reasons; data "opinions" { repeat: "refresh" | "add" | "stack", cap } decides how
## a repeated reason adds up, see put_reason). Mood is a list of the same timed reasons on the person (agent "mood").
## Reasons made here wear off by the hour (until_h), so a world whose hour is a second can have reasons of minutes.

## A new calendar year began (any world; the yearly hook small games asked for).
signal new_year(year: int)

const CORE := ["greed", "bravery", "loyalty", "honor", "ambition"]


func _cfg() -> Dictionary:
	return data.get("reactions", {})


func on() -> bool:
	return data.has("reactions")


func setup() -> void:
	if not on():
		return
	s.reaction_marks = {}


func daily() -> void:
	if w.day() > 0 and new_year.get_connections().size() > 0:
		var d := w.history.date_of(w.day())
		if int(d[1]) == 1 and int(d[2]) == 1:
			new_year.emit(int(d[0]))
	if not on() or w.day() % maxi(1, int(_cfg().get("prune_days", 7))) != 0:
		return
	var now := w.hour
	for a: Dictionary in s.agents.values():
		if a.has("mood"):
			a.mood = a.mood.filter(func(m): return not m.has("until_h") or int(m.until_h) > now)
		for about: String in a.opinions.keys():
			var list: Array = a.opinions[about].filter(func(m): return not m.has("until_h") or int(m.until_h) > now)
			if list.is_empty():
				a.opinions.erase(about)
			else:
				a.opinions[about] = list


# --- Timed reasons (shared with LifeAgents.add_opinion) -----------------------------------

## Puts a timed reason on a list. cfg { repeat, cap }:
##   "stack" (the default): every reason is a new entry, as full worlds have always done;
##   "refresh": a reason with the same why replaces the old one (its value and its time), so repeating it never adds up;
##   "add": a reason with the same why adds its value to the old one and its time starts again.
## cap (0 = none): no single reason goes beyond +-cap. Expired entries with the same why are replaced, never revived.
static func put_reason(list: Array, value: float, why: String, now_hour: int, hours: int, cfg: Dictionary) -> void:
	var cap := float(cfg.get("cap", 0.0))
	var until_h := now_hour + maxi(0, hours)
	var repeat := str(cfg.get("repeat", "stack"))
	if repeat != "stack":
		for m: Dictionary in list:
			if str(m.why) != why:
				continue
			var live := int(m.get("until_h", int(m.until) * 24 + 24)) > now_hour
			var v := value + (float(m.value) if repeat == "add" and live else 0.0)
			m.value = clampf(v, -cap, cap) if cap > 0.0 else v
			m.until_h = until_h
			m.until = until_h / 24
			return
	list.append({ "value": clampf(value, -cap, cap) if cap > 0.0 else value, "why": why, "until": until_h / 24, "until_h": until_h })


static func live_sum(list: Array, now_hour: int) -> float:
	var total := 0.0
	for m: Dictionary in list:
		if int(m.until_h) > now_hour:
			total += float(m.value)
	return total


## Hours for a reaction entry (or any dictionary) with hours, days or seconds.
func hours_of(e: Dictionary, default := 24) -> int:
	if e.has("hours"):
		return int(e.hours)
	if e.has("days"):
		return int(float(e.days) * 24.0)
	if e.has("seconds"):
		return int(round(float(e.seconds) / maxf(0.000001, float(data.get("lite", {}).get("hour_seconds", 1.0)))))
	return default


# --- People ------------------------------------------------------------------------------

## Someone joins (a named person with these traits; extra: any agent fields: name, role, faction, home...).
func join(id: String, traits_now: Dictionary, extra := {}) -> Dictionary:
	var d := extra.duplicate(true)
	d.id = id
	d.traits = traits_now.duplicate()
	if not d.has("home"):
		d.home = w.map.places.keys()[0] if not w.map.places.is_empty() else ""
	d.merge({ "role": "", "faction": "", "name": id }, false)
	return w.agents.add_agent(d)


## Someone leaves for good: gone from the world, and from everyone's opinions and marks.
func leave(id: String) -> void:
	s.agents.erase(id)
	for a: Dictionary in s.agents.values():
		a.opinions.erase(id)
	if s.has("reaction_marks"):
		for k: String in s.reaction_marks.keys():
			if k.get_slice("|", 0) == id or k.get_slice("|", 1) == id:
				s.reaction_marks.erase(k)
	w.agents.changed()


func traits(id: String) -> Dictionary:
	return w.agents.agent(id).get("traits", {})


## The trait that stands out most (the first of the compared traits on a tie).
func main_trait(id: String) -> String:
	var t := traits(id)
	var best := ""
	for k: String in _cfg().get("traits", CORE):
		if t.has(k) and (best == "" or float(t[k]) > float(t[best])):
			best = k
	return best


## 0..1: how alike two people are (1 - the mean difference of the compared traits).
func alike(a: String, b: String) -> float:
	var ta := traits(a)
	var tb := traits(b)
	var keys: Array = _cfg().get("traits", CORE)
	if keys.is_empty():
		return 0.5
	var diff := 0.0
	for k: String in keys:
		diff += absf(float(ta.get(k, 0.5)) - float(tb.get(k, 0.5)))
	return 1.0 - diff / keys.size()


# --- Reactions ---------------------------------------------------------------------------

## Something happened to a (and maybe b). name_b: b's name for memories ("" = b's own name). Returns true when it
## moved anyone's feelings.
func react(kind: String, a: String, b := "", name_b := "") -> bool:
	if not s.agents.has(a):
		return false
	var moved := false
	for e: Dictionary in _cfg().get("kinds", {}).get(kind, []):
		var about_b := str(e.get("about", "mood")) == "b"
		if (about_b or e.get("alike", false) or str(e.get("who", "a")) == "both") and not s.agents.has(b):
			continue
		if e.has("minds") and not _minds(a, e.minds):
			continue
		var v := float(e.get("value", 0.0))
		if e.get("alike", false):
			v = v * (alike(a, b) - float(_cfg().get("alike_middle", 0.64)))
		if float(e.get("jitter", 0.0)) > 0.0:
			v += w.rng.randf_range(-1.0, 1.0) * float(e.jitter)
		var why := str(e.get("why", kind))
		if v < 0.0 and e.has("why_bad"):
			why = str(e.why_bad)
		var hours := hours_of(e)
		if about_b:
			w.agents.add_opinion(a, b, v, why, 0, hours)
			if str(e.get("who", "a")) == "both":
				w.agents.add_opinion(b, a, v, why, 0, hours)
		else:
			add_mood(a, v, why, hours)
			if str(e.get("who", "a")) == "both":
				add_mood(b, v, why, hours)
		if e.has("memory"):
			var text := str(e.memory)
			if "%s" in text:
				text = text % (name_b if name_b != "" else str(w.agents.agent(b).get("name", b)))
			w.agents.remember(s.agents[a], text)
		moved = true
	return moved


func _minds(id: String, over: Dictionary) -> bool:
	var t := traits(id)
	for k: String in over:
		if float(t.get(k, 0.0)) > float(over[k]):
			return true
	return false


# --- Mood ----------------------------------------------------------------------------------

func add_mood(id: String, value: float, why: String, hours: int) -> void:
	var a: Dictionary = s.agents.get(id, {})
	if a.is_empty():
		return
	if not a.has("mood"):
		a.mood = []
	put_reason(a.mood, value, why, w.hour, hours, _cfg().get("mood", data.get("opinions", {})))


func mood(id: String) -> float:
	return live_sum(s.agents.get(id, {}).get("mood", []), w.hour)


## [{ value, why, until, until_h }] still in force.
func mood_reasons(id: String) -> Array:
	var now := w.hour
	return s.agents.get(id, {}).get("mood", []).filter(func(m): return int(m.until_h) > now)


func opinion(of: String, about: String) -> float:
	return w.agents.opinion(of, about)


func reasons(of: String, about: String) -> Array:
	return w.agents.opinion_reasons(of, about)


func memories(id: String) -> Array:
	return w.agents.agent(id).get("memory", [])


# --- Bonds ---------------------------------------------------------------------------------

static func _pair(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


## The game marks a pair (both ways) with a kind a bond rule can ask for ("" clears it).
func mark(a: String, b: String, kind: String) -> void:
	if not s.has("reaction_marks"):
		s.reaction_marks = {}
	if kind == "":
		s.reaction_marks.erase(_pair(a, b))
	else:
		s.reaction_marks[_pair(a, b)] = kind


func marked(a: String, b: String) -> String:
	return str(s.get("reaction_marks", {}).get(_pair(a, b), ""))


func bond(a: String, b: String) -> String:
	var ab := opinion(a, b)
	var ba := opinion(b, a)
	for r: Dictionary in _cfg().get("bonds", []):
		if r.has("mark") and marked(a, b) != str(r.mark):
			continue
		if r.has("both_at") and (ab < float(r.both_at) or ba < float(r.both_at)):
			continue
		if r.has("either_below") and not (ab < float(r.either_below) or ba < float(r.either_below)):
			continue
		return str(r.id)
	return "neutral"


## Everyone a person has this bond with, sorted by id.
func bonded(id: String, kind: String) -> Array:
	var out := []
	for other: String in s.agents:
		if other != id and bond(id, other) == kind:
			out.append(other)
	out.sort()
	return out


# --- Leaving (optional rule) ----------------------------------------------------------------

## Who goes now under data reactions.leave: [{ id, why: "mood" | "with", with: id }], sorted by id. Asking also keeps
## each person's low-mood clock (agent "low_since"), so ask often (every step) for the hours to count true.
func who_leaves() -> Array:
	var lc: Dictionary = _cfg().get("leave", {})
	if lc.is_empty():
		return []
	var ids: Array = s.agents.keys()
	ids.sort()
	var out := []
	var going := {}
	for id: String in ids:
		var a: Dictionary = s.agents[id]
		if not w.agents.alive(id):
			continue
		if mood(id) < float(lc.get("mood_below", 0.0)):
			if not a.has("low_since"):
				a.low_since = w.hour
			if w.hour - int(a.low_since) >= hours_of(lc, 0):
				going[id] = true
				out.append({ "id": id, "why": "mood", "with": "" })
		else:
			a.erase("low_since")
	if lc.has("with"):
		for g: Dictionary in out.duplicate():
			for other: String in bonded(g.id, str(lc.with)):
				if not going.has(other) and mood(other) < float(lc.get("with_mood_below", 0.0)):
					going[other] = true
					out.append({ "id": other, "why": "with", "with": g.id })
	return out


## What a line picker needs to choose a line for a speaking to b: { trait, feel } (plus the game's own keys).
func talk_ctx(a: String, b := "", extra := {}) -> Dictionary:
	var ctx := extra.duplicate()
	ctx["trait"] = main_trait(a)   # "trait" is a reserved word, so not ctx.trait
	ctx.feel = bond(a, b) if b != "" else "neutral"
	return ctx
