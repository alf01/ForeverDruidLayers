# Druid Gamepad Layers settings

Enable gamepad support and select the **Gamepad** interface in WoW Forever. Open **Options → AddOns → Druid Gamepad Layers**. If the gamepad interface is off, turn it on and enter `/reload` to activate the HUD.

**Druid Only** applies across your characters and is off by default. Turn it on to run the HUD and block alerts only on Druids. On another class, reload after changing this option to load or unload the HUD.

## HUD Layout

| Option | What it does |
| --- | --- |
| **Stock Layout (Custom HUD)** | Draws the custom HUD in the usual WoW positions. This is the default. |
| **Split Layout (Custom HUD)** | Groups the D-pad on the left and ABXY on the right. |
| **Blizzard HUD** | Uses WoW's own HUD. |

Both custom layouts have these controls. A value of `0` keeps the original layout or animation. Change them outside combat.

| Control | What it changes |
| --- | --- |
| **Side Separation** | Moves the left and right sides together or apart. Range `−240` to `+240`. |
| **Group Spread** | Moves the button groups toward or away from the center of each side. |
| **Horizontal / Vertical Balance** | Positive values add horizontal space and reduce vertical space. Negative values do the reverse. |
| **Active Group Growth** | Sets how much the active group grows while a trigger is held. At `−10`, the group stays at its resting size. |
| **Hide Trigger Prompts** | Hides the LT, RT, and LT + RT labels. Off by default. |

In the compact HUD, **Side Separation** and **Active Group Growth** still apply. Hover over an illustrated setting to preview its current value. A layout change asks for a reload. Choose **Cancel** to keep the previous layout.

## Druid Form Buttons

| Option | Buttons that change with form |
| --- | --- |
| **ABXY on RT, LT, and LT+RT** | ABXY with LT, with RT, and with both triggers. This is the default. |
| **Full RT + ABXY on LT** | D-pad and ABXY with RT, plus ABXY with LT. |
| **Full RT + ABXY on LT+RT** | D-pad and ABXY with RT, plus ABXY with both triggers. |
| **Default WoW form buttons** | WoW handles form changes using its own stance settings. |

**Separate Prowl Buttons** is on by default. It gives prowling cats their own twelve actions. Turn it off to use the regular Cat Form actions in Prowl. The saved Prowl actions are available again when you turn it back on.

The three custom form layouts share the same twelve actions for each form. Switching layouts moves those actions to the selected button groups. Other classes use WoW's regular action pages and stance slots.

## Assigning actions

1. Outside combat, enter the form you want to edit. Enter Prowl to edit its separate actions.
2. Use WoW's spellbook or action bar editor, hold the relevant trigger combination, and press A, B, X, or Y. You can also drag a spell or item onto a button with the mouse.
3. To pick up an action from a locked bar, hold WoW's configured action pickup modifier, usually Shift.

In the default form layout, the first two controller pages have independent assignments in caster form and Moonkin Form. Cat Form, Bear Form, and Prowl share their respective action sets across controller pages. The third page is still selectable. Some of its slots store the extra form actions, so editing those slots also edits the corresponding form bar.

On a new Druid, enter Cat Form and Bear Form outside combat so the addon can find their native bars. If chat prompts you to reload after finding both, enter `/reload` to finish setting up the two independent pages.

## Troubleshooting

- If WoW reports a blocked addon action in gamepad mode, the addon shows WoW's attribution in chat. If controls stop responding, use `/reload` when safe.
- If button groups jump to an unexpected position, `/fdlpos` reports their visible anchors.
- With custom form buttons enabled, the addon manages WoW's **Stance Bar Override** for that Druid's session. The **Default WoW form buttons** option uses WoW's own stance setting.
