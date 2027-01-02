-- Direct goody-hut reward predictor, 3rd-roll detail resolver, and target-reward planner.
-- Never calls the game's RNG; preserves GameInfo iteration order.
VLForecast = {}
local names = {
 ONE_RELIC="圣遗物", TWO_CIVIC_BOOSTS="两项鼓舞", ONE_CIVIC_BOOST="一项鼓舞",
 LARGE_GOLD="大量金币", MEDIUM_GOLD="中量金币", SMALL_GOLD="少量金币",
 LARGE_FAITH="大量信仰", MEDIUM_FAITH="中量信仰", SMALL_FAITH="少量信仰",
 GRANT_SCOUT="侦察兵", GRANT_EXPERIENCE="经验", HEAL="治疗", GRANT_UPGRADE="升级",
 ONE_TECH="一项科技", TWO_TECH_BOOSTS="两项尤里卡", ONE_TECH_BOOST="一项尤里卡",
 ADD_POP="人口", GRANT_BUILDER="建造者", GRANT_TRADER="商人", GRANT_SETTLER="开拓者",
 GOVERNOR_TITLE="总督头衔", ENVOY="使者", FAVOR="外交支持", RESOURCES="战略资源"
}
local groupNames = {
 GOODYHUT_CULTURE="文化", GOODYHUT_GOLD="金币", GOODYHUT_FAITH="信仰",
 GOODYHUT_MILITARY="军事", GOODYHUT_SCIENCE="科技", GOODYHUT_SURVIVORS="幸存者",
 GOODYHUT_DIPLOMACY="外交"
}
-- Player-value priority order for the target-reward selector.
VLForecast.PRIORITY = {
 "GOODYHUT_ONE_RELIC",
 "GOODYHUT_GRANT_BUILDER",
 "GOODYHUT_ADD_POP",
 "GOODYHUT_GOVERNOR_TITLE",
 "GOODYHUT_ONE_TECH",
 "GOODYHUT_GRANT_TRADER",
 "GOODYHUT_TWO_TECH_BOOSTS",
 "GOODYHUT_TWO_CIVIC_BOOSTS",
 "GOODYHUT_ENVOY",
 "GOODYHUT_GRANT_SCOUT",
 "GOODYHUT_ONE_TECH_BOOST",
 "GOODYHUT_ONE_CIVIC_BOOST",
 "GOODYHUT_RESOURCES",
 "GOODYHUT_LARGE_FAITH",
 "GOODYHUT_MEDIUM_FAITH",
 "GOODYHUT_SMALL_FAITH",
 "GOODYHUT_LARGE_GOLD",
 "GOODYHUT_MEDIUM_GOLD",
 "GOODYHUT_SMALL_GOLD",
 "GOODYHUT_FAVOR",
 "GOODYHUT_GRANT_EXPERIENCE",
 "GOODYHUT_HEAL"
}
local priorityRank = {}
for i,id in ipairs(VLForecast.PRIORITY) do priorityRank[id]=i end

local function yes(v) return v==true or v==1 or v=="true" or v=="1" end
local function copyHistory(h)
  local out={}
  if type(h)=="table" then for k,v in pairs(h) do out[k]=v end end
  return out
end
local function lookup(key,fallback)
  if key and Locale and Locale.Lookup then
    local ok,txt=pcall(Locale.Lookup,key)
    if ok and type(txt)=="string" and txt~="" then return txt end
  end
  return fallback or tostring(key or "")
end

function VLForecast.label(id)
  if not id then return "未知" end
  local short=tostring(id):gsub("^GOODYHUT_","")
  return names[short] or short
end
function VLForecast.groupLabel(g)
  if not g then return "" end
  return groupNames[g] or tostring(g):gsub("^GOODYHUT_","")
end
function VLForecast.extraCalls(id,secretSocieties)
  local n=0
  -- Live-confirmed: GOODYHUT_ADD_POP is 0 extra RNG (both 1-city and 2-city);
  -- GOODYHUT_ONE_TECH is +1 extra RNG (Choosing random tech to grant based on era).
  if id=="GOODYHUT_ONE_TECH_BOOST" or id=="GOODYHUT_ONE_CIVIC_BOOST"
    or id=="GOODYHUT_ONE_RELIC" or id=="GOODYHUT_ONE_TECH" then
    n=1
  elseif id=="GOODYHUT_TWO_TECH_BOOSTS" or id=="GOODYHUT_TWO_CIVIC_BOOSTS" then
    n=2
  end
  if secretSocieties then n=n+1 end
  return n
end

local function advance(s,k)
  for _=1,(k or 0) do s=VLMath.step(s) end
  return s
end

