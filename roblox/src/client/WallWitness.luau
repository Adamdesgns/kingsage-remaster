--!strict
-- A single revealed wall receipt as an enamel and carved-wood relief.
-- No route, survivor count, keep result or later squad is consulted.
local Witness={}
local v,cf,turn,rgb=Vector3.new,CFrame.new,CFrame.Angles,Color3.fromRGB
local cylinder,ball=Enum.PartType.Cylinder,Enum.PartType.Ball
local vertical=turn(0,0,math.pi/2)
local ink,steel,indigo=rgb(27,31,49),rgb(72,78,98),rgb(40,56,91)
local stone,ivory,gilt=rgb(199,161,110),rgb(255,231,179),rgb(231,163,62)
local oak,cedar,bark=rgb(128,70,43),rgb(173,99,51),rgb(84,47,37)
local sea,ruby,coal=rgb(39,97,106),rgb(166,40,50),rgb(77,54,53)
local SCALE=0.24
local BUDGET=90

local function validPoint(p: any,expected: any)
	return type(p)=="table" and p.x==expected.x and p.y==expected.y
end
local function read(config: any,events: any,shown: number): any?
	if type(config)~="table" or type(events)~="table" or type(shown)~="number"
		or not (shown>=2 and shown<=32 and shown%1==0) then return nil end
	local gate,west,east=config.GATE,config.WEST_TOWER,config.EAST_TOWER
	local grid,wall=config.GRID_SIZE,config.FRONT_WALL_Y
	if type(gate)~="table" or type(west)~="table" or type(east)~="table" or type(config.SQUADS)~="table"
		or type(grid)~="number" or type(wall)~="number" or type(gate.x)~="number"
		or type(gate.openingHalfWidth)~="number" or type(west.x)~="number" or type(east.x)~="number"
		or not (wall>0 and wall<grid and west.y==wall and east.y==wall and gate.y==wall
			and west.x>=0 and west.x<gate.x-gate.openingHalfWidth and gate.openingHalfWidth>0
			and gate.x+gate.openingHalfWidth<east.x and east.x<=grid and grid<math.huge) then return nil end
	local order: {[string]: number}={vanguard=1,archers=2,riders=3}
	local features: {[string]: any}={gate=gate,westTower=west,eastTower=east}
	local state: any={}
	local lastSquad=0
	-- Never use #events, ipairs or a look-ahead at the next slot.
	for i=1,shown do
		local e=events[i]
		if type(e)~="table" then return nil end
		local code,key=e.code,e.feature
		local squad=order[e.squad]
		if e.phase=="approach" then
			if state.gate~=nil or not squad then return nil end
			if code=="towerFire" then
				if (key~="westTower" and key~="eastTower") or (e.position~=nil and not validPoint(e.position,features[key])) then return nil end
			elseif code~="outsideTowerRange" then return nil end
		elseif e.phase~="wall" then
			return nil
		elseif code=="objectiveWon" or code=="objectiveHeld" or code=="objectiveSkipped" then
			if lastSquad~=0 or e.squad~=nil or not features[key] or state[key]~=nil or (key~="gate" and state.gate==nil)
				or (key=="westTower" and state.eastTower~=nil) or (key~="gate" and code=="objectiveSkipped")
				or (e.position~=nil and not validPoint(e.position,features[key])) then return nil end
			state[key]=code=="objectiveWon"
		elseif code=="enteredFort" or code=="blockedAtWall" then
			local p=e.position
			if e.feature~=nil or not squad or squad<=lastSquad or state.gate==nil or type(p)~="table" or p.y~=wall
				or type(p.x)~="number" or not (p.x>=0 and p.x<=grid) then return nil end
			local distance=math.abs(p.x-gate.x)
			-- Earlier reports rounded to tenths. Both verdicts can land
			-- on the very same post. Preserve the actual recorded side.
			if code=="enteredFort" then
				if not state.gate or distance>gate.openingHalfWidth then return nil end
			elseif state.gate and distance<gate.openingHalfWidth then return nil end
			lastSquad=squad
			if i==shown then
				local definition=config.SQUADS[squad]
				if type(definition)~="table" or definition.id~=e.squad or type(definition.color)~="table" then return nil end
				local tint=definition.color
				for k=1,3 do
					if type(tint[k])~="number" or not (tint[k]>=0 and tint[k]<=255) then return nil end
				end
				state.color=rgb(tint[1],tint[2],tint[3])
				state.squad,state.x,state.inside=e.squad,p.x,code=="enteredFort"
				return state
			end
		else
			return nil
		end
	end
	return nil
end

