-- Helexia Hub - Update: 0.0.2 (Auto Dive < > ^ + GK Tapada Anticipada + Hitbox Jugador + Botones Sincronizados)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local function getGuiParent()
	local ok, res = pcall(function()
		return gethui and gethui()
	end)
	if ok and res then
		return res
	end
	return player:WaitForChild("PlayerGui")
end
local parentGui = getGuiParent()

local GUI_NAME = "HelexiaHub_002_AutoDive"
local prev = parentGui:FindFirstChild(GUI_NAME)
if prev then
	pcall(function()
		prev:Destroy()
	end)
end

-- ==========================================
-- CONFIGURACIÓN
-- ==========================================
local CONFIG = {
	VersionText = "Update: 0.0.2",
	SlideTriggerDistance = 17.0,
	SlideCooldown = 0.50,
	DiveCooldown = 0.14,
	DiveMaxDistance = 42.0,
	DefaultFOV = 70,
	MinHitboxSize = 1,
	MaxHitboxSize = 100,
	DefaultHitboxSize = 60,
	MinReach = 1,
	MaxReach = 100,
	DefaultReach = 30,
	GoalAutoShootMaxDist = 52,
	FastLoopInterval = 0.02,
	SlowLoopInterval = 0.25,
}

local State = {
	MenuOpen = true,
	ShotPower = 1.65,

	-- Visibilidad de botones flotantes (controlada por opciones del menú)
	ShowPowerShotBtn = true,
	ShowAutoDiveBtn = false,
	ShowAutoPassBtn = false,
	ShowAutoAutoPassBtn = false,
	ShowChaseBallBtn = false,
	ShowAutoSlideBtn = false,

	-- Estados ON / OFF
	AutoDiveEnabled = false,
	AutoPassAutoMode = false,
	AutoAutoPassAutoMode = false,
	AutoSlideEnabled = false,
	AutoGoalPowerShot = true,
	ChaseBallAutoMode = false,

	-- Visuales y hitboxes (GK + Jugador)
	BallVisuals = false,
	BallLandingDrop = false,
	PlayerVisuals = false,
	GKBlockEnabled = true,
	PlayerReachEnabled = true,
	GKBlockSize = CONFIG.DefaultHitboxSize,
	ReachRange = CONFIG.DefaultReach,
	LowGraphics = false,
	AntiLagAll = false,
	FOV = 70,

	-- Timers y estado general
	LastSlide = 0,
	LastAutoShot = 0,
	LastDiveSave = 0,
	LastAutoDive = 0,
	LastDiveDir = "",
	Running = true,
	Loaded = false,
	GameName = "Fútbol de calle realista",
	DetectedBallName = "ball",
	FPS = 60,
}

local Connections = {}
local function track(conn)
	if conn then
		table.insert(Connections, conn)
	end
	return conn
end

local function safeCall(fn, ...)
	local ok, res = pcall(fn, ...)
	return ok, res
end

task.spawn(function()
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(game.PlaceId)
	end)
	if ok and info and info.Name and State.Running then
		State.GameName = info.Name
	end
end)

-- ==========================================
-- LIMPIEZA DE NEBLINA / VELO BLANCO
-- ==========================================
local function clearHazeAndTint()
	safeCall(function()
		Lighting.FogEnd = 1e6
		Lighting.FogStart = 1e5
		for _, child in ipairs(Lighting:GetChildren()) do
			if child:IsA("Atmosphere")
				or child:IsA("ColorCorrectionEffect")
				or child:IsA("BloomEffect")
				or child:IsA("SunRaysEffect")
				or child:IsA("DepthOfFieldEffect") then
				child.Enabled = false
			end
		end
	end)
end

clearHazeAndTint()

-- ==========================================
-- DETECTOR DEL BALÓN REAL (SOLO BALL / NUNCA SHOPNPC NI REFEREE)
-- ==========================================
local cachedBall = nil
local lastBallScan = 0

local function getHRP(targetPlr)
	local p = targetPlr or player
	local char = p.Character
	if not char or not char.Parent then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	return (hrp and hrp:IsA("BasePart")) and hrp or nil
end

local function isOwnHelperPart(part)
	if not part then return false end
	local n = part.Name
	return n == "HelexiaBallLandingMarker"
		or n == "HelexiaBallSelection"
		or n == "HelexiaGKShieldBlock"
		or n == "HelexiaPlayerReachZone"
end

local function isForbiddenEntity(part)
	if not part then return true end
	local curr = part
	while curr and curr ~= workspace do
		local low = string.lower(tostring(curr.Name or ""))
		if low == "shopnpc"
			or low == "referee"
			or string.find(low, "shop", 1, true)
			or string.find(low, "store", 1, true)
			or string.find(low, "tienda", 1, true)
			or string.find(low, "referee", 1, true)
			or string.find(low, "ref", 1, true)
			or string.find(low, "arbitro", 1, true)
			or string.find(low, "árbitro", 1, true)
			or string.find(low, "npc", 1, true)
			or string.find(low, "vendor", 1, true)
			or string.find(low, "merchant", 1, true)
			or curr:FindFirstChildOfClass("Humanoid") then
			return true
		end
		curr = curr.Parent
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and part:IsDescendantOf(plr.Character) then
			return true
		end
	end

	return false
end

local function isRealGameBall(part)
	if not part or not part:IsA("BasePart") or not part.Parent then return false end
	if part.Anchored then return false end
	if isOwnHelperPart(part) then return false end
	if isForbiddenEntity(part) then return false end

	local lowName = string.lower(tostring(part.Name or ""))
	if string.find(lowName, "arm", 1, true)
		or string.find(lowName, "leg", 1, true)
		or string.find(lowName, "head", 1, true)
		or string.find(lowName, "torso", 1, true)
		or string.find(lowName, "hand", 1, true)
		or string.find(lowName, "foot", 1, true)
		or string.find(lowName, "rootpart", 1, true) then
		return false
	end

	local maxAxis = math.max(part.Size.X, part.Size.Y, part.Size.Z)
	if maxAxis > 12 or part.Size.Magnitude > 30 then return false end

	return true
end

local function isBallLikeName(part)
	if not part then return false end
	local low = string.lower(tostring(part.Name or ""))
	if low == "ball"
		or low == "tps"
		or low == "soccerball"
		or low == "football"
		or low == "balon"
		or low == "balón"
		or low == "pelota"
		or string.find(low, "ball", 1, true)
		or string.find(low, "tps", 1, true)
		or string.find(low, "soccer", 1, true)
		or string.find(low, "futbol", 1, true)
		or string.find(low, "fútbol", 1, true) then
		return true
	end
	return part:IsA("Part") and part.Shape == Enum.PartType.Ball
end

local function getActiveBall()
	local now = os.clock()
	if isRealGameBall(cachedBall) and (now - lastBallScan < 0.12) then
		return cachedBall
	end
	lastBallScan = now

	local wsBall = workspace:FindFirstChild("ball") or workspace:FindFirstChild("Ball")
	if isRealGameBall(wsBall) then
		cachedBall = wsBall
		State.DetectedBallName = wsBall.Name
		return wsBall
	end

	local bestPart = nil
	local bestScore = math.huge
	local bestLabel = "Sin ball"
	local hrp = getHRP()

	for _, desc in ipairs(workspace:GetDescendants()) do
		if desc:IsA("BasePart") and isRealGameBall(desc) and isBallLikeName(desc) then
			local low = string.lower(desc.Name)
			local isExactBall = (low == "ball" or low == "soccerball" or low == "tps")
			local dist = hrp and (desc.Position - hrp.Position).Magnitude or 999
			local score = dist + (desc.Parent == workspace and -25 or 0) + (isExactBall and -20 or 0)
			if score < bestScore then
				bestScore = score
				bestPart = desc
				bestLabel = desc.Name
			end
		end
	end

	cachedBall = bestPart
	State.DetectedBallName = bestPart and bestLabel or "Sin ball"
	return bestPart
end

local function pushBall(ball, velVec)
	if not isRealGameBall(ball) then return end
	safeCall(function()
		ball.AssemblyLinearVelocity = velVec
		ball.AssemblyAngularVelocity = Vector3.zero
	end)
end

-- ==========================================
-- BOTONES NATIVOS DEL JUEGO (<, >, ^) + JUGADAS
-- ==========================================
local function triggerGuiButton(btn)
	if not btn then return false end
	local ok = pcall(function()
		if typeof(firesignal) == "function" then
			if btn.MouseButton1Down then
				firesignal(btn.MouseButton1Down)
			end
			if btn.Activated then
				firesignal(btn.Activated)
			elseif btn.MouseButton1Click then
				firesignal(btn.MouseButton1Click)
			end
			if btn.MouseButton1Up then
				firesignal(btn.MouseButton1Up)
			end
		end
	end)
	return ok
end

local function findGameButtonByKeywords(keywords)
	local pg = player:FindFirstChild("PlayerGui")
	local hubGui = parentGui:FindFirstChild(GUI_NAME)
	if not pg then return nil end

	for _, desc in ipairs(pg:GetDescendants()) do
		if desc:IsA("GuiButton") and desc.Visible and desc.AbsoluteSize.Magnitude > 6 then
			if not (hubGui and desc:IsDescendantOf(hubGui)) then
				local n = string.lower(desc.Name)
				local txt = desc:IsA("TextButton") and string.lower(desc.Text) or ""
				local img = desc:IsA("ImageButton") and string.lower(desc.Image) or ""
				for _, kw in ipairs(keywords) do
					if string.find(n, kw, 1, true)
						or string.find(txt, kw, 1, true)
						or string.find(img, kw, 1, true) then
						return desc
					end
				end
			end
		end
	end
	return nil
end