local function detectRelicSlot(player,hasCity)
  if not hasCity then return false end
  local ok,found=pcall(function()
    local cities=player and player.GetCities and player:GetCities()
    if not cities or not cities.Members or not GameInfo or not GameInfo.Buildings then return nil end
    local validSlots={}
    if GameInfo.GreatWork_ValidSubTypes then
      for row in GameInfo.GreatWork_ValidSubTypes() do
        if row.GreatWorkObjectType=="GREATWORKOBJECT_RELIC" then
          validSlots[row.GreatWorkSlotType]=true
        end
      end
    end
    if not next(validSlots) then
      validSlots.GREATWORKSLOT_RELIC=true
      validSlots.GREATWORKSLOT_PALACE=true
    end
    local checked=false
    for _,city in cities:Members() do
      local bldgs=city and city.GetBuildings and city:GetBuildings()
      if bldgs and bldgs.GetNumGreatWorkSlots and bldgs.GetGreatWorkInSlot and bldgs.GetGreatWorkSlotType then
        checked=true
        for b in GameInfo.Buildings() do
          if bldgs:HasBuilding(b.Index) then
            local count=bldgs:GetNumGreatWorkSlots(b.Index) or 0
            for slot=0,count-1 do
              if bldgs:GetGreatWorkInSlot(b.Index,slot)==-1 then
                local st=bldgs:GetGreatWorkSlotType(b.Index,slot)
                local info=GameInfo.GreatWorkSlotTypes and GameInfo.GreatWorkSlotTypes[st]
                if info and validSlots[info.GreatWorkSlotType] then return true end
              end
            end
          end
        end
      end
    end
    if checked then return false end
    return nil
  end)
  if ok and found~=nil then return found end
  return hasCity
end

local function detectTradeSlot(player,hasCity)
  if not hasCity then return false end
  local ok,found=pcall(function()
    local trade=player and player.GetTrade and player:GetTrade()
    if not trade or not trade.GetOutgoingRouteCapacity or not trade.GetNumOutgoingRoutes then return nil end
    local cap=trade:GetOutgoingRouteCapacity() or 0
    if cap<=0 then return false end
    local active=trade:GetNumOutgoingRoutes() or 0
    -- Live-verified in Map2-info-clans-mono (T208, cap=1, active=0, traders=1..3 -> m=100 & 2x GRANT_TRADER):
    -- Civ 6 checks active outgoing routes < capacity, NOT idle UNIT_TRADER count!
    return active<cap
  end)
  if ok and found~=nil then return found end
  return false
end

local function detectMetCityState(player)
  local ok,found=pcall(function()
    if not PlayerManager then return nil end
    local dip=player and player.GetDiplomacy and player:GetDiplomacy()
    local localId=player and player.GetID and player:GetID() or (Game and Game.GetLocalPlayer and Game.GetLocalPlayer())
    if PlayerManager.GetAliveMinors then
      for _,minor in ipairs(PlayerManager.GetAliveMinors()) do
        local minorId=minor and minor.GetID and minor:GetID()
        local inf=minor and minor.GetInfluence and minor:GetInfluence()
        -- Only real City-States can receive influence (excludes Barbarians and Free Cities).
        if minorId and minorId~=localId and inf and inf.CanReceiveInfluence and inf:CanReceiveInfluence() then
          if not dip or not dip.HasMet or dip:HasMet(minorId) then
            return true
          end
        end
      end
      return false
    end
    if PlayerManager.GetAliveMinorsCount and PlayerManager.GetAliveMinorsCount()==0 then
      return false
    end
    return nil
  end)
  if ok and found~=nil then return found end
  return false
end

local function detectStrategicResource(player)
  local ok,found=pcall(function()
    local resMgr=player and player.GetResources and player:GetResources()
    if not resMgr or not resMgr.IsResourceVisible or not GameInfo or not GameInfo.Resources then return nil end
    for r in GameInfo.Resources() do
      if r.ResourceClassType=="RESOURCECLASS_STRATEGIC" and r.Hash and resMgr:IsResourceVisible(r.Hash) then
        return true
      end
    end
    return false
  end)
  if ok and found~=nil then return found end
  return false
end

local function detectTechCivic(player)
  local techBoost,civicBoost,freeTech=true,true,true
  local techBoostSet,civicBoostSet={},{}
  pcall(function()
    if GameInfo and GameInfo.Boosts then
      for b in GameInfo.Boosts() do
        if b.TechnologyType then techBoostSet[b.TechnologyType]=true end
        if b.CivicType then civicBoostSet[b.CivicType]=true end
      end
    end
  end)
  local hasTechBoostTable=next(techBoostSet)~=nil
  local hasCivicBoostTable=next(civicBoostSet)~=nil
  pcall(function()
    local techs=player and player.GetTechs and player:GetTechs()
    if techs and techs.HasTech and techs.HasBoostBeenTriggered and GameInfo and GameInfo.Technologies then
      local anyFree,anyBoost=false,false
      for t in GameInfo.Technologies() do
        if not techs:HasTech(t.Index) then
          if not yes(t.Repeatable) and (not techs.CanResearch or techs:CanResearch(t.Index)) then anyFree=true end
          local inBoosts
          if hasTechBoostTable then inBoosts=(techBoostSet[t.TechnologyType]==true)
          else inBoosts=(not techs.CanTriggerBoost or techs:CanTriggerBoost(t.Index)) end
          if inBoosts and not techs:HasBoostBeenTriggered(t.Index) then
            anyBoost=true
          end
        end
      end
      freeTech=anyFree
      techBoost=anyBoost
    end
  end)
  pcall(function()
    local cult=player and player.GetCulture and player:GetCulture()
    if cult and cult.HasCivic and cult.HasBoostBeenTriggered and GameInfo and GameInfo.Civics then
      local anyBoost=false
      for c in GameInfo.Civics() do
        local inBoosts
        if hasCivicBoostTable then inBoosts=(civicBoostSet[c.CivicType]==true)
        else inBoosts=(not cult.CanTriggerBoost or cult:CanTriggerBoost(c.Index)) end
        if inBoosts and not cult:HasCivic(c.Index) and not cult:HasBoostBeenTriggered(c.Index) then
          anyBoost=true
          break
        end
      end
      civicBoost=anyBoost
    end
  end)
  return techBoost,civicBoost,freeTech
