"""Conditional inversion and a separate fixed, pre-draw baseline. Python 3.9+."""
from itertools import product
from functools import lru_cache
from pathlib import Path
from collections import defaultdict
import argparse
import sqlite3
from align import HUT, SUB, read_sync
from lab import logs
from rolls import draw

def database():
    path=Path.home()/"AppData/Local/Firaxis Games/Sid Meier's Civilization VI/Cache/DebugGameplay.sqlite"
    db=sqlite3.connect(path.as_uri()+"?mode=ro&immutable=1",uri=True)
    try:
        return tuple(db.execute("""SELECT g.GoodyHutType,g.Weight,s.SubTypeGoodyHut,s.Weight,s.Turn
            FROM GoodyHuts g JOIN GoodyHutSubTypes s ON g.GoodyHutType=s.GoodyHut
            WHERE g.ImprovementType='IMPROVEMENT_GOODY_HUT' AND g.Weight>0 AND s.Weight>0
            ORDER BY g.rowid,s.rowid"""))
    finally:
        db.close()

OPTIONAL=('ONE_RELIC','HEAL','RESOURCES','GRANT_TRADER','ENVOY')
BASE={'ONE_RELIC','ENVOY'}

def pools(data,turn,speed,enabled):
    groups=defaultdict(list)
    for group,w,key,value,gate in data:
        name=key.removeprefix("GOODYHUT_")
        if turn>=gate*speed//100 and (name not in OPTIONAL or name in enabled):
            groups[group,w].append((name,value))
    return tuple((w,tuple(items)) for (_,w),items in groups.items())

def choose(values,x):
    for key,weight in values:
        if x<weight:
            return key
        x-=weight
    raise ValueError("draw outside pool")

def predict(data,turn,speed,seed):
    # No access to logged ranges, values or following events.
    groups=[(items,8*w) for w,items in pools(data,turn,speed,BASE)]
    n=sum(w for _,w in groups)
    if not n:
        return None
    state,x=draw(seed,n)
    items=choose(groups,x)
    m=sum(w for _,w in items)
    _,y=draw(state,m)
    return n,m,choose(items,y)

@lru_cache(maxsize=128)
def intervals(data,turn,speed):
    # Merge identical intervals; counts of configurations are not probabilities.
    index=defaultdict(set)
    for flags in product((False,True),repeat=len(OPTIONAL)):
        enabled={k for k,v in zip(OPTIONAL,flags) if v}
        groups=pools(data,turn,speed,enabled)
        for factors in product((4,8),repeat=len(groups)):
            weights=[w*f for (w,_),f in zip(groups,factors)]
            n=sum(weights)
            lo=0
            for (_,items),width in zip(groups,weights):
                m=sum(w for _,w in items)
                index[n,m].add((lo,lo+width,items))
                lo+=width
    return index

def infer(data,turn,speed,n,x,m,y):
    return sorted({choose(items,y) for lo,hi,items in intervals(data,turn,speed).get((n,m),())
                   if lo<=x<hi and 0<=y<m})

def pairs(path):
    rows=list(read_sync(path))
    seen=set()
    for a,b in zip(rows,rows[1:]):
        if a[4]!=HUT or b[4]!=SUB or a[0]!=b[0]:
            continue
        if draw(a[3],a[1])!=(b[3],a[2]) or draw(b[3],b[1])[1]!=b[2]:
            continue
        key=a[:4]+b[1:3]
        if key not in seen:
            seen.add(key)
            yield key

def report(data,samples,speed,verbose=False):
    fixed=covered=unique=0
    for t,n,x,s,m,y in samples:
        pred=predict(data,t,speed,s)
        candidates=infer(data,t,speed,n,x,m,y)
        covered+=bool(candidates)
        unique+=len(candidates)==1
        fixed+=bool(pred and pred[:2]==(n,m))
        if verbose:
            print(t,s,n,x,m,y,'|',','.join(candidates) or '?','| baseline:',pred)
    print(f'speed={speed} pairs={len(samples)} compatible={covered} single={unique} fixed_ranges={fixed}')

def crosscheck(data,path,speed):
    rows=list(read_sync(path))
    valid=set(pairs(path))
    hits=single=count=0
    for i,a in enumerate(rows[:-2]):
        b,c=rows[i+1:i+3]
        key=a[:4]+b[1:3]
        if a[4]!=HUT or b[4]!=SUB or key not in valid or b[0]!=a[0] or draw(a[3],a[1])!=(b[3],a[2]):
            continue
        if c[0]!=a[0] or draw(b[3],b[1])[0]!=c[3]:
            continue
        if c[4]=='Choosing a Relic':
            expected='ONE_RELIC'
        elif c[4] in ('Choosing random civic boost to grant based on era','Choosing random tech boost to grant based on era'):
            more=i+3<len(rows) and rows[i+3][4]==c[4] and rows[i+3][0]==a[0] and draw(c[3],c[1])[0]==rows[i+3][3]
            kind='CIVIC' if 'civic' in c[4] else 'TECH'
            expected=f'TWO_{kind}_BOOSTS' if more else f'ONE_{kind}_BOOST'
        else:
            continue
        valid.remove(key)
        t,n,x,s,m,y=key
        options=infer(data,t,speed,n,x,m,y)
        count+=1
        hits+=expected in options
        single+=options==[expected]
    print(f'following_events={count} included={hits} sole_match={single}')

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('csv',type=Path,nargs='?',default=logs/'RandCalls.csv')
    parser.add_argument('--speed',type=int,default=67)
    parser.add_argument('--compare',action='store_true')
    args=parser.parse_args()
    data=database()
    samples=list(pairs(args.csv))
    report(data,samples,args.speed,True)
    crosscheck(data,args.csv,args.speed)
    if args.compare:
        for speed in (50,67,100,150,300):
            if speed!=args.speed:
                report(data,samples,speed)
