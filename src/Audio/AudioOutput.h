/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include <QObject>
#include <QTimer>
#include <QThread>
#include <QStringList>
#include <QTextToSpeech>
#include <QTimer>
#include <QElapsedTimer>

#include "QGCToolbox.h"

class QGCApplication;

/// Text to Speech Interface
class AudioOutput : public QGCTool
{
    Q_OBJECT
public:
    AudioOutput(QGCApplication* app, QGCToolbox* toolbox);

    static bool     getMillisecondString    (const QString& string, QString& match, int& number);
    static QString  fixTextMessageForAudio  (const QString& string);

public slots:
    /// Convert string to speech output and say it
    void            say                     (const QString& text);

private slots:
    void            _stateChanged           (QTextToSpeech::State state);
    void            _retryEngine            ();

private:
    void            _createEngine           ();
    void            _queue                  (const QString& text);

protected:
    QTextToSpeech*  _tts;
    QStringList     _texts;

private:
    // AQGC (Tuleap #22893): on Android the speech service may not be bound yet when the app starts after a controller
    // boot; the engine then stays in BackendError and the app is silent until restarted. It is created again.
    QTimer          _retryTimer;
    QElapsedTimer   _lastCreate;
    int             _createCount = 0;
    static constexpr int kRetryIntervalMs  = 10000;
    static constexpr int kMinRecreateMs    = 5000;
    static constexpr int kMaxCreates       = 30;
};

