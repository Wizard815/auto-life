class_name LifeTalk
extends RefCounted
## Bridge between Auto-Life World and Dialogue Manager (optional: needs Dialogue Manager 4.x in the game; the main
## add-on never needs it, and this file has no Dialogue Manager code in it). One LifeTalk per conversation: who
## talks (a named person, or a face from the crowd), to which player, where. Pass states() to Dialogue Manager as the
## extra game states, and the .dialogue file can read the living world and change it:
##
##   ~ start
##   if talk.opinion() > 20
##       {{talk.their_name()}}: PLACEHOLDER warm greeting
##   elif talk.known_here()
##       {{talk.their_name()}}: PLACEHOLDER I have heard of you, {{talk.player_title()}}
##   - PLACEHOLDER what news? [if talk.news_count() > 0] => news
##   - PLACEHOLDER any work? [if talk.job_count() > 0] => jobs
##   do talk.meet("talk")
##
## Reading (safe anywhere): their_name, player_name, player_title, their_titles, opinion, why, likes, hates, remembers,
##   known_here, renown_here, their_renown, side, same_side, enemies, standing, has_right, news_count, news,
##   heard_from, heard_how, heard_where (who brought the news, with word of mouth), as_told, told_wrong (the news as
##   people here tell it, which may have drifted from the truth), tale_count, tale (the songs sung here),
##   changed_count, changed, since_count, since (the most important since the player was here), job_count, job, fate_hold, fate_text, motive, their_traits, has_trait, player_has_trait,
##   chemistry (personality), unclaimed_here (the player's deeds told here without their name), their_line,
##   line_at_least, famous_ancestor, kin (the lineage book), hint_count, hint, knows_hidden, guide_fee (hidden places), weather_here, cold, snowing, storm,
##   roads_closed_near (weather), draw_here, draw_count, draw, visiting, crowd_here (draws: shrines, fairs, famous items).
## Changing the world (run them where the world lives, the server; clients only show lines): meet, feat, remember,
##   like, take_job, push_fate, tell_news, claim_here (the player says it was them), show_way, hire_guide.
## A face (crowd member, given a key by the game) becomes a named person after enough meetings; meet() returns true
## then and agent_id holds their new id, so the next talk is with that person.
## Words: every line the player sees comes from the game's .dialogue files or the world's data, never from here.

signal named(agent_id: String)

var world: LifeWorld
var agent_id := ""     ## the named person talking ("" while they are a face)
var face := ""         ## the face key, for someone from the crowd ("the north gate guard")
var player_id := ""    ## the player's character id (an agent, or any id the game uses for the player)
var place := ""        ## where they talk
var since_day := -1    ## for changed(): the day the player was last here (-1: a month ago)
var told: Array = []   ## event ids already told in this talk (news() skips them)


func _init(w: LifeWorld = null, who := "", player := "", at := "", face_key := "") -> void:
	world = w
	agent_id = who
	player_id = player
	face = face_key
	place = at
	if place == "" and w != null:
		place = w.agents.agent(who).get("at", w.agents.agent(player).get("at", ""))


## What to hand to Dialogue Manager: lines can say talk.opinion() or just opinion().
func states() -> Array:
	return [{ "talk": self }, self]


func _a() -> Dictionary:
	return world.agents.agent(agent_id) if agent_id != "" else {}


func _p() -> Dictionary:
	return world.agents.agent(player_id)


# --- Who --------------------------------------------------------------------------------

func their_name() -> String:
	return str(_a().get("name", ""))


func player_name() -> String:
	return str(_p().get("name", player_id))


## The player's best-known title or epithet here ("" if none).
func player_title() -> String:
	var t := world.renown.titles_of(_p())
	return str(t[-1]) if not t.is_empty() else ""


func their_titles() -> String:
	return ", ".join(world.renown.titles_of(_a()))


## Their strongest want right now: wealth, glory, safety, duty or revenge ("" for a face).
func motive() -> String:
	if _a().is_empty():
		return ""
	var m := world.agents.motives(agent_id)
	var top := ""
	for k: String in m:
		if top == "" or float(m[k]) > float(m[top]):
			top = k
	return top


## Their personality, as the data's labels joined by ", " ("" for a face or without personality).
func their_traits() -> String:
	return ", ".join(world.personality.of(_a()).map(func(id): return world.personality.label(id)))


func has_trait(id: String) -> bool:
	return world.personality.has(_a(), id)


func player_has_trait(id: String) -> bool:
	return world.personality.has(_p(), id)


