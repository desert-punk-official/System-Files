-- // PUNK X OFFICIAL LOADER //
-- Version: 22.2 (Strict Stealth / BAC-7205 + 82010 Fixed)
-- Deployment stamp.  Every deployed file prints this tag, so one log
-- line answers "is the file I uploaded the file that ran?".
print("[PunkX] release 2026-11-19t loader")
local loaderStart = os.clock()

-- ⚠️ CRITICAL: Wait for game to fully load
-- No pre-build wait.  on_game_loaded already means the game is loaded,
-- and every task.wait here costs a full scheduler round-trip: on this
-- build a resumed continuation can take seconds, so the old 8 x 0.25 s
-- landscape poll turned into 15-35 seconds with no window on screen
-- (device 2026-11-20: 33 s between `release ... loader` and the Auth
-- fetch in the portrait game, 15 s in Blox Fruits).  The window adapts
-- its own geometry, so build it immediately.

-- ==========================================
-- 🛡️ FIX #1: SILENT CONSOLE
-- ==========================================
--local _original_print = print
--local _original_warn = warn
--print = function(...) end
--warn = function(...) end

--if getgenv then
   -- getgenv()._debug_print = _original_print
  --  getgenv()._debug_warn = _original_warn
--end

-- ✅ ADD THESE 2 LINES: Store for console to use
--_G._original_print = _original_print
--_G._original_warn = _original_warn
-- ==========================================

-- ==========================================
-- 🛡️ FIX #2: CLONEREF SERVICES
-- ==========================================
local cloneref = cloneref or function(obj) return obj end

local Players = cloneref(game:GetService("Players"))
local TweenService = cloneref(game:GetService("TweenService"))
local UserInputService = cloneref(game:GetService("UserInputService"))
local CoreGui = cloneref(game:GetService("CoreGui"))
local LocalPlayer = Players.LocalPlayer
-- ==========================================

-- [1] CONFIGURATION
local SECRET_DEV_KEY = "PUNK-X-8B29-4F1A-9C3D-7E11" 
local KEY_FILE_NAME = "Punk-X-Files/punk-x-key.txt"
local ENV_FILE_NAME = "Punk-X-Files/punk-x-env.txt"
local EXPIRY_FILE_NAME = "Punk-X-Files/expiry.txt"
local EXPIRY_FILE_LEGACY = "punk-x-expiry.txt"
local TIER_FILE_NAME = "Punk-X-Files/tier.txt"

-- X-201: Panda's Expire_Date is wall-clock time in the panel's zone.  That
-- zone is set by the service owner, so it is a constant, not a device guess.
-- This is what makes the string interpretable at all.
-- DST: if the panel zone observes DST this is off by an hour for part of the
-- year.  A one-hour error can only lengthen the wait or fall back to the
-- interval (remaining <= 0); it can never produce a short wait.
local PANEL_UTC_OFFSET_HOURS = 1

-- URLs
-- Worker is primary.  GitHub (raw, then jsDelivr) is a failure-only
-- fallback: it is only contacted when the Worker answers non-2xx, returns
-- an empty body, or the request throws (for example the free plan's
-- 100k/day limit).  Normal launches never touch GitHub.
local WORKER_BASE  = "https://edge-9f2c.qqedge9f2c.workers.dev"
local WORKER_TOKEN = "k=9f4c2a7e1b8d0356c4a9e2f7b1d86053"
local KeyLogic_URL = WORKER_BASE.."/a?"..WORKER_TOKEN.."&t="..tostring(os.time())
local Main_URL     = WORKER_BASE.."/m?"..WORKER_TOKEN.."&t="..tostring(os.time())
local New_URL      = WORKER_BASE.."/n?"..WORKER_TOKEN
local Beta_URL     = WORKER_BASE.."/b?"..WORKER_TOKEN

local FALLBACK_URLS = {
    Auth = {
        "https://raw.githubusercontent.com/Silent-Caliber/System-Files/main/Auth.lua",
        "https://cdn.jsdelivr.net/gh/Silent-Caliber/System-Files@main/Auth.lua",
    },
    Main = {
        "https://raw.githubusercontent.com/Silent-Caliber/System-Files/main/Main.lua",
        "https://cdn.jsdelivr.net/gh/Silent-Caliber/System-Files@main/Main.lua",
    },
    New = {
        "https://raw.githubusercontent.com/Silent-Caliber/System-Files/refs/heads/main/New.lua",
        "https://cdn.jsdelivr.net/gh/Silent-Caliber/System-Files@main/New.lua",
    },
    Beta = {
        "https://raw.githubusercontent.com/GBMofo/System-Files/main/Beta.lua",
        "https://cdn.jsdelivr.net/gh/GBMofo/System-Files@main/Beta.lua",
    },
}

-- A cache-buster must change on EVERY run, and os.time() does not: two
-- relaunches in the same second produce the same value, so the device
-- HTTP layer replays the cached body.  Measured: three deploys in a row all
-- fetched the same stale build because every URL carried t=1796085190.
-- os.clock() adds sub-second precision and a counter makes a collision
-- impossible even within one launch.
local boot_nonce = tostring(os.time()) .. "-" ..
    tostring(math.floor((os.clock() % 1) * 1000000))

local function cacheBust(url)
    boot_nonce = boot_nonce .. "x"
    return url..(url:find("?", 1, true) and "&" or "?").."t="..boot_nonce
end

-- Try each source in order and return the first non-empty body.  `pcall`
-- covers both a thrown HttpGet and a syntax-agnostic transport failure;
-- an empty string is treated the same as a failure because loadstring(nil)
-- and loadstring("") both hide which host failed.
local function fetchSource(label, primary, fallbacks)
    -- The PRIMARY must be cache-busted too.  It used to be the only URL
    -- without a buster, because New_URL carried &t=os.time() inline; once
    -- that moved into cacheBust() the primary lost its buster entirely and
    -- the device replayed a stale UI from its own HTTP cache while the edge
    -- was already serving the new one.
    local urls = { cacheBust(primary) }

    for _, url in ipairs(fallbacks or {}) do
        table.insert(urls, cacheBust(url))
    end

    for index, url in ipairs(urls) do
        local ok, body = pcall(function() return HttpGet(url) end)

        if ok and type(body) == "string" and #body > 0 then
            if index > 1 then
                print("[PunkX] loader: "..label.." recovered from fallback "..tostring(index))
            end
            return body
        end

        warn("[PunkX] loader: "..label.." source "..tostring(index)
            .." failed: "..tostring(ok and "empty body" or body))
    end

    return nil
end

local UI_CONFIG = {
    Title = "PUNK X",
    Version = "v22.2",
    AccentColor = Color3.fromRGB(0, 120, 255),
    BgColor = Color3.fromRGB(20, 20, 23),
    InputColor = Color3.fromRGB(30, 30, 35),
    DiscordColor = Color3.fromRGB(88, 101, 242),
    Font = Enum.Font.GothamBold,
    FontRegular = Enum.Font.GothamMedium,
    DiscordLink = "https://discord.gg/JxEjAtdgWD",
    BackgroundImage = "rbxthumb://type=Asset&id=83372655709716&w=768&h=432"
}

local SOUNDS = { Click = 4590657391, Success = 4590662766, Error = 550209561 }
local CURRENT_KEY = "" 
-- 🛡️ RANDOMIZE NAME: Prevents name-based detection
local GUI_RANDOM_NAME = "Px_" .. tostring(math.random(10000, 99999)) 

-- // SECURE PARENTING //
local function GetSecureParent()
    -- 🛡️ FIX: Prefer gethui() to hide from CoreGui scans
    if gethui then return gethui() end
    if syn and syn.protect_gui then 
        local gui = Instance.new("ScreenGui")
        syn.protect_gui(gui)
        gui.Parent = CoreGui
        return gui
    end
    return CoreGui
end

-- // 🛡️ CUSTOM NOTIFICATION (Stealth Mode) //
-- Replaces StarterGui:SetCore to avoid BAC-82010
local function Notify(title, text, duration)
    task.spawn(function()
        local parent = GetSecureParent()
        local gui = parent:FindFirstChild(GUI_RANDOM_NAME)
        if not gui then return end
        
        local notifFrame = Instance.new("Frame")
        notifFrame.Name = "N_" ..  tostring(math.random(1,1000))
        notifFrame.Size = UDim2.new(0, 250, 0, 60)
        notifFrame.Position = UDim2.new(1, 20, 0.85, 0)
        notifFrame.BackgroundColor3 = UI_CONFIG.BgColor
        notifFrame.BorderSizePixel = 0
        notifFrame.Parent = gui
        
        local uic = Instance.new("UICorner", notifFrame)
        uic.CornerRadius = UDim.new(0, 8)
        
        local stroke = Instance.new("UIStroke", notifFrame)
        stroke.Color = UI_CONFIG.AccentColor
        stroke.Thickness = 1.5
        
        local tLabel = Instance.new("TextLabel", notifFrame)
        tLabel.Text = title
        tLabel.Font = UI_CONFIG.Font
        tLabel.TextColor3 = UI_CONFIG.AccentColor
        tLabel.TextSize = 14
        tLabel.Position = UDim2.new(0.05, 0, 0.1, 0)
        tLabel.Size = UDim2.new(0.9, 0, 0.3, 0)
        tLabel.BackgroundTransparency = 1
        tLabel.TextXAlignment = Enum.TextXAlignment.Left
        
        local mLabel = Instance.new("TextLabel", notifFrame)
        mLabel.Text = text
        mLabel.Font = UI_CONFIG.FontRegular
        mLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
        mLabel.TextSize = 12
        mLabel.Position = UDim2.new(0.05, 0, 0.45, 0)
        mLabel.Size = UDim2.new(0.9, 0, 0.45, 0)
        mLabel.BackgroundTransparency = 1
        mLabel.TextXAlignment = Enum.TextXAlignment.Left
        mLabel.TextWrapped = true

        TweenService:Create(notifFrame, TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
            Position = UDim2.new(1, -270, 0.85, 0)
        }):Play()
        
        task.wait(duration or 3)
        
        local outTween = TweenService:Create(notifFrame, TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
            Position = UDim2.new(1, 20, 0.85, 0)
        })
        outTween:Play()
        outTween.Completed:Wait()
        notifFrame:Destroy()
    end)
end

-- // SOUND HELPER //
local function PlaySound(id, volume)
    task.spawn(function()
        local s = Instance.new("Sound")
        s.SoundId = "rbxassetid://" .. tostring(id)
        s.Volume = volume or 1
        s.Parent = cloneref(game:GetService("SoundService"))
        s.PlayOnRemove = true
        s:Destroy()
    end)
end

-- // SHAKE ANIMATION //
local function ShakeUI(guiObject)
    local originalPos = guiObject.Position
    local duration = 0.05
    local intensity = 5
    for i = 1, 6 do
        local offset = (i % 2 == 0 and -intensity or intensity)
        TweenService:Create(guiObject, TweenInfo.new(duration), {
            Position = UDim2.new(originalPos.X.Scale, originalPos.X.Offset + offset, originalPos.Y.Scale, originalPos.Y.Offset)
        }):Play()
        task.wait(duration)
    end
    TweenService:Create(guiObject, TweenInfo.new(duration), {Position = originalPos}):Play()
end

-- [[ ✅ ENSURE FOLDER EXISTS ]] --
if isfolder and not isfolder("Punk-X-Files") then
    makefolder("Punk-X-Files")
end

-- // INTEGRITY GATE //
-- The native side stays locked when the APK signature or debug checks fail.
-- Show the same full-screen modal Roblox uses instead of the key window/UI.
local function ShowTamperDialog()
    local parent = GetSecureParent()
    local old = parent:FindFirstChild(GUI_RANDOM_NAME)

    if old then
        old:Destroy()
    end

    local blur = Instance.new("BlurEffect")
    blur.Name = "PxBlur"
    blur.Size = 24
    blur.Parent = game:GetService("Lighting")

    local gui = Instance.new("ScreenGui")
    gui.Name = GUI_RANDOM_NAME
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 2147483647
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = parent

    local camera = workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
    local uiScale = Instance.new("UIScale", gui)
    local sx = (0.60 * viewport.X) / 420
    local sy = (0.62 * viewport.Y) / 260
    uiScale.Scale = math.clamp(math.min(sx, sy), 0.85, 3.2)

    local dim = Instance.new("TextButton")
    dim.Size = UDim2.fromScale(1, 1)
    dim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    dim.BackgroundTransparency = 0.45
    dim.BorderSizePixel = 0
    dim.AutoButtonColor = false
    dim.Text = ""
    dim.ZIndex = 1
    dim.Parent = gui

    local card = Instance.new("Frame")
    card.Size = UDim2.fromOffset(420, 260)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.BackgroundColor3 = Color3.fromRGB(75, 75, 75)
    card.BorderSizePixel = 0
    card.ZIndex = 2
    card.Parent = gui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 40)
    title.Position = UDim2.fromOffset(0, 12)
    title.BackgroundTransparency = 1
    title.Text = "Disconnected"
    title.Font = Enum.Font.SourceSansBold
    title.TextSize = 30
    title.TextColor3 = Color3.new(1, 1, 1)
    title.ZIndex = 3
    title.Parent = card

    local line = Instance.new("Frame")
    line.Size = UDim2.new(0.86, 0, 0, 1)
    line.Position = UDim2.new(0.07, 0, 0, 54)
    line.BackgroundColor3 = Color3.new(1, 1, 1)
    line.BorderSizePixel = 0
    line.ZIndex = 3
    line.Parent = card

    local body = Instance.new("TextLabel")
    body.Size = UDim2.new(0.86, 0, 0, 132)
    body.Position = UDim2.new(0.07, 0, 0, 64)
    body.BackgroundTransparency = 1
    body.Text = "Tampering detected. Stop modifying Punk X and reinstall the official build.\n(Error Code: 403)"
    body.Font = Enum.Font.SourceSans
    body.TextSize = 20
    body.TextWrapped = true
    body.TextYAlignment = Enum.TextYAlignment.Center
    body.TextColor3 = Color3.new(1, 1, 1)
    body.ZIndex = 3
    body.Parent = card

    local leave = Instance.new("TextButton")
    leave.Size = UDim2.new(0.86, 0, 0, 40)
    leave.Position = UDim2.new(0.07, 0, 1, -56)
    leave.BackgroundColor3 = Color3.new(1, 1, 1)
    leave.BorderSizePixel = 0
    leave.Text = "Leave"
    leave.Font = Enum.Font.SourceSans
    leave.TextSize = 22
    leave.TextColor3 = Color3.fromRGB(30, 30, 30)
    leave.AutoButtonColor = true
    leave.ZIndex = 3
    leave.Parent = card

    local corner = Instance.new("UICorner", leave)
    corner.CornerRadius = UDim.new(0, 4)

    leave.MouseButton1Click:Connect(function()
        pcall(function()
            gui:Destroy()
            blur:Destroy()
        end)

        if __punk_exit then
            pcall(__punk_exit)
        end
    end)
