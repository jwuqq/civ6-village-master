-- Gameplay-side RNG probe, action delta logger, and persistent goody-hut history.
local function read()
  local ok,x=pcall(function() return Game.GetRandomSeed() end)
  if ok and type(x)=="number" then return x end
end
if ExposedMembers then ExposedMembers.VLRead=read end

local function stepSeed(s)
  local lo=s%65536
  local hi=math.floor((s%4294967296)/65536)
  local x=20077*lo+12345
  return x%65536+65536*((math.floor(x/65536)+16838*lo+20077*hi)%65536)
end
local function offsetSeed(a,b,limit)
  if type(a)~="number" or type(b)~="number" then return "NA" end
  local target=b%4294967296
  local cur=a%4294967296
  for i=0,(limit or 256) do
    if cur==target then return tostring(i) end
    cur=stepSeed(cur)
  end
  return ">256"
end

local function groupTypeByHash(groupHash)
  if not GameInfo or not GameInfo.GoodyHuts then return nil end
  local ok,found=pcall(function()
    for row in GameInfo.GoodyHuts() do
      if row.Hash==groupHash or (DB and DB.MakeHash and DB.MakeHash(row.GoodyHutType)==groupHash) then
        return row.GoodyHutType
      end
    end
  end)
  return ok and found or nil
end

local function getHistory(player)
  local out={}
  if not Game or not Game.GetProperty or not GameInfo or not GameInfo.GoodyHuts then return out end
  pcall(function()
    for row in GameInfo.GoodyHuts() do
      if row.ImprovementType=="IMPROVEMENT_GOODY_HUT" and (row.Weight or 0)>0 then
        local c=Game.GetProperty("VL_HIST_"..tostring(player).."_"..row.GoodyHutType)
        if type(c)=="number" and c>0 then out[row.GoodyHutType]=c end
      end
    end
  end)
  return out
end
local function firstObservedTurn()
  if not Game or not Game.GetProperty or not Game.SetProperty then return nil end
  local ok,result=pcall(function()
    local v=Game.GetProperty("VL_HIST_FIRST_OBSERVED_TURN")
    if type(v)=="number" then return v end
    local t=Game.GetCurrentGameTurn()
    if type(t)=="number" and t>=0 then
      Game.SetProperty("VL_HIST_FIRST_OBSERVED_TURN",t)
      return t
    end
  end)
  return ok and result or nil
end
firstObservedTurn()
if ExposedMembers then
  ExposedMembers.VLGetHistory=getHistory
  ExposedMembers.VLHistoryFirstTurn=function()
    if not Game or not Game.GetProperty then return nil end
    local ok,v=pcall(Game.GetProperty,"VL_HIST_FIRST_OBSERVED_TURN")
    if ok and type(v)=="number" then return v end
  end
end
pcall(function() Events.PlayerTurnActivated.Add(firstObservedTurn) end)

local function resolveActivePlayer(player)
  if type(player)=="number" and player>=0 then return player end
  if PlayerManager and PlayerManager.GetAliveIDs and Players then
    for _,pid in ipairs(PlayerManager.GetAliveIDs()) do
      local p=Players[pid]
      if p and p.IsTurnActive and p:IsTurnActive() then return pid end
    end
  end
  return player
end

local function recordHistory(player,groupHash)
  if not Game or not Game.SetProperty or not Game.GetProperty then return end
  firstObservedTurn()
  local gType=groupTypeByHash(groupHash)
  if not gType then return end
  local pid=resolveActivePlayer(player)
  local key="VL_HIST_"..tostring(pid).."_"..gType
  local count=(Game.GetProperty(key) or 0)+1
  Game.SetProperty(key,count)
  print("VL|HIST|"..tostring(pid).."|"..gType.."|"..tostring(count))
end

local lastSeed=read()
local seq=0
local function logDelta(name,now)
  if lastSeed~=nil and now~=nil and now~=lastSeed then
    local d=offsetSeed(lastSeed,now,256)
    print(table.concat({"VL","DELTA",name,tostring(Game.GetCurrentGameTurn()),tostring(lastSeed),tostring(now),d},"|"))
  end
  if now~=nil then lastSeed=now end
end

