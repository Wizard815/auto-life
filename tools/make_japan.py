import json, sys
# Map coordinates are pixels on BattleGame/lore/maps/japan.jpg (1500x2000), read by eye from the labels.
P = []  # id, kind, region, x, y
def place(i,k,r,x,y): P.append({"id":i,"kind":k,"region":r,"at":[x,y]})
for a in [
 ("hakodate","town","ezo",935,425),("ezo_herring","site","ezo",895,385),("ezo_wilds","wild","ezo",1010,330),
 ("hirosaki","town","tohoku",915,510),("sendai","town","tohoku",955,725),("kamaishi","site","tohoku",995,640),
 ("tohoku_hills","wild","tohoku",915,655),("aizu","town","tohoku",890,812),("niigata","town","hokuriku",835,775),
 ("sado","site","hokuriku",785,780),("kanazawa","town","hokuriku",625,945),("nagano","village","chubu",765,912),
 ("kiso_valley","wild","chubu",715,990),("edo","town","kanto",885,990),("yokohama","town","kanto",872,1030),
 ("hakone","village","kanto",835,1050),("shizuoka","town","chubu",785,1045),("nagoya","town","chubu",680,1065),
 ("kyoto","town","kinai",590,1045),("osaka","town","kinai",580,1110),("kobe","village","kinai",530,1095),
 ("kii_mountains","wild","kinai",600,1175),("ako","village","chugoku",495,1100),("fukuyama","village","chugoku",440,1090),
 ("hiroshima","town","chugoku",350,1115),("chugoku_hills","wild","chugoku",320,1080),("hamada","town","chugoku",305,1050),
 ("matsue","town","chugoku",355,1018),("yonago","village","chugoku",440,1008),("izumo_tatara","site","chugoku",390,1048),
 ("gassan_toda","fort","chugoku",420,1032),("nagato","town","chugoku",250,1105),("shimonoseki","town","chugoku",210,1135),
 ("takamatsu","town","shikoku",440,1130),("kochi","town","shikoku",410,1190),("fukuoka","town","kyushu",160,1195),
 ("nagasaki","town","kyushu",120,1275),("kyushu_hills","wild","kyushu",180,1290),("kagoshima","town","kyushu",135,1360),
]: place(*a)
L=[]
def link(a,b,by="road"): L.append({"a":a,"b":b,"by":by})
for a,b in [("edo","yokohama"),("yokohama","hakone"),("hakone","shizuoka"),("shizuoka","nagoya"),("nagoya","kyoto"),
 ("kyoto","osaka"),("osaka","kobe"),("kobe","ako"),("ako","fukuyama"),("fukuyama","hiroshima"),("hiroshima","nagato"),
 ("nagato","shimonoseki"),("hamada","matsue"),("matsue","yonago"),("kyoto","kanazawa"),("kanazawa","niigata"),
 ("nagano","niigata"),("aizu","edo"),("aizu","sendai"),("sendai","hirosaki"),("edo","sendai"),("kamaishi","sendai"),
 ("ezo_herring","hakodate"),("ezo_wilds","hakodate"),("fukuoka","nagasaki"),("nagasaki","kagoshima"),("fukuoka","kagoshima"),
 ("gassan_toda","yonago"),("shimonoseki","fukuoka")]: link(a,b)
for a,b in [("nagoya","nagano"),("nagano","edo"),("niigata","aizu"),("hiroshima","hamada"),("yonago","kyoto"),
 ("izumo_tatara","matsue"),("gassan_toda","izumo_tatara"),("chugoku_hills","hiroshima"),("chugoku_hills","hamada"),
 ("chugoku_hills","izumo_tatara"),("kiso_valley","nagano"),("kiso_valley","nagoya"),("kii_mountains","osaka"),
 ("kii_mountains","kyoto"),("tohoku_hills","sendai"),("tohoku_hills","aizu"),("kyushu_hills","kagoshima"),
 ("kyushu_hills","fukuoka"),("takamatsu","kochi")]: link(a,b,"mountain")
for a,b in [("osaka","takamatsu"),("takamatsu","hiroshima"),("hiroshima","shimonoseki"),("shimonoseki","nagasaki"),
 ("nagasaki","kagoshima"),("osaka","kochi"),("edo","osaka"),("edo","sendai"),("osaka","nagasaki"),("yokohama","nagasaki")]: link(a,b,"sea")
