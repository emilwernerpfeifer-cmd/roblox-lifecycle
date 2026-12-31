--!strict
-- Modular player lifecycle for Roblox (Luau).
-- Handles join / leave in defined order, with safe failure and shutdown.
--
-- Rules:
-- * Join runs hooks in order. After all succeed, the player is "ready".
-- * Leave runs hooks in reverse order (only the ones that were reached).
-- * If join fails, the player never becomes ready and onFailed is called.
-- * If the player leaves while joining, join stops after the current hook, then leave runs.
-- * Errors during leave are reported but never block other hooks.
-- * If the same key rejoins while leaving is still running, the new join waits.

export type Hooks = {
	name: string,
	added: ((player: any) -> ())?,
	removing: ((player: any) -> ())?,
}

export type Options = {
	hooks: { Hooks }, -- in startup order
	report: (message: string) -> (),
	onReady: ((player: any) -> ())?,
	onFailed: ((player: any) -> ())?,
}

export type Lifecycle = {
	join: (key: any, player: any) -> (),
	leave: (key: any, player: any) -> (),
	isReady: (key: any, player: any) -> boolean,
	close: (run: (leave: () -> ()) -> ()) -> (),
	pending: () -> number,
}

type Session = {
	player: any,
	state: "joining" | "ready" | "failed" | "leaving",
	reached: number,
	leaveRequested: boolean,
}

local Lifecycle = {}

-- Creates a new lifecycle manager.
-- options.hooks must be ordered by dependency (first = earliest).
function Lifecycle.new(options: Options): Lifecycle
	local hooks = options.hooks
	local sessions: { [any]: Session } = {}
	local waiting: { [any]: any } = {}
	local closed = false
	local lifecycle = {}

	local function call(name: string, phase: string, fn: (any) -> (), player: any): boolean
		local ran, problem = xpcall(fn, function(message: any): string
			return `{tostring(message)}\n{debug.traceback()}`
		end, player)
		if not ran then
			options.report(`{name}: {phase}: {tostring(problem)}`)
		end
		return ran
	end

	local join: (key: any, player: any) -> ()

	local function depart(key: any, session: Session)
		session.state = "leaving"
		for index = session.reached, 1, -1 do
			local hook = hooks[index]
			if hook.removing then
				call(hook.name, "playerRemoving", hook.removing, session.player)
			end
		end
		sessions[key] = nil
		local nextPlayer = waiting[key]
		if nextPlayer ~= nil then
			waiting[key] = nil
			join(key, nextPlayer)
		end
	end

	function join(key: any, player: any)
		if closed then
			return
		end
		local existing = sessions[key]
		if existing then
			if existing.player ~= player then
				waiting[key] = player
			end
			return
		end
		local session: Session = { player = player, state = "joining", reached = 0, leaveRequested = false }
		sessions[key] = session
		local failed = false
		for index, hook in hooks do
			if session.leaveRequested then
				break
			end
			session.reached = index
			if hook.added and not call(hook.name, "playerAdded", hook.added, player) then
				failed = true
				break
			end
		end
		if session.leaveRequested then
			depart(key, session)
			return
		end
		session.state = if failed then "failed" else "ready"
		local notify = if failed then options.onFailed else options.onReady
		if notify then
			notify(player)
		end
	end
	lifecycle.join = join

	function lifecycle.leave(key: any, player: any)
		if waiting[key] == player then
			waiting[key] = nil
			return
		end
		local session = sessions[key]
		if not session or session.player ~= player or session.state == "leaving" then
			return
		end
		if session.state == "joining" then
			session.leaveRequested = true
			return
		end
		depart(key, session)
	end

	function lifecycle.isReady(key: any, player: any): boolean
		local session = sessions[key]
		return session ~= nil and session.player == player and session.state == "ready"
	end

	function lifecycle.close(run: (leave: () -> ()) -> ())
		closed = true
		table.clear(waiting)
		local present: { { key: any, player: any } } = {}
		for key, session in sessions do
			table.insert(present, { key = key, player = session.player })
		end
		for _, entry in present do
			run(function()
				lifecycle.leave(entry.key, entry.player)
			end)
		end
	end

	function lifecycle.pending(): number
		local total = 0
		for _ in sessions do
			total += 1
		end
		return total
	end

	return lifecycle
end

return Lifecycle
