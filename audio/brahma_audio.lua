-- Brahma 7.3 Audio Pack Installer
-- Install audio only after an explicit user request from Brahma.
-- This script does not contact the license Worker or access user tokens.
local Installer = {
    id = "brahma-audio-pack-v73",
    version = "7.3",
}

-- The names match GitHub and are preserved in the executor cache.
local AUDIO = {
    "teleport-bring.mp3",
    "flashbang.mp3",
    "drunk.mp3",
    "lgbt.mp3",
}
local MIN_AUDIO_BYTES = 1024
local MAX_AUDIO_BYTES = 20 * 1024 * 1024

local function cachePath(filename, folder)
    return folder and ("BrahmaAudio/v73/" .. filename) or
        ("brahma_audio_v73_" .. filename)
end

local function fileExists(path)
    if type(isfile) == "function" then
        local ok, found = pcall(isfile, path)
        if ok then return found == true end
    end
    if type(readfile) == "function" then
        local ok, data = pcall(readfile, path)
        return ok and type(data) == "string"
    end
    return false
end

local function ensureFolder()
    if type(makefolder) ~= "function" then return false end
    for _, folder in ipairs({"BrahmaAudio", "BrahmaAudio/v73"}) do
        local exists = false
        if type(isfolder) == "function" then
            local ok, result = pcall(isfolder, folder)
            exists = ok and result == true
        end
        if not exists then pcall(makefolder, folder) end
    end
    local probe = "BrahmaAudio/v73/.write_test"
    local ok = pcall(writefile, probe, "ok")
    if ok and type(delfile) == "function" then pcall(delfile, probe) end
    return ok
end

local function hasMP3Header(body)
    if type(body) ~= "string" or #body < MIN_AUDIO_BYTES or #body > MAX_AUDIO_BYTES then
        return false
    end
    if body:sub(1, 3) == "ID3" then return true end
    return body:byte(1) == 255 and bit32.band(body:byte(2), 224) == 224
end

function Installer.install(options)
    if type(options) ~= "table" then return false, "Installer options missing." end
    local requestFn = options.request
    local baseUrl = options.baseUrl
    local report = type(options.progress) == "function" and options.progress or function() end
    if type(writefile) ~= "function" or type(requestFn) ~= "function" then
        return false, "Executor requires HTTP request and writefile."
    end
    if type(baseUrl) ~= "string" or not baseUrl:match(
        "^https://raw%.githubusercontent%.com/[%w_%-]+/[%w_.%-]+/[%w_./%-]+$") then
        return false, "Invalid GitHub raw directory."
    end
    if baseUrl:sub(-1) ~= "/" then baseUrl = baseUrl .. "/" end
    local folder = ensureFolder()
    local installed = 0
    for _, filename in ipairs(AUDIO) do
        local target = cachePath(filename, folder)
        local skip = false
        if not options.force and fileExists(target) and type(readfile) == "function" then
            local ok, existing = pcall(readfile, target)
            skip = ok and hasMP3Header(existing)
        end
        if not skip then
            report("Downloading " .. filename .. "...")
            local ok, result = pcall(requestFn, {
                Url = baseUrl .. "audio/" .. filename,
                Method = "GET",
                Headers = {Accept = "audio/mpeg"},
            })
            if not ok or type(result) ~= "table" then
                return false, "Download failed for " .. filename .. "."
            end
            local code = tonumber(result.StatusCode or result.Status or result.status_code)
            local body = result.Body
            if code ~= 200 or type(body) ~= "string" then
                return false, "Audio request HTTP " .. tostring(code) .. " for " .. filename .. "."
            end
            if not hasMP3Header(body) then
                return false, "Invalid audio data for " .. filename .. "."
            end
            local saved, saveError = pcall(writefile, target, body)
            if not saved then
                return false, "Cannot save " .. filename .. ": " .. tostring(saveError)
            end
            if type(readfile) == "function" then
                local verified, actual = pcall(readfile, target)
                if not verified or not hasMP3Header(actual) or #actual ~= #body then
                    return false, "Saved audio verification failed for " .. filename .. "."
                end
            end
        end
        installed += 1
        report("Audio files ready: " .. tostring(installed) .. "/4")
    end
    local manifestPath = folder and "BrahmaAudio/v73/installed.txt" or "brahma_audio_v73_installed.txt"
    pcall(writefile, manifestPath, Installer.id .. ":" .. Installer.version)
    return true, "Audio pack saved in executor storage (4/4)."
end

return Installer
