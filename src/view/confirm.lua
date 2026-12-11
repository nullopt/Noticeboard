-- "Are you sure?" for an action that cannot be undone: PrettyUI's confirm dialog, as Settings uses for Delete
-- everything, with Cancel and a red button named for the action. One question at a time.
local Confirm = {}

-- Room for a body of five wrapped lines between the title bar and the buttons; PrettyUI's default height holds three.
Confirm.HEIGHT = 180

local open   -- the dialog on screen, if any

function Confirm.Close()
    if open then pcall(open.Destroy, open) end
    open = nil
end

-- options: title, body, label (the red button), onConfirm. Returns the dialog.
function Confirm.Ask(options)
    Confirm.Close()
    open = prettyui.Confirm.new(ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA), {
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
