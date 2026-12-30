"""Independent 3-mode audit. Read-only against the installed game and production code.
Run: python -B test_area/mode_matrix_audit.py [--snapshot PATH]
No gameplay, no writes to installed mod, no claim of independent engine validation.
"""
from pathlib import Path
import argparse, csv, ctypes, hashlib, itertools, json, os, xml.etree.ElementTree as ET
from collections import Counter
from reward_pool import DEFAULT, read_rules

ROOT=Path(__file__).resolve().parents[1]
MODE_FILES={
 "B":("GAMEMODE_BARBARIAN_CLANS","BarbarianClansMode","BarbarianClansMode_ConfigData.xml","BarbarianClansMode_GameplayData.xml"),
 "S":("GAMEMODE_SECRETSOCIETIES","Ethiopia","Ethiopia_ConfigData.xml","Ethiopia_SecretSocieties_MODE.xml"),
 "M":("GAMEMODE_MONOPOLIES","KublaiKhan_Vietnam","KublaiKhan_Vietnam_ConfigData.xml","KublaiKhan_Vietnam_Monopolies_MODE.xml")
}
def scan_xml(root):
 out={}
 for key,(config,dlc,cfile,gfile) in MODE_FILES.items():
  p=root/"DLC"/dlc/"Data"; cfg=ET.parse(p/cfile).getroot()
  flag=[r.attrib for r in cfg.findall(".//Parameters/Row") if r.get("ConfigurationId")==config]
  if not flag: flag=[e.attrib for e in cfg.iter() if e.get("ConfigurationId")==config and e.get("ParameterId")]
  assert flag,config
  # all mode-related XML, excluding base DLC files that apply regardless of mode.
  paths=[f for f in p.glob("*.xml") if ("MODE" in f.name.upper() or dlc=="BarbarianClansMode")]
  edits={}
  for f in paths:
   doc=ET.parse(f).getroot()
   for t in ("GoodyHuts","GoodyHutSubTypes","GoodyHutSubTypes_XP2"):
    rows=doc.findall(".//"+t)
    if rows: edits[f.name+":"+t]=sum(len(x) for x in rows)
  game=ET.parse(p/gfile).getroot()
  out[key]={"config":config,"files_checked":len(paths),"reward_table_edits":edits,
            "file_sha256":hashlib.sha256((p/gfile).read_bytes()).hexdigest()}
  if key=="S":
   out[key]["village_discovery_rows"]=[{k:v for k,v in x.attrib.items() if k in ("SecretSocietyType","DiscoverAtGoodyHutBaseChance")}
    for x in game.iter() if x.get("DiscoverAtGoodyHutBaseChance") is not None]
  if key=="M":
   out[key]["product_slots"]=[x.attrib for x in game.findall(".//GreatWork_ValidSubTypes/Row") if x.get("GreatWorkSlotType")=="GREATWORKSLOT_PRODUCT"]
 return out

def lua_value(x):
 if x is None: return "nil"
 if isinstance(x,bool):return str(x).lower()
 if isinstance(x,(int,float)):return str(x)
 if isinstance(x,str):return json.dumps(x,ensure_ascii=False)
 if isinstance(x,list):return "{"+",".join(map(lua_value,x))+"}"
 return "{"+",".join("["+lua_value(str(k))+"]="+lua_value(v) for k,v in x.items())+"}"

