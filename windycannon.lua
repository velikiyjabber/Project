-- Windy Cannon v9 | Happy Habitat | клиентский скрипт (LocalScript / executor)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local TOOL_NAME = "Windy Cannon"
local MODEL_NAME = "WindyCannon"
local COOLDOWN = 0.5
local TOOL_DETAIL = 0.79 -- детализация пушки: меньше = меньше лагов (1 = максимум)
local ANIM_STEP = 1 / 30

-- бак с воздухом
local MAX_AIR = 100
local SHOT_COST = 20 -- 100 / 20 = 5 выстрелов
local RELOAD_TIME = 3.2 -- сколько длится накачка
local PUMPS = 5 -- качков за перезарядку

local env = (type(getgenv) == "function" and getgenv()) or _G
if env.WindyCannonCleanup then
	pcall(env.WindyCannonCleanup)
end

local WOOD = Color3.fromRGB(145, 98, 68)
local WOOD_DARK = Color3.fromRGB(120, 78, 54)
local CREAM = Color3.fromRGB(245, 240, 228)
local BLUE = Color3.fromRGB(140, 175, 240)
local BLUE_DEEP = Color3.fromRGB(95, 135, 220)
local GLASS = Color3.fromRGB(205, 228, 255)
local VORTEX = Color3.fromRGB(165, 215, 255)
local PORTAL = Color3.fromRGB(190, 230, 255)
local DOME = Color3.fromRGB(115, 215, 255)
local LEAF = Color3.fromRGB(132, 198, 78)
local LEAF_LIGHT = Color3.fromRGB(176, 222, 112)
local WHITE = Color3.fromRGB(255, 255, 255)
local LEAF_SHADE = Color3.fromRGB(112, 176, 66)
local WOOD_LIGHT = Color3.fromRGB(160, 111, 79)
local LEAF_DARK = Color3.fromRGB(86, 140, 52)
local CREAM_SHADE = Color3.fromRGB(226, 214, 198)
local BLUE_LIGHT = Color3.fromRGB(174, 204, 250)

local V = Vector3.new
local UP = V(0, 1, 0)

local function axisCFrame(center, dir)
	local x = dir.Unit
	local ref = math.abs(x.Y) > 0.95 and V(0, 0, 1) or UP
	local z = x:Cross(ref).Unit
	local y = z:Cross(x).Unit
	return CFrame.fromMatrix(center, x, y, z)
end

