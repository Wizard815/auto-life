class_name LifeWeather
extends LifeModule
## Climate and weather (owner, 2026-12-10, L61: "you can get snowed in and weather can be terrible to travel in ... not
## even i can predict the weather sometimes. the system runs like a weather hot and cold air sim to get a real feel of
## the weather. or get a simple logic for it. can be options.").
##
## Weather is worked out per region, once a day, from the world's climate (12 months of mean temperature, rain and snow
## per region or per place) and one of two models, picked by data "model":
##   simple  the month's mean (blended into the next month), plus a slow seeded day-to-day swing, plus a whole-year
##           swing so some years are hard (a cold winter, a wet summer).
##   air     warm and cold air masses (fronts) come in, drift from region to region along the roads between them, mix
##           with their neighbours and fade; where very different air meets, storms break. Still near the climate's
##           averages over a year, but much harder to predict.
## Both: on a wet day it rains, or snows when it is cold enough; snow lies and melts in the warmth. A place with a
## climate of its own also keeps its own temperature and snow (the region's weather, shifted by how the place differs
## from its region), so a snowy valley piles up snow while the mild coast of the same region stays clear. What it does:
##   - Roads: when the snow lying in a region is deep enough, its high roads (link kinds in "close_by": mountain, pass)
##     close; they open again when it has melted below "open_cm". Groups do not start along a closed road (they go
##     round or turn back), and a group already on one is snowed in: it stops, and loses people each day until it thaws.
##   - Pace: snow on the ground and storms slow every group on the road ("pace"); a storm keeps ships at sea still.
##   - Harvests: crops ("crops") grow more or less with the warmth of the season; a flood ruins part of a region's
##     harvest for a while.
##   - News: snowed-in roads, storms, floods and hard years are events (with "text"), so word of mouth carries them.
##
## Data "weather": { model: "simple" | "air", climate: { <region or place>: { temp: [12 x C], rain: [12 x mm], snow:
##   [12 x cm] } }, swing: 3.0 (C, day to day), persist: 0.8, year_swing: 1.5 (C), hard_year: 0.15 (chance a year is
##   hard: year_swing x 2.5 colder in winter), snow_at: 1.0 (C or colder: snow), melt: 0.6 (cm a day per degree over 0),
##   settle: 0.02, wet_mm: 8.0 (a typical wet day), close_by: ["mountain", "pass"], close_cm: 40, open_cm: 15,
##   high_m: 0 (metres: a road whose "top" is at least this high is a high road; 0 = none), high_close: 0.5 (a high road
##   closes at close_cm x this), close_min_year: 0 (cm of snowfall a year: only roads whose both ends get at least this much can close, from the
##   per-place climate; 0 = any road of those kinds), ignore_by: [link kinds weather never touches (magic roads)],
##   slow_per_cm: 0.01, storm_pace: { default: 0.5, sea: 0.0 }, snowed_loss: 0.02 (share a day), flood_mm: 60,
##   flood_harm: 0.4, flood_days: 30, crops: [goods], grow_months: [4..9], yield_per_deg: 0.04, yield: [0.6, 1.2],
##   air: { fronts: 0.15 (chance a day, per world), strength: [3, 8], mix: 0.25, fade: 0.85, storm_at: 6.0,
##     storm_rain: 3.0 }, text: { closed, open, storm, flood, hard_year, snowed_in } }
## API: on(), today(region) -> { temp, rain, fall, snow, storm }, at(place), pace(group), yield_of(place, good),
##   closed_by_weather(), regions(). Signals: road_closed(a, b), road_opened(a, b), storm(region).

signal road_closed(a: String, b: String)
signal road_opened(a: String, b: String)
signal storm(region: String)


func _cfg() -> Dictionary:
	return data.get("weather", {})


func on() -> bool:
	return not _cfg().is_empty()


func _f(key: String, def: float) -> float:
	return float(_cfg().get(key, def))


# --- Climate, per region (from the data only; worked out once) ------------------------------------------