def mock_matrix(root):
 cat=read_rules(root,"gs")
 g=[dict(v,Weight=int(v["Weight"]),ImprovementType=v.get("ImprovementType","IMPROVEMENT_GOODY_HUT")) for v in cat["groups"].values()]
 rows=[dict(x,Weight=x["weight"],Turn=int(x.get("Turn",0)),Heal=int(x.get("Heal",0))) for x in cat["rows"]]
 x2=[dict(x["xp2"],SubTypeGoodyHut=x["id"]) for x in rows if x["xp2"]]
 d=Path(os.environ["USERPROFILE"])/"AppData/Local/Programs/MiKTeX/miktex/bin/x64"
 with os.add_dll_directory(str(d)):
  dll=ctypes.CDLL(str(next(d.glob("*lua53.dll"))))
 P=ctypes.c_void_p; dll.luaL_newstate.restype=P
 dll.luaL_openlibs.argtypes=[P];dll.luaL_loadstring.argtypes=[P,ctypes.c_char_p];dll.lua_pcallk.argtypes=[P,ctypes.c_int,ctypes.c_int,ctypes.c_int,ctypes.c_ssize_t,P]
 dll.lua_tolstring.argtypes=[P,ctypes.c_int,P];dll.lua_tolstring.restype=ctypes.c_char_p
 dll.lua_getglobal.argtypes=[P,ctypes.c_char_p];dll.lua_close.argtypes=[P]
 L=dll.luaL_newstate();dll.luaL_openlibs(L)
 source=(ROOT/"Mod/VillageLens/VLMath.lua").read_text(encoding="utf-8-sig")+"\n"+(ROOT/"Mod/VillageLens/VLForecast.lua").read_text(encoding="utf-8-sig")
 matrix=r'''
local cfg={}
GameConfiguration={GetValue=function(k) return cfg[k] end}
local function iter(rows)
 return function() local i=0; return function() i=i+1 return rows[i] end end
end
GameInfo={GoodyHuts=iter(GROUPS),GoodyHutSubTypes=iter(ROWS),GoodyHutSubTypes_XP2=iter(XP2)}
local out={}
local F=VLForecast
local keys={"GAMEMODE_BARBARIAN_CLANS","GAMEMODE_SECRETSOCIETIES","GAMEMODE_MONOPOLIES"}
local states={
 {turn=1,speed=100,hasCity=false,hurt=false,hasUnit=true,canXP=true,hasRelicSlot=false,hasTradeSlot=false,hasMetCityState=false,hasStrategicResource=false,history={}},
 {turn=30,speed=67,hasCity=true,hurt=true,hasUnit=true,canXP=true,hasRelicSlot=true,hasTradeSlot=true,hasMetCityState=true,hasStrategicResource=true,history={}},
 {turn=80,speed=100,hasCity=true,hurt=false,hasUnit=true,canXP=false,hasRelicSlot=false,hasTradeSlot=false,hasMetCityState=false,hasStrategicResource=false,history={GOODYHUT_GOLD=50,GOODYHUT_CULTURE=7}}
}
local base={}
for mask=0,7 do
 for i=1,3 do cfg[keys[i]]=math.floor(mask/2^(i-1))%2 end
 local mode=cfg[keys[2]]==1
 local tested,idsChanged,postFailures,preChanges=0,0,0,0
 for ix,opts in ipairs(states) do
  local st=F.inspect(nil,{},opts)
  assert(st.secretSocieties==mode,"mode secret detection")
  local pool=F.poolForState(st)
  for i=0,511 do
   local start=(i*2654435761)%4294967296
   local pred=F.rollDetailed(pool,start,st.secretSocieties,nil,st.speed)
   assert(pred and pred.id,"empty pool")
   local ref=F.rollDetailed(pool,start,false,nil,st.speed)
   local pre=F.rollDetailed(pool,VLMath.step(start),false,nil,st.speed)
   if pred.id~=ref.id then idsChanged=idsChanged+1 end
   if pred.afterSeed~=(mode and VLMath.step(ref.afterSeed) or ref.afterSeed) then postFailures=postFailures+1 end
   if pre.id~=ref.id then preChanges=preChanges+1 end
   tested=tested+1
  end
 end
 out[#out+1]=table.concat({mask,cfg[keys[1]],cfg[keys[2]],cfg[keys[3]],tested,idsChanged,postFailures,preChanges},",")
end
cfg[keys[2]]=1
local neg=F.inspect(nil,{}, {hasTechBoost=false,hasCivicBoost=false,hasFreeTech=false,secretSocieties=false})
out[#out+1]="override,"..tostring(neg.hasTechBoost)..","..tostring(neg.hasCivicBoost)..","..tostring(neg.hasFreeTech)..","..tostring(neg.secretSocieties)
-- Mode-specific eligibility mock: clan->unmet city-state->met city-state.
local minor={GetID=function() return 5 end,GetInfluence=function() return {CanReceiveInfluence=function() return canInfluence end} end}
local met=false
local player={GetID=function()return 0 end,GetDiplomacy=function()return {HasMet=function()return met end}end}
PlayerManager={GetAliveMinors=function()return {minor}end}
canInfluence=false;local clan=F.inspect(player,{},{}).hasMetCityState
canInfluence=true;local unmet=F.inspect(player,{},{}).hasMetCityState
met=true;local accepted=F.inspect(player,{},{}).hasMetCityState
out[#out+1]="clans,"..tostring(clan)..","..tostring(unmet)..","..tostring(accepted)
-- Mock actual slot API at a single stock exchange/obelisque.
local slotType=1
GameInfo.GreatWork_ValidSubTypes=iter({{GreatWorkObjectType="GREATWORKOBJECT_RELIC",GreatWorkSlotType="GREATWORKSLOT_PALACE"},{GreatWorkObjectType="GREATWORKOBJECT_PRODUCT",GreatWorkSlotType="GREATWORKSLOT_PRODUCT"}})
GameInfo.GreatWorkSlotTypes={[1]={GreatWorkSlotType="GREATWORKSLOT_PRODUCT"},[2]={GreatWorkSlotType="GREATWORKSLOT_PALACE"}}
GameInfo.Buildings=iter({{Index=0}})
local bldg={HasBuilding=function()return true end,GetNumGreatWorkSlots=function()return 1 end,GetGreatWorkInSlot=function()return -1 end,GetGreatWorkSlotType=function()return slotType end}
player.GetCities=function() return {GetCount=function()return 1 end,Members=function()local seen=false;return function()if not seen then seen=true;return 1,{GetBuildings=function()return bldg end}end end end}end
local product=F.inspect(player,{},{}).hasRelicSlot
slotType=2;local palace=F.inspect(player,{},{}).hasRelicSlot
out[#out+1]="slots,"..tostring(product)..","..tostring(palace)
mode_result=table.concat(out,"\n")
'''
 try:
  full=source+"\nGROUPS="+lua_value(g)+"\nROWS="+lua_value(rows)+"\nXP2="+lua_value(x2)+"\n"+matrix
  if dll.luaL_loadstring(L,full.encode()) or dll.lua_pcallk(L,0,0,0,0,None):raise RuntimeError(dll.lua_tolstring(L,-1,None).decode())
  dll.lua_getglobal(L,b"mode_result");txt=dll.lua_tolstring(L,-1,None).decode()
 finally: dll.lua_close(L)
 result=txt.splitlines()
 rowsout=[]
 for line in result[:8]:
  mask,b,s,m,n,changed,err,pre=map(int,line.split(","))
  rowsout.append({"mask_BSM":f"{b}{s}{m}","model_samples":n,"direct_reward_changes_vs_same_state_no_society":changed,"post_seed_rule_failures":err,"pre_offset_changes":pre})
 return {"matrix":rowsout,"diagnostics":result[8:],"scope":"production Lua with mocked state; no game-engine interactions observed"}

