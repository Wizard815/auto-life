class_name LifeLines
extends RefCounted
## A talk-line picker (Auto-Life Lite, docs/15-lite.md). It never makes words: the game gives its own lines (read
## from its own file; no file IO here). Not a module and not saved with the world: a game keeps one beside it
## (to_dict / from_dict keep the cooldowns if it likes).
##
## A line: { trigger, who, feel, turns: [text, ...] }
##   trigger  when it can be said (the game's own words: "win", "chat"...)
##   who      "any", or a speaker key the game passes in ctx (a class, the main trait...)
##   feel     "any", or the bond between speaker and the other one (LifeReactions.bond)
##   turns    one is a bark; more is an exchange, speaker and other taking turns
## The best fit wins: a line for this speaker beats "any" (2), a line for this bond beats "any" (1); among equals,
## one at random (the rng the game passes: the world's, for a seeded game). A line is not used again for cooldown.

var lines: Array = []
## Line index -> clock when it may be used again.
var used := {}
var cooldown := 60.0
## The ctx keys a line's "who" is matched against.
var who_keys: Array = ["cls", "trait"]


func _init(the_lines: Array = [], cooldown_for := 60.0) -> void:
	lines = the_lines
	cooldown = cooldown_for


## Lines from text, one per row: "trigger | who | feel | text", " / " splitting the turns; "#" rows are comments.
static func parse(text: String) -> Array:
	var out := []
	for raw: String in text.split("\n"):
		raw = raw.strip_edges()
		if raw == "" or raw.begins_with("#"):
			continue
		var parts := raw.split("|", true, 3)
		if parts.size() < 4:
			continue
		var turns: Array = []
		for t: String in parts[3].split(" / "):
			if t.strip_edges() != "":
				turns.append(t.strip_edges())
		out.append({ "trigger": parts[0].strip_edges(), "who": parts[1].strip_edges(), "feel": parts[2].strip_edges(), "turns": turns })
	return out


## ctx: { cls, trait, feel } (LifeReactions.talk_ctx gives trait and feel). Returns the turns to say ([] if none fits).
## rng: a LifeRng (w.rng), or anything with randi()/randf() (a Godot RandomNumberGenerator still works).
func pick(trigger: String, ctx: Dictionary, clock: float, rng) -> Array:
	var best := -1
	var found: Array = []
	for i in lines.size():
		var l: Dictionary = lines[i]
		if l.trigger != trigger or float(used.get(i, -1.0)) > clock:
			continue
		var score := 0
		var who_fits := false
		for k: String in who_keys:
			if ctx.has(k) and l.who == str(ctx[k]):
				who_fits = true
		if who_fits:
			score += 2
		elif l.who != "any":
			continue
		if l.feel == str(ctx.get("feel", "neutral")):
			score += 1
		elif l.feel != "any":
			continue
		if score > best:
			best = score
			found = [i]
		elif score == best:
			found.append(i)
	if found.is_empty():
		return []
	var n: int = found[rng.randi() % found.size()]
	used[n] = clock + cooldown
	return lines[n].turns


func to_dict() -> Dictionary:
	var u := {}
	for k in used:
		u[str(k)] = used[k]
	return { "used": u }


func from_dict(d: Dictionary) -> void:
	used = {}
	for k in d.get("used", {}):
		used[int(k)] = float(d.used[k])
