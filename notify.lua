--// NotifyUI Library
--// Usage:
--// local notifyUI = loadstring(game:HttpGet("RAW_LINK"))()
--// notifyUI.CreateNotify("Title", "Text")

local NotifyUI = {}

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	warn("NotifyUI must run on the client.")
	return NotifyUI
end

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Camera = workspace.CurrentCamera or workspace:FindFirstChildOfClass("Camera")

local function make(className, props)
	local obj = Instance.new(className)
	for k, v in pairs(props or {}) do
		obj[k] = v
	end
	return obj
end

local function tween(obj, info, goal)
	local t = TweenService:Create(obj, info, goal)
	t:Play()
	return t
end

local function getViewport()
	if Camera then
		return Camera.ViewportSize
	end
	return Vector2.new(800, 600)
end

local function measureText(text, size, font, width)
	return TextService:GetTextSize(text, size, font, Vector2.new(width, math.huge))
end

local function clamp(v, minV, maxV)
	if v < minV then
		return minV
	elseif v > maxV then
		return maxV
	end
	return v
end

local function truncateToFit(label, fullText)
	task.wait()

	if not label or not label.Parent then
		return
	end

	local maxWidth = label.AbsoluteSize.X
	if maxWidth <= 0 then
		label.Text = fullText
		return
	end

	local textSize = label.TextSize
	local font = label.Font
	local fullBounds = measureText(fullText, textSize, font, 1000000)

	if fullBounds.X <= maxWidth then
		label.Text = fullText
		return
	end

	local suffix = "..."
	local low, high = 1, #fullText
	local best = suffix

	while low <= high do
		local mid = math.floor((low + high) / 2)
		local candidate = string.sub(fullText, 1, mid) .. suffix
		local w = measureText(candidate, textSize, font, 1000000).X

		if w <= maxWidth then
			best = candidate
			low = mid + 1
		else
			high = mid - 1
		end
	end

	label.Text = best
end

local function buildChevronIcon(parent, expanded)
	local holder = make("Frame", {
		Parent = parent,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	})

	local yOffset = expanded and 2 or -2

	local line1 = make("Frame", {
		Parent = holder,
		BackgroundColor3 = Color3.fromRGB(255, 245, 245),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, -3, 0.5, yOffset),
		Size = UDim2.new(0, 8, 0, 2),
		Rotation = expanded and 45 or -45,
	})

	local line2 = make("Frame", {
		Parent = holder,
		BackgroundColor3 = Color3.fromRGB(255, 245, 245),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 3, 0.5, yOffset),
		Size = UDim2.new(0, 8, 0, 2),
		Rotation = expanded and -45 or 45,
	})

	make("UICorner", { Parent = line1, CornerRadius = UDim.new(1, 0) })
	make("UICorner", { Parent = line2, CornerRadius = UDim.new(1, 0) })

	return holder
end

local function buildCloseIcon(parent)
	local holder = make("Frame", {
		Parent = parent,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	})

	local a = make("Frame", {
		Parent = holder,
		BackgroundColor3 = Color3.fromRGB(255, 245, 245),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 11, 0, 2),
		Rotation = 45,
	})

	local b = make("Frame", {
		Parent = holder,
		BackgroundColor3 = Color3.fromRGB(255, 245, 245),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 11, 0, 2),
		Rotation = -45,
	})

	make("UICorner", { Parent = a, CornerRadius = UDim.new(1, 0) })
	make("UICorner", { Parent = b, CornerRadius = UDim.new(1, 0) })

	return holder
end

local gui
local entries = {}
local layoutToken = 0

local function ensureGui()
	if gui and gui.Parent then
		return gui
	end

	gui = make("ScreenGui", {
		Name = "NotifyUI_Library",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = PlayerGui,
	})

	return gui
end

local function metrics()
	local viewport = getViewport()
	local inset = GuiService:GetGuiInset()

	local safeTop = math.max(12, inset.Y + 8)
	local safeRight = math.max(12, inset.X + 8)

	local width = math.floor(math.min(520, viewport.X - (safeRight * 2)))
	width = math.max(width, 220)

	local collapsedHeight = clamp(math.floor(viewport.Y * 0.11), 72, 84)
	local expandedHeight = clamp(math.floor(viewport.Y * 0.34), collapsedHeight + 86, math.max(collapsedHeight + 86, viewport.Y - safeTop - 12))

	return {
		viewport = viewport,
		safeTop = safeTop,
		safeRight = safeRight,
		width = width,
		collapsedHeight = collapsedHeight,
		expandedHeight = expandedHeight,
	}
end

