local function iter(rows)
  return function()
    local i=0
    return function() i=i+1 return rows[i] end
  end
end
GameInfo.GoodyHuts=iter({
  {GoodyHutType="A",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100},
  {GoodyHutType="B",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=50},
  {GoodyHutType="M",ImprovementType="IMPROVEMENT_METEOR_GOODY",Weight=100}
})
GameInfo.GoodyHutSubTypes=iter({
  {GoodyHut="A",SubTypeGoodyHut="GOODYHUT_SMALL_GOLD",Weight=55,MinOneCity=1},
  {GoodyHut="A",SubTypeGoodyHut="GOODYHUT_MEDIUM_GOLD",Weight=30,Turn=20,MinOneCity=true},
  {GoodyHut="B",SubTypeGoodyHut="GOODYHUT_HEAL",Weight=25,Heal=4},
  {GoodyHut="B",SubTypeGoodyHut="excluded",Weight=0},
  {GoodyHut="M",SubTypeGoodyHut="meteor",Weight=100}
})
Players[0].GetCities=function() return {GetCount=function() return 1 end} end
local old=Players[0].GetUnits
Players[0].GetUnits=function()
 local base=old()
 local nextUnit=base:Members()
 return {Members=function() return function()
   local i,u=nextUnit()
   if u then u.GetDamage=function() return 0 end end
   return i,u
 end end}
end
GameConfiguration={GetGameSpeedType=function() return 2 end}
GameInfo.GameSpeeds={[2]={CostMultiplier=67}}
visible=true
Events.LocalPlayerTurnBegin.run()
tick(1)
pin.Ask.click()
-- Direct prediction is shown immediately on opening panel!
assert(Controls.Direct.text:find("少量金币") and Controls.Forecast.text:find("/800"))
-- Toggle button switches to raw high-16-bit view and back.
Controls.Model.click()
assert(Controls.Forecast.text:find("高 16 位"))
Controls.Model.click()
assert(not Controls.Forecast.text:find("高 16 位"))

local F=VLForecast
assert(F.pool(12,true,false,67)[1].total==55)
assert(F.pool(13,true,false,67)[1].total==85)
assert(F.pool(13,true,true,67).weight==1200)
assert(F.roll(F.pool(10,false,false),10)==nil)
assert(F.pool(19,true,false).weight==5500)
local pool=F.pool(20,true,true)
assert(pool.weight==9750)
assert(F.pool(20,true,true,67,{A=2,B=1},true).weight==400)
assert(F.pool(20,true,true,67,{A=3,B=0},true).weight==500)
-- Test C++ half-up rounding & floor-1 halving across high visit counts (v=6..15).
assert(F.pool(20,true,false,67,{A=6},true).weight==13)
assert(F.pool(20,true,false,67,{A=7},true).weight==6)
assert(F.pool(20,true,false,67,{A=8},true).weight==3)
assert(F.pool(20,true,false,67,{A=9},true).weight==2)
assert(F.pool(20,true,false,67,{A=10},true).weight==1)
assert(F.pool(20,true,false,67,{A=15},true).weight==1)
assert(F.describe(pool,10):find("直接进村",1,true))
assert(F.roll(pool,nil)==nil)

