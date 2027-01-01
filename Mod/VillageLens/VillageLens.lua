include("InstanceManager")
include("VLMath")
include("VLForecast")
include("VLBook")
local im=InstanceManager:new("VLPin","Anchor",Controls.Pins)
local target,who,rows,at,last,delta=nil,nil,{},1,nil,nil
local page=1 -- 1 = Guaranteed This Turn, 2 = Possible via Unit Movement
local page1Rows,page2Rows,page1Summary,page2Summary,page1DirectRes={},{},"","",nil
local wantList,wantId={},nil
local dirty,elapsed,age=true,0,0
local lastPreview={}

local function seed()
  local ok,v=pcall(function() return Game.GetRandomSeed() end)
  if ok and type(v)=="number" then return v end
  ok,v=pcall(function() return ExposedMembers and ExposedMembers.VLRead and ExposedMembers.VLRead() end)
  if ok and type(v)=="number" then return v end
end
local function xy(p) return "("..p:GetX()..","..p:GetY()..")" end
local HEX_DIRS={[0]="右上",[1]="右",[2]="右下",[3]="左下",[4]="左",[5]="左上"}
local function hexDirFallback(fx,fy,tx,ty)
  local dx=(tx+(ty%2)*0.5)-(fx+(fy%2)*0.5)
  local dy=ty-fy
  if dy==0 then return dx>=0 and "右" or "左" end
  if dy>0 then return dx>=0 and "右上" or "左上" end
  return dx>=0 and "右下" or "左下"
end
local function formatStepByStep(steps)
  local parts={}
  for i,dir in ipairs(steps) do
    parts[i]="向"..dir.."1格"
  end
  return table.concat(parts," → ")
