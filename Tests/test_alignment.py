import csv
import sys
import tempfile
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from align import compare, HUT, SUB
from rolls import draw

with tempfile.TemporaryDirectory() as tmp:
    folder = Path(tmp)
    mark = "VL|MARK|18/0/3/0/10/0:1:0:2,1:1:1:2|D"
    (folder/"Lua.log").write_text("VL|GoodyHutReward|1|18|10\n"+mark+"\n")
    def test(events, expected):
        seed = 10
        with (folder/"RandCalls.csv").open("w", newline="") as stream:
            writer = csv.writer(stream)
            for event in events:
                if event=="reset": seed=10
                if event=="break": seed=99
                after, value = draw(seed, 100)
                writer.writerow([19 if event=="turn" else 18,100,value+(event=="bad"),seed,"sync",event])
                seed=after
        result, = compare(folder)
        assert result[3]==expected, result
        return result
    assert test(["move",HUT,SUB],"candidate")[5]==1
    test([HUT,SUB,HUT,SUB],"multiple_pairs")
    test(["move","reset",HUT,SUB],"ambiguous_start")
    test(["move","break",HUT,SUB],"no_pair")
    test(["move","turn",HUT,SUB],"no_pair")
    test(["bad",HUT,SUB],"bad_replay")
    test(["break",HUT,SUB],"no_start")
    print("Alignment tests passed")
