"""Rome, no city, turn one. Reconstruct six visits from one seed, then compare."""
import sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root))
from rolls import draw
from rome import forecast
history=""
from align import read_sync,HUT,SUB
folder=root/'snapshot/Rome-NoCity-6'
rows=list(read_sync(folder/'RandCalls.csv'))
events=[line.split('VL|GoodyHutReward|')[1].split('|') for line in (folder/'Lua.log').read_text(errors='replace').splitlines() if 'VL|GoodyHutReward|' in line]
i=next(j for j,r in enumerate(rows) if r[4]==HUT)
seed=1098262189
weights=[800,800,800]
labels=['civic','experience','tech']
hashes=[-1593446804,-897059678,51039867]
assert len(events)==6
for k,event in enumerate(events):
    n=sum(weights)
    a,x=draw(seed,n)
    g=next(j for j in range(3) if x<sum(weights[:j+1]))
    m=[55,20,55][g]
    b,y=draw(a,m)
    key,guess,*values=forecast(seed,False,history)
    assert values==[n,x,m,y] and guess==["civic","xp","tech"][g]
    history+=key
    assert rows[i][1:5]==(n,x,seed,HUT)
    assert rows[i+1][1:5]==(m,y,a,SUB)
    assert int(event[-1])==hashes[g]
    print(k+1,labels[g],n,x,m,y)
    seed=b
    i+=2
    if g!=1:
        assert 'boost' in rows[i][4] and rows[i][3]==seed
        seed=draw(seed,1)[0]
        i+=1
    assert int(event[2])%2**32==seed
    weights[g]//=2