-- Test live eligibility flags (Relic, Trader, CityState, StrategicResources) and chainHut.
local origSub=GameInfo.GoodyHutSubTypes
local origHuts=GameInfo.GoodyHuts
GameInfo.GoodyHuts=iter({
  {GoodyHutType="GOODYHUT_CULTURE",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100},
  {GoodyHutType="GOODYHUT_SURVIVORS",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100},
  {GoodyHutType="GOODYHUT_MILITARY",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100},
  {GoodyHutType="GOODYHUT_DIPLOMACY",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100}
})
GameInfo.GoodyHutSubTypes=iter({
  {GoodyHut="GOODYHUT_CULTURE",SubTypeGoodyHut="GOODYHUT_ONE_RELIC",Weight=15,MinOneCity=true,Relic=true},
  {GoodyHut="GOODYHUT_CULTURE",SubTypeGoodyHut="GOODYHUT_ONE_CIVIC_BOOST",Weight=55},
  {GoodyHut="GOODYHUT_SURVIVORS",SubTypeGoodyHut="GOODYHUT_ADD_POP",Weight=40,MinOneCity=true,RequiresUnit=true},
  {GoodyHut="GOODYHUT_SURVIVORS",SubTypeGoodyHut="GOODYHUT_GRANT_TRADER",Weight=25,Turn=15,MinOneCity=true,RequiresUnit=true,Trader=true},
  {GoodyHut="GOODYHUT_MILITARY",SubTypeGoodyHut="GOODYHUT_GRANT_EXPERIENCE",Weight=20,RequiresUnit=true,Experience=true},
  {GoodyHut="GOODYHUT_MILITARY",SubTypeGoodyHut="GOODYHUT_RESOURCES",Weight=20},
  {GoodyHut="GOODYHUT_MILITARY",SubTypeGoodyHut="GOODYHUT_HEAL",Weight=25,RequiresUnit=true,Heal=4},
  {GoodyHut="GOODYHUT_DIPLOMACY",SubTypeGoodyHut="GOODYHUT_ENVOY",Weight=40}
})
GameInfo.GoodyHutSubTypes_XP2=iter({
  {SubTypeGoodyHut="GOODYHUT_ENVOY",CityState=true},
  {SubTypeGoodyHut="GOODYHUT_RESOURCES",StrategicResources=true}
})
local stFull={turn=20,speed=100,hasCity=true,hurt=true,hasUnit=true,canXP=true,hasRelicSlot=true,hasTradeSlot=true,hasMetCityState=true,hasStrategicResource=true,history={}}
local pFull=F.poolForState(stFull)
assert(pFull.weight==3200)
assert(pFull[1].total==70) -- 15 relic + 55 civic
assert(pFull[2].total==65) -- 40 pop + 25 trader
assert(pFull[3].total==65) -- 20 xp + 20 res + 25 heal
assert(pFull[4].total==40) -- 40 envoy
local stRestricted={turn=20,speed=100,hasCity=true,hurt=false,hasUnit=true,canXP=true,hasRelicSlot=false,hasTradeSlot=false,hasMetCityState=false,hasStrategicResource=false,history={}}
local pRest=F.poolForState(stRestricted)
assert(pRest.weight==2400) -- Diplomacy excluded because no CityState met
assert(pRest[1].total==55) -- Relic excluded
assert(pRest[2].total==40) -- Trader excluded
assert(pRest[3].total==20) -- Heal & Resources excluded