## Their line's greatest rank as the data's label ("PLACEHOLDER royal line"; "" for a face, no blood or no lineage data).
func their_line() -> String:
	var r := world.lineage.line_rank(agent_id) if agent_id != "" and world.lineage.on() else ""
	return world.lineage.rank_label(r) if r != "" else ""


## True when their line reaches at least this rank id ("castle": a castle or a realm).
func line_at_least(rank: String) -> bool:
	if agent_id == "" or not world.lineage.on():
		return false
	return world.lineage.rank_value(world.lineage.line_rank(agent_id)) >= world.lineage.rank_value(rank)


## The name of their most famous ancestor ("" if none is known).
func famous_ancestor() -> String:
	if agent_id == "" or not world.lineage.on():
		return ""
	var id := world.lineage.famous_ancestor(agent_id)
	return str(world.lineage.person(id).get("name", "")) if id != "" else ""


## True when the player and they share an ancestor within this many generations (kin).
func kin(depth := 4) -> bool:
	if agent_id == "" or player_id == "" or not world.lineage.on():
		return false
	var mine := {}
	for x: Dictionary in world.lineage.ancestors(agent_id, depth):
		mine[x.id] = true
	if mine.has(player_id):
		return true
	for x: Dictionary in world.lineage.ancestors(player_id, depth):
		if mine.has(x.id) or x.id == agent_id:
			return true
	return false


## How well they and the player get on by personality alone (an opinion offset: shared traits warm, opposites cool).
func chemistry() -> float:
	return world.personality.chemistry(_a(), _p())


# --- What they think of the player --------------------------------------------------------

func opinion() -> float:
	return world.agents.opinion(agent_id, player_id) if agent_id != "" else 0.0


## The biggest reason behind their opinion ("" if none): "why does he hate me?".
func why() -> String:
	var best := {}
	for r: Dictionary in world.agents.opinion_reasons(agent_id, player_id):
		if best.is_empty() or absf(float(r.value)) > absf(float(best.value)):
			best = r
	return str(best.get("why", ""))


func likes(at_least := 20.0) -> bool:
	return opinion() >= at_least


func hates(at_most := -20.0) -> bool:
	return opinion() <= at_most


## Have they dealt with this player before (a memory, or an opinion)?
func remembers() -> bool:
	var a := _a()
	if a.is_empty():
		return false
	var nm := player_name()
	return not world.agents.opinion_reasons(agent_id, player_id).is_empty() or a.get("memory", []).any(func(m): return str(m).contains(nm))


## The player's renown as the people here know it (word spreads region by region).
func renown_here() -> float:
	return world.renown.renown_at(player_id, place)


func known_here(at_least := 5.0) -> bool:
	return renown_here() >= at_least


func their_renown() -> float:
	return world.renown.renown_at(agent_id, place) if agent_id != "" else 0.0


# --- Sides ------------------------------------------------------------------------------

## Their side (for a face: whoever holds this place).
func side() -> String:
	return str(_a().get("faction", world.factions.owner_of(place)))


func same_side() -> bool:
	return side() != "" and side() == str(_p().get("faction", ""))


## Their side and the player's are at war.
func enemies() -> bool:
	var ps := str(_p().get("faction", ""))
	return ps != "" and side() != "" and world.factions.hostile(side(), ps)


## The player's standing with their side (reputation from deeds and contracts).
func standing() -> float:
	return world.reputation_of(player_id, side())


## Does the player hold a seal with this right ("trade", "pass"...), from their side or (any_side) from anyone?
func has_right(right: String, any_side := false) -> bool:
	return world.seals.has_right(_p(), right, "" if any_side else side())


# --- News and what changed ---------------------------------------------------------------

func _news(n: int) -> Array:
	return world.rumours_at(place, n, false, told)


## How many pieces of news (not yet told in this talk) have reached this place.
func news_count(n := 5) -> int:
	return _news(n).size()


## The i-th piece of news here, as a line ("" if none). tell_news(i) marks it told.
func news(i := 0) -> String:
	var found := _news(i + 1)
	return world.rumour_line(found[i]) if i < found.size() else ""


func tell_news(i := 0) -> void:
	var found := _news(i + 1)
	if i < found.size():
		told.append(found[i].id)


## Who brought the i-th piece of news here (with word of mouth, LifeGossip): { kind, by, from, chain }.
## kind is how it came ("saw" for those who were there, a group kind such as a caravan's, "trade", "moved",
## "player"...), by the carrier's id when known, from the place they came from, chain every telling since it happened.
## {} without word of mouth, or past the end.
func heard_from(i := 0) -> Dictionary:
	var found := _news(i + 1)
	if i >= found.size() or not found[i].has("chain"):
		return {}
	var r: Dictionary = found[i]
	var last: Dictionary = r.chain[-1]
	var by_name := str(world.agents.agent(str(last.by)).get("name", ""))
	return { "kind": last.kind, "by": last.by, "by_name": by_name, "from": r.from, "chain": r.chain }


