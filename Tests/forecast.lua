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
-- Sumeria Turn 12 live save (AutoSave_0012 -> SL_A0, seed after sub = 4092953599, C++ rolled 3/6 -> 国家劳动力):
-- Even when player:GetCulture():CanTriggerBoost(4) returns false (no specialty district unlocked yet),
-- Civ 6 Goody Huts still include CIVIC_STATE_WORKFORCE in the 6-item Ancient pool!
local mockPCanTriggerFalse={
  GetEra=function() return 0 end,
  GetTechs=function() return {HasTech=function() return false end,HasBoostBeenTriggered=function() return false end,CanTriggerBoost=function(self,i) return i~=8 end} end,
  GetCulture=function() return {HasCivic=function(self,i) return i==0 end,HasBoostBeenTriggered=function() return false end,CanTriggerBoost=function(self,i) return i~=4 end} end,
}
local cLiveDetail,cLiveShort=F.resolveDetail("GOODYHUT_ONE_CIVIC_BOOST",4092953599,mockPCanTriggerFalse,100)
assert(cLiveDetail:find("国家劳动力",1,true) and cLiveShort=="鼓:国家劳动力", "Expected 国家劳动力 even when CanTriggerBoost(4)==false, got "..tostring(cLiveDetail))

-- Regression: Civ 6 C++ (0x180280fc0 & 0x180333550) picks ONLY from the single strictly minimum era
-- (ignoring player:GetEra()!), NEVER merging 0..curEra; and TWO_BOOSTS stops if that single minEra pool empties.
local origEras,origBoosts,origCivics,origTechs=GameInfo.Eras,GameInfo.Boosts,GameInfo.Civics,GameInfo.Technologies
GameInfo.Eras=iter({
  {EraType="ERA_ANCIENT",Index=0},{EraType="ERA_CLASSICAL",Index=1},
  {EraType="ERA_MEDIEVAL",Index=2},{EraType="ERA_INDUSTRIAL",Index=4},
  {EraType="ERA_MODERN",Index=5},{EraType="ERA_ATOMIC",Index=6},
})
GameInfo.Boosts=iter({
  {CivicType="CIVIC_MYSTICISM"},{CivicType="CIVIC_GAMES_RECREATION"},{CivicType="CIVIC_POLITICAL_PHILOSOPHY"},
})
GameInfo.Civics=iter({
  {Index=6,CivicType="CIVIC_MYSTICISM",EraType="ERA_ANCIENT",Name="神秘主义"},
  {Index=7,CivicType="CIVIC_GAMES_RECREATION",EraType="ERA_CLASSICAL",Name="游戏和娱乐"},
  {Index=8,CivicType="CIVIC_POLITICAL_PHILOSOPHY",EraType="ERA_CLASSICAL",Name="政治哲学"},
})
local mockPClassical={
  GetEra=function() return 1 end, -- Player is ALREADY in Classical Era!
  GetTechs=function() return {HasTech=function() return false end,HasBoostBeenTriggered=function() return false end} end,
  GetCulture=function() return {HasCivic=function() return false end,HasBoostBeenTriggered=function() return false end} end,
}
local cEraMin=F.resolveDetail("GOODYHUT_ONE_CIVIC_BOOST",4092953599,mockPClassical,100)
assert(cEraMin=="一项鼓舞（神秘主义）", "Classical player with 1 Ancient civic left must ONLY draw Ancient (神秘主义), got "..tostring(cEraMin))
local cTwoMin=F.resolveDetail("GOODYHUT_TWO_CIVIC_BOOSTS",4092953599,mockPClassical,100)
assert(cTwoMin=="两项鼓舞（神秘主义）", "Two boosts on 1-item minEra must NOT cross into Classical, got "..tostring(cTwoMin))