for a,b in [("shimonoseki","hamada"),("hamada","matsue"),("matsue","niigata"),("niigata","sado"),("niigata","hakodate"),("hakodate","hirosaki")]: link(a,b,"sea_north")

goods = {
 "rice":   {"base":2, "spoil":0.0005, "days_cover":200, "seasons":{"winter":{"produce":0.6,"demand":1.1},"spring":{"produce":0.4},"summer":{"produce":0.6},"autumn":{"produce":2.4}}},
 "salt":   {"base":3}, "iron": {"base":8}, "tools": {"base":18}, "blades": {"base":30}, "rifles": {"base":60},
 "silk":   {"base":20}, "tea": {"base":10, "days_cover":150, "seasons":{"spring":{"produce":2.0},"summer":{"produce":1.5},"autumn":{"produce":0.5},"winter":{"produce":0.0}}},
 "sake":   {"base":6}, "cotton": {"base":5},
 "herring":{"base":3, "spoil":0.004, "days_cover":90, "seasons":{"spring":{"produce":1.6},"summer":{"produce":1.6},"autumn":{"produce":0.6},"winter":{"produce":0.2}}},
}
smith = lambda n: {"in":{"iron":1},"out":{"tools":1},"per_day":n}
sword = lambda n: {"in":{"iron":2},"out":{"blades":1},"per_day":n}
M = {
 "edo":      {"consume":{"rice":40,"salt":3,"tools":1.5,"blades":1,"rifles":0.4,"sake":4,"cotton":4,"herring":2,"tea":2},"workshops":[smith(2),sword(1)]},
 "yokohama": {"produce":{"rifles":2},"consume":{"rice":4,"silk":6,"tea":4}},
 "hakone":   {"produce":{"rice":4},"consume":{"rice":3}},
 "shizuoka": {"produce":{"tea":8,"rice":6},"consume":{"rice":6,"tools":0.3}},
 "nagoya":   {"produce":{"rice":16,"cotton":4},"consume":{"rice":12,"salt":1},"workshops":[smith(1)]},
 "kyoto":    {"produce":{"silk":3},"consume":{"rice":15,"tea":1,"sake":2,"blades":0.5,"salt":1}},
 "osaka":    {"produce":{"cotton":8},"consume":{"rice":30,"tools":1,"salt":3,"herring":6},"workshops":[smith(3),sword(1)]},
 "kobe":     {"consume":{"rice":4},"workshops":[{"in":{"rice":2},"out":{"sake":1},"per_day":8}]},
 "ako":      {"produce":{"salt":15,"rice":8},"consume":{"rice":3}},
 "fukuyama": {"produce":{"rice":8},"consume":{"rice":4}},
 "hiroshima":{"produce":{"rice":18},"consume":{"rice":12,"salt":1,"tools":0.8,"blades":0.5},"workshops":[smith(1)]},
 "hamada":   {"produce":{"rice":6},"consume":{"rice":5}},
 "matsue":   {"produce":{"rice":14},"consume":{"rice":8,"tools":0.6},"workshops":[smith(2)]},
 "yonago":   {"produce":{"rice":9},"consume":{"rice":4}},
 "nagato":   {"produce":{"rice":12},"consume":{"rice":10,"rifles":0.3,"blades":0.4}},
 "shimonoseki":{"consume":{"rice":4},"trades":["iron","salt","herring","rifles"]},
 "takamatsu":{"produce":{"salt":6,"rice":8},"consume":{"rice":6}},
 "kochi":    {"produce":{"rice":10},"consume":{"rice":8,"tools":0.4}},
 "fukuoka":  {"produce":{"rice":16},"consume":{"rice":10}},
 "nagasaki": {"produce":{"rifles":3},"consume":{"rice":5,"silk":2,"tea":3}},
 "kagoshima":{"produce":{"rice":12},"consume":{"rice":10,"rifles":0.4}},
 "kanazawa": {"produce":{"rice":26},"consume":{"rice":14,"tools":0.5}},
 "nagano":   {"produce":{"silk":6,"rice":4},"consume":{"rice":4}},
 "niigata":  {"produce":{"rice":20},"consume":{"rice":8},"trades":["herring"]},
 "aizu":     {"produce":{"rice":12},"consume":{"rice":10,"rifles":0.2,"blades":0.5},"workshops":[sword(1)]},
 "sendai":   {"produce":{"rice":22},"consume":{"rice":14},"trades":["iron"]},
 "hirosaki": {"produce":{"rice":8},"consume":{"rice":6}},
 "hakodate": {"produce":{"herring":20},"consume":{"rice":6}},
}
owners = {"edo":"shogunate","yokohama":"shogunate","hakone":"shogunate","shizuoka":"shogunate","nagoya":"shogunate",
 "kyoto":"aizu","osaka":"shogunate","kobe":"shogunate","ako":"shogunate","fukuyama":"shogunate","hiroshima":"shogunate",
 "hamada":"shogunate","matsue":"shogunate","yonago":"shogunate","nagato":"choshu","shimonoseki":"choshu","takamatsu":"shogunate",
 "kochi":"tosa","fukuoka":"hizen","nagasaki":"shogunate","kagoshima":"satsuma","kanazawa":"kaga","nagano":"shogunate",
 "niigata":"shogunate","aizu":"aizu","sendai":"sendai","hirosaki":"sendai","hakodate":"shogunate"}
