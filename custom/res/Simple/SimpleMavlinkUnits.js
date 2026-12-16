/****************************************************************************
 * AQGC Simple UI — units of common MAVLink fields (MAVLink common.xml / ardupilotmega.xml "units"), for the S63
 * MAVLink Inspector values and the S88 chart (bug #41559, #41569). The inspector controller has no units, so the
 * usual messages are listed here; other fields show no unit.
 ****************************************************************************/
.pragma library

var _byMessage = {
    "ATTITUDE":              { roll: "rad", pitch: "rad", yaw: "rad", rollspeed: "rad/s", pitchspeed: "rad/s", yawspeed: "rad/s" },
    "ATTITUDE_QUATERNION":   { rollspeed: "rad/s", pitchspeed: "rad/s", yawspeed: "rad/s" },
    "GLOBAL_POSITION_INT":   { lat: "degE7", lon: "degE7", alt: "mm", relative_alt: "mm", vx: "cm/s", vy: "cm/s", vz: "cm/s", hdg: "cdeg" },
    "GPS_RAW_INT":           { lat: "degE7", lon: "degE7", alt: "mm", eph: "", epv: "", vel: "cm/s", cog: "cdeg", alt_ellipsoid: "mm",
                               h_acc: "mm", v_acc: "mm", vel_acc: "mm/s", hdg_acc: "degE5", yaw: "cdeg" },
    "GPS2_RAW":              { lat: "degE7", lon: "degE7", alt: "mm", vel: "cm/s", cog: "cdeg" },
    "LOCAL_POSITION_NED":    { x: "m", y: "m", z: "m", vx: "m/s", vy: "m/s", vz: "m/s" },
    "VFR_HUD":               { airspeed: "m/s", groundspeed: "m/s", heading: "deg", throttle: "%", alt: "m", climb: "m/s" },
    "SYS_STATUS":            { load: "d%", voltage_battery: "mV", current_battery: "cA", battery_remaining: "%", drop_rate_comm: "c%" },
    "BATTERY_STATUS":        { temperature: "cdegC", current_battery: "cA", current_consumed: "mAh", energy_consumed: "hJ",
                               battery_remaining: "%", time_remaining: "s" },
    "POWER_STATUS":          { Vcc: "mV", Vservo: "mV" },
    "RAW_IMU":               { xacc: "mG", yacc: "mG", zacc: "mG", xgyro: "mrad/s", ygyro: "mrad/s", zgyro: "mrad/s",
                               xmag: "mgauss", ymag: "mgauss", zmag: "mgauss", temperature: "cdegC" },
    "SCALED_IMU":            { xacc: "mG", yacc: "mG", zacc: "mG", xgyro: "mrad/s", ygyro: "mrad/s", zgyro: "mrad/s",
                               xmag: "mgauss", ymag: "mgauss", zmag: "mgauss", temperature: "cdegC" },
    "SCALED_IMU2":           { xacc: "mG", yacc: "mG", zacc: "mG", xgyro: "mrad/s", ygyro: "mrad/s", zgyro: "mrad/s",
                               xmag: "mgauss", ymag: "mgauss", zmag: "mgauss", temperature: "cdegC" },
    "SCALED_IMU3":           { xacc: "mG", yacc: "mG", zacc: "mG", xgyro: "mrad/s", ygyro: "mrad/s", zgyro: "mrad/s",
                               xmag: "mgauss", ymag: "mgauss", zmag: "mgauss", temperature: "cdegC" },
    "SCALED_PRESSURE":       { press_abs: "hPa", press_diff: "hPa", temperature: "cdegC", temperature_press_diff: "cdegC" },
    "SCALED_PRESSURE2":      { press_abs: "hPa", press_diff: "hPa", temperature: "cdegC" },
    "VIBRATION":             { vibration_x: "m/s²", vibration_y: "m/s²", vibration_z: "m/s²" },
    "NAV_CONTROLLER_OUTPUT": { nav_roll: "deg", nav_pitch: "deg", nav_bearing: "deg", target_bearing: "deg", wp_dist: "m",
                               alt_error: "m", aspd_error: "m/s", xtrack_error: "m" },
    "ALTITUDE":              { altitude_monotonic: "m", altitude_amsl: "m", altitude_local: "m", altitude_relative: "m",
                               altitude_terrain: "m", bottom_clearance: "m" },
    "HOME_POSITION":         { latitude: "degE7", longitude: "degE7", altitude: "mm", x: "m", y: "m", z: "m" },
    "TERRAIN_REPORT":        { lat: "degE7", lon: "degE7", terrain_height: "m", current_height: "m" },
    "WIND":                  { direction: "deg", speed: "m/s", speed_z: "m/s" },
    "RANGEFINDER":           { distance: "m", voltage: "V" },
    "DISTANCE_SENSOR":       { min_distance: "cm", max_distance: "cm", current_distance: "cm" },
    "AHRS":                  { omegaIx: "rad/s", omegaIy: "rad/s", omegaIz: "rad/s", error_rp: "", error_yaw: "" },
    "AHRS2":                 { roll: "rad", pitch: "rad", yaw: "rad", altitude: "m", lat: "degE7", lng: "degE7" },
    "MOUNT_STATUS":          { pointing_a: "cdeg", pointing_b: "cdeg", pointing_c: "cdeg" },
    "GIMBAL_DEVICE_ATTITUDE_STATUS": { angular_velocity_x: "rad/s", angular_velocity_y: "rad/s", angular_velocity_z: "rad/s" },
    "ESC_TELEMETRY_1_TO_4":  { temperature: "degC", voltage: "cV", current: "cA", totalcurrent: "mAh", rpm: "rpm" },
    "MEMINFO":               { brkval: "", freemem: "bytes" },
    // the inspector shows both SYSTEM_TIME fields as clock / date text, not numbers: no unit (PR #372 review)
    "SYSTEM_TIME":           { time_unix_usec: "", time_boot_ms: "" }
}

// RC / servo channel values are PWM microseconds
function _pwm(field) { return /^(chan\d+_raw|servo\d+_raw|chan\d+_scaled)$/.test(field) && !/scaled/.test(field) }

function unitOf(message, field) {
    var m = _byMessage[message]
    if (m && m.hasOwnProperty(field)) return m[field]
    if (field === "time_boot_ms") return "ms"
    if (field === "time_usec") return "us"
    if ((message === "RC_CHANNELS" || message === "RC_CHANNELS_RAW" || message === "SERVO_OUTPUT_RAW" || message === "RC_CHANNELS_OVERRIDE") && _pwm(field)) return "us"
    return ""
}

// "0.042 rad" (no unit: just the text). Only a plain number gets a unit: the inspector formats some fields
// as text (dates, clock times, flags), and "00:12:34 ms" would be wrong.
function withUnit(text, message, field) {
    var u = unitOf(message, field)
    var t = String(text).trim()
    return u === "" || t === "" || !isFinite(Number(t)) ? text : text + " " + u
}
