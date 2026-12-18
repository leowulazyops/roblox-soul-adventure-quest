--!strict
-- Client entry point. Each system is a ModuleScript next to this file.

local CombatInput = require(script.CombatInput)
local DodgeController = require(script.DodgeController)
local AttackController = require(script.AttackController)
local ProceduralPoses = require(script.ProceduralPoses)
local PlayerHud = require(script.PlayerHud)

PlayerHud.start()
ProceduralPoses.start()

local actions = CombatInput.create()
DodgeController.start(actions.Dodge)
AttackController.start(actions.Attack)