-- Test pending-promotion exclusion via detectCanXP(unit).
local mockExpPending={
  GetUnitType=function() return 1 end,
  GetDamage=function() return 0 end,
  GetExperience=function() return {GetExperiencePoints=function() return 20 end,GetExperienceForNextLevel=function() return 15 end} end
}
local mockExpFresh={
  GetUnitType=function() return 1 end,
  GetDamage=function() return 0 end,
  GetExperience=function() return {GetExperiencePoints=function() return 0 end,GetExperienceForNextLevel=function() return 15 end} end
}
GameInfo.Units={[1]={Combat=10}}
local stPending=F.inspect(Players[0],mockExpPending,{turn=20,speed=100,hasCity=true,hasRelicSlot=false,hasTradeSlot=false,hasMetCityState=false,hasStrategicResource=false})
local stFresh=F.inspect(Players[0],mockExpFresh,{turn=20,speed=100,hasCity=true,hasRelicSlot=false,hasTradeSlot=false,hasMetCityState=false,hasStrategicResource=false})
assert(stPending.canXP==false and F.poolForState(stPending)[3].total==0, "Pending promotion must exclude GRANT_EXPERIENCE")
assert(stFresh.canXP==true and F.poolForState(stFresh)[3].total==20, "Unpromoted unit must keep GRANT_EXPERIENCE")
-- Verify explicit false overrides are NOT swallowed by Lua and/or fallback!
local origGetVal=GameConfiguration.GetValue
GameConfiguration.GetValue=function(k) return k=="GAMEMODE_SECRETSOCIETIES" end
local stFalse=F.inspect(Players[0],mockExpFresh,{turn=20,speed=100,hasCity=true,hasTechBoost=false,hasCivicBoost=false,hasFreeTech=false,secretSocieties=false})
assert(stFalse.hasTechBoost==false and stFalse.hasCivicBoost==false and stFalse.hasFreeTech==false and stFalse.secretSocieties==false, "Explicit false overrides in VLForecast.inspect must be preserved")
-- Verify Voidsingers already-discovered stops adding +1 secretSocieties extraCalls, and ADD_POP has 0 extraCalls.
assert(F.extraCalls("GOODYHUT_ADD_POP",false)==0 and F.extraCalls("GOODYHUT_ADD_POP",true)==1)
assert(F.extraCalls("GOODYHUT_ONE_TECH",false)==1 and F.extraCalls("GOODYHUT_ONE_TECH",true)==2)
-- Verify detectTradeSlot uses active < cap (does NOT exclude when idle UNIT_TRADER exists!).
local origTrade=Players[0].GetTrade
Players[0].GetTrade=function() return {GetOutgoingRouteCapacity=function() return 1 end,GetNumOutgoingRoutes=function() return 0 end} end
local stTradeIdle=F.inspect(Players[0],mockExpFresh,{turn=208,speed=50,hasCity=true})
assert(stTradeIdle.hasTradeSlot==true, "Idle trader must NOT block GOODYHUT_GRANT_TRADER when active < cap")
Players[0].GetTrade=function() return {GetOutgoingRouteCapacity=function() return 1 end,GetNumOutgoingRoutes=function() return 1 end} end
local stTradeFull=F.inspect(Players[0],mockExpFresh,{turn=208,speed=50,hasCity=true})
assert(stTradeFull.hasTradeSlot==false, "Full active trade routes must exclude GOODYHUT_GRANT_TRADER")
Players[0].GetTrade=origTrade
GameInfo.SecretSocieties={SECRETSOCIETY_VOIDSINGERS={Hash=999,Index=2}}
local origGov=Players[0].GetGovernors
Players[0].GetGovernors=function() return {IsAwareOfSecretSociety=function(_,k) return k==999 end} end
local stVoidAware=F.inspect(Players[0],mockExpFresh,{turn=20,speed=100,hasCity=true})
assert(stVoidAware.secretSocieties==false, "Discovered Voidsingers must stop +1 extra discovery roll")
Players[0].GetGovernors=function() return {IsAwareOfSecretSociety=function() return false end} end
local stVoidNew=F.inspect(Players[0],mockExpFresh,{turn=20,speed=100,hasCity=true})
assert(stVoidNew.secretSocieties==true, "Undiscovered Voidsingers must keep +1 extra discovery roll")
Players[0].GetGovernors=origGov
GameInfo.SecretSocieties=nil
GameConfiguration.GetValue=origGetVal
GameInfo.Units=nil

