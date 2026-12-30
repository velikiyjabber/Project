-- Happy Habitat: движение и анимации одним файлом для Delta. Выключить: getgenv().HappyAnimStop()
local env = (getgenv and getgenv()) or _G
if env.HappyAnimStop then pcall(env.HappyAnimStop) end

local MOD_Config = (function()
-- Все настройки системы. Углы в радианах, расстояния в долях длины ноги (L) или в стадах.
return {
	Movement = {
		Enabled = true,          -- плавный разгон и торможение своего персонажа
		Acceleration = 5.5,      -- долей полной скорости в секунду
		Deceleration = 7,
		TurnBoost = 1.6,         -- быстрее гасим инерцию при развороте
		DoubleJump = true,
		DoubleJumpSpeed = 46,
		CoyoteTime = 0.12,
		SlideSpeed = 34,
		SlideTime = 0.55,
		SlideCooldown = 1.3,
		FovBoost = 9,
		SprintSpeed = 24,
		WalkSpeed = 8,           -- режим шага (клавиша C)
		SpeedChangeRate = 30,    -- стадов/с за секунду при включении спринта
	},
	Speed = { IdleBelow = 0.5, Walk = 8, Run = 16, Sprint = 24 },

	-- duty: доля цикла, когда стопа на земле; half: полшага; lift: подъём стопы
	Gaits = {
		Walk = { duty = 0.56, half = 0.47, lift = 0.20, crouch = 0.015, compress = 0.00, flight = 0.00,
			lean = 0.04, twist = 0.14, roll = 0.055, sway = 0.07, arm = 0.55, armOut = 0.10,
			elbow = 0.30, elbowSwing = 0.35, kickBack = 1.0 },
		Run = { duty = 0.30, half = 0.56, lift = 0.48, crouch = 0.07, compress = 0.07, flight = 0.10,
			lean = 0.19, twist = 0.24, roll = 0.045, sway = 0.035, arm = 1.00, armOut = 0.20,
			elbow = 1.35, elbowSwing = 0.30, kickBack = 0.72 },
		Sprint = { duty = 0.25, half = 0.66, lift = 0.66, crouch = 0.10, compress = 0.05, flight = 0.09,
			lean = 0.33, twist = 0.20, roll = 0.025, sway = 0.015, arm = 1.35, armOut = 0.16,
			elbow = 1.60, elbowSwing = 0.20, kickBack = 0.62 },
	},

	Idle = { breathSpeed = 2.2, breath = 0.012, shiftSpeed = 0.55, shift = 0.085, headLook = 0.30,
		armOut = 0.12 },

	Air = { takeoffTime = 0.16, takeoffDip = 0.14, armRaise = 2.1, tuck = 0.9,
		flipChance = 0.2, flipTime = 0.5 },
	Landing = { fallSpeedForMax = 85, minImpact = 0.2, dip = 0.34, stiffness = 170, damping = 19 },
	Turning = { bank = 0.035, maxBank = 0.2, headLead = 0.10, maxHead = 0.5, stepRate = 2.2 },
	Inertia = { leanPerAccel = 0.0045, armPerAccel = 0.009, max = 0.22 },
	Ground = { enabled = true, maxStep = 0.45, smoothing = 14 },

	Smoothing = { move = 8, gait = 7, air = 12, fade = 9 },
	-- пружины верхней части тела: чем меньше damping, тем заметнее «довод»
	Springs = {
		Body = { speed = 22, damping = 0.75 },
		Head = { speed = 16, damping = 0.6 },
		Upper = { speed = 20, damping = 0.62 },
		Lower = { speed = 24, damping = 0.55 },
		Hand = { speed = 17, damping = 0.45 },
	},

	Performance = { Near = 60, Far = 150, FarEvery = 3, AnimateOthers = true, Dust = true },
}
end)()

