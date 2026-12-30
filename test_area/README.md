# VillageLab ruleset test area

Status: implemented, tested offline against the installed official base and Gathering Storm XML. Not a live engine validation, not a replacement for the existing Sandbox V0.1.

## Run
From the VillageLab directory:
```powershell
python -B test_area\reward_pool.py --selftest --out test_area\reward_catalog.json
```

The JSON contains all three rule sets, source SHA-256, normalized groups and reward entries, exact source weights, and two initial-turn examples. Use it as the Sandbox import contract. Keep the original rule group, exact subtype, and player-facing label as separate keys.

Counts:
- Base / Rise and Fall: 6 engine groups, 20 records, 18 positive, 12 labels.
- Gathering Storm: 7 engine groups, 24 records, 22 positive, 16 labels. Settler and unit upgrade are excluded (weight 0).
- Meteor reward is a separate improvement. Era score and Secret Society discovery are subsequent events, not ordinary reward subtypes.

The eligibility auditor uses three states: excluded / candidate / unknown. Unknown is deliberately not considered proven eligible. City, eligible unit, damaged unit, free relic slot, available trader slot, available tech/civic, city-state and strategic-resource conditions are modeled conservatively. Actual engine conditions, history weighting, group ranges, speed rounding, and RNG consumption need same-save independent validation. Do not infer probabilities from the base XML alone.

Existing production MOD currently excludes trader and strategic resources whenever speed is set. Do not remove that experiment-specific shortcut until the actual live capabilities are known; use this new catalog to test the candidate rules separately. Test against active GameInfo before replacing real forecasts.

Next acceptance step: import catalog into the sandbox, compare all 24 IDs/weights to the actual active GameInfo from a disposable Gathering Storm game, run paired no-city/city/damaged-unit/trade-slot/city-state/resource variations, and record prediction before actual reward.