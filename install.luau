local Http = game:GetService("HttpService")
local REPO = "NotVpxr/vpxr-hub"
local ROOTS = {
	shared = { game:GetService("ReplicatedStorage"), "VpxrHubShared" },
	server = { game:GetService("ServerScriptService"), "VpxrHubServer" },
	client = { game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts"), "VpxrHubClient" },
}
local KEEP = { ["shared/Config.luau"] = true, ["shared/GameAdapter.luau"] = true }
local function get(url)
	local ok, body = pcall(Http.GetAsync, Http, url, true)
	if not ok then
		error("Vpxr's Hub not installed, nothing was changed. Is Allow HTTP Requests on in the game's Security settings? " .. tostring(body), 0)
	end
	return body
end
local commit = Http:JSONDecode(get("https://api.github.com/repos/" .. REPO .. "/commits/main")).sha
local tree = Http:JSONDecode(get("https://api.github.com/repos/" .. REPO .. "/git/trees/" .. commit .. "?recursive=1")).tree
local files = {}
for _, entry in tree do
	local path = entry.path:match("^src/(.+%.luau)$")
	if path then
		table.insert(files, { path = path, source = get("https://raw.githubusercontent.com/" .. REPO .. "/" .. commit .. "/src/" .. path) })
	end
end
assert(#files > 0, "Vpxr's Hub not installed: no scripts found in the repo")
local History = game:GetService("ChangeHistoryService")
History:SetWaypoint("Before Vpxr's Hub install")
local kept = 0
for _, file in files do
	local parts = file.path:split("/")
	local root = ROOTS[table.remove(parts, 1)]
	local name, kind = table.remove(parts):gsub("%.luau$", ""), "ModuleScript"
	if name:find("%.client$") then
		kind = "LocalScript"
	elseif name:find("%.server$") then
		kind = "Script"
	end
	name = name:gsub("%.%a+$", "")
	local parent = root[1]
	for _, folder in { root[2], table.unpack(parts) } do
		local child = parent:FindFirstChild(folder)
		if not child then
			child = Instance.new("Folder")
			child.Name = folder
			child.Parent = parent
		end
		parent = child
	end
	local item = parent:FindFirstChild(name)
	if item and KEEP[file.path] then
		kept += 1
	else
		if not item then
			item = Instance.new(kind)
			item.Name = name
			if file.path == "shared/Config.luau" then
				file.source = file.source:gsub("Demo = { Enabled = true", "Demo = { Enabled = false")
			end
		end
		item.Source = file.source
		item.Parent = parent
	end
end
History:SetWaypoint("Install Vpxr's Hub")
print("Vpxr's Hub installed: " .. #files .. " scripts" .. (if kept > 0 then ", your Config and GameAdapter were kept" else "") .. ". Press Play to try it.")
