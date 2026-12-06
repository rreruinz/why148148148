-- tabs/setting.lua  (a tab module for the why148 window, Settings tab)
-- ASCII only, no continue.
--
-- Same layout as the example, in black / grey with the red accent:
--   left   : Configs   (list, Load / Save / Delete, New config + Create config)
--   right  : HUD       (Show Watermark, Show FPS, Show Time, Show Keybind List)
--            Menu      (Menu Hotkey [key] + box, Animations, Animation Style, Animation Speed)
--
-- What each thing does:
--   Show Watermark     a small bar at the top left: name | fps | time
--   Show FPS / Time    add the fps / the time to that bar (greyed out while the watermark is off)
--   Show Keybind List  a small list under it with the menu hotkey (other modules can add rows with
--                      api.SetKeybind("Fly", "X") and api.RemoveKeybind("Fly"))
--   Menu Hotkey        click the key, press another one to change it. The box turns the hotkey on / off.
--   Animations         the window animates when it is shown / hidden
--   Animation Style    Zoom / Fade / Slide
--   Animation Speed    10 - 250 (100 = normal)
--   Configs            saved as files in  why148/configs/<name>.json  (if your executor has writefile),
--                      otherwise kept in memory until you unload.
--
-- ctx (given by the main script): Gui, Main, Page, Create, Round, Medium, SemiBold, Brand, Theme
-- build() returns { Settings, SetKeybind, RemoveKeybind, Destroy }

local Module = {}

