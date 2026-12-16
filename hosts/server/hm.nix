# coru's user config on the server -- the minimal desktop seen through wayvnc:
# the same core hotkeys as the desktop, the daily apps, and a waybar with tray.
# The desktop's shared modules/ set is not imported here (see default.nix).
{ pkgs, ... }:

let
  # On-demand display: neither the virtual output nor wayvnc exists while the
  # laptop workspace is closed. The desktop's Super+S runs laptop-wake over ssh
  # before starting the viewer and laptop-sleep after killing it. sshd stays on
  # permanently (it costs nothing); the session and apps keep running between
  # views, just with no monitor attached.
  laptopCommon = ''
    export XDG_RUNTIME_DIR=/run/user/1000
    sig_dir=$(find "$XDG_RUNTIME_DIR/hypr" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %f\n' | sort -nr | head -1 | cut -d' ' -f2)
    export HYPRLAND_INSTANCE_SIGNATURE="$sig_dir"
    for sock in "$XDG_RUNTIME_DIR"/wayland-[0-9]*; do
      if [ -S "$sock" ]; then
        wl_name=$(basename "$sock")
        export WAYLAND_DISPLAY="$wl_name"
        break
      fi
    done
  '';

  laptopWake = pkgs.writeShellApplication {
    name = "laptop-wake";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.wayvnc
      pkgs.iproute2
      pkgs.gawk
      pkgs.procps
      pkgs.gnugrep
      pkgs.coreutils
    ];
    text = ''
      ${laptopCommon}

      if ! hyprctl monitors 2>/dev/null | grep -q "Monitor LAPTOP-1"; then
        hyprctl output create headless LAPTOP-1 >/dev/null 2>&1 || true
      fi
      # Re-assert the output's settings in case it was created dynamically.
      hyprctl eval 'hl.monitor({ output = "LAPTOP-1", mode = "3440x1440@30", position = "0x0", scale = 1.25, reserved = { left = 54 } })' >/dev/null 2>&1 || true

      if ! pgrep -x wayvnc >/dev/null 2>&1; then
        addr=$(ip -4 -o addr show 2>/dev/null | awk '$2 != "lo" && $3 == "inet" {split($4, a, "/"); print a[1]; exit}')
        if [ -n "$addr" ]; then
          setsid wayvnc -o LAPTOP-1 --gpu --max-fps 30 --disable-resizing "$addr:5900" >/dev/null 2>&1 &
        fi
      fi

      # Wait for the listener so the desktop's viewer connects first try.
      i=0
      while [ "$i" -lt 50 ]; do
        if ss -ltn 2>/dev/null | grep -q ':5900 '; then break; fi
        sleep 0.1
        i=$((i + 1))
      done
    '';
  };

  laptopSleep = pkgs.writeShellApplication {
    name = "laptop-sleep";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.wayvnc
      pkgs.procps
      pkgs.gnugrep
      pkgs.coreutils
    ];
    text = ''
      ${laptopCommon}

      pkill -x wayvnc >/dev/null 2>&1 || true
      sleep 0.2
      hyprctl output remove LAPTOP-1 >/dev/null 2>&1 || true
    '';
  };