end

-- X-136: the user-visible half of a server "invalid" answer.
--
-- The lock itself is: stop the UI, delete the cached record, show this.  The
-- player must be able to tell "my key is no longer valid" from "the game
-- crashed", which is why this exists as a modal rather than a log line - and
-- why it offers a way back (Rejoin) instead of silently exiting.
-- X-151: the modal must name WHY the session was locked.
--
-- Every case used to say "no longer valid on the server", which is wrong for a
-- locked-out user whose key is fine but bound elsewhere, and unhelpful for one
-- whose key simply ran out.  "expired" needs no action but a new key; "hwid"
-- needs the dashboard; "revoked" means the key itself is dead.
local function keyReasonText(reason)
    local r = tostring(reason or "")

    if r == "expired" or r == "sync-expired" then
        return "Your key has expired.\nRejoin to enter a new one."
    end

    if r == "hwid_mismatch" then
        return "This key is bound to another device.\n"
            .. "Reset the HWID binding, or use a key for this device."
    end

    if r == "corrupt" or r == "clock_rollback" then
        return "This device's saved key data is invalid.\n"
            .. "Rejoin to re-enter your key."
    end

    if r == "background" or r == "sync" then
        return "This key has been revoked.\nRejoin to enter a new one."
    end

    return "This key is no longer valid.\nRejoin to enter a new one."
end

-- X-189: the heading must name the same cause as the body.  The old two-way
-- expression only knew hwid_mismatch, so a revocation was headed "Key expired"
-- above "This key has been revoked." (device screenshot, 03:16:09).
local function keyReasonTitle(reason)
    local r = tostring(reason or "")

    if r == "hwid_mismatch" then return "Key not valid here" end
    if r == "expired" or r == "sync-expired" then return "Key expired" end
    if r == "corrupt" or r == "clock_rollback" then return "Key data invalid" end
    if r == "background" or r == "sync" then return "Key revoked" end

    return "Key not valid"
end

-- X-189: the modal must name the cause.  Call sites used to pass the branch
-- directly, so a mid-session revocation (branch "cached") fell through to the
-- generic string and "background"/"sync" were unreachable.  A specific cause
-- passes through; anything else is a source-level refusal (revocation).
local function answerReason(branch, source)
    if branch == "expired" or branch == "hwid_mismatch"
        or branch == "corrupt" or branch == "clock_rollback" then
        return branch
    end

    return source
end

local function ShowKeyInvalidModal(reason)
    local parent = GetSecureParent()

    if not parent then
        print("[PunkX] key: invalid modal has no parent (PlayerGui missing)")
        return
    end

    local old = parent:FindFirstChild(GUI_RANDOM_NAME)

    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = GUI_RANDOM_NAME
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 2147483647
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = parent

    local camera = workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
    local uiScale = Instance.new("UIScale", gui)
    uiScale.Scale = math.clamp(math.min((0.60 * viewport.X) / 420,
                                        (0.62 * viewport.Y) / 260), 0.85, 3.2)

    local dim = Instance.new("TextButton")
    dim.Size = UDim2.fromScale(1, 1)
    dim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    dim.BackgroundTransparency = 0.45
    dim.BorderSizePixel = 0
    dim.AutoButtonColor = false
    dim.Text = ""
    dim.ZIndex = 1
    dim.Parent = gui

    local card = Instance.new("Frame")
    card.Size = UDim2.fromOffset(420, 260)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.BackgroundColor3 = Color3.fromRGB(75, 75, 75)
    card.BorderSizePixel = 0
    card.ZIndex = 2
    card.Parent = gui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 40)
    title.Position = UDim2.fromOffset(0, 12)
    title.BackgroundTransparency = 1
    title.Text = keyReasonTitle(reason)
    title.Font = Enum.Font.SourceSansBold
    title.TextSize = 30
    title.TextColor3 = Color3.new(1, 1, 1)
    title.ZIndex = 3
    title.Parent = card

    local line = Instance.new("Frame")
    line.Size = UDim2.new(0.86, 0, 0, 1)
    line.Position = UDim2.new(0.07, 0, 0, 54)
    line.BackgroundColor3 = Color3.new(1, 1, 1)
    line.BorderSizePixel = 0
    line.ZIndex = 3
    line.Parent = card

    local body = Instance.new("TextLabel")
    body.Size = UDim2.new(0.86, 0, 0, 132)
    body.Position = UDim2.new(0.07, 0, 0, 64)
    body.BackgroundTransparency = 1
    body.Text = keyReasonText(reason)
    body.Font = Enum.Font.SourceSans
    body.TextSize = 20
    body.TextWrapped = true
    body.TextYAlignment = Enum.TextYAlignment.Center
    body.TextColor3 = Color3.new(1, 1, 1)
    body.ZIndex = 3
    body.Parent = card

    local leave = Instance.new("TextButton")
    leave.Size = UDim2.new(0.86, 0, 0, 40)
    leave.Position = UDim2.new(0.07, 0, 1, -56)
    leave.BackgroundColor3 = Color3.new(1, 1, 1)
    leave.BorderSizePixel = 0
    leave.Text = "Leave"
    leave.Font = Enum.Font.SourceSans
    leave.TextSize = 22
    leave.TextColor3 = Color3.fromRGB(30, 30, 30)
    leave.AutoButtonColor = true
    leave.ZIndex = 3
    leave.Parent = card

    local corner = Instance.new("UICorner", leave)
    corner.CornerRadius = UDim.new(0, 4)

    -- Leave the game rather than exiting the app: a force-close is
    -- indistinguishable from a crash, which is the thing this modal exists to
    -- avoid.  game:Shutdown is not exposed at identity 8, so the honest action
    -- is to drop the client back with the modal destroyed.
    leave.MouseButton1Click:Connect(function()
        pcall(function() gui:Destroy() end)

        if __punk_exit then
            pcall(__punk_exit)
        end
    end)

    print("[PunkX] key: invalid modal shown reason=" .. tostring(reason))
end

local has_integrity = type(__punk_integrity) == "function"
print("[PunkX] integrity: check=" .. tostring(has_integrity))

if has_integrity then
    local ok, allowed = pcall(__punk_integrity)
    print("[PunkX] integrity: allowed=" .. tostring(ok and allowed))

    if not ok or not allowed then
        ShowTamperDialog()
        return
    end
end

-- // 1. LOAD KEY LIBRARY //
local success, KeyLib = false, nil
local authLoaded = false

task.spawn(function()
    local source = fetchSource("Auth", KeyLogic_URL, FALLBACK_URLS.Auth)
    if not source then
        authLoaded = true
        return
    end

    local ok, result = pcall(function()
        return loadstring(source)()
    end)

    if ok and result then
        success, KeyLib = true, result
    else
        -- X-145: the failure must be printed.  This used to say "see the error
        -- above" while pcall had swallowed it, so an Auth load failure was
        -- indistinguishable from the Auth fetch never returning - and the only
        -- symptom was a key window that never appeared.
        warn("[PUNK X] Auth load failed: "
            .. tostring(ok and "returned " .. type(result) or result))
    end

    authLoaded = true
end)

local waited = 0
while not authLoaded and waited < 15 do
    task.wait(0.5)
    waited = waited + 0.5
end

if not success or not KeyLib then
    warn("[PUNK X] Auth library failed to load; the key window cannot start. "
        .. "See the HttpGet / loadstring error above.")
    return
end

-- Hand the loaded library to the UI.  Without this the UI downloaded and
-- loaded a second copy of Auth.lua on the game thread, and when that copy
-- came back empty the UI destroyed its own ScreenGui ("Auth Lib Failed."
-- and a window that appears for a frame and vanishes).
if getgenv then getgenv().PUNK_X_AUTH = KeyLib end
_G.PUNK_X_AUTH = KeyLib

-- // HELPER FUNCTIONS //

-- K-1 / K-3: the folder + key-cache capability, loader scope.
--
-- It has to outlive LaunchPunkX: __punk_key_decide runs in the auto-login branch
-- BEFORE the UI is launched, so a token local to LaunchPunkX would still be nil
-- there and every decision would be refused.  Deliberately a loader-chunk local,
-- never getgenv/_G, which every user script can read.
local loaderToken = nil

-- X-140: bumped whenever a session retires, so a scheduled revalidation loop
-- from the previous session stops instead of firing into a dead one.
local rearmEpoch = 0

-- The Punk UI handle, forward-declared.  lockSession() needs to close
-- over this exact local: a `local ScreenGui` created later would be a
-- different variable, and the teardown would silently destroy nothing.
local ScreenGui = nil

-- X-123: where the launch decision came from ("none" | "sync"), set by
-- the auto-login branch.  Declared here so the log line and any later
-- claim can be attributed rather than assumed.
local decisionSource = "none"

-- Seeds the record ONLY when the server has actually answered.
--
-- device_measured: an earlier version of this seeded unconditionally inside
-- LaunchPunkX, which logged "server valid - record refreshed" one second BEFORE
-- the response arrived.  Two consequences, both real:
--   1. the log claimed a confirmation that had not happened, so the background
--      revalidation was unobservable;
--   2. store() stamps expires_at = now + grace, so relaunching without network
--      would have refreshed its own grace window forever and never needed the
--      server again - which is precisely what the window exists to prevent.
-- Only a real answer may extend the window, so the caller must say so.
--
-- `pendingSeed*` carries a confirmation that happened BEFORE the token existed
-- (the Redeem path validates the key, then shows the menu; the token is minted
-- later by __punk_authorize).  Without it a first-ever launch could never seed.
local pendingSeedKey = nil
local pendingSeedConfirmed = false
-- X-188 B-lite: a null Expire_Date on the Redeem answer means 0 (permanent).
local pendingSeedExpiresAt = nil

-- X-133(2)+(3): an answer with no token yet is HELD and retried, never dropped.
--
-- device_measured: recordServerAnswer used to `return` silently when
-- loaderToken was nil, so a confirmation that arrived before the token existed
-- was lost.  The synchronous path seeded the cache and the background path did
-- not, which made the extension case look broken when it was simply discarded.
local pendingAnswer = nil   -- { valid=, key=, source=, attempts= }

local function dispatchAnswer(a)
    if not a then return false end
    -- X-190: only a VALID answer needs the loader token.  A refusal deletes
    -- trust, so it must go through even when the loader never authorized this
    -- session (a sync refusal happens before __punk_authorize).
    if loaderToken == nil and a.valid then
        print("[PunkX] key: answer held source=" .. tostring(a.source)
            .. " (no token yet; will retry)")
        return false
    end
    if type(__punk_key_answer) ~= "function" then
        print("[PunkX] key: answer dropped source=" .. tostring(a.source)
            .. " (no native answer entry point)")
        return false
    end
    if type(gethwid) ~= "function" then
        print("[PunkX] key: answer dropped source=" .. tostring(a.source)
            .. " (no gethwid)")
        return false
    end

    local okh, h = pcall(gethwid)
    if not okh or type(h) ~= "string" or h == "" then
        print("[PunkX] key: answer dropped source=" .. tostring(a.source)
            .. " (empty hwid)")
        return false
    end

    -- X-134: state the token condition at the moment of dispatch, so the line
    -- pairs with the native "answer attempt" line.
    print("[PunkX] key: answer dispatch source=" .. tostring(a.source)
        .. " token=" .. ((loaderToken ~= nil) and "present" or "absent")
        .. " valid=" .. tostring(a.valid))

    if a.expiresAt ~= nil then
        pcall(__punk_key_answer, loaderToken or "", a.source or "unknown",
            a.valid, a.key, h, a.expiresAt)
    else
        pcall(__punk_key_answer, loaderToken or "", a.source or "unknown",
            a.valid, a.key, h)
    end
    return true
end

