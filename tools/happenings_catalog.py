#!/usr/bin/env python3
"""500 world happenings for the random continent (worlds/continent), read by tools/make_continent.py.

Owner, 2026-12-08: about 500 things that can happen in the world as a starting point: festivals, births, deaths,
parties, harvests, production, disasters, accidents, natural events, fires, crime, markets, politics, monsters, and
chains where one thing leads to another. The schema is the header of addons/auto_life_world/life_happenings.gd.
All texts are PLACEHOLDER (the owner writes the real words later); all numbers PROPOSED.

Rates: a random happening's `rate` below is how often it comes to one town in a year (in its season, if it has one;
per unit of town size with by_size). Tiers: COMMON 0.06, UNCOMMON 0.025, RARE 0.008, VERY_RARE 0.002. A seasonal
happening's per_year is raised so the yearly figure stays true (the engine only rolls it on its season's days).

    python3 tools/happenings_catalog.py      checks the catalog and prints counts and the per-year sum
"""

COMMON, UNCOMMON, RARE, VERY_RARE = 0.06, 0.025, 0.008, 0.002
SEASON_DAYS = {"winter": 90, "spring": 92, "summer": 92, "autumn": 91}

HAPPENINGS = []
CATEGORY = {}            # id -> category (for the counts; not written into the world)
_cat = ""

# New feat kinds and epithets the catalog uses (also added by hand to make_continent.py's renown "feats").
NEW_FEATS = {"freed_the_captives": 3, "saved_from_fire": 2, "won_the_duel": 1, "won_the_contest": 1, "hunted_the_beast": 2,
             "caught_the_outlaw": 1, "beat_off_raiders": 1, "masterwork_blade": 2}


def category(name):
    global _cat
    _cat = name


def _add(h):
    HAPPENINGS.append(h)
    CATEGORY[h["id"]] = _cat
    return h


def _text(words):
    return "PLACEHOLDER %s %%s" % words


def _opts(h, effects=None, where=None, requires=None, subject=None, then=None, spread=None, major=False):
    if effects:
        h["effects"] = effects
    if where:
        h["where"] = where
    if requires:
        h["requires"] = requires
    if subject:
        h["subject"] = subject
    if then:
        h["then"] = [{"id": t[0], "chance": t[1], "days": t[2]} for t in then]
    if spread:
        h["spread"] = {"chance": spread[0], "reach": spread[1]}
    if major:
        h["major"] = True
    return h


def fest(id, date, words, effects, where=None, **kw):
    """A dated festival or holy day (every year)."""
    return _add(_opts({"id": id, "text": _text(words), "date": date}, effects, where, **kw))


def rnd(id, rate, words, effects, seasons=None, by_size=False, **kw):
    """A random happening: `rate` a year per town (in its season)."""
    per_year = rate
    if seasons:
        per_year = rate * 365.0 / sum(SEASON_DAYS[s] for s in seasons)
    h = {"id": id, "text": _text(words), "per_year": round(per_year, 4)}
    if by_size:
        h["by_size"] = True
    if seasons:
        h["seasons"] = list(seasons)
    return _add(_opts(h, effects, **kw))


def on(id, event, words, effects=None, where_event=None, chance=1.0, **kw):
    """Comes when an engine event happens at a place (the event's agent or winner is the subject)."""
    o = {"event": event}
    if where_event:
        o["where"] = where_event
    if chance < 1.0:
        o["chance"] = chance
    return _add(_opts({"id": id, "text": _text(words), "on": o}, effects, **kw))


def after(id, what, words, effects=None, chance=1.0, **kw):
    """Comes after another happening at the same place (on: happening with what)."""
    return on(id, "happening", words, effects, {"what": what}, chance, **kw)


def follow(id, words, effects=None, **kw):
    """Only comes as a follow-up ("then") of another happening."""
    return _add(_opts({"id": id, "text": _text(words)}, effects, **kw))


def cheer(u=-0.03, h=0.02, who="*"):
    return {"unrest": u, "happy": {who: h}}


def gloom(u=0.03, h=-0.02, who="*"):
    return {"unrest": u, "happy": {who: h}}


BIG = {"min_size": 2}
CAPITALS = {"capitals": True}
VILLAGES = {"kinds": ["village"]}
COAST = {"coast": True}
NEAR_LAIR = {"lair_within": 0.5}
AT_WAR = {"at_war": True}
FIGHTERS = ["knight", "soldier", "mercenary", "adventurer", "sellsword"]
FOLK = ["commoner", "soldier", "knight", "adventurer"]

# --- Seasonal festivals and holy days (dated: 17 dates here + 5 in make_continent.py = 22 a year) -----------------------
category("festivals")
fest("new_year_court", "01-01", "the new year court at", {"treasury": -30, "unrest": -0.05, "happy": {"knight": 0.05}}, CAPITALS)
fest("twelfth_night", "01-06", "twelfth night revels in", cheer(-0.03, 0.03), {"min_size": 2.5})
fest("candle_feast", "02-02", "the candle feast in", {"unrest": -0.02, "happy": {"clergy": 0.05}}, {"min_size": 1.5})
fest("carnival", "02-20", "the carnival before the fast in", {"unrest": -0.06, "stock": {"ale": 0.8, "wine": 0.9}, "happy": {"burgher": 0.04}}, {"min_size": 2.5})
fest("rent_day", "03-25", "rent day in", {"treasury": 25, "happy": {"peasant": -0.03}}, {"min_size": 1})
fest("spring_procession", "04-10", "the spring procession through", {"unrest": -0.03, "happy": {"clergy": 0.04, "peasant": 0.02}}, BIG)
fest("may_day", "05-01", "may day dances in", cheer(-0.04, 0.04, "peasant"), VILLAGES)
fest("sheep_shearing", "05-20", "the sheep shearing at", {"produce": {"wool": 10}, "happy": {"peasant": 0.03}}, {"kinds": ["village"], "max_size": 1.2})
fest("blessing_of_boats", "06-29", "the blessing of the boats at", {"unrest": -0.03, "produce": {"fish": 5}, "happy": {"clergy": 0.03}}, COAST)
fest("hiring_fair", "07-25", "the hiring fair at", {"treasury": 15, "happy": {"peasant": 0.03}}, {"min_size": 1.5})
fest("loaf_mass", "08-01", "the first loaf feast in", cheer(-0.03, 0.03, "peasant"), VILLAGES)
fest("great_pilgrimage", "08-15", "the great pilgrimage to", {"treasury": 40, "happy": {"clergy": 0.06}, "unrest": -0.03}, CAPITALS, major=True)
fest("horse_fair", "09-08", "the horse fair at", {"produce": {"horses": 10}, "treasury": 30, "happy": {"knight": 0.03}}, {"min_size": 2.5})
fest("hallows_eve", "10-31", "hallows eve fires in", {"unrest": 0.01, "happy": {"hedge_mage": 0.04, "clergy": -0.02}})
fest("all_saints", "11-01", "the feast of all saints in", {"unrest": -0.02, "happy": {"clergy": 0.05}}, BIG)
fest("martinmas_slaughter", "11-11", "the winter slaughter and feast in", {"unrest": -0.04, "happy": {"peasant": 0.04}, "stock": {"salt": 0.85}}, {"min_size": 1})
fest("childrens_saint", "12-06", "the children's saint day in", cheer(-0.02, 0.02), {"min_size": 2, "coast": True})

# Random local feasts and holy days.
rnd("saints_day", COMMON, "the town saint's day in", cheer(-0.04, 0.03))
rnd("players_arrive", UNCOMMON, "travelling players perform in", cheer(-0.03, 0.03, "burgher"), where=BIG)
rnd("relic_procession", RARE, "a relic procession through", {"unrest": -0.04, "happy": {"clergy": 0.05}}, where=BIG)
rnd("small_joust", RARE, "a small joust at", {"treasury": -20, "unrest": -0.03,
    "fame": {"amount": 1.5, "roles": ["knight", "soldier"], "feat": "won_the_tourney"}}, where={"min_size": 2})
rnd("archery_contest", UNCOMMON, "an archery contest at", {"unrest": -0.02, "fame": {"amount": 1, "roles": FOLK, "feat": "won_the_contest"}},
    seasons=["spring", "summer"])
rnd("wrestling_match", UNCOMMON, "a wrestling match at", {"unrest": -0.01, "fame": {"amount": 0.5, "roles": FOLK, "feat": "won_the_contest"}},
    seasons=["summer"], where=VILLAGES)
rnd("harvest_dance", COMMON, "a harvest dance in", cheer(-0.03, 0.03, "peasant"), seasons=["autumn"], where=VILLAGES)
rnd("guild_feast", UNCOMMON, "a guild feast in", cheer(-0.02, 0.04, "burgher"), where=BIG)
rnd("bishop_visits", RARE, "the bishop visits", {"treasury": -15, "happy": {"clergy": 0.06}, "unrest": -0.02})
rnd("church_consecrated", VERY_RARE, "a new church is consecrated in", {"treasury": -40, "happy": {"clergy": 0.1, "peasant": 0.03}}, major=True)
rnd("charter_day", RARE, "the old charter is read out in", cheer(-0.03, 0.03, "burgher"), where={"min_size": 2.5})
rnd("mystery_play", RARE, "a mystery play is staged in", {"unrest": -0.03, "happy": {"clergy": 0.03, "burgher": 0.03}}, where={"min_size": 2.5})
rnd("minstrels_come", UNCOMMON, "minstrels come to", cheer(-0.02, 0.02))
rnd("bear_baiting", RARE, "a bear baiting in", {"unrest": -0.01, "happy": {"peasant": 0.02, "clergy": -0.02}}, where=BIG)
rnd("feast_of_fools", RARE, "the feast of fools in", {"unrest": -0.04, "happy": {"peasant": 0.04, "clergy": -0.03}}, seasons=["winter"])
rnd("well_dressing", UNCOMMON, "the wells are dressed in flowers in", cheer(-0.02, 0.02, "peasant"), seasons=["spring"], where=VILLAGES)