local function buildWindyCannon(parent, isTool, detailOverride)
	local model = parent
	if not isTool then
		model = Instance.new("Model")
		model.Name = MODEL_NAME
	end

	local function setup(part, size, color, material, transparency)
		part.Size = size
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Transparency = transparency or 0
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
	end

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	setup(handle, V(0.3, 0.3, 0.3), WOOD, nil, 1)
	handle.CFrame = CFrame.new()
	handle.Anchored = not isTool
	handle.Parent = model

	local detail = detailOverride or TOOL_DETAIL
	local lite = detail < 0.8

	local function sides(count, minimum)
		return math.max(minimum, math.floor(count * detail + 0.5))
	end

	local function thin(list)
		if not lite or #list < 4 then
			return list
		end
		local result = { list[1] }
		for i = 2, #list - 1, 2 do
			table.insert(result, list[i])
		end
		table.insert(result, list[#list])
		return result
	end

	local rotors = {}
	local needles = {}

	local function attach(part, cf, rotor)
		part.CFrame = cf
		part.Anchored = false
		part.Parent = model
		if rotor then
			local weld = Instance.new("Weld")
			weld.Part0 = rotor.part
			weld.Part1 = part
			weld.C0 = rotor.pivot:Inverse() * cf
			weld.Parent = part
		else
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
		return part
	end

	local function makeRotor(pivot, speed, list)
		local part = Instance.new("Part")
		setup(part, V(0.1, 0.1, 0.1), WHITE, nil, 1)
		part.CFrame = pivot
		part.Anchored = false
		part.Parent = model
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = part
		weld.C0 = pivot
		weld.Parent = part
		local rotor = { part = part, weld = weld, pivot = pivot, speed = speed }
		table.insert(list, rotor)
		return rotor
	end

	local function block(size, cf, color, material, transparency, rotor)
		local p = Instance.new("Part")
		setup(p, size, color, material, transparency)
		return attach(p, cf, rotor)
	end

	local function ellipsoid(size, cf, color, material, transparency, rotor)
		local p = Instance.new("Part")
		setup(p, size, color, material, transparency)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return attach(p, cf, rotor)
	end

	local function cylinder(a, b, diameter, color)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		setup(p, V((b - a).Magnitude, diameter, diameter), color)
		return attach(p, axisCFrame((a + b) / 2, b - a))
	end

	local function triangle(a, b, c, color, thickness, material, transparency, rotor)
		local ab, ac, bc = b - a, c - a, c - b
		local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
		if abd > acd and abd > bcd then
			c, a = a, c
		elseif acd > bcd and acd > abd then
			a, b = b, a
		end
		ab, ac, bc = b - a, c - a, c - b
		local normal = ac:Cross(ab)
		if normal.Magnitude < 0.00001 then
			return
		end
		local right = normal.Unit
		local upward = bc:Cross(right).Unit
		local back = bc.Unit
		local height = math.abs(ab:Dot(upward))
		local function wedge(center, x, y, z, depth)
			if depth < 0.004 then
				return
			end
			local w = Instance.new("WedgePart")
			setup(w, V(thickness, height, depth), color, material, transparency)
			attach(w, CFrame.fromMatrix(center, x, y, z), rotor)
		end
		wedge((a + b) / 2, right, upward, back, math.abs(ab:Dot(back)))
		wedge((a + c) / 2, -right, upward, -back, math.abs(ac:Dot(back)))
	end

	local function quad(a, b, c, d, color, outward)
		local thickness = 0.05
		local shift = outward * (-thickness / 2)
		a, b, c, d = a + shift, b + shift, c + shift, d + shift
		local ab, dc = b - a, c - d
		local low, high = ab.Magnitude, dc.Magnitude
		local rise = (d + c) / 2 - (a + b) / 2
		local along = ab + dc
		if math.abs(low - high) < (lite and 0.11 or 0.045) and math.min(low, high) > 0.02 and rise.Magnitude > 0.004 then
			local x = along.Unit
			local y = (rise - x * rise:Dot(x)).Unit
			block(V(math.max(low, high) + 0.004, rise.Magnitude + 0.004, thickness), CFrame.fromMatrix((a + b + c + d) / 4, x, y), color)
		else
			triangle(a, b, c, color, thickness)
			triangle(a, c, d, color, thickness)
		end
	end

	local function lathe(origin, axis, profile, segments, grain)
		local forward = axis.Unit
		local ref = math.abs(forward.Y) > 0.9 and V(1, 0, 0) or UP
		local u = forward:Cross(ref).Unit
		local w = forward:Cross(u).Unit
		segments = sides(segments, 10)
		if lite then
			local kept = { profile[1] }
			for i = 2, #profile - 1 do
				local last, now = kept[#kept], profile[i]
				local gap = math.sqrt((now[1] - last[1]) ^ 2 + (now[2] - last[2]) ^ 2)
				if gap >= 0.1 or (now[3] ~= last[3] and gap >= 0.05) then
					table.insert(kept, now)
				end
			end
			table.insert(kept, profile[#profile])
			profile = kept
		end
		for i = 1, #profile - 1 do
			local t0, r0, color = profile[i][1], profile[i][2], profile[i][3]
			local t1, r1 = profile[i + 1][1], profile[i + 1][2]
			local length = math.sqrt((t1 - t0) ^ 2 + (r1 - r0) ^ 2)
			for k = 0, segments - 1 do
				local a0 = k / segments * math.pi * 2
				local a1 = (k + 1) / segments * math.pi * 2
				local d0 = u * math.cos(a0) + w * math.sin(a0)
				local d1 = u * math.cos(a1) + w * math.sin(a1)
				local mid = (d0 + d1).Unit
				local outward = (mid * ((t1 - t0) / length) + forward * ((r0 - r1) / length)).Unit
				local a = origin + forward * t0 + d0 * r0
				local b = origin + forward * t0 + d1 * r0
				local c = origin + forward * t1 + d1 * r1
				local d = origin + forward * t1 + d0 * r1
				local tint = color
				if grain and color == WOOD then
					tint = grain[k % #grain + 1]
				end
				quad(a, b, c, d, tint, outward)
			end
		end
	end

	local function sweep(path, radii, count, color)
		path, radii = thin(path), thin(radii)
		count = sides(count, 7)
		local rings = {}
		local normal
		for i, point in ipairs(path) do
			local tangent = (path[math.min(i + 1, #path)] - path[math.max(i - 1, 1)]).Unit
			if not normal then
				normal = math.abs(tangent.X) < 0.9 and V(1, 0, 0) or UP
			end
			normal = (normal - tangent * normal:Dot(tangent)).Unit
			local binormal = tangent:Cross(normal).Unit
			rings[i] = {}
			for k = 0, count - 1 do
				local a = k / count * math.pi * 2
				rings[i][k] = point + (normal * math.cos(a) + binormal * math.sin(a)) * radii[i]
			end
		end
		for i = 1, #path - 1 do
			for k = 0, count - 1 do
				local j = (k + 1) % count
				local a, b, c, d = rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]
				local outward = ((a + b + c + d) / 4 - (path[i] + path[i + 1]) / 2).Unit
				quad(a, b, c, d, color, outward)
			end
		end
	end

	local function ribbon(points, widths, normals, color, transparency, rotor)
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local along = (b - a).Unit
			local side = along:Cross(normals[i]).Unit
			local width = (widths[i] + widths[i + 1]) / 2
			local cf = CFrame.fromMatrix((a + b) / 2, side, along:Cross(side * -1).Unit, along * -1)
			block(V(width, 0.02, (b - a).Magnitude * 1.08), cf, color, Enum.Material.Neon, transparency, rotor)
		end
	end

	local function leaf(base, dir, side, length, width)
		local u = dir.Unit
		local v = (side - u * side:Dot(u)).Unit
		local n = u:Cross(v).Unit
		if n.X * base.X < 0 then
			n = -n
		end
		local outline = { { 0, 0.08 }, { 0.12, 0.6 }, { 0.28, 0.93 }, { 0.46, 1 }, { 0.64, 0.84 }, { 0.82, 0.52 }, { 1, 0 } }
		if lite then
			outline = { { 0, 0.08 }, { 0.18, 0.76 }, { 0.42, 1 }, { 0.7, 0.75 }, { 1, 0 } }
		end
		local top, left, right = {}, {}, {}
		for i, point in ipairs(outline) do
			local f, w = point[1], point[2] * width / 2
			local arch = math.sin(f * math.pi)
			local mid = base + u * (f * length) + n * (arch * length * 0.1)
			top[i] = mid + n * (0.09 * arch)
			left[i] = mid + v * w
			right[i] = mid - v * w
		end
		for i = 1, #outline - 1 do
			for _, half in ipairs({ { left, LEAF }, { right, LEAF_SHADE } }) do
				local edge = half[1]
				triangle(top[i], top[i + 1], edge[i + 1], half[2], 0.035)
				triangle(top[i], edge[i + 1], edge[i], half[2], 0.035)
			end
			cylinder(top[i] + n * 0.018, top[i + 1] + n * 0.018, math.max(0.05 - i * 0.004, 0.03), LEAF_LIGHT)
		end
		for i = 2, #outline - (lite and 2 or 3) do
			for _, edge in ipairs({ left, right }) do
				local tip = top[i + 1]:Lerp(edge[i + 1], 0.82) + n * 0.022
				cylinder(top[i] + n * 0.02, tip, 0.026, LEAF_LIGHT)
			end
		end
	end

	local g = V(0, math.cos(math.rad(25)), -math.sin(math.rad(25)))
	local grip = {}
	local function point(t, r, color)
		table.insert(grip, { t, r, color })
	end
	local function band(from, to, inner, outer, color, edge)
		for i = 0, 6 do
			local a = i / 6 * math.pi
			local t = (from + to) / 2 - math.cos(a) * (to - from) / 2
			local r = inner + (outer - inner) * math.sin(a) ^ 0.5
			point(t, r, (i == 0 or i >= 5) and edge or color)
		end
	end
	point(-0.93, 0, BLUE_LIGHT)
	point(-0.925, 0.15, BLUE_DEEP)
	point(-0.905, 0.17, BLUE_LIGHT)
	point(-0.89, 0.27, BLUE)
	point(-0.85, 0.33, BLUE)
	point(-0.79, 0.36, BLUE)
	point(-0.69, 0.36, BLUE)
	point(-0.63, 0.34, BLUE_DEEP)
	point(-0.6, 0.29, BLUE_DEEP)
	band(-0.6, -0.36, 0.26, 0.345, CREAM, CREAM_SHADE)
	point(-0.355, 0.225, WOOD_DARK)
	point(-0.33, 0.215, WOOD)
	point(-0.24, 0.226, WOOD)
	point(-0.13, 0.232, WOOD)
	point(-0.01, 0.222, WOOD)
	point(0.11, 0.21, WOOD)
	point(0.22, 0.214, WOOD)
	point(0.31, 0.232, WOOD_DARK)
	point(0.34, 0.245, CREAM_SHADE)
	band(0.34, 0.58, 0.26, 0.34, CREAM, CREAM_SHADE)
	lathe(V(0, 0, 0), g, grip, 24, { WOOD, WOOD, WOOD_LIGHT, WOOD, WOOD, WOOD, WOOD_DARK, WOOD })
	for _, at in ipairs(lite and {} or { -0.48, 0.46 }) do
		local seam = {}
		for i, offset in ipairs({ -0.014, 0, 0.014 }) do
			seam[i] = { at + offset, i == 2 and 0.352 or 0.343, CREAM_SHADE }
		end
		lathe(V(0, 0, 0), g, seam, 24)
	end

	local p0, p1, p2 = g * 0.54, V(0, 0.92, -0.33), V(0, 0.95, -0.56)
	local path, radii = {}, {}
	for i = 0, 8 do
		local t = i / 8
		path[i + 1] = p0 * (1 - t) ^ 2 + p1 * (2 * t * (1 - t)) + p2 * t ^ 2
		radii[i + 1] = 0.245 + t * 0.03
	end
	sweep(path, radii, 14, BLUE)

	local back = V(0, 0, -1)
	lathe(V(0, 0.95, -0.4), back, {
		{ 0, 0.2, WOOD_DARK }, { 0.01, 0.4, WOOD }, { 0.07, 0.48, WOOD }, { 0.23, 0.52, WOOD_DARK },
		{ 0.25, 0.52, CREAM_SHADE }, { 0.27, 0.62, CREAM }, { 0.33, 0.68, CREAM }, { 0.44, 0.68, CREAM },
		{ 0.5, 0.64, CREAM_SHADE }, { 0.53, 0.55, CREAM_SHADE },
	}, 26)

	lathe(V(0, 0.95, -2.02), back, {
		{ 0.02, 0.6, CREAM_SHADE }, { 0, 0.77, CREAM }, { 0.04, 0.85, CREAM }, { 0.1, 0.885, CREAM },
		{ 0.22, 0.885, CREAM }, { 0.28, 0.85, CREAM_SHADE }, { 0.31, 0.77, BLUE_DEEP }, { 0.33, 0.755, BLUE },
		{ 0.55, 0.79, BLUE }, { 0.62, 0.85, BLUE }, { 0.69, 0.87, BLUE_LIGHT }, { 0.76, 0.85, BLUE_LIGHT },
		{ 0.81, 0.78, BLUE_LIGHT }, { 0.81, 0.69, BLUE_LIGHT }, { 0.77, 0.63, BLUE }, { 0.71, 0.6, BLUE_DEEP },
		{ 0.34, 0.54, BLUE_DEEP },
	}, 28)

	local center = V(0, 0.95, -1.5)
	local glass = ellipsoid(V(1.68, 1.68, 1.68), CFrame.new(center), GLASS, Enum.Material.SmoothPlastic, 0.68)
	glass.Reflectance = 0.06
	ellipsoid(V(1.0, 1.0, 1.0), CFrame.new(center), BLUE, Enum.Material.SmoothPlastic, 0.5)
	local core = ellipsoid(V(0.3, 0.3, 0.3), CFrame.new(center), WHITE, Enum.Material.Neon, 0.05)
	local light = Instance.new("PointLight")
	light.Color = VORTEX
	light.Range = 6
	light.Brightness = 0.8
	light.Parent = core

	local function spiral(pivot, radius, depth, speed, width, steps)
		local rotor = makeRotor(pivot, speed, rotors)
		for arm = 0, 2 do
			local points, widths, normals = {}, {}, {}
			for i = 0, steps do
				local f = i / steps
				local a = arm * math.pi * 2 / 3 + f * 3.8
				local r = 0.05 + f * radius
				points[i + 1] = pivot * V(math.cos(a) * r, math.sin(a) * r, (f - 0.5) * depth)
				widths[i + 1] = 0.02 + math.sin(f * math.pi) * width
				normals[i + 1] = V(0, 0, 1)
			end
			local color = (arm == 0) and WHITE or ((arm == 1) and VORTEX or BLUE)
			ribbon(points, widths, normals, color, 0.12, rotor)
		end
	end

	spiral(CFrame.new(center), 0.42, 0.7, 2.4, 0.14, 10)
	for _, s in ipairs({ 1, -1 }) do
		spiral(CFrame.fromMatrix(center + V(s * 0.6, 0, 0), V(0, 0, -s), UP, V(s, 0, 0)), 0.62, 0.03, -1.8, 0.2, 14)
	end
	cylinder(V(0, 0.95, -2.34), V(0, 0.95, -2.38), 1.1, BLUE).Material = Enum.Material.SmoothPlastic
	spiral(CFrame.new(0, 0.95, -2.45), 0.47, 0.08, 4, 0.14, 12)
	ellipsoid(V(0.17, 0.17, 0.1), CFrame.new(0, 0.95, -2.5), WHITE, Enum.Material.Neon)

	for _, s in ipairs({ 1, -1 }) do
		for _, streak in ipairs({ { 108, 134, 0.72, 0.05 } }) do
			local points, widths, normals = {}, {}, {}
			for i = 0, 6 do
				local f = i / 6
				local a = math.rad(streak[1] + (streak[2] - streak[1]) * f)
				local dir = V(s * 0.6, math.sin(a) * streak[3], math.cos(a) * streak[3]).Unit
				points[i + 1] = center + dir * 0.85
				widths[i + 1] = 0.01 + math.sin(f * math.pi) * streak[4]
				normals[i + 1] = dir
			end
			ribbon(points, widths, normals, WHITE, 0.45)
		end
	end

	for _, sign in ipairs({ 1, -1 }) do
		local arc, thick = {}, {}
		for i = 0, 12 do
			local a = math.rad(38 + i * 104 / 12)
			arc[i + 1] = center + V(0, sign * math.sin(a) * 0.9, math.cos(a) * 0.9)
			thick[i + 1] = 0.115
		end
		sweep(arc, thick, 10, WOOD)
		if sign < 0 then
			local pad, size = {}, { 0.1, 0.15, 0.17, 0.17, 0.17, 0.17, 0.15, 0.1 }
			for i = 0, 7 do
				local a = math.rad(62 + i * 8)
				pad[i + 1] = center + V(0, -math.sin(a) * 0.91, math.cos(a) * 0.91)
			end
			sweep(pad, size, 12, CREAM)
		end
	end
	lathe(V(0, 0.14, -1.45), V(0, -1, 0), {
		{ -0.04, 0.34, WOOD }, { 0.08, 0.33, WOOD }, { 0.17, 0.27, WOOD_DARK }, { 0.22, 0.16, WOOD_DARK }, { 0.23, 0, WOOD_DARK },
	}, 20)

	lathe(V(0, 1.66, -1.15), UP, {
		{ -0.04, 0.24, CREAM_SHADE }, { -0.01, 0.35, CREAM }, { 0.05, 0.39, CREAM }, { 0.11, 0.37, CREAM_SHADE },
		{ 0.13, 0.36, WOOD_DARK }, { 0.16, 0.43, WOOD }, { 0.22, 0.46, WOOD }, { 0.33, 0.46, WOOD },
		{ 0.39, 0.42, WOOD }, { 0.41, 0.35, WOOD_DARK }, { 0.36, 0.29, WOOD_DARK },
	}, 22)
	local dome = ellipsoid(V(0.6, 0.42, 0.6), CFrame.new(0, 2.06, -1.15), DOME, Enum.Material.Neon)
	ellipsoid(V(0.16, 0.05, 0.11), CFrame.new(0.11, 2.245, -1.22), WHITE, Enum.Material.Neon)

	for _, s in ipairs({ 1, -1 }) do
		local c = V(s * 0.62, 0.95, -0.66)
		local out = V(s, 0, 0)
		lathe(c, out, {
			{ -0.14, 0.27, WOOD_DARK }, { -0.13, 0.36, WOOD }, { -0.07, 0.405, WOOD }, { 0.07, 0.405, WOOD },
			{ 0.13, 0.39, WOOD }, { 0.17, 0.35, WOOD }, { 0.17, 0.31, WOOD_DARK }, { 0.11, 0.285, WOOD_DARK },
		}, 20)
		lathe(c, out, { { 0.12, 0.29, CREAM }, { 0.125, 0, CREAM } }, 20)
		local function dial(angle, radius, lift)
			return c + out * lift + V(0, math.sin(angle) * radius, math.cos(angle) * radius * s)
		end
		local marks = lite and 3 or 12
		for i = 0, marks - 1 do
			local a0, a1 = math.rad(5 + i * 170 / marks), math.rad(5 + (i + 1) * 170 / marks)
			local tint = i < marks / 3 and BLUE_DEEP or (i < marks * 2 / 3 and BLUE or DOME)
			quad(dial(a0, 0.14, 0.158), dial(a1, 0.14, 0.158), dial(a1, 0.235, 0.158), dial(a0, 0.235, 0.158), tint, out)
		end
		for i = 0, lite and -1 or 4 do
			local a = math.rad(5 + i * 42.5)
			cylinder(dial(a, 0.195, 0.165), dial(a, 0.255, 0.165), 0.016, CREAM)
		end
		cylinder(c + out * 0.12, c + out * 0.18, 0.17, BLUE_DEEP)
		for _, puff in ipairs({ { -0.028, -0.012, 0.055 }, { 0.004, 0.01, 0.075 }, { 0.038, -0.012, 0.052 } }) do
			ellipsoid(V(0.02, puff[3], puff[3]), CFrame.new(c + out * 0.185 + V(0, puff[2], puff[1])), WHITE)
		end
		local rotor = makeRotor(CFrame.fromMatrix(c + out * 0.19, out, UP, V(0, 0, -s)), 0, needles)
		rotor.side = s
		local hub = rotor.pivot
		triangle(hub * V(0, 0, 0.028), hub * V(0, 0, -0.028), hub * V(0, 0.215, 0), WHITE, 0.025, nil, 0, rotor)
		local gloss = dial(math.rad(55), 0.17, 0.2)
		ellipsoid(V(0.012, 0.045, 0.1), CFrame.new(gloss) * CFrame.Angles(math.rad(35) * s, 0, 0), WHITE, Enum.Material.SmoothPlastic, 0.35)
	end

	lathe(V(0.76, 0.84, -1.5), V(1, 0, 0), {
		{ 0, 0.27, BLUE_DEEP }, { 0.09, 0.285, BLUE_LIGHT }, { 0.13, 0.26, BLUE }, { 0.155, 0.2, BLUE }, { 0.17, 0, BLUE },
	}, 20)
	for _, c in ipairs({ { 0, 0.04, 0.19 }, { -0.1, -0.01, 0.14 }, { 0.1, -0.01, 0.145 }, { -0.04, -0.045, 0.13 }, { 0.04, -0.045, 0.13 } }) do
		ellipsoid(V(0.08, c[3], c[3]), CFrame.new(0.935, 0.84 + c[2], -1.5 + c[1]), WHITE)
	end

	leaf(V(0.36, 1.38, -0.72), V(0.4, 0.34, 0.85), V(0.1, 0.92, -0.4), 1.15, 0.7)
	leaf(V(-0.18, 1.5, -0.76), V(-0.15, 0.75, 0.64), V(0.5, 0.45, -0.7), 0.95, 0.58)
	leaf(V(-0.45, 1.36, -0.7), V(-0.55, 0.25, 0.8), V(0, 1, -0.3), 0.8, 0.46)
	leaf(V(0.48, 0.48, -0.86), V(0.2, -0.95, -0.22), V(0.3, -0.2, 1), 0.82, 0.52)
	leaf(V(-0.44, 0.45, -0.95), V(-0.3, -0.9, -0.25), V(-0.1, 0.2, 1), 0.7, 0.42)

	local muzzle = block(V(0.2, 0.2, 0.2), CFrame.new(0, 0.95, -2.95), PORTAL, nil, 1)
	muzzle.Name = "MuzzlePoint"

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Air"
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(WHITE, VORTEX)
	emitter.LightEmission = 0.4
	emitter.Size = NumberSequence.new(0.18, 0.55)
	emitter.Transparency = NumberSequence.new(0.6, 1)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.SpreadAngle = Vector2.new(25, 25)
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Rate = isTool and 7 or 3
	emitter.Parent = muzzle

	if not isTool then
		model.PrimaryPart = handle
		model.Parent = parent
	end

	local angle = 0
	local clock = 0
	local pending = 0
	local lastPower, lastGauge = -1, -1
	-- power = отдача выстрела, gauge = сколько воздуха в баке (0..1)
	local function update(dt, power, gauge)
		power = power or 0
		gauge = gauge or 1
		pending = pending + dt
		if pending < ANIM_STEP then
			return
		end
		clock = clock + pending
		angle = angle + pending * (0.25 + gauge * 0.75 + power * 5)
		pending = 0
		for _, r in ipairs(rotors) do
			r.weld.C0 = r.pivot * CFrame.Angles(0, 0, angle * r.speed)
		end
		if gauge ~= lastGauge then
			lastGauge = gauge
			for _, r in ipairs(needles) do
				r.weld.C0 = r.pivot * CFrame.Angles(math.rad(45 - gauge * 100) * r.side, 0, 0)
			end
		end
		if power ~= lastPower then
			lastPower = power
			core.Size = V(1, 1, 1) * (0.3 + power * 0.3)
			light.Brightness = 0.8 + power * 3
		end
		dome.Color = DOME:Lerp(WHITE, math.max(power, (math.sin(clock * 3) + 1) * 0.12))
	end

	return { model = model, handle = handle, muzzle = muzzle, emitter = emitter, update = update }
end

local connections = {}
local effects = {}
local tool, toolParts, companion
local equipped = false
local placeDisplay = true
local lastShot = 0
local gripWeld, ownWeld

local air = MAX_AIR
local reload = nil -- секунды с начала накачки
local pumpCount = 0
local hudHook = function() end

---------------------------------------------------------------- Анимации пушки
local function spring(stiffness, damping)
	return { x = 0, v = 0, k = stiffness, d = damping }
end
local function stepSpring(s, target, dt)
	s.v = s.v + ((target - s.x) * s.k - s.v * s.d) * dt
	s.x = s.x + s.v * dt
	return s.x
end
local function easeBack(t)
	t = math.clamp(t, 0, 1) - 1
	return 1 + 2.7 * t ^ 3 + 1.7 * t ^ 2
end

local kick = spring(190, 15)
local pumpBlend = spring(90, 17)
local equipTime, finishTime, chargeTime = 10, 10, 10
local joints = {}
local camHumanoid, camBase

local function findShoulder(character, side)
	for _, holder in ipairs({ "Torso", "UpperTorso", side .. "UpperArm" }) do
		local body = character:FindFirstChild(holder)
		local d = body and (body:FindFirstChild(side .. " Shoulder") or body:FindFirstChild(side .. "Shoulder"))
		if d then
			if d:IsA("Motor6D") then
				return { object = d, property = "C0", base = d.C0 }
			elseif d:IsA("AnimationConstraint") and d.Attachment0 then
				return { object = d.Attachment0, property = "CFrame", base = d.Attachment0.CFrame }
			end
		end
	end
	return nil
end

local function poseArm(joint, pitch, yaw)
	if joint and joint.object.Parent then
		local position = joint.base.Position
		local rotation = joint.base - position
		joint.object[joint.property] = CFrame.new(position)
			* CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0) * rotation
	end
end

local function restorePose()
	for _, joint in pairs(joints) do
		if joint.object.Parent then
			joint.object[joint.property] = joint.base
		end
	end
	joints = {}
	if gripWeld and gripWeld.Parent then
		gripWeld.C1 = CFrame.new()
	end
	if camHumanoid and camHumanoid.Parent then
		camHumanoid.CameraOffset = camBase
	end
	camHumanoid = nil
	kick.x, kick.v, pumpBlend.x, pumpBlend.v = 0, 0, 0, 0
end

local function startPose(character)
	restorePose()
	joints.right = findShoulder(character, "Right")
	joints.left = findShoulder(character, "Left")
	camHumanoid = character:FindFirstChildOfClass("Humanoid")
	camBase = camHumanoid and camHumanoid.CameraOffset
	equipTime, finishTime, chargeTime = 0, 10, 10
end

local function updatePose(dt)
	equipTime, finishTime, chargeTime = equipTime + dt, finishTime + dt, chargeTime + dt
	local k = stepSpring(kick, 0, dt)
	local blend = stepSpring(pumpBlend, reload and 1 or 0, dt)
	local now = os.clock()

	-- доставание: пушка вылетает снизу и прокручивается в руке
	local intro = easeBack(equipTime / 0.6)
	local away = 1 - intro
	local spin = (1 - math.clamp(equipTime / 0.55, 0, 1)) ^ 3 * math.pi * 2
	-- конец накачки: победный прокрут
	if finishTime < 0.5 then
		spin = spin + (1 - (1 - finishTime / 0.5) ^ 3) * math.pi * 2
	end
	-- замах перед выстрелом
	local charge = chargeTime < 0.1 and math.sin(chargeTime / 0.1 * math.pi / 2) or 0
	-- ход насоса
	local stroke = 0
	if reload then
		local phase = (reload / RELOAD_TIME * PUMPS) % 1
		stroke = math.sin(phase * math.pi) ^ 2
	end

	local breathe = math.sin(now * 2.1)
	local offset = CFrame.new(
		0,
		-0.9 * away + 0.025 * breathe + 0.08 * blend,
		0.5 * away + 0.55 * k - 0.18 * charge + 0.3 * stroke * blend
	) * CFrame.Angles(
		math.rad(-65 * away + 24 * k - 7 * charge + (28 - 14 * stroke) * blend) + spin,
		math.rad(14 * blend),
		math.rad(1.5 * math.sin(now * 1.3) + 10 * blend * stroke)
	)
	if gripWeld and gripWeld.Parent then
		gripWeld.C1 = offset:Inverse()
	end

	poseArm(joints.right, -55 * away + 24 * k - 8 * charge - 12 * stroke * blend + breathe, 0)
	-- левая рука берётся за насос и качает
	poseArm(joints.left, blend * (82 - 34 * stroke) + 14 * k, -38 * blend)
	if camHumanoid and camHumanoid.Parent then
		camHumanoid.CameraOffset = camBase + V(0, 0.12 * k, 0.7 * k)
	end
end

local function holdTool()
	local character = player.Character
	if not character then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then
		return
	end
	task.wait(0.1)
	if not equipped then
		return
	end
	gripWeld = hand:FindFirstChild("RightGrip")
	if not gripWeld and toolParts then
		local att = hand:FindFirstChild("RightGripAttachment")
		ownWeld = Instance.new("Weld")
		ownWeld.Name = "RightGrip"
		ownWeld.Part0 = hand
		ownWeld.Part1 = toolParts.handle
		ownWeld.C0 = att and att.CFrame or (CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0))
		ownWeld.Parent = hand
		gripWeld = ownWeld
	end
	equipTime = 0 -- анимация доставания начинается, когда пушка уже в руке
end

local pool = {}

local function takePart()
	local p = table.remove(pool)
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Transparency = 1
	p.Parent = workspace
	return p
end

local function emit(delayTime, life, color, step)
	local part = takePart()
	part.Color = color
	table.insert(effects, { part = part, age = -delayTime, life = life, step = step })
end

local function updateEffects(dt)
	for i = #effects, 1, -1 do
		local e = effects[i]
		e.age = e.age + dt
		if e.age >= e.life then
			e.part.Parent = nil
			table.insert(pool, e.part)
			table.remove(effects, i)
		elseif e.age >= 0 then
			local cf, size, alpha = e.step(e.age / e.life)
			e.part.CFrame = cf
			e.part.Size = size
			e.part.Transparency = alpha
		end
	end
end

local function easeOut(t)
	return 1 - (1 - t) ^ 2
end

local function spawnShot(origin)
	emit(0, 0.14, WHITE, function(t)
		return origin, V(1, 1, 1) * (0.5 + 2 * t), 0.2 + 0.8 * t
	end)
	for ringIndex = 1, 5 do
		local color = (ringIndex % 2 == 0) and VORTEX or WHITE
		for k = 1, 9 do
			local f = (k - 1) / 8
			emit((ringIndex - 1) * 0.045, 0.45, color, function(t)
				local radius = (0.45 + 2.3 * t) * (0.7 + 0.3 * f)
				local a = f * math.pi * 1.55 + ringIndex * 1.3 + t * 7
				local thick = (0.05 + 0.26 * math.sin(f * math.pi)) * (1 + t * 0.7)
				local cf = origin * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, f * 0.8 - (15 + ringIndex) * easeOut(t))
				return cf * CFrame.Angles(0, 0, a + math.pi / 2), V(radius * 0.68, thick, thick * 0.5), 0.15 + 0.85 * t
			end)
		end
	end
	for streak = 1, 9 do
		local phase = streak / 9 * math.pi * 2
		emit((streak % 3) * 0.03, 0.38, (streak % 3 == 0) and BLUE_LIGHT or WHITE, function(t)
			local function point(x)
				local a = phase + x * 6
				local radius = 0.25 + x * 1.9
				return Vector3.new(math.cos(a) * radius, math.sin(a) * radius, -18 * easeOut(x))
			end
			local a, b = origin:PointToWorldSpace(point(t)), origin:PointToWorldSpace(point(math.min(t + 0.07, 1.07)))
			return CFrame.new((a + b) / 2, b), V(0.11 * (1 - t) + 0.02, 0.11 * (1 - t) + 0.02, (b - a).Magnitude), 0.2 + 0.8 * t
		end)
	end
	for i = 1, 8 do
		local phase = i / 8 * math.pi * 2
		emit(0.02, 0.55, (i % 2 == 0) and LEAF or LEAF_LIGHT, function(t)
			local a = phase + t * 5
			local radius = 0.3 + 2.4 * t
			local cf = origin * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, -(8 + i) * easeOut(t))
			return cf * CFrame.Angles(t * 11 + i, t * 8, a), V(0.34, 0.06, 0.18), t * t
		end)
	end
end

local function playSound(speed, volume)
	if not (equipped and toolParts) then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://12222216"
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound.Parent = toolParts.handle
	sound:Play()
	Debris:AddItem(sound, 3)
end

-- воздух засасывается в дуло
local function spawnSuction()
	if not (equipped and toolParts) then
		return
	end
	local muzzle = toolParts.muzzle
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		emit((i % 3) * 0.05, 0.32, (i % 2 == 0) and VORTEX or WHITE, function(t)
			local function point(x)
				local radius = 1.5 * (1 - x)
				return muzzle.CFrame:PointToWorldSpace(V(math.cos(a + x * 3) * radius, math.sin(a + x * 3) * radius, -2.2 * (1 - x)))
			end
			local from, to = point(t), point(math.min(t + 0.12, 1))
			local length = (to - from).Magnitude
			local cf = length > 0.01 and CFrame.lookAt((from + to) / 2, to) or CFrame.new(from)
			return cf, V(0.08, 0.08, length + 0.05), 0.2 + 0.6 * t
		end)
	end
end

local function updateReload(dt)
	if not reload then
		return
	end
	reload = reload + dt
	local progress = math.min(reload / RELOAD_TIME, 1)
	local stroke = progress * PUMPS
	local done = math.floor(stroke)

	-- воздух прибывает порциями: в первой половине качка
	air = MAX_AIR * math.min(1, (done + math.min(1, (stroke - done) * 2)) / PUMPS)

	if done + 1 > pumpCount and progress < 1 then
		pumpCount = done + 1
		playSound(1.5 + pumpCount * 0.12, 0.45)
		spawnSuction()
		hudHook("pump")
	end

	if progress >= 1 then
		reload = nil
		air = MAX_AIR
		finishTime = 0
		playSound(2.2, 0.7)
		hudHook("full")
		if equipped and toolParts then
			toolParts.emitter:Emit(30)
		end
	end
end

local function fire()
	if not equipped or os.clock() - lastShot < COOLDOWN then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	if reload or air < SHOT_COST then
		lastShot = os.clock() - COOLDOWN + 0.25
		hudHook("empty")
		playSound(2.6, 0.25)
		return
	end
	lastShot = os.clock()
	air = air - SHOT_COST
	chargeTime = 0
	spawnSuction()
	playSound(1.9, 0.3)

	local used = tool
	task.delay(0.1, function()
		if tool ~= used or not equipped or not root.Parent then
			return
		end
		local start = toolParts.muzzle.Position
		local origin = CFrame.new(start, start + root.CFrame.LookVector)
		spawnShot(origin)
		toolParts.emitter:Emit(40)
		playSound(0.7, 0.8)
		playSound(0.45, 0.5)
		kick.v = kick.v + 15
		hudHook("shot")
	end)

	if air < SHOT_COST then
		task.delay(0.6, function()
			if tool == used and not reload and air < SHOT_COST then
				reload, pumpCount = 0, 0
			end
		end)
	end
end

local function onUnequipped()
	equipped = false
	restorePose()
	if ownWeld then
		ownWeld:Destroy()
		ownWeld = nil
	end
	gripWeld = nil
end

local function giveTool()
	local backpack = player:WaitForChild("Backpack", 10)
	if not backpack then
		return
	end
	if tool then
		tool:Destroy()
	end
	equipped = false
	gripWeld = nil
	ownWeld = nil
	air, reload, pumpCount = MAX_AIR, nil, 0

	tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "Воздушная пушка"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = CFrame.new()
	toolParts = buildWindyCannon(tool, true)

	tool.Equipped:Connect(function()
		equipped = true
		placeDisplay = true
		if player.Character then
			startPose(player.Character)
		end
		playSound(1.4, 0.35)
		holdTool()
	end)
	tool.Unequipped:Connect(onUnequipped)
	tool.Activated:Connect(fire)
	tool.Parent = backpack
end

---------------------------------------------------------------- Свой хотбар
local CARD = 92
local LILAC = Color3.fromRGB(181, 139, 238)
local hotbar, bar
local slots = {}
local order = 0

local ICON_DATA = {
	[TOOL_NAME] = "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAMAAABlApw1AAACWFBMVEVgYVOZlF9jq+Pb8p9cUjmm2WVSXJLr5+/Jq6JvlK+hnaAYFynLj2n7+vtgkzYRCR2Ed5r8/Pz5+PlTeuOtxts6WcbE9Hg8WyaWZVseDTAbAyhiy+VjPEYsGUtQJxzCvuZ/AH+jYTqhmaiindGtra3CfWI8MV9qAABqampeV2luaHl6jG66244+U0w8ib8/isB2bYSGeIyBeIuyrrq7tsCB0z/EsMQAAAAuFTqVten6+/gYCSypmKqIVjix1v1zRDWHqfBNdtBZiDI7U6umx/fZ1MtyuDp0h84mCzL06NhoPC+zprVHY8kWCCtYhu1vl/GPdnSZxvZnec2HmNJueK2L1E11ltnPycttaYpFWrXq6euMWUfItsmVhZNOdS7IurDN5/hjpTMsFTmImObSxbSMiaya0/qPpteXZEmLeY1sWW54wT6xdlUXCC13hrFySUnl286lakhXabe1tssqFDjS2Opwh+YYCSyATDmUlLCzqcb+/v51dZJ5pfMqEzd8xkGIamxVAFV1ZXRQRGu35PgxAjR29P5axOZclTF4uEYsFTlzVlWIyUyvlZFIaS1ypUXMyehv5/4yG0Fn2Pr+89wsFjksFjmliIyku+ouFjdvl0XO9/5GVjY4JUpPNlBYWI+Rs9hZNCqM/f7EhmYAAH8hDjJHOmUzTKlDXsWy5msAAFU1JTnBrMeCisyXYT44NTdmbKqr12qx+f5kXIe5srZjlzvty7FLiMhYVHhpiUauhHZJKDdFKUeQt1ijjaVacrhJibxOl9Fmye6yeGnT9pHx1bY8RjPa0LyiXul6AAAAyHRSTlP+//7//v7+4////BD/Xv5j/6Eo//////7/gfj//gn//wL/n/8G//0CAneD//////84JpRotP8NAPv//mf+///////+///+///+///+/1b////////+///+/v///v7+/v///9D////////+/v//FP7+/////7D//y///v8F/v+T//8D/v7/B/////8t/////v////3//09u//8U///+/f3+//7//wKI/f///wP9/////f7//////////v7//v3//////////v/+/4YQSpUAACcHSURBVHja7Z2JXxNZuvcDCm7t1u30NtPTc2fu3P19731XKiGEgAkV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",
	["Sticky Bomb"] = "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAMAAABlApw1AAACWFBMVEVpXVNdXTSe22CblmXa3mzx1JGWaWDv6Ovfo1mkoCwLBhmroJ1UlCLdn4oaFiL6+vq33I85H0FuOy+Pdovx8PEvIEnKrcIgDTHl4ODDbQZWTmByhFo4KkhqAACcYxqBeIy0r7SbmKG9ucO9sMHGfWPX1jgAAP9sZHi4s77AvMQAAADjuBYuFjr9/PUYCSzcyq/95ynj2su0dEdpqjXm1Lera0X62CqSVjVxtjn1yBn91hzw5tGqZBfYig7xxisWCCskDDfMh1HGqKvQtbHPlhWxlpnXpxb+9DPsuSfdsxWPx1EqFDe1mqS1djIXCSz89taRWUq8oaav+W8tFTkWCC79+3G0hhfklRX650v///9biDHgza+yaifTqCqyhipllTfxqBr++U3EeDhUAFTCe054tkT9/JLZtSwtFTkqEzf12kZzR0zomWfXyMuJuVGiXRHqlyjKiC/MlyvWk1Td1sr7/Kmr5musehM1ATZIKkUuFjdXNUvQ+pF3p0csFTkAAFUAAH+XZU4tFTmVdzDtqSrx6eimi5HwpnHNtsbwxpHMegr+5BwhDjKr2GvSt5HhjQ0dCDY4IzuETDXVlWi2hE3U1LZWeTSS1VTQh2dkPEl8xEOcWg7J6Yv///9ymkm2lS+4o5HmllrGqI9jjDV4wzywh3L052z45rZIKDmPZjAVFS1clS+zl0qwxo/xt3bTt0pyZjqETEeVdE2Vtm6xdmPSqEvlijE3HUE7Nzh/AH94WTeahorqx1GCqEyYyWeiWzjTtXXXwzDwuEbxu4f9/f3+/v5UODpriUjmvCwOAAAAyHRSTlP+/v/////+5v//Zf///x5R//3+/pQS/4wQ/xf/bgL/iw9lsv///wGBjqIA//v+Z/////////////////////9X/f/+///+//////+u//8u//7//80T/////wX////+//////8D/////y+Q//7//v////////////8G/RP9//9vAwL+T/7//////v///4z////9/f///v/+//79////MP/////////////9/gz//////////v/+///9/gL+/v//////////cLf9/paFl0IAACC2SURBVHja7Z2HX1NZ1+9Ds44zTn/Kfdt93/cWckIgjYSQXghJgCAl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",
}
local iconCache = {}

local function decode64(data)
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local values = {}
	for i = 1, 64 do
		values[string.byte(alphabet, i)] = i - 1
	end
	local out, buffer, bits = {}, 0, 0
	for i = 1, #data do
		local value = values[string.byte(data, i)]
		if value then
			buffer = buffer * 64 + value
			bits = bits + 6
			if bits >= 8 then
				bits = bits - 8
				local byte = math.floor(buffer / 2 ^ bits)
				buffer = buffer - byte * 2 ^ bits
				table.insert(out, string.char(byte))
			end
		end
	end
	return table.concat(out)
end

-- в executor иконка сохраняется в файл и подключается через getcustomasset
local function iconAsset(name)
	if iconCache[name] == nil then
		iconCache[name] = false
		local data = ICON_DATA[name]
		local getAsset = getcustomasset or getsynasset
		if data and writefile and getAsset then
			local ok, asset = pcall(function()
				local file = "habitat_icon_" .. name:gsub("%W", "") .. "_v2.png"
				writefile(file, decode64(data))
				return getAsset(file)
			end)
			iconCache[name] = ok and asset or false
		end
	end
	return iconCache[name]
end

local function make(class, parent, props)
	local object = Instance.new(class)
	for key, value in pairs(props) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function corner(object, radius)
	make("UICorner", object, { CornerRadius = UDim.new(0, radius) })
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

local function makeViewport(parent)
	local view = make("ViewportFrame", parent, {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(185, 178, 205),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = V(1, -1.5, 0.5),
		ZIndex = 3,
	})
	local camera = make("Camera", view, { FieldOfView = 30 })
	view.CurrentCamera = camera
	return view, camera
end

local function fillIcon(holder, item)
	local asset = iconAsset(item.Name)
	if asset or item.TextureId ~= "" then
		make("ImageLabel", holder, {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = asset or item.TextureId,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 3,
		})
		return
	end
	-- запасной вариант без getcustomasset: 3D-модель
	local view, camera = makeViewport(holder)
	if item.Name == TOOL_NAME then
		buildWindyCannon(view, false, 0.75)
		local focus = V(0, 0.75, -1.05)
		camera.CFrame = CFrame.lookAt(focus + V(-0.78, 0.3, -0.72).Unit * 8, focus)
		return
	end
	local low, high
	for _, part in ipairs(item:GetDescendants()) do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local copy = part:Clone()
			if copy then
				for _, child in ipairs(copy:GetChildren()) do
					if child:IsA("WeldConstraint") or child:IsA("Weld") then
						child:Destroy()
					end
				end
				copy.Anchored = true
				copy.Parent = view
				local half = copy.Size / 2
				low = low and low:Min(copy.Position - half) or copy.Position - half
				high = high and high:Max(copy.Position + half) or copy.Position + half
			end
		end
	end
	if low then
		local focus = (low + high) / 2
		camera.CFrame = CFrame.lookAt(focus + V(-0.3, 0.25, -1).Unit * (high - low).Magnitude * 1.5, focus)
	else
		make("TextLabel", holder, {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = item.Name,
			TextColor3 = WHITE, Font = Enum.Font.GothamBold, TextSize = 13, TextWrapped = true, ZIndex = 3,
		})
	end
end

local function toggle(item)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local held = item.Parent == character
	humanoid:UnequipTools()
	if not held then
		humanoid:EquipTool(item)
	end
end

local function makeSlot(item)
	order = order + 1
	local card = make("TextButton", bar, {
		Name = item.Name, LayoutOrder = order, Size = UDim2.fromOffset(CARD, CARD),
		BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
	})
	local body = make("Frame", card, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = LILAC,
	})
	corner(body, 15)
	local scale = make("UIScale", body, {})
	local inner = make("Frame", body, {
		Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -10),
		BackgroundColor3 = WHITE, ZIndex = 2,
	})
	corner(inner, 11)
	make("UIGradient", inner, {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(112, 78, 166), Color3.fromRGB(78, 50, 124)),
	})
	local cannon = item.Name == TOOL_NAME
	local holder = make("Frame", body, {
		AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1,
		Position = UDim2.new(0.5, 0, 0.5, cannon and -4 or 0), Size = UDim2.new(1, -8, 1, -8), ZIndex = 3,
	})
	fillIcon(holder, item)

	local slot = {
		card = card, body = body, scale = scale, holder = holder, item = item, cannon = cannon,
		pop = spring(260, 17), lift = spring(220, 18), shake = spring(600, 11), tilt = spring(200, 11),
	}
	slot.pop.x = -0.6

	if cannon then
		-- бак: по одному делению на выстрел
		slot.segments = {}
		local count = math.floor(MAX_AIR / SHOT_COST)
		local row = make("Frame", body, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -18, 0, 8), BackgroundTransparency = 1, ZIndex = 4,
		})
		for i = 1, count do
			local back = make("Frame", row, {
				Position = UDim2.new((i - 1) / count, 1, 0, 0), Size = UDim2.new(1 / count, -2, 1, 0),
				BackgroundColor3 = Color3.fromRGB(46, 26, 82), BorderSizePixel = 0, ZIndex = 4,
			})
			corner(back, 4)
			local fill = make("Frame", back, {
				Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2),
				BorderSizePixel = 0, ZIndex = 5,
			})
			corner(fill, 3)
			local glint = make("Frame", fill, {
				Position = UDim2.fromOffset(2, 1), Size = UDim2.new(0.5, 0, 0, 1),
				BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 6,
			})
			slot.segments[i] = { fill = fill, glint = glint }
		end
	end

	card.Activated:Connect(function()
		slot.pop.v = -6
		toggle(item)
	end)
	slots[item] = slot
