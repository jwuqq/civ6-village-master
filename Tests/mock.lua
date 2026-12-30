function include(n) if n~="InstanceManager" then dofile(n..".lua") end end
local function widget()
 local w={}
 function w:SetText(t) self.text=t end
 function w:SetHide(v) self.hidden=v end
 function w:RegisterCallback(_,f) self.click=f end
 function w:SetWorldPositionVal() end
 function w:SetToolTipString() end
 return w
end
Controls=setmetatable({},{__index=function(t,k) t[k]=widget() return t[k] end})
Events=setmetatable({},{__index=function(t,k) t[k]={Add=function(f) local old=t[k].run; t[k].run=function(...) if old then old(...) end f(...) end end} return t[k] end})
InstanceManager={new=function() return {ResetInstances=function() pin=nil end,GetInstance=function() pin={Anchor=widget(),Ask=widget()} return pin end} end}
Mouse={eLClick=1}
ContextPtr={SetUpdate=function(_,f) tick=f end}
Game={GetLocalPlayer=function() return 0 end,GetCurrentGameTurn=function() return 1 end,GetRandomSeed=function() return 10 end}
ExposedMembers={}
dofile("Probe.lua")
Events.GoodyHutReward.run(0,1,3,4)
GameInfo={Units={[1]={Name="Test"}},Improvements={IMPROVEMENT_GOODY_HUT={Index=8}}}
Locale={Lookup=function(n) return n end}
local visible=true
PlayersVisibility={[0]={IsVisible=function() return visible end}}
local function obj(i)
 return {GetIndex=function() return i end,GetID=function() return i end,GetType=function() return 1 end,
 GetMovesRemaining=function() return 2 end,GetImprovementType=function() return i==3 and 8 or -1 end,GetX=function() return i end,GetY=function() return 0 end}
end
local units={obj(0),obj(1)}
Players={[0]={GetUnits=function() return {Members=function() local i=0 return function() i=i+1 if units[i] then return i,units[i] end end end} end}}
Map={GetGridSize=function() return 4,1 end,GetPlotCount=function() return 4 end,GetPlot=obj,GetPlotByIndex=obj,GetPlotDistance=function(a,b,c,d) return math.abs(a-c) end}
UI={GridToWorld=function(x,y) return x,y,0 end,GetHeadSelectedUnit=function() return units[1] end,LookAtPlot=function(x,y) assert(x==2 and y==0) end}
UnitManager={GetReachableMovement=function() return {2,3} end}
Units={GetUnitsInPlot=function() return {} end}
dofile("VillageLens.lua")
tick(1)
pin.Ask.click()
assert(Controls.Direct.text:find("未知"))
VLBook["1/0/3/0/10/0:1:0:2,1:1:1:2"]={D="gold",["1@2"]="faith"}
pin.Ask.click()
assert(Controls.Direct.text:find("gold") and Controls.Alt.text:find("faith"))
local original=print
local marks={}
print=function(s) if s:find("VL|MARK|",1,true) then table.insert(marks,s) end end
Controls.MarkDirect.click()
Controls.MarkRoute.click()
assert(marks[1]=="VL|MARK|1/0/3/0/10/0:1:0:2,1:1:1:2|D")
assert(marks[2]:match("|1@2$") and Controls.Alt.text:find("1/1"))
Controls.Locate.click()
Controls.Switch.click()
assert(Controls.Title.text:find("#1"))
Controls.Next.click()
Controls.MarkRoute.click()
assert(marks[3]:match("|0@2$"))
Events.UnitMoveComplete.run(0,1,2,0)
Controls.MarkDirect.click()
assert(#marks==3)
print=original
visible=false
tick(1)
assert(not pin and Controls.Panel.hidden)
assert(VLMath.offset(3758683757,1681150626,5)==1)
assert(VLMath.offset(nil,5,3)==nil)
print("mock UI OK")