-- Regression: mostAdvancedStrategic must rank by PrereqTech Era/Cost, NOT alphabetical Resources table order!
GameInfo.Technologies=iter({
  {Index=1,TechnologyType="TECH_ANIMAL_HUSBANDRY",EraType="ERA_ANCIENT",Cost=25,Name="畜牧业"},
  {Index=9,TechnologyType="TECH_BRONZE_WORKING",EraType="ERA_ANCIENT",Cost=80,Name="铸铜术"},
  {Index=24,TechnologyType="TECH_MILITARY_ENGINEERING",EraType="ERA_MEDIEVAL",Cost=390,Name="军事工程学"},
  {Index=40,TechnologyType="TECH_INDUSTRIALIZATION",EraType="ERA_INDUSTRIAL",Cost=930,Name="工业化"},
  {Index=48,TechnologyType="TECH_REFINING",EraType="ERA_MODERN",Cost=1250,Name="精炼"},
  {Index=50,TechnologyType="TECH_RADIO",EraType="ERA_MODERN",Cost=1370,Name="无线电"},
})
GameInfo.Resources=iter({
  {ResourceType="RESOURCE_ALUMINUM",ResourceClassType="RESOURCECLASS_STRATEGIC",Hash=41,PrereqTech="TECH_RADIO",Name="铝"},
  {ResourceType="RESOURCE_COAL",ResourceClassType="RESOURCECLASS_STRATEGIC",Hash=42,PrereqTech="TECH_INDUSTRIALIZATION",Name="煤"},
  {ResourceType="RESOURCE_HORSES",ResourceClassType="RESOURCECLASS_STRATEGIC",Hash=43,PrereqTech="TECH_ANIMAL_HUSBANDRY",Name="马"},
  {ResourceType="RESOURCE_IRON",ResourceClassType="RESOURCECLASS_STRATEGIC",Hash=44,PrereqTech="TECH_BRONZE_WORKING",Name="铁"},
  {ResourceType="RESOURCE_NITER",ResourceClassType="RESOURCECLASS_STRATEGIC",Hash=45,PrereqTech="TECH_MILITARY_ENGINEERING",Name="硝石"},
  {ResourceType="RESOURCE_OIL",ResourceClassType="RESOURCECLASS_STRATEGIC",Hash=46,PrereqTech="TECH_REFINING",Name="石油"},
})
local mockPCoalNiter={GetResources=function() return {IsResourceVisible=function(self,h) return h==42 or h==43 or h==44 or h==45 end} end}
local rCoal=F.resolveDetail("GOODYHUT_RESOURCES",10,mockPCoalNiter,100)
assert(rCoal:find("煤",1,true), "Expected 煤 (Industrial) over 硝石 (Medieval) despite alphabetical order, got "..tostring(rCoal))
local mockPAlumOil={GetResources=function() return {IsResourceVisible=function(self,h) return h==41 or h==46 end} end}
local rAlum=F.resolveDetail("GOODYHUT_RESOURCES",10,mockPAlumOil,100)
assert(rAlum:find("铝",1,true), "Expected 铝 (1370) over 石油 (1250) despite alphabetical order, got "..tostring(rAlum))

-- Regression: GOODYHUT_ONE_TECH uses PlayerTechs:CanResearch(i) (0x180333be0 & 0x1803325f0).
GameInfo.Technologies=origTechs
local mockPFreeTech={
  GetEra=function() return 0 end,
  GetTechs=function()
    return {
      HasTech=function(self,i) return i<=2 end,
      CanResearch=function(self,i) return i>=4 and i<=10 end, -- 7 researchable techs: idx 4..10 -> 1/7 = 灌溉
    }
  end,
}
local ftDetail,ftShort=F.resolveDetail("GOODYHUT_ONE_TECH",218067003,mockPFreeTech,100)
assert(ftDetail:find("灌溉",1,true) and ftShort=="技:灌溉", "Expected 技:灌溉 for 1/7 CanResearch techs, got "..tostring(ftDetail))

GameInfo.Eras,GameInfo.Boosts,GameInfo.Civics,GameInfo.Technologies,GameInfo.Resources=origEras,origBoosts,origCivics,origTechs,nil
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

