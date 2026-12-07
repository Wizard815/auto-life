class_name LifePlans
extends LifeModule
## Factions with a plan, ambushers and patrols (from the first Auto-Life library, OpenBlood's Veil).
##
## "plan": a list of steps worked through one at a time:
##   { "steps": [{ id, place, not_before (world day or "yyyy-mm-dd"), team, sneak }], margin, aggression_knob,
##     recruit_cost, team_kind, event_prefix }
##   On a step's date, if the faction has enough men (its team, or enough to beat whoever holds the place unless it
##   sneaks), it sends the team. Too weak: it waits, buys recruits with money, and its other behaviour goes on.
##   The team takes the place (walks in, sneaks in, or fights the holder) and the faction GETS the step (plan_got).
##   Someone else can get there first (drop). The game can push the plan back (delay).
## "ambush": { spots, count, size, wait_hours }: groups lie in wait at road spots and jump hostile travellers.
## "patrols": { count, size, wait_hours }: a kingdom walks men between its towns (they meet raiders on the way).
## "recruit": men per day for any faction (scaled by "recruit_knob").

signal plan_got(faction: String, step_id: String)


func setup() -> void:
	s.plans = {}
	for f: String in data.get("factions", {}):
		var p: Dictionary = data.factions[f].get("plan", {})
		if not p.is_empty():
			s.plans[f] = { "done": {}, "got": [], "delay": 0.0, "waiting": {} }


func plan_of(f: String) -> Dictionary:
	return w.factions.fdata(f).get("plan", {})


func step(f: String, id: String) -> Dictionary:
	for st: Dictionary in plan_of(f).get("steps", []):
		if st.id == id:
			return st
	return {}


func is_done(f: String, id: String) -> bool:
	return s.plans.get(f, {}).get("done", {}).has(id)


## The step the faction works on now, or {} when its plan is done.
func current(f: String) -> Dictionary:
	for st: Dictionary in plan_of(f).get("steps", []):
		if not is_done(f, st.id):
			return st
	return {}


func got(f: String) -> Array:
	return s.plans.get(f, {}).get("got", [])


## The first world day the faction goes for a step: its date plus delays, sooner when aggressive.
func step_day(f: String, st: Dictionary) -> float:
	var aggression := w.knob(plan_of(f).get("aggression_knob", ""))
	if aggression <= 0.0:
		return INF
	var nb: Variant = st.get("not_before", 0)
	var base := float(nb) if not (nb is String) else float(_day_of_date(nb))
	return (base + float(s.plans[f].delay)) / aggression


func _day_of_date(date: String) -> int:
	for d in range(0, 100000):
		if w.history.date_string(d) >= date:
			return d
	return 0


## Men needed: the team, or enough to beat the holder if it must fight.
func need(f: String, st: Dictionary) -> float:
	var team := float(st.get("team", 5))
	var holder := _holder(st.place)
	if st.get("sneak", false) or holder.is_empty() or not w.factions.hostile(f, holder.faction):
		return team
	var margin := maxf(0.6, float(plan_of(f).get("margin", 1.3)) / maxf(w.knob(plan_of(f).get("aggression_knob", "")), 0.01))
	return maxf(team, float(holder.strength) / maxf(0.01, w.factions.might(f)) * margin)


## Someone else got this step first.
func drop(f: String, id: String, by: String) -> void:
	if s.plans.has(f) and not is_done(f, id):
		s.plans[f].done[id] = by


func delay(f: String, days: float) -> void:
	if s.plans.has(f):
		s.plans[f].delay = days


func moving(f: String, id: String) -> bool:
	return s.groups.any(func(g): return g.faction == f and g.get("plan", "") == id and g.job == "take")


## Who holds a place and how strongly: a settlement's garrison, a lair, or nobody.
func _holder(place: String) -> Dictionary:
	if s.settlements.has(place) and s.settlements[place].owner != "":
		var st: Dictionary = s.settlements[place]
		return { "faction": st.owner, "strength": float(st.guards) * w.factions.might(st.owner) * float(data.settlements[place].get("fort", 1.0)) }
	if s.lairs.has(place):
		return { "faction": s.lairs[place].faction, "strength": w.factions.lair_strength(place) }
	return {}


func daily() -> void:
	for f: String in data.get("factions", {}):
		var fd: Dictionary = data.factions[f]
		if not s.factions.has(f):
			continue
		if fd.has("recruit"):
			s.factions[f].pool = float(s.factions[f].pool) + float(fd.recruit) * w.knob(fd.get("recruit_knob", ""))
		if s.plans.has(f):
			_plan_day(f, fd.plan)
		if fd.has("ambush"):
			_ambush_day(f, fd.ambush)
		if fd.has("patrols"):
			_patrol_day(f, fd.patrols)


