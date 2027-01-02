'use strict';
(function(root){
 const _isNode=(typeof module!=='undefined'&&module.exports&&typeof require==='function');
 const _E=_isNode?require('./engine.js'):null;
 const _W=11,_H=8;
 const _cells=_isNode?Array.from({length:_W*_H},(_,i)=>i):null;
 const _near=_isNode?_cells.map(i=>_cells.filter(j=>_E.dist(i,j)===1)):null;
 const _units=_isNode?['侦察兵','战士','开拓者']:null;
 const _pos=_isNode?(i=>'('+i%_W+','+Math.floor(i/_W)+')'):null;

 function _api(){
  return _isNode?{
   roll:_E.roll,
   advance:_E.advance,
   actions:_E.actions,
   play:_E.play,
   names:_E.names,
   units:_units,
   pos:_pos,
   near:_near
  }:{
   roll:roll,
   advance:advance,
   actions:actions,
   play:play,
   names:names,
   units:units,
   pos:pos,
   near:near
  };
 }

 const SHORT_NAMES={
  tech:'尤里卡',civic:'鼓舞',gold:'小金',SMALL_GOLD:'小金',MEDIUM_GOLD:'中金',LARGE_GOLD:'大金',
  relic:'圣遗物',xp:'经验',population:'人口',builder:'建造者',scout:'侦察兵',HEAL:'治疗',
  GRANT_UPGRADE:'升级',ONE_TECH:'科技',TWO_TECH_BOOSTS:'双科',TWO_CIVIC_BOOSTS:'双政',
  SMALL_FAITH:'信仰',MEDIUM_FAITH:'中信仰',LARGE_FAITH:'大信仰',
  GRANT_TRADER:'商人',GRANT_SETTLER:'开拓者',GOVERNOR_TITLE:'总督',
  ENVOY:'使者',FAVOR:'外交',RESOURCES:'资源'
 };

 function shortRewardName(code){
  const {names:N}=_api();
  return SHORT_NAMES[code]||String(N[code]||code).slice(0,3);
 }

 function fmtPath(path){
  const {units:U,pos:P}=_api();
  return path.map(([i,j])=>i==='found'?'建城':U[i][0]+P(j)).join(' → ');
 }

 // Civ VI-style Dijkstra full-turn legal pathfinder matching engine.js step legality.
 function computeReachable(state,unitIdx,fogOn=true){
  const {near:NR}=_api();
  const res=new Map();
  const u=state&&state.u?state.u[unitIdx]:null;
  if(!u||u.p<0||u.mp<=0)return res;
  const occupied=new Set(state.u.filter((v,k)=>k!==unitIdx&&v.p>=0).map(v=>v.p));
  const best=new Map([[u.p,0]]);
  const queue=[{cell:u.p,cost:0,path:[]}];
  while(queue.length){
   queue.sort((a,b)=>a.cost-b.cost);
   const cur=queue.shift();
   if(cur.cost>(best.get(cur.cell)??1e9))continue;
   // Do not walk *through* a village to reach tiles beyond it (entering a village triggers it immediately).
   if(cur.cell!==u.p&&state.huts.includes(cur.cell))continue;
   for(const nxt of NR[cur.cell]){
    if(nxt===state.minor||state.land[nxt]===3||occupied.has(nxt))continue;
    if(fogOn&&!state.seen.includes(nxt))continue;
    const stepCost=state.land[nxt]?2:1;
    const nextCost=cur.cost+stepCost;
    if(nextCost>u.mp)continue;
    if(nextCost<(best.get(nxt)??1e9)){
     best.set(nxt,nextCost);
     const entry={cost:nextCost,path:cur.path.concat(nxt)};
     res.set(nxt,entry);
     queue.push({cell:nxt,cost:nextCost,path:entry.path});
    }
   }
  }
  return res;
 }

 // Step through engine.js play() along a path (move, fog reveal, CS contact, village pickup).
 function simulatePath(state,unitIdx,path){
  const {play:PL}=_api();
  let cur=state,result=null,stepsExecuted=0,revealedCount=0,metCS=false,stoppedEarly=false;
  const preSeenCount=Array.isArray(state.seen)?state.seen.length:0;
  const preMet=!!state.met;
  for(const step of path){
   const stepRes=PL(cur,[unitIdx,step],true);
   if(!stepRes||!stepRes.s){
    return {valid:false,finalState:cur,result:null,stepsExecuted,revealedCount,metCS,stoppedEarly:true};
   }
   cur=stepRes.s;
   stepsExecuted++;
   if(!preMet&&cur.met)metCS=true;
   if(stepRes.result){
    result=stepRes.result;
    if(stepsExecuted<path.length)stoppedEarly=true;
    break;
   }
  }
  revealedCount=Math.max(0,(Array.isArray(cur.seen)?cur.seen.length:0)-preSeenCount);
  return {valid:true,finalState:cur,result,stepsExecuted,revealedCount,metCS,stoppedEarly};
 }

 // Evaluate a village for a specific unit: strictly play()-verified when reachable, reference-only otherwise.
 function evaluateVillageForUnit(state,hutIdx,unitIdx,fogOn=true,precomputedReachable=null){
  const {roll:RL}=_api();
  if(!Number.isInteger(hutIdx)||!state.huts.includes(hutIdx)){
   return {reachable:false,kind:'missing',hut:hutIdx,unitIdx,path:null,cost:null,result:null,metCS:false,revealed:0,badgeText:'无',badgeIsRef:true};
  }
  const hiddenByFog=fogOn&&!state.seen.includes(hutIdx);
  const reachMap=(precomputedReachable instanceof Map)?precomputedReachable:computeReachable(state,unitIdx,fogOn);
  const info=!hiddenByFog?reachMap.get(hutIdx):null;
  if(info){
   const sim=simulatePath(state,unitIdx,info.path);
   if(sim.valid){
    return {
     reachable:true,
     kind:'direct',
     hut:hutIdx,
     unitIdx,
     path:info.path.slice(),
     cost:info.cost,
     result:sim.result,
     metCS:sim.metCS,
     revealed:sim.revealedCount,
     badgeText:sim.result?shortRewardName(sim.result.reward):'无',
     badgeIsRef:false
    };
   }
  }
  const refRoll=RL(state.seed,state.city>=0,state.h,state);
  return {
   reachable:false,
   kind:'reference',
   hut:hutIdx,
   unitIdx,
   path:null,
   cost:null,
   result:refRoll,
   metCS:false,
   revealed:0,
   badgeText:refRoll?('参·'+shortRewardName(refRoll.reward)):'不可达',
   badgeIsRef:true
  };
 }

 // BFS route search strictly enforcing fog-of-war reachability when fogOn is true.
 function searchRoutes(state,target,opts={}){
  const {actions:ACT,play:PL}=_api();
  const allowOtherHut=opts.allowOtherHut!==undefined?opts.allowOtherHut:true;
  const fogOn=opts.fogOn!==undefined?opts.fogOn:true;
  const depth=opts.depth!==undefined?opts.depth:4;
  const limit=opts.limit!==undefined?opts.limit:3500;
  if(!Number.isInteger(target)||!state.huts.includes(target))return {found:{},k:0,cut:false};
  if(fogOn&&!state.seen.includes(target))return {found:{},k:0,cut:false};

  const seen=new Set(),found={},q=[[state,[]]];
  let k=0;
  while(k<q.length&&k<limit){
   const [b,path]=q[k++];
   for(const a of ACT(b)){
    const isMove=a[0]!=='found';
    if(isMove&&fogOn&&!b.seen.includes(a[1]))continue;
    const isOtherHut=isMove&&b.huts.includes(a[1])&&a[1]!==target;
    if(isOtherHut&&!allowOtherHut)continue;
    const stepRes=PL(b,a,true);
    const c=stepRes.s,r=stepRes.result,p=path.concat([a]);
    if(!c)continue;
    if(r&&isMove&&a[1]===target){
     if(!found[r.reward]){
      const preHuts=path.filter((st,idx)=>{
       if(st[0]==='found')return false;
       return state.huts.includes(st[1])&&st[1]!==target;
      }).length;
      const founded=p.some(st=>st[0]==='found');
      const metCS=!state.met&&!!c.met;
      found[r.reward]={path:p,result:r,preHuts,founded,metCS};
     }
     continue;
    }
    if(p.length>=depth)continue;
    const id=[
     c.seed,
     c.city,
     c.cities?c.cities.length:(c.city>=0?1:0),
     c.h,
     c.huts.join(','),
     c.met,
     c.hurt,
     c.relic,
     c.trade,
     ...c.u.flatMap(v=>[v.p,v.mp]),
     ...c.seen.slice().sort((x,y)=>x-y)
    ].join('|');
    if(!seen.has(id)){seen.add(id);q.push([c,p]);}
   }
  }
  return {found,k,cut:k<q.length};
 }

 function _classifyRouteTag(info,actor){
  const {units:U}=_api();
  const lastMove=info.path[info.path.length-1];
  const picker=lastMove&&lastMove[0]!=='found'?lastMove[0]:actor;
  const parts=[];
  if(info.founded)parts.push('先建城');
  if(info.preHuts>0)parts.push('先踩他村');
  if(info.metCS)parts.push('先遇城邦');
  if(parts.length)return parts.join('+')+' + 行军';
  if(picker!==actor)return '换'+U[picker]+'行军';
  return '本回合走位';
 }

 function computeForecasts(state,opts={}){
  const {roll:RL,advance:ADV,play:PL,names:N,units:U}=_api();
  const targetHut=Number.isInteger(opts.targetHut)?opts.targetHut:-1;
  const actor=opts.actor!==undefined?opts.actor:0;
  const fogOn=opts.fogOn!==undefined?opts.fogOn:true;
  const allowOtherHut=opts.allowOtherHut!==undefined?opts.allowOtherHut:true;
  const searchDepth=opts.searchDepth!==undefined?opts.searchDepth:4;
  const searchLimit=opts.searchLimit!==undefined?opts.searchLimit:2000;

  const seedRef=RL(state.seed,state.city>=0,state.h,state);
  const hasTarget=Number.isInteger(targetHut)&&state.huts.includes(targetHut);
  const directEval=hasTarget?evaluateVillageForUnit(state,targetHut,actor,fogOn,opts.reachable):null;

  const execMap=new Map();
  const condMap=new Map();
  const addExec=(res,meta)=>{
   if(!res)return;
   const key=res.reward+'|'+res.id;
   if(!execMap.has(key))execMap.set(key,{res,...meta});
  };
  const addCond=(res,meta)=>{
   if(!res)return;
   const key=res.reward+'|'+res.id+'|'+meta.actionType+'|'+(meta.shift??'');
   if(!condMap.has(key))condMap.set(key,{res,...meta});
  };

  // Tab 1: STRICTLY map-executable, play()-verified paths in the current turn.
  let unreachableReference=null;
  if(directEval){
   if(directEval.reachable&&directEval.result){
    const extras=[];
    if(directEval.revealed>0)extras.push('揭雾'+directEval.revealed+'格');
    if(directEval.metCS)extras.push('沿途接触城邦');
    const pathActions=directEval.path.map(p=>[actor,p]);
    addExec(directEval.result,{
     kind:'direct',
     tag:'直接行军 ('+U[actor]+')',
     isDirect:true,
     verifiedByPlay:true,
     path:pathActions,
     cost:directEval.cost,
     metCS:directEval.metCS,
     revealed:directEval.revealed,
     hint:'逐步实走核对（耗 '+directEval.cost+' MP'+(extras.length?' · '+extras.join(' · '):'')+'）：'+fmtPath(pathActions),
     actionType:'path'
    });
   }else{
    unreachableReference=directEval;
   }
  }

  if(hasTarget&&!(fogOn&&!state.seen.includes(targetHut))){
   const sr=searchRoutes(state,targetHut,{allowOtherHut,fogOn,depth:searchDepth,limit:searchLimit});
   for(const info of Object.values(sr.found)){
    if(!info.path.length)continue;
    addExec(info.result,{
     kind:'route',
     tag:_classifyRouteTag(info,actor),
     isDirect:false,
     verifiedByPlay:true,
     path:info.path,
     preHuts:info.preHuts,
     founded:info.founded,
     metCS:info.metCS,
     hint:'逐步实走路线：'+fmtPath(info.path),
     actionType:'path'
    });
   }
  }

  // Tab 2: Conditional / hypothetical scenarios (explicitly non-guaranteed).
  function evalConditional(modState){
   if(directEval&&directEval.reachable){
    const sim=simulatePath(modState,actor,directEval.path);
    if(sim.valid&&sim.result)return {res:sim.result,viaPath:true,metCS:sim.metCS};
   }
   return {res:RL(modState.seed,modState.city>=0,modState.h,modState),viaPath:false,metCS:false};
  }

  // 1. Landmark / Lake / Wonder reveal (+1)
  {
   const ev=evalConditional({...state,seed:ADV(state.seed,1)});
   addCond(ev.res,{
    tag:'揭雾地标假设 (+1)',
    actionType:'shift',
    shift:1,
    viaPath:ev.viaPath,
    hint:(ev.viaPath?'假设沿当前路径前触发 1 次地标/湖泊/奇观揭雾（RNG+1）':'当前不可达，仅作 RNG+1 种子参考')+' · 非本回合确定可得'
   });
  }

  // 2. First CS meet (+cost.meet, unlocking diplomacy pool)
  if(!state.met&&state.contact!==true){
   const meetCost=(state.cost&&Number.isInteger(state.cost.meet))?state.cost.meet:2;
   const csState={...state,met:true,seed:ADV(state.seed,meetCost)};
   const ev=evalConditional(csState);
   addCond(ev.res,{
    tag:'首遇城邦假设 (+'+meetCost+' · 开外交池)',
    actionType:'meetCS',
    shift:meetCost,
    viaPath:ev.viaPath,
    hint:(ev.viaPath?'假设进村前另处首遇城邦（RNG+'+meetCost+' 并开外交池）':'当前不可达，仅作首遇城邦后种子参考')+' · 非本回合确定可得'
   });
  }

  // 3. Multi-event shifts (+2, +3) — no combat RNG+4/+5 here to avoid colliding with combat collaboration.
  for(const shift of [2,3]){
   const ev=evalConditional({...state,seed:ADV(state.seed,shift)});
   addCond(ev.res,{
    tag:'条件事件假设 (+'+shift+')',
    actionType:'shift',
    shift,
    viaPath:ev.viaPath,
    hint:(ev.viaPath?'假设沿当前路径前另有 '+shift+' 次随机消耗':'当前不可达，仅作 RNG+'+shift+' 种子参考')+' · 非本回合确定可得'
   });
  }

  // 4. Manual hurt toggle (conditional — sandbox does not simulate injury)
  {
   const ev=evalConditional({...state,hurt:!state.hurt});
   addCond(ev.res,{
    tag:'条件假设 · '+(state.hurt?'改派满血':'改派受伤'),
    actionType:'toggleHurt',
    viaPath:ev.viaPath,
    hint:(state.hurt?'假设切换满血单位进村（移除治疗候选）':'假设切换受伤单位进村（加入治疗候选）')+(ev.viaPath?'':' · 当前不可达仅参考')
   });
  }

  // 5. Next turn via real play(state, ['turn'], true) so production completion (e.g. monument) is included.
  {
   const nt=PL(state,['turn'],true).s;
   const buildCompleted=state.prod===1;
   const buildCost=buildCompleted?((state.cost&&state.cost.build)||0):0;
   let ntEval=null;
   if(hasTarget&&nt.huts.includes(targetHut)){
    ntEval=evaluateVillageForUnit(nt,targetHut,actor,fogOn);
   }
   const ntReachable=!!(ntEval&&ntEval.reachable&&ntEval.result);
   const ntRes=ntReachable?ntEval.result:RL(nt.seed,nt.city>=0,nt.h,nt);
   const buildNote=buildCompleted?(' · 含纪念碑完工 RNG+'+buildCost):'';
   addCond(ntRes,{
    tag:'条件假设 · 下回合 T'+nt.turn+(ntReachable?'':'（参考）'),
    actionType:'nextTurn',
    nextTurnReachable:ntReachable,
    nextTurnBuildCompleted:buildCompleted,
    nextTurnBuildCost:buildCost,
    nextTurnSeed:nt.seed,
    viaPath:ntReachable,
    hint:(ntReachable?'经 play(turn) 实走下回合可达路径':'经 play(turn) 推进下回合后仅作种子参考')+buildNote+'（不含回合间 AI 事件）'
   });
  }

  const executable=[...execMap.values()];
  const conditional=[...condMap.values()];
  const execDistinct=new Set(executable.map(x=>x.res.reward)).size;
  const condDistinct=new Set(conditional.map(x=>x.res.reward)).size;
  const totalDistinct=new Set([...executable,...conditional].map(x=>x.res.reward)).size;

  return {
   directEval,
   unreachableReference,
   seedRef,
   executable,
   conditional,
   execDistinct,
   condDistinct,
   totalDistinct
  };
 }

 const exportsObj={
  SHORT_NAMES,
  shortRewardName,
  fmtPath,
  computeReachable,
  simulatePath,
  evaluateVillageForUnit,
  searchRoutes,
  computeForecasts
 };
 if(_isNode){
  module.exports=exportsObj;
 }else{
  Object.assign(root,exportsObj);
 }
})(typeof globalThis!=='undefined'?globalThis:this);
