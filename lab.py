"""Python 3.9+. Offline RNG audit and controlled replay notebook."""
import csv,json,sys,re
from pathlib import Path
from collections import defaultdict
root=Path(__file__).resolve().parent
logs=Path.home()/"AppData/Local/Firaxis Games/Sid Meier's Civilization VI/Logs"
def audit(path):
    prev=None
    total=matches=links=0
    breaks=[]
    with path.open(encoding="utf-8-sig",errors="replace") as f:
        for line,row in enumerate(csv.reader(f,skipinitialspace=True),1):
            if len(row)<6 or row[4]!="sync": continue
            n,v,s=map(int,row[1:4])
            if prev is not None:
                if prev!=s: breaks.append(line)
                else: links+=1
            prev=(1103515245*s+12345)%2**32
            total+=1
            matches+=((prev>>16)*n//65536==v)
    print(dict(records=total,matched=matches,continuous=links,break_lines=breaks[:20]))
    return total,matches,links
def export(path,out):
    obs=defaultdict(list)
    ids=set()
    with path.open(encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            key,route,value,trial=[row[k].strip() for k in ('key','route','reward','trial')]
            if not (re.fullmatch(r'[\d,:/-]+',key) and key.count('/')==5 and re.fullmatch(r'D|\d+@\d+',route) and value and trial and '\n' not in value and '\r' not in value):
                raise ValueError("Check trial, key, route and reward. NA seeds are not accepted.")
            if (key,route,trial) in ids: raise ValueError("Duplicate trial")
            ids.add((key,route,trial))
            obs[key,route].append(value)
    book=defaultdict(dict)
    for (key,route),values in obs.items():
        if len(values)>=3 and len(set(values))==1: book[key][route]=values[0]
    q=lambda s:json.dumps(s,ensure_ascii=False)
    lines=['VLBook = {}']
    for key,hits in book.items():
        lines.append('VLBook['+q(key)+'] = {'+','.join('['+q(k)+']='+q(v) for k,v in hits.items())+'}')
    out.write_text('\n'.join(lines)+'\n',encoding='utf-8')
    print('Accepted routes:',sum(map(len,book.values())))
if __name__=='__main__':
    if sys.argv[1:2]==['book']: export(root/'trials.csv',root/'VLBook.lua')
    else: audit(Path(sys.argv[1]) if len(sys.argv)>1 else logs/'RandCalls.csv')
