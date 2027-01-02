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
local alive=true
local boundEvents={}
local lastPreview,prevPreview,activePlanLock={},{},{}
local panelPosX,panelPosY=24,132
local panelDragBound=false
local panelDragging=false
local dragStartMouseX,dragStartMouseY,dragStartPanelX,dragStartPanelY=nil,nil,nil,nil
local unitType,hut

local function clampPanelPos(x,y)
  local sw,sh=1920,1080
  if UIManager and UIManager.GetScreenSizeVal then
    local ok,w,h=pcall(function() return UIManager:GetScreenSizeVal() end)
    if ok and type(w)=="number" and w>0 and type(h)=="number" and h>0 then
      sw,sh=w,h
    end
  end
  local pw,ph=468,416
  if Controls and Controls.Panel then
    if Controls.Panel.GetSizeX then
      local ok,w=pcall(function() return Controls.Panel:GetSizeX() end)
      if ok and type(w)=="number" and w>0 then pw=w end
    end
    if Controls.Panel.GetSizeY then
      local ok,h=pcall(function() return Controls.Panel:GetSizeY() end)
      if ok and type(h)=="number" and h>0 then ph=h end
    end
  end
  local minX,maxX=8,math.max(8,sw-pw-8)
  local minY,maxY=36,math.max(36,sh-ph-8)
  if x<minX then x=minX elseif x>maxX then x=maxX end
  if y<minY then y=minY elseif y>maxY then y=maxY end
  return x,y
end

local function applyPanelPos()
  panelPosX,panelPosY=clampPanelPos(panelPosX,panelPosY)
  if Controls and Controls.Panel and Controls.Panel.SetOffsetVal then
    pcall(function() Controls.Panel:SetOffsetVal(panelPosX,panelPosY) end)
  end
end

local function endPanelDrag()
  dragStartMouseX,dragStartMouseY=nil,nil
  dragStartPanelX,dragStartPanelY=nil,nil
  if panelDragging then
    panelDragging=false
    pcall(function()
      if LuaEvents and LuaEvents.Tutorial_DisableMapDrag then
        LuaEvents.Tutorial_DisableMapDrag(false)
      end
    end)
  end
end

local function setupPanelDrag()
  if panelDragBound then return end
  if not (Controls and Controls.PanelDrag and Controls.PanelDrag.RegisterCallback and Drag and Drag.eDrag~=nil) then
    return
  end
  if Drag.eDown~=nil then
    Controls.PanelDrag:RegisterCallback(Drag.eDown,function()
      if UIManager and UIManager.GetMousePos then
        local ok,mx,my=pcall(function() return UIManager:GetMousePos() end)
        if ok and type(mx)=="number" and type(my)=="number" then
          dragStartMouseX,dragStartMouseY=mx,my
          dragStartPanelX,dragStartPanelY=panelPosX,panelPosY
        end
      end
    end)
  end
  Controls.PanelDrag:RegisterCallback(Drag.eDrag,function()
    if UIManager and UIManager.GetMousePos then
      local ok,mx,my=pcall(function() return UIManager:GetMousePos() end)
      if ok and type(mx)=="number" and type(my)=="number" then
        if dragStartMouseX==nil or dragStartMouseY==nil then
          dragStartMouseX,dragStartMouseY=mx,my
          dragStartPanelX,dragStartPanelY=panelPosX,panelPosY
        end
        panelPosX,panelPosY=clampPanelPos(dragStartPanelX+(mx-dragStartMouseX),dragStartPanelY+(my-dragStartMouseY))
        applyPanelPos()
        if not panelDragging then
          panelDragging=true
          pcall(function()
            if LuaEvents and LuaEvents.Tutorial_DisableMapDrag then
              LuaEvents.Tutorial_DisableMapDrag(true)
            end
          end)
        end
      end
    end
  end)
  if Drag.eDrop~=nil then
    Controls.PanelDrag:RegisterCallback(Drag.eDrop,function()
      endPanelDrag()
    end)
  end
  panelDragBound=true
end

