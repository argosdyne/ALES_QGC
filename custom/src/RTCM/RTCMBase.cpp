#include "RTCMBase.h"
#include "QGCLoggingCategory.h"

#include <QSettings>

QGC_LOGGING_CATEGORY(RTCMBaseLog, "RTCMBaseLog")

using namespace std;

/* Decimal Degrees to Degrees Minutes (ddmm.mmmmm) */
double deg2dms(double n)
{
    double decimal = fabs(n);
    return copysign((std::floor(decimal) * 100.0 + (decimal - std::floor(decimal)) * 60.0), n);
}

// The NTRIP and the serial port source both kept "port" (and the serial "baud") in the group RTCM: using one source
// overwrote the other's port (a serial port name such as COM4 read as NTRIP port 0). The serial source now has its own group RTCMSerial.
// Once: a port that is not a number is the serial port name: move it (and the baud) there (SITL check 2026-12-04).
static void aqgcMigrateSharedRtcmPort()
{
    static bool done = false;
    if (done) return;
    done = true;
    QSettings s;
    const QVariant port = s.value(QStringLiteral("RTCM/port"));
    bool numeric = false;
    port.toString().toInt(&numeric);
    if (port.isValid() && !numeric) {
        if (!s.contains(QStringLiteral("RTCMSerial/port"))) {
            s.setValue(QStringLiteral("RTCMSerial/port"), port);
        }
        s.remove(QStringLiteral("RTCM/port"));      // the NTRIP port falls back to its default
    }
    for (const char* key : {"baud", "sendMaxRTCMHz"}) {
        const QString from = QStringLiteral("RTCM/") + key;
        const QString to = QStringLiteral("RTCMSerial/") + key;
        if (s.contains(from) && !s.contains(to)) {
            s.setValue(to, s.value(from));
        }
    }
    s.remove(QStringLiteral("RTCM/baud"));
}

RTCMBase::RTCMBase(QString name, QObject* parent, const QString& settingsGroup)
    : SettingsGroup(name, settingsGroup, parent)
{
    aqgcMigrateSharedRtcmPort();   // before any fact of this group is read (facts are created on first use)
    _streamTimer.setSingleShot(false);
    _streamTimer.setInterval(2000);
    connect(&_streamTimer, &QTimer::timeout, this, &RTCMBase::streamTimeout);
    Fact* interval = sendMaxRTCMHz();
    connect(&_sendRTCMTimer, &QTimer::timeout, this, &RTCMBase::handle_send_rtcm_time_out);
    if(interval->rawValue().toInt() > 0) {
        _sendRTCMTimer.setInterval(interval->rawValue().toInt());
        _sendRTCMTimer.start();
    }
    connect(interval, &Fact::rawValueChanged, this, [&](QVariant value){
        _sendRTCMTimer.stop();
        if(value.toInt() > 0) {
            _sendRTCMTimer.setInterval(value.toInt());
            _sendRTCMTimer.start();
        }
    });
}

RTCMBase::~RTCMBase()
{
}

void RTCMBase::setStreaming(const bool& streaming)
{
    if(streaming) {
        _streamTimer.start();
    } else {
        _streamTimer.stop();
    }
    if(streaming == _streaming) return;
    _streaming = streaming;
    emit streamingChanged(_streaming);
}

