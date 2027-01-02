'use strict';
const assert = require('node:assert/strict');
const E = require('./engine');
const F = require('./forecast_ui');

function replayPath(state, path) {
  let cur = state;
  let lastResult = null;
  for (const a of path) {
    const step = E.play(cur, a, true);
    assert.ok(step && step.s, `Expected valid step for action ${JSON.stringify(a)}`);
    cur = step.s;
    if (step.result) lastResult = step.result;
  }
  return { state: cur, result: lastResult };
}

// 1. Dot's counterexample: start(1), cost.move=1, scout 37 -> hut 38
{
  const s = E.start(1);
  s.cost.move = 1;
  const staticRoll = E.roll(s.seed, s.city >= 0, s.h, s);
  const actual = E.play(s, [0, 38], true).result;
  assert.equal(staticRoll.id, 'GOODYHUT_ONE_CIVIC_BOOST', 'Expected static roll counterexample');
  assert.equal(actual.id, 'GOODYHUT_GRANT_EXPERIENCE', 'Expected actual play result counterexample');

  const ev = F.evaluateVillageForUnit(s, 38, 0, true);
  assert.equal(ev.reachable, true);
  assert.equal(ev.badgeIsRef, false);
  assert.equal(ev.result.id, actual.id, 'Map village evaluation must match play()');
  assert.equal(ev.badgeText, F.shortRewardName(actual.reward), 'Map badge must reflect play() result');
  assert.notEqual(ev.badgeText, F.shortRewardName(staticRoll.reward), 'Map badge must not show stale static roll');

  const fc = F.computeForecasts(s, { targetHut: 38, actor: 0, fogOn: true, allowOtherHut: true });
  const directCard = fc.executable.find(x => x.isDirect);
  assert.ok(directCard, 'Direct march card must exist in executable tab');
  assert.equal(directCard.res.id, 'GOODYHUT_GRANT_EXPERIENCE', 'Direct card must match play()');
  assert.equal(directCard.verifiedByPlay, true);
  assert.equal(fc.unreachableReference, null);

  for (const item of fc.executable) {
    assert.equal(item.verifiedByPlay, true, 'Every Tab 1 entry must be verified by play()');
    const replayed = replayPath(s, item.path);
    assert.ok(replayed.result, `Executable path must pick up target hut: ${JSON.stringify(item.path)}`);
    assert.equal(replayed.result.id, item.res.id, `Replay mismatch for ${item.tag}`);
  }
  console.log('PASS 1: seed=1, cost.move=1 counterexample (badge & direct card = GOODYHUT_GRANT_EXPERIENCE)');
}

// 2. City-state contact along path (met=false -> true, RNG+cost.meet before hut pickup)
{
  // Find a seed where static roll differs from the post-CS-contact path roll
  let chosenSeed = null;
  let baseState = null;
  let actual = null;
  let staticRoll = null;
  // Pick a minor city-state cell strictly outside 35's vision (>2) and inside 36's vision (<=2)
  const minorCell = Array.from({ length: 88 }, (_, i) => i).find(
    i => i !== 35 && i !== 36 && i !== 37 && E.dist(35, i) > 2 && E.dist(36, i) <= 2
  );
  assert.ok(minorCell !== undefined, 'Must find minor cell sighted from 36 but not 35');
  for (let seed = 1; seed <= 200; seed++) {
    const s = E.start(seed);
    s.land = s.land.map(() => 0);
    s.u = [{ p: 35, mp: 3 }, { p: 77, mp: 2 }, { p: 78, mp: 2 }];
    s.city = -1;
    s.cities = [];
    s.minor = minorCell;
    s.met = false;
    s.huts = [37];
    s.cost.move = 0;
    s.cost.meet = 2;
    s.cost.reveal = 0;
    // Start seen covers 35->36->37 so fog doesn't block, while minorCell is newly sighted at 36
    s.seen = [35, 36, 37, 24, 25, 46, 47];
    const sr = E.roll(s.seed, false, s.h, s);
    const step1 = E.play(s, [0, 36], true);
    assert.equal(step1.s.met, true, 'Stepping onto 36 must trigger CS contact with minor at 16');
    const step2 = E.play(step1.s, [0, 37], true);
    if (sr && step2.result && sr.id !== step2.result.id) {
      chosenSeed = seed;
      baseState = s;
      staticRoll = sr;
      actual = step2.result;
      break;
    }
  }
  assert.ok(chosenSeed !== null, 'Could not find seed where CS contact alters hut reward');

  const ev = F.evaluateVillageForUnit(baseState, 37, 0, true);
  assert.equal(ev.reachable, true);
  assert.equal(ev.metCS, true, 'evaluateVillageForUnit must report metCS=true');
  assert.equal(ev.result.id, actual.id, 'CS contact path prediction must match sequential play()');
  assert.notEqual(ev.result.id, staticRoll.id, 'Prediction must differ from static roll due to CS contact');

  const fc = F.computeForecasts(baseState, { targetHut: 37, actor: 0, fogOn: true, allowOtherHut: false });
  const directCard = fc.executable.find(x => x.isDirect);
  assert.ok(directCard && directCard.metCS === true);
  assert.equal(directCard.res.id, actual.id);
  const replayed = replayPath(baseState, directCard.path);
  assert.equal(replayed.result.id, actual.id);
  console.log(`PASS 2: CS contact along path (seed=${chosenSeed}: static=${staticRoll.id} vs path=${actual.id})`);
}

