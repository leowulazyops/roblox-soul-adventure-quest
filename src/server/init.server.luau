--!strict
-- Server entry point. Each system is a ModuleScript next to this file.

local StaminaService = require(script.StaminaService)
local DodgeService = require(script.DodgeService)
local HealthService = require(script.HealthService)

StaminaService.start()
DodgeService.start()
HealthService.start()
