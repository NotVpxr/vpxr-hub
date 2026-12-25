# Vpxr's Hub

A built-in "hacker abilities" menu for your own Roblox game. It uses only standard Roblox APIs. Every player gets the same abilities.

## Try it

Open `VpxrHub.rbxl` in Roblox Studio and press Play. The menu opens on join, and **Right Shift** toggles it. The place includes a sample blaster, six practice dummies and some cover.

## Install in your game

### Easiest: two pastes

1. In `ServerScriptService`, add a **Script** and paste in all of [paste/1_Server.lua](paste/1_Server.lua).
2. In `StarterPlayer > StarterPlayerScripts`, add a **LocalScript** and paste in all of [paste/2_Client.lua](paste/2_Client.lua).

Both are needed. Don't combine this with the other install methods. Your own weapon scripts can reach the hub through `_G.VpxrHub.WeaponService` (server) and `_G.VpxrHub.WeaponController` (client). `Config` and `GameAdapter` are near the top of both files; make the same change in both.

These files are generated from `src` by `python tools/bundle.py`.

### Quick install (Command Bar)

1. Open your game in Studio and turn on **Allow HTTP Requests** in its Security settings. You can turn it off again afterwards.
2. Open the **Command Bar**, paste this line and press Enter:

```lua
local Http = game:GetService("HttpService") local REPO = "NotVpxr/vpxr-hub" local ROOTS = { shared = { game:GetService("ReplicatedStorage"), "VpxrHubShared" }, server = { game:GetService("ServerScriptService"), "VpxrHubServer" }, client = { game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts"), "VpxrHubClient" }, } local KEEP = { ["shared/Config.luau"] = true, ["shared/GameAdapter.luau"] = true } local function get(url) local ok, body = pcall(Http.GetAsync, Http, url, true) if not ok then error("Vpxr's Hub not installed, nothing was changed. Is Allow HTTP Requests on in the game's Security settings? " .. tostring(body), 0) end return body end local commit = Http:JSONDecode(get("https://api.github.com/repos/" .. REPO .. "/commits/main")).sha local tree = Http:JSONDecode(get("https://api.github.com/repos/" .. REPO .. "/git/trees/" .. commit .. "?recursive=1")).tree local files = {} for _, entry in tree do local path = entry.path:match("^src/(.+%.luau)$") if path then table.insert(files, { path = path, source = get("https://raw.githubusercontent.com/" .. REPO .. "/" .. commit .. "/src/" .. path) }) end end assert(#files > 0, "Vpxr's Hub not installed: no scripts found in the repo") local History = game:GetService("ChangeHistoryService") History:SetWaypoint("Before Vpxr's Hub install") local kept = 0 for _, file in files do local parts = file.path:split("/") local root = ROOTS[table.remove(parts, 1)] local name, kind = table.remove(parts):gsub("%.luau$", ""), "ModuleScript" if name:find("%.client$") then kind = "LocalScript" elseif name:find("%.server$") then kind = "Script" end name = name:gsub("%.%a+$", "") local parent = root[1] for _, folder in { root[2], table.unpack(parts) } do local child = parent:FindFirstChild(folder) if not child then child = Instance.new("Folder") child.Name = folder child.Parent = parent end parent = child end local item = parent:FindFirstChild(name) if item and KEEP[file.path] then kept += 1 else if not item then item = Instance.new(kind) item.Name = name if file.path == "shared/Config.luau" then file.source = file.source:gsub("Demo = { Enabled = true", "Demo = { Enabled = false") end end item.Source = file.source item.Parent = parent end end History:SetWaypoint("Install Vpxr's Hub") print("Vpxr's Hub installed: " .. #files .. " scripts" .. (if kept > 0 then ", your Config and GameAdapter were kept" else "") .. ". Press Play to try it.")
```

3. Press Play to check it, then publish.

Run it again to update. Updating overwrites the hub's scripts but keeps your `Config` and `GameAdapter`. The sample arena is off by default. The readable version of this line is `install.luau`.

