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
local cTwoMin,cTwoShort,_,cTwoBadge,cTwoRolls=F.resolveDetail("GOODYHUT_TWO_CIVIC_BOOSTS",4092953599,mockPClassical,100)
assert(cTwoMin=="两项鼓舞（仅实得1项：神秘主义）", "Two boosts on 1-item minEra must honestly report 1 granted, got "..tostring(cTwoMin))
assert(cTwoShort=="鼓:神秘主义" and cTwoBadge=="" and cTwoRolls==1,
  "Two boosts on 1-item minEra must use single short/no x2 badge/1 RNG roll, got short="..tostring(cTwoShort).." badge="..tostring(cTwoBadge).." rolls="..tostring(cTwoRolls))
do
  local origHuts2B,origSub2B=GameInfo.GoodyHuts,GameInfo.GoodyHutSubTypes
  GameInfo.GoodyHuts=iter({{GoodyHutType="GOODYHUT_CULTURE",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100}})
  GameInfo.GoodyHutSubTypes=iter({{GoodyHut="GOODYHUT_CULTURE",SubTypeGoodyHut="GOODYHUT_TWO_CIVIC_BOOSTS",Weight=100}})
  local p2B=F.poolForState({turn=25,speed=100,hasCity=true,history={}})
  local r2B=F.rollDetailed(p2B,4092953599,false,mockPClassical,100)
  assert(r2B and r2B.calls==3 and r2B.extra==1 and r2B.detail=="两项鼓舞（仅实得1项：神秘主义）" and r2B.short=="鼓:神秘主义" and r2B.badge=="",
    "rollDetailed on 1-item minEra TWO_CIVIC_BOOSTS must consume 3 calls (extra=1), got calls="..tostring(r2B and r2B.calls).." extra="..tostring(r2B and r2B.extra))
  GameInfo.GoodyHuts,GameInfo.GoodyHutSubTypes=origHuts2B,origSub2B
end
do
  local origTechs2B,origBoosts2B=GameInfo.Technologies,GameInfo.Boosts
  GameInfo.Boosts=iter({{TechnologyType="TECH_SAILING"},{TechnologyType="TECH_IRON_WORKING"}})
  GameInfo.Technologies=iter({
    {Index=3,TechnologyType="TECH_SAILING",EraType="ERA_ANCIENT",Name="航海术"},
    {Index=12,TechnologyType="TECH_IRON_WORKING",EraType="ERA_CLASSICAL",Name="炼铁术"},
  })
  local tTwoMin,tTwoShort,_,tTwoBadge,tTwoRolls=F.resolveDetail("GOODYHUT_TWO_TECH_BOOSTS",4092953599,mockPClassical,100)
  assert(tTwoMin=="两项尤里卡（仅实得1项：航海术）" and tTwoShort=="尤:航海术" and tTwoBadge=="" and tTwoRolls==1,
    "Two tech boosts on 1-item minEra must honestly report 1 granted, got "..tostring(tTwoMin).." | "..tostring(tTwoShort).." | "..tostring(tTwoBadge).." | "..tostring(tTwoRolls))
  GameInfo.Technologies,GameInfo.Boosts=origTechs2B,origBoosts2B
end
-- Regression: Unavailable tech/civic candidate pool (player==nil) must NOT overwrite extra RNG calls down to 0!
do
  local origHutsNil,origSubNil=GameInfo.GoodyHuts,GameInfo.GoodyHutSubTypes
  for _,subId in ipairs({"GOODYHUT_TWO_CIVIC_BOOSTS","GOODYHUT_TWO_TECH_BOOSTS"}) do
    GameInfo.GoodyHuts=iter({{GoodyHutType="GOODYHUT_TEST",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100}})
    GameInfo.GoodyHutSubTypes=iter({{GoodyHut="GOODYHUT_TEST",SubTypeGoodyHut=subId,Weight=100}})
    local pNil=F.poolForState({turn=25,speed=100,hasCity=true,history={}})
    local rNil=F.rollDetailed(pNil,4092953599,false,nil,100)
    assert(rNil and rNil.extra==2 and rNil.calls==4,
      subId.." with nil player must preserve extra=2, calls=4; got extra="..tostring(rNil and rNil.extra).." calls="..tostring(rNil and rNil.calls))
    local rNilSS=F.rollDetailed(pNil,4092953599,true,nil,100)
    assert(rNilSS and rNilSS.extra==3 and rNilSS.calls==5,
      subId.." with nil player + SS must preserve extra=3, calls=5; got extra="..tostring(rNilSS and rNilSS.extra).." calls="..tostring(rNilSS and rNilSS.calls))
  end
  GameInfo.GoodyHuts,GameInfo.GoodyHutSubTypes=origHutsNil,origSubNil
end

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
  -- Case 1 (Standard GS, no CombatResults mode): warrior faces civilian at (7,0) (NO melee!); slinger has valid enemy warrior at (4,0) -> ranged +1!
  GameConfiguration.GetValue=function() return false end
  Units.GetUnitsInPlot=function(p)
    if p and p:GetX()==7 and p:GetY()==0 then return {enemyBuilder} end
    if p and p:GetX()==4 and p:GetY()==0 then return {enemyWarrior} end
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