void RTCMBase::handle_gps_raw_int_status(const mavlink_message_t &message)
{
    mavlink_gps_raw_int_t gps_raw_int;
    mavlink_msg_gps_raw_int_decode(&message, &gps_raw_int);
    char str[256] = {'\0'};

    char lat_uint, lon_uint;
    if(gps_raw_int.lat > 0)
        lat_uint = 'N';
    else {
        gps_raw_int.lat = -gps_raw_int.lat;
        lat_uint = 'S';
    }
    if(gps_raw_int.lon > 0)
        lon_uint = 'E';
    else {
        gps_raw_int.lon = -gps_raw_int.lon;
        lon_uint = 'W';
    }
    double gps_eph;
    if(gps_raw_int.eph == UINT16_MAX)
        gps_eph = 99.9;
    else gps_eph = gps_raw_int.eph / 100.0;
    double lat, lon;
    lat = deg2dms(gps_raw_int.lat * 1e-7);
    lon = deg2dms(gps_raw_int.lon * 1e-7);

    std::string time = QDateTime::fromMSecsSinceEpoch(gps_raw_int.time_usec / 1000, Qt::UTC).toString("hhmmss.zzz").toStdString();
    // Map MAVLink GPS fix type to NMEA GGA fix quality.
    // MAVLink: 5=float RTK, 6=fixed RTK. NMEA GGA uses 4=fixed RTK, 5=float RTK.
    int gga_fix_quality = 0;
    if (gps_raw_int.fix_type >= 2 && gps_raw_int.fix_type <= 3) {
        gga_fix_quality = 1;      // GPS fix (2D/3D)
    } else if (gps_raw_int.fix_type == 4) {
        gga_fix_quality = 2;      // DGPS
    } else if (gps_raw_int.fix_type == 5) {
        gga_fix_quality = 5;      // RTK float
    } else if (gps_raw_int.fix_type == 6) {
        gga_fix_quality = 4;      // RTK fixed
    } else if (gps_raw_int.fix_type >= 7) {
        gga_fix_quality = 1;      // Static/PPP -> valid fix fallback
    }

    snprintf(str, sizeof(str),
             "$GPGGA,%s,%09.04f,%c,%010.04f,%c,%d,%02d,%.1f,%.1f,M,0.0,M,5,0*",
             time.c_str(),
             lat,
             lat_uint,
             lon,
             lon_uint,
             gga_fix_quality,
             gps_raw_int.satellites_visible,
             gps_eph,
             gps_raw_int.alt / 1000.0);

    uint8_t result = static_cast<uint8_t>(str[1]);
    for(int i = 2; str[i] != '*'; i++)
    {
        result ^= static_cast<uint8_t>(str[i]);
    }

    char str_reslut[260] = {'\0'};

    snprintf(str_reslut, sizeof(str_reslut),
             "%s%02X",str,result);

    _gpggaFromVehicle = QString::fromStdString(str_reslut);
    //qInfo(RTCMBaseLog) << "gpggaFromVehicle: " << _gpggaFromVehicle;
    emit pgggaMessageChanged(_gpggaFromVehicle);
}

void RTCMBase::handle_send_rtcm_time_out()
{
    LockedQueue<rtcm_data_t>::Guard work_queue_guard(_work_queue);

    // One RTCM frame per tick. Fragments of that frame share a sequence and must
    // leave together or the flight controller cannot reassemble them.
    while (auto work = work_queue_guard.get_front()) {
        const bool endOfMessage = work->endOfMessage;
        send_rtcm_data(work);
        work_queue_guard.pop_front();
        if (endOfMessage) {
            break;
        }
    }
}

void RTCMBase::streamTimeout()
{
    qWarning(RTCMBaseLog) << "RTCM: no MAVLink GPS_RTCM_DATA sent for 2s — streaming flag cleared (vehicle RTK may drop if corrections stopped)";
    setStreaming(false);
}

void RTCMBase::send_rtcm_package(const char* buffer, unsigned length)
{
    if (buffer == nullptr || length == 0) {
        return;
    }

    // ArduPilot and PX4 reassemble GPS_RTCM_DATA only when every fragment of one
    // RTCM frame carries the same sequence. Mission Planner increments once per frame.
    const uint8_t messageSequence = sequence & 0x1F;
    sequence++;

    const unsigned fragmentCount = (length + 179) / 180;
    for (unsigned fragmentIndex = 0; fragmentIndex < fragmentCount; fragmentIndex++) {
        const unsigned offset = fragmentIndex * 180;
        const unsigned remaining = length - offset;
        const unsigned fragLen = remaining > 180 ? 180 : remaining;

        rtcm_data_t rtcm_data;
        memset(&rtcm_data, 0, sizeof(rtcm_data_t));
        rtcm_data.flags.flags_bit.fragmented = fragmentCount > 1 ? 1 : 0;
        rtcm_data.flags.flags_bit.id = fragmentIndex & 0x3;
        rtcm_data.flags.flags_bit.sequence = messageSequence;
        rtcm_data.len = static_cast<uint8_t>(fragLen);
        rtcm_data.endOfMessage = (fragmentIndex + 1) == fragmentCount;
        memcpy(rtcm_data.data, buffer + offset, fragLen);

        if (!_sendRTCMTimer.isActive()) {
            send_rtcm_data(std::make_shared<rtcm_data_t>(rtcm_data));
        } else {
            _work_queue.push_back(rtcm_data);
        }
    }
}

void RTCMBase::send_rtcm_data(std::shared_ptr<rtcm_data_t> work)
{
    setStreaming(true);

    mavlink_gps_rtcm_data_t mavlink_gps_rtcm_data;
    mavlink_gps_rtcm_data.flags = work->flags.data;
    mavlink_gps_rtcm_data.len = work->len;
    memcpy(mavlink_gps_rtcm_data.data, work->data, 180);

    emit rtcmChunkSent();
    emit sendMavlinkRTCM(mavlink_gps_rtcm_data);
}

DECLARE_SETTINGSFACT(RTCMBase, sendMaxRTCMHz)
