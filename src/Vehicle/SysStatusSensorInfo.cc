/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "SysStatusSensorInfo.h"

#include <QDebug>

SysStatusSensorInfo::SysStatusSensorInfo(QObject* parent)
    : QObject(parent)
{

}

void SysStatusSensorInfo::update(const mavlink_sys_status_t& sysStatus, uint32_t presentImpliesEnabledMask)
{
    bool dirty = false;

    // Bits in presentImpliesEnabledMask are treated as enabled whenever they are present. Sensors
    // which are not present are unaffected (they are removed from the list below as before).
    const uint32_t enabledBits = sysStatus.onboard_control_sensors_enabled |
                                 (sysStatus.onboard_control_sensors_present & presentImpliesEnabledMask);

    // Walk the bits
    for (int bitPosition=0; bitPosition<32; bitPosition++) {
        MAV_SYS_STATUS_SENSOR sensorBitMask = static_cast<MAV_SYS_STATUS_SENSOR>(1 << bitPosition);
        if (sysStatus.onboard_control_sensors_present & sensorBitMask) {
            if (_sensorInfoMap.contains(sensorBitMask)) {
                SensorInfo_t& sensorInfo = _sensorInfoMap[sensorBitMask];

                bool newEnabled = enabledBits & sensorBitMask;
                if (sensorInfo.enabled != newEnabled) {
                    dirty = true;
                    sensorInfo.enabled = newEnabled;
                }

                bool newHealthy = sysStatus.onboard_control_sensors_health & sensorBitMask;
                if (sensorInfo.healthy != newHealthy) {
                    dirty = true;
                    sensorInfo.healthy = newHealthy;
                }
            } else {
                dirty = true;
                SensorInfo_t sensorInfo = { !!(enabledBits & sensorBitMask), !!(sysStatus.onboard_control_sensors_health & sensorBitMask) };
                _sensorInfoMap[sensorBitMask] = sensorInfo;
            }
        } else {
            if (_sensorInfoMap.contains(sensorBitMask)) {
                dirty = true;
                _sensorInfoMap.remove(sensorBitMask);
            }
        }
    }

    if (dirty) {
        emit sensorInfoChanged();
    }
}

QStringList SysStatusSensorInfo::sensorNames (void) const
{
    QStringList rgNames;

    // List ordering is unhealthy, healthy, disabled
    for (int i=0; i<_sensorInfoMap.keys().count(); i++) {
        const MAV_SYS_STATUS_SENSOR sensorBitMask   = _sensorInfoMap.keys()[i];
        const SensorInfo_t&         sensorInfo      = _sensorInfoMap[sensorBitMask];

        if (sensorInfo.enabled && !sensorInfo.healthy) {
            rgNames.append(QGCMAVLink::mavSysStatusSensorToString(sensorBitMask));
        }
    }
    for (int i=0; i<_sensorInfoMap.keys().count(); i++) {
        const MAV_SYS_STATUS_SENSOR sensorBitMask   = _sensorInfoMap.keys()[i];
        const SensorInfo_t&         sensorInfo      = _sensorInfoMap[sensorBitMask];

        if (sensorInfo.enabled && sensorInfo.healthy) {
            rgNames.append(QGCMAVLink::mavSysStatusSensorToString(sensorBitMask));
        }
    }
    for (int i=0; i<_sensorInfoMap.keys().count(); i++) {
        const MAV_SYS_STATUS_SENSOR sensorBitMask   = _sensorInfoMap.keys()[i];
        const SensorInfo_t&         sensorInfo      = _sensorInfoMap[sensorBitMask];

        if (!sensorInfo.enabled) {
            rgNames.append(QGCMAVLink::mavSysStatusSensorToString(sensorBitMask));
        }
    }

    return rgNames;
}

QStringList SysStatusSensorInfo::sensorStatus(void) const
{
    QStringList rgStatus;

    // List ordering is unhealthy, healthy, disabled
    for (int i=0; i<_sensorInfoMap.keys().count(); i++) {
        const MAV_SYS_STATUS_SENSOR sensorBitMask   = _sensorInfoMap.keys()[i];
        const SensorInfo_t&         sensorInfo      = _sensorInfoMap[sensorBitMask];

        if (sensorInfo.enabled && !sensorInfo.healthy) {
            rgStatus.append(tr("Error"));
        }
    }
    for (int i=0; i<_sensorInfoMap.keys().count(); i++) {
        const MAV_SYS_STATUS_SENSOR sensorBitMask   = _sensorInfoMap.keys()[i];
        const SensorInfo_t&         sensorInfo      = _sensorInfoMap[sensorBitMask];

        if (sensorInfo.enabled && sensorInfo.healthy) {
            rgStatus.append(tr("Normal"));
        }
    }
    for (int i=0; i<_sensorInfoMap.keys().count(); i++) {
        const MAV_SYS_STATUS_SENSOR sensorBitMask   = _sensorInfoMap.keys()[i];
        const SensorInfo_t&         sensorInfo      = _sensorInfoMap[sensorBitMask];

        if (!sensorInfo.enabled) {
            rgStatus.append(tr("Disabled"));
        }
    }

    return rgStatus;
}