function Witness.mount(parent: Frame,config: any,events: any,shown: number,width: number,_pulse: boolean): boolean
	local old=parent:FindFirstChild("WallWitness")
	if old and old:IsA("ViewportFrame") then old:Destroy() end
	if type(width)~="number" or not (width>=212 and width<math.huge) then return false end
	local state=read(config,events,shown)
	if not state then return false end

	local view=Instance.new("ViewportFrame")
	view.Name,view.Active,view.ZIndex="WallWitness",false,parent.ZIndex+1
	view.Size=UDim2.new(1,0,0,112)
	view.BackgroundColor3,view.BorderSizePixel=ink,0
	view.Ambient,view.LightColor=rgb(143,153,182),rgb(255,221,164)
	view.LightDirection=v(-0.65,-1,-0.52).Unit

	local opening=config.GATE.openingHalfWidth*SCALE
	local west=(config.WEST_TOWER.x-config.GATE.x)*SCALE
	local east=(config.EAST_TOWER.x-config.GATE.x)*SCALE
	local x=(state.x-config.GATE.x)*SCALE
	local z=if state.inside then -4.02 else 3.866
	-- Keep the fixed gate scale at ordinary distances. Outlying reports
	-- expand the lens and shift it, never the reported position itself.
	local left,right=math.min(west-1.94,x-1.35),math.max(east+1.94,x+1.35)
	local shift=(left+right)/2
	local focal=math.min(243,(width-9)*17.28/(right-left))
	local camera=Instance.new("Camera")
	camera.FieldOfView=math.deg(2*math.atan(56/focal))
	camera.CFrame=CFrame.lookAt(v(shift,15.6,16.2),v(shift,1.124,0))
	camera.Parent,view.CurrentCamera=view,camera

	local count=0
	local function piece(name: string,at: CFrame,size: Vector3,tint: Color3,shape: Enum.PartType?): Part
		count+=1
		assert(count<=BUDGET,"Wall witness exceeded its budget")
		local p=Instance.new("Part")
		p.Name,p.Size,p.CFrame,p.Color=name,size,at,tint
		p.Anchored,p.CanTouch,p.CanQuery,p.CanCollide,p.CastShadow=true,false,false,false,false
		p.Shape,p.Material=shape or Enum.PartType.Block,Enum.Material.SmoothPlastic
		p.Parent=view
		return p
	end
	local function disc(name: string,cx: number,y: number,cz: number,d: number,h: number,tint: Color3)
		piece(name,cf(cx,y,cz)*vertical,v(h,d,d),tint,cylinder)
	end
	-- The dark approach and pale court meet precisely at the sill.
	-- The causeway is a road, never an invented route or survivor trail.
	piece("Field",cf(0,-0.144,3.42),v(32,0.288,6.84),rgb(43,72,75))
	piece("Court",cf(0,-0.146,-3.42),v(32,0.292,6.84),rgb(58,78,99))
	piece("Causeway",cf(0,0.018,0),v(2*opening,0.036,13.53),rgb(120,112,99))
	for _,side in {-1,1} do
		piece("Inlay",cf(side*(opening-0.099),0.045,0),v(0.105,0.021,13.52),stone)
		piece("Border",cf(0,-0.251,side*6.883),v(32,0.522,0.159),gilt)
	end
	for _,stoneZ in {-5.1,-2.77,-1.28,1.59,2.92,5.36} do
		piece("Joint",cf(0,0.035,stoneZ),v(2*opening-0.263,0.012,0.056),coal)
	end
	piece("Threshold",cf(0,0.067,0),v(opening*2,0.077,0.613),if state.gate then ivory else coal)

	for _,s in {-1,1} do
		local name=if s<0 then "West" else "East"
		piece("Kerb",cf(s*8.539,0.119,-6.544),v(13.35,0.238,0.481),steel)
		piece("Coping",cf(s*8.539,0.256,-6.544),v(13.41,0.101,0.552),stone)
		local cx=if s<0 then west else east
		local won=state[if s<0 then "westTower" else "eastTower"]
		-- The continuous backing runs past the last board column on
		-- both sides, including underneath a tower with its flag down.
		local endX=(if s<0 then config.GATE.x else config.GRID_SIZE-config.GATE.x)*SCALE+1.48
		local span=endX-opening
		local middle=s*(opening+span*0.5)
		piece(name.."Palisade",cf(middle,0.771,0),v(span,1.542,0.742),cedar)
		piece("Rail",cf(middle,0.613,0.391),v(span,0.236,0.223),bark)
		piece("WallWalk",cf(middle,1.552,0),v(span,0.177,1.078),oak)
		for _,offset in {2.81,3.658,6.89,7.867,8.851,9.87,10.918,11.94,12.929} do
			local h=if offset<7 then 2.108 else 1.99
			disc("Stake",s*offset,h*0.5,0.194,0.517,h,stone)
		end

		-- A quiet tower keeps its masonry. Its pennon lies on the
		-- deck instead of proclaiming an unreported change of owner.
		disc(name.."Foot",cx,0.206,0,2.834,0.412,coal)
		disc(name.."Tower",cx,1.599,0,2.397,2.451,stone)
		piece("Slit",cf(cx,1.874,1.205),v(0.232,0.888,0.083),ink)
		disc("Band",cx,2.766,0,2.698,0.245,gilt)
		disc(name.."Deck",cx,2.998,0,2.865,0.27,ivory)
		for _,u in {-1,1} do
			piece("Merlon",cf(cx+u*1.046,3.33,0),v(0.471,0.428,0.819),stone)
		end
		if won then
			piece(name.."FallenStaff",cf(cx,3.221,0.415),v(1.782,0.154,0.149),bark)
			piece(name.."Struck",cf(cx-0.046,3.207,-0.038),v(1.398,0.136,0.918),ruby)
			piece("Fold",cf(cx+0.282,3.319,-0.038),v(0.18,0.103,0.93),coal)
		else
			piece(name.."Staff",cf(cx-0.509,4.035,0.018),v(0.134,1.845,0.131),bark)
			local flag=cf(cx-0.505,4.482,0.018)*turn(0,-0.253,-0.092)
			piece(name.."Pennon",flag*cf(0.659,0,0),v(1.314,0.798,0.114),ruby)
			piece("Pin",flag*cf(0.576,0,0.087)*turn(0,0,math.pi/4),v(0.344,0.344,0.088),ivory)
		end

		local pier=s*(opening+0.428)
		piece(name.."Post",cf(pier,1.197,0),v(0.856,2.394,1.457),ivory)
		piece("PostCap",cf(pier,2.447,0),v(0.986,0.263,1.602),gilt)
		piece("Finial",cf(pier,2.743,0)*turn(0,0,math.pi/4),v(0.292,0.292,0.292),bark)
		local door=s*opening*(if state.gate then 1.5 else 0.5)
		piece(name.."Leaf",cf(door,1.072,0.934),v(opening,2.144,0.252),bark)
		for _,level in {0.357,1.845} do
			piece("Iron",cf(door,level,1.091),v(opening-0.122,0.176,0.123),steel)
		end
	end
	if not state.gate then
		piece("Bolt",cf(0,1.176,1.148),v(2.355,0.274,0.211),gilt)
		piece("Lock",cf(0,1.086,1.282)*turn(0,0,math.pi/4),v(0.567,0.567,0.152),ivory)
	end

	-- One physical standard for the selected receipt. All three signs
	-- use their planner colours and their own high-contrast carving.
	local color=state.color
	disc("Shadow",x,0.053,z,2.211,0.106,ink)
	disc("Foot",x,0.153,z,2.042,0.117,ivory)
	disc(state.squad,x,0.269,z,1.828,0.151,color)
	local flag=cf(x,1.291,z)*turn(-0.492,0,0)
	piece("Staff",cf(x,1.101,z-0.408),v(0.151,1.851,0.15),oak)
	piece("Crosspiece",flag*cf(0,0.883,0),v(1.997,0.151,0.158),ivory)
	piece("Backing",flag*cf(0,0.136,-0.02),v(1.759,1.588,0.157),ivory)
	piece("Standard",flag*cf(0,0.134,0),v(1.61,1.518,0.177),color)
	piece("Tail",flag*cf(0,-0.485,0)*turn(0,0,math.pi/4),v(0.791,0.791,0.158),color)
	local badge=flag*cf(0,0.136,0.118)
	local function mark(at: CFrame,w: number,h: number)
		piece("Emblem",badge*at,v(w,h,0.08),ivory)
	end
	if state.squad=="archers" then
		mark(cf(),0.153,1.083)
		mark(cf(0,0.401,0)*turn(0,0,math.pi/4),0.441,0.441)
		for _,s in {-1,1} do mark(cf(0.139*s,-0.413,0)*turn(0,0,s*0.58),0.174,0.391) end
	elseif state.squad=="vanguard" then
		for _,s in {-1,1} do mark(cf(s*0.223,0,0)*turn(0,0,-s*0.4),0.24,1.23) end
	else
		mark(cf(0.122,-0.056,0)*turn(0,0,-0.289),0.428,1.17)
		mark(cf(-0.123,0.268,0)*turn(0,0,0.356),0.886,0.396)
		mark(cf(0.011,0.498,0)*turn(0,0,0.22),0.183,0.299)
		piece("Eye",badge*cf(-0.112,0.322,0.069),v(0.154,0.154,0.083),ink,ball)
	end
	-- Static by design. Rewind discards the previous scene.
	view.Parent=parent
	return true
end
return Witness