# --- Social life: weddings, births, funerals, feasts, duels, feuds -----------------------------------------------------
category("social")
rnd("peasant_wedding", COMMON, "a village wedding in", cheer(-0.02, 0.02, "peasant"), where=VILLAGES)
rnd("burgher_wedding", UNCOMMON, "a rich burgher's wedding in", {"treasury": 10, "happy": {"burgher": 0.04}}, where=BIG)
rnd("knightly_wedding", RARE, "a knightly wedding in", {"unrest": -0.03, "happy": {"knight": 0.05}}, where={"min_size": 1.5})
rnd("elopement", RARE, "a scandalous elopement from", {"unrest": 0.01, "happy": {"burgher": -0.02}})
rnd("double_wedding", RARE, "a double wedding in", cheer(-0.03, 0.03))
rnd("wedding_brawl", RARE, "a wedding ends in a brawl in", {"unrest": 0.03})
rnd("dowry_quarrel", RARE, "a quarrel over a dowry in", {"unrest": 0.02, "happy": {"burgher": -0.02}})
rnd("twins_born", UNCOMMON, "twins are born in", cheer(-0.01, 0.02))
rnd("triplets_born", VERY_RARE, "triplets are born in", {"pop": 1.002, "unrest": -0.02, "happy": {"*": 0.03}})
rnd("many_christenings", UNCOMMON, "a year of many christenings in", {"pop": 1.01, "happy": {"*": 0.02}}, seasons=["spring"])
rnd("heir_born", RARE, "an heir is born to the lord at", {"unrest": -0.06, "treasury": -20, "happy": {"*": 0.04}}, where=CAPITALS, major=True)
rnd("famous_midwife", RARE, "a famous midwife settles in", {"pop": 1.005, "happy": {"peasant": 0.03}})
rnd("foundling", UNCOMMON, "a foundling is left at the church in", {"happy": {"clergy": 0.01}})
rnd("elder_funeral", COMMON, "a village elder is buried in", gloom(0.0, -0.02, "peasant"), where=VILLAGES)
rnd("burgher_funeral", UNCOMMON, "a rich burgher's funeral in", {"treasury": 10, "happy": {"burgher": -0.02, "clergy": 0.02}}, where=BIG)
rnd("great_funeral", VERY_RARE, "a great funeral in", {"treasury": -40, "unrest": 0.03, "happy": {"*": -0.03}}, where=CAPITALS, major=True)
rnd("beloved_priest_dies", RARE, "the beloved old priest dies in", {"happy": {"clergy": -0.06, "peasant": -0.03}, "unrest": 0.02})
rnd("lords_feast", UNCOMMON, "the lord holds a feast at", {"treasury": -25, "unrest": -0.04, "happy": {"knight": 0.04}}, where=CAPITALS)
rnd("neighbours_feast", COMMON, "neighbours feast together in", cheer(-0.02, 0.02))
rnd("returning_son", RARE, "a long-lost son returns to", cheer(-0.01, 0.02))
rnd("christening_feast", UNCOMMON, "a great christening feast in", {"unrest": -0.02, "stock": {"ale": 0.9}})
rnd("knights_duel", RARE, "two knights duel at", {"unrest": 0.01, "fame": {"amount": 1.5, "roles": ["knight", "soldier"], "feat": "won_the_duel"}},
    where={"min_size": 1.5})
rnd("duel_at_dawn", RARE, "a duel at dawn outside", {"fame": {"amount": 1, "roles": FIGHTERS, "feat": "won_the_duel"}})
rnd("duel_to_the_death", VERY_RARE, "a duel to the death at", {"kill": 1, "unrest": 0.02, "fame": {"amount": 2, "roles": FIGHTERS, "feat": "won_the_duel"}})
rnd("judicial_combat", VERY_RARE, "a trial by combat at", {"unrest": -0.02, "fame": {"amount": 2, "roles": FIGHTERS, "feat": "won_the_duel"}}, where=BIG)
rnd("family_feud", UNCOMMON, "two families feud in", {"unrest": 0.04, "happy": {"*": -0.01}})
rnd("feud_ends", UNCOMMON, "an old feud is settled in", {"unrest": -0.04, "happy": {"*": 0.02}})
rnd("blood_feud", VERY_RARE, "a blood feud claims a life in", {"kill": 1, "unrest": 0.06})
rnd("boundary_quarrel", COMMON, "neighbours quarrel over a boundary stone in", {"unrest": 0.01}, where=VILLAGES)
rnd("guild_rivalry", UNCOMMON, "two guilds quarrel in", {"unrest": 0.03, "happy": {"burgher": -0.02}}, where=BIG)
rnd("tavern_brawl", COMMON, "a tavern brawl in", {"unrest": 0.01, "stock": {"ale": 0.95}})
rnd("village_scandal", UNCOMMON, "a scandal sets tongues wagging in", {"unrest": 0.01})
rnd("court_scandal", RARE, "a scandal at court in", {"unrest": 0.04, "happy": {"knight": -0.03}}, where=CAPITALS)
rnd("pilgrims_return", UNCOMMON, "pilgrims come home to", {"happy": {"clergy": 0.03, "peasant": 0.01}})
rnd("lost_heir_returns", VERY_RARE, "a lost heir turns up in", {"unrest": 0.05, "happy": {"knight": -0.02}}, where=BIG)
rnd("settlers_arrive", UNCOMMON, "new settlers arrive in", {"pop": 1.01, "unrest": 0.01})
rnd("young_leave", UNCOMMON, "the young leave for the towns from", {"pop": 0.99, "happy": {"peasant": -0.01}}, where=VILLAGES)
rnd("craftsmen_settle", UNCOMMON, "craftsmen settle in", {"pop": 1.01, "happy": {"burgher": 0.02}}, where=BIG)

# --- Crime -------------------------------------------------------------------------------------------------------------
category("crime")
rnd("pickpockets", COMMON, "pickpockets work the crowds in", {"unrest": 0.01, "happy": {"burgher": -0.01}}, where=BIG)
rnd("burglary", UNCOMMON, "a house is burgled in", {"unrest": 0.02, "happy": {"burgher": -0.02}})
rnd("horse_theft", UNCOMMON, "horses are stolen from", {"stock": {"horses": 0.9}, "unrest": 0.02})
rnd("cattle_rustling", UNCOMMON, "cattle are rustled from", {"unrest": 0.02, "happy": {"peasant": -0.02}}, where=VILLAGES)
rnd("highway_robbery", UNCOMMON, "travellers are robbed on the road near", {"unrest": 0.02, "stock": {"cloth": 0.95, "spices": 0.95}})
rnd("poaching", COMMON, "poachers are caught near", {"unrest": 0.01, "happy": {"knight": -0.01}}, where=VILLAGES)
rnd("smugglers", UNCOMMON, "smugglers land goods at", {"treasury": -10, "stock": {"salt": 1.1, "wine": 1.1}}, where=COAST)
rnd("false_coin", RARE, "false coin turns up in", {"treasury": -25, "unrest": 0.03, "happy": {"burgher": -0.03}}, where=BIG)
rnd("forged_letters", RARE, "forged letters are found in", {"unrest": 0.02}, where=BIG)
rnd("arson", RARE, "a barn is set alight in", {"stock": {"grain": 0.9, "timber": 0.9}, "unrest": 0.04})
rnd("kidnapping", RARE, "a child is kidnapped from", {"unrest": 0.04, "happy": {"*": -0.02}})
rnd("ransom_paid", RARE, "a ransom is paid in", {"treasury": -30, "unrest": 0.02})
rnd("extortion_ring", RARE, "an extortion ring squeezes", {"unrest": 0.04, "happy": {"burgher": -0.04}}, where=BIG)
rnd("gang_war", RARE, "gangs fight in the streets of", {"unrest": 0.06, "guards": 0.97}, where={"min_size": 2.5})
rnd("jailbreak", RARE, "prisoners break out of the gaol in", {"unrest": 0.03, "guards": 0.97}, where=BIG)
rnd("public_hanging", UNCOMMON, "a hanging draws a crowd in", {"unrest": -0.01})
rnd("thief_caught", UNCOMMON, "a notorious thief is caught in", {"unrest": -0.02, "fame": {"amount": 0.5, "roles": FOLK, "feat": "caught_the_outlaw"}})
rnd("reeve_embezzles", RARE, "the reeve is caught stealing in", {"treasury": -30, "unrest": 0.03})
rnd("tax_collector_robbed", RARE, "the tax collector is robbed near", {"treasury": -40, "unrest": 0.01})
rnd("church_robbed", RARE, "the church plate is stolen in", {"happy": {"clergy": -0.05}, "unrest": 0.02})
rnd("grave_robbers", RARE, "grave robbers dig in", {"unrest": 0.02, "happy": {"clergy": -0.03}})
rnd("fence_caught", UNCOMMON, "a fence of stolen goods is caught in", {"unrest": -0.01, "stock": {"cloth": 1.05}}, where=BIG)
rnd("brigands_about", UNCOMMON, "brigands haunt the roads around", {"unrest": 0.03, "stock": {"*": 0.97}}, requires={"unrest_above": 0.4})
rnd("looting_riot", RARE, "a mob loots the market of", {"unrest": 0.06, "stock": {"*": 0.85}, "guards": 0.95}, requires={"unrest_above": 0.6})
rnd("false_weights", UNCOMMON, "a merchant's false weights are found in", {"unrest": 0.01, "happy": {"burgher": -0.01}}, where=BIG)
rnd("bribery_scandal", RARE, "the bailiff is bribed in", {"unrest": 0.03, "treasury": -10})
rnd("alley_murder", RARE, "a body is found in an alley in", {"kill": 1, "unrest": 0.04}, where={"min_size": 2.5})
rnd("poisoning", VERY_RARE, "a poisoning in", {"kill": 1, "unrest": 0.04})
rnd("cutpurse_gang", UNCOMMON, "a gang of cutpurses works", {"unrest": 0.02}, where={"min_size": 2.5})
rnd("wreckers", RARE, "wreckers lure a ship onto the rocks near", {"stock": {"spices": 1.1, "wine": 1.1}, "unrest": 0.02}, where=COAST)
rnd("pirates_raid", RARE, "pirates raid the boats of", {"stock": {"fish": 0.8, "salt": 0.9}, "unrest": 0.04, "treasury": -20}, where=COAST)
rnd("outlaw_hanged", UNCOMMON, "an outlaw is hanged at", {"unrest": -0.02, "happy": {"lance": -0.02}})
rnd("sanctuary_seekers", UNCOMMON, "a fugitive claims sanctuary in", {"happy": {"clergy": 0.01}, "unrest": 0.01})
rnd("witch_accused", UNCOMMON, "a woman is accused of witchcraft in", {"unrest": 0.03, "happy": {"hedge_mage": -0.05}}, requires={"has_law": "witch_hunt"})
rnd("debtors_flee", UNCOMMON, "debtors flee by night from", {"treasury": -10, "happy": {"burgher": -0.02}})

# --- Markets and trade (a glut and a shortage of each good, then guilds, routes and prices) -----------------------------
category("markets")
TRADE_GOODS = [("grain", None), ("fish", COAST), ("salt", None), ("timber", None), ("iron", None), ("wool", None), ("cloth", BIG),
               ("ale", None), ("wine", None), ("tools", BIG), ("weapons", BIG), ("horses", None), ("spices", BIG)]
for _g, _where in TRADE_GOODS:
    rnd("glut_of_" + _g, UNCOMMON, "a glut of %s in" % _g.replace("_", " "), {"produce": {_g: 12}, "happy": {"burgher": -0.01}}, where=_where)
    rnd("shortage_of_" + _g, UNCOMMON, "a shortage of %s in" % _g.replace("_", " "), {"stock": {_g: 0.65}, "unrest": 0.01}, where=_where)