local MOD_Rig = (function()
-- Поиск суставов и размеров ног. Работает с Motor6D и AnimationConstraint.
local Rig = {}

local R15 = {
	Root = "Root", Waist = "Waist", Neck = "Neck",
	LeftShoulder = "LShoulder", RightShoulder = "RShoulder",
	LeftElbow = "LElbow", RightElbow = "RElbow",
	LeftWrist = "LWrist", RightWrist = "RWrist",
	LeftHip = "LHip", RightHip = "RHip",
	LeftKnee = "LKnee", RightKnee = "RKnee",
	LeftAnkle = "LAnkle", RightAnkle = "RAnkle",
}
local R6 = {
	RootJoint = "Root", Neck = "Neck",
	["Left Shoulder"] = "LShoulder", ["Right Shoulder"] = "RShoulder",
	["Left Hip"] = "LHip", ["Right Hip"] = "RHip",
}

local function frames(joint)
	if joint:IsA("Motor6D") then
		return joint.C0, joint.C1
	end
	local a0, a1 = joint.Attachment0, joint.Attachment1
	return a0 and a0.CFrame or CFrame.new(), a1 and a1.CFrame or CFrame.new()
end

function Rig.build(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root) then return nil end
	local isR6 = humanoid.RigType == Enum.HumanoidRigType.R6
	local map = isR6 and R6 or R15

	local joints, byName, count = {}, {}, 0
	for _, item in ipairs(character:GetDescendants()) do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			local name = map[item.Name]
			if name and not byName[name] then
				local c0, c1 = frames(item)
				local rest = c0 - c0.Position
				local entry = { name = name, joint = item, rest = rest, restInverse = rest:Inverse(), c0 = c0, c1 = c1 }
				byName[name] = entry
				joints[#joints + 1] = entry
				count = count + 1
			end
		end
	end
	if count < (isR6 and 6 or 15) then return nil end

	local thigh, shin = 1, 1
	if not isR6 then
		thigh = math.abs(byName.LKnee.c0.Position.Y - byName.LHip.c1.Position.Y)
		shin = math.abs(byName.LAnkle.c0.Position.Y - byName.LKnee.c1.Position.Y)
		if thigh < 0.2 or shin < 0.2 then thigh, shin = 0.9, 0.9 end
	end

	return {
		character = character, humanoid = humanoid, root = root, joints = joints, isR6 = isR6,
		thigh = thigh, shin = shin, leg = thigh + shin,
		groundOffset = isR6 and 3 or (humanoid.HipHeight + root.Size.Y / 2),
	}
end

function Rig.reset(rig)
	for _, entry in ipairs(rig.joints) do
		if entry.joint.Parent then entry.joint.Transform = CFrame.new() end
	end
end

return Rig
end)()

local MOD_Tracker = (function()
-- Анализ фактического движения: скорость, ускорение, опора, повороты, земля под ногами.
local Tracker = {}
local States = Enum.HumanoidStateType

local RELEASE = {
	[States.Seated] = true, [States.Climbing] = true, [States.Swimming] = true,
	[States.Dead] = true, [States.Ragdoll] = true, [States.FallingDown] = true,
	[States.PlatformStanding] = true, [States.Physics] = true,
}

function Tracker.new(rig, isLocal)
	local look = rig.root.CFrame.LookVector
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { rig.character }
	params.RespectCanCollide = true
	return {
		rig = rig, isLocal = isLocal, params = params,
		speed = 0, forward = 0, side = 0, velForward = 0, velSide = 0,
		accelForward = 0, accelSide = 0, verticalSpeed = 0,
		grounded = true, release = false, airTime = 0, fallSpeed = 0, height = 0,
		yaw = math.atan2(-look.X, -look.Z), yawRate = 0,
		landed = 0, jumped = false,
		foot = { 0, 0 }, slope = 0, stateTimer = 0,
	}
end

local function blend(a, b, rate, dt)
	return a + (b - a) * (1 - math.exp(-rate * dt))
end

local DOWN = Vector3.new(0, -1, 0)

function Tracker.update(m, dt, config, detailed)
	local rig = m.rig
	local root = rig.root
	local velocity = root.AssemblyLinearVelocity
	local cf = root.CFrame
	local look, right = cf.LookVector, cf.RightVector
	local state = rig.humanoid:GetState()

	local flat = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
	m.speed = blend(m.speed, flat, 18, dt)
	if m.speed < 0.05 then m.speed = 0 end

	local velForward = velocity.X * look.X + velocity.Z * look.Z
	local velSide = velocity.X * right.X + velocity.Z * right.Z
	local af = (velForward - m.velForward) / math.max(dt, 1 / 240)
	local as = (velSide - m.velSide) / math.max(dt, 1 / 240)
	m.velForward, m.velSide = velForward, velSide
	m.accelForward = blend(m.accelForward, math.clamp(af, -120, 120), 7, dt)
	m.accelSide = blend(m.accelSide, math.clamp(as, -120, 120), 7, dt)
	if flat > 0.6 then
		m.forward = blend(m.forward, velForward / flat, 11, dt)
		m.side = blend(m.side, velSide / flat, 11, dt)
	end
	m.verticalSpeed = velocity.Y
	m.release = RELEASE[state] == true or rig.humanoid.Sit
		or rig.character:GetAttribute("HappyPause") == true

	-- высота над землёй: один луч вниз от центра
	local hit = workspace:Raycast(root.Position, DOWN * (rig.groundOffset + 12), m.params)
	m.height = hit and (root.Position.Y - hit.Position.Y - rig.groundOffset) or 12

	local airborne
	if m.isLocal then
		airborne = state == States.Freefall or state == States.Jumping
	else
		airborne = m.height > 0.7 or velocity.Y > 12
	end

	m.jumped, m.landed = false, 0
	if airborne then
		if m.grounded then
			m.airTime, m.fallSpeed = 0, 0
			m.jumped = velocity.Y > 8
		end
		m.airTime = m.airTime + dt
		m.fallSpeed = math.max(m.fallSpeed, -velocity.Y)
	elseif not m.grounded and m.airTime > 0.14 then
		m.landed = math.clamp(m.fallSpeed / config.Landing.fallSpeedForMax, config.Landing.minImpact, 1)
	end
	m.grounded = not airborne

	local yaw = math.atan2(-look.X, -look.Z)
	local delta = (yaw - m.yaw + math.pi) % (2 * math.pi) - math.pi
	m.yaw = yaw
	m.yawRate = blend(m.yawRate, math.clamp(delta / math.max(dt, 1 / 240), -12, 12), 9, dt)

	-- склоны и неровности: высота под каждой стопой относительно уровня персонажа
	local targets, slope = { 0, 0 }, 0
	if config.Ground.enabled and detailed and m.grounded and not rig.isR6 then
		for i = 1, 2 do
			local side = i == 1 and -0.5 or 0.5
			local origin = root.Position + right * side
			local r = workspace:Raycast(origin, DOWN * (rig.groundOffset + 2), m.params)
			if r then
				local offset = r.Position.Y - (root.Position.Y - rig.groundOffset)
				targets[i] = math.clamp(offset, -config.Ground.maxStep, config.Ground.maxStep) * rig.leg / 2
				local n = r.Normal
				slope = slope + math.atan2(-(n.X * look.X + n.Z * look.Z), math.max(n.Y, 0.2)) / 2
			end
		end
	end
	for i = 1, 2 do m.foot[i] = blend(m.foot[i], targets[i], config.Ground.smoothing, dt) end
	m.slope = blend(m.slope, slope, config.Ground.smoothing, dt)
end

return Tracker
end)()

local MOD_Gait = (function()
-- Походка: траектории стоп и обратная кинематика ног.
-- Пока стопа на земле, она уходит назад ровно со скоростью тела, поэтому не скользит.
local Gait = {}
local sin, cos, pi, sqrt = math.sin, math.cos, math.pi, math.sqrt

local function lerp(a, b, t) return a + (b - a) * t end
local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
Gait.smooth = smooth

-- параметры походки для фактической скорости (Walk -> Run -> Sprint)
function Gait.select(out, speed, config)
	local s, g = config.Speed, config.Gaits
	local from, to, t
	if speed <= s.Run then
		from, to = g.Walk, g.Run
		t = smooth((speed - s.Walk * 1.1) / (s.Run - s.Walk * 1.1))
	else
		from, to = g.Run, g.Sprint
		t = smooth((speed - s.Run) / (s.Sprint - s.Run))
	end
	for key, value in pairs(from) do out[key] = lerp(value, to[key], t) end
	return out
end

-- полшага в стадах: на малой скорости шаги короче, но не семенящие
function Gait.halfStride(g, speed, rig, config)
	local k = math.clamp(speed / config.Speed.Walk, 0, 1)
	return g.half * rig.leg * (0.35 + 0.65 * k)
end

-- положение стопы в фазе u (0..1): смещение вдоль движения (-1..1) и подъём (0..1)
function Gait.foot(u, g)
	if u < g.duty then
		return 1 - 2 * u / g.duty, 0
	end
	local s = (u - g.duty) / (1 - g.duty)
	-- вынос ноги: эрмитова кривая сохраняет скорость стопы в момент отрыва и касания
	local m = -1.2 * (1 - g.duty) / g.duty
	local s2, s3 = s * s, s * s * s
	local along = (2 * s3 - 3 * s2 + 1) * -1 + (s3 - 2 * s2 + s) * m
		+ (-2 * s3 + 3 * s2) * 1 + (s3 - s2) * m
	local lift = sin(pi * s ^ g.kickBack)
	return along, lift * lift * (3 - 2 * lift)
end

-- двухзвенная IK в плоскости ноги: forward вперёд, down вниз от бедра
function Gait.solve(rig, forward, down)
	local a, b = rig.thigh, rig.shin
	local d = math.clamp(sqrt(forward * forward + down * down), math.abs(a - b) + 0.05, (a + b) * 0.999)
	local line = math.atan2(forward, down)
	local hip = line + math.acos(math.clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1))
	local knee = -(pi - math.acos(math.clamp((a * a + b * b - d * d) / (2 * a * b), -1, 1)))
	return hip, knee
end

return Gait
end)()