big = {"edo":(120,2.0,3),"osaka":(100,2.0,2.5),"kyoto":(60,1.6,2),"nagato":(80,1.8,1.5),"kagoshima":(90,2.0,1.8),"aizu":(80,2.0,1.5),
 "hiroshima":(60,1.6,1.5),"matsue":(35,1.6,1),"sendai":(70,1.8,1.5),"nagoya":(60,1.8,1.5),"kanazawa":(60,1.8,1.5),"kochi":(50,1.6,1)}
S = {}
for p,o in owners.items():
    g,fort,size = big.get(p,(12 if [x for x in P if x["id"]==p][0]["kind"]=="village" else 25,1.0 if [x for x in P if x["id"]==p][0]["kind"]=="village" else 1.3,0.5))
    S[p] = {"owner":o,"guards":g,"guard_cap":int(g*1.4),"guard_growth":round(g*0.01,2),"tax":round(4*size,1),"size":size,"fort":fort,"treasury":int(300*size)}
# True lord and how stubborn each town is (PROPOSED, from how the real domains behaved 1866-69).
# Aizu, Choshu's Hagi and Satsuma's Kagoshima would rather burn than switch; Kyoto, Osaka and the small Chugoku
# and Kinai domains went with whoever was winning around them (in 1868 most western domains went over to the court).
stub = {"aizu":0.97,"nagato":0.95,"kagoshima":0.95,"edo":0.6,"sendai":0.5,"kochi":0.5,"kanazawa":0.5,"fukuoka":0.4,
 "nagoya":0.3,"osaka":0.4,"kyoto":0.2,"hiroshima":0.3,"hamada":0.25,"matsue":0.3,"yonago":0.2,"fukuyama":0.2,
 "takamatsu":0.3,"nagasaki":0.2,"shimonoseki":0.8,"hakodate":0.6,"niigata":0.3}
lore = {
 "aizu":["Aizu: the shogun's most loyal house; its lord guards Kyoto for the shogun (1862)."],
 "nagato":["Hagi: seat of the Mori of Choshu, the open rebels against the shogun."],
 "shimonoseki":["Shimonoseki: Choshu's guns fired on foreign ships (1863); foreign fleets shelled it in reply (1864)."],
 "kagoshima":["Kagoshima: seat of the Shimazu of Satsuma; shelled by a British fleet (1863)."],
 "hamada":["Hamada: a shogunate domain on Choshu's border."],
 "kyoto":["Kyoto: the court; held for the shogun by Aizu and its Shinsengumi."],
 "nagasaki":["Nagasaki: the shogun's port for foreign trade; Glover sells rifles here."],
 "edo":["Edo: the shogun's capital."],
}
for p in S:
    S[p]["loyal_to"] = owners[p]
    S[p]["stubborn"] = stub.get(p, 0.3)
    if p in lore: S[p]["history"] = lore[p]