rnd("weavers_strike", RARE, "the weavers strike in", {"stock": {"cloth": 0.7}, "unrest": 0.04, "happy": {"burgher": -0.03}}, where={"min_size": 2.5})
rnd("smiths_strike", RARE, "the smiths down tools in", {"stock": {"tools": 0.7, "weapons": 0.8}, "unrest": 0.03}, where={"min_size": 2.5})
rnd("carters_strike", RARE, "the carters refuse the roads from", {"stock": {"*": 0.92}, "unrest": 0.03}, where=BIG)
rnd("new_trade_route", RARE, "a new trade route opens to", {"treasury": 30, "happy": {"burgher": 0.05}}, where=BIG)
rnd("foreign_merchants", UNCOMMON, "foreign merchants come to", {"produce": {"spices": 8, "cloth": 5}, "treasury": 10}, where=BIG)
rnd("caravan_arrives", UNCOMMON, "a rich caravan reaches", {"produce": {"spices": 5, "wine": 5, "cloth": 5}, "happy": {"burgher": 0.02}})
rnd("caravan_lost", RARE, "a caravan is lost on the road to", {"stock": {"spices": 0.8, "cloth": 0.9}, "unrest": 0.02})
rnd("market_brawl", UNCOMMON, "a brawl breaks out on market day in", {"unrest": 0.02}, where={"min_size": 1})
rnd("fair_booms", UNCOMMON, "the fair does great trade in", {"treasury": 25, "happy": {"burgher": 0.03}}, where=BIG, seasons=["summer", "autumn"])
rnd("toll_quarrel", UNCOMMON, "merchants quarrel over tolls at", {"treasury": 10, "happy": {"burgher": -0.02}})
rnd("merchant_bankrupt", RARE, "a great merchant goes bankrupt in", {"unrest": 0.03, "happy": {"burgher": -0.04}, "treasury": -10}, where=BIG)
rnd("moneylender_flees", RARE, "the moneylender flees", {"treasury": -15, "happy": {"burgher": -0.02}}, where=BIG)
rnd("coin_debased", VERY_RARE, "the coin is debased in", {"treasury": 60, "unrest": 0.05, "happy": {"burgher": -0.05}}, where=CAPITALS, major=True)
rnd("price_gougers", UNCOMMON, "grain dealers gouge the poor in", {"unrest": 0.05, "happy": {"peasant": -0.03}}, requires={"staple_above": 1.4})
rnd("bread_dole", UNCOMMON, "the lord gives out bread in", {"treasury": -30, "unrest": -0.06, "happy": {"peasant": 0.04}}, requires={"staple_above": 1.5})
rnd("hoarders_exposed", UNCOMMON, "grain hoarders are exposed in", {"produce": {"grain": 6}, "unrest": -0.02}, requires={"staple_above": 1.3})
rnd("spice_ship", RARE, "a spice ship docks at", {"produce": {"spices": 15}, "treasury": 15}, where=COAST)
rnd("salt_barges", UNCOMMON, "salt barges arrive at", {"produce": {"salt": 10}}, where=COAST)
rnd("wine_fleet", RARE, "the wine fleet reaches", {"produce": {"wine": 15}, "happy": {"burgher": 0.02}}, where=COAST, seasons=["autumn", "winter"])
rnd("new_market_hall", VERY_RARE, "a new market hall opens in", {"treasury": -30, "happy": {"burgher": 0.06}}, where=BIG)
rnd("peddlers_come", COMMON, "peddlers come through", {"produce": {"cloth": 2, "herbs": 2}}, where=VILLAGES)

# --- Production: rich veins, good batches, workshop fires ----------------------------------------------------------------
category("production")
rnd("rich_iron_vein", RARE, "a rich vein of iron is struck near", {"produce": {"iron": 30}, "treasury": 20, "happy": {"burgher": 0.02}})
rnd("silver_find", VERY_RARE, "silver is found in the hills near", {"treasury": 80, "unrest": 0.02}, major=True)
rnd("new_salt_pans", RARE, "new salt pans are dug at", {"produce": {"salt": 20}}, where=COAST)
rnd("great_felling", UNCOMMON, "a great felling of timber near", {"produce": {"timber": 15}}, seasons=["winter"])
rnd("charcoal_burners", UNCOMMON, "the charcoal burners have a good year near", {"produce": {"charcoal": 15}})
rnd("master_smith_arrives", RARE, "a master smith settles in", {"produce": {"tools": 10, "weapons": 8}, "happy": {"burgher": 0.02}}, where=BIG)
rnd("workshop_fire", UNCOMMON, "a workshop burns in", {"stock": {"tools": 0.85, "cloth": 0.85}, "unrest": 0.02}, where=BIG)
rnd("new_mill", RARE, "a new mill is built in", {"produce": {"grain": 10}, "treasury": -15, "happy": {"peasant": 0.02}})
rnd("mill_breaks", UNCOMMON, "the mill wheel breaks in", {"stock": {"grain": 0.92}, "unrest": 0.01})
rnd("new_looms", RARE, "new looms are set up in", {"produce": {"cloth": 15}, "happy": {"burgher": 0.02}}, where=BIG)
rnd("good_brew", UNCOMMON, "the brewers have a fine batch in", {"produce": {"ale": 10}, "unrest": -0.01})
rnd("sour_ale", UNCOMMON, "the ale goes sour in", {"stock": {"ale": 0.6}, "unrest": 0.01})
rnd("great_vintage", UNCOMMON, "a great vintage near", {"produce": {"wine": 20}, "happy": {"*": 0.01}}, seasons=["autumn"])
rnd("sour_vintage", UNCOMMON, "a sour vintage near", {"stock": {"wine": 0.7}}, seasons=["autumn"])
rnd("fine_wool_clip", UNCOMMON, "a fine wool clip near", {"produce": {"wool": 15}}, seasons=["spring"], where=VILLAGES)
rnd("sheep_scab", RARE, "scab runs through the flocks near", {"stock": {"wool": 0.6}, "happy": {"peasant": -0.02}}, spread=(0.2, 0.4))
rnd("fine_foals", UNCOMMON, "the mares foal well near", {"produce": {"horses": 10}}, seasons=["spring"])
rnd("herb_gardens_bloom", UNCOMMON, "the herb gardens bloom in", {"produce": {"herbs": 12}, "happy": {"hedge_mage": 0.02}}, seasons=["summer"])
rnd("armour_order", RARE, "the armourers fill a great order in", {"produce": {"armor": 12}, "treasury": 10}, where=BIG)
rnd("tannery_stink", UNCOMMON, "the tannery stink angers", {"happy": {"burgher": -0.02}}, where=BIG)
rnd("quarry_opens", RARE, "a new quarry opens near", {"treasury": 20, "happy": {"peasant": 0.01}})
rnd("mine_flooded", RARE, "the mine floods near", {"stock": {"iron": 0.6}, "unrest": 0.02})
rnd("kiln_collapse", RARE, "a kiln falls in at", {"stock": {"charcoal": 0.8}})
rnd("rope_walk", RARE, "a new rope walk opens at", {"treasury": 10, "happy": {"burgher": 0.01}}, where=COAST)
rnd("shipwrights_busy", UNCOMMON, "the shipwrights are busy at", {"stock": {"timber": 0.85}, "treasury": 10}, where=COAST)
rnd("dyers_new_colour", RARE, "the dyers find a new colour in", {"produce": {"cloth": 8}, "treasury": 15}, where=BIG)
rnd("forge_burns_out", UNCOMMON, "a forge burns out in", {"stock": {"tools": 0.9, "weapons": 0.9}})
rnd("bellfounder_casts", VERY_RARE, "a great bell is cast in", {"treasury": -20, "happy": {"clergy": 0.05}, "unrest": -0.02}, where=BIG)
rnd("fishing_fleet_haul", UNCOMMON, "the fishing fleet brings a record haul to", {"produce": {"fish": 15}}, where=COAST)
rnd("smiths_rivalry", RARE, "two smiths compete for a lord's favour in", {"produce": {"weapons": 6}, "happy": {"knight": 0.02}}, where=BIG)

# --- Farming and weather ------------------------------------------------------------------------------------------------
category("weather")
rnd("late_frost", UNCOMMON, "a late frost bites the fields of", {"stock": {"grain": 0.9, "wine": 0.9}, "happy": {"peasant": -0.03}}, seasons=["spring"],
    spread=(0.25, 0.4))
rnd("hailstorm", UNCOMMON, "hail flattens the crops of", {"stock": {"grain": 0.85}, "happy": {"peasant": -0.03}, "unrest": 0.02}, seasons=["summer"])
rnd("locusts", VERY_RARE, "locusts descend on", {"stock": {"grain": 0.55, "herbs": 0.6}, "unrest": 0.08, "happy": {"peasant": -0.06}}, seasons=["summer"],
    spread=(0.3, 0.4), major=True)
rnd("endless_rain", UNCOMMON, "rain without end rots the fields of", {"stock": {"grain": 0.88}, "unrest": 0.02}, seasons=["summer"], spread=(0.25, 0.4))
rnd("dry_spring", UNCOMMON, "a dry spring parches", {"stock": {"grain": 0.92}, "happy": {"peasant": -0.02}}, seasons=["spring"], spread=(0.25, 0.4))
rnd("heatwave", UNCOMMON, "a heatwave bakes", {"stock": {"ale": 0.85, "fish": 0.9}, "unrest": 0.02}, seasons=["summer"], spread=(0.25, 0.4))
rnd("harsh_winter", UNCOMMON, "a harsh winter grips", {"stock": {"grain": 0.9, "charcoal": 0.8, "timber": 0.85}, "pop": 0.997, "unrest": 0.03},
    seasons=["winter"], spread=(0.3, 0.4))
