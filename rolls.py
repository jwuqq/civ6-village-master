"""Replay logged two-stage draws or compare hypothetical shifts, with explicit ranges."""
import csv,sys,io
from lab import logs,root
def draw(state,n):
    if n<=0: raise ValueError("Range must be positive")
    state=(1103515245*state+12345)%4294967296
    return state,((state>>16)*n)//65536
def pair(state,n,m):
    s,x=draw(state,n)
    t,y=draw(s,m)
    return x,y
def replay(path):
    lines=path.read_bytes().decode('utf-8-sig','replace').splitlines()
    rows=[a for a in csv.reader(lines,skipinitialspace=True) if len(a)>=6 and a[4]=='sync']
    found=ok=0
    for i,a in enumerate(rows[:-1]):
        if a[5]!='Choosing a Goody Hut Type': continue
        b=rows[i+1]
        if b[5]!='Choosing a Sub Type': continue
        found+=1
        n,m=int(a[1]),int(b[1])
        x,y=pair(int(a[3]),n,m)
        hit=(x,y)==(int(a[2]),int(b[2])) and draw(int(a[3]),n)[0]==int(b[3])
        ok+=hit
        print('Turn',a[0], 'rolls',x,'/',n,y,'/',m,'OK' if hit else 'MISMATCH','next:',rows[i+2][5] if i+2<len(rows) else '?')
    print('Matched pairs:',ok,'/',found)
    return ok,found
if __name__=='__main__':
    if len(sys.argv)==1: replay(logs/'RandCalls.csv')
    else:
        s,n,m,limit=map(int,sys.argv[1:])
        for k in range(limit+1):
            print('offset',k,'rolls',*pair(s,n,m))
            s=draw(s,1)[0]
