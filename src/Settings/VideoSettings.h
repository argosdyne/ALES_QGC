/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#ifndef VideoSettings_H
#define VideoSettings_H

#include "SettingsGroup.h"

class VideoSettings : public SettingsGroup
{
    Q_OBJECT

public:
    VideoSettings(QObject* parent = nullptr);
    DEFINE_SETTING_NAME_GROUP()

    DEFINE_SETTINGFACT(videoSource)
    DEFINE_SETTINGFACT(udpPort)
    DEFINE_SETTINGFACT(tcpUrl)
    DEFINE_SETTINGFACT(rtspUrl)
    DEFINE_SETTINGFACT(aspectRatio)
    DEFINE_SETTINGFACT(videoFit)
    DEFINE_SETTINGFACT(gridLines)
    DEFINE_SETTINGFACT(showRecControl)
    DEFINE_SETTINGFACT(recordingFormat)
    DEFINE_SETTINGFACT(maxVideoSize)
    DEFINE_SETTINGFACT(enableStorageLimit)
    DEFINE_SETTINGFACT(rtspTimeout)
    DEFINE_SETTINGFACT(streamEnabled)
    DEFINE_SETTINGFACT(disableWhenDisarmed)
    DEFINE_SETTINGFACT(lowLatencyMode)
    DEFINE_SETTINGFACT(forceVideoDecoder)
    DEFINE_SETTINGFACT(fpvUrl)
    DEFINE_SETTINGFACT(disableFPVVideo)
    DEFINE_SETTINGFACT(rtspUser)                // camera sign-in (secure store), code review round 3 #15
    DEFINE_SETTINGFACT(rtspPassword)
    DEFINE_SETTINGFACT(fpvUser)
    DEFINE_SETTINGFACT(fpvPassword)
    DEFINE_SETTINGFACT(rtspSignInHost)          // the host the sign-in was entered for (code review 8 #14)
    DEFINE_SETTINGFACT(fpvSignInHost)

    /// Moves "user:password@" out of a stream address into the sign-in settings (secure store) and keeps the
    /// address without it. Done at start and whenever the RTSP / FPV address changes.
    void moveUrlCredentials(Fact* url, Fact* user, Fact* password);

    /// Sets the RTSP or FPV address from what the user typed: a "user:password@" goes to the sign-in settings first,
    /// so the settings file and the logs never get an address with it (code review round 4 #14).
    Q_INVOKABLE void setStreamAddress(Fact* url, const QString& text);
    /// The address without "user:password@" (for addresses that come from elsewhere, e.g. a camera, and for logs).
    static QString withoutUserInfo(const QString& address);
    /// The sign-in belongs to the host of the address shown when it was entered (or typed with it). An address a
    /// camera reports later never takes it along (code review 8 #14).
    void bindSignInHost(Fact* url, Fact* user, Fact* password, Fact* host);

    enum VideoDecoderOptions {
        ForceVideoDecoderDefault = 0,
        ForceVideoDecoderSoftware,
        ForceVideoDecoderNVIDIA,
        ForceVideoDecoderVAAPI,
        ForceVideoDecoderDirectX3D,
        ForceVideoDecoderVideoToolbox,
    };
    Q_ENUM(VideoDecoderOptions)

    Q_PROPERTY(bool     streamConfigured        READ streamConfigured       NOTIFY streamConfiguredChanged)
    Q_PROPERTY(QString  rtspVideoSource         READ rtspVideoSource        CONSTANT)
    Q_PROPERTY(QString  udp264VideoSource       READ udp264VideoSource      CONSTANT)
    Q_PROPERTY(QString  udp265VideoSource       READ udp265VideoSource      CONSTANT)
    Q_PROPERTY(QString  tcpVideoSource          READ tcpVideoSource         CONSTANT)
    Q_PROPERTY(QString  mpegtsVideoSource       READ mpegtsVideoSource      CONSTANT)
    Q_PROPERTY(QString  disabledVideoSource     READ disabledVideoSource    CONSTANT)
    Q_PROPERTY(bool     rtspUrlUserSet          READ rtspUrlUserSet         NOTIFY rtspUrlUserSetChanged)

    bool     streamConfigured       ();
    bool     rtspUrlUserSet         () const { return _rtspUrlUserSet; }
    QString  rtspVideoSource        () { return videoSourceRTSP; }
    QString  udp264VideoSource      () { return videoSourceUDPH264; }
    QString  udp265VideoSource      () { return videoSourceUDPH265; }
    QString  tcpVideoSource         () { return videoSourceTCP; }
    QString  mpegtsVideoSource      () { return videoSourceMPEGTS; }
    QString  disabledVideoSource    () { return videoDisabled; }

    Q_INVOKABLE void setRtspUrlUserSet(bool userSet);

    static const char* videoSourceNoVideo;
    static const char* videoDisabled;
    static const char* videoSourceUDPH264;
    static const char* videoSourceUDPH265;
    static const char* videoSourceRTSP;
    static const char* videoSourceTCP;
    static const char* videoSourceMPEGTS;
    static const char* videoSource3DRSolo;
    static const char* videoSourceParrotDiscovery;
    static const char* videoSourceYuneecMantisG;
    static const char* videoSourceHerelinkAirUnit;
    static const char* videoSourceHerelinkHotspot;

signals:
    void streamConfiguredChanged    (bool configured);
    void rtspUrlUserSetChanged      (bool userSet);

private slots:
    void _configChanged             (QVariant value);

private:
    void _setDefaults               ();

private:
    bool _noVideo = false;
    bool _rtspUrlUserSet = false;

};

#endif