rnd("deep_snow", UNCOMMON, "deep snow cuts off", {"stock": {"*": 0.95}, "unrest": 0.01}, seasons=["winter"])
rnd("river_freezes", UNCOMMON, "the river freezes at", {"stock": {"fish": 0.8}, "happy": {"peasant": 0.01}}, seasons=["winter"])
rnd("mild_winter", UNCOMMON, "a mild winter eases", cheer(-0.02, 0.02, "peasant"), seasons=["winter"])
rnd("early_spring", UNCOMMON, "spring comes early to", {"produce": {"grain": 5}, "happy": {"peasant": 0.02}}, seasons=["spring"])
rnd("fair_summer", COMMON, "a fair summer warms", {"happy": {"peasant": 0.02}, "unrest": -0.01}, seasons=["summer"])
rnd("orchards_heavy", UNCOMMON, "the orchards hang heavy around", {"produce": {"ale": 5}, "happy": {"peasant": 0.02}}, seasons=["autumn"], where=VILLAGES)
rnd("grain_blight", RARE, "blight rots the grain of", {"stock": {"grain": 0.75}, "unrest": 0.04}, seasons=["summer"], spread=(0.3, 0.5))
rnd("cattle_murrain", RARE, "murrain kills the cattle of", {"stock": {"horses": 0.85}, "happy": {"peasant": -0.04}, "unrest": 0.03}, spread=(0.3, 0.5))
rnd("sheep_rot", RARE, "the sheep rot in the wet fields of", {"stock": {"wool": 0.7}}, seasons=["autumn", "winter"])
rnd("fish_run", UNCOMMON, "the fish run thick off", {"produce": {"fish": 12}}, where=COAST, seasons=["spring", "summer"])
rnd("fish_vanish", RARE, "the fish vanish from the waters of", {"stock": {"fish": 0.6}, "happy": {"peasant": -0.02}}, where=COAST)
rnd("autumn_gales", UNCOMMON, "autumn gales batter", {"stock": {"fish": 0.85, "timber": 0.95}, "unrest": 0.01}, where=COAST, seasons=["autumn"])
rnd("crops_flattened", UNCOMMON, "a gale flattens the crops of", {"stock": {"grain": 0.92}}, seasons=["summer"])
rnd("barn_struck", UNCOMMON, "lightning burns a barn in", {"stock": {"grain": 0.95}}, seasons=["summer"])
rnd("church_struck", RARE, "lightning strikes the church of", {"happy": {"clergy": -0.03}, "unrest": 0.02, "treasury": -10}, seasons=["summer"])
rnd("autumn_fogs", UNCOMMON, "thick fogs settle over", {"unrest": 0.005}, seasons=["autumn"])
rnd("river_floods", UNCOMMON, "the river bursts its banks at", {"stock": {"grain": 0.88}, "unrest": 0.03}, seasons=["spring"], spread=(0.3, 0.4))
rnd("wells_run_dry", RARE, "the wells run dry in", {"unrest": 0.04, "happy": {"*": -0.02}}, seasons=["summer"], requires={"min_size": 1.5})
rnd("bees_swarm", UNCOMMON, "the bees swarm well near", {"produce": {"herbs": 5}, "happy": {"peasant": 0.01}}, seasons=["summer"], where=VILLAGES)
rnd("good_hay", UNCOMMON, "a good hay crop around", {"produce": {"horses": 4}, "happy": {"peasant": 0.01}}, seasons=["summer"])
rnd("poor_hay", UNCOMMON, "a poor hay crop around", {"stock": {"horses": 0.9}}, seasons=["summer"])
rnd("bumper_crop", UNCOMMON, "a bumper crop of grain around", {"produce": {"grain": 25}, "unrest": -0.03}, seasons=["autumn"])
rnd("rye_ergot", RARE, "bad rye sickens the people of", {"stock": {"grain": 0.9}, "unrest": 0.03, "happy": {"peasant": -0.03}}, seasons=["autumn"])
rnd("wolves_at_fold", UNCOMMON, "wolves take the lambs of", {"stock": {"wool": 0.95}, "happy": {"peasant": -0.02}}, seasons=["winter"], where=VILLAGES)
rnd("rains_come_in_time", UNCOMMON, "rain comes just in time for", cheer(-0.02, 0.02, "peasant"), seasons=["summer"])
rnd("storks_return", COMMON, "the storks return to", cheer(-0.01, 0.01, "peasant"), seasons=["spring"])
rnd("ice_storm", RARE, "an ice storm breaks the trees around", {"stock": {"timber": 1.1, "charcoal": 0.9}, "unrest": 0.01}, seasons=["winter"])
rnd("great_frost", VERY_RARE, "the great frost grips", {"stock": {"grain": 0.8, "wine": 0.6, "fish": 0.7}, "pop": 0.99, "unrest": 0.06},
    seasons=["winter"], spread=(0.35, 0.5), major=True)

# --- Disease -------------------------------------------------------------------------------------------------------------
category("disease")
rnd("summer_fever", UNCOMMON, "a summer fever runs through", {"pop": 0.997, "happy": {"*": -0.02}, "unrest": 0.02}, seasons=["summer"], spread=(0.2, 0.3))
rnd("bloody_flux", RARE, "the bloody flux strikes", {"pop": 0.99, "unrest": 0.04, "happy": {"*": -0.03}}, spread=(0.2, 0.3))
rnd("pox", RARE, "the pox comes to", {"pop": 0.992, "unrest": 0.03, "happy": {"*": -0.03}}, spread=(0.25, 0.4))
rnd("sweating_sickness", VERY_RARE, "the sweating sickness strikes", {"pop": 0.97, "kill_chance": 0.03, "unrest": 0.08}, spread=(0.3, 0.5), major=True)
rnd("winter_cough", COMMON, "a winter cough goes round", {"pop": 0.999, "happy": {"*": -0.01}}, seasons=["winter"])
rnd("lepers_seen", RARE, "lepers are seen at the gate of", {"unrest": 0.02, "happy": {"clergy": 0.01}})
rnd("childrens_fever", RARE, "a children's fever runs through", {"pop": 0.995, "happy": {"*": -0.04}}, spread=(0.2, 0.3))
rnd("burning_sickness", RARE, "the burning sickness takes hold in", {"pop": 0.995, "unrest": 0.04, "happy": {"clergy": 0.02}}, seasons=["autumn"])
rnd("great_pestilence", VERY_RARE / 2, "the great pestilence comes to", {"pop": 0.93, "kill_chance": 0.06, "unrest": 0.2, "happy": {"*": -0.08}},
    spread=(0.4, 0.6), major=True)
rnd("physician_arrives", RARE, "a learned physician comes to", {"pop": 1.003, "happy": {"*": 0.02}}, where=BIG)
rnd("plague_doctor", RARE, "a plague doctor passes through", {"unrest": 0.01})
rnd("quarantine", RARE, "the gates are shut for sickness in", {"stock": {"*": 0.92}, "unrest": 0.04}, where=BIG)
rnd("marsh_fever", UNCOMMON, "marsh fever rises in", {"pop": 0.998, "happy": {"peasant": -0.02}}, where=COAST, seasons=["summer"])
rnd("bad_water", UNCOMMON, "bad water sickens", {"pop": 0.998, "unrest": 0.02}, where={"min_size": 2.5})
rnd("healing_spring", VERY_RARE, "a healing spring is found near", {"pop": 1.005, "happy": {"clergy": 0.04, "hedge_mage": 0.04}})
rnd("teeth_rot", UNCOMMON, "the scurvy comes to", {"happy": {"*": -0.01}}, seasons=["winter"], where=COAST)
rnd("dancing_mania", VERY_RARE, "the dancing mania seizes", {"unrest": 0.06, "happy": {"clergy": -0.03}}, where=BIG)
rnd("herbalist_cures", UNCOMMON, "a herbalist cures many in", {"stock": {"herbs": 0.8}, "happy": {"hedge_mage": 0.03, "peasant": 0.02}})

# --- Disasters (rare) ---------------------------------------------------------------------------------------------------
category("disasters")
rnd("great_storm", RARE, "a great storm tears through", {"stock": {"*": 0.9}, "unrest": 0.04}, spread=(0.3, 0.4))
rnd("landslide", RARE, "a landslide buries part of", {"stock": {"timber": 0.9}, "kill_chance": 0.01, "unrest": 0.04})
rnd("sinkhole", VERY_RARE, "the ground opens in", {"stock": {"grain": 0.9}, "unrest": 0.04})
rnd("river_moves", VERY_RARE, "the river changes its course at", {"treasury": -30, "unrest": 0.04, "happy": {"burgher": -0.03}})
rnd("dam_bursts", VERY_RARE, "the millpond dam bursts at", {"stock": {"grain": 0.8}, "kill_chance": 0.01, "unrest": 0.05})
rnd("tidal_surge", VERY_RARE, "a great tide floods", {"stock": {"*": 0.8}, "pop": 0.99, "unrest": 0.08}, where=COAST, spread=(0.3, 0.4), major=True)
rnd("wildfire", RARE, "wildfire races through the woods near", {"stock": {"timber": 0.6, "charcoal": 0.8}, "unrest": 0.04}, seasons=["summer"],
    spread=(0.3, 0.4))
rnd("granary_falls", RARE, "the granary collapses in", {"stock": {"grain": 0.75}, "unrest": 0.04})
rnd("bridge_falls", RARE, "the bridge falls at", {"stock": {"*": 0.95}, "treasury": -25, "kill": 1})
rnd("tower_falls", VERY_RARE, "the church tower falls in", {"happy": {"clergy": -0.06}, "treasury": -30, "kill": 1}, where=BIG)
rnd("wall_breach", VERY_RARE, "a stretch of the town wall collapses at", {"guards": 0.85, "treasury": -40, "unrest": 0.05}, where=BIG)
rnd("mine_collapse", RARE, "the mine falls in near", {"stock": {"iron": 0.7}, "kill_chance": 0.02, "unrest": 0.05})
rnd("fleet_wrecked", VERY_RARE, "the fishing fleet is wrecked off", {"stock": {"fish": 0.4}, "pop": 0.99, "unrest": 0.06}, where=COAST, major=True)
rnd("famine", RARE, "famine stalks", {"pop": 0.97, "unrest": 0.1, "happy": {"*": -0.06}}, requires={"staple_above": 2.0}, major=True)
rnd("quarter_burns", VERY_RARE, "a whole quarter burns in", {"stock": {"*": 0.8}, "kill_chance": 0.02, "unrest": 0.08}, where={"min_size": 2.5}, major=True)
rnd("hurricane", VERY_RARE, "a terrible wind levels", {"stock": {"*": 0.85}, "kill_chance": 0.01, "unrest": 0.06}, where=COAST, spread=(0.3, 0.4), major=True)
rnd("avalanche", VERY_RARE, "an avalanche falls on", {"stock": {"timber": 0.9}, "kill_chance": 0.02, "pop": 0.995}, seasons=["winter"], where=VILLAGES)
rnd("salt_marsh_flood", RARE, "the sea breaks into the salt pans of", {"stock": {"salt": 0.5}}, where=COAST)

# --- Accidents ----------------------------------------------------------------------------------------------------------
category("accidents")
rnd("drowned_in_river", RARE, "someone drowns in the river at", {"kill": 1, "happy": {"*": -0.01}})
rnd("fell_from_horse", RARE, "a rider falls badly at", {"kill": 1})
rnd("crushed_by_cart", VERY_RARE, "a cart crushes a man in", {"kill": 1}, where=BIG)
rnd("scaffold_fall", VERY_RARE, "a mason falls from the scaffold in", {"kill": 1}, where=BIG)
rnd("hunting_accident", VERY_RARE, "a hunting accident near", {"kill": 1, "happy": {"knight": -0.02}})
rnd("tourney_mishap", RARE, "a knight is hurt in the lists at", {"happy": {"knight": -0.02}}, where=CAPITALS)
rnd("cart_overturns", UNCOMMON, "a loaded cart overturns at", {"stock": {"ale": 0.95, "grain": 0.97}})
rnd("boat_capsizes", RARE, "a boat capsizes off", {"kill": 1, "stock": {"fish": 0.95}}, where=COAST)
rnd("roof_falls", UNCOMMON, "a roof falls in at", {"unrest": 0.01})
rnd("child_in_well", RARE, "a child falls down a well in", {"happy": {"*": -0.02}})
rnd("drunken_fall", UNCOMMON, "a drunkard breaks his neck in", {"kill": 1}, seasons=["winter"])
rnd("kicked_by_horse", UNCOMMON, "a groom is kicked by a horse in", {"unrest": 0.0})
rnd("mill_wheel_accident", RARE, "a miller is caught in the wheel at", {"stock": {"grain": 0.97}})
rnd("smithy_burns", UNCOMMON, "a smithy catches fire in", {"stock": {"tools": 0.92}})
rnd("lost_in_snow", RARE, "a traveller is lost in the snow near", {"kill": 1}, seasons=["winter"], where=VILLAGES)
rnd("through_the_ice", RARE, "skaters fall through the ice at", {"happy": {"*": -0.02}}, seasons=["winter"])
rnd("bee_stings", UNCOMMON, "a beekeeper is badly stung in", {}, seasons=["summer"], where=VILLAGES)
rnd("ox_gores", UNCOMMON, "an ox gores a farmhand in", {"happy": {"peasant": -0.01}}, where=VILLAGES)
rnd("ladder_fall", UNCOMMON, "a thatcher falls from a ladder in", {})
rnd("chimney_fire", COMMON, "a chimney fire in", {"unrest": 0.005}, seasons=["winter"])
rnd("stampede_at_fair", RARE, "a stampede at the fair in", {"unrest": 0.03, "happy": {"*": -0.02}}, where=BIG)
rnd("woodcutter_hurt", UNCOMMON, "a woodcutter is hurt by a falling tree near", {"stock": {"timber": 0.98}}, where=VILLAGES)
rnd("cellar_collapse", RARE, "a wine cellar collapses in", {"stock": {"wine": 0.8}}, where=BIG)
rnd("fireworks_mishap", VERY_RARE, "fire arrows set roofs alight in", {"stock": {"cloth": 0.9}, "unrest": 0.02}, where=CAPITALS)
rnd("runaway_horse", UNCOMMON, "a runaway horse tramples the market of", {"stock": {"cloth": 0.98}}, where=BIG)
rnd("tannery_vat", RARE, "a tanner drowns in his vat in", {"kill": 1}, where={"min_size": 2.5})

