"""Parse mixed runs in a Civ VI Lua.log. Each save reload is a separate run."""
import csv
from pathlib import Path
from collections import defaultdict
import argparse
from lab import logs

def parse(lines):
    runs=[]
    run=case=None
    for line in lines:
        if "VL|" not in line:
            continue
        parts=line.split("VL|",1)[1].strip().split("|")
        tag=parts[0]
        if tag=="UI ready":
            run=case=None
        if parts[:3]==["AUTO","start","mixed"]:
            run={"status":"interrupted","rows":[],"setup":[],"changes":[]}
            runs.append(run)
            case=None
        elif run is None:
            continue
        elif tag=="AUTO" and len(parts)>1 and parts[1]!="tick":
            run["status"]=parts[1]
            case=run=None
        elif tag=="SETUP":
            run["setup"]=parts[1:]
        elif tag in ("CITY","DETOUR","NOTICE"):
            run["changes"].append(parts)
        elif tag=="CASE" and len(parts)==10:
            case=dict(zip("step condition x y distance damage moves seed key".split(),parts[1:]))
            case.update(prediction="",actual="",result="unpaired")
            run["rows"].append(case)
        elif case and tag=="BEFORE" and len(parts)==3 and parts[1]==case["key"]:
            case["prediction"]=parts[2]
        elif case and tag=="CHECK" and len(parts)==5 and parts[1:3]==[case["key"],case["prediction"]]:
            case.update(actual=parts[3],result="hit" if parts[2]==parts[3] else "miss")
            case=None
        elif case and tag=="SKIP":
            case["result"]="skipped"
            case=None
    return runs

if __name__=="__main__":
    a=argparse.ArgumentParser()
    a.add_argument("log",nargs="?",type=Path,default=logs/"Lua.log")
    a.add_argument("--csv",type=Path)
    args=a.parse_args()
    with args.log.open(encoding="utf-8-sig",errors="replace") as f:
        runs=parse(f)
    if not runs:
        print("No mixed run started. Look for VL|UI ready|mixed1 and VL|WAIT in Lua.log.")
    for i,r in enumerate(runs,1):
        print("Run",i,r["status"],"player/speed/minors",r["setup"],r["changes"])
        groups=defaultdict(list)
        for row in r["rows"]:
            groups[row["condition"]].append(row["result"])
            print(row["step"],row["condition"],row["prediction"],row["actual"],row["result"])
        for label,values in groups.items():
            n=sum(v in ("hit","miss") for v in values)
            print(label,values.count("hit"),"/",n,"unscored",len(values)-n)
    rows=[dict(run=i,status=r["status"],**row) for i,r in enumerate(runs,1) for row in r["rows"]]
    if args.csv and rows:
        with args.csv.open("x",encoding="utf-8-sig",newline="") as f:
            writer=csv.DictWriter(f,fieldnames=rows[0])
            writer.writeheader()
            writer.writerows(rows)
