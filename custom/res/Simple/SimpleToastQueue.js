// AQGC Simple UI — the one toast line (SimpleRoot.showToast) shows its texts one after the other: a new text waits
// until the shown one has been up for minMs, nothing replaces a text the pilot has not had time to read (code review
// 2026-12-12 of backlog #36: an FC warning replaced a tether refusal; two FC warnings in a row showed only the second).
// Review 2026-12-13: an urgent text (a refused flight command, a propeller warning) must not wait behind FC warnings or
// be dropped in a burst: it goes ahead of every ordinary text, replaces a shown ordinary text at once and is never
// dropped. A queue item is { t: text, urgent: bool, key: string } (key: the FC warning text, see SimpleRoot).
.pragma library

var minMs = 3000        // a shown text stays at least this long when others wait
var fullMs = 6000       // ... and this long when none waits
var maxWaiting = 6      // a longer burst drops the oldest waiting ordinary text (FC warnings are also in the bell list)

function item(x) {
    return typeof x === "string" ? { t: x, urgent: false, key: "" }
                                 : { t: x.t, urgent: !!x.urgent, key: x.key === undefined ? "" : x.key }
}
// index where an item goes: urgent after the last urgent one, ordinary at the end
function _slot(q, urgent) {
    if (!urgent) return q.length
    var i = 0
    while (i < q.length && q[i].urgent) i++
    return i
}
// queue after x (text or item) was asked for while `shown` is on screen; the same text shown or waiting is not added
// again (a waiting ordinary text asked for as urgent moves to the urgent place)
function add(queue, shown, x, max) {
    var it = item(x)
    if (it.t === "" || it.t === shown) return queue
    var q = queue.slice()
    for (var i = 0; i < q.length; ++i) {
        if (q[i].t !== it.t) continue
        if (!it.urgent || q[i].urgent) return queue
        q.splice(i, 1)
        break
    }
    q.splice(_slot(q, it.urgent), 0, it)
    var m = max === undefined ? maxWaiting : max
    while (q.length > m) {
        var j = _slot(q, true)              // first ordinary text = the oldest one
        if (j >= q.length) break            // only urgent texts wait: keep them all
        q.splice(j, 1)
    }
    return q
}
// an ordinary text replaced by an urgent one before its turn ended gets the next ordinary turn
function requeue(queue, x) {
    var it = item(x)
    var q = queue.filter(function (o) { return o.t !== it.t })
    q.splice(_slot(q, true), 0, it)
    return q
}
// an urgent text replaces the shown text at once unless that one is urgent too
function preempts(shownUrgent, x) {
    return item(x).urgent && !shownUrgent
}
// ms until the next waiting text may replace the shown one (shown since `since`, now `now`)
function waitMs(since, now) {
    return Math.max(1, minMs - (now - since))
}