local MOD_Items = (function()
-- Анимации предметов Happy Habitat: удержание, действия, реакция на питомца.
-- Скрипты предметов менять не нужно.
local UserInputService = game:GetService("UserInputService")

local Items = {}
local sin, cos, max, min, pi = math.sin, math.cos, math.max, math.min, math.pi

local function smooth(k)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Каналы позы: rs/rz/ry правое плечо, re правый локоть, ls/lz левое плечо, le левый локоть,
-- wx/wy корпус, nx/ny голова, drop присед (доля длины ноги)
local MAP = {
	rs = { "RShoulder", 1 }, ry = { "RShoulder", 2 }, rz = { "RShoulder", 3 }, re = { "RElbow", 1 },
	ls = { "LShoulder", 1 }, lz = { "LShoulder", 3 }, le = { "LElbow", 1 },
	wx = { "Waist", 1 }, wy = { "Waist", 2 }, nx = { "Neck", 1 }, ny = { "Neck", 2 },
}
local ADDITIVE = { wx = true, wy = true, nx = true, ny = true, drop = true }

local PROFILES = {
	-- тяжёлая воздушная пушка: двумя руками у пояса (плечо + локоть = ствол ровно)
	["Windy Cannon"] = {
		hold = function(t, run)
			local b = sin(t * 2.1) * 0.025
			return { rs = 0.55 + b + run * 0.08, re = 1.02 - run * 0.08, rz = 0.04,
				ls = 1.0 + b, le = 0.65, lz = 0.62, wy = -0.16, wx = -0.04 - run * 0.08, drop = 0.015 }
		end,
		cooldown = 0.5,
		action = { length = 0.6, keys = {
			{ 0.1, { rs = 0.42, re = 1.2, le = 0.95, wx = -0.14, drop = 0.07 } },
			{ 0.19, { rs = 1.02, re = 0.85, ls = 1.42, le = 0.55, wx = 0.3, nx = 0.12, drop = 0.11 } },
			{ 0.36, { rs = 0.66, re = 0.96, ls = 1.1, wx = 0.08, drop = 0.04 } },
		} },
	},
	-- пульт ловушки-батута
	["Bounce Trap"] = {
		hold = function(t, run)
			local b = sin(t * 2.4) * 0.035
			return { rs = 0.46 + b, re = 1.14 - run * 0.1, rz = 0.08, wy = -0.06 }
		end,
		cooldown = 1,
		action = { length = 0.75, keys = {
			{ 0.12, { rs = 1.35, re = 0.75, ls = 1.0, le = 1.2, lz = 0.6, wx = 0.08, nx = -0.2, drop = 0.05 } },
			{ 0.2, { rs = 1.18, re = 0.7, ls = 1.22, le = 0.82, lz = 0.66, wx = -0.14, nx = -0.24, drop = 0.09 } },
			{ 0.46, { rs = 0.8, re = 1.0, ls = 2.5, le = 0.35, lz = -0.25, wx = 0.16, nx = 0.2, drop = 0 } },
		} },
	},
	-- медовая бомба: держим бережно, бросаем всем телом
	["Sticky Bomb"] = {
		hold = function(t, run)
			local wobble = sin(t * 3.1) * 0.03
			return { rs = 0.5 + wobble, re = 1.08, rz = -0.06, ls = 0.62 - wobble, le = 1.12, lz = 0.55, wy = -0.05 }
		end,
		cooldown = 1,
		action = { length = 0.85, keys = {
			{ 0.14, { rs = 2.55, re = 1.15, rz = 0.35, ls = 1.45, le = 0.15, lz = -0.1, wy = -0.65, wx = 0.22, drop = 0.06 } },
			{ 0.25, { rs = 1.35, re = 0.08, rz = 0.05, ls = 0.2, le = 0.6, lz = -0.3, wy = 0.45, wx = -0.3, drop = 0.1 } },
			{ 0.44, { rs = 0.3, re = 0.3, rz = -0.15, ls = -0.25, wy = 0.58, wx = -0.22, drop = 0.07 } },
		} },
	},
	-- бластер сам целится правой рукой; добавляем поддержку левой и отдачу телом
	["Habitat Blaster"] = {
		external = true,
		hold = function(t)
			return { ls = 1.05 + sin(t * 2.2) * 0.02, le = 0.62, lz = 0.72, wy = -0.14 }
		end,
		cooldown = 0.35,
		action = { length = 0.34, keys = {
			{ 0.06, { ls = 1.3, le = 0.8, wx = 0.15, wy = -0.22, nx = 0.07, drop = 0.035 } },
		} },
	},
	-- у сачка свои позы и взмах: на время взмаха полностью уступаем ему
	["Habitat Catcher"] = {
		external = true,
		hold = function()
			return {}
		end,
		cooldown = 2.15,
		takeover = 2.1,
	},
}

local function merge(base, over)
	local out = {}
	for k, v in pairs(base) do out[k] = v end
	if over then
		for k, v in pairs(over) do out[k] = v end
	end
	return out
end

function Items.new(player)
	return {
		player = player, name = nil, equipTime = 0, start = nil, last = 0,
		hooked = setmetatable({}, { __mode = "k" }), connections = {},
		ammo = 5, reload = nil, reloadTool = nil,
	}
end

function Items.trigger(self, name)
	local profile = PROFILES[name]
	if not profile or self.name ~= name then return end
	local now = os.clock()
	if now - self.last < profile.cooldown then return end
	if name == "Windy Cannon" then
		if self.reload then return end
		self.ammo = self.ammo - 1
		if self.ammo <= 0 then self.reload = now + 0.6 end
	end
	self.last, self.start = now, now
end

local function connect(self, signal, fn)
	table.insert(self.connections, signal:Connect(fn))
end

-- подписка на кнопки и жесты предметов
local function hookGui(self, extra)
	local playerGui = self.player:FindFirstChildOfClass("PlayerGui")
	local sticky = playerGui and playerGui:FindFirstChild("StickyBomb")
	if sticky and not self.hooked[sticky] then
		local pad = sticky:FindFirstChildOfClass("TextButton")
		if pad then
			self.hooked[sticky] = true
			local down, at, origin = nil, 0, nil
			connect(self, pad.InputBegan, function(input)
				local kind = input.UserInputType
				if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
					down, at = input, os.clock()
					origin = Vector2.new(input.Position.X, input.Position.Y)
				end
			end)
			connect(self, UserInputService.InputEnded, function(input)
				if input ~= down then return end
				down = nil
				local moved = (Vector2.new(input.Position.X, input.Position.Y) - origin).Magnitude
				if moved <= 12 and os.clock() - at < 0.4 then Items.trigger(self, "Sticky Bomb") end
			end)
		end
	end
	for _, root in ipairs({ extra, playerGui }) do
		local catcher = root and root:FindFirstChild("HabitatCatcher_Gui")
		if catcher and not self.hooked[catcher] then
			self.hooked[catcher] = true
			for _, b in ipairs(catcher:GetChildren()) do
				if b:IsA("TextButton") and b.Text == "Взмах" then
					connect(self, b.Activated, function() Items.trigger(self, "Habitat Catcher") end)
				end
			end
		end
	end
end

function Items.watch(self, character, hidden)
	local tool = character:FindFirstChildOfClass("Tool")
	local name = tool and tool.Name or nil
	if name ~= self.name then
		self.name, self.equipTime, self.start = name, os.clock(), nil
	end
	if tool and name == "Windy Cannon" and self.reloadTool ~= tool then
		self.reloadTool, self.ammo, self.reload = tool, 5, nil
	end
	if tool and not self.hooked[tool] then
		self.hooked[tool] = true
		connect(self, tool.Activated, function() Items.trigger(self, tool.Name) end)
	end
	hookGui(self, hidden)
end

-- что делать с телом: skipArm — правой рукой управляет сам предмет, release — уступаем полностью
function Items.flags(self)
	if not self.name then return false, false end
	local profile = PROFILES[self.name]
	if not profile then return true, false end -- чужой предмет: руку ведёт Animate
	local release = profile.takeover and self.start and os.clock() - self.start < profile.takeover
	return profile.external == true, release == true
end

local function sample(action, hold, t)
	local from, start = hold, 0
	for _, key in ipairs(action.keys) do
		local pose = merge(hold, key[2])
		if t < key[1] then
			return from, pose, smooth((t - start) / (key[1] - start))
		end
		from, start = pose, key[1]
	end
	return from, hold, smooth((t - start) / (action.length - start))
end

local function write(goal, channels, weight)
	local drop = 0
	for key, value in pairs(channels) do
		if key == "drop" then
			drop = drop + value * weight
		else
			local target = MAP[key]
			local joint = goal[target[1]]
			local index = target[2]
			if ADDITIVE[key] then
				joint[index] = joint[index] + value * weight
			else
				joint[index] = joint[index] + (value - joint[index]) * weight
			end
		end
	end
	return drop
end

-- вызывается аниматором поверх походки
function Items.apply(self, goal, run, now)
	local profile = self.name and PROFILES[self.name]
	if not profile then return 0 end
	local since = now - self.equipTime
	local k = min(since / 0.45, 1) - 1
	local weight = 1 + k * k * (2.7 * k + 1.7) -- доставание с лёгким перелётом
	local pose = profile.hold(now, run)

	if self.start and profile.action then
		local t = now - self.start
		if t < profile.action.length then
			local from, to, mixAmount = sample(profile.action, pose, t)
			local blended = {}
			local keys = merge(from, to)
			for key in pairs(keys) do
				local target = MAP[key]
				local fallback = 0
				if target then fallback = ADDITIVE[key] and 0 or goal[target[1]][target[2]] end
				local a, b = from[key] or fallback, to[key] or fallback
				blended[key] = a + (b - a) * mixAmount
			end
			pose = blended
		else
			self.start = nil
		end
	end

	-- перезарядка пушки: пять качков левой рукой и радостный подскок
	if self.name == "Windy Cannon" and self.reload then
		local t = now - self.reload
		if t > 3.2 then
			if t < 3.75 then
				local hop = sin((t - 3.2) / 0.55 * pi)
				pose.ls = pose.ls + hop * 1.6
				pose.lz = pose.lz - hop * 0.8
				pose.rs = pose.rs + hop * 0.5
				pose.nx = (pose.nx or 0) + hop * 0.22
				pose.drop = -hop * 0.02
			else
				self.reload, self.ammo = nil, 5
			end
		elseif t > 0 then
			local stroke = sin((t / 3.2 * 5) % 1 * pi) ^ 2
			local ease = smooth(t / 0.25)
			pose.rs = pose.rs + (0.3 - pose.rs) * ease
			pose.re = pose.re + (0.72 - pose.re) * ease
			pose.ls = pose.ls + (1.55 - 0.7 * stroke - pose.ls) * ease
			pose.le = pose.le + (0.25 + 1.1 * stroke - pose.le) * ease
			pose.wx = (pose.wx or 0) - (0.14 + 0.14 * stroke) * ease
			pose.nx = -0.16 * ease
			pose.drop = (0.02 + 0.07 * stroke) * ease
		end
	end

	return write(goal, pose, weight)
end

function Items.destroy(self)
	for _, c in ipairs(self.connections) do c:Disconnect() end
	table.clear(self.connections)
end

return Items
end)()

