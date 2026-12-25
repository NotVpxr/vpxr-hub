"""Packs src/ into two paste-in scripts: paste/1_Server.lua and paste/2_Client.lua.
Run from the project folder: python tools/bundle.py"""
import pathlib, re

SRC = pathlib.Path("src")
LOADER = '''local __mods, __cache = {}, {}
local __Node = {}
local function __node(name, parent)
	return setmetatable({ Name = name, Parent = parent, _kids = {}, _path = parent and parent._path .. "/" .. name or name }, __Node)
end
local __methods = {}
function __methods:FindFirstChild(name) return rawget(self, "_kids")[name] end
function __methods:WaitForChild(name) return rawget(self, "_kids")[name] end
function __methods:GetChildren()
	local list = {}
	for _, kid in rawget(self, "_kids") do table.insert(list, kid) end
	return list
end
function __methods:IsA(class) return class == "ModuleScript" and __mods[rawget(self, "_path")] ~= nil end
__Node.__index = function(self, key) return __methods[key] or rawget(self, "_kids")[key] end
local __roots = {}
local function __add(path, fn)
	local at
	for part in path:gmatch("[^/]+") do
		if not at then
			__roots[part] = __roots[part] or __node(part)
			at = __roots[part]
		else
			local kids = rawget(at, "_kids")
			kids[part] = kids[part] or __node(part, at)
			at = kids[part]
		end
	end
	__mods[path] = { fn = fn, node = at }
end
local function __require(target)
	if typeof(target) == "Instance" then return require(target) end
	local path = rawget(target, "_path")
	if __cache[path] == nil then
		__cache[path] = __mods[path].fn(__mods[path].node, __require)
	end
	return __cache[path]
end
'''

def convert(path):
    code = path.read_text(encoding="utf8")
    code = re.sub(r"^--!\w+\n", "", code)
    code = re.sub(r"^\s*--\[\[.*?\]\]\n", "", code, flags=re.S | re.M)  # full-line comments only
    code = re.sub(r"^[ \t]*--(?!\[).*\n", "", code, flags=re.M)
    for shared in ('ReplicatedStorage:WaitForChild("VpxrHubShared")',
                   'game:GetService("ReplicatedStorage"):WaitForChild("VpxrHubShared")'):
        code = re.sub(r"(?<![\w:)])" + re.escape(shared), "__roots.shared", code)
    if path.name == "Net.luau":
        for old, new in (('folder.Name = "Remotes"', 'folder.Name = "VpxrHubRemotes"'),
                         ("folder.Parent = script.Parent", 'folder.Parent = game:GetService("ReplicatedStorage")'),
                         ('script.Parent:WaitForChild("Remotes")', 'game:GetService("ReplicatedStorage"):WaitForChild("VpxrHubRemotes")')):
            assert old in code, old
            code = code.replace(old, new)
    if path.name == "Config.luau":
        assert "Demo = { Enabled = true" in code
        code = code.replace("Demo = { Enabled = true", "Demo = { Enabled = false")
    assert "VpxrHubShared" not in code, path
    return code

def bundle(side, header, footer):
    out = ["--!nocheck\n", header, LOADER]
    files = sorted((SRC / "shared").rglob("*.luau")) + sorted((SRC / side).rglob("*.luau"))
    files.sort(key=lambda f: f.name not in ("Config.luau", "GameAdapter.luau"))  # editable ones first
    for f in files:
        name = f.relative_to(SRC).as_posix().split(".")[0]
        out.append(f'\n---------- {name} ----------\n__add("{name}", function(script, require)\n{convert(f)}\nend)\n')
    out.append(footer)
    text = "".join(out)
    assert len(text) < 199_000, "too long for one Roblox script"
    return text

server = bundle("server", "-- Vpxr's Hub, part 1 of 2. Paste into a Script in ServerScriptService.\n",
    '\n-- For your own weapon scripts: _G.VpxrHub.WeaponService, _G.VpxrHub.AbilityService\n'
    '_G.VpxrHub = { WeaponService = __require(__roots.server.WeaponService), AbilityService = __require(__roots.server.AbilityService) }\n'
    '__require(__roots.server.Main)\n')
client = bundle("client", "-- Vpxr's Hub, part 2 of 2. Paste into a LocalScript in StarterPlayer > StarterPlayerScripts.\n",
    '\n-- For your own weapon scripts: _G.VpxrHub.WeaponController\n'
    '_G.VpxrHub = { WeaponController = __require(__roots.client.Core.WeaponController) }\n'
    '__require(__roots.client.Main)\n')
for name, text in (("1_Server.lua", server), ("2_Client.lua", client)):
    (pathlib.Path("paste") / name).write_text(text, encoding="utf8", newline="\n")
    print(name, len(text), "characters")
