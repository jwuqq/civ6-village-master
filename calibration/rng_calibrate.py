"""VillageLab: offline synchronous RNG calibration, Python 3.9+.
Does not launch Civ VI, edit the game, or call its RNG. Do not combine logs
from different sessions when corroborating event offsets.
"""
from __future__ import annotations
import argparse
import collections
import csv
import dataclasses
import json
import pathlib
import random
import sqlite3
import re
import sys

A, C, MOD, MASK = 1103515245, 12345, 2**32, 2**32-1
HUT, SUB = "Choosing a Goody Hut Type", "Choosing a Sub Type"

def jump(seed: int, calls: int) -> int:
    """Apply T^calls using affine composition (O(log calls))."""
    if calls < 0:
        raise ValueError("negative calls")
    m, b, x = A, C, seed & MASK
    while calls:
        if calls & 1:
            x = (m*x+b)&MASK
        m, b = (m*m)&MASK, (m*b+b)&MASK
        calls >>= 1
    return x

def distance(before: int, after: int) -> int:
    """Unique forward offset modulo 2^32 for this full-period LCG.

    Lift one bit at a time: T^(2^i) fixes the lower i bits and toggles bit i.
    A large answer is not evidence that those calls actually occurred.
    """
    x, y = before&MASK, after&MASK
    offset, m, b = 0, A, C
    for i in range(32):
        if (x^y)&(1<<i):
            x = (m*x+b)&MASK
            offset |= 1<<i
        m,b=(m*m)&MASK,(m*b+b)&MASK
    if x != y:
        raise AssertionError("LCG distance invariant failed")
    return offset

@dataclasses.dataclass(frozen=True)
class Row:
    line:int
    turn:int
    n:int
    value:int
    seed:int
    label:str
    @property
    def next(self):
        return (A*self.seed+C)&MASK
    @property
    def valid(self):
        return self.n>0 and self.value==(self.next>>16)*self.n//65536

def parse_trace(path):
    rows=[]; rejected=0; other=0
    with open(path,encoding="utf-8-sig",errors="replace",newline="") as f:
        for line,r in enumerate(csv.reader(f,skipinitialspace=True),1):
            if line==1 and r and r[0].strip().lower()=="game turn":continue
            if len(r)<6:
                rejected+=1;continue
            if r[4].strip()!="sync":
                other+=1;continue
            try:
                t,n,v,z=map(int,r[:4])
                # Logs may represent uint32 as signed; reject values outside both encodings.
                if not -2**31<=z<=MASK or n<=0 or not 0<=v<n:raise ValueError()
                rows.append(Row(line,t,n,v,z&MASK,r[5].strip()))
            except (ValueError,TypeError):
                rejected+=1
    return rows,rejected,other

def trace_summary(rows,rejected=0,other=0):
    cuts=collections.Counter()
    calls=collections.Counter()
    pairs=[]
    for i,r in enumerate(rows):
        calls[r.label]+=1
        if i:
            prev=rows[i-1]
            if prev.next!=r.seed:
                cuts["seed discontinuity"]+=1
            if prev.turn!=r.turn:
                cuts["turn boundary"]+=1
        if r.label==HUT and i+1<len(rows):
            s=rows[i+1]
            if s.label==SUB and r.turn==s.turn and r.next==s.seed and r.valid and s.valid:
                pairs.append(dict(turn=r.turn,group_range=r.n,sub_range=s.n,
                                  group_roll=r.value,sub_roll=s.value,
                                  line=r.line,following=rows[i+2].label if i+2<len(rows) else None,
                                  following_contiguous=(i+2<len(rows) and rows[i+2].turn==s.turn and
                                                        s.next==rows[i+2].seed and rows[i+2].valid)))
    return dict(sync_rows=len(rows),valid_rows=sum(r.valid for r in rows),
                rejected_rows=rejected,other_stream_rows=other,
                seed_discontinuities=cuts["seed discontinuity"],turn_boundaries=cuts["turn boundary"],
                distinct_labels=len(calls),top_labels=dict(calls.most_common(15)),
                village_group_calls=calls[HUT],village_sub_calls=calls[SUB],
                verified_adjacent_pairs=len(pairs),
                village_group_ranges=dict(collections.Counter(x["group_range"] for x in pairs)),
                following_contiguous_count=sum(x["following_contiguous"] for x in pairs),
                following_labels=dict(collections.Counter(x["following"] for x in pairs if x["following_contiguous"])),
                village_pairs=pairs)

