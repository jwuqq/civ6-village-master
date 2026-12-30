"""Compare explicit pre-action marks against same-turn synchronized draws."""
import csv
import re
import sys
from pathlib import Path
from collections import defaultdict
from lab import logs
from rolls import draw

HUT = "Choosing a Goody Hut Type"
SUB = "Choosing a Sub Type"

def read_sync(path):
    with path.open(encoding="utf-8-sig", errors="replace") as stream:
        for line, row in enumerate(csv.reader(stream, skipinitialspace=True), 1):
            if len(row) >= 6 and row[4] == "sync":
                turn, size, value, seed = map(int, row[:4])
                yield turn, size, value, seed % 2**32, row[5], line

def compare(folder):
    rows = list(read_sync(folder / "RandCalls.csv"))
    starts = defaultdict(list)
    for i, (turn, _, _, seed, _, _) in enumerate(rows):
        starts[turn, seed].append(i)
    with (folder / "Lua.log").open(encoding="utf-8-sig", errors="replace") as stream:
        for line, text in enumerate(stream, 1):
            if "VL|MARK|" not in text:
                continue
            key, sep, route = text.split("VL|MARK|", 1)[1].strip().partition("|")
            parts = key.split("/")
            if (not sep or len(parts)!=6 or not parts[0].isdigit()
                    or not re.fullmatch(r"-?\d+", parts[4])
                    or not re.fullmatch(r"D|\d+@\d+", route)):
                yield line, "", "", "invalid_mark"
                continue
            turn, seed = int(parts[0]), int(parts[4]) % 2**32
            prefix = line, key, route
            indices = starts[turn, seed]
            if len(indices)!=1:
                yield *prefix, "ambiguous_start" if indices else "no_start"
                continue
            start = indices[0]
            state = seed
            hits = []
            status = "no_pair"
            for i in range(start, len(rows)):
                t, size, value, before, event, source = rows[i]
                if t!=turn or before!=state:
                    break
                state, result = draw(before, size)
                if result!=value:
                    status = "bad_replay"
                    break
                if i>start and event==SUB and rows[i-1][4]==HUT:
                    _, n, x, s, _, loc = rows[i-1]
                    hits.append((loc, i-1-start, s, n, x, size, value))
            if len(hits)==1 and status!="bad_replay":
                yield *prefix, "candidate", *hits[0]
            else:
                yield *prefix, "multiple_pairs" if len(hits)>1 else status

if __name__=="__main__":
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow("lua_line key route status csv_line offset seed_before range1 value1 range2 value2".split())
    for record in compare(Path(sys.argv[1]) if len(sys.argv)>1 else logs):
        writer.writerow((*record, *([""]*(11-len(record)))))
