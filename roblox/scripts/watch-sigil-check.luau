--!strict
-- Exercise the actual small GUI. Sampling is in local holder pixels.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local file="roblox/src/client/WatchSigil.luau"
local Sigil=luau.load(fs.readFile(file),{debugName=file,environment={
	Instance=r.Instance,UDim2=r.UDim2,Color3=r.Color3,Vector2=r.Vector2,
}})()
local holder=r.Instance.new("Frame")
holder.Size,holder.ZIndex=r.UDim2.fromOffset(40,44),3
local neighbor=r.Instance.new("UIStroke")
neighbor.Parent=holder
local projection,masks={},{}
local expected={
	watch={Flame=1,Tongue=3,Foot=2,Heart=1,Bowl=1,Basket=1},
	recall={Shaft=1,Home=2,Staff=1,Lantern=1,Silk=1},
	walls={Bar=3,Tooth=3,Tower=2,Bolt=2,Merlon=3},
	battle={Blade=2,Guard=2,Grip=2,Pommel=2,Point=2},
}
local function inert(p)
	assert(p:IsA("Frame") and p.Visible and not p.Active and not p.Selectable and not p.Interactable)
	assert(p.ZIndex==4 and p.BorderSizePixel==0)
end
local function inspect(mode,tiles)
	-- Sample actual rotated rectangles at native pixel centers, masking
	-- out the shared enamel and rim. Distinct shapes must survive in
	-- monochrome at this size, even with the entire palette discarded.
	local mask,visible,area={},{},0
	for y=0.5,43.5 do
		for x=0.5,39.5 do
			local lit=false
			local top=nil
			for i,t in tiles do
				local a=math.rad(t[6])
				local dx,dy=x-t[2],y-t[3]
				if math.abs(dx*math.cos(a)+dy*math.sin(a))<=t[4]/2 and math.abs(dy*math.cos(a)-dx*math.sin(a))<=t[5]/2 then
					lit=i>5 and 0.213*t[7]+0.715*t[8]+0.072*t[9]>95
					top=i
				end
			end
			if lit then
				area+=1
				visible[top]=(visible[top] or 0)+1
			end
			table.insert(mask,lit)
		end
	end
	local marks={}
	for index,t in tiles do
		if expected[mode][t[1]] then
			assert((visible[index] or 0)>=3,mode.." obscured "..t[1])
			marks[t[1]]=(marks[t[1]] or 0)+1
		end
	end
	for name,n in expected[mode] do assert(marks[name]==n,mode.." lost "..name) end
	assert(area>=176 and area<690,mode.." weak silhouette "..area)
	for previous,m in masks do
		local delta=0
		for i,on in mask do if m[i]~=on then delta+=1 end end
		assert(delta>=140,mode.." resembles "..previous)
	end
	masks[mode]=mask
	if require("@lune/process").args[1]~="--geometry" then print("PASS  "..mode..", "..#tiles.." inlays, "..area.." contrasting pixels") end
end
for _,mode in {"watch","recall","walls","battle"} do
	assert(Sigil.mount(holder,mode))
	local root=assert(holder.WatchSigil)
	assert(Sigil.mount(holder,mode) and holder.WatchSigil==root)
	assert(#holder:GetChildren()==2 and neighbor.Parent==holder)
	inert(root)
	assert(root.Size==holder.Size and root.BackgroundTransparency==1 and root:GetAttribute("Mode")==mode)
	local art={}
	for _,p in root:GetChildren() do
		inert(p)
		assert(#p:GetChildren()==0 and p.BackgroundTransparency==0)
		assert(p.AnchorPoint==r.Vector2.new(0.5,0.5) and p.Size.X.Scale==0 and p.Size.Y.Scale==0)
		local x,y,w,h=p.Position.X.Offset,p.Position.Y.Offset,p.Size.X.Offset,p.Size.Y.Offset
		local a=math.rad(p.Rotation)
		local rx=(math.abs(w*math.cos(a))+math.abs(h*math.sin(a)))/2
		local ry=(math.abs(w*math.sin(a))+math.abs(h*math.cos(a)))/2
		assert(p.Position.X.Scale==0 and p.Position.Y.Scale==0 and w>0 and h>0)
		assert(x-rx>=1 and x+rx<=39 and y-ry>=1 and y+ry<=43,p.Name.." spills past shield")
		local c=p.BackgroundColor3
		table.insert(art,{p.Name,p.Position.X.Offset,p.Position.Y.Offset,p.Size.X.Offset,p.Size.Y.Offset,
			p.Rotation,math.round(c.R*255),math.round(c.G*255),math.round(c.B*255)})
	end
	assert(#art<=26 and #root:GetDescendants()==#art)
	inspect(mode,art)
	table.insert(projection,art)
end
for _,mode in {"","attack","WATCH",false} do
	assert(not Sigil.mount(holder,mode) and #holder:GetChildren()==1 and neighbor.Parent==holder)
end
assert(holder.Size==r.UDim2.fromOffset(40,44) and holder.ZIndex==3)
if require("@lune/process").args[1]=="--geometry" then print(require("@lune/serde").encode("json",projection)) end