var _clim := {}
var _adj := {}
var _regions: Array = []
var _link_list: Array = []
var _year_snow := {}
var _place_clim := {}


func _ready_static() -> void:
	if not _regions.is_empty():
		return
	for id: String in w.map.places:
		var r := w.map.region_of(id)
		if r != "" and not _regions.has(r):
			_regions.append(r)
	_regions.sort()
	for r: String in _regions:
		_adj[r] = []
	for a: String in w.map._adj:
		for l: Dictionary in w.map._adj[a]:
			var ra := w.map.region_of(a)
			var rb := w.map.region_of(l.to)
			if ra != "" and rb != "" and ra != rb and not _adj[ra].has(rb):
				_adj[ra].append(rb)
			if a < l.to:
				_link_list.append([a, l.to, str(l.by), str(l.key), float(l.get("top", 0.0))])
	for r: String in _adj:
		_adj[r].sort()
	# Climate: a region's own, else the mean of its places' (a place with none takes its region's, then the world's).
	var cl: Dictionary = _cfg().get("climate", {})
	var sums := {}
	for key: String in cl:
		var reg := key if _regions.has(key) else w.map.region_of(key)
		if reg == "":
			continue
		var ys := 0.0
		for v in cl[key].get("snow", []):
			ys += float(v)
		_year_snow[key] = ys
		if key != reg and w.map.places.has(key):
			_place_clim[key] = cl[key]
		if not sums.has(reg):
			sums[reg] = { "n": 0, "temp": _zeros(), "rain": _zeros(), "snow": _zeros(), "own": false }
		var sm: Dictionary = sums[reg]
		if key == reg:
			sm.own = true
			sm.n = 0
			sm.temp = _zeros()
			sm.rain = _zeros()
			sm.snow = _zeros()
		elif sm.own:
			continue
		sm.n += 1
		for k: String in ["temp", "rain", "snow"]:
			var src: Array = cl[key].get(k, [])
			for m in 12:
				sm[k][m] += float(src[m]) if m < src.size() else 0.0
	var world_mean := { "temp": _zeros(), "rain": _zeros(), "snow": _zeros() }
	var nreg := 0
	for reg: String in sums:
		var sm: Dictionary = sums[reg]
		var c := {}
		for k: String in ["temp", "rain", "snow"]:
			c[k] = []
			for m in 12:
				c[k].append(float(sm[k][m]) / maxf(1.0, float(sm.n)))
				world_mean[k][m] += c[k][m]
		_clim[reg] = c
		nreg += 1
	for k: String in ["temp", "rain", "snow"]:
		for m in 12:
			world_mean[k][m] /= maxf(1.0, float(nreg))
	for r: String in _regions:
		if not _clim.has(r):
			_clim[r] = world_mean


func _snow_of(place: String) -> float:
	if _year_snow.has(place):
		return _year_snow[place]
	var reg := w.map.region_of(place)
	if _year_snow.has(reg):
		return _year_snow[reg]
	var s2 := 0.0
	for v in _clim.get(reg, {}).get("snow", []):
		s2 += float(v)
	return s2


func _zeros() -> Array:
	var a := []
	a.resize(12)
	a.fill(0.0)
	return a


func regions() -> Array:
	_ready_static()
	return _regions


## The climate's mean for a region on this day of the year (months blended).
func _mean(r: String, key: String, month: int, frac: float) -> float:
	var c: Array = _clim[r][key]
	return lerpf(float(c[month]), float(c[(month + 1) % 12]), frac)


func _month() -> Array:
	var d := w.date_string()
	var m := int(d.substr(d.length() - 5, 2)) - 1
	var day := int(d.substr(d.length() - 2, 2))
	# Each month's mean sits mid-month: before the 15th, blend from the month before.
	if day < 15:
		return [posmod(m - 1, 12), (day + 15) / 30.0]
	return [m, (day - 15) / 30.0]


# --- The day ----------------------------------------------------------------------------------