local MOD_Animator = (function()
-- Сборка позы: корпус и руки на пружинах, ноги считает IK по фактическому движению.
local Gait = MOD_Gait

local Animator = {}
local NAMES = { "Root", "Waist", "Neck", "LShoulder", "RShoulder", "LElbow", "RElbow", "LWrist", "RWrist",
	"LHip", "RHip", "LKnee", "RKnee", "LAnkle", "RAnkle" }
local UPPER = { Root = "Body", Waist = "Body", Neck = "Head", LShoulder = "Upper", RShoulder = "Upper",
	LElbow = "Lower", RElbow = "Lower", LWrist = "Hand", RWrist = "Hand" }
local sin, cos, max, min, abs, pi, sqrt = math.sin, math.cos, math.max, math.min, math.abs, math.pi, math.sqrt
local TAU = pi * 2
local smooth = Gait.smooth

local function lerp(a, b, t) return a + (b - a) * t end
local function approach(v, target, rate, dt) return v + (target - v) * (1 - math.exp(-rate * dt)) end

local function spring(s, target, stiffness, damping, dt)
	local steps = math.ceil(dt * 120)
	local h = dt / steps
	for _ = 1, steps do
		s.v = s.v + ((target - s.p) * stiffness - s.v * damping) * h
		s.p = s.p + s.v * h
	end
	return s.p
end

function Animator.new(seed)
	local anim = {
		time = seed or 0, phase = 0, fade = 0, move = 0, air = 0, rise = 0, gaitSpeed = 0,
		drop = 0, turnStep = 0, takeoff = 10, flipping = false, flip = 0, trick = 1, prep = 0,
		land = { p = 0, v = 0 }, bank = { p = 0, v = 0 }, head = { p = 0, v = 0 },
		gait = {}, pose = {}, goal = {}, vel = {},
		stepped = false, impact = 0, lastHalf = 0,
	}
	for _, name in ipairs(NAMES) do
		anim.pose[name] = { 0, 0, 0, 0, 0, 0 }
		anim.goal[name] = { 0, 0, 0, 0, 0, 0 }
		anim.vel[name] = { 0, 0, 0 }
	end
	return anim
end

local function set(j, rx, ry, rz, x, y, z)
	j[1], j[2], j[3], j[4], j[5], j[6] = rx, ry, rz, x or 0, y or 0, z or 0
end

function Animator.update(anim, m, dt, config)
	local S, idle, air, turning, inertia = config.Smoothing, config.Idle, config.Air, config.Turning, config.Inertia
	local rig = m.rig
	local L = rig.leg
	anim.time = anim.time + dt
	local t = anim.time

	anim.fade = approach(anim.fade, m.release and 0 or 1, S.fade, dt)
	local moving = m.grounded and m.speed > config.Speed.IdleBelow
	anim.move = approach(anim.move, moving and min(1, m.speed / 2) or 0, S.move, dt)
	anim.air = approach(anim.air, m.grounded and 0 or 1, m.grounded and 20 or S.air, dt)
	anim.rise = approach(anim.rise, math.clamp(m.verticalSpeed / 40, -1, 1), 10, dt)
	if moving then anim.gaitSpeed = approach(anim.gaitSpeed, m.speed, S.gait, dt) end
	local g = Gait.select(anim.gait, anim.gaitSpeed, config)
	local move, airborne = anim.move, anim.air
	local ground = 1 - airborne
	local still = (1 - move) * ground

	-- фаза привязана к пройденному пути, поэтому стопы не проскальзывают
	local half = Gait.halfStride(g, anim.gaitSpeed, rig, config)
	local turnInPlace = m.grounded and not moving and abs(m.yawRate) > 1.2
	anim.turnStep = approach(anim.turnStep, turnInPlace and 1 or 0, 9, dt)
	if moving then
		anim.phase = (anim.phase + m.speed * g.duty / (2 * half) * dt) % 1
	elseif anim.turnStep > 0.05 then
		anim.phase = (anim.phase + turning.stepRate * dt) % 1
	end
	local step = math.floor(anim.phase * 2)
	anim.stepped = moving and step ~= anim.lastHalf and m.speed > 12
	anim.lastHalf = step
	anim.impact = m.landed

	-- прыжок, сальто, приземление
	if m.jumped then
		anim.takeoff = 0
		anim.trick = math.random(1, 3)
		if m.speed > 12 and math.random() < air.flipChance then anim.flipping, anim.flip = true, 0 end
	end
	anim.takeoff = anim.takeoff + dt
	if m.doubleJump then anim.flipping, anim.flip = true, 0 end
	if anim.flipping then
		anim.flip = anim.flip + dt / (m.grounded and 0.1 or air.flipTime)
		if anim.flip >= 1 then anim.flipping, anim.flip = false, 0 end
	end
	if m.landed > 0 then anim.land.v = anim.land.v + m.landed * 14 end
	local land = spring(anim.land, 0, config.Landing.stiffness, config.Landing.damping, dt)
	local prepTarget = (not m.grounded and m.verticalSpeed < -5) and math.clamp(1 - m.height / 5, 0, 1) or 0
	anim.prep = approach(anim.prep, prepTarget, 16, dt)

	local bank = spring(anim.bank, math.clamp(m.yawRate * turning.bank * min(1, m.speed / config.Speed.Run),
		-turning.maxBank, turning.maxBank), 90, 13, dt)
	local headTurn = spring(anim.head, math.clamp(m.yawRate * turning.headLead, -turning.maxHead, turning.maxHead), 75, 13, dt)

	local goal = anim.goal
	local p = anim.phase
	local cyc = cos(TAU * p)                        -- +1: левая нога впереди
	local weight = cos(TAU * (p - g.duty / 2))      -- +1: вес на левой ноге
	local beat = cos(2 * TAU * (p - g.duty / 2))    -- +1: середина опоры
	local forwardness = math.clamp(m.forward, -0.6, 1)
	local breath = sin(t * idle.breathSpeed)
	local shift = sin(t * idle.shiftSpeed * TAU / 2.4) * 0.75 + sin(t * 0.37 + 2) * 0.25
	local leanAccel = math.clamp(m.accelForward * inertia.leanPerAccel, -inertia.max, inertia.max) * ground
	local lean = g.lean * move * forwardness + leanAccel
	local airLeanF = m.forward * min(1, m.speed / 24) * 0.22 * airborne
	local airLeanS = m.side * min(1, m.speed / 24) * 0.16 * airborne
	local crouch = math.clamp(land, -0.12, 1) * (1 - 0.45 * move)

	-- корпус (положение таза уточняется ниже вместе с ногами)
	local rootYaw = -g.twist * 0.45 * cyc * move * ground
	local rootRoll = bank + g.roll * weight * move * ground - m.side * 0.07 * move - airLeanS + shift * 0.035 * still
	set(goal.Root, -lean * 0.55 - crouch * 0.12 - airLeanF, rootYaw, rootRoll)
	set(goal.Waist,
		-lean * 0.45 - crouch * 0.25 + breath * 0.025 * still + (0.15 * anim.rise - 0.03) * airborne,
		g.twist * cyc * move * ground + bank * 0.3,
		bank * 0.35 - rootRoll * 0.55 * move - shift * 0.05 * still)
	set(goal.Neck,
		lean * 0.75 + crouch * 0.2 - breath * 0.02 * still + beat * 0.035 * move - anim.rise * 0.16 * airborne
			+ sin(t * 0.63) * 0.035 * still,
		headTurn - g.twist * 0.5 * cyc * move + sin(t * 0.41) * sin(t * 0.23 + 1) * idle.headLook * 1.6 * still,
		-bank * 0.6 - rootRoll * 0.3 + sin(t * 0.51) * 0.045 * still)

	for i = 1, 2 do
		local side = i == 1 and -1 or 1
		local n = i == 1 and "L" or "R"
		-- руки идут противоходом к своим ногам, кисти чуть отстают
		local swing = -cos(TAU * (p - 0.04) + (i - 1) * pi)
		local late = -cos(TAU * (p - 0.13) + (i - 1) * pi)
		local amount = g.arm * move * (0.35 + 0.65 * abs(forwardness))
		local shoulder = swing * amount + (g.arm - 0.55) * 0.18 * move
			- math.clamp(m.accelForward * inertia.armPerAccel, -0.45, 0.45) * ground
			+ breath * 0.04 * still + sin(t * 0.8 + i * 1.7) * 0.05 * still + max(0, crouch) * 0.55
		local out = side * (lerp(idle.armOut + breath * 0.02, g.armOut, move) + max(0, crouch) * 0.3)
			- m.accelSide * 0.002
		local elbow = 0.16 + 0.05 * sin(t * 1.1 + i) * still + g.elbow * move + max(0, late) * g.elbowSwing * move
			+ max(0, crouch) * 0.5

		local up, apex, down = max(0, anim.rise), 1 - abs(anim.rise), max(0, -anim.rise)
		local flail = sin(t * 8 + i * pi) * down
		local airShoulder = up * air.armRaise + apex * 1.0 + down * 0.6 + flail * 0.3 - anim.prep * 0.3
		local airOut = side * (up * 0.35 + apex * 0.85 + down * 1.35 + flail * side * 0.15)
		if anim.trick == 2 then
			airShoulder, airOut = 0.2, side * 2.0
		elseif anim.trick == 3 and i == 2 then
			airShoulder, airOut = 2.9, side * 0.15
		end
		set(goal[n .. "Shoulder"], lerp(shoulder, airShoulder, airborne), 0, lerp(out, airOut, airborne))
		set(goal[n .. "Elbow"], lerp(elbow, 0.5 + apex * 0.45, airborne), 0, 0)
		set(goal[n .. "Wrist"], lerp(late * 0.24 * move + sin(t * 1.3 + i) * 0.04 * still, flail * 0.25, airborne), 0, -side * 0.06)
	end

	-- предмет в руках, взгляд на питомца
	local extraDrop = m.overlay and m.overlay(goal, min(1, m.speed / config.Speed.Run)) or 0
	if m.look then
		local w = still
		goal.Neck[2] = lerp(goal.Neck[2], m.look[1], w)
		goal.Neck[1] = lerp(goal.Neck[1], m.look[2], w)
		goal.Waist[2] = goal.Waist[2] + m.look[1] * 0.25 * w
	end
	local slide = m.slide or 0
	if slide > 0.01 then
		set(goal.Waist, lerp(goal.Waist[1], 0.1, slide), goal.Waist[2], goal.Waist[3])
		goal.Neck[1] = lerp(goal.Neck[1], -0.3, slide)
		goal.LShoulder[1], goal.LShoulder[3] = lerp(goal.LShoulder[1], -0.6, slide), lerp(goal.LShoulder[3], -1.3, slide)
		goal.Root[1] = lerp(goal.Root[1], 0.5, slide)
	end

	-- пружины верхней части тела: инерция и мягкий «довод»
	local steps = math.ceil(dt * 120)
	local h = dt / steps
	for name, groupName in pairs(UPPER) do
		local pose, target, vel = anim.pose[name], goal[name], anim.vel[name]
		local spec = config.Springs[groupName]
		local k, d = spec.speed * spec.speed, 2 * spec.damping * spec.speed
		for c = 1, 3 do
			local value, speed = pose[c], vel[c]
			for _ = 1, steps do
				speed = speed + ((target[c] - value) * k - speed * d) * h
				value = value + speed * h
			end
			pose[c], vel[c] = value, speed
		end
	end

	-- таз и ноги
	local dirF, dirS = m.forward, m.side
	local length = sqrt(dirF * dirF + dirS * dirS)
	if length > 0.01 then dirF, dirS = dirF / length, dirS / length else dirF, dirS = 1, 0 end

	local swayX = (-g.sway * weight * move * ground + shift * idle.shift * still) * L
	local turnAmount = anim.turnStep * (1 - move)
	local feet = {}
	local need = 0
	for i = 1, 2 do
		local u = (p + (i - 1) * 0.5) % 1
		local along, lift = Gait.foot(u, g)
		local turnLift = max(0, sin(TAU * u)) * 0.16 * turnAmount
		local f = {
			forward = along * half * dirF * move,
			lateral = along * half * dirS * move + (i == 1 and -0.04 or 0.04) * L * still,
			raise = m.foot[i] * ground + (lift * g.lift * move + turnLift) * L,
			pitch = (along * 0.22 - lift * 0.3) * move,
		}
		feet[i] = f
		-- насколько опустить таз, чтобы нога дотянулась до земли
		local lat = f.lateral - swayX
		local reach = sqrt(max((0.975 * L) ^ 2 - f.forward * f.forward - lat * lat, 0.3 * L * L))
		-- опорная нога важна полностью, переносимая — только рядом с касанием и отрывом
		local away = u < g.duty and 0 or min(u - g.duty, 1 - u)
		need = max(need, (L - f.raise - reach) * (1 - smooth(away / 0.16)))
	end
	local style = (g.crouch + g.compress * max(0, beat) - g.flight * max(0, -beat)) * L * move
	local idleDrop = (0.012 + idle.breath * (1 - breath) * 0.5) * L * still
	local takeoffDip = anim.takeoff < air.takeoffTime and sin(anim.takeoff / air.takeoffTime * pi) * air.takeoffDip or 0
	local wanted = max(style + idleDrop, need * ground)
	anim.drop = approach(anim.drop, wanted, wanted > anim.drop and 45 or 14, dt)
	local drop = anim.drop + (max(crouch, -0.12) * config.Landing.dip + extraDrop) * L + slide * 0.52 * L

	local rootPose, rootGoal = anim.pose.Root, goal.Root
	rootPose[4], rootPose[5], rootPose[6] = swayX * ground, -drop * ground + (anim.rise * 0.1 - takeoffDip) * L * airborne, 0
	rootGoal[4], rootGoal[5] = rootPose[4], rootPose[5]

	local rx, ry, rz = rootPose[1], rootPose[2], rootPose[3]
	for i = 1, 2 do
		local side = i == 1 and -1 or 1
		local n = i == 1 and "L" or "R"
		local f = feet[i]
		local down = max(L - drop - f.raise, 0.45 * L)
		local lat = f.lateral - swayX
		local roll = math.atan2(lat, down)
		local hipWorld, knee = Gait.solve(rig, f.forward, sqrt(down * down + lat * lat))
		if rig.isR6 then
			hipWorld, knee = math.asin(math.clamp(f.forward / L, -0.9, 0.9)), 0
		end
		local ankle = -(hipWorld + knee) + f.pitch + m.slope * ground

		-- в воздухе: толчок, группировка, подготовка к земле
		local up, apex, fall = max(0, anim.rise), 1 - abs(anim.rise), max(0, -anim.rise)
		local lead = i == 1 and 1 or 0
		local kick = sin(anim.time * 9 + i * pi) * fall * (1 - anim.prep)
		local airHip = up * (0.55 * lead - 0.15) + apex * air.tuck * (0.45 + 0.4 * lead) + fall * 0.3 + kick * 0.16
		local airKnee = -(up * 0.8 * lead + 0.15 + apex * air.tuck * 1.5 + fall * 0.55)
		airHip = lerp(airHip, 0.28 + 0.12 * lead, anim.prep)
		airKnee = lerp(airKnee, -0.5, anim.prep)

		local hip = lerp(hipWorld - rx, airHip, airborne)
		knee = lerp(knee, airKnee, airborne)
		ankle = lerp(ankle, -0.3 * up + 0.15 * fall, airborne)
		local spread = lerp(roll - rz, side * 0.08, airborne)
		if slide > 0.01 then
			-- подкат: левая нога вперёд, правая поджата
			hip = lerp(hip, (i == 1 and 1.5 or 0.75) - rx, slide)
			knee = lerp(knee, i == 1 and -0.2 or -1.9, slide)
			ankle = lerp(ankle, i == 1 and -0.3 or 0.4, slide)
		end
		set(anim.pose[n .. "Hip"], hip, -ry, spread)
		set(anim.pose[n .. "Knee"], knee, 0, 0)
		set(anim.pose[n .. "Ankle"], ankle, 0, -spread * 0.6)
	end
end

function Animator.apply(anim, rig, skipArm)
	local fade = anim.fade
	if fade < 0.01 then return end
	for _, entry in ipairs(rig.joints) do
		local name = entry.name
		if not (skipArm and (name == "RShoulder" or name == "RElbow" or name == "RWrist")) then
			local v = anim.pose[name]
			local rx = v[1]
			if name == "Root" and anim.flipping then
				rx = rx - TAU * smooth(anim.flip)
			end
			local offset = name == "Root" and CFrame.new(v[4], v[5], v[6]) or CFrame.new()
			local joint = entry.joint
			-- гасим повороты C0 из скриптов предметов: поза всегда считается от исходной
			local now = entry.c0
			if joint:IsA("Motor6D") then now = joint.C0
			elseif joint.Attachment0 then now = joint.Attachment0.CFrame end
			local transform = now:Inverse() * CFrame.new(entry.c0.Position) * offset
				* CFrame.fromEulerAnglesYXZ(rx, v[2], v[3]) * entry.rest
			if fade > 0.99 then
				joint.Transform = transform
			else
				joint.Transform = joint.Transform:Lerp(transform, fade)
			end
		end
	end
end

return Animator
end)()

