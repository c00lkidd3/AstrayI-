-- AstrayI client | Nucleus UI 4.x | Main / Visuals / Aim / Combat / Vehicle / Misc / Settings

-- LIBRARY
local LIB_URL = "https://github.com/hassanxzayn-lua/Nucleus-UI/releases/latest/download/NucleusUI.lua"

local okLoad, Nucleus = pcall(function()
	local Source = game:HttpGet(LIB_URL)
	local Chunk = loadstring(Source)
	assert(Chunk, "loadstring returned nil (executor blocked?)")
	return Chunk()
end)

if not okLoad or not Nucleus then
	warn("[AstrayI] Nucleus UI failed to load: " .. tostring(Nucleus))
	return
end

print("[AstrayI] Nucleus UI " .. tostring(Nucleus.Version))
ASTRAYI_BUILD = "v115"
print("[AstrayI] build " .. ASTRAYI_BUILD)

-- SERVICES
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local HasDrawing = (Drawing ~= nil)

-- our own calls must never be touched by the namecall hook (silent aim / logger)
local SuppressHook = false
-- current silent-aim target, shared with the direct-fire module
local AimShare = { Part = nil }
local ApplySkybox -- same: the Visuals dropdown calls it before it exists
-- forward declarations: the Main tab is built before the fly module further down
local Fly, FlyCleanup, FlyToggleElement

local function GetHumanoid(Player)
	local Character = (Player or LocalPlayer).Character
	if not Character then
		return nil
	end
	return Character:FindFirstChildOfClass("Humanoid")
end

local function GetRoot(Player)
	local Character = (Player or LocalPlayer).Character
	if not Character then
		return nil
	end
	return Character:FindFirstChild("HumanoidRootPart") or Character:FindFirstChildWhichIsA("BasePart")
end

local Defaults = {
	WalkSpeed = 16,
	JumpPower = 50,
	CapturedCharacter = nil,
}

local function CaptureDefaults()
	local Humanoid = GetHumanoid()
	if Humanoid and Defaults.CapturedCharacter ~= LocalPlayer.Character then
		Defaults.CapturedCharacter = LocalPlayer.Character
		Defaults.WalkSpeed = Humanoid.WalkSpeed
		Defaults.JumpPower = Humanoid.JumpPower > 0 and Humanoid.JumpPower or 50
	end
end

-- feature ON/OFF comes from the toggle element itself, so a loaded config can never desync it
local function FlagValue(Name, Fallback)
	local Flag = Nucleus.Flags and Nucleus.Flags[Name]
	if Flag == nil then
		return Fallback
	end
	if type(Flag) == "table" then
		local Value = Flag.Value
		if Value == nil then
			return Fallback
		end
		return Value
	end
	return Flag
end

local function SetFlagValue(Name, Value)
	if not (Nucleus.Flags) then
		return
	end
	local Flag = Nucleus.Flags[Name]
	if type(Flag) == "table" then
		Flag.Value = Value
	else
		Nucleus.Flags[Name] = Value
	end
end

local function FlagNumber(Name, Fallback)
	local Value = FlagValue(Name, Fallback)
	if type(Value) == "number" then
		return Value
	end
	return Fallback
end

local function FlagColor(Name, Fallback)
	local Value = FlagValue(Name, nil)
	if Value == nil then
		return Fallback
	end
	local Ok, Kind = pcall(function()
		return typeof(Value)
	end)
	if Ok and Kind == "Color3" then
		return Value
	end
	if type(Value) == "table" then
		if Value.R and Value.G and Value.B then
			return Color3.new(Value.R, Value.G, Value.B)
		end
		if Value.Color3 then
			return Value.Color3
		end
		if Value.Color then
			return Value.Color
		end
	end
	return Fallback
end

-- WINDOW
local Window = Nucleus:CreateWindow({
	Title = "AstrayI",
	Subtitle = "Made by krieg333",
	Theme = "Violet",
	Size = UDim2.fromOffset(644, 428),
	Keybind = "LeftAlt",
	Search = true,
	Resizable = true,
	Animations = true,
	ResetOnUnload = true,
	NotificationPosition = "TopRight",
	Loading = { Title = "AstrayI", Text = "Loading", Duration = 1 },
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "AstrayI_Main",
		FileName = "main",
		AutoLoad = false,   -- saved flags are NOT restored: the script starts with everything off
		AutoSave = true,
	},
	Home = {
		Stats = { "FPS", "Ping", "Executor", "Players" },
		Pages = {
			{
				Title = "Changelog",
				Icon = "scroll-text",
				Entries = {
					{ Title = "v1.4", Tag = "Latest", Changes = { "ESP rebuilt on Highlight + Billboard + Beams", "Tracer / skeleton / health reworked", "Rainbow + alpha" } },
					{ Title = "v1.3", Tag = "Old", Changes = { "Toggles fixed", "Chams", "Aim helper" } },
				},
			},
		},
	},
})

-- TABS
local Main = Window:Tab("Main", "house")
local CombatTab = Window:Tab("Combat", "zap")
local Visuals = Window:Tab("Visuals", "eye")
local AimTab = Window:Tab("Aim", "crosshair")
local Misc = Window:Tab("Misc", "wrench")
local VehicleTab = Window:Tab("Vehicle", "car")
local Settings = Window:SettingsTab()

local AntiFall = {
	LastSafeCF = nil,
	FallStart = 0,
	Fixes = 0,
}

local function ResetHipHeight(Humanoid)
	return pcall(function()
		if Humanoid.RigType == Enum.HumanoidRigType.R15 then
			Humanoid.HipHeight = 2
		else
			Humanoid.HipHeight = 0
		end
	end)
end

local function Unstuck()
	local Root = GetRoot()
	local Humanoid = GetHumanoid()
	if not (Root and Humanoid) then
		return false
	end
	ResetHipHeight(Humanoid)
	local Target = AntiFall.LastSafeCF
	pcall(function()
		Root.AssemblyLinearVelocity = Vector3.zero
		if Target then
			Root.CFrame = CFrame.new(Target.Position + Vector3.new(0, 4, 0))
		else
			Root.CFrame = Root.CFrame + Vector3.new(0, 8, 0)
		end
	end)
	AntiFall.Fixes = AntiFall.Fixes + 1
	return true
end

-- [ MAIN ]
Main:Section("Movement")

Main:Toggle("Speed Boost", false, function(On)
	local Humanoid = GetHumanoid()
	if not On and Humanoid then
		Humanoid.WalkSpeed = Defaults.WalkSpeed
	end
end, { Flag = "SpeedBoost" })

Main:Slider("Walk Speed", 16, 250, 16, function() end, { Flag = "WalkSpeed" })

Main:Toggle("Jump Boost", false, function(On)
	local Humanoid = GetHumanoid()
	if not On and Humanoid then
		pcall(function()
			Humanoid.JumpPower = Defaults.JumpPower
		end)
	end
end, { Flag = "JumpBoost" })

Main:Slider("Jump Power", 50, 300, 50, function() end, { Flag = "JumpPower" })

Main:Section("Vehicle")

FlyToggleElement = Main:Toggle("Vehicle Fly (V)", false, function(On)
	Fly.Enabled = On
	if not On then
		FlyCleanup()
	end
end, { Flag = "VehFly" })
Main:Slider("Fly Speed", 30, 400, 120, function() end, { Flag = "FlySpeed" })
Main:Toggle("Stabilize (no tumbling)", true, function() end, { Flag = "FlyStabilize" })

Main:Section("Character")

Main:Toggle("Anti AFK", false, function() end, { Flag = "AntiAFK" })
Main:Toggle("Infinite Jump", false, function() end, { Flag = "InfJump" })
Main:Toggle("Auto Unstuck (HipHeight)", false, function() end, { Flag = "AntiFall" })

Main:Button("Reset HipHeight / Unstuck", function()
	if Unstuck() then
		Nucleus:Notify("HipHeight", "HipHeight reset, character lifted. Fixes: " .. tostring(AntiFall.Fixes), "Success", 2)
	else
		Nucleus:Notify("HipHeight", "No character found.", "Error", 3)
	end
end)

Main:Button("Reset Character", function()
	local Humanoid = GetHumanoid()
	if Humanoid then
		Humanoid.Health = 0
		Nucleus:Notify("Character", "Reset.", "Success", 2)
	else
		Nucleus:Notify("Character", "No humanoid found.", "Error", 3)
	end
end)

local TeamFilterActive = true

local function RefreshTeamFilter()
	local Ok, Active = pcall(function()
		local MyTeam = LocalPlayer.Team
		local MyColor = LocalPlayer.TeamColor
		if MyTeam == nil and MyColor == nil then
			return false
		end
		for _, Player in ipairs(Players:GetPlayers()) do
			if Player ~= LocalPlayer then
				local Same = (MyTeam ~= nil and Player.Team == MyTeam)
					or (MyTeam == nil and MyColor ~= nil and Player.TeamColor == MyColor)
				if not Same then
					return true
				end
			end
		end
		return false
	end)
	TeamFilterActive = Ok and Active or false
end

local function IsSameTeam(Player)
	if Player == LocalPlayer then
		return true
	end
	if not TeamFilterActive then
		return false
	end
	-- Team first; TeamColor is a BrickColor, NOT an Enum, and it does not exist on every
	-- game mode -> always guarded. (Enum.TeamColor is what crashed the ESP loop.)
	local Ok, Same = pcall(function()
		if Player.Team ~= nil and LocalPlayer.Team ~= nil then
			return Player.Team == LocalPlayer.Team
		end
		local Mine, Theirs = LocalPlayer.TeamColor, Player.TeamColor
		if Mine ~= nil and Theirs ~= nil then
			return Mine == Theirs
		end
		return false
	end)
	return Ok and Same or false
end

-- ENEMIES ONLY, always. Same team / same TeamColor / yourself is never shown,
-- drawn or aimed at. There is no toggle for it any more.
local function IsEnemy(Player)
	if Player == LocalPlayer then
		return false
	end
	local Character = Player.Character
	if not Character then
		return false
	end
	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not Humanoid or Humanoid.Health <= 0 then
		return false
	end
	if Humanoid:GetState() == Enum.HumanoidStateType.Dead then
		return false
	end
	if IsSameTeam(Player) then
		return false
	end
	return true
end

local function ToScreen(Position)
	local Point = Camera:WorldToViewportPoint(Position)
	if Point.Z <= 0 then
		return nil
	end
	return Vector2.new(Point.X, Point.Y)
end

local function GetRainbow()
	return Color3.fromHSV((tick() * 0.4) % 1, 1, 1)
end

-- [ VISUALS ] - ESP  (Highlight / BillboardGui / Beam)
local ESP = {
	Cache = {},
	CamAtt = nil,
	Storage = nil,        -- invisible part that holds the shared camera attachment
	LastUpdate = 0,
}