# --- Politics and law -----------------------------------------------------------------------------------------------------
category("politics")
rnd("new_tax", UNCOMMON, "a new tax is levied on", {"treasury": 40, "unrest": 0.05, "happy": {"burgher": -0.03, "peasant": -0.02}})
rnd("tax_revolt", RARE, "a tax revolt breaks out in", {"treasury": -30, "unrest": 0.08, "guards": 0.95},
    requires={"unrest_above": 0.5}, major=True)
rnd("petition_to_lord", UNCOMMON, "a petition goes to the lord from", {"unrest": -0.02})
rnd("charter_granted", VERY_RARE, "a town charter is granted to", {"treasury": -20, "happy": {"burgher": 0.08}, "unrest": -0.05}, where=BIG, major=True)
rnd("council_elected", RARE, "a new council is chosen in", {"unrest": -0.03, "happy": {"burgher": 0.03}}, where={"min_size": 2.5})
rnd("mayor_dismissed", RARE, "the mayor is thrown out in", {"unrest": 0.03, "happy": {"burgher": -0.02}}, where={"min_size": 2.5})
rnd("lord_visits", UNCOMMON, "the lord visits", {"treasury": -20, "unrest": -0.03, "happy": {"knight": 0.02}})
rnd("royal_progress", RARE, "the royal progress comes to", {"treasury": -50, "unrest": -0.06, "happy": {"*": 0.03}}, where=BIG, major=True)
rnd("envoy_arrives", UNCOMMON, "a foreign envoy arrives at", {"treasury": -10, "happy": {"knight": 0.01}}, where=CAPITALS)
rnd("border_dispute", RARE, "a border dispute flares at", {"unrest": 0.04, "guards": 1.05})
rnd("curfew_enforced", UNCOMMON, "the curfew is enforced hard in", {"unrest": 0.02, "happy": {"burgher": -0.02}}, requires={"has_law": "curfew"})
rnd("levy_called", UNCOMMON, "the levy is called up in", {"pop": 0.995, "guards": 1.1, "happy": {"peasant": -0.04}}, requires={"has_law": "levy", "at_war": True})
rnd("war_tax_gathered", UNCOMMON, "the war tax is gathered in", {"treasury": 40, "unrest": 0.04}, requires={"has_law": "war_tax"})
rnd("tax_relief_thanks", UNCOMMON, "the people thank their lord for tax relief in", {"unrest": -0.04, "happy": {"peasant": 0.03}},
    requires={"has_law": "tax_relief"})
rnd("witch_trial", UNCOMMON, "a witch trial is held in", {"unrest": 0.04, "happy": {"hedge_mage": -0.08, "clergy": 0.02}}, requires={"has_law": "witch_hunt"})
rnd("sanctuary_refugees", UNCOMMON, "hunted folk find sanctuary in", {"pop": 1.003, "happy": {"hedge_mage": 0.04}}, requires={"has_law": "sanctuary"})
rnd("free_company_hanged", RARE, "a free company captain is hanged in", {"unrest": -0.02, "happy": {"lance": -0.06}}, requires={"has_law": "ban_free_companies"})
rnd("free_company_hired", UNCOMMON, "a free company signs on in", {"treasury": -30, "guards": 1.1, "happy": {"lance": 0.05}},
    requires={"has_law": "hire_free_companies"})
rnd("court_intrigue", UNCOMMON, "intrigue swirls at the court of", {"unrest": 0.02, "happy": {"knight": -0.02}}, where=CAPITALS)
rnd("plot_uncovered", RARE, "a plot is uncovered in", {"unrest": 0.04, "guards": 1.05}, where=BIG)
rnd("seditious_songs", UNCOMMON, "seditious songs are sung in", {"unrest": 0.04}, requires={"unrest_above": 0.5})
rnd("bishop_and_lord_quarrel", RARE, "the bishop and the lord quarrel in", {"unrest": 0.03, "happy": {"clergy": -0.03}}, where=BIG)
rnd("guild_charter", RARE, "a guild wins its charter in", {"happy": {"burgher": 0.05}, "treasury": 10}, where=BIG)
rnd("assizes", UNCOMMON, "the judges hold court in", {"unrest": -0.02, "treasury": 10}, where=BIG)
rnd("debts_forgiven", RARE, "the lord forgives old debts in", {"treasury": -20, "unrest": -0.05, "happy": {"peasant": 0.04}})
rnd("unpopular_bailiff", UNCOMMON, "a harsh bailiff is sent to", {"unrest": 0.04, "treasury": 10})
rnd("good_bailiff", UNCOMMON, "a fair bailiff is sent to", {"unrest": -0.04})
rnd("forest_law_enforced", UNCOMMON, "the forest law is enforced around", {"happy": {"peasant": -0.03}, "treasury": 5}, where=VILLAGES)
rnd("market_rights_granted", RARE, "market rights are granted to", {"treasury": 15, "happy": {"burgher": 0.04}}, where={"max_size": 1.5})
rnd("monster_tribute", UNCOMMON, "the monsters take their tribute from", {"stock": {"grain": 0.85}, "unrest": 0.05, "happy": {"*": -0.03}},
    where={"owner_kinds": ["monster"]})
rnd("bandit_tithe", UNCOMMON, "the bandit lords squeeze", {"treasury": -20, "unrest": 0.04}, where={"owner_kinds": ["bandit"]})
rnd("free_city_assembly", UNCOMMON, "the free city assembly meets in", {"unrest": -0.03, "happy": {"burgher": 0.03}}, where={"owner_kinds": ["free"]})
rnd("unrest_speeches", UNCOMMON, "a preacher stirs up the poor of", {"unrest": 0.04, "happy": {"clergy": 0.01}}, requires={"unrest_above": 0.4})
rnd("calm_restored", UNCOMMON, "the elders calm the streets of", {"unrest": -0.06}, requires={"unrest_above": 0.6})

# --- Soldiers and war ------------------------------------------------------------------------------------------------------
category("war")
rnd("deserters", UNCOMMON, "deserters straggle into", {"unrest": 0.03, "guards": 0.97}, requires=AT_WAR)
rnd("veterans_home", UNCOMMON, "veterans come home to", {"pop": 1.003, "happy": {"knight": 0.02}, "unrest": 0.01}, requires={"at_war": False})
rnd("mutiny", RARE, "the garrison mutinies in", {"guards": 0.8, "unrest": 0.08}, requires={"at_war": True, "unrest_above": 0.4}, major=True)
rnd("pay_chest_lost", RARE, "the soldiers' pay chest is lost near", {"treasury": -40, "unrest": 0.03}, requires=AT_WAR)
rnd("recruits_drill", COMMON, "recruits drill in the fields of", {"guards": 1.03, "happy": {"peasant": -0.01}}, requires=AT_WAR)
rnd("camp_fever", RARE, "camp fever spreads among the soldiers at", {"guards": 0.9, "pop": 0.997}, requires=AT_WAR)
rnd("war_widows", UNCOMMON, "war widows mourn in", {"happy": {"*": -0.03}, "unrest": 0.02}, requires=AT_WAR)
rnd("requisition", UNCOMMON, "the army requisitions supplies from", {"stock": {"grain": 0.8, "horses": 0.75}, "unrest": 0.04}, requires=AT_WAR)
rnd("war_profiteers", UNCOMMON, "war profiteers grow fat in", {"produce": {"weapons": 8, "armor": 6}, "treasury": 15, "happy": {"peasant": -0.02}},
    requires=AT_WAR, where=BIG)
rnd("refugees_arrive", UNCOMMON, "refugees from the war crowd into", {"pop": 1.01, "unrest": 0.04, "stock": {"grain": 0.95}}, requires=AT_WAR)
rnd("sentries_doubled", UNCOMMON, "the sentries are doubled at", {"guards": 1.08, "treasury": -10}, requires=AT_WAR)
rnd("spy_caught", RARE, "a spy is caught in", {"unrest": 0.02, "fame": {"amount": 1, "roles": ["soldier", "knight"], "feat": "caught_the_outlaw"}}, requires=AT_WAR)
rnd("false_alarm", UNCOMMON, "a false alarm sets the beacons alight at", {"unrest": 0.02}, requires=AT_WAR)
rnd("soldiers_billeted", UNCOMMON, "soldiers are billeted on the people of", {"guards": 1.05, "happy": {"burgher": -0.03, "peasant": -0.02}}, requires=AT_WAR)
rnd("muster", UNCOMMON, "the muster is held at", {"guards": 1.05, "happy": {"knight": 0.02}}, requires=AT_WAR, where=BIG)
rnd("knight_errant", RARE, "a knight errant rides into", {"fame": {"amount": 1, "roles": ["knight"]}, "happy": {"knight": 0.02}})
rnd("company_offers_service", UNCOMMON, "a free company offers its swords at", {"happy": {"lance": 0.03}}, requires=AT_WAR)
rnd("sellswords_brawl", UNCOMMON, "sellswords brawl in", {"unrest": 0.03, "guards": 0.98, "happy": {"lance": -0.01}})
rnd("wounded_return", UNCOMMON, "the wounded are carried back to", {"happy": {"*": -0.02}}, requires=AT_WAR)
rnd("garrison_reinforced", RARE, "the garrison is reinforced at", {"guards": 1.15, "treasury": -20}, requires=AT_WAR, where=BIG)
rnd("sortie", UNCOMMON, "the defenders sally out from", {"guards": 0.95, "fame": {"amount": 1.5, "roles": FIGHTERS, "feat": "beat_off_raiders"}},
    requires={"besieged": True})
rnd("siege_hunger", COMMON, "hunger grips besieged", {"stock": {"grain": 0.8}, "unrest": 0.05, "happy": {"*": -0.03}}, requires={"besieged": True})
rnd("siege_sickness", UNCOMMON, "sickness spreads in besieged", {"pop": 0.99, "unrest": 0.04}, requires={"besieged": True})
rnd("walls_mended", UNCOMMON, "the walls are mended at night in", {"guards": 1.05}, requires={"besieged": True})
rnd("tunnel_found", RARE, "a siege tunnel is found under", {"guards": 1.05, "fame": {"amount": 1, "roles": ["soldier", "knight"]}}, requires={"besieged": True})
rnd("old_soldier_tales", COMMON, "old soldiers tell war tales in", {"happy": {"knight": 0.01}}, requires={"at_war": False})
rnd("arms_practice", UNCOMMON, "the townsmen practise arms in", {"guards": 1.03}, requires={"at_war": False}, where=BIG)
rnd("horses_seized", RARE, "the army seizes the horses of", {"stock": {"horses": 0.6}, "unrest": 0.03}, requires=AT_WAR)
rnd("war_prayers", UNCOMMON, "prayers for victory in", {"happy": {"clergy": 0.03}, "unrest": -0.01}, requires=AT_WAR)

