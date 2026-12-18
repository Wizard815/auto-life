class_name LifeBrain
extends Node
## Bridge between Auto-Life World and LimboAI (optional add-on: needs LimboAI 1.8+ in the project; the main add-on
## never needs it). docs/08 part F: far from players, people are numbers and wake days; near a player, the game shows
## them and a behaviour tree runs them. This node is that tree's body for one A-Life person.
##
## Put a LifeBrain on a shown NPC, give it the world, the person's id and a BehaviorTree (made in LimboAI's editor or
## in code). Each think() it fills the blackboard from the person's A-Life record, then ticks the tree. The tasks in
## this folder (BTLifeMotive, BTLifeCheck, BTLifeTravel, BTLifeAskSeal, BTLifeSay) read that blackboard and act
## through the A-Life, so what the NPC does in the scene is also what the living world remembers.
##
## Blackboard (all refreshed each think):
##   world (LifeWorld), agent_id, player_id, at, home, state, faction, role, money, fame,
##   motive_wealth, motive_glory, motive_safety, motive_duty, motive_revenge, top_motive,
##   danger (bad news at this place this week, 0..1), renown_here (how known they are here),
##   player_renown_here (how known the player is here), opinion_of_player, has_pass (a pass from this place's lord),
##   owner_here (who holds this place), hostile_to_player (their side and the player's are enemies)

signal said(agent_id: String, line: String)

@export var agent_id := ""
@export var player_id := ""
@export var tree: BehaviorTree

var world: LifeWorld
var blackboard := Blackboard.new()
var bt: BTInstance


func setup(w: LifeWorld, id: String, behavior: BehaviorTree, player_agent := "") -> void:
	world = w
	agent_id = id
	tree = behavior
	player_id = player_agent
	fill()
	bt = tree.instantiate(self, blackboard, self, self)


## Refresh the blackboard and run the tree once.
func think(delta := 1.0) -> void:
	if world == null or bt == null:
		return
	fill()
	bt.update(delta)


func fill() -> void:
	var bb := blackboard
	var w := world
	var a := w.agents.agent(agent_id)
	bb.set_var(&"world", w)
	bb.set_var(&"agent_id", agent_id)
	bb.set_var(&"player_id", player_id)
	if a.is_empty():
		return
	var at: String = a.get("at", "")
	bb.set_var(&"at", at)
	bb.set_var(&"home", a.get("home", ""))
	bb.set_var(&"state", a.state)
	bb.set_var(&"faction", a.get("faction", ""))
	bb.set_var(&"role", a.get("role", ""))
	bb.set_var(&"money", w.coins(a.get("money", 0)))   # coins (the record keeps units, docs/19)
	bb.set_var(&"fame", float(a.get("fame", 0.0)))
	var m := w.agents.motives(agent_id)
	var top := ""
	for k: String in m:
		bb.set_var(StringName("motive_" + k), float(m[k]))
		if top == "" or float(m[k]) > float(m[top]):
			top = k
	bb.set_var(&"top_motive", top)
	var danger := 0.0
	for e: Dictionary in w.news_at(at, 7):
		if e.kind in ["raid", "clash", "town_taken", "host_marches", "town_ruined"] and (e.place == at or w.map.days(e.place, at) <= 0.5):
			danger += 0.25
	bb.set_var(&"danger", minf(1.0, danger))
	bb.set_var(&"renown_here", w.renown.renown_at(agent_id, at))
	var owner := w.factions.owner_of(at)
	bb.set_var(&"owner_here", owner)
	bb.set_var(&"has_pass", owner == "" or w.seals.has_right(a, "pass", owner))
	if player_id != "":
		var p := w.agents.agent(player_id)
		bb.set_var(&"player_renown_here", w.renown.renown_at(player_id, at))
		bb.set_var(&"opinion_of_player", w.agents.opinion(agent_id, player_id))
		bb.set_var(&"hostile_to_player", not p.is_empty() and w.factions.hostile(a.get("faction", ""), p.get("faction", "")))
	else:
		bb.set_var(&"player_renown_here", 0.0)
		bb.set_var(&"opinion_of_player", 0.0)
		bb.set_var(&"hostile_to_player", false)


func say(line: String) -> void:
	said.emit(agent_id, line)