end

local function detectCanXP(unit)
  if not unit then return false end
  local ok,res=pcall(function()
    local idx=unit.GetUnitType and unit:GetUnitType() or (unit.GetType and unit:GetType())
    local info=idx and GameInfo and GameInfo.Units and GameInfo.Units[idx]
    if info and (info.Combat~=nil or info.RangedCombat~=nil or info.Bombard~=nil or info.AntiAirCombat~=nil) then
      local isCombat=(info.Combat or 0)>0 or (info.RangedCombat or 0)>0 or (info.Bombard or 0)>0 or (info.AntiAirCombat or 0)>0
      if not isCombat then return false end
    end
    local exp=unit.GetExperience and unit:GetExperience()
    if exp and exp.GetExperiencePoints and exp.GetExperienceForNextLevel then
      local xp=exp:GetExperiencePoints()
      local nextXp=exp:GetExperienceForNextLevel()
      if type(xp)=="number" and type(nextXp)=="number" and (nextXp<=0 or xp>=nextXp) then
        return false
      end
    end
    return true
  end)
  if ok and res~=nil then return res end
  return true
end

-- UI-side Secret Societies diagnostic: returns enabled, member, voidAware (true/false/nil), err.
-- Conservative rule: when Secret Societies is enabled and voidAware is NOT explicitly true (including nil/error),
-- still assumes +1 discovery roll instead of assuming 0 RNG.
function VLForecast.inspectSociety(player)
  local enabled=false
  pcall(function()
    if GameConfiguration and GameConfiguration.GetValue then
      enabled=yes(GameConfiguration.GetValue("GAMEMODE_SECRETSOCIETIES"))
    end
  end)
  if not enabled then
    return {enabled=false,member="NONE",voidAware=nil,err="ok"}
  end
  local member,voidAware,errStr="NONE",nil,"ok"
  local ok,err=pcall(function()
    local gov=player and player.GetGovernors and player:GetGovernors()
    if not gov then errStr="no_governors" return end
    if gov.GetSecretSociety then
      local m=gov:GetSecretSociety()
      if m and m~=-1 then
        local row=GameInfo and GameInfo.SecretSocieties and GameInfo.SecretSocieties[m]
        member=(row and row.SecretSocietyType) or tostring(m)
      end
    end
    if not gov.IsAwareOfSecretSociety then errStr="no_IsAwareOfSecretSociety" return end
    local void=GameInfo and GameInfo.SecretSocieties and GameInfo.SecretSocieties["SECRETSOCIETY_VOIDSINGERS"]
    if not void then errStr="no_voidsingers_row" return end
    local key=void.Hash or void.Index
    if key==nil then errStr="no_voidsingers_key" return end
    voidAware=gov:IsAwareOfSecretSociety(key) and true or false
  end)
  if not ok then errStr=tostring(err) end
  return {enabled=true,member=member,voidAware=voidAware,err=errStr}
end

local function detectSecretSocieties(player)
  local info=VLForecast.inspectSociety(player)
  if not info.enabled then return false end
  -- Only drop +1 discovery roll when UI API explicitly confirms Voidsingers is already discovered.
  if info.voidAware==true then return false end
  return true
end

function VLForecast.inspect(player,unit,opts)
  opts=opts or {}
  local turn=opts.turn or (Game and Game.GetCurrentGameTurn and Game.GetCurrentGameTurn()) or 1
  local speed=opts.speed
  if speed==nil then
    pcall(function()
      speed=GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()].CostMultiplier
    end)
  end
  local hasCity=opts.hasCity
  if hasCity==nil then
    local ok,c=pcall(function() return player:GetCities():GetCount()>0 end)
    hasCity=ok and c or false
  end
  local hurt=opts.hurt
  if hurt==nil then
    local ok,d=pcall(function() return unit and unit.GetDamage and unit:GetDamage()>0 or false end)
    hurt=ok and d or false
  end
  local hasUnit=opts.hasUnit
  if hasUnit==nil then hasUnit=(unit~=nil) end
  local canXP=opts.canXP
  if canXP==nil then canXP=detectCanXP(unit) end
  local hasRelicSlot=opts.hasRelicSlot
  if hasRelicSlot==nil then hasRelicSlot=detectRelicSlot(player,hasCity) end
  local hasTradeSlot=opts.hasTradeSlot
  if hasTradeSlot==nil then hasTradeSlot=detectTradeSlot(player,hasCity) end
  local hasMetCityState=opts.hasMetCityState
  if hasMetCityState==nil then
    if opts.noMinors then hasMetCityState=false
    else hasMetCityState=detectMetCityState(player) end
  end
  local hasStrategicResource=opts.hasStrategicResource
  if hasStrategicResource==nil then hasStrategicResource=detectStrategicResource(player) end
  local tb,cb,ft=detectTechCivic(player)
  local hasTechBoost=tb
  if opts.hasTechBoost~=nil then hasTechBoost=opts.hasTechBoost end
  local hasCivicBoost=cb
  if opts.hasCivicBoost~=nil then hasCivicBoost=opts.hasCivicBoost end
  local hasFreeTech=ft
  if opts.hasFreeTech~=nil then hasFreeTech=opts.hasFreeTech end
  local secretSocieties
  if opts.secretSocieties~=nil then secretSocieties=opts.secretSocieties else secretSocieties=detectSecretSocieties(player) end
  return {
    turn=turn,
    speed=speed,
    hasCity=hasCity,
    hurt=hurt,
    hasUnit=hasUnit,
    canXP=canXP,
    hasRelicSlot=hasRelicSlot,
    hasTradeSlot=hasTradeSlot,
    hasMetCityState=hasMetCityState,
    hasStrategicResource=hasStrategicResource,
    hasTechBoost=hasTechBoost,
    hasCivicBoost=hasCivicBoost,
    hasFreeTech=hasFreeTech,
    secretSocieties=secretSocieties,
    history=copyHistory(opts.history)
  }