sites = [
 {"id":"izumo_tatara","place":"izumo_tatara","town":"matsue","produces":{"iron":14},"workers":40,"defense":6,"recover_days":14,"fall_after_raids":2,"collapse_chance":0.0002},
 {"id":"kamaishi_furnace","place":"kamaishi","town":"sendai","produces":{"iron":5},"workers":20,"defense":4,"recover_days":10,"collapse_chance":0.0002},
 {"id":"ezo_herring_grounds","place":"ezo_herring","town":"hakodate","produces":{"herring":15},"workers":30,"defense":3,"recover_days":8},
 {"id":"sado_gold_mine","place":"sado","town":"niigata","produces":{"rice":0},"workers":50,"defense":8,"recover_days":20,"collapse_chance":0.0002},
]
F = {
 "shogunate":{"kind":"kingdom","might":1.0,"pool":600,"recruit_per_town":0.15,"army_fraction":0.4,"war_range":14,"aggression":0.15,"margin":1.2,"max_armies":2,"lord":"tokugawa_iemochi","seat":"edo"},
 "aizu":     {"kind":"kingdom","might":1.2,"pool":200,"recruit_per_town":0.15,"army_fraction":0.5,"war_range":12,"aggression":0.25,"margin":1.2,"lord":"matsudaira_katamori","seat":"aizu"},
 "choshu":   {"kind":"kingdom","might":1.4,"pool":250,"recruit_per_town":0.25,"army_fraction":0.5,"war_range":12,"aggression":0.35,"margin":1.15,"max_armies":2,"lord":"mori_takachika","seat":"nagato"},
 "satsuma":  {"kind":"kingdom","might":1.4,"pool":300,"recruit_per_town":0.25,"army_fraction":0.5,"war_range":16,"aggression":0.3,"margin":1.2,"lord":"shimazu_hisamitsu","seat":"kagoshima"},
 "tosa":     {"kind":"kingdom","might":1.1,"pool":120,"recruit_per_town":0.15,"aggression":0.2,"lord":"yamauchi_yodo","seat":"kochi"},
 "sendai":   {"kind":"kingdom","might":0.9,"pool":200,"recruit_per_town":0.15,"aggression":0.1,"lord":"date_yoshikuni","seat":"sendai"},
 "hizen":    {"kind":"kingdom","might":1.4,"pool":120,"recruit_per_town":0.15,"aggression":0.1,"lord":"nabeshima_naomasa","seat":"fukuoka"},
 "kaga":     {"kind":"kingdom","might":1.0,"pool":200,"recruit_per_town":0.15,"aggression":0.1,"lord":"maeda_yoshiyasu","seat":"kanazawa"},
 "ronin":    {"kind":"bandit","might":0.9,"needs":{"rice":0.15,"iron":0.05},"caution":1.5,
              "crafts":[{"in":{"iron":2},"out":"blades","per_day":2}],
              "gear":{"blades":{"bonus":0.3},"rifles":{"bonus":1.2}},"max_gear_bonus":1.0,
              "fence":{"places":["shimonoseki","nagasaki","osaka","matsue"],"goods":["iron","rice"],"keep_days":10,"cut":0.5},
              "buys":[{"item":"rifles","cost":120,"max":30}],"growth":0.02,"starve":0.04,"cap":70,"raid_range":5,
              "raid_fraction":0.5,"raid_hunger":0.25,"carry":2.5,"keeps_site_share":0.4,"swarm_chance":0.04},
 "free":     {"kind":"free","might":1.0},
}
def lord(i,name,f,home,born,tr,heir=""):
    d={"id":i,"name":name,"role":"lord","faction":f,"home":home,"born":born,"traits":tr}
    if heir: d["heir"]=heir
    return d