local function findDirectionalDiveButton(dirName)
	local pg = player:FindFirstChild("PlayerGui")
	local hubGui = parentGui:FindFirstChild(GUI_NAME)
	if not pg then return nil end

	local targets = {}
	if dirName == "LEFT" then
		targets = { "<", "«", "‹", "left", "izq", "diveleft", "jump_left", "l" }
	elseif dirName == "RIGHT" then
		targets = { ">", "»", "›", "right", "der", "diveright", "jump_right", "r" }
	elseif dirName == "CENTER" then
		targets = { "^", "∧", "up", "center", "centre", "mid", "jump_up", "diveup", "c" }
	end

	local bestBtn = nil
	local bestScore = -1

	for _, desc in ipairs(pg:GetDescendants()) do
		if desc:IsA("GuiButton") and desc.Visible and desc.AbsoluteSize.Magnitude > 6 then
			if not (hubGui and desc:IsDescendantOf(hubGui)) then
				local rawTxt = desc:IsA("TextButton") and string.gsub(desc.Text, "%s+", "") or ""
				local lowTxt = string.lower(rawTxt)
				local lowName = string.lower(desc.Name)
				local lowImg = desc:IsA("ImageButton") and string.lower(desc.Image) or ""

				for _, t in ipairs(targets) do
					local score = 0
					if rawTxt == t or lowTxt == t then
						score = 100
					elseif lowName == t or string.find(lowName, t, 1, true) then
						score = 70
					elseif lowImg ~= "" and string.find(lowImg, t, 1, true) then
						score = 50
					end
					if score > bestScore then
						bestScore = score
						bestBtn = desc
					end
				end
			end
		end
	end

	return bestBtn
end

-- Auto Dive en tiempo real: decide IZQUIERDA (<), DERECHA (>) o CENTRO (^) y se lanza
local function executeAutoDive(hrp, ball)
	if not hrp or not isRealGameBall(ball) then return end

	local now = os.clock()
	local vel = ball.AssemblyLinearVelocity
	local predPos = ball.Position + vel * 0.14
	local distNow = (ball.Position - hrp.Position).Magnitude
	local distPred = (predPos - hrp.Position).Magnitude

	if math.min(distNow, distPred) > CONFIG.DiveMaxDistance then
		return
	end

	-- Posición relativa lateral en el espacio del jugador (X negativo = izquierda, X positivo = derecha)
	local relNow = hrp.CFrame:PointToObjectSpace(ball.Position)
	local relPred = hrp.CFrame:PointToObjectSpace(predPos)
	local lateralX = (math.abs(relPred.X) > math.abs(relNow.X) * 0.7) and relPred.X or relNow.X

	local dirName = "CENTER"
	local centerThreshold = math.clamp(State.GKBlockSize * 0.065 + 2.4, 2.4, 8.5)
	if lateralX > centerThreshold then
		dirName = "RIGHT"
	elseif lateralX < -centerThreshold then
		dirName = "LEFT"
	else
		dirName = "CENTER"
	end

	local cd = (dirName == State.LastDiveDir) and (CONFIG.DiveCooldown * 1.4) or CONFIG.DiveCooldown
	if (now - State.LastAutoDive) < cd then
		return
	end
	State.LastAutoDive = now
	State.LastDiveDir = dirName

	-- Activa botón nativo del juego (<, > o ^) si existe
	local nativeBtn = findDirectionalDiveButton(dirName)
	if nativeBtn then
		triggerGuiButton(nativeBtn)
	end

	-- Impulso físico de lanzada en tiempo real hacia la dirección detectada
	safeCall(function()
		local diveVec = Vector3.zero
		local clearDir = Vector3.zero

		if dirName == "RIGHT" then
			diveVec = hrp.CFrame.RightVector * 52 + Vector3.new(0, 6, 0)
			clearDir = (hrp.CFrame.RightVector * 0.85 + hrp.CFrame.LookVector * 0.50 + Vector3.new(0, 0.34, 0)).Unit
		elseif dirName == "LEFT" then
			diveVec = -hrp.CFrame.RightVector * 52 + Vector3.new(0, 6, 0)
			clearDir = (-hrp.CFrame.RightVector * 0.85 + hrp.CFrame.LookVector * 0.50 + Vector3.new(0, 0.34, 0)).Unit
		else
			local toBall = predPos - hrp.Position
			local flatToBall = Vector3.new(toBall.X, 0, toBall.Z)
			local fwd = (flatToBall.Magnitude > 0.3) and flatToBall.Unit or hrp.CFrame.LookVector
			diveVec = fwd * 44 + Vector3.new(0, 10, 0)
			clearDir = (fwd * 0.75 + Vector3.new(0, 0.45, 0)).Unit
		end

		local bv = Instance.new("BodyVelocity")
		bv.Name = "HelexiaAutoDiveImpulse"
		bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		bv.Velocity = diveVec
		bv.Parent = hrp
		task.delay(0.12, function()
			if bv and bv.Parent then
				bv:Destroy()
			end
		end)

		-- Si el balón está dentro del alcance del lanzamiento/atajada, lo tapa y despeja
		local saveReach = math.max(9.5, State.GKBlockSize * 0.14 + 5.0)
		if math.min(distNow, distPred) <= saveReach then
			local speed = math.clamp(vel.Magnitude * 0.80 + 44, 46, 90)
			pushBall(ball, clearDir * speed)
		end
	end)
end

local function findGameSlideButton()
	return findGameButtonByKeywords({ "slide", "barrida", "tackle" })
end

local function findGamePassButton()
	return findGameButtonByKeywords({ "pass", "pase" })
end

local function findGameTapButton()
	return findGameButtonByKeywords({ "tap", "touch", "foot", "dribble", "chip", "soft", "suave" })
end

local function findGameShootButton()
	return findGameButtonByKeywords({ "shoot", "shot", "tiro", "kick", "power" })
end

local function findOpponentGoalPos(hrp, ball)
	local origin = (ball and ball.Position) or (hrp and hrp.Position)
	if not origin then return nil end

	local bestGoalPos = nil
	local bestScore = math.huge

	for _, desc in ipairs(workspace:GetDescendants()) do
		if not isForbiddenEntity(desc) and not isOwnHelperPart(desc) then
			local low = string.lower(tostring(desc.Name or ""))
			if string.find(low, "goal", 1, true)
				or string.find(low, "porteria", 1, true)
				or string.find(low, "portería", 1, true)
				or string.find(low, "arco", 1, true)
				or string.find(low, "net", 1, true) then
				local pos = nil
				if desc:IsA("BasePart") then
					pos = desc.Position
				elseif desc:IsA("Model") then
					pos = desc:GetPivot().Position
				end

				if pos and hrp then
					local distFromPlayer = (pos - hrp.Position).Magnitude
					if distFromPlayer > 14 then
						local toGoal = Vector3.new(pos.X - hrp.Position.X, 0, pos.Z - hrp.Position.Z)
						local align = (toGoal.Magnitude > 0.1) and hrp.CFrame.LookVector:Dot(toGoal.Unit) or 0
						local score = distFromPlayer - (align * 25)
						if score < bestScore then
							bestScore = score
							bestGoalPos = pos
						end
					end
				end
			end
		end
	end

	if not bestGoalPos and hrp then
		local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
		if look.Magnitude < 0.1 then
			look = Vector3.new(0, 0, -1)
		end
		bestGoalPos = hrp.Position + look.Unit * 32
	end

	return bestGoalPos
end

local function tiroPotente(targetGoalPos)
	local hrp = getHRP()
	local ball = getActiveBall()
	if not hrp or not isRealGameBall(ball) then return end

	local shootBtn = findGameShootButton()
	if shootBtn then
		triggerGuiButton(shootBtn)
	end

	local goalPos = targetGoalPos or findOpponentGoalPos(hrp, ball)
	local dir = nil
	if goalPos then
		local delta = Vector3.new(goalPos.X - ball.Position.X, 0, goalPos.Z - ball.Position.Z)
		if delta.Magnitude > 0.2 then
			dir = (delta.Unit + Vector3.new(0, 0.24, 0)).Unit
		end
	end
	if not dir then
		dir = (hrp.CFrame.LookVector + Vector3.new(0, 0.22, 0)).Unit
	end

	pushBall(ball, dir * (112 * State.ShotPower))
end

local function findNearestTeammatePos()
	local hrp = getHRP()
	if not hrp then return nil end

	local bestPos = nil
	local bestDist = math.huge

	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			local otherHRP = getHRP(other)
			if otherHRP then
				local sameTeam = (player.Team == nil and other.Team == nil) or (player.Team == other.Team)
				local dist = (otherHRP.Position - hrp.Position).Magnitude
				if sameTeam and dist < bestDist then
					bestDist = dist
					bestPos = otherHRP.Position
				end
			end
		end
	end

	if not bestPos then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then
				local otherHRP = getHRP(other)
				if otherHRP then
					local dist = (otherHRP.Position - hrp.Position).Magnitude
					if dist < bestDist then
						bestDist = dist
						bestPos = otherHRP.Position
					end
				end
			end
		end
	end

	return bestPos
end

local function autoPase(specificTargetPos)
	local hrp = getHRP()
	local ball = getActiveBall()
	if not hrp or not isRealGameBall(ball) then return end

	local passBtn = findGamePassButton()
	if passBtn then
		triggerGuiButton(passBtn)
	end

	local dest = specificTargetPos or findNearestTeammatePos()
	if dest then
		local delta = dest - ball.Position
		local flatDir = Vector3.new(delta.X, 0, delta.Z)
		if flatDir.Magnitude > 0.1 then
			local vel = flatDir.Unit * math.clamp(flatDir.Magnitude * 1.4, 22, 56) + Vector3.new(0, 2.5, 0)
			pushBall(ball, vel)
		end
	end
end

local function autoAutoPase()
	local hrp = getHRP()
	local ball = getActiveBall()
	if not hrp or not isRealGameBall(ball) then return end

	local tapBtn = findGameTapButton() or findGamePassButton()
	if tapBtn then
		triggerGuiButton(tapBtn)
	end

	local dir = (hrp.CFrame.LookVector + Vector3.new(0, 0.04, 0)).Unit
	pushBall(ball, dir * 11)
end