end

local function loadXP2Flags()
  local map={}
  pcall(function()
    if GameInfo and GameInfo.GoodyHutSubTypes_XP2 then
      for row in GameInfo.GoodyHutSubTypes_XP2() do
        map[row.SubTypeGoodyHut]={
          CityState=yes(row.CityState),
          StrategicResources=yes(row.StrategicResources)
        }
      end
    end
  end)
  return map
end

function VLForecast.poolForState(st)
  local pool,byKey={weight=0},{}
  local xp2=loadXP2Flags()
  for g in GameInfo.GoodyHuts() do
    if g.ImprovementType=="IMPROVEMENT_GOODY_HUT" and g.Weight>0 then
      local group={key=g.GoodyHutType,weight=g.Weight,total=0}
      pool[#pool+1]=group
      byKey[g.GoodyHutType]=group
    end
  end
  local turn=st.turn or 1
  local speed=st.speed
  for r in GameInfo.GoodyHutSubTypes() do
    local group=byKey[r.GoodyHut]
    local id=r.SubTypeGoodyHut
    local x2=xp2[id]
    local reqCS=(x2 and x2.CityState) or id=="GOODYHUT_ENVOY"
    local reqRes=(x2 and x2.StrategicResources) or id=="GOODYHUT_RESOURCES"
    local reqTechBoost=(id=="GOODYHUT_ONE_TECH_BOOST" or id=="GOODYHUT_TWO_TECH_BOOSTS")
    local reqCivicBoost=(id=="GOODYHUT_ONE_CIVIC_BOOST" or id=="GOODYHUT_TWO_CIVIC_BOOSTS")
    local reqFreeTech=(id=="GOODYHUT_ONE_TECH")
    local ok=group and r.Weight>0
      and turn>=math.floor((r.Turn or 0)*(speed or 100)/100)
      and (st.hasCity or not yes(r.MinOneCity))
      and (st.hasUnit~=false or not yes(r.RequiresUnit))
      and (st.hurt or (r.Heal or 0)==0)
      and (st.canXP~=false or not yes(r.Experience))
      and (st.hasRelicSlot~=false or not yes(r.Relic))
      and (st.hasTradeSlot==true or not yes(r.Trader))
      and (st.hasMetCityState~=false or not reqCS)
      and (st.hasStrategicResource==true or not reqRes)
      and (st.hasTechBoost~=false or not reqTechBoost)
      and (st.hasCivicBoost~=false or not reqCivicBoost)
      and (st.hasFreeTech~=false or not reqFreeTech)
    if ok then
      group.total=group.total+r.Weight
      group[#group+1]={id=id,limit=group.total,weight=r.Weight}
    end
  end
  for _,g in ipairs(pool) do
    local visits=st.history and st.history[g.key] or 0
    local base=g.weight*(speed and (g.total>0 and 8 or 0) or g.total)
    g.effective=base>0 and math.max(1,math.floor(base/(2^visits)+0.5)) or 0
    pool.weight=pool.weight+g.effective
    g.limit=pool.weight
  end
  return pool
end

-- Legacy signature kept for existing tests and compatibility.
function VLForecast.pool(turn,hasCity,hurt,speed,history,noMinors)
  return VLForecast.poolForState({
    turn=turn,
    speed=speed,
    hasCity=hasCity,
    hurt=hurt,
    hasUnit=true,
    canXP=true,
    hasRelicSlot=hasCity,
    hasTradeSlot=(not speed),
    hasMetCityState=(not noMinors),
    hasStrategicResource=(not speed),
    hasTechBoost=true,
    hasCivicBoost=true,
    hasFreeTech=true,
    history=history
  })
end

local function pick(items,value)
  for _,item in ipairs(items) do if value<item.limit then return item end end
end

-- 3rd-roll exact detail resolver: tech/civic boost names, scaled gold/faith, strategic resource.
local function eraIndexMap()
  local map={}
  if GameInfo and GameInfo.Eras then
    for e in GameInfo.Eras() do map[e.EraType]=e.Index end
  end
  return map
end

local function boostableByEra(isTech,player)
  local ok,res=pcall(function()
    local eraMap=eraIndexMap()
    local curEra=0
    if player and player.GetEra then curEra=player:GetEra() or 0
    elseif Game and Game.GetEras and Game.GetEras().GetCurrentEra then curEra=Game.GetEras():GetCurrentEra() or 0 end
    local boostSet={}
    if GameInfo and GameInfo.Boosts then
      for b in GameInfo.Boosts() do
        local key=isTech and b.TechnologyType or b.CivicType
        if key then boostSet[key]=true end
      end
    end
    local mgr=isTech and (player and player.GetTechs and player:GetTechs()) or (player and player.GetCulture and player:GetCulture())
    local iter=isTech and (GameInfo and GameInfo.Technologies) or (GameInfo and GameInfo.Civics)
    if not mgr or not iter then return nil end
    local byEra={}
    local maxEra=0
    local hasBoostTable=next(boostSet)~=nil
    for row in iter() do
      local key=isTech and row.TechnologyType or row.CivicType
      local hasIt
      if isTech then hasIt=mgr:HasTech(row.Index) else hasIt=mgr:HasCivic(row.Index) end
      local boosted=mgr.HasBoostBeenTriggered and mgr:HasBoostBeenTriggered(row.Index)
      -- Civ 6 Goody Hut boost selection checks Boosts table + not owned + not boosted,
      -- NOT mgr:CanTriggerBoost() (which returns false when a boost's gameplay trigger condition
      -- like districts/buildings/units isn't unlocked yet, e.g. State Workforce on T1-T12).
      local canBoost
      if hasBoostTable then
        canBoost=(boostSet[key]==true)
      else
        canBoost=(not mgr.CanTriggerBoost or mgr:CanTriggerBoost(row.Index))
      end
      if not hasIt and not boosted and canBoost then
        local ei=eraMap[row.EraType] or 0
        if ei>maxEra then maxEra=ei end
        byEra[ei]=byEra[ei] or {}
        byEra[ei][#byEra[ei]+1]={id=key,name=lookup(row.Name,key)}
      end
    end
    return {byEra=byEra,curEra=curEra,maxEra=maxEra}
  end)
  return ok and res or nil
end

-- Civ 6 C++ (GameCore_XP2_FinalRelease.dll 0x180280fc0 & 0x180333550):
-- Goody Hut civic/tech boost finds the SINGLE strictly minimum era (minEra) that still has
-- at least one unowned & unboosted item with a Boosts row, ignoring player:GetEra(),
-- and ONLY draws from items with era == minEra (never combining 0..curEra).
local function earliestEraBucket(byEra,maxEra)
  for ei=0,maxEra do
    local bucket=byEra[ei]
    if bucket and #bucket>0 then
      local list={}
      for i,item in ipairs(bucket) do list[i]=item end
      return list
    end
  end
  return {}
end

-- Civ 6 C++ draws up to `count` items from that SINGLE minEra pool without re-scanning later eras;
-- if the minEra pool has only 1 item when `count==2`, C++ exits after 1 RNG roll.
local function pickBoostItems(isTech,count,afterSubSeed,player)
  local data=boostableByEra(isTech,player)
  if not data or not afterSubSeed then return nil,nil end
  local list=earliestEraBucket(data.byEra,data.maxEra)
  if #list==0 then return nil,nil end
  local picked={}
  local cur=afterSubSeed
  local rolls=0
  for _=1,count do
    if #list==0 then break end
    cur=VLMath.step(cur)
    rolls=rolls+1
    local idx=math.floor(math.floor(cur/65536)*#list/65536)+1
    local item=table.remove(list,idx)
    if item then picked[#picked+1]=item end
  end
  return (#picked>0 and picked or nil),rolls
end

-- Civ 6 C++ (GameCore_XP2_FinalRelease.dll 0x180333be0 & 0x1803325f0):
-- GOODYHUT_ONE_TECH collects ALL unresearched techs where PlayerTechs::CanResearch(i) is true
-- (prerequisites satisfied, across all eras), then picks 1 uniformly.
local function pickFreeTech(afterSubSeed,player)
  if not afterSubSeed then return nil end
  local ok,item=pcall(function()
    local mgr=player and player.GetTechs and player:GetTechs()
    if not mgr or not mgr.HasTech or not GameInfo or not GameInfo.Technologies then return nil end
    local list={}
    local hasCanResearch=(mgr.CanResearch~=nil)
    if hasCanResearch then
      for row in GameInfo.Technologies() do
        if not yes(row.Repeatable) and not mgr:HasTech(row.Index) and mgr:CanResearch(row.Index) then
          list[#list+1]={id=row.TechnologyType,name=lookup(row.Name,row.TechnologyType)}
        end
      end
    else
      local eraMap=eraIndexMap()
      local byEra,maxEra={},0
      for row in GameInfo.Technologies() do
        if not yes(row.Repeatable) and not mgr:HasTech(row.Index) then
          local ei=eraMap[row.EraType] or 0
          if ei>maxEra then maxEra=ei end
          byEra[ei]=byEra[ei] or {}
          byEra[ei][#byEra[ei]+1]={id=row.TechnologyType,name=lookup(row.Name,row.TechnologyType)}
        end
      end
      list=earliestEraBucket(byEra,maxEra)
    end
    if #list==0 then return nil end
    local cur=VLMath.step(afterSubSeed)
    local idx=math.floor(math.floor(cur/65536)*#list/65536)+1
    return list[idx]
  end)
  return ok and item or nil
end

local STRATEGIC_FALLBACK_RANK={
  RESOURCE_HORSES=1,RESOURCE_IRON=2,RESOURCE_NITER=3,
  RESOURCE_COAL=4,RESOURCE_OIL=5,RESOURCE_ALUMINUM=6,RESOURCE_URANIUM=7
}
local function mostAdvancedStrategic(player)
  local ok,resInfo=pcall(function()
    local resMgr=player and player.GetResources and player:GetResources()
    if not resMgr or not resMgr.IsResourceVisible or not GameInfo or not GameInfo.Resources then return nil end
    local eraMap=eraIndexMap()
    local techRank={}
    if GameInfo.Technologies then
      for t in GameInfo.Technologies() do
        local cost=tonumber(t.Cost)
        if cost and cost>0 then
          local ei=eraMap[t.EraType] or 0
          techRank[t.TechnologyType]=ei*100000+cost
        end
      end
    end
    local best,bestRank=nil,-1
    for r in GameInfo.Resources() do
      if r.ResourceClassType=="RESOURCECLASS_STRATEGIC" and r.Hash and resMgr:IsResourceVisible(r.Hash) then
        local rk=(r.PrereqTech and techRank[r.PrereqTech]) or STRATEGIC_FALLBACK_RANK[r.ResourceType] or 0
        if not best or rk>bestRank then
          bestRank=rk
          best={id=r.ResourceType,name=lookup(r.Name,r.ResourceType)}
        end
      end
    end
    return best
  end)
  return ok and resInfo or nil
end

local YIELD_AMOUNTS = {
  GOODYHUT_SMALL_GOLD={40,"金币","ICON_YIELD_GOLD_1"},
  GOODYHUT_MEDIUM_GOLD={75,"金币","ICON_YIELD_GOLD_3"},
  GOODYHUT_LARGE_GOLD={120,"金币","ICON_YIELD_GOLD_5"},
  GOODYHUT_SMALL_FAITH={20,"信仰","ICON_RELIGION"},
  GOODYHUT_MEDIUM_FAITH={60,"信仰","ICON_RELIGION"},
  GOODYHUT_LARGE_FAITH={100,"信仰","ICON_RELIGION"},
}

function VLForecast.resolveDetail(subId,afterSubSeed,player,speed)
  local base=VLForecast.label(subId)
  local sp=speed or 100
  local yInfo=YIELD_AMOUNTS[subId]
  if yInfo then
    local amt=math.floor(yInfo[1]*sp/100+0.5)
    local icons={yInfo[3]}
    if yInfo[2]=="信仰" then icons={"ICON_RELIGION","ICON_CITYSTATE_FAITH","ICON_NOTIFICATION_CAN_PURCHASE_WITH_FAITH"} end
    return base.."（+"..amt..yInfo[2].."）", yInfo[2].."+"..amt, icons, "+"..amt
  end
  if subId=="GOODYHUT_ONE_RELIC" then
    return base, base, {"ICON_GREATWORK_RELIC_1","ICON_GREATWORKOBJECT_RELIC"}, ""
  elseif subId=="GOODYHUT_GRANT_SCOUT" then
    return base, base, {"ICON_UNIT_SCOUT_PORTRAIT","ICON_UNIT_SCOUT"}, ""
  elseif subId=="GOODYHUT_GRANT_BUILDER" then
    return base, base, {"ICON_UNIT_BUILDER_PORTRAIT","ICON_UNIT_BUILDER"}, ""
  elseif subId=="GOODYHUT_GRANT_TRADER" then
    return base, base, {"ICON_UNIT_TRADER_PORTRAIT","ICON_UNIT_TRADER"}, ""
  elseif subId=="GOODYHUT_GRANT_SETTLER" then
    return base, base, {"ICON_UNIT_SETTLER_PORTRAIT","ICON_UNIT_SETTLER"}, ""
  elseif subId=="GOODYHUT_ADD_POP" then
    return "人口（+1）", base, {"ICON_CITIZEN"}, "+1"
  elseif subId=="GOODYHUT_GRANT_EXPERIENCE" then
    return "经验（+20）","经验+20", {"ICON_PROMOTION"}, "+20"
  elseif subId=="GOODYHUT_HEAL" then
    return base, base, {"ICON_UNITOPERATION_HEAL"}, ""
  elseif subId=="GOODYHUT_ENVOY" then
    return "使者（+1）", base, {"ICON_NOTIFICATION_GIVE_INFLUENCE_TOKEN","ICON_ENVOY_BONUS_SUZERAIN"}, "+1"
  elseif subId=="GOODYHUT_GOVERNOR_TITLE" then
    return "总督头衔（+1）", base, {"ICON_GOVERNOR_THE_CARDINAL","ICON_GOVERNOR_IBRAHIM","ICON_ENVOY_BONUS_SUZERAIN"}, "+1"
  elseif subId=="GOODYHUT_FAVOR" then
    return "外交支持（+20）","支持+20", {"ICON_DIPLOACTION_DIPLOMATIC_DELEGATION","ICON_POLICY_DIPLOMATIC"}, "+20"
  elseif subId=="GOODYHUT_ONE_TECH" then
    local ft=pickFreeTech(afterSubSeed,player)
    if ft then
      return base.."（"..ft.name.."）", "技:"..ft.name, {"ICON_"..ft.id,"ICON_YIELD_SCIENCE_5","ICON_YIELD_SCIENCE_1"}, "★"
    end
    return base, base, {"ICON_YIELD_SCIENCE_5","ICON_YIELD_SCIENCE_1"}, "★"
  elseif subId=="GOODYHUT_RESOURCES" then
    local amt=math.floor(20*sp/100+0.5)
    local ri=mostAdvancedStrategic(player)
    if ri then return "战略资源（+"..amt..ri.name.."）", ri.name.."+"..amt, {"ICON_"..ri.id,"ICON_RESOURCE_HORSES"}, "+"..amt end
    return "战略资源（+"..amt.."）","资源+"..amt, {"ICON_RESOURCE_HORSES"}, "+"..amt
  elseif subId=="GOODYHUT_ONE_TECH_BOOST" or subId=="GOODYHUT_TWO_TECH_BOOSTS" then
    local cnt=(subId=="GOODYHUT_TWO_TECH_BOOSTS") and 2 or 1
    local picked,rolls=pickBoostItems(true,cnt,afterSubSeed,player)
    if picked then
      local actualCnt=#picked
      local namesOnly={}
      for i,it in ipairs(picked) do namesOnly[i]=it.name end
      local joined=table.concat(namesOnly,"、")
      local detail=(cnt==2 and actualCnt==1) and (base.."（仅实得1项："..joined.."）") or (base.."（"..joined.."）")
      local short=(actualCnt>=2 and "双尤:" or "尤:")..picked[1].name
      local badge=(actualCnt>=2) and "×2" or ""
      return detail, short, {"ICON_"..picked[1].id,"ICON_YIELD_SCIENCE_1"}, badge, rolls
    end
    return base, base, {"ICON_YIELD_SCIENCE_1"}, (cnt==2 and "×2" or ""), nil
  elseif subId=="GOODYHUT_ONE_CIVIC_BOOST" or subId=="GOODYHUT_TWO_CIVIC_BOOSTS" then
    local cnt=(subId=="GOODYHUT_TWO_CIVIC_BOOSTS") and 2 or 1
    local picked,rolls=pickBoostItems(false,cnt,afterSubSeed,player)
    if picked then
      local actualCnt=#picked
      local namesOnly={}
      for i,it in ipairs(picked) do namesOnly[i]=it.name end
      local joined=table.concat(namesOnly,"、")
      local detail=(cnt==2 and actualCnt==1) and (base.."（仅实得1项："..joined.."）") or (base.."（"..joined.."）")
      local short=(actualCnt>=2 and "双鼓:" or "鼓:")..picked[1].name
      local badge=(actualCnt>=2) and "×2" or ""
      return detail, short, {"ICON_"..picked[1].id,"ICON_ENVOY_BONUS_CULTURE"}, badge, rolls
    end
    return base, base, {"ICON_ENVOY_BONUS_CULTURE"}, (cnt==2 and "×2" or ""), nil
  end
  return base, base, {}, ""
end

function VLForecast.rollDetailed(pool,stateSeed,secretSocieties,player,speed)
  if not pool or pool.weight==0 or not stateSeed then return nil end
  local a=VLMath.step(stateSeed)
  local x=math.floor(math.floor(a/65536)*pool.weight/65536)
  local group=pick(pool,x)
  if not group or group.total==0 then return nil end
  local b=VLMath.step(a)
  local y=math.floor(math.floor(b/65536)*group.total/65536)
  local sub=pick(group,y)
  if not sub then return nil end
  local extra=VLForecast.extraCalls(sub.id,secretSocieties)
  local detail,short,icons,badge,boostRolls=VLForecast.resolveDetail(sub.id,b,player,speed)
  if type(boostRolls)=="number" and boostRolls>0 and (sub.id=="GOODYHUT_TWO_TECH_BOOSTS" or sub.id=="GOODYHUT_TWO_CIVIC_BOOSTS") then
    extra=boostRolls+(secretSocieties and 1 or 0)
  end
  return {
    id=sub.id,
    label=VLForecast.label(sub.id),
    detail=detail,
    short=short,
    icons=icons,
    badge=badge,
    group=group.key,
    groupLabel=VLForecast.groupLabel(group.key),
    n=pool.weight, x=x, m=group.total, y=y,
    subSeed=b,
    extra=extra,
    calls=2+extra,
    afterSeed=advance(b,extra)
  }
end

function VLForecast.roll(pool,state)
  local r=VLForecast.rollDetailed(pool,state,false)
  if not r then return nil end
  return r.id,r.n,r.x,r.m,r.y
end

function VLForecast.scanOffsets(pool,seed,maxOffset,secretSocieties,player,speed)
  local unique,seen={},{}
  local base=VLForecast.rollDetailed(pool,seed,secretSocieties,player,speed)
  if not base then return base,unique end
  seen[base.id]=true
  local cur=seed
  for k=1,(maxOffset or 12) do
    cur=VLMath.step(cur)
    local r=VLForecast.rollDetailed(pool,cur,secretSocieties,player,speed)
    if r and not seen[r.id] then
      seen[r.id]=true
      unique[#unique+1]={offset=k,id=r.id,label=r.label,detail=r.detail,short=r.short,res=r}
    end
  end
  return base,unique
end

function VLForecast.findOffsetsForReward(pool,seed,targetId,maxOffset,secretSocieties,player,speed)
  local hits={}
  if not pool or pool.weight==0 or not seed or not targetId then return hits end
  local cur=seed
  for k=0,(maxOffset or 32) do
    local r=VLForecast.rollDetailed(pool,cur,secretSocieties,player,speed)
    if r and r.id==targetId then
      hits[#hits+1]={offset=k,res=r}
    end
    cur=VLMath.step(cur)
  end
  return hits
end

function VLForecast.candidateRewards(st,opts)
  opts=opts or {}
  local seen,list={},{}
  local function collect(state)
    local p=VLForecast.poolForState(state)
    for _,g in ipairs(p) do
      if (g.effective or 0)>0 then
        for _,item in ipairs(g) do
          if not seen[item.id] then
            seen[item.id]=true
            list[#list+1]=item.id
          end
        end
      end
    end
  end
  local function clone(base,patch)
    local t={}
    for k,v in pairs(base) do t[k]=v end
    for k,v in pairs(patch) do t[k]=v end
    return t
  end
  collect(st)
  if opts.canFound and not st.hasCity then
    collect(clone(st,{hasCity=true,hasRelicSlot=true}))
  end
  if opts.canToggleHurt then
    collect(clone(st,{hurt=not st.hurt}))
  end
  if opts.canMeetCS and not st.hasMetCityState then
    collect(clone(st,{hasMetCityState=true}))
  end
  table.sort(list,function(a,b)
    local ra=priorityRank[a] or 999
    local rb=priorityRank[b] or 999
    if ra==rb then return a<b end
    return ra<rb
  end)
  return list
end

-- A chained forecast is only modelled when the previous reward does not alter
-- the later picker's eligibility or the global candidate pool. Never invent the
-- exact remaining relic slots or boost lists after a reward.
local neutralChainRewards={
  GOODYHUT_SMALL_GOLD=true,GOODYHUT_MEDIUM_GOLD=true,GOODYHUT_LARGE_GOLD=true,
  GOODYHUT_SMALL_FAITH=true,GOODYHUT_MEDIUM_FAITH=true,GOODYHUT_LARGE_FAITH=true,
  GOODYHUT_GRANT_EXPERIENCE=true,GOODYHUT_HEAL=true
}
function VLForecast.chainEligibilityKnown(reward,secretSocieties)
  return not secretSocieties and neutralChainRewards[reward]==true
end
function VLForecast.chainHut(stateFirst,stateSecond,seed,player)
  local p1=VLForecast.poolForState(stateFirst)
  local r1=VLForecast.rollDetailed(p1,seed,stateFirst.secretSocieties,player,stateFirst.speed)
  if not r1 then return nil end
  if not VLForecast.chainEligibilityKnown(r1.id,stateFirst.secretSocieties) or stateFirst==stateSecond then return r1,nil,"refresh_required" end
  local h2=copyHistory(stateSecond.history)
  h2[r1.group]=(h2[r1.group] or 0)+1
  local s2={}
  for k,v in pairs(stateSecond) do s2[k]=v end
  s2.history=h2
  local p2=VLForecast.poolForState(s2)
  local r2=VLForecast.rollDetailed(p2,r1.afterSeed,s2.secretSocieties,player,s2.speed)
  return r1,r2
end

function VLForecast.chainTwoHuts(stateH1,stateH2,stateTarget,seed,player)
  local r1,r2=VLForecast.chainHut(stateH1,stateH2,seed,player)
  if not r1 then return nil end
  if not r2 then return r1,nil,nil,"refresh_required" end
  if not VLForecast.chainEligibilityKnown(r2.id,stateH2.secretSocieties) or stateH2==stateTarget or stateH1==stateTarget then return r1,r2,nil,"refresh_required" end
  local h3=copyHistory(stateTarget.history)
  h3[r1.group]=(h3[r1.group] or 0)+1
  h3[r2.group]=(h3[r2.group] or 0)+1
  local s3={}
  for k,v in pairs(stateTarget) do s3[k]=v end
  s3.history=h3
  local p3=VLForecast.poolForState(s3)
  local r3=VLForecast.rollDetailed(p3,r2.afterSeed,s3.secretSocieties,player,s3.speed)
  return r1,r2,r3
end

function VLForecast.stateSummary(st)
  local hTotal=0
  if st.history then for _,v in pairs(st.history) do hTotal=hTotal+v end end
  return table.concat({
    "城:"..(st.hasCity and "有" or "无"),
    "伤:"..(st.hurt and "是" or "否"),
    "遗物:"..(st.hasRelicSlot and "有" or "无"),
    "商路:"..(st.hasTradeSlot and "有" or "无"),
    "城邦:"..(st.hasMetCityState and "有" or "无"),
    "战略:"..(st.hasStrategicResource and "有" or "无"),
    "史:"..tostring(hTotal)
  }," ")
end

function VLForecast.describe(pool,state)
  local base,unique=VLForecast.scanOffsets(pool,state,12,false)
  if not base then return "缺少读数或有效规则，无法推算" end
  local change="后 12 次偏移内结果相同"
  if #unique>0 then
    local parts={}
    for i=1,math.min(3,#unique) do
      parts[#parts+1]="+"..unique[i].offset.."→"..unique[i].label
    end
    change="偏移 "..table.concat(parts," | ")
  end
  return "直接进村 → "..base.detail.."   "..base.x.."/"..base.n.."  "..base.y.."/"..base.m.."[NEWLINE]"..change.."（偏移指同步随机调用次数）"
end
