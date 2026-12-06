# Settings for Omarchy

A keyboard-driven settings panel for the Omarchy shell. It puts the switches
that are spread across menus and commands in one place, and it can switch the
whole desktop between a **tiling** setup and a **Mac / Windows-style** one with
a single key.

![Settings panel](preview.png)

Every change goes through Omarchy's own commands (`omarchy-dock`,
`omarchy-bar`, `omarchy-hyprland-*`, `omarchy-toggle-*`, …), the same ones the
Omarchy menu uses. The plugin copies none of Omarchy's internals, so it keeps
working as Omarchy updates.

## What it changes

| Section | Rows |
|---|---|
| Mode | Tiling ↔ Mac / Windows |
| Look | Animations, window gaps, floating titlebars¹, corners, window transparency, bar background |
| Desktop | Default layout (tiling, scrolling, floating), dock, touchpad gestures¹ |
| System | Night light, stay awake, do not disturb, power profile², battery limit² |
| More | Opens Omarchy's theme, background, and font pickers |

¹ Optional, see [Titlebars and gestures](#titlebars-and-gestures-optional).
² Shown only on machines that support it.

### Modes

| | Tiling | Mac / Windows |
|---|---|---|
| Layout | Tiling | Floating |
| Dock | Off | Always |
| Titlebars | Off | On |
| Touchpad gestures | Off | On |
| Window gaps | On | On |

A mode only touches those five settings. When you change one of them by hand,
the Mode row shows **Custom**. To make your current setup the new definition of
a mode:

```bash
~/.config/omarchy/plugins/io.github.vann06-2005.settings/settings.sh save-mode tiling
```

Saved modes live in `~/.config/omarchy/settings-panel/modes/`, outside the
plugin folder, so plugin updates keep them.

## Install

Requires Omarchy 4.6 or later. There are no other dependencies.

```bash
omarchy plugin add https://github.com/Vann06-2005/omarchy-settings-panel --enable
omarchy bar put io.github.vann06-2005.settings --section right
```

A gear icon appears on the bar. To open the panel with a shortcut, add this to
`~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + CTRL + G", "Settings", "omarchy-shell io.github.vann06-2005.settings toggle")
```

## Keys

| Key | Action |
|---|---|
| ↑ ↓ (or j k) | Move |
| ← → (or h l) | Change the value, or switch off/on |
| Enter | Toggle, or open a picker |
| Esc | Close |

The mouse works too: left click goes forward, right click goes back.

## Titlebars and gestures (optional)

Omarchy 4.6 has no command for floating-window titlebars or touchpad gestures
yet, so those two rows stay hidden until you opt in. The plugin never edits your
Hyprland config. To opt in:

1. Create `~/.config/hypr/classic.lua`:

   ```lua
   -- Flipped by the Settings panel. true = Omarchy default, false = off.
   settings_titlebars = true
   settings_gestures = true
   ```

2. In `~/.config/hypr/hyprland.lua`, add these lines **before**
   `require("default.hypr.omarchy")`:

   ```lua
   require("hypr.classic")
   omarchy_default_gestures = settings_gestures == true
   ```

3. Add these lines at the **end** of `hyprland.lua`, after
   `require("default.hypr.toggles")`:

   ```lua
   if settings_titlebars ~= true then
     o.window(".*", { ["hyprbars:no_bar"] = true })
     o.window({ tag = "omarchy-floating-workspace" }, { ["hyprbars:no_bar"] = false })
   end
   ```

The panel then switches those rows by editing the two lines in `classic.lua`
and reloading Hyprland. Titlebars stay on in the Super+L floating-workspace
mode.

## Remove

```bash
omarchy plugin remove io.github.vann06-2005.settings
rm -rf ~/.config/omarchy/settings-panel
```

If you opted in to titlebars and gestures, also delete
`~/.config/hypr/classic.lua` and the lines you added to `hyprland.lua`. Remove
the shortcut from `bindings.lua` if you added one. Settings you changed with the
panel stay as they are, and you can change them back from the Omarchy menu.

## License

MIT