def parse_seed(value):
    try:
        v=int(value)
        if not -2**31<=v<=MASK:raise ValueError()
        return v&MASK
    except (ValueError,TypeError):
        return None

def parse_mixed_events(path):
    """Parse only bounded event marks from the Mixed1 test. Ignore older runs."""
    run=0;active=False;events=[];finished=[]
    with open(path,encoding="utf-8-sig",errors="replace") as f:
        for ln,text in enumerate(f,1):
            if "VL|" not in text:continue
            p=text.split("VL|",1)[1].strip().split("|")
            if p[:3]==["AUTO","start","mixed"]:
                run+=1;active=True
            elif p[0]=="UI ready":
                active=False
            elif p[0]=="AUTO" and len(p)>1 and p[1] not in ("tick","start"):
                if active:finished.append(dict(run=run,status=p[1],line=ln))
                active=False
            elif active and p[0]=="CITY" and len(p)==3:
                events.append(dict(run=run,line=ln,event="found_city",before=parse_seed(p[1]),after=parse_seed(p[2])))
            elif active and p[0]=="DETOUR" and len(p)==6:
                events.append(dict(run=run,line=ln,event="warrior_detour",before=parse_seed(p[-2]),after=parse_seed(p[-1])))
    return run,events,finished

def event_offsets(events,rows=None,max_calls=4096):
    """Reported delta is modular. A unique contiguous match is corroboration, not causality.

    For real data use only the RandCalls.csv produced by the SAME session as Lua.log.
    """
    starts=collections.defaultdict(list)
    if rows is not None:
        for i,r in enumerate(rows):
            if r.turn==1:starts[r.seed].append(i)
    output=[]
    for ev in events:
        item=dict(ev)
        b,z=ev["before"],ev["after"]
        if b is None or z is None:
            item.update(delta=None,status="invalid_seed");output.append(item);continue
        d=distance(b,z)
        item["delta"]=d
        if d>max_calls:
            item["status"]="beyond_bound_possible_reset_or_other_stream"
        elif d==0:
            item["status"]="same_seed_no_observed_delta"
        elif rows is None:
            item["status"]="candidate_unverified_no_same_session_trace"
        else:
            matches=[]
            for j in starts[b]:
                if j+d>len(rows):continue
                span=rows[j:j+d]
                if all(r.turn==1 and r.valid and (i==0 or span[i-1].next==r.seed)
                       for i,r in enumerate(span)) and span[-1].next==z:
                    matches.append(span)
            if len(matches)==1:
                item.update(status="trace_corroborated_not_causal",
                            labels=dict(collections.Counter(r.label for r in matches[0])),
                            first_line=matches[0][0].line,last_line=matches[0][-1].line)
            else:
                item["status"]="ambiguous_trace" if matches else "no_contiguous_trace_match"
        output.append(item)
    return output

