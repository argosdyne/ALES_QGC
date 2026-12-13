// AQGC Simple UI — the one toast line (SimpleRoot.showToast) shows its texts one after the other: a new text waits
// until the shown one has been up for minMs, nothing replaces a text the pilot has not had time to read (code review
// 2026-12-12 of backlog #36: an FC warning replaced a tether refusal; two FC warnings in a row showed only the second).
// Review 2026-12-13: an urgent text (a refused flight command, a propeller warning) must not wait behind FC warnings or
// be dropped in a burst: it goes ahead of every ordinary text, replaces a shown ordinary text at once and is never
// dropped. A queue item is { t: text, urgent: bool, key: string, requeued: bool } (key: the FC warning text, see
// SimpleRoot; requeued: an ordinary text an urgent one replaced before its turn ended, not dropped in a burst unless
// every waiting ordinary text is requeued: review 2026-12-13, 2nd run, #2).
.pragma library

var minMs = 3000        // a shown text stays at least this long when others wait
var fullMs = 6000       // ... and this long when none waits
var maxWaiting = 6      // a longer burst drops the oldest waiting ordinary text (FC warnings are also in the bell list)

function item(x) {
    return typeof x === "string" ? { t: x, urgent: false, key: "", requeued: false }
                                 : { t: x.t, urgent: !!x.urgent, key: x.key === undefined ? "" : x.key, requeued: !!x.requeued }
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
    return _trim(q, max)
}
// a long queue drops the oldest ordinary text that was not requeued (else the oldest ordinary one); urgent texts stay
function _trim(q, max) {
    var m = max === undefined ? maxWaiting : max
    while (q.length > m) {
        var first = _slot(q, true)          // first ordinary text = the oldest one
        if (first >= q.length) break        // only urgent texts wait: keep them all
        var j = first
        while (j < q.length && q[j].requeued) j++
        q.splice(j < q.length ? j : first, 1)
    }
    return q
}
// an ordinary text replaced by an urgent one before its turn ended gets the next ordinary turn
function requeue(queue, x, max) {
    var it = item(x)
    it.requeued = true
    var q = queue.filter(function (o) { return o.t !== it.t })
    q.splice(_slot(q, true), 0, it)
    return _trim(q, max)
}
// a text counts as read (FC warning repeat filter) only after a full turn on screen: shown since `since`, gone at `now`
function seen(since, now) {
    return now - since >= minMs
}
// read when the text leaves the line: its turn timer ended (the timer runs on the animation clock and may end a few ms
// before Date.now() says minMs passed: review 2026-12-13, 3rd run), or it had a full turn before an urgent text came
function readAtLeave(turnEnded, since, now) {
    return !!turnEnded || seen(since, now)
}
// an urgent text replaces the shown text at once unless that one is urgent too
function preempts(shownUrgent, x) {
    return item(x).urgent && !shownUrgent
}
// ms until the next waiting text may replace the shown one (shown since `since`, now `now`)
function waitMs(since, now) {
    return Math.max(1, minMs - (now - since))
}