end

local function sparkleBurst(slot)
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		local star = make("TextLabel", slot.card, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Text = "✦",
			TextColor3 = (i % 2 == 0) and WHITE or DOME, TextSize = 20, Font = Enum.Font.GothamBold, ZIndex = 10,
		})
		TweenService:Create(star, TweenInfo.new(0.55, Enum.EasingStyle.Quad), {
			Position = UDim2.new(0.5, math.cos(a) * 66, 0.5, math.sin(a) * 66),
			TextTransparency = 1, Rotation = 180,
		}):Play()
		Debris:AddItem(star, 0.6)
	end
end

local flash = 0
local function hudEvent(name)
	for _, slot in pairs(slots) do
		if slot.cannon then
			if name == "shot" then
				slot.tilt.v = 260
				slot.pop.v = 3.5
			elseif name == "empty" then
				slot.shake.v = 420
			elseif name == "pump" then
				slot.pop.v = 2.6
				slot.tilt.v = -120
			elseif name == "full" then
				flash = 1
				slot.pop.v = 5
				sparkleBurst(slot)
			end
		end
	end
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

local function updateSlots(dt)
	local now = os.clock()
	flash = math.max(0, flash - dt * 2)
	for item, slot in pairs(slots) do
		local held = item.Parent == player.Character
		local lift = stepSpring(slot.lift, held and -10 or 0, dt)
		slot.scale.Scale = 1 + stepSpring(slot.pop, held and 0.07 or 0, dt)
		slot.body.Position = UDim2.new(0.5, stepSpring(slot.shake, 0, dt), 0.5, lift)
		slot.holder.Rotation = stepSpring(slot.tilt, held and math.sin(now * 2) * 2.5 or 0, dt)
		slot.body.BackgroundColor3 = (held and WHITE or LILAC):Lerp(DOME, flash)

		if slot.segments then
			local amount = air / SHOT_COST
			local low = not reload and amount <= 1
			for i, segment in ipairs(slot.segments) do
				local part = math.clamp(amount - (i - 1), 0, 1)
				segment.fill.Visible = part > 0.02
				segment.glint.Visible = part > 0.6
				segment.fill.Size = UDim2.new(part, -2 * part, 1, -2)
				segment.fill.BackgroundColor3 = low and Color3.fromRGB(255, 140, 105)
					or Color3.fromRGB(125, 218, 255):Lerp(WHITE, flash)
			end
		end
	end
