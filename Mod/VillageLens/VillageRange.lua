-- Deterministic two-island map. Persist the terrain and huts in the save.
function GetMapInitData(size)
  return {Width=24,Height=16,WrapX=false}
end

function GenerateMap()
  local w,h=Map.GetGridSize()
  assert(w==24 and h==16,"VillageRange requires 24x16")
  local majors=PlayerManager.GetAliveMajorIDs()
  local minors=PlayerManager.GetAliveMinorIDs()
  assert(#majors>=1 and #majors<=2 and #minors<=4,"VillageRange: choose Duel, 0 city-states")
  local grass=GameInfo.Terrains.TERRAIN_GRASS.Index
  local coast=GameInfo.Terrains.TERRAIN_COAST.Index
  local ocean=GameInfo.Terrains.TERRAIN_OCEAN.Index
  for y=0,h-1 do
    for x=0,w-1 do
      local land=(x>=1 and x<=11 or x>=16 and x<=22) and y>=1 and y<=14
      local water=(x==13 or x==14) and ocean or coast
      TerrainBuilder.SetTerrainType(Map.GetPlot(x,y),land and grass or water)
    end
  end
  AreaBuilder.Recalculate()
  TerrainBuilder.AnalyzeChokepoints()
  TerrainBuilder.StampContinents()
  local west=majors[1]
  for _,id in ipairs(majors) do
    if Players[id]:IsHuman() then west=id break end
  end
  for _,id in ipairs(majors) do
    Players[id]:SetStartingPlot(Map.GetPlot(id==west and 3 or 19,8))
  end
  local spots={{17,3},{21,12},{21,3},{17,12}}
  for i,id in ipairs(minors) do
    Players[id]:SetStartingPlot(Map.GetPlot(spots[i][1],spots[i][2]))
  end
  local hut=GameInfo.Improvements.IMPROVEMENT_GOODY_HUT.Index
  for _,y in ipairs({4,8,12}) do
    for _,x in ipairs({6,8}) do
      ImprovementBuilder.SetImprovementType(Map.GetPlot(x,y),hut,-1)
    end
  end
  print("VL|RANGE|generated|24x16|"..west)
end