local function relayout(immediate)
	layoutToken += 1
	local myToken = layoutToken

	local m = metrics()
	local y = m.safeTop
	local gap = 10

	for _, entry in ipairs(entries) do
		if entry and entry.root and entry.root.Parent then
			local targetH = entry.expanded and m.expandedHeight or m.collapsedHeight
			entry.currentHeight = targetH

			local targetPos = UDim2.new(1, -m.safeRight, 0, y)
			local targetSize = UDim2.new(0, m.width, 0, targetH)

			if immediate then
				entry.root.Position = targetPos
				entry.root.Size = targetSize
			else
				tween(entry.root, TweenInfo.new(0.26, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
					Position = targetPos,
					Size = targetSize,
				})
			end

			y += targetH + gap
		end
	end

	task.delay(0.28, function()
		if myToken ~= layoutToken then
			return
		end

		for _, entry in ipairs(entries) do
			if entry and entry.preview and entry.preview.Parent and not entry.expanded then
				truncateToFit(entry.preview, entry.messageText)
			end
		end
	end)
end

local function removeEntry(target)
	for i = #entries, 1, -1 do
		if entries[i] == target then
			table.remove(entries, i)
			break
		end
	end
	relayout(false)
end

local function CreateNotify(titleText, messageText)
	titleText = tostring(titleText or "Notification")
	messageText = tostring(messageText or "Message")

	local m = metrics()
	local container = ensureGui()

	local root = make("Frame", {
		Parent = container,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, m.width + 40, 0, m.safeTop),
		Size = UDim2.new(0, m.width, 0, m.collapsedHeight),
		ClipsDescendants = true,
	})

	make("UICorner", { Parent = root, CornerRadius = UDim.new(0, 15) })
	make("UIStroke", {
		Parent = root,
		Thickness = 1,
		Color = Color3.fromRGB(140, 0, 0),
		Transparency = 0.3,
	})
	make("UIGradient", {
		Parent = root,
		Rotation = 30,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(36, 0, 0)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(75, 0, 0)),
		}),
	})

	local scale = make("UIScale", {
		Parent = root,
		Scale = 0.9,
	})

	local accent = make("Frame", {
		Parent = root,
		BackgroundColor3 = Color3.fromRGB(200, 40, 0),
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(0, 6, 1, 0),
	})
	make("UICorner", { Parent = accent, CornerRadius = UDim.new(0, 15) })

	local inner = make("Frame", {
		Parent = root,
		BackgroundColor3 = Color3.fromRGB(22, 8, 8),
		BorderSizePixel = 0,
		Position = UDim2.new(0, 8, 0, 8),
		Size = UDim2.new(1, -16, 1, -16),
		ClipsDescendants = true,
	})
	make("UICorner", { Parent = inner, CornerRadius = UDim.new(0, 12) })
	make("UIStroke", {
		Parent = inner,
		Thickness = 1,
		Color = Color3.fromRGB(140, 0, 0),
		Transparency = 0.45,
	})
	make("UIGradient", {
		Parent = inner,
		Rotation = 15,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 10, 10)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 8, 8)),
		}),
	})

	make("Frame", {
		Parent = inner,
		BackgroundColor3 = Color3.fromRGB(255, 70, 40),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundTransparency = 0.35,
	})

	local title = make("TextLabel", {
		Parent = inner,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 16, 0, 10),
		Size = UDim2.new(1, -160, 0, 20),
		Font = Enum.Font.GothamBold,
		Text = titleText,
		TextColor3 = Color3.fromRGB(255, 245, 245),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		RichText = false,
	})

	local preview = make("TextLabel", {
		Parent = inner,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 16, 0, 34),
		Size = UDim2.new(1, -156, 0, 18),
		Font = Enum.Font.GothamMedium,
		Text = messageText,
		TextColor3 = Color3.fromRGB(235, 220, 220),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ClipsDescendants = true,
		RichText = false,
	})

	local function createButton(rightOffset)
		local btn = Instance.new("TextButton")
		btn.Parent = inner
		btn.BackgroundColor3 = Color3.fromRGB(42, 14, 14)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.Size = UDim2.fromOffset(28, 28)
		btn.Position = UDim2.new(1, rightOffset, 0, 10)
		btn.ClipsDescendants = true
		btn.ZIndex = 10

		make("UICorner", { Parent = btn, CornerRadius = UDim.new(0, 8) })
		make("UIStroke", {
			Parent = btn,
			Thickness = 1,
			Color = Color3.fromRGB(140, 0, 0),
			Transparency = 0.45,
		})

		return btn
	end

	local expandBtn = createButton(-76)
	local closeBtn = createButton(-42)

	local expandIconHolder = buildChevronIcon(expandBtn, false)
	local closeIconHolder = buildCloseIcon(closeBtn)

	local expandedFrame = make("Frame", {
		Parent = inner,
		BackgroundColor3 = Color3.fromRGB(24, 8, 8),
		BorderSizePixel = 0,
		Position = UDim2.new(0, 12, 0, 60),
		Size = UDim2.new(1, -24, 0, 0),
		ClipsDescendants = true,
		Visible = false,
	})
	make("UICorner", { Parent = expandedFrame, CornerRadius = UDim.new(0, 10) })
	make("UIStroke", {
		Parent = expandedFrame,
		Thickness = 1,
		Color = Color3.fromRGB(140, 0, 0),
		Transparency = 0.45,
	})

	local scroll = make("ScrollingFrame", {
		Parent = expandedFrame,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 6, 0, 6),
		Size = UDim2.new(1, -12, 1, -12),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Color3.fromRGB(220, 60, 0),
		ScrollBarImageTransparency = 0.15,
		ClipsDescendants = true,
	})

	local fullText = make("TextLabel", {
		Parent = scroll,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -4, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.GothamMedium,
		Text = messageText,
		TextColor3 = Color3.fromRGB(255, 245, 245),
		TextSize = 13,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		RichText = false,
	})

	local entry = {
		root = root,
		preview = preview,
		messageText = messageText,
		expanded = false,
		currentHeight = m.collapsedHeight,
		closing = false,
	}

	table.insert(entries, 1, entry)

	local function setChevron(state)
		expandIconHolder:Destroy()
		expandIconHolder = buildChevronIcon(expandBtn, state)
	end

	local function setExpanded(state)
		if entry.closing then
			return
		end

		entry.expanded = state
		local cur = metrics()

		if entry.expanded then
			setChevron(true)
			expandedFrame.Visible = true

			root.Size = UDim2.new(0, cur.width, 0, cur.expandedHeight)
			expandedFrame.Size = UDim2.new(1, -24, 0, math.max(0, cur.expandedHeight - 60 - 16))

			tween(root, TweenInfo.new(0.30, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = UDim2.new(0, cur.width, 0, cur.expandedHeight),
			})
			tween(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			})
			tween(expandedFrame, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.new(1, -24, 0, math.max(0, cur.expandedHeight - 60 - 16)),
			})

			relayout(false)
		else
			setChevron(false)

			tween(expandedFrame, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.new(1, -24, 0, 0),
			})

			task.delay(0.18, function()
				if expandedFrame and expandedFrame.Parent and not entry.expanded then
					expandedFrame.Visible = false
				end
			end)

			tween(root, TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = UDim2.new(0, cur.width, 0, cur.collapsedHeight),
			})

			task.defer(function()
				if preview and preview.Parent then
					truncateToFit(preview, messageText)
				end
			end)

			relayout(false)
		end
	end

	local function close()
		if entry.closing then
			return
		end
		entry.closing = true

		local cur = metrics()
		tween(root, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
			Position = UDim2.new(1, cur.width + 40, 0, cur.safeTop),
		})
		tween(scale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Scale = 0.88,
		})

		task.delay(0.24, function()
			if root then
				root:Destroy()
			end
			removeEntry(entry)
		end)
	end

	local function hover(btn, on)
		tween(btn, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundColor3 = on and Color3.fromRGB(60, 18, 18) or Color3.fromRGB(42, 14, 14),
		})
	end

	expandBtn.MouseEnter:Connect(function() hover(expandBtn, true) end)
	expandBtn.MouseLeave:Connect(function() hover(expandBtn, false) end)
	closeBtn.MouseEnter:Connect(function() hover(closeBtn, true) end)
	closeBtn.MouseLeave:Connect(function() hover(closeBtn, false) end)

	expandBtn.Activated:Connect(function()
		setExpanded(not entry.expanded)
	end)

	closeBtn.Activated:Connect(function()
		close()
	end)

	task.spawn(function()
		while root and root.Parent do
			local grad = root:FindFirstChildOfClass("UIGradient")
			if grad then
				grad.Rotation = (grad.Rotation + 0.6) % 360
			end
			RunService.Heartbeat:Wait()
		end
	end)

	local viewportConn
	if Camera then
		viewportConn = Camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			if not root or not root.Parent then
				if viewportConn then
					viewportConn:Disconnect()
				end
				return
			end

			relayout(false)
		end)
	end

	root.Destroying:Connect(function()
		if viewportConn then
			viewportConn:Disconnect()
		end
	end)

	relayout(true)

	tween(root, TweenInfo.new(0.36, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Position = UDim2.new(1, -m.safeRight, 0, m.safeTop),
	})
	tween(scale, TweenInfo.new(0.36, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	})

	task.defer(function()
		truncateToFit(preview, messageText)
	end)

	function entry.Expand()
		setExpanded(true)
	end

	function entry.Collapse()
		setExpanded(false)
	end

	function entry.Close()
		close()
	end

	return entry
end

function NotifyUI.CreateNotify(titleText, messageText)
	return CreateNotify(titleText, messageText)
end

function NotifyUI.DestroyAll()
	for i = #entries, 1, -1 do
		local entry = entries[i]
		if entry and entry.root then
			pcall(function()
				entry.root:Destroy()
			end)
		end
	end
	table.clear(entries)
	if gui then
		pcall(function()
			gui:Destroy()
		end)
	end
	gui = nil
end

return NotifyUI