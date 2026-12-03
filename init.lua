local Dora = require("Dora")
local width, height = 1280, 720
local pack = "TideEbbsLampsHold.pck"
local project = Dora.Content:exist(pack) and pack or "开源游戏-v-0.1"

local unsupported = Dora.GodotNode.getUnsupportedReason()
assert(unsupported == "", unsupported)
local game = assert(Dora.GodotNode(project, "", width, height, 3), "无法加载《潮落灯明》")
game:addTo(Dora.Director.ui)

local ready = false
game:schedule(function()
    if game.lastError ~= "" then
        print("《潮落灯明》加载失败 " .. game.lastError)
        game:removeFromParent()
        return true
    end
    if ready and not game.running then
        game:removeFromParent()
        return true
    end
    if game.running and not ready then
        ready = true
        print("《潮落灯明》Godot 主场景已启动")
    end
    local view = Dora.View.size
    local scale = math.min(view.width / width, view.height / height)
    game.scaleX, game.scaleY = scale, scale
    return false
end)