func _plan_day(f: String, p: Dictionary) -> void:
	var st := current(f)
	var busy: bool = s.groups.any(func(g): return g.faction == f and g.get("plan", "") != "")
	var prefix: String = p.get("event_prefix", f)
	var pool := float(s.factions[f].pool)
	if not st.is_empty() and not busy and float(w.day()) >= step_day(f, st):
		var men := need(f, st)
		if pool >= men:
			var home: String = w.factions.fdata(f).get("seat", w.factions.fdata(f).get("home", ""))
			var g := w.factions.send(f, p.get("team_kind", "plan_team"), home, st.place, men, "take", { "plan": st.id })
			if not g.is_empty():
				s.factions[f].pool = pool - men
				w.event(prefix + "_moves", st.place, "%s marches on %s (%d men) for %s" % [f, st.place, int(men), st.id], { "faction": f, "step": st.id })
				return
		if not s.plans[f].waiting.has(st.id):
			s.plans[f].waiting[st.id] = true
			w.event(prefix + "_waits", st.place, "%s wants %s but is not strong enough yet (%d of %d men)" % [f, st.place, int(pool), int(men)], { "faction": f, "step": st.id })
	var cost := float(p.get("recruit_cost", 0.0))
	if cost > 0.0 and float(s.factions[f].money) >= cost:
		s.factions[f].money = float(s.factions[f].money) - cost
		s.factions[f].pool = float(s.factions[f].pool) + 1.0


## The plan team arrives: walk in, sneak in, or fight the holder; then the faction gets the step.
func take_arrive(g: Dictionary) -> void:
	var f: String = g.faction
	var st := step(f, g.get("plan", ""))
	var place: String = g.at
	if st.is_empty() or is_done(f, st.id):
		w.factions.go_home(g)
		return
	var holder := _holder(place)
	if not st.get("sneak", false) and not holder.is_empty() and w.factions.hostile(f, holder.faction):
		var r := w.factions.battle(float(g.strength) * w.factions.might(f), float(holder.strength))
		if not r.a_wins:
			w.event("beaten_off", place, "%s holds %s against %s" % [holder.faction, place, f], { "faction": holder.faction, "attacker": f })
			w.factions.group_lost(g, holder.faction)
			return
		g.strength = r.a_left / w.factions.might(f)
		if s.lairs.has(place):
			w.factions.destroy_lair(place, f)
		elif s.settlements.has(place):
			w.factions.change_owner(place, f, "storm")
			s.settlements[place].guards = float(g.strength) * 0.5
			g.strength = float(g.strength) * 0.5
	s.plans[f].done[st.id] = f
	s.plans[f].got.append(st.id)
	var prefix: String = plan_of(f).get("event_prefix", f)
	w.event(prefix + "_piece", place, "%s gets %s at %s" % [f, st.id, place], { "faction": f, "step": st.id, "major": true })
	plan_got.emit(f, st.id)
	if s.groups.has(g):
		w.factions.go_home(g)


func _ambush_day(f: String, a: Dictionary) -> void:
	var spots: Array = a.get("spots", [])
	var home: String = w.factions.fdata(f).get("home", "")
	if spots.is_empty() or home == "":
		return
	var most := roundi(float(a.get("count", 1)) * w.knob(a.get("count_knob", "")))
	if w.factions.groups_of(f, "ambush").size() + w.factions.groups_of(f, "lie_in_wait").size() >= most:
		return
	var size := float(a.get("size", 4.0))
	if float(s.factions[f].pool) < size:
		return
	s.factions[f].pool = float(s.factions[f].pool) - size
	w.factions.send(f, "raiders", home, spots[w.rng.randi() % spots.size()], size, "ambush", { "wait_hours": float(a.get("wait_hours", 48.0)) })


func _patrol_day(f: String, p: Dictionary) -> void:
	var towns := w.factions.settlements_of(f)
	if towns.size() < 2 or w.factions.groups_of(f, "patrol").size() + w.factions.groups_of(f, "lie_in_wait").size() >= int(p.get("count", 1)):
		return
	var size := float(p.get("size", 4.0))
	if float(s.factions[f].pool) < size:
		return
	var from: String = towns[w.rng.randi() % towns.size()]
	var to: String = towns[w.rng.randi() % towns.size()]
	if from == to:
		return
	s.factions[f].pool = float(s.factions[f].pool) - size
	w.factions.send(f, "patrol", from, to, size, "patrol", { "wait_hours": float(p.get("wait_hours", 12.0)) })


## For a game's own travel (OpenBlood's party riding a road): someone lying in wait on these stops, hostile to the
## traveller, jumps them at "to". Returns that group (now standing at "to"), or {}.
func ambush_on_road(stops: Array, to: String, victim: String) -> Dictionary:
	for g: Dictionary in s.groups:
		if g.job == "lie_in_wait" and g.shown_by == "" and stops.has(g.at) and w.factions.hostile(g.faction, victim):
			g.at = to
			g.path = []
			g.leg_left = 0.0
			g.changed = w.hour
			w.event("ambush", to, "%s jump travellers on the way to %s" % [g.faction, to], { "faction": g.faction })
			return g
	return {}
