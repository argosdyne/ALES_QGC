// mainWindow.closeMessageDialogs() list (core src/ui/MessageDialogList.js), review 2026-12-12 high #1: a message
// dialog destroys itself when it closes (QGCPopupDialog destroyOnClose); the list kept its wrapper, and closing the
// list later threw a TypeError, so the critical-alert handler stopped before it brought the pilot to the fly screen.
import QtQuick 2.12
import QtTest 1.12
import "../../../src/ui/MessageDialogList.js" as MessageDialogList

Item {
    id: root

    // like QGCPopupDialog with destroyOnClose: close() ends with destroy()
    Component {
        id: dlgComp
        QtObject {
            property bool closedOnce: false
            signal closed()
            function close() { closedOnce = true; closed(); destroy() }
        }
    }

TestCase {
    name: "MessageDialogList"

    function test_close_after_one_was_dismissed() {
        var list = []
        var a = dlgComp.createObject(root)
        list = MessageDialogList.add(list, a)
        a.close()                                   // the pilot dismissed it: destroyed
        wait(50)
        var b = dlgComp.createObject(root)
        list = MessageDialogList.add(list, b)
        var c = dlgComp.createObject(root)
        list = MessageDialogList.add(list, c)
        var threw = ""
        try { MessageDialogList.closeAll(list) } catch (e) { threw = String(e) }
        compare(threw, "", "closing the list must not throw (it stopped the alert handler)")
    }
    function test_closes_every_open_dialog() {
        var b = dlgComp.createObject(root)
        var c = dlgComp.createObject(root)
        var seen = []
        b.closed.connect(function() { seen.push("b") })
        c.closed.connect(function() { seen.push("c") })
        var list = MessageDialogList.add(MessageDialogList.add([], b), c)
        var dead = dlgComp.createObject(root)
        list = list.concat([dead])
        dead.destroy()                              // destroyed without the list knowing
        wait(50)
        try { MessageDialogList.closeAll(list) } catch (e) { fail("threw: " + e) }
        compare(seen, ["b", "c"], "every live dialog closed, the dead one skipped")
    }
    function test_remove_on_close() {
        var a = dlgComp.createObject(root)
        var b = dlgComp.createObject(root)
        var list = MessageDialogList.add(MessageDialogList.add([], a), b)
        list = MessageDialogList.remove(list, a)    // MainRootWindow does this in the dialog's closed()
        compare(list.length, 1)
        verify(list[0] === b)
        a.destroy(); b.destroy()
    }
    function test_add_drops_destroyed() {
        var a = dlgComp.createObject(root)
        var list = MessageDialogList.add([], a)
        a.close(); wait(50)
        var b = dlgComp.createObject(root)
        list = MessageDialogList.add(list, b)
        compare(list.length, 1, "a destroyed dialog is not kept")
        b.destroy()
    }
}
}
