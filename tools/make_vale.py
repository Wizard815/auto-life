import json,sys
P=[("kingsreach","town",0,0),("ironford","town",3,0),("millbrook","village",4,1),("deepcut","site",4,-1),
   ("old_fort","fort",5,-2),("wilds","wild",7,-2),("southport","town",-5,3),("stonegate","town",0,-3),("fenwick","village",2,-3)]
places=[{"id":i,"kind":k,"region":"vale","at":[x*20,y*20]} for i,k,x,y in P]
links=[{"a":a,"b":b,"days":d} for a,b,d in [("kingsreach","ironford",3),("ironford","millbrook",1),("ironford","deepcut",1),
 ("deepcut","old_fort",1.5),("old_fort","wilds",2),("millbrook","old_fort",2),("kingsreach","southport",6),("ironford","southport",7),
 ("kingsreach","stonegate",3),("stonegate","fenwick",1),("fenwick","millbrook",2)]]
W={
 "_read_me":"Test world for Auto-Life (generic fantasy, all names PLACEHOLDER test ids): goblins take an empty fort, need food and iron, raid the mine; the town climbs its response ladder while a civil war goes on.",
 "seed":42,
 "calendar":{"start":[1,3,1],"days_per_month":30,"months":12,"season_of_month":["winter","winter","spring","spring","spring","summer","summer","summer","autumn","autumn","autumn","winter"]},
 "diplomacy":{"peace_after_days":40,"peace_chance":0.03,"war_chance":0.01},
 "rules":{"siege_days_per_fort":4,"allegiance_every":10,"retake_cooldown":20,"march_every":12,"days_cover":15,"transport_per_day":0.15,"flow_reach":8,"flow_per_pair":8,"fight_luck":0.25,"news_speed":1.0,"overstock":3},
 "contract_rules":{"escalate_days":6,"ask_again_days":10,"base_reward":100,"reward_per_strength":6,"raise_per_day":0.06},
 "goods":{"food":{"base":2,"days_cover":120,"seasons":{"winter":{"produce":0.4,"demand":1.1},"spring":{"produce":0.7},"summer":{"produce":1.0},"autumn":{"produce":1.9}}},
   "iron_ore":{"base":3,"days_cover":6},"iron":{"base":8},"tools":{"base":18},"weapons":{"base":30},"timber":{"base":2}},
 "war_goods":{"weapons":1.5,"food":1.1},
 "places":places,"links":links,
 "markets":{
  "ironford":{"produce":{"timber":8},"consume":{"food":10,"tools":1,"weapons":0.5},"workshops":[
     {"in":{"iron_ore":2,"timber":1},"out":{"iron":1},"per_day":7},{"in":{"iron":1},"out":{"tools":1},"per_day":3},{"in":{"iron":2},"out":{"weapons":1},"per_day":2}]},
  "kingsreach":{"produce":{"timber":3},"consume":{"food":25,"tools":1.5,"weapons":1.5},"workshops":[{"in":{"iron":1},"out":{"tools":1},"per_day":1},{"in":{"iron":2},"out":{"weapons":1},"per_day":3}]},
  "millbrook":{"produce":{"food":32},"consume":{"food":4,"tools":0.3}},
  "southport":{"produce":{"iron":6,"food":15},"consume":{"food":10,"tools":0.5}},
  "stonegate":{"produce":{"food":10,"timber":3},"consume":{"food":12,"tools":0.8,"weapons":0.8},"workshops":[{"in":{"iron":1},"out":{"tools":1},"per_day":1}]},
  "fenwick":{"produce":{"food":20},"consume":{"food":3}}},
 "settlements":{
  "kingsreach":{"owner":"crown","stubborn":0.9,"guards":80,"guard_cap":110,"guard_growth":1,"fort":2.0,"tax":10,"size":2,"treasury":800},
  "ironford":{"owner":"crown","guards":16,"guard_cap":20,"guard_growth":0.2,"fort":1.3,"tax":6,"size":1,"treasury":900},
  "millbrook":{"owner":"crown","loyal_to":"crown","stubborn":0.1,"leader":"reeve","history":["PLACEHOLDER: a farming village that has changed lords many times."],"guards":8,"guard_cap":10,"guard_growth":0.1,"fort":1.0,"tax":3,"size":0.5,"treasury":150},
  "southport":{"owner":"crown","guards":40,"guard_cap":50,"guard_growth":0.4,"fort":1.5,"tax":8,"size":1.5,"treasury":600},
  "stonegate":{"owner":"rebels","loyal_to":"rebels","stubborn":0.9,"guards":50,"guard_cap":70,"guard_growth":0.6,"fort":1.8,"tax":7,"size":1.5,"treasury":500},
  "fenwick":{"owner":"rebels","guards":10,"guard_cap":12,"guard_growth":0.1,"fort":1.0,"tax":3,"size":0.5,"treasury":150}},
 "sites":[{"id":"deepcut_mine","place":"deepcut","town":"ironford","produces":{"iron_ore":15},"workers":30,"defense":4,"recover_days":12,"fall_after_raids":2}],
 "factions":{
  "crown":{"kind":"kingdom","rivals":["rebels"],"might":1.0,"pool":200,"recruit_per_town":0.3,"army_fraction":0.5,"war_range":8,"aggression":0.2,"margin":1.3,"lord":"king","seat":"kingsreach"},
  "rebels":{"kind":"kingdom","might":1.1,"pool":150,"recruit_per_town":0.3,"army_fraction":0.5,"war_range":8,"aggression":0.25,"margin":1.2,"lord":"jarl","seat":"stonegate"},
  "goblins":{"kind":"monster","might":0.8,"needs":{"food":0.12,"iron_ore":0.1},
   "crafts":[{"in":{"iron_ore":3},"out":"crude_blades","per_day":2}],"gear":{"crude_blades":{"bonus":0.15}},"max_gear_bonus":0.8,"growth":0.03,"starve":0.04,"cap":80,"raid_range":4,"raid_fraction":0.5,"raid_hunger":0.2,"carry":2.5,"keeps_site_share":0.3,"swarm_chance":0.0},
  "free":{"kind":"free"}},
 "wars":[["crown","rebels"]],
 "agents":[
  {"id":"king","name":"PLACEHOLDER king","role":"lord","faction":"crown","home":"kingsreach","born":-40,"traits":{"loyalty":0.15,"ambition":0.6}},
  {"id":"jarl","name":"PLACEHOLDER jarl","role":"lord","faction":"rebels","home":"stonegate","born":-35,"traits":{"loyalty":0.5,"ambition":0.7}},
  {"id":"captain","name":"PLACEHOLDER sell-sword captain","role":"mercenary","faction":"free","home":"kingsreach","born":-30,"power":70,"reach":12,"min_fee":600,"traits":{"bravery":0.6,"greed":0.8,"honor":0.6}},
  {"id":"reeve","name":"PLACEHOLDER reeve","role":"lord","faction":"crown","home":"millbrook","born":-45,"traits":{"loyalty":0.1,"honor":0.2}},
  {"id":"young_hero","name":"PLACEHOLDER farm boy","role":"adventurer","faction":"free","home":"ironford","born":-17,"power":8,"reach":5,"traits":{"bravery":0.9,"greed":0.2}}]
  + [{"id":"trader_%d"%i,"name":"PLACEHOLDER trader %d"%i,"role":"merchant","faction":"free","home":h,"money":600,"capacity":30,"reach":10}
     for i,h in enumerate(["ironford","kingsreach","southport","millbrook","kingsreach","ironford"])],
 "script":[{"day":5,"do":"spawn","faction":"goblins","kind":"warband","from":"wilds","to":"old_fort","strength":30,"text":"goblins come down from the wilds"}],
}
json.dump(W,open(sys.argv[1],"w"),indent=1)
