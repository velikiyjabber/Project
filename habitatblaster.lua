--!nocheck
-- Habitat Blaster v6: модель, 3 сиропа, свой хотбар, бак 1L и перезарядка (клиент, R6/R15, ПК и мобильные)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()

local TOOL_NAME = "Habitat Blaster"
local PROP_NAME = "HabitatBlaster_WorldProp"
local HELD_NAME = "HabitatBlaster_Held"
local FX_NAME = "HabitatBlaster_FX"
local GUI_NAME = "HabitatBlaster_SyrupGui"
local BAR_NAME = "HabitatBlaster_Hotbar"
local SHARED_BAR = "HabitatHotbar" -- хотбар скрипта Windy Cannon

local SCALE = 0.85
local DETAIL = UserInputService.TouchEnabled and 0.85 or 1 -- плавность колец: меньше = быстрее
local ANIM_STEP = 1 / 30
local PROP_ANIMATE = true
local COOLDOWN = 0.35
local SPEED = 95
local GRAVITY = Vector3.new(0, -35, 0)
local MAX_DROPS = 50
local MAX_SPLATS = 7

-- бак (в миллилитрах, чтобы не было ошибок округления)
local TANK = 1000 -- 1L
local SHOT_COST = 200 -- 0.2L = 5 выстрелов
local RELOAD_TIME = 2.3

local rgb = Color3.fromRGB
local v = Vector3.new

local env = (getgenv and getgenv()) or _G
if env.HabitatBlasterCleanup then
	pcall(env.HabitatBlasterCleanup)
end
for _, obj in ipairs(workspace:GetChildren()) do
	if obj.Name == PROP_NAME or obj.Name == HELD_NAME or obj.Name == FX_NAME then
		obj:Destroy()
	end
end
local function removeTools(container)
	if not container then
		return
	end
	for _, obj in ipairs(container:GetChildren()) do
		if obj.Name == TOOL_NAME then
			obj:Destroy()
		end
	end
end
removeTools(player:FindFirstChildOfClass("Backpack"))
removeTools(player.Character)

---------------------------------------------------------------- ИКОНКИ
-- В Roblox Studio можно загрузить PNG и вписать сюда "rbxassetid://НОМЕР".
local ICON_IDS = { raspberry = "", banana = "", grape = "" }

---------------------------------------------------------------- СИРОПЫ
local FLAVORS = {
	{
		key = "raspberry", name = "Raspberry", note = "Sweet & tart",
		body = rgb(236, 92, 128), dark = rgb(194, 58, 98), deep = rgb(96, 26, 52),
		gel = rgb(204, 20, 88), top = rgb(232, 62, 120), bright = rgb(240, 62, 132),
		gelDeep = rgb(196, 24, 92), soft = rgb(255, 168, 204), white = rgb(255, 238, 246),
		badge = rgb(255, 226, 230), bubble = rgb(255, 196, 220), petal = rgb(255, 218, 222),
		center = rgb(248, 138, 130), glass = rgb(240, 228, 255), rim = rgb(226, 196, 236),
	},
	{
		key = "banana", name = "Banana", note = "Smooth & sunny",
		body = rgb(250, 202, 58), dark = rgb(212, 156, 28), deep = rgb(112, 74, 16),
		gel = rgb(246, 196, 24), top = rgb(255, 226, 92), bright = rgb(255, 216, 48),
		gelDeep = rgb(226, 164, 18), soft = rgb(255, 238, 154), white = rgb(255, 252, 228),
		badge = rgb(255, 248, 214), bubble = rgb(255, 244, 178), petal = rgb(255, 242, 196),
		center = rgb(244, 172, 44), glass = rgb(255, 248, 224), rim = rgb(244, 222, 164),
	},
	{
		key = "grape", name = "Grape", note = "Juicy & rich",
		body = rgb(150, 92, 214), dark = rgb(110, 60, 170), deep = rgb(46, 22, 82),
		gel = rgb(112, 38, 168), top = rgb(154, 76, 210), bright = rgb(150, 66, 214),
		gelDeep = rgb(88, 28, 138), soft = rgb(204, 168, 250), white = rgb(244, 236, 255),
		badge = rgb(234, 222, 255), bubble = rgb(216, 192, 255), petal = rgb(228, 212, 255),
		center = rgb(172, 112, 222), glass = rgb(232, 228, 255), rim = rgb(200, 188, 244),
	},
}
local flavor = FLAVORS[env.HabitatBlasterFlavor or 1] or FLAVORS[1]

---------------------------------------------------------------- МОДЕЛЬ
local WOOD, WOOD_DARK, WOOD_LIGHT = rgb(146, 86, 68), rgb(112, 62, 52), rgb(168, 104, 82)
local CREAM = rgb(248, 234, 216)
local LEAF, LEAF_SHADE, VEIN = rgb(138, 202, 72), rgb(122, 186, 64), rgb(188, 228, 112)
local GOLD, GOLD_DARK = rgb(236, 190, 104), rgb(176, 128, 62)