local BONE_CHAINS = {
	R15 = {
		{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" }, { "LowerTorso", "HumanoidRootPart" },
		{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
		{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
		{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
		{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
	},
	R6 = {
		{ "Head", "Torso" }, { "Torso", "HumanoidRootPart" },
		{ "Torso", "Left Arm" }, { "Torso", "Right Arm" },
		{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
	},
}

-- shared attachment floating in front of the camera: every tracer starts here
local function GetCamAttachment()
	if ESP.CamAtt and ESP.CamAtt.Parent then
		return ESP.CamAtt
	end
	if not ESP.Storage or not ESP.Storage.Parent then
		local Holder = Instance.new("Part")
		Holder.Name = "AstrayI_ESPStorage"
		Holder.Anchored = true
		Holder.CanCollide = false
		Holder.CanTouch = false
		Holder.CanQuery = false
		Holder.Transparency = 1
		Holder.Size = Vector3.new(0.1, 0.1, 0.1)
		Holder.CFrame = CFrame.new(0, 50000, 0)
		Holder.Parent = Workspace.Terrain or Workspace
		ESP.Storage = Holder
	end
	local Attachment = Instance.new("Attachment")
	Attachment.Name = "AstrayI_CamAtt"
	Attachment.Parent = ESP.Storage
	ESP.CamAtt = Attachment
	return Attachment
end

local function UpdateCamAttachment()
	local Attachment = GetCamAttachment()
	if Attachment then
		-- bottom centre of the screen projected into the world: the beam does not start
		-- 1 stud from the camera any more, so it stops looking 3 metres wide
		local Viewport = Camera.ViewportSize
		local Ok, Ray = pcall(function()
			return Camera:ViewportPointToRay(Viewport.X * 0.5, Viewport.Y * 0.96)
		end)
		local Position
		if Ok and Ray then
			Position = Ray.Origin + Ray.Direction * 4
		else
			Position = Camera.CFrame.Position + Camera.CFrame.LookVector * 4
		end
		pcall(function()
			Attachment.WorldPosition = Position
		end)
	end
end

local function ClearESPEntry(Player)
	local Data = ESP.Cache[Player]
	if not Data then
		return
	end
	pcall(function()
		if Data.Highlight then
			Data.Highlight:Destroy()
		end
		if Data.Billboard then
			Data.Billboard:Destroy()
		end
		if Data.Tracer then
			Data.Tracer:Destroy()
		end
		if Data.TracerAtt then
			Data.TracerAtt:Destroy()
		end
		for _, Bone in ipairs(Data.Bones or {}) do
			if Bone.Beam then
				Bone.Beam:Destroy()
			end
		end
		for _, Attachment in pairs(Data.Attachments or {}) do
			if Attachment and Attachment.Parent then
				Attachment:Destroy()
			end
		end
	end)
	ESP.Cache[Player] = nil
end

local function ClearAllESP()
	for Player in pairs(ESP.Cache) do
		ClearESPEntry(Player)
	end
	if ESP.CamAtt and ESP.CamAtt.Parent then
		ESP.CamAtt:Destroy()
	end
	ESP.CamAtt = nil
	if ESP.Storage and ESP.Storage.Parent then
		ESP.Storage:Destroy()
	end
	ESP.Storage = nil
end

local function MakeBillboard(Character, Root)
	local Billboard = Instance.new("BillboardGui")
	Billboard.Name = "AstrayI_ESP"
	Billboard.Adornee = Root
	Billboard.Size = UDim2.new(0, 140, 0, 34)
	Billboard.StudsOffset = Vector3.new(0, 3.1, 0)
	Billboard.AlwaysOnTop = true
	Billboard.LightInfluence = 0
	Billboard.ResetOnSpawn = false
	pcall(function()
		Billboard.MaxDistance = 3000
	end)
	Billboard.Parent = Root

	local NameLabel = Instance.new("TextLabel")
	NameLabel.Name = "Name"
	NameLabel.BackgroundTransparency = 1
	NameLabel.Size = UDim2.new(1, 0, 0, 14)
	NameLabel.Font = Enum.Font.GothamBold
	NameLabel.TextSize = 11
	NameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	NameLabel.TextStrokeTransparency = 0.4
	NameLabel.Text = ""
	NameLabel.Parent = Billboard

	-- health is a small text line, no bar / no frames
	local HPLabel = Instance.new("TextLabel")
	HPLabel.Name = "HP"
	HPLabel.BackgroundTransparency = 1
	HPLabel.Position = UDim2.new(0, 0, 0, 14)
	HPLabel.Size = UDim2.new(1, 0, 0, 12)
	HPLabel.Font = Enum.Font.GothamMedium
	HPLabel.TextSize = 10
	HPLabel.TextColor3 = Color3.fromRGB(205, 255, 205)
	HPLabel.TextStrokeTransparency = 0.5
	HPLabel.Text = ""
	HPLabel.Parent = Billboard

	local DistLabel = Instance.new("TextLabel")
	DistLabel.Name = "Dist"
	DistLabel.BackgroundTransparency = 1
	DistLabel.Position = UDim2.new(0, 0, 0, 26)
	DistLabel.Size = UDim2.new(1, 0, 0, 12)
	DistLabel.Font = Enum.Font.GothamMedium
	DistLabel.TextSize = 10
	DistLabel.TextColor3 = Color3.fromRGB(205, 205, 205)
	DistLabel.TextStrokeTransparency = 0.5
	DistLabel.Text = ""
	DistLabel.Parent = Billboard

	return Billboard, NameLabel, HPLabel, DistLabel
end

local function BuildESP(Player)
	ClearESPEntry(Player)
	if not FlagValue("ESPEnabled", false) then
		return
	end
	local Character = Player.Character
	if not Character then
		return
	end
	local Root = Character:FindFirstChild("HumanoidRootPart")
	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not (Root and Humanoid) or Humanoid.Health <= 0 then
		return
	end

	local Data = {
		Char = Character,
		Bones = {},
		Attachments = {},
	}

	local Billboard, NameLabel, HPLabel, DistLabel = MakeBillboard(Character, Root)
	Data.Billboard = Billboard
	Data.NameLabel = NameLabel
	Data.HPLabel = HPLabel
	Data.DistLabel = DistLabel

	-- TRACER: one beam, starting at the shared camera attachment
	local TracerAtt = Instance.new("Attachment")
	TracerAtt.Name = "AstrayI_TracerAtt"
	TracerAtt.Parent = Root
	Data.TracerAtt = TracerAtt

	local Tracer = Instance.new("Beam")
	Tracer.Name = "AstrayI_Tracer"
	Tracer.Attachment0 = TracerAtt
	Tracer.Attachment1 = GetCamAttachment()
	Tracer.FaceCamera = true
	Tracer.Width0 = 0.02
	Tracer.Width1 = 0.01
	Tracer.LightEmission = 0
	Tracer.LightInfluence = 0
	Tracer.Segments = 1
	Tracer.Enabled = false
	Tracer.Parent = Root
	Data.Tracer = Tracer

	-- SKELETON: attachments are reused per part, so R15 costs 16 attachments, not 30
	local Chains = Character:FindFirstChild("UpperTorso") and BONE_CHAINS.R15 or BONE_CHAINS.R6
	local function PartAttachment(Part)
		local Key = Part.Name
		if Data.Attachments[Key] then
			return Data.Attachments[Key]
		end
		local Attachment = Instance.new("Attachment")
		Attachment.Name = "AstrayI_Bone_" .. Key
		Attachment.Parent = Part
		Data.Attachments[Key] = Attachment
		return Attachment
	end

	for _, Pair in ipairs(Chains) do
		local PartA = Character:FindFirstChild(Pair[1])
		local PartB = Character:FindFirstChild(Pair[2])
		if PartA and PartB then
			local Beam = Instance.new("Beam")
			Beam.Name = "AstrayI_Bone"
			Beam.Attachment0 = PartAttachment(PartA)
			Beam.Attachment1 = PartAttachment(PartB)
			Beam.FaceCamera = true
			Beam.Width0 = 0.02
			Beam.Width1 = 0.02
			Beam.LightEmission = 0
			Beam.LightInfluence = 0
			Beam.Segments = 1
			Beam.Enabled = false
			Beam.Parent = PartA
			table.insert(Data.Bones, { Beam = Beam })
		end
	end

	Humanoid.Died:Connect(function()
		ClearESPEntry(Player)
	end)

	ESP.Cache[Player] = Data
end

local function EnsureESP(Player)
	local Data = ESP.Cache[Player]
	if Data and (Data.Char ~= Player.Character or not Data.Billboard or not Data.Billboard.Parent) then
		ClearESPEntry(Player)
		Data = nil
	end
	if not Data then
		BuildESP(Player)
	end
	return ESP.Cache[Player]
end

local function UpdateESP()
	if not FlagValue("ESPEnabled", false) then
		if next(ESP.Cache) ~= nil then
			ClearAllESP()
		end
		return
	end

	-- 20 Hz is plenty: beams/labels follow their parts by themselves, nothing here
	-- needs to be recomputed 60 times a second.
	local Now = os.clock()
	if (Now - ESP.LastUpdate) < 0.05 then
		return
	end
	ESP.LastUpdate = Now

	local Color = FlagValue("ESPRainbow", false) and GetRainbow()
		or FlagColor("ESPColor", Color3.fromRGB(0, 255, 255))
	local Alpha = math.clamp(FlagNumber("ESPAlpha", 70) / 100, 0, 1)
	local TracerWidth = math.clamp(FlagNumber("ESPTracerWidth", 5) / 200, 0.002, 0.1)
	local MaxDistance = FlagNumber("ESPMaxDistance", 1500)
	local ShowTracer = FlagValue("ESPTracer", false)
	local ShowSkeleton = FlagValue("ESPSkeleton", false)
	local ShowNames = FlagValue("ESPNames", false)
	local ShowHealth = FlagValue("ESPHealth", false)
	local ShowDistance = FlagValue("ESPDistance", false)

	if ShowTracer then
		UpdateCamAttachment()
	end

	local MyRoot = GetRoot()

	for _, Player in ipairs(Players:GetPlayers()) do
		local Visible = false
		if IsEnemy(Player) then
			local Root = GetRoot(Player)
			local Dist = (MyRoot and Root) and (Root.Position - MyRoot.Position).Magnitude or 0
			if Dist <= MaxDistance then
				Visible = true
			elseif ESP.Cache[Player] then
				ClearESPEntry(Player)
			end
		elseif ESP.Cache[Player] then
			ClearESPEntry(Player)
		end

		if Visible then
			local Data = EnsureESP(Player)
			if Data and Data.Char == Player.Character then
				local Root = GetRoot(Player)
				local Humanoid = GetHumanoid(Player)
				local Dist = (MyRoot and Root) and (Root.Position - MyRoot.Position).Magnitude or 0

				-- tracer: only rewritten when the look actually changed
				if Data.Tracer then
					local TracerKey = ShowTracer and string.format("%s|%s|%s", tostring(Color), Alpha, TracerWidth) or "off"
					if Data.TracerKey ~= TracerKey then
						Data.TracerKey = TracerKey
						Data.Tracer.Enabled = ShowTracer
						if ShowTracer then
							Data.Tracer.Color = ColorSequence.new(Color)
							Data.Tracer.Transparency = NumberSequence.new(1 - Alpha)
							Data.Tracer.Width0 = TracerWidth
							Data.Tracer.Width1 = TracerWidth * 0.5
						end
					end
				end

				-- skeleton: 15 beams per player, so never touch them unless the look changed
				if Data.BoneKey ~= (ShowSkeleton and (tostring(Color) .. Alpha) or "off") then
					Data.BoneKey = ShowSkeleton and (tostring(Color) .. Alpha) or "off"
					for _, Bone in ipairs(Data.Bones) do
						local Beam = Bone.Beam
						if Beam and Beam.Parent then
							Beam.Enabled = ShowSkeleton
							if ShowSkeleton then
								Beam.Color = ColorSequence.new(Color)
								Beam.Transparency = NumberSequence.new(1 - math.max(Alpha, 0.25))
							end
						end
					end
				end

				-- name / health / distance: text changes slowly, 5 Hz is invisible
				if (Now - (Data.TextAt or 0)) > 0.2 then
				Data.TextAt = Now
				if Data.NameLabel then
					Data.NameLabel.Visible = ShowNames
					Data.NameLabel.Text = Player.Name
					Data.NameLabel.TextColor3 = Color
				end

				if Data.HPLabel and Humanoid then
					local Max = math.max(Humanoid.MaxHealth, 1)
					local Fraction = math.clamp(Humanoid.Health / Max, 0, 1)
					Data.HPLabel.Visible = ShowHealth
					Data.HPLabel.Text = string.format("%d HP", math.floor(Humanoid.Health + 0.5))
					Data.HPLabel.TextColor3 = Color3.fromRGB(255 * (1 - Fraction), 255 * Fraction, 120):Lerp(Color3.fromRGB(255, 255, 255), 0.35)
				end

				if Data.DistLabel then
					Data.DistLabel.Visible = ShowDistance
					Data.DistLabel.Text = string.format("%d studs", math.floor(Dist + 0.5))
				end

				if Data.Billboard then
					Data.Billboard.Enabled = ShowNames or ShowHealth or ShowDistance
				end
				end
			end
		end
	end

	-- players that left the server
	for Player in pairs(ESP.Cache) do
		if not Player.Parent or not Player.Character then
			ClearESPEntry(Player)
		end
	end
end

-- [ VISUALS ] - CHAMS (Highlight)
local CHAMS_NAME = "AstrayI_Chams"

local function ApplyChams(Player)
	local Character = Player.Character
	if not Character then
		return
	end
	local Highlight = Character:FindFirstChild(CHAMS_NAME)
	if not Highlight then
		Highlight = Instance.new("Highlight")
		Highlight.Name = CHAMS_NAME
		Highlight.Adornee = Character
		Highlight.Parent = Character
	end
	local Color = FlagValue("ChamsRainbow", false) and GetRainbow() or FlagColor("ChamsFill", Color3.fromRGB(255, 60, 60))
	pcall(function()
		Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		Highlight.FillColor = Color
		Highlight.OutlineColor = FlagColor("ChamsOutline", Color3.fromRGB(255, 255, 255))
		Highlight.FillTransparency = 1 - (FlagNumber("ChamsFillVis", 50) / 100)
		Highlight.OutlineTransparency = 0
		Highlight.Enabled = true
	end)
end

local function RemoveChams(Player)
	local Character = Player.Character
	if not Character then
		return
	end
	local Highlight = Character:FindFirstChild(CHAMS_NAME)
	if Highlight then
		Highlight:Destroy()
	end
end

local ChamsApplied = setmetatable({}, { __mode = "k" })

local function UpdateChams()
	local Enabled = FlagValue("ChamsEnabled", false)
	if not Enabled and next(ChamsApplied) == nil then
		return -- nothing applied, nothing to clean up
	end
	for _, Player in ipairs(Players:GetPlayers()) do
		if Enabled and IsEnemy(Player) then
			local Character = Player.Character
			local Key = Character and (tostring(Character)
				.. tostring(FlagValue("ChamsRainbow", false))
				.. tostring(FlagColor("ChamsFill", Color3.fromRGB(255, 60, 60))))
			if Key and ChamsApplied[Player] ~= Key then
				ChamsApplied[Player] = Key
				ApplyChams(Player)
			end
		elseif ChamsApplied[Player] then
			ChamsApplied[Player] = nil
			RemoveChams(Player)
		end
	end
end

local function BuildCosmeticsModule()
-- SHARED (written by the fire hook, read by the hit effect)
local Shared = { LastShot = 0 }

-- COSMETICS: china hat, aura, self chams, trail, hit effects, crosshair
local Cosmetics = {
	Hat = nil, HatWeld = nil, HatHost = nil, HatHead = nil,
	Trail = nil, TrailConn = nil, TrailAtt = nil,
	Aura = { On = false, Type = "angel", Cache = {}, Made = {}, Host = nil, Acc = 0 },
	Cross = { On = false, Lines = {}, Conn = nil },
	HitFx = { On = false, Conn = nil, Last = {} },
	HitSelf = { On = false, Conn = nil, LastHealth = 100 },
}

local function GetMyHead()
	local Character = LocalPlayer.Character
	if not Character then
		return nil
	end
	return Character:FindFirstChild("Head")
end

local function ClearHat()
	if Cosmetics.HatWeld then
		pcall(function()
			Cosmetics.HatWeld:Destroy()
		end)
		Cosmetics.HatWeld = nil
	end
	if Cosmetics.Hat then
		pcall(function()
			Cosmetics.Hat:Destroy()
		end)
		Cosmetics.Hat = nil
	end
	Cosmetics.HatHost = nil
	Cosmetics.HatHead = nil
end

-- the hat is a neon cone welded to the head, exactly like the working version of it
local function BuildChinaHat()
	ClearHat()
	local Head = GetMyHead()
	if not Head then
		return false
	end
	local Character = Head.Parent
	if not Character then
		return false
	end

	local Hat = Instance.new("Part")
	Hat.Name = "AstrayI_ChinaHat"
	Hat.Size = Vector3.new(3.2, 1.1, 3.2)
	Hat.CanCollide = false
	Hat.CanTouch = false
	Hat.CanQuery = false
	Hat.Anchored = false
	Hat.Massless = true
	Hat.CastShadow = false
	Hat.Material = Enum.Material.Neon
	Hat.Color = FlagColor("HatColor", Color3.fromRGB(255, 60, 180))
	Hat.Transparency = math.clamp(FlagNumber("HatTrans", 30), 0, 90) / 100
	Hat.Parent = Character

	local Mesh = Instance.new("SpecialMesh")
	Mesh.MeshType = Enum.MeshType.FileMesh
	Mesh.MeshId = "rbxassetid://1033714"
	Mesh.Scale = Vector3.new(1.6, 0.7, 1.6)
	Mesh.Parent = Hat

	local Weld = Instance.new("Weld")
	Weld.Part0 = Head
	Weld.Part1 = Hat
	Weld.C0 = CFrame.new(0, 0.95, 0)
	Weld.Parent = Hat

	Cosmetics.Hat = Hat
	Cosmetics.HatWeld = Weld
	Cosmetics.HatHost = Character
	Cosmetics.HatHead = Head
	return true
end

local function ClearTrail()
	if Cosmetics.TrailConn then
		pcall(function()
			Cosmetics.TrailConn:Disconnect()
		end)
		Cosmetics.TrailConn = nil
	end
	if Cosmetics.Trail then
		pcall(function()
			Cosmetics.Trail:Destroy()
		end)
		Cosmetics.Trail = nil
	end
	if Cosmetics.TrailAtt then
		for _, Att in ipairs(Cosmetics.TrailAtt) do
			pcall(function()
				Att:Destroy()
			end)
		end
		Cosmetics.TrailAtt = nil
	end
end

local function BuildTrail()
	ClearTrail()
	local Character = LocalPlayer.Character
	if not Character then
		return
	end
	local Root = Character:FindFirstChild("HumanoidRootPart")
	if not Root then
		return
	end
	local Top = Instance.new("Attachment")
	Top.Position = Vector3.new(0, 1.1, 0)
	Top.Parent = Root

	local Bottom = Instance.new("Attachment")
	Bottom.Position = Vector3.new(0, -1.1, 0)
	Bottom.Parent = Root

	local Trail = Instance.new("Trail")
	Trail.Attachment0 = Top
	Trail.Attachment1 = Bottom
	Trail.Lifetime = 0.55
	Trail.MinLength = 0
	Trail.WidthScale = NumberSequence.new(1, 0)
	Trail.LightEmission = 1
	Trail.LightInfluence = 0
	Trail.FaceCamera = true
	Trail.Color = ColorSequence.new(Color3.fromRGB(160, 110, 255))
	Trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	Trail.Parent = Root

	Cosmetics.Trail = Trail
	Cosmetics.TrailAtt = { Top, Bottom }

	local Hue = 0
	Cosmetics.TrailConn = RunService.RenderStepped:Connect(function(Delta)
		if not Cosmetics.Trail or not Cosmetics.Trail.Parent then
			return
		end
		Hue = (Hue + Delta * 0.45) % 1
		pcall(function()
			Cosmetics.Trail.Color = ColorSequence.new(Color3.fromHSV(Hue, 0.85, 1))
		end)
	end)
end

-- SELF CHAMS: ForceField / Neon material swap on your own body, or a Highlight
-- AURA: real effect models pulled with game.GetObjects and parented onto your body
local AURA_IDS = {
	angel = "97658130917593", starlight = "134645216613107", heavenly = "139300897520961", ribbon = "132069507632161",
	sakura = "81755778619404", wind = "80694081850877", flow = "119913533725648", star = "73754563740680",
}
local AURA_ORDER = { "angel", "starlight", "heavenly", "ribbon", "sakura", "wind", "flow", "star" }
local AURA_GROUPS = {
	head = { "Head" },
	torso = { "Torso", "UpperTorso", "LowerTorso", "HumanoidRootPart", "Root" },
	larm = { "Left Arm", "LeftUpperArm", "LeftLowerArm", "LeftHand" },
	rarm = { "Right Arm", "RightUpperArm", "RightLowerArm", "RightHand" },
	lleg = { "Left Leg", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" },
	rleg = { "Right Leg", "RightUpperLeg", "RightLowerLeg", "RightFoot" },
}
local AURA_GROUP_OF = {}
for Group, Names in pairs(AURA_GROUPS) do
	for Index = 1, #Names do
		AURA_GROUP_OF[Names[Index]] = Group
	end
end

local function AuraCenter(Host)
	local Primary = Host.PrimaryPart
	if Primary and Primary:IsA("BasePart") then
		return Primary
	end
	local Pick, Best = nil, -1
	for _, Desc in ipairs(Host:GetDescendants()) do
		if Desc:IsA("BasePart") then
			local Size = Desc.Size
			local Volume = Size.X * Size.Y * Size.Z
			if Volume > Best then
				Pick, Best = Desc, Volume
			end
		end
	end
	return Pick
end

local function AuraSlot(Host, Name, Center)
	local Direct = Host:FindFirstChild(Name, true)
	if Direct and Direct:IsA("BasePart") then
		return Direct
	end
	local Group = AURA_GROUP_OF[Name]
	if Group then
		for _, Candidate in ipairs(AURA_GROUPS[Group]) do
			local Part = Host:FindFirstChild(Candidate, true)
			if Part and Part:IsA("BasePart") then
				return Part
			end
		end
	end
	return Center
end

local function AuraLoad(Name)
	local Cache = Cosmetics.Aura.Cache
	if Cache[Name] then
		return Cache[Name]
	end
	local Id = AURA_IDS[Name]
	if not Id then
		return nil
	end
	local Ok, Objects = pcall(function()
		return game:GetObjects("rbxassetid://" .. Id)
	end)
	if Ok and Objects and Objects[1] then
		Cache[Name] = Objects[1]
		return Objects[1]
	end
	return nil
end

local function AuraColor(Model, Color)
	local Sequence = ColorSequence.new(Color)
	for _, Desc in ipairs(Model:GetDescendants()) do
		if Desc:IsA("PointLight") then
			Desc.Color = Color
		elseif Desc:IsA("ParticleEmitter") or Desc:IsA("Beam") or Desc:IsA("Trail") then
			Desc.Color = Sequence
		end
	end
end

local function AuraClear()
	for Index = #Cosmetics.Aura.Made, 1, -1 do
		pcall(function()
			Cosmetics.Aura.Made[Index]:Destroy()
		end)
		Cosmetics.Aura.Made[Index] = nil
	end
	Cosmetics.Aura.Host = nil
end

local function AuraApply()
	AuraClear()
	local Host = LocalPlayer.Character
	if not Host then
		return false
	end
	local Source = AuraLoad(Cosmetics.Aura.Type)
	if not Source then
		return false
	end
	AuraColor(Source, FlagColor("AuraColor", Color3.fromRGB(133, 220, 255)))
	local Center = AuraCenter(Host)
	local Clone = Source:Clone()
	for _, Part in ipairs(Clone:GetChildren()) do
		local Target = AuraSlot(Host, Part.Name, Center)
		if Target and Target:IsA("BasePart") then
			for _, Child in ipairs(Part:GetChildren()) do
				Child.Parent = Target
				table.insert(Cosmetics.Aura.Made, Child)
			end
		end
	end
	Clone:Destroy()
	Cosmetics.Aura.Host = Host
	return true
end

-- HIT SOUNDS (ids taken from the working script)
local HIT_SOUNDS = {
	Critical = "rbxassetid://13471740561",
	Hit = "rbxassetid://5215573213",
	Bullet = "rbxassetid://9113632396",
	Rock = "rbxassetid://4088521402",
	Ultrakill = "rbxassetid://138101778",
	Undertale = "rbxassetid://1471213022",
	Minecraft = "rbxassetid://5984353288",
	Wood = "rbxassetid://9120907213",
	Rust = "rbxassetid://92724290372559",
	CSGO = "rbxassetid://5764886834",
	Bubble = "rbxassetid://109359226723492",
}

local function PlayHitSound(Name)
	local Id = HIT_SOUNDS[Name] or HIT_SOUNDS.Critical
	local Sound = Instance.new("Sound")
	Sound.SoundId = Id
	Sound.Volume = 0.55
	Sound.Parent = Camera
	Sound:Play()
	task.delay(2, function()
		pcall(function()
			Sound:Destroy()
		end)
	end)
end

-- hit marker: a small neon square that pops at the victim
local function SpawnHitMarker(Position)
	local Marker = Instance.new("Part")
	Marker.Size = Vector3.new(1.4, 1.4, 0.05)
	Marker.CFrame = CFrame.new(Position) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
	Marker.Anchored = true
	Marker.CanCollide = false
	Marker.CanTouch = false
	Marker.CanQuery = false
	Marker.CastShadow = false
	Marker.Material = Enum.Material.Neon
	Marker.Color = Color3.fromRGB(255, 255, 255)
	Marker.Transparency = 0.05
	Marker.Parent = Workspace
	task.spawn(function()
		for Step = 1, 10 do
			pcall(function()
				Marker.Size = Marker.Size + Vector3.new(0.35, 0.35, 0)
				Marker.Transparency = Step / 10
			end)
			task.wait(0.03)
		end
		pcall(function()
			Marker:Destroy()
		end)
	end)
end

local function StartHitEffect()
	if Cosmetics.HitFx.Conn then
		pcall(function()
			Cosmetics.HitFx.Conn:Disconnect()
		end)
	end
	Cosmetics.HitFx.Last = {}
	Cosmetics.HitFx.Conn = RunService.Heartbeat:Connect(function()
		if not Cosmetics.HitFx.On then
			return
		end
		for _, Player in ipairs(Players:GetPlayers()) do
			if Player ~= LocalPlayer and Player.Character then
				local Humanoid = Player.Character:FindFirstChildOfClass("Humanoid")
				if Humanoid then
					local Previous = Cosmetics.HitFx.Last[Player]
					if Previous and Humanoid.Health < Previous - 1 then
						local Root = Player.Character:FindFirstChild("HumanoidRootPart")
						local Mine = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
						local Close = Root and Mine and (Root.Position - Mine.Position).Magnitude < 200
						if Close then
							pcall(PlayHitSound, FlagValue("HitSound", "Critical"))
							pcall(SpawnHitMarker, Root.Position)
							Shared.LastShot = os.clock()
						end
					end
					Cosmetics.HitFx.Last[Player] = Humanoid.Health
				end
			end
		end
	end)
end

local function StopHitEffect()
	if Cosmetics.HitFx.Conn then
		pcall(function()
			Cosmetics.HitFx.Conn:Disconnect()
		end)
		Cosmetics.HitFx.Conn = nil
	end
	Cosmetics.HitFx.Last = {}
end

local function StartHitEffectSelf()
	if Cosmetics.HitSelf.Conn then
		pcall(function()
			Cosmetics.HitSelf.Conn:Disconnect()
		end)
	end
	local Humanoid = GetHumanoid()
	Cosmetics.HitSelf.LastHealth = Humanoid and Humanoid.Health or 100
	Cosmetics.HitSelf.Conn = RunService.Heartbeat:Connect(function()
		if not Cosmetics.HitSelf.On then
			return
		end
		local Humanoid = GetHumanoid()
		if not Humanoid then
			return
		end
		if Humanoid.Health < Cosmetics.HitSelf.LastHealth - 1 then
			pcall(PlayHitSound, FlagValue("HitSoundSelf", "Undertale"))
		end
		Cosmetics.HitSelf.LastHealth = Humanoid.Health
	end)
end

local function StopHitEffectSelf()
	if Cosmetics.HitSelf.Conn then
		pcall(function()
			Cosmetics.HitSelf.Conn:Disconnect()
		end)
		Cosmetics.HitSelf.Conn = nil
	end
end

-- CROSSHAIR (Drawing API)
local function CrosshairStop()
	if Cosmetics.Cross.Conn then
		pcall(function()
			Cosmetics.Cross.Conn:Disconnect()
		end)
		Cosmetics.Cross.Conn = nil
	end
	for _, Line in ipairs(Cosmetics.Cross.Lines) do
		pcall(function()
			Line:Remove()
		end)
	end
	Cosmetics.Cross.Lines = {}
end

local function CrosshairStart()
	CrosshairStop()
	if typeof(Drawing) ~= "table" then
		return
	end
	local Lines = {}
	for Index = 1, 4 do
		local Line = Drawing.new("Line")
		Line.Visible = false
		Line.Color = Color3.fromRGB(255, 255, 255)
		Line.Thickness = 2
		Line.Transparency = 1
		Lines[Index] = Line
	end
	Cosmetics.Cross.Lines = Lines
	local Gap = 5
	local Length = 8
	Cosmetics.Cross.Conn = RunService.RenderStepped:Connect(function()
		if not Cosmetics.Cross.On then
			return
		end
		local Mouse = UserInputService:GetMouseLocation()
		for Index = 0, 3 do
			local Angle = Index * math.pi / 2
			local Cos, Sin = math.cos(Angle), math.sin(Angle)
			local Line = Lines[Index + 1]
			if Line then
				Line.From = Vector2.new(Mouse.X + Gap * Cos, Mouse.Y + Gap * Sin)
				Line.To = Vector2.new(Mouse.X + (Gap + Length) * Cos, Mouse.Y + (Gap + Length) * Sin)
				Line.Visible = true
			end
		end
	end)
end

local function RefreshCosmetics()
	-- hat
	if FlagValue("ChinaHat", false) then
		local Character = LocalPlayer.Character
		local Head = Character and Character:FindFirstChild("Head")
		local Hat = Cosmetics.Hat
		local Weld = Cosmetics.HatWeld
		local Alive = Hat and Hat.Parent == Character and Weld and Weld.Parent and Weld.Part0 == Head and Weld.Part1 == Hat
		if not Alive or Cosmetics.HatHost ~= Character or Cosmetics.HatHead ~= Head then
			pcall(BuildChinaHat)
		end
	else
		ClearHat()
	end
	-- aura
	local AuraOn = FlagValue("AuraFX", false) == true
	Cosmetics.Aura.On = AuraOn
	if AuraOn then
		Cosmetics.Aura.Type = FlagValue("AuraType", "angel")
		local Character = LocalPlayer.Character
		if Character ~= Cosmetics.Aura.Host or (Cosmetics.Aura.Made[1] and not Cosmetics.Aura.Made[1].Parent) then
			pcall(AuraApply)
		end
	else
		pcall(AuraClear)
	end
end


	return {
		Shared = Shared,
		State = Cosmetics,
		BuildHat = BuildChinaHat,
		ClearHat = ClearHat,
		BuildTrail = BuildTrail,
		ClearTrail = ClearTrail,
		AuraApply = AuraApply,
		AuraClear = AuraClear,
		StartHit = StartHitEffect,
		StopHit = StopHitEffect,
		StartHitSelf = StartHitEffectSelf,
		StopHitSelf = StopHitEffectSelf,
		CrossStart = CrosshairStart,
		CrossStop = CrosshairStop,
		Refresh = RefreshCosmetics,
	}
end

local Cos = BuildCosmeticsModule()
-- VISUALS UI
Visuals:Section("Skybox")

Visuals:Dropdown("Skybox", { "Off", "Clouds", "Night Sky", "Deep Space", "Sunset", "Classic", "Alt Ground", "Dreamy" }, "Off", function(Value)
	pcall(ApplySkybox, Value)
end, { Flag = "SkyboxPreset" })

Visuals:Button("Restore Skybox", function()
	pcall(ApplySkybox, "Off")
	Nucleus:Notify("Skybox", "Original sky restored.", "Success", 2)
end)

Visuals:Section("ESP")

Visuals:Toggle("ESP Enabled", false, function(On)
	if not On then
		ClearAllESP()
	end
end, { Flag = "ESPEnabled" })

Visuals:Toggle("Tracer", false, function() end, { Flag = "ESPTracer" })
Visuals:Toggle("Skeleton", false, function() end, { Flag = "ESPSkeleton" })
Visuals:Toggle("Names", false, function() end, { Flag = "ESPNames" })
Visuals:Toggle("Health", false, function() end, { Flag = "ESPHealth" })
Visuals:Toggle("Distance", false, function() end, { Flag = "ESPDistance" })
Visuals:Toggle("Rainbow", false, function() end, { Flag = "ESPRainbow" })

Visuals:Slider("Max Distance", 100, 5000, 1500, function() end, { Flag = "ESPMaxDistance" })
Visuals:Slider("Tracer Thickness", 1, 20, 4, function() end, { Flag = "ESPTracerWidth" })
Visuals:Slider("Alpha", 5, 100, 70, function() end, { Flag = "ESPAlpha" })
Visuals:ColorPicker("ESP Colour", Color3.fromRGB(0, 255, 255), function() end, { Flag = "ESPColor" })

Visuals:Toggle("Chams Enabled", false, function(On)
	if not On then
		for _, Player in ipairs(Players:GetPlayers()) do
			RemoveChams(Player)
		end
	end
end, { Flag = "ChamsEnabled" })

Visuals:Toggle("Chams Rainbow", false, function() end, { Flag = "ChamsRainbow" })

Visuals:Slider("Chams Fill Visibility", 0, 100, 50, function() end, { Flag = "ChamsFillVis" })

Visuals:ColorPicker("Chams Fill", Color3.fromRGB(255, 60, 60), function() end, { Flag = "ChamsFill" })
Visuals:ColorPicker("Chams Outline", Color3.fromRGB(255, 255, 255), function() end, { Flag = "ChamsOutline" })

Visuals:Section("China Hat")

Visuals:Toggle("China Hat", false, function(On)
	Cos.State.HatWanted = On
	if On then
		local Ok = pcall(Cos.BuildHat)
		if not Ok then
			Nucleus:Notify("China Hat", "Failed to build (no Head?)", "Error", 2)
		end
	else
		Cos.ClearHat()
	end
end, { Flag = "ChinaHat" })

Visuals:ColorPicker("Hat Colour", Color3.fromRGB(255, 60, 180), function(Value)
	local Hat = Cos.State.Hat
	if Hat then
		pcall(function()
			Hat.Color = Value
		end)
	end
end, { Flag = "HatColor" })

Visuals:Slider("Hat Transparency", 0, 90, 30, function(Value)
	local Hat = Cos.State.Hat
	if Hat then
		pcall(function()
			Hat.Transparency = Value / 100
		end)
	end
end, { Flag = "HatTrans" })

Visuals:Section("Aura")

Visuals:Toggle("Aura", false, function(On)
	Cos.State.Aura.On = On
	if On then
		local Ok = pcall(Cos.AuraApply)
		if not Ok then
			Nucleus:Notify("Aura", "Could not load the effect model.", "Error", 2)
		end
	else
		pcall(Cos.AuraClear)
	end
end, { Flag = "AuraFX" })

Visuals:Dropdown("Aura Type", { "angel", "starlight", "heavenly", "ribbon", "sakura", "wind", "flow", "star" }, "angel", function(Value)
	Cos.State.Aura.Type = Value
	if Cos.State.Aura.On then
		pcall(Cos.AuraApply)
	end
end, { Flag = "AuraType" })

Visuals:ColorPicker("Aura Colour", Color3.fromRGB(133, 220, 255), function()
	if Cos.State.Aura.On then
		pcall(Cos.AuraApply)
	end
end, { Flag = "AuraColor" })

Visuals:Section("Effects")

Visuals:Button("Clear All Visuals", function()
	ClearAllESP()
	for _, Player in ipairs(Players:GetPlayers()) do
		RemoveChams(Player)
	end
	if Cos then
		pcall(Cos.ClearHat)
		pcall(Cos.ClearTrail)
		pcall(Cos.AuraClear)
		pcall(Cos.CrossStop)
		pcall(Cos.StopHit)
		pcall(Cos.StopHitSelf)
	end
	Nucleus:Notify("Visuals", "Everything cleared.", "Success", 2)
end)

-- [ AIM ]
local Aim = {
	FOVCircle = nil,
}
local AimKeyElement = nil

local function ToKeyCode(Value)
	if Value == nil then
		return nil
	end
	local Ok, Kind = pcall(function()
		return typeof(Value)
	end)
	if Ok and Kind == "EnumItem" then
		return Value
	end
	if type(Value) == "string" then
		local OkCode, Code = pcall(function()
			return Enum.KeyCode[Value]
		end)
		if OkCode then
			return Code
		end
	end
	return nil
end

local ARM_PARTS = {
	"LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand",
	"Left Arm", "Right Arm", "Left Hand", "Right Hand",
}

local LEG_PARTS = {
	"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot",
	"Left Leg", "Right Leg", "Left Foot", "Right Foot",
}

local TORSO_PARTS = { "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart" }

local AIM_PARTS = {
	Head = { "Head" },
	Body = TORSO_PARTS,
	Nearest = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" },
	Torso = TORSO_PARTS,
	Arms = ARM_PARTS,
	Legs = LEG_PARTS,
	Random = { "Head", "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart" },
}

-- "Random" pools: the whole body, and everything except the head
local RANDOM_POOL = {}
for _, List in ipairs({ { "Head" }, TORSO_PARTS, ARM_PARTS, LEG_PARTS }) do
	for _, Name in ipairs(List) do
		table.insert(RANDOM_POOL, Name)
	end
end

local RANDOM_NOHEAD_POOL = {}
for _, List in ipairs({ TORSO_PARTS, ARM_PARTS, LEG_PARTS }) do
	for _, Name in ipairs(List) do
		table.insert(RANDOM_NOHEAD_POOL, Name)
	end
end

local function GetAimPart(Character)
	local Names = AIM_PARTS[FlagValue("AimHitPart", "Head")] or AIM_PARTS.Head
	for _, Name in ipairs(Names) do
		local Part = Character:FindFirstChild(Name)
		if Part and Part:IsA("BasePart") then
			return Part
		end
	end
	return Character:FindFirstChildWhichIsA("BasePart")
end

-- WALLCHECK: raycast from the camera to the hit part, ignoring yourself and the
-- target. Anything solid in between (map, props, other players) = not visible.
local function HasLineOfSight(Character, Part)
	local Origin = Camera.CFrame.Position
	local ToPart = Part.Position - Origin
	local Distance = ToPart.Magnitude
	if Distance < 2 then
		return true
	end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { LocalPlayer.Character, Character }
	Params.IgnoreWater = true
	SuppressHook = true
	local Ok, Result = pcall(function()
		return Workspace:Raycast(Origin, ToPart.Unit * math.max(Distance - 0.6, 1), Params)
	end)
	SuppressHook = false
	if not Ok then
		return true
	end
	return Result == nil
end

local AimTarget = nil

-- Centre = the crosshair (screen middle) or the mouse cursor when Cursor Follow is on
local function GetAimTarget(Center)
	local MaxDistance = FlagNumber("AimMaxDistance", 1000)
	local FOV = FlagNumber("AimFOV", 250)
	local Wallcheck = FlagValue("AimWallcheck", true)
	local MyRoot = GetRoot()
	local Best, BestScore = nil, math.huge

	for _, Player in ipairs(Players:GetPlayers()) do
		if IsEnemy(Player) then
			local Character = Player.Character
			local Root = GetRoot(Player)
			if Character and Root then
				local Dist = (MyRoot) and (Root.Position - MyRoot.Position).Magnitude or 0
				if Dist <= MaxDistance then
					local Part = GetAimPart(Character)
					local Point = ToScreen(Part and Part.Position or Root.Position)
					if Part and Point then
						local Score = (Point - Center).Magnitude
						if Score <= FOV and Score < BestScore then
							if not Wallcheck or HasLineOfSight(Character, Part) then
								Best, BestScore = Part, Score
							end
						end
					end
				end
			end
		end
	end
	return Best
end

local function GetAimCenter()
	if FlagValue("AimCursorFollow", false) then
		local Ok, Mouse = pcall(function()
			return UserInputService:GetMouseLocation()
		end)
		if Ok and Mouse then
			return Mouse
		end
	end
	local Viewport = Camera.ViewportSize
	return Vector2.new(Viewport.X * 0.5, Viewport.Y * 0.5)
end

local function UpdateAim()
	local Enabled = FlagValue("AimEnabled", false)
	-- nothing to do while the aimbot is off and the FOV circle is already hidden
	if not Enabled and not (Aim.FOVCircle and Aim.FOVCircle.Visible) then
		return
	end
	local Center = GetAimCenter()

	if HasDrawing then
		if not Aim.FOVCircle then
			local Ok, Circle = pcall(function()
				return Drawing.new("Circle")
			end)
			if Ok then
				Aim.FOVCircle = Circle
			end
		end
		if Aim.FOVCircle then
			if Enabled and FlagValue("AimShowFOV", false) then
				Aim.FOVCircle.Position = Center
				Aim.FOVCircle.Radius = FlagNumber("AimFOV", 250)
				Aim.FOVCircle.Thickness = 1
				Aim.FOVCircle.Filled = false
				Aim.FOVCircle.Color = Color3.fromRGB(255, 255, 255)
				Aim.FOVCircle.Visible = true
			else
				Aim.FOVCircle.Visible = false
			end
		end
	end

	if not Enabled then
		return
	end

	local KeyCode = ToKeyCode(AimKeyElement and AimKeyElement.Value) or ToKeyCode(FlagValue("AimKey", nil))
	local Held = KeyCode ~= nil and UserInputService:IsKeyDown(KeyCode)
	if not Held then
		AimTarget = nil
		return
	end

	local Part = GetAimTarget(Center)
	if not Part then
		AimTarget = nil
		return
	end
	AimTarget = Part

	-- small velocity prediction so a running target is not aimed behind
	local AimPosition = Part.Position
	local OkVel, Velocity = pcall(function()
		return Part.AssemblyLinearVelocity
	end)
	if OkVel and Velocity and Velocity.Magnitude > 1 then
		AimPosition = AimPosition + Velocity * 0.06
	end

	local Goal = CFrame.lookAt(Camera.CFrame.Position, AimPosition)
	local SmoothPercent = FlagNumber("AimSmooth", 45)
	if SmoothPercent >= 100 then
		Camera.CFrame = Goal
	else
		local Alpha = math.clamp(SmoothPercent / 100, 0.05, 0.99)
		Camera.CFrame = Camera.CFrame:Lerp(Goal, Alpha)
	end
end

AimTab:Section("Aimbot")

AimTab:Paragraph("How it works", "Hold the aim key and the camera locks onto the closest enemy inside the circle. Cursor Follow moves the circle to your mouse. You and your teammates are never targeted.")

AimTab:Toggle("Aimbot", false, function() end, { Flag = "AimEnabled" })
AimTab:Dropdown("Hit Part", { "Head", "Body", "Nearest" }, "Head", function() end, { Flag = "AimHitPart" })
AimKeyElement = AimTab:Keybind("Aim Key (hold)", "E", function() end, { Flag = "AimKey" })

AimTab:Toggle("Cursor Follow", false, function() end, { Flag = "AimCursorFollow" })
AimTab:Toggle("Wallcheck", true, function() end, { Flag = "AimWallcheck" })
AimTab:Toggle("Show FOV Circle", false, function() end, { Flag = "AimShowFOV" })

AimTab:Slider("FOV Radius", 20, 800, 250, function() end, { Flag = "AimFOV" })
AimTab:Slider("Smoothness", 5, 100, 45, function() end, { Flag = "AimSmooth" })
AimTab:Slider("Max Distance", 50, 3000, 1000, function() end, { Flag = "AimMaxDistance" })

local VEHICLE_NAMES = {
	"MissileTruck", "Motorcycle", "PatriotLoader", "RadarJammer",
	"Tank", "ArtilleryTruck", "ArmoredMissileTruck", "Humvee", "AATruck",
}

local VEHICLE_LOOKUP = {}
for _, Name in ipairs(VEHICLE_NAMES) do
	VEHICLE_LOOKUP[Name:lower()] = Name
end

local VehicleBoost = {
	Found = {},
	ScanAt = 0,
	Saved = setmetatable({}, { __mode = "k" }),
	AppliedCount = 0,
}

local function VehicleNameOf(Instance)
	local Name = Instance.Name:lower():gsub("%s*%d+$", "")
	return VEHICLE_LOOKUP[Name]
end

-- Hardware check: a model is a vehicle if it has a VehicleSeat or the game's DriveVelocity
-- mover. That way cars/APCs/helicopters/mod vehicles work without adding their names.
local function IsVehicleModel(Object)
	if not Object:IsA("Model") then
		return false
	end
	if VehicleNameOf(Object) then
		return true
	end
	if Players:GetPlayerFromCharacter(Object) then
		return false
	end
	return Object:FindFirstChildOfClass("VehicleSeat") ~= nil or Object:FindFirstChild("DriveVelocity", true) ~= nil
end

local function ScaleValue(Value, Mult)
	if type(Value) == "number" then
		return Value * Mult
	end
	local Ok, Kind = pcall(function()
		return typeof(Value)
	end)
	if Ok and Kind == "Vector3" then
		return Value * Mult
	end
	return nil
end

local NUMERIC_HINTS = { "speed", "torque", "power", "thrust", "accel", "velocity", "force" }

local function HasKeywordName(Name)
	local Lower = Name:lower()
	for _, Word in ipairs({ "vehicle", "car", "drive", "speed", "boost", "seat", "throttle", "tank", "truck", "engine", "wheel", "motor" }) do
		if Lower:find(Word, 1, true) then
			return true
		end
	end
	return false
end

local function LooksLikeSpeedName(Name)
	local Lower = Name:lower()
	for _, Hint in ipairs(NUMERIC_HINTS) do
		if Lower:find(Hint) then
			return true
		end
	end
	return false
end

local function SetScaled(Instance, Property, Mult)
	local Ok, Current = pcall(function()
		return Instance[Property]
	end)
	if not Ok or Current == nil then
		return false
	end
	local Saved = VehicleBoost.Saved[Instance]
	if not Saved then
		Saved = {}
		VehicleBoost.Saved[Instance] = Saved
	end
	local Record = Saved[Property]
	if not Record then
		Record = { Original = Current }
		Saved[Property] = Record
	end
	local Target = ScaleValue(Record.Original, Mult)
	if Target == nil then
		return false
	end
	pcall(function()
		Instance[Property] = Target
	end)
	return true
end

local RemoveAllDriveBoosts   -- defined further down, needs the forward name

local function RestoreVehicles()
	if RemoveAllDriveBoosts then
		RemoveAllDriveBoosts()
	end
	local Restored = 0
	for Instance, Saved in pairs(VehicleBoost.Saved) do
		if Instance then
			for Key, Record in pairs(Saved) do
				if type(Key) == "string" and Key:sub(1, 5) == "attr_" then
					pcall(function()
						Instance:SetAttribute(Key:sub(6), Record)
					end)
				elseif Key == "Value" and Instance:IsA("ValueBase") then
					pcall(function()
						Instance.Value = Record
					end)
				else
					pcall(function()
						Instance[Key] = Record.Original
					end)
				end
			end
			if Instance:IsA("Model") then
				pcall(function()
					Instance:SetAttribute("AstrayI_Boosted", nil)
				end)
			end
		end
	end
	VehicleBoost.Saved = setmetatable({}, { __mode = "k" })
	return Restored
end

local function ScanVehicles()
	local Found = {}
	local function Check(Object)
		if Object:IsA("Model") and IsVehicleModel(Object) then
			Found[Object] = true
		end
	end
	for _, Object in ipairs(Workspace:GetChildren()) do
		Check(Object)
		-- vehicles can sit inside a folder / a wreck model
		for _, Child in ipairs(Object:GetChildren()) do
			Check(Child)
		end
	end
	VehicleBoost.Found = Found
	VehicleBoost.ScanAt = os.clock()
	return Found
end

local function GetDrivenVehicle()
	local Humanoid = GetHumanoid()
	local Seat = Humanoid and Humanoid.SeatPart
	if not Seat then
		return nil
	end
	local Current = Seat
	while Current and Current ~= Workspace do
		if Current:IsA("Model") and IsVehicleModel(Current) then
			return Current
		end
		Current = Current.Parent
	end
	return nil
end

-- Custom seat systems do not always fill Humanoid.SeatPart, so fall back to the closest
-- vehicle when you are within 20 studs of it.
local function GetActiveVehicle()
	local Driven = GetDrivenVehicle()
	if Driven then
		return Driven, true
	end
	local Root = GetRoot()
	if not Root then
		return nil, false
	end
	local Best, BestDist = nil, 20
	for Model in pairs(VehicleBoost.Found) do
		if Model.Parent then
			local Primary = Model.PrimaryPart or Model:FindFirstChildWhichIsA("BasePart")
			if Primary then
				local Dist = (Primary.Position - Root.Position).Magnitude
				if Dist < BestDist then
					Best, BestDist = Model, Dist
				end
			end
		end
	end
	return Best, false
end

local function GetNearestVehicle()
	local Root = GetRoot()
	if not Root then
		return nil
	end
	local Best, BestDist = nil, math.huge
	for Model in pairs(VehicleBoost.Found) do
		if Model.Parent then
			local Primary = Model.PrimaryPart or Model:FindFirstChildWhichIsA("BasePart")
			if Primary then
				local Dist = (Primary.Position - Root.Position).Magnitude
				if Dist < BestDist then
					Best, BestDist = Model, Dist
				end
			end
		end
	end
	return Best
end

local BOOST_NAME = "AstrayI_Boost"

-- Every per-frame lookup is cached: a GetDescendants() walk each frame was the lag.
local VehicleCache = setmetatable({}, { __mode = "k" })

local function CacheOf(Instance)
	local Entry = VehicleCache[Instance]
	if not Entry then
		Entry = {}
		VehicleCache[Instance] = Entry
	end
	return Entry
end

local function GetDriveVelocity(Model)
	local Entry = CacheOf(Model)
	local Drive = Entry.Drive
	if Drive and Drive.Parent then
		return Drive
	end
	Drive = Model:FindFirstChild("DriveVelocity", true)
	if Drive and not Drive:IsA("BodyVelocity") then
		Drive = nil
	end
	Entry.Drive = Drive
	return Drive
end

local function RemoveDriveBoost(Model)
	for _, Descendant in ipairs(Model:GetDescendants()) do
		if Descendant.Name == BOOST_NAME then
			Descendant:Destroy()
		end
	end
end

RemoveAllDriveBoosts = function()
	for _, Object in ipairs(Workspace:GetDescendants()) do
		if Object.Name == BOOST_NAME then
			pcall(function()
				Object:Destroy()
			end)
		end
	end
end

local PhysicsLast = setmetatable({}, { __mode = "k" })

local function GetChassisPart(Model)
	local Entry = CacheOf(Model)
	local Part = Entry.Part
	if Part and Part.Parent then
		return Part
	end
	Part = Model.PrimaryPart
	if not (Part and Part:IsA("BasePart")) then
		Part = nil
	end
	Entry.Part = Part
	return Part
end

local GroundParams = nil

local function IsVehicleGrounded(Model, Part)
	local Entry = CacheOf(Model)
	local Now = os.clock()
	if Entry.GroundedAt and (Now - Entry.GroundedAt) < 0.1 then
		return Entry.Grounded
	end
	if not GroundParams then
		GroundParams = RaycastParams.new()
		GroundParams.FilterType = Enum.RaycastFilterType.Exclude
		GroundParams.IgnoreWater = true
	end
	GroundParams.FilterDescendantsInstances = { Model, LocalPlayer.Character }
	local Ok, Result = pcall(function()
		return Workspace:Raycast(Part.Position, Vector3.new(0, -7, 0), GroundParams)
	end)
	Entry.GroundedAt = Now
	Entry.Grounded = Ok and Result ~= nil
	return Entry.Grounded
end

local function PhysicsBoost(Model, Mult)
	local Part = GetChassisPart(Model)
	if not Part then
		return false
	end

	pcall(function()
		if Part:CanSetNetworkOwnership() then
			Part:SetNetworkOwner(LocalPlayer)
		end
	end)

	local Velocity = Part.AssemblyLinearVelocity
	local Flat = Vector3.new(Velocity.X, 0, Velocity.Z)
	local Speed = Flat.Magnitude
	if Speed < 2 then
		PhysicsLast[Model] = nil
		return false
	end

	-- never compound: if the current speed is the value we set ourselves, leave it alone
	local Last = PhysicsLast[Model]
	if Last and math.abs(Speed - Last) < 0.75 then
		return true
	end

	local Target = math.min(Speed * Mult, 500)
	PhysicsLast[Model] = Target
	pcall(function()
		Part.AssemblyLinearVelocity = Flat.Unit * Target + Vector3.new(0, Velocity.Y, 0)
	end)
	return true
end

-- VEHICLE BOOST MODES + LIVE DIAGNOSTICS
local BoostDebug = { Last = 0 }

local function GetBoostPart(Model)
	local Drive = GetDriveVelocity(Model)
	if Drive and Drive.Parent and Drive.Parent:IsA("BasePart") then
		return Drive.Parent, Drive
	end
	local Part = GetChassisPart(Model)
	return Part, Drive
end

local function TryOwnership(Part)
	local Entry = CacheOf(Part)
	local Now = os.clock()
	if Entry.OwnedAt and (Now - Entry.OwnedAt) < 2 then
		return Entry.Owned or false
	end
	local Ok, Value = pcall(function()
		if not Part:CanSetNetworkOwnership() then
			return false
		end
		Part:SetNetworkOwner(LocalPlayer)
		return true
	end)
	Entry.OwnedAt = Now
	Entry.Owned = (Ok and Value) and true or false
	return Entry.Owned
end

local BoostState = { Last = 0 }

-- ACCEL SPOOF: never snaps the velocity, only feeds acceleration towards the game's own
-- target speed x Multiplier, and clamps the vertical component so the car does not take off.
local function AccelSpoof(Model, Mult, Part, Drive)
	local Now = os.clock()
	local Dt = Now - (BoostState.Last or Now)
	BoostState.Last = Now
	if Dt <= 0 or Dt > 0.2 then
		Dt = 1 / 60
	end
	local Current = Part.AssemblyLinearVelocity
	local Flat = Vector3.new(Current.X, 0, Current.Z)
	local Dir, TargetSpeed
	if Drive and Vector3.new(Drive.Velocity.X, 0, Drive.Velocity.Z).Magnitude > 1 then
		local Target = Vector3.new(Drive.Velocity.X, 0, Drive.Velocity.Z)
		Dir = Target.Unit
		TargetSpeed = math.min(Target.Magnitude * Mult, 420)
	elseif Flat.Magnitude > 1 then
		Dir = Flat.Unit
		TargetSpeed = math.min(Flat.Magnitude * Mult, 420)
	else
		return true
	end
	if not IsVehicleGrounded(Model, Part) then
		return true
	end
	local Factor = math.clamp(Dt * 10, 0, 0.5)
	local NewFlat = Flat + (Dir * TargetSpeed - Flat) * Factor
	if NewFlat.Magnitude > TargetSpeed then
		NewFlat = NewFlat.Unit * TargetSpeed
	end
	local NewY = Current.Y
	if NewY > 6 then
		NewY = 6
	end
	pcall(function()
		Part.AssemblyLinearVelocity = Vector3.new(NewFlat.X, NewY, NewFlat.Z)
	end)
	return true
end

local function ApplyVehicleMode(Model, Mult, Mode)
	local Part, Drive = GetBoostPart(Model)
	if not Part then
		return false
	end
	TryOwnership(Part)

	-- standing still = no boost at all (no creeping, no jolt when you are parked)
	local FlatNow = Vector3.new(Part.AssemblyLinearVelocity.X, 0, Part.AssemblyLinearVelocity.Z)
	local DriveNow = 0
	if Drive then
		DriveNow = Vector3.new(Drive.Velocity.X, 0, Drive.Velocity.Z).Magnitude
	end
	if FlatNow.Magnitude < 3 and DriveNow < 3 then
		return true
	end

	if Mode == "Accel Spoof" then
		return AccelSpoof(Model, Mult, Part, Drive)
	end

	if Mode == "AssemblyVelocity" then
		if Drive then
			local Target = Drive.Velocity
			local Flat = Vector3.new(Target.X, 0, Target.Z)
			if Flat.Magnitude > 0.1 then
				local Current = Part.AssemblyLinearVelocity
				pcall(function()
					Part.AssemblyLinearVelocity = Vector3.new(Flat.X * Mult, Current.Y, Flat.Z * Mult)
				end)
			end
		else
			local Current = Part.AssemblyLinearVelocity
			local Flat = Vector3.new(Current.X, 0, Current.Z)
			if Flat.Magnitude > 0.5 then
				pcall(function()
					Part.AssemblyLinearVelocity = Flat.Unit * (Flat.Magnitude * Mult) + Vector3.new(0, Current.Y, 0)
				end)
			end
		end
		return true
	end

	if Mode == "Impulse" then
		local Current = Part.AssemblyLinearVelocity
		local Flat = Vector3.new(Current.X, 0, Current.Z)
		local TargetSpeed
		if Drive then
			local Target = Drive.Velocity
			TargetSpeed = Vector3.new(Target.X, 0, Target.Z).Magnitude * Mult
		elseif Flat.Magnitude > 0.1 then
			TargetSpeed = Flat.Magnitude * Mult
		end
		if TargetSpeed and Flat.Magnitude > 0.1 then
			local Want = Flat.Unit * TargetSpeed
			local Delta = Want - Flat
			pcall(function()
				Part.AssemblyLinearVelocity = Flat + Delta * 0.35 + Vector3.new(0, Current.Y, 0)
			end)
		end
		return true
	end

	return false
end

local function LogVehicleState(Model, IsDriven)
	local Part, Drive = GetBoostPart(Model)
	print("[AstrayI][VEHICLE] ---- " .. tostring(Model and Model.Name) .. " | driven=" .. tostring(IsDriven))
	if not Part then
		print("[AstrayI][VEHICLE] no chassis part found")
		return
	end
	local Owner, OwnerOk = nil, pcall(function()
		Owner = Part:GetNetworkOwner()
	end)
	local CanOwn = false
	pcall(function()
		CanOwn = Part:CanSetNetworkOwnership()
	end)
	print(string.format("[AstrayI][VEHICLE] chassis=%s | networkOwner=%s | canSetOwner=%s",
		Part.Name, OwnerOk and (Owner and Owner.Name or "SERVER") or "?", tostring(CanOwn)))
	local Speed = Part.AssemblyLinearVelocity.Magnitude
	if Drive then
		print(string.format("[AstrayI][VEHICLE] DriveVelocity=%.2f | assemblySpeed=%.2f | maxForce=%s",
			Drive.Velocity.Magnitude, Speed, tostring(Drive.MaxForce)))
	else
		print(string.format("[AstrayI][VEHICLE] DriveVelocity MISSING | assemblySpeed=%.2f", Speed))
	end
end

local function DumpValue(Value)
	if Value == nil then
		return "nil"
	end
	if type(Value) == "number" then
		if Value ~= math.floor(Value) then
			return string.format("%.3f", Value)
		end
		return tostring(Value)
	elseif type(Value) == "string" then
		return string.format("%q", Value)
	elseif type(Value) == "boolean" then
		return tostring(Value)
	end
	local Ok, Kind = pcall(function()
		return typeof(Value)
	end)
	if Ok then
		if Kind == "EnumItem" then
			return tostring(Value)
		elseif Kind == "Vector3" then
			return string.format("(%.2f,%.2f,%.2f)", Value.X, Value.Y, Value.Z)
		elseif Kind == "Instance" then
			return Value.ClassName .. ":" .. Value.Name
		end
	end
	return tostring(Value)
end

local DUMP_PROPS = {
	"MaxSpeed", "Torque", "TurnSpeed", "AreHingesDetected",
	"AngularVelocity", "AngularSpeed", "MotorMaxTorque", "MotorMaxAcceleration",
	"MaxTorque", "MaxForce", "MaxVelocity", "Velocity", "Force", "ActuatorType",
	"ServoMaxTorque", "TargetAngle", "Speed", "LimitsEnabled", "UpperLimit", "LowerLimit",
}

local function BuildVehicleDump()
	local Lines = {}
	local function Add(Line)
		Lines[#Lines + 1] = Line
	end

	Add("== ASTRAY VEHICLE DUMP ==")
	Add("place " .. tostring(game.PlaceId) .. " | " .. os.date("%H:%M:%S"))
	local Humanoid = GetHumanoid()
	local Seat = Humanoid and Humanoid.SeatPart
	Add("seated: " .. (Seat and (Seat.ClassName .. ":" .. Seat.Name) or "no"))

	-- what you sit in comes first, it is what has to be boosted
	local Driven = GetDrivenVehicle()
	if Driven then
		Add("driving: " .. Driven.Name)
	end

	local Seen = {}
	for Model in pairs(VehicleBoost.Found) do
		if Model.Parent then
			local TypeName = VehicleNameOf(Model) or Model.Name
			if not Seen[TypeName] then
				Seen[TypeName] = true
				Add("")
				Add("### " .. TypeName .. "  (" .. Model.Name .. ")")
				local OkTags, Tags = pcall(function()
					return game:GetService("CollectionService"):GetTags(Model)
				end)
				if OkTags and Tags and #Tags > 0 then
					Add("  tags: " .. table.concat(Tags, ", "))
				end
				local OkAttr, Attrs = pcall(function()
					return Model:GetAttributes()
				end)
				if OkAttr and Attrs then
					for Name, Value in pairs(Attrs) do
						Add("  attr " .. Name .. " = " .. DumpValue(Value))
					end
				end
				for _, Descendant in ipairs(Model:GetDescendants()) do
					local Class = Descendant.ClassName
					if Descendant:IsA("VehicleSeat") or Descendant:IsA("Seat") then
						Add("  seat " .. Class .. ":" .. Descendant.Name)
					elseif Descendant:IsA("Constraint") then
						Add("  constraint " .. Class .. ":" .. Descendant.Name)
					elseif Descendant:IsA("BodyMover") then
						Add("  mover " .. Class .. ":" .. Descendant.Name)
					elseif Descendant:IsA("Script") or Descendant:IsA("LocalScript") or Descendant:IsA("ModuleScript") then
						Add("  script " .. Class .. ":" .. Descendant.Name)
					end
					if Descendant:IsA("VehicleSeat") or Descendant:IsA("Seat") or Descendant:IsA("Constraint")
						or Descendant:IsA("BodyMover") then
						for _, Property in ipairs(DUMP_PROPS) do
							local Ok, Value = pcall(function()
								return Descendant[Property]
							end)
							if Ok and Value ~= nil then
								Add("      " .. Property .. " = " .. DumpValue(Value))
							end
						end
					elseif Descendant:IsA("ValueBase") then
						local Ok, Value = pcall(function()
							return Descendant.Value
						end)
						if Ok then
							Add("  value " .. Class .. ":" .. Descendant.Name .. " = " .. DumpValue(Value))
						end
					end
				end
				local OkMass, Mass = pcall(function()
					return Model:GetMass()
				end)
				if OkMass then
					Add(string.format("  mass %.1f", Mass))
				end
			end
		end
	end

	Add("")
	Add("--- REMOTES (vehicle related) ---")
	local Count = 0
	for _, Object in ipairs(game:GetService("ReplicatedStorage"):GetDescendants()) do
		if Object:IsA("RemoteEvent") or Object:IsA("RemoteFunction") or Object:IsA("UnreliableRemoteEvent") then
			if LooksLikeSpeedName(Object.Name) or HasKeywordName(Object.Name) then
				Add("  " .. tostring(Object.Parent and Object.Parent.Name) .. "." .. Object.Name)
				Count = Count + 1
				if Count >= 40 then
					break
				end
			end
		end
	end
	if Count == 0 then
		Add("  none")
	end
	Add("== END ==")
	return table.concat(Lines, "\n")
end

local function UpdateVehicleBoost()
	if not FlagValue("VehBoost", false) then
		if next(VehicleBoost.Saved) ~= nil then
			RestoreVehicles()
		end
		return
	end

	if (os.clock() - VehicleBoost.ScanAt) > 5 then
		ScanVehicles()
	end

	local Mult = math.clamp(FlagNumber("VehMult", 4), 1, 20)
	local OnlyDriving = FlagValue("VehOnlyDriving", true)
	local Choice = FlagValue("VehTarget", "Auto")
	local Targets = {}

	if Choice == "All" then
		for Model in pairs(VehicleBoost.Found) do
			if Model.Parent then
				table.insert(Targets, Model)
			end
		end
	elseif Choice == "Auto" then
		local Driven = GetDrivenVehicle()
		local Model = Driven or GetNearestVehicle()
		if Model then
			table.insert(Targets, Model)
		end
	else
		-- one specific vehicle type
		for Model in pairs(VehicleBoost.Found) do
			if Model.Parent and VehicleNameOf(Model) == Choice then
				table.insert(Targets, Model)
			end
		end
	end

	if OnlyDriving and Choice ~= "All" then
		local Driven = GetDrivenVehicle()
		if not Driven then
			return
		end
		Targets = { Driven }
	end

	local Applied = 0
	local Physics = FlagValue("VehPhysics", true)
	local Mode = FlagValue("VehMode", "Accel Spoof")
	for _, Model in ipairs(Targets) do
		if Physics then
			if ApplyVehicleMode(Model, Mult, Mode) then
				Applied = Applied + 1
			else
				pcall(PhysicsBoost, Model, Mult)
			end
		end
		pcall(function()
			Model:SetAttribute("AstrayI_Boosted", Mult)
		end)
	end
	VehicleBoost.AppliedCount = Applied
end

-- WEAPON: NO RECOIL + WEAPON DUMP
local Weapon = {}

local function GetEquippedTool()
	local Character = LocalPlayer.Character
	if not Character then
		return nil
	end
	return Character:FindFirstChildOfClass("Tool")
end

local function PitchOf(CFrameValue)
	return math.asin(math.clamp(CFrameValue.LookVector.Y, -1, 1))
end

local function YawOf(CFrameValue)
	return math.atan2(-CFrameValue.LookVector.X, -CFrameValue.LookVector.Z)
end

local NoRecoilState = { Pitch = nil, Yaw = nil, LastShot = 0 }

local function NoRecoilStep()
	if not FlagValue("NoRecoil", false) then
		NoRecoilState.Pitch = nil
		NoRecoilState.Yaw = nil
		return
	end
	-- nothing to compensate unless a shot actually happened just now
	if (os.clock() - (NoRecoilState.LastShot or 0)) > 0.7 then
		NoRecoilState.Pitch = nil
		NoRecoilState.Yaw = nil
		return
	end
	-- sitting in a vehicle / on a seat: the game owns the camera there
	local Humanoid = GetHumanoid()
	if Humanoid and Humanoid.SeatPart then
		NoRecoilState.Pitch = nil
		NoRecoilState.Yaw = nil
		return
	end
	local Current = Camera.CFrame
	local Pitch = PitchOf(Current)
	local Yaw = YawOf(Current)
	if NoRecoilState.Pitch == nil then
		NoRecoilState.Pitch = Pitch
		NoRecoilState.Yaw = Yaw
		return
	end

	-- if the player is actually moving the mouse, that is real aim: follow it
	local Delta = UserInputService:GetMouseDelta()
	if Delta and Delta.Magnitude > 1.5 then
		NoRecoilState.Pitch = Pitch
		NoRecoilState.Yaw = Yaw
		return
	end

	local PitchDelta = Pitch - NoRecoilState.Pitch
	local YawDelta = Yaw - NoRecoilState.Yaw
	if YawDelta > math.pi then
		YawDelta = YawDelta - math.pi * 2
	elseif YawDelta < -math.pi then
		YawDelta = YawDelta + math.pi * 2
	end

	-- recoil is an upward kick plus a small sideways drift
	local Correction = math.max(PitchDelta, 0)
	local SideCorrection = (math.abs(YawDelta) < 0.06) and YawDelta or 0
	if Correction > 0.0004 or math.abs(SideCorrection) > 0.0004 then
		pcall(function()
			Camera.CFrame = CFrame.new(Current.Position) * CFrame.fromEulerAnglesYXZ(
				Pitch - Correction,
				Yaw - SideCorrection,
				0
			)
		end)
		-- keep the reference: the kick was cancelled, the view did not really move
	else
		NoRecoilState.Pitch = Pitch
		NoRecoilState.Yaw = Yaw
	end
end

pcall(function()
	RunService:BindToRenderStep("AstrayI_NoRecoil", Enum.RenderPriority.Camera.Value + 1, function()
		pcall(NoRecoilStep)
	end)
end)

Fly = { Enabled = false, Gyro = nil, Part = nil }

FlyCleanup = function()
	if Fly.Gyro and Fly.Gyro.Parent then
		Fly.Gyro:Destroy()
	end
	Fly.Gyro = nil
	Fly.Part = nil
end

local function FlyStep()
	local Model = GetActiveVehicle()
	if not Model then
		FlyCleanup()
		return
	end
	local Part = GetBoostPart(Model)
	if not Part then
		FlyCleanup()
		return
	end
	if Fly.Part ~= Part then
		FlyCleanup()
		Fly.Part = Part
	end
	TryOwnership(Part)

	local Speed = math.clamp(FlagNumber("FlySpeed", 120), 30, 400)
	local Look = Camera.CFrame
	local Forward = Vector3.new(Look.LookVector.X, 0, Look.LookVector.Z)
	if Forward.Magnitude < 0.01 then
		Forward = Vector3.new(0, 0, -1)
	else
		Forward = Forward.Unit
	end
	local Right = Vector3.new(Look.RightVector.X, 0, Look.RightVector.Z)
	if Right.Magnitude < 0.01 then
		Right = Vector3.new(1, 0, 0)
	else
		Right = Right.Unit
	end

	local Move = Vector3.zero
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		Move = Move + Forward
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		Move = Move - Forward
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		Move = Move + Right
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		Move = Move - Right
	end

	local Horizontal = Vector3.zero
	if Move.Magnitude > 0.01 then
		Horizontal = Move.Unit * Speed
	end
	local Vertical = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E) then
		Vertical = Speed * 0.6
	elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
		Vertical = -Speed * 0.6
	end

	pcall(function()
		Part.AssemblyLinearVelocity = Vector3.new(Horizontal.X, Vertical, Horizontal.Z)
	end)

	-- keep it level and facing where the camera looks (no tumbling from the suspension)
	if FlagValue("FlyStabilize", true) then
		if not (Fly.Gyro and Fly.Gyro.Parent == Part) then
			local Gyro = Instance.new("BodyGyro")
			Gyro.Name = "AstrayI_FlyGyro"
			Gyro.P = 20000
			Gyro.D = 500
			Gyro.MaxTorque = Vector3.new(4e6, 4e6, 4e6)
			Gyro.Parent = Part
			Fly.Gyro = Gyro
		end
		local Yaw = math.atan2(-Forward.X, -Forward.Z)
		pcall(function()
			Fly.Gyro.CFrame = CFrame.Angles(0, Yaw, 0)
		end)
	elseif Fly.Gyro then
		Fly.Gyro:Destroy()
		Fly.Gyro = nil
	end
end

local function SetVehicleFly(On, Silent2)
	Fly.Enabled = On
	if not On then
		FlyCleanup()
	end
	if FlyToggleElement and not Silent2 then
		pcall(function()
			FlyToggleElement:Set(On)
		end)
	end
	if not Silent2 then
		Nucleus:Notify("Vehicle Fly", On and "Flying - WASD, E up, Q down (Space/Ctrl also work)." or "Off.", On and "Success" or "Info", 2)
	end
end

-- AMBIENCE: SKYBOX ONLY
local Lighting = game:GetService("Lighting")
local Scene = { OwnSky = nil }

-- Real six-face skyboxes (asset ids are public Roblox images, same layout as Sky object:
-- Bk / Dn / Ft / Lf / Rt / Up). Faces get swapped on the game's own Sky when it has one.
local SKYBOXES = {
	Clouds = {
		Bk = 6444884337, Dn = 6444884785, Ft = 6444884337,
		Lf = 6444884337, Rt = 6444884337, Up = 6412503613,
		Stars = 0,
	},
	["Night Sky"] = {
		Bk = 15536110634, Dn = 15536112543, Ft = 15536116141,
		Lf = 15536114370, Rt = 15536118762, Up = 15536117282,
		Stars = 3000,
	},
	["Deep Space"] = {
		Bk = 2570432999, Dn = 2570433005, Ft = 2570432998,
		Lf = 2570433000, Rt = 2570432997, Up = 2570432996,
		Stars = 5000,
	},
	Sunset = {
		Bk = 16136021536, Dn = 16136025360, Ft = 16136021536,
		Lf = 16136021536, Rt = 16136021536, Up = 16136023362,
		Stars = 0,
	},
	Classic = {
		Bk = 92464172, Dn = 92464250, Ft = 92464217,
		Lf = 92464234, Rt = 92464189, Up = 92464157,
		Stars = 0,
	},
	["Alt Ground"] = {
		Bk = 225469345, Dn = 225469349, Ft = 225469359,
		Lf = 225469364, Rt = 225469372, Up = 225469380,
		Stars = 0,
	},
	Dreamy = {
		Bk = 6372755569, Dn = 6372755569, Ft = 6372755569,
		Lf = 6372755569, Rt = 6372755569, Up = 6372755569,
		Stars = 0,
	},
}

local FACE_PROPS = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }

-- returns the Sky we can write to: the game's own one, or ours if there is none
local function GetSky()
	local Existing = Lighting:FindFirstChildOfClass("Sky")
	if Existing then
		return Existing
	end
	if Scene.OwnSky and Scene.OwnSky.Parent then
		return Scene.OwnSky
	end
	local Sky = Instance.new("Sky")
	Sky.Name = "AstrayI_Sky"
	Sky.Parent = Lighting
	Scene.OwnSky = Sky
	return Sky
end

local function RestoreSkybox()
	if Scene.OriginalFaces then
		local Existing = Lighting:FindFirstChildOfClass("Sky")
		if Existing then
			for Property, Value in pairs(Scene.OriginalFaces) do
				pcall(function()
					Existing[Property] = Value
				end)
			end
		end
		Scene.OriginalFaces = nil
	end
	if Scene.OwnSky then
		pcall(function()
			Scene.OwnSky:Destroy()
		end)
		Scene.OwnSky = nil
	end
end

ApplySkybox = function(Name)
	local Preset = SKYBOXES[Name]
	if not Preset then
		RestoreSkybox()
		return
	end
	local Sky = GetSky()
	if not Scene.OriginalFaces and Sky ~= Scene.OwnSky then
		local Faces = {}
		for _, Property in ipairs(FACE_PROPS) do
			local Ok, Value = pcall(function()
				return Sky[Property]
			end)
			if Ok then
				Faces[Property] = Value
			end
		end
		Scene.OriginalFaces = Faces
	end
	local Ids = {
		SkyboxBk = Preset.Bk, SkyboxDn = Preset.Dn, SkyboxFt = Preset.Ft,
		SkyboxLf = Preset.Lf, SkyboxRt = Preset.Rt, SkyboxUp = Preset.Up,
	}
	for Property, Id in pairs(Ids) do
		pcall(function()
			Sky[Property] = "rbxassetid://" .. tostring(Id)
		end)
	end
	pcall(function()
		Sky.StarCount = Preset.Stars or 0
	end)
	pcall(function()
		Sky.CelestialBodiesShown = (Preset.Stars or 0) > 0
	end)
end

local InfAmmo = { On = false, Tables = {}, Original = {}, LastScan = 0, Target = 5000, Warned = false }

local function FindAmmoEntries()
	local GC = nil
	pcall(function()
		GC = getgc(true)
	end)
	if type(GC) ~= "table" then
		pcall(function()
			GC = getgc()
		end)
	end
	if type(GC) ~= "table" then
		return nil
	end
	local Added = 0
	for _, Object in ipairs(GC) do
		if type(Object) == "table" then
			local Mag = rawget(Object, "mag")
			local Reserve = rawget(Object, "reserve")
			if type(Mag) == "number" and type(Reserve) == "number"
				and (rawget(Object, "cfg") ~= nil or rawget(Object, "tool") ~= nil or rawget(Object, "refundableAt") ~= nil)
				and not InfAmmo.Original[Object] then
				InfAmmo.Original[Object] = { mag = Mag, reserve = Reserve }
				table.insert(InfAmmo.Tables, Object)
				Added = Added + 1
			end
		end
	end
	return Added
end

local MagWatch = {}

local function WatchTool(Tool, MagSize)
	if MagWatch[Tool] then
		return
	end
	MagWatch[Tool] = true
	pcall(function()
		Tool:GetAttributeChangedSignal("MagCount"):Connect(function()
			if not FlagValue("InfAmmoGC", false) then
				return
			end
			pcall(function()
				local Value = Tool:GetAttribute("MagCount")
				if type(Value) == "number" and Value < MagSize then
					Tool:SetAttribute("MagCount", MagSize)
				end
			end)
		end)
	end)
end

local function SyncMagAttributes()
	local Config = nil
	pcall(function()
		local Module = game:GetService("ReplicatedStorage"):FindFirstChild("WeaponAmmoConfig")
		if Module then
			Config = require(Module)
		end
	end)
	local Character = LocalPlayer.Character
	local Containers = {}
	if Character then
		table.insert(Containers, Character)
	end
	local Backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if Backpack then
		table.insert(Containers, Backpack)
	end
	for _, Container in ipairs(Containers) do
		for _, Tool in ipairs(Container:GetChildren()) do
			if Tool:IsA("Tool") then
				local MagSize = 30
				if type(Config) == "table" and type(Config[Tool.Name]) == "table" and type(Config[Tool.Name].MagSize) == "number" then
					MagSize = Config[Tool.Name].MagSize
				end
				WatchTool(Tool, MagSize)
				pcall(function()
					if Tool:GetAttribute("MagCount") ~= MagSize then
						Tool:SetAttribute("MagCount", MagSize)
					end
				end)
			end
		end
	end
end

local function PumpAmmo()
	pcall(SyncMagAttributes)
	for _, Entry in ipairs(InfAmmo.Tables) do
		pcall(function()
			local MagSize = 0
			if type(Entry.cfg) == "table" and type(Entry.cfg.MagSize) == "number" then
				MagSize = Entry.cfg.MagSize
			end
			if MagSize <= 0 then
				MagSize = 999
			end
			if type(Entry.mag) == "number" and Entry.mag < MagSize then
				Entry.mag = MagSize
			end
			if type(Entry.reserve) == "number" and Entry.reserve < InfAmmo.Target then
				Entry.reserve = InfAmmo.Target
			end
		end)
	end
end

local function ResetInfAmmoCache()
	InfAmmo.Tables = {}
	InfAmmo.Original = {}
	InfAmmo.On = false
end

local function StopInfAmmo()
	for Entry, Values in pairs(InfAmmo.Original) do
		pcall(function()
			Entry.reserve = Values.reserve
			Entry.mag = Values.mag
		end)
	end
	InfAmmo.Original = {}
	InfAmmo.Tables = {}
	InfAmmo.On = false
end

local function UpdateInfAmmo()
	if not FlagValue("InfAmmoGC", false) then
		if InfAmmo.On then
			StopInfAmmo()
		end
		return
	end
	if not InfAmmo.On then
		local Added = FindAmmoEntries()
		if Added == nil then
			if not InfAmmo.Warned then
				InfAmmo.Warned = true
				Nucleus:Notify("Infinite Ammo", "getgc is blocked in this executor - not available.", "Error", 5)
			end
			return
		end
		InfAmmo.On = true
		InfAmmo.LastScan = os.clock()
	end
	PumpAmmo()
	local Now = os.clock()
	-- after a respawn every cached entry is dead: rescan fast and keep retrying while empty
	if #InfAmmo.Tables == 0 or (Now - InfAmmo.LastScan > 1.5) then
		if #InfAmmo.Tables == 0 then
			ResetInfAmmoCache()
		end
		InfAmmo.LastScan = Now
		if FindAmmoEntries() then
			PumpAmmo()
		end
	end
end

local FireRate = { On = false, Original = {}, Warned = false }

local function GetAmmoConfigTable()
	local Ok, Config = pcall(function()
		local Module = game:GetService("ReplicatedStorage"):FindFirstChild("WeaponAmmoConfig")
		if not Module then
			return nil
		end
		return require(Module)
	end)
	if Ok and type(Config) == "table" then
		return Config
	end
	return nil
end

local function PumpFireRate()
	local Config = GetAmmoConfigTable()
	if not Config then
		return false
	end
	local Target = math.clamp(FlagNumber("FireRateMS", 40), 10, 300) / 1000
	for Name, Entry in pairs(Config) do
		if type(Entry) == "table" and type(Entry.FireInterval) == "number" then
			if FireRate.Original[Name] == nil then
				FireRate.Original[Name] = Entry.FireInterval
			end
			-- only ever faster, never slower
			if Entry.FireInterval > Target then
				pcall(function()
					Entry.FireInterval = Target
				end)
			end
		end
	end
	return true
end

local function StopFireRate()
	local Config = GetAmmoConfigTable()
	if Config then
		for Name, Interval in pairs(FireRate.Original) do
			local Entry = Config[Name]
			if type(Entry) == "table" then
				pcall(function()
					Entry.FireInterval = Interval
				end)
			end
		end
	end
	FireRate.Original = {}
	FireRate.On = false
end

local function ResetFireRateCache()
	FireRate.Original = {}
	FireRate.On = false
end

local FirePump = { Next = 0, Shots = 0, Started = 0, Rate = 0 }

local function GetToolFireRemote(Tool)
	local RS = game:GetService("ReplicatedStorage")
	local Direct = RS:FindFirstChild(Tool.Name .. "Fire")
	if Direct and (Direct:IsA("RemoteEvent") or Direct:IsA("UnreliableRemoteEvent")) then
		return Direct
	end
	local Lower = Tool.Name:lower()
	local Best, BestScore = nil, 2
	for _, Object in ipairs(RS:GetChildren()) do
		if Object:IsA("RemoteEvent") then
			local Name = Object.Name:lower()
			if Name:find("fire", 1, true) then
				local Score = 0
				for Index = 1, math.min(#Name, #Lower) do
					if Name:sub(Index, Index) == Lower:sub(Index, Index) then
						Score = Index
					else
						break
					end
				end
				if Score > BestScore then
					Best, BestScore = Object, Score
				end
			end
		end
	end
	return Best
end

local function DirectFire(Tool, Remote)
	local Origin = Camera.CFrame.Position
	local Handle = Tool:FindFirstChild("Handle")
	if Handle and Handle:IsA("BasePart") then
		Origin = Handle.Position
	end
	local Direction = Camera.CFrame.LookVector
	local Target = AimShare.Part
	if Target and Target.Parent then
		Direction = (Target.Position - Origin).Unit
	end
	SuppressHook = true
	local Ok = pcall(function()
		Remote:FireServer(Origin, Direction, nil, nil)
	end)
	SuppressHook = false
	return Ok
end

local function UpdateFirePump()
	if not FlagValue("FireRateGC", false) then
		FirePump.Next = 0
		return
	end
	if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		FirePump.Next = 0
		FirePump.Shots = 0
		FirePump.Started = 0
		return
	end
	local Tool = GetEquippedTool()
	if not Tool then
		return
	end
	local Interval = math.clamp(FlagNumber("FireRateMS", 40), 10, 300) / 1000
	local Now = os.clock()
	if Now < FirePump.Next then
		return
	end
	FirePump.Next = Now + Interval
	local Remote = GetToolFireRemote(Tool)
	if Remote then
		DirectFire(Tool, Remote)
	else
		pcall(function()
			Tool:Activate()
			Tool:Deactivate()
		end)
	end
	FirePump.Shots = FirePump.Shots + 1
	if FirePump.Started == 0 then
		FirePump.Started = Now
	elseif Now - FirePump.Started > 1 then
		FirePump.Rate = FirePump.Shots / (Now - FirePump.Started)
		FirePump.Shots = 0
		FirePump.Started = Now
	end
end

local function UpdateFireRate()
	if not FlagValue("FireRateGC", false) then
		if FireRate.On then
			StopFireRate()
		end
		return
	end
	if not FireRate.On then
		if PumpFireRate() == false then
			if not FireRate.Warned then
				FireRate.Warned = true
				Nucleus:Notify("Fire Rate", "WeaponAmmoConfig not reachable - not available.", "Error", 5)
			end
			return
		end
		FireRate.On = true
	else
		PumpFireRate()
	end
end

local AmmoHooks = { Character = nil }

local function RearmAmmo()
	pcall(function()
		if FlagValue("InfAmmoGC", false) then
			ResetInfAmmoCache()
			if FindAmmoEntries() then
				PumpAmmo()
			end
		end
		if FlagValue("FireRateGC", false) then
			pcall(PumpFireRate)
		end
	end)
end

local function BindAmmoHooks()
	local Character = LocalPlayer.Character
	if not Character or Character == AmmoHooks.Character then
		return
	end
	AmmoHooks.Character = Character
	pcall(function()
		Character.ChildAdded:Connect(function(Child)
			if Child:IsA("Tool") then
				task.delay(0.4, RearmAmmo)
				task.delay(1.2, RearmAmmo)
			end
		end)
		Character.ChildRemoved:Connect(function(Child)
			if Child:IsA("Tool") then
				task.delay(0.4, RearmAmmo)
			end
		end)
	end)
	local Backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if Backpack then
		pcall(function()
			Backpack.ChildAdded:Connect(function()
				task.delay(0.5, RearmAmmo)
			end)
		end)
	end
end

pcall(function()
	LocalPlayer.CharacterAdded:Connect(function()
		AmmoHooks.Character = nil
		task.delay(1.5, RearmAmmo)
		task.delay(3.5, RearmAmmo)
		task.delay(6, RearmAmmo)
	end)
end)

-- COMBAT: TRIGGERBOT + ENTRENCH
local Trigger = { Next = 0 }
local Entrench = { Next = 0, DigRate = 0.6 }

-- click through whatever the executor exposes
local function ClickMouse()
	local Ok = pcall(function()
		if type(mouse1click) == "function" then
			mouse1click()
			return
		end
		error("no mouse1click")
	end)
	if Ok then
		return true
	end
	local Ok2 = pcall(function()
		local VIM = game:GetService("VirtualInputManager")
		local Pos = UserInputService:GetMouseLocation()
		VIM:SendMouseButtonEvent(Pos.X, Pos.Y, 0, true, game, 1)
		VIM:SendMouseButtonEvent(Pos.X, Pos.Y, 0, false, game, 1)
	end)
	if Ok2 then
		return true
	end
	local Ok3 = pcall(function()
		VirtualUser:ClickButton1(UserInputService:GetMouseLocation())
	end)
	if Ok3 then
		return true
	end
	return pcall(function()
		VirtualUser:ClickButton1(Vector2.new())
	end)
end

-- exactly what the crosshair is pointing at (not a FOV guess)
local function GetCrosshairEnemy()
	local Range = FlagNumber("TrigRange", 600)
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	local Ignore = { LocalPlayer.Character }
	if ESP.Storage then
		table.insert(Ignore, ESP.Storage)
	end
	Params.FilterDescendantsInstances = Ignore
	Params.IgnoreWater = true
	SuppressHook = true
	local Ok, Result = pcall(function()
		return Workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * Range, Params)
	end)
	SuppressHook = false
	if not Ok or not Result then
		return nil
	end
	local Node = Result.Instance
	for _ = 1, 8 do
		if not Node then
			break
		end
		local Player = Players:GetPlayerFromCharacter(Node)
		if Player then
			if IsEnemy(Player) then
				return Player
			end
			return nil
		end
		Node = Node.Parent
	end
	return nil
end

local function UpdateTriggerbot()
	if not FlagValue("TrigBot", false) then
		return
	end
	if os.clock() < Trigger.Next then
		return
	end
	local Delay = math.clamp(FlagNumber("TrigDelay", 60), 0, 500) / 1000
	if GetCrosshairEnemy() then
		Trigger.Next = os.clock() + Delay
		if not ClickMouse() then
			Trigger.Next = os.clock() + 1
		end
	end
end

local function GetEntrenchRemote()
	local Folder = game:GetService("ReplicatedStorage"):FindFirstChild("Entrenchment")
	return Folder and Folder:FindFirstChild("EntrenchRemote")
end

local function GetDigPosition()
	local Root = GetRoot()
	if not Root then
		return nil
	end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { LocalPlayer.Character }
	Params.IgnoreWater = true
	local Base = Root.Position
	local Ok, Result = pcall(function()
		return Workspace:Raycast(Base + Vector3.new(0, 5, 0), Vector3.new(0, -70, 0), Params)
	end)
	local Hit = (Ok and Result) and Result.Position or (Base - Vector3.new(0, 2.5, 0))
	return Hit + Vector3.new(0, 0.45, 0)
end

local function DigOnce()
	local Remote = GetEntrenchRemote()
	if not Remote then
		return false
	end
	local Pos = GetDigPosition()
	if not Pos then
		return false
	end
	local Look = Camera.CFrame.LookVector
	local Yaw = math.atan2(-Look.X, -Look.Z)
	pcall(function()
		Remote:FireServer("place", "TrenchSection", Pos, Yaw, nil)
	end)
	return true
end

local function UpdateEntrench()
	if not FlagValue("DigFast", false) then
		return
	end
	local Now = os.clock()
	if Now < Entrench.Next then
		return
	end
	Entrench.Next = Now + Entrench.DigRate
	DigOnce()
end

-- FACTORY / AUTO CRAFT (rockets, missiles)
-- Captured traffic:
--   FactoryRemote:FireServer("start", "R-1")
--   FactoryRemote:FireServer("progress", "hit", n)
--   FactoryRemote:FireServer("result", "R-1", true)
local Factory = { Next = 0, LastItem = nil }

local function GetFactoryRemote()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Folder = ReplicatedStorage:FindFirstChild("Factory")
	if not Folder then
		return nil
	end
	local Remotes = Folder:FindFirstChild("Remotes") or Folder
	return Remotes:FindFirstChild("FactoryRemote")
end

-- looks for the ASSEMBLING panel and returns the item code plus the gui that holds it
local function ScanForPanel(Container)
	if not Container then
		return nil, nil
	end
	local Item, Gui = nil, nil
	pcall(function()
		local Targets = {}
		if Container:IsA("ScreenGui") or Container:IsA("Layers") then
			table.insert(Targets, Container)
		else
			for _, Child in ipairs(Container:GetChildren()) do
				if Child:IsA("ScreenGui") or Child:IsA("BillboardGui") or Child:IsA("SurfaceGui") then
					table.insert(Targets, Child)
				end
			end
		end
		for _, Target in ipairs(Targets) do
			for _, Desc in ipairs(Target:GetDescendants()) do
				if Desc:IsA("TextLabel") or Desc:IsA("TextButton") then
					local Text = Desc.Text
					if Text and Text ~= "" then
						local Code = Text:match("[Aa][Ss][Ss][Ee][Mm][Bb][Ll][Ii][Nn][Gg]%s+([%a]+%-%d+)")
						if Code then
							Item = Code
							Gui = Target
							return
						end
					end
				end
			end
		end
	end)
	return Item, Gui
end

local function FindPanel()
	local PlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local Item, Gui = ScanForPanel(PlayerGui)
	if Item then
		return Item, Gui
	end
	local Core = nil
	pcall(function()
		Core = (gethui and gethui()) or game:GetService("CoreGui")
	end)
	Item, Gui = ScanForPanel(Core)
	if Item then
		return Item, Gui
	end
	return ScanForPanel(Workspace)
end

-- the minigame screen is closed by the CLIENT, and we never run the client minigame,
-- so after a successful craft the panel frame is hidden locally (NOT the whole gui: the
-- game HUD may live in the same ScreenGui), and it comes back on its own after 3 s.
local function DismissPanel()
	local _, Gui = FindPanel()
	if not Gui then
		return
	end
	pcall(function()
		local Frame = nil
		for _, Desc in ipairs(Gui:GetDescendants()) do
			if Desc:IsA("TextLabel") and Desc.Text and string.find(string.lower(Desc.Text), "assembl") then
				local Node = Desc
				while Node and Node.Parent and Node.Parent ~= Gui do
					Node = Node.Parent
				end
				if Node and Node.Parent == Gui and Node:IsA("GuiObject") then
					Frame = Node
				end
				break
			end
		end
		if Frame and Frame:IsA("Frame") then
			Frame.Visible = false
			task.delay(3, function()
				pcall(function()
					Frame.Visible = true
				end)
			end)
		end
	end)
end

local FireSequence -- forward: the fallback path below uses it before it is defined

-- climbs from the "ASSEMBLING" label up to the frame that holds the whole minigame
local function GetPanelFrame(Gui)
	if not Gui then
		return nil
	end
	local Frame = nil
	pcall(function()
		for _, Desc in ipairs(Gui:GetDescendants()) do
			if Desc:IsA("TextLabel") and Desc.Text and string.find(string.lower(Desc.Text), "assembl") then
				local Node = Desc
				while Node and Node.Parent and Node.Parent ~= Gui do
					Node = Node.Parent
				end
				if Node and Node.Parent == Gui and Node:IsA("GuiObject") then
					Frame = Node
				end
				return
			end
		end
	end)
	return Frame
end

local function GetAssembleButton(Panel)
	if not Panel then
		return nil
	end
	local Found = nil
	pcall(function()
		for _, Desc in ipairs(Panel:GetDescendants()) do
			if Desc:IsA("TextButton") or Desc:IsA("ImageButton") then
				local Text = string.lower(tostring(Desc.Text or ""))
				-- "assemble" only, never the shop's "CRAFT / ASSEMBLE" line outside the panel
				if string.find(Text, "^%s*assemble%s*$") or string.find(Text, "assemble") then
					Found = Desc
					return
				end
			end
		end
	end)
	return Found
end

-- the yellow target zone and the moving marker of the timing bar
local function GetBarParts(Panel)
	local Marker, Zone = nil, nil
	local ZoneWidth = -1
	pcall(function()
		for _, Desc in ipairs(Panel:GetDescendants()) do
			if Desc:IsA("Frame") then
				local Size = Desc.AbsoluteSize
				local Color = Desc.BackgroundColor3
				local IsYellow = Color.R > 0.6 and Color.G > 0.45 and Color.B < 0.5
				if IsYellow and Size.X > 6 and Size.Y >= 3 and Size.X > ZoneWidth then
					Zone, ZoneWidth = Desc, Size.X
				end
				if Size.X > 0 and Size.X <= 16 and Size.Y >= 6 and not IsYellow then
					Marker = Desc
				end
			end
		end
	end)
	return Marker, Zone
end

-- required hits are printed on the panel itself: "ATTEMPTS . . HITS □ □ □ □"
local function GetRequiredHits(Panel)
	if not Panel then
		return nil
	end
	local Hits = nil
	pcall(function()
		for _, Desc in ipairs(Panel:GetDescendants()) do
			if Desc:IsA("TextLabel") or Desc:IsA("TextButton") then
				local Text = tostring(Desc.Text or "")
				if string.find(string.lower(Text), "hits") then
					local Total = 0
					for _ in string.gmatch(Text, "□") do
						Total = Total + 1
					end
					for _ in string.gmatch(Text, "■") do
						Total = Total + 1
					end
					for _ in string.gmatch(Text, "◻") do
						Total = Total + 1
					end
					for _ in string.gmatch(Text, "◼") do
						Total = Total + 1
					end
					if Total > 0 then
						Hits = Total
						return
					end
				end
			end
		end
	end)
	return Hits
end

local function MarkerInZone(Marker, Zone, Margin)
	if not (Marker and Zone) then
		return false
	end
	local MarkerX = Marker.AbsolutePosition.X + Marker.AbsoluteSize.X / 2
	local ZoneStart = Zone.AbsolutePosition.X
	local ZoneEnd = ZoneStart + Zone.AbsoluteSize.X
	local Pad = Zone.AbsoluteSize.X * (Margin or 0.2)
	return MarkerX >= (ZoneStart + Pad) and MarkerX <= (ZoneEnd - Pad)
end

local Assembly = { On = false, Conn = nil, LastClick = 0, SignalOk = nil }

local function StopAssemblyLoop()
	if Assembly.Conn then
		pcall(function()
			Assembly.Conn:Disconnect()
		end)
		Assembly.Conn = nil
	end
end

local function AutoAssemblyStep()
	if not FlagValue("AutoCraft", false) then
		return
	end
	local Item, Gui = FindPanel()
	if not Item then
		Assembly.PanelSince = nil
		Assembly.Clicks = 0
		return
	end
	Assembly.PanelSince = Assembly.PanelSince or os.clock()

	local Panel = GetPanelFrame(Gui)
	local Button = GetAssembleButton(Panel)
	local Marker, Zone = GetBarParts(Panel)

	local UseSignal = Assembly.SignalOk == true and Button ~= nil and Marker ~= nil and Zone ~= nil
	-- if the panel is open for over a second and no click ever fired, the geometry or the
	-- signal did not work: stop trying and finish the craft through the remote instead
	if UseSignal and (os.clock() - Assembly.PanelSince) > 1.2 and (Assembly.Clicks or 0) == 0 then
		UseSignal = false
	end

	if Assembly.LastItem ~= Item then
		Assembly.LastItem = Item
		local Required = GetRequiredHits(Panel)
		pcall(function()
			Nucleus:Notify("Auto Craft", tostring(Item) .. "   hits: " .. tostring(Required or "?"), "Info", 2)
		end)
	end

	if UseSignal then
		if MarkerInZone(Marker, Zone, 0.25) and (os.clock() - (Assembly.LastClick or 0)) > 0.12 then
			Assembly.LastClick = os.clock()
			local Ok = pcall(function()
				firesignal(Button.MouseButton1Click)
			end)
			if Ok then
				Assembly.Clicks = (Assembly.Clicks or 0) + 1
			end
		end
		return
	end

	local Now = os.clock()
	if Now < Factory.Next then
		return
	end
	-- FactoryConfig.CraftCooldown = 2 s on the server, so never send faster than that
	Factory.Next = Now + 2.2
	local Hits = GetRequiredHits(Panel) or math.floor(math.clamp(FlagNumber("CraftHits", 3), 1, 10))
	task.spawn(function()
		pcall(FireSequence, Item, Hits, false)
	end)
end

local function StartAssemblyLoop()
	StopAssemblyLoop()
	Assembly.SignalOk = type(firesignal) == "function"
	Assembly.On = true
	Assembly.Conn = RunService.Heartbeat:Connect(function()
		pcall(AutoAssemblyStep)
	end)
	pcall(function()
		Nucleus:Notify("Auto Craft", Assembly.SignalOk and "Real minigame mode: hits the yellow window." or "Direct mode: remote craft + panel hidden.", "Info", 3)
	end)
end

FireSequence = function(Item, Hits, WithStart)
	local Remote = GetFactoryRemote()
	if not Remote then
		return false, "FactoryRemote not found"
	end
	if not Item or Item == "" or Item == "?" then
		return false, "item unknown"
	end
	if WithStart then
		local Ok = pcall(function()
			Remote:FireServer("start", Item)
		end)
		if not Ok then
			return false, "start rejected"
		end
		task.wait(0.1)
	end
	local Ok2 = pcall(function()
		for Index = 1, Hits do
			Remote:FireServer("progress", "hit", Index)
		end
	end)
	if not Ok2 then
		return false, "hit rejected"
	end
	task.wait(0.05)
	local Ok3 = pcall(function()
		Remote:FireServer("result", Item, true)
	end)
	if not Ok3 then
		return false, "result rejected"
	end
	task.delay(0.25, DismissPanel)
	return true, Item
end

local Silent = { Part = nil, Hooked = false, LastError = nil }

local SILENT_REMOTE_WORDS = {
	"fire", "shoot", "shot", "gun", "bullet", "hitscan", "akfire",
	"tankfire", "tankremotes", "artillery", "aatruck", "missile", "weapon",
}

local function IsFireRemote(Name)
	local Lower = tostring(Name):lower()
	for _, Word in ipairs(SILENT_REMOTE_WORDS) do
		if Lower:find(Word, 1, true) then
			return true
		end
	end
	return false
end

local SilentRandom = {}

local function FallbackPart(Character)
	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	return Humanoid and Humanoid.RootPart or Character:FindFirstChildWhichIsA("BasePart")
end

local function GetSilentPart(Character)
	local Mode = FlagValue("SilentPart", "Head")
	if Mode == "Random" or Mode == "Random (No Head)" then
		local Entry = SilentRandom[Character]
		local Now = os.clock()
		local Hold = math.clamp(FlagNumber("SilentRandomHold", 350), 100, 2000) / 1000
		if Entry and Entry.Part and Entry.Part.Parent and (Now - Entry.At) < Hold then
			return Entry.Part
		end
		local Pool = (Mode == "Random") and RANDOM_POOL or RANDOM_NOHEAD_POOL
		local List = {}
		for _, Name in ipairs(Pool) do
			local Part = Character:FindFirstChild(Name)
			if Part and Part:IsA("BasePart") then
				table.insert(List, Part)
			end
		end
		local Picked
		if #List > 0 then
			Picked = List[math.random(1, #List)]
		else
			Picked = FallbackPart(Character)
		end
		SilentRandom[Character] = { Part = Picked, At = Now }
		return Picked
	end
	local Names = AIM_PARTS[Mode] or AIM_PARTS.Head
	for _, Name in ipairs(Names) do
		local Part = Character:FindFirstChild(Name)
		if Part and Part:IsA("BasePart") then
			return Part
		end
	end
	return FallbackPart(Character)
end

-- silent aim FOV centre = mouse cursor
local function GetSilentCenter()
	local Ok, Mouse = pcall(function()
		return UserInputService:GetMouseLocation()
	end)
	if Ok and Mouse then
		return Mouse
	end
	local Viewport = Camera.ViewportSize
	return Vector2.new(Viewport.X * 0.5, Viewport.Y * 0.5)
end

local function GetSilentTarget()
	local MaxDistance = FlagNumber("SilentRange", 1000)
	local FOV = FlagNumber("SilentFOV", 200)
	local Center = GetSilentCenter()
	local MyRoot = GetRoot()
	local Best, BestScore = nil, math.huge
	for _, Player in ipairs(Players:GetPlayers()) do
		if IsEnemy(Player) then
			local Character = Player.Character
			local Root = GetRoot(Player)
			if Character and Root then
				local Dist = MyRoot and (Root.Position - MyRoot.Position).Magnitude or 0
				if Dist <= MaxDistance then
					local Part = GetSilentPart(Character)
					local Point = Part and ToScreen(Part.Position)
					if Part and Point then
						local Score = (Point - Center).Magnitude
						local Wallbang = FlagValue("SilentWallbang", true)
						if Score <= FOV and Score < BestScore and (Wallbang or HasLineOfSight(Character, Part)) then
							Best, BestScore = Part, Score
						end
					end
				end
			end
		end
	end
	return Best
end

-- MAGIC BULLET: nearest enemy in range, the FOV is ignored completely
local function GetMagicTarget()
	local MaxDistance = FlagNumber("SilentRange", 1000)
	local MyRoot = GetRoot()
	local Best, BestDist = nil, math.huge
	for _, Player in ipairs(Players:GetPlayers()) do
		if IsEnemy(Player) then
			local Character = Player.Character
			local Root = GetRoot(Player)
			if Character and Root then
				local Dist = MyRoot and (Root.Position - MyRoot.Position).Magnitude or 0
				if Dist <= MaxDistance then
					local Part = GetSilentPart(Character)
					if Part and Part.Parent and Dist < BestDist then
						Best, BestDist = Part, Dist
					end
				end
			end
		end
	end
	return Best
end

-- FIRE PATH: silent aim hook (no logging)
local RAY_METHODS = {
	Raycast = true,
	FindPartOnRay = true,
	FindPartOnRayWithIgnoreList = true,
	FindPartOnRayWithWhitelist = true,
}

local function InstallSilentHook()
	if Silent.Hooked then
		return true
	end
	local Ok = pcall(function()
		local OldNamecall
		OldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			local Method = getnamecallmethod()
			local IsRemote = (Method == "FireServer" or Method == "InvokeServer")
			local IsRay = RAY_METHODS[Method] == true
			-- fast path: everything else in the whole game leaves immediately
			if not IsRemote and not IsRay then
				return OldNamecall(self, ...)
			end
			if SuppressHook then
				return OldNamecall(self, ...)
			end
			local Args = { ... }

			-- ================= client hitscan: fake the ray, not the packet =========
			if IsRay then
				local Origin, Direction
				if typeof(Args[1]) == "Ray" then
					Origin, Direction = Args[1].Origin, Args[1].Direction
				elseif typeof(Args[1]) == "Vector3" and typeof(Args[2]) == "Vector3" then
					Origin, Direction = Args[1], Args[2]
				end
				if Origin
					and Direction
					and Silent.Part
					and Silent.Part.Parent
					and (FlagValue("SilentAim", false) or FlagValue("MagicBullet", false))
					and Direction.Magnitude >= 25
					and (Origin - Camera.CFrame.Position).Magnitude <= 25
				then
					local NewDirection = (Silent.Part.Position - Origin).Unit * Direction.Magnitude
					if typeof(Args[1]) == "Ray" then
						Args[1] = Ray.new(Origin, NewDirection)
					else
						Args[2] = NewDirection
					end
					return OldNamecall(self, table.unpack(Args))
				end
				return OldNamecall(self, table.unpack(Args))
			end

			-- mark the moment of a real shot for the no-recoil compensation
			if IsRemote and typeof(self) == "Instance" and self:IsA("RemoteEvent") and IsFireRemote(self.Name) then
				NoRecoilState.LastShot = os.clock()
				if Cos then
					Cos.Shared.LastShot = NoRecoilState.LastShot
				end
			end

			if FlagValue("MagicBullet", false) then
				Silent.Part = GetMagicTarget()
				AimShare.Part = Silent.Part
			end

			-- ================= remote path (unchanged) ==============================
			if not Silent.Part
				or not Silent.Part.Parent
				or not (FlagValue("SilentAim", false) or FlagValue("MagicBullet", false))
				or typeof(self) ~= "Instance"
				or not self:IsA("RemoteEvent")
				or not IsFireRemote(self.Name)
				or #Args > 6
			then
				return OldNamecall(self, table.unpack(Args))
			end

			local Mode = "Auto"
			local Target = Silent.Part.Position
			local DirIndex, PosIndex
			for Index, Value in ipairs(Args) do
				if typeof(Value) == "Vector3" then
					local Length = Value.Magnitude
					if Length > 1 then
						if not PosIndex then
							PosIndex = Index
						end
					elseif math.abs(Length - 1) <= 0.05 then
						if not DirIndex then
							DirIndex = Index
						end
					end
				end
			end
			if Mode == "Auto" then
				if not DirIndex and PosIndex then
					Mode = "Position"
				else
					Mode = "Direction"
				end
			end
			local Origin = PosIndex and Args[PosIndex] or Camera.CFrame.Position
			if DirIndex and (Mode == "Direction" or Mode == "Both") then
				Args[DirIndex] = (Target - Origin).Unit
			end
			if PosIndex and (Mode == "Position" or Mode == "Both") then
				Args[PosIndex] = Target
			end
			return OldNamecall(self, table.unpack(Args))
		end)
	end)
	if Ok then
		Silent.Hooked = true
		print("[AstrayI] __namecall hook installed (silent aim + fire dumper ready)")
	else
		Silent.LastError = "hookmetamethod blocked"
		warn("[AstrayI] hookmetamethod is blocked by this executor - silent aim and the dumper cannot work")
	end
	return Ok
end

-- BulletFX.HitConfirm: the game reports hits through it. If the server credits the client,
-- faking "hit" is free damage; if not, it just shows the marker.
local HitConfirm = { Next = 0 }

local function SendHitConfirm()
	local Folder = game:GetService("ReplicatedStorage"):FindFirstChild("BulletFX")
	local Remote = Folder and Folder:FindFirstChild("HitConfirm")
	if not Remote or not Remote:IsA("RemoteEvent") then
		return false
	end
	return pcall(function()
		Remote:FireServer("hit")
	end)
end

local function UpdateHitConfirm()
	if not FlagValue("SilentAim", false) then
		return
	end
	if os.clock() < HitConfirm.Next then
		return
	end
	HitConfirm.Next = os.clock() + 0.1
	if Silent.Part and Silent.Part.Parent then
		SendHitConfirm()
	end
end

local function UpdateSilentCircle()
	if not HasDrawing then
		return
	end
	if not Silent.Circle then
		local Ok, Circle = pcall(function()
			return Drawing.new("Circle")
		end)
		if Ok then
			Silent.Circle = Circle
		end
	end
	local Circle = Silent.Circle
	if not Circle then
		return
	end
	local On = FlagValue("SilentAim", false) and FlagValue("SilentShowFOV", false)
	Circle.Visible = On
	if On then
		Circle.Position = GetSilentCenter()
		Circle.Radius = FlagNumber("SilentFOV", 200)
		Circle.Thickness = 1
		Circle.Filled = false
		Circle.Color = Color3.fromRGB(255, 70, 70)
	end
end

local function UpdateSilentAim()
	local Enabled = FlagValue("SilentAim", false) or FlagValue("MagicBullet", false)
	if not Silent.Hooked then
		InstallSilentHook()
	end
	if not Enabled then
		Silent.Part = nil
		AimShare.Part = nil
		pcall(UpdateSilentCircle)
		return
	end
	Silent.Part = FlagValue("MagicBullet", false) and GetMagicTarget() or GetSilentTarget()
	AimShare.Part = Silent.Part
	pcall(UpdateSilentCircle)
end

-- ===================== no proximity cooldown ================================
-- Games gate interactions (dig, loot, craft) by switching the ProximityPrompt off
-- for a few seconds, or by giving it a hold time. We remember the original values
-- for every prompt we touch and put them back when the toggle goes off.
local PromptBoost = {
	Saved = setmetatable({}, { __mode = "k" }),
	Hooked = false,
	ScannedAt = 0,
	LastCount = 0,
}

local function PromptApply(Prompt)
	if not Prompt or not Prompt.Parent then
		return false
	end
	local Saved = PromptBoost.Saved[Prompt]
	if not Saved then
		Saved = { Hold = Prompt.HoldDuration, Enabled = Prompt.Enabled }
		PromptBoost.Saved[Prompt] = Saved
	end
	local Changed = false
	pcall(function()
		if Prompt.HoldDuration ~= 0 then
			Prompt.HoldDuration = 0
			Changed = true
		end
		if not Prompt.Enabled then
			Prompt.Enabled = true
			Changed = true
		end
	end)
	return Changed
end

local function PromptScan()
	local Count = 0
	for _, Item in ipairs(workspace:GetDescendants()) do
		if Item:IsA("ProximityPrompt") then
			PromptApply(Item)
			Count = Count + 1
		end
	end
	local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if PlayerGui then
		for _, Item in ipairs(PlayerGui:GetDescendants()) do
			if Item:IsA("ProximityPrompt") then
				PromptApply(Item)
				Count = Count + 1
			end
		end
	end
	PromptBoost.LastCount = Count
	return Count
end

local function PromptHook()
	if PromptBoost.Hooked then
		return
	end
	PromptBoost.Hooked = true
	workspace.DescendantAdded:Connect(function(Item)
		if not FlagValue("PromptNoCooldown", false) then
			return
		end
		if Item:IsA("ProximityPrompt") then
			PromptApply(Item)
		end
	end)
end

local function PromptStep()
	if not FlagValue("PromptNoCooldown", false) then
		return
	end
	PromptHook()
	local Now = os.clock()
	-- full rescan once a second picks up prompts that were streamed in or rebuilt
	if (Now - PromptBoost.ScannedAt) > 1 then
		PromptBoost.ScannedAt = Now
		PromptScan()
		return
	end
	-- between rescans only touch prompts we already know: cheap, and re-enables
	-- the ones the game just switched off as its cooldown
	for Prompt in pairs(PromptBoost.Saved) do
		if Prompt.Parent then
			PromptApply(Prompt)
		end
	end
end

local function PromptRestore()
	for Prompt, Saved in pairs(PromptBoost.Saved) do
		pcall(function()
			if Prompt.Parent then
				Prompt.HoldDuration = Saved.Hold
				Prompt.Enabled = Saved.Enabled
			end
		end)
		PromptBoost.Saved[Prompt] = nil
	end
	PromptBoost.ScannedAt = 0
end

-- VEHICLE UI
VehicleTab:Section("Speed Booster")

VehicleTab:Paragraph("Supported", "Accel Spoof is smooth and keeps the car on the ground. Impulse is softer. AssemblyVelocity is a hard snap that can launch the car. Nothing applies while the car stands still, and turning it off restores the original speed.")

VehicleTab:Toggle("Speed Booster", false, function(On)
	if not On then
		RestoreVehicles()
	end
end, { Flag = "VehBoost" })

VehicleTab:Dropdown("Vehicle", { "Auto", "All", "MissileTruck", "Motorcycle", "PatriotLoader", "RadarJammer", "Tank", "ArtilleryTruck", "ArmoredMissileTruck", "Humvee", "AATruck" }, "Auto", function() end, { Flag = "VehTarget" })

VehicleTab:Slider("Multiplier", 1, 20, 4, function() end, { Flag = "VehMult" })
VehicleTab:Toggle("Only While Driving", true, function() end, { Flag = "VehOnlyDriving" })
VehicleTab:Toggle("Physics Boost (real velocity)", true, function() end, { Flag = "VehPhysics" })
VehicleTab:Dropdown("Boost Mode", { "Accel Spoof", "Impulse", "AssemblyVelocity" }, "Accel Spoof", function() end, { Flag = "VehMode" })
VehicleTab:Toggle("Debug Log (F9)", true, function() end, { Flag = "VehDebug" })
VehicleTab:Button("Print Vehicle State Now", function()
	local Model, IsDriven = GetActiveVehicle()
	if not Model then
		Nucleus:Notify("Vehicle", "No vehicle nearby / not seated.", "Warning", 3)
		return
	end
	LogVehicleState(Model, IsDriven)
	Nucleus:Notify("Vehicle", "State printed to the console (F9).", "Info", 3)
end)

VehicleTab:Button("Apply Now", function()
	ScanVehicles()
	UpdateVehicleBoost()
	Nucleus:Notify("Vehicle", "Boost applied to " .. tostring(VehicleBoost.AppliedCount) .. " properties.", "Success", 3)
end)

VehicleTab:Button("Restore Vehicles", function()
	RestoreVehicles()
	Nucleus:Notify("Vehicle", "Every boosted property is back to stock.", "Success", 3)
end)

VehicleTab:Button("Copy Vehicle Dump (send it to me)", function()
	local Text = BuildVehicleDump()
	local Copied = pcall(function()
		setclipboard(Text)
	end)
	if not Copied then
		pcall(function()
			writefile("AstrayI_VehicleDump.txt", Text)
		end)
	end
	print(Text)
	Nucleus:Notify("Vehicle dump", Copied and "Copied to clipboard. Paste it in the chat." or "Clipboard blocked - check the console (F9).", Copied and "Success" or "Warning", 5)
end)

VehicleTab:Button("Rescan Vehicles", function()
	local Found = ScanVehicles()
	local Count = 0
	for _ in pairs(Found) do
		Count = Count + 1
	end
	Nucleus:Notify("Vehicle", tostring(Count) .. " vehicle(s) found in workspace.", Count > 0 and "Success" or "Warning", 3)
end)

CombatTab:Section("Weapon")
CombatTab:Toggle("No Recoil", false, function() end, { Flag = "NoRecoil" })
CombatTab:Toggle("Infinite Ammo", false, function(On)
	if On then
		pcall(ResetInfAmmoCache)
		local Added = FindAmmoEntries()
		if Added then
			PumpAmmo()
			Nucleus:Notify("Infinite Ammo", ("ON - %d weapon table(s) pinned."):format(#InfAmmo.Tables), "Success", 3)
		else
			Nucleus:Notify("Infinite Ammo", "getgc is blocked in this executor.", "Error", 5)
		end
	else
		pcall(StopInfAmmo)
	end
end, { Flag = "InfAmmoGC" })
CombatTab:Toggle("Fire Rate", false, function(On)
	if On then
		pcall(ResetFireRateCache)
		if PumpFireRate() then
			local Names = 0
			for _ in pairs(FireRate.Original) do
				Names = Names + 1
			end
			Nucleus:Notify("Fire Rate", ("ON - %d weapon(s) patched, holds while you press fire."):format(Names), "Success", 4)
		else
			Nucleus:Notify("Fire Rate", "getgc is blocked in this executor.", "Error", 5)
		end
	else
		pcall(StopFireRate)
		FirePump.Next = 0
	end
end, { Flag = "FireRateGC" })
CombatTab:Slider("Fire Interval (ms)", 10, 300, 40, function() end, { Flag = "FireRateMS" })

CombatTab:Section("Triggerbot")
CombatTab:Toggle("Triggerbot (auto-fire on enemy under crosshair)", false, function() end, { Flag = "TrigBot" })
CombatTab:Slider("Delay (ms)", 0, 500, 60, function() end, { Flag = "TrigDelay" })
CombatTab:Slider("Range", 50, 1000, 600, function() end, { Flag = "TrigRange" })

CombatTab:Section("Silent Aim")

CombatTab:Paragraph("Silent Aim", "Shots go exactly at the target point while your camera stays where you look, so the crosshair does not have to be on the enemy. Pick the body part above; Random spreads the hits.")
CombatTab:Toggle("Silent Aim (no camera movement)", false, function(On)
	if On and not Silent.Hooked then
		InstallSilentHook()
	end
	if On and not Silent.Hooked then
		Nucleus:Notify("Silent Aim", "This executor blocks hookmetamethod - not available here.", "Error", 5)
	end
end, { Flag = "SilentAim" })
CombatTab:Slider("Silent FOV", 20, 600, 200, function() end, { Flag = "SilentFOV" })
CombatTab:Slider("Silent Range", 100, 2000, 1000, function() end, { Flag = "SilentRange" })
CombatTab:Dropdown("Silent Hit Part", {
	"Head", "Body", "Nearest", "Torso", "Arms", "Legs", "Random", "Random (No Head)",
}, "Head", function() end, { Flag = "SilentPart" })
CombatTab:Slider("Random Switch (ms)", 100, 2000, 350, function() end, { Flag = "SilentRandomHold" })
CombatTab:Toggle("Show FOV", true, function() end, { Flag = "SilentShowFOV" })
CombatTab:Toggle("Wallbang (ignore walls)", true, function() end, { Flag = "SilentWallbang" })
CombatTab:Toggle("Magic Bullet (hit anywhere)", false, function() end, { Flag = "MagicBullet" })

CombatTab:Section("Hit Effects")

CombatTab:Toggle("Hit Effect (on hit)", false, function(On)
	Cos.State.HitFx.On = On
	if On then
		pcall(Cos.StartHit)
	else
		pcall(Cos.StopHit)
	end
end, { Flag = "HitEffect" })

CombatTab:Dropdown("Hit Sound", { "Critical", "Hit", "Bullet", "Rock", "Ultrakill", "Rust", "CSGO", "Minecraft", "Wood", "Undertale", "Bubble" }, "Critical", function() end, { Flag = "HitSound" })

CombatTab:Toggle("Hit Effect (on damage)", false, function(On)
	Cos.State.HitSelf.On = On
	if On then
		pcall(Cos.StartHitSelf)
	else
		pcall(Cos.StopHitSelf)
	end
end, { Flag = "HitEffectSelf" })

CombatTab:Dropdown("Damage Sound", { "Undertale", "Minecraft", "Wood", "Ultrakill", "Bubble", "Hit" }, "Undertale", function() end, { Flag = "HitSoundSelf" })

CombatTab:Section("Entrench")

CombatTab:Paragraph("Entrench", "Fast Dig asks the game for one trench section under your feet as fast as the server allows, so a full trench appears in a few seconds instead of minutes.")
CombatTab:Toggle("Fast Dig", false, function() end, { Flag = "DigFast" })

CombatTab:Section("Factory")

CombatTab:Toggle("Auto Craft (assembly)", false, function(On)
	if On then
		StartAssemblyLoop()
	else
		StopAssemblyLoop()
	end
end, { Flag = "AutoCraft" })
CombatTab:Slider("Craft Hits", 1, 10, 3, function() end, { Flag = "CraftHits" })

Misc:Section("Server")

Misc:Button("Copy Job ID", function()
	local Copied = pcall(function()
		setclipboard(tostring(game.JobId))
	end)
	Nucleus:Notify("Job ID", Copied and ("Copied: " .. game.JobId) or tostring(game.JobId), Copied and "Success" or "Info", 4)
end)

Misc:Button("Rejoin Server", function()
	Nucleus:Notify("Rejoin", "Reconnecting to the same server...", "Info", 3)
	task.wait(0.4)
	pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
	end)
end)

Misc:Button("Server Hop", function()
	local ok = pcall(function()
		local Body = game:HttpGet(
			"https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
		)
		local Servers = HttpService:JSONDecode(Body).data or {}
		for _, Server in ipairs(Servers) do
			if Server.id ~= game.JobId and (Server.playing or 0) < (Server.maxPlayers or 0) then
				TeleportService:TeleportToPlaceInstance(game.PlaceId, Server.id, LocalPlayer)
				return
			end
		end
		error("no free server")
	end)
	if not ok then
		Nucleus:Notify("Server Hop", "No free server found (HTTP blocked?)", "Warning", 4)
	end
end)

Misc:Section("Interaction")

Misc:Paragraph("No Proximity Cooldown", "Zeroes the hold time on every ProximityPrompt and turns the prompt back on the moment the game switches it off as a cooldown. Works on prompts that already exist and on new ones as they appear. Turning it off restores the original hold time and on/off state.")

Misc:Toggle("No Proximity Cooldown", false, function(On)
	if On then
		pcall(PromptHook)
		local Count = 0
		pcall(function()
			Count = PromptScan()
		end)
		Nucleus:Notify("Proximity", string.format("%d prompts patched (hold 0, forced on).", Count), "Success", 4)
		print(string.format("[AstrayI][PROMPT] on prompts=%d", Count))
	else
		local Count = 0
		for _ in pairs(PromptBoost.Saved) do
			Count = Count + 1
		end
		pcall(PromptRestore)
		Nucleus:Notify("Proximity", string.format("Restored %d prompts.", Count), "Info", 3)
		print(string.format("[AstrayI][PROMPT] off restored=%d", Count))
	end
end, { Flag = "PromptNoCooldown" })

Misc:Toggle("Perf Log (F9)", false, function(On)
	if On then
		AstrayIPerf.Reset()
		AstrayIPerf.Since = os.clock()
		AstrayIPerf.Frames = 0
		Nucleus:Notify("Perf", "Printing per-call cost + FPS every 5 s to F9.", "Info", 4)
	else
		print("[AstrayI][PERF] log off")
	end
end, { Flag = "PerfLog" })

Misc:Section("Info")

Misc:Button("Print Character Info", function()
	local Root = GetRoot()
	local Humanoid = GetHumanoid()
	print(string.format(
		"[AstrayI] pos=%s hp=%s ws=%s jp=%s",
		tostring(Root and Root.Position),
		tostring(Humanoid and Humanoid.Health),
		tostring(Humanoid and Humanoid.WalkSpeed),
		tostring(Humanoid and Humanoid.JumpPower)
	))
	Nucleus:Notify("Character", "Printed to console (F9).", "Info", 3)
end)

local LastErrorPrint = {}

-- ===================== perf probe ===========================================
-- Measures what every per-frame call actually costs, so FPS work is not guesswork.
-- Global on purpose: the chunk already uses every local slot Lua allows.
AstrayIPerf = { Items = {}, Frames = 0, Since = os.clock(), Fps = 0, LastPrint = 0 }

function AstrayIPerf.Run(Name, Fn)
	local Start = os.clock()
	local Ok, Err = pcall(Fn)
	local Item = AstrayIPerf.Items[Name]
	if not Item then
		Item = { Sum = 0, Count = 0, Max = 0 }
		AstrayIPerf.Items[Name] = Item
	end
	local Ms = (os.clock() - Start) * 1000
	Item.Sum = Item.Sum + Ms
	Item.Count = Item.Count + 1
	if Ms > Item.Max then
		Item.Max = Ms
	end
	if not Ok then
		local Now = os.clock()
		if not LastErrorPrint[Name] or (Now - LastErrorPrint[Name]) > 3 then
			LastErrorPrint[Name] = Now
			print("[AstrayI] " .. Name .. " error (kept running): " .. tostring(Err))
		end
	end
end

function AstrayIPerf.Reset()
	for _, Item in pairs(AstrayIPerf.Items) do
		Item.Sum = 0
		Item.Count = 0
		Item.Max = 0
	end
end

function AstrayIPerf.Step()
	local Now = os.clock()
	local Span = Now - AstrayIPerf.Since
	if Span >= 1 then
		AstrayIPerf.Fps = AstrayIPerf.Frames / Span
		AstrayIPerf.Frames = 0
		AstrayIPerf.Since = Now
	end
	if not FlagValue("PerfLog", false) then
		AstrayIPerf.Reset()
		return
	end
	if (Now - AstrayIPerf.LastPrint) < 5 then
		return
	end
	AstrayIPerf.LastPrint = Now
	local Rows = {}
	for Name, Item in pairs(AstrayIPerf.Items) do
		if Item.Count > 0 then
			table.insert(Rows, { Name = Name, Avg = Item.Sum / Item.Count, Max = Item.Max })
		end
	end
	table.sort(Rows, function(A, B)
		return A.Avg > B.Avg
	end)
	local Parts = {}
	for Index = 1, math.min(#Rows, 8) do
		table.insert(Parts, string.format("%s=%.2f/%.2fms", Rows[Index].Name, Rows[Index].Avg, Rows[Index].Max))
	end
	print(string.format("[AstrayI][PERF] fps=%.0f %s", AstrayIPerf.Fps, table.concat(Parts, " ")))
	AstrayIPerf.Reset()
end

-- LOOPS

Window:Loop(function()
	local Ok = pcall(CaptureDefaults)
	if not Ok then
		return
	end
	local Humanoid = GetHumanoid()
	if not Humanoid then
		return
	end

	-- Speed Boost OFF: never touch WalkSpeed at all. Resetting it here was killing the
	-- game's own sprint / speed items (the "you pop my speed" bug).
	if FlagValue("SpeedBoost", false) then
		Humanoid.WalkSpeed = FlagNumber("WalkSpeed", 16)
	end

	if FlagValue("JumpBoost", false) then
		pcall(function()
			Humanoid.UseJumpPower = true
			Humanoid.JumpPower = FlagNumber("JumpPower", 50)
		end)
	end
end, 0.2)

Window:Connect(RunService.RenderStepped, function()
	AstrayIPerf.Frames = AstrayIPerf.Frames + 1
	AstrayIPerf.Run("FirePump", UpdateFirePump)
	AstrayIPerf.Run("ESP", UpdateESP)
	AstrayIPerf.Run("Aim", UpdateAim)
	AstrayIPerf.Run("Trigger", UpdateTriggerbot)
	AstrayIPerf.Run("Entrench", UpdateEntrench)
	AstrayIPerf.Run("AutoCraft", function()
		if FlagValue("AutoCraft", false) and not Assembly.Conn then
			StartAssemblyLoop()
		elseif not FlagValue("AutoCraft", false) and Assembly.Conn then
			StopAssemblyLoop()
		end
	end)
	AstrayIPerf.Run("Silent", UpdateSilentAim)
	AstrayIPerf.Run("HitConfirm", UpdateHitConfirm)
end)

-- anti fall: remembers the last grounded position and pulls you back if you sink
Window:Loop(function()
	if not FlagValue("AntiFall", false) then
		return
	end
	local Root = GetRoot()
	local Humanoid = GetHumanoid()
	if not (Root and Humanoid) then
		return
	end
	local Now = os.clock()
	local State = Humanoid:GetState()
	local Grounded = State == Enum.HumanoidStateType.Running
		or State == Enum.HumanoidStateType.RunningNoPhysics
		or State == Enum.HumanoidStateType.Landed
		or State == Enum.HumanoidStateType.Climbing

	if Grounded then
		AntiFall.LastSafeCF = Root.CFrame
		AntiFall.FallStart = 0
		return
	end

	if AntiFall.FallStart == 0 then
		AntiFall.FallStart = Now
	end

	local Sinking = AntiFall.LastSafeCF ~= nil and Root.Position.Y < (AntiFall.LastSafeCF.Position.Y - 30)
	if Sinking and (Now - AntiFall.FallStart) > 1.5 then
		Unstuck()
		AntiFall.FallStart = 0
	end
end, 0.25)

Window:Loop(function()
	pcall(RefreshTeamFilter)
	pcall(Cos.Refresh)
	pcall(BindAmmoHooks)
	pcall(UpdateInfAmmo)
	pcall(UpdateFireRate)
	AstrayIPerf.Run("Chams", UpdateChams)
	pcall(UpdateVehicleBoost)
end, 0.5)

Window:Loop(function()
	if FlagValue("PromptNoCooldown", false) then
		pcall(PromptStep)
	end
end, 0.2)

Window:Loop(function()
	pcall(AstrayIPerf.Step)
end, 0.25)

Window:Loop(function()
	if FlagValue("InfAmmoGC", false) then
		pcall(SyncMagAttributes)
	end
end, 0.15)

-- real boost: every frame the car you sit in gets network ownership + scaled velocity
Window:Connect(RunService.Heartbeat, function()
	if not FlagValue("VehBoost", false) then
		return
	end
	if not FlagValue("VehPhysics", true) then
		return
	end
	local Model, IsDriven = GetActiveVehicle()
	if not Model then
		return
	end
	local Mult = math.clamp(FlagNumber("VehMult", 4), 1, 20)
	local Mode = FlagValue("VehMode", "Accel Spoof")
	if not pcall(ApplyVehicleMode, Model, Mult, Mode) then
		pcall(PhysicsBoost, Model, Mult)
	end
	if FlagValue("VehDebug", false) and (os.clock() - BoostDebug.Last) > 1 then
		BoostDebug.Last = os.clock()
		pcall(LogVehicleState, Model, IsDriven)
	end
end)

Window:Connect(RunService.Heartbeat, function()
	if not Fly.Enabled then
		return
	end
	pcall(FlyStep)
end)

UserInputService.InputBegan:Connect(function(Input, GameProcessed)
	if GameProcessed then
		return
	end
	if Input.KeyCode ~= Enum.KeyCode.V then
		return
	end
	SetVehicleFly(not Fly.Enabled)
end)

Window:Connect(UserInputService.JumpRequest, function()
	if not FlagValue("InfJump", false) then
		return
	end
	local Humanoid = GetHumanoid()
	if Humanoid then
		Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end)

Window:Connect(LocalPlayer.Idled, function()
	if not FlagValue("AntiAFK", true) then
		return
	end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end)

Players.PlayerRemoving:Connect(function(Player)
	ClearESPEntry(Player)
	RemoveChams(Player)
end)

local function HookChinaHat(Character)
	if not Character then
		return
	end
	pcall(function()
		local Humanoid = Character:FindFirstChildOfClass("Humanoid")
		if Humanoid then
			Humanoid.Died:Connect(function()
				pcall(Cos.ClearHat)
			end)
		end
	end)
	for _, Delay in ipairs({ 0.1, 0.4, 0.9, 1.6, 2.5 }) do
		task.delay(Delay, function()
			if FlagValue("ChinaHat", false) then
				pcall(Cos.Refresh)
			end
		end)
	end
end

if LocalPlayer.Character then
	HookChinaHat(LocalPlayer.Character)
end

LocalPlayer.CharacterAdded:Connect(function(Character)
	HookChinaHat(Character)
	task.wait(0.5)
	pcall(Cos.Refresh)
	for _, Player in ipairs(Players:GetPlayers()) do
		if ESP.Cache[Player] then
			ClearESPEntry(Player)
		end
	end
end)

pcall(function()
	Window:OnDestroy(function()
	ClearAllESP()
	for _, Player in ipairs(Players:GetPlayers()) do
		RemoveChams(Player)
	end
	pcall(PromptRestore)
	pcall(Cos.ClearHat)
	pcall(Cos.ClearTrail)
	pcall(Cos.AuraClear)
	pcall(Cos.CrossStop)
	pcall(Cos.StopHit)
	pcall(Cos.StopHitSelf)
	if Aim.FOVCircle then
		pcall(function()
			Aim.FOVCircle:Remove()
		end)
	end
	end)
end)

-- START
CaptureDefaults()
pcall(RefreshTeamFilter)
Nucleus:Notify("AstrayI client loaded", "Main / Visuals / Aim / Combat / Vehicle / Misc. Left Alt hides the menu.", "Success", 6)
