{ pkgs, ... }:

# WirePlumber only makes a device the output if you picked it by hand before
# ("default.configured.audio.sink"). Plugging something in never switches to
# it, and unplugging falls back through the list of outputs you *clicked*, so a
# device you never clicked (e.g. the FOX mic's headphone jack) loses to the
# speakers.
#
# This adds switch-on-connect: when a USB or Bluetooth audio device connects,
# its output becomes the configured default. That also pushes it onto
# WirePlumber's "previously selected" stack (~/.local/state/wireplumber/
# default-nodes), so unplugging it goes back to the previous output that is
# still connected:
#   speakers -> plug FOX -> FOX -> connect earbuds -> earbuds
#   disconnect earbuds -> FOX -> unplug FOX -> speakers
#
# Only the output (sink) is switched. The default mic is left alone, so
# connecting earbuds doesn't make their mic the default and drop them into
# low-quality headset mode on every call.
#
# Debug: journalctl --user -u wireplumber | grep switch-on-connect
{
  services.pipewire.wireplumber = {
    extraScripts."custom/switch-on-connect.lua" = ''
      log = Log.open_topic ("s-switch-on-connect")

      -- Devices already present when WirePlumber starts (login, or a restart of
      -- wireplumber) are not "newly connected": keep the remembered default.
      local ready = false
      Core.timeout_add (5000, function ()
        ready = true
        return false
      end)

      -- device object.id -> true for devices that connected after startup and
      -- whose output hasn't appeared yet. Only the device's first output node
      -- counts: a Bluetooth A2DP <-> headset profile switch recreates the node,
      -- and that must not steal the output back after you picked another one.
      local pending = {}

      local function is_external (props)
        return props ["media.class"] == "Audio/Device" and
            (props ["device.api"] == "bluez5" or props ["device.bus"] == "usb")
      end

      SimpleEventHook {
        name = "custom/switch-on-connect/device-added",
        interests = {
          EventInterest {
            Constraint { "event.type", "=", "device-added" },
          },
        },
        execute = function (event)
          local props = event:get_properties ()
          if ready and is_external (props) then
            log:info ("device connected: " .. tostring (props ["device.name"]))
            pending [props ["object.id"]] = true
          end
        end
      }:register ()

      SimpleEventHook {
        name = "custom/switch-on-connect/device-removed",
        interests = {
          EventInterest {
            Constraint { "event.type", "=", "device-removed" },
          },
        },
        execute = function (event)
          pending [event:get_properties () ["object.id"]] = nil
        end
      }:register ()

      SimpleEventHook {
        name = "custom/switch-on-connect/sink-added",
        interests = {
          EventInterest {
            Constraint { "event.type", "=", "session-item-added" },
            Constraint { "event.session-item.interface", "=", "linkable" },
            Constraint { "media.class", "=", "Audio/Sink" },
          },
        },
        execute = function (event)
          local node = event:get_subject ():get_associated_proxy ("node")
          local props = node and node.properties
          local dev = props and props ["device.id"]
          if not dev or not pending [dev] then
            return
          end
          pending [dev] = nil

          local om = event:get_source ():call ("get-object-manager", "metadata")
          local metadata = om:lookup { Constraint { "metadata.name", "=", "default" } }
          if not metadata then
            return
          end

          local name = props ["node.name"]
          log:info ("switching default output to " .. name)
          metadata:set (0, "default.configured.audio.sink", "Spa:String:JSON",
              Json.Object { ["name"] = name }:to_string ())
        end
      }:register ()
    '';

    # Hand-written instead of `extraConfig`: that one is serialized as JSON, and
    # WirePlumber keeps the quotes in `requires = ["x"]` entries ('"x"'), so the
    # component never resolves and wireplumber refuses to start. No `requires`
    # needed anyway: the script looks up the "default" metadata lazily.
    configPackages = [
      (pkgs.writeTextDir "share/wireplumber/wireplumber.conf.d/90-switch-on-connect.conf" ''
        wireplumber.components = [
          { name = custom/switch-on-connect.lua, type = script/lua, provides = custom.switch-on-connect }
        ]
        wireplumber.profiles = { main = { custom.switch-on-connect = required } }
      '')
    ];
  };
}
