"""First-turn Rome experiment, zero city-states. No game writes."""
from rolls import draw
from lab import logs
from align import read_sync,HUT
from collections import Counter
import sys

def forecast(seed,city,history):
    choices=[
        ('C',([('relic',15)] if city else [])+[('civic',55)]),
        ('G',[('gold',55)] if city else []),
        ('M',([('scout',35)] if city else [])+[('xp',20)]),
        ('S',[('tech',55)]),
        ('P',[('population',40),('builder',35)] if city else [])]
    used=Counter(history)
    weights=[800>>used[k] if items else 0 for k,items in choices]
    n=sum(weights)
    if not n: raise ValueError('empty scenario')
    a,x=draw(seed,n)
    idx=next(i for i in range(5) if sum(weights[:i+1])>x)
    key,items=choices[idx]
    m=sum(w for _,w in items)
    b,y=draw(a,m)
    return key,items[0 if y<items[0][1] else -1][0],n,x,m,y

if __name__=='__main__':
    rows=list(read_sync(logs/'RandCalls.csv'))
    for r in rows[-4:]: print(r)
    seed=draw(rows[-1][3],1)[0]
    print('before',seed,forecast(seed,True,sys.argv[1] if len(sys.argv)>1 else ''))
    print((logs/'Lua.log').read_text(errors='replace').splitlines()[-2:])