local function perseguirBalonReal()
	local hrp = getHRP()
	local ball = getActiveBall()
	if not hrp or not isRealGameBall(ball) then return end

	local toBall = ball.Position - hrp.Position
	local flatToBall = Vector3.new(toBall.X, 0, toBall.Z)
	local dist = toBall.Magnitude

	safeCall(function()
		if flatToBall.Magnitude > 0.2 then
			hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flatToBall.Unit)
		end

		if dist > 2.0 then
			local bv = Instance.new("BodyVelocity")
			bv.Name = "HelexiaChaseRealBall"
			bv.MaxForce = Vector3.new(1e5, 0, 1e5)
			bv.Velocity = flatToBall.Unit * math.clamp(dist * 4.0, 30, 68)
			bv.Parent = hrp
			task.delay(0.13, function()
				if bv and bv.Parent then
					bv:Destroy()
				end
			end)
		end
	end)

	if dist <= 6.2 then
		local goalPos = findOpponentGoalPos(hrp, ball)
		local strikeDir = nil
		if goalPos then
			local gDelta = Vector3.new(goalPos.X - ball.Position.X, 0, goalPos.Z - ball.Position.Z)
			if gDelta.Magnitude > 0.2 then
				strikeDir = (gDelta.Unit + Vector3.new(0, 0.22, 0)).Unit
			end
		end
		if not strikeDir then
			strikeDir = (hrp.CFrame.LookVector + Vector3.new(0, 0.20, 0)).Unit
		end
		pushBall(ball, strikeDir * (92 * State.ShotPower))
	end
end

local function doSlide(ignoreCooldown, targetBall)
	local now = os.clock()
	if not ignoreCooldown and (now - State.LastSlide < CONFIG.SlideCooldown) then
		return
	end
	State.LastSlide = now

	local hrp = getHRP()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end

	local ball = isRealGameBall(targetBall) and targetBall or getActiveBall()
	local slideDir = hrp.CFrame.LookVector
	if isRealGameBall(ball) then
		local toBall = Vector3.new(ball.Position.X - hrp.Position.X, 0, ball.Position.Z - hrp.Position.Z)
		if toBall.Magnitude > 0.3 then
			slideDir = toBall.Unit
			safeCall(function()
				hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + slideDir)
			end)
		end
	end

	triggerGuiButton(findGameSlideButton())

	safeCall(function()
		local bv = Instance.new("BodyVelocity")
		bv.Name = "HelexiaSlideBoost"
		bv.MaxForce = Vector3.new(1e5, 0, 1e5)
		bv.Velocity = slideDir * 46
		bv.Parent = hrp

		if isRealGameBall(ball) and (ball.Position - hrp.Position).Magnitude <= 9.0 then
			pushBall(ball, slideDir * 24 + Vector3.new(0, 4, 0))
		end

		task.delay(0.20, function()
			if bv and bv.Parent then
				bv:Destroy()
			end
		end)
	end)
end

local function getPlayerFromScreenPos(screenPos)
	local cam = workspace.CurrentCamera
	if not cam then return nil end

	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	if player.Character then
		params.FilterDescendantsInstances = { player.Character }
	end

	local result = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
	if result and result.Instance then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and other.Character and result.Instance:IsDescendantOf(other.Character) then
				return other
			end
		end
	end
	return nil
end

track(UserInputService.InputBegan:Connect(function(input)
	if not State.Running or not State.Loaded then return end
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		if State.AutoPassAutoMode then
			local targetPlr = getPlayerFromScreenPos(input.Position)
			if targetPlr then
				local tHRP = getHRP(targetPlr)
				if tHRP then
					autoPase(tHRP.Position)
				end
			end
		end
	end
end))

-- ==========================================
-- HITBOX DEL PORTERO (TAPADA ANTICIPADA) + HITBOX DEL JUGADOR (REACH)
-- ==========================================
local gkBlockPart = Instance.new("Part")
gkBlockPart.Name = "HelexiaGKShieldBlock"
gkBlockPart.Size = Vector3.new(26, 17, 3.0)
gkBlockPart.Material = Enum.Material.ForceField
gkBlockPart.Color = Color3.fromRGB(72, 219, 148)
gkBlockPart.Transparency = 0.78
gkBlockPart.Anchored = true
gkBlockPart.CanCollide = false
gkBlockPart.CanTouch = false
gkBlockPart.CanQuery = false
gkBlockPart.CastShadow = false
gkBlockPart.Parent = nil

local playerReachPart = Instance.new("Part")
playerReachPart.Name = "HelexiaPlayerReachZone"
playerReachPart.Size = Vector3.new(12, 8, 12)
playerReachPart.Material = Enum.Material.ForceField
playerReachPart.Color = Color3.fromRGB(80, 175, 255)
playerReachPart.Transparency = 0.88
playerReachPart.Anchored = true
playerReachPart.CanCollide = false
playerReachPart.CanTouch = false
playerReachPart.CanQuery = false
playerReachPart.CastShadow = false
playerReachPart.Parent = nil

local function makeGKAnticipatedSave(hrp, ball, interceptPos, sideSign)
	if not isRealGameBall(ball) then return end
	if os.clock() - State.LastDiveSave < 0.09 then return end
	State.LastDiveSave = os.clock()

	safeCall(function()
		local toTarget = interceptPos - hrp.Position
		local flatDir = Vector3.new(toTarget.X, 0, toTarget.Z)
		local lateralSign = sideSign or 1
		if flatDir.Magnitude > 0.2 then
			local rightDot = hrp.CFrame.RightVector:Dot(flatDir.Unit)
			if math.abs(rightDot) > 0.05 then
				lateralSign = (rightDot >= 0) and 1 or -1
			end
		end

		local rightVec = hrp.CFrame.RightVector * lateralSign
		local saveClearDir = (rightVec * 0.85 + hrp.CFrame.LookVector * 0.55 + Vector3.new(0, 0.34, 0)).Unit

		local diveBv = Instance.new("BodyVelocity")
		diveBv.Name = "HelexiaGKSaveDive"
		diveBv.MaxForce = Vector3.new(1e5, 0, 1e5)
		local diveVel = (flatDir.Magnitude > 0.3) and (flatDir.Unit * 48) or (rightVec * 46)
		diveBv.Velocity = diveVel
		diveBv.Parent = hrp
		task.delay(0.11, function()
			if diveBv and diveBv.Parent then
				diveBv:Destroy()
			end
		end)

		local incomingSpeed = ball.AssemblyLinearVelocity.Magnitude
		local clearSpeed = math.clamp(incomingSpeed * 0.82 + 44, 46, 90)
		pushBall(ball, saveClearDir * clearSpeed)
	end)
end

local function makePlayerReachClear(hrp, ball, sideSign)
	if not isRealGameBall(ball) then return end
	if os.clock() - State.LastDiveSave < 0.11 then return end
	State.LastDiveSave = os.clock()

	safeCall(function()
		local rightVec = hrp.CFrame.RightVector * (sideSign or 1)
		local clearDir = (rightVec * 0.65 + hrp.CFrame.LookVector * 0.65 + Vector3.new(0, 0.30, 0)).Unit
		local incomingSpeed = ball.AssemblyLinearVelocity.Magnitude
		local clearSpeed = math.clamp(incomingSpeed * 0.75 + 38, 40, 82)
		pushBall(ball, clearDir * clearSpeed)
	end)
end

local function updateGKAndReach()
	local hrp = State.Loaded and getHRP() or nil
	local ball = State.Loaded and getActiveBall() or nil
	if not State.Running or not State.Loaded or not hrp or not isRealGameBall(ball) then
		safeCall(function()
			gkBlockPart.Parent = nil
			playerReachPart.Parent = nil
		end)
		return
	end

	local vel = ball.AssemblyLinearVelocity
	local ballRadius = math.max(ball.Size.X, ball.Size.Y, ball.Size.Z) * 0.5
	local distNow = (ball.Position - hrp.Position).Magnitude

	if State.GKBlockEnabled then
		safeCall(function()
			local scale = math.clamp(State.GKBlockSize, CONFIG.MinHitboxSize, CONFIG.MaxHitboxSize)
			local w = math.clamp(scale * 0.72 + 5.0, 5.0, 77.0)
			local h = math.clamp(scale * 0.46 + 5.5, 5.5, 51.5)
			local depth = 5.5
			gkBlockPart.Size = Vector3.new(w, h, depth)

			local blockCFrame = hrp.CFrame * CFrame.new(0, h * 0.22, -2.6)
			gkBlockPart.CFrame = blockCFrame
			gkBlockPart.Parent = workspace

			local halfW = w * 0.5 + ballRadius + 1.5
			local halfH = h * 0.5 + ballRadius + 1.5
			local halfD = depth * 0.5 + ballRadius + 2.0

			local saved = false
			local lookSteps = { 0, 0.05, 0.10, 0.16, 0.22 }
			for _, dt in ipairs(lookSteps) do
				local samplePos = ball.Position + vel * dt
				local loc = blockCFrame:PointToObjectSpace(samplePos)
				if math.abs(loc.X) <= halfW
					and math.abs(loc.Y) <= halfH
					and math.abs(loc.Z) <= halfD then
					local sideSign = (loc.X >= 0) and 1 or -1
					makeGKAnticipatedSave(hrp, ball, samplePos, sideSign)
					saved = true
					break
				end
			end

			if not saved then
				local nextPos = ball.Position + vel * 0.18
				local segDelta = nextPos - ball.Position
				if segDelta.Magnitude > 0.1 then
					local midPos = (ball.Position + nextPos) * 0.5
					local locMid = blockCFrame:PointToObjectSpace(midPos)
					if math.abs(locMid.X) <= halfW
						and math.abs(locMid.Y) <= halfH
						and math.abs(locMid.Z) <= halfD then
						local sideSign = (locMid.X >= 0) and 1 or -1
						makeGKAnticipatedSave(hrp, ball, midPos, sideSign)
					end
				end
			end
		end)
	else
		safeCall(function()
			gkBlockPart.Parent = nil
		end)
	end

	if State.PlayerReachEnabled then
		safeCall(function()
			local reachRadius = math.clamp(State.ReachRange, CONFIG.MinReach, CONFIG.MaxReach)
			local visualDiam = math.clamp(reachRadius * 0.65, 2.5, 65)
			playerReachPart.Size = Vector3.new(visualDiam, 4.5, visualDiam)
			playerReachPart.CFrame = CFrame.new(hrp.Position.X, hrp.Position.Y - 0.5, hrp.Position.Z)
			playerReachPart.Parent = workspace

			local predPos = ball.Position + vel * 0.10
			local distPred = (predPos - hrp.Position).Magnitude

			if distNow <= reachRadius or distPred <= reachRadius then
				local rel = hrp.CFrame:PointToObjectSpace(ball.Position)
				local sideSign = (rel.X >= 0) and 1 or -1
				makePlayerReachClear(hrp, ball, sideSign)
			end
		end)
	else
		safeCall(function()
			playerReachPart.Parent = nil
		end)
	end