-- X-137 / X-141: THE lock.  One implementation, both paths.
--
-- The operator requirement was "when it runs out, the executor shuts down and the
-- user is immediately kicked".  Before this, the background path deleted the
-- record and said "locks-next-launch", so a revoked key kept working for the rest
-- of the session - up to a full grace period, and with a re-arm in place that is
-- by design mid-session rather than an edge case.
--
-- Concretely "lock" means: stop the re-arm loop, unpark nothing new (autoexec
-- stays gated because authorized is cleared), destroy the Punk UI so no script
-- surface remains, show the modal, and leave the game itself running - a
-- force-close is indistinguishable from a crash, which is exactly what this modal
-- exists to prevent.  The player rejoins to re-key.
local lockedByAnswer = false

-- X-197: a server decision about the key deletes the saved key; the absence of
-- an answer deletes nothing (X-193 returns nil for 429/5xx).  Leave is
-- __punk_exit -> std::_Exit(0), so nothing after the modal runs.  Without this,
-- "Rejoin to enter a new one" was false and every rejoin repeated the lock.
local function deleteSavedKey()
    if type(delfile) ~= "function" then
        print("[PunkX] key: saved key not deleted (no delfile)")
        return
    end

    -- Current location, then the legacy one the migration path still reads.
    for _, path in ipairs({ "Punk-X-Files/punk-x-key.txt", "punk-x-key.txt" }) do
        local present = true

        if type(isfile) == "function" then
            local okf, v = pcall(isfile, path)
            present = okf and v and true or false
        end

        if not present then
            print("[PunkX] key: saved key absent (" .. path .. ")")
        else
            local ok, err = pcall(delfile, path)
            if ok then
                print("[PunkX] key: saved key deleted (" .. path .. ")")
            else
                print("[PunkX] key: saved key delete failed (" .. path .. "): "
                    .. tostring(err))
            end
        end
    end

    -- X-202: the saved expiry is part of the credential's state.  A refusal
    -- clears it with the key; a no-answer never reaches here.
    for _, path in ipairs({ EXPIRY_FILE_NAME, EXPIRY_FILE_LEGACY }) do
        local present = true

        if type(isfile) == "function" then
            local okf, v = pcall(isfile, path)
            present = okf and v and true or false
        end

        if not present then
            print("[PunkX] key: saved expiry absent (" .. path .. ")")
        else
            local ok, err = pcall(delfile, path)
            if ok then
                print("[PunkX] key: saved expiry deleted (" .. path .. ")")
            else
                print("[PunkX] key: saved expiry delete failed (" .. path .. "): "
                    .. tostring(err))
            end
        end
    end

    -- X-203: the tier badge is part of the same saved state.
    local tier_present = true
    if type(isfile) == "function" then
        local okf, v = pcall(isfile, TIER_FILE_NAME)
        tier_present = okf and v and true or false
    end

    if not tier_present then
        print("[PunkX] key: saved tier absent (" .. TIER_FILE_NAME .. ")")
    else
        local ok, err = pcall(delfile, TIER_FILE_NAME)
        if ok then
            print("[PunkX] key: saved tier deleted (" .. TIER_FILE_NAME .. ")")
        else
            print("[PunkX] key: saved tier delete failed (" .. TIER_FILE_NAME .. "): "
                .. tostring(err))
        end
    end
end

local function lockSession(reason, serverDecision)
    if lockedByAnswer then return end          -- idempotent: two paths, one lock

    lockedByAnswer = true

    -- Stop the re-arm loop first, so nothing re-enters while we tear down.
    rearmEpoch = rearmEpoch + 1

    -- Withdraw the executor for this session.  __punk_lock is the existing
    -- primitive that re-gates autoexec and the in-app execute path.
    if __punk_lock then pcall(__punk_lock) end

    -- Destroy the Punk UI.  Guarded because this runs from a spawned thread and
    -- the ScreenGui may already be gone.
    pcall(function()
        if ScreenGui and ScreenGui.Destroy then ScreenGui:Destroy() end
    end)

    -- Print BEFORE the UI work: device_measured, a revoked key locked a session
    -- and emitted nothing at all, because the modal construction threw on a nil
    -- parent before it could print.  A locked session that looks like a hang is
    -- the worst possible presentation, so the decision is logged first and the
    -- modal is best-effort.
    print("[PunkX] key: SESSION LOCKED reason=" .. tostring(reason)
        .. " - executor withdrawn, modal follows")

    -- X-197: before the modal, because Leave exits the process and a modal
    -- failure must not leave a dead key on disk.
    if serverDecision then
        deleteSavedKey()
    end

    local okModal, errModal = pcall(ShowKeyInvalidModal, reason)

    if not okModal then
        print("[PunkX] key: invalid modal FAILED (" .. tostring(errModal) .. ")")
    end
end

-- `reason` is the decision branch that made this answer necessary (expired,
-- hwid_mismatch, revoked, ...).  X-151: the modal names it, so a user whose key
-- is merely bound elsewhere is not told their key is dead.
local function queueAnswer(valid, key, source, reason, expiresAt)
    pendingAnswer = { valid = valid, key = key, source = source,
                      reason = reason, attempts = 0, expiresAt = expiresAt }

    local delivered = dispatchAnswer(pendingAnswer)

    -- X-190: the lock is the user-visible half and must not depend on delivery.
    -- Delivery is a record-write concern (a valid answer needs the token); a
    -- refusal has no token to wait for and must still lock, or the user is left
    -- in the game with no PunkX surface at all.
    if not valid then
        lockSession(reason or source, true)
    end
end

-- Called after a token is obtained, so anything held is delivered now.
local function flushPendingAnswer()
    if pendingAnswer == nil then return end
    if dispatchAnswer(pendingAnswer) then
        pendingAnswer = nil
    end
end

local function recordServerAnswer(confirmed, key, source, expiresAt)
    if not confirmed or key == nil then return end
    queueAnswer(true, key, source or "unknown", nil, expiresAt)
end

-- X-140: the re-arm.  The grace window IS the period.
--
-- X-132 established that one-shot was not enough: the server was asked exactly
-- once, at launch, and never again for the life of the process, so a key revoked
-- mid-session kept working until the player happened to rejoin.
--
-- This is a FUNCTION rather than a block inside the cached branch because BOTH
-- launch paths need it.  device_measured: a nostate start takes the sync path,
-- which had no loop at all, so it went silent after its first validation - the
-- exact case the X-140 acceptance run would have exercised.
--
-- One number, one meaning: `graceMs` is both "how long a cached answer is
-- trusted" and "how often we ask".  Do not add a second interval.
--
-- Cancelled on session retire via rearmEpoch, so a stale loop cannot fire into a
-- dead session.
-- X-196: begin
-- Expire_Date is "MM/DD/YY_HH:MM" in local time (X-192).  The record only
-- stores a one-hour lease, so the native pre-expiry check can never see a 24 h
-- key's boundary; this is where the real one is read.
local function parseExpireDateMs(s)
    if type(s) ~= "string" then return nil end

    local mm, dd, yy, hh, mi = s:match("^(%d%d)/(%d%d)/(%d%d)_(%d%d):(%d%d)$")
    if not mm then return nil end

    mm, dd, hh, mi = tonumber(mm), tonumber(dd), tonumber(hh), tonumber(mi)

    -- Range-check before os.time(): it normalises 13/40 into a real date, and
    -- a normalised nonsense value would pass the plausibility window.
    if mm < 1 or mm > 12 or dd < 1 or dd > 31 or hh > 23 or mi > 59 then
        return nil
    end

    local t = {
        year = 2000 + tonumber(yy), month = mm, day = dd,
        hour = hh, min = mi, sec = 0,
    }

    -- X-201: Expire_Date is panel wall clock.  The panel's zone is a service
    -- constant (PANEL_UTC_OFFSET_HOURS), not the device's zone.  Measured
    -- 2026-12-05 07:02:51 (+0800 device, panel UTC+1): the old device-offset
    -- conversion put 12/05/26_00:46 6 h 16 min in the past (parsed_in=-22611);
    -- subtracting the panel offset puts the same string at 07:46 device.
    -- DST: a one-hour error can only lengthen the wait or hit the interval
    -- fallback, never shorten it.
    local epoch = os.time(t) - PANEL_UTC_OFFSET_HOURS * 3600

    if type(epoch) ~= "number" then return nil end
    return epoch * 1000
end

local function capWaitToExpiry(wait_ms, expiry_ms)
    if type(expiry_ms) ~= "number" then return wait_ms end

    local remaining = expiry_ms - os.time() * 1000

    -- Implausible values fall back to the normal interval, never to a small
    -- number: X-149 already produced a 1.6 s storm from a short window.
    if remaining <= 0 or remaining > 400 * 86400 * 1000 then return wait_ms end

    local until_expiry = remaining - 60000
    if until_expiry < 60000 then until_expiry = 60000 end

    if until_expiry < wait_ms then return until_expiry end
    return wait_ms
end
-- X-196: end

-- X-199: one line per parsed Expire_Date.  parsed_in is signed seconds from
-- now: a negative value is the measured wrong-zone case, where the panel wall
-- clock was read as device-local and landed in the past.  cap is the wait
-- actually chosen when it is shorter than the interval, else "none".
local function logExpiryLine(raw, expiry_ms, interval_ms)
    local parsed_in = "nil"
    local cap_s = "none"
    if type(expiry_ms) == "number" then
        parsed_in = tostring(math.floor((expiry_ms - os.time() * 1000) / 1000))
        local capped = capWaitToExpiry(interval_ms, expiry_ms)
        if capped < interval_ms then
            cap_s = tostring(math.max(1, math.floor(capped / 1000)))
        end
    end
    print("[PunkX] key: expiry panel=" .. tostring(raw)
        .. " parsed_in=" .. parsed_in .. " cap=" .. cap_s)
end

local function startRevalidationLoop(key, graceMs, branch, alreadyAnswered,
    keyExpiryMs)
    local myEpoch = rearmEpoch

    task.spawn(function()
        if alreadyAnswered then
            -- X-187: the loader just paid a sync POST for this launch.  The
            -- first loop check would be a second POST seconds later; wait the
            -- interval already computed instead.  A cached launch has not
            -- spoken to the server, so it still settles and checks in 2 s.
            -- X-196: but never past the key's real expiry - 60 s.
            local first_ms = capWaitToExpiry(graceMs, keyExpiryMs)
            local first_s = math.max(1, math.floor(first_ms / 1000))
            print("[PunkX] key: launch answered by the server - first loop check in "
                .. tostring(first_s) .. "s")
            task.wait(first_s)
        else
            -- Small settle delay so the UI is up before the first request.
            task.wait(2)
        end

        -- X-170: consecutive no-answer counter.
        --
        -- While X-169 was open every check ran to its 15 s deadline and then
        -- retried at 30 s, so one user generated roughly 1,900 requests a day
        -- instead of 24.  A broken endpoint must not spend the operator's
        -- quota at 45 s intervals forever, so a streak of no-answer backs off
        -- 30 / 60 / 120 / 300 s and then holds at check_interval.  The first
        -- success resets it.
        local consecutiveNoAnswer = 0

        while rearmEpoch == myEpoch do
            -- Auth keeps its own local getHWID(); ask the executor for the same
            -- value it sends.  An empty hwid is useless to the cache (the record
            -- is keyed on it).
            local hwid = ""
            if type(gethwid) == "function" then
                local okh, h = pcall(gethwid)
                if okh and type(h) == "string" then hwid = h end
            end

            if hwid == "" then
                print("[PunkX] key: revalidate skipped (no hwid)")
                return
            end

            if rearmEpoch ~= myEpoch then return end

            -- X-144: identify the key in use.  Without this, "which key ran"
            -- is unanswerable from the log - the same gap as a missing 00 build.
            -- Only the first 9 characters and the last 4 are shown: enough to
            -- tell two test keys apart, not enough to be a usable credential.
            print("[PunkX] key: using " .. tostring(key):sub(1, 9) .. "..."
                .. tostring(key):sub(-4))

            -- X-148: bracket the check so its duration is measured natively on
            -- the calling thread, not inferred in Lua.
            if __punk_check_begin then pcall(__punk_check_begin) end

            local ok2, valid2, data2 = pcall(function()
                -- X-163: the scheduler variant - safe here because the pump is live.
                return KeyLib.Validate(key, false, true, request_wait)
            end)

            if __punk_check_end then pcall(__punk_check_end) end

            if rearmEpoch ~= myEpoch then return end

            -- X-168: THREE states, tested explicitly.
            --
            -- The old chain was `if ok2 and valid2 then ... elseif ok2 then lock`.
            -- pcall returns ok2=true whenever Validate RETURNED, and Validate used
            -- to return false for a transport failure - so a dropped connection
            -- took the lock branch and kicked the player mid-game.  A timeout also
            -- produces Success=false/StatusCode=0, so the same path was reachable
            -- from a slow server.
            --
            --   valid == true   server said valid        -> refresh
            --   valid == false  server PARSED a refusal  -> lock
            --   valid == nil    no answer at all         -> retry, NEVER lock
            --
            -- nil must never fall through a bare `elseif ok2`.
            if ok2 and valid2 == true then
                -- A real answer ends the streak, so the next failure starts
                -- backing off from 30 s again rather than from the cap.
                consecutiveNoAnswer = 0

                -- X-196: refresh the key's real expiry from this answer.  A
                -- null field means permanent; a parse failure keeps the last
                -- known value rather than guessing.
                if type(data2) == "table" then
                    if data2.expireDate == nil then
                        keyExpiryMs = nil
                    else
                        local parsedExpiry = parseExpireDateMs(data2.expireDate)
                        logExpiryLine(data2.expireDate, parsedExpiry, graceMs)
                        keyExpiryMs = parsedExpiry or keyExpiryMs
                    end
                end

                -- X-188 B-lite: a null Expire_Date means no expiry, so pass 0
                -- and let the record be permanent.  An expiring key keeps the
                -- 5-argument call (15-minute lease, revocation bound unchanged).
                local bgExpires = nil
                if type(data2) == "table" and data2.expireDate == nil then
                    bgExpires = 0
                end

                queueAnswer(true, key, "background", branch, bgExpires)
            elseif ok2 and valid2 == false then
                -- A real parsed refusal.  X-137/X-141: lock now, via the one
                -- lock handler.
                queueAnswer(false, key, "background",
                    answerReason(branch, "background"))
                return
            else
                -- No answer: transport error, timeout, or an unparseable body.
                -- Never delete, never lock - and do not hammer the endpoint.
                consecutiveNoAnswer = consecutiveNoAnswer + 1

                local retry_s = 30

                if consecutiveNoAnswer >= 2 then retry_s = 60 end
                if consecutiveNoAnswer >= 3 then retry_s = 120 end
                if consecutiveNoAnswer >= 4 then retry_s = 300 end

                -- Never retry faster than the normal interval, and never
                -- slower than it either: once the streak reaches the cap the
                -- loop is behaving like a normal period again.
                local interval_s = math.max(1, math.floor(graceMs / 1000))
                if retry_s > interval_s then retry_s = interval_s end

                print("[PunkX] key: no answer ("
                    .. tostring(ok2 and tostring(valid2) or valid2)
                    .. ") - not locking")
                print("[PunkX] key: retry in " .. tostring(retry_s)
                    .. "s (no answer x" .. tostring(consecutiveNoAnswer) .. ")")
                task.wait(retry_s)
                continue
            end

            -- X-149: wait the interval the native side computed for this
            -- answer, which is 15 minutes normally and may be shorter when a
            -- key's expiry is close.  Read it back each pass rather than trusting
            -- the launch-time value, because a valid answer can change the
            -- deadline.
            local next_ms = graceMs

            if type(__punk_key_decide) == "function" then
                local okd, _u, _b, ny, _s, _p = pcall(__punk_key_decide, hwid, key)
                if okd and type(ny) == "number" and ny > 0 then next_ms = ny end
            end

            -- X-196: one check 60 s before the key's real expiry, never a
            -- short window (floor 60 s).
            local wait_ms = capWaitToExpiry(next_ms, keyExpiryMs)
            local wait_s = math.max(1, math.floor(wait_ms / 1000))
            print("[PunkX] key: next check in " .. tostring(wait_s) .. "s")
            task.wait(wait_s)
        end
    end)