func setup() -> void:
	if not on():
		return
	_ready_static()
	s.weather = { "regions": {}, "year": {}, "fronts": [], "closed": [], "flood": {}, "warm30": {}, "places": {} }
	for pid: String in _place_clim:
		s.weather.places[pid] = { "temp": 0.0, "fall": 0.0, "snow": 0.0 }
	for r: String in _regions:
		s.weather.regions[r] = { "temp": 0.0, "a": 0.0, "rain": 0.0, "fall": 0.0, "snow": 0.0, "storm": false }
		s.weather.warm30[r] = 0.0


func loaded() -> void:
	_regions = []
	_adj = {}
	_clim = {}
	_link_list = []
	_year_snow = {}
	_place_clim = {}
	_pace.clear()
	_calm.clear()
	_crops.clear()
	_yield_day = -1


func daily() -> void:
	if not on():
		return
	_ready_static()
	_pace.clear()
	_calm.clear()
	_yield_day = -1
	var mm := _month()
	var month: int = mm[0]
	var frac: float = mm[1]
	var rng := w.rng
	var wx: Dictionary = s.weather
	# A new year: how hard it is going to be.
	var d := w.date_string()
	if d.ends_with("-01-01") or wx.year.is_empty():
		var hard := rng.randf() < _f("hard_year", 0.15)
		var ys := _f("year_swing", 1.5)
		wx.year = { "swing": rng.randfn(0.0, ys), "hard": hard }
		if hard and _cfg().get("text", {}).has("hard_year"):
			w.event("weather", "", str(_cfg().text.hard_year), { "weather": "hard_year", "major": false })
	var air := str(_cfg().get("model", "simple")) == "air"
	var ac: Dictionary = _cfg().get("air", {})
	if air:
		_air(ac)
	var swing := _f("swing", 3.0)
	var persist := _f("persist", 0.8)
	for r: String in _regions:
		var x: Dictionary = wx.regions[r]
		if not air:
			x.a = float(x.a) * persist + rng.randfn(0.0, swing) * sqrt(1.0 - persist * persist)
		var winter := month in [11, 0, 1, 2]
		var year_off := float(wx.year.get("swing", 0.0)) - ((_f("year_swing", 1.5) * 2.5) if winter and wx.year.get("hard", false) else 0.0)
		x.temp = snappedf(_mean(r, "temp", month, frac) + float(x.a) + year_off, 0.1)
		# Wet or dry, rain or snow.
		var mean_mm := _mean(r, "rain", month, frac) / 30.0
		var wet_mm := _f("wet_mm", 8.0)
		var p := clampf(mean_mm / wet_mm, 0.05, 0.75)
		var storm_now := false
		if air:
			for nb: String in _adj[r]:
				if absf(float(x.a) - float(wx.regions[nb].a)) >= float(ac.get("storm_at", 6.0)):
					storm_now = true
					break
		var amount := 0.0
		if rng.randf() < (minf(0.95, p * 2.0) if storm_now else p):
			amount = mean_mm / p * (-log(maxf(0.0001, rng.randf())))
			if storm_now:
				amount *= float(ac.get("storm_rain", 3.0))
		var fall := 0.0
		if amount > 0.0 and float(x.temp) <= _f("snow_at", 1.0):
			var snow_mean := _mean(r, "snow", month, frac) / 30.0
			fall = (snow_mean / p * amount / maxf(0.1, mean_mm / p)) if snow_mean > 0.0 else amount
			amount = 0.0
		x.rain = snappedf(amount, 0.1)
		x.fall = snappedf(fall, 0.1)
		x.snow = snappedf(maxf(0.0, float(x.snow) + fall - _f("melt", 0.6) * maxf(0.0, float(x.temp)) - _f("settle", 0.02) * float(x.snow)), 0.1)
		var was_storm: bool = x.storm
		x.storm = storm_now or amount >= _f("flood_mm", 60.0) * 0.6 or fall >= 25.0
		if x.storm and not was_storm:
			storm.emit(r)
			_news("storm", r, "")
		# A flood ruins part of the harvest for a while.
		if amount >= _f("flood_mm", 60.0):
			wx.flood[r] = w.day() + int(_f("flood_days", 30))
			_news("flood", r, "")
		# The warmth of the season, for the harvest: a running mean of how far from the climate the days have been.
		wx.warm30[r] = snappedf(float(wx.warm30.get(r, 0.0)) * (29.0 / 30.0) + (float(x.temp) - _mean(r, "temp", month, frac)) / 30.0, 0.001)
	_places_today(month, frac)
	_roads()
	_snowed_in()