// 3. Unreachable villages & strict fog enforcement in searchRoutes
{
  // 3a. Exhausted unit (mp=0)
  const s0 = E.start(1);
  s0.u[0].mp = 0;
  s0.u[1].mp = 0;
  s0.u[2].mp = 0;
  const ev0 = F.evaluateVillageForUnit(s0, 38, 0, true);
  assert.equal(ev0.reachable, false);
  assert.equal(ev0.badgeIsRef, true);
  assert.ok(ev0.badgeText.startsWith('参·'), `Expected reference badge prefix, got ${ev0.badgeText}`);
  const fc0 = F.computeForecasts(s0, { targetHut: 38, actor: 0, fogOn: true });
  assert.equal(fc0.executable.length, 0, 'Exhausted state must have no executable paths');
  assert.ok(fc0.unreachableReference, 'Must surface unreachableReference');
  assert.equal(fc0.unreachableReference.badgeIsRef, true);

  // 3b. Water-walled hut (isolated island at 85, surrounded by water)
  const sWater = E.start(1);
  sWater.land = sWater.land.map(() => 3);
  sWater.land[37] = 0;
  sWater.land[38] = 0;
  sWater.land[85] = 0;
  sWater.huts = [85];
  sWater.seen = [37, 38, 85];
  const evW = F.evaluateVillageForUnit(sWater, 85, 0, true);
  assert.equal(evW.reachable, false);
  assert.equal(evW.badgeIsRef, true);
  const srW = F.searchRoutes(sWater, 85, { fogOn: true, allowOtherHut: true });
  assert.equal(Object.keys(srW.found).length, 0);

  // 3c. Fog enforcement: unseen target hut blocked when fogOn=true
  const sFogTarget = E.start(1);
  sFogTarget.land = sFogTarget.land.map(() => 0);
  sFogTarget.u = [{ p: 35, mp: 3 }, { p: 80, mp: 2 }, { p: 81, mp: 2 }];
  sFogTarget.minor = 0;
  sFogTarget.huts = [37];
  sFogTarget.seen = [35, 36]; // 37 is unseen
  assert.equal(F.evaluateVillageForUnit(sFogTarget, 37, 0, true).reachable, false);
  assert.equal(Object.keys(F.searchRoutes(sFogTarget, 37, { fogOn: true }).found).length, 0, 'searchRoutes must not target unseen hut under fog');
  assert.ok(Object.keys(F.searchRoutes(sFogTarget, 37, { fogOn: false }).found).length > 0, 'searchRoutes should find hut when fog is off');

  // 3d. Fog enforcement: intermediate unseen tile blocked when fogOn=true
  const sFogMid = E.start(1);
  sFogMid.land = sFogMid.land.map(() => 3); // block alternate paths
  sFogMid.land[35] = 0;
  sFogMid.land[36] = 0;
  sFogMid.land[37] = 0;
  sFogMid.u = [{ p: 35, mp: 3 }, { p: 80, mp: 2 }, { p: 81, mp: 2 }];
  sFogMid.minor = 0;
  sFogMid.huts = [37];
  sFogMid.seen = [35, 37]; // target 37 is "seen", only bridge 36 is unseen
  assert.equal(Object.keys(F.searchRoutes(sFogMid, 37, { fogOn: true }).found).length, 0, 'searchRoutes must not step onto unseen intermediate tile under fog');
  assert.ok(Object.keys(F.searchRoutes(sFogMid, 37, { fogOn: false }).found).length > 0, 'Bridge path should be allowed when fog is off');
  console.log('PASS 3: unreachable villages & strict fog enforcement in searchRoutes');
}

