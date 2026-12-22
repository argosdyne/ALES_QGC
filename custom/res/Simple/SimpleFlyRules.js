// AQGC Simple UI — which fly-screen sheet may stay open / be opened / be confirmed in the drone's present state
// (layer rule 1, 02 Flows D). One place for SimpleFlyOverlay._closeConfirmSheet(), openSheet() and the confirm
// handlers (round 10 backlog items 3 / 4: a sheet that stayed open sent its command after the state had changed).
// s = { lost, critical, landing, state, readyToTakeOff, showChangeAlt, showGotoLocation }
.pragma library

// sheets whose confirm sends a command to the drone: closed and refused while the link is lost (nothing can be sent;
// round 8 #5, round 10 item 4: the mode and fly-from-waypoint sheets were left out)
var commandSheets = ["takeoff", "mission", "rtl", "land", "gohere", "sethome", "altitude", "more", "mode", "waypoint"]
// closed by a critical alert (link lost in flight, low battery while returning). Not More: its Advanced
// emergency-stop hold must not be cancelled by a battery alert (round 10 item 4); not the mode sheet (Land is in it)
var criticalSheets = ["takeoff", "mission", "rtl", "land", "gohere", "sethome", "altitude"]

function _in(list, name) { return list.indexOf(name) !== -1 }

// true = the sheet `name` must close now
function closes(name, s) {
    if (!name) return false
    if (s.lost && _in(commandSheets, name)) return true
    if (s.critical && _in(criticalSheets, name)) return true
    // a landing drone (failsafe or pilot Land) is not turned into a return by a sheet left open (round 10 item 3)
    if (s.landing && name === "rtl") return true
    // Go here / change altitude only while flying (not returning, landing or on the ground), and only while the classic
    // rules allow them (a mission started from the RC or another GCS keeps the state "flying"; code review round 3 #11)
    if (s.state !== "flying" && (name === "gohere" || name === "altitude")) return true
    if (name === "altitude" && !s.showChangeAlt) return true
    if (name === "gohere" && !s.showGotoLocation) return true
    // Return home / Land only while up; Take off / Start mission only on the ground (payload test 2026-11-20 #58)
    if (s.state === "ground" && (name === "rtl" || name === "land")) return true
    if (s.state !== "ground" && (name === "takeoff" || name === "mission")) return true
    // a blocker that appears after the sheet opened (Remote ID, zone, tether power, battery ...; code review max 7)
    if (!s.readyToTakeOff && (name === "takeoff" || name === "mission")) return true
    return false
}

// "" = the sheet may be opened / its confirm sent; else a reason code ("lost", "landing")
function refusal(name, s) {
    if (s.lost && _in(commandSheets, name)) return "lost"
    if (s.landing && name === "rtl") return "landing"
    return ""
}

// Full-screen video hides the fly overlay with its banners (round 10 backlog item 6). A warning or danger banner that
// appears ends full screen; full screen is refused while a danger banner is shown. banners = [{ show, level }]
function bannerEndsFullScreen(level) { return level === "warn" || level === "danger" }
function fullScreenRefused(banners) {
    for (var i = 0; i < banners.length; i++)
        if (banners[i] && banners[i].show && banners[i].level === "danger") return true
    return false
}

// Fly-screen alert stack (Figma v1.2 §8-A, task 44648): of the banners shown (and not expired info rows), at most `max`
// are placed, danger → warn → ok → info, oldest first within a level. banners = [{ show, level, shownAt, expired }]
// Returns { placed: [...], hidden: [...] } (hidden = shown but not placed, in the same order; expired rows are in neither).
function alertRank(level) { return level === "danger" ? 0 : level === "warn" ? 1 : level === "ok" ? 2 : 3 }
function stackPick(banners, max) {
    var cand = []
    for (var i = 0; i < banners.length; i++) if (banners[i] && banners[i].show && !banners[i].expired) cand.push(banners[i])
    cand.sort(function(a, b) { return alertRank(a.level) - alertRank(b.level) || a.shownAt - b.shownAt })
    return { placed: cand.slice(0, max), hidden: cand.slice(max) }
}
