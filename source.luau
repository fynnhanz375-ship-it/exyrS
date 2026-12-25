--[[
    EXYR — Roblox client cheat (single-file build)
    Aimbot | Silent Aim | Magic Bullet | ESP | Exploits | Misc | Configs
    Boot splash with EXYR, menu opens on RightShift.
    Generated single-file build — paste into your executor or host as source.luau.
]]

-- ===================== [part1.luau] =====================
--[[
    CHRISTMAS CHEAT — universal Roblox client cheat
    Part 1/3: core state, config, FOV drawing, aimbot, silent aim, exploits, keybinds.
    Concatenate part1 + part2 + part3 into ONE LocalScript and run it in your executor.
]]

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local TweenService     = game:GetService("TweenService")
local HttpService      = game:GetService("HttpService")
local Lighting         = game:GetService("Lighting")
local Stats            = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local mouse = LocalPlayer:GetMouse()

local CC = {}
CC.conns = {}
CC.drawings = {}
CC.uiDirty = false
CC.listening = nil   -- section currently waiting for a keybind press ("Aim" | "Silent")
CC.hookError = nil

-- ============================================================
-- CONFIG
-- ============================================================
local Config = {
    Aim = {
        Enabled = false,
        Key = { Type = "None", Name = "" },
        Part = "Head",
        FOV = 140,
        Color = { 255, 255, 255 },
        RotateFOV = false,
        RotateSpeed = 90,
        Smooth = 35,
        MaxDist = 600,
        Visible = true,
        Team = true,
    },
    Silent = {
        Enabled = false,
        Key = { Type = "None", Name = "" },
        Part = "Head",
        FOV = 140,
        Color = { 255, 180, 80 },
        RotateFOV = false,
        RotateSpeed = 90,
        MaxDist = 600,
        Visible = true,
        Team = true,
    },
    ESP = {
        Enabled = true,
        Box = true,
        Skeleton = true,
        Name = true,
        Health = true,
        Distance = true,
        Tracer = false,
        TeamColor = false,
        MaxDist = 1000,
        Color = { 255, 70, 70 },
    },
    Exploits = {
        NoRecoil = false,
        NoSpread = false,
        Magic = false,
        Spin = false,
        SpinSpeed = 180,
        SpinDir = "Right",
    },
    Misc = {
        FPS = true,
        ShowInfo = true,
        FPSBoost = false,
        Potato = false,
    },
}
CC.Config = Config

-- ============================================================
-- BASE64 (config share codes)
-- ============================================================
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function b64encode(data)
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = (a or 0) * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64
        out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1)
            .. (b and B64:sub(c3 + 1, c3 + 1) or "=")
            .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
    end
    return table.concat(out)
end

