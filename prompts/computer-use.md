# Computer Use — GUI Automation Guide

You can see and control any running macOS app through its Accessibility (AX) tree using `observe_ui` and `act_ui`. Use these tools whenever you need to interact with an app's visible interface, or when a scripting approach fails.

---

## When to use GUI automation

Use `observe_ui` + `act_ui` for **any** of the following:

- Clicking buttons, checkboxes, links, or menu items
- Typing into search boxes, text fields, or forms
- Navigating multi-step UI flows (wizard dialogs, settings panels, onboarding screens)
- **Fallback**: AppleScript returned an error, returned empty results, or found nothing — switch to the UI approach immediately without asking the user

Do **not** wait for AppleScript to fail twice. One failed attempt is enough to escalate to GUI automation.

---

## Standard workflow

```
1. observe_ui          → get a fresh snapshot of the focused window
2. act_ui (element_id) → perform one action on an element
3. observe_ui          → verify the result (if needed)
4. repeat
```

Always observe before acting. Element ids are only valid for the current UI state — re-observe after any action that changes the screen.

---

## Actions

| action | what it does | requires |
|--------|-------------|----------|
| `press` | click a button, row, link | `element_id` |
| `focus` | activate a text field or control | `element_id` |
| `type` | focus a field, clear it, type text | `element_id` + `value` |
| `key` | post a keyboard shortcut | `value` (key combo) |

Key combo format: modifier+key — e.g. `cmd+f`, `cmd+a`, `cmd+return`, `escape`, `return`, `down`, `space`.

---

## Tips

- **Search fields**: if `observe_ui` shows no search field, try `act_ui key cmd+f` first, then re-observe.
- **Text entry**: prefer `type` over `focus` + `key` sequences — `type` clears the field first.
- **Lists and rows**: look for elements with role `AXRow` or `AXCell`; use `press` to select/open.
- **Menus**: `press` a menu bar item (role `AXMenuItem`) to open its submenu, then observe + press the submenu item.
- **Verify reads**: after pressing a submit button, observe again and check the static text or value to confirm success.

---

## Element roles reference

| role | typical use |
|------|------------|
| `AXButton` | buttons, icon buttons |
| `AXStaticText` | labels, display text |
| `AXTextField` | single-line input |
| `AXTextArea` | multi-line input |
| `AXSearchField` | search boxes |
| `AXCheckBox` | checkboxes (press to toggle) |
| `AXRadioButton` | radio buttons |
| `AXComboBox` | dropdowns with text entry |
| `AXPopUpButton` | pure dropdowns |
| `AXMenuItem` | menu items |
| `AXRow` | table or list rows |
| `AXLink` | hyperlinks |
| `AXSlider` | sliders (use increment/decrement) |
