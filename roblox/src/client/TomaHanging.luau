--!strict
-- The west wall holds a linen field map. Its lower panel is the approach
-- only, from V to GATE. A thread lasts as long as this local visit.
local Hanging = {}
local cf, turn, v, rgb = CFrame.new, CFrame.Angles, Vector3.new, Color3.fromRGB
local walnut, copper = rgb(68,39,25), rgb(170,91,43)
local pine, velvet = rgb(26,62,56), rgb(30,88,75)
local gold, flax, ivory = rgb(236,158,48), rgb(221,179,108), rgb(250,224,169)
local function sew(parent: Model, name: string, at: CFrame, size: Vector3, color: Color3, material: Enum.Material?): Part
	local part=Instance.new("Part")
	part.Name,part.CFrame,part.Size,part.Color=name,at,size,color
	part.Anchored,part.CanCollide,part.CanQuery,part.CanTouch,part.CastShadow=true,false,false,false,false
	part.Material=material or Enum.Material.Fabric
	part.TopSurface,part.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
	part.Parent=parent
	return part
end

function Hanging.mount(home: Model, actor: Model): any?
	local hall=home:FindFirstChild("B_hq")
	local wall=hall and hall:FindFirstChild("WallLeft")
	if not wall or not wall:IsA("BasePart") or wall.Size.Y < 9 or wall.Size.Z < 30 then return nil end
	local at=wall.CFrame*cf(wall.Size.X/2,5.26-wall.Size.Y/2,8.2)*turn(0,math.pi/2,0)
	local cloth=Instance.new("Model")
	cloth.Name="FieldCloth"
	local function stitch(name: string, x: number, y: number, z: number, w: number, h: number, d: number, color: Color3, angle: number?)
		return sew(cloth,name,at*cf(x,y,z)*turn(0,0,angle or 0),v(w,h,d),color)
	end
	local bar=sew(cloth,"Rod",at*cf(0,3.47,.21),v(6.7,.146,.146),walnut,Enum.Material.Wood)
	bar.Shape=Enum.PartType.Cylinder
	stitch("Ground",0,0,.13,5.48,6.28,.11,pine)
	stitch("Green",0,.06,.197,5.13,5.89,.043,velvet)
	for _,s in {-1,1} do
		sew(cloth,"Socket",at*cf(s*3.03,3.47,.125),v(.23,.36,.25),copper,Enum.Material.Metal)
		stitch("Finial",s*3.35,3.47,.21,.31,.31,.31,gold).Shape=Enum.PartType.Ball
		stitch("Edge",s*2.48,.07,.24,.053,5.76,.05,flax)
		stitch("Tower",s*1.05,.1,.247,.4,.67,.051,flax)
		stitch("Crown",s*1.05,.5,.265,.55,.17,.063,ivory)
		stitch("Wall",s*.76,-.15,.257,1.04,.15,.06,flax)
		stitch("Pier",s*.21,-.06,.277,.12,.45,.06,ivory)
		for i=0,2 do
			stitch("Pinion",s*(.86-i*.16),2.14-.28*i,.25,1.58-.32*i,.19,.048,if i==0 then ivory else gold,s*.39)
		end
		stitch("Tail",s*.115,1.16,.26,.16,.44,.06,copper,s*.35)
	end
	for i=-2,2 do
		stitch("Loop",i*1.13,3.30,.21,.34,.54,.17,copper)
		stitch("Hem",i*1.12,-3.08,.14,.62,.62,.09,pine,math.pi/4)
		stitch("Knot",i*1.12,-3.24,.217,.14,.14,.06,gold,math.pi/4)
	end
	stitch("Breast",0,1.8,.3,.46,.46,.05,gold,math.pi/4)
	stitch("Head",0,2.21,.31,.3,.34,.06,ivory)
	stitch("Beak",.185,2.19,.32,.19,.13,.05,gold,-.31)
	stitch("Flag",0,-2.55,.3,.25,.25,.06,ivory,math.pi/4)
	cloth.Parent=actor
	local thread: Model?=nil
	return function(route: any)
		if actor.Parent~=home or cloth.Parent~=actor or wall.Parent~=hall then return false end
		-- Preserve the direction and position of the actual accepted bend.
		local start, bend, finish = route[1],route[2],route[3]
		local function project(point)
			return v((point.x-start.x)*.047,-2.55+(point.y-start.y)/(finish.y-start.y)*2.4,.316)
		end
		local a,b,c=project(start),project(bend),project(finish)
		local path=Instance.new("Model")
		path.Name="SafePassage"
		local function leg(p,q)
			sew(path,"Braid",at*CFrame.lookAt((p+q)/2,q,v(0,0,1)),v(.10,.07,(p-q).Magnitude),gold)
		end
		leg(a,b)
		leg(b,c)
		sew(path,"Turn",at*cf(b+v(0,0,.045))*turn(0,0,math.pi/4),v(.22,.22,.063),ivory)
		if thread then thread:Destroy() end
		thread,path.Parent=path,cloth
		return true
	end
end
return Hanging
