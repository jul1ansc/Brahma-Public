-- Brahma Communication V2: more precise API status and error handling.
-- Run after the main Brahma session has started.

local HttpService = game:GetService("HttpService")
local bridge = BRH_CommunicationBridge
if type(getgenv) == "function" then
    local ok, env = pcall(getgenv)
    if ok and type(env) == "table" and type(env.BRH_CommunicationBridge) == "table" then
        bridge = env.BRH_CommunicationBridge
    end
end

if type(bridge) ~= "table" or type(bridge.request) ~= "function" then
    warn("[Brahma Communication] Main Brahma bridge unavailable")
    return
end

local root = bridge.root
if not root or not root.Parent then
    warn("[Brahma Communication] Brahma UI is not initialized")
    return
end
local profile = root:FindFirstChild("ProfileGlassWidget")
local scroll = profile and profile:FindFirstChild("ProfileContent")
if not scroll then
    warn("[Brahma Communication] ProfileContent not found")
    return
end

local previous = scroll:FindFirstChild("BrahmaCommunicationCard")
if previous then previous:Destroy() end

local function make(className, properties, parent)
    local object = Instance.new(className)
    for key, value in pairs(properties) do
        object[key] = value
    end
    object.Parent = parent
    return object
end

local function round(object, radius)
    make("UICorner", {CornerRadius = UDim.new(0, radius)}, object)
end

local colors = {
    background = Color3.fromRGB(40, 40, 46),
    field = Color3.fromRGB(25, 26, 31),
    button = Color3.fromRGB(78, 79, 88),
    text = Color3.fromRGB(239, 240, 244),
    muted = Color3.fromRGB(167, 169, 178),
    error = Color3.fromRGB(255, 155, 155),
}

local identity = scroll:FindFirstChild("IdentityCard")
local gameCard = scroll:FindFirstChild("ThisGameCard")
local community = scroll:FindFirstChild("CommunityOnlineCard")
local logout = scroll:FindFirstChild("AccessLogout")
if identity then identity.LayoutOrder = 1 end
if gameCard then gameCard.LayoutOrder = 3 end
if community then community.LayoutOrder = 4 end
if logout then logout.LayoutOrder = 5 end

local card = make("Frame", {
    Name = "BrahmaCommunicationCard",
    Size = UDim2.new(1, -2, 0, 206),
    LayoutOrder = 2,
    BackgroundColor3 = colors.background,
    BackgroundTransparency = 0.25,
    BorderSizePixel = 0,
    ZIndex = 72,
}, scroll)
round(card, 12)
make("UIStroke", {
    Color = Color3.fromRGB(184, 186, 194),
    Transparency = 0.74,
    Thickness = 1,
}, card)

local function label(name, value, y, height, size, color, strong)
    return make("TextLabel", {
        Name = name,
        Position = UDim2.fromOffset(10, y),
        Size = UDim2.new(1, -20, 0, height),
        BackgroundTransparency = 1,
        Text = value,
        Font = strong and Enum.Font.GothamBold or Enum.Font.Gotham,
        TextColor3 = color or colors.text,
        TextSize = size,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextWrapped = true,
        ZIndex = 73,
    }, card)
end

label("Title", "COMMUNICATION", 8, 18, 11, colors.text, true)
local state = label("State", "Checking the Party API...", 28, 28, 10, colors.muted, false)

local function channelButton(name, caption, y)
    local item = make("TextButton", {
        Name = name,
        Position = UDim2.fromOffset(10, y),
        Size = UDim2.new(1, -20, 0, 25),
        BackgroundColor3 = colors.field,
        BackgroundTransparency = 0.13,
        BorderSizePixel = 0,
        Text = caption,
        TextColor3 = colors.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 74,
    }, card)
    round(item, 7)
    make("UIPadding", {PaddingLeft = UDim.new(0, 9)}, item)
    return item
end

local generalCount = channelButton("JoinGeneral", "General  -  -- online", 63)
local partyCount = channelButton("OpenPrivateParty", "Private Party  -  -- online", 93)

local function button(name, text, x, y, width)
    local item = make("TextButton", {
        Name = name,
        Position = UDim2.new(x, 5, 0, y),
        Size = UDim2.new(width, -10, 0, 28),
        BackgroundColor3 = colors.button,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        Text = text,
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        TextColor3 = colors.text,
        ZIndex = 74,
    }, card)
    round(item, 8)
    return item