local function b64decode(data)
    data = data:gsub("[^%w%+/=]", "")
    local lookup = {}
    for i = 1, 64 do lookup[B64:sub(i, i)] = i - 1 end
    local out = {}
    local buf, bits = 0, 0
    for i = 1, #data do
        local ch = data:sub(i, i)
        if ch == "=" then break end
        local v = lookup[ch]
        if v then
            buf = buf * 64 + v
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local byte = math.floor(buf / (2 ^ bits)) % 256
                out[#out + 1] = string.char(byte)
                buf = buf % (2 ^ bits)
            end
        end
    end
    return table.concat(out)
end

CC.b64encode = b64encode
CC.b64decode = b64decode

-- ============================================================
-- DRAWING WRAPPER
-- ============================================================
local function newDraw(kind, props)
    if not Drawing then return nil end
    local ok, obj = pcall(Drawing.new, kind)
    if not ok or not obj then return nil end
    for k, v in pairs(props or {}) do
        pcall(function() obj[k] = v end)
    end
    CC.drawings[#CC.drawings + 1] = obj
    return obj
end
CC.newDrawing = newDraw

local function destroyDrawing(obj)
    if not obj then return end
    pcall(function() obj.Visible = false end)
    pcall(function() obj:Remove() end)
end
CC.destroyDrawing = destroyDrawing

-- ============================================================
-- TARGETING HELPERS
-- ============================================================
local function characterAlive(plr)
    local char = plr.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return nil end
    return char
end

local function isVisible(targetPart, targetChar)
    local cam = Workspace.CurrentCamera
    if not cam then return false end
    local origin = cam.CFrame.Position
    local dir = targetPart.Position - origin
    if dir.Magnitude < 0.05 then return true end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true
    local filter = {}
    local lc = LocalPlayer.Character
    if lc then filter[#filter + 1] = lc end
    if targetChar then filter[#filter + 1] = targetChar end
    params.FilterDescendantsInstances = filter

    local ok, hit = pcall(function()
        return Workspace:Raycast(origin, dir, params)
    end)
    if not ok then return false end
    return hit == nil
end
CC.isVisible = isVisible

local function getMouseHitPos()
    local ok, pos = pcall(function() return mouse.Hit.Position end)
    if ok and typeof(pos) == "Vector3" then return pos end
    local cam = Workspace.CurrentCamera
    return cam and cam.CFrame.Position or Vector3.new(0, 0, 0)
end
CC.getMouseHitPos = getMouseHitPos

-- Nearest valid target to the screen center inside the FOV radius.
local function getTarget(settings)
    local cam = Workspace.CurrentCamera
    if not cam then return nil end
    local vp = cam.ViewportSize
    if vp.X <= 0 or vp.Y <= 0 then return nil end
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local camPos = cam.CFrame.Position

    local bestPart, bestPlr, bestScore = nil, nil, math.huge
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local sameTeam = settings.Team and plr.Team ~= nil and plr.Team == LocalPlayer.Team
            if not sameTeam then
                local char = characterAlive(plr)
                if char then
                    local part = char:FindFirstChild(settings.Part)
                    if not (part and part:IsA("BasePart")) then
                        part = char:FindFirstChild("HumanoidRootPart")
                    end
                    if part and part:IsA("BasePart") then
                        local wp = part.Position
                        if (wp - camPos).Magnitude <= settings.MaxDist then
                            local sp, onScreen = cam:WorldToViewportPoint(wp)
                            if onScreen and sp.Z > 0 then
                                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                                if d <= settings.FOV and d < bestScore then
                                    if (not settings.Visible) or isVisible(part, char) then
                                        bestPart, bestPlr, bestScore = part, plr, d
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return bestPart, bestPlr, bestScore
end
CC.getTarget = getTarget

-- ============================================================
-- FOV CIRCLE + ROTATING MARKER
-- ============================================================
local fovState = {
    Aim = { circle = nil, l1 = nil, l2 = nil, angle = 0 },
    Silent = { circle = nil, l1 = nil, l2 = nil, angle = 0 },
}

local function updateFovSet(name, settings, dt, center)
    if not Drawing then return end
    local st = fovState[name]
    if not st.circle then
        st.circle = newDraw("Circle", { Filled = false, Thickness = 2, NumSides = 64 })
        st.l1 = newDraw("Line", { Thickness = 2 })
        st.l2 = newDraw("Line", { Thickness = 2 })
    end
    if not st.circle then return end

    st.circle.Visible = settings.Enabled
    if not settings.Enabled then
        if st.l1 then st.l1.Visible = false end
        if st.l2 then st.l2.Visible = false end
        return
    end

    local col = Color3.fromRGB(settings.Color[1], settings.Color[2], settings.Color[3])
    local radius = settings.FOV
    st.circle.Position = center
    st.circle.Radius = radius
    st.circle.Color = col

    local showArrow = settings.RotateFOV
    if st.l1 then st.l1.Visible = showArrow end
    if st.l2 then st.l2.Visible = showArrow end
    if showArrow and st.l1 and st.l2 then
        st.angle = (st.angle + math.rad(settings.RotateSpeed) * dt) % (2 * math.pi)
        local radial = Vector2.new(math.cos(st.angle), math.sin(st.angle))
        local tangent = Vector2.new(-math.sin(st.angle), math.cos(st.angle))
        local tip = center + radial * radius
        local a = tip - radial * 14 - tangent * 7
        local b = tip - radial * 14 + tangent * 7
        st.l1.From = a
        st.l1.To = tip
        st.l1.Color = col
        st.l2.From = tip
        st.l2.To = b
        st.l2.Color = col
    end
end

-- ============================================================
-- AIMBOT (camera)
-- ============================================================
local function updateAimbot(dt)
    local s = Config.Aim
    if not s.Enabled then return end
    local part = getTarget(s)
    if not part then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local camCF = cam.CFrame
    local desired = CFrame.lookAt(camCF.Position, part.Position)
    local base = 1 - math.clamp(s.Smooth, 0, 100) / 100
    if base < 0.02 then base = 0.02 end
    local alpha = 1 - (1 - base) ^ (dt * 60)
    cam.CFrame = camCF:Lerp(desired, alpha)
end

-- ============================================================
-- SILENT AIM + MAGIC BULLET + NO SPREAD (namecall hook)
-- ============================================================
local function magicSettings()
    local s = Config.Silent
    return {
        Part = s.Part,
        FOV = s.FOV,
        MaxDist = s.MaxDist,
        Visible = false,
        Team = s.Team,
    }
end

local function rewriteFireArgs(...)
    local args = table.pack(...)
    local changed = false

    local silentPart = nil
    if Config.Silent.Enabled then
        silentPart = getTarget(Config.Silent)
    end
    local magicPart = nil
    if Config.Exploits.Magic then
        magicPart = getTarget(magicSettings())
    end

    local mp = getMouseHitPos()
    local cam = Workspace.CurrentCamera
    local camPos = cam and cam.CFrame.Position or nil
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")

    if (silentPart or magicPart) and camPos then
        local hitIdx, originIdx, isHit = {}, {}, {}
        for i = 1, args.n do
            local v = args[i]
            if typeof(v) == "Vector3" then
                if (v - mp).Magnitude <= 48 then
                    hitIdx[#hitIdx + 1] = i
                    isHit[i] = true
                end
                if (v - camPos).Magnitude <= 6
                    or (hrp and (v - hrp.Position).Magnitude <= 6) then
                    originIdx[#originIdx + 1] = i
                end
            end
        end

        if magicPart then
            local tp = magicPart.Position
            local away = camPos - tp
            local nearTarget = tp
            if away.Magnitude > 0.1 then
                nearTarget = tp + away.Unit * 2.5
            end
            for _, i in ipairs(hitIdx) do
                args[i] = tp
                changed = true
            end
            for _, i in ipairs(originIdx) do
                if not isHit[i] then
                    args[i] = nearTarget
                    changed = true
                end
            end
        elseif silentPart then
            local tp = silentPart.Position
            for _, i in ipairs(hitIdx) do
                args[i] = tp
                changed = true
            end
        end
    end

    if Config.Exploits.NoSpread then
        for i = 1, args.n do
            local v = args[i]
            if typeof(v) == "number" and v > 0 and v < 4
                and math.abs(v - math.floor(v)) > 1e-5 then
                args[i] = 0
                changed = true
            end
        end
    end

    return changed, args
end

local function installSilentHook()
    if not (hookmetamethod and getnamecallmethod and getrawmetatable and setreadonly and newcclosure) then
        CC.hookError = "executor lacks hookmetamethod/getrawmetatable — silent aim & no spread off"
        return
    end
    local ok, err = pcall(function()
        local mt = getrawmetatable(game)
        local old = mt.__namecall
        setreadonly(mt, false)
        mt.__namecall = newcclosure(function(self, ...)
            local method = getnamecallmethod()
            if (method == "FireServer" or method == "InvokeServer")
                and (Config.Silent.Enabled or Config.Exploits.NoSpread or Config.Exploits.Magic) then
                local ok2, changed, args = pcall(rewriteFireArgs, ...)
                if ok2 and changed and args then
                    return old(self, table.unpack(args, 1, args.n))
                end
            end
            return old(self, ...)
        end)
    end)
    if not ok then CC.hookError = tostring(err) end
end

-- ============================================================
-- NO RECOIL (camera kick cancel while firing)
-- ============================================================
local firing = false
local recoilRot = nil

local function updateNoRecoil()
    if not Config.Exploits.NoRecoil then return end
    if not firing or not recoilRot then return end
    local cam = Workspace.CurrentCamera
    if cam then
        cam.CFrame = CFrame.new(cam.CFrame.Position) * recoilRot
    end
end

-- ============================================================
-- SPINBOT
-- ============================================================
local spinAngle = 0

local function updateSpin(dt)
    if not Config.Exploits.Spin then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and hrp:IsA("BasePart") then
        local dir = (Config.Exploits.SpinDir == "Left") and -1 or 1
        spinAngle = (spinAngle + math.rad(Config.Exploits.SpinSpeed) * dir * dt) % (2 * math.pi)
        hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, spinAngle, 0)
    end
end

-- ============================================================
-- KEYBINDS
-- ============================================================
local function startListen(sectionName)
    CC.listening = sectionName
    CC.uiDirty = true
end
CC.startListen = startListen

local function bindMatches(bind, input)
    if not bind or bind.Type == "None" then return false end
    if bind.Type == "Key" then
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return false end
        return input.KeyCode == Enum.KeyCode[bind.Name]
    elseif bind.Type == "Mouse" then
        local ut = Enum.UserInputType[bind.Name]
        return ut ~= nil and input.UserInputType == ut
    end
    return false
end
CC.bindMatches = bindMatches

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if CC.unloaded then return end
    if CC.listening then
        local section = Config[CC.listening]
        local handled = false
        if input.UserInputType == Enum.UserInputType.Keyboard then
            handled = true
            if input.KeyCode == Enum.KeyCode.Escape then
                -- cancel, leave old binding untouched
            elseif input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.Delete then
                section.Key = { Type = "None", Name = "" }
            elseif input.KeyCode ~= Enum.KeyCode.Unknown then
                section.Key = { Type = "Key", Name = input.KeyCode.Name }
            end
        elseif not gameProcessed and (input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.MouseButton2
            or input.UserInputType == Enum.UserInputType.MouseButton3) then
            handled = true
            section.Key = { Type = "Mouse", Name = input.UserInputType.Name }
        end
        if handled then
            CC.listening = nil
            CC.uiDirty = true
        end
        return
    end

    if input.UserInputType == Enum.UserInputType.MouseButton1 and not gameProcessed then
        firing = true
        local cam = Workspace.CurrentCamera
        recoilRot = cam and cam.CFrame.Rotation or nil
    end

    if gameProcessed then return end
    for _, sectionName in ipairs({ "Aim", "Silent" }) do
        local section = Config[sectionName]
        if bindMatches(section.Key, input) then
            section.Enabled = not section.Enabled
            CC.uiDirty = true
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if CC.unloaded then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        firing = false
        recoilRot = nil
    end
end)

-- ============================================================
-- PART 1 RENDER LOOP
-- ============================================================
table.insert(CC.conns, RunService.RenderStepped:Connect(function(dt)
    local cam = Workspace.CurrentCamera
    if cam then
        local center = cam.ViewportSize * 0.5
        updateFovSet("Aim", Config.Aim, dt, center)
        updateFovSet("Silent", Config.Silent, dt, center)
    end
    updateNoRecoil()
    updateAimbot(dt)
    updateSpin(dt)
end))

installSilentHook()

--[[
    END OF PART 1/3
    Part 2/3 (next message): ESP (box, skeleton, name, health, distance, tracer)
    + Misc (FPS/info, FPS boost, potato graphics, graphics restore, unload).
    Part 3/3 (after that): full Christmas GUI, all tabs, keybind widgets,
    config save/load/share/import.
]]

-- ===================== [part2.luau] =====================
--[[
    CHRISTMAS CHEAT — Part 2/3
    ESP (box, skeleton R6/R15, name, health, distance, tracer, team color),
    Misc (FPS/ping info, FPS boost, potato graphics with full restore),
    stealth passes (throttled drawing, lazy allocation, full teardown).
    Append directly AFTER part1.luau in the same LocalScript.
]]

-- ============================================================
-- STEALTH HELPERS
-- ============================================================
local function rndHex(len)
    local hex = "0123456789abcdef"
    local out = {}
    for i = 1, len do
        local idx = math.random(1, 16)
        out[i] = hex:sub(idx, idx)
    end
    return table.concat(out)
end
CC.rndHex = rndHex

-- ============================================================
-- ESP
-- ============================================================
local BONES_R15 = {
    { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}

local BONES_R6 = {
    { "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
    { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

local ESP_DRAW_KEYS = { "box", "name", "dist", "tracer", "hpBg", "hpFill" }
local espData = {}

local function hideState(st)
    for _, key in ipairs(ESP_DRAW_KEYS) do
        local obj = st[key]
        if obj then pcall(function() obj.Visible = false end) end
    end
    for _, ln in ipairs(st.lines) do
        pcall(function() ln.Visible = false end)
    end
end

local function clearLines(st)
    for _, ln in ipairs(st.lines) do
        destroyDrawing(ln)
    end
    table.clear(st.lines)
    st.boneMode = nil
end

local function dropEspState(st)
    hideState(st)
    clearLines(st)
    for _, key in ipairs(ESP_DRAW_KEYS) do
        destroyDrawing(st[key])
        st[key] = nil
    end
end

local function ensureLines(st, mode)
    local conns = (mode == "R15") and BONES_R15 or BONES_R6
    if st.boneMode ~= mode or #st.lines ~= #conns then
        clearLines(st)
        for i = 1, #conns do
            local ln = newDraw("Line", { Thickness = 1, Visible = false })
            if ln then st.lines[i] = ln end
        end
        st.boneMode = mode
    end
    return conns
end

local function healthColor(frac)
    frac = math.clamp(frac, 0, 1)
    if frac > 0.5 then
        return Color3.fromRGB(math.floor(255 * (1 - frac) * 2), 255, 60)
    end
    return Color3.fromRGB(255, math.floor(255 * frac * 2), 60)
end

local function updatePlayerESP(plr, cam, vp, camPos, defaultColor)
    local s = Config.ESP
    local st = espData[plr]
    if not st then
        st = { lines = {} }
        espData[plr] = st
    end

    local char = characterAlive(plr)
    if not char then hideState(st); return end

    local cf, sz = nil, nil
    local ok = pcall(function() cf, sz = char:GetBoundingBox() end)
    if not (ok and cf and sz) then hideState(st); return end

    local dist = (cf.Position - camPos).Magnitude
    if dist > s.MaxDist then hideState(st); return end

    local hx, hy, hz = sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5
    local corners = {
        cf * Vector3.new(-hx, -hy, -hz), cf * Vector3.new(hx, -hy, -hz),
        cf * Vector3.new(-hx, hy, -hz),  cf * Vector3.new(hx, hy, -hz),
        cf * Vector3.new(-hx, -hy, hz),  cf * Vector3.new(hx, -hy, hz),
        cf * Vector3.new(-hx, hy, hz),   cf * Vector3.new(hx, hy, hz),
    }
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    local behind = false
    for i = 1, 8 do
        local sp = cam:WorldToViewportPoint(corners[i])
        if sp.Z <= 0 then behind = true; break end
        if sp.X < minX then minX = sp.X end
        if sp.X > maxX then maxX = sp.X end
        if sp.Y < minY then minY = sp.Y end
        if sp.Y > maxY then maxY = sp.Y end
    end
    if behind then hideState(st); return end

    local w, h = maxX - minX, maxY - minY
    if w <= 0 or h <= 0 then hideState(st); return end
    local cx = (minX + maxX) * 0.5

    local col = defaultColor
    if s.TeamColor and plr.Team then
        local cok, c = pcall(function() return plr.TeamColor.Color end)
        if cok and c then col = c end
    end

    -- Box
    if s.Box then
        if not st.box then st.box = newDraw("Square", { Filled = false, Thickness = 1 }) end
        if st.box then
            st.box.Visible = true
            st.box.Position = Vector2.new(minX, minY)
            st.box.Size = Vector2.new(w, h)
            st.box.Color = col
        end
    elseif st.box then
        st.box.Visible = false
    end

    -- Name
    if s.Name then
        if not st.name then
            st.name = newDraw("Text", { Size = 14, Center = true, Outline = true, OutlineColor = Color3.new(0, 0, 0) })
        end
        if st.name then
            st.name.Visible = true
            st.name.Text = plr.Name
            st.name.Position = Vector2.new(cx, minY - 16)
            st.name.Color = col
        end
    elseif st.name then
        st.name.Visible = false
    end

    -- Distance
    if s.Distance then
        if not st.dist then
            st.dist = newDraw("Text", { Size = 13, Center = true, Outline = true, OutlineColor = Color3.new(0, 0, 0) })
        end
        if st.dist then
            st.dist.Visible = true
            st.dist.Text = string.format("%d studs", math.floor(dist + 0.5))
            st.dist.Position = Vector2.new(cx, maxY + 2)
            st.dist.Color = col
        end
    elseif st.dist then
        st.dist.Visible = false
    end

    -- Tracer
    if s.Tracer then
        if not st.tracer then st.tracer = newDraw("Line", { Thickness = 1 }) end
        if st.tracer then
            st.tracer.Visible = true
            st.tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
            st.tracer.To = Vector2.new(cx, maxY)
            st.tracer.Color = col
        end
    elseif st.tracer then
        st.tracer.Visible = false
    end

    -- Health bar (filled squares, left of the box)
    local hum = s.Health and char:FindFirstChildOfClass("Humanoid") or nil
    if s.Health and hum and hum.MaxHealth > 0 then
        if not st.hpBg then st.hpBg = newDraw("Square", { Filled = true, Thickness = 0 }) end
        if not st.hpFill then st.hpFill = newDraw("Square", { Filled = true, Thickness = 0 }) end
        local frac = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
        if st.hpBg then
            st.hpBg.Visible = true
            st.hpBg.Position = Vector2.new(minX - 8, minY)
            st.hpBg.Size = Vector2.new(4, h)
            st.hpBg.Color = Color3.fromRGB(0, 0, 0)
            st.hpBg.Transparency = 0.4
        end
        if st.hpFill then
            st.hpFill.Visible = true
            st.hpFill.Position = Vector2.new(minX - 7, minY + h * (1 - frac))
            st.hpFill.Size = Vector2.new(2, math.max(h * frac, 1))
            st.hpFill.Color = healthColor(frac)
            st.hpFill.Transparency = 0
        end
    else
        if st.hpBg then st.hpBg.Visible = false end
        if st.hpFill then st.hpFill.Visible = false end
    end

    -- Skeleton
    if s.Skeleton then
        local mode = char:FindFirstChild("UpperTorso") and "R15" or "R6"
        local conns = ensureLines(st, mode)
        for i = 1, #conns do
            local ln = st.lines[i]
            if ln then
                local a = char:FindFirstChild(conns[i][1])
                local b = char:FindFirstChild(conns[i][2])
                if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
                    local pa = cam:WorldToViewportPoint(a.Position)
                    local pb = cam:WorldToViewportPoint(b.Position)
                    if pa.Z > 0 and pb.Z > 0 then
                        ln.Visible = true
                        ln.From = Vector2.new(pa.X, pa.Y)
                        ln.To = Vector2.new(pb.X, pb.Y)
                        ln.Color = col
                    else
                        ln.Visible = false
                    end
                else
                    ln.Visible = false
                end
            end
        end
    elseif st.boneMode then
        clearLines(st)
    end
end

local espAccum = 0
local espActive = false

local function updateESP(dt)
    espAccum += dt
    if espAccum < 0.02 then return end
    espAccum = 0

    local s = Config.ESP
    if not (s.Enabled and Drawing) then
        if espActive then
            for _, st in pairs(espData) do hideState(st) end
            espActive = false
        end
        return
    end
    espActive = true

    local cam = Workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    local camPos = cam.CFrame.Position
    local defaultColor = Color3.fromRGB(s.Color[1], s.Color[2], s.Color[3])

    -- drop state for players who left
    for plr, st in pairs(espData) do
        if plr.Parent == nil then
            dropEspState(st)
            espData[plr] = nil
        end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local ok = pcall(updatePlayerESP, plr, cam, vp, camPos, defaultColor)
            if not ok then
                local st = espData[plr]
                if st then hideState(st) end
            end
        end
    end
end

-- ============================================================
-- GRAPHICS (FPS boost + potato), every write saved for restore
-- ============================================================
local Gfx = { saved = {} }
local gfxToken = 0

local function saveGfx(obj, prop)
    local bucket = Gfx.saved[obj]
    if not bucket then
        bucket = {}
        Gfx.saved[obj] = bucket
    end
    if bucket[prop] == nil then
        local ok, val = pcall(function() return obj[prop] end)
        if ok then bucket[prop] = val end
    end
end

local function writeGfx(obj, prop, val)
    saveGfx(obj, prop)
    pcall(function() obj[prop] = val end)
end

local function restoreGfx()
    for obj, bucket in pairs(Gfx.saved) do
        for prop, val in pairs(bucket) do
            pcall(function() obj[prop] = val end)
        end
    end
    table.clear(Gfx.saved)
end

local function applyBoost(token)
    if token ~= gfxToken then return end
    writeGfx(Lighting, "GlobalShadows", false)
    local ok, list = pcall(function() return Lighting:GetDescendants() end)
    if not ok or not list then return end
    for _, d in ipairs(list) do
        if token ~= gfxToken then return end
        if d:IsA("PostEffect") then
            writeGfx(d, "Enabled", false)
        end
    end
end

local function applyPotato(token)
    if token ~= gfxToken then return end
    local terrain = Workspace:FindFirstChildOfClass("Terrain")
    if terrain then
        writeGfx(terrain, "WaterWaveSize", 0)
        writeGfx(terrain, "WaterWaveSpeed", 0)
        writeGfx(terrain, "WaterReflectance", 0)
        writeGfx(terrain, "WaterTransparency", 1)
    end

    local ok, list = pcall(function() return Workspace:GetDescendants() end)
    if not ok or not list then return end
    local count = 0
    for _, d in ipairs(list) do
        count += 1
        if count % 4000 == 0 then
            task.wait()
            if token ~= gfxToken then return end
        end
        if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail")
            or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") then
            writeGfx(d, "Enabled", false)
        elseif d:IsA("Light") then
            writeGfx(d, "Enabled", false)
        elseif d:IsA("Atmosphere") or d:IsA("Clouds") then
            writeGfx(d, "Density", 0)
        elseif d:IsA("Decal") or d:IsA("Texture") then
            writeGfx(d, "Transparency", 1)
        end
    end
end

local function refreshGraphics()
    gfxToken += 1
    local token = gfxToken
    restoreGfx()
    if not (Config.Misc.FPSBoost or Config.Misc.Potato) then return end
    task.spawn(function()
        applyBoost(token)
        if Config.Misc.Potato then
            applyPotato(token)
        end
    end)
end
CC.refreshGraphics = refreshGraphics

-- ============================================================
-- STATS (FPS / PING / INFO)
-- ============================================================
CC.stats = { fps = 0, ping = 0 }

local function getInfo()
    local clock = os.time()
    local timeStr = "--:--:--"
    local ok, formatted = pcall(function() return os.date("%H:%M:%S", clock) end)
    if ok and type(formatted) == "string" then timeStr = formatted end
    return {
        fps = CC.stats.fps,
        ping = CC.stats.ping,
        time = timeStr,
        player = LocalPlayer.Name,
        place = tostring(game.PlaceId),
        job = tostring(game.JobId or ""),
    }
end
CC.getInfo = getInfo

-- ============================================================
-- UNLOAD (full teardown, restores graphics, kills GUI + drawings)
-- ============================================================
function CC.unload()
    if CC.unloaded then return end
    CC.unloaded = true
    Config.Aim.Enabled = false
    Config.Silent.Enabled = false
    Config.ESP.Enabled = false
    Config.Exploits.NoRecoil = false
    Config.Exploits.NoSpread = false
    Config.Exploits.Magic = false
    Config.Exploits.Spin = false
    gfxToken += 1
    for _, c in ipairs(CC.conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(CC.conns)
    restoreGfx()
    for plr, st in pairs(espData) do
        dropEspState(st)
        espData[plr] = nil
    end
    for i = #CC.drawings, 1, -1 do
        destroyDrawing(CC.drawings[i])
    end
    table.clear(CC.drawings)
    if CC.gui then
        pcall(function() CC.gui:Destroy() end)
        CC.gui = nil
    end
end

-- ============================================================
-- PART 2 RENDER LOOP
-- ============================================================
do
    local frames = 0
    local accum = 0
    table.insert(CC.conns, RunService.RenderStepped:Connect(function(dt)
        frames += 1
        accum += dt
        if accum >= 1 then
            CC.stats.fps = math.floor(frames / accum + 0.5)
            frames = 0
            accum = 0
            pcall(function()
                local item = Stats.Network.ServerStatsItem["Data Ping"]
                if item then
                    CC.stats.ping = math.floor(item:GetValue() + 0.5)
                end
            end)
        end
        if not CC.unloaded then
            updateESP(dt)
        end
    end))
end

-- ===================== [part3a.luau] =====================
--[[
    CHRISTMAS CHEAT — Part 3a/3
    GUI shell, festive theme, snow, sidebar, titlebar, widget kit.
    Append directly AFTER part2.luau (then part3b.luau after this).
]]

local T = {
    bg0 = Color3.fromRGB(8, 18, 12), bg1 = Color3.fromRGB(21, 46, 30),
    panel = Color3.fromRGB(16, 34, 24), panel2 = Color3.fromRGB(24, 50, 35),
    line = Color3.fromRGB(46, 86, 58), track = Color3.fromRGB(30, 56, 40),
    dark = Color3.fromRGB(8, 16, 12),
    leaf = Color3.fromRGB(44, 142, 80), leafHi = Color3.fromRGB(98, 214, 130),
    red = Color3.fromRGB(184, 38, 46), redHi = Color3.fromRGB(240, 84, 86),
    gold = Color3.fromRGB(242, 199, 96), goldLo = Color3.fromRGB(168, 122, 44),
    text = Color3.fromRGB(238, 246, 238), muted = Color3.fromRGB(152, 178, 158),
}

local function inst(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function corner(parent, r)
    return inst("UICorner", { CornerRadius = UDim.new(0, r or 8) }, parent)
end

local function stroke(parent, color, thickness, transparency)
    return inst("UIStroke", { Color = color, Thickness = thickness or 1, Transparency = transparency or 0 }, parent)
end

local function grad(parent, c0, c1, rotation)
    return inst("UIGradient", { Color = ColorSequence.new(c0, c1), Rotation = rotation or 0 }, parent)
end

local function pickParent()
    local ok, hui = pcall(function() return gethui() end)
    if ok and hui then return hui end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then return cg end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local W, H = 760, 520

-- ============================================================
-- ROOT + WINDOW
-- ============================================================
local gui = inst("ScreenGui", {
    Name = rndHex(10), ResetOnSpawn = false, IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999,
}, pickParent())
CC.gui = gui

local main = inst("Frame", {
    Name = rndHex(8), Size = UDim2.new(0, W, 0, H), Position = UDim2.new(0.5, -W / 2, 0.5, -H / 2),
    BackgroundColor3 = T.bg1, BorderSizePixel = 0, Active = true,
}, gui)
corner(main, 16)
local mainGrad = grad(main, T.bg1, T.bg0, 125)
local mainStroke = stroke(main, T.gold, 1.5, 0.15)
pcall(function()
    inst("UIGradient", { Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, T.red), ColorSequenceKeypoint.new(0.5, T.gold),
        ColorSequenceKeypoint.new(1, T.leafHi),
    }) }, mainStroke)
end)

-- Snow overlay (26 low-cost particles, paused when hidden/minimized)
local snowLayer = inst("Frame", {
    Name = rndHex(6), BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
    ZIndex = 30, ClipsDescendants = true,
}, main)
local snowParts = {}
for i = 1, 26 do
    local sz = math.random(2, 4)
    local f = inst("Frame", {
        BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35 + math.random() * 0.4,
        Size = UDim2.fromOffset(sz, sz), Position = UDim2.fromOffset(math.random(0, W), math.random(0, H)),
        ZIndex = 30, BorderSizePixel = 0,
    }, snowLayer)
    corner(f, sz)
    snowParts[i] = {
        f = f, x = math.random(0, W), y = math.random(0, H),
        spd = 18 + math.random() * 34, sway = 6 + math.random() * 16,
        phase = math.random() * 6.28,
    }
end

-- ============================================================
-- SIDEBAR + TABS
-- ============================================================
local sidebar = inst("Frame", {
    Size = UDim2.new(0, 154, 0, 456), Position = UDim2.new(0, 10, 0, 54),
    BackgroundColor3 = T.panel, BackgroundTransparency = 0.12, ZIndex = 5, BorderSizePixel = 0,
}, main)
corner(sidebar, 12)
stroke(sidebar, T.line, 1, 0.35)
inst("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, sidebar)
inst("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, sidebar)

local pagesHost = inst("Frame", {
    Size = UDim2.new(0, 576, 0, 456), Position = UDim2.new(0, 174, 0, 54),
    BackgroundTransparency = 1, ZIndex = 4,
}, main)

local TAB_NAMES = { "Aimbot", "Silent Aim", "ESP", "Exploits", "Misc", "Configs" }
local tabButtons, tabPages = {}, {}
local activeTab = nil
local popup = nil
local closePopup

local function selectTab(idx)
    if activeTab == idx then return end
    activeTab = idx
    for i, p in ipairs(tabPages) do p.Visible = (i == idx) end
    for i, tb in ipairs(tabButtons) do
        local on = (i == idx)
        tb.btn.BackgroundColor3 = on and T.leaf or T.panel2
        tb.btn.BackgroundTransparency = on and 0 or 0.35
        tb.btn.TextColor3 = on and T.text or T.muted
        tb.btn.Font = on and Enum.Font.GothamBold or Enum.Font.Gotham
        tb.accent.Visible = on
    end
    if closePopup then closePopup() end
end

for i, nm in ipairs(TAB_NAMES) do
    local btn = inst("TextButton", {
        Text = "  " .. nm, Font = Enum.Font.Gotham, TextSize = 14, TextColor3 = T.muted,
        BackgroundColor3 = T.panel2, BackgroundTransparency = 0.35, AutoButtonColor = false,
        Size = UDim2.new(1, 0, 0, 36), LayoutOrder = i, ZIndex = 6,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, sidebar)
    corner(btn, 8)
    local accent = inst("Frame", {
        Size = UDim2.new(0, 3, 0, 18), Position = UDim2.new(0, 6, 0.5, -9),
        BackgroundColor3 = T.gold, BorderSizePixel = 0, ZIndex = 7, Visible = false,
    }, btn)
    corner(accent, 2)
    btn.Activated:Connect(function() selectTab(i) end)
    tabButtons[i] = { btn = btn, accent = accent }

    local pg = inst("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 2, ScrollBarImageColor3 = T.leaf, ScrollBarImageTransparency = 0.4,
        Visible = (i == 1), ZIndex = 5, ClipsDescendants = true,
    }, pagesHost)
    inst("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, pg)
    inst("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 12) }, pg)
    tabPages[i] = pg
end

local hint = inst("TextLabel", {
    Text = "R-SHIFT  show / hide\nKey field: click, then press\nany key or mouse button.\nESC cancels capture.",
    Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = T.muted, BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 68), LayoutOrder = 99, TextWrapped = true,
    TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 6,
}, sidebar)

-- ============================================================
-- TITLEBAR
-- ============================================================
local dragging = false
local minimized = false

local title = inst("Frame", {
    Name = rndHex(6), Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, ZIndex = 5, Active = true,
}, main)
inst("TextLabel", {
    Text = "❄", Font = Enum.Font.GothamBold, TextSize = 22, TextColor3 = T.gold,
    BackgroundTransparency = 1, Position = UDim2.new(0, 14, 0, 8), Size = UDim2.new(0, 28, 0, 30), ZIndex = 6,
}, title)
local titleText = inst("TextLabel", {
    Text = "EXYR", Font = Enum.Font.GothamBlack, TextSize = 22, TextColor3 = T.text,
    BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
    Position = UDim2.new(0, 42, 0, 11), Size = UDim2.new(0, 220, 0, 26), ZIndex = 6,
}, title)
local titleGrad = grad(titleText, T.gold, T.text, 0)

local function titleBtn(txt, xoff, col, cb)
    local b = inst("TextButton", {
        Text = txt, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = col,
        BackgroundColor3 = T.panel2, BackgroundTransparency = 0.15, AutoButtonColor = false,
        Size = UDim2.new(0, 26, 0, 26), Position = UDim2.new(1, xoff, 0, 10), ZIndex = 7,
    }, title)
    corner(b, 7)
    b.Activated:Connect(cb)
    return b
end

local function toggleMinimize()
    minimized = not minimized
    TweenService:Create(main, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = UDim2.new(0, W, 0, minimized and 46 or H),
    }):Play()
    sidebar.Visible = not minimized
    pagesHost.Visible = not minimized
    if minimized and closePopup then closePopup() end
end

titleBtn("—", -70, T.gold, toggleMinimize)
titleBtn("×", -38, T.redHi, function() gui.Enabled = false end)

title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
    end
end)

-- ============================================================
-- REFRESHERS (no page rebuilds — widgets re-read Config)
-- ============================================================
CC.refreshers = {}
local refreshers = CC.refreshers
local function addRefresher(fn)
    refreshers[#refreshers + 1] = fn
    pcall(fn, false)
end
function CC.refreshUI()
    for _, fn in ipairs(refreshers) do
        pcall(fn, true)
    end
end

-- ============================================================
-- INPUT (slider drag + window drag, all disconnectable)
-- ============================================================
local dragFn = nil
table.insert(CC.conns, UserInputService.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement then
        if dragging and not CC.unloaded then
            main.Position = main.Position + UDim2.fromOffset(input.Delta.X, input.Delta.Y)
        end
        if dragFn then dragFn(input.Position.X) end
    elseif input.UserInputType == Enum.UserInputType.Touch and dragFn then
        dragFn(input.Position.X)
    end
end))
table.insert(CC.conns, UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragFn = nil
    end
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end))

-- ============================================================
-- WIDGET KIT
-- ============================================================
local rowIndex = 0
local function addRow(parent, h)
    rowIndex += 1
    local f = inst("Frame", {
        Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = T.panel, BackgroundTransparency = 0.22,
        LayoutOrder = rowIndex, BorderSizePixel = 0,
    }, parent)
    corner(f, 9)
    return f
end

local function rowLabel(row, text, pos, size, align)
    return inst("TextLabel", {
        Text = text, Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = T.text,
        BackgroundTransparency = 1, Position = pos, Size = size,
        TextXAlignment = align or Enum.TextXAlignment.Left, ZIndex = 3,
    }, row)
end

local function addSection(parent, text)
    rowIndex += 1
    local row = inst("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = rowIndex }, parent)
    inst("TextLabel", {
        Text = text, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = T.gold,
        BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
        Position = UDim2.new(0, 8, 0, 3), Size = UDim2.new(1, -16, 0, 16), ZIndex = 3,
    }, row)
    inst("Frame", {
        Size = UDim2.new(1, -16, 0, 1), Position = UDim2.new(0, 8, 1, -3),
        BackgroundColor3 = T.line, BackgroundTransparency = 0.3, BorderSizePixel = 0,
    }, row)
    return row
end

local function addToggle(parent, label, target, key, onChange)
    local row = addRow(parent, 38)
    rowLabel(row, label, UDim2.new(0, 12, 0, 0), UDim2.new(1, -70, 1, 0))
    local rail = inst("TextButton", {
        Text = "", AutoButtonColor = false, Size = UDim2.new(0, 40, 0, 20),
        Position = UDim2.new(1, -52, 0.5, -10), BackgroundColor3 = T.track, ZIndex = 4,
    }, row)
    corner(rail, 10)
    local knob = inst("Frame", {
        Size = UDim2.new(0, 14, 0, 14), Position = UDim2.new(0, 3, 0.5, -7),
        BackgroundColor3 = T.muted, BorderSizePixel = 0, ZIndex = 5,
    }, rail)
    corner(knob, 7)

    local function apply(animate)
        local on = target[key] and true or false
        local railCol = on and T.leaf or T.track
        local knobCol = on and T.gold or T.muted
        local kpos = on and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
        if animate then
            TweenService:Create(rail, TweenInfo.new(0.15), { BackgroundColor3 = railCol }):Play()
            TweenService:Create(knob, TweenInfo.new(0.15), { Position = kpos, BackgroundColor3 = knobCol }):Play()
        else
            rail.BackgroundColor3 = railCol
            knob.Position = kpos
            knob.BackgroundColor3 = knobCol
        end
    end

    rail.Activated:Connect(function()
        target[key] = not target[key]
        apply(true)
        if onChange then onChange(target[key]) end
    end)
    addRefresher(apply)
    return row
end

local function addSlider(parent, label, target, key, minV, maxV, step, suffix, onChange)
    local row = addRow(parent, 48)
    rowLabel(row, label, UDim2.new(0, 12, 0, 4), UDim2.new(0.6, -12, 0, 18))
    local valLabel = inst("TextLabel", {
        Text = "", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = T.gold,
        BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Right,
        Position = UDim2.new(1, -140, 0, 4), Size = UDim2.new(0, 128, 0, 18), ZIndex = 3,
    }, row)
    local track = inst("Frame", {
        Size = UDim2.new(1, -24, 0, 4), Position = UDim2.new(0, 12, 0, 31),
        BackgroundColor3 = T.track, BorderSizePixel = 0, ZIndex = 3,
    }, row)
    corner(track, 2)
    local fill = inst("Frame", {
        Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = T.leafHi, BorderSizePixel = 0, ZIndex = 4,
    }, track)
    corner(fill, 2)
    grad(fill, T.leaf, T.goldLo, 0)
    local knob = inst("Frame", {
        Size = UDim2.new(0, 12, 0, 12), Position = UDim2.new(0, 12, 0, 27),
        BackgroundColor3 = T.gold, BorderSizePixel = 0, ZIndex = 6, AnchorPoint = Vector2.new(0.5, 0),
    }, row)
    corner(knob, 6)
    local hit = inst("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
        Size = UDim2.new(1, -16, 0, 44), Position = UDim2.new(0, 8, 0, 2), ZIndex = 8,
    }, row)

    local dec = (step >= 1) and 0 or ((step >= 0.1) and 1 or 2)

    local function show()
        local v = tonumber(target[key]) or minV
        local frac = 0
        if maxV > minV then frac = math.clamp((v - minV) / (maxV - minV), 0, 1) end
        fill.Size = UDim2.new(frac, 0, 1, 0)
        knob.Position = UDim2.new(frac, 12 - 24 * frac, 0, 27)
        valLabel.Text = string.format("%." .. dec .. "f", v) .. (suffix or "")
    end

    local function setFromX(x)
        local ax = track.AbsolutePosition.X
        local aw = math.max(track.AbsoluteSize.X, 1)
        local frac = math.clamp((x - ax) / aw, 0, 1)
        local raw = minV + (maxV - minV) * frac
        local v = minV + math.floor((raw - minV) / step + 0.5) * step
        v = math.clamp(v, minV, maxV)
        if step >= 1 then v = math.floor(v + 0.5) else v = math.floor(v * 1000 + 0.5) / 1000 end
        target[key] = v
        show()
        if onChange then onChange(v) end
    end

    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragFn = setFromX
            setFromX(input.Position.X)
        end
    end)
    addRefresher(show)
    return row
end

closePopup = function()
    if popup then
        pcall(function() popup:Destroy() end)
        popup = nil
    end
end

local function addDropdown(parent, label, target, key, options, onChange)
    local row = addRow(parent, 38)
    rowLabel(row, label, UDim2.new(0, 12, 0, 0), UDim2.new(1, -200, 1, 0))
    local btn = inst("TextButton", {
        Text = "", AutoButtonColor = false, Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = T.text,
        BackgroundColor3 = T.panel2, Size = UDim2.new(0, 176, 0, 26),
        Position = UDim2.new(1, -188, 0.5, -13), ZIndex = 4,
    }, row)
    corner(btn, 7)
    stroke(btn, T.line, 1, 0.2)

    local function show()
        btn.Text = tostring(target[key]) .. "  ▾"
    end

    btn.Activated:Connect(function()
        local wasOpen = popup ~= nil and popup:GetAttribute("owner") == btn
        closePopup()
        if wasOpen then return end
        local ph = #options * 26 + 12
        local pw = 176
        local rel = btn.AbsolutePosition - main.AbsolutePosition
        local px = math.clamp(rel.X, 6, W - pw - 6)
        local py = math.clamp(rel.Y + btn.AbsoluteSize.Y + 4, 6, H - ph - 6)
        popup = inst("Frame", {
            Size = UDim2.fromOffset(pw, ph), Position = UDim2.fromOffset(px, py),
            BackgroundColor3 = T.panel2, BorderSizePixel = 0, ZIndex = 80,
        }, main)
        popup:SetAttribute("owner", btn)
        corner(popup, 8)
        stroke(popup, T.gold, 1, 0.25)
        inst("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, popup)
        inst("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, popup)
        for oi, opt in ipairs(options) do
            local ob = inst("TextButton", {
                Text = opt, AutoButtonColor = false, Font = Enum.Font.Gotham, TextSize = 13,
                TextColor3 = (opt == target[key]) and T.gold or T.text,
                BackgroundColor3 = T.panel, BackgroundTransparency = 0.2,
                Size = UDim2.new(1, 0, 0, 24), LayoutOrder = oi, ZIndex = 81,
            }, popup)
            corner(ob, 6)
            ob.Activated:Connect(function()
                target[key] = opt
                closePopup()
                show()
                if onChange then onChange(opt) end
            end)
        end
    end)
    addRefresher(show)
    return row
end

local function addKeybind(parent, label, sectionName)
    local row = addRow(parent, 38)
    rowLabel(row, label, UDim2.new(0, 12, 0, 0), UDim2.new(1, -200, 1, 0))
    local btn = inst("TextButton", {
        Text = "", AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = T.gold,
        BackgroundColor3 = T.panel2, Size = UDim2.new(0, 176, 0, 26),
        Position = UDim2.new(1, -188, 0.5, -13), ZIndex = 4,
    }, row)
    corner(btn, 7)
    stroke(btn, T.line, 1, 0.2)

    local function show()
        local k = Config[sectionName].Key
        if CC.listening == sectionName then
            btn.Text = "Press a key..."
            btn.TextColor3 = T.redHi
        elseif k.Type == "None" then
            btn.Text = "None (toggle only)"
            btn.TextColor3 = T.muted
        else
            btn.Text = (k.Type == "Key" and "Key: " or "Mouse: ") .. k.Name
            btn.TextColor3 = T.gold
        end
    end

    btn.Activated:Connect(function()
        CC.listening = (CC.listening == sectionName) and nil or sectionName
        CC.refreshUI()
    end)
    addRefresher(show)
    return row
end

local function addButton(parent, label, col, cb, height)
    local row = addRow(parent, height or 40)
    local btn = inst("TextButton", {
        Text = label, AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = T.text,
        BackgroundColor3 = col, Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0.5, -14), ZIndex = 4,
    }, row)
    corner(btn, 8)
    btn.Activated:Connect(cb)
    return btn, row
end

local function addInputRow(parent, placeholder, btnLabel, col, cb)
    local row = addRow(parent, 42)
    local box = inst("TextBox", {
        Text = "", PlaceholderText = placeholder, PlaceholderColor3 = T.muted,
        Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = T.text,
        BackgroundColor3 = T.dark, ClearTextOnFocus = false,
        Size = UDim2.new(1, -116, 0, 28), Position = UDim2.new(0, 10, 0.5, -14),
        ZIndex = 4, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    corner(box, 7)
    stroke(box, T.line, 1, 0.3)
    inst("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
    local btn = inst("TextButton", {
        Text = btnLabel, AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = T.text,
        BackgroundColor3 = col, Size = UDim2.new(0, 94, 0, 28),
        Position = UDim2.new(1, -104, 0.5, -14), ZIndex = 4,
    }, row)
    corner(btn, 7)
    btn.Activated:Connect(function() cb(box) end)
    return box, btn
end

-- ===================== [part3b.luau] =====================
--[[
    CHRISTMAS CHEAT — Part 3b/3
    Tab contents, config save/load/share/import, UI render loop (snow, stats).
    Append directly AFTER part3a.luau.
]]

local PARTS = { "Head", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso" }

-- ============================================================
-- AIMBOT TAB
-- ============================================================
do
    local p = tabPages[1]
    addSection(p, "AIMBOT")
    addToggle(p, "Enable Aimbot", Config.Aim, "Enabled")
    addKeybind(p, "Toggle Keybind", "Aim")
    addDropdown(p, "Target Part", Config.Aim, "Part", PARTS)
    addSlider(p, "FOV Radius", Config.Aim, "FOV", 20, 600, 1, " px")
    addToggle(p, "Rotate FOV", Config.Aim, "RotateFOV")
    addSlider(p, "FOV Rotation Speed", Config.Aim, "RotateSpeed", 10, 360, 1, " deg/s")
    addSection(p, "FOV COLOR")
    addSlider(p, "Red", Config.Aim.Color, 1, 0, 255, 1)
    addSlider(p, "Green", Config.Aim.Color, 2, 0, 255, 1)
    addSlider(p, "Blue", Config.Aim.Color, 3, 0, 255, 1)
    addSection(p, "TARGETING")
    addSlider(p, "Smoothness", Config.Aim, "Smooth", 0, 100, 1, " %")
    addSlider(p, "Max Distance", Config.Aim, "MaxDist", 50, 2000, 10, " studs")
    addToggle(p, "Visible Check", Config.Aim, "Visible")
    addToggle(p, "Team Check", Config.Aim, "Team")
end

-- ============================================================
-- SILENT AIM TAB
-- ============================================================
do
    local p = tabPages[2]
    addSection(p, "SILENT AIM")
    addToggle(p, "Enable Silent Aim", Config.Silent, "Enabled")
    addKeybind(p, "Toggle Keybind", "Silent")
    addDropdown(p, "Target Part", Config.Silent, "Part", PARTS)
    addSlider(p, "FOV Radius", Config.Silent, "FOV", 20, 600, 1, " px")
    addToggle(p, "Rotate FOV", Config.Silent, "RotateFOV")
    addSlider(p, "FOV Rotation Speed", Config.Silent, "RotateSpeed", 10, 360, 1, " deg/s")
    addSection(p, "FOV COLOR")
    addSlider(p, "Red", Config.Silent.Color, 1, 0, 255, 1)
    addSlider(p, "Green", Config.Silent.Color, 2, 0, 255, 1)
    addSlider(p, "Blue", Config.Silent.Color, 3, 0, 255, 1)
    addSection(p, "TARGETING")
    addSlider(p, "Max Distance", Config.Silent, "MaxDist", 50, 2000, 10, " studs")
    addToggle(p, "Visible Check", Config.Silent, "Visible")
    addToggle(p, "Team Check", Config.Silent, "Team")
end

-- ============================================================
-- ESP TAB
-- ============================================================
do
    local p = tabPages[3]
    addSection(p, "ESP")
    addToggle(p, "Enable ESP", Config.ESP, "Enabled")
    addToggle(p, "Box", Config.ESP, "Box")
    addToggle(p, "Skeleton", Config.ESP, "Skeleton")
    addToggle(p, "Name", Config.ESP, "Name")
    addToggle(p, "Health Bar", Config.ESP, "Health")
    addToggle(p, "Distance", Config.ESP, "Distance")
    addToggle(p, "Tracer", Config.ESP, "Tracer")
    addToggle(p, "Team Color", Config.ESP, "TeamColor")
    addSlider(p, "Max Distance", Config.ESP, "MaxDist", 50, 3000, 25, " studs")
    addSection(p, "ESP COLOR")
    addSlider(p, "Red", Config.ESP.Color, 1, 0, 255, 1)
    addSlider(p, "Green", Config.ESP.Color, 2, 0, 255, 1)
    addSlider(p, "Blue", Config.ESP.Color, 3, 0, 255, 1)
end

-- ============================================================
-- EXPLOITS TAB
-- ============================================================
do
    local p = tabPages[4]
    addSection(p, "EXPLOITS")
    addToggle(p, "No Recoil", Config.Exploits, "NoRecoil")
    addToggle(p, "No Spread", Config.Exploits, "NoSpread")
    addToggle(p, "Magic Bullet (shoot through walls)", Config.Exploits, "Magic")
    addSection(p, "SPINBOT")
    addToggle(p, "Enable Spinbot", Config.Exploits, "Spin")
    addSlider(p, "Spin Speed", Config.Exploits, "SpinSpeed", 30, 720, 10, " deg/s")
    addDropdown(p, "Spin Direction", Config.Exploits, "SpinDir", { "Right", "Left" })
end

-- ============================================================
-- MISC TAB
-- ============================================================
local miscLabels = {}
do
    local p = tabPages[5]
    addSection(p, "MISC")
    local function gfxOnChange()
        if CC.refreshGraphics then CC.refreshGraphics() end
    end
    addToggle(p, "FPS Counter", Config.Misc, "FPS")
    addToggle(p, "Info Panel", Config.Misc, "ShowInfo")
    addToggle(p, "FPS Boost", Config.Misc, "FPSBoost", gfxOnChange)
    addToggle(p, "Potato Graphics", Config.Misc, "Potato", gfxOnChange)

    addSection(p, "INFO")
    local infoRows = {}
    local keys = {
        { "fps", "FPS" }, { "ping", "Ping" }, { "time", "Time" },
        { "player", "Player" }, { "place", "Place ID" }, { "job", "Job ID" },
    }
    for _, kv in ipairs(keys) do
        local row = addRow(p, 30)
        rowLabel(row, kv[2], UDim2.new(0, 12, 0, 0), UDim2.new(0.4, 0, 1, 0))
        miscLabels[kv[1]] = inst("TextLabel", {
            Text = "-", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = T.gold,
            BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Right,
            Position = UDim2.new(0.4, 12, 0, 0), Size = UDim2.new(0.6, -24, 1, 0), ZIndex = 3,
        }, row)
        infoRows[kv[1]] = row
    end
    addRefresher(function()
        infoRows.fps.Visible = Config.Misc.FPS and true or false
        for _, k in ipairs({ "ping", "time", "player", "place", "job" }) do
            infoRows[k].Visible = Config.Misc.ShowInfo and true or false
        end
    end)

    addSection(p, "DANGER ZONE")
    addButton(p, "HIDE UI  (RIGHT SHIFT reopens)", T.panel2, function()
        gui.Enabled = false
    end)
    addButton(p, "UNLOAD SCRIPT", T.red, function()
        CC.unload()
    end)
end

-- ============================================================
-- CONFIG BACKEND
-- ============================================================
local fs = {}
pcall(function()
    fs.write = writefile
    fs.read = readfile
    fs.list = listfiles
    fs.del = delfile
    fs.folder = makefolder
end)
local CFG_DIR = "ChristmasCheat/configs"
if fs.folder then
    pcall(fs.folder, "ChristmasCheat")
    pcall(fs.folder, CFG_DIR)
end
local memStore = {}

local function sanitizeName(raw)
    local name = tostring(raw or "")
    name = name:gsub("^%s+", ""):gsub("%s+$", ""):gsub("[^%w_%- ]", "")
    return name:sub(1, 24)
end

local function cfgPath(name)
    return CFG_DIR .. "/" .. name .. ".json"
end

local function saveConfig(rawName)
    local name = sanitizeName(rawName)
    if name == "" then return false end
    local okEnc, json = pcall(function() return HttpService:JSONEncode(Config) end)
    if not okEnc or type(json) ~= "string" then return false end
    local wrote = false
    if fs.write then wrote = pcall(fs.write, cfgPath(name), json) end
    if not wrote then memStore[name] = json end
    return true
end

local function readConfig(name)
    name = sanitizeName(name)
    if name == "" then return nil end
    if fs.read then
        local ok, data = pcall(fs.read, cfgPath(name))
        if ok and type(data) == "string" then return data end
    end
    return memStore[name]
end

local function deleteConfig(name)
    name = sanitizeName(name)
    if name == "" then return end
    if fs.del then pcall(fs.del, cfgPath(name)) end
    memStore[name] = nil
end

local function listConfigs()
    local names, seen = {}, {}
    if fs.list then
        local ok, files = pcall(fs.list, CFG_DIR)
        if ok and type(files) == "table" then
            for _, path in ipairs(files) do
                local base = tostring(path):match("([^/\\]+)%.json$")
                if base and not seen[base] then
                    seen[base] = true
                    names[#names + 1] = base
                end
            end
        end
    end
    for name in pairs(memStore) do
        if not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    table.sort(names)
    return names
end

local function applyLoaded(data)
    if type(data) ~= "table" then return false end
    for sectionName, section in pairs(Config) do
        local src = data[sectionName]
        if type(src) == "table" then
            for k, v in pairs(section) do
                local nv = src[k]
                if nv ~= nil and type(nv) == type(v) then
                    if k == "Key" and type(v) == "table" then
                        if type(nv.Type) == "string" and type(nv.Name) == "string" then
                            v.Type = nv.Type
                            v.Name = nv.Name
                        end
                    elseif type(v) == "table" then
                        for i = 1, #v do
                            if type(nv[i]) == "number" then
                                v[i] = math.clamp(math.floor(nv[i]), 0, 255)
                            end
                        end
                    else
                        section[k] = nv
                    end
                end
            end
        end
    end
    local function validPart(pt)
        return pt == "Head" or pt == "HumanoidRootPart" or pt == "UpperTorso"
            or pt == "LowerTorso" or pt == "Torso"
    end
    for _, s in ipairs({ Config.Aim, Config.Silent }) do
        s.FOV = math.clamp(s.FOV, 20, 600)
        s.RotateSpeed = math.clamp(s.RotateSpeed, 10, 360)
        s.MaxDist = math.clamp(s.MaxDist, 50, 2000)
        if s.Smooth then s.Smooth = math.clamp(s.Smooth, 0, 100) end
        if not validPart(s.Part) then s.Part = "Head" end
    end
    Config.ESP.MaxDist = math.clamp(Config.ESP.MaxDist, 50, 3000)
    Config.Exploits.SpinSpeed = math.clamp(Config.Exploits.SpinSpeed, 30, 720)
    if Config.Exploits.SpinDir ~= "Left" then Config.Exploits.SpinDir = "Right" end
    return true
end

-- ============================================================
-- CONFIGS TAB
-- ============================================================
do
    local p = tabPages[6]

    addSection(p, "SAVE CURRENT CONFIG")
    addInputRow(p, "config name", "Save", T.leaf, function(box)
        if saveConfig(box.Text) then
            if CC._refreshCfgList then CC._refreshCfgList() end
        end
    end)

    addSection(p, "SAVED CONFIGS")
    rowIndex += 1
    local cfgList = inst("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, LayoutOrder = rowIndex,
    }, p)
    inst("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, cfgList)

    local function refreshCfgList()
        for _, c in ipairs(cfgList:GetChildren()) do
            if c:IsA("GuiObject") then c:Destroy() end
        end
        local names = listConfigs()
        if #names == 0 then
            local row = inst("Frame", {
                Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = T.panel, BackgroundTransparency = 0.35,
                BorderSizePixel = 0, LayoutOrder = 1,
            }, cfgList)
            corner(row, 8)
            inst("TextLabel", {
                Text = "No configs saved yet", Font = Enum.Font.Gotham, TextSize = 12,
                TextColor3 = T.muted, BackgroundTransparency = 1,
                Position = UDim2.new(0, 10, 0, 0), Size = UDim2.new(1, -16, 1, 0),
                TextXAlignment = Enum.TextXAlignment.Left,
            }, row)
            return
        end
        for i, name in ipairs(names) do
            local row = inst("Frame", {
                Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = T.panel, BackgroundTransparency = 0.2,
                BorderSizePixel = 0, LayoutOrder = i,
            }, cfgList)
            corner(row, 8)
            inst("TextLabel", {
                Text = name, Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = T.text,
                BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
                Position = UDim2.new(0, 12, 0, 0), Size = UDim2.new(1, -150, 1, 0),
            }, row)
            local loadBtn = inst("TextButton", {
                Text = "Load", AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 12,
                TextColor3 = T.text, BackgroundColor3 = T.leaf,
                Size = UDim2.new(0, 66, 0, 24), Position = UDim2.new(1, -138, 0.5, -12),
            }, row)
            corner(loadBtn, 6)
            loadBtn.Activated:Connect(function()
                local raw = readConfig(name)
                if not raw then return end
                local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
                if ok and applyLoaded(decoded) then
                    CC.refreshUI()
                    if CC.refreshGraphics then CC.refreshGraphics() end
                end
            end)
            local delBtn = inst("TextButton", {
                Text = "Del", AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 12,
                TextColor3 = T.text, BackgroundColor3 = T.red,
                Size = UDim2.new(0, 54, 0, 24), Position = UDim2.new(1, -66, 0.5, -12),
            }, row)
            corner(delBtn, 6)
            delBtn.Activated:Connect(function()
                deleteConfig(name)
                refreshCfgList()
            end)
        end
    end
    CC._refreshCfgList = refreshCfgList
    refreshCfgList()

    addSection(p, "SHARE / EXPORT")
    local shareBox = addInputRow(p, "share code appears here", "Generate", T.leaf, function(box)
        local ok, json = pcall(function() return HttpService:JSONEncode(Config) end)
        if ok and type(json) == "string" then
            box.Text = "EXYR-" .. b64encode(json)
        end
    end)
    addButton(p, "COPY SHARE CODE", T.panel2, function()
        pcall(function() setclipboard(shareBox.Text) end)
    end)

    addSection(p, "IMPORT CODE")
    local statusLabel
    addInputRow(p, "paste XMAS-... code", "Import", T.redHi, function(box)
        local code = box.Text:gsub("%s+", "")
        if code:sub(1, 5) == "EXYR-" or code:sub(1, 5) == "XMAS-" then code = code:sub(6) end
        local okDec, json = pcall(function() return b64decode(code) end)
        if okDec and type(json) == "string" and #json > 0 then
            local ok, data = pcall(function() return HttpService:JSONDecode(json) end)
            if ok and applyLoaded(data) then
                statusLabel.Text = "Config imported."
                statusLabel.TextColor3 = T.leafHi
                CC.refreshUI()
                if CC.refreshGraphics then CC.refreshGraphics() end
                return
            end
        end
        if statusLabel then
            statusLabel.Text = "Invalid code."
            statusLabel.TextColor3 = T.redHi
        end
    end)
    local srow = addRow(p, 28)
    statusLabel = inst("TextLabel", {
        Text = "Ready.", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.muted,
        BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 0), Size = UDim2.new(1, -24, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
    }, srow)
end

-- ============================================================
-- UI RENDER LOOP (snow, shimmer, stats labels, INS toggle)
-- ============================================================
selectTab(1)

do
    local snowT, statT = 0, 0

    table.insert(CC.conns, UserInputService.InputBegan:Connect(function(input)
        if input.KeyCode == Enum.KeyCode.RightShift and not CC.listening and CC.splashDone then
            gui.Enabled = not gui.Enabled
        end
    end))

    table.insert(CC.conns, RunService.RenderStepped:Connect(function(dt)
        if not gui.Enabled then return end
        if CC.uiDirty then
            CC.uiDirty = false
            CC.refreshUI()
        end

        if not minimized then
            snowT += dt
            for _, p in ipairs(snowParts) do
                p.y += p.spd * dt
                if p.y > H + 6 then
                    p.y = -6
                    p.x = math.random(0, W)
                end
                local x = p.x + math.sin(snowT * 1.3 + p.phase) * p.sway
                p.f.Position = UDim2.fromOffset(math.floor(x), math.floor(p.y))
            end
            if titleGrad then
                titleGrad.Offset = Vector2.new(math.sin(snowT * 0.9) * 0.25, 0)
            end
            mainStroke.Transparency = 0.15 + 0.08 * math.sin(snowT * 2)
        end

        statT += dt
        if statT >= 0.25 then
            statT = 0
            local info = CC.getInfo()
            if miscLabels.fps then miscLabels.fps.Text = tostring(info.fps) end
            if miscLabels.ping then miscLabels.ping.Text = tostring(info.ping) .. " ms" end
            if miscLabels.time then miscLabels.time.Text = info.time end
            if miscLabels.player then miscLabels.player.Text = info.player end
            if miscLabels.place then miscLabels.place.Text = info.place end
            if miscLabels.job then
                miscLabels.job.Text = (#info.job > 0) and info.job:sub(1, 8) or "-"
            end
        end
    end))
end

-- ===================== [part4_splash.luau] =====================
--[[
    EXYR — boot splash + menu reveal.
    Append AFTER part3b.luau. Shows an animated EXYR loading screen, then opens
    the menu. Menu toggle is RIGHT SHIFT (handled in part3b, gated by CC.splashDone).
]]

CC.splashDone = false

do
    main.Visible = false
    local mainScale = inst("UIScale", { Scale = 0.9 }, main)

    local splash = inst("CanvasGroup", {
        Name = rndHex(8), Size = UDim2.new(1, 1, 1, 1), Position = UDim2.new(0, 0, 0, 0),
        BackgroundColor3 = T.bg0, BackgroundTransparency = 0, GroupTransparency = 0,
        BorderSizePixel = 0, ZIndex = 3000, Active = true,
    }, gui)
    grad(splash, Color3.fromRGB(10, 22, 15), Color3.fromRGB(3, 7, 5), 90)

    local glow = inst("Frame", {
        Size = UDim2.new(0, 420, 0, 2), Position = UDim2.new(0.5, -210, 0.5, 84),
        BackgroundColor3 = T.gold, BackgroundTransparency = 0.75, BorderSizePixel = 0, ZIndex = 3001,
    }, splash)
    grad(glow, T.red, T.leafHi, 0)

    local word = inst("Frame", {
        Size = UDim2.new(0, 460, 0, 110), Position = UDim2.new(0.5, -230, 0.5, -96),
        BackgroundTransparency = 1, ZIndex = 3001,
    }, splash)

    local wordText = "EXYR"
    local colW = 104
    local startX = (460 - (#wordText * colW)) / 2
    for i = 1, #wordText do
        local ch = wordText:sub(i, i)
        local lbl = inst("TextLabel", {
            Text = ch, Font = Enum.Font.GothamBlack, TextSize = 92, TextColor3 = T.text,
            BackgroundTransparency = 1, Size = UDim2.new(0, colW, 0, 110),
            Position = UDim2.new(0, startX + (i - 1) * colW, 0, 46),
            ZIndex = 3002, TextTransparency = 1, Rotation = (i % 2 == 0) and 8 or -8,
        }, word)
        grad(lbl, T.gold, T.redHi, 0)
        stroke(lbl, T.gold, 1.5, 0.55)
        TweenService:Create(lbl, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.10 * (i - 1)), {
            Position = UDim2.new(0, startX + (i - 1) * colW, 0, 0),
            Rotation = 0,
            TextTransparency = 0,
        }):Play()
    end

    local sub = inst("TextLabel", {
        Text = "L O A D I N G", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = T.muted,
        BackgroundTransparency = 1, Position = UDim2.new(0.5, -150, 0.5, 34),
        Size = UDim2.new(0, 300, 0, 20), TextTransparency = 1, ZIndex = 3001,
    }, splash)
    TweenService:Create(sub, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.45), {
        TextTransparency = 0,
    }):Play()

    local barTrack = inst("Frame", {
        Size = UDim2.new(0, 300, 0, 4), Position = UDim2.new(0.5, -150, 0.5, 66),
        BackgroundColor3 = T.track, BorderSizePixel = 0, ZIndex = 3001,
    }, splash)
    corner(barTrack, 2)
    local barFill = inst("Frame", {
        Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = T.gold, BorderSizePixel = 0, ZIndex = 3002,
    }, barTrack)
    corner(barFill, 2)
    grad(barFill, T.red, T.gold, 0)
    TweenService:Create(barFill, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.15), {
        Size = UDim2.new(1, 0, 1, 0),
    }):Play()

    TweenService:Create(splash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2.05), {
        GroupTransparency = 1,
    }):Play()

    task.delay(2.0, function()
        if CC.unloaded or not gui.Parent then return end
        main.Visible = true
        TweenService:Create(mainScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
            Scale = 1,
        }):Play()
        CC.splashDone = true
    end)

    task.delay(2.55, function()
        pcall(function() splash:Destroy() end)
    end)
end