-- Subcase 7k: Same-turn two-leg detour feasibility, Dijkstra lowest-cost path, and route-text consistency!
do
  local origGameUnits=GameInfo.Units
  local origTC=GameInfo.TerrainClasses
  local origUnitsInPlot=Units.GetUnitsInPlot
  local origAdj=Map.GetAdjacentPlot
  local origGetPlot=Map.GetPlot
  local origGetPlotByIdx=Map.GetPlotByIndex
  local origGetDist=Map.GetPlotDistance
  local origPlotCount=Map.GetPlotCount
  local origCanStart=UnitManager.CanStartOperation
  local origGetReach=UnitManager.GetReachableMovement
  local origPlayers0Units=Players[0].GetUnits
  local origVis0=PlayersVisibility[0]
  local origTerr=Territories
  local origRiver=RiverManager
  local origSeedFn=Game.GetRandomSeed
  local origTurnFn=Game.GetCurrentGameTurn

  local function oddRDirs(y)
    if y%2==0 then
      return {[0]={0,1},[1]={1,0},[2]={0,-1},[3]={-1,-1},[4]={-1,0},[5]={-1,1}}
    end
    return {[0]={1,1},[1]={1,0},[2]={1,-1},[3]={0,-1},[4]={-1,0},[5]={0,1}}
  end
  local function hexDist(x1,y1,x2,y2)
    local q1=x1-math.floor((y1-(y1%2))/2)
    local q2=x2-math.floor((y2-(y2%2))/2)
    local s1=-q1-y1
    local s2=-q2-y2
    return math.max(math.abs(q1-q2),math.abs(y1-y2),math.abs(s1-s2))
  end

  local function makeHexWorld(defs,riverEdges,hutIdx)
    local byIdx,byKey={},{}
    local maxIdx=-1
    for _,d in ipairs(defs) do
      local idx=d.idx
      if idx>maxIdx then maxIdx=idx end
      local p={
        GetIndex=function() return idx end,
        GetX=function() return d.x end,
        GetY=function() return d.y end,
        GetImprovementType=function() return (idx==hutIdx or d.hut) and 8 or -1 end,
        IsHills=function() return d.hills and true or false end,
        IsMountain=function() return d.mountain and true or false end,
        IsImpassable=function() return d.impassable and true or false end,
        IsWater=function() return (d.water or d.lake) and true or false end,
        IsLake=function() return d.lake and true or false end,
        IsNaturalWonder=function() return false end,
        GetOwner=function() return -1 end,
        GetFeatureType=function() return -1 end,
        IsRiverCrossingToPlot=function(_,other)
          if not other then return false end
          local k=idx..">"..other:GetIndex()
          return riverEdges and riverEdges[k] and true or false
        end,
        IsRiverCrossing=function(_,dir)
          if not riverEdges then return false end
          local off=oddRDirs(d.y)[dir]
          if not off then return false end
          local np=byKey[(d.x+off[1])..","..(d.y+off[2])]
          if not np then return false end
          return riverEdges[idx..">"..np:GetIndex()] and true or false
        end,
      }
      byIdx[idx]=p
      byKey[d.x..","..d.y]=p
    end
    Map.GetPlotCount=function() return maxIdx+1 end
    Map.GetPlotByIndex=function(i) return byIdx[i] end
    Map.GetPlot=function(x,y) return byKey[x..","..y] end
    Map.GetAdjacentPlot=function(x,y,dir)
      local off=oddRDirs(y)[dir]
      if not off then return nil end
      return byKey[(x+off[1])..","..(y+off[2])]
    end
    Map.GetPlotDistance=hexDist
    return byIdx,byKey
  end

  local function makeUnit(id,ut,x,y,moves,sight)
    return {
      GetID=function() return id end,
      GetUnitType=function() return ut end,
      GetType=function() return ut end,
      GetX=function() return x end,
      GetY=function() return y end,
      GetMovesRemaining=function() return moves end,
      GetDamage=function() return 0 end,
      GetSight=function() return sight or 1 end,
    }
  end

  -- Pick a seed where +1 changes the reward at turn 20 (speed=67).
  Game.GetCurrentGameTurn=function() return 20 end
  local pTestK=F.pool(20,true,false,67)
  local kSeed=nil
  for s=1,4000 do
    local r0=F.roll(pTestK,s)
    local r1=F.roll(pTestK,VLMath.step(s))
    if r0 and r1 and r0~=r1 then kSeed=s break end
  end
  assert(kSeed, "Expected seed where +1 differs from base for 7k")
  Game.GetRandomSeed=function() return kSeed end
  GameInfo.Units={
    [1]={UnitType="UNIT_WARRIOR",Name="勇士",Combat=20,RangedCombat=0},
    [2]={UnitType="UNIT_SCOUT",Name="侦察兵",Combat=10,RangedCombat=0},
  }
  GameInfo.TerrainClasses={
    TERRAIN_CLASS_GRASS={Index=0},
    TERRAIN_CLASS_MOUNTAIN={Index=1},
    TERRAIN_CLASS_PLAINS={Index=2},
    TERRAIN_CLASS_DESERT={Index=3},
    TERRAIN_CLASS_WATER={Index=6},
  }
  Units.GetUnitsInPlot=function() return {} end
  UnitManager.CanStartOperation=function() return false end
  RiverManager=nil

  local function openPage2(unitList,reachMap,visSet,terrMap)
    Players[0].GetUnits=function()
      return {Members=function() local i=0 return function() i=i+1 if unitList[i] then return i,unitList[i] end end end}
    end
    UnitManager.GetReachableMovement=function(u) return reachMap[u:GetID()] or {} end
    PlayersVisibility[0]={
      IsVisible=function(_,x,y) return visSet[x..","..y] and true or false end,
      IsRevealed=function(_,x,y) return visSet[x..","..y] and true or false end,
    }
    Territories={
      GetTerritoryAt=function(idx)
        local t=terrMap[idx]
        if not t then return nil end
        return {GetID=function() return t.id end,GetName=function() return nil end,GetTerrainClass=function() return t.tc or 1 end}
      end
    }
    tick(9)
    assert(pin, "7k expected village pin to exist")
    pin.Ask.click()
    Controls.PageBtn.click()
  end

  -- Helper triangle: A=(0,0) idx=0, B=(0,1) idx=1, V=(1,0) idx=2; fog T:301 at F1=(0,2),F2=(1,2),F3=(-1,2).
  local triVis={["0,0"]=true,["0,1"]=true,["1,0"]=true}
  local triTerr={[3]={id=301,tc=1},[4]={id=301,tc=1},[5]={id=301,tc=1}}
  local function triDefs(bMod,vMod)
    bMod,vMod=bMod or {},vMod or {}
    return {
      {idx=0,x=0,y=0},
      {idx=1,x=0,y=1,mountain=bMod.mountain,hills=bMod.hills,impassable=bMod.impassable,lake=bMod.lake},
      {idx=2,x=1,y=0,mountain=vMod.mountain,hills=vMod.hills,impassable=vMod.impassable,lake=vMod.lake},
      {idx=3,x=0,y=2},
      {idx=4,x=1,y=2},
      {idx=5,x=-1,y=2},
    }
  end

  -- 7k-1a: Picker Leg 1 blocked (B is Mountain) -> rejected!
  makeHexWorld(triDefs({mountain=true}),nil,2)
  local pk1=makeUnit(10,1,0,0,2,1)
  openPage2({pk1},{[10]={1,2}},triVis,triTerr)
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-1a Leg 1 Mountain must be rejected: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- 7k-1b: Picker Leg 1 crosses river (A->B) -> rejected!
  makeHexWorld(triDefs(),{["0>1"]=true,["1>0"]=true},2)
  openPage2({pk1},{[10]={1,2}},triVis,triTerr)
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-1b Leg 1 river crossing must be rejected: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- 7k-2a: Exact repro of Dot's bug — Picker 2 MP, Leg 1 flat (1), Leg 2 crosses river (B->V) -> rejected!
  makeHexWorld(triDefs(),{["1>2"]=true,["2>1"]=true},2)
  openPage2({pk1},{[10]={1,2}},triVis,triTerr)
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-2a Leg 2 river crossing must be rejected: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- 7k-2b: Picker 2 MP, Leg 1 flat (1), Leg 2 enters Hill (cost 2 > rem 1) -> rejected!
  makeHexWorld(triDefs(nil,{hills=true}),nil,2)
  openPage2({pk1},{[10]={1,2}},triVis,triTerr)
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-2b Leg 2 Hill exceeding remaining 1 MP must be rejected: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- 7k-2c: Picker 2 MP, Leg 1 flat (1), Leg 2 is blocked (impassable) -> rejected!
  makeHexWorld(triDefs(nil,{impassable=true}),nil,2)
  openPage2({pk1},{[10]={1,2}},triVis,triTerr)
  assert(not Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-2c Leg 2 impassable must be rejected: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- 7k-3a: Legal triangle detour — Picker 2 MP, A->B flat (1) + B->V flat (1) -> accepted with exact Leg 1 & Leg 2 text!
  makeHexWorld(triDefs(),nil,2)
  openPage2({pk1},{[10]={1,2}},triVis,triTerr)
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-3a Legal flat triangle detour must be accepted: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右上1格",1,true), "7k-3a Leg 1 text mismatch: "..tostring(Controls.Step.text))
  assert(Controls.Hint.text:find("向右下1格",1,true), "7k-3a Leg 2 text mismatch: "..tostring(Controls.Hint.text))
  Controls.PageBtn.click()

  -- 7k-3b: Legal triangle detour — Picker 3 MP, A->B flat (1) + B->V Hill (2) -> accepted (1+2=3 <= 3)!
  makeHexWorld(triDefs(nil,{hills=true}),nil,2)
  local pk3=makeUnit(10,1,0,0,3,1)
  openPage2({pk3},{[10]={1,2}},triVis,triTerr)
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-3b Legal 1+2=3 triangle detour must be accepted: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右上1格",1,true) and Controls.Hint.text:find("向右下1格",1,true),
    "7k-3b route text mismatch: "..tostring(Controls.Step.text).." | "..tostring(Controls.Hint.text))
  Controls.PageBtn.click()

  -- 7k-4a: Legal longer picker detour — Picker 3 MP, A->B->C (2 flat avoiding V) + C->V (1 flat) = 3 MP!
  makeHexWorld({
    {idx=0,x=0,y=0}, {idx=1,x=0,y=1}, {idx=2,x=1,y=1}, {idx=3,x=1,y=0},
    {idx=4,x=2,y=1}, {idx=5,x=2,y=2}, {idx=6,x=3,y=1},
  },nil,3)
  local longPVis={["0,0"]=true,["0,1"]=true,["1,1"]=true,["1,0"]=true}
  local longPTerr={[4]={id=302,tc=1},[5]={id=302,tc=1},[6]={id=302,tc=1}}
  openPage2({pk3},{[10]={1,2,3}},longPVis,longPTerr)
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-4a Longer picker detour must be accepted: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右上1格 → 向右1格",1,true), "7k-4a Leg 1 route text mismatch: "..tostring(Controls.Step.text))
  assert(Controls.Hint.text:find("向左下1格",1,true), "7k-4a Leg 2 route text mismatch: "..tostring(Controls.Hint.text))
  Controls.PageBtn.click()

  -- 7k-4b: Legal longer non-picker detour — scout (3 MP) routes around Mountain (11,0) via (10,1)->(11,1)->(12,0).
  makeHexWorld({
    {idx=0,x=0,y=0}, {idx=1,x=1,y=0},
    {idx=10,x=10,y=0}, {idx=11,x=11,y=0,mountain=true}, {idx=12,x=12,y=0},
    {idx=13,x=10,y=1}, {idx=14,x=11,y=1},
    {idx=15,x=13,y=0}, {idx=16,x=14,y=0}, {idx=17,x=15,y=0},
  },nil,1)
  local detVis={["0,0"]=true,["1,0"]=true,["10,0"]=true,["11,0"]=true,["12,0"]=true,["10,1"]=true,["11,1"]=true}
  local detTerr={[15]={id=303,tc=1},[16]={id=303,tc=1},[17]={id=303,tc=1}}
  local sc3=makeUnit(20,2,10,0,3,1)
  openPage2({pk1,sc3},{[10]={1},[20]={12}},detVis,detTerr)
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-4b Non-picker mountain detour must be accepted: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右上1格 → 向右1格 → 向右下1格",1,true), "7k-4b route text mismatch: "..tostring(Controls.Step.text))
  Controls.PageBtn.click()

  -- 7k-4c: No legal path — walled off by Mountains/Lake -> MUST show "无合法通路", NEVER obstacle-crossing direction!
  makeHexWorld({
    {idx=0,x=0,y=0}, {idx=1,x=1,y=0,mountain=true}, {idx=2,x=0,y=1,lake=true},
    {idx=3,x=0,y=-1,mountain=true}, {idx=4,x=2,y=0},
  },nil,4)
  openPage2({pk1},{[10]={}},{["0,0"]=true,["2,0"]=true},{})
  assert(Controls.Title.text:find("无合法通路",1,true), "7k-4c Walled-off village must display 无合法通路: "..tostring(Controls.Title.text))
  assert(not Controls.Title.text:find("向右1格",1,true), "7k-4c must NOT degrade into obstacle-crossing direction: "..tostring(Controls.Title.text))
  Controls.PageBtn.click()

  -- 7k-5a: Different-cost paths (non-picker 4 MP) — shorter 3-step rough path (2+2+1=5 > 4) vs longer 4-step flat path (1+1+1+1=4 <= 4)!
  makeHexWorld({
    {idx=0,x=0,y=0}, {idx=1,x=1,y=0},
    {idx=10,x=10,y=0},
    {idx=11,x=11,y=0,hills=true}, {idx=12,x=12,y=0,hills=true},
    {idx=13,x=13,y=0},
    {idx=14,x=10,y=1}, {idx=15,x=11,y=1}, {idx=16,x=12,y=1},
    {idx=17,x=14,y=0}, {idx=18,x=15,y=0}, {idx=19,x=16,y=0},
  },nil,1)
  local dcVis={["0,0"]=true,["1,0"]=true,["10,0"]=true,["11,0"]=true,["12,0"]=true,["13,0"]=true,["10,1"]=true,["11,1"]=true,["12,1"]=true}
  local dcTerr={[17]={id=304,tc=1},[18]={id=304,tc=1},[19]={id=304,tc=1}}
  local sc4=makeUnit(20,2,10,0,4,1)
  openPage2({pk1,sc4},{[10]={1},[20]={13}},dcVis,dcTerr)
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-5a Cost-feasible 4-step flat path must be accepted: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右上1格 → 向右1格 → 向右1格 → 向右下1格",1,true),
    "7k-5a route text must follow flat path (NOT rough path): "..tostring(Controls.Step.text))
  assert(not Controls.Step.text:find("向右1格 → 向右1格 → 向右1格",1,true),
    "7k-5a route text must NOT contain rough shortcut: "..tostring(Controls.Step.text))
  Controls.PageBtn.click()

  -- 7k-5a-river: Different-cost paths (non-picker 3 MP) — 2-step river path vs 3-step dry flat path!
  makeHexWorld({
    {idx=0,x=0,y=0}, {idx=1,x=1,y=0},
    {idx=10,x=10,y=0}, {idx=11,x=11,y=0}, {idx=12,x=12,y=0},
    {idx=13,x=10,y=1}, {idx=14,x=11,y=1},
    {idx=15,x=13,y=0}, {idx=16,x=14,y=0}, {idx=17,x=15,y=0},
  },{["11>12"]=true,["12>11"]=true},1)
  openPage2({pk1,sc3},{[10]={1},[20]={12}},detVis,detTerr)
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-5a-river Dry 3-step detour must be accepted: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右上1格 → 向右1格 → 向右下1格",1,true),
    "7k-5a-river route text must follow dry detour: "..tostring(Controls.Step.text))
  Controls.PageBtn.click()

  -- 7k-5b: Different-cost paths (picker 4 MP) — d=0 hill path (2+2+1=5 > 3) vs d=2 flat path (1+1+1=3 <= 3), Leg 2 C->V (1)!
  makeHexWorld({
    {idx=0,x=0,y=1}, {idx=1,x=1,y=1},
    {idx=2,x=1,y=2,hills=true}, {idx=3,x=2,y=2,hills=true},
    {idx=4,x=1,y=0}, {idx=5,x=2,y=0},
    {idx=6,x=2,y=1},
    {idx=7,x=3,y=1}, {idx=8,x=4,y=1}, {idx=9,x=5,y=1},
  },{["2>1"]=true,["1>2"]=true,["3>1"]=true,["1>3"]=true,["4>1"]=true,["1>4"]=true,["5>1"]=true,["1>5"]=true},1)
  local pk4=makeUnit(10,1,0,1,4,1)
  local p5Vis={["0,1"]=true,["1,1"]=true,["1,2"]=true,["2,2"]=true,["1,0"]=true,["2,0"]=true,["2,1"]=true}
  local p5Terr={[7]={id=305,tc=1},[8]={id=305,tc=1},[9]={id=305,tc=1}}
  openPage2({pk4},{[10]={1,2,3,4,5,6}},p5Vis,p5Terr)
  assert(Controls.TurnSummary.text:find("黑盒+1",1,true), "7k-5b Flat Leg 1 + flat Leg 2 picker path must be accepted: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右下1格 → 向右1格 → 向右上1格",1,true),
    "7k-5b route text must follow flat d=2 path (NOT hill d=0 path): "..tostring(Controls.Step.text))
  assert(Controls.Hint.text:find("向左1格",1,true),
    "7k-5b Leg 2 text mismatch: "..tostring(Controls.Hint.text))
  Controls.PageBtn.click()

  -- Restore globals
  GameInfo.Units=origGameUnits
  GameInfo.TerrainClasses=origTC
  Units.GetUnitsInPlot=origUnitsInPlot
  Map.GetAdjacentPlot=origAdj
  Map.GetPlot=origGetPlot
  Map.GetPlotByIndex=origGetPlotByIdx
  Map.GetPlotDistance=origGetDist
  Map.GetPlotCount=origPlotCount
  UnitManager.CanStartOperation=origCanStart
  UnitManager.GetReachableMovement=origGetReach
  Players[0].GetUnits=origPlayers0Units
  PlayersVisibility[0]=origVis0
  Territories=origTerr
  RiverManager=origRiver
  Game.GetRandomSeed=origSeedFn
  Game.GetCurrentGameTurn=origTurnFn
  Controls.Close.click()
