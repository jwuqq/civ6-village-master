"""VillageLab: ruleset-aware goody hut catalog and conservative eligibility audit.
Reads installed XML without modifying it. Does not claim engine-exact filtering/RNG.
"""
from pathlib import Path
from dataclasses import dataclass
import xml.etree.ElementTree as ET
import hashlib, json, argparse

DEFAULT = Path(r"D:\steam\steamapps\common\Sid Meier's Civilization VI")
BASE = "Base/Assets/Gameplay/Data/GoodyHuts.xml"
XP2 = "DLC/Expansion2/Data/Expansion2_GoodyHuts.xml"
LABELS = {
    "ONE_RELIC":"relic", "TWO_CIVIC_BOOSTS":"civic_boost", "ONE_CIVIC_BOOST":"civic_boost",
    "LARGE_GOLD":"gold", "MEDIUM_GOLD":"gold","SMALL_GOLD":"gold",
    "LARGE_FAITH":"faith","MEDIUM_FAITH":"faith","SMALL_FAITH":"faith",
    "GRANT_SCOUT":"scout","GRANT_UPGRADE":"unit_upgrade","GRANT_EXPERIENCE":"experience","HEAL":"heal",
    "ONE_TECH":"technology","TWO_TECH_BOOSTS":"tech_boost","ONE_TECH_BOOST":"tech_boost",
    "ADD_POP":"population","GRANT_BUILDER":"builder","GRANT_TRADER":"trader","GRANT_SETTLER":"settler",
    "GOVERNOR_TITLE":"governor","ENVOY":"envoy","FAVOR":"favor","RESOURCES":"strategic_resource",
}
def yes(v): return str(v).lower() in {"1","true"}
def read_rules(root=DEFAULT, ruleset="gs"):
    if ruleset not in {"base","rf","gs"}: raise ValueError(ruleset)
    groups, rows, xp2, sources = {}, {}, {}, {}
    for rel in ([BASE,XP2] if ruleset=="gs" else [BASE]):
        raw=(Path(root)/rel).read_bytes()
        sources[rel]=hashlib.sha256(raw).hexdigest()
        doc=ET.fromstring(raw)
        for table,key,db in (("GoodyHuts","GoodyHutType",groups),("GoodyHutSubTypes","SubTypeGoodyHut",rows),("GoodyHutSubTypes_XP2","SubTypeGoodyHut",xp2)):
            node=doc.find(table)
            if node is None: continue
            for item in node:
                if item.tag=="Row":
                    row=dict(item.attrib)
                    row.update({child.tag:child.text for child in item})
                    if row[key] in db: raise ValueError("duplicate "+row[key])
                    db[row[key]]=row
                elif item.tag=="Update":
                    where=item.find("Where").attrib
                    elem=item.find("Set")
                    patch=dict(elem.attrib);patch.update({c.tag:c.text for c in elem})
                    matches=[r for r in db.values() if all(r.get(k)==v for k,v in where.items())]
                    if not matches: raise ValueError("unmatched update "+str(where))
                    for r in matches:r.update(patch)
                else: raise ValueError("unsupported operation "+item.tag)
    groups={k:v for k,v in groups.items() if v.get("ImprovementType","IMPROVEMENT_GOODY_HUT")=="IMPROVEMENT_GOODY_HUT"}
    rows=[dict(v,id=k,label=LABELS[k.removeprefix("GOODYHUT_")],weight=int(v["Weight"]),xp2=xp2.get(k,{})) for k,v in rows.items() if v["GoodyHut"] in groups]
    return {"ruleset":ruleset,"sources_sha256":sources,"groups":groups,"rows":rows,
            "counts":{"groups":len(groups),"rows":len(rows),"positive":sum(r["weight"]>0 for r in rows),
                      "labels":len({r["label"] for r in rows if r["weight"]>0})}}
@dataclass
class State:
    turn:int=1
    speed:int=100
    city:bool|None=None
    unit:bool|None=None
    hurt:bool|None=None
    city_state:bool|None=None
    trade_slot:bool|None=None
    strategic_resource:bool|None=None
    relic_slot:bool|None=None
    technology_available:bool|None=None
    civic_available:bool|None=None