// 4. Pre-hut chain (先踩他村)
{
  const s = E.start(42);
  s.land = s.land.map(() => 3); // water corridor forces path strictly through hut 36
  s.land[35] = 0;
  s.land[36] = 0;
  s.land[37] = 0;
  s.u = [{ p: 35, mp: 3 }, { p: 80, mp: 2 }, { p: 81, mp: 2 }];
  s.minor = 0;
  s.huts = [36, 37];
  s.seen = [35, 36, 37];
  s.cost.move = 0;

  const noOther = F.searchRoutes(s, 37, { allowOtherHut: false, fogOn: true, depth: 3 });
  assert.equal(Object.keys(noOther.found).length, 0, 'Cannot reach 37 past hut 36 without allowOtherHut');

  const withOther = F.searchRoutes(s, 37, { allowOtherHut: true, fogOn: true, depth: 3 });
  const entries = Object.values(withOther.found);
  assert.ok(entries.length >= 1, 'Expected pre-hut route 35->36->37');
  assert.ok(entries[0].preHuts >= 1);
  const replayed = replayPath(s, entries[0].path);
  assert.equal(replayed.result.id, entries[0].result.id, 'Pre-hut route must match sequential play()');

  const fc = F.computeForecasts(s, { targetHut: 37, actor: 0, fogOn: true, allowOtherHut: true });
  assert.equal(fc.directEval.reachable, false, 'Direct Dijkstra must not walk through hut 36 to reach 37');
  assert.ok(fc.unreachableReference, 'Direct unreachable reference should be populated');
  const preHutCard = fc.executable.find(x => x.preHuts > 0);
  assert.ok(preHutCard, 'computeForecasts must include pre-hut route in executable');
  assert.ok(preHutCard.tag.includes('先踩他村'), `Unexpected pre-hut tag: ${preHutCard.tag}`);
  assert.equal(replayPath(s, preHutCard.path).result.id, preHutCard.res.id);
  console.log(`PASS 4: pre-hut chain verified (route=${F.fmtPath(preHutCard.path)}, reward=${preHutCard.res.id})`);
}

// 5. Next-turn production completion event (prod=1, cost.build=3)
{
  let chosen = null;
  for (let seed = 1; seed <= 200; seed++) {
    const s = E.start(seed);
    s.city = 49;
    s.cities = [49];
    s.u = [{ p: 37, mp: 0 }, { p: 48, mp: 0 }, { p: -1, mp: 0 }];
    s.prod = 1;
    s.cost.build = 3;
    s.cost.move = 0;
    s.huts = [38];
    const nt = E.play(s, ['turn'], true).s;
    assert.equal(nt.prod, 0);
    assert.equal(nt.seed, E.advance(s.seed, 3));
    const withoutBuild = E.play({ ...s, prod: 0 }, ['turn'], true).s;
    const rWith = E.play(nt, [0, 38], true).result;
    const rWithout = E.play(withoutBuild, [0, 38], true).result;
    if (rWith && rWithout && rWith.id !== rWithout.id) {
      chosen = { s, nt, rWith, rWithout };
      break;
    }
  }
  assert.ok(chosen, 'Could not find seed where monument completion alters next-turn hut reward');

  const fc = F.computeForecasts(chosen.s, { targetHut: 38, actor: 0, fogOn: true });
  const ntCard = fc.conditional.find(x => x.actionType === 'nextTurn');
  assert.ok(ntCard, 'Next-turn conditional entry must exist');
  assert.equal(ntCard.nextTurnBuildCompleted, true);
  assert.equal(ntCard.nextTurnBuildCost, 3);
  assert.equal(ntCard.nextTurnSeed, chosen.nt.seed);
  assert.equal(ntCard.nextTurnReachable, true);
  assert.equal(ntCard.res.id, chosen.rWith.id, 'Next-turn forecast must include monument completion RNG+3');
  assert.notEqual(ntCard.res.id, chosen.rWithout.id, 'Next-turn forecast must differ from stale pre-build seed');
  assert.ok(ntCard.hint.includes('纪念碑完工'), `Hint must mention monument completion, got: ${ntCard.hint}`);
  console.log(`PASS 5: next-turn production completion (withBuild=${chosen.rWith.id} vs stale=${chosen.rWithout.id})`);
}

// 6. Strict Tab 1 isolation: no hypothetical leakage (combat +4/+5, hurt, assumed other hut, nextTurn)
{
  const s = E.start(1);
  s.cost.move = 1;
  const fc = F.computeForecasts(s, { targetHut: 38, actor: 0, fogOn: true, allowOtherHut: true });
  for (const item of fc.executable) {
    assert.equal(item.verifiedByPlay, true);
    assert.equal(item.actionType, 'path');
    assert.ok(!/交火|远程|近战|伤势|下回合|假设|参考/.test(item.tag), `Hypothetical label leaked into executable tab: ${item.tag}`);
  }
  for (const item of fc.conditional) {
    assert.ok(!/交火|远程|近战|\+4|\+5/.test(item.tag), `Combat simulation leaked into conditional tab: ${item.tag}`);
  }
  assert.ok(fc.conditional.some(x => x.actionType === 'toggleHurt'));
  assert.ok(fc.conditional.some(x => x.actionType === 'nextTurn'));
  assert.ok(fc.conditional.some(x => x.actionType === 'meetCS'));
  console.log('PASS 6: strict Tab 1/Tab 2 separation and no combat overlap');
}

console.log('ALL forecast_ui REGRESSION TESTS PASSED');