# --- Monster signs (near a lair) -----------------------------------------------------------------------------------------
category("monsters")
rnd("tracks_seen", COMMON, "huge tracks are seen near", {"unrest": 0.02}, requires=NEAR_LAIR)
rnd("livestock_taken", UNCOMMON, "livestock is taken by night near", {"stock": {"horses": 0.95, "wool": 0.95}, "happy": {"peasant": -0.03}}, requires=NEAR_LAIR)
rnd("woodcutters_vanish", RARE, "woodcutters vanish in the woods near", {"kill": 1, "unrest": 0.04}, requires=NEAR_LAIR)
rnd("howls_at_night", COMMON, "howls in the night frighten", {"unrest": 0.01}, requires=NEAR_LAIR)
rnd("bridge_toll_beast", RARE, "something under the bridge demands a toll at", {"stock": {"*": 0.97}, "unrest": 0.03}, requires=NEAR_LAIR)
rnd("goblin_thieves", UNCOMMON, "small thieves raid the stores of", {"stock": {"grain": 0.92, "ale": 0.9}}, requires=NEAR_LAIR)
rnd("watch_raised", UNCOMMON, "the village watch is raised in", {"guards": 1.08, "unrest": 0.01}, requires=NEAR_LAIR)
rnd("monster_hunters", RARE, "monster hunters come to", {"fame": {"amount": 1.5, "roles": ["adventurer", "mercenary", "knight"], "feat": "hunted_the_beast"}},
    requires=NEAR_LAIR)
rnd("beast_slain", RARE, "a great beast is slain near", {"unrest": -0.04, "fame": {"amount": 2, "roles": FIGHTERS + ["commoner"], "feat": "hunted_the_beast"}},
    requires=NEAR_LAIR)
rnd("frightened_children", UNCOMMON, "children see monsters near", {"unrest": 0.01}, requires=NEAR_LAIR)
rnd("travellers_attacked", UNCOMMON, "travellers are mauled on the road to", {"unrest": 0.03, "stock": {"cloth": 0.95}}, requires=NEAR_LAIR)
rnd("trappers_bounty", UNCOMMON, "trappers claim a bounty at", {"treasury": -10, "fame": {"amount": 0.5, "roles": ["commoner", "adventurer"]}}, requires=NEAR_LAIR)
rnd("wyrm_shadow", VERY_RARE, "a wyrm's shadow passes over", {"unrest": 0.06, "happy": {"*": -0.03}}, major=True)
rnd("scorched_fields", VERY_RARE, "fields are found scorched near", {"stock": {"grain": 0.8}, "unrest": 0.05})
rnd("barrow_lights", RARE, "lights move on the barrows near", {"unrest": 0.02, "happy": {"clergy": -0.02, "hedge_mage": 0.02}})
rnd("restless_dead", VERY_RARE, "the dead do not rest in", {"unrest": 0.05, "happy": {"clergy": -0.04}}, requires=NEAR_LAIR)
rnd("cultists_seen", RARE, "hooded cultists are seen near", {"unrest": 0.03, "happy": {"clergy": -0.02}})
rnd("shepherd_missing", UNCOMMON, "a shepherd goes missing near", {"unrest": 0.02, "stock": {"wool": 0.97}}, requires=NEAR_LAIR, where=VILLAGES)
rnd("wolves_circle", UNCOMMON, "wolves circle the fold at", {"stock": {"wool": 0.96}}, seasons=["winter"], requires=NEAR_LAIR)
rnd("bear_in_orchard", UNCOMMON, "a bear raids the orchards of", {"happy": {"peasant": -0.01}}, seasons=["autumn"], where=VILLAGES)
rnd("bounty_posted", UNCOMMON, "a bounty on monsters is posted in", {"treasury": -15, "happy": {"lance": 0.02}}, requires=NEAR_LAIR)
rnd("bones_found", UNCOMMON, "gnawed bones are found near", {"unrest": 0.02}, requires=NEAR_LAIR)
rnd("caves_rumble", RARE, "the caves rumble near", {"unrest": 0.02}, requires={"lair_within": 0.3})
rnd("beast_on_the_road", UNCOMMON, "a beast blocks the road out of", {"stock": {"*": 0.97}}, requires=NEAR_LAIR)
rnd("monster_ransom", VERY_RARE, "the monsters demand a ransom from", {"treasury": -40, "unrest": 0.05}, requires={"lair_within": 0.3})
rnd("brave_lad_goes", RARE, "a brave lad goes to fight the monsters near", {"fame": {"amount": 1, "roles": ["commoner"], "feat": "hunted_the_beast"}},
    requires=NEAR_LAIR)
rnd("charms_against_beasts", UNCOMMON, "charms against beasts sell well in", {"happy": {"hedge_mage": 0.03}, "produce": {"herbs": 2}}, requires=NEAR_LAIR)
rnd("goblin_market", RARE, "goblins trade strange goods at", {"produce": {"iron": 4, "herbs": 3}, "happy": {"clergy": -0.02}}, requires={"lair_within": 0.4})
rnd("troll_stones", RARE, "boulders are thrown down on", {"stock": {"timber": 0.95}, "unrest": 0.03}, requires={"lair_within": 0.4})

# --- Relics and old places -------------------------------------------------------------------------------------------------
category("relics")
rnd("old_coins_found", UNCOMMON, "old coins are ploughed up near", {"treasury": 15, "happy": {"peasant": 0.02}}, where=VILLAGES)
rnd("barrow_opened", RARE, "an old barrow is opened near", {"treasury": 20, "unrest": 0.03, "happy": {"clergy": -0.02}})
rnd("standing_stone_hums", RARE, "the standing stone hums near", {"happy": {"hedge_mage": 0.04}, "unrest": 0.01})
rnd("ruin_explorers", RARE, "explorers set out for the ruins near", {"fame": {"amount": 1, "roles": ["adventurer"]}})
rnd("relic_pilgrims", UNCOMMON, "pilgrims come to see the relic of", {"treasury": 15, "happy": {"clergy": 0.03}}, where=BIG)
rnd("reliquary_stolen", RARE, "the reliquary is stolen from", {"happy": {"clergy": -0.06}, "unrest": 0.04}, where=BIG)
rnd("old_map_found", RARE, "an old map is found in", {"happy": {"hedge_mage": 0.02}})
rnd("ancient_well", RARE, "an ancient well is found under", {"happy": {"*": 0.01}})
rnd("haunted_tower", RARE, "the old tower is said to be haunted near", {"unrest": 0.01, "happy": {"hedge_mage": 0.01}})
rnd("ghost_sightings", UNCOMMON, "a ghost is seen in", {"unrest": 0.01, "happy": {"clergy": 0.01}})
rnd("buried_sword", VERY_RARE, "an ancient sword is dug up near", {"fame": {"amount": 2, "roles": FIGHTERS}, "happy": {"knight": 0.02}})
rnd("old_road_found", RARE, "an old paved road is found under", {"treasury": 10})
rnd("carved_stones", RARE, "carved stones are found near", {"happy": {"hedge_mage": 0.02, "clergy": -0.01}})
rnd("crypt_opened", RARE, "a sealed crypt is opened in", {"unrest": 0.02, "happy": {"clergy": 0.02}}, where=BIG)
rnd("relic_miracle", VERY_RARE, "the relic works a miracle in", {"unrest": -0.06, "happy": {"clergy": 0.08, "*": 0.03}}, where=BIG, major=True)
rnd("old_battlefield", UNCOMMON, "an old battlefield gives up bones near", {"happy": {"clergy": 0.01}}, where=VILLAGES)
rnd("lost_chapel", RARE, "a lost chapel is found in the woods near", {"happy": {"clergy": 0.04}})
rnd("treasure_seekers", UNCOMMON, "treasure seekers dig around", {"unrest": 0.01, "treasury": 5})

# --- Small omens (only felt by the hedge mages and the clergy) --------------------------------------------------------------
category("omens")
OMENS = [  # id, rate, words, hedge_mage, clergy, unrest
    ("comet_seen", RARE, "a comet hangs over", 0.04, -0.03, 0.03),
    ("eclipse", VERY_RARE, "the sun goes dark over", 0.05, 0.04, 0.04),
    ("two_headed_calf", RARE, "a two-headed calf is born in", 0.03, -0.02, 0.02),
    ("blood_rain", VERY_RARE, "red rain falls on", 0.03, 0.03, 0.04),
    ("strange_lights", UNCOMMON, "strange lights are seen over", 0.03, -0.01, 0.01),
    ("bells_ring_alone", RARE, "the bells ring by themselves in", -0.02, 0.04, 0.02),
    ("weeping_statue", RARE, "a statue weeps in", -0.02, 0.06, -0.01),
    ("white_stag", RARE, "a white stag is seen near", 0.04, 0.02, -0.02),
    ("ravens_gather", UNCOMMON, "ravens gather over", 0.02, -0.01, 0.01),
    ("fish_rain", VERY_RARE, "fish fall from the sky on", 0.03, 0.01, 0.02),
    ("falling_star", UNCOMMON, "a falling star lands near", 0.04, 0.0, 0.0),
    ("northern_lights", RARE, "the sky burns green over", 0.03, 0.02, 0.01),
    ("owls_by_day", UNCOMMON, "owls hunt by day near", 0.02, -0.01, 0.01),
    ("mage_foretells", UNCOMMON, "a hedge mage foretells good times in", 0.04, -0.02, -0.01),
    ("mage_foretells_doom", UNCOMMON, "a hedge mage foretells doom in", 0.02, -0.02, 0.02),
    ("hedge_mage_cure", UNCOMMON, "a hedge mage cures a lord's child in", 0.06, -0.03, -0.01),
    ("hedge_mage_blamed", UNCOMMON, "a hedge mage is blamed for bad luck in", -0.06, 0.02, 0.02),
    ("love_charms", COMMON, "love charms sell well in", 0.03, -0.01, 0.0),
    ("prophetic_dream", UNCOMMON, "a girl dreams of the future in", 0.02, 0.02, 0.01),
    ("holy_spring", RARE, "a holy spring bursts out near", 0.01, 0.06, -0.02),
    ("saint_vision", RARE, "a saint appears to a shepherd near", -0.01, 0.06, -0.01),
    ("milk_sours", COMMON, "all the milk sours at once in", 0.02, 0.0, 0.01),
    ("black_dog", RARE, "a great black dog haunts the lanes of", 0.01, -0.01, 0.02),
    ("crop_circle", RARE, "the grain is found laid down in rings near", 0.04, -0.02, 0.01),
    ("candle_will_not_light", UNCOMMON, "the altar candles will not light in", 0.01, -0.04, 0.01),
]
for _id, _rate, _words, _hm, _cl, _u in OMENS:
    rnd(_id, _rate, _words, {"unrest": _u, "happy": {"hedge_mage": _hm, "clergy": _cl}})

