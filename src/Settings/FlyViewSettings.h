/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include "SettingsGroup.h"

#include <QUrl>

class FlyViewSettings : public SettingsGroup
{
    Q_OBJECT
public:
    FlyViewSettings(QObject* parent = nullptr);

    DEFINE_SETTING_NAME_GROUP()

    DEFINE_SETTINGFACT(guidedMinimumAltitude)
    DEFINE_SETTINGFACT(guidedMaximumAltitude)
    DEFINE_SETTINGFACT(showLogReplayStatusBar)
    DEFINE_SETTINGFACT(alternateInstrumentPanel)
    DEFINE_SETTINGFACT(showAdditionalIndicatorsCompass)
    DEFINE_SETTINGFACT(lockNoseUpCompass)
    DEFINE_SETTINGFACT(maxGoToLocationDistance)
    DEFINE_SETTINGFACT(gotoAltitudeReference)
    DEFINE_SETTINGFACT(keepMapCenteredOnVehicle)
    DEFINE_SETTINGFACT(showSimpleCameraControl)
    DEFINE_SETTINGFACT(showObstacleDistanceOverlay)
    DEFINE_SETTINGFACT(updateHomePosition)
    DEFINE_SETTINGFACT(enableCustomActions)
    DEFINE_SETTINGFACT(customActionDefinitions)
    DEFINE_SETTINGFACT(alarmDistance)
    DEFINE_SETTINGFACT(dataType)
    DEFINE_SETTINGFACT(filePath)
    DEFINE_SETTINGFACT(onlinePath)
    DEFINE_SETTINGFACT(onlineLicenseKey)
    DEFINE_SETTINGFACT(enableAudioController)
    DEFINE_SETTINGFACT(enableOpticalFlowController)

    Q_INVOKABLE QString readTextFile(const QString& path);
    Q_INVOKABLE void setFilePathRawValue(QString filePath);
    Q_INVOKABLE void setOnlinePathRawValue(QString onlinePath);
    Q_INVOKABLE void setOnlineLicenseKeyRawValue(QString onlineLicenseKey);

    /// AQGC: true when this build carries the company Altitude Angel key (tagged CI builds only)
    Q_PROPERTY(bool builtInAltitudeAngelKey READ builtInAltitudeAngelKey CONSTANT)
    bool builtInAltitudeAngelKey() const;
    /// AQGC: key to send to Altitude Angel: the one the user entered (secure store), else the built-in one.
    /// Never log it or show it in the UI.
    QString altitudeAngelKey();
    /// AQGC (code review 9 #15): the key may be sent only to Altitude Angel over HTTPS
    /// (https, host altitudeangel.com or a sub-domain of it). Any other zone URL gets no key.
    static bool altitudeAngelUrlAllowed(const QUrl& url);
};