end

-- ==========================================
-- TRANSPORTANSE, VISUALES LIMPIOS Y QUITAR LAG
-- ==========================================
local function tpToBall()
	local hrp = getHRP()
	local ball = getActiveBall()
	if hrp and isRealGameBall(ball) then
		safeCall(function()
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(ball.Position + Vector3.new(0, 2.2, 2.2))
		end)
	end
end

local function tpToTargetPlayer(targetPlayer)
	local hrp = getHRP()
	local targetHRP = getHRP(targetPlayer)
	if hrp and targetHRP then
		safeCall(function()
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = targetHRP.CFrame * CFrame.new(0, 0, -3)
		end)
	end
end

local landingMarker = Instance.new("Part")
landingMarker.Name = "HelexiaBallLandingMarker"
landingMarker.Size = Vector3.new(0.2, 4.5, 4.5)
landingMarker.Shape = Enum.PartType.Cylinder
landingMarker.Material = Enum.Material.Neon
landingMarker.Color = Color3.fromRGB(72, 219, 148)
landingMarker.Transparency = 0.45
landingMarker.Anchored = true
landingMarker.CanCollide = false
landingMarker.CanTouch = false
landingMarker.CanQuery = false
landingMarker.CastShadow = false
landingMarker.Parent = nil

local ballHighlight = Instance.new("Highlight")
ballHighlight.Name = "HelexiaBallHighlight"
ballHighlight.FillColor = Color3.fromRGB(72, 219, 148)
ballHighlight.OutlineColor = Color3.fromRGB(255, 255, 255)
ballHighlight.FillTransparency = 0.8
ballHighlight.OutlineTransparency = 0
ballHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
ballHighlight.Parent = nil

local ballBeacon = Instance.new("SelectionBox")
ballBeacon.Name = "HelexiaBallSelection"
ballBeacon.Color3 = Color3.fromRGB(72, 219, 148)
ballBeacon.LineThickness = 0.05
ballBeacon.SurfaceTransparency = 0.9
ballBeacon.Parent = nil

local playerHighlights = {}

local function clearPlayerVisuals()
	for plr, hl in pairs(playerHighlights) do
		safeCall(function()
			if hl then hl:Destroy() end
		end)
		playerHighlights[plr] = nil
	end
end

local function updatePlayerVisuals()
	if not State.Running or not State.Loaded or not State.PlayerVisuals then
		clearPlayerVisuals()
		return
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and plr.Character and plr.Character.Parent then
			local existing = playerHighlights[plr]
			if not existing or existing.Parent ~= plr.Character then
				safeCall(function()
					if existing then existing:Destroy() end
					local hl = Instance.new("Highlight")
					hl.Name = "HelexiaPlayerESP"
					hl.FillColor = Color3.fromRGB(80, 175, 255)
					hl.OutlineColor = Color3.fromRGB(240, 248, 255)
					hl.FillTransparency = 0.75
					hl.OutlineTransparency = 0.1
					hl.DepthMode = Enum.HighlightDepthMode.Occluded
					hl.Parent = plr.Character
					playerHighlights[plr] = hl
				end)
			end
		end
	end
end

local function updateBallAndLandingVisuals()
	local ball = State.Loaded and getActiveBall() or nil
	if not State.Running or not State.Loaded or not isRealGameBall(ball) then
		safeCall(function()
			landingMarker.Parent = nil
			ballHighlight.Parent = nil
			ballBeacon.Parent = nil
		end)
		return
	end

	safeCall(function()
		if State.BallVisuals then
			ballHighlight.Adornee = ball
			ballHighlight.Parent = ball
			ballBeacon.Adornee = ball
			ballBeacon.Parent = workspace
		else
			ballHighlight.Parent = nil
			ballBeacon.Parent = nil
		end

		if State.BallLandingDrop then
			local pos = ball.Position
			local vel = ball.AssemblyLinearVelocity
			local gravity = workspace.Gravity > 0 and workspace.Gravity or 196.2
			local vy = vel.Y
			local tFlight = 0.35

			if vy > 0 then
				local tPeak = vy / gravity
				local hPeak = pos.Y + (vy * tPeak) - (0.5 * gravity * tPeak * tPeak)
				local dropDist = math.max(0.5, hPeak - 1.5)
				local tFall = math.sqrt((2 * dropDist) / gravity)
				tFlight = math.clamp(tPeak + tFall, 0.1, 2.0)
			else
				local dropDist = math.max(0.2, pos.Y - 1.5)
				tFlight = math.clamp(math.sqrt((2 * dropDist) / gravity), 0.05, 1.6)
			end

			local predX = pos.X + vel.X * tFlight
			local predY = pos.Y + vel.Y * tFlight - 0.5 * gravity * tFlight * tFlight
			local predZ = pos.Z + vel.Z * tFlight

			local rayParams = RaycastParams.new()
			rayParams.FilterType = Enum.RaycastFilterType.Exclude
			rayParams.FilterDescendantsInstances = { player.Character, ball, ball.Parent, landingMarker, gkBlockPart, playerReachPart }

			local rayOrigin = Vector3.new(predX, math.max(predY + 14, pos.Y + 5), predZ)
			local rayResult = workspace:Raycast(rayOrigin, Vector3.new(0, -140, 0), rayParams)
			local groundY = rayResult and (rayResult.Position.Y + 0.12) or math.max(0.2, predY)

			landingMarker.CFrame = CFrame.new(predX, groundY, predZ) * CFrame.Angles(0, 0, math.rad(90))
			landingMarker.Parent = workspace
		else
			landingMarker.Parent = nil
		end
	end)
end

local function setLowGraphics(enabled)
	State.LowGraphics = enabled
	safeCall(function()
		clearHazeAndTint()
		if enabled then
			Lighting.GlobalShadows = false
			Lighting.EnvironmentSpecularScale = 0
			Lighting.EnvironmentDiffuseScale = 0
			for _, desc in ipairs(workspace:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.CastShadow = false
					if desc.Material ~= Enum.Material.Neon and desc.Material ~= Enum.Material.ForceField then
						desc.Material = Enum.Material.SmoothPlastic
					end
				elseif desc:IsA("Decal") or desc:IsA("Texture") then
					desc.Transparency = 1
				end
			end
		else
			Lighting.GlobalShadows = true
		end
	end)
end

local function setAntiLagAll(enabled)
	State.AntiLagAll = enabled
	safeCall(function()
		clearHazeAndTint()
		if enabled then
			Lighting.GlobalShadows = false
			for _, desc in ipairs(workspace:GetDescendants()) do
				if desc:IsA("ParticleEmitter") or desc:IsA("Trail") or desc:IsA("Beam") or desc:IsA("Fire") or desc:IsA("Smoke") or desc:IsA("Sparkles") then
					desc.Enabled = false
				elseif desc:IsA("BasePart") then
					desc.CastShadow = false
				end
			end
		else
			for _, desc in ipairs(workspace:GetDescendants()) do
				if desc:IsA("ParticleEmitter") or desc:IsA("Trail") or desc:IsA("Beam") or desc:IsA("Fire") or desc:IsA("Smoke") or desc:IsA("Sparkles") then
					desc.Enabled = true
				end
			end
		end
	end)
end

track(player.CharacterAdded:Connect(function()
	task.wait(0.25)
	if State.Running and State.FOV ~= CONFIG.DefaultFOV then
		safeCall(function()
			if workspace.CurrentCamera then
				workspace.CurrentCamera.FieldOfView = State.FOV
			end
		end)
	end
end))

-- ==========================================
-- ARRASTRE CON CANDADO (CERRADO = FIJO, ABIERTO = SE MUEVE)
-- ==========================================
local function bindLockableDrag(dragHandle, moveTarget, isLockedFn)
	local dragging = false
	local dragStart, startPos
	local moved = false

	track(dragHandle.InputBegan:Connect(function(input)
		if not State.Running then return end
		if isLockedFn() then
			dragging = false
			moved = false
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			dragStart = input.Position
			startPos = moveTarget.Position
		end
	end))

	track(UserInputService.InputChanged:Connect(function(input)
		if not State.Running or not dragging or isLockedFn() then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local delta = input.Position - dragStart
			if delta.Magnitude > 5 then
				moved = true
			end
			moveTarget.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end))

	track(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))

	return function()
		return moved
	end
end

local function makeMovable(handle, target)
	return bindLockableDrag(handle, target, function()
		return false
	end)
end

-- ==========================================
-- INTERFAZ PRINCIPAL + BOTONES FLOTANTES SINCRONIZADOS
-- ==========================================
local gui = Instance.new("ScreenGui")
gui.Name = GUI_NAME
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

local loaderCard = Instance.new("Frame")
loaderCard.Name = "LoaderCard"
loaderCard.Size = UDim2.fromOffset(300, 145)
loaderCard.AnchorPoint = Vector2.new(0.5, 0.5)
loaderCard.Position = UDim2.fromScale(0.5, 0.5)
loaderCard.BackgroundColor3 = Color3.fromRGB(22, 26, 32)
loaderCard.BorderSizePixel = 0
loaderCard.Parent = gui
Instance.new("UICorner", loaderCard).CornerRadius = UDim.new(0, 12)

local loaderStroke = Instance.new("UIStroke")
loaderStroke.Color = Color3.fromRGB(58, 198, 126)
loaderStroke.Thickness = 1.5
loaderStroke.Parent = loaderCard

