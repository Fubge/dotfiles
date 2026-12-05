-- A headset or headphones that show up (Bluetooth, USB dongle) become the
-- default output right away, like on Windows and macOS. WirePlumber alone only
-- picks the device that ranks highest in its history, and the built-in
-- speakers often rank above a headset that was used once.
-- Choosing the speakers again by hand (sound popup) still works as before; the
-- choice is stored in the same history.
-- Loaded by ~/.config/wireplumber/wireplumber.conf.d/52-headset-default.conf

log = Log.open_topic("s-dotfiles-headset")

-- Nodes that exist when WirePlumber starts (login) are not "new": the normal
-- history decides then
local ready = false
Core.timeout_add(5000, function()
  ready = true
  return false
end)

local metadata_om = ObjectManager {
  Interest { type = "metadata", Constraint { "metadata.name", "=", "default" } },
}
metadata_om:activate()

local function is_headset(props)
  local name = props["node.name"] or ""
  local bus = props["device.bus"] or ""
  return name:find("^bluez_output") ~= nil or bus == "usb" or bus == "bluetooth"
end

SimpleEventHook {
  name = "dotfiles/headset-default",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "node-added" },
      Constraint { "media.class", "=", "Audio/Sink" },
    },
  },
  execute = function(event)
    if not ready then
      return
    end
    local node = event:get_subject()
    local props = node.properties
    if not is_headset(props) then
      return
    end
    local metadata = metadata_om:lookup()
    if not metadata then
      return
    end
    local name = props["node.name"]
    log:info("new headset " .. name .. ": default output")
    metadata:set(0, "default.configured.audio.sink", "Spa:String:JSON",
      Json.Object { name = name }:to_string())
  end,
}:register()
