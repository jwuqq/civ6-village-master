"""Evaluate hypothetical group weights on paired draws. No reward labels inferred."""
from pathlib import Path
import sys,sqlite3
from align import read_sync,HUT,SUB
from rolls import draw
from lab import logs

def rules():
    path=Path.home()/"AppData/Local/Firaxis Games/Sid Meier's Civilization VI/Cache/DebugGameplay.sqlite"
    db=sqlite3.connect(path.as_uri()+"?mode=ro&immutable=1",uri=True)
    try:
        return list(db.execute("""SELECT g.GoodyHutType,g.Weight,s.Weight,s.Turn,s.MinOneCity,s.Heal
            FROM GoodyHuts g JOIN GoodyHutSubTypes s ON g.GoodyHutType=s.GoodyHut
            WHERE g.ImprovementType='IMPROVEMENT_GOODY_HUT' AND g.Weight>0 AND s.Weight>0
            ORDER BY g.rowid,s.rowid"""))
    finally:
        db.close()

def scenario(data,turn,city,hurt,mode,seed):
    groups={}
    for key,w,v,t,c,h in data:
        if turn>=t and (city or not c) and (hurt or not h):
            groups[key]=(w,groups.get(key,(0,0))[1]+v,groups.get(key,(0,0,0))[2]+1)
    total=0
    limits=[]
    for w,v,count in groups.values():
        total+=w*v if mode=="product" else w*4*count if mode=="count4" else w*8
        limits.append((total,v))
    if total:
        _,x=draw(seed,total)
        return total,next(v for limit,v in limits if x<limit)

def check(path):
    data=rules()
    rows=list(read_sync(path))
    pairs=[]
    for a,b in zip(rows,rows[1:]):
        if a[4]==HUT and b[4]==SUB and a[0]==b[0] and draw(a[3],a[1])==(b[3],a[2]) and draw(b[3],b[1])[1]==b[2]:
            pairs.append((a[0],a[3],a[1],b[1]))
    for mode in ("product","flat8","count4"):
        for flexible in (False,True):
            hits=0
            for turn,seed,n,m in pairs:
                states=[(True,False)] if not flexible else [(c,h) for c in (True,False) for h in (True,False)]
                hits+=any(scenario(data,turn,c,h,mode,seed)==(n,m) for c,h in states)
            print(mode,"any city/damage" if flexible else "city + healthy",hits,"/",len(pairs))
if __name__=="__main__":
    check(Path(sys.argv[1]) if len(sys.argv)>1 else logs/"RandCalls.csv")
