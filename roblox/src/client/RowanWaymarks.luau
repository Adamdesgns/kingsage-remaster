--!strict
-- Rowan lends the player his brass sun. Small splits of gold in the
-- paving lead to the next turn. At the bench the same mark opens in air.
local Marks = {}
local v, cf, turn = Vector3.new, CFrame.new, CFrame.Angles
local brass = Color3.fromRGB(235,168,70)
local fire = Color3.fromRGB(255,209,109)
local paper = Color3.fromRGB(255,242,189)
local bronze = Color3.fromRGB(69,42,25)

local function tile(model: Model, name: string, at: CFrame, size: Vector3, tint: Color3, light: boolean): Part
	local part = Instance.new("Part")
	part.Name, part.Size, part.CFrame, part.Color = name,size,at,tint
	part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery,part.CastShadow = true,false,false,false,false
	part.Material = if light then Enum.Material.Neon else Enum.Material.Metal
	part.Parent = model
	return part
end

function Marks.trail(parent: Model, center: Vector3, path: {Vector3}): (Model,(number) -> ())
	local model = Instance.new("Model")
	model.Name = "SunTrail"
	local pairsByStep: {{Part}} = {}
	local distances: {number} = {}
	local length, active = 0, 0
	for i=1,#path-1 do
		local a,b = center+path[i],center+path[i+1]
		local distance = (b-a).Magnitude
		local road = CFrame.lookAt(a,b)
		local count = math.ceil(distance/7)
		for j=1,count do
			local along = distance*(j-.5)/count
			local mark = road*cf(0,0,-along)
			local pair = {}
			table.insert(pairsByStep,pair)
			table.insert(distances,length+along)
			for _,side in {-1,1} do
				local stroke = mark*cf(.36*side,0,0)*turn(0,.86*side,0)
				tile(model,"Inlay",stroke,v(.29,.056,1.22),bronze,false)
				table.insert(pair,tile(model,"Guide",stroke*cf(0,.033,0),v(.155,.03,1.08),fire,true))
			end
		end
		length += distance
	end
	local last = cf(center+path[#path])
	for k=0,7 do
		local base = last*turn(0,k*math.pi/4,0)
		tile(model,"Seal",base*cf(0,0,-.87),v(.62,.05,.12),brass,true)
	end
	tile(model,"Sun",last*turn(0,math.pi/4,0),v(.63,.055,.63),paper,true)
	model.Parent = parent
	-- Let the steps behind the player cool to brass. Only repaint
	-- steps that change role, including on a walk back to a missed turn.
	local function follow(walked: number)
		local nextStep = 1
		while nextStep<=#distances and distances[nextStep]<walked+1.5 do nextStep+=1 end
		if active==nextStep then return end
		for i=math.max(1,math.min(active,nextStep)),math.min(#distances,math.max(active,nextStep)) do
			for _,part in pairsByStep[i] do
				part.Material = if i<nextStep then Enum.Material.Metal else Enum.Material.Neon
				part.Color = if i<nextStep then brass elseif i==nextStep then paper else fire
			end
		end
		active=nextStep
	end
	return model,follow
end

-- A plane cut in front of the blade. The original saw never changes
-- colour or transform, even if its owner or the yard disappears mid-cast.
function Marks.reveal(rack: Model, blade: BasePart)
	local model = Instance.new("Model")
	model.Name = "TrueSight"
	local base = blade.CFrame*cf(.355,0,.215)
	local ring, rays = {}, {}
	for i=1,16 do
		ring[i] = tile(model,"Halo",base,v(.421,.044,.048),fire,true)
		if i%2==0 then
			rays[i] = tile(model,"Ray",base,v(.065,if i%4==0 then .41 else .22,.055),paper,true)
		end
	end
	local glint = tile(model,"Glint",base,v(.30,.058,.055),paper,true)
	local cross = tile(model,"Star",base,v(.05,.33,.053),paper,true)
	local function show(elapsed: number, still: boolean)
		local time = if still then 1 else math.clamp(elapsed,0,1)
		local ease = 1-(1-time)^3
		local size = .42+.63*ease
		for i,part in ring do
			local axis = base*turn(0,0,i*math.pi/8+(1-ease)*.79)
			part.CFrame = axis*cf(0,size,0)
			if rays[i] then rays[i].CFrame = axis*cf(0,size+ .24,0) end
		end
		local at = blade.CFrame*cf(0,.61-1.18*ease,.15)*turn(0,0,ease*math.pi)
		glint.CFrame,cross.CFrame = at,at
	end
	show(0,true)
	model.Parent = rack
	return model, show
end
return Marks