# --- Chains: one thing leads to another ----------------------------------------------------------------------------------------
category("chains")
# The owner's examples: a warlord slain -> a smith forges a blade from the warlord's metal for the slayer -> a victory feast;
# and the captives the warlord held are freed ("saved the princess from the troll king": Troll Warden).
on("warlord_metal_forged", "feat", "a smith forges the warlord's metal into a blade for the slayer at", {"treasury": -10},
   {"feat": "warlord_slain"}, 0.6, subject={"item": "trophy_blade", "feat": "trophy_blade", "fame": 2},
   then=[("victory_feast", 1.0, 10), ("smith_famous", 0.5, 20)])
follow("victory_feast", "a victory feast for the slayer in", {"unrest": -0.06, "treasury": -25, "happy": {"*": 0.04}}, subject={"fame": 2})
follow("smith_famous", "the smith who forged the blade grows famous in", {"produce": {"weapons": 8}, "happy": {"burgher": 0.02}})
on("captives_freed", "feat", "captives held by the warlord come home to", {"unrest": -0.04, "happy": {"*": 0.03}}, {"feat": "warlord_slain"}, 0.5,
   subject={"feat": "freed_the_captives", "fame": 3}, then=[("rescue_wedding", 0.3, 30)])
follow("rescue_wedding", "the rescued maiden weds in", {"unrest": -0.04, "treasury": -15, "happy": {"*": 0.03}}, subject={"fame": 1})
on("blade_masterwork", "feat", "a master smith refines the trophy metal further in", {"treasury": -5}, {"feat": "trophy_blade"}, 0.3,
   subject={"feat": "masterwork_blade", "power": 3, "fame": 1})
on("enemy_armour_reforged", "feat", "a slain captain's armour is reforged for the victor in", {}, {"feat": "commander_kill"}, 0.2,
   subject={"item": "blade", "power": 1})
on("tourney_champion_feted", "happening", "the tourney champion is feted in", {"unrest": -0.02}, {"what": "tourney"},
   subject={"fame": 1}, then=[("champion_courts", 0.3, 15)])
follow("champion_courts", "the champion courts a lady of", {"happy": {"knight": 0.02}}, subject={"fame": 0.5})
on("hunters_feast", "feat", "a feast for the hunters who rid the land of a whole brood near", {"unrest": -0.05}, {"feat": "exterminated"},
   subject={"fame": 2})
on("ballad_of_the_hero", "epithet", "a ballad is sung about a new hero in", {"unrest": -0.01}, None, 0.5, subject={"fame": 1})
on("lair_breakers_cheered", "feat", "the town cheers the lair breakers in", {"unrest": -0.04}, {"feat": "cleared_against_odds"}, subject={"fame": 1})
on("gate_heroes_toasted", "feat", "the defenders of the gate are toasted in", {"unrest": -0.03}, {"feat": "held_the_town"}, subject={"fame": 1})

# Towns taken, sacked, ruined.
on("sack_of_the_town", "town_taken", "the victors loot", {"stock": {"*": 0.75}, "treasury": -60, "unrest": 0.1, "happy": {"*": -0.05}},
   {"how": "storm"}, then=[("refugees_flee", 0.8, 2), ("looters_hanged", 0.3, 10)], major=True)
follow("refugees_flee", "refugees stream out of", {"pop": 0.99, "unrest": 0.04}, spread=(0.2, 0.4))
follow("looters_hanged", "looters are hanged in", {"unrest": -0.03, "guards": 1.05})
on("new_masters_oath", "town_taken", "the people swear to their new masters in", {"unrest": 0.04}, {"how": "surrender"},
   then=[("old_loyalists_plot", 0.3, 40)])
follow("old_loyalists_plot", "old loyalists plot in", {"unrest": 0.05, "guards": 0.97})
on("ruin_refugees", "town_ruined", "the survivors scatter from ruined", {"unrest": 0.05}, None, 1.0,
   then=[("rebuilding_begins", 0.8, 120)])
follow("rebuilding_begins", "the rebuilding begins in", {"unrest": -0.05, "treasury": -30, "stock": {"timber": 0.8}},
       then=[("rebuilt_feast", 0.7, 90)])
follow("rebuilt_feast", "a feast for the rebuilding of", {"unrest": -0.06, "happy": {"*": 0.04}})
on("siege_bells", "siege", "the bells ring the alarm in besieged", {"stock": {"grain": 0.95}, "unrest": 0.04}, None, 0.7)
on("siege_lifted_feast", "siege_failed", "the siege is lifted, a feast in", {"unrest": -0.08, "happy": {"*": 0.04}, "treasury": -20},
   then=[("siege_veterans_honoured", 0.5, 7)])
follow("siege_veterans_honoured", "the siege veterans are honoured in", {"fame": {"amount": 1.5, "roles": FIGHTERS, "feat": "held_the_town"}})

# Raids and monsters.
on("raid_mourning", "raid", "the dead of the raid are mourned in", {"happy": {"*": -0.03}, "unrest": 0.03}, None, 0.15,
   then=[("raid_vengeance_oath", 0.3, 3)])
follow("raid_vengeance_oath", "young men swear vengeance on the raiders in", {"guards": 1.08, "unrest": 0.02},
       then=[("vengeance_party", 0.4, 10)])
follow("vengeance_party", "a vengeance party rides out of", {"guards": 0.97, "fame": {"amount": 1.5, "roles": FIGHTERS, "feat": "hunted_the_beast"}})
on("raiders_beaten_feast", "raid_failed", "the defenders who beat off the raiders are feted in", {"unrest": -0.04,
   "fame": {"amount": 1, "roles": FIGHTERS + ["commoner"], "feat": "beat_off_raiders"}}, None, 0.6)
on("lair_cleared_feast", "lair_cleared", "a feast for the clearing of the lair near", {"unrest": -0.05, "happy": {"*": 0.02}}, None, 0.7)
on("troll_hoard_shared", "lair_cleared", "the troll hoard is shared out in", {"treasury": 40, "produce": {"iron": 8}}, {"faction": "trolls"})
on("goblin_loot_sold", "lair_cleared", "goblin loot is sold off in", {"treasury": 20, "produce": {"tools": 4}}, {"faction": "goblins"})
on("barrow_cleansed", "lair_cleared", "priests cleanse the barrow near", {"happy": {"clergy": 0.05}, "unrest": -0.03}, {"faction": "barrow_dead"})
on("wyrm_scales_sold", "lair_cleared", "the wyrm's scales are sold in", {"produce": {"wyrm_scales": 20}, "treasury": 50}, {"faction": "wyrm"}, major=True)
on("new_lair_fear", "lair_founded", "fear of a new lair grips", {"unrest": 0.04, "guards": 1.05}, None, 0.6)
on("villagers_flee_rising", "rising_wakes", "villagers flee the monsters around", {"pop": 0.99, "unrest": 0.04})
on("panic_buying", "rising_unites", "people hoard food in", {"stock": {"grain": 0.8, "salt": 0.85}, "unrest": 0.05})
on("muster_against_host", "host_marches", "the men muster against the host in", {"guards": 1.15, "treasury": -20})
on("deliverance_thanks", "rising_broken", "thanks are given for deliverance in", {"unrest": -0.08, "happy": {"*": 0.05}}, then=[("deliverance_fair", 0.5, 30)])
follow("deliverance_fair", "a fair for the deliverance of", {"treasury": 30, "unrest": -0.04})

# People: deaths, weddings, births, rises and falls.
on("funeral_procession", "death", "a long funeral procession in", {"happy": {"*": -0.01}}, None, 0.25)
on("wedding_feast", "marriage", "a wedding feast in", {"unrest": -0.02, "stock": {"ale": 0.95}}, None, 0.5)
on("christening", "birth", "a christening in", {"happy": {"clergy": 0.01}}, None, 0.5)
on("standout_toasted", "standout", "a brave soldier is toasted in", {}, None, 0.5, subject={"fame": 0.5})
on("promotion_feast", "promoted", "a feast for a new officer in", {"unrest": -0.01}, None, 0.5, subject={"fame": 0.5})
on("defector_cursed", "defects", "a turncoat is cursed in", {"unrest": 0.03}, None, 0.7)
on("new_house_feast", "founds", "a new house is proclaimed in", {"treasury": -20, "unrest": 0.03}, subject={"fame": 2})
on("usurper_purge", "usurps", "the usurper purges his rivals in", {"kill": 1, "unrest": 0.06}, None, 0.3, major=True)
on("outlaw_bounty", "outlaw", "a bounty is set on a new outlaw in", {"treasury": -5}, None, 0.5,
   then=[("outlaw_caught", 0.4, 30)])
follow("outlaw_caught", "the outlaw is caught in", {"unrest": -0.02, "fame": {"amount": 1, "roles": FOLK, "feat": "caught_the_outlaw"}})

# Laws and prices.
on("law_proclaimed", "law_passed", "the new law is cried in the square of", {"unrest": 0.01})
on("witch_burnings", "law_passed", "witch hunters arrive in", {"happy": {"hedge_mage": -0.1, "clergy": 0.03}, "unrest": 0.04}, {"law": "witch_hunt"})
on("tax_relief_cheers", "law_passed", "the people cheer the tax relief in", {"unrest": -0.05, "happy": {"peasant": 0.04}}, {"law": "tax_relief"})
on("levy_grumbling", "law_passed", "the peasants grumble at the levy in", {"unrest": 0.04, "happy": {"peasant": -0.03}}, {"law": "levy"})
on("lances_leave", "law_passed", "the free lances ride out of", {"guards": 0.95, "happy": {"lance": -0.05}}, {"law": "ban_free_companies"})
on("mages_gather", "law_passed", "hedge mages gather in", {"happy": {"hedge_mage": 0.06}}, {"law": "sanctuary"})
on("bread_queue", "price_high", "long queues for bread in", {"unrest": 0.04}, {"good": "grain"}, 0.3, then=[("bread_riot_small", 0.2, 5)])
follow("bread_riot_small", "the bread queue turns into a riot in", {"unrest": 0.06, "stock": {"grain": 0.9}, "guards": 0.97})
on("riot_aftermath", "riot", "the riot is put down in", {"guards": 0.95, "unrest": -0.03}, then=[("riot_hangings", 0.4, 7)])
follow("riot_hangings", "the ringleaders are hanged in", {"unrest": -0.04, "happy": {"peasant": -0.03}})
on("watch_doubled", "crime", "the watch is doubled in", {"guards": 1.05, "treasury": -5}, None, 0.15)
on("relic_mourning", "relic_captured", "the loss of the relic is mourned in", {"happy": {"clergy": -0.05}, "unrest": 0.04})
on("omen_preaching", "omen", "preachers read the signs in", {"happy": {"clergy": 0.02, "hedge_mage": 0.02}, "unrest": 0.01}, None, 0.7)