local loaderTitle = Instance.new("TextLabel")
loaderTitle.Size = UDim2.new(1, -24, 0, 32)
loaderTitle.Position = UDim2.fromOffset(12, 16)
loaderTitle.BackgroundTransparency = 1
loaderTitle.Text = "Helexia Hub"
loaderTitle.TextColor3 = Color3.fromRGB(245, 248, 252)
loaderTitle.Font = Enum.Font.GothamBlack
loaderTitle.TextSize = 20
loaderTitle.Parent = loaderCard

local loaderSub = Instance.new("TextLabel")
loaderSub.Size = UDim2.new(1, -24, 0, 20)
loaderSub.Position = UDim2.fromOffset(12, 48)
loaderSub.BackgroundTransparency = 1
loaderSub.Text = CONFIG.VersionText
loaderSub.TextColor3 = Color3.fromRGB(72, 219, 148)
loaderSub.Font = Enum.Font.GothamBold
loaderSub.TextSize = 13
loaderSub.Parent = loaderCard

local barTrack = Instance.new("Frame")
barTrack.Size = UDim2.new(1, -32, 0, 10)
barTrack.Position = UDim2.fromOffset(16, 86)
barTrack.BackgroundColor3 = Color3.fromRGB(40, 46, 56)
barTrack.BorderSizePixel = 0
barTrack.Parent = loaderCard
Instance.new("UICorner", barTrack).CornerRadius = UDim.new(1, 0)

local barFill = Instance.new("Frame")
barFill.Size = UDim2.new(0, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(72, 219, 148)
barFill.BorderSizePixel = 0
barFill.Parent = barTrack
Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

local percentLabel = Instance.new("TextLabel")
percentLabel.Size = UDim2.new(1, -32, 0, 18)
percentLabel.Position = UDim2.fromOffset(16, 104)
percentLabel.BackgroundTransparency = 1
percentLabel.Text = "Cargando... 0%"
percentLabel.TextColor3 = Color3.fromRGB(175, 185, 198)
percentLabel.Font = Enum.Font.GothamMedium
percentLabel.TextSize = 11
percentLabel.Parent = loaderCard

local hhBtn = Instance.new("TextButton")
hhBtn.Name = "HHFloatingButton"
hhBtn.Size = UDim2.fromOffset(50, 50)
hhBtn.Position = UDim2.new(0, 14, 0.45, 0)
hhBtn.BackgroundColor3 = Color3.fromRGB(22, 26, 33)
hhBtn.Text = "HH"
hhBtn.TextColor3 = Color3.fromRGB(72, 219, 148)
hhBtn.Font = Enum.Font.GothamBlack
hhBtn.TextSize = 16
hhBtn.Visible = false
hhBtn.Parent = gui
Instance.new("UICorner", hhBtn).CornerRadius = UDim.new(1, 0)

local hhStroke = Instance.new("UIStroke")
hhStroke.Color = Color3.fromRGB(72, 219, 148)
hhStroke.Thickness = 1.6
hhStroke.Parent = hhBtn

local wasHHDragged = makeMovable(hhBtn, hhBtn)

local toggleCardSetters = {}

local function createCornerLockedButton(namePrefix, baseLabel, initPos, accentColor, isToggleMode, getStateFn, setStateFn, onPulseClick)
	local btn = Instance.new("TextButton")
	btn.Name = namePrefix .. "_FloatingBtn"
	btn.Size = UDim2.fromOffset(116, 38)
	btn.Position = initPos
	btn.BackgroundColor3 = Color3.fromRGB(24, 28, 35)
	btn.Text = baseLabel
	btn.TextColor3 = Color3.fromRGB(245, 248, 252)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 10
	btn.TextTruncate = Enum.TextTruncate.AtEnd
	btn.Visible = false
	btn.Parent = gui
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = accentColor
	stroke.Thickness = 1.5
	stroke.Parent = btn

	local lockBtn = Instance.new("TextButton")
	lockBtn.Name = "CornerLockBtn"
	lockBtn.Size = UDim2.fromOffset(20, 20)
	lockBtn.Position = UDim2.new(1, -9, 0, -8)
	lockBtn.BackgroundColor3 = Color3.fromRGB(45, 52, 64)
	lockBtn.Text = "🔒"
	lockBtn.TextColor3 = Color3.fromRGB(255, 220, 110)
	lockBtn.Font = Enum.Font.GothamBold
	lockBtn.TextSize = 11
	lockBtn.ZIndex = 5
	lockBtn.Parent = btn
	Instance.new("UICorner", lockBtn).CornerRadius = UDim.new(1, 0)

	local lockStroke = Instance.new("UIStroke")
	lockStroke.Color = Color3.fromRGB(255, 220, 110)
	lockStroke.Thickness = 1
	lockStroke.Parent = lockBtn

	local locked = true

	local function refreshToggleVisual()
		if not isToggleMode then
			btn.Text = baseLabel
			btn.BackgroundColor3 = Color3.fromRGB(24, 28, 35)
			stroke.Color = accentColor
			return
		end

		local isOn = getStateFn and getStateFn() or false
		if isOn then
			btn.Text = baseLabel .. ": ON"
			btn.BackgroundColor3 = Color3.fromRGB(28, 76, 52)
			stroke.Color = Color3.fromRGB(72, 219, 148)
		else
			btn.Text = baseLabel .. ": OFF"
			btn.BackgroundColor3 = Color3.fromRGB(36, 40, 48)
			stroke.Color = Color3.fromRGB(120, 130, 145)
		end
	end

	local function refreshLockVisual()
		if locked then
			lockBtn.Text = "🔒"
			lockBtn.BackgroundColor3 = Color3.fromRGB(45, 52, 64)
			lockStroke.Color = Color3.fromRGB(255, 220, 110)
		else
			lockBtn.Text = "🔓"
			lockBtn.BackgroundColor3 = Color3.fromRGB(36, 92, 64)
			lockStroke.Color = Color3.fromRGB(72, 219, 148)
		end
	end

	lockBtn.MouseButton1Click:Connect(function()
		locked = not locked
		refreshLockVisual()
	end)

	local wasDragged = bindLockableDrag(btn, btn, function()
		return locked
	end)

	btn.MouseButton1Click:Connect(function()
		if not locked and wasDragged() then
			return
		end
		if isToggleMode and setStateFn then
			local nextVal = not (getStateFn and getStateFn() or false)
			setStateFn(nextVal, true)
			refreshToggleVisual()
		elseif onPulseClick then
			onPulseClick()
		end
	end)

	refreshLockVisual()
	refreshToggleVisual()

	return {
		Button = btn,
		RefreshState = refreshToggleVisual,
		SetVisible = function(vis)
			btn.Visible = State.Loaded and vis
		end,
	}
end

local setAutoDiveState, setAutoPassState, setAutoAutoPassState, setChaseBallState, setAutoSlideState

local powerShotBtn = createCornerLockedButton(
	"PowerShot",
	"Tiro potente",
	UDim2.new(0.73, 0, 0.24, 0),
	Color3.fromRGB(72, 219, 148),
	false,
	nil,
	nil,
	function()
		tiroPotente()
	end
)

local autoDiveBtn = createCornerLockedButton(
	"AutoDive",
	"Auto Dive <>^",
	UDim2.new(0.73, 0, 0.36, 0),
	Color3.fromRGB(72, 219, 148),
	true,
	function()
		return State.AutoDiveEnabled
	end,
	function(val, syncCard)
		if setAutoDiveState then
			setAutoDiveState(val, syncCard)
		end
	end,
	nil
)

local autoPassBtn = createCornerLockedButton(
	"AutoPass",
	"Auto pase",
	UDim2.new(0.73, 0, 0.48, 0),
	Color3.fromRGB(80, 175, 255),
	true,
	function()
		return State.AutoPassAutoMode
	end,
	function(val, syncCard)
		if setAutoPassState then
			setAutoPassState(val, syncCard)
		end
	end,
	nil
)

local autoAutoPassBtn = createCornerLockedButton(
	"AutoAutoPass",
	"Auto auto pase",
	UDim2.new(0.57, 0, 0.24, 0),
	Color3.fromRGB(245, 185, 65),
	true,
	function()
		return State.AutoAutoPassAutoMode
	end,
	function(val, syncCard)
		if setAutoAutoPassState then
			setAutoAutoPassState(val, syncCard)
		end
	end,
	nil
)

local chaseBallBtn = createCornerLockedButton(
	"ChaseRealBall",
	"Perseguir balón",
	UDim2.new(0.57, 0, 0.36, 0),
	Color3.fromRGB(80, 210, 255),
	true,
	function()
		return State.ChaseBallAutoMode
	end,
	function(val, syncCard)
		if setChaseBallState then
			setChaseBallState(val, syncCard)
		end
	end,
	nil
)

local autoSlideBtn = createCornerLockedButton(
	"AutoSlideBtn",
	"Auto barrida",
	UDim2.new(0.57, 0, 0.48, 0),
	Color3.fromRGB(255, 125, 95),
	true,
	function()
		return State.AutoSlideEnabled
	end,
	function(val, syncCard)
		if setAutoSlideState then
			setAutoSlideState(val, syncCard)
		end
	end,
	nil
)

local main = Instance.new("Frame")
main.Name = "MainHubWindow"
main.Size = UDim2.fromOffset(535, 345)
main.Position = UDim2.fromScale(0.13, 0.17)
main.BackgroundColor3 = Color3.fromRGB(22, 25, 30)
main.BorderSizePixel = 0
main.Visible = false
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(48, 55, 66)
mainStroke.Thickness = 1
mainStroke.Parent = main

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundColor3 = Color3.fromRGB(28, 32, 39)
header.BorderSizePixel = 0
header.Parent = main
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 12)
makeMovable(header, main)

local dot = Instance.new("Frame")
dot.Size = UDim2.fromOffset(8, 8)
dot.Position = UDim2.new(0, 12, 0.5, -4)
dot.BackgroundColor3 = Color3.fromRGB(72, 219, 148)
dot.BorderSizePixel = 0
dot.Parent = header
Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