local MOD_Movement = (function()
-- Movement Happy Habitat: инерция, спринт, шаг, двойной «листочный» прыжок, подкат,
-- прощающий прыжок с края и плавный угол обзора.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local Movement = {}
local BIND = "HappyMovement"
local States = Enum.HumanoidStateType

local function leafPuff(position)
	local holder = Instance.new("Part")
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(position)
	holder.Anchored = true
	holder.Transparency = 1
	holder.CanCollide = false
	holder.CanTouch = false
	holder.CanQuery = false
	holder.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(150, 214, 86), Color3.fromRGB(255, 244, 190))
	e.Size = NumberSequence.new(0.45, 0)
	e.Lifetime = NumberRange.new(0.35, 0.7)
	e.Speed = NumberRange.new(5, 11)
	e.SpreadAngle = Vector2.new(180, 20)
	e.Drag = 4
	e.Acceleration = Vector3.new(0, -12, 0)
	e.RotSpeed = NumberRange.new(-180, 180)
	e.Rate = 0
	e.Parent = holder
	e:Emit(18)
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/action_jump.mp3"
	sound.PlaybackSpeed = 1.45
	sound.Volume = 0.45
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 1.5)
end

function Movement.start(config)
	local c = config.Movement
	local state = { slide = 0, flip = false }
	if not c.Enabled then return state, function() end end
	local player = Players.LocalPlayer

	local controls
	pcall(function()
		local module = player:WaitForChild("PlayerScripts", 5):WaitForChild("PlayerModule", 5)
		controls = require(module):GetControls()
	end)

	local velocity = Vector3.new()
	local sprint, walk, sliding, slideEnd, slideReady = false, false, false, 0, 0
	local humanoid, root, baseSpeed, written
	local usedDouble, groundTime, jumpAsked = false, 0, 0
	local baseFov

	-- липкая лужа отключает прыжок: тогда скорость не трогаем
	local function free()
		return humanoid and humanoid.Health > 0 and not humanoid.Sit
			and humanoid:GetStateEnabled(States.Jumping)
	end

	local function airborne()
		local s = humanoid:GetState()
		return s == States.Freefall or s == States.Jumping
	end

	local connection = UserInputService.JumpRequest:Connect(function()
		if not (root and free()) then return end
		local now = os.clock()
		if now - jumpAsked < 0.2 then
			jumpAsked = now
			return
		end
		jumpAsked = now
		if not airborne() then return end
		local v = root.AssemblyLinearVelocity
		if now - groundTime < c.CoyoteTime and v.Y <= 2 then
			humanoid:ChangeState(States.Jumping)
		elseif c.DoubleJump and not usedDouble then
			usedDouble = true
			root.AssemblyLinearVelocity = Vector3.new(v.X, c.DoubleJumpSpeed, v.Z)
			state.flip = true
			leafPuff(root.Position - Vector3.new(0, 2.6, 0))
		end
	end)

	local function startSlide()
		local now = os.clock()
		if sliding or now < slideReady or not (root and free()) or airborne() then return end
		if humanoid.MoveDirection.Magnitude < 0.5 or humanoid.WalkSpeed < 14 then return end
		sliding, slideEnd, slideReady = true, now + c.SlideTime, now + c.SlideCooldown
		leafPuff(root.Position - Vector3.new(0, 2.6, 0))
	end

	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Input.Value + 1, function(dt)
		local character = player.Character
		local current = character and character:FindFirstChildOfClass("Humanoid")
		if current ~= humanoid then
			humanoid, written, velocity, sliding = current, nil, Vector3.new(), false
			baseSpeed = current and current.WalkSpeed
		end
		root = character and character:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root) or humanoid.Health <= 0 then return end
		local now = os.clock()
		if not airborne() then
			groundTime, usedDouble = now, false
		end
		if sliding and (now > slideEnd or airborne() or not free()) then sliding = false end
		state.slide = state.slide + ((sliding and 1 or 0) - state.slide) * math.min(1, dt * 14)

		if free() then
			local target = baseSpeed
			if sliding then target = c.SlideSpeed
			elseif walk then target = c.WalkSpeed
			elseif sprint then target = c.SprintSpeed end
			local rate = (sliding and 120 or c.SpeedChangeRate) * dt
			local speed = humanoid.WalkSpeed
			local nextSpeed = speed + math.clamp(target - speed, -rate, rate)
			if math.abs(nextSpeed - speed) > 0.001 then
				humanoid.WalkSpeed = nextSpeed
				written = true
			end
		end

		-- угол обзора растёт вместе со скоростью
		local camera = workspace.CurrentCamera
		if not camera then return end
		baseFov = baseFov or camera.FieldOfView
		local flat = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		local boost = math.clamp((flat.Magnitude - 17) / 10, 0, 1) * c.FovBoost
		camera.FieldOfView = camera.FieldOfView + (baseFov + boost - camera.FieldOfView) * math.min(1, dt * 6)

		if humanoid.Sit or not controls then return end
		local input = controls:GetMoveVector()
		if input.Magnitude > 1 then input = input.Unit end
		local look = camera.CFrame.LookVector
		local wanted = CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0):VectorToWorldSpace(input)
		if sliding and velocity.Magnitude > 0.1 then
			wanted = velocity.Unit
		elseif input.Magnitude < 0.01 and velocity.Magnitude < 0.02 then
			velocity = Vector3.new() -- не мешаем тапу по земле и MoveTo
			return
		end
		local rate = wanted.Magnitude >= velocity.Magnitude and c.Acceleration or c.Deceleration
		if wanted:Dot(velocity) < 0 then rate = c.Deceleration * c.TurnBoost end
		local difference = wanted - velocity
		local limit = rate * dt
		if difference.Magnitude > limit then difference = difference.Unit * limit end
		velocity = velocity + difference
		humanoid:Move(velocity, false)
	end)

	local function bind(name, title, fn, touch, ...)
		ContextActionService:BindAction(name, function(_, s, input)
			fn(s, input)
			return Enum.ContextActionResult.Pass
		end, touch, ...)
		if touch then ContextActionService:SetTitle(name, title) end
	end
	bind("HappySprint", "Бег", function(s, input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if s == Enum.UserInputState.Begin then sprint = not sprint end
		else
			sprint = s == Enum.UserInputState.Begin
		end
	end, true, Enum.KeyCode.LeftShift)
	bind("HappySlide", "Подкат", function(s)
		if s == Enum.UserInputState.Begin then startSlide() end
	end, true, Enum.KeyCode.LeftControl)
	bind("HappyWalk", "Шаг", function(s)
		if s == Enum.UserInputState.Begin then walk = not walk end
	end, false, Enum.KeyCode.C)

	return state, function()
		RunService:UnbindFromRenderStep(BIND)
		connection:Disconnect()
		for _, name in ipairs({ "HappySprint", "HappySlide", "HappyWalk" }) do
			ContextActionService:UnbindAction(name)
		end
		if humanoid and written and baseSpeed and free() then humanoid.WalkSpeed = baseSpeed end
		if baseFov and workspace.CurrentCamera then workspace.CurrentCamera.FieldOfView = baseFov end
	end
end

return Movement
end)()

