-- EqPatch: "Show On Map" magnifying glass beside the quest title in the native Quest Log.
--
-- Uses the same objective/turn-in target resolver as the Tracker's context
-- menu (QuestieOcto.Map:ShowTrackerObjective / ShowTrackerFinisher). When the
-- EqMaps addon (global OpenMapOcto) is loaded the map opens there, centred on
-- the objective; otherwise the default World Map opens on its zone.
--
-- One unfinished objective (or a finished quest): the button acts at once.
-- Several unfinished objectives: it opens a small menu of them.

QuestieOcto.QuestLogShowOnMap = QuestieOcto.QuestLogShowOnMap or {}
local S=QuestieOcto.QuestLogShowOnMap

S.button=nil
S.menu=nil
S.menuQuest=nil
S.menuObjectives=nil
S.elapsed=0

local function SelectedQuest()
  if not GetQuestLogSelection then return nil end
  local index=tonumber(GetQuestLogSelection())
  if not index or index<1 then return nil end
  local _,_,_,isHeader=GetQuestLogTitle(index)
  if isHeader then return nil end
  local active=QuestieOcto.QuestLog and QuestieOcto.QuestLog.active or nil
  if not active then return nil end
  for _,state in pairs(active) do
    if tonumber(state.logIndex)==index then return state end
  end
  return nil
end

local function ObjectiveLabel(objective)
  local text=objective.text or objective.rawText or "Objective"
  text=string.gsub(tostring(text),"^%-%s*","")
  if string.len(text)>60 then text=string.sub(text,1,57).."..." end
  return text
end

local function Say(text)
  if QuestieOcto.Print then QuestieOcto:Print(text) end
end

function S:ShowObjective(questID,objectiveIndex,zoneGroup)
  if CloseDropDownMenus then CloseDropDownMenus() end
  local map=QuestieOcto.Map
  if map and map.ShowTrackerObjective and map:ShowTrackerObjective(questID,objectiveIndex,zoneGroup) then return end
  Say("No map location was found for this objective.")
end

function S:ShowFinisher(questID,zoneGroup)
  if CloseDropDownMenus then CloseDropDownMenus() end
  local map=QuestieOcto.Map
  if map and map.ShowTrackerFinisher and map:ShowTrackerFinisher(questID,zoneGroup) then return end
  Say("No map location was found for this quest turn-in.")
end

function S:InitializeMenu(level)
  local quest=self.menuQuest
  if not quest then return end
  local map=QuestieOcto.Map
  local title={text=quest.title or "Quest",isTitle=1,notCheckable=1}
  UIDropDownMenu_AddButton(title,level)
  for _,entry in ipairs(self.menuObjectives or {}) do
    local can=map and map.CanShowTrackerObjective
      and map:CanShowTrackerObjective(quest.id,entry.index,quest.zoneGroup)
    local info={
      text=entry.text,
      func=function(qid,index) S:ShowObjective(qid,index,quest.zoneGroup) end,
      arg1=quest.id,
      arg2=entry.index,
      notCheckable=1,
      disabled=(not can) and 1 or nil
    }
    UIDropDownMenu_AddButton(info,level)
  end
end

function S:OpenMenu(quest,objectives)
  if not UIDropDownMenu_Initialize or not ToggleDropDownMenu then return false end
  if not self.menu then
    self.menu=CreateFrame("Frame","QuestieOctoQuestLogMapDropDown",UIParent,"UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(self.menu,function(level) S:InitializeMenu(level or 1) end,"MENU")
  end
  self.menuQuest=quest
  self.menuObjectives=objectives
  ToggleDropDownMenu(1,nil,self.menu,"cursor",0,0)
  return true
end

function S:OnClick()
  local quest=SelectedQuest()
  if not quest then
    Say("Select a quest first.")
    return
  end

  if quest.complete then
    self:ShowFinisher(quest.id,quest.zoneGroup)
    return
  end

  local objectives={}
  for i=1,table.getn(quest.objectives or {}) do
    local objective=quest.objectives[i]
    if objective and not objective.complete then
      table.insert(objectives,{index=tonumber(objective.index) or i,text=ObjectiveLabel(objective)})
    end
  end

  if table.getn(objectives)==0 then
    self:ShowFinisher(quest.id,quest.zoneGroup)
  elseif table.getn(objectives)==1 then
    self:ShowObjective(quest.id,objectives[1].index,quest.zoneGroup)
  elseif not self:OpenMenu(quest,objectives) then
    self:ShowObjective(quest.id,objectives[1].index,quest.zoneGroup)
  end
end

local ICON="Interface\\AddOns\\Questie-Octo-EqPatch\\UI\\Icons\\magnifier"
local ICON_SIZE=16
local TITLE_ROOM=270

-- Just past the last letter of the title. A title wide enough to wrap has no
-- "after", so the icon stays at the right edge of its column.
function S:Place()
  local button=self.button
  if not button or not QuestLogQuestTitle then return end
  local width=QuestLogQuestTitle.GetStringWidth and QuestLogQuestTitle:GetStringWidth() or 0
  if width<=0 or width>TITLE_ROOM then width=TITLE_ROOM end
  button:ClearAllPoints()
  button:SetPoint("TOPLEFT",QuestLogQuestTitle,"TOPLEFT",width+6,0)
end

function S:Update()
  local button=self.button
  if not button then return end
  if SelectedQuest() then
    self:Place()
    button:Show()
  else
    button:Hide()
  end
end

function S:Create()
  if self.button or not QuestLogFrame or not QuestLogQuestTitle then return end
  -- A child of the scrolling detail page, so it moves with the title.
  local parent=QuestLogDetailScrollChildFrame or QuestLogFrame
  local button=CreateFrame("Button","QuestieOctoShowOnMapButton",parent)
  button:SetWidth(ICON_SIZE)
  button:SetHeight(ICON_SIZE)
  button:SetNormalTexture(ICON)
  button:SetHighlightTexture(ICON,"ADD")
  S.button=button
  button:SetScript("OnClick",function() S:OnClick() end)
  button:SetScript("OnEnter",function()
    GameTooltip:SetOwner(button,"ANCHOR_TOP")
    GameTooltip:SetText("Show On Map")
    GameTooltip:AddLine("Opens the map at the selected quest's objective.",1,1,1,1)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave",function() GameTooltip:Hide() end)

  -- At once when the client redraws the details, and on a slow tick for
  -- addons that rewrite the title afterwards (quest level prefixes).
  if QuestLog_UpdateQuestDetails then
    local original=QuestLog_UpdateQuestDetails
    QuestLog_UpdateQuestDetails=function(a,b,c)
      original(a,b,c)
      S:Update()
    end
  end
  local watcher=CreateFrame("Frame",nil,QuestLogFrame)
  watcher:SetScript("OnUpdate",function()
    S.elapsed=S.elapsed+(arg1 or 0)
    if S.elapsed<0.25 then return end
    S.elapsed=0
    S:Update()
  end)
  self:Update()
end

QuestieOcto:RegisterMessage("FOUNDATION_READY",S,"Create")
