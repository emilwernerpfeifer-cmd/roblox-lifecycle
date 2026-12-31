# roblox-lifecycle

**v1.0.0** — Modular player join / leave lifecycle for Roblox (Luau).

Handles ordered hooks, safe failure during join, reverse-order leave, and clean server shutdown. Designed so data systems can save reliably on leave without half-loaded state.

## Features

- Ordered join hooks (dependencies first)
- Reverse-order leave (only hooks that actually ran)
- Failure stops join immediately and never marks the player ready
- Leave while joining is handled safely
- Rejoin while previous leave is still running waits automatically
- Errors in leave are reported but never block other hooks
- Pure module, no game-specific ties

## Quick Start

```luau
local Lifecycle = require(path.to.Lifecycle)

local lifecycle = Lifecycle.new({
	hooks = {
		{
			name = "Data",
			added = function(player)
				-- load profile
			end,
			removing = function(player)
				-- save profile
			end,
		},
		{
			name = "Inventory",
			added = function(player) end,
			removing = function(player) end,
		},
	},
	report = warn,
	onReady = function(player)
		print(player.Name, "is ready")
	end,
	onFailed = function(player)
		player:Kick("Failed to load")
	end,
})

-- On PlayerAdded
lifecycle.join(player.UserId, player)

-- On PlayerRemoving
lifecycle.leave(player.UserId, player)
```

## Credits

Wenn du dieses System in deinem Spiel oder Projekt verwendest, erwähne bitte **emilwernerpfeifer** in den Credits / About / Beschreibung.

## License

MIT