## How it came, for an if in the .dialogue file: talk.heard_how(0) == "trade".
func heard_how(i := 0) -> String:
	return str(heard_from(i).get("kind", ""))


func heard_where(i := 0) -> String:
	return str(heard_from(i).get("from", ""))


## The i-th piece of news as people here tell it (word of mouth with "drift"): { who, who_name, at, scale, tale,
## true_who, true_at, wrong }. who is "" when the name was lost on the way; scale is how much bigger (over 1) or
## smaller it has grown in the telling; wrong is true when any of it differs from what happened. {} without word of
## mouth, or past the end.
func as_told(i := 0) -> Dictionary:
	var found := _news(i + 1)
	return _told(found[i]) if i < found.size() and found[i].has("chain") else {}


func told_wrong(i := 0) -> bool:
	return bool(as_told(i).get("wrong", false))


func _told(r: Dictionary) -> Dictionary:
	var who := str(r.get("who", ""))
	var true_who := str(r.get("agent", "")) if str(r.get("agent", "")) != "" else str(r.get("by", ""))
	var at := str(r.get("at", r.get("place", "")))
	var scale := float(r.get("scale", 1.0))
	return { "who": who, "who_name": str(world.agents.agent(who).get("name", "")) if who != "" else "", "at": at,
		"scale": scale, "tale": str(r.get("tale", "")), "kind": r.kind, "true_who": true_who, "true_at": str(r.get("place", "")),
		"wrong": who != true_who or at != str(r.get("place", "")) or absf(scale - 1.0) > 0.05 }


## How much of the player's renown waits here unclaimed: deeds told in this region without their name.
func unclaimed_here() -> float:
	return float(_p().get("unclaimed", {}).get(world.map.region_of(place), 0.0))


## The player says it was them: the deeds told here without a name are theirs again. Returns the renown that came back.
func claim_here() -> float:
	return world.gossip.claim(player_id, world.map.region_of(place))


# --- Weather (LifeWeather) ------------------------------------------------------------------------

## Today's weather here: { temp (C), rain (mm), fall (cm of snow today), snow (cm lying), storm } ({} without weather).
func weather_here() -> Dictionary:
	return world.weather.at(place)


func cold(below := 0.0) -> bool:
	return float(weather_here().get("temp", 99.0)) < below


func snowing() -> bool:
	return float(weather_here().get("fall", 0.0)) > 0.0


func storm() -> bool:
	return bool(weather_here().get("storm", false))


## How many roads out of here (from this place, or within a day) the snow has closed.
func roads_closed_near() -> int:
	var n := 0
	for key: String in world.weather.closed_by_weather():
		var ends := key.split(":")[0].split("|")
		for e: String in ends:
			if world.map.days(place, e) <= 1.0:
				n += 1
				break
	return n


# --- Hidden places (LifeHidden) ----------------------------------------------------------------

## How many hidden places people here know are nearby (not where they are).
func hint_count() -> int:
	return world.hidden.hints_at(place).size()


## The i-th hint, as the data words it ("something lies north of here"); never the place's name.
func hint(i := 0) -> String:
	var h := world.hidden.hints_at(place)
	return str(h[i].text) if i < h.size() else ""


func _way_known() -> String:
	for h: Dictionary in world.hidden.hints_at(place):
		if world.hidden.knows_way(agent_id, h.place) and not world.hidden.knows_way(player_id, h.place):
			return h.place
	return ""


## Do they know the way to a hidden place near here that the player doesn't know yet?
func knows_hidden() -> bool:
	return agent_id != "" and _way_known() != ""


## They tell the player the way (the game decides when they are willing: talk.likes(), a gift, a quest).
func show_way() -> bool:
	var hp := _way_known()
	return hp != "" and world.hidden.learn(player_id, hp, agent_id)


## What they would ask to guide the player there (0 if they can't).
func guide_fee() -> float:
	var hp := _way_known()
	if hp == "":
		return 0.0
	for g: Dictionary in world.hidden.guides(hp):
		if g.id == agent_id:
			return float(g.fee)
	return 0.0


## The player hires them: the way is the player's when they get there (now: at once, for games that skip the walk).
func hire_guide(now := false) -> bool:
	var hp := _way_known()
	return hp != "" and world.hidden.hire(player_id, hp, agent_id, now)