-- Test combat RNG offsets: standard GS (+1 ranged / +2 melee) vs Secret Societies/Clans (+4 ranged / +5 melee), and adjacent enemy civilians are ignored!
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
  local origCfgGet=GameConfiguration.GetValue

  -- At turn 20 both SMALL_GOLD (55) and MEDIUM_GOLD (30) are eligible under speed=67.
  Game.GetCurrentGameTurn=function() return 20 end
  local testSeed=nil
  local pTest=F.pool(20,true,false,67)
  for s=1,4000 do
    local r0=F.roll(pTest,s)
    local r1=F.roll(pTest,stepN(s,1))
    local r2=F.roll(pTest,stepN(s,2))
    local r4=F.roll(pTest,stepN(s,4))
    local r5=F.roll(pTest,stepN(s,5))
    if r0 and r1 and r2 and r4 and r5 and r0~=r1 and r0~=r2 and r0~=r4 and r0~=r5 then testSeed=s break end
  end
  assert(testSeed, "Expected seed where +1/+2/+4/+5 differ from base")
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
  -- Case 1 (Standard GS, no CombatResults mode): adjacent enemy is civilian + ranged slinger -> ranged +1, NO melee!
  GameConfiguration.GetValue=function() return false end
  Units.GetUnitsInPlot=function(p)
    if p and p:GetX()==7 and p:GetY()==0 then return {enemyBuilder} end
    return {}
  end
  UnitManager.CanStartOperation=function(u,op) return u:GetID()==20 and op==101 end
  tick(1)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.Step.text:find("RNG+1",1,true), "Expected standard ranged RNG+1 plan, got: "..tostring(Controls.Step.text))
  assert(not Controls.TurnSummary.text:find("近战+",1,true), "Civilian enemy must NOT trigger melee: "..tostring(Controls.TurnSummary.text))

  -- Case 2 (Standard GS): adjacent enemy is combat warrior, disable ranged -> melee +2!
  Units.GetUnitsInPlot=function(p)
    if p and p:GetX()==7 and p:GetY()==0 then return {enemyWarrior} end
    return {}
  end
  UnitManager.CanStartOperation=function() return false end
  tick(1)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.Step.text:find("RNG+2",1,true) and Controls.TurnSummary.text:find("近战+2",1,true), "Expected standard melee RNG+2 plan, got: "..tostring(Controls.Step.text).." | "..tostring(Controls.TurnSummary.text))

  -- Case 2b (Secret Societies enabled -> CombatResults Object +3): melee +5!
  GameConfiguration.GetValue=function(k) return k=="GAMEMODE_SECRETSOCIETIES" end
  tick(1)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.Step.text:find("RNG+5",1,true) and Controls.TurnSummary.text:find("近战+5",1,true), "Expected Secret Societies melee RNG+5 plan, got: "..tostring(Controls.Step.text).." | "..tostring(Controls.TurnSummary.text))
  GameConfiguration.GetValue=origCfgGet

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

  -- Case 7: Zero-fog-reveal black-box oracle (unnamed territory +1 vs already-named 0, zero spoilers, hidden enemy guard!)
  local bbSeed=nil
  for s=1,2000 do
    local r0=F.roll(pTest,s)
    local r1=F.roll(pTest,stepN(s,1))
    if r0 and r1 and r0~=r1 then bbSeed=s break end
  end
  assert(bbSeed, "Expected seed where +1 differs from base")
  Game.GetRandomSeed=function() return bbSeed end
  local origVis0=PlayersVisibility[0]
  local origGetReach=UnitManager.GetReachableMovement
  local origGetPlotByIdx=Map.GetPlotByIndex
  local origGetPlot=Map.GetPlot
  local origTerr=Territories
  local plotObjs={}
  for ix=0,10 do
    plotObjs[ix]={
      GetIndex=function() return ix end,
      GetX=function() return ix end,
      GetY=function() return 0 end,
      GetImprovementType=function() return ix==3 and 8 or -1 end,
      IsHills=function() return false end,
      IsMountain=function() return false end,
      IsImpassable=function() return false end,
      IsWater=function() return false end,
      IsNaturalWonder=function() return false end,
      GetOwner=function() return -1 end
    }
  end
  Map.GetPlotByIndex=function(i) return plotObjs[i] end
  Map.GetPlot=function(x,y) return (y==0) and plotObjs[x] or nil end
  Map.GetAdjacentPlot=function(x,y,d)
    if y~=0 then return nil end
    if d==1 then return plotObjs[x+1] end
    if d==4 then return plotObjs[x-1] end
    return nil
  end
  -- Plots 0..6 are revealed; plots 7..10 are unrevealed black fog!
  PlayersVisibility[0]={
    IsVisible=function(_,x,y) return x<=6 end,
    IsRevealed=function(_,x,y) return x<=6 end
  }
  -- Scout (#20) at x=5 can step to x=6 (revealing black-fog plot 7 & 8).
  UnitManager.GetReachableMovement=function(u)
    if u:GetID()==10 then return {2,3} end
    if u:GetID()==20 then return {6} end
    return {}
  end
  Units.GetUnitsInPlot=function() return {} end
  UnitManager.CanStartOperation=function() return false end
  -- Subcase 7a: Black-fog plot 7 belongs to an UNNAMED Territory (id=99, name=nil) -> triggers 黑盒+1 with ZERO terrain spoilers!
  Territories={
    GetTerritoryAt=function(idx)
      if idx==7 or idx==8 then return {GetID=function() return 99 end,GetName=function() return nil end} end
      return nil
    end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "Expected black-box +1 plan, got: "..tostring(Controls.TurnSummary.text))
  assert(not Controls.Step.text:find("山脉",1,true) and not Controls.Step.text:find("湖泊",1,true) and not Controls.Step.text:find("奇观",1,true),
    "Black-box UI must NOT leak hidden terrain names: "..tostring(Controls.Step.text))

  -- Subcase 7b: Territory 99 is ALREADY named -> RNG+0, filtered out cleanly!
  Territories={
    GetTerritoryAt=function(idx)
      if idx==7 or idx==8 then return {GetID=function() return 99 end,GetName=function() return "LOC_ALREADY_NAMED" end} end
      return nil
    end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true) and Controls.Step.text:find("RNG+0",1,true),
    "Already-named territory must be filtered as RNG+0: "..tostring(Controls.Step.text).." | "..tostring(Controls.TurnSummary.text))

  -- Subcase 7c: Unnamed territory at 7, BUT hidden enemy unit stands on step plot 6 -> step rejected safely!
  Territories={
    GetTerritoryAt=function(idx)
      if idx==7 then return {GetID=function() return 100 end,GetName=function() return nil end} end
      return nil
    end
  }
  Units.GetUnitsInPlot=function(p)
    if p and p:GetX()==6 then return {enemyWarrior} end
    return {}
  end
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "Step plot occupied by hidden enemy must be rejected!")

  -- Subcase 7d: Lake / Impassable Natural Wonder on step plot 6 -> MUST be rejected even if GetReachableMovement returned it!
  Units.GetUnitsInPlot=function() return {} end
  plotObjs[6].IsLake=function() return true end
  plotObjs[6].IsWater=function() return true end
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "Lake step plot must be rejected!")
  plotObjs[6].IsLake=function() return false end
  plotObjs[6].IsWater=function() return false end
  local origFeatures=GameInfo.Features
  GameInfo.Features={[77]={FeatureType="FEATURE_EVEREST",Impassable=true}}
  plotObjs[6].GetFeatureType=function() return 77 end
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "Impassable Natural Wonder step plot must be rejected!")
  plotObjs[6].GetFeatureType=function() return -1 end
  GameInfo.Features=origFeatures

  -- Subcase 7e: Picker (`who` #10 at x=2, 2 MP, village at x=3) CANNOT detour 2 hexes to x=4 through the village!
  picker.GetX=function() return 2 end
  UnitManager.GetReachableMovement=function(u)
    if u:GetID()==10 then return {3,4} end
    return {}
  end
  Territories={
    GetTerritoryAt=function(idx)
      if idx==5 or idx==6 then return {GetID=function() return 101 end,GetName=function() return nil end} end
      return nil
    end
  }
  PlayersVisibility[0]={
    IsVisible=function(_,x,y) return x<=4 end,
    IsRevealed=function(_,x,y) return x<=4 end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "Picker 2-hex detour through village (x=2->3->4) MUST be rejected!")
  Controls.PageBtn.click()

  -- Subcase 7f: Branch city founding (+2: GetNextBuyablePlot + Choosing a City Name) + dist<=1 border-pop guard!
  local fcSeed=nil
  for s=1,2000 do
    local r0=F.roll(pTest,s)
    local r2=F.roll(pTest,stepN(s,2))
    if r0 and r2 and r0~=r2 then fcSeed=s break end
  end
  assert(fcSeed, "Expected seed where branch city +2 differs from base")
  Game.GetRandomSeed=function() return fcSeed end
  GameInfo.Units[4]={UnitType="UNIT_SETTLER",Name="开拓者",Combat=0,RangedCombat=0}
  local settlerUnit=obj(2); settlerUnit.GetID=function() return 40 end; settlerUnit.GetUnitType=function() return 4 end
  settlerUnit.GetX=function() return 8 end; settlerUnit.GetY=function() return 0 end; settlerUnit.GetDamage=function() return 0 end
  Players[0].GetUnits=function()
    local list={picker,settlerUnit}
    return {Members=function() local i=0 return function() i=i+1 if list[i] then return i,list[i] end end end}
  end
  UnitManager.GetReachableMovement=function(u) return u:GetID()==10 and {3} or {} end
  UnitManager.CanStartOperation=function(u,op) return u:GetID()==40 and op==102 end
  Territories=nil
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.Step.text:find("建分城（RNG+2",1,true) and Controls.TurnSummary.text:find("建分城+2",1,true),
    "Expected branch city +2 plan, got: "..tostring(Controls.Step.text).." | "..tostring(Controls.TurnSummary.text))
  settlerUnit.GetX=function() return 4 end
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("建分城+2",1,true), "Settler 1 hex from village must NOT be offered as pre-action!")
  Controls.PageBtn.click()

  -- Subcase 7g: Grassland Territory (GetName()==nil) rejected as RNG+0; Mountain Territory (count=3) accepted as 黑盒+1!
  local origPlotCount=Map.GetPlotCount
  local origTC=GameInfo.TerrainClasses
  Map.GetPlotCount=function() return 11 end
  GameInfo.TerrainClasses={
    TERRAIN_CLASS_GRASS={Index=0},
    TERRAIN_CLASS_MOUNTAIN={Index=1},
    TERRAIN_CLASS_PLAINS={Index=2},
    TERRAIN_CLASS_DESERT={Index=3},
    TERRAIN_CLASS_WATER={Index=6}
  }
  Game.GetRandomSeed=function() return bbSeed end
  picker.GetX=function() return 3 end
  Players[0].GetUnits=function()
    local list={picker,slinger}
    return {Members=function() local i=0 return function() i=i+1 if list[i] then return i,list[i] end end end}
  end
  UnitManager.GetReachableMovement=function(u)
    if u:GetID()==10 then return {2,3} end
    if u:GetID()==20 then return {6} end
    return {}
  end
  UnitManager.CanStartOperation=function() return false end
  PlayersVisibility[0]={
    IsVisible=function(_,x,y) return x<=6 end,
    IsRevealed=function(_,x,y) return x<=6 end
  }
  Territories={
    GetTerritoryAt=function(idx)
      if idx>=7 and idx<=9 then
        return {GetID=function() return 201 end,GetName=function() return nil end,GetTerrainClass=function() return 0 end}
      end
      return nil
    end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true) and Controls.Step.text:find("RNG+0",1,true),
    "Grassland territory with nil name must be rejected as RNG+0: "..tostring(Controls.Step.text).." | "..tostring(Controls.TurnSummary.text))
  Territories={
    GetTerritoryAt=function(idx)
      if idx>=7 and idx<=9 then
        return {GetID=function() return 202 end,GetName=function() return nil end,GetTerrainClass=function() return 1 end}
      end
      return nil
    end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true),
    "Mountain territory (count=3, nil name) must be accepted as 黑盒+1: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- Subcase 7h: Cross-unit BFS event-identity deduplication (B20_1 -> B30_1).
  local dupSeed=nil
  for s=1,2000 do
    local r0=F.roll(pTest,s)
    local r1=F.roll(pTest,stepN(s,1))
    local r2=F.roll(pTest,stepN(s,2))
    if r0 and r1 and r2 and r0==r1 and r2~=r0 then dupSeed=s break end
  end
  assert(dupSeed, "Expected seed where r0==r1 and r2~=r0 for cross-unit dedup test")
  Game.GetRandomSeed=function() return dupSeed end
  local origRiverMgr=RiverManager
  local origGetDistFn=Map.GetPlotDistance
  local warriorB=obj(2); warriorB.GetID=function() return 30 end; warriorB.GetUnitType=function() return 1 end
  warriorB.GetX=function() return 10 end; warriorB.GetY=function() return 0 end; warriorB.GetDamage=function() return 0 end
  -- Add plot 11 so territory count=3 holds cleanly for Mountain tests.
  plotObjs[11]={
    GetIndex=function() return 11 end,GetX=function() return 11 end,GetY=function() return 0 end,
    GetImprovementType=function() return -1 end,IsHills=function() return false end,IsMountain=function() return false end,
    IsImpassable=function() return false end,IsWater=function() return false end,IsNaturalWonder=function() return false end,
    GetOwner=function() return -1 end
  }
  Map.GetPlotCount=function() return 12 end
  Players[0].GetUnits=function()
    local list={picker,slinger,warriorB}
    return {Members=function() local i=0 return function() i=i+1 if list[i] then return i,list[i] end end end}
  end
  UnitManager.GetReachableMovement=function(u)
    if u:GetID()==10 then return {2,3} end
    if u:GetID()==20 then return {6} end
    if u:GetID()==30 then return {9} end
    return {}
  end
  -- 7h-1: Both #20 (5->6) and #30 (10->9) reveal the SAME unnamed Territory 99 (idx 7,8,11) -> MUST NOT double-count to +2!
  Territories={
    GetTerritoryAt=function(idx)
      if idx==7 or idx==8 or idx==11 then
        return {GetID=function() return 99 end,GetName=function() return nil end,GetTerrainClass=function() return 1 end}
      end
      return nil
    end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1+黑盒+1",1,true) and not Controls.Step.text:find("B30_1",1,true),
    "Same unnamed territory 99 MUST NOT be double-counted across B20_1->B30_1! got: "..tostring(Controls.TurnSummary.text).." | "..tostring(Controls.Step.text))
  assert(Controls.Step.text:find("RNG+0",1,true) or Controls.Alt.text:find("无额外可能",1,true),
    "Expected POSS_NONE when r0==r1 and duplicate T:99 pruned, got: "..tostring(Controls.Alt.text).." | "..tostring(Controls.Step.text))
  Controls.PageBtn.click()

  -- 7h-2: Both #20 and #30 reveal the SAME unnamed River 501 -> MUST NOT double-count to +2!
  Territories=nil
  RiverManager={
    GetRiverTypes=function(p) return (p:GetIndex()==7 or p:GetIndex()==8) and {501} or {} end,
    GetRiverNameByType=function() return nil end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("黑盒+1+黑盒+1",1,true) and (Controls.Alt.text:find("无额外可能",1,true)),
    "Same unnamed river 501 MUST NOT be double-counted across B20_1->B30_1! got: "..tostring(Controls.TurnSummary.text).." | "..tostring(Controls.Alt.text))
  Controls.PageBtn.click()

  -- 7h-3: Disjoint unnamed lakes T:99 (at 7, visible only from 6) and T:100 (at 8, visible only from 9) -> MUST combine to +2!
  RiverManager=nil
  local origSlingerSight=slinger.GetSight
  slinger.GetSight=function() return 1 end
  warriorB.GetSight=function() return 1 end
  Territories={
    GetTerritoryAt=function(idx)
      if idx==7 then return {GetID=function() return 99 end,GetName=function() return nil end,GetTerrainClass=function() return 6 end,IsLake=function() return true end} end
      if idx==8 then return {GetID=function() return 100 end,GetName=function() return nil end,GetTerrainClass=function() return 6 end,IsLake=function() return true end} end
      return nil
    end
  }
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click()
  assert(Controls.TurnSummary.text:find("黑盒+1+黑盒+1",1,true),
    "Disjoint unnamed territories T:99 and T:100 MUST combine to +2! got: "..tostring(Controls.TurnSummary.text).." | "..tostring(Controls.Step.text))
  Controls.PageBtn.click()
  slinger.GetSight=origSlingerSight
  RiverManager=origRiverMgr
  Map.GetPlotDistance=origGetDistFn

  Map.GetPlotCount=origPlotCount
  GameInfo.TerrainClasses=origTC

  Territories=origTerr
  PlayersVisibility[0]=origVis0
  UnitManager.GetReachableMovement=origGetReach
  Map.GetPlotByIndex=origGetPlotByIdx
  Map.GetPlot=origGetPlot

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

