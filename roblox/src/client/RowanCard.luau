--!strict
-- A single short page below the orders badge. Keep the middle clear on
-- landscape screens so the player can inspect the hands and the saw.
local Card = {}
local guiService = game:GetService("GuiService")
local ink, pine, rust = Color3.fromRGB(26,32,36),Color3.fromRGB(34,81,78),Color3.fromRGB(101,49,42)
local gold, page = Color3.fromRGB(252,210,127),Color3.fromRGB(255,247,220)

local function box(parent: Instance,name: string,colour: Color3): Frame
	local obj = Instance.new("Frame")
	obj.Name,obj.BackgroundColor3,obj.BorderSizePixel,obj.ZIndex = name,colour,0,7
	obj.Parent = parent
	return obj
end
local function text(parent: Instance,name: string,px: number,colour: Color3,button: boolean?): any
	local obj: any = Instance.new(if button then "TextButton" else "TextLabel")
	obj.Name,obj.Text,obj.TextSize,obj.TextColor3 = name,"",px,colour
	obj.ZIndex,obj.BorderSizePixel,obj.TextWrapped = 9,0,true
	obj.Font = if button then Enum.Font.GothamBold else Enum.Font.GothamMedium
	if not button then
		obj.TextXAlignment = Enum.TextXAlignment.Left
		obj.BackgroundTransparency = 1
	end
	obj.Parent = parent
	return obj
end
local function round(obj: Instance)
	local edge = Instance.new("UICorner")
	edge.CornerRadius = UDim.new(0,7)
	edge.Parent = obj
end

function Card.new(parent: ScreenGui, close: ()->())
	local card = box(parent,"RowansRounds",ink)
	card.BackgroundTransparency = .045
	round(card)
	local rule = Instance.new("UIStroke")
	rule.Color,rule.Transparency,rule.Parent = gold,.45,card
	local caption = text(card,"Speaker",14,gold)
	caption.Position,caption.Size = UDim2.fromOffset(12,0),UDim2.new(1,-77,0,44)
	local body = text(card,"Line",14,page)
	body.Position = UDim2.fromOffset(12,42)
	local cancel = text(card,"Leave",13,page,true)
	cancel.Text,cancel.Size,cancel.Position,cancel.BackgroundColor3 = "Close",UDim2.fromOffset(60,44),UDim2.new(1,-60,0,0),rust
	cancel.Activated:Connect(close)
	round(cancel)
	local dial = box(card,"Bearing",ink)
	dial.Size,dial.Position,dial.AnchorPoint = UDim2.fromOffset(29,29),UDim2.fromOffset(23,25),Vector2.new(.5,.5)
	dial.BackgroundTransparency = 1
	for _,side in {-1,1} do
		local barb = box(dial,"Barb",gold)
		barb.Size,barb.Position,barb.Rotation = UDim2.fromOffset(4,19),UDim2.fromOffset(12+side*5,3),-side*33
		barb.ZIndex = 8
	end
	local first,second = nil :: TextButton?,nil :: TextButton?
	local travel = false
	local function add(name: string,label: string,colour: Color3,fn: ()->()): TextButton
		local obj = text(card,name,14,page,true)
		obj.Text,obj.BackgroundColor3 = label,colour
		round(obj)
		obj.Activated:Connect(fn)
		return obj
	end
	local function show(walking: boolean,a: string?,b: string?,act: (number)->())
		if first then first:Destroy(); first=nil end
		if second then second:Destroy(); second=nil end
		travel,dial.Visible = walking,walking
		body.Visible = not walking
		if a then first = add("Choose",a,pine,function() act(1) end) end
		if b then second = add("Other",b,Color3.fromRGB(64,63,63),function() act(2) end) end
	end
	local function layout(camera: Camera,title: string,line: string,heading: number?)
		local a,b = guiService:GetGuiInset()
		local room = camera.ViewportSize-a-b
		local narrow = room.Y < 412 and room.X >= 520
		local width = math.max(1,math.min(math.floor(room.X)-16, if travel then 266 elseif narrow then math.floor(room.X*.46) else 352))
		local high = if travel then 50 else (if width<302 then 188 else 174)
		local left = if narrow and not travel then 8 else math.floor((room.X-width)/2)
		local top = math.max(3,math.min(52,room.Y-high-5))
		card.Position,card.Size = UDim2.fromOffset(a.X+left,a.Y+top),UDim2.fromOffset(width,high)
		if caption.Text ~= title then caption.Text = title end
		if body.Text ~= line then body.Text = line end
		caption.Position = UDim2.fromOffset(if travel then 44 else 12,if travel then 3 else 0)
		caption.Size = UDim2.new(1,if travel then -106 else -77,0,44)
		if heading then dial.Rotation = heading end
		body.Size = UDim2.new(1,-24,0,high-102)
		if first then
			first.Size = if second then UDim2.new(.5,-11,0,46) else UDim2.new(1,-16,0,46)
			first.Position = UDim2.new(0,8,1,-54)
		end
		if second then second.Size,second.Position = UDim2.new(.5,-11,0,46),UDim2.new(.5,3,1,-54) end
	end
	return {show=show,layout=layout,destroy=function() card:Destroy() end}
end
return Card