local function buildHabitatBlaster(isTool)
	local container = Instance.new("Model")
	container.Name = isTool and HELD_NAME or PROP_NAME

	local handle = nil
	local tinted = {}

	local function setup(p, size, cf, color, material, transparency)
		p.Size = size * SCALE
		p.CFrame = cf - cf.Position + cf.Position * SCALE
		if type(color) == "string" then
			table.insert(tinted, { p, color })
			p.Color = flavor[color]
		else
			p.Color = color
		end
		p.Material = material or Enum.Material.SmoothPlastic
		p.Transparency = transparency or 0
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.Anchored = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		local weld
		if handle then
			weld = Instance.new("Weld")
			weld.Part0 = handle
			weld.Part1 = p
			weld.C0 = handle.CFrame:ToObjectSpace(p.CFrame)
			weld.Parent = p
		end
		p.Parent = container
		return p, weld
	end

	local function ellipsoid(size, cf, color, material, transparency)
		local p = Instance.new("Part")
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return setup(p, size, cf, color, material, transparency)
	end

	local function ball(pos, d, color)
		return ellipsoid(v(d, d, d), CFrame.new(pos), color)
	end

	local function cylinder(a, b, d, color, material, transparency)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
		return setup(p, v((b - a).Magnitude, d, d), cf, color, material, transparency)
	end

	local function tube(points, d, color, caps)
		local count = #points
		local bend = {}
		for i = 2, count - 1 do
			local a, b = (points[i] - points[i - 1]).Unit, (points[i + 1] - points[i]).Unit
			bend[i] = math.acos(math.clamp(a:Dot(b), -1, 1))
		end
		for i = 1, count - 1 do
			local a, b = points[i], points[i + 1]
			local dir = (b - a).Unit
			local before, after = bend[i] or 0, bend[i + 1] or 0
			local startExtra = before < 0.65 and d * 0.5 * math.tan(before / 2) or 0
			local endExtra = after < 0.65 and d * 0.5 * math.tan(after / 2) or 0
			cylinder(a - dir * startExtra, b + dir * endExtra, d, color)
			if i > 1 and before >= 0.65 then
				ball(a, d, color)
			end
		end
		if caps then
			ball(points[1], d, color)
			ball(points[count], d, color)
		end
	end

	local function torus(center, axis, radius, thick, color, steps)
		local a = axis.Unit
		local helper = math.abs(a.Y) > 0.9 and v(1, 0, 0) or v(0, 1, 0)
		local x = a:Cross(helper).Unit
		local y = a:Cross(x)
		steps = math.max(12, math.floor((steps or 28) * DETAIL * (radius > 0.45 and 0.75 or 0.6)))
		local turn = math.pi * 2 / steps
		local length = 2 * radius * math.tan(turn / 2) + thick * math.tan(turn / 2)
		for i = 0, steps - 1 do
			local t = i * turn
			local position = center + x * (math.cos(t) * radius) + y * (math.sin(t) * radius)
			local tangent = y * math.cos(t) - x * math.sin(t)
			cylinder(position - tangent * (length / 2), position + tangent * (length / 2), thick, color)
		end
	end

	local function lathe(origin, axis, profile, color)
		for i = 1, #profile - 1 do
			local s1, d1 = profile[i][1], profile[i][2]
			local s2, d2 = profile[i + 1][1], profile[i + 1][2]
			local n = math.max(1, math.ceil(math.abs(d2 - d1) / 0.05))
			for k = 0, n - 1 do
				local u1, u2 = k / n, (k + 1) / n
				cylinder(origin + axis * (s1 + (s2 - s1) * u1), origin + axis * (s1 + (s2 - s1) * u2),
					d1 + (d2 - d1) * (u1 + u2) / 2, color)
			end
		end
	end

	local function bezier(p0, p1, p2, p3, steps)
		local list = {}
		for i = 0, steps do
			local t = i / steps
			local m = 1 - t
			table.insert(list, p0 * (m * m * m) + p1 * (3 * m * m * t) + p2 * (3 * m * t * t) + p3 * (t * t * t))
		end
		return list
	end

	local function triangle(a, b, c, color)
		local ab, ac, bc = b - a, c - a, c - b
		if ab:Cross(ac).Magnitude < 0.0008 then
			return
		end
		local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
		if abd > acd and abd > bcd then
			c, a = a, c
		elseif acd > bcd and acd > abd then
			a, b = b, a
		end
		ab, ac, bc = b - a, c - a, c - b
		local right = ac:Cross(ab).Unit
		local up = bc:Cross(right).Unit
		local back = bc.Unit
		local h = math.abs(ab:Dot(up))
		local function wedge(depth, cf)
			if depth > 0.01 then
				setup(Instance.new("WedgePart"), v(0.05, h, depth), cf, color)
			end
		end
		wedge(math.abs(ab:Dot(back)), CFrame.fromMatrix((a + b) / 2, right, up, back))
		wedge(math.abs(ac:Dot(back)), CFrame.fromMatrix((a + c) / 2, -right, up, -back))
	end

	local function leaf(base, direction, normal, length, width, curl)
		local y = direction.Unit
		local z = (normal - y * normal:Dot(y)).Unit
		local x = y:Cross(z)
		local N = 5
		local left, right, mid = {}, {}, {}
		for i = 0, N do
			local t = i / N
			local w = width / 2 * math.max(0, math.sin((0.08 + 0.92 * t) * math.pi)) ^ 0.8
			local c = base + y * (length * t) + z * (curl * math.sin(t * math.pi))
			left[i] = c - x * w
			right[i] = c + x * w
			mid[i] = c + z * (0.11 * math.sin((0.1 + 0.9 * t) * math.pi))
		end
		for i = 0, N - 1 do
			triangle(left[i], mid[i], mid[i + 1], LEAF)
			triangle(left[i], mid[i + 1], left[i + 1], LEAF)
			triangle(mid[i], right[i], right[i + 1], LEAF_SHADE)
			triangle(mid[i], right[i + 1], mid[i + 1], LEAF_SHADE)
		end
		tube({ mid[0] + z * 0.02, mid[2] + z * 0.025, mid[4] + z * 0.02 }, 0.035, VEIN, true)
	end

	local root = Instance.new("Part")
	setup(root, v(0.2, 0.2, 0.2), CFrame.new(), WOOD, nil, 1)
	handle = root
	root.Anchored = true

	local function group(build)
		local before = #container:GetChildren()
		build()
		local list, all = {}, container:GetChildren()
		for i = before + 1, #all do
			local w = all[i]:FindFirstChildOfClass("Weld")
			if w then
				table.insert(list, { weld = w, base = w.C0 })
			end
		end
		return list
	end

	local AY = 0.98
	local forward = v(0, 0, -1)
	local up = v(0, 1, 0)
	local function axis(z)
		return v(0, AY, z < -0.5 and z - 0.18 or z)
	end

	-- рукоять
	local top, bottom = v(0, 0.6, -0.08), v(0, -0.58, 0.42)
	local down = (bottom - top).Unit
	cylinder(top, top + down * 1.28, 0.6, WOOD)
	ellipsoid(v(0.76, 0.6, 0.76), CFrame.new(top + down * 0.06), WOOD)
	ellipsoid(v(0.7, 0.72, 0.7), CFrame.new(top + down * 1.12), WOOD)
	lathe(bottom, down, { { -0.02, 0.74 }, { 0.02, 0.82 }, { 0.22, 0.84 }, { 0.27, 0.74 } }, CREAM)
	torus(bottom + down * 0.02, down, 0.34, 0.14, CREAM, 26)
	torus(bottom + down * 0.22, down, 0.34, 0.14, CREAM, 26)

	-- скоба и курок
	tube(bezier(v(0, 0.55, -1.02), v(0, 0.1, -1.12), v(0, -0.18, -0.72), v(0, -0.1, 0.1), 12), 0.23, WOOD, true)
	local trigger = group(function()
		tube(bezier(v(0, 0.55, -0.5), v(0, 0.34, -0.4), v(0, 0.2, -0.44), v(0, 0.1, -0.62), 6), 0.23, "body", true)
	end)

	-- корпус
	lathe(axis(0), forward, { { -0.62, 0.9 }, { -0.45, 1.12 }, { -0.05, 1.2 }, { 0.15, 1.1 } }, WOOD)
	torus(axis(0.6), forward, 0.41, 0.17, WOOD, 30)
	torus(v(0, AY - 0.02, 0.0), v(0, 0.34, -1), 0.54, 0.19, WOOD, 36)
	tube(bezier(v(0, 0.48, 0.35), v(0, 0.36, -0.2), v(0, 0.36, -0.7), v(0, 0.52, -1.12), 8), 0.4, WOOD, true)

	-- задний баллон
	local rearStart = v(0, 0.98, 0.5)
	local rearDir = v(0, -0.2, 1).Unit
	lathe(rearStart, rearDir, { { 0, 0.86 }, { 0.14, 0.86 } }, WOOD_DARK)
	lathe(rearStart, rearDir, { { 0.14, 0.9 }, { 0.54, 0.9 } }, CREAM)
	torus(rearStart + rearDir * 0.17, rearDir, 0.4, 0.11, CREAM, 30)
	torus(rearStart + rearDir * 0.51, rearDir, 0.4, 0.11, CREAM, 30)
	lathe(rearStart, rearDir, { { 0.54, 0.92 }, { 0.82, 0.9 }, { 0.9, 0.7 } }, WOOD)
	torus(rearStart + rearDir * 0.78, rearDir, 0.36, 0.2, WOOD, 30)

	-- ствол
	cylinder(axis(0.05), axis(-1.6), 1.0, CREAM)
	ellipsoid(v(1.17, 1.17, 1.3), CFrame.new(axis(-0.34)), CREAM)
	ellipsoid(v(1.1, 1.1, 0.95), CFrame.new(axis(-1.26)), CREAM)
	ellipsoid(v(1.38, 1.38, 0.92), CFrame.new(axis(-1.53)), CREAM)

	-- раструб
	lathe(axis(0), forward, { { 1.76, 1.4 }, { 1.82, 1.5 }, { 2.16, 1.5 } }, "body")
	torus(axis(-1.68), forward, 0.66, 0.2, "body", 40)
	torus(axis(-2.06), forward, 0.55, 0.4, "body", 40)
	for i = 0, 5 do
		local t = i / 6 * math.pi * 2 + 0.5
		local o = v(math.cos(t), math.sin(t), 0)
		tube({ axis(-1.78) + o * 0.755, axis(-2.06) + o * 0.752, axis(-2.2) + o * 0.66, axis(-2.262) + o * 0.55,
			axis(-2.2) + o * 0.43 }, 0.045, "dark")
	end
	cylinder(axis(-1.95), axis(-2.02), 0.86, "dark")
	torus(axis(-2.07), forward, 0.36, 0.09, "dark", 30)
	cylinder(axis(-2.015), axis(-2.035), 0.58, "deep")

	-- значки и листья
	for _, side in ipairs({ 1, -1 }) do
		local points = {}
		for i = 0, 14 do
			local t = i / 14 * math.pi * 2
			local y = math.sin(t) * 0.145 + (math.sin(t) >= 0 and 0.14 or -0.14)
			table.insert(points, v(side * (0.715 - y * y * 0.1), AY + y - 0.02, -1.2 + math.cos(t) * 0.145))
		end
		tube(points, 0.12, "body", true)
		tube({ v(side * 0.645, AY + 0.11, -1.2), v(side * 0.645, AY - 0.15, -1.2) }, 0.2, "badge", true)
		leaf(v(side * 0.63, AY - 0.14, -0.02), v(0, 0.3, -1), v(side, 0.05, 0), 0.82, 0.52, 0.02)
	end

	-- седло колбы и передняя петля
	lathe(v(0, 1.34, 0.05), up, { { 0, 0.86 }, { 0.14, 0.94 }, { 0.26, 1.16 } }, WOOD)
	torus(v(0, 1.6, 0.05), up, 0.54, 0.16, WOOD, 36)
	torus(v(0, 1.69, 0.05), up, 0.56, 0.09, "body", 36)
	for _, side in ipairs({ 1, -1 }) do
		tube(bezier(v(side * 0.56, AY + 0.08, -0.22), v(side * 0.68, 1.75, -0.36), v(side * 0.46, 2.04, -0.72),
			v(0, 2.04, -0.74), 10), 0.27, WOOD, true)
	end

	-- колба с сиропом (слои запоминаются: по ним виден уровень)
	local G = v(0, 2.27, 0.05)
	local RX, RY = 0.75, 0.68
	local bottomY, level = -0.6, 0.13
	local slices = {}
	for i = 0, 10 do
		local y1 = bottomY + (level - bottomY) * i / 11
		local y2 = bottomY + (level - bottomY) * (i + 1) / 11
		local m = (y1 + y2) / 2
		slices[i + 1] = cylinder(G + v(0, y1, 0), G + v(0, y2, 0), 2 * RX * math.sqrt(1 - (m / RY) ^ 2), "gel")
	end
	local surfaceD = 2 * RX * math.sqrt(1 - (level / RY) ^ 2) - 0.03
	local liquid, liquidWeld = cylinder(G + v(0, level, 0), G + v(0, level + 0.035, 0), surfaceD, "top")

	for _, side in ipairs({ 1, -1 }) do
		local center = G + v(side * 0.79, -0.08, -0.1)
		local face = CFrame.lookAt(center, center + v(side, 0, -0.12))
		for k = 0, 4 do
			local petal = face * CFrame.Angles(0, 0, math.rad(k * 72)) * CFrame.new(0, 0.18, k * 0.002)
			ellipsoid(v(0.28, 0.3, 0.07), petal, "petal")
		end
		ellipsoid(v(0.2, 0.2, 0.1), face * CFrame.new(0, 0, -0.04), "center")
	end

	local glass = ellipsoid(v(RX * 2 + 0.14, RY * 2 + 0.12, RX * 2 + 0.14), CFrame.new(G), "glass", nil, 0.72)
	glass.Reflectance = 0.12
	torus(G + v(0, -0.45, 0), up, 0.6, 0.045, "rim", 36)
	for _, side in ipairs({ 1, -1 }) do
		local arc = {}
		for i = 0, 4 do
			local a = math.rad(38 + i * 9)
			table.insert(arc, G + v(side * 0.561, math.sin(a) * 0.69, -math.cos(a) * 0.574))
		end
		tube(arc, 0.05, rgb(255, 255, 255), true)
		ball(G + v(side * 0.62, 0.3, -0.52), 0.085, rgb(255, 255, 255))
	end

	-- крышка
	local capUp = v(0, 1, 0.16).Unit
	local neck = G + v(0, 0.66, 0.05)
	torus(neck, capUp, 0.34, 0.11, rgb(236, 226, 250), 30)
	lathe(neck, capUp, { { 0.02, 0.86 }, { 0.06, 0.94 }, { 0.26, 0.92 } }, WOOD)
	torus(neck + capUp * 0.08, capUp, 0.42, 0.12, WOOD, 34)
	torus(neck + capUp * 0.24, capUp, 0.41, 0.12, WOOD_LIGHT, 34)
	local sprout = neck + capUp * 0.3 + v(0, 0, 0.14)
	cylinder(neck + capUp * 0.25, sprout, 0.09, LEAF_SHADE)
	leaf(sprout, v(-0.1, 0.85, -0.75), v(1, 0.25, 0.1), 0.72, 0.48, 0.05)
	leaf(sprout + v(0, -0.04, 0.1), v(0.1, 0.05, 1), v(1, 0.5, 0), 0.55, 0.38, 0.07)

	-- шланг
	local hose = bezier(G + v(0, -0.14, 0.72), v(0, 2.42, 1.75), v(0, 1.35, 1.82), v(0, 1.22, 0.86), 14)
	tube(hose, 0.29, "body", true)
	local inlet = (hose[2] - hose[1]).Unit
	lathe(hose[1] - inlet * 0.06, inlet, { { 0, 0.46 }, { 0.22, 0.44 } }, WOOD)
	torus(hose[1] + inlet * 0.16, inlet, 0.17, 0.1, WOOD, 22)
	local outlet = (hose[#hose] - hose[#hose - 1]).Unit
	cylinder(hose[#hose] - outlet * 0.16, hose[#hose] + outlet * 0.08, 0.42, WOOD)

	-- латунь, стежки, заклёпки, обмотка
	torus(axis(-0.62), forward, 0.515, 0.055, GOLD, 30)
	torus(rearStart + rearDir * 0.56, rearDir, 0.455, 0.05, GOLD, 26)
	torus(top + down * 1.02, down, 0.335, 0.05, GOLD, 20)
	torus(neck + capUp * 0.02, capUp, 0.455, 0.045, GOLD, 30)
	for i = 0, 11 do
		local t = i / 12 * math.pi * 2
		local o = v(math.cos(t), math.sin(t), 0)
		cylinder(axis(-0.72) + o * 0.508, axis(-0.83) + o * 0.508, 0.022, WOOD_LIGHT)
	end
	for i = 0, 5 do
		local t = (i + 0.5) / 6 * math.pi * 2 + 0.5
		local o = v(math.cos(t), math.sin(t), 0)
		ball(axis(-1.8) + o * 0.755, 0.085, CREAM)
		ball(axis(-1.8) + o * 0.795, 0.035, GOLD)
	end
	for i = 0, 3 do
		torus(top + down * (0.5 + i * 0.13), (down + v(0, 0, 0.16)).Unit, 0.296, 0.05, i % 2 == 0 and WOOD_DARK or WOOD_LIGHT, 18)
	end

	for _, side in ipairs({ 1, -1 }) do
		for _, spot in ipairs({ v(side * 0.585, AY - 0.2, 0.3), v(side * 0.37, 0.42, 0.02) }) do
			ball(spot, 0.14, GOLD)
			cylinder(spot + v(side * 0.068, -0.035, -0.035), spot + v(side * 0.068, 0.035, 0.035), 0.022, GOLD_DARK)
		end
		tube(bezier(v(side * 0.56, AY + 0.22, 0.04), v(side * 0.6, AY + 0.16, 0.18), v(side * 0.6, AY + 0.2, 0.32), v(side * 0.5, AY + 0.14, 0.52), 3), 0.028, WOOD_DARK)
		tube(bezier(v(side * 0.52, AY - 0.34, 0.1), v(side * 0.56, AY - 0.4, 0.22), v(side * 0.52, AY - 0.34, 0.36), v(side * 0.45, AY - 0.3, 0.5), 3), 0.028, WOOD_DARK)
	end

	-- манометр
	local dial = v(0.6, AY + 0.04, 0.24)
	cylinder(dial - v(0.06, 0, 0), dial + v(0.05, 0, 0), 0.4, GOLD)
	torus(dial + v(0.05, 0, 0), v(1, 0, 0), 0.18, 0.055, GOLD, 18)
	cylinder(dial + v(0.05, 0, 0), dial + v(0.065, 0, 0), 0.31, CREAM)
	for i = 0, 6 do
		local a = math.rad(-120 + i * 40)
		ball(dial + v(0.07, math.cos(a) * 0.11, math.sin(a) * 0.11), 0.025, i > 4 and "body" or WOOD_DARK)
	end
	local needle = group(function()
		tube({ dial + v(0.085, 0, 0), dial + v(0.085, 0.115, 0) }, 0.028, "dark", true)
	end)
	ball(dial + v(0.09, 0, 0), 0.055, WOOD_DARK)

	-- цветочек на петле
	local bud = CFrame.lookAt(v(-0.3, 2.14, -0.86), v(-0.95, 2.55, -1.8))
	for k = 0, 4 do
		ellipsoid(v(0.13, 0.17, 0.05), bud * CFrame.Angles(0, 0, math.rad(k * 72)) * CFrame.new(0, 0.1, 0), rgb(255, 250, 246))
	end
	ellipsoid(v(0.1, 0.1, 0.06), bud * CFrame.new(0, 0, -0.045), rgb(255, 196, 70))
	leaf(v(-0.34, 2.11, -0.8), v(-1, -0.25, 0.1), v(-0.2, 1, -0.6), 0.34, 0.2, 0.03)
	leaf(v(-0.26, 2.12, -0.8), v(0.8, 0.1, -0.5), v(0, 1, -0.4), 0.3, 0.18, 0.03)

	-- лоза на шланге
	local vine = {}
	for i = 2, #hose - 2 do
		local tangent = (hose[i + 1] - hose[i - 1]).Unit
		local x = v(1, 0, 0)
		local y = tangent:Cross(x).Unit
		for k = 0, 1 do
			local u = (i + k / 2) / #hose
			local c = hose[i]:Lerp(hose[i + 1], k / 2)
			local a = u * math.pi * 6
			table.insert(vine, c + x * (math.cos(a) * 0.165) + y * (math.sin(a) * 0.165))
		end
	end
	tube(vine, 0.04, LEAF_SHADE, true)
	leaf(vine[7], v(1, 0.5, 0.4), v(0.3, 0.2, 1), 0.24, 0.15, 0.02)
	leaf(vine[17], v(-1, 0.1, 0.5), v(-0.3, 0.4, 1), 0.22, 0.14, 0.02)

	-- подвеска-сердечко
	local pivot = v(0, 0.66, 1.05)
	local charm = group(function()
		tube({ pivot, v(0, 0.36, 1.1), v(0, 0.12, 1.11) }, 0.028, GOLD_DARK)
		ball(v(0, 0.2, 1.11), 0.07, GOLD)
		ball(v(-0.06, 0.06, 1.11), 0.15, "body")
		ball(v(0.06, 0.06, 1.11), 0.15, "body")
		ellipsoid(v(0.17, 0.17, 0.14), CFrame.new(0, -0.005, 1.11) * CFrame.Angles(0, 0, math.rad(45)), "body")
		ball(v(-0.075, 0.085, 1.045), 0.035, CREAM)
	end)

	-- пузырьки
	local bubbles = {}
	for _, side in ipairs({ 1, -1 }) do
		for i, info in ipairs({ { -0.5, 0.075 }, { 0.3, 0.05 }, { 0.75, 0.095 } }) do
			local a, d = info[1], info[2]
			local r = RX + 0.015
			local list = group(function()
				ball(G + v(side * math.cos(a) * r * 0.97, -0.3, math.sin(a) * r * 0.97), d, "bubble")
			end)
			list[1].phase = i * 0.31 + (side > 0 and 0 or 0.15)
			list[1].angle, list[1].side = a, side
			table.insert(bubbles, list[1])
		end
	end

	local drip, dripWeld = ellipsoid(v(0.13, 0.17, 0.13), CFrame.new(axis(-2.2) + v(0, -0.47, 0)), "gel", nil, 0.05)

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = axis(-2.36) * SCALE
	muzzle.Parent = handle

	container.PrimaryPart = handle
	return {
		root = container, handle = handle, muzzle = muzzle, tinted = tinted,
		liquid = liquid, liquidWeld = liquidWeld, liquidC0 = liquidWeld.C0, slices = slices,
		trigger = trigger,
		needle = needle, needlePivot = (dial + v(0.085, 0, 0)) * SCALE,
		charm = charm, charmPivot = pivot * SCALE,
		bubbles = bubbles, gelRadius = (RX + 0.015) * 0.97, gelRY = RY, globeLocal = G,
		drip = drip, dripSize = drip.Size, dripWeld = dripWeld, dripC0 = dripWeld.C0,
		globe = G * SCALE,
	}
end

local function paint(model)
	if not model then
		return
	end
	for _, entry in ipairs(model.tinted) do
		entry[1].Color = flavor[entry[2]]
	end
end

---------------------------------------------------------------- СОСТОЯНИЕ
local connections = {}
local tool, character, humanoid, hrp
local joints = {}
local held, prop, propAnchor
local equipped = false
local propDirty = true
local generation = 0
local lastShot = 0
local equipTime = 0
local aimPitch, aimDirection, aimUntil = 0, nil, 0
local savedAutoRotate = nil
local camKick, kicked = 0, false
local shots, drops, splats, anims = {}, {}, {}, {}
local ballPool, shotPool = {}, {}

local syrup = Instance.new("NumberValue") -- сколько мл в баке
syrup.Value = TANK
local reloadTween = nil
local reloadStart = 0
local ui = {} -- весь интерфейс

local fx = Instance.new("Folder")
fx.Name = FX_NAME
fx.Parent = workspace

---------------------------------------------------------------- СУСТАВЫ
local function findJoints()
	local found = {}
	local function add(key, partName, jointName)
		local part = character:WaitForChild(partName, 3)
		local joint = part and part:WaitForChild(jointName, 3)
		if not joint then
			return
		end
		local frame = joint:IsA("AnimationConstraint") and joint.Attachment0.CFrame or joint.C0
		found[key] = { joint = joint, rot = frame - frame.Position }
	end
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		add("shoulder", "RightUpperArm", "RightShoulder")
		add("elbow", "RightLowerArm", "RightElbow")
		add("wrist", "RightHand", "RightWrist")
		add("leftShoulder", "LeftUpperArm", "LeftShoulder")
	else
		add("shoulder", "Torso", "Right Shoulder")
		add("leftShoulder", "Torso", "Left Shoulder")
	end
	return found
end

local function pose(key, rotation)
	local info = joints[key]
	if info and info.joint.Parent then
		info.joint.Transform = info.rot:Inverse() * rotation * info.rot
	end
end

local function releaseJoints()
	for _, info in pairs(joints) do
		if info.joint.Parent then
			info.joint.Transform = CFrame.new()
		end
	end
	if savedAutoRotate ~= nil and humanoid then
		humanoid.AutoRotate = savedAutoRotate
		savedAutoRotate = nil
	end
end

---------------------------------------------------------------- VFX и SFX
local function takeBall(size, color, material, transparency)
	local p = table.remove(ballPool)
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = material and 0 or 0.1
	p.Transparency = transparency or 0
	return p
end

local function giveBall(p)
	p.Parent = nil
	table.insert(ballPool, p)
end

local function sound(parent, file, speed, volume, delayTime)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/" .. file
	s.PlaybackSpeed = speed * (0.93 + math.random() * 0.14)
	s.Volume = volume
	s.RollOffMaxDistance = 140
	s.Parent = parent
	if delayTime then
		task.delay(delayTime, function()
			if s.Parent then
				s:Play()
			end
		end)
	else
		s:Play()
	end
	Debris:AddItem(s, 2 + (delayTime or 0))
end

local function animateBall(size, color, material, life, update)
	local p = takeBall(size, color, material, 0)
	update(p, 0)
	p.Parent = fx
	table.insert(anims, { part = p, age = 0, life = life, update = update })
end

local function flash(position, from, to, life, color)
	animateBall(v(from, from, from), color, Enum.Material.Neon, life, function(p, k)
		local d = from + (to - from) * (1 - (1 - k) ^ 3)
		p.Size = v(d, d, d)
		p.CFrame = CFrame.new(position)
		p.Transparency = 0.2 + 0.8 * k
	end)
end

local function ring(cf, from, to, thick, life, color)
	local count = 10
	for i = 1, count do
		local angle = i / count * math.pi * 2
		animateBall(v(thick, thick, thick), color, Enum.Material.Neon, life, function(p, k)
			local r = from + (to - from) * (1 - (1 - k) ^ 3)
			local width = thick * (1 - k)
			p.Size = v(2 * math.pi * r / count * 1.2, width, width)
			p.CFrame = cf * CFrame.Angles(0, 0, angle) * CFrame.new(0, r, 0)
			p.Transparency = k
		end)
	end
end

local function randomVector()
	return v(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
end

local function sparkle(position, color, count, speed)
	for _ = 1, count do
		local dir = v(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5).Unit
		local size = 0.08 + math.random() * 0.12
		animateBall(v(size, size, size), color, Enum.Material.Neon, 0.35 + math.random() * 0.2, function(p, k)
			p.CFrame = CFrame.new(position + dir * speed * (1 - (1 - k) ^ 2))
			local d = size * (1 - k)
			p.Size = v(d, d, d)
		end)
	end
end

local function spawnDrop(palette, position, velocity, size, life)
	if #drops >= MAX_DROPS then
		return
	end
	local roll = math.random()
	local color = roll < 0.3 and palette.soft or (roll < 0.65 and palette.gelDeep or palette.bright)
	local p = takeBall(v(size, size, size), color)
	p.CFrame = CFrame.new(position)
	p.Parent = fx
	table.insert(drops, { part = p, position = position, velocity = velocity, age = 0, life = life, size = size })
end

local function removeSplat(index)
	for _, item in ipairs(splats[index].items) do
		giveBall(item.part)
	end
	for _, drip in ipairs(splats[index].drips) do
		giveBall(drip.part)
	end
	table.remove(splats, index)
end

local function makeSplat(palette, position, normal)
	if #splats >= MAX_SPLATS then
		removeSplat(1)
	end
	local base = CFrame.lookAt(position + normal * 0.03, position + normal * 1.03)
	local items = {}
	local function add(x, y, z, sx, sy, sz, color, angle)
		local p = takeBall(v(0.05, 0.05, 0.05), color)
		p.CFrame = base
		p.Parent = fx
		table.insert(items, { part = p, offset = v(x, y, z), size = v(sx, sy, sz), angle = angle or 0 })
	end
	add(0, 0, 0, 2, 1.85, 0.16, palette.bright)
	add(0.1, -0.05, -0.03, 1.35, 1.25, 0.2, palette.gelDeep)
	add(-0.05, 0.02, -0.07, 1.05, 1, 0.18, palette.bright)
	for i = 1, 8 do
		local angle = i / 8 * math.pi * 2 + math.random() * 0.45
		local reach = 0.85 + math.random() * 0.7
		local size = 0.28 + math.random() * 0.45
		add(math.cos(angle) * reach, math.sin(angle) * reach, 0, size, size, 0.13, palette.bright)
		if reach > 1.1 then
			add(math.cos(angle) * reach * 0.62, math.sin(angle) * reach * 0.62, 0, reach * 0.85, 0.17, 0.11, palette.bright, angle)
		end
	end
	add(-0.38, 0.4, -0.16, 0.48, 0.24, 0.07, palette.white, 0.6)

	local running = {}
	if math.abs(normal.Y) < 0.5 then
		for i = 1, 3 do
			local p = takeBall(v(0.2, 0.2, 0.12), palette.bright)
			p.Parent = fx
			table.insert(running, {
				part = p,
				start = base * CFrame.new((i - 2) * 0.55 + math.random() * 0.2, -0.5, -0.02),
				length = 0.8 + math.random() * 1.2,
			})
		end
	end
	table.insert(splats, { base = base, items = items, drips = running, age = 0, life = 3 })
end

local function mist(palette, position, amount, size, speed)
	local anchor = Instance.new("Part")
	anchor.Size = v(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = fx
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(palette.soft, palette.bright)
	e.Size = NumberSequence.new(size * 0.4, size)
	e.Transparency = NumberSequence.new(0.6, 1)
	e.Lifetime = NumberRange.new(0.3, 0.55)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 5
	e.Rate = 0
	e.Parent = anchor
	e:Emit(amount)
	Debris:AddItem(anchor, 1)
end

local function markHit(palette, instance)
	local model = instance:FindFirstAncestorOfClass("Model")
	if not (model and model:FindFirstChildOfClass("Humanoid")) then
		return
	end
	local glow = Instance.new("Highlight")
	glow.FillColor, glow.OutlineColor = palette.bright, palette.white
	glow.FillTransparency = 0.35
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Adornee = model
	glow.Parent = fx
	Debris:AddItem(glow, 0.7)
end

local function splash(palette, result)
	local normal, position = result.Normal, result.Position
	makeSplat(palette, position, normal)
	mist(palette, position + normal * 0.3, 10, 2, 9)
	markHit(palette, result.Instance)
	local plane = CFrame.lookAt(position + normal * 0.15, position + normal * 1.15)
	flash(position + normal * 0.3, 0.4, 2.4, 0.16, palette.soft)
	ring(plane, 0.3, 2.6, 0.2, 0.32, palette.soft)
	for i = 1, 10 do
		local angle = i / 10 * math.pi * 2
		local side = plane.RightVector * math.cos(angle) + plane.UpVector * math.sin(angle)
		spawnDrop(palette, position + normal * 0.15, (side * 1.1 + normal * (0.8 + math.random() * 0.5)) * (9 + math.random() * 5),
			0.16 + math.random() * 0.16, 0.6)
	end
	sparkle(position + normal * 0.4, palette.white, 5, 2.4)
	local anchor = splats[#splats].items[1].part
	sound(anchor, "impact_water.mp3", 1.05, 0.8)
	sound(anchor, "action_jump_land.mp3", 1.7, 0.3)
end

local function muzzleBurst(palette, origin, direction)
	mist(palette, origin, 6, 1.2, 7)
	local cf = CFrame.lookAt(origin, origin + direction)
	flash(origin, 0.35, 1.6, 0.12, palette.soft)
	ring(cf * CFrame.new(0, 0, -0.1), 0.35, 1.15, 0.17, 0.2, palette.soft)
	for _ = 1, 6 do
		spawnDrop(palette, origin, (direction * 1.6 + randomVector() * 0.9) * (8 + math.random() * 10),
			0.1 + math.random() * 0.18, 0.3)
	end
	sparkle(origin, palette.soft, 4, 1.5)
end

local function takeShot()
	local shot = table.remove(shotPool)
	if shot then
		return shot
	end
	local body = takeBall(v(0.62, 0.62, 1), flavor.bright)
	local core = takeBall(v(0.34, 0.34, 0.6), flavor.soft)
	local tail = takeBall(v(0.3, 0.3, 0.5), flavor.bright)
	local a0 = Instance.new("Attachment")
	a0.Position = v(0, 0.26, 0)
	a0.Parent = body
	local a1 = Instance.new("Attachment")
	a1.Position = v(0, -0.26, 0)
	a1.Parent = body
	local line = Instance.new("Trail")
	line.Attachment0, line.Attachment1 = a0, a1
	line.Transparency = NumberSequence.new(0.15, 1)
	line.WidthScale = NumberSequence.new(1, 0)
	line.Lifetime = 0.2
	line.FaceCamera = true
	line.LightEmission = 0.35
	line.Parent = body
	return { body = body, core = core, tail = tail, trail = line }
end

local function shoot(palette, origin, velocity)
	local s = takeShot()
	s.body.Color = palette.bright
	s.core.Color = palette.soft
	s.core.Material = Enum.Material.Neon
	s.tail.Color = palette.gelDeep
	s.trail.Color = ColorSequence.new(palette.bright, palette.soft)
	s.position, s.velocity, s.age, s.drip, s.palette = origin, velocity, 0, 0, palette
	local cf = CFrame.lookAt(origin, origin + velocity)
	s.body.CFrame, s.core.CFrame, s.tail.CFrame = cf, cf, cf
	s.body.Parent, s.core.Parent, s.tail.Parent = fx, fx, fx
	s.trail:Clear()
	table.insert(shots, s)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function updateEffects(dt)
	if #shots > 0 then
		local ignore = { fx }
		if character then
			table.insert(ignore, character)
		end
		if held then
			table.insert(ignore, held.root)
		end
		if prop then
			table.insert(ignore, prop.root)
		end
		rayParams.FilterDescendantsInstances = ignore
	end

	for i = #shots, 1, -1 do
		local s = shots[i]
		s.age = s.age + dt
		s.velocity = s.velocity + GRAVITY * dt
		local step = s.velocity * dt
		local hit = workspace:Raycast(s.position, step, rayParams)
		if hit or s.age > 4 then
			s.body.Parent, s.core.Parent, s.tail.Parent = nil, nil, nil
			table.remove(shots, i)
			table.insert(shotPool, s)
			if hit then
				splash(s.palette, hit)
			end
		else
			s.position = s.position + step
			local wobble = math.sin(s.age * 38) * 0.08
			local cf = CFrame.lookAt(s.position, s.position + s.velocity)
			s.body.Size = v(0.62 + wobble, 0.62 - wobble, 1)
			s.body.CFrame = cf
			s.core.CFrame = cf * CFrame.new(-0.1, 0.16, -0.2)
			s.tail.CFrame = cf * CFrame.new(math.cos(s.age * 26) * 0.12, math.sin(s.age * 26) * 0.12, 0.7)
			s.drip = s.drip + dt
			if s.drip > 0.08 then
				s.drip = 0
				spawnDrop(s.palette, s.position, s.velocity * 0.12 + randomVector() * 3, 0.1 + math.random() * 0.1, 0.3)
			end
		end
	end

	for i = #drops, 1, -1 do
		local d = drops[i]
		d.age = d.age + dt
		if d.age >= d.life then
			giveBall(d.part)
			table.remove(drops, i)
		else
			d.velocity = d.velocity + v(0, -60, 0) * dt
			d.position = d.position + d.velocity * dt
			local size = d.size * (1 - d.age / d.life * 0.75)
			local stretch = math.clamp(d.velocity.Magnitude / 12, 1, 2.6)
			d.part.Size = v(size, size, size * stretch)
			d.part.CFrame = CFrame.lookAt(d.position, d.position + d.velocity)
		end
	end

	for i = #anims, 1, -1 do
		local a = anims[i]
		a.age = a.age + dt
		if a.age >= a.life then
			giveBall(a.part)
			table.remove(anims, i)
		else
			a.update(a.part, a.age / a.life)
		end
	end

	for i = #splats, 1, -1 do
		local s = splats[i]
		s.age = s.age + dt
		if s.age >= s.life then
			removeSplat(i)
		else
			local fade = math.clamp((s.age - (s.life - 0.8)) / 0.8, 0, 1)
			local k = math.min(s.age / 0.22, 1) - 1
			local pop = 1 + k * k * (2.8 * k + 1.8)
			if s.age < 0.3 or fade > 0 then
				for _, item in ipairs(s.items) do
					local grow = math.max(pop, 0.05) * (1 - fade * 0.3)
					item.part.Size = v(item.size.X * grow, item.size.Y * grow, item.size.Z)
					item.part.CFrame = s.base * CFrame.new(item.offset * pop) * CFrame.Angles(0, 0, item.angle)
					item.part.Transparency = fade
				end
			end
			if s.age < 2.3 or fade > 0 then
				for _, drip in ipairs(s.drips) do
					local length = 0.15 + drip.length * math.min(s.age / 2.2, 1)
					drip.part.Size = v(0.19, length, 0.11)
					drip.part.CFrame = drip.start + v(0, -length / 2, 0)
					drip.part.Transparency = fade
				end
			end
		end
	end
end

---------------------------------------------------------------- ПЕРЕЗАРЯДКА И СТРЕЛЬБА
local function startReload()
	if reloadTween or syrup.Value >= TANK or not (humanoid and humanoid.Health > 0) then
		return
	end
	reloadStart = os.clock()
	local tween = TweenService:Create(syrup, TweenInfo.new(RELOAD_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = TANK })
	reloadTween = tween
	tween.Completed:Connect(function(state)
		if reloadTween ~= tween then
			return
		end
		reloadTween = nil
		if state == Enum.PlaybackState.Completed then
			syrup.Value = TANK
			if ui.onFull then
				ui.onFull()
			end
		end
	end)
	tween:Play()
	if equipped and held then
		for i = 0, 5 do
			sound(held.handle, "action_swim.mp3", 2.2 + i * 0.15, 0.35, i * RELOAD_TIME / 6)
			sound(held.handle, "impact_water.mp3", 2.4 + i * 0.2, 0.25, i * RELOAD_TIME / 6 + 0.15)
		end
	end
end

local function stopReload()
	local tween = reloadTween
	reloadTween = nil
	if tween then
		tween:Cancel()
	end
end

local function fire(target)
	local now = os.clock()
	if not (equipped and held and humanoid and humanoid.Health > 0) then
		return
	end
	if reloadTween or now - lastShot < COOLDOWN then
		return
	end
	if syrup.Value < SHOT_COST - 0.5 then
		lastShot = now
		sound(held.handle, "action_jump.mp3", 3.2, 0.2)
		if ui.onEmpty then
			ui.onEmpty()
		end
		startReload()
		return
	end
	lastShot = now
	syrup.Value = math.max(0, syrup.Value - SHOT_COST)

	if not target then
		local camera = workspace.CurrentCamera
		rayParams.FilterDescendantsInstances = { fx, character, held.root }
		local reach = camera.CFrame.LookVector * 300
		local hit = workspace:Raycast(camera.CFrame.Position, reach, rayParams)
		target = hit and hit.Position or camera.CFrame.Position + reach
	end

	local toTarget = target - (hrp.Position + v(0, 1, 0))
	if toTarget.Magnitude < 3 then
		toTarget = hrp.CFrame.LookVector * 10
	end
	aimDirection = toTarget.Unit
	aimPitch = math.clamp(math.asin(aimDirection.Y), -1, 1)
	aimUntil = now + 0.9

	local flat = v(aimDirection.X, 0, aimDirection.Z)
	if flat.Magnitude > 0.05 then
		if savedAutoRotate == nil then
			savedAutoRotate = humanoid.AutoRotate
		end
		humanoid.AutoRotate = false
		hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat)
	end

	local origin = held.muzzle.WorldPosition
	local offset = target - origin
	local direction = offset.Magnitude > 2 and offset.Unit or aimDirection
	local flight = math.min(offset.Magnitude / SPEED, 1.2)
	shoot(flavor, origin, direction * SPEED - GRAVITY * (flight / 2))

	muzzleBurst(flavor, origin, direction)
	camKick = 1
	sound(held.handle, "action_jump_land.mp3", 3.6, 0.16)
	sound(held.handle, "impact_water.mp3", 2.0, 0.55)
	sound(held.handle, "action_jump.mp3", 1.9, 0.3)
	if ui.onShot then
		ui.onShot()
	end

	if syrup.Value < SHOT_COST - 0.5 then
		local mine = generation
		task.delay(COOLDOWN + 0.1, function()
			if mine == generation and syrup.Value < SHOT_COST - 0.5 then
				startReload()
			end
		end)
	end
end

---------------------------------------------------------------- ЖИВЫЕ ДЕТАЛИ
local function around(pivot, rotation, base)
	return CFrame.new(pivot) * rotation * CFrame.new(-pivot) * base
end

local shownLevel = -1
local function setLevel(model, fraction)
	if math.abs(fraction - shownLevel) < 0.005 then
		return
	end
	shownLevel = fraction
	for i, slice in ipairs(model.slices) do
		slice.Transparency = (i - 0.5) / #model.slices <= fraction and 0 or 1
	end
	local y = -0.6 + 0.73 * fraction
	local d = math.max(0.1, 1.5 * math.sqrt(math.max(0, 1 - (y / 0.68) ^ 2)) - 0.03)
	model.liquid.Size = v(0.035, d, d) * SCALE
	model.liquid.Transparency = fraction > 0.02 and 0 or 1
end

local function animateDetails(model, now, since)
	local fraction = syrup.Value / TANK
	setLevel(model, fraction)
	-- стрелка манометра показывает остаток сиропа
	for _, item in ipairs(model.needle) do
		local angle = math.rad(95 - 190 * fraction + math.sin(now * 9) * 3)
		item.weld.C0 = around(model.needlePivot, CFrame.Angles(angle, 0, 0), item.base)
	end
	local swing = math.sin(now * 3.1) * 0.16 + math.sin(since * 14) * math.exp(-since * 3) * 0.6
	for _, item in ipairs(model.charm) do
		item.weld.C0 = around(model.charmPivot, CFrame.Angles(swing, 0, swing * 0.4), item.base)
	end
	local speed = reloadTween and 1.4 or 0.35
	for _, item in ipairs(model.bubbles) do
		local u = (now * speed + item.phase) % 1
		local y = -0.46 + u * 0.54
		local r = model.gelRadius * math.sqrt(1 - (y / model.gelRY) ^ 2) / math.sqrt(1 - (0.3 / model.gelRY) ^ 2)
		local position = model.globeLocal + v(item.side * math.cos(item.angle) * r, y, math.sin(item.angle) * r)
		item.weld.C0 = CFrame.new(position * SCALE)
	end
	local u = (now % 2.6) / 2.6
	local grow = since < 0.6 and 0.05 or math.min(u * 1.25, 1)
	local fall = math.max(u - 0.8, 0) * 5
	model.drip.Size = model.dripSize * v(grow, grow * (1 + fall * 0.8), grow)
	model.dripWeld.C0 = model.dripC0 + v(0, -grow * 0.07 - fall * fall * 0.7, 0)
	model.drip.Transparency = math.clamp(fall * fall, 0.05, 1)
	local slosh = math.exp(-since * 3.5) * math.sin(since * 22) * 0.16
	if reloadTween then
		slosh = math.sin(now * 17) * 0.14
	end
	local lift = v(0, (-0.73 + 0.73 * fraction) * SCALE, 0)
	model.liquidWeld.C0 = (model.liquidC0 + lift) * CFrame.Angles(0, slosh + math.sin(now * 2) * 0.025, slosh * 0.6)
end

---------------------------------------------------------------- ВЫСТАВОЧНАЯ МОДЕЛЬ
local function propCFrame(now)
	local lift = PROP_ANIMATE and math.sin(now * 2.5) * 0.3 or 0
	local spin = PROP_ANIMATE and now * 1.2 or math.rad(90)
	return CFrame.new(propAnchor + v(0, lift, 0))
		* CFrame.Angles(0, spin, 0)
		* CFrame.Angles(0, 0, math.rad(10))
		* CFrame.new(0, -1.1, 0.35)
end

local function hideProp()
	if prop then
		prop.root.Parent = nil
	end
	propDirty = true
end

local function showProp()
	if not (hrp and hrp.Parent) then
		return
	end
	if not prop then
		prop = buildHabitatBlaster(false)
	end
	propAnchor = (hrp.CFrame * CFrame.new(2.5, 0.5, -2)).Position
	prop.root.Parent = workspace
	prop.handle.CFrame = propCFrame(os.clock())
	propDirty = false
end

---------------------------------------------------------------- РИСОВАННЫЕ ИКОНКИ
local ICON_DATA = {
	raspberry = "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAMAAABlApw1AAACWFBMVEXbn5XeomWmj2NgXk8QBx7RdaMgICisoqb01o3ELlu6q8Hd2uIsGE6ha6L21HBpaDjScWjhkcI7NDiQG1CiY1ijnqylxmN+cIh6p0SANTaRYztWHkp/dn/fPYHp6eswI0I+NEFqZXVbkip9xTe/v79VP2pcUGp/doi5kD+1r7u/v/+AyD3j4+Pk4eYAAAAtFTpwOTOJSjgYCSzZRm75WInLN234aKzoS3SzOGaxl6mUVUn9/PXm1sgWCCuqM1zbzLtpVXL1UXz8ZJX+dbCtZVP05dRchC6SUTx7QTh4REqISk1sqTCqkptoljIlDDPGqbUqEzctFTkYCSxaFy4VBy1sOUm6o7KLd43Tt8RiijL+/v5NJ0rPtblaSGfEK2ykW0qni5iuiaZVAFXXx8kqEzeSN2nNp8RoS2+xRHTHmrczATQtFTn26en9h7UsFTk4HEF6aIiOVm9Vei6vKVa4KmkuFDhjGTLRVYtpKlSWhpYhDjItFTl0ZHitZ2kAAH9SNVPe0b3kSIgAAFVVKTLRSYTlx8uwdWvLeGixSIVvWYXc08fLZo+SJVOKNlaLZXGFaI/9xvFxtjCQRnKUZFfShW8dCC6xZ47o07uMpVG0WIz+p9P0x61iLSp3OGXpucr22fIeEDM7I0VQVzb7krpXNDV0lkX+ueb+8d39/f3+/v7Lh5Y4JzlUZzaVWYWRdXiZh6WsVnC2dFuxdpLMUnr3cpn9lsV/AH+Nt03EdFz+/v7///+QK2Lvuqv11I7///8eDTBVPGRLSjp1hkmUeKPnPHTuXaX81W3+/v+VfVp9AAAAyHRSTlP////+ZP8P/////vAI///////8//+d///////9BP+iX/yC//8EDHw6/1ME/y57APz+/2f+///////+//3/Vf///v///////////v7///7+/67RL/8T/v7+//8F/f7+/////wP+lP7//v7/Bi/+/279/v7///8T///+/otN/v4C/f//A/7+//////////////////7///3//////////v///f3+//7///8va//9/v/+/////////wL//4rO////TYD+/v//////qW4wu44AACAfSURBVHja7Z2HW1rZtsDRtJlkkrlT78zt7fX3PCAgcAALgsIJUowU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",
	banana = "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAMAAABlApw1AAACWFBMVEXZoxnoqZDg1aGbZBoQBx5hYkzh2uQgICiupKefo1d3kUi3p8Lnm2f4+PnXzXSNdqMeDTAsGE7Vc2lvZi2fWmQ7NDh5aYWjnqylxmN/dn+APTTy0igwI0I+NEFqZXVbkip9xTe/nyq/v79VP2pcUGp/doi1r7u/v/+AyD3j4+Pk4eYAAABwOTMuFjqJSjgYCSzjuSX7+o7zxyywl6j91i+UVUrdtSz9/PXm18izhhwWCCuyhijby7kkCzbKmCVpVnHVqCv95TSrlJaRUjx5Qjh2RUn05dSsZVJchC7NtbFsqTBoljKHS0sqEzctFTnFqbRnSQn++U4YCSwVBy2Ld466o7FiijL+/v5qOkdbR2jKlRhVAFUpEzejXErYx8mpfRmmjJfRtsUzATT31UwtFTnw6I16Z4gsFTnl17GMZk/e0bVJKUdVei65pZT+/WxSNVB1ZHVTKTOtZ2YuFDiXhpWuiEz16uaVd0zuykliTG7+9Dj86UghDjEtFTkAAH8dBjQAAFWReHHFqZjx12u0l0vc0caKaGzKpUw7JTvLeGhvWIb45nRTNjvOto6wdWuXdTXFqcM1HUDDixLsthr+/au5ky9xtjCPaDaxlXPRhW/Imkjv2I+Ca4+SWGOnezCviXDQt3F0VkqMpVHUtUrouUvzx61UOA2vd1H98tdSO2RiLSo7I0VQVza2p3J0lkXMmHCYhUnHpnD9/f3+/v5dQgtQSDlzWDOliqnLmodUZzabiKXXqBx/AH+Nt03EdFzUxEzqyW3+/v7///+VhHHyxB3qyo/hys7///9PNXyQAAAAyHRSTlP/////ZP73D/////7/p///gAj////8/53/BP//X/yC////BAx8OlME/y57AP77/2f////+//7//f//Vf///v/+//////7+/////v/+/q7R////LxP+/v8F/v7/A5T//v///wb/L//+bv/+//3////9/v7+E/7//f7//v//i00C/QP+///+///+/f////7///7//f///////v///////v////7//////////v/9/v////7/L2v//f////7//wL/////is7/////TUgCjzoAACFgSURBVHja7Z2JX1NJtscB96W36Z43PTPvvXn7Rm4ISW4SktyQhCxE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",
	grape = "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAMAAABlApw1AAACWFBMVEXcppHfomRnaE6WkVMgICgZDCmroKf01o2jbJne2eSWX2MsGE721HBpaDjScWk7NDiSTeajnqylxmPcmvVeK6F6p0Q9LEx/dn9+cIaAPTSLZzq8tMLp6eswI0JqZXVbkip9xTe5iju/v79VP2pBHWdcUGp/doiAP7a1r7u/v/+AyD3AkDzj4+Pk4eYAAAAtFTlwOTOJSjiGSctvN64YCSyyaPewl6iZVebEef6UVUn9/PWTU9Xm1scWCCszGk3bzLtpVnKkW/b05dStZVO7cvZ5PMVchC6SUTx7QTh4REqERrclDDJsqTCqkpp4Qq9oljKHS0wqEzctFTnFqbYYCSwVBy3Mhf26o7JqOkhiijKLd419Qsb+/v7OtsujXElmOJOwldTNtbhVAFVcSGd0V4vXx8kpEzdHKExNKW6mjJgzATRmS28tFTl6Z4ksFTmnisn26exVei7FqssuFDh0ZHiXhZUhDjJXKJEtFTkAAH9UKTNuR44AAFVSNVKPZ7CahLOtZ2elZdjLeGiUebHe0L3Jt+OvdWvm1LuJVrOaZMpYOHJkLamRVmaCaZH6xv1xtjDYkv2piK3RhW/x2fQ8Ikrc0cqTY1WNZ29cMomMpVH2t/5iLSrrp/71xqxSQ1lQVzZnOHKmd9K6nOJ0lkXVxuv+8dy1dFvhy8/9/f3+/v4dBSxWNDaRdXhUZza8oeU3Jzl/AH99U6uNt03EdFzFqeb+/v7///+ehsK3psv11I7///8eDTBLSjp1hkmNWZr81W3+/v8CAApiLZabdMqiXdayh3a5g+y5k3qkt0VDAAAAyHRSTlP/////D2z////x/wj////8/53//////QT////+ol+C////BAz/fDr/UwT//y57APz+//7/Z//+/////f//Vf7//v///////////v/+///+/v6u0f8vE//+/v/+/wX///7//gP+//6U/f7/Bv4v/m7//f//E/7+i/9NAv7+A/3///7////////////+//7//////////f////7///////7+//////////8va/3+/v7//QL/////is7///9NgP7///+pVv///////yRHNlMAACAQSURBVHja7Z2HWxtXtsCF7SS2k2z67tv2trzeGBVGMGqAJEBCllAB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",
}

local function decodeBase64(text)
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local values = {}
	for i = 1, 64 do
		values[string.byte(alphabet, i)] = i - 1
	end
	local out, buffer, bits = {}, 0, 0
	for i = 1, #text do
		local value = values[string.byte(text, i)]
		if value then
			buffer = buffer * 64 + value
			bits = bits + 6
			if bits >= 8 then
				bits = bits - 8
				local shift = 2 ^ bits
				table.insert(out, string.char(math.floor(buffer / shift)))
				buffer = buffer % shift
			end
		end
	end
	return table.concat(out)
end

local iconCache = {}
local function iconFor(key)
	if ICON_IDS[key] ~= "" then
		return ICON_IDS[key]
	end
	if iconCache[key] == nil then
		iconCache[key] = ""
		local asset = getcustomasset or getsynasset
		if writefile and asset then
			local ok, result = pcall(function()
				local file = "HabitatBlaster_v6_icon_" .. key .. ".png"
				writefile(file, decodeBase64(ICON_DATA[key]))
				return asset(file)
			end)
			if ok and result then
				iconCache[key] = result
			else
				warn("[HabitatBlaster] icon: " .. tostring(result))
			end
		end
	end
	return iconCache[key]
end

local function applyIcon()
	if tool then
		tool.TextureId = iconFor(flavor.key)
	end
end

---------------------------------------------------------------- ЭКИПИРОВКА
local showMenu -- назначается после создания меню

local function setEquipped(value)
	equipped = value
	showMenu(value)
	if value then
		hideProp()
		if not held then
			held = buildHabitatBlaster(true)
		end
		shownLevel = -1
		held.handle.CFrame = hrp.CFrame * CFrame.new(1.5, 0, -1.5)
		held.root.Parent = workspace
		sound(held.handle, "action_get_up.mp3", 1.8, 0.4)
		equipTime = os.clock()
		aimPitch, aimUntil = 0, 0
	else
		if held then
			held.root.Parent = nil
		end
		releaseJoints()
		showProp()
	end
end

local function createTool()
	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 10)
	tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.CanBeDropped = false
	tool.RequiresHandle = false
	tool.ToolTip = "Click or tap to shoot syrup"
	tool.Activated:Connect(function()
		local mouse = player:GetMouse()
		fire(mouse and mouse.Hit and mouse.Hit.Position)
	end)
	applyIcon()
	tool.Parent = backpack
end

---------------------------------------------------------------- ИНТЕРФЕЙС
do
	local LILAC = rgb(181, 139, 238)
	local PURPLE_TOP, PURPLE_BOTTOM = rgb(112, 78, 166), rgb(78, 50, 124)
	local INK = rgb(46, 22, 58)
	local DARK = rgb(46, 26, 82)
	local WHITE = rgb(255, 255, 255)
	local CARD = 92

	local function make(class, props, parent)
		local object = Instance.new(class)
		for key, value in pairs(props) do
			object[key] = value
		end
		object.Parent = parent
		return object
	end

	local function corner(object, radius)
		make("UICorner", { CornerRadius = radius == true and UDim.new(1, 0) or UDim.new(0, radius) }, object)
	end

	local function tween(object, time, goal, style, direction)
		local t = TweenService:Create(object, TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
		t:Play()
		return t
	end

	local function text(parent, props)
		local t = make("TextLabel", {
			BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextColor3 = WHITE,
			TextStrokeColor3 = INK, TextStrokeTransparency = 0,
		}, parent)
		for key, value in pairs(props) do
			t[key] = value
		end
		return t
	end

	-- карточка: сиреневая рамка + фиолетовая середина с градиентом
	local function panelBody(parent, radius, z)
		local body = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = LILAC, ZIndex = z,
		}, parent)
		corner(body, radius)
		local inner = make("Frame", {
			Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -10),
			BackgroundColor3 = WHITE, ZIndex = z,
		}, body)
		corner(inner, radius - 4)
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new(PURPLE_TOP, PURPLE_BOTTOM) }, inner)
		return body
	end

	-- картинка вкуса; без getcustomasset показывается 3D-модель
	local function flavorIcon(parent, data, z)
		local asset = iconFor(data.key)
		if asset ~= "" then
			return make("ImageLabel", {
				Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = asset,
				ScaleType = Enum.ScaleType.Fit, ZIndex = z,
			}, parent)
		end
		local view = make("ViewportFrame", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = rgb(190, 180, 205),
			LightColor = rgb(255, 250, 240), LightDirection = v(1, -1.5, 0.5), ZIndex = z,
		}, parent)
		local camera = make("Camera", { FieldOfView = 30 }, view)
		view.CurrentCamera = camera
		local previous = flavor
		flavor = data
		local model = buildHabitatBlaster(false)
		flavor = previous
		model.root.Parent = view
		local focus = v(0, 1.1, -0.35)
		camera.CFrame = CFrame.lookAt(focus + v(-1, 0.3, -0.6).Unit * 9, focus)
		return view
	end

	local function setCoreBackpack(enabled)
		task.spawn(function()
			for _ = 1, 10 do
				if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, enabled) then
					return
				end
				task.wait(0.3)
			end
		end)
	end

	local guiRoot = player:WaitForChild("PlayerGui")
	local click = make("Sound", { SoundId = "rbxasset://sounds/clickfast.wav", Volume = 0.5 }, nil)

	---------------- Хотбар
	local barGui = make("ScreenGui", { Name = BAR_NAME, ResetOnSpawn = false, DisplayOrder = 11, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, nil)
	local bar = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, 0, 0, CARD), BackgroundTransparency = 1,
	}, barGui)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14),
	}, bar)
	barGui.Parent = guiRoot

	local slots = {}
	local order = 1
	local indicator = nil -- литры на слоте бластера

	local function makeIndicator(body)
		local clip = make("Frame", {
			Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -10),
			BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 2,
		}, body)
		local fill = make("Frame", {
			AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 2,
		}, clip)
		corner(fill, 10)
		local label = text(body, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -5),
			Size = UDim2.new(1, -8, 0, 16), TextSize = 13, ZIndex = 8,
		})
		return { body = body, clip = clip, fill = fill, label = label }
	end

	local function toggleTool(item)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			return
		end
		local inHand = item.Parent == player.Character
		hum:UnequipTools()
		if not inHand then
			hum:EquipTool(item)
		end
	end

	local function makeSlot(item)
		local mine = item.Name == TOOL_NAME
		if not mine then
			order = order + 1
		end
		local card = make("TextButton", {
			Name = item.Name, LayoutOrder = mine and 1 or order, Size = UDim2.fromOffset(CARD, CARD),
			BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
		}, bar)
		local body = panelBody(card, 15, 1)
		local scale = make("UIScale", {}, body)
		local holder = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, mine and -6 or 0),
			Size = UDim2.new(1, -10, 1, -10), BackgroundTransparency = 1, ZIndex = 3,
		}, body)
		local slot = { item = item, card = card, body = body, scale = scale, holder = holder, hover = false, held = nil }
		if mine then
			slot.image = flavorIcon(holder, flavor, 4)
			slot.flavor = flavor
			slot.indicator = makeIndicator(body)
		elseif item.TextureId ~= "" then
			make("ImageLabel", {
				Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = item.TextureId, ZIndex = 4,
			}, holder)
		else
			text(holder, { Size = UDim2.fromScale(1, 1), Text = item.Name, TextSize = 13, TextWrapped = true, ZIndex = 4 })
		end

		local function refreshScale()
			local value = (slot.held and 1.1 or 1) + (slot.hover and 0.06 or 0)
			tween(scale, 0.2, { Scale = value }, Enum.EasingStyle.Back)
		end
		slot.refreshScale = refreshScale
		card.MouseEnter:Connect(function()
			slot.hover = true
			refreshScale()
		end)
		card.MouseLeave:Connect(function()
			slot.hover = false
			refreshScale()
		end)
		card.Activated:Connect(function()
			scale.Scale = 0.86
			click:Play()
			toggleTool(item)
			refreshScale()
		end)
		slots[item] = slot
	end

	local function sharedCard()
		local other = guiRoot:FindFirstChild(SHARED_BAR)
		if not other then
			return nil, false
		end
		local otherBar = other:FindFirstChildOfClass("Frame")
		return otherBar and otherBar:FindFirstChild(TOOL_NAME), true
	end

	local function refreshSlots()
		local present = {}
		for _, container in pairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			for _, item in ipairs(container:GetChildren()) do
				if item:IsA("Tool") then
					present[item] = true
					if not slots[item] then
						makeSlot(item)
					end
				end
			end
		end
		for item, slot in pairs(slots) do
			if not present[item] then
				slot.card:Destroy()
				slots[item] = nil
			end
		end
	end

	local function ownSlot()
		return tool and slots[tool]
	end

	---------------- Кнопка перезарядки
	local hud = make("ScreenGui", { Name = BAR_NAME .. "_Reload", ResetOnSpawn = false, DisplayOrder = 12, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, nil)
	local reloadButton = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 96, 1, -18), Size = UDim2.fromOffset(72, 72),
		BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
	}, hud)
	local reloadBody = panelBody(reloadButton, 36, 1)
	local reloadScale = make("UIScale", {}, reloadBody)
	local reloadArrow = text(reloadBody, {
		Size = UDim2.new(1, 0, 1, -14), Text = "↻", TextSize = 34, ZIndex = 3,
	})
	text(reloadBody, {
		Position = UDim2.new(0, 0, 1, -26), Size = UDim2.new(1, 0, 0, 16),
		Text = UserInputService.TouchEnabled and "RELOAD" or "R", TextSize = 12, ZIndex = 3,
	})
	reloadButton.Activated:Connect(function()
		reloadScale.Scale = 0.85
		tween(reloadScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		click:Play()
		startReload()
	end)
	hud.Parent = guiRoot

	---------------- Меню сиропов
	local gui = make("ScreenGui", {
		Name = GUI_NAME, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false, IgnoreGuiInset = true, DisplayOrder = 13,
	}, nil)

	local openButton = make("TextButton", {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.45, 0), Size = UDim2.fromOffset(84, 84),
		BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 2,
	}, gui)
	local openBody = panelBody(openButton, 18, 2)
	local openScale = make("UIScale", {}, openBody)
	local openHolder = make("Frame", {
		Position = UDim2.fromOffset(5, 2), Size = UDim2.new(1, -10, 1, -12), BackgroundTransparency = 1, ZIndex = 3,
	}, openBody)
	local sign = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(80, 24),
		BackgroundColor3 = LILAC, ZIndex = 5,
	}, openBody)
	corner(sign, true)
	text(sign, { Size = UDim2.fromScale(1, 1), Text = "SYRUPS", TextSize = 14, ZIndex = 6 })

	local shade = make("TextButton", {
		Position = UDim2.fromScale(-0.5, -0.5), Size = UDim2.fromScale(2, 2), BackgroundColor3 = rgb(20, 12, 36),
		BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 9,
	}, gui)

	local panel = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(392, 286),
		BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 10,
	}, gui)
	panelBody(panel, 28, 10)
	local panelScale = make("UIScale", {}, panel)

	local titlePill = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(196, 40),
		BackgroundColor3 = LILAC, ZIndex = 14,
	}, panel)
	corner(titlePill, true)
	text(titlePill, { Size = UDim2.fromScale(1, 1), Text = "Forest Syrups", TextSize = 22, ZIndex = 15 })

	local close = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(36, 36),
		BackgroundColor3 = rgb(236, 104, 134), Text = "X", Font = Enum.Font.FredokaOne, TextSize = 18,
		TextColor3 = WHITE, AutoButtonColor = false, ZIndex = 16,
	}, panel)
	corner(close, true)
	make("UIStroke", { Color = WHITE, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, close)

	local hint = text(panel, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -20, 0, 18),
		Text = "Tap a card to fill your tank", TextSize = 13, TextColor3 = rgb(224, 210, 252), ZIndex = 12,
	})

	local cards = {}
	local opened = false

	local function refreshCards()
		for _, card in ipairs(cards) do
			local chosen = card.data == flavor
			card.body.BackgroundColor3 = chosen and WHITE or LILAC
			card.pillText.Text = chosen and "IN TANK" or "FILL"
			card.pill.BackgroundColor3 = chosen and rgb(84, 190, 138) or LILAC
			tween(card.scale, 0.25, { Scale = chosen and 1.04 or (card.hover and 1 or 0.95) }, Enum.EasingStyle.Back)
			tween(card.body, 0.25, { Position = UDim2.new(0.5, 0, 0.5, chosen and -5 or 0) }, Enum.EasingStyle.Back)
		end
	end

	local function sparkleBurst(parent, z)
		for i = 1, 10 do
			local a = i / 10 * math.pi * 2
			local star = text(parent, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(20, 20),
				Text = "✦", TextSize = 20, TextStrokeTransparency = 1, ZIndex = z,
				TextColor3 = (i % 2 == 0) and WHITE or flavor.soft,
			})
			tween(star, 0.55, { Position = UDim2.new(0.5, math.cos(a) * 68, 0.4, math.sin(a) * 68), TextTransparency = 1, Rotation = 180 })
			Debris:AddItem(star, 0.6)
		end
	end

	local openImages = {}
	local function refreshOpenIcon()
		for index, data in ipairs(FLAVORS) do
			if openImages[index] then
				openImages[index].Visible = data == flavor
			end
		end
	end
	for index, data in ipairs(FLAVORS) do
		openImages[index] = flavorIcon(openHolder, data, 4)
	end
	refreshOpenIcon()

	local function selectFlavor(index)
		if FLAVORS[index] == flavor then
			return
		end
		flavor = FLAVORS[index]
		env.HabitatBlasterFlavor = index
		applyIcon()
		paint(held)
		paint(prop)
		refreshCards()
		refreshOpenIcon()
		openScale.Scale = 1.2
		tween(openScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		if opened then
			sparkleBurst(cards[index].body, 20)
			hint.Text = flavor.name .. " syrup is in your tank!"
			hint.TextColor3 = flavor.soft
		end
		if equipped and held then
			local tank = held.handle.CFrame:PointToWorldSpace(held.globe)
			for _ = 1, 8 do
				spawnDrop(flavor, tank, (randomVector() + v(0, 0.6, 0)) * 12, 0.2, 0.5)
			end
			sound(held.handle, "impact_water.mp3", 2.2, 0.5)
			sound(held.handle, "action_swim.mp3", 2.6, 0.25, 0.12)
		end
	end

	for index, data in ipairs(FLAVORS) do
		local button = make("TextButton", {
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0, 76 + (index - 1) * 120, 0, 36),
			Size = UDim2.fromOffset(112, 214), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 11,
		}, panel)
		local body = panelBody(button, 18, 11)
		local scale = make("UIScale", {}, body)
		local holder = make("Frame", {
			Position = UDim2.fromOffset(6, 8), Size = UDim2.fromOffset(100, 100), BackgroundTransparency = 1, ZIndex = 12,
		}, body)
		flavorIcon(holder, data, 13)
		text(body, { Position = UDim2.fromOffset(0, 110), Size = UDim2.new(1, 0, 0, 20), Text = data.name, TextSize = 17, ZIndex = 13 })
		text(body, {
			Position = UDim2.fromOffset(0, 130), Size = UDim2.new(1, 0, 0, 14), Text = data.note, TextSize = 10,
			TextColor3 = rgb(224, 210, 252), ZIndex = 13,
		})
		local segments = {}
		for i = 1, 5 do
			local back = make("Frame", {
				Position = UDim2.fromOffset(12 + (i - 1) * 18, 150), Size = UDim2.fromOffset(16, 8),
				BackgroundColor3 = DARK, BorderSizePixel = 0, ZIndex = 13,
			}, body)
			corner(back, 4)
			segments[i] = make("Frame", {
				Size = UDim2.fromScale(1, 1), BackgroundColor3 = data.bright, BorderSizePixel = 0, ZIndex = 14,
			}, back)
			corner(segments[i], 4)
		end
		local pill = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 168), Size = UDim2.fromOffset(82, 28),
			BackgroundColor3 = LILAC, ZIndex = 13,
		}, body)
		corner(pill, true)
		local pillText = text(pill, { Size = UDim2.fromScale(1, 1), Text = "FILL", TextSize = 14, ZIndex = 14 })

		local card = { data = data, body = body, scale = scale, pill = pill, pillText = pillText, segments = segments, hover = false }
		cards[index] = card
		button.MouseEnter:Connect(function()
			card.hover = true
			tween(scale, 0.18, { Scale = data == flavor and 1.08 or 1.01 }, Enum.EasingStyle.Back)
		end)
		button.MouseLeave:Connect(function()
			card.hover = false
			refreshCards()
		end)
		button.Activated:Connect(function()
			click:Play()
			scale.Scale = 0.9
			selectFlavor(index)
			refreshCards()
		end)
	end
	refreshCards()

	local function fitScale()
		local camera = workspace.CurrentCamera
		local size = camera and camera.ViewportSize or Vector2.new(800, 600)
		return math.min(1, (size.X - 24) / 420, (size.Y - 50) / 320)
	end

	local function setOpen(value)
		if opened == value then
			return
		end
		opened = value
		click:Play()
		local target = fitScale()
		if value then
			hint.Text = "Tap a card to fill your tank"
			hint.TextColor3 = rgb(224, 210, 252)
			shade.Visible, panel.Visible = true, true
			tween(shade, 0.25, { BackgroundTransparency = 0.45 })
			panelScale.Scale = target * 0.55
			panel.Rotation = -5
			tween(panelScale, 0.35, { Scale = target }, Enum.EasingStyle.Back)
			tween(panel, 0.4, { Rotation = 0 }, Enum.EasingStyle.Back)
			for index, card in ipairs(cards) do
				card.scale.Scale = 0.2
				task.delay(index * 0.07, function()
					if opened then
						tween(card.scale, 0.35, { Scale = card.data == flavor and 1.04 or 0.95 }, Enum.EasingStyle.Back)
					end
				end)
			end
		else
			tween(shade, 0.18, { BackgroundTransparency = 1 })
			tween(panelScale, 0.18, { Scale = target * 0.55 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			task.delay(0.18, function()
				if not opened then
					shade.Visible, panel.Visible = false, false
				end
			end)
		end
	end

	showMenu = function(visible)
		gui.Enabled = visible
		hud.Enabled = visible
		if not visible and opened then
			setOpen(false)
			shade.Visible, panel.Visible = false, false
		end
	end
	shade.Activated:Connect(function()
		setOpen(false)
	end)
	openButton.Activated:Connect(function()
		setOpen(not opened)
	end)
	close.Activated:Connect(function()
		setOpen(false)
	end)
	click.Parent = gui
	gui.Parent = guiRoot

	---------------- События
	local function kickSlot(value)
		local slot = ownSlot()
		if slot then
			slot.scale.Scale = value
			slot.refreshScale()
		end
	end
	ui.onShot = function()
		kickSlot(1.24)
	end
	ui.onEmpty = function()
		local slot = ownSlot()
		if slot then
			slot.body.Rotation = 12
			tween(slot.body, 0.5, { Rotation = 0 }, Enum.EasingStyle.Elastic)
		end
	end
	ui.onFull = function()
		kickSlot(1.3)
		local slot = ownSlot()
		if slot then
			sparkleBurst(slot.card, 20)
		end
		if equipped and held then
			sound(held.handle, "action_get_up.mp3", 2.6, 0.45)
			sparkle(held.handle.CFrame:PointToWorldSpace(held.globe), flavor.soft, 12, 2)
		end
	end

	local KEYS = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
	table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q and equipped then
			selectFlavor((table.find(FLAVORS, flavor) % #FLAVORS) + 1)
		elseif input.KeyCode == Enum.KeyCode.R and equipped then
			startReload()
		elseif not guiRoot:FindFirstChild(SHARED_BAR) then
			local list = {}
			for _, slot in pairs(slots) do
				table.insert(list, slot)
			end
			table.sort(list, function(a, b)
				return a.card.LayoutOrder < b.card.LayoutOrder
			end)
			for i, name in ipairs(KEYS) do
				if input.KeyCode == Enum.KeyCode[name] and list[i] then
					list[i].scale.Scale = 0.86
					toggleTool(list[i].item)
					list[i].refreshScale()
				end
			end
		end
	end))

	local function formatLitres(ml)
		local s = string.format("%.2f", ml / 1000)
		if s:sub(-1) == "0" then
			s = s:sub(1, -2)
		end
		return s .. "L"
	end

	local function paintIndicator(target)
		local fraction = math.clamp(syrup.Value / TANK, 0, 1)
		target.fill.Size = UDim2.fromScale(1, fraction)
		target.fill.BackgroundColor3 = flavor.bright
		target.label.Text = formatLitres(syrup.Value) .. " / 1L"
		target.label.TextColor3 = (not reloadTween and syrup.Value < SHOT_COST * 1.5) and rgb(255, 160, 130) or WHITE
	end

	local refreshClock = 1
	table.insert(connections, RunService.RenderStepped:Connect(function(dt)
		refreshClock = refreshClock + dt
		if refreshClock > 0.2 then
			refreshClock = 0
			refreshSlots()
		end

		-- если уже есть хотбар Windy Cannon, литры рисуются на его слоте
		local external, hasShared = sharedCard()
		barGui.Enabled = not hasShared
		if external then
			local body = external:FindFirstChildOfClass("Frame")
			if body and (not indicator or indicator.body ~= body) then
				indicator = makeIndicator(body)
			end
			if indicator then
				paintIndicator(indicator)
				local image = body:FindFirstChildWhichIsA("ImageLabel", true)
				local asset = iconFor(flavor.key)
				if image and asset ~= "" then
					image.Image = asset
				end
			end
		end

		for item, slot in pairs(slots) do
			local inHand = item.Parent == player.Character
			if inHand ~= slot.held then
				slot.held = inHand
				tween(slot.body, 0.25, {
					BackgroundColor3 = inHand and WHITE or LILAC,
					Position = UDim2.new(0.5, 0, 0.5, inHand and -10 or 0),
				}, Enum.EasingStyle.Back)
				slot.refreshScale()
			end
			if slot.indicator then
				if slot.flavor ~= flavor then
					slot.flavor = flavor
					slot.image:Destroy()
					slot.image = flavorIcon(slot.holder, flavor, 4)
				end
				paintIndicator(slot.indicator)
			end
		end

		local amount = syrup.Value / SHOT_COST
		for _, card in ipairs(cards) do
			for i, segment in ipairs(card.segments) do
				local part = card.data == flavor and math.clamp(amount - (i - 1), 0, 1) or 0
				segment.Size = UDim2.fromScale(part, 1)
				segment.Visible = part > 0.02
			end
		end

		reloadArrow.Rotation = reloadTween and (os.clock() * 420) % 360 or 0
		reloadBody.BackgroundColor3 = (syrup.Value < SHOT_COST and not reloadTween) and rgb(255, 150, 130) or LILAC
	end))

	setCoreBackpack(false)
	ui.destroy = function()
		if indicator then
			indicator.clip:Destroy()
			indicator.label:Destroy()
		end
		local keep = guiRoot:FindFirstChild(SHARED_BAR)
		barGui:Destroy()
		hud:Destroy()
		gui:Destroy()
		if not keep then
			setCoreBackpack(true)
		end
	end
end

---------------------------------------------------------------- ПЕРСОНАЖ
local function onCharacter(newCharacter)
	generation = generation + 1
	local mine = generation
	character, humanoid, hrp, joints = nil, nil, nil, {}
	savedAutoRotate = nil
	equipped = false
	showMenu(false)
	stopReload()
	syrup.Value = TANK
	if held then
		held.root.Parent = nil
	end

	local newHumanoid = newCharacter:WaitForChild("Humanoid", 10)
	local newRoot = newCharacter:WaitForChild("HumanoidRootPart", 10)
	task.wait(0.5)
	if mine ~= generation or not (newHumanoid and newRoot) then
		return
	end
	character, humanoid, hrp = newCharacter, newHumanoid, newRoot

	removeTools(player:FindFirstChildOfClass("Backpack"))
	removeTools(character)
	createTool()
	joints = findJoints()
	if propDirty then
		showProp()
	end
end

---------------------------------------------------------------- АНИМАЦИИ
local function recoil()
	local t = os.clock() - lastShot
	if t > COOLDOWN then
		return 0
	end
	if t < 0.05 then
		return t / 0.05
	end
	return (1 - (t - 0.05) / (COOLDOWN - 0.05)) ^ 3
end

-- плавное начало и конец встряхивания при перезарядке
local function reloadBlend()
	if not reloadTween then
		return 0
	end
	local t = os.clock() - reloadStart
	return math.clamp(math.min(t / 0.25, (RELOAD_TIME - t) / 0.25), 0, 1)
end

local function animate()
	if not (character and hrp and hrp.Parent) then
		return
	end
	local isEquipped = tool ~= nil and tool.Parent == character
	if isEquipped ~= equipped then
		setEquipped(isEquipped)
	end
	if not equipped then
		return
	end

	local now = os.clock()
	if now > aimUntil then
		aimPitch = aimPitch * 0.85
		if savedAutoRotate ~= nil then
			humanoid.AutoRotate = savedAutoRotate
			savedAutoRotate = nil
		end
	elseif savedAutoRotate ~= nil then
		local flat = v(aimDirection.X, 0, aimDirection.Z)
		if flat.Magnitude > 0.05 then
			hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat)
		end
	end

	local draw = math.clamp((now - equipTime) / 0.3, 0, 1)
	draw = 1 - (1 - draw) ^ 3
	local kick = recoil()
	local velocity = hrp.AssemblyLinearVelocity
	local speed = v(velocity.X, 0, velocity.Z).Magnitude
	local bob = math.sin(now * 10) * math.clamp(speed / 16, 0, 1)
	local blend = reloadBlend()
	local shake = math.sin(now * 22) * blend

	local shoulder = 48 * draw + math.deg(aimPitch) + kick * 20 + math.sin(now * 2.2) * 1.2 + bob * 4 + shake * 7
	local elbow = 42 * draw + kick * 18 + bob * 2 + shake * 9
	if not joints.elbow then
		shoulder = shoulder + elbow
		elbow = 0
	end
	pose("shoulder", CFrame.Angles(math.rad(shoulder), 0, 0))
	pose("elbow", CFrame.Angles(math.rad(elbow), 0, 0))
	pose("wrist", CFrame.new())
	if blend > 0 then
		-- левая рука придерживает колбу
		pose("leftShoulder", CFrame.Angles(0, math.rad(-32 * blend), 0) * CFrame.Angles(math.rad(95 * blend + shake * 6), 0, 0))
	end
end

local detailClock, propClock, bubbleClock = 0, 0, 0

local function place(dt)
	if not (character and hrp and hrp.Parent) then
		return
	end
	local now = os.clock()

	if equipped and held then
		local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
		if not hand then
			return
		end
		local attachment = hand:FindFirstChild("RightGripAttachment")
		local grip = attachment and attachment.WorldPosition or hand.CFrame:PointToWorldSpace(v(0, -1, 0))
		local kick = recoil()
		local draw = math.clamp((now - equipTime) / 0.3, 0, 1)
		local blend = reloadBlend()
		local shake = math.sin(now * 22) * blend
		local look = hrp.CFrame.LookVector
		held.handle.CFrame = CFrame.new(grip + v(0, math.abs(shake) * 0.12, 0))
			* CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
			* CFrame.Angles(aimPitch + math.rad(kick * 22 + blend * 24) - math.rad(70) * (1 - draw) ^ 2, 0, math.rad(shake * 11))
			* CFrame.new(0, 0, kick * 0.28)

		detailClock = detailClock + dt
		if detailClock >= ANIM_STEP then
			detailClock = 0
			for _, item in ipairs(held.trigger) do
				item.weld.C0 = item.base + v(0, 0, kick * 0.1)
			end
			animateDetails(held, now, now - lastShot)
		end

		bubbleClock = bubbleClock + dt
		if reloadTween and bubbleClock > 0.12 then
			bubbleClock = 0
			local tank = held.handle.CFrame:PointToWorldSpace(held.globe)
			spawnDrop(flavor, tank + v(0, 1.6, 0) + randomVector(), v(0, -8, 0), 0.16, 0.3)
		end
	elseif prop and prop.root.Parent and PROP_ANIMATE then
		propClock = propClock + dt
		local camera = workspace.CurrentCamera
		if propClock >= ANIM_STEP and camera and (camera.CFrame.Position - propAnchor).Magnitude < 90 then
			propClock = 0
			prop.handle.CFrame = propCFrame(now)
		end
	end
end

local function feedback(dt)
	camKick = math.max(0, camKick - dt * 6)
	if humanoid and (camKick > 0 or kicked) then
		humanoid.CameraOffset = v(0, camKick * camKick * 0.14, camKick * camKick * 0.3)
		kicked = camKick > 0
	end
end

---------------------------------------------------------------- ЗАПУСК
table.insert(connections, RunService.Stepped:Connect(animate))
table.insert(connections, RunService.RenderStepped:Connect(place))
table.insert(connections, RunService.Heartbeat:Connect(function(dt)
	feedback(dt)
	updateEffects(dt)
end))
table.insert(connections, player.CharacterAdded:Connect(onCharacter))

env.HabitatBlasterCleanup = function()
	generation = generation + 1
	stopReload()
	for _, c in ipairs(connections) do
		c:Disconnect()
	end
	releaseJoints()
	if humanoid then
		humanoid.CameraOffset = Vector3.new()
	end
	if tool then
		tool:Destroy()
	end
	if held then
		held.root:Destroy()
	end
	if prop then
		prop.root:Destroy()
	end
	for _, p in ipairs(ballPool) do
		p:Destroy()
	end
	fx:Destroy()
	ui.destroy()
	syrup:Destroy()
end

if player.Character then
	task.spawn(onCharacter, player.Character)
end