local function track(name,onFire)
  local ok,err=pcall(function()
    Events[name].Add(function(...)
      seq=seq+1
      local now=read()
      local fields={"VL",name,tostring(seq),tostring(Game.GetCurrentGameTurn()),tostring(now or "NA")}
      for i=1,select("#",...) do fields[#fields+1]=tostring((select(i,...))) end
      print(table.concat(fields,"|"))
      logDelta(name,now)
      if onFire then pcall(onFire,...) end
    end)
  end)
  if not ok then print("VL|missing|"..name.."|"..tostring(err)) end
end

local function logSocietyState(player,tag)
  pcall(function()
    local p=Players and Players[player]
    local gov=p and p.GetGovernors and p:GetGovernors()
    local mem=gov and gov.GetSecretSociety and gov:GetSecretSociety()
    local memName="NONE"
    local voidAware="NA"
    if GameInfo and GameInfo.SecretSocieties then
      if mem and mem~=-1 then
        local row=GameInfo.SecretSocieties[mem]
        if row and row.SecretSocietyType then memName=row.SecretSocietyType else memName=tostring(mem) end
      end
      local void=GameInfo.SecretSocieties["SECRETSOCIETY_VOIDSINGERS"]
      if void and gov and gov.IsAwareOfSecretSociety then
        local key=void.Hash or void.Index
        if key~=nil then voidAware=tostring(gov:IsAwareOfSecretSociety(key)) end
      end
    end
    print(table.concat({"VL","SOCIETY",tag or "check",tostring(player),tostring(Game.GetCurrentGameTurn()),memName,"voidAware="..voidAware},"|"))
  end)
end

track("UnitMoveComplete")
track("GoodyHutReward",function(player,unit,group,sub)
  recordHistory(player,group)
  logSocietyState(player,"hut")
end)
for _,ev in ipairs({"CityAddedToMap","DiplomacyMeet","UnitPromoted","UnitDamageChanged","CombatVisBegin"}) do
  pcall(function()
    if Events[ev] and Events[ev].Add then
      Events[ev].Add(function(...)
        local now=read()
        logDelta(ev,now)
      end)
    end
  end)
end

-- Dump active GoodyHut ruleset fingerprint & 3-mode GameConfiguration values once on load.
pcall(function()
  if GameInfo and GameInfo.GoodyHuts and GameInfo.GoodyHutSubTypes then
    local gCount,sCount=0,0
    for g in GameInfo.GoodyHuts() do
      if g.ImprovementType=="IMPROVEMENT_GOODY_HUT" and (g.Weight or 0)>0 then gCount=gCount+1 end
    end
    for r in GameInfo.GoodyHutSubTypes() do
      if (r.Weight or 0)>0 then sCount=sCount+1 end
    end
    print("VL|RULES|"..tostring(gCount).."|"..tostring(sCount))
  end
  if GameConfiguration and GameConfiguration.GetValue then
    local clans=tostring(GameConfiguration.GetValue("GAMEMODE_BARBARIAN_CLANS"))
    local secret=tostring(GameConfiguration.GetValue("GAMEMODE_SECRETSOCIETIES"))
    local mono=tostring(GameConfiguration.GetValue("GAMEMODE_MONOPOLIES"))
    local ruleset=tostring(GameConfiguration.GetValue("RULESET"))
    local speedHash=GameConfiguration.GetGameSpeedType and GameConfiguration.GetGameSpeedType()
    local speedInfo=speedHash and GameInfo and GameInfo.GameSpeeds and GameInfo.GameSpeeds[speedHash]
    local speedType=speedInfo and speedInfo.GameSpeedType or "UNKNOWN"
    local speedMult=speedInfo and speedInfo.CostMultiplier or "NA"
    print(table.concat({"VL","MODES","ruleset="..ruleset,"speedHash="..tostring(speedHash or "NA"),"speedType="..tostring(speedType),"costMult="..tostring(speedMult),"clans="..clans,"secret="..secret,"monopolies="..mono},"|"))
  end
end)
-- Temporary 100-pickup live benchmark helper (ONLY active on 24x16 VillageRange when VL_BENCH100_ENABLED=true).
local VL_BENCH100_ENABLED=false
if ExposedMembers then
  ExposedMembers.VLBenchEnabled=function() return VL_BENCH100_ENABLED end
  ExposedMembers.VLBenchPrep=function(playerId,unitId,hutX,hutY,damage)
    if not VL_BENCH100_ENABLED then return false,"disabled" end
    local w,h=Map.GetGridSize()
    if w~=24 or h~=16 then return false,"not_range" end
    local u=UnitManager.GetUnit(playerId,unitId)
    if not u then return false,"no_unit" end
    local p=Map.GetPlot(hutX,hutY)
    if not p then return false,"no_plot" end
    local hutIdx=GameInfo.Improvements.IMPROVEMENT_GOODY_HUT.Index
    ImprovementBuilder.SetImprovementType(p,hutIdx,-1)
    if type(damage)=="number" and u.SetDamage then u:SetDamage(damage) end
    local curM=u:GetMovesRemaining() or 0
    if curM<3 then UnitManager.ChangeMovesRemaining(u,3-curM) end
    return true
  end
end

print("VL|probe|"..tostring(lastSeed or "NA"))