function Module.build(ctx)
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local HttpService = game:GetService("HttpService")

	local T = ctx.Theme or {}
	local create = ctx.Create
	local round = ctx.Round
	local MEDIUM = ctx.Medium
	local SEMIBOLD = ctx.SemiBold
	local page = ctx.Page
	local main = ctx.Main
	local brand = ctx.Brand or "why148"

	---------------------------------------------------------------------
	-- COLOURS
	---------------------------------------------------------------------
	local CARD = Color3.fromRGB(24, 24, 27)
	local FIELD = Color3.fromRGB(37, 37, 42)
	local FIELD_HOVER = Color3.fromRGB(48, 48, 54)
	local INSET = Color3.fromRGB(15, 15, 17)
	local LINE = T.Line or Color3.fromRGB(42, 42, 46)
	local INK = T.Ink or Color3.fromRGB(236, 236, 240)
	local MUTED = T.Muted or Color3.fromRGB(135, 135, 145)
	local DIM = Color3.fromRGB(86, 86, 94)
	local ACCENT = T.Accent or Color3.fromRGB(224, 91, 103)
	local ACCENT_DARK = Color3.fromRGB(110, 36, 48)
	local WHITE = Color3.fromRGB(255, 255, 255)

	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local OPEN = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local function fast(obj, goal)
		TweenService:Create(obj, FAST, goal):Play()
	end

	local conns = {}
	local roots = {}

	local function hex(c)
		return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5),
			math.floor(c.B * 255 + 0.5))
	end

	---------------------------------------------------------------------
	-- STATE
	---------------------------------------------------------------------
	local STYLES = { "Zoom", "Fade", "Slide" }
	local S = {
		watermark = true,
		fps = false,
		time = false,
		keybindList = true,
		hotkeyOn = true,
		hotkey = Enum.KeyCode.Insert,
		animations = true,
		style = "Zoom",
		speed = 100,
	}
	local widgets = {}

	---------------------------------------------------------------------
	-- SMALL BUILDING BLOCKS
	---------------------------------------------------------------------
	local function text(parent, str, size, color, face)
		return create("TextLabel", {
			BackgroundTransparency = 1,
			Text = str,
			TextSize = size,
			TextColor3 = color,
			FontFace = face or MEDIUM,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, parent)
	end

	local function row(parent, order, h)
		return create("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, h),
			BackgroundTransparency = 1,
		}, parent)
	end

	-- a thin rounded line, rotated: used to draw the tick and the arrow
	local function bar(parent, cx, cy, len, thick, rot, color)
		local b = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cx, cy),
			Size = UDim2.fromOffset(len, thick),
			Rotation = rot,
			BackgroundColor3 = color,
		}, parent)
		round(b, thick / 2)
		return b
	end

	-- a card (rounded box with a small title). fill = true makes it as tall as the page.
	local function makeCard(parent, title, order, fill)
		local c = create("Frame", {
			Name = title,
			LayoutOrder = order,
			BackgroundColor3 = CARD,
			Size = fill and UDim2.fromScale(1, 1) or UDim2.new(1, 0, 0, 0),
			AutomaticSize = fill and Enum.AutomaticSize.None or Enum.AutomaticSize.Y,
		}, parent)
		round(c, 10)
		create("UIPadding", {
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
			PaddingTop = UDim.new(0, 10),
			PaddingBottom = UDim.new(0, 12),
		}, c)
		create("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}, c)
		local t = text(c, title, 12, MUTED, MEDIUM)
		t.LayoutOrder = 0
		t.Size = UDim2.new(1, 0, 0, 16)
		return c
	end

	-- label + box on the right. returns { row, set(v), get(), setEnabled(e) }
	local function addCheck(parent, order, title, initial, onChange)
		local A = { value = initial, enabled = true }
		A.row = row(parent, order, 24)
		local lbl = text(A.row, title, 13, INK, SEMIBOLD)
		lbl.Size = UDim2.new(1, -100, 1, 0)

		local box = create("TextButton", {
			AutoButtonColor = false,
			Text = "",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = FIELD,
		}, A.row)
		round(box, 5)
		local stroke = create("UIStroke", {
			Color = LINE,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, box)
		local t1 = bar(box, 6, 11.25, 4.6, 2, 45, WHITE)
		local t2 = bar(box, 10.75, 9.75, 9.2, 2, -45, WHITE)
		local over = false

		local function paint()
			local on = A.value
			if not A.enabled then
				lbl.FontFace = MEDIUM
				fast(lbl, { TextColor3 = DIM })
				fast(box, { BackgroundColor3 = CARD })
				fast(stroke, { Color = LINE })
				fast(t1, { BackgroundTransparency = on and 0.6 or 1 })
				fast(t2, { BackgroundTransparency = on and 0.6 or 1 })
				return
			end
			lbl.FontFace = SEMIBOLD
			fast(lbl, { TextColor3 = INK })
			if on then
				fast(box, { BackgroundColor3 = ACCENT })
				fast(stroke, { Color = ACCENT })
				fast(t1, { BackgroundTransparency = 0 })
				fast(t2, { BackgroundTransparency = 0 })
			else
				fast(box, { BackgroundColor3 = FIELD })
				if over then
					fast(stroke, { Color = MUTED })
				else
					fast(stroke, { Color = LINE })
				end
				fast(t1, { BackgroundTransparency = 1 })
				fast(t2, { BackgroundTransparency = 1 })
			end
		end

		function A.set(v)
			A.value = v and true or false
			paint()
			onChange(A.value)
		end
		function A.get()
			return A.value
		end
		function A.setEnabled(e)
			A.enabled = e
			paint()
		end

		box.MouseEnter:Connect(function()
			over = true
			paint()
		end)
		box.MouseLeave:Connect(function()
			over = false
			paint()
		end)
		box.Activated:Connect(function()
			if A.enabled then
				A.set(not A.value)
			end
		end)
		paint()
		return A
	end

	-- a plain button
	local function addButton(parent, label, size)
		local b = create("TextButton", {
			AutoButtonColor = false,
			Text = label,
			FontFace = SEMIBOLD,
			TextSize = 13,
			TextColor3 = MUTED,
			BackgroundColor3 = FIELD,
			Size = size,
		}, parent)
		round(b, 7)
		b.MouseEnter:Connect(function()
			fast(b, { BackgroundColor3 = FIELD_HOVER, TextColor3 = INK })
		end)
		b.MouseLeave:Connect(function()
			fast(b, { BackgroundColor3 = FIELD, TextColor3 = MUTED })
		end)
		return b
	end

	-- label on top, a field with a small arrow, and a list that slides open under it
	local function addDropdown(parent, order, title, options, get, set)
		local wrap = create("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, parent)
		create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, wrap)
		local t = text(wrap, title, 13, INK, MEDIUM)
		t.LayoutOrder = 1
		t.Size = UDim2.new(1, 0, 0, 16)

		local btn = create("TextButton", {
			LayoutOrder = 2,
			AutoButtonColor = false,
			Text = "",
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = FIELD,
		}, wrap)
		round(btn, 7)
		local valLbl = text(btn, "", 13, INK, MEDIUM)
		valLbl.Position = UDim2.fromOffset(10, 0)
		valLbl.Size = UDim2.new(1, -34, 1, 0)

		local arrow = create("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
		}, btn)
		bar(arrow, 3.6, 6, 7, 1.6, 45, MUTED)
		bar(arrow, 8.4, 6, 7, 1.6, -45, MUTED)

		local OPT = 26
		local listH = #options * OPT + 4
		local list = create("Frame", {
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 0),
			BackgroundColor3 = FIELD,
			ClipsDescendants = true,
			Visible = false,
		}, wrap)
		round(list, 7)

		local optBtns = {}
		local open = false
		local token = 0
		local function paintOptions()
			valLbl.Text = tostring(get())
			for i = 1, #optBtns do
				if options[i] == get() then
					optBtns[i].TextColor3 = ACCENT
				else
					optBtns[i].TextColor3 = INK
				end
			end
		end
		local function setOpen(o)
			open = o
			token = token + 1
			local tk = token
			TweenService:Create(arrow, OPEN, { Rotation = o and 180 or 0 }):Play()
			if o then
				list.Visible = true
				TweenService:Create(list, OPEN, { Size = UDim2.new(1, 0, 0, listH) }):Play()
			else
				TweenService:Create(list, OPEN, { Size = UDim2.new(1, 0, 0, 0) }):Play()
				task.delay(OPEN.Time + 0.02, function()
					if token == tk then
						list.Visible = false
					end
				end)
			end
		end

		for i = 1, #options do
			local ob = create("TextButton", {
				AutoButtonColor = false,
				Position = UDim2.fromOffset(2, 2 + (i - 1) * OPT),
				Size = UDim2.new(1, -4, 0, OPT),
				BackgroundColor3 = FIELD_HOVER,
				BackgroundTransparency = 1,
				Text = options[i],
				FontFace = MEDIUM,
				TextSize = 13,
				TextColor3 = INK,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, list)
			round(ob, 5)
			create("UIPadding", { PaddingLeft = UDim.new(0, 8) }, ob)
			optBtns[i] = ob
			ob.MouseEnter:Connect(function()
				fast(ob, { BackgroundTransparency = 0 })
			end)
			ob.MouseLeave:Connect(function()
				fast(ob, { BackgroundTransparency = 1 })
			end)
			ob.Activated:Connect(function()
				set(options[i])
				paintOptions()
				setOpen(false)
			end)
		end
		btn.MouseEnter:Connect(function()
			fast(btn, { BackgroundColor3 = FIELD_HOVER })
		end)
		btn.MouseLeave:Connect(function()
			fast(btn, { BackgroundColor3 = FIELD })
		end)
		btn.Activated:Connect(function()
			setOpen(not open)
		end)
		paintOptions()
		return { refresh = paintOptions }
	end

	-- label + value on top, a thin track with a red fill and a small knob
	local function addSlider(parent, order, title, min, max, get, set)
		local wrap = create("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundTransparency = 1,
		}, parent)
		local t = text(wrap, title, 13, INK, MEDIUM)
		t.Size = UDim2.new(1, -50, 0, 16)
		local val = text(wrap, "", 13, MUTED, MEDIUM)
		val.Size = UDim2.new(0, 50, 0, 16)
		val.Position = UDim2.new(1, -50, 0, 0)
		val.TextXAlignment = Enum.TextXAlignment.Right

		local hit = create("TextButton", {
			AutoButtonColor = false,
			Text = "",
			Position = UDim2.fromOffset(0, 20),
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
		}, wrap)
		local track = create("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.new(1, 0, 0, 6),
			BackgroundColor3 = FIELD,
		}, hit)
		round(track, 3)
		local fill = create("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = WHITE,
		}, track)
		round(fill, 3)
		create("UIGradient", { Color = ColorSequence.new(ACCENT_DARK, ACCENT) }, fill)
		local knob = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(8, 16),
			BackgroundColor3 = Color3.fromRGB(215, 215, 222),
			ZIndex = 2,
		}, hit)
		round(knob, 4)

		local function refresh()
			local a = (get() - min) / (max - min)
			a = math.clamp(a, 0, 1)
			fill.Size = UDim2.fromScale(a, 1)
			knob.Position = UDim2.new(a, 0, 0.5, 0)
			val.Text = tostring(get())
		end
		local function setFromX(x)
			local w = track.AbsoluteSize.X
			if w <= 0 then
				return
			end
			local a = math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
			set(math.floor(min + a * (max - min) + 0.5))
			refresh()
		end

		local dragging = false
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				fast(knob, { BackgroundColor3 = WHITE })
				setFromX(input.Position.X)
			end
		end)
		conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch) then
				setFromX(input.Position.X)
			end
		end)
		conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				fast(knob, { BackgroundColor3 = Color3.fromRGB(215, 215, 222) })
			end
		end)
		refresh()
		return { refresh = refresh }
	end

	---------------------------------------------------------------------
	-- PAGE LAYOUT: left column (Configs), right column (HUD + Menu)
	---------------------------------------------------------------------
	local left = create("Frame", {
		Name = "Left",
		Size = UDim2.new(0.5, -6, 1, 0),
		BackgroundTransparency = 1,
	}, page)
	local right = create("Frame", {
		Name = "Right",
		Position = UDim2.new(0.5, 6, 0, 0),
		Size = UDim2.new(0.5, -6, 1, 0),
		BackgroundTransparency = 1,
	}, page)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10) }, right)
	roots[#roots + 1] = left
	roots[#roots + 1] = right

	local cfgCard = makeCard(left, "Configs", 1, true)
	local hudCard = makeCard(right, "HUD", 1, false)
	local menuCard = makeCard(right, "Menu", 2, false)

	---------------------------------------------------------------------
	-- HUD OVERLAYS (watermark + keybind list), they live in the main gui
	---------------------------------------------------------------------
	local wm = create("Frame", {
		Name = "Watermark",
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(14, 14, 16),
		BackgroundTransparency = 0.08,
		Visible = S.watermark,
	}, ctx.Gui)
	roots[#roots + 1] = wm
	round(wm, 6)
	create("UIStroke", { Color = LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, wm)
	create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, wm)
	local wmText = create("TextLabel", {
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		RichText = true,
		FontFace = SEMIBOLD,
		TextSize = 13,
		TextColor3 = INK,
		Text = "",
	}, wm)

	local fpsValue = 60
	local function updateWatermark()
		local s = '<font color="' .. hex(ACCENT) .. '">' .. brand .. "</font>"
		if S.fps then
			s = s .. '  <font color="' .. hex(DIM) .. '">|</font>  ' .. tostring(math.floor(fpsValue + 0.5)) .. " fps"
		end
		if S.time then
			s = s .. '  <font color="' .. hex(DIM) .. '">|</font>  ' .. os.date("%I:%M %p")
		end
		wmText.Text = s
	end

	local kb = create("Frame", {
		Name = "KeybindList",
		Position = UDim2.fromOffset(14, 50),
		Size = UDim2.fromOffset(150, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(14, 14, 16),
		BackgroundTransparency = 0.08,
		Visible = S.keybindList,
	}, ctx.Gui)
	roots[#roots + 1] = kb
	round(kb, 6)
	create("UIStroke", { Color = LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, kb)
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 7),
	}, kb)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, kb)
	local kbTitle = text(kb, "Keybinds", 12, ACCENT, SEMIBOLD)
	kbTitle.LayoutOrder = 0
	kbTitle.Size = UDim2.new(1, 0, 0, 16)

	local binds = {}       -- [name] = key text (added by other modules)
	local kbRows = {}
	local function keyText(code)
		return code.Name
	end
	local function refreshBinds()
		for i = 1, #kbRows do
			kbRows[i]:Destroy()
		end
		kbRows = {}
		local list = {}
		if S.hotkeyOn then
			list[#list + 1] = { "Menu", keyText(S.hotkey) }
		end
		local names = {}
		for n, _ in pairs(binds) do
			names[#names + 1] = n
		end
		table.sort(names)
		for i = 1, #names do
			list[#list + 1] = { names[i], binds[names[i]] }
		end
		for i = 1, #list do
			local r = row(kb, i, 16)
			local a = text(r, list[i][1], 12, MUTED, MEDIUM)
			a.Size = UDim2.new(1, -60, 1, 0)
			local b = text(r, list[i][2], 12, INK, MEDIUM)
			b.Size = UDim2.new(0, 60, 1, 0)
			b.Position = UDim2.new(1, -60, 0, 0)
			b.TextXAlignment = Enum.TextXAlignment.Right
			kbRows[#kbRows + 1] = r
		end
		if #list == 0 then
			local r = row(kb, 1, 16)
			text(r, "nothing bound", 12, DIM, MEDIUM).Size = UDim2.fromScale(1, 1)
			kbRows[#kbRows + 1] = r
		end
	end

	local accFps = 0
	local accTxt = 0
	conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
		if dt > 0 then
			fpsValue = fpsValue + ((1 / dt) - fpsValue) * 0.1
		end
		accTxt = accTxt + dt
		if accTxt >= 0.25 then
			accTxt = 0
			if S.watermark then
				updateWatermark()
			end
		end
	end)

	---------------------------------------------------------------------
	-- HUD card
	---------------------------------------------------------------------
	local wFps = nil
	local wTime = nil
	widgets.watermark = addCheck(hudCard, 1, "Show Watermark", S.watermark, function(v)
		S.watermark = v
		wm.Visible = v
		if wFps then
			wFps.setEnabled(v)
			wTime.setEnabled(v)
		end
		updateWatermark()
	end)
	wFps = addCheck(hudCard, 2, "Show FPS", S.fps, function(v)
		S.fps = v
		updateWatermark()
	end)
	wTime = addCheck(hudCard, 3, "Show Time", S.time, function(v)
		S.time = v
		updateWatermark()
	end)
	widgets.fps = wFps
	widgets.time = wTime
	wFps.setEnabled(S.watermark)
	wTime.setEnabled(S.watermark)
	widgets.keybindList = addCheck(hudCard, 4, "Show Keybind List", S.keybindList, function(v)
		S.keybindList = v
		kb.Visible = v
	end)

	---------------------------------------------------------------------
	-- MENU: show / hide animation + hotkey
	---------------------------------------------------------------------
	local mainScale = create("UIScale", { Scale = 1 }, main)
	local basePos = main.Position
	local menuShown = true
	local menuToken = 0

	local function duration()
		return 0.25 * 100 / math.max(S.speed, 1)
	end

	local function setMenu(show)
		if show == menuShown then
			return
		end
		menuShown = show
		menuToken = menuToken + 1
		local tk = menuToken
		if not S.animations then
			main.Visible = show
			main.GroupTransparency = 0
			mainScale.Scale = 1
			main.Position = basePos
			return
		end
		local info = TweenInfo.new(duration(), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		local style = S.style
		if show then
			main.Visible = true
			main.GroupTransparency = 1
			mainScale.Scale = 1
			main.Position = basePos
			if style == "Zoom" then
				mainScale.Scale = 0.9
			elseif style == "Slide" then
				main.Position = basePos + UDim2.fromOffset(0, 34)
			end
			TweenService:Create(main, info, { GroupTransparency = 0, Position = basePos }):Play()
			TweenService:Create(mainScale, info, { Scale = 1 }):Play()
		else
			local goal = { GroupTransparency = 1 }
			if style == "Slide" then
				goal.Position = basePos + UDim2.fromOffset(0, 34)
			end
			TweenService:Create(main, info, goal):Play()
			if style == "Zoom" then
				TweenService:Create(mainScale, info, { Scale = 0.9 }):Play()
			end
			task.delay(info.Time + 0.03, function()
				if menuToken == tk and not menuShown then
					main.Visible = false
					mainScale.Scale = 1
					main.Position = basePos
				end
			end)
		end
	end

	-- hotkey row: Menu Hotkey ..... [Insert] [box]
	local listening = false
	local chip = nil
	widgets.hotkeyOn = addCheck(menuCard, 1, "Menu Hotkey", S.hotkeyOn, function(v)
		S.hotkeyOn = v
		refreshBinds()
	end)
	chip = create("TextButton", {
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -28, 0.5, 0),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = FIELD,
		Text = "",
	}, widgets.hotkeyOn.row)
	round(chip, 6)
	create("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }, chip)
	local chipLbl = create("TextLabel", {
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		FontFace = MEDIUM,
		TextSize = 12,
		TextColor3 = MUTED,
		Text = "",
	}, chip)
	local function refreshChip()
		if listening then
			chipLbl.Text = "..."
			chipLbl.TextColor3 = ACCENT
		else
			chipLbl.Text = keyText(S.hotkey)
			chipLbl.TextColor3 = MUTED
		end
	end
	chip.MouseEnter:Connect(function()
		fast(chip, { BackgroundColor3 = FIELD_HOVER })
	end)
	chip.MouseLeave:Connect(function()
		fast(chip, { BackgroundColor3 = FIELD })
	end)
	chip.Activated:Connect(function()
		listening = not listening
		refreshChip()
	end)
	refreshChip()

	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if listening then
			listening = false
			if input.KeyCode ~= Enum.KeyCode.Escape and input.KeyCode ~= Enum.KeyCode.Unknown then
				S.hotkey = input.KeyCode
			end
			refreshChip()
			refreshBinds()
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if S.hotkeyOn and input.KeyCode == S.hotkey then
			setMenu(not menuShown)
		end
	end)

	widgets.animations = addCheck(menuCard, 2, "Animations", S.animations, function(v)
		S.animations = v
	end)
	widgets.style = addDropdown(menuCard, 3, "Animation Style", STYLES, function()
		return S.style
	end, function(v)
		S.style = v
	end)
	widgets.speed = addSlider(menuCard, 4, "Animation Speed", 10, 250, function()
		return S.speed
	end, function(v)
		S.speed = v
	end)

	---------------------------------------------------------------------
	-- CONFIGS
	---------------------------------------------------------------------
	local FOLDER = "why148/configs"
	local hasFS = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
	local memory = {}

	local function ensureFolder()
		pcall(function()
			if type(isfolder) == "function" and type(makefolder) == "function" then
				if not isfolder("why148") then
					makefolder("why148")
				end
				if not isfolder(FOLDER) then
					makefolder(FOLDER)
				end
			end
		end)
	end

	local function cleanName(n)
		n = string.gsub(tostring(n or ""), "[^%w _%-]", "")
		n = string.gsub(n, "^%s+", "")
		n = string.gsub(n, "%s+$", "")
		return string.sub(n, 1, 32)
	end

	local function listConfigs()
		local names = {}
		if hasFS and type(listfiles) == "function" then
			pcall(function()
				local files = listfiles(FOLDER)
				for i = 1, #files do
					local n = string.match(files[i], "([^/\\]+)%.json$")
					if n then
						names[#names + 1] = n
					end
				end
			end)
		else
			for n, _ in pairs(memory) do
				names[#names + 1] = n
			end
		end
		table.sort(names)
		return names
	end

	local function writeConfig(name, json)
		if hasFS then
			ensureFolder()
			return (pcall(writefile, FOLDER .. "/" .. name .. ".json", json))
		end
		memory[name] = json
		return true
	end

	local function readConfig(name)
		if hasFS then
			local ok, res = pcall(readfile, FOLDER .. "/" .. name .. ".json")
			if ok then
				return res
			end
			return nil
		end
		return memory[name]
	end

	local function removeConfig(name)
		if hasFS then
			if type(delfile) == "function" then
				return (pcall(delfile, FOLDER .. "/" .. name .. ".json"))
			end
			return false
		end
		memory[name] = nil
		return true
	end

	local function snapshot()
		return {
			watermark = S.watermark, fps = S.fps, time = S.time, keybindList = S.keybindList,
			hotkeyOn = S.hotkeyOn, hotkey = S.hotkey.Name, animations = S.animations,
			style = S.style, speed = S.speed,
		}
	end

	local function applySnapshot(d)
		if type(d) ~= "table" then
			return
		end
		if d.watermark ~= nil then widgets.watermark.set(d.watermark) end
		if d.fps ~= nil then widgets.fps.set(d.fps) end
		if d.time ~= nil then widgets.time.set(d.time) end
		if d.keybindList ~= nil then widgets.keybindList.set(d.keybindList) end
		if d.hotkeyOn ~= nil then widgets.hotkeyOn.set(d.hotkeyOn) end
		if type(d.hotkey) == "string" and Enum.KeyCode[d.hotkey] then
			S.hotkey = Enum.KeyCode[d.hotkey]
			refreshChip()
			refreshBinds()
		end
		if d.animations ~= nil then widgets.animations.set(d.animations) end
		if type(d.style) == "string" then
			for i = 1, #STYLES do
				if STYLES[i] == d.style then
					S.style = d.style
				end
			end
			widgets.style.refresh()
		end
		if type(d.speed) == "number" then
			S.speed = math.clamp(math.floor(d.speed), 10, 250)
			widgets.speed.refresh()
		end
	end

	-- list box
	local listBox = create("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 110),
		BackgroundColor3 = INSET,
	}, cfgCard)
	round(listBox, 8)
	create("UIStroke", { Color = LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, listBox)
	local scroll = create("ScrollingFrame", {
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		BackgroundTransparency = 1,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Color3.fromRGB(80, 80, 80),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	}, listBox)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, scroll)
	local emptyLbl = text(listBox, "No configs yet", 13, DIM, MEDIUM)
	emptyLbl.Size = UDim2.fromScale(1, 1)
	emptyLbl.TextXAlignment = Enum.TextXAlignment.Center

	-- buttons
	local btnRow = create("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
	}, cfgCard)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, btnRow)
	local bLoad = addButton(btnRow, "Load", UDim2.new(1 / 3, -4, 1, 0))
	local bSave = addButton(btnRow, "Save", UDim2.new(1 / 3, -4, 1, 0))
	local bDelete = addButton(btnRow, "Delete", UDim2.new(1 / 3, -4, 1, 0))
	bLoad.LayoutOrder = 1
	bSave.LayoutOrder = 2
	bDelete.LayoutOrder = 3

	local newLbl = text(cfgCard, "New config", 13, INK, MEDIUM)
	newLbl.LayoutOrder = 3
	newLbl.Size = UDim2.new(1, 0, 0, 16)
	local nameBox = create("TextBox", {
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = FIELD,
		ClearTextOnFocus = false,
		Text = "",
		PlaceholderText = "Config name",
		PlaceholderColor3 = DIM,
		TextColor3 = INK,
		FontFace = MEDIUM,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, cfgCard)
	round(nameBox, 7)
	create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, nameBox)
	local bCreate = addButton(cfgCard, "Create config", UDim2.new(1, 0, 0, 30))
	bCreate.LayoutOrder = 5
	local statusLbl = text(cfgCard, "", 12, MUTED, MEDIUM)
	statusLbl.LayoutOrder = 6
	statusLbl.Size = UDim2.new(1, 0, 0, 16)

	local selected = nil
	local statusToken = 0
	local function status(msg, good)
		statusToken = statusToken + 1
		local tk = statusToken
		statusLbl.Text = msg
		if good then
			statusLbl.TextColor3 = ACCENT
		else
			statusLbl.TextColor3 = MUTED
		end
		task.delay(3, function()
			if statusToken == tk then
				statusLbl.Text = ""
			end
		end)
	end

	local function refreshList()
		local kids = scroll:GetChildren()
		for i = 1, #kids do
			if kids[i]:IsA("TextButton") then
				kids[i]:Destroy()
			end
		end
		local names = listConfigs()
		local found = false
		for i = 1, #names do
			if names[i] == selected then
				found = true
			end
		end
		if not found then
			selected = nil
		end
		emptyLbl.Visible = (#names == 0)
		for i = 1, #names do
			local n = names[i]
			local isSel = (n == selected)
			local b = create("TextButton", {
				LayoutOrder = i,
				AutoButtonColor = false,
				Size = UDim2.new(1, -4, 0, 26),
				BackgroundColor3 = FIELD,
				BackgroundTransparency = isSel and 0 or 1,
				Text = n,
				FontFace = isSel and SEMIBOLD or MEDIUM,
				TextSize = 13,
				TextColor3 = isSel and ACCENT or INK,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, scroll)
			round(b, 6)
			create("UIPadding", { PaddingLeft = UDim.new(0, 8) }, b)
			b.MouseEnter:Connect(function()
				if n ~= selected then
					fast(b, { BackgroundTransparency = 0.5 })
				end
			end)
			b.MouseLeave:Connect(function()
				if n ~= selected then
					fast(b, { BackgroundTransparency = 1 })
				end
			end)
			b.Activated:Connect(function()
				selected = n
				refreshList()
			end)
		end
	end

	local function saveAs(name)
		name = cleanName(name)
		if name == "" then
			status("Type a name first", false)
			return
		end
		local ok = writeConfig(name, HttpService:JSONEncode(snapshot()))
		if ok then
			selected = name
			refreshList()
			status("Saved " .. name, true)
		else
			status("Could not save (no file access)", false)
		end
	end

	bCreate.Activated:Connect(function()
		saveAs(nameBox.Text)
		nameBox.Text = ""
	end)
	bSave.Activated:Connect(function()
		if not selected then
			status("Select a config first", false)
			return
		end
		saveAs(selected)
	end)
	bLoad.Activated:Connect(function()
		if not selected then
			status("Select a config first", false)
			return
		end
		local raw = readConfig(selected)
		local ok, data = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if raw and ok then
			applySnapshot(data)
			status("Loaded " .. selected, true)
		else
			status("Could not read " .. selected, false)
		end
	end)
	bDelete.Activated:Connect(function()
		if not selected then
			status("Select a config first", false)
			return
		end
		local n = selected
		if removeConfig(n) then
			selected = nil
			refreshList()
			status("Deleted " .. n, true)
		else
			status("Could not delete", false)
		end
	end)

	refreshList()
	refreshBinds()
	updateWatermark()

	---------------------------------------------------------------------
	-- API
	---------------------------------------------------------------------
	local api = { Settings = S }
	function api.SetKeybind(name, keyStr)
		binds[name] = tostring(keyStr)
		refreshBinds()
	end
	function api.RemoveKeybind(name)
		binds[name] = nil
		refreshBinds()
	end
	function api.Destroy()
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		menuToken = menuToken + 1
		pcall(function()
			main.Visible = true
			main.GroupTransparency = 0
			main.Position = basePos
			mainScale:Destroy()
		end)
		for i = 1, #roots do
			pcall(function()
				roots[i]:Destroy()
			end)
		end
		roots = {}
	end
	return api
end

return Module
