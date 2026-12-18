--!strict
-- The client's copy of the server's action lock (see server/ActionState): it decides
-- what our character may start right now, so we only play actions the server will accept.
--
-- Each action locks for the part of it that can't be interrupted. Starting a new action
-- calls the previous one's cancel function, so it can clean up (e.g. a roll cancelling
-- an attack's recovery removes the attack's movement lock).

local ActionLock = {}

type Current = { name: string, cancel: () -> () }

local current: Current? = nil
local lastStarted: string? = nil
local lockedUntil = 0

function ActionLock.isFree(): boolean
	return os.clock() >= lockedUntil
end

-- The action in progress (it may already be past its locked part), or nil.
function ActionLock.current(): string?
	return current and current.name
end

-- The most recently started action, even if it has ended (matches the server's
-- ActionState.current). Used e.g. to reset the combo if a dodge came in between.
function ActionLock.lastStarted(): string?
	return lastStarted
end

function ActionLock.begin(name: string, lockDuration: number, cancel: () -> ())
	local previous = current
	current = nil
	if previous then
		previous.cancel()
	end
	current = { name = name, cancel = cancel }
	lastStarted = name
	lockedUntil = os.clock() + lockDuration
end

-- Push the end of the lock back, e.g. during hitstop.
function ActionLock.extend(seconds: number)
	lockedUntil += seconds
end

-- The action ended on its own: forget it without calling its cancel function.
function ActionLock.finish(name: string)
	if current and current.name == name then
		current = nil
	end
end

return ActionLock
