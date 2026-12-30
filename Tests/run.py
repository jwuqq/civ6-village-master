import ctypes,os,pathlib
d=pathlib.Path(os.environ['USERPROFILE'])/'AppData/Local/Programs/MiKTeX/miktex/bin/x64'
handle=os.add_dll_directory(str(d))
lua=ctypes.CDLL(str(next(d.glob('*lua53.dll'))))
import xml.etree.ElementTree as ET, tempfile,sys,csv
root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root))
import lab
os.chdir(root/'Mod/VillageLens')
for f in ET.parse('VillageLens.modinfo').findall('Files/File'): assert pathlib.Path(f.text).exists()
ET.parse('VillageLens.xml')
P=ctypes.c_void_p
lua.luaL_newstate.restype=P
L=P(lua.luaL_newstate())
lua.luaL_openlibs(L)
lua.lua_tolstring.restype=ctypes.c_char_p
def run(s):
    if lua.luaL_loadstring(L,s.encode()) or lua.lua_pcallk(L,0,0,0,0,None): raise Exception(lua.lua_tolstring(L,-1,None))
run('\n'.join((root/'Tests'/name).read_text(encoding='utf-8-sig') for name in ('mock.lua','forecast.lua')))
with tempfile.TemporaryDirectory() as t:
    t=pathlib.Path(t)
    (t/'t.csv').write_text("trial,key,route,reward\n"+''.join(f'{i},1/0/3/0/10/0:1:0:2,D,gold\n{i},1/0/3/0/10/0:1:0:2,1@2,{i}\n' for i in range(3)))
    lab.export(t/'t.csv',t/'out.lua')
    run((t/'out.lua').read_text()+'assert(VLBook["1/0/3/0/10/0:1:0:2"].D=="gold" and not VLBook["1/0/3/0/10/0:1:0:2"]["1@2"])')
p=lab.logs/'RandCalls.csv'
try:
    p.open("rb").close()
except OSError:
    p=root/'snapshot/RandCalls.csv'
lab.audit(p)
with p.open(encoding='utf-8-sig',errors='replace') as f:
    data=[int(r[3]) for r in csv.reader(f,skipinitialspace=True) if len(r)>5 and r[4]=='sync']
for s in set(data+[0,2**32-1,2**31]):
    run(f'assert(VLMath.step({s})=={(s*1103515245+12345)%2**32})')
print("Lua, XML, route book and seed replay passed")

for seed in range(512):
    a=(seed*1103515245+12345)%2**32
    b=(a*1103515245+12345)%2**32
    x=(a>>16)*1200//65536
    m=85 if x<800 else 25
    y=(b>>16)*m//65536
    reward="HEAL" if m==25 else ("SMALL_GOLD" if y<55 else "MEDIUM_GOLD")
    run(f'local id,n,x,m,y=VLForecast.roll(VLForecast.pool(20,true,true,67),{seed}); assert(id=="GOODYHUT_{reward}" and n==1200 and x=={x} and m=={m} and y=={y})')
print("512 forecast calculations passed")

assert ET.parse('RangeConfig.xml').find('Maps/Row').get('File')=='VillageRange.lua'
run((root/'Tests/range.lua').read_text(encoding='utf-8-sig'))

from score import score
trial=["VL|BEFORE|k|a","VL|CHECK|k|a|a|hit"]
assert score(trial*2)==(1,1,0,0)
assert score(trial+["VL|BEFORE|k|a","VL|CHECK|k|a|b|miss"])==(0,0,1,0)
assert score(trial[1:])==(0,0,0,1)
print("Trial scoring passed")
if '--clock' in sys.argv:
    run("Controls.RangeClock={RegisterEndCallback=function(self,f) self.f=f end,SetToBeginning=function() end,Play=function() end}; tick=function() Controls.RangeClock.f() end; ContextPtr.SetUpdate=function() end")
if '--no-warrior' in sys.argv: run("noWarrior=true")
if '--events' in sys.argv: run('tick=function() Events.GameCoreEventPublishComplete.run() end; ContextPtr.SetUpdate=function() end')
run((root/'Tests/auto.lua').read_text(encoding='utf-8-sig'))

from mixed_report import parse
lua.lua_getglobal(L,b'autoLog')
lines=lua.lua_tolstring(L,-1,None).decode().splitlines()
trial,=parse(lines)
assert trial["status"]=="complete"
assert [r["condition"] for r in trial["rows"]]==["no_city"]*2+["city"]*2+["city" if "--no-warrior" in sys.argv else "after_warrior"]*2
assert all(r["result"] in ("hit","miss") for r in trial["rows"])
assert len(parse(lines*2))==2
part,=parse([line for line in lines if "VL|CHECK" not in line and "VL|AUTO|complete" not in line])
assert part["status"]=="interrupted" and all(r["result"]=="unpaired" for r in part["rows"])
print("Mixed log parser passed")
