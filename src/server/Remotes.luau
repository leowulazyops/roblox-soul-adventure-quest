--!strict
-- Creates the combat RemoteEvents once, in ReplicatedStorage.CombatRemotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatState = require(ReplicatedStorage.Shared.CombatState)

local folder = Instance.new("Folder")
folder.Name = CombatState.REMOTES_FOLDER

local remotes: { [string]: RemoteEvent } = {}
for _, name in { CombatState.DODGE_REMOTE, CombatState.ATTACK_REMOTE, CombatState.HIT_REMOTE } do
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	remotes[name] = remote
end

folder.Parent = ReplicatedStorage

return remotes
