--!strict
-- Small enamel shields, drawn in the holder's own 40 x 44 space.
-- The surrounding control owns the whole tap target and its wording.
local Sigil={}
local rgb=Color3.fromRGB
local gilt,brass,honey=rgb(255,215,126),rgb(155,103,53),rgb(243,148,48)
local ivory,silver,steel=rgb(255,245,206),rgb(190,217,227),rgb(109,151,175)
local field: {[string]: Color3}={
	watch=rgb(55,29,35),recall=rgb(19,51,57),
	walls=rgb(24,37,61),battle=rgb(63,23,36),
}
type Inlay=(string,number,number,number,number,Color3,number?)->()
local function brazier(tile: Inlay)
	local red,amber=rgb(244,68,34),rgb(255,144,28)
	tile("Flame",20,16,11,13,red,34)
	tile("Tongue",22,12,5,10,red,23)
	tile("Tongue",14,17,5,11,red,-20)
	tile("Tongue",26,17,4,10,red,27)
	tile("Ember",13,8,2,2,gilt,45)
	tile("Ember",29,9,2,2,honey,45)
	tile("Glow",20,18,10,10,amber,45)
	tile("Heart",20,19,6,7,ivory,36)
	tile("Foot",17,30,3,8,gilt,27)
	tile("Foot",23,30,3,8,gilt,-27)
	tile("Basket",20,26,15,4,brass)
	tile("Bowl",20,24,20,3,honey)
	tile("Rim",20,23,25,2,ivory)
	tile("Boss",20,27,4,4,gilt,45)
end
local function pennant(tile: Inlay)
	tile("Silk",21,18,22,16,rgb(33,165,150))
	tile("Hem",21,25,22,2,rgb(122,233,180))
	tile("Notch",31,18,6,6,field.recall,45)
	tile("Shaft",21,18,10,3,ivory)
	for _,s in {-1,1} do
		tile("Home",17,18+2*s,3,8,ivory,-45*s)
	end
	tile("Staff",11,20,3,24,gilt)
	tile("Collar",11,28,5,2,honey)
	tile("Lantern",11,9,7,7,honey,45)
	tile("Light",11,9,4,4,ivory,45)
	tile("Gleam",19,6,2,2,gilt,45)
end
local function portcullis(tile: Inlay)
	for _,x in {15,20,25} do
		tile("Bar",x,22,2,16,gilt)
		tile("Tooth",x,30,3,3,honey,45)
	end
	for _,y in {20,26} do tile("Bolt",20,y,19,2,honey) end
	for _,s in {-1,1} do
		tile("Tower",20+10*s,20,5,17,steel)
		tile("Edge",20+11*s,19,3,16,silver)
		tile("Plinth",20+10*s,27,6,3,silver)
	end
	tile("Lintel",20,14,26,5,silver)
	for _,x in {10,20,30} do tile("Merlon",x,10,6,5,ivory) end
	tile("Key",20,14,5,5,gilt,45)
end
local function swords(tile: Inlay)
	for _,s in {-1,1} do
		tile("Grip",20-7*s,28,2,7,honey,45*s)
		tile("Pommel",20-9*s,30,3,3,gilt,45)
		tile("Point",20+11*s,10,4,4,ivory)
		tile("Blade",20+3*s,18,5,22,if s<0 then steel else silver,45*s)
		tile("Edge",20+2*s,17,2,22,ivory,45*s)
		tile("Guard",20-5*s,26,11,2,gilt,45*s)
		tile("Ruby",20-5*s,26,3,3,rgb(174,47,42),45)
	end
	tile("Spark",20,10,4,4,gilt,45)
end
local marks: {[string]: (Inlay)->()}={watch=brazier,recall=pennant,walls=portcullis,battle=swords}
function Sigil.mount(holder: Frame, mode: string): boolean
	local draw=marks[mode]
	local old=holder:FindFirstChild("WatchSigil")
	if old and old:IsA("Frame") then
		if draw and old:GetAttribute("Mode")==mode then return true end
		old:Destroy()
	end
	if not draw then return false end
	local function frame(name: string): Frame
		local f=Instance.new("Frame")
		f.Name,f.ZIndex=name,holder.ZIndex+1
		f.BorderSizePixel,f.Active,f.Selectable,f.Interactable=0,false,false,false
		return f
	end
	local root=frame("WatchSigil")
	root.Size,root.BackgroundTransparency=UDim2.fromOffset(40,44),1
	root:SetAttribute("Mode",mode)
	local function tile(name: string,x: number,y: number,w: number,h: number,tint: Color3,angle: number?)
		local f=frame(name)
		f.AnchorPoint=Vector2.new(0.5,0.5)
		f.Position,f.Size=UDim2.fromOffset(x,y),UDim2.fromOffset(w,h)
		f.BackgroundColor3,f.Rotation=tint,angle or 0
		f.Parent=root
	end
	tile("Tip",20,26,23,23,brass,45)
	tile("Rim",20,15,34,26,brass)
	tile("Enamel",20,25,21,21,field[mode],45)
	tile("Field",20,15,31,23,field[mode])
	tile("Gilding",20,3,18,1,gilt)
	draw(tile)
	root.Parent=holder
	return true
end
return Sigil