end

-- Subcase 7l: Extended combat RNG modeling with direct candidate assertions via VL_TEST_CAPTURE
-- (attack-type classification, ZoC endpoint & river blocking, target~=nil & per-coordinate legality, LOS, siege, city ranged, camp clear +1, picker attack+swap).
do
  local origGameUnits=GameInfo.Units
  local origImps=GameInfo.Improvements
  local origSS=GameInfo.SecretSocieties
  local origUnitsInPlot=Units.GetUnitsInPlot
  local origAdj=Map.GetAdjacentPlot
  local origGetPlot=Map.GetPlot
  local origGetPlotByIdx=Map.GetPlotByIndex
  local origGetDist=Map.GetPlotDistance
  local origPlotCount=Map.GetPlotCount
  local origCanStart=UnitManager.CanStartOperation
  local origGetReach=UnitManager.GetReachableMovement
  local origUnitOps=UnitOperationTypes
  local origPlayers0Units=Players[0].GetUnits
  local origPlayers0Cities=Players[0].GetCities
  local origPlayers0Gov=Players[0].GetGovernors
  local origVis0=PlayersVisibility[0]
  local origSeedFn=Game.GetRandomSeed
  local origTurnFn=Game.GetCurrentGameTurn
  local origCfgGet=GameConfiguration.GetValue
  local origCityMgr=CityManager
  local origCityCmd=CityCommandTypes
  local origTerr=Territories
  local origRiver=RiverManager
  local origCapture=VL_TEST_CAPTURE

  local lastCap=nil
  VL_TEST_CAPTURE=function(c) lastCap=c end

  local function findAction(code)
    if not lastCap or not lastCap.actions then return nil end
    for _,a in ipairs(lastCap.actions) do
      if a.code==code then return a end
    end
    return nil
  end

  local function oddRDirs(y)
    if y%2==0 then
      return {[0]={0,1},[1]={1,0},[2]={0,-1},[3]={-1,-1},[4]={-1,0},[5]={-1,1}}
    end
    return {[0]={1,1},[1]={1,0},[2]={1,-1},[3]={0,-1},[4]={-1,0},[5]={0,1}}
  end
  local function hexDist(x1,y1,x2,y2)
    local q1=x1-math.floor((y1-(y1%2))/2)
    local q2=x2-math.floor((y2-(y2%2))/2)
    local s1=-q1-y1
    local s2=-q2-y2
    return math.max(math.abs(q1-q2),math.abs(y1-y2),math.abs(s1-s2))
  end
  local function stepN(s,n) for _=1,n do s=VLMath.step(s) end return s end

  local function makeStrip(len,mods,riverEdges,hutIdx,campIdx)
    mods=mods or {}
    local byIdx,byKey={},{}
    for x=0,len-1 do
      local m=mods[x] or {}
      local idx=x
      local p={
        GetIndex=function() return idx end,
        GetX=function() return x end,
        GetY=function() return 0 end,
        GetImprovementType=function()
          if idx==hutIdx then return 8 end
          if idx==campIdx then return 9 end
          return -1
        end,
        IsHills=function() return m.hills and true or false end,
        IsMountain=function() return m.mountain and true or false end,
        IsImpassable=function() return m.impassable and true or false end,
        IsWater=function() return m.water and true or false end,
        IsNaturalWonder=function() return false end,
        GetFeatureType=function() return -1 end,
        GetOwner=function() return -1 end,
        IsRiverCrossingToPlot=function(_,other)
          if not other then return false end
          return riverEdges and riverEdges[idx..">"..other:GetIndex()] and true or false
        end,
        IsRiverCrossing=function(_,dir)
          if not riverEdges then return false end
          local off=oddRDirs(0)[dir]
          if not off then return false end
          local np=byKey[(x+off[1])..",0"]
          return np and riverEdges[idx..">"..np:GetIndex()] and true or false
        end,
      }
      byIdx[idx]=p
      byKey[x..",0"]=p
    end
    Map.GetPlotCount=function() return len end
    Map.GetPlotByIndex=function(i) return byIdx[i] end
    Map.GetPlot=function(x,y) return (y==0) and byKey[x..",0"] or nil end
    Map.GetAdjacentPlot=function(x,y,dir)
      if y~=0 then return nil end
      local off=oddRDirs(y)[dir]
      if not off or off[2]~=0 then return nil end
      return byKey[(x+off[1])..",0"]
    end
    Map.GetPlotDistance=hexDist
    return byIdx
  end

  local function mkU(id,ut,x,y,moves)
    return {
      GetID=function() return id end,
      GetUnitType=function() return ut end,
      GetType=function() return ut end,
      GetX=function() return x end,
      GetY=function() return y end,
      GetMovesRemaining=function() return moves end,
      GetDamage=function() return 0 end,
      GetSight=function() return 2 end,
    }
  end

  Game.GetCurrentGameTurn=function() return 20 end
  local pTestL=F.pool(20,true,false,67)
  local sAll,sRangedOnly,sCampOnly=nil,nil,nil
  for s=1,6000 do
    local r0=F.roll(pTestL,s)
    local r1=F.roll(pTestL,stepN(s,1))
    local r2=F.roll(pTestL,stepN(s,2))
    local r4=F.roll(pTestL,stepN(s,4))
    local r5=F.roll(pTestL,stepN(s,5))
    local r6=F.roll(pTestL,stepN(s,6))
    if not sAll and r0 and r1 and r2 and r4 and r5 and r0~=r1 and r0~=r2 and r0~=r4 and r0~=r5 then sAll=s end
    if not sRangedOnly and r0 and r1 and r2 and r2==r0 and r1~=r0 then sRangedOnly=s end
    if not sCampOnly and r0 and r5 and r6 and r5==r0 and r6~=r0 then sCampOnly=s end
    if sAll and sRangedOnly and sCampOnly then break end
  end
  assert(sAll and sRangedOnly and sCampOnly, "Expected seeds for extended combat regression 7l")

  GameInfo.Improvements={IMPROVEMENT_GOODY_HUT={Index=8},IMPROVEMENT_BARBARIAN_CAMP={Index=9}}
  GameInfo.Units={
    [1]={UnitType="UNIT_WARRIOR",Name="勇士",Combat=20,RangedCombat=0,Domain="DOMAIN_LAND"},
    [2]={UnitType="UNIT_SLINGER",Name="投石兵",Combat=5,RangedCombat=15,Range=1,Domain="DOMAIN_LAND"},
    [3]={UnitType="UNIT_ARCHER",Name="弓箭手",Combat=15,RangedCombat=25,Range=2,Domain="DOMAIN_LAND"},
    [4]={UnitType="UNIT_CATAPULT",Name="投石机",Combat=20,RangedCombat=0,Bombard=35,Range=2,Domain="DOMAIN_LAND"},
    [5]={UnitType="UNIT_SCOUT",Name="侦察兵",Combat=10,RangedCombat=0,Domain="DOMAIN_LAND"},
    [6]={UnitType="UNIT_BUILDER",Name="建造者",Combat=0,RangedCombat=0,Domain="DOMAIN_LAND"},
  }
  local enemyWarrior={GetOwner=function() return 63 end,GetUnitType=function() return 1 end}
  local enemySlinger={GetOwner=function() return 63 end,GetUnitType=function() return 2 end}
  local enemyBuilder={GetOwner=function() return 63 end,GetUnitType=function() return 6 end}
  PlayersVisibility[0]={IsVisible=function() return true end,IsRevealed=function() return true end}
  Territories=nil
  RiverManager=nil
  UnitManager.CanStartOperation=function() return false end
  GameConfiguration.GetValue=function() return false end

  local function openP2(uList,reachMap,enemyAtX,enemyObj)
    lastCap=nil
    Players[0].GetUnits=function()
      return {Members=function() local i=0 return function() i=i+1 if uList[i] then return i,uList[i] end end end}
    end
    UnitManager.GetReachableMovement=function(u) return reachMap[u:GetID()] or {} end
    Units.GetUnitsInPlot=function(p)
      if p and enemyAtX~=nil and p:GetX()==enemyAtX then return {enemyObj or enemyWarrior} end
      return {}
    end
    tick(9)
    assert(pin, "7l expected village pin")
    pin.Ask.click()
    Controls.PageBtn.click()
    assert(lastCap, "7l expected VL_TEST_CAPTURE snapshot")
  end

  -- Layout: picker #10 at x=6, village at x=7; attacker #20 at x=0..1.
  Game.GetRandomSeed=function() return sAll end
  local pk=mkU(10,5,6,0,2)

  -- 7l-0: Pure ranged/siege units (with Combat > 0 defense!) MUST NEVER generate direct or move melee candidates.
  makeStrip(9,nil,nil,7,nil)
  for _,ut in ipairs({2,3,4}) do
    local adjU=mkU(20,ut,1,0,2)
    openP2({pk,adjU},{[10]={7},[20]={}},2,enemyWarrior)
    assert(#lastCap.melee==0, "7l-0 unitType "..ut.." must NEVER emit melee candidate!")
  end
  -- Catapult in-place bombardment: CanStartOperation==true with enemy in range -> 0 melee, 1 ranged (targetPlot~=nil).
  UnitOperationTypes={RANGE_ATTACK=101,FOUND_CITY=102,MOVE_TO=103}
  UnitManager.CanStartOperation=function(u,op) return u:GetID()==20 and op==101 end
  local catInPlace=mkU(20,4,1,0,2)
  openP2({pk,catInPlace},{[10]={7},[20]={}},3,enemyWarrior)
  assert(#lastCap.melee==0 and #lastCap.ranged==1 and lastCap.ranged[1].targetPlot and lastCap.ranged[1].targetPlot:GetX()==3,
    "7l-0 Catapult direct bombardment must emit 0 melee and 1 ranged with targetPlot=(3,0)")
  Controls.PageBtn.click()

  -- 7l-0b: Direct ranged MUST NOT emit when targetPlot==nil or when per-coordinate PARAM_X/PARAM_Y rejects target.
  local slInPlace=mkU(20,2,1,0,2)
  openP2({pk,slInPlace},{[10]={7},[20]={}},2,enemyBuilder)
  assert(#lastCap.ranged==0, "7l-0b Slinger facing only civilian must emit 0 ranged candidates")
  openP2({pk,slInPlace},{[10]={7},[20]={}},nil,nil)
  assert(#lastCap.ranged==0, "7l-0b Slinger with no enemy in range must emit 0 ranged candidates")
  UnitOperationTypes={RANGE_ATTACK=101,FOUND_CITY=102,MOVE_TO=103,PARAM_X=1,PARAM_Y=2}
  UnitManager.CanStartOperation=function(u,op,_,params)
    if u:GetID()~=20 or op~=101 then return false end
    if params==nil then return true end
    return false -- reject per-coordinate target
  end
  openP2({pk,slInPlace},{[10]={7},[20]={}},2,enemyWarrior)
  assert(#lastCap.ranged==0, "7l-0b Per-coordinate rejection must emit 0 ranged candidates")
  UnitManager.CanStartOperation=function(u,op,_,params)
    if u:GetID()~=20 or op~=101 then return false end
    if params==nil then return true end
    return params[1]==2 and params[2]==0
  end
  openP2({pk,slInPlace},{[10]={7},[20]={}},2,enemyWarrior)
  assert(#lastCap.ranged==1 and lastCap.ranged[1].targetPlot and lastCap.ranged[1].targetPlot:GetX()==2,
    "7l-0b Valid per-coordinate target (2,0) must emit 1 ranged candidate")
  UnitOperationTypes=origUnitOps
  UnitManager.CanStartOperation=function() return false end
  Controls.PageBtn.click()

  -- 7l-1a: Move-then-melee accepted when target is enemy Slinger (no ZoC!) at (2,0).
  makeStrip(9,nil,nil,7,nil)
  local w0=mkU(20,1,0,0,2)
  openP2({pk,w0},{[10]={7},[20]={1}},2,enemySlinger)
  assert(#lastCap.melee==1 and lastCap.melee[1].dir=="右" and #lastCap.melee[1].moveSteps==1 and lastCap.melee[1].moveSteps[1]=="右",
    "7l-1a expected 1 move-then-melee candidate via 右")
  assert(Controls.TurnSummary.text:find("走近战+2",1,true), "7l-1a expected 走近战+2, got: "..tostring(Controls.TurnSummary.text))
  assert(Controls.Step.text:find("向右1格",1,true) and Controls.Step.text:find("近战攻击",1,true), "7l-1a step text mismatch: "..tostring(Controls.Step.text))
  Controls.PageBtn.click()

  -- 7l-1b: Move-then-melee ALLOWED when staging plot (1,0) enters ZoC of enemy Warrior at (2,0) (leaving 1 MP).
  openP2({pk,w0},{[10]={7},[20]={1}},2,enemyWarrior)
  assert(#lastCap.melee==1 and lastCap.melee[1].dir=="右" and #lastCap.melee[1].moveSteps==1,
    "7l-1b Stopping in enemy Warrior ZoC with remaining MP must ALLOW move-then-melee!")
  Controls.PageBtn.click()

  -- 7l-1b-mid: Passing THROUGH intermediate ZoC plot (1,0) blocked for Infantry, ALLOWED for Cavalry (IgnoreZoC)!
  do
    local zocGrid={}
    local function zKey(x,y) return x..","..y end
    local function addZ(idx,x,y)
      local p={
        GetIndex=function() return idx end,
        GetX=function() return x end,
        GetY=function() return y end,
        GetImprovementType=function() return (idx==7) and 8 or -1 end,
        IsHills=function() return false end,
        IsMountain=function() return false end,
        IsImpassable=function() return false end,
        IsWater=function() return false end,
        IsNaturalWonder=function() return false end,
        GetFeatureType=function() return -1 end,
        GetOwner=function() return -1 end,
        IsRiverCrossingToPlot=function() return false end,
        IsRiverCrossing=function() return false end,
      }
      zocGrid[idx]=p
      zocGrid[zKey(x,y)]=p
    end
    for x=0,8 do addZ(x,x,0) end
    addZ(101,1,1) -- Enemy Warrior A adjacent to intermediate (1,0)
    Map.GetPlotCount=function() return 102 end
    Map.GetPlotByIndex=function(i) return zocGrid[i] end
    Map.GetPlot=function(x,y) return zocGrid[zKey(x,y)] end
    Map.GetAdjacentPlot=function(x,y,dir)
      local off=oddRDirs(y)[dir]
      if not off then return nil end
      return zocGrid[zKey(x+off[1],y+off[2])]
    end
    local origU7,origU8=GameInfo.Units[7],GameInfo.Units[8]
    GameInfo.Units[7]={UnitType="UNIT_HORSEMAN",Name="骑手",Combat=36,RangedCombat=0,Domain="DOMAIN_LAND",PromotionClass="PROMOTION_CLASS_LIGHT_CAVALRY"}
    GameInfo.Units[8]={UnitType="UNIT_KNIGHT",Name="骑士",Combat=50,RangedCombat=0,Domain="DOMAIN_LAND",PromotionClass="PROMOTION_CLASS_HEAVY_CAVALRY"}
    local wMid=mkU(20,1,0,0,3)
    local hMid=mkU(20,7,0,0,3)
    local kMid=mkU(20,8,0,0,3)
    Units.GetUnitsInPlot=function(p)
      if p and ((p:GetX()==1 and p:GetY()==1) or (p:GetX()==3 and p:GetY()==0)) then
        return { (p:GetX()==1) and enemyWarrior or enemySlinger }
      end
      return {}
    end
    -- Check non-cavalry blocked at intermediate (1,0) on path (0,0)->(1,0)->(2,0)
    lastCap=nil
    Players[0].GetUnits=function()
      local ul={pk,wMid}
      return {Members=function() local i=0 return function() i=i+1 if ul[i] then return i,ul[i] end end end}
    end
    UnitManager.GetReachableMovement=function(u) return (u:GetID()==10) and {7} or {2} end
    tick(9) pin.Ask.click() Controls.PageBtn.click()
    assert(#lastCap.melee==0, "7l-1b-mid Non-cavalry passing through intermediate ZoC (1,0) must be blocked!")
    Controls.PageBtn.click()
    -- Check light cavalry (IgnoreZoC) allowed
    lastCap=nil
    Players[0].GetUnits=function()
      local ul={pk,hMid}
      return {Members=function() local i=0 return function() i=i+1 if ul[i] then return i,ul[i] end end end}
    end
    tick(9) pin.Ask.click() Controls.PageBtn.click()
    assert(#lastCap.melee==1 and lastCap.melee[1].stagePlot and lastCap.melee[1].stagePlot:GetX()==2,
      "7l-1b-mid Light cavalry must ignore intermediate ZoC!")
    Controls.PageBtn.click()
    -- Check heavy cavalry (IgnoreZoC) allowed
    lastCap=nil
    Players[0].GetUnits=function()
      local ul={pk,kMid}
      return {Members=function() local i=0 return function() i=i+1 if ul[i] then return i,ul[i] end end end}
    end
    tick(9) pin.Ask.click() Controls.PageBtn.click()
    assert(#lastCap.melee==1 and lastCap.melee[1].stagePlot and lastCap.melee[1].stagePlot:GetX()==2,
      "7l-1b-mid Heavy cavalry must ignore intermediate ZoC!")
    Controls.PageBtn.click()
    GameInfo.Units[7],GameInfo.Units[8]=origU7,origU8
  end

  -- 7l-1c: Move-then-melee ACCEPTED when river separates staging plot (1,0) and enemy Warrior (2,0) (ZoC does not cross river!).
  makeStrip(9,nil,{["1>2"]=true,["2>1"]=true},7,nil)
  openP2({pk,w0},{[10]={7},[20]={1}},2,enemyWarrior)
  assert(#lastCap.melee==1, "7l-1c River between (1,0) and enemy Warrior (2,0) blocks ZoC, must allow move-then-melee!")
  Controls.PageBtn.click()

  -- 7l-1d: Move-then-melee rejected when staging plot is Hill (cost 2, 0 MP left) or crosses river!
  makeStrip(9,{[1]={hills=true}},nil,7,nil)
  openP2({pk,w0},{[10]={7},[20]={1}},2,enemySlinger)
  assert(#lastCap.melee==0, "7l-1d Hill staging with 0 MP left must be rejected!")
  Controls.PageBtn.click()
  makeStrip(9,nil,{["0>1"]=true,["1>0"]=true},7,nil)
  openP2({pk,w0},{[10]={7},[20]={1}},2,enemySlinger)
  assert(#lastCap.melee==0, "7l-1d River staging must be rejected!")
  Controls.PageBtn.click()

  -- 7l-2a: Slinger (2 MP, Range=1) moving to (1,0) adjacent to enemy Warrior at (2,0) -> 0 melee, 1 ranged (stopping in ZoC still permits attacking!).
  Game.GetRandomSeed=function() return sRangedOnly end
  makeStrip(9,nil,nil,7,nil)
  local sl0=mkU(20,2,0,0,2)
  openP2({pk,sl0},{[10]={7},[20]={1}},2,enemyWarrior)
  assert(#lastCap.melee==0 and #lastCap.ranged==1 and lastCap.ranged[1].targetPlot and lastCap.ranged[1].targetPlot:GetX()==2,
    "7l-2a Slinger stopping in enemy Warrior ZoC with remaining MP must emit 0 melee and 1 ranged!")
  assert(Controls.TurnSummary.text:find("走远程+1",1,true), "7l-2a expected 走远程+1, got: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()
  Game.GetRandomSeed=function() return sAll end

  -- 7l-2a2: Slinger (2 MP, Range=1) moving to (1,0) adjacent to enemy Slinger (no ZoC!) -> 0 melee, 1 ranged (走远程+1)!
  Game.GetRandomSeed=function() return sRangedOnly end
  openP2({pk,sl0},{[10]={7},[20]={1}},2,enemySlinger)
  assert(#lastCap.melee==0 and #lastCap.ranged==1 and lastCap.ranged[1].targetPlot and lastCap.ranged[1].targetPlot:GetX()==2,
    "7l-2a2 Slinger vs enemy Slinger must emit 0 melee and 1 ranged with targetPlot=(2,0)")
  assert(Controls.TurnSummary.text:find("走远程+1",1,true), "7l-2a2 expected 走远程+1, got: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()
  Game.GetRandomSeed=function() return sAll end

  -- 7l-2b: Archer (Range=2) at 0 -> flat 1 -> enemy Warrior at 3 (dist 2, no ZoC): Mountain at 2 blocks LOS; flat at 2 accepted!
  local ar0=mkU(20,3,0,0,2)
  makeStrip(9,{[2]={mountain=true}},nil,7,nil)
  openP2({pk,ar0},{[10]={7},[20]={1}},3,enemyWarrior)
  assert(#lastCap.melee==0 and #lastCap.ranged==0, "7l-2b Mountain at 2 must block Archer LOS!")
  Controls.PageBtn.click()
  makeStrip(9,nil,nil,7,nil)
  openP2({pk,ar0},{[10]={7},[20]={1}},3,enemyWarrior)
  assert(#lastCap.melee==0 and #lastCap.ranged==1 and lastCap.ranged[1].targetPlot and lastCap.ranged[1].targetPlot:GetX()==3,
    "7l-2b Clear LOS Archer must emit 0 melee and 1 ranged with targetPlot=(3,0)")
  assert(Controls.TurnSummary.text:find("走远程+1",1,true), "7l-2b expected 走远程+1, got: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()

  -- 7l-2c: Siege unit (Catapult, Bombard=35) must NEVER emit move-then-melee or move-then-ranged!
  local cat0=mkU(20,4,0,0,2)
  makeStrip(9,nil,nil,7,nil)
  openP2({pk,cat0},{[10]={7},[20]={1}},3,enemyWarrior)
  assert(#lastCap.melee==0 and #lastCap.ranged==0, "7l-2c Siege unit must NOT emit move-then-attack candidates!")
  Controls.PageBtn.click()

  -- 7l-3: City ranged strike (LOS + per-coordinate check + conditional 待验 wording on Page 2 only!)
  Players[0].GetCities=function()
    local c={GetID=function() return 77 end,GetX=function() return 2 end,GetY=function() return 0 end,GetName=function() return "测试首都" end}
    return {GetCount=function() return 1 end,Members=function() local done=false return function() if not done then done=true return 1,c end end end}
  end
  CityCommandTypes={RANGE_ATTACK=201}
  CityManager={CanStartCommand=function(_,cmd) return cmd==201 end}
  makeStrip(9,{[3]={mountain=true}},nil,7,nil)
  openP2({pk},{[10]={7}},4,enemyWarrior)
  assert(#lastCap.cityRanged==0, "7l-3 Mountain at 3 must block city ranged LOS!")
  Controls.PageBtn.click()
  CityCommandTypes={RANGE_ATTACK=201,PARAM_X=1,PARAM_Y=2}
  CityManager={CanStartCommand=function(_,cmd,params)
    if cmd~=201 then return false end
    if params==nil then return true end
    return false
  end}
  makeStrip(9,nil,nil,7,nil)
  openP2({pk},{[10]={7}},4,enemyWarrior)
  assert(#lastCap.cityRanged==0, "7l-3 Per-coordinate rejection must block city ranged candidate!")
  Controls.PageBtn.click()
  CityManager={CanStartCommand=function(_,cmd,params)
    if cmd~=201 then return false end
    if params==nil then return true end
    return params[1]==4 and params[2]==0
  end}
  openP2({pk},{[10]={7}},4,enemyWarrior)
  assert(#lastCap.cityRanged==1 and lastCap.cityRanged[1].targetPlot and lastCap.cityRanged[1].targetPlot:GetX()==4,
    "7l-3 Valid target (4,0) must emit 1 cityRanged candidate")
  assert(Controls.TurnSummary.text:find("城防(待验)+1",1,true), "7l-3 expected 城防(待验)+1 (standard), got: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()
  assert(not Controls.TurnSummary.text:find("城防",1,true), "7l-3 city ranged MUST NOT appear on Page 1!")
  GameConfiguration.GetValue=function(k) return k=="GAMEMODE_SECRETSOCIETIES" end
  openP2({pk},{[10]={7}},4,enemyWarrior)
  assert(#lastCap.cityRanged==1 and Controls.TurnSummary.text:find("城防(待验)+4",1,true),
    "7l-3 expected 城防(待验)+4 (Secret Societies), got: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()
  CityManager=origCityMgr
  CityCommandTypes=origCityCmd
  Players[0].GetCities=origPlayers0Cities

  -- 7l-4: Barbarian camp clear Secret Societies +1 branch (both M20 cost=5 and MC20 cost=6!)
  Game.GetRandomSeed=function() return sCampOnly end
  GameConfiguration.GetValue=function(k) return k=="GAMEMODE_SECRETSOCIETIES" end
  GameInfo.SecretSocieties={SECRETSOCIETY_SANGUINE_PACT={Hash=888,Index=1}}
  Players[0].GetGovernors=function() return {IsAwareOfSecretSociety=function() return false end} end
  makeStrip(9,nil,nil,7,2)
  local wCamp=mkU(20,1,1,0,2)
  openP2({pk,wCamp},{[10]={7},[20]={}},2,enemyWarrior)
  local actM,actMC=findAction("M20"),findAction("MC20")
  assert(actM and actM.cost==5 and actMC and actMC.cost==6, "7l-4 expected M20(cost=5) and MC20(cost=6) actions!")
  assert(Controls.TurnSummary.text:find("清营(条件)+6",1,true), "7l-4 expected 清营(条件)+6 branch, got: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()
  GameInfo.SecretSocieties=origSS
  Players[0].GetGovernors=origPlayers0Gov
  GameConfiguration.GetValue=function() return false end

  -- 7l-5: Picker `who` attacks + reachable `u2` swaps in (offered when u2 reachable; excluded from swap combos when u2 unreachable!)
  Game.GetRandomSeed=function() return sAll end
  makeStrip(9,nil,nil,7,nil)
  local pkW=mkU(10,1,6,0,2) -- Warrior adjacent to village (7) AND enemy (5)
  local u2Reach=mkU(20,5,8,0,2) -- Scout also reachable to village (7)
  openP2({pkW,u2Reach},{[10]={7},[20]={7}},5,enemyWarrior)
  assert(#lastCap.melee==1 and lastCap.melee[1].actor:GetID()==10, "7l-5 expected picker #10 melee candidate when u2 reachable")
  assert(Controls.TurnSummary.text:find("近战+2+换",1,true), "7l-5 expected picker attack + u2 swap, got: "..tostring(Controls.TurnSummary.text))
  Controls.PageBtn.click()
  local u2Far=mkU(20,5,0,0,2) -- NOT reachable to village (7)
  openP2({pkW,u2Far},{[10]={7},[20]={}},5,enemyWarrior)
  assert(#lastCap.melee==0, "7l-5 picker must NOT emit swap-combo melee candidate when no other unit can enter village!")
  Controls.PageBtn.click()

  -- 7l-6: Same subtype `id`, DIFFERENT `detail` (e.g. Eureka A -> Eureka B via combat) must appear on Page 2 (NOT POSS_NONE)!
  do
    local origHuts6,origSub6=GameInfo.GoodyHuts,GameInfo.GoodyHutSubTypes
    local origEras6,origBoosts6,origTechs6=GameInfo.Eras,GameInfo.Boosts,GameInfo.Technologies
    local origGetEra6,origGetTechs6=Players[0].GetEra,Players[0].GetTechs
    GameInfo.GoodyHuts=iter({{GoodyHutType="GOODYHUT_SCIENCE",ImprovementType="IMPROVEMENT_GOODY_HUT",Weight=100}})
    GameInfo.GoodyHutSubTypes=iter({{GoodyHut="GOODYHUT_SCIENCE",SubTypeGoodyHut="GOODYHUT_ONE_TECH_BOOST",Weight=100}})
    GameInfo.Eras=iter({{EraType="ERA_ANCIENT",Index=0}})
    GameInfo.Boosts=iter({
      {TechnologyType="TECH_SAILING"},{TechnologyType="TECH_ASTROLOGY"},{TechnologyType="TECH_IRRIGATION"},
      {TechnologyType="TECH_ARCHERY"},{TechnologyType="TECH_WRITING"},{TechnologyType="TECH_MASONRY"},
    })
    GameInfo.Technologies=iter({
      {Index=3,TechnologyType="TECH_SAILING",EraType="ERA_ANCIENT",Name="航海术"},
      {Index=4,TechnologyType="TECH_ASTROLOGY",EraType="ERA_ANCIENT",Name="占星术"},
      {Index=5,TechnologyType="TECH_IRRIGATION",EraType="ERA_ANCIENT",Name="灌溉"},
      {Index=6,TechnologyType="TECH_ARCHERY",EraType="ERA_ANCIENT",Name="箭术"},
      {Index=7,TechnologyType="TECH_WRITING",EraType="ERA_ANCIENT",Name="写作"},
      {Index=8,TechnologyType="TECH_MASONRY",EraType="ERA_ANCIENT",Name="砌砖"},
    })
    Players[0].GetEra=function() return 0 end
    Players[0].GetTechs=function() return {HasTech=function() return false end,HasBoostBeenTriggered=function() return false end,CanTriggerBoost=function() return true end} end
    local pSci=F.pool(20,true,false,67)
    local sDiffDet=nil
    for s=1,2000 do
      local d0=F.rollDetailed(pSci,s,false,Players[0],67)
      local d2=F.rollDetailed(pSci,stepN(s,2),false,Players[0],67)
      if d0 and d2 and d0.id==d2.id and d0.detail~=d2.detail then sDiffDet=s break end
    end
    assert(sDiffDet, "7l-6 expected seed with same tech-boost id and different detail")
    local altDet=F.rollDetailed(pSci,stepN(sDiffDet,2),false,Players[0],67).detail
    Game.GetRandomSeed=function() return sDiffDet end
    makeStrip(9,nil,nil,7,nil)
    local w6=mkU(20,1,1,0,2)
    openP2({pk,w6},{[10]={7},[20]={}},2,enemyWarrior)
    assert(not Controls.Alt.text:find("无额外可能",1,true), "7l-6 must NOT show POSS_NONE when detail changes!")
    assert(Controls.Alt.text:find("同类换项",1,true) and Controls.Alt.text:find(altDet,1,true),
      "7l-6 expected 同类换项 with "..altDet..", got: "..tostring(Controls.Alt.text))
    Controls.PageBtn.click()
    GameInfo.GoodyHuts,GameInfo.GoodyHutSubTypes=origHuts6,origSub6
    GameInfo.Eras,GameInfo.Boosts,GameInfo.Technologies=origEras6,origBoosts6,origTechs6
    Players[0].GetEra,Players[0].GetTechs=origGetEra6,origGetTechs6
  end

  -- 7l-7: Combat nominal offset rolls exact same reward/detail as directRes -> must show 战斗会改种子 (NOT POSS_NONE / RNG+0)!
  do
    Events.LoadScreenClose.run()
    local st7=F.inspect(Players[0],pk,{speed=67,history={},hurt=false})
    local st7H=F.inspect(Players[0],pk,{speed=67,history={},hurt=true})
    local p7=F.poolForState(st7)
    local p7H=F.poolForState(st7H)
    local sSame=nil
    for s=1,6000 do
      local r0=F.rollDetailed(p7,s,st7.secretSocieties,Players[0],st7.speed)
      local r2=F.rollDetailed(p7,stepN(s,2),st7.secretSocieties,Players[0],st7.speed)
      local rH=F.rollDetailed(p7H,s,st7H.secretSocieties,Players[0],st7H.speed)
      if r0 and r2 and rH and r0.id==r2.id and r0.detail==r2.detail and rH.id==r0.id then sSame=s break end
    end
    assert(sSame, "7l-7 expected seed where r0.detail == r2.detail and hurt toggle does not change reward")
    Game.GetRandomSeed=function() return sSame end
    makeStrip(9,nil,nil,7,nil)
    local w7=mkU(20,1,1,0,2)
    openP2({pk,w7},{[10]={7},[20]={}},2,enemyWarrior)
    assert(not Controls.Alt.text:find("无额外可能",1,true) and not Controls.Step.text:find("RNG+0",1,true),
      "7l-7 must NOT emit POSS_NONE/RNG+0 when combat exists: "..tostring(Controls.Alt.text).." | "..tostring(Controls.Step.text))
    assert(Controls.Alt.text:find("战斗会改种子",1,true),
      "7l-7 expected 战斗会改种子, got: "..tostring(Controls.Alt.text))
    Controls.PageBtn.click()
  end

  -- 7l-8: Picker `who` alone can attack (reachableCount==1 AND reachableCount==0) -> Page 2 surfaces self-attack instead of POSS_NONE!
  do
    Game.GetRandomSeed=function() return sAll end
    makeStrip(9,nil,nil,7,nil)
    local pkAlone=mkU(10,1,6,0,2) -- reachable to village (7), adjacent to enemy (5)
    local u2Far8=mkU(20,5,0,0,2)  -- unreachable to village (7)
    openP2({pkAlone,u2Far8},{[10]={7},[20]={}},5,enemyWarrior)
    assert(#lastCap.melee==0, "7l-8 reachableCount==1 must keep #lastCap.melee==0 for swap combos")
    assert(not Controls.Alt.text:find("无额外可能",1,true) and Controls.Alt.text:find("本单位近战+2",1,true),
      "7l-8 reachableCount==1 expected 本单位近战+2, got: "..tostring(Controls.Alt.text))
    Controls.PageBtn.click()

    local pkUnreach=mkU(10,1,5,0,2) -- 2 hexes from village (7) -> unreachableCount==0, adjacent to enemy (4)
    openP2({pkUnreach},{[10]={}},4,enemyWarrior)
    assert(not Controls.Alt.text:find("无额外可能",1,true) and Controls.Alt.text:find("本单位近战+2",1,true),
      "7l-8 reachableCount==0 expected 本单位近战+2, got: "..tostring(Controls.Alt.text))
    Controls.PageBtn.click()

    -- 7l-8b: Exact repro of Dot's onlyActorId leak — picker #10 has NO enemy nearby, other units #20 (Warrior) and #21 (Archer) DO.
    -- selfMelee and selfRanged MUST remain strictly empty (never leak #20 or #21!).
    local origUnitOps8,origCanStart8=UnitOperationTypes,UnitManager.CanStartOperation
    local origUnitsPlot8=Units.GetUnitsInPlot
    local origUnitsFn8,origReachFn8=Players[0].GetUnits,UnitManager.GetReachableMovement
    local function openP2Custom(uList,reachMap,plotFn)
      lastCap=nil
      Players[0].GetUnits=function()
        return {Members=function() local i=0 return function() i=i+1 if uList[i] then return i,uList[i] end end end}
      end
      UnitManager.GetReachableMovement=function(u) return reachMap[u:GetID()] or {} end
      Units.GetUnitsInPlot=plotFn
      tick(9)
      assert(pin, "7l-8b/c expected village pin")
      pin.Ask.click()
      Controls.PageBtn.click()
      assert(lastCap, "7l-8b/c expected VL_TEST_CAPTURE snapshot")
    end
    makeStrip(9,nil,nil,7,nil)
    UnitOperationTypes={RANGE_ATTACK=101,FOUND_CITY=102,MOVE_TO=103}
    UnitManager.CanStartOperation=function(u,op) return u:GetID()==21 and op==101 end
    local pkSafe=mkU(10,5,6,0,2)   -- Scout at (6,0), reachable to (7,0), no enemy nearby
    local wOther=mkU(20,1,1,0,2)   -- Warrior at (1,0), adjacent to enemy at (2,0)
    local arOther=mkU(21,3,0,0,2)  -- Archer at (0,0), Range=2, enemy at (2,0)
    openP2Custom({pkSafe,wOther,arOther},{[10]={7},[20]={},[21]={}},function(p)
      if p and p:GetX()==2 then return {enemyWarrior} end
      return {}
    end)
    assert(#lastCap.selfMelee==0 and #lastCap.selfRanged==0,
      "7l-8b onlyActorId leaked other units into selfMelee/selfRanged: selfM="..#lastCap.selfMelee.." selfR="..#lastCap.selfRanged)
    assert(#lastCap.melee==1 and lastCap.melee[1].actor:GetID()==20,
      "7l-8b expected melee candidate strictly for #20")
    assert(#lastCap.ranged==1 and lastCap.ranged[1].actor:GetID()==21,
      "7l-8b expected ranged candidate strictly for #21")
    Controls.PageBtn.click()
    UnitOperationTypes=origUnitOps8
    UnitManager.CanStartOperation=origCanStart8

    -- 7l-8c: Both picker #10 AND other unit #20 have attack targets — verify strict actor-ID separation for reachableCount==1 and 0!
    local pkBoth1=mkU(10,1,6,0,2)  -- Warrior at (6,0), reachable to (7,0), adjacent to enemy at (5,0)
    local twoEnemies=function(p)
      if p and (p:GetX()==2 or p:GetX()==5) then return {enemyWarrior} end
      return {}
    end
    openP2Custom({pkBoth1,wOther},{[10]={7},[20]={}},twoEnemies)
    assert(#lastCap.selfMelee>=1, "7l-8c reachableCount==1 expected selfMelee for #10")
    for _,m in ipairs(lastCap.selfMelee) do
      assert(m.actor:GetID()==10, "7l-8c selfMelee must contain ONLY #10, got #"..tostring(m.actor:GetID()))
    end
    for _,r in ipairs(lastCap.selfRanged) do
      assert(r.actor:GetID()==10, "7l-8c selfRanged must contain ONLY #10, got #"..tostring(r.actor:GetID()))
    end
    assert(#lastCap.melee>=1, "7l-8c reachableCount==1 expected melee for #20")
    for _,m in ipairs(lastCap.melee) do
      assert(m.actor:GetID()==20, "7l-8c melee must contain ONLY #20, got #"..tostring(m.actor:GetID()))
    end
    Controls.PageBtn.click()

    local pkBoth0=mkU(10,1,4,0,2)  -- Warrior at (4,0), unreachable to (7,0), adjacent to enemy at (5,0)
    openP2Custom({pkBoth0,wOther},{[10]={},[20]={}},twoEnemies)
    assert(#lastCap.selfMelee>=1, "7l-8c reachableCount==0 expected selfMelee for #10")
    for _,m in ipairs(lastCap.selfMelee) do
      assert(m.actor:GetID()==10, "7l-8c(0) selfMelee must contain ONLY #10, got #"..tostring(m.actor:GetID()))
    end
    for _,r in ipairs(lastCap.selfRanged) do
      assert(r.actor:GetID()==10, "7l-8c(0) selfRanged must contain ONLY #10, got #"..tostring(r.actor:GetID()))
    end
    assert(#lastCap.melee>=1, "7l-8c reachableCount==0 expected melee for #20")
    for _,m in ipairs(lastCap.melee) do
      assert(m.actor:GetID()==20, "7l-8c(0) melee must contain ONLY #20, got #"..tostring(m.actor:GetID()))
    end
    Controls.PageBtn.click()

    Units.GetUnitsInPlot=origUnitsPlot8
    Players[0].GetUnits=origUnitsFn8
    UnitManager.GetReachableMovement=origReachFn8
  end

  -- 7l-9: Engine UnitManager.GetOperationTargets (Range 3) & ungarrisoned enemy City melee target!
  do
    local origOpRes9,origGetOpTargets9=UnitOperationResults,UnitManager.GetOperationTargets
    local origU9,origDip9=GameInfo.Units[9],Players[0].GetDiplomacy
    GameInfo.Units[9]={UnitType="UNIT_ARCHER_R3",Name="长弓手",Combat=20,RangedCombat=35,Range=3,Domain="DOMAIN_LAND"}
    UnitOperationTypes={RANGE_ATTACK=101,FOUND_CITY=102,MOVE_TO=103}
    UnitOperationResults={PLOTS=1,MODIFIERS=2,MODIFIER_IS_TARGET=99}
    UnitManager.CanStartOperation=function(u,op) return u:GetID()==20 and op==101 end
    UnitManager.GetOperationTargets=function(u,op)
      if u:GetID()==20 and op==101 then
        return {[1]={4},[2]={99}}
      end
      return nil
    end
    makeStrip(9,nil,nil,7,nil)
    local ar3=mkU(20,9,1,0,2)
    openP2({pk,ar3},{[10]={7},[20]={}},4,enemyWarrior)
    assert(#lastCap.ranged==1 and lastCap.ranged[1].targetPlot and lastCap.ranged[1].targetPlot:GetX()==4,
      "7l-9 GetOperationTargets must accept Range 3 target (4,0)")
    Controls.PageBtn.click()
    UnitOperationResults=origOpRes9
    UnitManager.GetOperationTargets=origGetOpTargets9
    UnitManager.CanStartOperation=function() return false end
    UnitOperationTypes=origUnitOps
    GameInfo.Units[9]=origU9

    -- Ungarrisoned enemy City at (2,0) owned by player 1 at war with player 0
    local cityStrip=makeStrip(9,nil,nil,7,nil)
    cityStrip[2].IsCity=function() return true end
    cityStrip[2].GetOwner=function() return 1 end
    Players[0].GetDiplomacy=function() return {IsAtWarWith=function(_,ow) return ow==1 end} end
    local wCity=mkU(20,1,1,0,2)
    openP2({pk,wCity},{[10]={7},[20]={}},nil,nil)
    assert(#lastCap.melee==1 and lastCap.melee[1].dir=="右",
      "7l-9 Ungarrisoned enemy City must emit melee attack candidate")
    Controls.PageBtn.click()
    Players[0].GetDiplomacy=origDip9
  end

  -- 7l-10: CombatVisBegin calibration MUST ignore AI-turn combats and accept active-player-turn combats!
  do
    local origTurnActive=Players[0].IsTurnActive
    Events.LoadScreenClose.run()
    GameConfiguration.GetValue=function() return false end
    Game.GetRandomSeed=function() return sAll end
    makeStrip(9,nil,nil,7,nil)
    local wCal=mkU(20,1,1,0,2)
    Players[0].IsTurnActive=function() return false end
    openP2({pk,wCal},{[10]={7},[20]={}},2,enemyWarrior)
    Game.GetRandomSeed=function() return stepN(sAll,5) end
    Events.CombatVisBegin.run()
    Game.GetRandomSeed=function() return sAll end
    openP2({pk,wCal},{[10]={7},[20]={}},2,enemyWarrior)
    local actAI=findAction("M20")
    assert(actAI and actAI.cost==2, "7l-10 AI-turn CombatVisBegin must NOT corrupt melee cost to 5, got: "..tostring(actAI and actAI.cost))
    Controls.PageBtn.click()

    -- Now simulate active-player-turn CombatVisBegin with +5 delta
    Players[0].IsTurnActive=function() return true end
    Game.GetRandomSeed=function() return sAll end
    openP2({pk,wCal},{[10]={7},[20]={}},2,enemyWarrior)
    Game.GetRandomSeed=function() return stepN(sAll,5) end
    Events.CombatVisBegin.run()
    Game.GetRandomSeed=function() return sAll end
    openP2({pk,wCal},{[10]={7},[20]={}},2,enemyWarrior)
    local actP=findAction("M20")
    assert(actP and actP.cost==5, "7l-10 Player-turn CombatVisBegin(+5) must calibrate melee cost to 5, got: "..tostring(actP and actP.cost))
    Controls.PageBtn.click()

    Events.LoadScreenClose.run()
    Players[0].IsTurnActive=origTurnActive
  end

  -- Restore globals
  VL_TEST_CAPTURE=origCapture
  GameInfo.Units=origGameUnits
  GameInfo.Improvements=origImps
  GameInfo.SecretSocieties=origSS
  Units.GetUnitsInPlot=origUnitsInPlot
  Map.GetAdjacentPlot=origAdj
  Map.GetPlot=origGetPlot
  Map.GetPlotByIndex=origGetPlotByIdx
  Map.GetPlotDistance=origGetDist
  Map.GetPlotCount=origPlotCount
  UnitManager.CanStartOperation=origCanStart
  UnitManager.GetReachableMovement=origGetReach
  UnitOperationTypes=origUnitOps
  Players[0].GetUnits=origPlayers0Units
  Players[0].GetCities=origPlayers0Cities
  Players[0].GetGovernors=origPlayers0Gov
  PlayersVisibility[0]=origVis0
  Game.GetRandomSeed=origSeedFn
  Game.GetCurrentGameTurn=origTurnFn
  GameConfiguration.GetValue=origCfgGet
  CityManager=origCityMgr
  CityCommandTypes=origCityCmd
  Territories=origTerr
  RiverManager=origRiver
  Controls.Close.click()
end

-- Subcase 8: Draggable panel position, screen clamping, and persistence across re-opens.
do
  local origDrag,origUIMgr,origLuaEvents=Drag,UIManager,LuaEvents
  local origSetOffset=Controls.Panel.SetOffsetVal
  local origGetSX,origGetSY=Controls.Panel.GetSizeX,Controls.Panel.GetSizeY
  local origReg=Controls.PanelDrag.RegisterCallback
  local cbs={}
  local curMX,curMY=0,0
  local ox,oy=nil,nil
  local mapDragDisabled=false
  Drag={eDown=1,eDrag=2,eDrop=3}
  LuaEvents={Tutorial_DisableMapDrag=function(v) mapDragDisabled=v end}
  UIManager={
    GetScreenSizeVal=function() return 1920,1080 end,
    GetMousePos=function() return curMX,curMY end
  }
  Controls.Panel.SetOffsetVal=function(_,x,y) ox,oy=x,y end
  Controls.Panel.GetSizeX=function() return 468 end
  Controls.Panel.GetSizeY=function() return 416 end
  Controls.PanelDrag.RegisterCallback=function(_,ev,fn) cbs[ev]=fn end
  pin.Ask.click()
  assert(ox==24 and oy==132, "Default panel offset must be (24,132) away from City Production, got "..tostring(ox)..","..tostring(oy))
  assert(cbs[1] and cbs[2] and cbs[3], "PanelDrag must register eDown/eDrag/eDrop callbacks")
  curMX,curMY=100,150
  cbs[1]()
  curMX,curMY=350,270
  cbs[2]()
  assert(ox==274 and oy==252, "Dragged panel offset expected (274,252), got "..tostring(ox)..","..tostring(oy))
  assert(mapDragDisabled==true, "Map drag must be disabled while dragging panel")
  curMX,curMY=5000,-500
  cbs[2]()
  assert(ox==1444 and oy==36, "Clamped panel offset expected (1444,36), got "..tostring(ox)..","..tostring(oy))
  cbs[3]()
  assert(mapDragDisabled==false, "Map drag must be re-enabled on drop")
  pin.Ask.click()
  assert(ox==1444 and oy==36, "Panel offset must persist across re-opens, got "..tostring(ox)..","..tostring(oy))
  -- Mid-drag close() MUST restore map drag even if eDrop never fires!
  curMX,curMY=100,100
  cbs[1]()
  curMX,curMY=120,120
  cbs[2]()
  assert(mapDragDisabled==true, "Expected map drag disabled mid-drag before close()")
  Controls.Close.click()
  assert(mapDragDisabled==false, "close() mid-drag must restore map drag!")
  -- Mid-drag invalidate() (e.g. LocalPlayerTurnBegin) MUST restore map drag even if eDrop never fires!
  pin.Ask.click()
  curMX,curMY=100,100
  cbs[1]()
  curMX,curMY=120,120
  cbs[2]()
  assert(mapDragDisabled==true, "Expected map drag disabled mid-drag before invalidate()")
  Events.LocalPlayerTurnBegin.run()
  assert(mapDragDisabled==false, "invalidate() mid-drag must restore map drag!")
  Drag,UIManager,LuaEvents=origDrag,origUIMgr,origLuaEvents
  Controls.Panel.SetOffsetVal=origSetOffset
  Controls.Panel.GetSizeX,Controls.Panel.GetSizeY=origGetSX,origGetSY
  Controls.PanelDrag.RegisterCallback=origReg
  Controls.Close.click()
end

print=original
Game.GetRandomSeed=function() return nil end
pin.Ask.click()
assert(Controls.Forecast.text=="暂无可用推算")
print("Forecast UI, live eligibility, planner, city, turn, damage, missing seed and exclusions passed")