end

local function LaunchPunkX(passedKey, targetUrl, fallbacks, serverConfirmed,
    answerExpiresAt, keyExpiryMs)
    -- Unlock the executor for this session.  The loader only reaches here
    -- after Panda auth accepted a key (or the dev key), so this is the one
    -- moment autoexec may start running.  __punk_authorize is native; if it
    -- is missing the call is skipped rather than erroring.
    --
    -- K-1: it also returns the folder-access token, which is the loader's only
    -- way to reach PunkX/autoexec, PunkX/scripts and PunkX/rconsole (the Lua
    -- sandbox is jailed to PunkX/workspace and must stay that way).  Keep it in
    -- a local that the launched chunk closes over.  Never put it in getgenv or
    -- _G: those are visible to every user script.
    local folderToken = loaderToken
    if __punk_authorize then
        local ok, cap = pcall(__punk_authorize)
        if ok and type(cap) == "string" and #cap > 0 then
            folderToken = cap
            loaderToken = cap
        end
    end

    -- X-133(3): a token now exists, so deliver anything that arrived before it.
    -- This is the retry that the silent `return` used to skip.
    if loaderToken ~= nil then
        flushPendingAnswer()
    end

    -- K-3: extend the cache only when a server answer is on record.
    --
    -- serverConfirmed comes from the caller (a parsed "Success" this launch), or
    -- from pendingSeed* (Redeem confirmed it before the token existed).  A cached
    -- branch has neither, so it cannot extend its own window.
    --
    -- X-123: the source is "sync" when this launch parsed the answer before
    -- unlocking, and "pending" when Redeem parsed it earlier (before the token
    -- existed).  Either way the line names where the answer came from.
    if serverConfirmed or pendingSeedConfirmed then
        local origin = "sync"
        local seedExpiresAt = answerExpiresAt

        if not serverConfirmed and pendingSeedConfirmed then
            origin = "pending"
            seedExpiresAt = pendingSeedExpiresAt
        end

        recordServerAnswer(true, passedKey, origin, seedExpiresAt)
        pendingSeedKey = nil
        pendingSeedConfirmed = false
        pendingSeedExpiresAt = nil
    end
    if getgenv then getgenv().PUNK_X_KEY = passedKey end
    _G.PUNK_X_KEY = passedKey 

    -- X-181: this launch is already authorized - either a parsed Success in
    -- the sync branch, or a trusted record plus __punk_authorize.  New.lua
    -- reads that from __punk_key_decide() (unlock=1, source=none) instead of
    -- repeating the check.
    --
    -- X-183: the pre-fix second POST's wall time is not in a surviving log
    -- (the 21:38 run's log was replaced at 22:16:35), so it is not quoted
    -- here.  That path is blocking by construction: httpRequest is synchronous
    -- on the script thread and the call site passed no requestFn.
    
    Notify("Punk X", "Launching Script...") 

    task.spawn(function()
        local content = nil
        local downloadDone = false
        
        task.spawn(function()
            content = fetchSource("UI", targetUrl, fallbacks)
            downloadDone = true
        end)
        
        local waited = 0
        while not downloadDone and waited < 60 do
            task.wait(0.5)
            waited = waited + 0.5
        end
        
        if not content then
            warn("[PUNK X] UI download failed for " .. tostring(targetUrl))
            PlaySound(SOUNDS.Error)
            Notify("Punk X Error", "Download failed.")
            return
        end
        
        local func, syntax_error = loadstring(content)
        if not func then
            warn("[PUNK X] UI syntax error: " .. tostring(syntax_error))
            Notify("Punk X", "Syntax Error in Script")
            return
        end

        -- X-209b: same-realm rebuild entry point for the guard.  This is the
        -- chunk already compiled from the payload fetched this launch, so a
        -- rebuild never touches the network.  The closure keeps folderToken.
        if getgenv then
            getgenv().PUNK_X_UI_REBUILD = function()
                return pcall(func, folderToken)
            end
        end

        -- X-213: the loading viewport can be portrait while the screen is
        -- landscape.  Log the diagnostic, then defer the build until the
        -- camera aspect matches the screen aspect (0.25 s steps, 8 s cap).
        local function fmtv(v)
            if not v then
                return "nil"
            end

            return tostring(v.X) .. "x" .. tostring(v.Y)
        end

        local function aspect_ok(a, b)
            if not a or not b or b.X <= 0 or b.Y <= 0 then
                return false
            end

            local ar = a.X / a.Y
            local br = b.X / b.Y

            return math.abs(ar - br) / br <= 0.15
        end

        local function cam_ok(v, n)
            if not v or not n or n.X <= 0 or n.Y <= 0 then
                return false
            end

            local va = v.X / v.Y
            local na = n.X / n.Y

            return math.abs(va - na) / na <= 0.15
        end

        local screen, ori, cam, view, pg = nil, nil, nil, nil, nil

        pcall(function()
            screen = game:GetService("GuiService"):GetScreenResolution()
        end)
        pcall(function()
            ori = game:GetService("GuiService").ScreenOrientation
        end)
        pcall(function()
            cam = game:GetService("Workspace").CurrentCamera
        end)
        if cam then
            pcall(function()
                view = cam.ViewportSize
            end)
        end
        pcall(function()
            local player = game:GetService("Players").LocalPlayer
            pg = player and player:FindFirstChild("PlayerGui")
        end)

        local function native_place()
            if type(__punk_place_id) == "function" then
                local ok, value = pcall(__punk_place_id)
                if ok and type(value) == "number" then
                    return value
                end
            end

            return game.PlaceId or 0
        end

        local function native_screen()
            if type(__punk_screen_size) == "function" then
                local ok, w, h = pcall(__punk_screen_size)
                if ok and type(w) == "number" and type(h) == "number"
                    and w > 0 and h > 0 then
                    return { X = w, Y = h }
                end
            end

            return nil
        end

        -- X-217: the only rebuild entry for the guard.  It runs the same gate
        -- (native place, stable native screen, camera agreement), then the UI
        -- chunk and a fresh guard.  No direct chunk call from the guard.
        local function ui_gate()
            local p = native_place()
            local waited = 0

            while p == 0 and waited < 10 do
                task.wait(0.25)
                waited = waited + 0.25
                p = native_place()
            end

            local s = native_screen()
            local stable = false
            local prev = s
            local sw = 0

            while sw < 8 do
                task.wait(1)
                sw = sw + 1

                local n = native_screen()

                if n and prev and n.X == prev.X and n.Y == prev.Y then
                    stable = true
                    s = n
                    break
                end

                prev = n or prev
                s = n or s
            end

            if p == 0 or not stable or not s then
                print("[PunkX][ui] native screen still " .. fmtv(s))
                return false
            end

            local cam2 = nil
            local v = nil

            pcall(function()
                cam2 = game:GetService("Workspace").CurrentCamera
            end)
            if cam2 then
                pcall(function()
                    v = cam2.ViewportSize
                end)
            end

            local cw = 0

            while not cam_ok(v, s) and cw < 8 do
                print("[PunkX][ui] camera still " .. fmtv(v)
                    .. " native " .. fmtv(s))

                task.wait(0.25)
                cw = cw + 0.25

                pcall(function()
                    cam2 = game:GetService("Workspace").CurrentCamera
                end)
                if cam2 then
                    pcall(function()
                        v = cam2.ViewportSize
                    end)
                end
            end

            if not cam_ok(v, s) then
                print("[PunkX][ui] camera still " .. fmtv(v)
                    .. " native " .. fmtv(s))
                return false
            end

            print("[PunkX][ui] native place " .. tostring(p)
                .. " screen " .. fmtv(s))
            return true
        end

        local function run_rebuild_payload()
            if not ui_gate() then
                return false
            end

            local ok, err = xpcall(func, function(e)
                print("[PunkX][ui] build error: " .. tostring(e))
                print(debug.traceback(tostring(e), 2))
                return e
            end, folderToken)

            if ok and getgenv
                and type(getgenv().__PUNK_START_GUARD) == "function" then
                pcall(getgenv().__PUNK_START_GUARD)
            end

            return ok
        end

        if getgenv then
            getgenv().__punk_rebuild_ui = function()
                return run_rebuild_payload()
            end

            getgenv().PUNK_X_UI_REBUILD = function()
                return pcall(func, folderToken)
            end
        end

        -- X-216: the native place and surface size are authoritative in a
        -- same-VM transition; game.PlaceId and the Lua camera can still report
        -- the old realm.  Gate on the native place, then two equal native
        -- screen samples 1 s apart (8 s cap).
        local native_p = native_place()
        local native_waited = 0

        if native_p == 0 then
            print("[PunkX][ui] waiting for native place (place=0)")

            while native_p == 0 and native_waited < 10 do
                task.wait(0.25)
                native_waited = native_waited + 0.25
                native_p = native_place()
            end
        end

        local native_s = native_screen()
        local native_stable = false
        local native_s_waited = 0
        local native_prev = native_s

        while native_s_waited < 8 do
            task.wait(1)
            native_s_waited = native_s_waited + 1

            local s = native_screen()

            if s and native_prev and s.X == native_prev.X
                and s.Y == native_prev.Y then
                native_stable = true
                native_s = s
                break
            end

            native_prev = s or native_prev
            native_s = s or native_s
        end

        local native_ready = native_p ~= 0 and native_stable and native_s ~= nil

        if native_ready then
            print("[PunkX][ui] native place " .. tostring(native_p)
                .. " screen " .. fmtv(native_s))
        elseif native_s then
            print("[PunkX][ui] native screen still " .. fmtv(native_s))
        else
            print("[PunkX][ui] native screen still nil")
        end

        if native_ready then
            local cw = 0

            while not cam_ok(view, native_s) and cw < 8 do
                print("[PunkX][ui] camera still " .. fmtv(view)
                    .. " native " .. fmtv(native_s))

                task.wait(0.25)
                cw = cw + 0.25

                pcall(function()
                    cam = game:GetService("Workspace").CurrentCamera
                end)
                if cam then
                    pcall(function()
                        view = cam.ViewportSize
                    end)
                end
            end

            if not cam_ok(view, native_s) then
                print("[PunkX][ui] camera still " .. fmtv(view)
                    .. " native " .. fmtv(native_s))
                native_ready = false
            end
        end

        print("[PunkX][ui] diag screen=" .. fmtv(screen)
            .. " ori=" .. tostring(ori)
            .. " view=" .. fmtv(view)
            .. " cam=" .. tostring(cam)
            .. " pg=" .. tostring(pg)
            .. " place=" .. tostring(game.PlaceId)
            .. " loaded=" .. tostring(game:IsLoaded())
            .. " sincrejoin=" .. string.format("%.2f", os.clock() - loaderStart))

        if native_ready then
            print("[PunkX][ui] viewport secondary view=" .. fmtv(view)
                .. " screen=" .. fmtv(screen))
        elseif not screen then
            -- X-214: GetScreenResolution is unavailable here.  Do not compare;
            -- defer on camera stability: two equal ViewportSize samples 1 s
            -- apart.  Never build on a single early sample.
            local stable = false
            local stable_waited = 0
            local prev = view

            while stable_waited < 8 do
                task.wait(1)
                stable_waited = stable_waited + 1

                pcall(function()
                    cam = game:GetService("Workspace").CurrentCamera
                end)

                local next_view = nil

                if cam then
                    pcall(function()
                        next_view = cam.ViewportSize
                    end)
                end

                if next_view then
                    view = next_view
                end

                if prev and view and prev.X == view.X and prev.Y == view.Y then
                    stable = true
                    break
                end

                prev = view
            end

            if stable then
                print("[PunkX][ui] viewport stable " .. fmtv(view))
            else
                print("[PunkX][ui] viewport still " .. fmtv(view)
                    .. " (screen unavailable)")
            end
        else
            local waited = 0

            while not aspect_ok(view, screen) and waited < 8 do
                task.wait(0.25)
                waited = waited + 0.25

                pcall(function()
                    cam = game:GetService("Workspace").CurrentCamera
                end)
                if cam then
                    pcall(function()
                        view = cam.ViewportSize
                    end)
                end
                pcall(function()
                    screen = game:GetService("GuiService"):GetScreenResolution()
                end)
            end

            if aspect_ok(view, screen) then
                print("[PunkX][ui] viewport settled after "
                    .. string.format("%.1f", waited) .. "s")
            else
                print("[PunkX][ui] viewport still " .. fmtv(view)
                    .. " screen " .. fmtv(screen))
            end
        end

        if not native_ready then
            print("[PunkX][ui] camera still " .. fmtv(view)
                .. " native " .. fmtv(native_s) .. "; not building")
            return
        end

        -- K-1: hand the folder token to the UI chunk as a chunk argument.
        --
        -- Not through getgenv()/_G: those tables are shared with every user
        -- script, and a credential parked there is readable by anything that
        -- runs while the chunk executes.  A vararg stays on the chunk's own
        -- stack, and Beta keeps it in a local closure for the session.
        local run_success, run_err = xpcall(func, function(err)
            local tb = debug.traceback(tostring(err), 2)
            print("[PunkX][ui] build error: " .. tostring(err))
            print(tb)
            return err
        end, folderToken)

        if not run_success then
            warn("[PUNK X] UI execution failed: " .. tostring(run_err))
            Notify("Punk X", "Execution Failed")
        end
    end)
end

local function SetExpiryData(data)
    local expiryText = "Active"
    local isPremium = false
    
    if data and type(data) == "table" then
        if data.expireDate then
            -- X-201: show the parsed instant in device-local 12-hour time;
            -- New.lua/Main.lua read PUNK_X_EXPIRY and inherit this format.
            local expiry_ms = parseExpireDateMs(data.expireDate)
            if expiry_ms then
                expiryText = os.date("%b %d, %Y %I:%M %p",
                    math.floor(expiry_ms / 1000))
            else
                expiryText = data.expireDate
            end
        end
        if data.isPremium then isPremium = data.isPremium end
        if data.Key_Information and data.Key_Information.expiresAt then expiryText = data.Key_Information.expiresAt end
    end
    
    -- X-202/X-203: persist the display state so a cached launch (no server
    -- answer) can show the same date and tier instead of the UI defaults.
    if type(writefile) == "function" then
        pcall(writefile, EXPIRY_FILE_NAME, expiryText)
        pcall(writefile, TIER_FILE_NAME, isPremium and "premium" or "free")
    end

    if getgenv then 
        getgenv().PUNK_X_EXPIRY = expiryText
        getgenv().PUNK_X_PREMIUM = isPremium 
    end
    _G.PUNK_X_EXPIRY = expiryText
    _G.PUNK_X_PREMIUM = isPremium 
    
    if isPremium then
        Notify("Punk X", "🌟 Premium Active!")
    end
end

-- X-202/X-203: every launch after the first is cached, so there is no server
-- answer to fill the display state.  Restore the last expiry text and tier from
-- disk before either UI is built.  A value already set in this session wins; a
-- first-ever launch with no file leaves the globals nil and the UI keeps its
-- default.
local function LoadSavedDisplay()
    if not (getgenv and getgenv().PUNK_X_EXPIRY) and not _G.PUNK_X_EXPIRY then
        if type(readfile) == "function" then
            for _, path in ipairs({ EXPIRY_FILE_NAME, EXPIRY_FILE_LEGACY }) do
                local ok, text = pcall(readfile, path)
                if ok and type(text) == "string" then
                    text = text:gsub("%s+$", "")
                    if text ~= "" then
                        if getgenv then getgenv().PUNK_X_EXPIRY = text end
                        _G.PUNK_X_EXPIRY = text
                        print("[PunkX] key: expiry text restored from " .. path)
                        break
                    end
                end
            end
        end
    end

    -- X-203: false is a valid restored value, so test for nil, not truthiness.
    if getgenv and getgenv().PUNK_X_PREMIUM ~= nil then return end
    if _G.PUNK_X_PREMIUM ~= nil then return end
    if type(readfile) ~= "function" then return end

    local ok, text = pcall(readfile, TIER_FILE_NAME)
    if ok and type(text) == "string" then
        text = text:gsub("%s+$", ""):lower()
        if text == "premium" or text == "free" then
            local premium = (text == "premium")
            if getgenv then getgenv().PUNK_X_PREMIUM = premium end
            _G.PUNK_X_PREMIUM = premium
            print("[PunkX] key: tier restored from " .. TIER_FILE_NAME
                .. " (" .. text .. ")")
        end
    end
end

local function SaveEnvironmentPreference(envType)
    if writefile then
        pcall(function() writefile(ENV_FILE_NAME, envType) end)
    end
end

-- // 3. BUILD UI //

-- Cleanup old
local parent = GetSecureParent()
-- Milestone: if the key window never appears, this line says where it was
-- meant to go.  A GUI parented to a container that does not render is the
-- failure mode that produces no error anywhere (build d249221 parented to
-- CoreGui and drew nothing).
--
-- X-204: GetSecureParent() can return nil.  The old code printed nil and then
-- called parent:GetChildren(), which threw; if that throw is inside the
-- executor's pcall, the result is a rejoin with no UI and no error.  Wait
-- briefly for the container; if it never appears, say so and stop instead of
-- dereferencing nil.
if not parent then
    local waited = 0
    while not parent and waited < 10 do
        print("[PunkX] loader: key window parent nil, retry after "
            .. tostring(waited) .. "s")
        task.wait(0.25)
        waited = waited + 0.25
        parent = GetSecureParent()
    end
end
print("[PunkX] loader: key window parent = "
    .. tostring(parent and parent:GetFullName()))
if not parent then
    print("[PunkX] loader: key window parent never appeared")
    do return end
end
for _, v in pairs(parent:GetChildren()) do
    -- Name matching alone missed the executor UI: its ScreenGui is named
    -- with a random hex string, so after a rejoin or a place change the
    -- previous UI stayed on screen and the next one stacked on top.  The
    -- attribute travels with the instance, so it survives the VM rebuild
    -- that clears getgenv().
    local owned = false
    pcall(function() owned = v:GetAttribute("PunkX") ~= nil end)
    if owned or v.Name:match("Px_") or v.Name == "PunkX_ModernUI" then
        v:Destroy()
    end
end

ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = GUI_RANDOM_NAME -- Randomized Name
-- Properties first, parent last.  Roblox's respawn reset only spares a
-- ScreenGui whose ResetOnSpawn is already false when it enters PlayerGui,
-- and a window created a few milliseconds before the character spawns is
-- otherwise cleared without a trace (the "no UI at all" report).
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
-- Ask the engine for landscape while this container is visible.  In the
-- failing games the window surface is already landscape while the
-- engine's GUI space is portrait; this is the one orientation lever a
-- script owns, and it is applied to our own ScreenGui only - never to
-- the game's, which would fight the game's own layout.
pcall(function()
    ScreenGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
end)
ScreenGui.Enabled = true
-- Above the game's own ScreenGuis: a full-screen loading/menu GUI at a
-- higher DisplayOrder would otherwise draw on top of the window, which
-- looks identical to the window not existing.  DisplayOrder only orders
-- PlayerGui layers; the CoreGui topbar is a separate layer.
ScreenGui.DisplayOrder = 999999
ScreenGui.Parent = parent
print("[PunkX] loader: key window attached under "
    .. tostring(ScreenGui.Parent and ScreenGui.Parent:GetFullName()))
-- Ownership marker the next session can see even though getgenv() is
-- rebuilt with the VM.
pcall(function() ScreenGui:SetAttribute("PunkX", "loader") end)

-- ⚠️ REMOVED BLUR EFFECT (BAC-7205/82010 Fix) ⚠️
-- Do not add Instance.new("BlurEffect") anywhere

-- Main Frame
local MainFrame = Instance.new("Frame", ScreenGui)
MainFrame.Name = "MainFrame"
MainFrame.Visible = false 
MainFrame.Size = UDim2.new(0, 0, 0, 0)
MainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
MainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
MainFrame.BackgroundColor3 = UI_CONFIG.BgColor
MainFrame.BorderSizePixel = 0
MainFrame.ClipsDescendants = true 
MainFrame.Active = true 

Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 16)
local Stroke = Instance.new("UIStroke", MainFrame)
Stroke.Color = UI_CONFIG.AccentColor 
Stroke.Thickness = 1.5
Stroke.Transparency = 1