-- HappyClient: связывает модули, обновляет всех персонажей одним циклом.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = MOD_Config
local Rig = MOD_Rig
local Tracker = MOD_Tracker
local Animator = MOD_Animator
local Items = MOD_Items
local Movement = MOD_Movement

local player = Players.LocalPlayer
local records, connections = {}, {}
local moveState, stopMovement

local function makeDust(rig)
	if not Config.Performance.Dust then return end
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, -rig.groundOffset, 0)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.25, 0.5)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(80, 80)
	e.Size = NumberSequence.new(0.45, 1.2)
	e.Transparency = NumberSequence.new(0.5, 1)
	e.Color = ColorSequence.new(Color3.fromRGB(255, 246, 228))
	e.Parent = attachment
	attachment.Parent = rig.root
	return attachment, e
end

local function dropRig(record)
	record.token = (record.token or 0) + 1
	if record.dustAttachment then record.dustAttachment:Destroy() end
	if record.rig then Rig.reset(record.rig) end
	if record.items then Items.destroy(record.items) end
	record.dustAttachment, record.dust, record.rig, record.tracker, record.anim, record.items = nil, nil, nil, nil, nil, nil
end

local function addCharacter(owner, record, character)
	dropRig(record)
	local token = record.token
	task.spawn(function()
		local deadline = os.clock() + 15
		while record.token == token and os.clock() < deadline do
			local rig = Rig.build(character)
			if rig then
				record.rig = rig
				record.tracker = Tracker.new(rig, owner == player)
				record.anim = Animator.new(math.random() * 10)
				record.items = Items.new(owner)
				local items = record.items
				record.tracker.overlay = function(goal, run)
					return Items.apply(items, goal, run, os.clock())
				end
				record.dustAttachment, record.dust = makeDust(rig)
				return
			end
			task.wait(0.2)
		end
	end)