end

local function buildHotbar()
	hotbar = make("ScreenGui", nil, { Name = "HabitatHotbar", ResetOnSpawn = false, DisplayOrder = 10 })
	bar = make("Frame", hotbar, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, 0, 0, CARD), BackgroundTransparency = 1,
	})
	make("UIListLayout", bar, {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14),
	})
	hotbar.Parent = player:WaitForChild("PlayerGui")
	setCoreBackpack(false)
end

local KEYS = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }

table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local index
	for i, name in ipairs(KEYS) do
		if input.KeyCode == Enum.KeyCode[name] then
			index = i
		end
	end
	if not index then
		return
	end
	local list = {}
	for _, slot in pairs(slots) do
		table.insert(list, slot)
	end
	table.sort(list, function(a, b)
		return a.card.LayoutOrder < b.card.LayoutOrder
	end)
	if list[index] then
		toggle(list[index].item)
	end
end))

---------------------------------------------------------------- Запуск
local function companionTarget(root)
	local look = root.CFrame.LookVector
	local flat = CFrame.new(root.Position, root.Position + Vector3.new(look.X, 0, look.Z))
	return flat * CFrame.new(2.5, 1.3, 1.5) * CFrame.new(0, -0.8, 1.2)
end

local function destroyOld()
	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == MODEL_NAME then
			child:Destroy()
		end
	end
	for _, container in pairs({ player:FindFirstChild("Backpack"), player.Character }) do
		for _, child in ipairs(container:GetChildren()) do
			if child.Name == TOOL_NAME and child:IsA("Tool") then
				child:Destroy()
			end
		end
	end