-- Background
local BgImage = Instance.new("ImageLabel", MainFrame)
BgImage.Name = "Background"
BgImage.Size = UDim2.new(1, 0, 1, 0)
BgImage.BackgroundTransparency = 1
BgImage.Image = UI_CONFIG.BackgroundImage
BgImage.ScaleType = Enum.ScaleType.Crop 
BgImage.ImageColor3 = Color3.fromRGB(150, 150, 150) 
BgImage.ZIndex = 1 
Instance.new("UICorner", BgImage).CornerRadius = UDim.new(0, 16)

-- UI ELEMENTS
local Title = Instance.new("TextLabel", MainFrame)
Title.Text = UI_CONFIG.Title
Title.Font = UI_CONFIG.Font
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.TextSize = 24
Title.Size = UDim2.new(0.6, 0, 0.25, 0)
Title.BackgroundTransparency = 1
Title.Position = UDim2.new(0.05, 0, 0.05, 0)
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.ZIndex = 2 

local VerLabel = Instance.new("TextLabel", MainFrame)
VerLabel.Text = UI_CONFIG.Version
VerLabel.Font = UI_CONFIG.FontRegular
VerLabel.TextColor3 = Color3.fromRGB(100, 100, 100)
VerLabel.TextSize = 10
VerLabel.Size = UDim2.new(0, 50, 0, 20)
VerLabel.BackgroundTransparency = 1
VerLabel.Position = UDim2.new(0.95, 0, 0.95, 0)
VerLabel.AnchorPoint = Vector2.new(1, 1)
VerLabel.TextXAlignment = Enum.TextXAlignment.Right
VerLabel.ZIndex = 2

local SubTitle = Instance.new("TextLabel", MainFrame)
SubTitle.Text = "Authentication Required"
SubTitle.Font = UI_CONFIG.FontRegular
SubTitle.TextColor3 = Color3.fromRGB(200, 200, 200)
SubTitle.TextSize = 14
SubTitle.Size = UDim2.new(1, 0, 0.1, 0)
SubTitle.BackgroundTransparency = 1
SubTitle.Position = UDim2.new(0.05, 0, 0.22, 0)
SubTitle.TextXAlignment = Enum.TextXAlignment.Left
SubTitle.ZIndex = 2

local DiscordBtn = Instance.new("TextButton", MainFrame)
DiscordBtn.Name = "DiscordBtn"
DiscordBtn.Size = UDim2.new(0, 100, 0, 32)
DiscordBtn.Position = UDim2.new(0.94, 0, 0.08, 0)
DiscordBtn.AnchorPoint = Vector2.new(1, 0)
DiscordBtn.BackgroundColor3 = UI_CONFIG.DiscordColor
DiscordBtn.Text = "Join Discord"
DiscordBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
DiscordBtn.Font = UI_CONFIG.Font
DiscordBtn.TextSize = 12
DiscordBtn.ZIndex = 2
Instance.new("UICorner", DiscordBtn).CornerRadius = UDim.new(0, 8)

-- INPUT GROUP
local InputContainer = Instance.new("Frame", MainFrame)
InputContainer.Size = UDim2.new(0.85, 0, 0.22, 0)
InputContainer.Position = UDim2.new(0.5, 0, 0.45, 0)
InputContainer.AnchorPoint = Vector2.new(0.5, 0)
InputContainer.BackgroundColor3 = UI_CONFIG.InputColor
InputContainer.BackgroundTransparency = 0.2 
InputContainer.BorderSizePixel = 0
InputContainer.ZIndex = 2
Instance.new("UICorner", InputContainer).CornerRadius = UDim.new(0, 10)

local InputStroke = Instance.new("UIStroke", InputContainer)
InputStroke.Color = UI_CONFIG.AccentColor
InputStroke.Thickness = 1
InputStroke.Transparency = 0.8

local KeyBox = Instance.new("TextBox", InputContainer)
KeyBox.Size = UDim2.new(0.8, 0, 1, 0)
KeyBox.Position = UDim2.new(0.05, 0, 0, 0)
KeyBox.BackgroundTransparency = 1
KeyBox.TextColor3 = Color3.fromRGB(255, 255, 255)
KeyBox.PlaceholderText = "Paste your key here..."
KeyBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
KeyBox.Font = UI_CONFIG.FontRegular
KeyBox.TextSize = 14
KeyBox.TextXAlignment = Enum.TextXAlignment.Left
KeyBox.ZIndex = 3
KeyBox.ClearTextOnFocus = false
KeyBox.Text = "" 

