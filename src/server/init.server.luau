--!strict
-- Server entry point. Each system is a ModuleScript next to this file.

local StaminaService = require(script.StaminaService)
local HealthService = require(script.HealthService)
local DodgeService = require(script.DodgeService)
local AttackService = require(script.AttackService)
local DummyService = require(script.DummyService)

StaminaService.start()
HealthService.start()
DodgeService.start()
AttackService.start()
DummyService.start()