local headerInfoLabel = Instance.new("TextLabel")
headerInfoLabel.Size = UDim2.new(1, -92, 1, 0)
headerInfoLabel.Position = UDim2.fromOffset(26, 0)
headerInfoLabel.BackgroundTransparency = 1
headerInfoLabel.Text = "Helexia Hub • Cargando juego • FPS: 60"
headerInfoLabel.TextColor3 = Color3.fromRGB(242, 246, 250)
headerInfoLabel.Font = Enum.Font.GothamBold
headerInfoLabel.TextSize = 11
headerInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
headerInfoLabel.TextTruncate = Enum.TextTruncate.AtEnd
headerInfoLabel.Parent = header

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(26, 24)
minBtn.Position = UDim2.new(1, -64, 0.5, -12)
minBtn.BackgroundColor3 = Color3.fromRGB(40, 46, 56)
minBtn.Text = "-"
minBtn.TextColor3 = Color3.fromRGB(235, 240, 245)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 16
minBtn.Parent = header
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeMenuBtn = Instance.new("TextButton")
closeMenuBtn.Size = UDim2.fromOffset(26, 24)
closeMenuBtn.Position = UDim2.new(1, -34, 0.5, -12)
closeMenuBtn.BackgroundColor3 = Color3.fromRGB(180, 56, 56)
closeMenuBtn.Text = "X"
closeMenuBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeMenuBtn.Font = Enum.Font.GothamBold
closeMenuBtn.TextSize = 12
closeMenuBtn.Parent = header
Instance.new("UICorner", closeMenuBtn).CornerRadius = UDim.new(0, 6)

local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 148, 1, -46)
sidebar.Position = UDim2.fromOffset(8, 42)
sidebar.BackgroundColor3 = Color3.fromRGB(25, 29, 35)
sidebar.BorderSizePixel = 0
sidebar.Parent = main
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 8)

local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -14, 0, 28)
searchBox.Position = UDim2.fromOffset(7, 8)
searchBox.BackgroundColor3 = Color3.fromRGB(35, 40, 48)
searchBox.PlaceholderText = "Buscar opciones..."
searchBox.PlaceholderColor3 = Color3.fromRGB(145, 155, 168)
searchBox.Text = ""
searchBox.TextColor3 = Color3.fromRGB(240, 245, 250)
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 11
searchBox.ClearTextOnFocus = false
searchBox.Parent = sidebar
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 6)

local tabScroll = Instance.new("ScrollingFrame")
tabScroll.Name = "TabsScrollList"
tabScroll.Size = UDim2.new(1, -12, 1, -44)
tabScroll.Position = UDim2.fromOffset(6, 40)
tabScroll.BackgroundTransparency = 1
tabScroll.BorderSizePixel = 0
tabScroll.ScrollBarThickness = 4
tabScroll.ScrollingDirection = Enum.ScrollingDirection.Y
tabScroll.ElasticBehavior = Enum.ElasticBehavior.Always
tabScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
tabScroll.Parent = sidebar

local tabLayout = Instance.new("UIListLayout")
tabLayout.Padding = UDim.new(0, 6)
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
tabLayout.Parent = tabScroll

local tabPad = Instance.new("UIPadding")
tabPad.PaddingBottom = UDim.new(0, 14)
tabPad.Parent = tabScroll

local function syncTabCanvas()
	tabScroll.CanvasSize = UDim2.new(0, 0, 0, tabLayout.AbsoluteContentSize.Y + 20)
end
track(tabLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncTabCanvas))

local contentScroll = Instance.new("ScrollingFrame")
contentScroll.Name = "OptionsScrollList"
contentScroll.Size = UDim2.new(1, -170, 1, -46)
contentScroll.Position = UDim2.fromOffset(162, 42)
contentScroll.BackgroundTransparency = 1
contentScroll.BorderSizePixel = 0
contentScroll.ScrollBarThickness = 5
contentScroll.ScrollingDirection = Enum.ScrollingDirection.Y
contentScroll.ElasticBehavior = Enum.ElasticBehavior.Always
contentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
contentScroll.Parent = main

local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 8)
contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
contentLayout.Parent = contentScroll

local contentPad = Instance.new("UIPadding")
contentPad.PaddingBottom = UDim.new(0, 24)
contentPad.Parent = contentScroll

local function syncContentCanvas()
	contentScroll.CanvasSize = UDim2.new(0, 0, 0, contentLayout.AbsoluteContentSize.Y + 32)
end
track(contentLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncContentCanvas))

local playerListModal = Instance.new("Frame")
playerListModal.Name = "ServerPlayersModal"
playerListModal.Size = UDim2.fromOffset(250, 290)
playerListModal.Position = UDim2.fromScale(0.64, 0.22)
playerListModal.BackgroundColor3 = Color3.fromRGB(22, 25, 30)
playerListModal.BorderSizePixel = 0
playerListModal.Visible = false
playerListModal.ZIndex = 10
playerListModal.Parent = gui
Instance.new("UICorner", playerListModal).CornerRadius = UDim.new(0, 10)

local modalStroke = Instance.new("UIStroke")
modalStroke.Color = Color3.fromRGB(72, 219, 148)
modalStroke.Thickness = 1.2
modalStroke.Parent = playerListModal

local modalHeader = Instance.new("Frame")
modalHeader.Size = UDim2.new(1, 0, 0, 34)
modalHeader.BackgroundColor3 = Color3.fromRGB(28, 32, 39)
modalHeader.BorderSizePixel = 0
modalHeader.ZIndex = 11
modalHeader.Parent = playerListModal
Instance.new("UICorner", modalHeader).CornerRadius = UDim.new(0, 10)
makeMovable(modalHeader, playerListModal)

local modalTitle = Instance.new("TextLabel")
modalTitle.Size = UDim2.new(1, -38, 1, 0)
modalTitle.Position = UDim2.fromOffset(10, 0)
modalTitle.BackgroundTransparency = 1
modalTitle.Text = "Transportanse • Jugadores"
modalTitle.TextColor3 = Color3.fromRGB(240, 245, 250)
modalTitle.Font = Enum.Font.GothamBold
modalTitle.TextSize = 12
modalTitle.TextXAlignment = Enum.TextXAlignment.Left
modalTitle.ZIndex = 11
modalTitle.Parent = modalHeader

local closeModalBtn = Instance.new("TextButton")
closeModalBtn.Size = UDim2.fromOffset(24, 22)
closeModalBtn.Position = UDim2.new(1, -30, 0.5, -11)
closeModalBtn.BackgroundColor3 = Color3.fromRGB(180, 56, 56)
closeModalBtn.Text = "X"
closeModalBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeModalBtn.Font = Enum.Font.GothamBold
closeModalBtn.TextSize = 11
closeModalBtn.ZIndex = 12
closeModalBtn.Parent = modalHeader
Instance.new("UICorner", closeModalBtn).CornerRadius = UDim.new(0, 5)

local playersScroll = Instance.new("ScrollingFrame")
playersScroll.Size = UDim2.new(1, -12, 1, -44)
playersScroll.Position = UDim2.fromOffset(6, 38)
playersScroll.BackgroundTransparency = 1
playersScroll.BorderSizePixel = 0
playersScroll.ScrollBarThickness = 4
playersScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
playersScroll.ZIndex = 11
playersScroll.Parent = playerListModal

local playersLayout = Instance.new("UIListLayout")
playersLayout.Padding = UDim.new(0, 6)
playersLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
playersLayout.Parent = playersScroll

track(playersLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	playersScroll.CanvasSize = UDim2.new(0, 0, 0, playersLayout.AbsoluteContentSize.Y + 18)
end))

local function rebuildServerPlayerList()
	for _, child in ipairs(playersScroll:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local count = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			count += 1
			local rowBtn = Instance.new("TextButton")
			rowBtn.Size = UDim2.new(0.98, 0, 0, 32)
			rowBtn.BackgroundColor3 = Color3.fromRGB(32, 37, 45)
			rowBtn.Text = plr.DisplayName .. " (@" .. plr.Name .. ")"
			rowBtn.TextColor3 = Color3.fromRGB(235, 240, 245)
			rowBtn.Font = Enum.Font.GothamMedium
			rowBtn.TextSize = 11
			rowBtn.TextTruncate = Enum.TextTruncate.AtEnd
			rowBtn.ZIndex = 12
			rowBtn.Parent = playersScroll
			Instance.new("UICorner", rowBtn).CornerRadius = UDim.new(0, 6)

			rowBtn.MouseButton1Click:Connect(function()
				tpToTargetPlayer(plr)
			end)
		end
	end

	if count == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Size = UDim2.new(0.98, 0, 0, 32)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Text = "No hay otros jugadores en el server"
		emptyLbl.TextColor3 = Color3.fromRGB(155, 165, 180)
		emptyLbl.Font = Enum.Font.Gotham
		emptyLbl.TextSize = 11
		emptyLbl.ZIndex = 12
		emptyLbl.Parent = playersScroll
	end
end

closeModalBtn.MouseButton1Click:Connect(function()
	playerListModal.Visible = false
end)

track(Players.PlayerAdded:Connect(function()
	if playerListModal.Visible then
		rebuildServerPlayerList()
	end
end))

track(Players.PlayerRemoving:Connect(function()
	if playerListModal.Visible then
		rebuildServerPlayerList()
	end
end))

-- ==========================================
-- COMPONENTES DE TARJETAS SINCRONIZADAS CON BOTONES
-- ==========================================
local allCards = {}

local function makeToggleCard(syncKey, titleStr, descStr, tabName, defaultOn, onToggle)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(0.98, 0, 0, 52)
	card.BackgroundColor3 = Color3.fromRGB(30, 35, 43)
	card.BorderSizePixel = 0
	card.Parent = contentScroll
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(46, 53, 64)
	stroke.Thickness = 1
	stroke.Parent = card

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -76, 0, 20)
	tLbl.Position = UDim2.fromOffset(10, 7)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = titleStr
	tLbl.TextColor3 = Color3.fromRGB(240, 245, 250)
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 12
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Parent = card

	local dLbl = Instance.new("TextLabel")
	dLbl.Size = UDim2.new(1, -76, 0, 16)
	dLbl.Position = UDim2.fromOffset(10, 27)
	dLbl.BackgroundTransparency = 1
	dLbl.Text = descStr
	dLbl.TextColor3 = Color3.fromRGB(155, 165, 180)
	dLbl.Font = Enum.Font.Gotham
	dLbl.TextSize = 10
	dLbl.TextXAlignment = Enum.TextXAlignment.Left
	dLbl.Parent = card

	local switchBg = Instance.new("TextButton")
	switchBg.Size = UDim2.fromOffset(44, 24)
	switchBg.Position = UDim2.new(1, -54, 0.5, -12)
	switchBg.BackgroundColor3 = defaultOn and Color3.fromRGB(58, 198, 126) or Color3.fromRGB(55, 62, 74)
	switchBg.Text = ""
	switchBg.AutoButtonColor = false
	switchBg.Parent = card
	Instance.new("UICorner", switchBg).CornerRadius = UDim.new(1, 0)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18)
	knob.Position = defaultOn and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.Parent = switchBg
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local active = defaultOn
	local function setVisualOnly(val)
		active = val
		TweenService:Create(knob, TweenInfo.new(0.14), {
			Position = active and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
		}):Play()
		switchBg.BackgroundColor3 = active and Color3.fromRGB(58, 198, 126) or Color3.fromRGB(55, 62, 74)
	end

	switchBg.MouseButton1Click:Connect(function()
		active = not active
		setVisualOnly(active)
		onToggle(active)
	end)

	if syncKey then
		toggleCardSetters[syncKey] = setVisualOnly
	end

	table.insert(allCards, {
		Frame = card,
		Keywords = string.lower(titleStr .. " " .. descStr),
		Tab = tabName,
	})