end

local function addPlayer(owner)
	if records[owner] or (owner ~= player and not Config.Performance.AnimateOthers) then return end
	local record = {}
	records[owner] = record
	record.connections = {
		owner.CharacterAdded:Connect(function(character) addCharacter(owner, record, character) end),
		owner.CharacterRemoving:Connect(function() dropRig(record) end),
	}
	if owner.Character then addCharacter(owner, record, owner.Character) end
end

local function removePlayer(owner)
	local record = records[owner]
	if not record then return end
	for _, c in ipairs(record.connections) do c:Disconnect() end
	dropRig(record)
	records[owner] = nil
end

table.insert(connections, Players.PlayerAdded:Connect(addPlayer))
table.insert(connections, Players.PlayerRemoving:Connect(removePlayer))
for _, other in ipairs(Players:GetPlayers()) do addPlayer(other) end

-- чужие «боевые» анимации (эмоции, удары) имеют приоритет над нашими
local function busy(record)
	local animator = record.rig.humanoid:FindFirstChildOfClass("Animator")
	if not animator then return false end
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		local priority = track.Priority
		if priority == Enum.AnimationPriority.Action or priority == Enum.AnimationPriority.Action2
			or priority == Enum.AnimationPriority.Action3 or priority == Enum.AnimationPriority.Action4 then
			return true
		end
	end
	return false