-- Subcase 7i-1: Pre-pickup lock must NOT be overwritten once a local unit stands on the village plot!
do
  checks={}
  Events.LocalPlayerTurnBegin.run()
  Game.GetRandomSeed=function() return 10 end
  tick(9) -- locks lastPreview[3] with pre-pickup seed 10
  local origUnit0Getter=Players[0].GetUnits
  local origUnitsPlot=Units.GetUnitsInPlot
  local onHut=obj(3); onHut.GetID=function() return 0 end; onHut.GetDamage=function() return 0 end
  Players[0].GetUnits=function()
    local done=false
    return {Members=function() return function() if not done then done=true return 1,onHut end end end}
  end
  Units.GetUnitsInPlot=function(p)
    if p and p:GetX()==3 then return {{GetOwner=function() return 0 end}} end
    return {}
  end
  Game.GetRandomSeed=function() return 999 end -- simulated post-reward seed advance before GoodyHutReward callback
  tick(9)
  pin.Ask.click()
  Events.GoodyHutReward.run(0,0,"A","GOODYHUT_SMALL_GOLD")
  local sawLocked=false
  for _,ln in ipairs(checks) do
    if ln:find("^VL|PASSIVE_UNPAIRED|1|10|999|0|0|GOODYHUT_SMALL_GOLD|GOODYHUT_SMALL_GOLD|direct|3$") then
      sawLocked=true
    end
  end
  assert(sawLocked, "Expected locked pre-pickup seed 10 (not 999) in PASSIVE_UNPAIRED, got: "..table.concat(checks, "\n"))
  Players[0].GetUnits=origUnit0Getter
  Units.GetUnitsInPlot=origUnitsPlot
