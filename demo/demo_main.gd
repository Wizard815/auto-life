extends Control
## Auto-Life demo: the random continent running live, with one townsperson "shown" (a LimboAI behaviour tree drives
## them through the A-Life), and Limbo Console commands to look inside (press ` to open; try al_stories,
## al_risings, al_town <place>, al_who <name>, al_since <place> 0, al_fates, al_advance 30).
## alife_faster / alife_slower (= and -, or the shoulder buttons) change how many game days pass a second.
## All text on screen is debug text (PLACEHOLDER), not shipped words.

var world: LifeWorld
var console := LifeConsole.new()
var brain: LifeBrain
var days_per_second := 2.0
var _acc := 0.0
var _info: Label
var _log: RichTextLabel
var _said := PackedStringArray()
var _shot := ""
var _shot_day := 0


func _ready() -> void:
	world = LifeWorld.new(LifeWorld.load_world_dir("res://worlds/continent"))
	# shot=<file.png> days=<n>: run n days fast, save a picture of the screen and quit (for docs and checks).
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("shot="):
			_shot = arg.substr(5)
			days_per_second = 60.0
		elif arg.begins_with("days="):
			_shot_day = int(arg.substr(5))
	console.attach(world)
	# The shown townsperson: a merchant in the biggest town.
	var town := ""
	for p: String in world.s.settlements:
		if town == "" or float(world.data.settlements[p].size) > float(world.data.settlements[town].size):
			town = p
	var who := ""
	for a: Dictionary in world.s.agents.values():
		if a.role == "merchant" and (who == "" or a.home == town):
			who = a.id
	if who == "":
		# Merchants turn up over the first month; until then the demo shows a townsperson of its own.
		who = world.agents.add_agent({ "id": "demo_townsperson", "name": "PLACEHOLDER townsperson", "role": "commoner", "faction": "free",
			"home": town, "money": 300.0 }).id
	brain = LifeBrain.new()
	add_child(brain)
	brain.setup(world, who, LifeTrees.townsperson())
	brain.said.connect(func(id, line): _said.append("%s  %s: %s" % [world.date_string(), world.agents.agent(id).get("name", id), line]))
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(box)
	_info = Label.new()
	box.add_child(_info)
	_log = RichTextLabel.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.bbcode_enabled = true
	box.add_child(_log)
	_show()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("alife_faster"):
		days_per_second = minf(30.0, days_per_second * 2.0)
	if Input.is_action_just_pressed("alife_slower"):
		days_per_second = maxf(0.25, days_per_second / 2.0)
	_acc += delta * days_per_second
	if _acc < 1.0:
		return
	_acc -= 1.0
	world.advance_days(1)
	brain.think(1.0)
	_show()
	if _shot != "" and world.day() >= _shot_day:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot)
		get_tree().quit()


func _show() -> void:
	var a := world.agents.agent(brain.agent_id)
	_info.text = "%s   %.2f days/s (= faster, - slower, ` console)\nshown: %s, %s at %s (%s)\n%s" % [world.date_string(), days_per_second,
		a.get("name", ""), a.get("role", ""), a.get("at", ""), a.get("state", ""), console.text_risings()]
	var lines := PackedStringArray(["[b]Stories[/b]", console.text_stories(5), "", "[b]The shown townsperson[/b]"])
	lines.append_array(_said.slice(-5))
	lines.append_array(["", "[b]News[/b]"])
	for e: Dictionary in world.s.events.slice(-200):
		if e.get("major", false):
			lines.append("%s  %s" % [e.date, e.text])
	_log.text = "\n".join(lines.slice(-60))
