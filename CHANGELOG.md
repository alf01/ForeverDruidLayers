# Changelog

## 1.0.17

- The LB and RB targeting prompts stay still while the groups under them animate or the targeting bars open and close. They still follow the spacing sliders.

## 1.0.16

- Icons no longer stick out slightly around their frames in the custom HUD.

## 1.0.15

- Fixed the class wheel button flashing on its stock spot while the wheel is used with **Side Separation**. A copy of the button is shown while the wheel is closed, in and out of combat.

## 1.0.14

- Fixed class wheels being put back in place on every frame when **Side Separation** is not zero. The game returns anchor offsets slightly rounded, and the addon compared them exactly.
- Resting button groups away from the active bar now take turns. Trigger, page and form changes are still handled on the first frame.
- Reduced the work done while trigger animations play.

## 1.0.13

- The custom HUD now redraws when something changes. One shared handler replaces a handler per button group, and idle groups use game events with a slow backup check.
- Added `/fdlperf`, which measures the addon for 10 seconds and prints the time spent by buttons, prompts, class wheels and events.

## 1.0.12

- Form buttons repaint as soon as a form or Prowl change is reported. Icons that arrive a few frames later are picked up on their first available frame.

## 1.0.11

- Settled HUD groups skip full visual updates between 50 ms checks. Button presses and trigger animations still respond frame by frame, including when a trigger is held.
- Reuse prompt anchors between checks and refresh prompts on modifier, combat and panel transitions.

## 1.0.10

- Batched cooldown notifications across the HUD. Buttons check usability and counts on relevant events, with a twice-per-second fallback. Form and page slot changes still update on the next frame.
- Reduced repeated slot validation and updates to trigger and targeting artwork at high frame rates.

## 1.0.9

- Reduced repeated HUD work at high frame rates. Idle buttons reuse their shadow and selection state. Press feedback and focus animations still update every frame.

## 1.0.8

- Added the custom controller HUD and its settings to all classes. Other classes use WoW's native action pages and stance slots.
- Added an account-wide **Druid Only** option, disabled by default.
- Added a warning in Settings when gamepad support or the Gamepad interface is disabled.
- Retained Druid form layouts, separate Prowl actions, and drag-and-drop editing with the game's pickup modifier.

## 1.0.7

- Made the addon's Settings category visible on all classes.

## 1.0.6

- Renamed the addon to **Druid Gamepad Layers** and kept the existing installation folder and character settings.

## 1.0.5

- Added a local chat and sound alert when WoW blocks an addon action in gamepad mode. The chat message names the addon reported by WoW and suggests `/reload` if controls stop responding.

## 1.0.4 and earlier

- Added illustrated settings, stock and split HUD layouts, spacing and focus controls, trigger prompts, and contextual interaction icons.
- Added Druid action sets for Cat Form, Bear Form, and Prowl, with independent caster assignments on the first two controller pages.