# Happenings that follow happenings.
after("plague_dead_buried", "plague", "the plague dead are buried outside", {"happy": {"clergy": 0.02}}, then=[("feast_of_thanks", 0.8, 120)])
follow("feast_of_thanks", "a feast of thanks for the end of the plague in", {"unrest": -0.08, "happy": {"*": 0.05}})
after("pestilence_thanks", "great_pestilence", "the survivors give thanks in", {"unrest": -0.05}, then=[("feast_of_thanks", 0.8, 150)])
after("fire_hero", "town_fire", "a hero pulls people from the fire in", {"fame": {"amount": 1.5, "roles": FOLK, "feat": "saved_from_fire"}}, 0.3)
after("fire_inquiry", "town_fire", "an inquiry into the fire in", {}, 0.4, then=[("arsonist_hanged", 0.3, 10)])
follow("arsonist_hanged", "an arsonist is hanged in", {"unrest": -0.03})
after("great_fire_rebuilding", "great_fire", "the rebuilding after the great fire begins in", {"treasury": -40, "stock": {"timber": 0.7}},
      then=[("rebuilt_feast", 0.7, 100)])
after("flood_cleanup", "flood", "the mud is dug out after the flood in", {"unrest": -0.02})
after("rain_procession", "drought", "a procession prays for rain in", {"happy": {"clergy": 0.03}}, 0.5, then=[("rains_answer", 0.5, 15)])
follow("rains_answer", "the rains answer the prayers of", {"unrest": -0.04, "happy": {"clergy": 0.04, "peasant": 0.03}})
after("harvest_surplus_sold", "good_harvest", "the surplus harvest is sold off in", {"treasury": 20}, 0.5)
after("grain_hoarders", "poor_harvest", "grain hoarders profit in", {"unrest": 0.04, "stock": {"grain": 0.9}}, 0.4, then=[("bread_riot_small", 0.3, 20)])
after("famine_fear", "locusts", "fear of famine grips", {"unrest": 0.05, "stock": {"grain": 0.9}})
after("murder_hunt", "murder", "the hunt for the murderer in", {"unrest": 0.01}, 0.7, then=[("murderer_hanged", 0.5, 12)])
follow("murderer_hanged", "the murderer is hanged in", {"unrest": -0.03, "fame": {"amount": 1, "roles": FOLK, "feat": "caught_the_outlaw"}})
after("midsummer_romance", "midsummer", "a midsummer romance in", {}, 0.03, then=[("midsummer_wedding", 0.5, 60)])
follow("midsummer_wedding", "the midsummer lovers wed in", cheer(-0.02, 0.02))
after("famine_relief", "famine", "the lord sends grain to", {"produce": {"grain": 15}, "treasury": -40, "unrest": -0.05}, 0.5)
after("bandit_hunt", "brigands_about", "a band is sent to hunt the brigands near", {"guards": 0.98,
      "fame": {"amount": 1, "roles": FIGHTERS, "feat": "caught_the_outlaw"}}, 0.3)
after("knights_duel_rematch", "knights_duel", "a rematch is demanded in", {}, 0.2, then=[("rematch_fought", 1.0, 14)])
follow("rematch_fought", "the rematch is fought at", {"fame": {"amount": 1, "roles": ["knight", "soldier"], "feat": "won_the_duel"}})
after("heir_christened", "heir_born", "the heir is christened in", {"treasury": -20, "unrest": -0.03, "happy": {"clergy": 0.04}}, then=[("heir_feast", 1.0, 3)])
follow("heir_feast", "a feast for the heir in", {"unrest": -0.04, "stock": {"ale": 0.85, "wine": 0.85}})

if len(HAPPENINGS) != 500:
    raise SystemExit("happenings_catalog: %d happenings, want 500" % len(HAPPENINGS))


# --- Checks ---------------------------------------------------------------------------------------------------------------------
KEYS = {"id", "text", "major", "date", "per_year", "by_size", "seasons", "where", "requires", "on", "effects", "subject", "spread", "then"}
WHERE_KEYS = {"min_size", "max_size", "coast", "kinds", "owner_kinds", "capitals"}
REQUIRES_KEYS = {"at_war", "unrest_above", "unrest_below", "ruined", "besieged", "lair_within", "staple_above", "has_law", "min_size"}
EFFECT_KEYS = {"unrest", "happy", "pop", "stock", "produce", "treasury", "guards", "ruin_days", "kill", "kill_chance", "fame"}
SUBJECT_KEYS = {"fame", "feat", "item", "power"}
GOODS = {"grain", "fish", "salt", "timber", "charcoal", "iron", "wool", "cloth", "ale", "wine", "tools", "weapons", "armor", "horses", "spices",
         "herbs", "wyrm_scales"}
CLASSES = {"peasant", "burgher", "knight", "lance", "clergy", "hedge_mage"}
ITEM_KINDS = {"blade", "charm", "trophy_blade"}
LAWS = {"ban_free_companies", "hire_free_companies", "curfew", "levy", "tax_relief", "war_tax", "witch_hunt", "sanctuary"}
OLD_FEATS = {"standout", "commander_win", "commander_kill", "cleared_against_odds", "cleared_great_lair", "exterminated", "held_the_town",
             "warlord_slain", "trophy_blade", "won_the_tourney", "fought_beside_a_hero", "helped_a_hero", "saved_by_a_hero"}
# The happenings already in make_continent.py (a chain may follow them).
BASE_IDS = {"spring_fair", "midsummer", "tourney", "harvest_feast", "midwinter", "noble_wedding", "town_fire", "great_fire", "flood", "drought", "plague",
            "accident", "murder", "baby_boom", "good_harvest", "poor_harvest", "riot_of_apprentices", "quake"}
BASE_DATES = {"04-25", "06-21", "07-15", "09-29", "12-21"}


def _engine_events():
    import glob
    import os
    import re
    d = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "addons", "auto_life_world")
    kinds = set()
    for f in glob.glob(os.path.join(d, "*.gd")):
        kinds |= set(re.findall(r'\bw{1,2}\.event\("([a-z_]+)"', open(f).read()))
    return kinds


def check():
    problems = []
    ids = [h["id"] for h in HAPPENINGS]
    if len(ids) != len(set(ids)):
        problems.append("duplicate ids: %s" % sorted({i for i in ids if ids.count(i) > 1}))
    known = set(ids) | BASE_IDS
    events = _engine_events()
    feats = OLD_FEATS | set(NEW_FEATS)
    for h in HAPPENINGS:
        i = h["id"]
        if i != i.lower() or not all(c.isalnum() or c == "_" for c in i):
            problems.append("%s: id not lowercase_with_underscores" % i)
        for k in set(h) - KEYS:
            problems.append("%s: unknown key %s" % (i, k))
        if not h["text"].startswith("PLACEHOLDER ") or h["text"].count("%s") != 1:
            problems.append("%s: text must be 'PLACEHOLDER ... %%s'" % i)
        kinds = [k for k in ("date", "per_year", "on") if k in h]
        if len(kinds) > 1:
            problems.append("%s: more than one of date/per_year/on" % i)
        for k in set(h.get("where", {})) - WHERE_KEYS:
            problems.append("%s: unknown where %s" % (i, k))
        for k in set(h.get("requires", {})) - REQUIRES_KEYS:
            problems.append("%s: unknown requires %s" % (i, k))
        if h.get("requires", {}).get("has_law", "") not in LAWS | {""}:
            problems.append("%s: unknown law" % i)
        fx = h.get("effects", {})
        for k in set(fx) - EFFECT_KEYS:
            problems.append("%s: unknown effect %s" % (i, k))
        for g in list(fx.get("stock", {})) + list(fx.get("produce", {})):
            if g != "*" and g not in GOODS:
                problems.append("%s: unknown good %s" % (i, g))
        for c in fx.get("happy", {}):
            if c != "*" and c not in CLASSES:
                problems.append("%s: unknown class %s" % (i, c))
        if "feat" in fx.get("fame", {}) and fx["fame"]["feat"] not in feats:
            problems.append("%s: unknown feat %s" % (i, fx["fame"]["feat"]))
        sub = h.get("subject", {})
        for k in set(sub) - SUBJECT_KEYS:
            problems.append("%s: unknown subject %s" % (i, k))
        if "item" in sub and sub["item"] not in ITEM_KINDS:
            problems.append("%s: unknown item kind %s" % (i, sub["item"]))
        if "feat" in sub and sub["feat"] not in feats:
            problems.append("%s: unknown feat %s" % (i, sub["feat"]))
        for t in h.get("then", []):
            if t["id"] not in known:
                problems.append("%s: then %s does not exist" % (i, t["id"]))
        if "on" in h:
            ev = h["on"]["event"]
            if ev not in events:
                problems.append("%s: on %s is not an engine event" % (i, ev))
            if ev == "happening" and h["on"].get("where", {}).get("what") not in known:
                problems.append("%s: follows unknown happening %s" % (i, h["on"].get("where", {}).get("what")))
        if "on" not in h and "date" not in h and "per_year" not in h and not any(i in [t["id"] for t in x.get("then", [])] for x in HAPPENINGS):
            problems.append("%s: never comes (no date, per_year, on, or then to it)" % i)
    # No loops in the chains (then, and happenings that follow happenings).
    nxt = {h["id"]: [t["id"] for t in h.get("then", [])] for h in HAPPENINGS}
    for h in HAPPENINGS:
        if h.get("on", {}).get("event") == "happening":
            nxt.setdefault(h["on"]["where"]["what"], []).append(h["id"])
    def loops(i, seen):
        return any(n in seen or loops(n, seen | {n}) for n in nxt.get(i, []))
    for i in nxt:
        if loops(i, {i}):
            problems.append("%s: chain loops back" % i)
    return problems


def per_year(size=1.5, gated=True):
    """Expected random happenings a year for a town of this size (min/max_size only; `gated` also counts ones with requires,
    coast, capitals, kinds or owner_kinds)."""
    total = 0.0
    destructive = 0.0
    for h in HAPPENINGS:
        if "per_year" not in h:
            continue
        wh = h.get("where", {})
        if size < wh.get("min_size", 0) or size > wh.get("max_size", 999) or size < h.get("requires", {}).get("min_size", 0):
            continue
        if not gated and (h.get("requires") or set(wh) - {"min_size", "max_size"}):
            continue
        r = h["per_year"] * (size if h.get("by_size") else 1.0)
        if "seasons" in h:
            r *= sum(SEASON_DAYS[s] for s in h["seasons"]) / 365.0
        total += r
        fx = h.get("effects", {})
        if fx.get("kill_chance", 0) > 0 or "ruin_days" in fx or fx.get("pop", 1.0) < 0.95:
            destructive += r
    return total, destructive


if __name__ == "__main__":
    import collections
    probs = check()
    for p in probs:
        print("PROBLEM", p)
    counts = collections.Counter(CATEGORY[h["id"]] for h in HAPPENINGS)
    for c, n in counts.items():
        print("%-12s %3d" % (c, n))
    print("total        %3d" % len(HAPPENINGS))
    chains = [h for h in HAPPENINGS if "on" in h]
    follows = [h for h in HAPPENINGS if "on" not in h and "date" not in h and "per_year" not in h]
    print("chains: %d with 'on', %d with 'then', %d follow-up only" % (len(chains), sum(1 for h in HAPPENINGS if "then" in h), len(follows)))
    dates = {h["date"] for h in HAPPENINGS if "date" in h} | BASE_DATES
    print("dated festivals: %d distinct dates a year (with make_continent's)" % len(dates))
    for size in (0.7, 1.5, 3.0):
        t, d = per_year(size)
        u, _ = per_year(size, gated=False)
        print("size %.1f town: %.2f random a year if every condition held, %.2f with no conditions; destructive %.3f" % (size, t, u, d))
    raise SystemExit(1 if probs else 0)