local PasteBtn = Instance.new("TextButton", InputContainer)
PasteBtn.Size = UDim2.new(0.15, 0, 0.8, 0)
PasteBtn.Position = UDim2.new(0.98, 0, 0.5, 0)
PasteBtn.AnchorPoint = Vector2.new(1, 0.5)
PasteBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 55)
PasteBtn.Text = "PASTE"
PasteBtn.TextColor3 = UI_CONFIG.AccentColor
PasteBtn.Font = UI_CONFIG.Font
PasteBtn.TextSize = 9
PasteBtn.ZIndex = 4
Instance.new("UICorner", PasteBtn).CornerRadius = UDim.new(0, 6)

local BtnContainer = Instance.new("Frame", MainFrame)
BtnContainer.Size = UDim2.new(0.85, 0, 0.18, 0)
BtnContainer.Position = UDim2.new(0.5, 0, 0.75, 0)
BtnContainer.AnchorPoint = Vector2.new(0.5, 0)
BtnContainer.BackgroundTransparency = 1
BtnContainer.ZIndex = 2

local GetKeyBtn = Instance.new("TextButton", BtnContainer)
GetKeyBtn.Size = UDim2.new(0.47, 0, 1, 0)
GetKeyBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
GetKeyBtn.Text = "Get Key"
GetKeyBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
GetKeyBtn.Font = UI_CONFIG.Font
GetKeyBtn.TextSize = 14
GetKeyBtn.ZIndex = 3
Instance.new("UICorner", GetKeyBtn).CornerRadius = UDim.new(0, 8)

local RedeemBtn = Instance.new("TextButton", BtnContainer)
RedeemBtn.Size = UDim2.new(0.47, 0, 1, 0)
RedeemBtn.Position = UDim2.new(1, 0, 0, 0)
RedeemBtn.AnchorPoint = Vector2.new(1, 0)
RedeemBtn.BackgroundColor3 = UI_CONFIG.AccentColor
RedeemBtn.Text = "Redeem"
RedeemBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
RedeemBtn.Font = UI_CONFIG.Font
RedeemBtn.TextSize = 14
RedeemBtn.ZIndex = 3
Instance.new("UICorner", RedeemBtn).CornerRadius = UDim.new(0, 8)

local StatusText = Instance.new("TextLabel", MainFrame)
StatusText.Size = UDim2.new(1, 0, 0.1, 0)
StatusText.Position = UDim2.new(0, 0, 0.92, 0)
StatusText.BackgroundTransparency = 1
StatusText.Text = "Status: Waiting for key"
StatusText.TextColor3 = Color3.fromRGB(200, 200, 200)
StatusText.Font = Enum.Font.Gotham
StatusText.TextSize = 11
StatusText.ZIndex = 2

-- [[ SELECTION MENU ]] --
local SelectionContainer = Instance.new("Frame", MainFrame)
SelectionContainer.Size = UDim2.new(0.85, 0, 0.5, 0) 
SelectionContainer.Position = UDim2.new(1.5, 0, 0.38, 0) 
SelectionContainer.AnchorPoint = Vector2.new(0.5, 0)
SelectionContainer.BackgroundTransparency = 1
SelectionContainer.ZIndex = 5

local OldUIBtn = Instance.new("TextButton", SelectionContainer)
OldUIBtn.Name = "OldUIBtn"
OldUIBtn.BackgroundColor3 = Color3.fromRGB(40, 200, 80) -- Green
OldUIBtn.Text = "Load Old UI"
OldUIBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
OldUIBtn.Font = UI_CONFIG.Font
OldUIBtn.TextSize = 14
Instance.new("UICorner", OldUIBtn).CornerRadius = UDim.new(0, 8)

local NewUIBtn = Instance.new("TextButton", SelectionContainer)
NewUIBtn.Name = "NewUIBtn"
NewUIBtn.BackgroundColor3 = Color3.fromRGB(80, 140, 255) -- Blue
NewUIBtn.Text = "Load New UI"
NewUIBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
NewUIBtn.Font = UI_CONFIG.Font
NewUIBtn.TextSize = 14
Instance.new("UICorner", NewUIBtn).CornerRadius = UDim.new(0, 8)

local BetaBtn = Instance.new("TextButton", SelectionContainer)
BetaBtn.Name = "BetaBtn"
BetaBtn.BackgroundColor3 = Color3.fromRGB(200, 150, 40) -- Orange
BetaBtn.Text = "Load Beta (Dev)"
BetaBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
BetaBtn.Font = UI_CONFIG.Font
BetaBtn.TextSize = 14
Instance.new("UICorner", BetaBtn).CornerRadius = UDim.new(0, 8)

-- // 4. ANIMATIONS //
local function TweenObj(obj, props, time)
    TweenService:Create(obj, TweenInfo.new(time or 0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), props):Play()
end

local function OpenLoader()
    ScreenGui.Enabled = true
    print("[PunkX] loader: OpenLoader ran")
    Notify("Punk X", "Welcome Back!")
    MainFrame.Visible = true
    -- REMOVED BLUR TWEEN
    -- Apply the size first: on device the tween alone left the window at
    -- UDim2.new(0,0,0,0) for the whole session (probe: ScreenGui 335x834,
    -- MainFrame absSize 0,0), i.e. an enabled, visible, 0x0 window.
    MainFrame.Size = UDim2.new(0.5, 0, 0.45, 0)
    pcall(function() TweenObj(MainFrame, {Size = UDim2.new(0.5, 0, 0.45, 0)}, 0.4) end) 
    TweenObj(Stroke, {Transparency = 0.5}, 0.8) 
end

local function CloseLoader()
    -- REMOVED BLUR TWEEN
    TweenObj(MainFrame, {Position = UDim2.new(0.5, 0, 1.5, 0)}, 0.6)
    task.wait(0.6)
    ScreenGui:Destroy()
end

local function AddButtonEffects(btn)
    btn.MouseEnter:Connect(function() TweenObj(btn, {BackgroundTransparency = 0.2}) end)
    btn.MouseLeave:Connect(function() TweenObj(btn, {BackgroundTransparency = 0}) end)
    btn.MouseButton1Down:Connect(function() TweenObj(btn, {Size = UDim2.new(btn.Size.X.Scale, -5, btn.Size.Y.Scale, -2)}) end)
    btn.MouseButton1Up:Connect(function() TweenObj(btn, {Size = UDim2.new(btn.Size.X.Scale, 0, btn.Size.Y.Scale, 0)}) end)
end
AddButtonEffects(GetKeyBtn)
AddButtonEffects(RedeemBtn)
AddButtonEffects(PasteBtn)
AddButtonEffects(DiscordBtn)
AddButtonEffects(OldUIBtn)
AddButtonEffects(NewUIBtn)
AddButtonEffects(BetaBtn)

KeyBox.Focused:Connect(function()
    TweenObj(InputStroke, {Transparency = 0, Color = UI_CONFIG.AccentColor})
    TweenObj(InputContainer, {BackgroundColor3 = Color3.fromRGB(35, 35, 40)})
end)
KeyBox.FocusLost:Connect(function()
    TweenObj(InputStroke, {Transparency = 0.8})
    TweenObj(InputContainer, {BackgroundColor3 = UI_CONFIG.InputColor})
end)

-- // DRAGGABLE //
local function MakeDraggable(gui)
    local dragging, dragInput, dragStart, startPos
    local function update(input)
        local delta = input.Position - dragStart
        gui.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
    gui.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = gui.Position
            input.Changed:Connect(function() if input.UserInputState == Enum.UserInputState.End then dragging = false end end)
        end
    end)
    gui.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
    end)
    UserInputService.InputChanged:Connect(function(input) if input == dragInput and dragging then update(input) end end)
end
MakeDraggable(MainFrame)

-- // LOGIC //
local function ShowLauncherMenu(isDev)
    SubTitle.Text = "Select Environment"
    StatusText.Text = "Status: Ready to Launch"
    StatusText.TextColor3 = Color3.fromRGB(50, 255, 100)
    
    TweenObj(InputContainer, {Position = UDim2.new(-0.5, 0, 0.45, 0)}, 0.5)
    TweenObj(BtnContainer, {Position = UDim2.new(-0.5, 0, 0.75, 0)}, 0.5)
    
    if isDev then
        BetaBtn.Visible = true
        NewUIBtn.Visible = true
        OldUIBtn.Visible = true
        
        OldUIBtn.Size = UDim2.new(1, 0, 0.28, 0)
        OldUIBtn.Position = UDim2.new(0, 0, 0, 0)
        NewUIBtn.Size = UDim2.new(1, 0, 0.28, 0)
        NewUIBtn.Position = UDim2.new(0, 0, 0.36, 0)
        BetaBtn.Size = UDim2.new(1, 0, 0.28, 0)
        BetaBtn.Position = UDim2.new(0, 0, 0.72, 0)
    else
        BetaBtn.Visible = false
        NewUIBtn.Visible = true
        OldUIBtn.Visible = true
        
        OldUIBtn.Size = UDim2.new(1, 0, 0.40, 0)
        OldUIBtn.Position = UDim2.new(0, 0, 0.05, 0)
        NewUIBtn.Size = UDim2.new(1, 0, 0.40, 0)
        NewUIBtn.Position = UDim2.new(0, 0, 0.55, 0)
    end
    
    TweenObj(SelectionContainer, {Position = UDim2.new(0.5, 0, 0.38, 0)}, 0.5) 
end

PasteBtn.MouseButton1Click:Connect(function()
    if getclipboard then
        local clip = getclipboard()
        if clip and clip ~= "" then
            clip = clip:gsub("%s+", "")
            KeyBox.Text = clip
            KeyBox:ReleaseFocus() 
            PlaySound(SOUNDS.Click)
            StatusText.Text = "Key pasted! Click Redeem."
            StatusText.TextColor3 = Color3.fromRGB(100, 200, 255)
        else
            StatusText.Text = "Clipboard Empty!"
            StatusText.TextColor3 = Color3.fromRGB(255, 100, 100)
            PlaySound(SOUNDS.Error)
            ShakeUI(InputContainer)
        end
    end
end)

DiscordBtn.MouseButton1Click:Connect(function()
    PlaySound(SOUNDS.Click) 
    if setclipboard then
        setclipboard(UI_CONFIG.DiscordLink)
        Notify("Punk X", "Discord Copied!")
    end
end)

GetKeyBtn.MouseButton1Click:Connect(function()
    PlaySound(SOUNDS.Click)
    if setclipboard then
        setclipboard(KeyLib.GetKeyURL())
        GetKeyBtn.Text = "Copied!"
        Notify("Punk X", "Key Link Copied!")
    end
    task.wait(1.5)
    GetKeyBtn.Text = "Get Key"
end)

OldUIBtn.MouseButton1Click:Connect(function()
    PlaySound(SOUNDS.Success)
    SaveEnvironmentPreference("OLD")
    CloseLoader()
    LaunchPunkX(CURRENT_KEY, Main_URL, FALLBACK_URLS.Main)
end)

NewUIBtn.MouseButton1Click:Connect(function()
    PlaySound(SOUNDS.Success)
    SaveEnvironmentPreference("NEW")
    CloseLoader()
    LaunchPunkX(CURRENT_KEY, New_URL, FALLBACK_URLS.New)
end)

BetaBtn.MouseButton1Click:Connect(function()
    PlaySound(SOUNDS.Success)
    SaveEnvironmentPreference("BETA")
    CloseLoader()
    LaunchPunkX(SECRET_DEV_KEY, Beta_URL, FALLBACK_URLS.Beta)
end)

local isChecking = false
RedeemBtn.MouseButton1Click:Connect(function()
    if isChecking then return end
    isChecking = true
    
    StatusText.Text = "Checking..."
    StatusText.TextColor3 = Color3.fromRGB(255, 200, 50)
    
    local key = KeyBox.Text:gsub("%s+", "") 
    
    if key == SECRET_DEV_KEY then
        PlaySound(SOUNDS.Success)
        StatusText.Text = "Developer Mode"
        StatusText.TextColor3 = Color3.fromRGB(0, 200, 255)
        if writefile then pcall(function() writefile(KEY_FILE_NAME, key) end) end
        CURRENT_KEY = key
        ShowLauncherMenu(true)
        isChecking = false
        return 
    end

    local success, valid, data = pcall(function() return KeyLib.Validate(key) end)
    
    if success and valid then
        PlaySound(SOUNDS.Success)
        if writefile then pcall(function() writefile(KEY_FILE_NAME, key) end) end
        SetExpiryData(data)
        Notify("Punk X", "Access Granted!", 2)
        CURRENT_KEY = key

        -- K-3: this is a confirmed server answer, and it is the only place a
        -- FIRST-EVER launch can seed the cache.  Redeem validates and then shows
        -- the menu without launching, so the record used to appear only on the
        -- next launch's request - which made branch=missing the permanent state
        -- of a healthy install.  The token does not exist yet here (it is minted
        -- by __punk_authorize inside LaunchPunkX), so the seed is deferred to
        -- the moment the UI actually launches, which is what sets CURRENT_KEY
        -- and then asks for a launch.
        pendingSeedKey = key
        pendingSeedConfirmed = true
        pendingSeedExpiresAt = nil
        if type(data) == "table" and data.expireDate == nil then
            pendingSeedExpiresAt = 0
        end

        ShowLauncherMenu(false)
    else
        PlaySound(SOUNDS.Error)
        StatusText.Text = (success and "Invalid Key" or "Connection Error")
        StatusText.TextColor3 = Color3.fromRGB(255, 80, 80)
        KeyBox.Text = "" 
        ShakeUI(InputContainer) 
    end
    isChecking = false
    RedeemBtn.Text = "Redeem"
end)