end

-- Subcase 7i-2: Action-sequence plan logged separately via VL|PLAN_OUTCOME without overwriting direct preview!
do
  checks={}
  Events.LocalPlayerTurnBegin.run()
  local origGameUnits=GameInfo.Units
  local origOps=UnitOperationTypes
  local origCanStart=UnitManager.CanStartOperation
  local origTurn=Game.GetCurrentGameTurn
  local origU=Players[0].GetUnits
  local origReach=UnitManager.GetReachableMovement
  Game.GetCurrentGameTurn=function() return 20 end
  local pT=F.pool(20,true,false,67)
  local fcS=nil
  for s=1,2000 do
    if F.roll(pT,s)~=F.roll(pT,VLMath.step(VLMath.step(s))) then fcS=s break end
  end
  assert(fcS)
  Game.GetRandomSeed=function() return fcS end
  GameInfo.Units={[1]={UnitType="UNIT_WARRIOR",Name="勇士",Combat=20},[4]={UnitType="UNIT_SETTLER",Name="开拓者",Combat=0}}
  UnitOperationTypes={FOUND_CITY=102,MOVE_TO=103}
  local pk=obj(2); pk.GetID=function() return 0 end; pk.GetUnitType=function() return 1 end; pk.GetDamage=function() return 0 end
  local stU=obj(2); stU.GetID=function() return 40 end; stU.GetUnitType=function() return 4 end; stU.GetX=function() return 8 end; stU.GetDamage=function() return 0 end
  Players[0].GetUnits=function()
    local list={pk,stU}
    return {Members=function() local i=0 return function() i=i+1 if list[i] then return i,list[i] end end end}
  end
  UnitManager.GetReachableMovement=function(u) return u:GetID()==0 and {3} or {} end
  UnitManager.CanStartOperation=function(u,op) return u:GetID()==40 and op==102 end
  local sAfter=VLMath.step(VLMath.step(fcS))
  local expId=F.roll(pT,sAfter)
  tick(9)
  pin.Ask.click()
  Controls.PageBtn.click() -- selects COMBO@FC40 and records activePlanLock[3]
  Game.GetRandomSeed=function() return 777 end
  Events.GoodyHutReward.run(0,0,"A",expId)
  local sawPlan,sawDirect=false,false
  for _,ln in ipairs(checks) do
    if ln:find("^VL|PLAN_OUTCOME|20|"..fcS.."|"..fcS.."|777|0|0|3|COMBO@FC40|"..expId.."|"..expId.."|hit$") then
      sawPlan=true
    end
    if ln:find("^VL|PASSIVE_UNPAIRED|20|"..fcS.."|777|0|0|") and ln:find("|direct|3$") then
      sawDirect=true
    end
  end
  assert(sawPlan and sawDirect, "Expected both PLAN_OUTCOME and direct PASSIVE_UNPAIRED, got: "..table.concat(checks, "\n"))
  GameInfo.Units=origGameUnits
  UnitOperationTypes=origOps
  UnitManager.CanStartOperation=origCanStart
  Game.GetCurrentGameTurn=origTurn
  Players[0].GetUnits=origU
  UnitManager.GetReachableMovement=origReach
end

-- Subcase 7j: Nil Controls.Panel safety during event callbacks!
do
  local savedPanel=Controls.Panel
  Controls.Panel=nil
  Events.GoodyHutReward.run(0,0,"A","GOODYHUT_SMALL_GOLD")
  Events.LocalPlayerTurnBegin.run()
  Controls.Panel=savedPanel
end

print=original
Game.GetRandomSeed=function() return nil end
pin.Ask.click()
assert(Controls.Forecast.text=="暂无可用推算")
print("Forecast UI, live eligibility, planner, city, turn, damage, missing seed and exclusions passed")
