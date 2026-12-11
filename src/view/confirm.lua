-- "Are you sure?" for an action that cannot be undone: PrettyUI's confirm dialog, as Settings uses for Delete
-- everything, with Cancel and a red button named for the action. One question at a time.
local Confirm = {}

-- Tall enough for a body of five wrapped lines at the dialog's default width.
Confirm.HEIGHT = 180

local open   -- the dialog on screen, if any

function Confirm.Close()
    if open then pcall(open.Destroy, open) end
    open = nil
end

-- options: title, body, label (the red button), onConfirm, and parent (the component it opens in; the game area
-- when absent). Returns the dialog.
function Confirm.Ask(options)
    Confirm.Close()
    -- Required here: Window requires this file, so it cannot be required above.
    open = prettyui.Confirm.new(options.parent or require("view/window").Parent(), {
        categoryID = "auto",
        height = Confirm.HEIGHT,
        title = options.title,
        body = options.body,
        cancelLabel = "Cancel",
        confirmLabel = options.label,
        confirmVariant = "negative",
        onConfirm = options.onConfirm,
    })
    return open
end

return Confirm