-- // AUTO-LOGIN //
-- X-202/X-203: restore the last expiry text and tier before the UI is built; a
-- sync answer later in this path overwrites them and rewrites the files.
LoadSavedDisplay()
local autoLogged = false
local saved = KeyLib.GetSavedKey()
local env_preference = nil

if isfile and isfile(ENV_FILE_NAME) then
    -- Trim and upper-case before comparing.  An env file written with a
    -- trailing newline matched neither branch below, so the loader fell
    -- through to the key window and the saved environment looked
    -- forgotten - indistinguishable from no UI on rejoin.
    local raw_env = readfile(ENV_FILE_NAME)
    if type(raw_env) == "string" then
        env_preference = raw_env:gsub("%s+", ""):upper()
    end
end

-- Which auto-login branch is about to run.  A saved key is invisible
-- otherwise: the key window is built, then destroyed by the branch
-- below, which looks identical to "the window never appeared".
print("[PunkX] auto-login: saved=" .. (saved and "yes" or "no")
    .. " env=" .. tostring(env_preference))

if saved then
    if saved == SECRET_DEV_KEY then
        CURRENT_KEY = saved
        if env_preference == "BETA" then LaunchPunkX(SECRET_DEV_KEY, Beta_URL, FALLBACK_URLS.Beta) ScreenGui:Destroy() return
        elseif env_preference == "OLD" or env_preference == "STABLE" then LaunchPunkX(SECRET_DEV_KEY, Main_URL, FALLBACK_URLS.Main) ScreenGui:Destroy() return
        elseif env_preference == "NEW" then LaunchPunkX(SECRET_DEV_KEY, New_URL, FALLBACK_URLS.New) ScreenGui:Destroy() return end
        OpenLoader()
        KeyBox.Text = saved
        ShowLauncherMenu(true)
        autoLogged = true
    else
        -- K-3: ask the native cache before spending a network round trip in the
        -- join path (measured: p_hub = 2311 ms / 11 stalls when validation ran
        -- inline).  The cache never decides validity - it only decides whether
        -- the server must be asked NOW or can be asked in the background.
        local unlock, branch, grace = true, "native-missing", 900000

        -- X-176: hand the native side this device's hwid so a record copied
        -- from another phone is refused here, not trusted until the server is
        -- asked.  A missing gethwid leaves the binding unchecked, and the
        -- native line then says binding=absent rather than claiming a check.
        local deviceHwid = nil
        if type(gethwid) == "function" then
            local okh, h = pcall(gethwid)
            if okh and type(h) == "string" and h ~= "" then deviceHwid = h end
        end

        if type(__punk_key_decide) == "function" then
            -- X-194: the record is per device; the key is what makes it this
            -- launch's authority.  A record written for another key must
            -- revalidate, not unlock.
            local ok, u, b, g, src = pcall(__punk_key_decide, deviceHwid, saved)
            if ok and type(u) == "boolean" then
                unlock, branch = u, tostring(b)
                if type(g) == "number" and g > 0 then grace = g end
                decisionSource = tostring(src)
                -- One line that states what decided this launch and what it
                -- implies.  source=none means nothing was asked (cached);
                -- source=sync means the next step is a server question.
                print("[PunkX] key: branch=" .. branch
                    .. " unlock=" .. tostring(unlock)
                    .. " source=" .. decisionSource)
            end
        end

        if unlock then
            -- Cached answer is fresh: start now, and let the server catch up off
            -- the join path.  A key extended on the vendor site therefore does
            -- not interrupt a running session.
            CURRENT_KEY = saved

            -- X-140: re-arm.  A cached launch has NOT spoken to the server, so
            -- this loop is the only thing that will - every grace period, from
            -- now until the session retires.
            startRevalidationLoop(saved, grace, branch)

            -- serverConfirmed=false: this launch has NOT spoken to the server.
            -- The background revalidation above is what may extend the window.
            if env_preference == "OLD" or env_preference == "STABLE" then LaunchPunkX(saved, Main_URL, FALLBACK_URLS.Main, false) ScreenGui:Destroy() return
            elseif env_preference == "NEW" then LaunchPunkX(saved, New_URL, FALLBACK_URLS.New, false) ScreenGui:Destroy() return end
            OpenLoader()
            KeyBox.Text = saved
            ShowLauncherMenu(false)
            autoLogged = true
        else
        -- X-171: a record whose tag does not verify is NOT this device's
        -- record - it is the state a state.bin copied from another phone is in.
        --
        -- Do not run the sync validation and then unlock on a valid answer:
        -- that opens the executor on a file that was copied here.  Lock, name
        -- the case, and leave the record deleted (the native side deletes it
        -- when the tag fails).  The next launch takes branch=missing and
        -- reseeds from the server through the normal path.
        --
        -- __punk_authorize is never called on this path, so no token exists and
        -- __punk_key_answer cannot rewrite the record this session - by design,
        -- not by accident.
        if branch == "hwid_mismatch" then
            autoLogged = true
            lockSession("hwid_mismatch", true)

            -- Liveness only: the answer is logged, never applied.  This is what
            -- separates "this file is not mine" from "this key is dead", which
            -- is the distinction the modal exists to make.
            task.spawn(function()
                local okv, validv = pcall(function()
                    return KeyLib.Validate(saved, false, true, request_wait)
                end)

                if okv and validv == true then
                    print("[PunkX] key: liveness=alive (record was foreign; "
                        .. "next launch reseeds)")
                elseif okv and validv == false then
                    print("[PunkX] key: liveness=refused (the key is dead too)")
                else
                    print("[PunkX] key: liveness=no-answer (record stays deleted)")
                end
            end)
            return
        end

        local success, valid, data = pcall(function() return KeyLib.Validate(saved, false, true) end)
        if success and valid == true then 
            CURRENT_KEY = saved
            SetExpiryData(data)

            -- X-188 B-lite: null Expire_Date -> 0 (permanent record).
            local syncExpiresAt = nil
            if type(data) == "table" and data.expireDate == nil then
                syncExpiresAt = 0
            end

            -- X-196: the real boundary, independent of the one-hour lease.
            local syncKeyExpiry = nil
            if type(data) == "table" and data.expireDate ~= nil then
                syncKeyExpiry = parseExpireDateMs(data.expireDate)
                logExpiryLine(data.expireDate, syncKeyExpiry, grace)
            end
            -- serverConfirmed=true: `valid` came from a parsed "Success"
            -- response, so extending the grace window here is truthful.  If the
            -- cache refused (expired/rollback/copied) this is the path that
            -- repairs it.
            --
            -- X-140: this branch needs the loop too.  It is what a nostate start
            -- (and any first-ever launch) takes, and without it that session
            -- validated once and then never asked again.
            --
            -- X-187: this launch just got a parsed Success, so the loop waits
            -- one interval instead of firing a second POST two seconds later.
            -- X-199: hand the value parsed from this answer to the loop; the
            -- previous argument was an unset global, so the first wait was
            -- never capped even when the parse succeeded.
            startRevalidationLoop(saved, grace, branch, true, syncKeyExpiry)

            if env_preference == "OLD" or env_preference == "STABLE" then LaunchPunkX(saved, Main_URL, FALLBACK_URLS.Main, true, syncExpiresAt, syncKeyExpiry) ScreenGui:Destroy() return
            elseif env_preference == "NEW" then LaunchPunkX(saved, New_URL, FALLBACK_URLS.New, true, syncExpiresAt, syncKeyExpiry) ScreenGui:Destroy() return end
            OpenLoader()
            KeyBox.Text = saved
            ShowLauncherMenu(false)
            autoLogged = true
        elseif success and valid == false then
            -- X-136: the server PARSED an answer and it was not valid.
            --
            -- There was no else here, so a sync invalid fell through to
            -- OpenLoader() below and the record was never deleted: the next
            -- launch would trust a dead key and ask again, forever, while the
            -- cache kept claiming it was usable.  Dispatching the answer is what
            -- deletes the record; the modal is the lock's user-visible half.
            -- One lock, both paths: queueAnswer -> lockSession tears down the UI
            -- and shows the modal.  Calling ShowKeyInvalidModal here as well
            -- would be a second lock implementation, which is what X-137 warned
            -- about.
            autoLogged = true
            queueAnswer(false, saved, "sync", answerReason(branch, "sync"))
        else
            -- Transport error: pcall failed, so there is no answer at all.
            -- Never lock on this - a flaky connection must not cost a key.
            print("[PunkX] key: sync validation failed (transport) - not locking")
        end
        end
    end
end

if not autoLogged then OpenLoader() end

-- Geometry watchdog.  It never rebuilds the container (device: three fresh
-- ScreenGuis in a row reported the same stale AbsoluteSize, and each
-- rebuild destroys whatever the user is typing into).  It only re-places
-- the frame.
--
-- When the GUI viewport and the camera disagree, the GUI space cannot be
-- trusted, so the window is anchored top-left at a size that fits inside
-- the smaller of the two rectangles.  That is visible whichever one is
-- the real one.  When they agree, the normal centred layout is restored.
--
-- Decisive device evidence, from three runs of the same release:
--   drawn     gui=375.38x794.46  view=375.38x747.46
--   not drawn gui=375.38x834.46  view=375.38x747.46
--   not drawn gui=335.38x834.46  view=375.38x747.46
-- and drawn again wherever gui == view (754.46x375.38).  The window is
-- 351x336 at 12,12 in every one of them, so the frame, the parent and the
-- anchoring are not what differs - the ScreenGui's own rectangle is.
-- 794 = 747 + the topbar; 834 = the full screen including the navigation
-- inset.  When the client hands out the full-screen rectangle the layer
-- is laid out for a screen the renderer is not compositing, and nothing
-- inside it is ever drawn.
--
-- So the container rectangle is the thing that decides it, and the user's
-- logs give the rule without any device constant: every session that
-- drew had gui == view, and every session that drew nothing had
-- gui != view (794.46 against 747.46 - the topbar inset applied twice).
-- _punkMatchViewport therefore tries every ScreenInsets value the build
-- supports and keeps the one closest to the camera viewport, which is
-- the target on any screen.  Writing ScreenInsets blindly (release f)
-- moved a working 794.46 to 834.46, which is why the original value is
-- restored whenever no candidate measures better.
--
-- _punkTopLayer covers the other failure class: a ScreenGui is only
-- ordered against its siblings, so a game HUD at an equal or higher
-- DisplayOrder draws over the window no matter where the frame is.  It
-- raises the order only when something actually outranks us.

-- Make the container the top sibling in PlayerGui.  A ScreenGui is only
-- ordered against its siblings, so this is the only thing that decides
-- whether a game's HUD can draw over the window.  A tie is settled by
-- child order, which is why the last-resort branch re-parents.
local _punkTopOrder = nil

function _punkTopLayer()
    local own_parent = ScreenGui.Parent
    if not own_parent then return nil end

    local best = nil

    for _, v in ipairs(own_parent:GetChildren()) do
        if v ~= ScreenGui then
            local is_gui, order = pcall(function()
                if v:IsA("ScreenGui") then return v.DisplayOrder end
                return nil
            end)

            if is_gui and order and (best == nil or order > best) then
                best = order
            end
        end
    end

    if best == nil or best < ScreenGui.DisplayOrder then return nil end

    local target = best + 1

    if target > 2147483647 then
        target = 2147483647
        pcall(function()
            ScreenGui.Parent = nil
            ScreenGui.Parent = own_parent
        end)
    end

    local changed = target ~= ScreenGui.DisplayOrder
    pcall(function() ScreenGui.DisplayOrder = target end)

    if changed and _punkTopOrder ~= target then
        _punkTopOrder = target
        return "display " .. tostring(target)
            .. " (a game ScreenGui used " .. tostring(best) .. ")"
    end

    return nil
end

-- PlayerGui.CurrentScreenOrientation is what the engine is actually
-- using; it is the readback that says whether the landscape request
-- above took effect, so both state lines report it.
function _punkOrientationText()
    local value = "?"
    pcall(function()
        local pg = ScreenGui.Parent
        if pg then value = tostring(pg.CurrentScreenOrientation) end
    end)
    return value
end

-- The window draws only when the container's rectangle is the camera's
-- rectangle.  ScreenInsets decides it, so every value this build
-- supports is tried and the one closest to the viewport kept; nothing
-- is applied unless it beats the current rectangle, and the original
-- is restored otherwise.
local _punkInsetsTried = false
local _punkFlips = 0
local _punkFlipAt = 0
local _punkApplied = nil

