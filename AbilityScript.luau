-- ABILITY SCRIPT by @KMP3344 --


-- Services --
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- ReplicatedObjects --
local AbilityEvent = ReplicatedStorage:WaitForChild("AbilityEvent")

-- Constants --
local MAX_ENERGY = 100
local ENERGY_REGEN = 3
local COOLDOWN = 4
local ABILITY_COST = 25
local RADIUS = 20

local STUN_TIME = 1.5
local BURN_DAMAGE = 2
local BURN_DURATION = 4
local BURN_TICK = 0.5

local EXPLOSION_MATERIAL = Enum.Material.Neon
local EXPLOSION_DURATION = 0.4

local ANIMATION_ID = "rbxassetid://118736517853960"

-- Variables --
local playerData = {}

print("ABILITY SCRIPT READYING...") -- Debugging purposes

-- This function is used to normalize player data
local function newPlayerData()
	return {
		Energy = MAX_ENERGY,
		LastCast = 0,
		Combo = 0,
		LastHit = 0
	}
end

-- Creates a tiny randomly-colored explosion (I used it mostly for debugging), does not correlate with ability range
local function createExplosionVisual(origin)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Material = EXPLOSION_MATERIAL
	part.Color = Color3.fromRGB( -- Generates a totally random explosion color every time the player uses their ability
		math.random(1, 255),
		math.random(1, 255), 
		math.random(1, 255)
	)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery= false
	part.Size = Vector3.new(1,1,1)
	part.Position = origin
	part.Parent = workspace

	local start = tick()
	local duration = EXPLOSION_DURATION

	task.spawn(function()
		while tick() - start < duration do
			local alpha = (tick() - start) / duration
			part.Size = Vector3.new(1,1,1) * (1 + alpha * 15)
			part.Transparency = alpha
			task.wait()
		end
		part:Destroy()
	end)
end

-- This function creates a damage number at the given position with the given amount and color
local function createDamageNumber(position,amount,color)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.Transparency = 1
	part.Size = Vector3.new(0.5,0.5,0.5)
	part.Position = position + Vector3.new(0,2,0)
	part.Parent = workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(0,100,0,50)
	billboard.Adornee = part
	billboard.Parent = part

	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1,0,1,0)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = color
	text.TextStrokeTransparency = 0
	text.Text = "-"..math.floor(amount)
	text.Parent = billboard

	task.spawn(function()
		local start = tick()
		while tick() - start < 1 do
			part.Position += Vector3.new(0,0.06,0)
			text.TextTransparency += 0.04
			task.wait()
		end
		part:Destroy()
	end)
end

-- Applies a stun to the humanoid by freezing them for a second
local function applyStun(humanoid)
	if not humanoid then return end
	local originalSpeed = humanoid.WalkSpeed
	humanoid.WalkSpeed = 0
	task.delay(STUN_TIME,function()
		if humanoid then
			humanoid.WalkSpeed = originalSpeed
		end
	end)
end

-- Applies a burn DOT to the humanoid and creates a damage indicator
local function applyBurn(humanoid)
	local elapsed = 0
	while elapsed < BURN_DURATION do
		if humanoid and humanoid.Health > 0 then
			humanoid:TakeDamage(BURN_DAMAGE)
			createDamageNumber(
				humanoid.Parent:GetPivot().Position,
				BURN_DAMAGE,
				Color3.fromRGB(255,140,0)
			)
		end
		elapsed += BURN_TICK
		task.wait(BURN_TICK)
	end
end

-- Calculates damage based on distance with a falloff
local function calculateDamage(distance)
	local base = 30
	local falloff = math.clamp(distance/RADIUS,0,1)
	return base*(1-falloff)
end

-- Basic anti-exploit that makes sure players don't have any anomalies in their character
local function antiExploit(player,origin)
	local char = player.Character
	if not char then return false end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	return (hrp.Position-origin).Magnitude <= 25
end

-- Plays the ability animation and waits for it to finish
local function playAnimationAndWait(player)
	local character = player.Character
	if not character then return false end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return false end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = ANIMATION_ID

	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action

	track:Play()
	track.Stopped:Wait()

	return true
end

-- Main ability function, handles things like damage, stun, and burn using helper functions
local function performAbility(player,origin)
	local character = player.Character
	if not character then return end

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Blacklist
	params.FilterDescendantsInstances = {character}

	local parts = workspace:GetPartBoundsInRadius(origin,RADIUS,params)
	local hitModels = {}

	for _,part in pairs(parts) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not hitModels[model] then
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				hitModels[model] = true

				local distance = (model:GetPivot().Position-origin).Magnitude
				local damage = calculateDamage(distance)

				hum:TakeDamage(damage)
				createDamageNumber(
					model:GetPivot().Position,
					damage,
					Color3.fromRGB(255,0,0)
				)

				applyStun(hum)
				task.spawn(function()
					applyBurn(hum)
				end)
			end
		end
	end
end

-- Function to regen player energy
local function regenEnergy(dt)
	for player,data in pairs(playerData) do
		if data.Energy < MAX_ENERGY then
			data.Energy = math.clamp(data.Energy + ENERGY_REGEN*dt,0,MAX_ENERGY)
		end

		AbilityEvent:FireClient(
			player,
			"EnergyUpdate",
			data.Energy,MAX_ENERGY
		)
	end
end

RunService.Heartbeat:Connect(regenEnergy)

-- Main ability event handler
AbilityEvent.OnServerEvent:Connect(function(player,origin)
	if typeof(origin) ~= "Vector3" then return end
	if not playerData[player] then return end
	if not antiExploit(player,origin) then return end

	local data = playerData[player]
	if tick() - data.LastCast < COOLDOWN then return end
	if data.Energy < ABILITY_COST then return end

	data.LastCast = tick()
	data.Energy -= ABILITY_COST

	if playAnimationAndWait(player) then
		createExplosionVisual(origin)
		performAbility(player,origin)
	end
end)

Players.PlayerAdded:Connect(function(player)
	playerData[player] = newPlayerData()
end)

Players.PlayerRemoving:Connect(function(player)
	playerData[player] = nil
end)

print("ABILITY SCRIPT LOADED") -- Debugging purposes