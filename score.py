"""Score direct predictions from a single Lua.log; repeated keys count once."""
from collections import defaultdict
from pathlib import Path
import sys
from lab import logs

def score(lines):
    pending=None
    results=defaultdict(set)
    skips=0
    for line in lines:
        if "VL|" not in line:
            continue
        row=line.split("VL|",1)[1].strip().split("|")
        if row[0] in ("MARK","UI ready","SKIP"):
            pending=None
            skips+=row[0]=="SKIP"
        elif row[0]=="BEFORE" and len(row)==3:
            pending=row[1:3]
        elif row[0]=="CHECK":
            if len(row)==5 and pending==row[1:3]:
                results[row[1]].add((row[2],row[3]))
            else:
                skips+=1
            pending=None
    clean=[next(iter(v)) for v in results.values() if len(v)==1]
    return sum(a==b for a,b in clean),len(clean),len(results)-len(clean),skips

if __name__=="__main__":
    path=Path(sys.argv[1]) if len(sys.argv)>1 else logs/"Lua.log"
    with path.open(encoding="utf-8-sig",errors="replace") as f:
        hits,total,conflicts,skips=score(f)
    print(f"Direct hits: {hits}/{total}   conflicting keys: {conflicts}   skipped: {skips}")
    if not total: print("No verified direct trials.")