in
{
  imports = [ ../../modules/shell.nix ];

  home.username = "coru";
  home.homeDirectory = "/home/coru";
  home.stateVersion = "25.11";

  # The minimal desktop: terminal, file manager, browser, launcher, bar and the
  # clipboard/screenshot helpers the hotkeys use. Deliberately not the desktop's
  # full package set.
  home.packages = with pkgs; [
    kitty
    openmono # kitty's font (same as the desktop's kitty.conf)
    kdePackages.dolphin
    floorp-bin # repo overlay (flake.nix localOverlay)
    waybar
    fuzzel
    cliphist
    grim
    slurp
  ];

  home.file.".local/bin/laptop-wake".source = "${laptopWake}/bin/laptop-wake";
  home.file.".local/bin/laptop-sleep".source = "${laptopSleep}/bin/laptop-sleep";

  # No display: Hyprland's config is the headless output rule, the start hook
  # and the hotkeys. Hyprland 0.57 reads Lua (hyprland.lua), not hyprland.conf.
  xdg.configFile."hypr/hyprland.lua".text = ''
    require("modules.binds")

    -- The HD 630 composites Hyprland AND hardware-encodes the H.264 stream; the
    -- desktop's blur/shadow effects don't fit on it (blur is the expensive one).
    hl.config({
      decoration = {
        blur = { enabled = false },
        shadow = { enabled = false },
      },
    })

    -- The laptop's own panel is off: this is a headless box.
    hl.monitor({ output = "eDP-1", disabled = true })

    -- Match DP-1: 3440x1440 physical, the full native framebuffer TigerVNC
    -- draws 1:1 in its fullscreen window (desktop XWayland runs force_zero_scaling,
    -- so that window is a real 3440x1440-pixel surface; anything smaller is
    -- centred with black margins).
    -- Scale 1.25, not DP-1's 1.2: headless outputs only accept scales whose
    -- logical dimensions are whole pixels (3440/1.2 = 2866.67 is snapped to
    -- 1.25 = 2752x1152). UI is ~4% larger than the desktop's 2867x1200.
    -- Left margin 54 logical px: the desktop's ShellConf bar reserves 56 on
    -- DP-1 at scale 1.2 (67.2 physical px); the laptop's 3440-px framebuffer is
    -- shown 1:1 physical on the desktop, so 67.2 / 1.25 = 54 here. Keeps the
    -- laptop's content out from under the desktop shell's left bar.
    -- 30 Hz, matching wayvnc's --max-fps 30 cap: the compositor doesn't render
    -- 60 frames a second only for the encoder to drop half of them.
    hl.monitor({
      output   = "LAPTOP-1",
      mode     = "3440x1440@30",
      position = "0x0",
      scale    = 1.25,
      reserved = { left = 54 },
    })

    -- The same five workspaces as the desktop's DP-1 (HyprConf
    -- modules/workspaces.lua): horizontal scrolling tape, vertical slide,
    -- workspace 1 default.
    for i = 1, 5 do
      hl.workspace_rule({
        workspace = tostring(i),
        monitor = "LAPTOP-1",
        layout = "scrolling",
        layout_opts = { direction = "right" },
        animation = "slidevert",
        default = i == 1,
      })
    end

    hl.on("hyprland.start", function()
      hl.exec_cmd("waybar")
      hl.exec_cmd("wl-paste --watch cliphist store")
    end)

    -- Same fix as the desktop (HyprConf modules/rules.lua): kitty caches a
    -- maximized state and re-opens fullscreen forever (hyprwm/Hyprland#10442);
    -- pin its opening state instead.
    hl.window_rule({ match = { class = "kitty" }, fullscreen_state = "0 0" })
  '';

  # Core hotkeys copied from the desktop's HyprConf modules/binds.lua, minus the
  # shell-owned ones (launcher/overview/session) and Super+S -- the desktop's
  # `laptop` submap owns Super+S as the way out. Everything else the desktop
  # forwards lands here and does the same thing it does there.
  xdg.configFile."hypr/modules/binds.lua".text = ''
    local mainMod = "SUPER"

    -- Apps and pickers
    hl.bind(mainMod .. " + X", hl.dsp.exec_cmd("kitty"), { description = "Terminal" })
    hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("dolphin"), { description = "File manager" })
    hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("floorp"), { description = "Browser" })
    hl.bind(mainMod .. " + Space", hl.dsp.exec_cmd("fuzzel"), { description = "Launcher" })
    hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("cliphist list | fuzzel --dmenu | cliphist decode | wl-copy"), { description = "Clipboard history" })

    -- Screenshots (desktop routes these through shellconf; here grim + slurp)
    hl.bind("Print", hl.dsp.exec_cmd("grim - | wl-copy"), { description = "Screenshot" })
    hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd([[grim -g "$(slurp)" - | wl-copy]]), { description = "Screenshot region" })

    -- Window management
    hl.bind(mainMod .. " + C", hl.dsp.window.close(), { description = "Close window" })
    hl.bind(mainMod .. " + T", hl.dsp.window.float({ action = "toggle" }), { description = "Toggle floating" })
    hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ action = "toggle" }), { description = "Toggle fullscreen" })
    hl.bind(mainMod .. " + P", hl.dsp.window.pin(), { description = "Pin window" })
    hl.bind(mainMod .. " + SHIFT + P", hl.dsp.window.pseudo(), { description = "Toggle pseudotile" })
    hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), { description = "Toggle split" })

    local function toggle_workspace_floating()
        local active = hl.get_active_window()
        local workspace = hl.get_active_special_workspace() or hl.get_active_workspace()
        if not workspace then
            return
        end

        local action = active and active.floating and "disable" or "enable"
        for _, window in ipairs(hl.get_workspace_windows(workspace)) do
            hl.dispatch(hl.dsp.window.float({ window = window, action = action }))
        end
    end
    hl.bind(mainMod .. " + grave", toggle_workspace_floating, { description = "Float or tile whole workspace" })

    -- Focus, move, resize
    hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }))
    hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
    hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }))
    hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }))

    hl.bind(mainMod .. " + SHIFT + left", hl.dsp.window.move({ direction = "left" }))
    hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
    hl.bind(mainMod .. " + SHIFT + up", hl.dsp.window.move({ direction = "up" }))
    hl.bind(mainMod .. " + SHIFT + down", hl.dsp.window.move({ direction = "down" }))

    hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
    hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

    hl.bind(mainMod .. " + ALT + right", hl.dsp.layout("colresize +0.05"), { repeating = true })
    hl.bind(mainMod .. " + ALT + left", hl.dsp.layout("colresize -0.05"), { repeating = true })
    hl.bind(mainMod .. " + ALT + up", hl.dsp.window.resize({ x = 0, y = -40, relative = true }), { repeating = true })
    hl.bind(mainMod .. " + ALT + down", hl.dsp.window.resize({ x = 0, y = 40, relative = true }), { repeating = true })
    hl.bind(mainMod .. " + ALT + Space", hl.dsp.layout("colresize 0.5"))

    -- Workspaces -- the same five as the desktop's DP-1.
    for i = 1, 5 do
        hl.bind(mainMod .. " + " .. i, hl.dsp.focus({ workspace = i }))
        hl.bind(mainMod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i, follow = true }))
    end

    local numpad = { "KP_End", "KP_Down", "KP_Next", "KP_Left", "KP_Begin" }
    for i, key in ipairs(numpad) do
        hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
        hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i, follow = true }))
    end
  '';

  # Minimal bar: workspaces, focused window, tray icons, clock.
  xdg.configFile."waybar/config.jsonc".text = ''
    {
      "layer": "top",
      "position": "top",
      "height": 28,
      "spacing": 6,
      "modules-left": ["hyprland/workspaces"],
      "modules-center": ["hyprland/window"],
      "modules-right": ["tray", "clock"],
      "hyprland/workspaces": {
        "format": "{id}"
      },
      "hyprland/window": {
        "max-length": 60
      },
      "tray": {
        "icon-size": 16,
        "spacing": 4
      },
      "clock": {
        "format": "{:%H:%M}",
        "tooltip-format": "{:%A %d %B}"
      }
    }
  '';

  # The desktop's kitty theme/font, plus no close-confirmation prompt ("Are you
  # sure you want to close this OS Window? It is running: zsh").
  xdg.configFile."kitty/kitty.conf".text = ''
    font_family OpenMono Nerd
    background #1a1111
    foreground #f0dede
    selection_background #733335
    selection_foreground #ffdad9
    url_color #e5c18d
    cursor #ffb3b3
    cursor_text_color #561d20
    active_border_color #ffb3b3
    inactive_border_color #a08c8c

    color0 #3d3232
    color8 #a08c8c
    color1 #ffb4ab
    color9 #ffb4ab
    color2 #e5c18d
    color10 #e5c18d
    color3 #e6bdbc
    color11 #e6bdbc
    color4 #ffb3b3
    color12 #ffb3b3
    color5 #5d3f3f
    color13 #5d3f3f
    color6 #733335
    color14 #733335
    color7 #d7c1c1
    color15 #f0dede

    confirm_os_window_close 0
  '';

  xdg.configFile."waybar/style.css".text = ''
    * {
      font-family: "DejaVu Sans", sans-serif;
      font-size: 13px;
      min-height: 0;
    }

    window#waybar {
      background: rgba(18, 18, 20, 0.92);
      color: #d8d8d8;
    }

    #workspaces button {
      padding: 0 8px;
      color: #8a8a8a;
      background: transparent;
      border: none;
    }

    #workspaces button.active {
      color: #ffffff;
    }

    #window, #clock {
      padding: 0 8px;
    }
  '';
}