## Places with their own climate: the region's weather today, shifted by how the place differs from its region.
func _places_today(month: int, frac: float) -> void:
	var wx: Dictionary = s.weather
	if not wx.has("places"):
		wx.places = {}
	for pid: String in _place_clim:
		var r := w.map.region_of(pid)
		var x: Dictionary = wx.regions[r]
		var c: Dictionary = _place_clim[pid]
		if not wx.places.has(pid):
			wx.places[pid] = { "temp": 0.0, "fall": 0.0, "snow": 0.0 }
		var pl: Dictionary = wx.places[pid]
		var own_t := lerpf(float(c.temp[month]), float(c.temp[(month + 1) % 12]), frac)
		pl.temp = snappedf(float(x.temp) + own_t - _mean(r, "temp", month, frac), 0.1)
		var fall := 0.0
		var wet := float(x.rain) > 0.0 or float(x.fall) > 0.0
		if wet and float(pl.temp) <= _f("snow_at", 1.0):
			# As much more (or less) than the region's as the place's climate says, scaled by today's downpour.
			var own_snow := lerpf(float(c.snow[month]), float(c.snow[(month + 1) % 12]), frac) / 30.0
			var reg_mm := _mean(r, "rain", month, frac) / 30.0
			var today_mm := float(x.rain) + float(x.fall)
			var p := clampf(reg_mm / _f("wet_mm", 8.0), 0.05, 0.75)
			fall = (own_snow / p) * (today_mm / maxf(0.1, reg_mm / p)) if own_snow > 0.0 else 0.0
		pl.fall = snappedf(fall, 0.1)
		pl.snow = snappedf(maxf(0.0, float(pl.snow) + fall - _f("melt", 0.6) * maxf(0.0, float(pl.temp)) - _f("settle", 0.02) * float(pl.snow)), 0.1)


## Snow lying at a place: its own, if it has a climate of its own, else its region's.
func depth_at(place: String) -> float:
	var pl: Dictionary = s.get("weather", {}).get("places", {}).get(place, {})
	if not pl.is_empty():
		return float(pl.snow)
	return float(s.get("weather", {}).get("regions", {}).get(w.map.region_of(place), {}).get("snow", 0.0))


## Air masses: fronts come in, drift along the roads between regions, mix with neighbours and fade.
func _air(ac: Dictionary) -> void:
	var wx: Dictionary = s.weather
	var rng := w.rng
	if rng.randf() < float(ac.get("fronts", 0.15)):
		var st: Array = ac.get("strength", [3.0, 8.0])
		var sgn := -1.0 if rng.randf() < 0.5 else 1.0
		wx.fronts.append({ "at": _regions[rng.randi() % _regions.size()], "push": sgn * rng.randf_range(float(st[0]), float(st[1])),
			"left": rng.randi_range(3, 7) })
	var push := {}
	var still := []
	for f: Dictionary in wx.fronts:
		push[f.at] = float(push.get(f.at, 0.0)) + float(f.push)
		f.left = int(f.left) - 1
		var nbs: Array = _adj.get(f.at, [])
		if int(f.left) > 0 and not nbs.is_empty():
			f.at = nbs[rng.randi() % nbs.size()]
			f.push = float(f.push) * 0.85
			still.append(f)
	wx.fronts = still
	var mix := float(ac.get("mix", 0.25))
	var fade := float(ac.get("fade", 0.85))
	var swing := _f("swing", 3.0)
	var new_a := {}
	for r: String in _regions:
		var a := float(wx.regions[r].a)
		var nbs: Array = _adj[r]
		var mean_nb := a
		if not nbs.is_empty():
			mean_nb = 0.0
			for nb: String in nbs:
				mean_nb += float(wx.regions[nb].a)
			mean_nb /= nbs.size()
		new_a[r] = (a + (mean_nb - a) * mix) * fade + float(push.get(r, 0.0)) * (1.0 - fade) * 3.0 + rng.randfn(0.0, swing * 0.3)
	for r: String in _regions:
		wx.regions[r].a = snappedf(new_a[r], 0.01)