def step(s):return (s*1103515245+12345)&0xffffffff
def log_rows(p):
 with p.open(encoding="utf-8-sig",errors="replace",newline="") as f:
  for r in csv.reader(f,skipinitialspace=True):
   if len(r)<6 or r[4].strip()!="sync":continue
   try:
    t,n,v,s=map(int,r[:4]); yield (t,n,v,s&0xffffffff,r[5].strip())
   except ValueError:continue
def linked(a,b):return a[0]==b[0] and step(a[3])==b[3] and ((step(a[3])>>16)*a[1]//65536)==a[2] and ((step(b[3])>>16)*b[1]//65536)==b[2]
DETAILS=("choosing random tech boost","choosing random civic boost","choosing a relic","choosing a citizen name")
def observed(files):
 pairs={}
 for p in files:
  rows=list(log_rows(p))
  for i,a in enumerate(rows[:-1]):
   b=rows[i+1]
   if a[-1]!="Choosing a Goody Hut Type" or b[-1]!="Choosing a Sub Type" or not linked(a,b):continue
   key=(a[:4],b[:4]);which=pairs.setdefault(key,set())
   if i and linked(rows[i-1],a) and "secret society" in rows[i-1][-1].lower():which.add("preceding_adjacent")
   prev=b
   for j in range(i+2,min(i+6,len(rows))):
    c=rows[j]
    if not linked(prev,c):break
    label=c[-1].lower()
    if "secret society" in label:
     which.add("following_"+str(j-i-1));break
    if not label.startswith(DETAILS):break
    prev=c
 counts=Counter()
 for states in pairs.values():
  for k in states:counts[k]+=1
 return {"archive_files":len(files),"unique_reward_pairs":len(pairs),"adjacent_secret_calls":dict(counts),"pairs_with_following":sum(any(x.startswith("following") for x in s) for s in pairs.values()),"pairs_with_preceding":sum("preceding_adjacent" in s for s in pairs.values()),"note":"deduplicated across cumulative logs; adjacency only, not proof of player or mode flags"}

def main():
 ap=argparse.ArgumentParser();ap.add_argument("--game-root",type=Path,default=DEFAULT);ap.add_argument("--snapshot",type=Path)
 args=ap.parse_args()
 logs=list(args.snapshot.glob("RandCalls.csv")) if args.snapshot else sorted((ROOT/"snapshot").rglob("RandCalls.csv"))
 result={"xml":scan_xml(args.game_root),"mock":mock_matrix(args.game_root),"archive_observation":observed(logs)}
 print(json.dumps(result,ensure_ascii=False,indent=2))
if __name__=="__main__":main()