end

local function makeSliderCard(titleStr, descStr, tabName, minVal, maxVal, initVal, onChange)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(0.98, 0, 0, 66)
	card.BackgroundColor3 = Color3.fromRGB(30, 35, 43)
	card.BorderSizePixel = 0
	card.Parent = contentScroll
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(46, 53, 64)
	stroke.Thickness = 1
	stroke.Parent = card

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -65, 0, 18)
	tLbl.Position = UDim2.fromOffset(10, 6)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = titleStr
	tLbl.TextColor3 = Color3.fromRGB(240, 245, 250)
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 12
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Parent = card

	local valBox = Instance.new("TextLabel")
	valBox.Size = UDim2.fromOffset(42, 20)
	valBox.Position = UDim2.new(1, -52, 0, 6)
	valBox.BackgroundColor3 = Color3.fromRGB(40, 46, 56)
	valBox.Text = tostring(initVal)
	valBox.TextColor3 = Color3.fromRGB(72, 219, 148)
	valBox.Font = Enum.Font.GothamBold
	valBox.TextSize = 11
	valBox.Parent = card
	Instance.new("UICorner", valBox).CornerRadius = UDim.new(0, 5)

	local dLbl = Instance.new("TextLabel")
	dLbl.Size = UDim2.new(1, -64, 0, 14)
	dLbl.Position = UDim2.fromOffset(10, 23)
	dLbl.BackgroundTransparency = 1
	dLbl.Text = descStr
	dLbl.TextColor3 = Color3.fromRGB(155, 165, 180)
	dLbl.Font = Enum.Font.Gotham
	dLbl.TextSize = 10
	dLbl.TextXAlignment = Enum.TextXAlignment.Left
	dLbl.Parent = card

	local bg = Instance.new("Frame")
	bg.Size = UDim2.new(1, -24, 0, 7)
	bg.Position = UDim2.fromOffset(12, 48)
	bg.BackgroundColor3 = Color3.fromRGB(50, 57, 68)
	bg.BorderSizePixel = 0
	bg.Parent = card
	Instance.new("UICorner", bg).CornerRadius = UDim.new(1, 0)

	local ratioInit = math.clamp((initVal - minVal) / (maxVal - minVal), 0, 1)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(ratioInit, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(58, 198, 126)
	fill.BorderSizePixel = 0
	fill.Parent = bg
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local thumb = Instance.new("Frame")
	thumb.Size = UDim2.fromOffset(14, 14)
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Position = UDim2.new(ratioInit, 0, 0.5, 0)
	thumb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	thumb.BorderSizePixel = 0
	thumb.Parent = bg
	Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

	local draggingSlider = false
	local function applyX(posX)
		local r = math.clamp((posX - bg.AbsolutePosition.X) / bg.AbsoluteSize.X, 0, 1)
		local v = math.floor(minVal + r * (maxVal - minVal) + 0.5)
		valBox.Text = tostring(v)
		fill.Size = UDim2.new(r, 0, 1, 0)
		thumb.Position = UDim2.new(r, 0, 0.5, 0)
		onChange(v)
	end

	track(bg.InputBegan:Connect(function(input)
		if not State.Running then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = true
			applyX(input.Position.X)
		end
	end))

	track(UserInputService.InputChanged:Connect(function(input)
		if not State.Running or not draggingSlider then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			applyX(input.Position.X)
		end
	end))

	track(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = false
		end
	end))

	table.insert(allCards, {
		Frame = card,
		Keywords = string.lower(titleStr .. " " .. descStr),
		Tab = tabName,
	})
end

local function makeActionCard(titleStr, descStr, btnText, tabName, onClick)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(0.98, 0, 0, 48)
	card.BackgroundColor3 = Color3.fromRGB(30, 35, 43)
	card.BorderSizePixel = 0
	card.Parent = contentScroll
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(46, 53, 64)
	stroke.Thickness = 1
	stroke.Parent = card

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -112, 0, 18)
	tLbl.Position = UDim2.fromOffset(10, 6)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = titleStr
	tLbl.TextColor3 = Color3.fromRGB(240, 245, 250)
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 12
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Parent = card

	local dLbl = Instance.new("TextLabel")
	dLbl.Size = UDim2.new(1, -112, 0, 14)
	dLbl.Position = UDim2.fromOffset(10, 25)
	dLbl.BackgroundTransparency = 1
	dLbl.Text = descStr
	dLbl.TextColor3 = Color3.fromRGB(155, 165, 180)
	dLbl.Font = Enum.Font.Gotham
	dLbl.TextSize = 10
	dLbl.TextXAlignment = Enum.TextXAlignment.Left
	dLbl.Parent = card

	local actBtn = Instance.new("TextButton")
	actBtn.Size = UDim2.fromOffset(92, 28)
	actBtn.Position = UDim2.new(1, -100, 0.5, -14)
	actBtn.BackgroundColor3 = Color3.fromRGB(45, 145, 95)
	actBtn.Text = btnText
	actBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	actBtn.Font = Enum.Font.GothamBold
	actBtn.TextSize = 11
	actBtn.Parent = card
	Instance.new("UICorner", actBtn).CornerRadius = UDim.new(0, 6)

	actBtn.MouseButton1Click:Connect(function()
		onClick(actBtn)
	end)

	table.insert(allCards, {
		Frame = card,
		Keywords = string.lower(titleStr .. " " .. descStr .. " " .. btnText),
		Tab = tabName,
	})
end

-- ==========================================
-- SETTERS CENTRALIZADOS (OPCIÓN ACTIVA BOTÓN + ESTADO ON / OFF)
-- ==========================================
setAutoDiveState = function(val, syncCard)
	State.AutoDiveEnabled = val
	if val then
		State.ShowAutoDiveBtn = true
		autoDiveBtn.SetVisible(true)
	end
	if syncCard and toggleCardSetters["AutoDive"] then
		toggleCardSetters["AutoDive"](val)
	end
	autoDiveBtn.RefreshState()
end

setAutoPassState = function(val, syncCard)
	State.AutoPassAutoMode = val
	if val then
		State.ShowAutoPassBtn = true
		autoPassBtn.SetVisible(true)
	end
	if syncCard and toggleCardSetters["AutoPass"] then
		toggleCardSetters["AutoPass"](val)
	end
	autoPassBtn.RefreshState()
end

setAutoAutoPassState = function(val, syncCard)
	State.AutoAutoPassAutoMode = val
	if val then
		State.ShowAutoAutoPassBtn = true
		autoAutoPassBtn.SetVisible(true)
	end
	if syncCard and toggleCardSetters["AutoAutoPass"] then
		toggleCardSetters["AutoAutoPass"](val)
	end
	autoAutoPassBtn.RefreshState()
end

setChaseBallState = function(val, syncCard)
	State.ChaseBallAutoMode = val
	if val then
		State.ShowChaseBallBtn = true
		chaseBallBtn.SetVisible(true)
	end
	if syncCard and toggleCardSetters["ChaseBall"] then
		toggleCardSetters["ChaseBall"](val)
	end
	chaseBallBtn.RefreshState()
end

setAutoSlideState = function(val, syncCard)
	State.AutoSlideEnabled = val
	if val then
		State.ShowAutoSlideBtn = true
		autoSlideBtn.SetVisible(true)
	end
	if syncCard and toggleCardSetters["AutoSlide"] then
		toggleCardSetters["AutoSlide"](val)
	end
	autoSlideBtn.RefreshState()
end

-- ==========================================
-- PESTAÑA: JUGABILIDAD
-- ==========================================
makeToggleCard("AutoDive", "Auto Dive (< > ^)", "Se lanza automático izquierda (<), derecha (>) o centro (^)", "Jugabilidad", false, function(enabled)
	setAutoDiveState(enabled, false)
end)

makeToggleCard(nil, "Botón Tiro potente", "Activa o oculta el botón flotante de tiro potente", "Jugabilidad", true, function(enabled)
	State.ShowPowerShotBtn = enabled
	powerShotBtn.SetVisible(enabled)
end)

makeToggleCard(nil, "Auto tiro potente (Arco)", "Tira fuerte automático cerca del arco rival", "Jugabilidad", true, function(enabled)
	State.AutoGoalPowerShot = enabled
end)

