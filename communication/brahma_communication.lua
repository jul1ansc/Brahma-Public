-- Brahma Communication V1: optional Profile module.
-- Runs inside an already authenticated Brahma session.
-- Does not capture media or activate the microphone in Roblox.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local bridge = BRH_CommunicationBridge
if not bridge and type(getgenv) == "function" then
    local ok, value = pcall(function() return getgenv().BRH_CommunicationBridge end)
    if ok then bridge = value end
end

if type(bridge) ~= "table" or type(bridge.request) ~= "function" then
    warn("[Brahma Communication] Main Brahma bridge is unavailable")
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
    warn("[Brahma Communication] ProfileContent was not found")
    return
end

local previous = scroll:FindFirstChild("BrahmaCommunicationCard")
if previous then previous:Destroy() end

local function make(className, props, parent)
    local object = Instance.new(className)
    for name, value in pairs(props) do object[name] = value end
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
    green = Color3.fromRGB(126, 219, 163),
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
    Size = UDim2.new(1, -2, 0, 194), LayoutOrder = 2,
    BackgroundColor3 = colors.background, BackgroundTransparency = 0.25,
    BorderSizePixel = 0, ZIndex = 72,
}, scroll)
round(card, 12)
make("UIStroke", {Color = Color3.fromRGB(184, 186, 194), Transparency = 0.74, Thickness = 1}, card)

local function label(name, text, x, y, width, height, size, color, bold)
    return make("TextLabel", {
        Name = name, Position = UDim2.fromOffset(x, y),
        Size = UDim2.new(width, -x - 10, 0, height),
        BackgroundTransparency = 1, Text = text,
        Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
        TextColor3 = color or colors.text, TextSize = size,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 73,
    }, card)
end

label("Title", "COMMUNICATION", 10, 8, 1, 18, 11, colors.text, true)
local state = label("State", "Connect to General or create a private Party", 10, 29, 1, 16, 9, colors.muted, false)
local function channelButton(name, caption, y)
    local control = make("TextButton", {
        Name = name, Position = UDim2.fromOffset(10, y),
        Size = UDim2.new(1, -20, 0, 25),
        BackgroundColor3 = colors.field, BackgroundTransparency = 0.13,
        BorderSizePixel = 0, Text = caption, TextColor3 = colors.text,
        Font = Enum.Font.GothamMedium, TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 74,
    }, card)
    round(control, 7)
    make("UIPadding", {PaddingLeft = UDim.new(0, 9)}, control)
    return control
end

local generalCount = channelButton("JoinGeneral", "◎ General  ·  -- online", 51)
local partyCount = channelButton("OpenPrivateParty", "♧ Private Party  ·  -- online", 81)

local function button(name, text, x, y, width)
    local item = make("TextButton", {
        Name = name, Position = UDim2.new(x, 5, 0, y), Size = UDim2.new(width, -10, 0, 28),
        BackgroundColor3 = colors.button, BackgroundTransparency = 0.12,
        BorderSizePixel = 0, Text = text, Font = Enum.Font.GothamBold,
        TextSize = 9, TextColor3 = colors.text, AutoButtonColor = true,
        ZIndex = 74,
    }, card)
    round(item, 8)
    return item
end

local openButton = button("OpenCompanion", "Open Companion", 0, 116, 0.55)
local refreshButton = button("RefreshCommunication", "Refresh", 0.55, 116, 0.45)
local pairButton = button("GeneratePairLink", "Generate Pair Link", 0, 150, 1)

local busy = false
local function status(message, isError)
    if not card.Parent then return end
    state.Text = message
    state.TextColor3 = isError and Color3.fromRGB(255, 155, 155) or colors.muted
end

local function copyText(value)
    if type(setclipboard) ~= "function" then return false end
    local ok = pcall(setclipboard, value)
    return ok
end

local function refresh()
    if busy or not card.Parent then return end
    busy = true
    refreshButton.Text = "..."
    local ok, httpCode, data = pcall(bridge.request, "GET", "/v1/status")
    busy = false
    if not card.Parent then return end
    refreshButton.Text = "Refresh"
    if not ok or httpCode ~= 200 or type(data) ~= "table" then
        status("Service not available; deploy Party Worker", true)
        return
    end
    generalCount.Text = "◎ General  ·  " .. tostring(data.general_online or 0) .. " online  >"
    partyCount.Text = "♧ Private Party  ·  " .. tostring(data.party_online or 0) .. " online  >"
    status("Voice and screen sharing open in Companion", false)
end

refreshButton.Activated:Connect(function() task.spawn(refresh) end)
openButton.Activated:Connect(function()
    local url = bridge.url
    if copyText(url) then
        status("Companion URL copied; open it in your browser", false)
    else
        status("Open browser: " .. tostring(url):sub(1, 46), false)
    end
end)

local function createPairLink(channel)
    if busy then return end
    busy = true
    pairButton.Text = "Generating..."
    task.spawn(function()
        local ok, httpCode, data = pcall(bridge.request, "POST", "/v1/pair/create", {})
        busy = false
        if not card.Parent then return end
        pairButton.Text = "Generate Pair Link"
        if not ok or httpCode ~= 200 or type(data) ~= "table" or type(data.join_url) ~= "string" then
            status("Pairing unavailable (HTTP " .. tostring(httpCode or 0) .. ")", true)
            return
        end
        local link = data.join_url
        if channel == "general" or channel == "party" then
            link = link .. "&channel=" .. channel
        end
        if copyText(link) then
            status("Pair link copied (valid for 2 minutes)", false)
        else
            status("Pair code: " .. tostring(data.code or "Unavailable"), false)
        end
    end)
end

pairButton.Activated:Connect(function() createPairLink(nil) end)
generalCount.Activated:Connect(function() createPairLink("general") end)
partyCount.Activated:Connect(function() createPairLink("party") end)

profile:GetPropertyChangedSignal("Visible"):Connect(function()
    if profile.Visible then task.spawn(refresh) end
end)
root.Destroying:Connect(function() if card.Parent then card:Destroy() end end)
if profile.Visible then task.spawn(refresh) end

print("[Brahma Communication] Profile module installed")
