/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include "Fact.h"

/// @brief A SettingsFact is Fact which holds a QSettings value.
class SettingsFact : public Fact
{
    Q_OBJECT
    
public:
    /// AQGC: move plain passwords / keys / tokens left by older builds into SecureStore (call once at start)
    static void moveSecretsToSecureStore(void);
    /// AQGC: empties every secret setting that exists in memory (its SecureStore entry goes with it), so a deleted
    /// password is not used or written back by a Fact that was already created (code review round 4 #15)
    static void clearSecrets(void);

    SettingsFact(QObject* parent = nullptr);
    SettingsFact(QString settingsGroup, FactMetaData* metaData, QObject* parent = nullptr);
    SettingsFact(const SettingsFact& other, QObject* parent = nullptr);

    const SettingsFact& operator=(const SettingsFact& other);

    Q_PROPERTY(bool visible MEMBER _visible CONSTANT)

    // Must be called before any references to fact
    void setVisible(bool visible) { _visible = visible; }

private slots:
    void _rawValueChanged(QVariant value);

private:
    QString _settingsGroup;
    bool    _visible;
};