Then follow [Connect your game](#connect-your-game).

### Manual install

1. Open `VpxrHub.rbxl` and your game in two Studio windows.
2. Copy each folder below into the same location in your game:

| Copy from `VpxrHub.rbxl` | Paste into |
|---|---|
| `ReplicatedStorage > VpxrHubShared` | `ReplicatedStorage` |
| `ServerScriptService > VpxrHubServer` | `ServerScriptService` |
| `StarterPlayer > StarterPlayerScripts > VpxrHubClient` | `StarterPlayer > StarterPlayerScripts` |

3. In `VpxrHubShared > Config`, set `Demo.Enabled = false` to remove the sample blaster, dummies and cover.
4. Connect your weapons and characters (next section).
5. For saved profiles, publish the game. To test saving in Studio, also turn on **Game Settings > Security > Enable Studio Access to API Services**.

If you use Rojo, run `rojo serve` in this folder instead of copying.

You don't need to create any remotes. The server creates them at startup in `VpxrHubShared > Remotes`.

## Connect your game

The hub works immediately with standard Humanoid characters, Teams and Tools. These are the only places to change if your game differs.

### Weapons

**Option A: let the hub fire your weapon.** Add the CollectionService tag `VpxrWeapon` to your Tool. You can set these attributes on it: `Damage`, `HeadMultiplier`, `FireInterval`, `Range`, `Automatic`. The hub's weapon is hitscan and has no ammo, reload, spread or recoil.

**Option B: keep your own weapon scripts.** Silent aim, rapid fire, triggerbot, hit feedback and combat stats need these calls.

On the server, where you process a shot:

```lua
local Weapons = require(game.ServerScriptService.VpxrHubServer.WeaponService)

direction = Weapons.redirect(player, origin, direction)          -- silent aim
local interval = Weapons.fireInterval(player, baseInterval)      -- rapid fire
Weapons.reportShot(player)                                       -- accuracy
Weapons.reportHit(player, humanoid, damage, position, headshot, killed)  -- feedback and stats
```

On the client:

```lua
local client = game.Players.LocalPlayer.PlayerScripts:WaitForChild("VpxrHubClient")
require(client.Core.WeaponController).setHandler({
	canFire = function() return MyGun.isEquipped() end,
	fire = function() MyGun.shoot() end,
	interval = function() return 0.2 end,
})
```

### Characters, teams and rules

Edit `VpxrHubShared > GameAdapter`:

| Function | Change it if |
|---|---|
| `isTeammate` | You don't use Roblox Teams |
| `getHealth` | Health isn't stored in the Humanoid |
| `isProtected` | You have spawn protection other than ForceField |
| `getWeaponName` | Weapons aren't Tools |
| `setCrouch` | You have a crouch system, or use R6 characters |
| `canUseAbility` | Abilities should be off in some rounds or maps |

### Features that depend on your setup

- **Crouch spam** and the lowered slide pose work on R15. R6 needs your code in `setCrouch`.
- **Fake movement** uses the run animation from the standard `Animate` script.
- **Walk speed** can conflict with a sprint script that also sets `WalkSpeed`. Pause your sprint script while `AbilityService.get(player, "walkSpeed")` is true.
- **Custom hit sound IDs** must be audio your game is allowed to use.
- **An existing anti-cheat** needs to allow these movements, or it will act against players using the menu.

## Security model

- The server accepts only the settings listed in `Abilities`, and checks type, range and request rate.
- The server decides fire rate, damage, hits, silent aim, dash cooldown and teleport distance.
- Fly, noclip, air walk, climb and slide run on the player's device, because Roblox gives players physics control of their own characters. The server does not check movement speed, so this is not an anti-cheat.

## Structure

```
VpxrHubShared (ReplicatedStorage)
  Config          Tuning values, demo switch
  Abilities       Server-validated settings with their limits
  GameAdapter     Your characters, teams and rules
  TargetRules     Target selection, shared by client and server
  Net             Remote list
  Maid, Signal    Cleanup and events

VpxrHubServer (ServerScriptService)
  Main            Starts the services
  AbilityService  Approved ability state for each player
  CharacterService  Walk speed, jump, dash, teleport, desync
  WeaponService   Shots, silent aim, hits, stats
  ConfigService   Saved profiles (DataStore)
  NpcService      Finds NPCs for ESP and targeting
  RateLimiter     Request limits
  DemoService     Sample arena

VpxrHubClient (StarterPlayerScripts)
  Main            Starts the client
  Core/           Registry, keybinds, targeting, ESP, weapon input, profiles
  UI/             Theme, components, window, popups, notifications, tooltips
  Features/       One module per menu category
  Hud/            One module per HUD element
```

### Remotes

| Name | Type | Purpose |
|---|---|---|
| `SetAbilities` | RemoteEvent | Client requests ability changes |
| `AbilityRejected` | RemoteEvent | Server refuses one and says why |
| `Fire` | RemoteEvent | Client requests a shot |
| `ShotFired` | RemoteEvent | Shows bullet trails to everyone |
| `HitConfirm` | RemoteEvent | Tells the shooter about a hit |
| `Dash` | RemoteEvent | Request, then approved velocity |
| `Teleport` | RemoteEvent | Request to teleport |
| `Configs` | RemoteFunction | List, save, load and delete profiles |

## Add a feature

Add an item to any module in `Features`. This is a complete, working feature with a switch, tooltip, keybind, search entry, notification, respawn handling and saving:

```lua
{
	id = "lowGravity", kind = "toggle", name = "Low gravity",
	tip = "Lowers gravity for you.",
	character = true, -- restart after each respawn
	start = function(maid, character, humanoid, root)
		local force = maid:Add(Instance.new("VectorForce"))
		local attachment = maid:Add(Instance.new("Attachment"))
		attachment.Parent = root
		force.Attachment0 = attachment
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.Force = Vector3.yAxis * root.AssemblyMass * workspace.Gravity * 0.6
		force.Parent = root
	end,
},
```

Everything passed to `maid:Add` is cleaned up when the feature turns off. Return `false, "reason"` from `start` to refuse and tell the player why.

- **Control types:** `toggle`, `slider`, `dropdown`, `color`, `keybind`, `text`, `button`.
- **New category:** add a ModuleScript to `Features` that returns `{ id, name, icon, order, gameplay, sections }`. Icons are drawn in `UI/Icons`.
- **New HUD element:** add a ModuleScript to `Hud`. Copy `FpsCounter` as a starting point.
- **Server-approved ability:** also add its `id` to `Abilities`. It then syncs automatically, and server code reads it with `AbilityService.get(player, id)`.
