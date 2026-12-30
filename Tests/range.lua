local plots={}
Map.GetGridSize=function() return 24,16 end
Map.GetPlot=function(x,y)
  assert(x>=0 and x<24 and y>=0 and y<16)
  local k=y*24+x
  if not plots[k] then
    plots[k]={GetX=function() return x end,GetY=function() return y end,
      GetImprovementType=function(self) return self.hut end}
  end
  return plots[k]
end
GameInfo.Terrains={TERRAIN_GRASS={Index=1},TERRAIN_COAST={Index=2},TERRAIN_OCEAN={Index=3}}
local function blank() end
TerrainBuilder={SetTerrainType=function(p,t) p.t=t end,AnalyzeChokepoints=blank,StampContinents=blank}
AreaBuilder={Recalculate=blank}
ImprovementBuilder={SetImprovementType=function(p,h,owner) assert(p.t==1 and owner==-1) p.hut=h end}
PlayerManager={GetAliveMajorIDs=function() return {1,0} end,GetAliveMinorIDs=function() return {2,3,4} end}
for i=0,4 do
 Players[i]={IsHuman=function() return i==0 end,SetStartingPlot=function(self,p) self.start=p end,
 GetStartingPlot=function(self) return self.start end}
end
local properties={}
Game.GetProperty=function(k) return properties[k] end
Game.SetProperty=function(k,v) properties[k]=v end
local count=0
UnitManager.InitUnit=function(id,kind,x,y)
  assert(id==0 and kind=="UNIT_SCOUT" and x==7)
  assert(Map.GetPlot(x-1,y).hut==8 and Map.GetPlot(x+1,y).hut==8)
  count=count+1
  return {GetID=function() return count end}
end
dofile("VillageRange.lua")
dofile("RangeStart.lua")
assert(GetMapInitData().Width==24 and not GetMapInitData().WrapX)
GenerateMap()
local total,huts=0,0
for _,p in pairs(plots) do
 total=total+1
 if p.hut then huts=huts+1 end
end
assert(total==384 and huts==6 and Players[0].start==Map.GetPlot(3,8))
Events.PlayerTurnActivated.run(1)
assert(count==0)
Map.GetPlot(6,4).hut=nil
Events.PlayerTurnActivated.run(0)
assert(count==0)
Map.GetPlot(6,4).hut=8
Events.PlayerTurnActivated.run(0)
Events.PlayerTurnActivated.run(0)
assert(count==3)
assert(ExposedMembers.VLHistoryFirstTurn()==1)
Game.GetCurrentGameTurn=function() return 12 end
assert(ExposedMembers.VLHistoryFirstTurn()==1, "History coverage must survive turn changes")
properties["VL_HIST_FIRST_OBSERVED_TURN"]=nil
assert(ExposedMembers.VLHistoryFirstTurn()==nil, "Uninitialized history must remain unknown")
Events.PlayerTurnActivated.run(0)
assert(ExposedMembers.VLHistoryFirstTurn()==12, "Late installation must record its actual first observed turn")
Game.GetCurrentGameTurn=function() return 1 end
print("Map: 384 plots, 6 huts, 3 scouts; reload guard passed")
