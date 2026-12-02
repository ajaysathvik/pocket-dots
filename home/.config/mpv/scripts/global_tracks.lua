-- Remembers the last chosen audio (aid) and subtitle (sid) tracks globally
-- in a single state file and applies them to every file mpv opens next.

local mp = require("mp")
local utils = require("mp.utils")

local function get_state_path()
    local expanded = mp.command_native({"expand-path", "~~state/"})
    if expanded and expanded:match("^/") then
        return utils.join_path(expanded, "global_tracks.conf")
    end
    local xdg_state = os.getenv("XDG_STATE_HOME")
    local base = (xdg_state and xdg_state ~= "") and xdg_state or (os.getenv("HOME") .. "/.local/state")
    return utils.join_path(utils.join_path(base, "mpv"), "global_tracks.conf")
end

local state_path = get_state_path()
local ready = false
local ready_timer = nil
local state = { aid = nil, sid = nil }

local function ensure_parent_dir(filepath)
    local dir = utils.split_path(filepath)
    if dir and dir ~= "" then
        mp.command_native({
            name = "subprocess",
            args = {"mkdir", "-p", dir},
            playback_only = false,
            capture_stdout = true,
            capture_stderr = true,
        })
    end
end

local function load_state()
    local f = io.open(state_path, "r")
    if not f then
        return {}
    end
    local loaded = {}
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_-]+)%s*=%s*(.-)%s*$")
        if k == "aid" or k == "sid" then
            if v == "no" then
                loaded[k] = "no"
            else
                local n = tonumber(v)
                if n then
                    loaded[k] = n
                end
            end
        end
    end
    f:close()
    return loaded
end

local function save_state()
    ensure_parent_dir(state_path)
    local f, err = io.open(state_path, "w")
    if not f then
        mp.msg.warn("global_tracks: failed to write " .. state_path .. ": " .. tostring(err))
        return
    end
    if state.aid ~= nil then
        f:write("aid=" .. tostring(state.aid) .. "\n")
    end
    if state.sid ~= nil then
        f:write("sid=" .. tostring(state.sid) .. "\n")
    end
    f:close()
end

local function has_track(track_list, track_type, track_id)
    if not track_list then
        return false
    end
    for _, t in ipairs(track_list) do
        if t.type == track_type and t.id == track_id then
            return true
        end
    end
    return false
end

local function normalize_track_val(val)
    if val == false or val == "no" then
        return "no"
    end
    if type(val) == "number" then
        return val
    end
    return nil
end

local function apply_saved_tracks()
    if ready_timer then
        ready_timer:kill()
        ready_timer = nil
    end
    ready = false
    state = load_state()
    local track_list = mp.get_property_native("track-list")

    if state.aid == "no" then
        mp.set_property("aid", "no")
    elseif type(state.aid) == "number" and has_track(track_list, "audio", state.aid) then
        mp.set_property_number("aid", state.aid)
    end

    if state.sid == "no" then
        mp.set_property("sid", "no")
    elseif type(state.sid) == "number" and has_track(track_list, "sub", state.sid) then
        mp.set_property_number("sid", state.sid)
    end

    -- Wait for queued initial property notifications to flush before tracking user changes.
    ready_timer = mp.add_timeout(0.05, function()
        ready_timer = nil
        ready = true
    end)
end

local function on_track_change(prop, val)
    if not ready then
        return
    end
    local normalized = normalize_track_val(val)
    if normalized ~= nil and state[prop] ~= normalized then
        state[prop] = normalized
        save_state()
    end
end

mp.register_event("start-file", function()
    if ready_timer then
        ready_timer:kill()
        ready_timer = nil
    end
    ready = false
end)

mp.register_event("file-loaded", apply_saved_tracks)

mp.observe_property("aid", "native", on_track_change)
mp.observe_property("sid", "native", on_track_change)
