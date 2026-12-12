// AQGC Simple UI — the one toast line (SimpleRoot.showToast) shows its texts one after the other: a new text waits
// until the shown one has been up for minMs, nothing replaces a text the pilot has not had time to read (code review
// 2026-12-12 of backlog #36: an FC warning replaced a tether refusal; two FC warnings in a row showed only the second).
.pragma library

var minMs = 3000        // a shown text stays at least this long when others wait
var fullMs = 6000       // ... and this long when none waits
var maxWaiting = 6      // a longer burst drops the oldest waiting text (FC warnings are also in the bell list)

// queue after t was asked for while `shown` is on screen; the same text shown or waiting is not added again
function add(queue, shown, t, max) {
    if (t === "" || t === shown || queue.indexOf(t) >= 0) return queue
    var q = queue.concat([t])
    var m = max === undefined ? maxWaiting : max
    while (q.length > m) q.shift()
    return q
}
// ms until the next waiting text may replace the shown one (shown since `since`, now `now`)
function waitMs(since, now) {
    return Math.max(1, minMs - (now - since))
}