A = [
 lord("tokugawa_iemochi","Tokugawa Iemochi","shogunate","osaka",1846,{"ambition":0.3,"loyalty":0.7,"bravery":0.5},"tokugawa_yoshinobu"),
 {"id":"tokugawa_yoshinobu","name":"Tokugawa Yoshinobu","role":"lord","faction":"shogunate","home":"kyoto","born":1837,"traits":{"ambition":0.6,"loyalty":0.5,"bravery":0.3}},
 lord("matsudaira_katamori","Matsudaira Katamori","aizu","kyoto",1836,{"ambition":0.4,"loyalty":0.95,"bravery":0.8}),
 lord("mori_takachika","Mori Takachika","choshu","nagato",1819,{"ambition":0.6,"loyalty":0.6,"bravery":0.6}),
 lord("shimazu_hisamitsu","Shimazu Hisamitsu","satsuma","kagoshima",1817,{"ambition":0.8,"loyalty":0.5,"bravery":0.6}),
 lord("yamauchi_yodo","Yamauchi Yodo","tosa","kochi",1827,{"ambition":0.5,"loyalty":0.5,"bravery":0.5}),
 lord("date_yoshikuni","Date Yoshikuni","sendai","sendai",1825,{"ambition":0.3,"loyalty":0.6,"bravery":0.4}),
 lord("nabeshima_naomasa","Nabeshima Naomasa","hizen","fukuoka",1815,{"ambition":0.4,"loyalty":0.4,"bravery":0.4}),
 lord("maeda_yoshiyasu","Maeda Yoshiyasu","kaga","kanazawa",1830,{"ambition":0.2,"loyalty":0.6,"bravery":0.4}),
 {"id":"takasugi_shinsaku","name":"Takasugi Shinsaku","role":"adventurer","faction":"free","home":"nagato","born":1839,"power":45,"reach":10,"min_fee":0,"traits":{"bravery":0.95,"greed":0.1,"honor":0.7,"ambition":0.9}},
 {"id":"kondo_isami","name":"Kondo Isami","role":"mercenary","faction":"free","home":"kyoto","born":1834,"power":60,"reach":14,"min_fee":550,"traits":{"bravery":0.9,"greed":0.4,"honor":0.8,"loyalty":0.95}},
 {"id":"sakamoto_ryoma","name":"Sakamoto Ryoma","role":"merchant","faction":"free","home":"nagasaki","born":1836,"money":1200,"capacity":60,"reach":14,"traits":{"bravery":0.8,"greed":0.4}},
 {"id":"thomas_glover","name":"Thomas Glover","role":"merchant","faction":"free","home":"nagasaki","born":1838,"money":3000,"capacity":80,"reach":14,"traits":{"bravery":0.6,"greed":0.8}},
 {"id":"merc_hiroshima","name":"PLACEHOLDER sell-sword captain","role":"mercenary","faction":"free","home":"hiroshima","born":1830,"power":50,"reach":14,"min_fee":450,"traits":{"bravery":0.6,"greed":0.8}},
 {"id":"wanderer_matsue","name":"PLACEHOLDER young swordsman","role":"adventurer","faction":"free","home":"matsue","born":1846,"power":12,"reach":6,"traits":{"bravery":0.9,"greed":0.3}},
 {"id":"hunter_osaka","name":"PLACEHOLDER bounty hunter","role":"mercenary","faction":"free","home":"osaka","born":1835,"power":30,"reach":12,"min_fee":250,"traits":{"bravery":0.6,"greed":0.7}},
]
homes = ["osaka","osaka","osaka","edo","edo","edo","matsue","matsue","hiroshima","kobe","niigata","hakodate","sendai","nagoya","kanazawa","shimonoseki","fukuoka","kagoshima","kochi","takamatsu","kyoto","shizuoka"]
for n,h in enumerate(homes):
    A.append({"id":"merchant_%02d"%(n+1),"name":"PLACEHOLDER merchant %d"%(n+1),"role":"merchant","faction":"free","home":h,"born":1820+n,"money":800,"capacity":50,"reach":16})
script = [
 {"date":"1866-03-07","do":"event","kind":"alliance","place":"kyoto","text":"Satsuma and Choshu agree a secret alliance in Kyoto","major":True},
 {"date":"1866-03-20","do":"spawn","faction":"ronin","kind":"ronin band","from":"chugoku_hills","to":"gassan_toda","strength":40,"text":"a band of ronin gathers in the Chugoku hills"},
 {"date":"1866-07-18","do":"war","a":"shogunate","b":"choshu"},
 {"date":"1866-07-18","do":"join_war","faction":"aizu","side":"shogunate"},
 {"date":"1866-08-29","do":"death","agent":"tokugawa_iemochi","why":"illness at Osaka Castle"},
 {"date":"1866-10-10","do":"peace","a":"shogunate","b":"choshu"},
 {"date":"1866-10-10","do":"peace","a":"aizu","b":"choshu"},
 {"date":"1867-01-30","do":"event","kind":"court","place":"kyoto","text":"Emperor Komei dies in Kyoto","major":True},
 {"date":"1867-05-17","do":"death","agent":"takasugi_shinsaku","why":"tuberculosis"},
 {"date":"1867-11-09","do":"event","kind":"court","place":"kyoto","text":"the shogun returns power to the court","major":True},
 {"date":"1867-12-10","do":"death","agent":"sakamoto_ryoma","why":"killed in Kyoto"},
 {"date":"1868-01-03","do":"event","kind":"court","place":"kyoto","text":"the court declares imperial rule restored","major":True},
 {"date":"1868-01-27","do":"war","a":"shogunate","b":"satsuma"},
 {"date":"1868-01-27","do":"war","a":"shogunate","b":"choshu"},
 {"date":"1868-01-27","do":"join_war","faction":"aizu","side":"shogunate"},
 {"date":"1868-02-15","do":"join_war","faction":"tosa","side":"satsuma"},
]
for m in M.values():
    if "rice" in m.get("produce",{}): m["produce"]["rice"]=round(m["produce"]["rice"]*1.35,1)
