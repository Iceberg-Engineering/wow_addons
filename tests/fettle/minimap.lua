-- Fettle's minimap button: shown by default, opens the settings window,
-- drags around the edge, hides from chat and settings, remembered.
local T = dofile("tests/lib/wow.lua")

local function setup(sv)
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.Minimap = T.newObject("Frame", "Minimap", UIParent)
    Minimap.GetWidth = function() return 140 end
    Minimap.GetCenter = function() return 1000, 600 end
    Minimap.GetEffectiveScale = function() return 1 end
    T.world.sv = sv or {}
    T.addon("Fettle_Options")
    local F = T.loadAddon("Fettle")
    T.login()
    return F
end

local F = setup()
local b = F.MinimapButton.Get()
T.check(b and b:IsShown(), "shown by default")
T.eq(b, _G.FettleMinimapButton, "named, so minimap button collectors find it")
local _, _, _, x, y = b:GetPoint()
T.check(math.abs(math.sqrt(x * x + y * y) - 75) < 0.01, "sits on the minimap edge")

-- Click opens the settings, a second click closes them.
b:GetScript("OnClick")(b, "LeftButton")
T.check(_G.FettleOptionsWindow and _G.FettleOptionsWindow:IsShown(), "click opens settings")
b:GetScript("OnClick")(b, "LeftButton")
T.check(not _G.FettleOptionsWindow:IsShown(), "second click closes them")

-- Drag: the angle follows the cursor and is saved.
_G.GetCursorPosition = function() return 1000, 700 end
b:GetScript("OnDragStart")(b)
b:GetScript("OnUpdate")(b, 0)
b:GetScript("OnDragStop")(b)
T.eq(F.DB.account.minimap.angle, 90, "angle saved")
_, _, _, x, y = b:GetPoint()
T.check(math.abs(x) < 0.01 and math.abs(y - 75) < 0.01, "moved to the top")
T.check(b:GetScript("OnUpdate") == nil, "stops following after the drag")

-- Hover tooltip.
b:GetScript("OnEnter")(b)
b:GetScript("OnLeave")(b)

-- Chat command.
SlashCmdList.FETTLE("minimap off")
T.eq(b:IsShown(), false, "/fettle minimap off hides it")
T.eq(F.MinimapButton.IsShown(), false, "setting reads hidden")
SlashCmdList.FETTLE("minimap on")
T.eq(b:IsShown(), true, "/fettle minimap on shows it")
SlashCmdList.FETTLE("minimap off")

-- Remembered across a reload, with the angle.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local sv = T.world.sv
F = setup(sv)
T.check(F.MinimapButton.Get() == nil or not F.MinimapButton.Get():IsShown(), "stays hidden after a reload")
F.MinimapButton.SetShown(true)
T.eq(F.DB.account.minimap.angle, 90, "angle kept")
T.check(F.MinimapButton.Get():IsShown(), "shown again from settings")

-- Defaults are pruned: an untouched install saves nothing for it.
F = setup()
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
T.check(T.world.sv.FettleDB == nil or rawget(T.world.sv.FettleDB, "minimap") == nil, "nothing saved at defaults")

-- No minimap (another addon removed it): no error, no button.
T.reset()
_G.Minimap = nil
T.world.sv = {}
F = T.loadAddon("Fettle")
T.login()
T.check(F.MinimapButton.Get() == nil, "no minimap, no button")

T.done("minimap")