## Snow closes high roads; they open again once it has melted (with a gap, so they don't flicker).
func _roads() -> void:
	var by: Array = _cfg().get("close_by", ["mountain", "pass"])
	var min_year := _f("close_min_year", 0.0)
	var close_cm := _f("close_cm", 40.0)
	var open_cm := _f("open_cm", 15.0)
	var wx: Dictionary = s.weather
	var changed := false
	var high_m := _f("high_m", 0.0)
	var high_close := _f("high_close", 0.5)
	for l: Array in _link_list:
		var high: bool = high_m > 0.0 and float(l[4]) >= high_m
		if not by.has(l[2]) and not high:
			continue
		# Snow country only: both ends must get enough snow in a year (a place without its own climate takes its region's).
		if min_year > 0.0 and (_snow_of(l[0]) < min_year or _snow_of(l[1]) < min_year):
			continue
		var depth := maxf(depth_at(l[0]), depth_at(l[1]))
		var key: String = l[3]
		var ours: bool = wx.closed.has(key)
		var shut_at := close_cm * (high_close if high else 1.0)
		if not ours and depth >= shut_at and not w.map.closed.has(key):
			w.map.closed[key] = true
			wx.closed.append(key)
			changed = true
			road_closed.emit(l[0], l[1])
			_news("closed", w.map.region_of(l[0]), l[0] + "|" + l[1])
		elif ours and depth <= open_cm * (high_close if high else 1.0):
			w.map.closed.erase(key)
			wx.closed.erase(key)
			changed = true
			road_opened.emit(l[0], l[1])
			_news("open", w.map.region_of(l[0]), l[0] + "|" + l[1])
	if changed:
		w.map.clear_cache()


## Groups caught on a closed road wait and lose people until it opens.
func _snowed_in() -> void:
	var loss := _f("snowed_loss", 0.02)
	for g: Dictionary in s.groups:
		if float(g.get("leg_left", 0.0)) > 0.0 and _on_closed(g):
			if not g.get("snowed_in", false):
				g.snowed_in = true
				_news("snowed_in", w.map.region_of(str(g.at)), str(g.id))
			g.strength = maxf(0.0, float(g.strength) * (1.0 - loss))
		elif g.get("snowed_in", false):
			g.erase("snowed_in")


## Is this group on a road the snow has shut (not merely a ship waiting out a storm)?
func _on_closed(g: Dictionary) -> bool:
	if g.path.is_empty() or s.weather.closed.is_empty():
		return false
	var b: String = g.path[0]
	for l: Dictionary in w.map._adj.get(str(g.at), []):
		if l.to == b:
			return s.weather.closed.has(l.key)
	return false


var _news_day := {}


## One event per kind and region a day, when the data gives its words.
func _news(kind: String, region: String, what: String) -> void:
	var tx: Dictionary = _cfg().get("text", {})
	if not tx.has(kind):
		return
	var key := kind + "|" + region
	if int(_news_day.get(key, -1)) == w.day():
		return
	_news_day[key] = w.day()
	var place := ""
	for id: String in w.map.places:
		if w.map.region_of(id) == region and s.get("settlements", {}).has(id):
			place = id
			break
	var text := str(tx[kind])
	w.event("weather", place, text % region if text.contains("%s") else text, { "weather": kind, "region": region, "what": what })