## The draw at this place (a shrine, a fair, a famous item someone here carries), or "".
func draw_here() -> String:
	var d := world.draws.draws_at(place)
	return str(d[0]) if not d.is_empty() else ""


## How many draws pull people from here (word of them has reached this place).
func draw_count() -> int:
	return world.draws.draws_near(place).size()


## The i-th draw that pulls people from here (its id; the words come from the game's data).
func draw(i := 0) -> String:
	var all := world.draws.draws_near(place)
	return str(all[i]) if i < all.size() else ""


## The draw they are on their way to or visiting now, or "".
func visiting() -> String:
	return world.draws.drawn_to(agent_id) if agent_id != "" else ""


## Visitors last week at the draws here (0 if none).
func crowd_here() -> float:
	var n := 0.0
	for id: String in world.draws.draws_at(place):
		n += world.draws.visitors(id)
	return n

## How many tales (songs about old events) are sung here.
func tale_count() -> int:
	return world.gossip.tales_at(place).size()


## The i-th tale sung here, as this place sings it (the same shape as told(), "tale" is its kind).
func tale(i := 0) -> Dictionary:
	var all := world.gossip.tales_at(place)
	return _told(all[i]) if i < all.size() else {}


func _since() -> int:
	return since_day if since_day >= 0 else maxi(0, world.day() - 30)


## What happened around here since the player was last here.
func changed_count() -> int:
	return world.history.story_at(place, _since()).size()


func changed(i := 0) -> String:
	var lines := world.history.story_at(place, _since())
	return "%s: %s" % [lines[i].date, lines[i].text] if i < lines.size() else ""


## The most important things that happened since the player was last here (since_day), as far as people here know
## (word of mouth) and the player may know (events' "vis"): how many, and the i-th as "date: text".
func since_count(count := 10) -> int:
	return world.history.digest(place, _since(), player_id, count).size()


func since(i := 0) -> String:
	var d := world.history.digest(place, _since(), player_id, i + 1)
	return "%s: %s" % [d[i].date, d[i].text] if i < d.size() else ""


# --- Work --------------------------------------------------------------------------------

func _jobs() -> Array:
	var out := world.contracts.contracts_at(place)
	out.sort_custom(func(x, y): return float(x.reward) > float(y.reward))
	return out


func job_count() -> int:
	return _jobs().size()


## The i-th job on this town's board: "target, side, reward" for the game's own line to word.
func job(i := 0) -> Dictionary:
	var j := _jobs()
	return { "id": j[i].id, "target": j[i].target, "side": j[i].faction, "reward": int(j[i].reward) } if i < j.size() else {}


func take_job(i := 0) -> bool:
	var j := _jobs()
	return i < j.size() and world.contracts.accept(j[i].id, player_id)


# --- Fate ---------------------------------------------------------------------------------

## How sure a fated event still is (0..1), -1 if none.
func fate_hold(id: String) -> float:
	return world.fate.hold(id)


## The text of the surest waiting fate of this tier or above ("" if none): an old woman's warning.
func fate_text(tier := "") -> String:
	var best := {}
	for f: Dictionary in world.fate.fates():
		if f.state == "waiting" and (tier == "" or f.tier == tier) and (best.is_empty() or float(f.hold) > float(best.hold)):
			best = f
	return str(best.get("text", ""))


func push_fate(id: String, amount: float, why := "") -> void:
	world.fate.push(id, amount, player_id, why)


# --- Changing the world ------------------------------------------------------------------------

## The talk itself is a meeting (talk, trade, quest, helped, saved, wronged, or the game's own kinds). A face that
## gets a name returns true, and agent_id becomes theirs.
func meet(kind := "talk") -> bool:
	var was := agent_id
	var id := world.meetings.meet(player_id, place, kind, face if agent_id == "" else "", agent_id)
	if id != "" and was == "":
		agent_id = id
		named.emit(id)
		return true
	return false


## A feat for the player (the game's feat kinds from data "renown.feats.kinds"), about the one they talk to.
func feat(kind: String) -> void:
	world.renown.feat(_p(), kind, place, their_name())


## They remember something about the player (the game's words).
func remember(text: String) -> void:
	if not _a().is_empty():
		world.agents.remember(_a(), text)


## Their opinion of the player moves (a gift, an insult, a promise kept), for days.
func like(value: float, why_text := "", days := 365) -> void:
	if agent_id != "":
		world.agents.add_opinion(agent_id, player_id, value, why_text, days)