def eligibility(row,s):
    denied=[];uncertain=[]
    def req(flag,name):
        if flag is False: denied.append(name)
        elif flag is None: uncertain.append(name)
    if row["weight"]<=0: denied.append("zero_weight")
    # Speed scaling is the existing predictor's hypothesis, not engine-proven.
    if s.turn < int(row.get("Turn",0))*s.speed//100: denied.append("turn_gate_candidate")
    for attr,flag,name in (("MinOneCity",s.city,"city"),("RequiresUnit",s.unit,"unit"),("Relic",s.relic_slot,"relic_slot"),("Trader",s.trade_slot,"trade_slot")):
        if yes(row.get(attr,False)): req(flag,name)
    if int(row.get("Heal",0))>0: req(s.hurt,"hurt")
    if yes(row["xp2"].get("CityState",False)): req(s.city_state,"city_state")
    if yes(row["xp2"].get("StrategicResources",False)): req(s.strategic_resource,"strategic_resource")
    if row["label"] in {"technology","tech_boost"}: req(s.technology_available,"technology_available")
    if row["label"]=="civic_boost": req(s.civic_available,"civic_available")
    return {"status":"excluded" if denied else ("unknown" if uncertain else "candidate"),
            "excluded_by":denied,"unknown":uncertain}
def evaluate(data,state):
    return [dict(id=r["id"],label=r["label"],group=r["GoodyHut"],weight=r["weight"],turn=int(r.get("Turn",0)),**eligibility(r,state)) for r in data["rows"]]
def selftest(root):
    b=read_rules(root,"base"); r=read_rules(root,"rf"); g=read_rules(root,"gs")
    assert b["counts"]=={"groups":6,"rows":20,"positive":18,"labels":12}
    assert r["rows"]==b["rows"]
    assert g["counts"]=={"groups":7,"rows":24,"positive":22,"labels":16}
    by={x["id"]:x for x in g["rows"]}
    for key,val in {"GRANT_SCOUT":35,"GRANT_EXPERIENCE":20,"HEAL":25,"RESOURCES":20,"GOVERNOR_TITLE":15,"ENVOY":40,"FAVOR":45}.items():
        assert by["GOODYHUT_"+key]["weight"]==val
    def status(key,state):return eligibility(by["GOODYHUT_"+key],state)["status"]
    all_yes=State(turn=100,city=True,unit=True,hurt=True,city_state=True,trade_slot=True,strategic_resource=True,relic_slot=True,technology_available=True,civic_available=True)
    assert sum(x["status"]=="candidate" for x in evaluate(g,all_yes))==22
    for k in ("GRANT_SETTLER","GRANT_UPGRADE"):assert status(k,all_yes)=="excluded"
    assert status("GRANT_TRADER",State(turn=100,city=True,unit=True,trade_slot=False))=="excluded"
    assert status("GRANT_TRADER",State(turn=100,city=True,unit=True))=="unknown"
    assert status("GRANT_TRADER",State(turn=100,city=True,unit=True,trade_slot=True))=="candidate"
    assert status("RESOURCES",State(turn=100,strategic_resource=False))=="excluded"
    assert status("RESOURCES",State(turn=100,strategic_resource=True))=="candidate"
    assert status("ENVOY",State(turn=100,city_state=False))=="excluded"
    assert status("ENVOY",State(turn=100,city_state=True))=="candidate"
    assert status("GOVERNOR_TITLE",State(turn=29))=="excluded"
    assert status("GOVERNOR_TITLE",State(turn=30))=="candidate"
    assert status("HEAL",State(turn=1,unit=True,hurt=False))=="excluded"
    assert status("HEAL",State(turn=1,unit=True,hurt=True))=="candidate"
    return {"base":b["counts"],"rf":r["counts"],"gs":g["counts"],"tests":"PASS","scope":"XML merge and conservative eligibility only; not engine validation"}
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--game",type=Path,default=DEFAULT);p.add_argument("--out",type=Path);p.add_argument("--selftest",action="store_true")
    a=p.parse_args();result=selftest(a.game)
    if a.out:
        catalogs={x:read_rules(a.game,x) for x in ["base","rf","gs"]}
        a.out.write_text(json.dumps({"validation":result,"catalogs":catalogs,"examples":{"turn1_unknown":evaluate(catalogs["gs"],State()),"turn1_no_city":evaluate(catalogs["gs"],State(city=False,unit=True,hurt=False))}},ensure_ascii=False,indent=2),encoding="utf-8")
    print(json.dumps(result,indent=2))