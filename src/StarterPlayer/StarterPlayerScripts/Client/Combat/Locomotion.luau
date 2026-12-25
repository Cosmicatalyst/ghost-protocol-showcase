--[==[
	Locomotion (client only)
	Replaces Roblox's default animations for every player: idle, walk/run,
	strafe, jump, fall, landing and slide, all procedural. Weapon arm poses are
	layered on top by ThirdPersonWeapons.
]==]

local Locomotion = {}

local rad = math.rad

local function approach(a, b, rate, dt)
	return a + (b - a) * (1 - math.exp(-rate * dt))
end

-- Set a joint using directions relative to the body (X right, Y up, -Z forward),
-- which works for R6 and R15 joint orientations alike.
local function set(joints, name, rotation, offset)
	local j = joints[name]
	if not j then return end
	local frame = j.c0.Rotation
	j.joint.Transform = frame:Inverse() * (CFrame.new(offset or Vector3.zero) * rotation) * frame
end

-- positive angle swings a hanging limb forward
local function swing(angle)
	return CFrame.Angles(rad(angle), 0, 0)
end

local function isAirborne(character, humanoid, root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local height = root.Size.Y / 2 + (humanoid.RigType == Enum.HumanoidRigType.R6 and 2 or humanoid.HipHeight)
	return workspace:Raycast(root.Position, Vector3.new(0, -(height + 0.7), 0), params) == nil
end

function Locomotion.Apply(state, joints, character, humanoid, root, sliding, dt)
	-- Stop any Roblox animation tracks that are still playing
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			track:Stop(0)
		end
	end

	local velocity = root.AssemblyLinearVelocity
	local flat = root.CFrame:VectorToObjectSpace(Vector3.new(velocity.X, 0, velocity.Z))
	local speed = flat.Magnitude
	local airborne = isAirborne(character, humanoid, root)

	state.move = approach(state.move or 0, airborne and 0 or math.clamp(speed / 16, 0, 1.3), 10, dt)
	state.air = approach(state.air or 0, airborne and 1 or 0, 14, dt)
	state.slide = approach(state.slide, sliding and 1 or 0, sliding and 14 or 8, dt)
	if state.wasAirborne and not airborne then state.land = 1 end
	state.wasAirborne = airborne
	state.land = approach(state.land or 0, 0, 7, dt)

	-- Strafe by turning the hips; run the cycle backwards when retreating
	local yaw, direction = 0, 1
	if speed > 1 then
		yaw = math.atan2(-flat.X, -flat.Z)
		if math.abs(yaw) > rad(100) then
			yaw -= math.sign(yaw) * math.pi
			direction = -1
		end
		yaw = math.clamp(yaw, rad(-60), rad(60))
	end
	local r6 = humanoid.RigType == Enum.HumanoidRigType.R6
	state.legYaw = approach(state.legYaw, r6 and 0 or yaw * (1 - state.slide), 10, dt)
	state.phase = (state.phase or 0) + dt * math.min(speed, 26) * 0.55 * direction

	local move, air, slide, land = state.move * (1 - state.slide), state.air, state.slide, state.land
	local ground = (1 - air) * (1 - slide)
	local s, c = math.sin(state.phase), math.cos(state.phase)
	local rising = math.clamp(velocity.Y / 30, -1, 1)
	local breathe = math.sin(os.clock() * 1.8) * (1 - math.min(move, 1))
	local run = math.clamp((speed - 16) / 8, 0, 1)

	-- Pelvis
	local bob = math.abs(c) * 0.16 * move - 0.08 * move - 0.35 * land - 1.4 * slide
	local pelvis = CFrame.Angles(rad(-6 * move - 8 * run + 24 * slide), state.legYaw, rad(s * 3 * move))
	set(joints, r6 and "RootJoint" or "Root", pelvis, Vector3.new(0, bob, 0))

	local function leg(side, sign)
		local wave = s * sign
		local hip = wave * (36 + 8 * run) * move
		local knee = -math.max(c * sign, 0) * 65 * move - 8 * move
		-- jump: tuck one leg more than the other
		hip = hip * (1 - air) + air * (sign > 0 and 45 or 5 + 10 * rising)
		knee = knee * (1 - air) + air * (sign > 0 and -70 or -35)
		-- landing crouch
		hip += 25 * land * ground
		knee -= 50 * land * ground
		-- slide: right leg extended, left leg tucked
		hip = hip * (1 - slide) + slide * (sign > 0 and 62 or 40)
		knee = knee * (1 - slide) + slide * (sign > 0 and -12 or -105)
		if r6 then
			set(joints, side .. " Hip", swing(hip + knee * 0.2))
		else
			set(joints, side .. "Hip", swing(hip))
			set(joints, side .. "Knee", swing(knee))
			set(joints, side .. "Ankle", swing(-(hip + knee) * 0.5 * ground))
		end
	end
	leg("Right", 1)
	leg("Left", -1)

	-- Upper body (visible while holstered; the weapon pose overrides the arms)
	local function arm(side, sign)
		local angle = -s * sign * 35 * move + air * 40 + slide * 20 + breathe * 2
		local out = CFrame.Angles(0, 0, rad(sign * (5 + 15 * air)))
		if r6 then
			set(joints, side .. " Shoulder", out * swing(angle))
		else
			set(joints, side .. "Shoulder", out * swing(angle))
			set(joints, side .. "Elbow", swing(12 + 30 * move + 35 * run))
			set(joints, side .. "Wrist", CFrame.identity)
		end
	end
	arm("Right", 1)
	arm("Left", -1)

	if not r6 then
		set(joints, "Waist", CFrame.Angles(rad(breathe), -state.legYaw - rad(s * 6 * move), 0))
		set(joints, "Neck", CFrame.Angles(rad(-10 * slide), rad(s * 3 * move), 0))
	else
		set(joints, "Neck", CFrame.identity)
	end
end

return Locomotion