local function addEvent(evName,fn)
  local wrapped=function(...)
    if not alive then return end
    local ok,err=pcall(fn,...)
    if not ok then print("VL|event_err|"..tostring(evName).."|"..tostring(err)) end
  end
  local ok=pcall(function()
    if Events and Events[evName] and Events[evName].Add then
      Events[evName].Add(wrapped)
      boundEvents[#boundEvents+1]={evName,wrapped}
    end
  end)
  return ok
end

local function hasLocalUnitOnPlot(p,id)
  if not p then return false end
  local found=false
  pcall(function()
    if Units and Units.GetUnitsInPlot then
      local us=Units.GetUnitsInPlot(p)
      if type(us)=="table" then
        for _,eu in pairs(us) do
          if eu and eu.GetOwner and eu:GetOwner()==id then found=true return end
        end
      end
    end
    local pl=Players and Players[id]
    if pl and pl.GetUnits then
      local px,py=p:GetX(),p:GetY()
      for _,u in pl:GetUnits():Members() do
        if u:GetX()==px and u:GetY()==py then found=true return end
      end
    end
  end)
  return found
end

local function recordDirectPreview(p,id,s,u,res)
  if not p or s==nil or not u or not res then return end
  -- Never overwrite a locked pre-pickup snapshot once a local unit is already standing on the village plot.
  if hasLocalUnitOnPlot(p,id) then return end
  local pIdx=p:GetIndex()
  local curTurn=Game and Game.GetCurrentGameTurn and Game.GetCurrentGameTurn() or 0
  local cur=lastPreview[pIdx]
  if cur and cur.turn==curTurn and cur.seed~=s then
    prevPreview[pIdx]=cur
  end
  lastPreview[pIdx]={turn=curTurn,seed=s,reward=res.id,detail=res.detail,unit=u:GetID(),plot=pIdx,kind="direct"}
end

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
local function isFeatureImpassable(p)
  if not p or not p.GetFeatureType or not GameInfo or not GameInfo.Features then return false end
  local fIdx=p:GetFeatureType()
  if not fIdx or fIdx<0 then return false end
  local row=GameInfo.Features[fIdx]
  if not row then return false end
  return row.Impassable==true or row.Impassable==1 or row.FeatureType=="FEATURE_ICE"
end

local function isPlotBlockedForUnit(p,u)
  if not p then return true end
  local okB,bad=pcall(function()
    if (p.IsImpassable and p:IsImpassable()) or (p.IsMountain and p:IsMountain()) or isFeatureImpassable(p) then
      return true
    end
    local info=u and unitType(u) or nil
    local dom=info and info.Domain
    local isWater=(p.IsWater and p:IsWater()) or (p.IsLake and p:IsLake()) or false
    if dom=="DOMAIN_SEA" then
      return not isWater
    else
      -- Land units cannot walk across lakes/oceans unless embarked (never route unembarked land detours onto water).
      if isWater then
        local embarked=u and u.IsEmbarked and u:IsEmbarked() or false
        if not embarked then return true end
      end
    end
    return false
  end)
  return okB and bad or false
end

local function isRoughTerrain(p)
  if not p then return false end
  local okR,rough=pcall(function()
    if p.IsHills and p:IsHills() then return true end
    if p.GetFeatureType and GameInfo and GameInfo.Features then
      local fIdx=p:GetFeatureType()
      if fIdx and fIdx>=0 then
        local row=GameInfo.Features[fIdx]
        local ft=row and row.FeatureType
        if ft=="FEATURE_FOREST" or ft=="FEATURE_JUNGLE" or ft=="FEATURE_MARSH" then return true end
      end
    end
    return false
  end)
  return okR and rough or false
end

local function crossesRiverBetween(fromPlot,toPlot,dir)
  if not fromPlot or not toPlot then return false end
  local okR,res=pcall(function()
    if fromPlot.IsRiverCrossingToPlot then return fromPlot:IsRiverCrossingToPlot(toPlot) and true or false end
    if dir~=nil and fromPlot.IsRiverCrossing then return fromPlot:IsRiverCrossing(dir) and true or false end
    return false
  end)
  return okR and res or false
end

-- Conservative single-step land cost without modeled roads, bridges, or promotions.
-- In Civ 6, crossing a river without a road/bridge/promotion ends movement, so we return
-- (nil, "river") instead of treating an arbitrary sentinel (e.g. 99) as an empirical MP cost.
local function stepMoveCost(fromPlot,toPlot,u,dir)
  if not fromPlot or not toPlot then return nil,"blocked" end
  if isPlotBlockedForUnit(toPlot,u) then return nil,"blocked" end
  if dir==nil and Map and Map.GetAdjacentPlot then
    local fx,fy,tx,ty=fromPlot:GetX(),fromPlot:GetY(),toPlot:GetX(),toPlot:GetY()
    for d=0,5 do
      local okA,np=pcall(Map.GetAdjacentPlot,fx,fy,d)
      if okA and np and np:GetX()==tx and np:GetY()==ty then dir=d break end
    end
  end
  if crossesRiverBetween(fromPlot,toPlot,dir) then return nil,"river" end
  if isRoughTerrain(toPlot) then return 2,"rough" end
  return 1,"flat"
end

-- Unified Dijkstra lowest-cost pathfinder returning {steps, plots, cost} from ONE accepted path.
local function findHexPath(fromPlot,toPlot,opts)
  if not fromPlot or not toPlot or not Map or not Map.GetAdjacentPlot then return nil end
  opts=opts or {}
  local fx,fy=fromPlot:GetX(),fromPlot:GetY()
  local tx,ty=toPlot:GetX(),toPlot:GetY()
  if fx==tx and fy==ty then return {steps={},plots={},cost=0} end
  local u=opts.unit
  local avoidHutsId=opts.avoidHutsId
  local forbidPlotIdx=opts.forbidPlotIdx
  local maxSteps=opts.maxSteps or 6
  local maxCost=opts.maxCost
  local allowRiver=opts.allowRiver and true or false
  local riverWeight=opts.riverWeight or 10

  local startKey=fx..","..fy
  local bestCost={[startKey]=0}
  local bestLen={[startKey]=0}
  local settled={}
  local open={{x=fx,y=fy,plot=fromPlot,key=startKey,cost=0,len=0,steps={},plots={}}}

  while #open>0 do
    local bestI=1
    local cur=open[1]
    for i=2,#open do
      local cand=open[i]
      if cand.cost<cur.cost or (cand.cost==cur.cost and cand.len<cur.len) then
        bestI=i
        cur=cand
      end
    end
    table.remove(open,bestI)
    if not settled[cur.key] then
      settled[cur.key]=true
      if cur.x==tx and cur.y==ty then
        return {steps=cur.steps,plots=cur.plots,cost=cur.cost}
      end
      if cur.len<maxSteps then
        for d=0,5 do
          local okA,np=pcall(Map.GetAdjacentPlot,cur.x,cur.y,d)
          if okA and np then
            local nx,ny=np:GetX(),np:GetY()
            local nk=nx..","..ny
            local nIdx=np.GetIndex and np:GetIndex() or nil
            if not settled[nk] and (forbidPlotIdx==nil or nIdx~=forbidPlotIdx) then
              local isDest=(nx==tx and ny==ty)
              local stepCost,reason=stepMoveCost(cur.plot,np,u,d)
              local passable=true
              if reason=="blocked" then
                passable=false
              elseif reason=="river" then
                if not allowRiver then
                  passable=false
                else
                  stepCost=riverWeight
                end
              end
              if passable and not isDest then
                if avoidHutsId~=nil and hut(np,avoidHutsId) then
                  passable=false -- never route a detour straight through an unvisited village
                elseif Units and Units.GetUnitsInPlot then
                  local okU,us=pcall(Units.GetUnitsInPlot,np)
                  if okU and type(us)=="table" and next(us)~=nil then passable=false end
                end
              end
              if passable and stepCost then
                local newCost=cur.cost+stepCost
                local newLen=cur.len+1
                if (maxCost==nil or newCost<=maxCost)
                  and (bestCost[nk]==nil or newCost<bestCost[nk] or (newCost==bestCost[nk] and newLen<bestLen[nk])) then
                  bestCost[nk]=newCost
                  bestLen[nk]=newLen
                  local ns={}
                  for i,v in ipairs(cur.steps) do ns[i]=v end
                  ns[#ns+1]=HEX_DIRS[d]
                  local npl={}
                  for i,v in ipairs(cur.plots) do npl[i]=v end
                  npl[#npl+1]=np
                  open[#open+1]={x=nx,y=ny,plot=np,key=nk,cost=newCost,len=newLen,steps=ns,plots=npl}
                end
              end
            end
          end
        end
      end
    end
  end
  return nil
end

local function hexMoveText(fromPlot,toPlot,u,avoidHutsId,opts)
  if not fromPlot or not toPlot then return "" end
  local fx,fy=fromPlot:GetX(),fromPlot:GetY()
  local tx,ty=toPlot:GetX(),toPlot:GetY()
  if fx==tx and fy==ty then return "原地" end
  if Map and Map.GetAdjacentPlot then
    local res=findHexPath(fromPlot,toPlot,{unit=u,avoidHutsId=avoidHutsId,maxSteps=6,maxCost=opts and opts.maxCost,allowRiver=false})
    if not res and not (opts and opts.forbidRiver) then
      res=findHexPath(fromPlot,toPlot,{unit=u,avoidHutsId=avoidHutsId,maxSteps=6,maxCost=opts and opts.maxCost,allowRiver=true})
    end
    if res and res.steps and #res.steps>0 then
      return formatStepByStep(res.steps)
    end
    return "（无合法通路）"
  end
  local d=Map and Map.GetPlotDistance and Map.GetPlotDistance(fx,fy,tx,ty) or 1
  local dir=hexDirFallback(fx,fy,tx,ty)
  local steps={}
  for i=1,math.min(math.max(1,d),6) do steps[i]=dir end
  return formatStepByStep(steps)
end
local function unitMoveText(u,toPlot,avoidHutsId,opts)
  if not u or not toPlot or not Map or not Map.GetPlot then return "" end
  return hexMoveText(Map.GetPlot(u:GetX(),u:GetY()),toPlot,u,avoidHutsId,opts)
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

unitType=function(u)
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
hut=function(p,id)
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
  endPanelDrag()
  currentKey=nil
  page=1
  page1Rows,page2Rows={},{}
  page1Summary,page2Summary,page1DirectRes="","",nil
  target=nil rows={} choices={} choiceMeta={} who=nil wantList={} wantId=nil
  if Controls and Controls.Panel and Controls.Panel.SetHide then
    Controls.Panel:SetHide(true)
  end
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
  if page==2 and target and who and r and r.res and r.code
    and not r.code:find("^POSS_NONE@") and not r.code:find("^POSS_COMBAT_SAME@")
    and not r.code:find("^SELF_ATK@") and not r.code:find("^DIRECT@") then
    activePlanLock[target:GetIndex()]={
      turn=Game.GetCurrentGameTurn(),baseSeed=currentSeed,pickerUnit=who:GetID(),
      plot=target:GetIndex(),planCode=r.code,expectedReward=r.res.id,expectedDetail=r.res.detail,
      kind="action_seq"
    }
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

local function isEnemyOwner(player,id,owner)
  if type(owner)~="number" or owner<0 or owner==id then return false end
  if owner==63 then return true end
  local ok,war=pcall(function()
    local dip=player and player.GetDiplomacy and player:GetDiplomacy()
    return dip and dip.IsAtWarWith and dip:IsAtWarWith(owner)
  end)
  return ok and war or false
end

local function isEnemyCombatUnit(player,id,otherUnit)
  if not otherUnit or not otherUnit.GetOwner then return false end
  local owner=otherUnit:GetOwner()
  if not isEnemyOwner(player,id,owner) then return false end
  local info=unitType(otherUnit)
  if info then
    local isCombat=(info.Combat or 0)>0 or (info.RangedCombat or 0)>0 or (info.Bombard or 0)>0 or (info.AntiAirCombat or 0)>0
    if not isCombat then return false end
  end
  return true
end

local function isEnemyAttackablePlot(player,id,p)
  if not p then return false end
  if Units and Units.GetUnitsInPlot then
    for _,eu in pairs(Units.GetUnitsInPlot(p) or {}) do
      if isEnemyCombatUnit(player,id,eu) then return true end
    end
  end
  local pOwner=nil
  if p.GetOwner then
    local okO,ow=pcall(function() return p:GetOwner() end)
    if okO then pOwner=ow end
  end
  if isEnemyOwner(player,id,pOwner) then
    if p.IsCity then
      local okC,isC=pcall(function() return p:IsCity() end)
      if okC and isC then return true end
    end
    if p.GetDistrictType and GameInfo and GameInfo.Districts then
      local okD,dIdx=pcall(function() return p:GetDistrictType() end)
      if okD and type(dIdx)=="number" and dIdx>=0 then
        local dRow=GameInfo.Districts[dIdx]
        if dRow and (dRow.HitPoints or 0)>0 then return true end
      end
    end
  end
  return false
end

-- Zero-fog-reveal black-box oracle (read-only engine queries; NEVER reveals fog or leaks terrain/landmark names).
local function hasBlackBoxApi()
  return (Territories~=nil and Territories.GetTerritoryAt~=nil)
    or (RiverManager~=nil and RiverManager.GetRiverTypes~=nil)
    or (MapFeatureManager~=nil and MapFeatureManager.IsVolcano~=nil)
end

local function unitSightRange(u)
  local s=nil
  pcall(function()
    if u and u.GetSight then s=u:GetSight() end
    if (not s or s<=0) then
      local info=unitType(u)
      if info and info.BaseSightRange and info.BaseSightRange>0 then s=info.BaseSightRange end
    end
  end)
  s=tonumber(s) or 2
  if s<1 then s=1 elseif s>4 then s=4 end
  return s
end

local function isWoodsOrJungle(p)
  if not p or not p.GetFeatureType or not GameInfo or not GameInfo.Features then return false end
  local fIdx=p:GetFeatureType()
  if not fIdx or fIdx<0 then return false end
  local row=GameInfo.Features[fIdx]
  local ft=row and row.FeatureType
  return ft=="FEATURE_FOREST" or ft=="FEATURE_JUNGLE"
end

local function plotBlockHeight(p)
  if not p then return 99 end
  local okM,isM=pcall(function() return (p.IsMountain and p:IsMountain()) or (p.IsImpassable and p:IsImpassable()) or isFeatureImpassable(p) end)
  if okM and isM then return 99 end
  local h=0
  local okH,isH=pcall(function() return p.IsHills and p:IsHills() end)
  if okH and isH then h=h+1 end
  if isWoodsOrJungle(p) then h=h+1 end
  return h
end

-- Simulate newly revealed black-fog plots if unit `u` steps onto `stepPlot` (with hill/woods/mountain LOS blocking).
local function simulateNewFogPlots(u,stepPlot,id)
  local out={}
  if not stepPlot or not Map then return out end
  local sx,sy=stepPlot:GetX(),stepPlot:GetY()
  local sight=unitSightRange(u)
  local h0=(stepPlot.IsHills and stepPlot:IsHills()) and 1 or 0
  local visited={[stepPlot:GetIndex()]=true}
  local added={}
  if not revealed(stepPlot,id) then
    added[stepPlot:GetIndex()]=true
    out[#out+1]=stepPlot
  end
  if Map.GetAdjacentPlot then
    local frontier={{p=stepPlot,tallOnly=false}}
    for ring=1,sight do
      local nextFrontier={}
      for _,node in ipairs(frontier) do
        local nx0,ny0=node.p:GetX(),node.p:GetY()
        for d=0,5 do
          local okA,np=pcall(Map.GetAdjacentPlot,nx0,ny0,d)
          if okA and np then
            local nIdx=np:GetIndex()
            local okD,dist=pcall(Map.GetPlotDistance,sx,sy,np:GetX(),np:GetY())
            if (not okD or dist==ring) then
              local isMtn=np.IsMountain and np:IsMountain() or false
              local canSee=(not node.tallOnly) or isMtn
              if canSee and not added[nIdx] then
                if not revealed(np,id) then
                  out[#out+1]=np
                end
                added[nIdx]=true
              end
              if ring<sight and not node.tallOnly and not visited[nIdx] then
                visited[nIdx]=true
                local bh=plotBlockHeight(np)
                if bh<=h0 then
                  nextFrontier[#nextFrontier+1]={p=np,tallOnly=false}
                elseif bh==h0+1 then
                  nextFrontier[#nextFrontier+1]={p=np,tallOnly=true}
                end
              end
            end
          end
        end
      end
      frontier=nextFrontier
      if #frontier==0 then break end
    end
  elseif Map.GetPlot then
    for dx=-sight,sight do
      for dy=-sight,sight do
        local np=Map.GetPlot(sx+dx,sy+dy)
        if np and not added[np:GetIndex()] then
          local okD,dist=pcall(Map.GetPlotDistance,sx,sy,np:GetX(),np:GetY())
          if (not okD or dist<=sight) and not revealed(np,id) then
            added[np:GetIndex()]=true
            out[#out+1]=np
          end
        end
      end
    end
  end
  return out
end

local function isUnmetCityStateOwner(player,localId,ownerId)
  if type(ownerId)~="number" or ownerId<0 or ownerId==localId or ownerId==63 then return false end
  local ok,res=pcall(function()
    local dip=player and player.GetDiplomacy and player:GetDiplomacy()
    if dip and dip.HasMet and dip:HasMet(ownerId) then return false end
    local other=Players and Players[ownerId]
    local inf=other and other.GetInfluence and other:GetInfluence()
    return inf and inf.CanReceiveInfluence and inf:CanReceiveInfluence() and true or false
  end)
  return ok and res or false
end

local function isHermeticUnaware(player)
  local ok,res=pcall(function()
    if not GameConfiguration or not GameConfiguration.GetValue then return false end
    local v=GameConfiguration.GetValue("GAMEMODE_SECRETSOCIETIES")
    if not (v==true or v==1 or v=="true" or v=="1") then return false end
    local gov=player and player.GetGovernors and player:GetGovernors()
    local herm=GameInfo and GameInfo.SecretSocieties and GameInfo.SecretSocieties["SECRETSOCIETY_HERMETIC_ORDER"]
    if gov and gov.IsAwareOfSecretSociety and herm then
      local key=herm.Hash or herm.Index
      if key~=nil and gov:IsAwareOfSecretSociety(key) then return false end
    end
    return true
  end)
  return ok and res or false
end

local function isSanguineUnaware(player)
  local ok,res=pcall(function()
    if not GameConfiguration or not GameConfiguration.GetValue then return false end
    local v=GameConfiguration.GetValue("GAMEMODE_SECRETSOCIETIES")
    if not (v==true or v==1 or v=="true" or v=="1") then return false end
    local gov=player and player.GetGovernors and player:GetGovernors()
    local sang=GameInfo and GameInfo.SecretSocieties and GameInfo.SecretSocieties["SECRETSOCIETY_SANGUINE_PACT"]
    if gov and gov.IsAwareOfSecretSociety and sang then
      local key=sang.Hash or sang.Index
      if key~=nil and gov:IsAwareOfSecretSociety(key) then return false end
    end
    return true
  end)
  return ok and res or false
end

local combatExtraObserved=nil
local function getCombatRngCosts()
  if combatExtraObserved~=nil then
    return 2+combatExtraObserved, 1+combatExtraObserved
  end
  local extra=0
  pcall(function()
    if GameConfiguration and GameConfiguration.GetValue then
      for _,k in ipairs({"GAMEMODE_SECRETSOCIETIES","GAMEMODE_BARBARIAN_CLANS","GAMEMODE_HEROES","GAMEMODE_ZOMBIES"}) do
        local v=GameConfiguration.GetValue(k)
        if v==true or v==1 or v=="true" or v=="1" then extra=3 break end
      end
    end
  end)
  return 2+extra, 1+extra
end

local function buildBlackBoxContext(id)
  local ctx={revealedTerr={},terrSize={},revealedRiver={},nameableClass={}}
  pcall(function()
    if GameInfo and GameInfo.TerrainClasses then
      for _,k in ipairs({"TERRAIN_CLASS_DESERT","TERRAIN_CLASS_MOUNTAIN","TERRAIN_CLASS_WATER"}) do
        local row=GameInfo.TerrainClasses[k]
        if row and row.Index~=nil then ctx.nameableClass[row.Index]=true end
      end
    end
  end)
  if Map and Map.GetPlotCount and Map.GetPlotByIndex then
    local n=Map.GetPlotCount() or 0
    for i=0,n-1 do
      local p=Map.GetPlotByIndex(i)
      if p then
        local isRev=revealed(p,id)
        if Territories and Territories.GetTerritoryAt then
          local okT,t=pcall(Territories.GetTerritoryAt,i)
          if okT and t and t.GetID then
            local tid=t:GetID()
            if tid~=nil then
              ctx.terrSize[tid]=(ctx.terrSize[tid] or 0)+1
              if isRev then ctx.revealedTerr[tid]=true end
            end
          end
        end
        if isRev and RiverManager and RiverManager.GetRiverTypes then
          local okR,rs=pcall(RiverManager.GetRiverTypes,p)
          if okR and type(rs)=="table" then
            for _,rid in pairs(rs) do
              if rid~=nil then ctx.revealedRiver[rid]=true end
            end
          end
        end
      end
    end
  end
  return ctx
end

-- Abstract read-only black-box evaluation of stepping unit `u` onto `stepPlot`.
-- Returns nil if unsafe/blocked, otherwise {delta, csCount, nwSecret, fogCount} with ZERO spoilers.
local function evaluateBlackBoxStep(player,id,u,stepPlot,st,bbCtx,pathPlots)
  if not stepPlot then return nil end
  -- Reject lakes/oceans/mountains/impassable natural wonders or plots occupied by any hidden unit.
  if isPlotBlockedForUnit(stepPlot,u) then return nil end
  local okOcc,occ=pcall(function()
    if Units and Units.GetUnitsInPlot then
      local us=Units.GetUnitsInPlot(stepPlot)
      if us and next(us)~=nil then return true end
    end
    return false
  end)
  if okOcc and occ then return nil end

  local newPlots,seenNew={},{}
  for _,pp in ipairs(pathPlots or {stepPlot}) do
    for _,np in ipairs(simulateNewFogPlots(u,pp,id)) do
      local nIdx=np:GetIndex()
      if not seenNew[nIdx] then
        seenNew[nIdx]=true
        newPlots[#newPlots+1]=np
      end
    end
  end
  if #newPlots==0 then return {delta=0,csCount=0,nwSecret=0,fogCount=0} end

  local seenTerr,seenRiver,seenVolc,seenNW,newCS={},{},{},{},{}
  local events,csEvents={},{}
  local exactDelta,nwSecret=0,0
  local checkHermetic=isHermeticUnaware(player)
  local hasClassFilter=bbCtx and next(bbCtx.nameableClass)~=nil
  for _,p in ipairs(newPlots) do
    local pIdx=p:GetIndex()
    -- 1. Unnamed Territories (ONLY brand-new, nameable Desert/Mountain/Water territories never seen before!).
    if Territories and Territories.GetTerritoryAt then
      local okT,t=pcall(Territories.GetTerritoryAt,pIdx)
      if okT and t and t.GetID and t.GetName then
        local tid=t:GetID()
        if tid~=nil and not seenTerr[tid] then
          seenTerr[tid]=true
          local alreadySeen=bbCtx and bbCtx.revealedTerr[tid]
          local classOk=true
          if hasClassFilter and t.GetTerrainClass then
            local okC,tc=pcall(function() return t:GetTerrainClass() end)
            if okC and tc~=nil then classOk=(bbCtx.nameableClass[tc]==true) end
          end
          local sizeOk=true
          if bbCtx and bbCtx.terrSize[tid] then
            if hasClassFilter then
              local isLake=false
              pcall(function() isLake=(t.IsLake and t:IsLake()) or false end)
              if not isLake and bbCtx.terrSize[tid]<3 then sizeOk=false end
            elseif bbCtx.terrSize[tid]<2 then
              local isWater=false
              pcall(function() isWater=(t.IsLake and t:IsLake()) or (t.IsSea and t:IsSea()) end)
              if not isWater then sizeOk=false end
            end
          end
          local nm=t:GetName()
          if (not alreadySeen) and classOk and sizeOk and (nm==nil or nm=="") then
            exactDelta=exactDelta+1
            events[#events+1]="T:"..tostring(tid)
          end
        end
      end
    end
    -- 2. Unnamed Rivers (ONLY brand-new rivers not already touching any revealed tile).
    if RiverManager and RiverManager.GetRiverTypes then
      local okR,rs=pcall(RiverManager.GetRiverTypes,p)
      if okR and type(rs)=="table" then
        for _,rid in pairs(rs) do
          if rid~=nil and not seenRiver[rid] then
            seenRiver[rid]=true
            local alreadySeen=bbCtx and bbCtx.revealedRiver[rid]
            local rnm=RiverManager.GetRiverNameByType and RiverManager.GetRiverNameByType(rid)
            if (not alreadySeen) and (rnm==nil or rnm=="") then
              exactDelta=exactDelta+1
              events[#events+1]="R:"..tostring(rid)
            end
          end
        end
      end
    end
    -- 3. Unnamed Volcanoes: +1 per distinct unnamed volcano.
    if MapFeatureManager and MapFeatureManager.IsVolcano then
      local okV,isV=pcall(MapFeatureManager.IsVolcano,pIdx)
      if okV and isV and not seenVolc[pIdx] then
        seenVolc[pIdx]=true
        local vnm=MapFeatureManager.GetVolcanoName and MapFeatureManager.GetVolcanoName(p)
        if vnm==nil or vnm=="" then
          exactDelta=exactDelta+1
          events[#events+1]="V:"..tostring(pIdx)
        end
      end
    end
    -- 4. Newly discovered Natural Wonder in Secret Societies mode (Hermetic Order roll +1).
    if checkHermetic and p.IsNaturalWonder and p:IsNaturalWonder() then
      local fKey=p.GetFeatureType and p:GetFeatureType() or pIdx
      if not seenNW[fKey] then
        seenNW[fKey]=true
        local alreadySeen=false
        pcall(function()
          if p.GetFeature then
            local feat=p:GetFeature()
            local fPlots=feat and feat.GetPlots and feat:GetPlots()
            if type(fPlots)=="table" then
              for _,fpIdx in pairs(fPlots) do
                local fp=Map.GetPlotByIndex(fpIdx)
                if fp and revealed(fp,id) then alreadySeen=true break end
              end
            end
          end
        end)
        if not alreadySeen then
          nwSecret=nwSecret+1
          events[#events+1]="W:"..tostring(fKey)
        end
      end
    end
    -- 5. Unmet City-States (border plot or unit in fog).
    if p.GetOwner then
      local ow=p:GetOwner()
      if isUnmetCityStateOwner(player,id,ow) then newCS[ow]=true end
    end
    if Units and Units.GetUnitsInPlot then
      local okU,us=pcall(Units.GetUnitsInPlot,p)
      if okU and type(us)=="table" then
        for _,eu in pairs(us) do
          if eu and eu.GetOwner then
            local ow=eu:GetOwner()
            if isUnmetCityStateOwner(player,id,ow) then newCS[ow]=true end
          end
        end
      end
    end
  end

  for ow in pairs(newCS) do csEvents[#csEvents+1]="CS:"..tostring(ow) end
  table.sort(events)
  table.sort(csEvents)
  local csCount=#csEvents
  return {delta=exactDelta,csCount=csCount,nwSecret=nwSecret,fogCount=#newPlots,events=events,csEvents=csEvents}
end

-- In Civ 6, Combat > 0 is melee defense strength (ranged/siege units also have Combat > 0).
-- Only non-ranged, non-siege combat units (or explicit PROMOTION_CLASS_MELEE hybrids) can melee attack.
local function unitCanMeleeAttack(info)
  if not info or (info.Combat or 0)<=0 then return false end
  local isRanged=(info.RangedCombat or 0)>0
  local isSiege=(info.Bombard or 0)>0
  return (not isRanged and not isSiege) or info.PromotionClass=="PROMOTION_CLASS_MELEE"
end

local function unitIgnoresZoC(info)
  if not info then return false end
  local pc=info.PromotionClass
  return pc=="PROMOTION_CLASS_LIGHT_CAVALRY"
    or pc=="PROMOTION_CLASS_HEAVY_CAVALRY"
    or pc=="PROMOTION_CLASS_NAVAL_RAIDER"
end

local function hasRangedLOS(fromPlot,toPlot,allowIndirect)
  if not fromPlot or not toPlot then return false end
  if not Map or not Map.GetPlotDistance or not Map.GetAdjacentPlot then return true end
  local fx,fy,tx,ty=fromPlot:GetX(),fromPlot:GetY(),toPlot:GetX(),toPlot:GetY()
  local okD,dist=pcall(Map.GetPlotDistance,fx,fy,tx,ty)
  if not okD or dist<=1 then return true end
  if dist>=3 then return allowIndirect and true or false end
  local h0=(fromPlot.IsHills and fromPlot:IsHills()) and 1 or 0
  local nFrom={}
  for d=0,5 do
    local okA,np=pcall(Map.GetAdjacentPlot,fx,fy,d)
    if okA and np then nFrom[np:GetIndex()]=np end
  end
  for d=0,5 do
    local okA,np=pcall(Map.GetAdjacentPlot,tx,ty,d)
    if okA and np then
      local mid=nFrom[np:GetIndex()]
      if mid and plotBlockHeight(mid)<=h0 then return true end
    end
  end
  return false
end

local function plotsInRange(originPlot,rng)
  local out={}
  if not originPlot or not Map or not rng or rng<1 then return out end
  local ox,oy=originPlot:GetX(),originPlot:GetY()
  local oIdx=originPlot.GetIndex and originPlot:GetIndex() or nil
  local seen={}
  if oIdx~=nil then seen[oIdx]=true end
  if Map.GetAdjacentPlot then
    local q={{p=originPlot,dist=0}}
    local qi=1
    while qi<=#q do
      local cur=q[qi]
      qi=qi+1
      if cur.dist<rng then
        local cx,cy=cur.p:GetX(),cur.p:GetY()
        for d=0,5 do
          local okA,np=pcall(Map.GetAdjacentPlot,cx,cy,d)
          if okA and np then
            local nIdx=np.GetIndex and np:GetIndex() or (np:GetX()..","..np:GetY())
            if not seen[nIdx] then
              seen[nIdx]=true
              out[#out+1]=np
              q[#q+1]={p=np,dist=cur.dist+1}
            end
          end
        end
      end
    end
  end
  if Map.GetPlot and Map.GetPlotDistance then
    for dx=-rng,rng do
      for dy=-rng,rng do
        if dx~=0 or dy~=0 then
          local okP,tp=pcall(Map.GetPlot,ox+dx,oy+dy)
          if okP and tp then
            local tIdx=tp.GetIndex and tp:GetIndex() or (tp:GetX()..","..tp:GetY())
            if not seen[tIdx] then
              local okD,dist=pcall(Map.GetPlotDistance,ox,oy,tp:GetX(),tp:GetY())
              if okD and dist>=1 and dist<=rng then
                seen[tIdx]=true
                out[#out+1]=tp
              end
            end
          end
        end
      end
    end
  end
  return out
end

local function exertsZoCOnPlot(player,id,p)
  if not p or not Map or not Map.GetAdjacentPlot then return false end
  local px,py=p:GetX(),p:GetY()
  local pWater=(p.IsWater and p:IsWater()) or (p.IsLake and p:IsLake()) or false
  for d=0,5 do
    local okA,np=pcall(Map.GetAdjacentPlot,px,py,d)
    if okA and np and visible(np,id) then
      local npWater=(np.IsWater and np:IsWater()) or (np.IsLake and np:IsLake()) or false
      if pWater==npWater then
        local blockedByRiver=(not pWater) and (crossesRiverBetween(p,np,d) or crossesRiverBetween(np,p))
        if not blockedByRiver then
          for _,eu in pairs(Units.GetUnitsInPlot(np) or {}) do
            if isEnemyCombatUnit(player,id,eu) then
              local eInfo=unitType(eu)
              -- Pure ranged/siege enemy units do not exert Zone of Control.
              if (not eInfo) or unitCanMeleeAttack(eInfo) then return true end
            end
          end
        end
      end
    end
  end
  return false
end

local function scanCityCombatOptions(player,id)
  local out={}
  pcall(function()
    if not (CityManager and CityManager.CanStartCommand and CityCommandTypes and CityCommandTypes.RANGE_ATTACK) then return end
    if not (player and player.GetCities) then return end
    local hasParams=(CityCommandTypes.PARAM_X~=nil and CityCommandTypes.PARAM_Y~=nil)
    for _,city in player:GetCities():Members() do
      local okCan,canFire=pcall(CityManager.CanStartCommand,city,CityCommandTypes.RANGE_ATTACK)
      if okCan and canFire then
        local cx,cy=city:GetX(),city:GetY()
        local cp=Map and Map.GetPlot and Map.GetPlot(cx,cy)
        local targetPlot=nil
        if cp then
          local usedCmdTargets=false
          if CityCommandResults and CityCommandResults.PLOTS and CityCommandResults.MODIFIERS
            and CityCommandResults.MODIFIER_IS_TARGET and CityManager.GetCommandTargets then
            local okRes,tResults=pcall(CityManager.GetCommandTargets,city,CityCommandTypes.RANGE_ATTACK,{})
            local allPlots=okRes and type(tResults)=="table" and tResults[CityCommandResults.PLOTS]
            local mods=okRes and type(tResults)=="table" and tResults[CityCommandResults.MODIFIERS]
            if type(allPlots)=="table" and type(mods)=="table" then
              usedCmdTargets=true
              for i,mod in ipairs(mods) do
                if mod==CityCommandResults.MODIFIER_IS_TARGET and allPlots[i]~=nil then
                  local tp=Map and Map.GetPlotByIndex and Map.GetPlotByIndex(allPlots[i])
                  if tp and visible(tp,id) then
                    targetPlot=tp
                    break
                  end
                end
              end
            end
          end
          if not usedCmdTargets then
            for _,tp in ipairs(plotsInRange(cp,2)) do
              if visible(tp,id) and hasRangedLOS(cp,tp) and isEnemyAttackablePlot(player,id,tp) then
                local coordOk=true
                if hasParams then
                  local params={[CityCommandTypes.PARAM_X]=tp:GetX(),[CityCommandTypes.PARAM_Y]=tp:GetY()}
                  local okT,canT=pcall(CityManager.CanStartCommand,city,CityCommandTypes.RANGE_ATTACK,params)
                  coordOk=(okT and canT) and true or false
                end
                if coordOk then targetPlot=tp break end
              end
            end
          end
        end
        if targetPlot then
          local cName=nil
          pcall(function()
            local raw=city.GetName and city:GetName()
            cName=(raw and Locale and Locale.Lookup and Locale.Lookup(raw)) or raw
          end)
          local cid=city.GetID and city:GetID() or #out+1
          out[#out+1]={city=city,cityId=cid,cityName=cName or ("城市#"..tostring(cid)),p=cp,targetPlot=targetPlot}
        end
      end
    end
  end)
  return out
end

local function scanCombatOptions(player,id,excludeId,opts)
  local melee,ranged={},{}
  opts=opts or {}
  local allowWho=opts.allowWho and true or false
  local onlyActorId=opts.onlyActorId
  local targetPlot=opts.targetPlot
  local targetIdx=targetPlot and targetPlot.GetIndex and targetPlot:GetIndex() or nil
  local trialsByActor=opts.trialsByActor
  local useBlackBox=opts.useBlackBox and true or false
  local bbCtx=opts.bbCtx
  if useBlackBox and not bbCtx then bbCtx=buildBlackBoxContext(id) end
  local barbCampIdx=GameInfo and GameInfo.Improvements and GameInfo.Improvements.IMPROVEMENT_BARBARIAN_CAMP and GameInfo.Improvements.IMPROVEMENT_BARBARIAN_CAMP.Index

  local function domainAllowed(uDom,fromPlot,toPlot)
    if not toPlot then return false end
    local badPlot=(toPlot.IsImpassable and toPlot:IsImpassable()) or (toPlot.IsMountain and toPlot:IsMountain()) or isFeatureImpassable(toPlot)
    if badPlot then return false end
    local unitWater=fromPlot and ((fromPlot.IsWater and fromPlot:IsWater()) or (fromPlot.IsLake and fromPlot:IsLake())) or false
    local targetWater=(toPlot.IsWater and toPlot:IsWater()) or (toPlot.IsLake and toPlot:IsLake()) or false
    if uDom=="DOMAIN_LAND" then
      return (not targetWater) and (not unitWater)
    elseif uDom=="DOMAIN_SEA" then
      return targetWater
    elseif (toPlot.IsWater or toPlot.IsLake) and fromPlot and (fromPlot.IsWater or fromPlot.IsLake) then
      return targetWater==unitWater
    end
    return true
  end

  local function betterMoveCand(cand,cur)
    if not cur then return true end
    if (cand.moveDelta==0)~=(cur.moveDelta==0) then return cand.moveDelta==0 end
    local ca,cb=#(cand.moveSteps or {}),#(cur.moveSteps or {})
    if ca~=cb then return ca<cb end
    return (cand.moveCost or 999)<(cur.moveCost or 999)
  end

  local hasRangeParams=(UnitOperationTypes and UnitOperationTypes.PARAM_X~=nil and UnitOperationTypes.PARAM_Y~=nil)

  pcall(function()
    for _,u in player:GetUnits():Members() do
      local uid=u:GetID()
      local moves=u:GetMovesRemaining()
      local actorOk
      if onlyActorId~=nil then
        actorOk=(uid==onlyActorId)
      else
        actorOk=(allowWho or uid~=excludeId)
      end
      if actorOk and moves>0 then
        local canAttack=true
        if u.GetAttacksRemaining then
          local okAtk,rem=pcall(function() return u:GetAttacksRemaining() end)
          if okAtk and type(rem)=="number" and rem<=0 then canAttack=false end
        end
        if canAttack then
          local info=unitType(u)
          local canMelee=unitCanMeleeAttack(info)
          local isRanged=info and (info.RangedCombat or 0)>0
          local isSiege=info and (info.Bombard or 0)>0
          local canDirectRanged=isRanged or isSiege
          local canMoveRanged=isRanged and (not isSiege)
          local uDom=info and info.Domain
          local allowIndirect=isSiege or uDom=="DOMAIN_SEA"
          local ignoreZoc=unitIgnoresZoC(info)
          local unitRange=nil
          if u.GetRange then
            local okR,rVal=pcall(function() return u:GetRange() end)
            if okR and type(rVal)=="number" and rVal>0 then unitRange=rVal end
          end
          if not unitRange then
            unitRange=(info and info.Range and info.Range>0) and info.Range or 2
          end
          local ux,uy=u:GetX(),u:GetY()
          local up=Map and Map.GetPlot and Map.GetPlot(ux,uy)
          local hasDirectMelee,hasDirectRanged=false,false

          if canMelee and Map and Map.GetAdjacentPlot then
            for d=0,5 do
              local np=Map.GetAdjacentPlot(ux,uy,d)
              if np and visible(np,id) and domainAllowed(uDom,up,np) then
                local isCamp=barbCampIdx~=nil and np.GetImprovementType and np:GetImprovementType()==barbCampIdx
                if isEnemyAttackablePlot(player,id,np) then
                  melee[#melee+1]={actor=u,p=np,dir=HEX_DIRS[d],isBarbCamp=isCamp}
                  hasDirectMelee=true
                end
              end
            end
          end
          if canDirectRanged and UnitOperationTypes and UnitOperationTypes.RANGE_ATTACK
            and UnitManager.CanStartOperation and UnitManager.CanStartOperation(u,UnitOperationTypes.RANGE_ATTACK) then
            local rTargetPlot=nil
            local usedOpTargets=false
            if UnitOperationResults and UnitOperationResults.PLOTS and UnitOperationResults.MODIFIERS
              and UnitOperationResults.MODIFIER_IS_TARGET and UnitManager.GetOperationTargets then
              local okRes,pResults=pcall(UnitManager.GetOperationTargets,u,UnitOperationTypes.RANGE_ATTACK)
              local pAllPlots=okRes and type(pResults)=="table" and pResults[UnitOperationResults.PLOTS]
              local pMods=okRes and type(pResults)=="table" and pResults[UnitOperationResults.MODIFIERS]
              if type(pAllPlots)=="table" and type(pMods)=="table" then
                usedOpTargets=true
                for i,mod in ipairs(pMods) do
                  if mod==UnitOperationResults.MODIFIER_IS_TARGET and pAllPlots[i]~=nil then
                    local tp=Map and Map.GetPlotByIndex and Map.GetPlotByIndex(pAllPlots[i])
                    if tp and visible(tp,id) then
                      rTargetPlot=tp
                      break
                    end
                  end
                end
              end
            end
            if not usedOpTargets and up then
              for _,tp in ipairs(plotsInRange(up,unitRange)) do
                if visible(tp,id) and hasRangedLOS(up,tp,allowIndirect) and isEnemyAttackablePlot(player,id,tp) then
                  local coordOk=true
                  if hasRangeParams then
                    local params={[UnitOperationTypes.PARAM_X]=tp:GetX(),[UnitOperationTypes.PARAM_Y]=tp:GetY()}
                    local okT,canT=pcall(UnitManager.CanStartOperation,u,UnitOperationTypes.RANGE_ATTACK,nil,params)
                    coordOk=(okT and canT) and true or false
                  end
                  if coordOk then rTargetPlot=tp break end
                end
              end
            end
            if rTargetPlot then
              ranged[#ranged+1]={actor=u,p=up,targetPlot=rTargetPlot}
              hasDirectRanged=true
            end
          end

          -- Move-then-attack (requires > 1 MP, not starting in enemy ZoC unless IgnoreZoC, not passing through intermediate ZoC plots, and MP > 0 left after moving).
          -- Per Civ VI rules, entering an enemy ZoC at the final staging plot stops further movement but STILL permits attacking with remaining MP.
          if moves>1 and up and Map and Map.GetAdjacentPlot and trialsByActor and trialsByActor[uid]
            and (ignoreZoc or not exertsZoCOnPlot(player,id,up))
            and ((canMelee and not hasDirectMelee) or (canMoveRanged and not hasDirectRanged)) then
            local bestMoveMelee,bestMoveRanged=nil,nil
            local upIdx=up:GetIndex()
            local maxStageCost=moves-0.001
            for _,sp in ipairs(trialsByActor[uid]) do
              local spIdx=sp and sp.GetIndex and sp:GetIndex() or nil
              if sp and spIdx~=upIdx and (targetIdx==nil or spIdx~=targetIdx)
                and (not hut(sp,id)) and next(Units.GetUnitsInPlot(sp) or {})==nil then
                local path=findHexPath(up,sp,{unit=u,avoidHutsId=id,forbidPlotIdx=targetIdx,maxSteps=5,maxCost=maxStageCost,allowRiver=false})
                if path and #path.plots>0 and path.cost<moves then
                  -- Entering enemy ZoC at an intermediate plot stops movement before reaching the staging endpoint.
                  local zocBlocked=false
                  if not ignoreZoc then
                    for i=1,#path.plots-1 do
                      if exertsZoCOnPlot(player,id,path.plots[i]) then zocBlocked=true break end
                    end
                  end
                  if not zocBlocked then
                    local moveDelta,moveEvents,csBlocked=0,{},false
                    if useBlackBox then
                      local ev=evaluateBlackBoxStep(player,id,u,sp,opts.st,bbCtx,path.plots)
                      if ev and ev.csCount>0 then
                        csBlocked=true
                      elseif ev then
                        moveDelta=(ev.delta or 0)+(ev.nwSecret or 0)
                        moveEvents=ev.events or {}
                      end
                    end
                    if not csBlocked then
                      if canMelee and not hasDirectMelee then
                        local sx,sy=sp:GetX(),sp:GetY()
                        for d=0,5 do
                          local np=Map.GetAdjacentPlot(sx,sy,d)
                          if np and visible(np,id) and domainAllowed(uDom,sp,np) then
                            local isCamp=barbCampIdx~=nil and np.GetImprovementType and np:GetImprovementType()==barbCampIdx
                            if isEnemyAttackablePlot(player,id,np) then
                              local cand={actor=u,p=np,stagePlot=sp,moveSteps=path.steps,moveCost=path.cost,
                                moveDelta=moveDelta,moveEvents=moveEvents,dir=HEX_DIRS[d],isBarbCamp=isCamp}
                              if betterMoveCand(cand,bestMoveMelee) then bestMoveMelee=cand end
                            end
                          end
                        end
                      end
                      if canMoveRanged and not hasDirectRanged then
                        local rtp=nil
                        for _,tp in ipairs(plotsInRange(sp,unitRange)) do
                          if visible(tp,id) and hasRangedLOS(sp,tp,allowIndirect) and isEnemyAttackablePlot(player,id,tp) then
                            rtp=tp
                            break
                          end
                        end
                        if rtp then
                          local cand={actor=u,p=sp,stagePlot=sp,moveSteps=path.steps,moveCost=path.cost,
                            moveDelta=moveDelta,moveEvents=moveEvents,targetPlot=rtp}
                          if betterMoveCand(cand,bestMoveRanged) then bestMoveRanged=cand end
                        end
                      end
                    end
                  end
                end
              end
            end
            if bestMoveMelee then melee[#melee+1]=bestMoveMelee end
            if bestMoveRanged then ranged[#ranged+1]=bestMoveRanged end
          end
        end
      end
    end
  end)
  return melee,ranged
end

-- Scan reachable moves using the zero-fog-reveal black-box oracle (keeps ONLY safe, obstacle-free, event-triggering moves!).
local function scanBlackBoxFogMoves(player,id,allTrials,st)
  local bestBySig={}
  local bbCtx=buildBlackBoxContext(id)
  for _,t in ipairs(allTrials) do
    local aid=t.actor:GetID()
    local isWho=(who and aid==who:GetID())
    local stepDist=Map.GetPlotDistance(t.actor:GetX(),t.actor:GetY(),t.p:GetX(),t.p:GetY())
    local canUse=false
    local evalPlots,pathSteps,enterSteps,pathCost=nil,nil,nil,nil
    if isWho then
      -- Picker detour MUST leave enough MP after Leg 1 (avoiding target, obstacles, rivers)
      -- to execute Leg 2 (t.p -> target) THIS turn!
      local moves=who and who:GetMovesRemaining() or 0
      local whoPlot=Map and Map.GetPlot and Map.GetPlot(who:GetX(),who:GetY())
      if who and target and moves>=2
        and t.p:GetIndex()~=target:GetIndex()
        and Map.GetPlotDistance(t.p:GetX(),t.p:GetY(),target:GetX(),target:GetY())==1 then
        local c2,d2=nil,nil
        if Map and Map.GetAdjacentPlot then
          local px,py,tx,ty=t.p:GetX(),t.p:GetY(),target:GetX(),target:GetY()
          for d=0,5 do
            local okA,np=pcall(Map.GetAdjacentPlot,px,py,d)
            if okA and np and np:GetX()==tx and np:GetY()==ty then d2=d break end
          end
          if d2~=nil then
            c2=stepMoveCost(t.p,target,who,d2)
          end
        else
          c2=stepMoveCost(t.p,target,who,nil)
        end
        if c2~=nil and c2<moves then
          local maxLeg1Cost=moves-c2
          if maxLeg1Cost>=1 then
            if Map and Map.GetAdjacentPlot then
              local leg1=findHexPath(whoPlot,t.p,{
                unit=who,avoidHutsId=id,forbidPlotIdx=target:GetIndex(),
                maxSteps=5,maxCost=maxLeg1Cost,allowRiver=false
              })
              if leg1 and #leg1.plots>0 and leg1.cost<=maxLeg1Cost then
                canUse=true
                evalPlots=leg1.plots
                pathSteps=leg1.steps
                enterSteps={HEX_DIRS[d2]}
                pathCost=leg1.cost+c2
              end
            elseif stepDist==1 then
              local c1=stepMoveCost(whoPlot,t.p,who,nil)
              if c1~=nil and c1<=maxLeg1Cost then
                canUse=true
                evalPlots={t.p}
                pathCost=c1+c2
              end
            end
          end
        end
      end
    else
      -- Other units: use unified Dijkstra lowest-cost pathfinder avoiding obstacles, rivers, and unvisited huts.
      local moves=t.actor:GetMovesRemaining()
      local actorPlot=Map and Map.GetPlot and Map.GetPlot(t.actor:GetX(),t.actor:GetY())
      if Map and Map.GetAdjacentPlot then
        if stepDist>=1 and stepDist<=6 then
          local res=findHexPath(actorPlot,t.p,{
            unit=t.actor,avoidHutsId=id,maxSteps=6,maxCost=moves,allowRiver=false
          })
          if res and #res.plots>0 and res.cost<=moves then
            canUse=true
            evalPlots=res.plots
            pathSteps=res.steps
            pathCost=res.cost
          end
        end
      elseif stepDist==1 then
        local c1=stepMoveCost(actorPlot,t.p,t.actor,nil)
        if c1~=nil and c1<=moves then
          canUse=true
          evalPlots={t.p}
          pathCost=c1
        end
      end
    end
    if canUse then
      local ev=evaluateBlackBoxStep(player,id,t.actor,t.p,st,bbCtx,evalPlots)
      if ev and (ev.delta>0 or ev.csCount>0 or ev.nwSecret>0) then
        local sig=table.concat({aid,table.concat(ev.events or {},","),table.concat(ev.csEvents or {},",")},"|")
        local pathLen=(evalPlots and #evalPlots) or stepDist
        local cur=bestBySig[sig]
        local better=(not cur)
          or (pathLen==1 and cur.pathLen~=1)
          or ((pathLen==1)==(cur.pathLen==1) and (pathLen<cur.pathLen or (pathLen==cur.pathLen and (pathCost or 999)<(cur.pathCost or 999))))
        if better then
          bestBySig[sig]={
            actor=t.actor,actorId=aid,isWho=isWho,p=t.p,
            delta=ev.delta,csCount=ev.csCount,nwSecret=ev.nwSecret,
            events=ev.events,csEvents=ev.csEvents,
            fog=ev.fogCount,stepDist=stepDist,pathLen=pathLen,pathCost=pathCost,
            pathSteps=pathSteps,enterSteps=enterSteps,code=t.code
          }
        end
      end
    end
  end
  local list={}
  for _,v in pairs(bestBySig) do list[#list+1]=v end
  table.sort(list,function(a,b)
    if a.isWho~=b.isWho then return not a.isWho end
    if a.pathLen~=b.pathLen then return a.pathLen<b.pathLen end
    if (a.pathCost or 999)~=(b.pathCost or 999) then return (a.pathCost or 999)<(b.pathCost or 999) end
    if (a.csCount==0)~=(b.csCount==0) then return a.csCount==0 end
    if a.delta~=b.delta then return a.delta<b.delta end
    return a.actorId<b.actorId
  end)
  return list
end

-- Legacy fallback when map-event APIs are absent (e.g., minimal offline unit tests).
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
local function solveThisTurn(player,id,s,st,directRes,otherHuts,meleeTargets,rangedTargets,settlers,fogList,blackBoxMoves,useBlackBox,cityRangedTargets,selfCombat)
  local certainByReward={} -- rewardId -> list of {tag, shortTag, step1, step2, p, code, res, depth}
  local fogByReward={}     -- rewardId -> list of {tag, shortTag, step1, step2, p, code, res, k}
  local detailVariants={}  -- detail -> first plan where res.id==directRes.id and res.detail~=directRes.detail
  local detailCount=0
  local function addPlan(bucket,rid,plan)
    bucket[rid]=bucket[rid] or {}
    local list=bucket[rid]
    if #list>=2 then return end
    for _,ex in ipairs(list) do if ex.code==plan.code then return end end
    list[#list+1]=plan
  end
  local function addDetailVariant(plan)
    if not directRes or not plan or not plan.res then return end
    local dt=plan.res.detail
    if plan.res.id~=directRes.id or not dt or dt==directRes.detail then return end
    if detailVariants[dt] or detailCount>=4 then return end
    detailVariants[dt]=plan
    detailCount=detailCount+1
  end

  local meta=who and choiceMeta[who:GetID()] or {reachable=true,dist=1}
  local enterDir=unitMoveText(who,target)
  local enterSuffix=meta.reachable and "" or (meta.dist==1 and "（行动力不足，下回合进村）" or ("（距"..meta.dist.."格）"))

  -- Candidate pre-actions; only direct/swap live-state forecasts go on page 1.
  local actions={}
  local seenAct={}
  if settlers and #settlers>0 then
    if not st.hasCity then
      local su=settlers[1]
      local sp=Map.GetPlot(su:GetX(),su:GetY())
      actions[#actions+1]={kind="found",actor=su,actorId=su:GetID(),p=sp,delta=1,
        desc=shortName(su).."在"..xy(sp).."原地建首都（RNG+1且解锁1城池）",short="建首都+1",code="F1_"..su:GetID()}
      actions[#actions+1]={kind="found",actor=su,actorId=su:GetID(),p=sp,delta=0,
        desc=shortName(su).."在"..xy(sp).."原地建首都（无扩界格+0且解锁1城池）",short="建首都+0",code="F0_"..su:GetID()}
    else
      for _,su in ipairs(settlers) do
        if #actions<12 and not seenAct["FC"..su:GetID()] then
          seenAct["FC"..su:GetID()]=true
          local sp=Map.GetPlot(su:GetX(),su:GetY())
          actions[#actions+1]={kind="found_branch",actor=su,actorId=su:GetID(),p=sp,delta=2,
            desc=shortName(su).."在"..xy(sp).."原地建分城（RNG+2：扩界+城名）",short="建分城+2",code="FC"..su:GetID()}
        end
      end
    end
  end
  for _,oh in ipairs(otherHuts) do
    if #actions<12 and not seenAct["H"..oh.p:GetIndex()] then
      seenAct["H"..oh.p:GetIndex()]=true
      actions[#actions+1]={kind="hut",actor=oh.actor,actorId=oh.actor:GetID(),p=oh.p,
        st=inspectScenario(player,oh.actor),
        desc=shortName(oh.actor)..unitMoveText(oh.actor,oh.p).."踩"..xy(oh.p),
        short="先踩他村",code="H"..oh.p:GetIndex()}
    end
  end
  local meleeCost,rangedCost=getCombatRngCosts()
  local checkSanguine=isSanguineUnaware(player)
  for _,mt in ipairs(meleeTargets) do
    local aid=mt.actor:GetID()
    if #actions<16 and not seenAct["M"..aid] then
      seenAct["M"..aid]=true
      local mEv=mt.moveEvents or {}
      local evD=#mEv
      local baseCost=meleeCost+evD
      local evNote=evD>0 and ("；途中探索+"..evD) or ""
      local campNote=mt.isBarbCamp and ("；清营地结社模式可能+"..(meleeCost+1)) or ""
      local isMoveAtk=(mt.moveSteps and #mt.moveSteps>0)
      local desc=isMoveAtk
        and (shortName(mt.actor)..formatStepByStep(mt.moveSteps).."到"..xy(mt.stagePlot).."再向"..mt.dir.."1格近战攻击（RNG+"..baseCost..evNote..campNote.."）")
        or (shortName(mt.actor).."向"..mt.dir.."1格近战攻击（RNG+"..meleeCost..campNote.."）")
      actions[#actions+1]={kind="melee",actor=mt.actor,actorId=aid,p=isMoveAtk and mt.stagePlot or mt.p,dir=mt.dir,
        cost=meleeCost,events=mEv,
        desc=desc,short=(isMoveAtk and "走近战+" or "近战+")..baseCost,code=(isMoveAtk and "MM" or "M")..aid}
    end
    if mt.isBarbCamp and checkSanguine and #actions<16 and not seenAct["MC"..aid] then
      seenAct["MC"..aid]=true
      local mEv=mt.moveEvents or {}
      local evD=#mEv
      local cCost=meleeCost+1
      local totalC=cCost+evD
      local evNote=evD>0 and ("；途中探索+"..evD) or ""
      local isMoveAtk=(mt.moveSteps and #mt.moveSteps>0)
      local desc=isMoveAtk
        and (shortName(mt.actor)..formatStepByStep(mt.moveSteps).."到"..xy(mt.stagePlot).."再向"..mt.dir.."1格若击杀清营（含血盟结社判定，RNG+"..totalC..evNote.."）")
        or (shortName(mt.actor).."向"..mt.dir.."1格若击杀清营（含血盟结社判定，RNG+"..cCost.."）")
      actions[#actions+1]={kind="melee",actor=mt.actor,actorId=aid,p=isMoveAtk and mt.stagePlot or mt.p,dir=mt.dir,
        cost=cCost,events=mEv,
        desc=desc,short="清营(条件)+"..totalC,code="MC"..aid}
    end
  end
  for _,rt in ipairs(rangedTargets) do
    local aid=rt.actor:GetID()
    if #actions<16 and not seenAct["R"..aid] then
      seenAct["R"..aid]=true
      local tgtHint=rt.targetPlot and xy(rt.targetPlot) or ""
      local mEv=rt.moveEvents or {}
      local evD=#mEv
      local baseCost=rangedCost+evD
      local evNote=evD>0 and ("；途中探索+"..evD) or ""
      local isMoveAtk=(rt.moveSteps and #rt.moveSteps>0)
      local desc=isMoveAtk
        and (shortName(rt.actor)..formatStepByStep(rt.moveSteps).."到"..xy(rt.stagePlot).."再远程攻击"..tgtHint.."（RNG+"..baseCost..evNote.."）")
        or (shortName(rt.actor).."远程攻击"..tgtHint.."敌方单位（RNG+"..rangedCost.."）")
      actions[#actions+1]={kind="ranged",actor=rt.actor,actorId=aid,p=isMoveAtk and rt.stagePlot or rt.p,
        cost=rangedCost,events=mEv,
        desc=desc,short=(isMoveAtk and "走远程+" or "远程+")..baseCost,code=(isMoveAtk and "MR" or "R")..aid}
    end
  end
  for _,ct in ipairs(cityRangedTargets or {}) do
    local cKey="CR"..tostring(ct.cityId)
    if #actions<16 and not seenAct[cKey] then
      seenAct[cKey]=true
      local tgtHint=ct.targetPlot and xy(ct.targetPlot) or ""
      -- City ranged strike RNG offset has NOT been independently verified across all game modes;
      -- tentatively modeled as rangedCost and labeled strictly as conditional preview on Page 2.
      actions[#actions+1]={kind="city_ranged",actorId="CITY:"..tostring(ct.cityId),p=ct.p,cost=rangedCost,events={},
        desc=ct.cityName.."城市远程炮击"..tgtHint.."（条件假定按远程 RNG+"..rangedCost.."，城防偏移尚未实机独立验证，请以炮击后顶部刷新为准）",
        short="城防(待验)+"..rangedCost,code=cKey}
    end
  end
  -- Feed zero-fog-reveal black-box moves (other units) directly into BFS for single & multi-unit combos!
  if useBlackBox and blackBoxMoves then
    local bbAdded,bbPerActor=0,{}
    for _,bm in ipairs(blackBoxMoves) do
      if bbAdded>=6 or #actions>=16 then break end
      if not bm.isWho and bm.csCount==0 then
        local evKey=table.concat(bm.events or {},",")
        local totalD=bm.delta+(bm.nwSecret or 0)
        local key="BB"..bm.actorId.."@"..evKey
        local cntActor=bbPerActor[bm.actorId] or 0
        if totalD>0 and cntActor<2 and not seenAct[key] then
          seenAct[key]=true
          bbPerActor[bm.actorId]=cntActor+1
          bbAdded=bbAdded+1
          local secNote=(bm.nwSecret and bm.nwSecret>0) and "；含结社判定" or ""
          local bmMoveTxt=(bm.pathSteps and #bm.pathSteps>0) and formatStepByStep(bm.pathSteps) or unitMoveText(bm.actor,bm.p,id)
          local baseDescPrefix=shortName(bm.actor)..bmMoveTxt.."到"..xy(bm.p)
          actions[#actions+1]={kind="blackbox",actor=bm.actor,actorId=bm.actorId,p=bm.p,delta=totalD,
            events=bm.events or {},baseDescPrefix=baseDescPrefix,secNote=secNote,
            desc=baseDescPrefix.."（黑盒预演 RNG+"..totalD..secNote.."）",
            short="黑盒+"..totalD,code="B"..bm.actorId.."_"..totalD}
        end
      end
    end
  end
  if type(VL_TEST_CAPTURE)=="function" then
    VL_TEST_CAPTURE({
      melee=meleeTargets,ranged=rangedTargets,cityRanged=cityRangedTargets or {},
      selfMelee=(selfCombat and selfCombat.melee) or {},
      selfRanged=(selfCombat and selfCombat.ranged) or {},
      actions=actions
    })
  end

  -- BFS over action combinations (depth 0..3, max 96 states) with cross-unit event-identity dedup.
  local q={{seed=s,st=st,used={},triggeredEvents={},steps={},shorts={},codes={},firstPlot=nil,depth=0,lastNonHut=0}}
  local qi=1
  local visited={}
  while qi<=#q and qi<=96 do
    local cur=q[qi]
    qi=qi+1

    -- Evaluate picker `who` at this state ONLY if `who` has NOT already acted (e.g. attacked) on this branch.
    local rWho=nil
    if not cur.used[who:GetID()] then
      rWho=VLForecast.rollDetailed(VLForecast.poolForState(cur.st),cur.seed,cur.st.secretSocieties,player,cur.st.speed)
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
          local plan={
            tag="条件推演 · "..comboShort,shortTag=comboShort,
            step1="1. "..table.concat(cur.steps," → "),
            step2="2. 执行前置动作后刷新；若预测仍一致，再让 "..name(who).." "..enterDir.." 进村 "..xy(target)..enterSuffix.." → 得「"..rWho.detail.."」",
            p=cur.firstPlot or target,code="COMBO@"..table.concat(cur.codes,"_"),res=rWho,depth=cur.depth
          }
          addPlan(fogByReward,rWho.id,plan)
          addDetailVariant(plan)
        end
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
          local nSeed,nSt,stepDesc,actShort=cur.seed,cur.st,act.desc,act.short
          local newEv=nil
          local okAct=true
          if act.kind=="found" then
            if cur.st.hasCity then okAct=false
            else
              nSeed=advanceSeed(cur.seed,act.delta or 0)
              nSt=cloneState(cur.st,{hasCity=true,hasRelicSlot=true})
            end
          elseif act.kind=="found_branch" then
            nSeed=advanceSeed(cur.seed,act.delta or 2)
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
          elseif act.kind=="melee" or act.kind=="ranged" or act.kind=="city_ranged" then
            -- Standard GS: melee +2, ranged/city +1; with global CombatResults modifier modes: +5 / +4.
            local baseC=act.cost or ((act.kind=="melee") and meleeCost or rangedCost)
            local effEvDelta=0
            if act.events and #act.events>0 then
              newEv={}
              for _,ek in ipairs(act.events) do
                if not cur.triggeredEvents[ek] then
                  effEvDelta=effEvDelta+1
                  newEv[#newEv+1]=ek
                end
              end
            end
            nSeed=advanceSeed(cur.seed,baseC+effEvDelta)
          elseif act.kind=="blackbox" then
            local effDelta=0
            newEv={}
            for _,ek in ipairs(act.events or {}) do
              if not cur.triggeredEvents[ek] then
                effDelta=effDelta+1
                newEv[#newEv+1]=ek
              end
            end
            if effDelta==0 then
              -- All events of this black-box step were already triggered earlier on this branch (e.g. same unnamed territory/river/volcano).
              okAct=false
            else
              nSeed=advanceSeed(cur.seed,effDelta)
              if effDelta~=act.delta then
                stepDesc=act.baseDescPrefix.."（黑盒预演 净增RNG+"..effDelta..act.secNote.."）"
                actShort="黑盒+"..effDelta
              end
            end
          end
          if okAct then
            local evNext={}
            for ek,v in pairs(cur.triggeredEvents) do evNext[ek]=v end
            if newEv then for _,ek in ipairs(newEv) do evNext[ek]=true end end
            local evKeys={}
            for ek in pairs(evNext) do evKeys[#evKeys+1]=ek end
            table.sort(evKeys)
            local vKey=tostring(nSeed).."|"..(nSt.hasCity and "1" or "0").."|"..table.concat(evKeys,",").."|"..table.concat(cur.codes,",")..","..act.code
            if not visited[vKey] then
              visited[vKey]=true
              local uNext={}
              for k,v in pairs(cur.used) do uNext[k]=v end
              uNext[act.actorId]=true
              local stNext={} for i,v in ipairs(cur.steps) do stNext[i]=v end stNext[#stNext+1]=stepDesc
              local shNext={} for i,v in ipairs(cur.shorts) do shNext[i]=v end shNext[#shNext+1]=actShort
              local cdNext={} for i,v in ipairs(cur.codes) do cdNext[i]=v end cdNext[#cdNext+1]=act.code
              q[#q+1]={
                seed=nSeed,st=nSt,used=uNext,triggeredEvents=evNext,steps=stNext,shorts=shNext,codes=cdNext,
                firstPlot=cur.firstPlot or act.p,depth=cur.depth+1,
                lastNonHut=(act.kind=="hut") and cur.lastNonHut or idx
              }
            end
          end
        end
      end
    end
  end

  -- Zero-fog-reveal black-box single-step plans (including picker detour & unmet diplomacy contact).
  if useBlackBox then
    local pBase=VLForecast.poolForState(st)
    for _,bm in ipairs(blackBoxMoves or {}) do
      local moveTxt=(bm.pathSteps and #bm.pathSteps>0) and formatStepByStep(bm.pathSteps) or unitMoveText(bm.actor,bm.p,id)
      local nextEnter=bm.isWho and ((bm.enterSteps and #bm.enterSteps>0) and formatStepByStep(bm.enterSteps) or hexMoveText(bm.p,target,who,nil)) or enterDir
      if bm.csCount==0 then
        local totalD=bm.delta+(bm.nwSecret or 0)
        if totalD>0 then
          local rF=VLForecast.rollDetailed(pBase,advanceSeed(s,totalD),st.secretSocieties,player,st.speed)
          if rF and not certainByReward[rF.id] then
            local secNote=(bm.nwSecret and bm.nwSecret>0) and "；含结社判定" or ""
            addPlan(fogByReward,rF.id,{
              tag="黑盒预演 · 探索事件+"..totalD,shortTag="黑盒+"..totalD,
              step1="1. 派 "..name(bm.actor).." "..moveTxt.." 到 "..xy(bm.p).."（零破雾黑盒预演：触发探索事件 RNG+"..totalD..secNote.."）",
              step2="2. 确认顶部刷新为「"..rF.detail.."」后，再让 "..name(who).." "..nextEnter.." 进村 "..xy(target)..enterSuffix,
              p=bm.p,code="BB@"..bm.actorId.."@"..bm.p:GetIndex().."@"..totalD,res=rF,k=totalD
            })
          elseif rF then
            local secNote=(bm.nwSecret and bm.nwSecret>0) and "；含结社判定" or ""
            addDetailVariant({
              tag="黑盒预演 · 探索事件+"..totalD,shortTag="黑盒+"..totalD,
              step1="1. 派 "..name(bm.actor).." "..moveTxt.." 到 "..xy(bm.p).."（零破雾黑盒预演：触发探索事件 RNG+"..totalD..secNote.."）",
              step2="2. 确认顶部刷新为「"..rF.detail.."」后，再让 "..name(who).." "..nextEnter.." 进村 "..xy(target)..enterSuffix,
              p=bm.p,code="BB@"..bm.actorId.."@"..bm.p:GetIndex().."@"..totalD,res=rF,k=totalD
            })
          end
        end
      else
        -- Unmet City-State contact triggers quest roll (+2 common, +1 occasional) and opens Diplomacy pool if closed.
        local stCS=cloneState(st,{hasMetCityState=true})
        local pCS=VLForecast.poolForState(stCS)
        for _,perCS in ipairs({2,1}) do
          local totalD=bm.delta+(bm.nwSecret or 0)+bm.csCount*perCS
          local rCS=VLForecast.rollDetailed(pCS,advanceSeed(s,totalD),stCS.secretSocieties,player,stCS.speed)
          if rCS and not certainByReward[rCS.id] then
            local dipNote=(not st.hasMetCityState) and "且解锁外交池" or ""
            addPlan(fogByReward,rCS.id,{
              tag="黑盒预演 · 外交接触+"..totalD,shortTag="黑盒外交+"..totalD,
              step1="1. 派 "..name(bm.actor).." "..moveTxt.." 到 "..xy(bm.p).."（零破雾黑盒预演：触发外交接触 RNG+"..totalD..dipNote.."）",
              step2="2. 确认顶部刷新为「"..rCS.detail.."」后，再让 "..name(who).." "..nextEnter.." 进村 "..xy(target)..enterSuffix,
              p=bm.p,code="BBCS@"..bm.actorId.."@"..bm.p:GetIndex().."@"..totalD,res=rCS,k=totalD
            })
          end
        end
      end
    end
  elseif #fogList>0 then
    -- Legacy fallback when engine map-event APIs are unavailable.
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

  return certainByReward,fogByReward,detailVariants
end

  -- Build Page 2 (Possible via Unit Movement: black-box fog events, combat combos, detail variants, picker self-attacks, or hurt toggle).
  local function buildPossibleList(player,id,s,st,directRes,certainByReward,fogByReward,fogList,allCand,useBlackBox,hasMovableTrials,detailVariants,combatCtx)
    local out={}
    if not directRes then return out end
    local added,addedDetail={},{}
    for _,rid in ipairs(allCand) do
      if rid~=directRes.id and fogByReward[rid] and not certainByReward[rid] then
        local p0=fogByReward[rid][1]
        p0.rewardLabel=p0.res.detail
        p0.tag="可能 · "..p0.shortTag
        out[#out+1]=p0
        added[rid]=true
        if p0.res and p0.res.detail then addedDetail[p0.res.detail]=true end
      end
    end
    -- Include same-subtype detail variants (e.g., Eureka A -> Eureka B via combat or exploration).
    if detailVariants then
      local dKeys={}
      for dt in pairs(detailVariants) do dKeys[#dKeys+1]=dt end
      table.sort(dKeys)
      for _,dt in ipairs(dKeys) do
        if dt~=directRes.detail and not addedDetail[dt] then
          local p0=detailVariants[dt]
          p0.rewardLabel=p0.res.detail
          p0.tag="可能 · 同类换项·"..(p0.shortTag or "变体")
          out[#out+1]=p0
          addedDetail[dt]=true
        end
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
      if rFlip.detail then addedDetail[rFlip.detail]=true end
    end
    -- Include picker `who`'s own attacks when reachableCount < 2 (changes seed immediately for next turn / another unit).
    local meleeCost,rangedCost=getCombatRngCosts()
    local meta=who and choiceMeta[who:GetID()] or {reachable=true,dist=1}
    local function pushSelfCombat(list,isMelee)
      local baseCost=isMelee and meleeCost or rangedCost
      for _,t in ipairs(list or {}) do
        local evD=#(t.moveEvents or {})
        local totalCost=baseCost+evD
        local rSelf=VLForecast.rollDetailed(VLForecast.poolForState(st),advanceSeed(s,totalCost),st.secretSocieties,player,st.speed)
        if rSelf and (rSelf.id~=directRes.id or (rSelf.detail and rSelf.detail~=directRes.detail)) then
          local dup
          if rSelf.id==directRes.id then
            dup=(addedDetail[rSelf.detail] and true or false)
          else
            dup=(added[rSelf.id] and true or false)
          end
          if not dup then
            local isMoveAtk=(t.moveSteps and #t.moveSteps>0)
            local evNote=evD>0 and ("；途中探索+"..evD) or ""
            local s1
            if isMelee then
              s1=isMoveAtk
                and ("1. "..name(who)..formatStepByStep(t.moveSteps).."到"..xy(t.stagePlot).."再向"..t.dir.."1格近战攻击（RNG+"..totalCost..evNote.."）")
                or ("1. "..name(who).."向"..t.dir.."1格近战攻击（RNG+"..totalCost.."）")
            else
              local tgtHint=t.targetPlot and xy(t.targetPlot) or ""
              s1=isMoveAtk
                and ("1. "..name(who)..formatStepByStep(t.moveSteps).."到"..xy(t.stagePlot).."再远程攻击"..tgtHint.."（RNG+"..totalCost..evNote.."）")
                or ("1. "..name(who).."远程攻击"..tgtHint.."敌方单位（RNG+"..totalCost.."）")
            end
            local s2=meta.reachable
              and ("2. 注意：本单位攻击将放弃本回合直接进村，但会把种子推进为「"..rSelf.detail.."」（供下回合或后续单位刷新核对）")
              or ("2. 当前单位本回合原本无法进村；攻击后将推进种子，请确认顶部刷新为「"..rSelf.detail.."」（下回合或换可达单位进村）")
            local stTag=(isMelee and "本单位近战+" or "本单位远程+")..totalCost
            out[#out+1]={
              tag="可能 · "..stTag,
              shortTag=stTag,
              rewardLabel=rSelf.detail,
              step1=s1,
              step2=s2,
              p=isMoveAtk and t.stagePlot or t.p,
              code="SELF_ATK@"..(isMelee and "M" or "R").."@"..who:GetID().."@"..totalCost,
              res=rSelf
            }
            if rSelf.id==directRes.id then
              if rSelf.detail then addedDetail[rSelf.detail]=true end
            else
              added[rSelf.id]=true
              if rSelf.detail then addedDetail[rSelf.detail]=true end
            end
            break
          end
        end
      end
    end
    if combatCtx then
      pushSelfCombat(combatCtx.selfMelee,true)
      pushSelfCombat(combatCtx.selfRanged,false)
    end
    -- If no distinct reward appeared, check whether any combat action still exists before claiming RNG+0.
    if #out==0 then
      local atkNames,firstPlot,hasAtk={},nil,false
      local seenAtkName={}
      local function collectAtk(list,labelFn,plotFn)
        for _,t in ipairs(list or {}) do
          hasAtk=true
          if not firstPlot then firstPlot=plotFn(t) end
          local nm=labelFn(t)
          if nm and not seenAtkName[nm] and #atkNames<3 then
            seenAtkName[nm]=true
            atkNames[#atkNames+1]=nm
          end
        end
      end
      if combatCtx then
        collectAtk(combatCtx.melee,function(t) return shortName(t.actor).."近战+"..meleeCost end,function(t) return t.stagePlot or t.p end)
        collectAtk(combatCtx.ranged,function(t) return shortName(t.actor).."远程+"..rangedCost end,function(t) return t.stagePlot or t.p end)
        collectAtk(combatCtx.cityRanged,function(t) return (t.cityName or "城防").."+"..rangedCost end,function(t) return t.p end)
        collectAtk(combatCtx.selfMelee,function(t) return shortName(t.actor).."近战+"..meleeCost end,function(t) return t.stagePlot or t.p end)
        collectAtk(combatCtx.selfRanged,function(t) return shortName(t.actor).."远程+"..rangedCost end,function(t) return t.stagePlot or t.p end)
      end
      if hasAtk then
        local whoTxt=table.concat(atkNames,"、")
        out[#out+1]={
          tag="战斗会改种子（当前偏移同奖）",
          rewardLabel=directRes.detail,
          step1="检测到可执行攻击（"..whoTxt.."）；按当前名义偏移推算仍为「"..directRes.detail.."」，但攻击仍会推进随机数并影响后续可能",
          step2="若战斗涉及击杀/清营/结社等额外掷骰，实际结果仍可能改变，请攻击后查看顶部刷新",
          p=firstPlot or target,
          code="POSS_COMBAT_SAME@"..directRes.id,
          res=directRes
        }
        return out
      end
      local fg=fogList[1]
      local emptyMsg
      if useBlackBox then
        emptyMsg=hasMovableTrials
          and "零破雾黑盒扫描完毕：本回合所有安全可达探路步均不会触发新事件（RNG+0），无需浪费行动力"
          or "本回合暂无剩余行动力可探路单位（下回合恢复行动力后自动黑盒扫描）"
      else
        emptyMsg=fg and ("已有探路单位 "..name(fg.actor).."，但近程事件(+1~+6)内未出现新奖励")
          or "本回合无其他可探雾/战斗的单位（普通可见平地走位消耗 0 RNG）"
      end
      out[#out+1]={
        tag="无额外可能",
        rewardLabel=directRes.detail,
        step1=emptyMsg,
        step2="建议直接按第 1 页方案进村，或点击「下一回合」刷新随机数",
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
  local all,fogTrials,signature,otherHuts={}, {}, {}, {}
  local settlers={}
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
    if kind(u)=="UNIT_SETTLER" and moves>0 and dist>=2 then
      local okF,canF=pcall(function()
        return UnitOperationTypes and UnitOperationTypes.FOUND_CITY
          and UnitManager.CanStartOperation and UnitManager.CanStartOperation(u,UnitOperationTypes.FOUND_CITY)
      end)
      if okF and canF then settlers[#settlers+1]=u end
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
            if p then
              if visible(p,id) then
                if hut(p,id) then
                  otherHuts[#otherHuts+1]={actor=u,p=p}
                elseif next(Units.GetUnitsInPlot(p) or {})==nil then
                  local rec={actor=u,p=p,code=u:GetID().."@"..k}
                  all[#all+1]=rec
                  fogTrials[#fogTrials+1]=rec
                end
              elseif next(Units.GetUnitsInPlot(p) or {})==nil then
                fogTrials[#fogTrials+1]={actor=u,p=p,code=u:GetID().."@"..k}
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

  if not panelDragBound then setupPanelDrag() end
  applyPanelPos()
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
      recordDirectPreview(target,id,s,who,res)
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

  local certainByReward,fogByReward,detailVariants,fogList,blackBoxMoves,allCand={},{},{},{},{},{}
  local combatCtx=nil
  local useBlackBox=hasBlackBoxApi()
  page1DirectRes=directRes
  page1Summary,page2Summary="",""
  if directRes then
    local extraNote=book.D and (" · 同档 "..book.D) or ""
    Controls.Direct:SetText("直接进村 → "..directRes.detail..extraNote)
    Controls.Status:SetText("RNG "..tostring(s).." (偏"..tostring(delta or "-")..") | "..VLForecast.stateSummary(st).." | "..historyCoverage())
    setCard1Icon(directRes)

    local trialsByActor={}
    for _,ft in ipairs(fogTrials) do
      local fid=ft.actor:GetID()
      trialsByActor[fid]=trialsByActor[fid] or {}
      local list=trialsByActor[fid]
      list[#list+1]=ft.p
    end
    local reachableCount=0
    for _,cu in ipairs(choices) do
      local cm=choiceMeta[cu:GetID()]
      if cm and cm.reachable then reachableCount=reachableCount+1 end
    end
    local bbCtx=useBlackBox and buildBlackBoxContext(id) or nil
    local meleeTargets,rangedTargets=scanCombatOptions(player,id,who:GetID(),{
      allowWho=(reachableCount>=2),
      targetPlot=target,
      trialsByActor=trialsByActor,
      useBlackBox=useBlackBox,
      bbCtx=bbCtx,
      st=st
    })
    local selfMelee,selfRanged={},{}
    if reachableCount<2 then
      selfMelee,selfRanged=scanCombatOptions(player,id,nil,{
        onlyActorId=who:GetID(),
        targetPlot=target,
        trialsByActor=trialsByActor,
        useBlackBox=useBlackBox,
        bbCtx=bbCtx,
        st=st
      })
    end
    local cityRangedTargets=scanCityCombatOptions(player,id)
    combatCtx={melee=meleeTargets,ranged=rangedTargets,cityRanged=cityRangedTargets,selfMelee=selfMelee,selfRanged=selfRanged}
    fogList=scanFogMoves(id,all)
    if useBlackBox then
      blackBoxMoves=scanBlackBoxFogMoves(player,id,fogTrials,st)
    end
    certainByReward,fogByReward,detailVariants=solveThisTurn(player,id,s,st,directRes,usableOtherHuts,meleeTargets,rangedTargets,settlers,fogList,blackBoxMoves,useBlackBox,cityRangedTargets,{melee=selfMelee,ranged=selfRanged})
    allCand=VLForecast.candidateRewards(st,{canFound=(#settlers>0),canToggleHurt=true,canMeetCS=(not st.hasMetCityState)})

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
  page2Rows=buildPossibleList(player,id,s,st,directRes,certainByReward,fogByReward,fogList,allCand,useBlackBox,#fogTrials>0,detailVariants,combatCtx)
  if directRes then
    local p2Parts={}
    for _,pr in ipairs(page2Rows) do
      if pr.res and pr.code~="POSS_NONE@"..directRes.id and pr.code~="POSS_COMBAT_SAME@"..directRes.id then
        p2Parts[#p2Parts+1]=(pr.shortTag and (pr.shortTag.." ") or "")..pr.res.short
      end
    end
    if #p2Parts>0 then
      local shown={}
      for i=1,math.min(4,#p2Parts) do shown[i]=p2Parts[i] end
      page2Summary="【2/2 移动可能 · "..#p2Parts.."种】"..table.concat(shown," | ")
    elseif page2Rows[1] and page2Rows[1].code=="POSS_COMBAT_SAME@"..directRes.id then
      page2Summary="【2/2 移动可能】检测到可攻击动作会推进随机数（名义偏移同奖，攻击后刷新）"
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
      local curTurn=Game.GetCurrentGameTurn()
      local sNow=seed()
      local pv=pIdx and lastPreview[pIdx]
      if pv and pv.turn==curTurn and sNow~=nil and pv.seed==sNow then
        local fb=prevPreview[pIdx]
        if fb and fb.turn==curTurn and fb.seed~=sNow then pv=fb end
      end
      if pIdx then
        lastPreview[pIdx]=nil
        prevPreview[pIdx]=nil
      end
      if pv and pv.turn==curTurn then
        if sNow~=nil and pv.seed==sNow then
          print(table.concat({"VL","PASSIVE_POST_SEED",tostring(pv.turn),tostring(pv.seed),tostring(sNow),tostring(pv.unit or "NA"),tostring(unit),tostring(pIdx),pv.reward,actual},"|"))
        else
          -- Direct pre-pickup preview locked before the unit stepped onto the village; still unpaired (no VL|MARK).
          print(table.concat({"VL","PASSIVE_UNPAIRED",tostring(pv.turn),tostring(pv.seed),tostring(sNow or "NA"),tostring(pv.unit or "NA"),tostring(unit),pv.reward,actual,"direct",tostring(pIdx)},"|"))
        end
      end
      local pl=pIdx and activePlanLock[pIdx]
      if pIdx then activePlanLock[pIdx]=nil end
      if pl and pl.turn==curTurn then
        print(table.concat({"VL","PLAN_OUTCOME",tostring(pl.turn),tostring(pl.baseSeed or "NA"),tostring(pv and pv.seed or "NA"),tostring(sNow or "NA"),tostring(pl.pickerUnit or "NA"),tostring(unit),tostring(pIdx),tostring(pl.planCode or "NA"),tostring(pl.expectedReward or "NA"),actual,(actual==pl.expectedReward and "hit" or "miss")},"|"))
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
addEvent("GoodyHutReward",verify)
addEvent("LocalPlayerTurnBegin",function() pending=nil lastPreview={} prevPreview={} activePlanLock={} end)
addEvent("UnitMoveComplete",function(player,unit)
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
      recordDirectPreview(p,id,s,u,res)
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
  if not alive or not Controls or not Controls.Panel then return end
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
  endPanelDrag()
  at=1 dirty=true
  if Controls and Controls.Panel and Controls.Panel.SetHide then
    Controls.Panel:SetHide(true)
  end
end
local function softRefresh()
  dirty=true
end
addEvent("LoadScreenClose",function()
  history={}
  lastPreview={}
  prevPreview={}
  activePlanLock={}
  pending=nil
  combatExtraObserved=nil
end)
addEvent("CombatVisBegin",function(kVisData)
  local id=Game and Game.GetLocalPlayer and Game.GetLocalPlayer()
  local player=id and id>=0 and Players and Players[id]
  if not (player and player.IsTurnActive and player:IsTurnActive()) then return end
  if type(kVisData)=="table" and CombatVisType and CombatVisType.ATTACKER~=nil then
    local atk=kVisData[CombatVisType.ATTACKER]
    if type(atk)=="table" and atk.player~=nil and atk.player~=id then return end
  end
  local sNow=seed()
  if last and sNow and sNow~=last then
    local d=VLMath.offset(last,sNow,8)
    if d==1 or d==2 then combatExtraObserved=0
    elseif d==4 or d==5 then combatExtraObserved=3 end
  end
end)
for _,e in ipairs({"GoodyHutReward","LocalPlayerTurnBegin","ImprovementAddedToMap","ImprovementRemovedFromMap","LoadScreenClose"}) do
  addEvent(e,invalidate)
end
for _,e in ipairs({"UnitMoveComplete","UnitSelectionChanged","CityAddedToMap","DiplomacyMeet","UnitDamageChanged","CombatVisBegin","UnitPromoted","CivicCompleted","ResearchCompleted","GreatWorkCreated","GreatWorkMoved"}) do
  addEvent(e,softRefresh)
end
pcall(function()
  Controls.LblPageBtn:SetText("移动可能 ▶")
  Controls.LblNext:SetText("下一个当前方案")
  Controls.LblLocate:SetText("定位第一步")
  Controls.LblSwitch:SetText("切换拾取者")
  Controls.LblClose:SetText("关闭")
end)
setupPanelDrag()
applyPanelPos()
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
  if not alive or not Controls or not Controls.Panel then return end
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
  if not alive then return end
  if ContextPtr.SetHide then ContextPtr:SetHide(false) end
  ContextPtr:SetUpdate(function(dt) batch.frame=true update(dt) end)
end
bind()
addEvent("LoadScreenClose",bind)
addEvent("LocalPlayerTurnBegin",bind)
local function pulse()
  if not alive or batch.phase=="done" or batch.busy then return end
  batch.busy=true
  local ok,err=pcall(update,0.5)
  batch.busy=false
  if not ok then finish("pulse_error_"..tostring(err)) end
end
local function arm()
  if not alive then return end
  local clock=Controls and Controls.RangeClock
  if not clock or not clock.RegisterEndCallback then return end
  clock:RegisterEndCallback(function()
    if not alive or batch.phase=="done" then return end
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
addEvent("LoadScreenClose",arm)
addEvent("LocalPlayerTurnBegin",arm)
addEvent("GameCoreEventPublishComplete",function()
  if not batch.frame and not batch.clockActive then pulse() end
end)
if ContextPtr and ContextPtr.SetShutdown then
  ContextPtr:SetShutdown(function()
    alive=false
    endPanelDrag()
    for _,b in ipairs(boundEvents) do
      pcall(function()
        if Events and Events[b[1]] and Events[b[1]].Remove then
          Events[b[1]].Remove(b[2])
        end
      end)
    end
    boundEvents={}
  end)
end
arm()
print("VL|UI ready|mixed1")