# --- Reading ---------------------------------------------------------------------------------

func today(region: String) -> Dictionary:
	return s.get("weather", {}).get("regions", {}).get(region, {})


## The weather at a place: its region's, with the place's own temperature and snow when it has a climate of its own.
func at(place: String) -> Dictionary:
	var x := today(w.map.region_of(place))
	var pl: Dictionary = s.get("weather", {}).get("places", {}).get(place, {})
	if pl.is_empty():
		return x
	var out := x.duplicate()
	out.merge(pl, true)
	return out


func closed_by_weather() -> Array:
	return s.get("weather", {}).get("closed", [])


var _pace := {}
var _calm := {}


## Regions with no snow lying and no storm today (worked out once a day from the saved weather).
func _calm_now() -> void:
	for r: String in s.get("weather", {}).get("regions", {}):
		var x: Dictionary = s.weather.regions[r]
		_calm[r] = float(x.snow) <= 0.0 and not x.storm
	for pid: String in s.get("weather", {}).get("places", {}):
		if float(s.weather.places[pid].snow) > 0.0:
			_calm[w.map.region_of(pid)] = false


## How fast a group goes on its road this hour, 0..1 (1 = as usual; 0 = stuck: snowed in, or a ship in a storm).
## Called every hour for every group, so it is worked out once a day per road.
func pace(g: Dictionary) -> float:
	if not on() or g.path.is_empty():
		return 1.0
	var a: String = g.at
	var b: String = g.path[0]
	# Most roads on most days: no snow lying and no storm at either end, nothing shut by snow: as usual.
	if _calm.is_empty():
		_calm_now()
	if _calm.get(w.map.region_of(a), false) and _calm.get(w.map.region_of(b), false) and s.weather.closed.is_empty():
		return 1.0
	var key := a + ">" + b
	if _pace.has(key):
		return _pace[key]
	var v := 1.0
	var lk := ""
	var kind := "road"
	for l: Dictionary in w.map._adj.get(a, []):
		if l.to == b:
			lk = l.key
			kind = str(l.by)
			break
	if _cfg().get("ignore_by", []).has(kind):
		v = 1.0   # magic roads: no weather
	elif s.weather.closed.has(lk):
		v = 0.0
	else:
		var ra := at(a)
		var rb := at(b)
		var depth := maxf(depth_at(a), depth_at(b))
		if kind != "sea":
			v = 1.0 / (1.0 + depth * _f("slow_per_cm", 0.01))
		if ra.get("storm", false) or rb.get("storm", false):
			var sp: Dictionary = _cfg().get("storm_pace", { "default": 0.5, "sea": 0.0 })
			v *= float(sp.get(kind, sp.get("default", 0.5)))
	_pace[key] = v
	return v


## How well a crop grows here this season (1 = as usual): warmth over the growing months, less after a flood.
## Called for every market and good every day: worked out once a day per region.
var _crops := {}
var _yield := {}
var _yield_day := -1


func yield_of(place: String, good: String) -> float:
	if not on():
		return 1.0
	if _crops.is_empty():
		for c: String in _cfg().get("crops", []):
			_crops[c] = true
		_crops["__set"] = false
	if not _crops.get(good, false):
		return 1.0
	if _yield_day != w.day():
		_yield_day = w.day()
		_yield.clear()
	var r := w.map.region_of(place)
	if _yield.has(r):
		return _yield[r]
	var wx: Dictionary = s.weather
	var v := 1.0
	if _cfg().get("grow_months", [4, 5, 6, 7, 8, 9]).has(int(_month()[0]) + 1):
		v += float(wx.warm30.get(r, 0.0)) * _f("yield_per_deg", 0.04)
	if int(wx.flood.get(r, -1)) >= w.day():
		v *= 1.0 - _f("flood_harm", 0.4)
	var lim: Array = _cfg().get("yield", [0.6, 1.2])
	_yield[r] = clampf(v, float(lim[0]), float(lim[1]))
	return _yield[r]