world = {
 "_read_me":"Demo world for Auto-Life: Japan from 1866-03-01, the Bakumatsu. Real places and people; everything numeric is PROPOSED, event lines are PLACEHOLDER. Coordinates are pixels on BattleGame/lore/maps/japan.jpg. Neutral Kyushu towns are simplified into hizen; Tohoku into sendai.",
 "seed":1866,
 "calendar":{"start":[1866,3,1],"days_per_month":30,"months":12,
   "season_of_month":["winter","winter","spring","spring","spring","summer","summer","summer","autumn","autumn","autumn","winter"]},
 "speeds":{"road":22,"mountain":14,"sea":55,"sea_north":50},
 "rules":{"price_smoothing":0.15,"price_elasticity":0.7,"price_min":0.35,"price_max":5.0,"craft_markup":1.25,"days_cover":20,
   "transport_per_day":0.12,"flow_reach":16,"flow_per_pair":18,"fight_luck":0.3,"news_speed":1.5,"lair_bonus":1.2,"hero_death_chance":0.35,"max_events":4000,"spike_ratio":1.8,"siege_days_per_fort":6,"allegiance_every":10,"allegiance_reach":7,"defect_chance":0.12,"retake_cooldown":30,"march_every":20},
 "contract_rules":{"margin":1.3,"guard_share":0.5,"base_reward":100,"reward_per_strength":6,"raise_per_day":0.06,"per_loss":15,
   "escalate_days":8,"ask_again_days":15,"max_treasury_share":0.7,"player_hold_days":20},
 "war_goods":{"rifles":2.5,"blades":1.8,"rice":1.15,"iron":1.2},
 "lifespan":{"old_age":55,"death_per_year_after":0.03},
 "diplomacy":{"peace_after_days":300,"peace_chance":0.004,"war_chance":0.0},
 "goods":goods,"places":P,"links":L,"markets":M,"settlements":S,"sites":sites,"factions":F,"agents":A,"script":script,
 "seasonal_closures":[{"by":"sea_north","seasons":["winter"],"text_closed":"ice and storms close the northern sea routes","text_open":"the northern sea routes open for the year"}],
 "storyteller":{"calm_days":30,"events":[
   {"id":"typhoon","weight":3,"seasons":["summer","autumn"],"do":"storm","by":"sea","days":6,"spoils":"rice"},
   {"id":"rice_riot","weight":2,"do":"unrest","good":"rice","ratio":1.5},
   {"id":"ronin_rising","weight":2,"do":"spawn","faction":"ronin","kind":"ronin band","from_any":["kiso_valley","kii_mountains","tohoku_hills","kyushu_hills","chugoku_hills","ezo_wilds"],"to_any":["wild","fort"],"strength":18},
   {"id":"earthquake","weight":0.5,"do":"collapse","days":25}]},
 "floors":[{"role":"merchant","min":18,"template":{"faction":"free","money":500,"capacity":40,"reach":12}},
           {"role":"adventurer","min":3,"template":{"faction":"free","power":14,"reach":8}},
           {"role":"mercenary","min":3,"template":{"faction":"free","power":35,"reach":12,"min_fee":300}}],
}
json.dump(world, open(sys.argv[1],"w"), indent=1, ensure_ascii=False)
print(len(P),"places",len(L),"links",len(A),"agents")