makeToggleCard("AutoPass", "Auto pase (Botón + ON/OFF)", "Activa botón y modo Auto pase (ON/OFF)", "Jugabilidad", false, function(enabled)
	setAutoPassState(enabled, false)
end)

makeToggleCard("AutoAutoPass", "Auto auto pase (Botón + ON/OFF)", "Activa botón y toque corto (ON/OFF)", "Jugabilidad", false, function(enabled)
	setAutoAutoPassState(enabled, false)
end)

makeToggleCard("ChaseBall", "Perseguir balón (Botón + ON/OFF)", "Activa botón y perseguir ball real (ON/OFF)", "Jugabilidad", false, function(enabled)
	setChaseBallState(enabled, false)
end)

makeToggleCard("AutoSlide", "Auto barrida (Botón + ON/OFF)", "Activa botón y auto barrida (ON/OFF)", "Jugabilidad", false, function(enabled)
	setAutoSlideState(enabled, false)
end)

makeActionCard("Barrida directa", "Activa la barrida al instante hacia el ball real", "Barrer", "Jugabilidad", function()
	doSlide(true)
end)

-- ==========================================
-- PESTAÑA: HITBOX/REACH (PORTERO + JUGADOR 1 A 100)
-- ==========================================
makeToggleCard(nil, "GK Tapar Antes (Solo Ball)", "El portero tapa y despeja antes de que pase el ball", "Hitbox/Reach", true, function(enabled)
	State.GKBlockEnabled = enabled
end)

makeSliderCard(
	"Hitbox GK (1 a 100)",
	"Tamaño de tapada del portero sobre el ball (1 a 100)",
	"Hitbox/Reach",
	CONFIG.MinHitboxSize,
	CONFIG.MaxHitboxSize,
	CONFIG.DefaultHitboxSize,
	function(v)
		State.GKBlockSize = v
	end
)

makeToggleCard(nil, "Hitbox Jugador / Reach", "Conserva la hitbox del jugador para despejar el ball", "Hitbox/Reach", true, function(enabled)
	State.PlayerReachEnabled = enabled
end)

makeSliderCard(
	"Reach Jugador (1 a 100)",
	"Radio de hitbox del jugador sobre el ball real (1 a 100)",
	"Hitbox/Reach",
	CONFIG.MinReach,
	CONFIG.MaxReach,
	CONFIG.DefaultReach,
	function(v)
		State.ReachRange = v
	end
)

-- ==========================================
-- PESTAÑA: TRANSPORTANSE
-- ==========================================
makeActionCard("TP al balón", "Teletransporta al ball real de partida", "Ir Balón", "Transportanse", function()
	tpToBall()
end)

makeActionCard("TP Jugador", "Muestra jugadores del server para teletransportarte", "Lista TP", "Transportanse", function()
	rebuildServerPlayerList()
	playerListModal.Visible = not playerListModal.Visible
end)

-- ==========================================
-- PESTAÑA: VISUALES
-- ==========================================
makeToggleCard(nil, "Visual balón", "Marca el ball real sin velo blanco", "Visuales", false, function(enabled)
	State.BallVisuals = enabled
	updateBallAndLandingVisuals()
end)

makeToggleCard(nil, "Caída del balón", "Muestra en el suelo dónde va a caer el ball", "Visuales", false, function(enabled)
	State.BallLandingDrop = enabled
	updateBallAndLandingVisuals()
end)

makeToggleCard(nil, "Visual jugadores", "Resalta visualmente a los jugadores en partida", "Visuales", false, function(enabled)
	State.PlayerVisuals = enabled
	updatePlayerVisuals()
end)

-- ==========================================
-- PESTAÑA: QUITAR LAG (2 OPCIONES)
-- ==========================================
makeToggleCard(nil, "Bajar gráficos", "Quita neblina, sombras y texturas pesadas", "Quitar lag", false, function(enabled)
	setLowGraphics(enabled)
end)

makeToggleCard(nil, "Quitar todo el lag", "Apaga partículas/efectos pesados y limpia neblina", "Quitar lag", false, function(enabled)
	setAntiLagAll(enabled)
end)

-- ==========================================
-- PESTAÑA: JUGADOR
-- ==========================================
makeSliderCard("FOV", "Barra de campo de visión (1 a 100)", "Jugador", 1, 100, 70, function(v)
	State.FOV = v
	safeCall(function()
		if workspace.CurrentCamera then
			workspace.CurrentCamera.FieldOfView = v
		end
	end)
end)

local tabOrder = { "Jugabilidad", "Hitbox/Reach", "Transportanse", "Visuales", "Quitar lag", "Jugador" }
local currentTab = "Jugabilidad"
local tabButtons = {}

local function refreshCards()
	local q = string.lower(searchBox.Text)
	for _, item in ipairs(allCards) do
		local matchesTab = (q ~= "") or (item.Tab == currentTab)
		local matchesSearch = (q == "") or string.find(item.Keywords, q, 1, true) ~= nil
		item.Frame.Visible = matchesTab and matchesSearch
	end
	syncContentCanvas()
end

local function selectTab(name)
	currentTab = name
	for tabName, btn in pairs(tabButtons) do
		local selected = (tabName == name)
		btn.BackgroundColor3 = selected and Color3.fromRGB(36, 78, 56) or Color3.fromRGB(32, 37, 45)
		btn.TextColor3 = selected and Color3.fromRGB(95, 235, 162) or Color3.fromRGB(215, 222, 232)
	end
	refreshCards()
	contentScroll.CanvasPosition = Vector2.new(0, 0)
end

for _, tabName in ipairs(tabOrder) do
	local tBtn = Instance.new("TextButton")
	tBtn.Size = UDim2.new(0.96, 0, 0, 32)
	tBtn.BackgroundColor3 = Color3.fromRGB(32, 37, 45)
	tBtn.Text = tabName
	tBtn.TextColor3 = Color3.fromRGB(215, 222, 232)
	tBtn.Font = Enum.Font.GothamBold
	tBtn.TextSize = 11
	tBtn.Parent = tabScroll
	Instance.new("UICorner", tBtn).CornerRadius = UDim.new(0, 7)

	tBtn.MouseButton1Click:Connect(function()
		selectTab(tabName)
	end)
	tabButtons[tabName] = tBtn
end

syncTabCanvas()
track(searchBox:GetPropertyChangedSignal("Text"):Connect(refreshCards))
selectTab("Jugabilidad")

local function setMenuVisible(visible)
	if not State.Loaded then return end
	State.MenuOpen = visible
	main.Visible = visible
	if not visible then
		playerListModal.Visible = false
	end
end

hhBtn.MouseButton1Click:Connect(function()
	if wasHHDragged() then return end
	setMenuVisible(not State.MenuOpen)
end)

minBtn.MouseButton1Click:Connect(function()
	setMenuVisible(false)
end)

closeMenuBtn.MouseButton1Click:Connect(function()
	setMenuVisible(false)
end)

task.spawn(function()
	for i = 1, 100, 20 do
		if not State.Running then return end
		barFill.Size = UDim2.new(i / 100, 0, 1, 0)
		percentLabel.Text = "Cargando... " .. tostring(i) .. "%"
		task.wait(0.01)
	end
	barFill.Size = UDim2.new(1, 0, 1, 0)
	percentLabel.Text = "Cargando... 100%"

	loaderCard.Visible = false
	State.Loaded = true
	hhBtn.Visible = true
	main.Visible = true
	State.MenuOpen = true

	powerShotBtn.SetVisible(State.ShowPowerShotBtn)
	autoDiveBtn.SetVisible(State.ShowAutoDiveBtn)
	autoPassBtn.SetVisible(State.ShowAutoPassBtn)
	autoAutoPassBtn.SetVisible(State.ShowAutoAutoPassBtn)
	chaseBallBtn.SetVisible(State.ShowChaseBallBtn)
	autoSlideBtn.SetVisible(State.ShowAutoSlideBtn)

	autoDiveBtn.RefreshState()
	autoPassBtn.RefreshState()
	autoAutoPassBtn.RefreshState()
	chaseBallBtn.RefreshState()
	autoSlideBtn.RefreshState()
end)

task.spawn(function()
	while State.Running do
		if State.Loaded then
			pcall(updateBallAndLandingVisuals)
			pcall(updateGKAndReach)

			if State.PlayerVisuals then
				pcall(updatePlayerVisuals)
			end

			local hrp = getHRP()
			local ball = getActiveBall()
			if hrp and isRealGameBall(ball) then
				local dist = (hrp.Position - ball.Position).Magnitude

				if State.AutoDiveEnabled then
					pcall(executeAutoDive, hrp, ball)
				end

				if State.AutoSlideEnabled and dist <= CONFIG.SlideTriggerDistance then
					pcall(doSlide, false, ball)
				end

				if State.AutoAutoPassAutoMode and dist <= 6.5 then
					pcall(autoAutoPase)
				end

				if State.ChaseBallAutoMode and dist <= 45 then
					pcall(perseguirBalonReal)
				end

				if State.AutoGoalPowerShot and dist <= 7.5 then
					local goalPos = findOpponentGoalPos(hrp, ball)
					if goalPos and (goalPos - hrp.Position).Magnitude <= CONFIG.GoalAutoShootMaxDist then
						if os.clock() - State.LastAutoShot >= 0.45 then
							State.LastAutoShot = os.clock()
							pcall(tiroPotente, goalPos)
						end
					end
				end
			end
		end
		task.wait(CONFIG.FastLoopInterval)
	end
end)

task.spawn(function()
	local lastTick = os.clock()
	local frames = 0

	track(RunService.RenderStepped:Connect(function()
		frames += 1
	end))

	while State.Running do
		local now = os.clock()
		local elapsed = now - lastTick
		if elapsed >= 0.25 then
			State.FPS = math.clamp(math.floor((frames / elapsed) + 0.5), 1, 240)
			frames = 0
			lastTick = now
			headerInfoLabel.Text = string.format(
				"Helexia Hub • %s • FPS: %d • Balón: %s",
				State.GameName,
				State.FPS,
				State.DetectedBallName
			)
		end
		task.wait(CONFIG.SlowLoopInterval)
	end
end)
