--!strict
-- Client entry point. Each system is a ModuleScript next to this file.

local DodgeInput = require(script.DodgeInput)
local DodgeController = require(script.DodgeController)
local RollVisuals = require(script.RollVisuals)
local PlayerHud = require(script.PlayerHud)

PlayerHud.start()
RollVisuals.start()
DodgeController.start(DodgeInput.create())