-- Test chainHut: first hut advances seed and halves drawn group weight.
local r1,r2=F.chainHut(stFull,stFull,1098262189)
assert(r1 and not r2, "Reusing the same picker state must require refresh")
assert(F.chainEligibilityKnown("GOODYHUT_SMALL_GOLD",false))
assert(not F.chainEligibilityKnown("GOODYHUT_ONE_RELIC",false))
assert(not F.chainEligibilityKnown("GOODYHUT_ONE_TECH_BOOST",false))
assert(not F.chainEligibilityKnown("GOODYHUT_SMALL_GOLD",true))
assert(Controls.Status.text:find("历史",1,true), "Unknown history must be visible")
-- Test scanOffsets finds distinct rewards within 16 steps.
local baseScan,uniq=F.scanOffsets(pFull,1098262189,16,false)
assert(baseScan and #uniq>=2)
-- Test 3rd-roll exact detail resolution (Tech boost, Civic boost, Gold amount, Strategic resource)!
GameInfo.Eras=iter({{EraType="ERA_ANCIENT",Index=0}})
GameInfo.Boosts=iter({
  {TechnologyType="TECH_SAILING"},{TechnologyType="TECH_ASTROLOGY"},{TechnologyType="TECH_IRRIGATION"},
  {TechnologyType="TECH_ARCHERY"},{TechnologyType="TECH_WRITING"},{TechnologyType="TECH_MASONRY"},
  {TechnologyType="TECH_BRONZE_WORKING"},{TechnologyType="TECH_THE_WHEEL"},
  {CivicType="CIVIC_CRAFTSMANSHIP"},{CivicType="CIVIC_FOREIGN_TRADE"},{CivicType="CIVIC_MILITARY_TRADITION"},
  {CivicType="CIVIC_STATE_WORKFORCE"},{CivicType="CIVIC_EARLY_EMPIRE"},{CivicType="CIVIC_MYSTICISM"},
})
GameInfo.Technologies=iter({
  {Index=0,TechnologyType="TECH_POTTERY",EraType="ERA_ANCIENT",Name="制陶术"},
  {Index=1,TechnologyType="TECH_ANIMAL_HUSBANDRY",EraType="ERA_ANCIENT",Name="畜牧业"},
  {Index=2,TechnologyType="TECH_MINING",EraType="ERA_ANCIENT",Name="采矿业"},
  {Index=3,TechnologyType="TECH_SAILING",EraType="ERA_ANCIENT",Name="航海术"},
  {Index=4,TechnologyType="TECH_ASTROLOGY",EraType="ERA_ANCIENT",Name="占星术"},
  {Index=5,TechnologyType="TECH_IRRIGATION",EraType="ERA_ANCIENT",Name="灌溉"},
  {Index=6,TechnologyType="TECH_ARCHERY",EraType="ERA_ANCIENT",Name="箭术"},
  {Index=7,TechnologyType="TECH_WRITING",EraType="ERA_ANCIENT",Name="写作"},
  {Index=8,TechnologyType="TECH_MASONRY",EraType="ERA_ANCIENT",Name="砌砖"},
  {Index=9,TechnologyType="TECH_BRONZE_WORKING",EraType="ERA_ANCIENT",Name="铸铜术"},
  {Index=10,TechnologyType="TECH_THE_WHEEL",EraType="ERA_ANCIENT",Name="轮子"},
})
GameInfo.Civics=iter({
  {Index=0,CivicType="CIVIC_CODE_OF_LAWS",EraType="ERA_ANCIENT",Name="法典"},
  {Index=1,CivicType="CIVIC_CRAFTSMANSHIP",EraType="ERA_ANCIENT",Name="技艺"},
  {Index=2,CivicType="CIVIC_FOREIGN_TRADE",EraType="ERA_ANCIENT",Name="对外贸易"},
  {Index=3,CivicType="CIVIC_MILITARY_TRADITION",EraType="ERA_ANCIENT",Name="军事传统"},
  {Index=4,CivicType="CIVIC_STATE_WORKFORCE",EraType="ERA_ANCIENT",Name="国家劳动力"},
  {Index=5,CivicType="CIVIC_EARLY_EMPIRE",EraType="ERA_ANCIENT",Name="帝国初期"},
  {Index=6,CivicType="CIVIC_MYSTICISM",EraType="ERA_ANCIENT",Name="神秘主义"},
})
local mockP={
  GetEra=function() return 0 end,
  GetTechs=function() return {HasTech=function() return false end,HasBoostBeenTriggered=function() return false end,CanTriggerBoost=function() return true end} end,
  GetCulture=function() return {HasCivic=function() return false end,HasBoostBeenTriggered=function() return false end,CanTriggerBoost=function() return true end} end,
}
-- Nubia Turn 6 seed after sub roll = 1424127473 -> index 4 (0-based) = 写作!
local tDetail,tShort=F.resolveDetail("GOODYHUT_ONE_TECH_BOOST",1424127473,mockP,100)
assert(tDetail:find("写作",1,true) and tShort=="尤:写作", "Expected 写作, got "..tostring(tDetail))
-- Nubia Turn 12 Session 17 seed after sub roll = 1425324419 -> index 2 (0-based) = 军事传统!
local cDetail,cShort=F.resolveDetail("GOODYHUT_ONE_CIVIC_BOOST",1425324419,mockP,100)
assert(cDetail:find("军事传统",1,true) and cShort=="鼓:军事传统", "Expected 军事传统, got "..tostring(cDetail))
local gDetail,gShort=F.resolveDetail("GOODYHUT_SMALL_GOLD",10,mockP,100)
assert(gShort=="金币+40", "Expected 金币+40, got "..tostring(gShort))

-- Test target-reward candidate list & offset finder.
local cand=F.candidateRewards(stFull,{})
assert(cand[1]=="GOODYHUT_ONE_RELIC")
local offHits=F.findOffsetsForReward(pFull,1098262189,"GOODYHUT_ONE_RELIC",32,false,mockP,100)
assert(#offHits>=1)

-- Restore mock tables for subsequent check/auto tests.
GameInfo.GoodyHuts=origHuts
GameInfo.GoodyHutSubTypes=origSub
GameInfo.GoodyHutSubTypes_XP2=nil
GameInfo.Eras=nil
GameInfo.Boosts=nil
GameInfo.Technologies=nil
GameInfo.Civics=nil

-- Test zero-movement unit 1 ring away is STILL detected (never "周围无单位")!
local origUnitsGetter=Players[0].GetUnits
Players[0].GetUnits=function()
  local zUnit=obj(2)
  zUnit.GetMovesRemaining=function() return 0 end
  zUnit.GetDamage=function() return 0 end
  return {Members=function() local done=false return function() if not done then done=true return 1,zUnit end end end}
end
tick(1)
pin.Ask.click()
assert(Controls.Title.text:find("行动力不足",1,true) and Controls.Direct.text:find("少量金币",1,true), "Zero-MP unit 1 ring away must still show prediction! got: "..tostring(Controls.Title.text).." | "..tostring(Controls.Direct.text))
assert(Controls.TurnSummary.text:find("行动力不足",1,true), "TurnSummary should note low MP")
assert(Controls.Alt.text:find("当前方案",1,true))
Players[0].GetUnits=origUnitsGetter
tick(1)
pin.Ask.click()
assert(Controls.TurnSummary.text:find("1/2 当前预测",1,true), "Page 1 should show guaranteed summary")
-- Verify multi-hex movement guidance is ALWAYS rendered tile-by-tile ("向...1格 → 向...1格"), never "2格"/"3格"!
local origDist=Map.GetPlotDistance
Map.GetPlotDistance=function() return 3 end
tick(1)
pin.Ask.click()
assert(Controls.Title.text:find("1格 → ",1,true) and not Controls.Title.text:find("向.-3格"), "Movement text must be step-by-step 1格, got: "..tostring(Controls.Title.text))
Map.GetPlotDistance=origDist
tick(1)
pin.Ask.click()
-- Test right-flipping to Page 2 (Possible via Unit Movement) and back to Page 1!
Controls.PageBtn.click()
assert(Controls.TurnSummary.text:find("2/2 移动可能",1,true) and Controls.LblPageBtn.text:find("当前预测",1,true), "Page 2 flip failed")
Controls.PageBtn.click()
assert(Controls.TurnSummary.text:find("1/2 当前预测",1,true) and Controls.LblPageBtn.text:find("移动可能",1,true), "Page 1 flip back failed")

-- Test combat RNG offsets: ranged = +4, melee = +5, and adjacent enemy civilians are ignored!
do
  local M=VLMath
  local baseSeed=Game.GetRandomSeed()
  local function stepN(s,n) for _=1,n do s=M.step(s) end return s end
  local origGameUnits=GameInfo.Units
  local origUnitsInPlot=Units.GetUnitsInPlot
  local origAdj=Map.GetAdjacentPlot
  local origCanStart=UnitManager.CanStartOperation
  local origUnitOps=UnitOperationTypes
  local origPlayers0Units=Players[0].GetUnits
  local origSeedFn=Game.GetRandomSeed
  local origTurnFn=Game.GetCurrentGameTurn

  -- At turn 20 both SMALL_GOLD (55) and MEDIUM_GOLD (30) are eligible under speed=67.
  Game.GetCurrentGameTurn=function() return 20 end
  local testSeed=nil
  local pTest=F.pool(20,true,false,67)
  for s=1,2000 do
    local r0=F.roll(pTest,s)
    local r4=F.roll(pTest,stepN(s,4))
    local r5=F.roll(pTest,stepN(s,5))
    if r0 and r4 and r5 and r0~=r4 and r0~=r5 then testSeed=s break end
  end
  assert(testSeed, "Expected seed where +4 and +5 differ from base")
  Game.GetRandomSeed=function() return testSeed end
  GameInfo.Units={
    [1]={UnitType="UNIT_WARRIOR",Name="勇士",Combat=20,RangedCombat=0},
    [2]={UnitType="UNIT_SLINGER",Name="投石兵",Combat=5,RangedCombat=15},
    [3]={UnitType="UNIT_BUILDER",Name="建造者",Combat=0,RangedCombat=0}
  }
  UnitOperationTypes={RANGE_ATTACK=101,FOUND_CITY=102,MOVE_TO=103}
  local picker=obj(2); picker.GetID=function() return 10 end; picker.GetUnitType=function() return 1 end; picker.GetX=function() return 3 end; picker.GetY=function() return 0 end; picker.GetDamage=function() return 0 end
  local slinger=obj(2); slinger.GetID=function() return 20 end; slinger.GetUnitType=function() return 2 end; slinger.GetX=function() return 5 end; slinger.GetY=function() return 0 end; slinger.GetDamage=function() return 0 end
  local warrior=obj(2); warrior.GetID=function() return 30 end; warrior.GetUnitType=function() return 1 end; warrior.GetX=function() return 6 end; warrior.GetY=function() return 0 end; warrior.GetDamage=function() return 0 end
  local enemyWarrior={GetOwner=function() return 63 end,GetUnitType=function() return 1 end}
  local enemyBuilder={GetOwner=function() return 63 end,GetUnitType=function() return 3 end}
  Players[0].GetUnits=function()
    local list={picker,slinger,warrior}
    return {Members=function() local i=0 return function() i=i+1 if list[i] then return i,list[i] end end end}
  end
  Map.GetAdjacentPlot=function(x,y,d)
    if x==6 and y==0 and d==0 then return {GetX=function() return 7 end,GetY=function() return 0 end,GetIndex=function() return 7 end} end
    return nil
  end
  -- Case 1: Adjacent enemy is a civilian builder + ranged slinger can attack -> only ranged +4 appears, NO melee +5!
  Units.GetUnitsInPlot=function(p)
    if p and p:GetX()==7 and p:GetY()==0 then return {enemyBuilder} end
    return {}
  end
  UnitManager.CanStartOperation=function(u,op) return u:GetID()==20 and op==101 end
  tick(1)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.Step.text:find("RNG+4",1,true), "Expected ranged RNG+4 plan, got: "..tostring(Controls.Step.text))
  assert(not Controls.TurnSummary.text:find("近战+5",1,true), "Civilian enemy must NOT trigger melee+5: "..tostring(Controls.TurnSummary.text))

  -- Case 2: Adjacent enemy is a real combat warrior, disable ranged -> melee +5 appears!
  Units.GetUnitsInPlot=function(p)
    if p and p:GetX()==7 and p:GetY()==0 then return {enemyWarrior} end
    return {}
  end
  UnitManager.CanStartOperation=function() return false end
  tick(1)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.Step.text:find("RNG+5",1,true) and Controls.TurnSummary.text:find("近战+5",1,true), "Expected melee RNG+5 plan, got: "..tostring(Controls.Step.text).." | "..tostring(Controls.TurnSummary.text))

  -- Case 3: Land warrior adjacent to water enemy -> must NOT offer melee+5!
  GameInfo.Units[1].Domain="DOMAIN_LAND"
  Map.GetAdjacentPlot=function(x,y,d)
    if x==6 and y==0 and d==0 then return {GetX=function() return 7 end,GetY=function() return 0 end,GetIndex=function() return 7 end,IsWater=function() return true end} end
    return nil
  end
  tick(1)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("近战+5",1,true), "Land unit must NOT melee water enemy: "..tostring(Controls.TurnSummary.text))

  -- Case 4: Land warrior on land with 0 attacks remaining -> must NOT offer melee+5!
  Map.GetAdjacentPlot=function(x,y,d)
    if x==6 and y==0 and d==0 then return {GetX=function() return 7 end,GetY=function() return 0 end,GetIndex=function() return 7 end,IsWater=function() return false end} end
    return nil
  end
  warrior.GetAttacksRemaining=function() return 0 end
  tick(1)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("近战+5",1,true), "Unit with 0 attacks remaining must NOT offer melee+5: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- Case 5: detectTechCivic excludes non-boostable / repeatable Future Tech & Future Civic when Boosts table exists!
  GameInfo.Boosts=iter({{TechnologyType="TECH_SAILING"},{CivicType="CIVIC_CRAFTSMANSHIP"}})
  GameInfo.Technologies=iter({
    {Index=0,TechnologyType="TECH_SAILING"},
    {Index=1,TechnologyType="TECH_FUTURE_TECH",Repeatable=1}
  })
  GameInfo.Civics=iter({
    {Index=0,CivicType="CIVIC_CRAFTSMANSHIP"},
    {Index=1,CivicType="CIVIC_FUTURE_CIVIC"}
  })
  local donePlayer={
    GetCities=function() return {GetCount=function() return 1 end} end,
    GetTechs=function() return {HasTech=function(_,i) return i==0 end,HasBoostBeenTriggered=function(_,i) return i==0 end} end,
    GetCulture=function() return {HasCivic=function(_,i) return i==0 end,HasBoostBeenTriggered=function(_,i) return i==0 end} end
  }
  local stDone=F.inspect(donePlayer,picker,{turn=200,speed=100})
  assert(stDone.hasTechBoost==false and stDone.hasCivicBoost==false and stDone.hasFreeTech==false,
    "Exhausted boostable techs/civics + repeatable Future Tech must return false!")
  GameInfo.Boosts=nil
  GameInfo.Technologies=nil
  GameInfo.Civics=nil

  -- Case 6: Multiplayer hard-disable in refresh()
  local origMP=GameConfiguration.IsAnyMultiplayer
  GameConfiguration.IsAnyMultiplayer=function() return true end
  tick(9)
  assert(pin==nil and Controls.Panel.hidden, "Multiplayer must hide pins and panel")
  GameConfiguration.IsAnyMultiplayer=origMP
  tick(9)

  -- Restore mocks
  GameInfo.Units=origGameUnits
  Units.GetUnitsInPlot=origUnitsInPlot
  Map.GetAdjacentPlot=origAdj
  UnitManager.CanStartOperation=origCanStart
  UnitOperationTypes=origUnitOps
  Players[0].GetUnits=origPlayers0Units
  Game.GetRandomSeed=origSeedFn
  Game.GetCurrentGameTurn=origTurnFn
  Controls.Close.click()
  tick(1)
  pin.Ask.click()
end

DB={MakeHash=function(x) return x end}
UnitManager.GetUnit=function() return obj(3) end
local checks={}
print=function(x) checks[#checks+1]=x end
tick(1)
Controls.MarkDirect.click()
Events.GoodyHutReward.run(0,0,"A","GOODYHUT_SMALL_GOLD")
assert(checks[#checks]:match("|hit$"))
tick(1)
Controls.MarkDirect.click()
Events.GoodyHutReward.run(0,0,"A","GOODYHUT_MEDIUM_GOLD")
assert(checks[#checks]:match("|miss$"))
tick(1)
Controls.MarkDirect.click()
Events.GoodyHutReward.run(0,1,"A","GOODYHUT_SMALL_GOLD")
assert(checks[#checks]:match("unit_or_turn$"))
print=original
Game.GetRandomSeed=function() return nil end
pin.Ask.click()
assert(Controls.Forecast.text=="暂无可用推算")
print("Forecast UI, live eligibility, planner, city, turn, damage, missing seed and exclusions passed")