def self_test():
    r=random.Random(7429)
    for k in range(2000):
        s=r.randrange(MOD);n=r.randrange(MOD);z=jump(s,n)
        assert distance(s,z)==n
    for n in (0,1,2,3,1024,2**31,2**32-1,2**32):
        s=0xfedcba98
        assert distance(s,jump(s,n))==n%MOD
    s=5;rows=[]
    for i,label in enumerate(["Choosing a City Name",HUT,SUB]):
        t=jump(s,1);rows.append(Row(i+1,1,100,(t>>16)*100//65536,s,label));s=t
    ev={"run":1,"line":10,"event":"found_city","before":5,"after":jump(5,1)}
    assert event_offsets([ev],rows)[0]["status"]=="trace_corroborated_not_causal"
    assert event_offsets([ev],rows+rows)[0]["status"]=="ambiguous_trace"
    assert event_offsets([ev],rows[:0])[0]["status"]=="no_contiguous_trace_match"
    assert event_offsets([ev])[0]["status"]=="candidate_unverified_no_same_session_trace"
    assert event_offsets([dict(ev,after=5)],rows)[0]["status"]=="same_seed_no_observed_delta"
    assert event_offsets([dict(ev,after=jump(5,5000))],rows)[0]["status"].startswith("beyond_bound")
    assert trace_summary(rows)["verified_adjacent_pairs"]==1
    print("PASS: 2000 randomized 32-bit jump/distance identities, boundary values, paired trace, ambiguity, missing and zero/bounded markers.",flush=True)

def inspect_db(path, trace=None):
    """The current cache is NOT assumed to describe an old save or different DLC."""
    with sqlite3.connect(path.resolve().as_uri()+"?mode=ro",uri=True) as db:
        groups,weight=db.execute("SELECT count(*),coalesce(sum(Weight),0) FROM GoodyHuts WHERE ImprovementType='IMPROVEMENT_GOODY_HUT' AND Weight>0").fetchone()
        all_sub,active_sub=db.execute("SELECT count(*),sum(CASE WHEN Weight>0 THEN 1 ELSE 0 END) FROM GoodyHutSubTypes").fetchone()
    cap=8*weight
    return {"positive_weight_groups":groups,"total_base_group_weight":weight,
            "all_subtypes":all_sub,"positive_weight_subtypes":active_sub,
            "hypothetical_max_range_if_weight_times_8":cap,
            "historical_pairs_exceeding_hypothetical_current_cap":sum(x["group_range"]>cap for x in trace["village_pairs"]) if trace else None,
            "warning":"Current cache may not match save/DLC or true scaling. A mismatch is a model/metadata flag, not a proven mechanism."}

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--rand",type=pathlib.Path,help="Historical or current RandCalls.csv (read only)")
    ap.add_argument("--lua",type=pathlib.Path,help="Mixed1 Lua.log (read only)")
    ap.add_argument("--db",type=pathlib.Path,help="Optional current gameplay SQLite cache, read only")
    ap.add_argument("--same-session",action="store_true",help="Declare both logs originate from the SAME uninterrupted session")
    ap.add_argument("--max-calls",type=int,default=4096)
    ap.add_argument("--self-test",action="store_true")
    ap.add_argument("--json",type=pathlib.Path,help="Create a new JSON file; no overwrite")
    args=ap.parse_args()
    if args.self_test:self_test()
    if not args.rand and not args.lua and not args.db:return
    if args.max_calls<1 or args.max_calls>MOD-1:ap.error("invalid max-calls")
    if args.same_session and not(args.rand and args.lua):ap.error("--same-session requires both logs")
    rows=None;report={"method":"LCG modular offset; historical trace and marked events are separate evidence", "same_session_declared":args.same_session}
    if args.rand:
        rows,bad,other=parse_trace(args.rand)
        report["trace"]=trace_summary(rows,bad,other)
    if args.db:report["current_db"]=inspect_db(args.db,report.get("trace"))
    if args.lua:
        run,events,finished=parse_mixed_events(args.lua)
        report["mixed1"]={"runs_started":run,"finished":finished,"event_offsets":event_offsets(events,rows if args.same_session else None,args.max_calls)}
    text=json.dumps(report,ensure_ascii=False,indent=2)
    if args.json:
        with args.json.open("x",encoding="utf-8") as f:f.write(text+"\n")
    print(text)
if __name__=="__main__":
    main()