end
local function bfsHexPath(fx,fy,tx,ty,avoidBlocked)
  local q={{x=fx,y=fy,steps={}}}
  local seen={[fx..","..fy]=true}
  local qi=1
  while qi<=#q do
    local cur=q[qi]
    qi=qi+1
    if #cur.steps<6 then
      for d=0,5 do
        local okA,np=pcall(Map.GetAdjacentPlot,cur.x,cur.y,d)
        if okA and np then
          local nx,ny=np:GetX(),np:GetY()
          local k=nx..","..ny
          if not seen[k] then
            local isDest=(nx==tx and ny==ty)
            local passable=true
            if avoidBlocked and not isDest then
              local okP,bad=pcall(function()
                return (np.IsImpassable and np:IsImpassable())
                  or (np.IsMountain and np:IsMountain())
                  or (np.IsWater and np:IsWater())
              end)
              if okP and bad then passable=false end
            end
            if passable then
              seen[k]=true
              local ns={}
              for i,v in ipairs(cur.steps) do ns[i]=v end
              ns[#ns+1]=HEX_DIRS[d]
              if isDest then return ns end
              q[#q+1]={x=nx,y=ny,steps=ns}
            end
          end
        end
      end
    end
  end
  return nil
end
local function hexMoveText(fromPlot,toPlot)
  if not fromPlot or not toPlot then return "" end
  local fx,fy=fromPlot:GetX(),fromPlot:GetY()
  local tx,ty=toPlot:GetX(),toPlot:GetY()
  if fx==tx and fy==ty then return "原地" end
  if Map and Map.GetAdjacentPlot then
    local steps=bfsHexPath(fx,fy,tx,ty,true) or bfsHexPath(fx,fy,tx,ty,false)
    if steps and #steps>0 then
      return formatStepByStep(steps)
    end
  end
  local d=Map and Map.GetPlotDistance and Map.GetPlotDistance(fx,fy,tx,ty) or 1
  local dir=hexDirFallback(fx,fy,tx,ty)
  local steps={}
  for i=1,math.min(math.max(1,d),6) do steps[i]=dir end
  return formatStepByStep(steps)
end
local function unitMoveText(u,toPlot)
  if not u or not toPlot or not Map or not Map.GetPlot then return "" end
  return hexMoveText(Map.GetPlot(u:GetX(),u:GetY()),toPlot)
end
local function advanceSeed(s,k)
  for _=1,(k or 0) do s=VLMath.step(s) end
  return s
end
local function cloneState(st,patch,addGroup)
  local out={}
  for k,v in pairs(st) do out[k]=v end
  local h={}
  if st.history then for k,v in pairs(st.history) do h[k]=v end end
  if addGroup then h[addGroup]=(h[addGroup] or 0)+1 end
  out.history=h
  if patch then for k,v in pairs(patch) do out[k]=v end end
  return out
end

local function unitType(u)
  local idx=u.GetUnitType and u:GetUnitType() or (u.GetType and u:GetType())
  return idx and GameInfo and GameInfo.Units and GameInfo.Units[idx] or nil
end
local function name(u)
  local info=unitType(u)
  local label=info and info.Name and Locale.Lookup(info.Name) or "单位"
  return label.." #"..u:GetID()
end
local function shortName(u)
  local info=unitType(u)
  return info and info.Name and Locale.Lookup(info.Name) or "单位"
end
local function kind(u)
  local info=unitType(u)
  return info and info.UnitType or ""
end
local function visible(p,id)
  return p and PlayersVisibility[id] and PlayersVisibility[id]:IsVisible(p:GetX(),p:GetY())
end
local function revealed(p,id)
  if not p or not PlayersVisibility[id] then return true end
  if PlayersVisibility[id].IsRevealed then return PlayersVisibility[id]:IsRevealed(p:GetX(),p:GetY()) end
  return visible(p,id)
end
local function hut(p,id)
  return visible(p,id) and p:GetImprovementType()==GameInfo.Improvements.IMPROVEMENT_GOODY_HUT.Index
end

local history={}
local function currentHistory(id)
  -- In live games (Game.GetProperty available), trust save-persisted history directly to avoid stale S/L cache.
  if Game and Game.GetProperty then
    local ok,persisted=pcall(function()
      return ExposedMembers and ExposedMembers.VLGetHistory and ExposedMembers.VLGetHistory(id)
    end)
    if ok and type(persisted)=="table" then
      local out={}
      for k,v in pairs(persisted) do out[k]=v end
      return out
    end
  end
  local out={}
  for k,v in pairs(history) do out[k]=v end
  return out
end

local function historyCoverage()
  local ok,t=pcall(function()
    return ExposedMembers and ExposedMembers.VLHistoryFirstTurn and ExposedMembers.VLHistoryFirstTurn()
  end)
  if ok and type(t)=="number" and t<=1 then
    return "首回合起记录（此前采集未知）"
  elseif ok and type(t)=="number" then
    return "历史不完整：第"..t.."回合起记录"
  end
  return "历史覆盖未证实"
end

local function hasRules()
  return GameInfo and GameInfo.GoodyHuts and GameInfo.GoodyHutSubTypes
end

local function getSpeed()
  local ok,sp=pcall(function()
    return GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()].CostMultiplier
  end)
  if ok and type(sp)=="number" and sp>0 then return sp end
  return nil
end

local function inspectScenario(player,u,override)
  local id=Game.GetLocalPlayer()
  local opts={speed=getSpeed(),history=currentHistory(id)}
  if override then
    for k,v in pairs(override) do opts[k]=v end
  end
  return VLForecast.inspect(player,u,opts)
end

local choices,choiceMeta,currentKey,currentSeed={},{},nil,nil
local simulate=true
local function close()
  currentKey=nil
  page=1
  page1Rows,page2Rows={},{}
  page1Summary,page2Summary,page1DirectRes="","",nil
  target=nil rows={} choices={} choiceMeta={} who=nil wantList={} wantId=nil
  Controls.Panel:SetHide(true)
end

local function setCard1Icon(res)
  if not Controls.DirectIcon or not Controls.DirectIcon.SetIcon then return end
  local okIc=false
  if res and res.icons then
    for _,ic in ipairs(res.icons) do
      local ok,found=pcall(function() return Controls.DirectIcon:SetIcon(ic) end)
      if ok and found then okIc=true break end
    end
  end
  Controls.DirectIcon:SetHide(not okIc)
  if Controls.DirectBadge then
    if okIc and res and res.badge and res.badge~="" then
      Controls.DirectBadge:SetText(res.badge)
      Controls.DirectBadge:SetHide(false)
    else
      Controls.DirectBadge:SetHide(true)
    end
  end
end

local function selectRow()
  rows=(page==2 and #page2Rows>0) and page2Rows or (page==1 and page1Rows or page2Rows)
  if at>#rows then at=1 end
  -- Update page flip button & Card 1 header/icon for current page.
  pcall(function()
    if Controls.LblPageBtn then
      Controls.LblPageBtn:SetText(page==1 and "移动可能 ▶" or "◀ 当前预测")
    end
    if Controls.LblNext then
      Controls.LblNext:SetText(page==1 and "下一个当前方案" or "下一个可能奖励")
    end
  end)
  local r=rows[at]
  if page==2 then
    if r and r.res then
      Controls.Direct:SetText("移动可能 → "..r.res.detail)
      setCard1Icon(r.res)
    else
      Controls.Direct:SetText("移动可能 → 本回合暂无新事件奖励")
      setCard1Icon(page1DirectRes)
    end
    if Controls.TurnSummary then Controls.TurnSummary:SetText(page2Summary) end
  else
    if page1DirectRes then
      Controls.Direct:SetText("直接进村 → "..page1DirectRes.detail)
      setCard1Icon(page1DirectRes)
    end
    if Controls.TurnSummary and page1Summary~="" then Controls.TurnSummary:SetText(page1Summary) end
  end

  if not r then
    Controls.Alt:SetText(page==1 and "本回合暂无其他当前方案" or "本回合暂无其他已建模可能")
    Controls.Step:SetText("当前无可配合改结果的单位动作")
    Controls.Hint:SetText("可直接进村，或等下一回合刷新随机数")
    return
  end
  if r.step1 then
    local prefix=page==1 and "当前方案 " or "可能奖励 "
    local badge=r.rewardLabel and ("可得「"..r.rewardLabel.."」") or ""
    local kindTag=r.tag and ("【"..r.tag.."】") or ""
    Controls.Alt:SetText(prefix..at.."/"..#rows.." · "..badge..kindTag)
    Controls.Step:SetText(r.step1)
    Controls.Hint:SetText(r.step2 or ("2. "..name(who).." "..unitMoveText(who,target).." 进村 "..xy(target)))
  else
    Controls.Alt:SetText((r.label and ("同档记录  ·  "..r.label) or "待实测路线").."   "..at.."/"..#rows)
    Controls.Step:SetText("1. "..name(r.actor).." "..unitMoveText(r.actor,r.p).." 到 "..xy(r.p).." 停下")
    Controls.Hint:SetText("2. "..name(who).." "..unitMoveText(who,target).." 再进村 "..xy(target))
  end
  print("VL|preview|"..r.code)
end

local function countFogAround(p,id)
  if not p or not Map or not Map.GetPlot then return 0 end
  local px,py=p:GetX(),p:GetY()
  local cnt=0
  for dx=-2,2 do
    for dy=-2,2 do
      if dx~=0 or dy~=0 then
        local np=Map.GetPlot(px+dx,py+dy)
        if np and not revealed(np,id) then
          local okD,dist=pcall(Map.GetPlotDistance,px,py,np:GetX(),np:GetY())
          if not okD or dist<=2 then cnt=cnt+1 end
        end
      end
    end
  end
  return cnt
end

local function isEnemyCombatUnit(player,id,otherUnit)
  if not otherUnit or not otherUnit.GetOwner then return false end
  local owner=otherUnit:GetOwner()
  if not owner or owner==id then return false end
  local info=unitType(otherUnit)
  if info then
    local isCombat=(info.Combat or 0)>0 or (info.RangedCombat or 0)>0 or (info.Bombard or 0)>0 or (info.AntiAirCombat or 0)>0
    if not isCombat then return false end
  end
  if owner==63 then return true end
  local ok,war=pcall(function()
    local dip=player and player.GetDiplomacy and player:GetDiplomacy()
    return dip and dip.IsAtWarWith and dip:IsAtWarWith(owner)
  end)
  return ok and war or false
end

local function scanCombatOptions(player,id,excludeId)
  local melee,ranged={},{}
  local barbCampIdx=GameInfo and GameInfo.Improvements and GameInfo.Improvements.IMPROVEMENT_BARBARIAN_CAMP and GameInfo.Improvements.IMPROVEMENT_BARBARIAN_CAMP.Index
  pcall(function()
    for _,u in player:GetUnits():Members() do
      if u:GetID()~=excludeId and u:GetMovesRemaining()>0 then
        local canAttack=true
        if u.GetAttacksRemaining then
          local okAtk,rem=pcall(function() return u:GetAttacksRemaining() end)
          if okAtk and type(rem)=="number" and rem<=0 then canAttack=false end
        end
        if canAttack then
          local info=unitType(u)
          local isMelee=info and (info.Combat or 0)>0
          local isRanged=info and (info.RangedCombat or 0)>0
          local uDom=info and info.Domain
          local ux,uy=u:GetX(),u:GetY()
          local up=Map and Map.GetPlot and Map.GetPlot(ux,uy)
          local unitWater=up and up.IsWater and up:IsWater() or false
          if isMelee and Map and Map.GetAdjacentPlot then
            for d=0,5 do
              local np=Map.GetAdjacentPlot(ux,uy,d)
              if np and visible(np,id) then
                local badPlot=(np.IsImpassable and np:IsImpassable()) or (np.IsMountain and np:IsMountain())
                local targetWater=np.IsWater and np:IsWater() or false
                local domainOk=not badPlot
                if domainOk and uDom=="DOMAIN_LAND" then
                  domainOk=(not targetWater) and (not unitWater)
                elseif domainOk and uDom=="DOMAIN_SEA" then
                  domainOk=targetWater
                elseif domainOk and np.IsWater and up and up.IsWater then
                  domainOk=(targetWater==unitWater)
                end
                if domainOk then
                  local isCamp=barbCampIdx~=nil and np.GetImprovementType and np:GetImprovementType()==barbCampIdx
                  for _,eu in pairs(Units.GetUnitsInPlot(np) or {}) do
                    if isEnemyCombatUnit(player,id,eu) then
                      melee[#melee+1]={actor=u,p=np,dir=HEX_DIRS[d],isBarbCamp=isCamp}
                      break
                    end
                  end
                end
              end
            end
          end
          if isRanged and UnitOperationTypes and UnitOperationTypes.RANGE_ATTACK
            and UnitManager.CanStartOperation and UnitManager.CanStartOperation(u,UnitOperationTypes.RANGE_ATTACK) then
            local targetPlot=nil
            local rng=(info and info.Range and info.Range>0) and info.Range or 2
            if Map and Map.GetPlot and Map.GetPlotDistance then
              for dx=-rng,rng do
                for dy=-rng,rng do
                  if not targetPlot and (dx~=0 or dy~=0) then
                    local tp=Map.GetPlot(ux+dx,uy+dy)
                    if tp and visible(tp,id) then
                      local okD,dist=pcall(Map.GetPlotDistance,ux,uy,tp:GetX(),tp:GetY())
                      if okD and dist<=rng then
                        for _,eu in pairs(Units.GetUnitsInPlot(tp) or {}) do
                          if isEnemyCombatUnit(player,id,eu) then
                            targetPlot=tp
                            break
                          end
                        end
                      end
                    end
                  end
                end
              end
            end
            ranged[#ranged+1]={actor=u,p=up,targetPlot=targetPlot}
          end
        end
      end
    end
  end)
  return melee,ranged
end

-- Find best single-step (1-hex first) fog-revealing move per movable unit (distinct units).
local function scanFogMoves(id,allTrials)
  local bestByActor={}
  for _,t in ipairs(allTrials) do
    local aid=t.actor:GetID()
    local canUse=(aid~=who:GetID())
      or (who and who:GetMovesRemaining()>=2 and Map.GetPlotDistance(t.p:GetX(),t.p:GetY(),target:GetX(),target:GetY())==1)
    if canUse then
      local fog=countFogAround(t.p,id)
      if fog>0 then
        local stepDist=Map.GetPlotDistance(t.actor:GetX(),t.actor:GetY(),t.p:GetX(),t.p:GetY())
        local cur=bestByActor[aid]
        -- Always prefer 1-hex adjacent steps over multi-hex jumps so unit guidance stays tile-by-tile.
        local better=(not cur)
          or (stepDist==1 and cur.stepDist~=1)
          or ((stepDist==1)==(cur.stepDist==1) and (stepDist<cur.stepDist or (stepDist==cur.stepDist and fog>cur.fog)))
        if better then
          bestByActor[aid]={actor=t.actor,actorId=aid,p=t.p,fog=fog,stepDist=stepDist,code=t.code}
        end
      end
    end
  end
  local list={}
  for _,v in pairs(bestByActor) do list[#list+1]=v end
  table.sort(list,function(a,b)
    if a.actorId==who:GetID() then return false end
    if b.actorId==who:GetID() then return true end
    if a.stepDist~=b.stepDist then return a.stepDist<b.stepDist end
    return a.fog>b.fog
  end)
  return list
end

-- BFS solver for ALL rewards obtainable THIS TURN via real unit combinations!
local function solveThisTurn(player,id,s,st,directRes,otherHuts,meleeTargets,rangedTargets,settler,fogList)
  local certainByReward={} -- rewardId -> list of {tag, shortTag, step1, step2, p, code, res, depth}
  local fogByReward={}     -- rewardId -> list of {tag, shortTag, step1, step2, p, code, res, k}
  local function addPlan(bucket,rid,plan)
    bucket[rid]=bucket[rid] or {}
    local list=bucket[rid]
    if #list>=2 then return end
    for _,ex in ipairs(list) do if ex.code==plan.code then return end end
    list[#list+1]=plan
  end

  local meta=who and choiceMeta[who:GetID()] or {reachable=true,dist=1}
  local enterDir=unitMoveText(who,target)
  local enterSuffix=meta.reachable and "" or (meta.dist==1 and "（行动力不足，下回合进村）" or ("（距"..meta.dist.."格）"))

  -- Candidate pre-actions; only direct/swap live-state forecasts go on page 1.
  local actions={}
  local seenAct={}
  if not st.hasCity and settler then
    local sp=Map.GetPlot(settler:GetX(),settler:GetY())
    actions[#actions+1]={kind="found",actor=settler,actorId=settler:GetID(),p=sp,
      desc=shortName(settler).."原地建城",short="建城",code="F"..settler:GetID()}
  end
  for _,oh in ipairs(otherHuts) do
    if #actions<7 and not seenAct["H"..oh.p:GetIndex()] then
      seenAct["H"..oh.p:GetIndex()]=true
      actions[#actions+1]={kind="hut",actor=oh.actor,actorId=oh.actor:GetID(),p=oh.p,
        st=inspectScenario(player,oh.actor),
        desc=shortName(oh.actor)..unitMoveText(oh.actor,oh.p).."踩"..xy(oh.p),
        short="先踩他村",code="H"..oh.p:GetIndex()}
    end
  end
  for _,mt in ipairs(meleeTargets) do
    if #actions<7 and not seenAct["M"..mt.actor:GetID()] then
      seenAct["M"..mt.actor:GetID()]=true
      local campNote=mt.isBarbCamp and "；清营地结社模式可能+6" or ""
      actions[#actions+1]={kind="melee",actor=mt.actor,actorId=mt.actor:GetID(),p=mt.p,dir=mt.dir,
        desc=shortName(mt.actor).."向"..mt.dir.."1格近战攻击（RNG+5"..campNote.."）",short="近战+5",code="M"..mt.actor:GetID()}
    end
  end
  for _,rt in ipairs(rangedTargets) do
    if #actions<7 and not seenAct["R"..rt.actor:GetID()] then
      seenAct["R"..rt.actor:GetID()]=true
      local tgtHint=rt.targetPlot and xy(rt.targetPlot) or ""
      actions[#actions+1]={kind="ranged",actor=rt.actor,actorId=rt.actor:GetID(),p=rt.p,
        desc=shortName(rt.actor).."远程攻击"..tgtHint.."敌方单位（RNG+4）",short="远程+4",code="R"..rt.actor:GetID()}
    end
  end

  -- BFS over action combinations (depth 0..3, max 64 states).
  local q={{seed=s,st=st,used={},steps={},shorts={},codes={},firstPlot=nil,depth=0,lastNonHut=0}}
  local qi=1
  local visited={}
  while qi<=#q and qi<=64 do
    local cur=q[qi]
    qi=qi+1

    -- Evaluate picker `who` at this state.
    local rWho=VLForecast.rollDetailed(VLForecast.poolForState(cur.st),cur.seed,cur.st.secretSocieties,player,cur.st.speed)
    if rWho then
      if cur.depth==0 then
        addPlan(certainByReward,rWho.id,{
          tag="当前状态预测",shortTag="直踩",
          step1="按当前状态预测，若途中无额外事件可得「"..rWho.detail.."」",
          step2="让 "..name(who).." "..enterDir.." 进村 "..xy(target)..enterSuffix,
          p=target,code="DIRECT@"..rWho.id,res=rWho,depth=0
        })
      else
        local comboShort=table.concat(cur.shorts,"+")
        addPlan(fogByReward,rWho.id,{
          tag="条件推演 · "..comboShort,shortTag=comboShort,
          step1="1. "..table.concat(cur.steps," → "),
          step2="2. 执行前置动作后刷新；若预测仍一致，再让 "..name(who).." "..enterDir.." 进村 "..xy(target)..enterSuffix.." → 得「"..rWho.detail.."」",
          p=cur.firstPlot or target,code="COMBO@"..table.concat(cur.codes,"_"),res=rWho,depth=cur.depth
        })
      end
    end

    -- Evaluate swapping to another reachable unit in 6 rings (not used in cur.used).
    for _,u2 in ipairs(choices) do
      local uid2=u2:GetID()
      if uid2~=who:GetID() and not cur.used[uid2] then
        local m2=choiceMeta[uid2]
        if m2 and m2.reachable then
          local st2=inspectScenario(player,u2,{hasCity=cur.st.hasCity,hasRelicSlot=cur.st.hasRelicSlot,history=cur.st.history})
          local r2=VLForecast.rollDetailed(VLForecast.poolForState(st2),cur.seed,st2.secretSocieties,player,st2.speed)
          if r2 and (not rWho or r2.id~=rWho.id) then
            local sTag=cur.depth==0 and ("换"..shortName(u2)) or (table.concat(cur.shorts,"+").."+换"..shortName(u2))
            addPlan(cur.depth==0 and certainByReward or fogByReward,r2.id,{
              tag="条件推演 · "..sTag,shortTag=sTag,
              step1=cur.depth==0 and ("1. 改派 "..name(u2).."（"..(st2.hurt and "受伤" or "满血").."）"..unitMoveText(u2,target).."进村 "..xy(target))
                or ("1. "..table.concat(cur.steps," → ")),
              step2=cur.depth==0 and ("2. 无需改随机数 → 得「"..r2.detail.."」")
                or ("2. 前置动作后刷新，再改派 "..name(u2).." "..unitMoveText(u2,target).." 进村 → 得「"..r2.detail.."」"),
              p=cur.firstPlot or Map.GetPlot(u2:GetX(),u2:GetY()),
              code="SWAP@"..uid2.."@"..table.concat(cur.codes,"_"),res=r2,depth=cur.depth+1
            })
          end
        end
      end
    end

    -- Expand combinations up to depth 3.
    if cur.depth<3 then
      for idx,act in ipairs(actions) do
        if not cur.used[act.actorId] and (act.kind=="hut" or idx>cur.lastNonHut) then
          local nSeed,nSt,stepDesc=cur.seed,cur.st,act.desc
          local okAct=true
          if act.kind=="found" then
            if cur.st.hasCity then okAct=false
            else nSt=cloneState(cur.st,{hasCity=true,hasRelicSlot=true}) end
          elseif act.kind=="hut" then
            local hSt=cloneState(act.st,{hasCity=cur.st.hasCity,hasRelicSlot=cur.st.hasRelicSlot,history=cur.st.history})
            local r1=VLForecast.rollDetailed(VLForecast.poolForState(hSt),cur.seed,hSt.secretSocieties,player,hSt.speed)
            if not r1 or not VLForecast.chainEligibilityKnown(r1.id,hSt.secretSocieties) then
              okAct=false -- state-changing reward: refresh after this action instead of guessing the next pool
            else
              nSeed=r1.afterSeed
              nSt=cloneState(cur.st,nil,r1.group)
              stepDesc=act.desc.."（先得"..r1.short.."，RNG+"..r1.calls.."）"
            end
          elseif act.kind=="melee" then
            -- Live-verified (45/45 in RandCalls.csv): 2x Unit Combat Damage + 3x CombatResults Object = +5.
            nSeed=advanceSeed(cur.seed,5)
          elseif act.kind=="ranged" then
            -- Live-verified (9/9 in RandCalls.csv, incl. T41 #458756): 1x Unit Combat Damage + 3x CombatResults Object = +4.
            nSeed=advanceSeed(cur.seed,4)
          end
          if okAct then
            local vKey=tostring(nSeed).."|"..(nSt.hasCity and "1" or "0").."|"..table.concat(cur.codes,",")..","..act.code
            if not visited[vKey] then
              visited[vKey]=true
              local uNext={}
              for k,v in pairs(cur.used) do uNext[k]=v end
              uNext[act.actorId]=true
              local stNext={} for i,v in ipairs(cur.steps) do stNext[i]=v end stNext[#stNext+1]=stepDesc
              local shNext={} for i,v in ipairs(cur.shorts) do shNext[i]=v end shNext[#shNext+1]=act.short
              local cdNext={} for i,v in ipairs(cur.codes) do cdNext[i]=v end cdNext[#cdNext+1]=act.code
              q[#q+1]={
                seed=nSeed,st=nSt,used=uNext,steps=stNext,shorts=shNext,codes=cdNext,
                firstPlot=cur.firstPlot or act.p,depth=cur.depth+1,
                lastNonHut=(act.kind=="hut") and cur.lastNonHut or idx
              }
            end
          end
        end
      end
    end
  end

  -- Fog-exploration probabilistic rewards this turn (using actual movable fog units!).
  if #fogList>0 then
    local primaryFog=fogList[1]
    local maxFogRng=math.min(6,2*#fogList)
    local pBase=VLForecast.poolForState(st)
    for k=1,maxFogRng do
      local rF=VLForecast.rollDetailed(pBase,advanceSeed(s,k),st.secretSocieties,player,st.speed)
      if rF and not certainByReward[rF.id] then
        addPlan(fogByReward,rF.id,{
          tag="探路碰事件 · 需RNG+"..k,shortTag="事件+"..k,
          step1="1. 派 "..name(primaryFog.actor).." "..unitMoveText(primaryFog.actor,primaryFog.p).." 探雾"..xy(primaryFog.p).."（空雾=0；遇新地标+1/城邦或湖+2）",
          step2="2. 若触发事件使顶部变为「"..rF.detail.."」，再让 "..name(who).." "..enterDir.." 进村"..enterSuffix,
          p=primaryFog.p,code="FOG@"..k.."@"..rF.id,res=rF,k=k
        })
      end
    end
    -- Also check first City-State contact (+2 / +1 AND unlocks Diplomacy pool n+800!).
    if not st.hasMetCityState then
      local stCS=cloneState(st,{hasMetCityState=true})
      local pCS=VLForecast.poolForState(stCS)
      for _,k in ipairs({2,1}) do
        local rCS=VLForecast.rollDetailed(pCS,advanceSeed(s,k),stCS.secretSocieties,player,stCS.speed)
        if rCS and not certainByReward[rCS.id] then
          addPlan(fogByReward,rCS.id,{
            tag="首遇城邦 · +"..k.."且开外交池",shortTag="遇城邦+"..k,
            step1="1. 派 "..name(primaryFog.actor).." "..unitMoveText(primaryFog.actor,primaryFog.p).." 揭雾首遇城邦（RNG+"..k.." 且 n+800）",
            step2="2. 遇城邦后确认顶部变为「"..rCS.detail.."」，再让 "..name(who).." "..enterDir.." 进村"..enterSuffix,
            p=primaryFog.p,code="MEETCS@"..k.."@"..rCS.id,res=rCS,k=k
          })
        end
      end
    end
  end

  return certainByReward,fogByReward
end

  -- Build Page 2 (Possible via Unit Movement: fog events, landmark naming +1, lake/city-state +2, or hurt toggle).
  local function buildPossibleList(player,id,s,st,directRes,certainByReward,fogByReward,fogList,allCand)
    local out={}
    if not directRes then return out end
    local added={}
    for _,rid in ipairs(allCand) do
      if rid~=directRes.id and fogByReward[rid] and not certainByReward[rid] then
        local p0=fogByReward[rid][1]
        p0.rewardLabel=p0.res.detail
        p0.tag="可能 · "..p0.shortTag
        out[#out+1]=p0
        added[rid]=true
      end
    end
    -- Also include injury-state toggle as a possible unit-state change if it yields a different reward.
    local stFlip=inspectScenario(player,who,{hurt=not st.hurt})
    local rFlip=VLForecast.rollDetailed(VLForecast.poolForState(stFlip),s,stFlip.secretSocieties,player,stFlip.speed)
    if rFlip and rFlip.id~=directRes.id and not certainByReward[rFlip.id] and not added[rFlip.id] then
      local enterDir=unitMoveText(who,target)
      out[#out+1]={
        tag=st.hurt and "可能 · 回满血进村" or "可能 · 受伤后进村",
        shortTag=st.hurt and "回血" or "受伤",
        rewardLabel=rFlip.detail,
        step1=st.hurt and ("1. 让 "..name(who).." 先回满血（移出治疗池）") or ("1. 让 "..name(who).." 先受伤或换受伤单位（加入治疗池）"),
        step2="2. 再"..enterDir.."进村 "..xy(target).." → 可得「"..rFlip.detail.."」",
        p=Map.GetPlot(who:GetX(),who:GetY()),
        code="HURT@"..who:GetID(),
        res=rFlip
      }
      added[rFlip.id]=true
    end
    -- If no fog units exist this turn, show a clear honest page-2 explanation.
    if #out==0 then
      local fg=fogList[1]
      out[#out+1]={
        tag="本回合无额外可能",
        rewardLabel=directRes.detail,
        step1=fg and ("已有探路单位 "..name(fg.actor).."，但近程事件(+1~+6)内未出现新奖励")
          or "本回合无其他可探雾/战斗的单位（普通可见平地走位消耗 0 RNG）",
        step2="建议点击「下一回合」刷新随机数，或直接按第 1 页方案进村",
        p=fg and fg.p or target,
        code="POSS_NONE@"..directRes.id,
        res=directRes
      }
    end
    return out
  end

  -- Page 1: direct and alternative reachable units at the current state.
  local function buildExecutableList(player,id,s,st,directRes,book,allTrials,certainByReward,fogByReward,allCand)
    local out={}
    if not directRes then
      local verified={}
      for _,r in ipairs(allTrials) do
        if r.actor:GetID()~=who:GetID() and book[r.code] and book[r.code]~=book.D then
          r.label=book[r.code]
          verified[#verified+1]=r
        end
      end
      verified=VLMath.pick(verified)
      for _,r in ipairs(verified) do out[#out+1]=r end
      local trials={}
      for _,r in ipairs(allTrials) do
        if r.actor:GetID()~=who:GetID() and not book[r.code] and #trials<32 then
          trials[#trials+1]=r
        end
      end
      for _,r in ipairs(trials) do out[#out+1]=r end
      return out
    end
    local meta=who and choiceMeta[who:GetID()] or {reachable=true,dist=1}
    if not meta.reachable then
      -- Check if any OTHER reachable unit exists in 6 rings; if so include direct swap plans.
      for _,rid in ipairs(allCand) do
        if certainByReward[rid] then
          for _,p in ipairs(certainByReward[rid]) do
            if p.code:find("^SWAP@") then
              p.rewardLabel=p.res.detail
              out[#out+1]=p
            end
          end
        end
      end
      if #out==0 then
        out[#out+1]={
          tag="本回合无法进村",
          rewardLabel=directRes.detail,
          step1="当前选定单位 "..name(who)..(meta.dist==1 and " 行动力不足" or (" 距村庄 "..meta.dist.." 格")),
          step2="请点「切换拾取者」换可达单位，或下回合再进村",
          p=Map.GetPlot(who:GetX(),who:GetY()),
          code="DIRECT@"..directRes.id
        }
      end
      return out
    end
    -- Current-state alternatives; multi-action scenarios are on page 2.
    local added={}
    for _,rid in ipairs(allCand) do
      if rid~=directRes.id and certainByReward[rid] then
        local p0=certainByReward[rid][1]
        p0.rewardLabel=p0.res.detail
        p0.tag="条件推演 · "..p0.shortTag
        out[#out+1]=p0
        added[rid]=true
      end
    end
    -- Always include the direct pickup plan.
    if certainByReward[directRes.id] then
      local pDir=certainByReward[directRes.id][1]
      pDir.rewardLabel=pDir.res.detail
      pDir.tag="直接进村"
      if #out==0 then
        pDir.step2="让 "..name(who).." "..unitMoveText(who,target).." 进村 "..xy(target).."（本回合无其他已建模方案；空雾/纯走位不改随机数，想换奖励请下回合或战斗/首遇城邦后刷新）"
        out[1]=pDir
      else
        out[#out+1]=pDir
      end
    end
    return out
  end

local function bestUnitForPlot(player,p,preferId)
  local px,py=p:GetX(),p:GetY()
  local best,bestReach,bestDist,bestMoves=nil,false,9999,-1
  for _,u in player:GetUnits():Members() do
    local dist=Map.GetPlotDistance(u:GetX(),u:GetY(),px,py)
    local reach=false
    if u:GetMovesRemaining()>0 then
      local ok,ps=pcall(UnitManager.GetReachableMovement,u)
      if ok and type(ps)=="table" then
        local idx=p:GetIndex()
        for _,k in ipairs(ps) do if k==idx then reach=true break end end
      end
    end
    if reach or dist<=6 then
      if preferId and u:GetID()==preferId then return u,reach,dist end
      local better=(reach and not bestReach)
        or (reach==bestReach and dist<bestDist)
        or (reach==bestReach and dist==bestDist and u:GetMovesRemaining()>bestMoves)
      if not best or better then
        best,bestReach,bestDist,bestMoves=u,reach,dist,u:GetMovesRemaining()
      end
    end
  end
  return best,bestReach,bestDist
end

local function show(prefer,keep,keepWant)
  currentKey=nil
  local id=Game.GetLocalPlayer()
  if not hut(target,id) then close() return end
  local idx=target:GetIndex()
  local player=Players[id]
  local all,signature,otherHuts={}, {}, {}
  local settler=nil
  choices={}
  choiceMeta={}
  who=nil
  rows={}
  at=1
  local s=seed()
  local tx,ty=target:GetX(),target:GetY()
  for _,u in player:GetUnits():Members() do
    local here=Map.GetPlot(u:GetX(),u:GetY()):GetIndex()
    local moves=u:GetMovesRemaining()
    local dist=Map.GetPlotDistance(u:GetX(),u:GetY(),tx,ty)
    signature[#signature+1]=table.concat({u:GetID(),u.GetUnitType and u:GetUnitType() or u:GetType(),here,moves},":")
    if not settler and kind(u)=="UNIT_SETTLER" and moves>0 then
      local okF,canF=pcall(function()
        return UnitOperationTypes and UnitOperationTypes.FOUND_CITY
          and UnitManager.CanStartOperation and UnitManager.CanStartOperation(u,UnitOperationTypes.FOUND_CITY)
      end)
      if okF and canF then settler=u end
    end
    local reachTarget=false
    if moves>0 then
      local ok,ps=pcall(UnitManager.GetReachableMovement,u)
      if ok and type(ps)=="table" then
        for _,k in ipairs(ps) do
          if k==idx then
            reachTarget=true
          elseif type(k)=="number" and k~=here then
            local p=Map.GetPlotByIndex(k)
            if visible(p,id) then
              if hut(p,id) then
                otherHuts[#otherHuts+1]={actor=u,p=p}
              elseif next(Units.GetUnitsInPlot(p) or {})==nil then
                all[#all+1]={actor=u,p=p,code=u:GetID().."@"..k}
              end
            end
          end
        end
      end
    end
    if reachTarget or dist<=6 then
      choices[#choices+1]=u
      choiceMeta[u:GetID()]={reachable=reachTarget,dist=dist,moves=moves}
    end
  end
  table.sort(choices,function(a,b)
    local ma,mb=choiceMeta[a:GetID()],choiceMeta[b:GetID()]
    if ma.reachable~=mb.reachable then return ma.reachable end
    if ma.dist~=mb.dist then return ma.dist<mb.dist end
    if ma.moves~=mb.moves then return ma.moves>mb.moves end
    return a:GetID()<b:GetID()
  end)
  -- When opening fresh (keepWant==nil and prefer is not reachable), auto-prefer a this-turn-reachable unit!
  local preferUnit=nil
  for _,u in ipairs(choices) do
    if prefer and u:GetID()==prefer then preferUnit=u break end
  end
  if preferUnit and (keepWant=="explicit_switch" or choiceMeta[preferUnit:GetID()].reachable or not (choices[1] and choiceMeta[choices[1]:GetID()].reachable)) then
    who=preferUnit
  else
    who=choices[1]
  end

  Controls.Panel:SetHide(false)
  if who then
    local m=choiceMeta[who:GetID()]
    local tag=m.reachable and "本回合直达" or (m.dist==1 and "一环·行动力不足" or ("距"..m.dist.."格"))
    Controls.Title:SetText("村庄 "..xy(target).."  |  "..name(who).."（"..unitMoveText(who,target).." · "..tag.."）")
  else
    Controls.Title:SetText("村庄 "..xy(target).."  |  6环内暂无己方单位")
  end
  Controls.Status:SetText("RNG "..tostring(s or "不可用").."  偏移 "..tostring(delta or "-"))
  if Controls.TurnSummary then Controls.TurnSummary:SetText("本回合当前预测：暂无数据") end
  if Controls.FogSummary then Controls.FogSummary:SetText("本回合揭雾可博：暂无数据") end
  Controls.Hint:SetText("提示：历史与途中事件影响奖励；组合动作后重新刷新预测")
  Controls.Forecast:SetText("暂无可用推算")
  if not who then
    Controls.Direct:SetText("6 环以内未检测到己方单位")
    wantList={} wantId=nil
    selectRow()
    return
  end
  table.sort(signature)
  local key=table.concat({Game.GetCurrentGameTurn(),id,idx,who:GetID(),s or "NA",table.concat(signature,",")},"/")
  currentKey,currentSeed=key,s
  print("VL|KEY|"..key)
  local book=VLBook[key] or {}

  local usableOtherHuts={}
  local seenOther={}
  for _,oh in ipairs(otherHuts) do
    local pIdx=oh.p:GetIndex()
    if oh.actor:GetID()~=who:GetID() and not seenOther[pIdx] then
      seenOther[pIdx]=true
      usableOtherHuts[#usableOtherHuts+1]=oh
    end
  end

  local st,pool,directRes=nil,nil,nil
  if s and hasRules() then
    local ok,res=pcall(function()
      st=inspectScenario(player,who)
      pool=VLForecast.poolForState(st)
      return VLForecast.rollDetailed(pool,s,st.secretSocieties,player,st.speed)
    end)
    if ok and res then
      directRes=res
      lastPreview[idx]={turn=Game.GetCurrentGameTurn(),seed=s,reward=res.id,detail=res.detail,unit=who:GetID()}
    elseif not ok then
      print("VL|forecast_error|"..tostring(res))
    end
  end

  table.sort(all,function(a,b)
    local da=Map.GetPlotDistance(a.actor:GetX(),a.actor:GetY(),a.p:GetX(),a.p:GetY())
    local db=Map.GetPlotDistance(b.actor:GetX(),b.actor:GetY(),b.p:GetX(),b.p:GetY())
    if da==db then return a.code<b.code end
    return da<db
  end)

  local certainByReward,fogByReward,fogList,allCand={},{},{},{}
  page1DirectRes=directRes
  page1Summary,page2Summary="",""
  if directRes then
    local extraNote=book.D and (" · 同档 "..book.D) or ""
    Controls.Direct:SetText("直接进村 → "..directRes.detail..extraNote)
    Controls.Status:SetText("RNG "..tostring(s).." (偏"..tostring(delta or "-")..") | "..VLForecast.stateSummary(st).." | "..historyCoverage())
    setCard1Icon(directRes)

    local meleeTargets,rangedTargets=scanCombatOptions(player,id,who:GetID())
    fogList=scanFogMoves(id,all)
    certainByReward,fogByReward=solveThisTurn(player,id,s,st,directRes,usableOtherHuts,meleeTargets,rangedTargets,settler,fogList)
    allCand=VLForecast.candidateRewards(st,{canFound=(settler~=nil),canToggleHurt=true,canMeetCS=(not st.hasMetCityState)})

    local summaryParts,addedSum={},{}
    local m=choiceMeta[who:GetID()]
    if m and m.reachable then
      summaryParts[#summaryParts+1]="★"..directRes.short
      addedSum[directRes.id]=true
      for _,rid in ipairs(allCand) do
        if not addedSum[rid] and certainByReward[rid] then
          summaryParts[#summaryParts+1]=certainByReward[rid][1].res.short.."("..certainByReward[rid][1].shortTag..")"
          addedSum[rid]=true
        end
      end
      page1Summary="【1/2 当前预测 · "..#summaryParts.."种】"..table.concat(summaryParts," | ")
    else
      page1Summary="【1/2 当前预测】当前单位行动力不足或未到达，仅作参考"
    end
    wantList=allCand
    wantId=allCand[1]
  else
    Controls.Direct:SetText("直接进村  ·  "..(book.D and ("同档记录 "..book.D) or "奖励未知，尚未采样"))
    setCard1Icon(nil)
    wantList={} wantId=nil
  end

  if s and not simulate then
    local a=VLMath.step(s)
    local b=VLMath.step(a)
    Controls.Forecast:SetText("原始读数 · 下两次高 16 位："..math.floor(a/65536).." / "..math.floor(b/65536).."（0–65535）")
  elseif s and directRes and pool then
    Controls.Forecast:SetText("直接进村 → "..directRes.detail.." "..directRes.x.."/"..directRes.n.." "..directRes.y.."/"..directRes.m)
  elseif s and hasRules() then
    Controls.Forecast:SetText("当前条件下候选奖励池为空，请检查城市/回合/速度状态")
  elseif s then
    local a=VLMath.step(s)
    local b=VLMath.step(a)
    Controls.Forecast:SetText("假设立即抽取 · 两次高 16 位读数[NEWLINE]"..math.floor(a/65536).." 和 "..math.floor(b/65536).."（范围 0–65535）")
  end

  page1Rows=buildExecutableList(player,id,s,st,directRes,book,all,certainByReward,fogByReward,allCand)
  page2Rows=buildPossibleList(player,id,s,st,directRes,certainByReward,fogByReward,fogList,allCand)
  if directRes then
    local p2Parts={}
    for _,pr in ipairs(page2Rows) do
      if pr.res and pr.code~="POSS_NONE@"..directRes.id then
        p2Parts[#p2Parts+1]=(pr.shortTag and (pr.shortTag.." ") or "")..pr.res.short
      end
    end
    if #p2Parts>0 then
      local shown={}
      for i=1,math.min(4,#p2Parts) do shown[i]=p2Parts[i] end
      page2Summary="【2/2 移动可能 · "..#p2Parts.."种】"..table.concat(shown," | ")
    else
      page2Summary="【2/2 移动可能】本回合无其他探雾事件奖励"
    end
  end
  rows=(page==2 and #page2Rows>0) and page2Rows or page1Rows
  for i,r in ipairs(rows) do if r.code==keep then at=i break end end
  selectRow()
end

Controls.Model:RegisterCallback(Mouse.eLClick,function()
  if target and not dirty then
    simulate=not simulate
    show(who and who:GetID(),rows[at] and rows[at].code,wantId)
  end
end)
if Controls.PageBtn then
  Controls.PageBtn:RegisterCallback(Mouse.eLClick,function()
    if target then
      page=(page==1) and 2 or 1
      at=1
      selectRow()
    end
  end)
end
if Controls.Want then
  Controls.Want:RegisterCallback(Mouse.eLClick,function()
    if target then
      page=(page==1) and 2 or 1
      at=1
      selectRow()
    end
  end)
end

local pending=nil
local batch={hits=0,phase="waiting",time=0,index=1,checked=0}
local bench={active=false,done=false,phase="init",time=0,step=0,hits=0,misses=0,targetTurn=1,waitTurn=0}
-- Turn & state schedule for 100 live pickups on saved_001 (24x16 VillageRange):
--   1..10:  Turn 1, No City, Full HP (tests high history halving without city)
--   11..30: Turn 1, Capital Founded, Full HP (tests MinOneCity, Relic slot fill, pop/builder/scout/gold/boosts)
--   31..45: Turn 1, Has City, Injured Scout dmg=40 (tests GOODYHUT_HEAL)
--   46..55: Turn 13, Full HP (tests Quick 67% Turn-20 gate -> 13.4)
--   56..65: Turn 20, Full HP (tests Quick 67% Turn-30 gate -> 20.1: Two Boosts, Governor, Favor)
--   66..75: Turn 26, Full HP (tests Quick 67% Turn-40 gate -> 26.8: Large Gold, Medium Faith)
--   76..85: Turn 33, Injured Scout dmg=40 (tests Quick 67% Turn-50 gate -> 33.5: One Tech + Heal mix)
--   86..100:Turn 40, Full HP (tests Quick 67% Turn-60 gate -> 40.2: Large Faith)
local function benchGoal(idx)
  if idx<=10 then return 1,false,0 end
  if idx<=30 then return 1,true,0 end
  if idx<=45 then return 1,true,40 end
  if idx<=55 then return 13,true,0 end
  if idx<=65 then return 20,true,0 end
  if idx<=75 then return 26,true,0 end
  if idx<=85 then return 33,true,40 end
  return 40,true,0
end

local function predictDirect()
  local speed=getSpeed()
  assert(type(speed)=="number" and speed>0)
  local player=Players[Game.GetLocalPlayer()]
  local st=inspectScenario(player,who,{speed=speed})
  local pool=VLForecast.poolForState(st)
  local id=VLForecast.roll(pool,currentSeed)
  return id,st
end

local function verify(player,unit,group,sub)
  local localId=Game.GetLocalPlayer()
  local isLocal=(player==localId) or (player==-1 and Players and Players[localId] and Players[localId].IsTurnActive and Players[localId]:IsTurnActive())
  if isLocal and GameInfo and GameInfo.GoodyHuts then
    for row in GameInfo.GoodyHuts() do
      if row.Hash==group or (DB and DB.MakeHash and DB.MakeHash(row.GoodyHutType)==group) then
        history[row.GoodyHutType]=(history[row.GoodyHutType] or 0)+1
        break
      end
    end
  end
  local actual=nil
  if GameInfo and GameInfo.GoodyHutSubTypes and DB and DB.MakeHash then
    for r in GameInfo.GoodyHutSubTypes() do
      if DB.MakeHash(r.GoodyHut)==group and DB.MakeHash(r.SubTypeGoodyHut)==sub then
        actual=r.SubTypeGoodyHut
        break
      end
    end
  end
  local a=pending
  if not a or a.player~=player then
    if actual and player==Game.GetLocalPlayer() then
      local u=UnitManager.GetUnit(player,unit)
      local pIdx=u and Map.GetPlot(u:GetX(),u:GetY()):GetIndex()
      local pv=pIdx and lastPreview[pIdx]
      if pv and pv.turn==Game.GetCurrentGameTurn() then
        lastPreview[pIdx]=nil
        -- A tooltip preview is not a committed before-action observation.
        -- Preserve it separately; never treat it as a scored pair.
        print(table.concat({"VL","PASSIVE_UNPAIRED",tostring(pv.turn),tostring(pv.seed),tostring(seed() or "NA"),tostring(pv.unit or "NA"),tostring(unit),pv.reward,actual},"|"))
      end
    end
    return
  end
  pending=nil
  if unit~=a.unit or a.turn~=Game.GetCurrentGameTurn() then
    print("VL|SKIP|unit_or_turn")
    return
  end
  local u=UnitManager.GetUnit(player,unit)
  if not u or Map.GetPlot(u:GetX(),u:GetY()):GetIndex()~=a.plot then
    print("VL|SKIP|plot")
    return
  end
  if actual then
    if a.bench then
      local okHit=(actual==a.reward)
      if okHit then bench.hits=bench.hits+1 else bench.misses=bench.misses+1 end
      print(table.concat({"VL","BENCH",tostring(a.step),tostring(a.turn),tostring(a.seed),a.stateStr or "",a.reward,a.detail or "",actual,okHit and "hit" or "miss"},"|"))
      return
    end
    if a.auto then
      batch.checked=batch.checked+1
      if actual==a.reward then batch.hits=batch.hits+1 end
    end
    print("VL|CHECK|"..a.key.."|"..a.reward.."|"..actual.."|"..(actual==a.reward and "hit" or "miss"))
    return
  end
  print("VL|SKIP|unknown_hash|"..tostring(group).."|"..tostring(sub))
end
Events.GoodyHutReward.Add(function(...)
  local ok,err=pcall(verify,...)
  if not ok then print("VL|SKIP|"..tostring(err)) end
end)
Events.LocalPlayerTurnBegin.Add(function() pending=nil lastPreview={} end)
Events.UnitMoveComplete.Add(function(player,unit)
  if pending and player==pending.player and unit~=pending.unit then
    pending=nil
    print("VL|SKIP|other_move")
  end
end)

local function mark(code)
  pending=nil
  if dirty or not currentKey or not code or currentSeed==nil or seed()~=currentSeed then
    Controls.Status:SetText("未记录，请检查随机读数和路线后重试")
    dirty=true
    return
  end
  print("VL|MARK|"..currentKey.."|"..code)
  if code=="D" then
    local ok,reward,st=pcall(predictDirect)
    if ok and reward then
      pending={key=currentKey,player=Game.GetLocalPlayer(),unit=who:GetID(),plot=target:GetIndex(),
        turn=Game.GetCurrentGameTurn(),reward=reward}
      if st then
        print("VL|STATE|"..tostring(Game.GetCurrentGameTurn()).."|"..tostring(currentSeed).."|"..VLForecast.stateSummary(st))
        local soc=VLForecast.inspectSociety(Players[Game.GetLocalPlayer()])
        if soc and soc.enabled then
          print(table.concat({"VL","UI_SOCIETY",tostring(Game.GetCurrentGameTurn()),tostring(soc.member),tostring(soc.voidAware),tostring(soc.err)},"|"))
        end
      end
      print("VL|BEFORE|"..currentKey.."|"..reward)
    else
      print("VL|SKIP|no_prediction")
      Controls.Status:SetText("已记读数，未能生成预测")
      return
    end
  end
  Controls.Status:SetText("已记录操作前读数 "..currentSeed.."  方案 "..code)
end
Controls.MarkDirect:RegisterCallback(Mouse.eLClick,function() mark("D") end)
Controls.MarkRoute:RegisterCallback(Mouse.eLClick,function() mark(rows[at] and rows[at].code) end)

local function finish(reason)
  batch.phase="done"
  pending=nil
  print("VL|AUTO|"..reason.."|"..batch.checked.."|"..batch.hits)
end
local function plan(player,id)
  local scouts={}
  local settler
  for _,u in player:GetUnits():Members() do
    if kind(u)=="UNIT_SCOUT" and u:GetX()==7 then scouts[u:GetY()]=u:GetID() end
    if kind(u)=="UNIT_SETTLER" and u:GetX()<=4 and math.abs(u:GetY()-8)<=2 then settler=u end
  end
  local jobs={}
  for _,y in ipairs({8,12,4}) do
    if not scouts[y] then return nil,"scout_"..y end
    for _,x in ipairs({6,8}) do
      if not hut(Map.GetPlot(x,y),id) then return nil,"hut_"..x.."_"..y end
      jobs[#jobs+1]={x=x,y=y,unit=scouts[y]}
    end
  end
  return jobs,settler
end
local function waiting(reason)
  if reason~=batch.reason then
    print("VL|WAIT|"..reason)
    batch.reason=reason
  end
end
local function advance(dt)
  if batch.phase=="done" then return end
  batch.time=batch.time+dt
  if batch.time>120 then return finish("timeout_"..batch.phase.."_"..(batch.reason or "unknown")) end
  local w,h=Map.GetGridSize()
  local turn=Game.GetCurrentGameTurn()
  if w and h and w>0 and h>0 and (w~=24 or h~=16) then batch.phase="done" return end
  if w~=24 or h~=16 or turn~=1 then
    if batch.phase~="waiting" then return finish("outside_range") end
    return waiting("map_"..tostring(w).."x"..tostring(h).."_turn_"..tostring(turn))
  end
  if GameConfiguration.IsAnyMultiplayer() then return finish("multiplayer_disabled") end
  local id=Game.GetLocalPlayer()
  local player=id and id>=0 and Players[id]
  if not player or not player:IsTurnActive() then return waiting("inactive_"..tostring(id)) end
  if batch.phase=="waiting" then
    if batch.time<3 then return waiting("settling") end
    if not Game.GetProperty("VL_RANGE_STARTED") then return waiting("range_flag") end
    local jobs,settler=plan(player,id)
    if not jobs then return waiting(settler) end
    if not seed() then return waiting("seed") end
    batch.reason=nil
    batch.jobs=jobs
    batch.time=0
    if player:GetCities():GetCount()~=0 or not settler then return finish("need_fresh_save") end
    batch.settler=settler:GetID()
    print("VL|AUTO|start|mixed")
    print("VL|SETUP|"..tostring(id).."|"..tostring(GameConfiguration.GetGameSpeedType()).."|"..
      tostring(PlayerManager and PlayerManager.GetAliveMinorsCount and PlayerManager.GetAliveMinorsCount() or "NA"))
    batch.phase="ready"
  end
  if batch.phase=="founding" then
    if player:GetCities():GetCount()==0 then return end
    print("VL|CITY|"..batch.prior.."|"..tostring(seed()))
    batch.phase="ready"
    batch.time=0
  end
  if batch.phase=="detour" then
    local v=UnitManager.GetUnit(id,batch.actor)
    if not v then return finish("warrior_missing") end
    if v:GetX()~=batch.dx or v:GetY()~=batch.dy then return end
    print("VL|DETOUR|"..batch.actor.."|"..batch.dx.."|"..batch.dy.."|"..batch.prior.."|"..tostring(seed()))
    batch.phase="ready"
    batch.time=0
    batch.moved=true
  end
  if batch.phase=="moving" then
    if pending then return end
    if batch.checked~=batch.index then return finish("unverified") end
    batch.index=batch.index+1
    batch.phase="ready"
    batch.time=0
  end
  local j=batch.jobs[batch.index]
  if not j then return finish("complete") end
  if batch.time<1.5 or dirty then return end
  local count=player:GetCities():GetCount()
  if batch.index<=2 and count~=0 then return finish("unexpected_city") end
  if batch.index==3 and count==0 then
    local settler=UnitManager.GetUnit(id,batch.settler)
    if not settler or not UnitManager.CanStartOperation(settler,UnitOperationTypes.FOUND_CITY) then
      return finish("cannot_found")
    end
    batch.phase="founding"
    batch.time=0
    batch.prior=tostring(seed())
    UnitManager.RequestOperation(settler,UnitOperationTypes.FOUND_CITY)
    return
  end
  if batch.index>2 and count~=1 then return finish("city_count") end
  if batch.index==5 and not batch.moved and not batch.noDetour then
    for _,v in player:GetUnits():Members() do
      if kind(v)=="UNIT_WARRIOR" and v:GetMovesRemaining()>0 then
        for _,dx in ipairs({1,-1}) do
          local x,y=v:GetX()+dx,v:GetY()
          local dest=Map.GetPlot(x,y)
          local op=UnitOperationTypes.MOVE_TO
          local args={[UnitOperationTypes.PARAM_X]=x,[UnitOperationTypes.PARAM_Y]=y,
                      [UnitOperationTypes.PARAM_MODIFIERS]=UnitOperationMoveModifiers.NONE}
          if visible(dest,id) and not dest:IsWater() and not hut(dest,id)
            and next(Units.GetUnitsInPlot(dest) or {})==nil
            and UnitManager.CanStartOperation(v,op,nil,args) then
            batch.phase="detour"
            batch.time=0
            batch.actor,batch.dx,batch.dy,batch.prior=v:GetID(),x,y,tostring(seed())
            UnitManager.RequestOperation(v,op,args)
            return
          end
        end
      end
    end
    batch.noDetour=true
    print("VL|NOTICE|no_warrior_move")
  end
  local u=UnitManager.GetUnit(id,j.unit)
  local p=Map.GetPlot(j.x,j.y)
  if not u or u:GetX()~=(j.x==6 and 7 or 6) or u:GetY()~=j.y or not hut(p,id) then
    return finish("layout_changed")
  end
  local params={[UnitOperationTypes.PARAM_X]=j.x,[UnitOperationTypes.PARAM_Y]=j.y,
                [UnitOperationTypes.PARAM_MODIFIERS]=UnitOperationMoveModifiers.NONE}
  local op=UnitOperationTypes.MOVE_TO
  if u:GetMovesRemaining()<(j.x==6 and 1 or 2) or not UnitManager.CanStartOperation(u,op,nil,params) then
    return finish("blocked")
  end
  local sig={}
  for _,v in player:GetUnits():Members() do
    local t=v.GetUnitType and v:GetUnitType() or v:GetType()
    sig[#sig+1]=table.concat({v:GetID(),t,Map.GetPlot(v:GetX(),v:GetY()):GetIndex(),v:GetMovesRemaining()},":")
  end
  table.sort(sig)
  target,who,currentSeed=p,u,seed()
  currentKey=table.concat({1,id,p:GetIndex(),j.unit,currentSeed or "NA",table.concat(sig,",")},"/")
  local condition=count==0 and "no_city" or (batch.moved and "after_warrior" or "city")
  print(table.concat({"VL","CASE",batch.index,condition,j.x,j.y,j.x==6 and 1 or 2,
    u:GetDamage(),u:GetMovesRemaining(),currentSeed or "NA",currentKey},"|"))
  mark("D")
  close()
  if not pending then return finish("no_prediction") end
  pending.auto=true
  batch.phase="moving"
  batch.time=0
  UnitManager.RequestOperation(u,op,params)
end

local function applyPinIcon(inst,icons,badge,fallbackText)
  local okIcon=false
  if inst.PinIcon and inst.PinIcon.SetIcon and type(icons)=="table" then
    for _,ic in ipairs(icons) do
      local ok,res=pcall(function() return inst.PinIcon:SetIcon(ic) end)
      if ok and res then
        okIcon=true
        break
      end
    end
  end
  if okIcon then
    inst.PinIcon:SetHide(false)
    if inst.PinText then inst.PinText:SetHide(true) end
    if inst.PinBadge then
      if badge and badge~="" then
        inst.PinBadge:SetText(badge)
        inst.PinBadge:SetHide(false)
      else
        inst.PinBadge:SetHide(true)
      end
    end
  else
    if inst.PinIcon then inst.PinIcon:SetHide(true) end
    if inst.PinBadge then inst.PinBadge:SetHide(true) end
    if inst.PinText then
      inst.PinText:SetText(fallbackText or "?")
      inst.PinText:SetHide(false)
    end
  end
end

local function pin(p,player,id,s,selectedId)
  local inst=im:GetInstance()
  local x,y,z=UI.GridToWorld(p:GetX(),p:GetY())
  inst.Anchor:SetWorldPositionVal(x,y,z+36)
  local labelText="?"
  local icons,badge=nil,""
  local tipText="点击打开村庄直接预测与本回合组合方案"
  if s and hasRules() and player then
    local ok,res,u=pcall(function()
      local uBest=bestUnitForPlot(player,p,selectedId)
      if not uBest then return nil,nil end
      local st=inspectScenario(player,uBest)
      local pool=VLForecast.poolForState(st)
      return VLForecast.rollDetailed(pool,s,st.secretSocieties,player,st.speed),uBest
    end)
    if ok and res then
      labelText=res.short
      icons=res.icons
      badge=res.badge or ""
      tipText="当前预测 → "..res.detail.."（"..name(u).." "..unitMoveText(u,p).."）[NEWLINE]"..historyCoverage().."；途中事件可能改变结果"
      lastPreview[p:GetIndex()]={turn=Game.GetCurrentGameTurn(),seed=s,reward=res.id,detail=res.detail,unit=u:GetID()}
    end
  end
  applyPinIcon(inst,icons,badge,labelText)
  -- Start calm twinkling starlight particle animations on dynamically created pin instances.
  pcall(function()
    for i=1,8 do
      local p,d=inst["P"..i],inst["PD"..i]
      if p and p.Play then p:Play() end
      if d and d.Play then d:Play() end
    end
  end)
  inst.Ask:SetToolTipString(tipText)
  inst.Ask:RegisterCallback(Mouse.eLClick,function()
    target=p
    page=1
    local u=UI.GetHeadSelectedUnit()
    show(u and u:GetID(),nil,nil)
  end)
end

local function refresh()
  im:ResetInstances()
  if GameConfiguration and GameConfiguration.IsAnyMultiplayer and GameConfiguration.IsAnyMultiplayer() then
    close()
    return
  end
  local id=Game.GetLocalPlayer()
  if id<0 or not Players[id] or not PlayersVisibility[id] then close() return end
  local player=Players[id]
  local s=seed()
  if s~=last then delta=VLMath.offset(last,s,2048) last=s end
  local sel=UI and UI.GetHeadSelectedUnit and UI.GetHeadSelectedUnit()
  local selId=sel and sel:GetID()
  for i=0,Map.GetPlotCount()-1 do
    local p=Map.GetPlotByIndex(i)
    if hut(p,id) then pin(p,player,id,s,selId) end
  end
  if target then show(who and who:GetID(),rows[at] and rows[at].code,wantId) end
end
Controls.Close:RegisterCallback(Mouse.eLClick,close)
Controls.Switch:RegisterCallback(Mouse.eLClick,function()
  for i,u in ipairs(choices) do
    if u==who then show(choices[i%#choices+1]:GetID(),nil,"explicit_switch") return end
  end
end)
Controls.Next:RegisterCallback(Mouse.eLClick,function()
  if #rows>0 then at=at%#rows+1 selectRow() end
end)
Controls.Locate:RegisterCallback(Mouse.eLClick,function()
  local r=rows[at]
  if r and r.p then UI.LookAtPlot(r.p:GetX(),r.p:GetY()) end
end)
local function invalidate()
  at=1 dirty=true
  Controls.Panel:SetHide(true)
end
local function softRefresh()
  dirty=true
end
Events.LoadScreenClose.Add(function()
  history={}
  lastPreview={}
  pending=nil
end)
for _,e in ipairs({"GoodyHutReward","LocalPlayerTurnBegin","ImprovementAddedToMap","ImprovementRemovedFromMap","LoadScreenClose"}) do
  pcall(function() Events[e].Add(invalidate) end)
end
for _,e in ipairs({"UnitMoveComplete","UnitSelectionChanged","CityAddedToMap","DiplomacyMeet","UnitDamageChanged","CombatVisBegin","UnitPromoted","CivicCompleted","ResearchCompleted","GreatWorkCreated","GreatWorkMoved"}) do
  pcall(function() Events[e].Add(softRefresh) end)
end
pcall(function()
  Controls.LblPageBtn:SetText("移动可能 ▶")
  Controls.LblNext:SetText("下一个当前方案")
  Controls.LblLocate:SetText("定位第一步")
  Controls.LblSwitch:SetText("切换拾取者")
  Controls.LblClose:SetText("关闭")
end)
close()
local function advanceBench(dt)
  if bench.done then return end
  if not (ExposedMembers and ExposedMembers.VLBenchEnabled and ExposedMembers.VLBenchEnabled()) then
    bench.done=true
    return
  end
  local w,h=Map.GetGridSize()
  if w and h and w>0 and h>0 and (w~=24 or h~=16) then bench.done=true return end
  if w~=24 or h~=16 then return end
  if GameConfiguration and GameConfiguration.IsAnyMultiplayer and GameConfiguration.IsAnyMultiplayer() then bench.done=true return end
  local id=Game.GetLocalPlayer()
  local player=id and id>=0 and Players[id]
  if not player or not player:IsTurnActive() then return end

  bench.time=bench.time+dt
  if bench.time>300 then
    bench.done=true
    print("VL|BENCH_DONE|timeout|"..bench.step.."|"..bench.hits.."|"..bench.misses)
    return
  end

  if bench.phase=="init" then
    if bench.time<2.5 then return end
    if not Game.GetProperty("VL_RANGE_STARTED") then return end
    local scout,settler=nil,nil
    for _,u in player:GetUnits():Members() do
      if kind(u)=="UNIT_SCOUT" and u:GetY()==8 then scout=u end
      if kind(u)=="UNIT_SETTLER" then settler=u end
    end
    if not scout or not seed() then return end
    bench.active=true
    bench.scout=scout:GetID()
    bench.settler=settler and settler:GetID() or nil
    bench.step=0
    bench.hits=0
    bench.misses=0
    bench.phase="ready"
    bench.time=0
    batch.phase="done" -- Hand over VillageRange from mixed1 to bench100.
    print("VL|BENCH_START|100|speed="..tostring(getSpeed()))
    return
  end

  if bench.phase=="founding" then
    if player:GetCities():GetCount()==0 then return end
    print("VL|BENCH_CITY|"..tostring(seed()))
    bench.phase="ready"
    bench.time=0
    return
  end

  if bench.phase=="endturn" then
    local curTurn=Game.GetCurrentGameTurn()
    if curTurn>=bench.targetTurn then
      bench.phase="ready"
      bench.time=0
      return
    end
    if bench.time>=0.6 then
      bench.time=0
      UI.RequestAction(ActionTypes.ACTION_ENDTURN,{REASON="UserForced"})
    end
    return
  end

  if bench.phase=="prepping" then
    local u=UnitManager.GetUnit(id,bench.scout)
    if not u then
      bench.done=true
      print("VL|BENCH_DONE|scout_lost|"..bench.step.."|"..bench.hits.."|"..bench.misses)
      return
    end
    local destPlot=Map.GetPlot(bench.destX,bench.destY)
    local dmgSynced=(u:GetDamage()==bench.needDmg)
    local hutSynced=hut(destPlot,id)
    if bench.time<0.25 or ((not dmgSynced or not hutSynced) and bench.time<2.0) then
      return
    end
    local curTurn=Game.GetCurrentGameTurn()
    local sNow=seed()
    local st=inspectScenario(player,u)
    local pool=VLForecast.poolForState(st)
    local pred=VLForecast.rollDetailed(pool,sNow,st.secretSocieties,player,st.speed)
    if not pred then
      bench.done=true
      print("VL|BENCH_DONE|no_pred|"..bench.step.."|"..bench.hits.."|"..bench.misses)
      return
    end
    local nextStep=bench.step+1
    bench.step=nextStep
    pending={
      bench=true,
      step=nextStep,
      player=id,
      unit=bench.scout,
      plot=destPlot:GetIndex(),
      turn=curTurn,
      seed=sNow,
      reward=pred.id,
      detail=pred.detail,
      stateStr=VLForecast.stateSummary(st).." xp:"..(st.canXP and "1" or "0").." n="..pred.n.." x="..pred.x.." m="..pred.m.." y="..pred.y
    }
    local soc=VLForecast.inspectSociety(player)
    if soc and soc.enabled then
      print(table.concat({"VL","UI_SOCIETY",tostring(curTurn),tostring(soc.member),tostring(soc.voidAware),tostring(soc.err)},"|"))
    end
    print(table.concat({"VL","BENCH_BEFORE",tostring(nextStep),tostring(curTurn),tostring(sNow),tostring(id),tostring(bench.scout),tostring(destPlot:GetIndex()),pred.id},"|"))
    local params={[UnitOperationTypes.PARAM_X]=bench.destX,[UnitOperationTypes.PARAM_Y]=bench.destY,
                  [UnitOperationTypes.PARAM_MODIFIERS]=UnitOperationMoveModifiers.NONE}
    bench.phase="moving"
    bench.time=0
    UnitManager.RequestOperation(u,UnitOperationTypes.MOVE_TO,params)
    return
  end

  if bench.phase=="moving" then
    if pending then
      if bench.time>8 then
        pending=nil
        bench.misses=bench.misses+1
        print("VL|BENCH_WARN|move_timeout|step="..tostring(bench.step))
        bench.phase="ready"
        bench.time=0
      end
      return
    end
    bench.phase="ready"
    bench.time=0
    return
  end

  -- Ready for next pickup (1..100).
  if bench.time<0.30 then return end
  if bench.step>=100 then
    bench.done=true
    print("VL|BENCH_DONE|complete|"..bench.step.."|"..bench.hits.."|"..bench.misses)
    return
  end

  local nextStep=bench.step+1
  local goalTurn,needCity,needDmg=benchGoal(nextStep)
  local curTurn=Game.GetCurrentGameTurn()

  if needCity and player:GetCities():GetCount()==0 then
    local set=bench.settler and UnitManager.GetUnit(id,bench.settler)
    if set and UnitManager.CanStartOperation(set,UnitOperationTypes.FOUND_CITY) then
      bench.phase="founding"
      bench.time=0
      UnitManager.RequestOperation(set,UnitOperationTypes.FOUND_CITY)
      return
    end
  end

  if curTurn<goalTurn then
    bench.targetTurn=goalTurn
    bench.phase="endturn"
    bench.time=0
    UI.RequestAction(ActionTypes.ACTION_ENDTURN,{REASON="UserForced"})
    return
  end

  local u=UnitManager.GetUnit(id,bench.scout)
  if not u then
    bench.done=true
    print("VL|BENCH_DONE|scout_lost|"..bench.step.."|"..bench.hits.."|"..bench.misses)
    return
  end
  local ux,uy=u:GetX(),u:GetY()
  local destX=(ux==6) and 7 or 6
  local destY=8
  local okPrep,errPrep=ExposedMembers.VLBenchPrep(id,bench.scout,destX,destY,needDmg)
  if not okPrep then
    bench.done=true
    print("VL|BENCH_DONE|prep_err_"..tostring(errPrep).."|"..bench.step.."|"..bench.hits.."|"..bench.misses)
    return
  end
  bench.destX=destX
  bench.destY=destY
  bench.needDmg=needDmg
  bench.phase="prepping"
  bench.time=0
end

local function update(dt)
  if not bench.done and UI and UI.RequestAction and ActionTypes and ExposedMembers and ExposedMembers.VLBenchEnabled and ExposedMembers.VLBenchEnabled() then
    local okB,errB=pcall(advanceBench,dt)
    if not okB then bench.done=true print("VL|BENCH_DONE|err_"..tostring(errB).."|"..bench.step.."|"..bench.hits.."|"..bench.misses) end
  elseif batch.phase~="done" then
    if not batch.ticked then batch.ticked=true print("VL|AUTO|tick") end
    local ok,err=pcall(advance,dt)
    if not ok then finish("error_"..tostring(err)) end
  end
  elapsed=elapsed+dt
  age=age+dt
  if elapsed<0.25 then return end
  elapsed=0
  if target and seed()~=last then dirty=true end
  if dirty or age>8 then
    dirty=false
    age=0
    local ok,err=pcall(refresh)
    if not ok then close() print("VL|error|"..tostring(err)) end
  end
end
local function bind()
  if ContextPtr.SetHide then ContextPtr:SetHide(false) end
  ContextPtr:SetUpdate(function(dt) batch.frame=true update(dt) end)
end
bind()
Events.LoadScreenClose.Add(bind)
Events.LocalPlayerTurnBegin.Add(bind)
local function pulse()
  if batch.phase=="done" or batch.busy then return end
  batch.busy=true
  local ok,err=pcall(update,0.5)
  batch.busy=false
  if not ok then finish("pulse_error_"..tostring(err)) end
end
local function arm()
  local clock=Controls.RangeClock
  if not clock or not clock.RegisterEndCallback then return end
  clock:RegisterEndCallback(function()
    if batch.phase=="done" then return end
    batch.clockActive=true
    if not batch.frame then pulse() end
    if batch.phase~="done" then
      batch.frame=false
      clock:SetToBeginning()
      clock:Play()
    end
  end)
  clock:SetToBeginning()
  clock:Play()
end
Events.LoadScreenClose.Add(arm)
Events.LocalPlayerTurnBegin.Add(arm)
Events.GameCoreEventPublishComplete.Add(function()
  if not batch.frame and not batch.clockActive then pulse() end
end)
arm()
print("VL|UI ready|mixed1")