-- Retried orientation flip.  A single flip is unreliable on this client:
-- the window rotates (nativeResize 1220x2712 then 2712x1220) but the
-- engine sometimes keeps the old GUI viewport, so one attempt per
-- session looked like "works sometimes, not others".  Up to three
-- attempts, three seconds apart, and only while the container still
-- does not match the camera.
function _punkWatchFlip()
    if not resync_viewport then return end
    if _punkFlips >= 3 then return end

    local g = ScreenGui.AbsoluteSize
    if g.X < 1 or g.Y < 1 then return end

    local cam = nil
    pcall(function()
        local ws = game:GetService("Workspace")
        cam = ws and ws.CurrentCamera
    end)

    if not cam then return end

    local vx, vy = cam.ViewportSize.X, cam.ViewportSize.Y

    if math.abs(g.X - vx) <= 2 and math.abs(g.Y - vy) <= 2 then return end

    local now = os.time()

    if now - _punkFlipAt < 3 then return end

    _punkFlips = _punkFlips + 1
    _punkFlipAt = now

    local ok, status = pcall(resync_viewport)
    print("[PunkX] loader: surface resync " .. tostring(_punkFlips)
        .. " status=" .. tostring(ok and status or "call failed"))
end

function _punkMatchViewport(vx, vy)
    if _punkInsetsTried then return nil end
    _punkInsetsTried = true

    local size = ScreenGui.AbsoluteSize
    local best, best_name = nil, nil
    local best_score = math.abs(size.X - vx) + math.abs(size.Y - vy)
    local original = nil

    pcall(function() original = ScreenGui.ScreenInsets end)

    local function attempt(name, value)
        if not pcall(function() ScreenGui.ScreenInsets = value end) then
            return
        end

        local now = ScreenGui.AbsoluteSize
        local score = math.abs(now.X - vx) + math.abs(now.Y - vy)

        if score < best_score then
            best, best_score, best_name = value, score, name
        end
    end

    pcall(function()
        attempt("DeviceSafeInsets", Enum.ScreenInsets.DeviceSafeInsets)
    end)
    pcall(function()
        attempt("CoreUISafeInsets", Enum.ScreenInsets.CoreUISafeInsets)
    end)
    pcall(function()
        attempt("TopbarSafeInsets", Enum.ScreenInsets.TopbarSafeInsets)
    end)
    pcall(function() attempt("None", Enum.ScreenInsets.None) end)

    if best then
        pcall(function() ScreenGui.ScreenInsets = best end)
    elseif original ~= nil then
        pcall(function() ScreenGui.ScreenInsets = original end)
    end

    local after = ScreenGui.AbsoluteSize

    if after.X == size.X and after.Y == size.Y then
        return nil
    end

    _punkLayoutMode = nil

    return "insets " .. tostring(size.X) .. "x" .. tostring(size.Y)
        .. " -> " .. tostring(after.X) .. "x" .. tostring(after.Y)
        .. " (" .. tostring(best_name) .. ")"
end

function _punkApplyLayout()
    -- Fixed layout, as the v22.2 loader had.  The auto-fit / auto-flip
    -- experiments moved a working window and, worse, fired three flips in
    -- one second (os.clock is CPU time here, so the spacing gate never
    -- held) and left the client in a mixed rectangle.  Nothing in this
    -- function writes geometry any more; OpenLoader's centred tween owns
    -- the placement and the user can drag it.
    do return nil, "fixed layout" end

    local g = ScreenGui.AbsoluteSize

    -- AbsoluteSize is only meaningful once the container has been laid
    -- out; measuring 0x0 would size the window from zero and then lock the
    -- mode in, so report nothing and let the next tick retry.
    if g.X < 1 or g.Y < 1 then
        return nil, "not laid out yet"
    end

    local vx, vy = nil, nil

    pcall(function()
        local ws = game:GetService("Workspace")
        local cam = ws and ws.CurrentCamera
        if cam then vx, vy = cam.ViewportSize.X, cam.ViewportSize.Y end
    end)

    if vx == nil then
        return "scale", "no-camera"
    end

    -- Anything but an exact match is the safe layout: the container is not
    -- the camera's rectangle, so the frame is anchored top-left inside the
    -- smaller of the two and cannot land outside either one.
    local width_match = math.abs(g.X - vx) <= 8
    local height_match = math.abs(g.Y - vy) <= 8
    local consistent = width_match and height_match

    local mode = consistent and "scale" or "safe"

    -- Re-place when the mode OR the two rectangles changed.  Keying on the
    -- mode alone missed the re-layout that follows the orientation flip:
    -- the mode stayed "safe" while the container went from 375x834 to
    -- 834x375, so the window kept the geometry measured mid-transition
    -- (device: frame=351x168 at=180,28).
    local same_rect = _punkApplied ~= nil
        and _punkApplied[1] == g.X and _punkApplied[2] == g.Y
        and _punkApplied[3] == vx and _punkApplied[4] == vy

    if _punkLayoutMode == mode and same_rect then
        return mode, "unchanged"
    end

    _punkLayoutMode = mode
    _punkApplied = { g.X, g.Y, vx, vy }

    if consistent then
        MainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
        MainFrame.Size = UDim2.new(0.5, 0, 0.45, 0)
        MainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
        return "scale", "gui=" .. tostring(g.X) .. "x" .. tostring(g.Y)
    end

    -- The window is composited only when the container's rectangle is the
    -- camera's rectangle.  Every session that drew had gui == view (the
    -- portrait one was 375.38x794.46 on both sides), and every session
    -- that drew nothing had gui != view (794.46 against 747.46).  The
    -- difference is the topbar inset applied twice.
    --
    -- ScreenInsets decides that rectangle, so try every value this build
    -- supports and keep the one closest to the viewport.  The target is
    -- the viewport itself - no topbar constant, no device number.
    local inset = _punkMatchViewport(vx, vy)

    g = ScreenGui.AbsoluteSize

    -- Tier 1 failed if the rectangle still is not the viewport: no
    -- ScreenInsets value can reach it on this client (device: the best
    -- candidate was 375.38x834.46 against a 375.38x747.46 viewport).  The
    -- orientation flip belongs to the watchdog, not here: it has to be
    -- retried, because the engine does not always pick the re-layout up.

    local width = math.max(220, math.min(g.X, vx) - 24)
    local height = math.max(140, math.min(g.Y, vy) * 0.45)

    -- Centred, not pinned to the corner.  After the orientation flip the
    -- container can be larger than the render viewport (device: 834x375
    -- against 754x375) and the layer still composites, so the window
    -- belongs in the middle of the rectangle the player can actually see.
    -- AnchorPoint keeps that true for any container size.
    MainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    MainFrame.Size = UDim2.new(0, width, 0, height)
    MainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)

    return "safe", "gui=" .. tostring(g.X) .. "x" .. tostring(g.Y)
        .. " view=" .. tostring(vx) .. "x" .. tostring(vy)
        .. (inset and (" " .. inset) or "")
end

-- Re-place immediately when the camera viewport changes (rotation or a
-- late surface resize) instead of waiting for the next poll.  The mode
-- latch is cleared so the same mode name is applied again against the
-- new rectangle.
pcall(function()
    local cam = game:GetService("Workspace").CurrentCamera
    if cam then
        cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            _punkLayoutMode = nil
            _punkApplyLayout()
        end)
    end
end)

-- Watchdog on RunService.Heartbeat rather than task.wait: a generation
-- that is joined instantly can leave task.wait continuations late, and a
-- frame that is never placed looks exactly like a window that is drawn
-- nowhere.  Heartbeat is driven by the engine's own step, and the
-- accumulator keeps the work at once per second.
local _punkLastTick = 0
local _punkWatchMode = nil
local _punkRetired = false

game:GetService("RunService").Heartbeat:Connect(function()
    local now = os.time()

    if now - _punkLastTick < 1 then return end
    _punkLastTick = now

    -- CloseLoader() destroys the container when the UI takes over, so
    -- this is a normal end of life, not an error.
    if ScreenGui == nil or ScreenGui.Parent == nil then
        -- X-140(5): the session retired.  Bump the epoch so any scheduled
        -- revalidation loop stops instead of firing into a dead session; the
        -- next launch re-arms from whatever record exists then.
        if not _punkRetired then
            _punkRetired = true
            rearmEpoch = rearmEpoch + 1
            print("[PunkX] key: session retired, revalidation cancelled")
        end
        return
    end

    local top = _punkTopLayer()

    if top then
        print("[PunkX] loader: window layer " .. tostring(top))
    end

    -- automatic flip removed

    _punkWatchFlip()

    local new_mode, detail = _punkApplyLayout()

    if new_mode and new_mode ~= _punkWatchMode then
        _punkWatchMode = new_mode
        print("[PunkX] loader: layout mode " .. tostring(new_mode)
            .. " (" .. tostring(detail) .. ")")
    end
end)

-- Place the window now instead of waiting for the first beat.  If the
-- container has not been laid out yet this reports nothing and the
-- watchdog retries a second later.
do
    local top = _punkTopLayer()

    if top then
        print("[PunkX] loader: window layer " .. tostring(top))
    end

    -- automatic flip removed

    _punkWatchFlip()

    local mode, detail = _punkApplyLayout()

    if mode then
        _punkWatchMode = mode
        print("[PunkX] loader: layout mode " .. tostring(mode)
            .. " (" .. tostring(detail) .. ")")
    end
end

-- One late report, fifteen seconds in: if the window is ever still not
-- visible after the game has settled, this line carries the whole state
-- instead of leaving it to another round of guessing.
task.delay(15, function()
    if _punkApplyLayout then _punkApplyLayout() end
    local ok, state = pcall(function()
        local g = ScreenGui.AbsoluteSize
        local vx, vy = -1, -1
        pcall(function()
            local ws = game:GetService("Workspace")
            local cam = ws and ws.CurrentCamera
            if cam then vx, vy = cam.ViewportSize.X, cam.ViewportSize.Y end
        end)
        local siblings, top_order = 0, -1
        pcall(function()
            local own_parent = ScreenGui.Parent
            if not own_parent then return end
            for _, v in ipairs(own_parent:GetChildren()) do
                if v ~= ScreenGui and v:IsA("ScreenGui") then
                    siblings = siblings + 1
                    if v.DisplayOrder > top_order then top_order = v.DisplayOrder end
                end
            end
        end)
        return "parent=" .. tostring(ScreenGui.Parent and ScreenGui.Parent:GetFullName())
            .. " enabled=" .. tostring(ScreenGui.Enabled)
            .. " display=" .. tostring(ScreenGui.DisplayOrder)
            .. " siblings=" .. tostring(siblings) .. "/" .. tostring(top_order)
            .. " orient=" .. _punkOrientationText()
            .. " gui=" .. tostring(g.X) .. "x" .. tostring(g.Y)
            .. " view=" .. tostring(vx) .. "x" .. tostring(vy)
            .. " frame=" .. tostring(MainFrame.AbsoluteSize.X) .. "x"
                .. tostring(MainFrame.AbsoluteSize.Y)
            .. " at=" .. tostring(MainFrame.AbsolutePosition.X) .. ","
                .. tostring(MainFrame.AbsolutePosition.Y)
            .. " visible=" .. tostring(MainFrame.Visible)
    end)
    print("[PunkX] loader: window state (15s) "
        .. (ok and state or ("probe failed: " .. tostring(state))))
end)

-- One-shot state report.  If the window is ever invisible again this
-- line names the reason instead of leaving it to guesswork: a nil parent
-- means the container dropped it, enabled=false means the key-failure
-- guard fired, size=0x0 means the geometry was cleared, gui/view tells
-- whether the GUI viewport matches the renderer, and a healthy report
-- means the frame exists but is drawn elsewhere (z-order).
task.delay(1, function()
    local ok, state = pcall(function()
        -- Rebuilding the container does not help: on device three fresh
        -- ScreenGuis in a row all reported the same stale AbsoluteSize while
        -- the camera reported a different viewport, so the mismatch lives in
        -- the client's GUI viewport.  The watcher below only reports it.

        if MainFrame.AbsoluteSize.X == 0 or MainFrame.AbsoluteSize.Y == 0 then
            MainFrame.Visible = true
            ScreenGui.Enabled = true
            -- Ask the watchdog to place it again instead of forcing a
            -- scale size here: this frame may belong in the safe layout.
            _punkLayoutMode = nil
        end

        local view_x, view_y = -1, -1
        pcall(function()
            local ws = game:GetService("Workspace")
            local cam = ws and ws.CurrentCamera
            if cam then
                view_x, view_y = cam.ViewportSize.X, cam.ViewportSize.Y
            end
        end)

        return "parent=" .. tostring(ScreenGui.Parent and ScreenGui.Parent:GetFullName())
            .. " enabled=" .. tostring(ScreenGui.Enabled)
            .. " display=" .. tostring(ScreenGui.DisplayOrder)
            .. " orient=" .. _punkOrientationText()
            .. " gui=" .. tostring(ScreenGui.AbsoluteSize.X) .. "x" .. tostring(ScreenGui.AbsoluteSize.Y)
            .. " view=" .. tostring(view_x) .. "x" .. tostring(view_y)
            .. " frame=" .. tostring(MainFrame.AbsoluteSize.X) .. "x" .. tostring(MainFrame.AbsoluteSize.Y)
            .. " at=" .. tostring(MainFrame.AbsolutePosition.X) .. "," .. tostring(MainFrame.AbsolutePosition.Y)
            .. " visible=" .. tostring(MainFrame.Visible)
    end)

    print("[PunkX] loader: window state "
        .. (ok and state or ("probe failed: " .. tostring(state))))
end)

-- // 🛡️ SAFE ANTI-AFK (Passive Mode) //
-- Replaces "VirtualUser" to bypass BAC-7205
task.spawn(function()
    if getconnections then
        for _, conn in pairs(getconnections(LocalPlayer.Idled)) do
            conn:Disable()
        end
    else
        -- Fallback: Just sit there (safest)
        LocalPlayer.Idled:Connect(function() end)
    end
end)