end

-- взгляд на питомца, если стоим рядом с ним
local function petLook(rig, tracker)
	tracker.look = nil
	local pet = workspace:FindFirstChild("BloopPet")
	local part = pet and pet.PrimaryPart
	if not part or tracker.speed > 0.5 then return end
	local p = rig.root.CFrame:PointToObjectSpace(part.Position)
	local flat = math.sqrt(p.X * p.X + p.Z * p.Z)
	if flat > 11 or p.Z > 1 then return end
	tracker.look = { math.clamp(math.atan2(-p.X, -p.Z), -1, 1), math.clamp(math.atan2(p.Y - 1.5, flat), -0.6, 0.3) }
end

local frame = 0
table.insert(connections, RunService.PreSimulation:Connect(function(dt)
	frame = frame + 1
	dt = math.min(dt, 0.1)
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position
	local perf = Config.Performance
	local index, pending = 0, {}
	for owner, record in pairs(records) do
		index = index + 1
		local rig = record.rig
		if rig and rig.root.Parent then
			local mine = owner == player
			local distance = (mine or not eye) and 0 or (rig.root.Position - eye).Magnitude
			if distance <= perf.Far then
				local every = distance <= perf.Near and 1 or perf.FarEvery
				record.pending = (record.pending or 0) + dt
				Items.watch(record.items, rig.character, mine and gethui and gethui() or nil)
				local skipArm, takeover = Items.flags(record.items)
				if (frame + index) % every == 0 then
					local step = math.min(record.pending, 0.1)
					record.pending = 0
					local tracker = record.tracker
					Tracker.update(tracker, step, Config, every == 1)
					if (frame + index) % 12 < every then record.busy = busy(record) end
					if record.busy or takeover then tracker.release = true end
					if mine and moveState then
						tracker.slide = moveState.slide
						tracker.doubleJump = moveState.flip
						moveState.flip = false
						petLook(rig, tracker)
					end
					Animator.update(record.anim, tracker, step, Config)
					if record.dust and every == 1 then
						if record.anim.stepped then record.dust:Emit(3) end
						if record.anim.impact > 0 then record.dust:Emit(math.floor(6 + record.anim.impact * 16)) end
						if mine and moveState and moveState.slide > 0.5 then record.dust:Emit(1) end
					end
				end
				if not takeover then
					table.insert(pending, { record.anim, rig, skipArm })
				end
			end
		end
	end
	-- записываем позу после всех остальных обработчиков кадра
	task.defer(function()
		for _, item in ipairs(pending) do
			if item[2].root.Parent then Animator.apply(item[1], item[2], item[3]) end
		end
	end)
end))

moveState, stopMovement = Movement.start(Config)

local function stop()
	if stopMovement then stopMovement() end
	for _, c in ipairs(connections) do c:Disconnect() end
	table.clear(connections)
	for owner in pairs(records) do removePlayer(owner) end
end
env.HappyAnimStop = stop
print("[HappyMovement] запущено")
