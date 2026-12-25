--!strict
-- Central tuning file. Everything a designer is likely to change lives here or in Abilities.
return {
	HubName = "Vpxr's Hub",

	-- CollectionService tags
	WeaponTag = "VpxrWeapon", -- put this on a Tool to have WeaponService drive it
	NpcTag = "VpxrNPC", -- anything with this tag shows up for NPC ESP / NPC targeting
	AutoTagNpcs = true, -- tag every non-player Humanoid model in Workspace automatically

	-- Combat rules (server side)
	FriendlyFire = false,
	RapidFireMultiplier = 0.4, -- fire interval multiplier while Rapid Fire is on
	HitLeniencyStuds = 4, -- how far off a claimed hit may be, before target speed is considered
	HitLeniencySeconds = 0.25, -- extra leniency: target speed * this
	WeaponDefaults = { Damage = 20, HeadMultiplier = 2, FireInterval = 0.22, Range = 600, Automatic = false },

	-- Movement rules (server side)
	DashCooldown = 1.2,
	TeleportCooldown = 0.6,
	TeleportMaxDistance = 500,

	-- Saved configurations
	DataStoreName = "VpxrHubConfigs_v1",
	MaxProfiles = 8,
	SaveCooldown = 2,

	-- Sample arena: a blaster, practice dummies and cover. Turn off in your real game.
	Demo = { Enabled = true, Dummies = 6 },
}
