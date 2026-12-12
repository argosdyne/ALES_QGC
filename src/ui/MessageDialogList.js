// AQGC Simple UI: the app message dialogs (mainWindow.showMessageDialog) that are open, so an alert can close them
// (round 10 backlog item 5).
//
// A message dialog destroys itself when it closes (QGCPopupDialog destroyOnClose). The JS wrapper of a destroyed
// object stays truthy, so a `!!d` check kept it, and calling its close() threw a TypeError: the critical-alert handler
// then stopped before it brought the pilot to the fly screen (review 2026-12-12 high #1). A dialog counts as open only
// while its close() is still a function; every call is guarded, so one bad entry never stops the others.
.pragma library

// true while the dialog object still exists (not destroyed)
function isOpen(d) {
    try {
        return !!d && typeof d.close === "function"
    } catch (e) {
        return false
    }
}

// list with dlg added, destroyed ones dropped
function add(list, dlg) {
    return list.filter(isOpen).concat([dlg])
}

// list without dlg (called when a dialog closes)
function remove(list, dlg) {
    return list.filter(function(d) { return d !== dlg && isOpen(d) })
}

// closes every dialog of the list that still exists; never throws
function closeAll(list) {
    for (var i = 0; i < list.length; i++) {
        if (!isOpen(list[i])) continue
        try {
            list[i].close()
        } catch (e) {
            console.warn("MessageDialogList: close failed", e)
        }
    }
}