end

local openButton = button("OpenCompanion", "Open Companion", 0, 128, 0.55)
local refreshButton = button("RefreshCommunication", "Refresh", 0.55, 128, 0.45)
local pairButton = button("GeneratePairLink", "Generate Pair Link", 0, 163, 1)

local busy = false
local requestSequence = 0
local closed = false
local connections = {}

local function status(message, failed)
    if not card.Parent or closed then return end
    state.Text = message
    state.TextColor3 = failed and colors.error or colors.muted
end

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end

local function copyText(value)
    if type(value) ~= "string" or type(setclipboard) ~= "function" then return false end
    return pcall(setclipboard, value)
end

local function describeFailure(code, data)
    local message = type(data) == "table" and data.error or nil
    code = tonumber(code) or 0
    if code == 0 then return "Transport unavailable or request timeout" end
    if code == 401 then return "Brahma session rejected (HTTP 401)" end
    if code == 403 then return "Access denied (HTTP 403)" end
    if code == 404 then return "Party API route unavailable (HTTP 404)" end
    if code == 429 then return "Too many requests (HTTP 429)" end
    if code >= 500 then return "Party backend error (HTTP " .. code .. ")" end
    if type(message) == "string" and #message > 0 then
        return message:sub(1, 78) .. " (HTTP " .. code .. ")"
    end
    return "Unexpected API response (HTTP " .. code .. ")"
end

local function safeRequest(method, path, payload)
    local ok, code, data = pcall(bridge.request, method, path, payload)
    if not ok then return 0, nil end
    return tonumber(code) or 0, data
end

local function refresh()
    if busy or closed or not card.Parent then return end
    busy = true
    requestSequence += 1
    local current = requestSequence
    refreshButton.Text = "..."

    local code, data = safeRequest("GET", "/v1/status")
    if closed or current ~= requestSequence or not card.Parent then return end
    busy = false
    refreshButton.Text = "Refresh"

    if code ~= 200 or type(data) ~= "table" then
        status(describeFailure(code, data), true)
        warn("[Brahma Communication] Status request returned HTTP " .. tostring(code)
            .. ": " .. tostring(type(data) == "table" and data.error or "No JSON error"))
        return
    end
    generalCount.Text = "General  -  " .. tostring(data.general_online or 0) .. " online"
    partyCount.Text = "Private Party  -  " .. tostring(data.party_online or 0) .. " online"
    status("Voice and screen sharing open in Companion", false)
end

local function createPairLink(channel)
    if busy or closed then return end
    busy = true
    requestSequence += 1
    local current = requestSequence
    pairButton.Text = "Generating..."
    task.spawn(function()
        -- One-use pairing requests are deliberately not automatically retried.
        local code, data = safeRequest("POST", "/v1/pair/create", {})
        if closed or current ~= requestSequence or not card.Parent then return end
        busy = false
        pairButton.Text = "Generate Pair Link"

        if code ~= 200 or type(data) ~= "table" or type(data.join_url) ~= "string" then
            status(describeFailure(code, data), true)
            warn("[Brahma Communication] Pair request returned HTTP " .. tostring(code)
                .. ": " .. tostring(type(data) == "table" and data.error or "No JSON error"))
            return
        end

        local url = data.join_url
        if channel == "general" or channel == "party" then
            url ..= "&channel=" .. channel
        end
        if copyText(url) then
            status("Pair link copied (valid for 2 minutes)", false)
        else
            status("Pair code: " .. tostring(data.code or "Unavailable"), false)
        end
    end)
end

connect(refreshButton.Activated, function() task.spawn(refresh) end)
connect(pairButton.Activated, function() createPairLink(nil) end)
connect(generalCount.Activated, function() createPairLink("general") end)
connect(partyCount.Activated, function() createPairLink("party") end)
connect(openButton.Activated, function()
    local url = bridge.url
    if copyText(url) then
        status("Companion URL copied", false)
    else
        status("Open browser: " .. tostring(url):sub(1, 75), false)
    end
end)
connect(profile:GetPropertyChangedSignal("Visible"), function()
    if profile.Visible then task.spawn(refresh) end
end)
connect(root.Destroying, function()
    closed = true
    for _, connection in ipairs(connections) do connection:Disconnect() end
    if card.Parent then card:Destroy() end
end)

if profile.Visible then task.spawn(refresh) end
print("[Brahma Communication] V2 diagnostics installed")
