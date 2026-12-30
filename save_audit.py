"""Read-only Civ6 autosave to RandCalls alignment. No save is rewritten."""
import csv,re,struct,zlib,sys
from pathlib import Path
def step(seed): return (1103515245*seed+12345)%4294967296
def body(p):
    data=p.read_bytes()
    if not data.startswith(b'CIV6'): raise ValueError(p.name)
    for m in re.finditer(b'\x00\x00\x01\x00\x78[\x9c\xda\x01]',data):
        pos=m.start()+4
        z=zlib.decompressobj()
        d=bytearray()
        try:
            while pos<len(data) and not z.eof:
                n=int.from_bytes(data[pos-4:pos],'little')
                if not 0<n<=65536:break
                d.extend(z.decompress(data[pos:pos+n],134217728-len(d)))
                if len(d)>=134217728:raise ValueError("oversized save")
                pos+=n+4
        except zlib.error:continue
        if len(d)>1000000:return d
    raise ValueError("unsupported save "+p.name)
def audit(folder):
    with (folder/'RandCalls.csv').open(encoding='utf-8-sig',errors='replace') as f:
        r=[x for x in csv.reader(f,skipinitialspace=True) if len(x)>=6 and x[4]=='sync']
    seeds=[int(x[3]) for x in r]
    segments=[0]+[i for i in range(1,len(r)) if step(seeds[i-1])!=seeds[i]]+[len(r)]
    matched={}
    for p in sorted(folder.glob('AutoSave_*.Civ6Save')):
        turn=int(p.stem.split('_')[-1])
        if turn<=1:continue
        data=body(p)
        hits=[i for i in range(1,len(r)) if int(r[i][0])==turn and int(r[i-1][0])!=turn and struct.pack('<I',seeds[i]) in data]
        if len(hits)==1:matched[hits[0]]=turn
    print('Segment,turns with start-seed match')
    for start,end in zip(segments,segments[1:]):
        anchors={i:t for i,t in matched.items() if start<=i<end}
        if not anchors:continue
        print(start+1,list(anchors.values()))
        print('turn,save_match,offset_from_first_sync,range1,value1,range2,value2,next_event')
        for i in range(start,end-1):
            a,b=r[i:i+2]
            if a[5]!='Choosing a Goody Hut Type' or b[5]!='Choosing a Sub Type':continue
            j=i
            while j>start and r[j-1][0]==a[0]:j-=1
            state=seeds[j]
            for k in range(j,i+2):
                state=step(state)
                if (state>>16)*int(r[k][1])//65536!=int(r[k][2]):raise ValueError(k)
            print(','.join([a[0],str(j in anchors),str(i-j),*a[1:3],*b[1:3],r[i+2][5] if i+2<end else 'NA']))
if __name__=='__main__':audit(Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parent/'snapshot')