end

destroyOld()
companion = buildWindyCannon(workspace, false)
companion.model.Parent = nil
buildHotbar()
hudHook = hudEvent

local refreshTimer = 0

table.insert(connections, RunService.RenderStepped:Connect(function(dt)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	updateReload(dt)

	if equipped then
		if companion.model.Parent then
			companion.model.Parent = nil
		end
		if toolParts then
			local power = math.max(0, 1 - (os.clock() - lastShot) / COOLDOWN)
			toolParts.update(dt, power, air / MAX_AIR)
			updatePose(math.min(dt, 1 / 30))
		end
	else
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if placeDisplay and root and humanoid and humanoid.Health > 0 then
			companion.model.Parent = workspace
			companion.handle.CFrame = companionTarget(root)
			placeDisplay = false
		end
		if root and (companion.handle.Position - root.Position).Magnitude < 60 then
			companion.update(dt, 0, air / MAX_AIR)
		end
	end
	updateEffects(dt)

	refreshTimer = refreshTimer + dt
	if refreshTimer > 0.25 then
		refreshTimer = 0
		refreshSlots()
	end
	updateSlots(math.min(dt, 1 / 30))
end))

table.insert(connections, player.CharacterAdded:Connect(function(character)
	onUnequipped()
	character:WaitForChild("HumanoidRootPart", 10)
	task.wait(0.3)
	if player.Character == character then
		giveTool()
		setCoreBackpack(false)
	end
end))

env.WindyCannonCleanup = function()
	for _, c in ipairs(connections) do
		c:Disconnect()
	end
	onUnequipped()
	for _, e in ipairs(effects) do
		e.part:Destroy()
	end
	for _, p in ipairs(pool) do
		p:Destroy()
	end
	effects = {}
	pool = {}
	if tool then
		tool:Destroy()
	end
	if companion then
		companion.model:Destroy()
	end
	if hotbar then
		hotbar:Destroy()
	end
	setCoreBackpack(true)
end

if player.Character then
	giveTool()
end
