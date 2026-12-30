-- The layout fingerprint prevents changes to ordinary games.
local function setup(id)
  local w,h=Map.GetGridSize()
  if w~=24 or h~=16 or Game.GetCurrentGameTurn()>1 then return end
  local player=Players[id]
  if not player or not player:IsHuman() or Game.GetProperty("VL_RANGE_STARTED") then return end
  local start=player:GetStartingPlot()
  if not start or start:GetX()~=3 or start:GetY()~=8 then return end
  local hut=GameInfo.Improvements.IMPROVEMENT_GOODY_HUT.Index
  for _,y in ipairs({4,8,12}) do
    for _,x in ipairs({6,8}) do
      if Map.GetPlot(x,y):GetImprovementType()~=hut then
        print("VL|RANGE|missing_hut|"..x.."|"..y)
        return
      end
    end
  end
  Game.SetProperty("VL_RANGE_STARTED",true)
  for _,y in ipairs({4,8,12}) do
    local u=UnitManager.InitUnit(id,"UNIT_SCOUT",7,y)
    print("VL|RANGE|scout|"..y.."|"..tostring(u and u:GetID() or "failed"))
  end
end
Events.PlayerTurnActivated.Add(setup)
