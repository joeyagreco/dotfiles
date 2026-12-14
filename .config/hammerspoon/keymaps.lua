local key_remaps_path = os.getenv("HOME") .. "/.config/macos/key_remaps.json"

local function apply_key_remaps()
    local file = io.open(key_remaps_path, "r")
    if not file then
        hs.alert.show("key remaps file not found: " .. key_remaps_path)
        return
    end
    local key_remaps = file:read("*a")
    file:close()
    hs.task.new("/usr/bin/hidutil", nil, { "property", "--set", key_remaps }):start()
end

apply_key_remaps()

-- macos can drop the remaps when a keyboard is plugged in, so apply them again
-- this must be a global so it does not get garbage collected
keymaps_usb_watcher = hs.usb.watcher.new(function(event)
    if event.eventType == "added" then
        apply_key_remaps()
    end
end)
keymaps_usb_watcher:start()
