/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "VehicleLinkManager.h"
#include "Vehicle.h"
#include "QGCLoggingCategory.h"
#include "LinkManager.h"
#include "QGCApplication.h"
#include "UDPLink.h"
#include "QGCCorePlugin.h"
#include "QGCOptions.h"

QGC_LOGGING_CATEGORY(VehicleLinkManagerLog, "VehicleLinkManagerLog")

namespace {

QString _vehicleLinkLogName(LinkInterface* link)
{
    return link && link->linkConfiguration() ? link->linkConfiguration()->name() : QStringLiteral("<null>");
}

QString _vehicleLinkLogPtr(LinkInterface* link)
{
    return link ? QStringLiteral("0x%1").arg(reinterpret_cast<quintptr>(link), 0, 16) : QStringLiteral("0x0");
}

}

VehicleLinkManager::VehicleLinkManager(Vehicle* vehicle)
    : QObject   (vehicle)
    , _vehicle  (vehicle)
    , _linkMgr  (qgcApp()->toolbox()->linkManager())
{
    connect(this,                   &VehicleLinkManager::linkNamesChanged,  this, &VehicleLinkManager::linkStatusesChanged);
    connect(&_commLostCheckTimer,   &QTimer::timeout,                       this, &VehicleLinkManager::_commLostCheck);

    _commLostCheckTimer.setSingleShot(false);
    _commLostCheckTimer.setInterval(_commLostCheckTimeoutMSecs);
}

void VehicleLinkManager::mavlinkMessageReceived(LinkInterface* link, mavlink_message_t message)
{
    // Radio status messages come from Sik Radios directly. It doesn't indicate there is any life on the other end.
    if (message.msgid != MAVLINK_MSG_ID_RADIO_STATUS) {
        // Only the autopilot keeps a link alive: a camera with the vehicle's system id on its own link (e.g. an IP
        // camera) must not become the primary link or hide a lost flight controller link (Tuleap bug #28552).
        // Other components' messages still add the link (camera traffic) and are processed by the vehicle.
        const bool fromAutopilot = message.compid == _vehicle->compId();
        int linkIndex = _containsLinkIndex(link);
        if (linkIndex == -1) {
            _addLink(link, fromAutopilot);
            linkIndex = _containsLinkIndex(link);
            if (linkIndex != -1 && !fromAutopilot) {
                emit linkStatusesChanged();
            }
            qCWarning(VehicleLinkManagerLog) << "Vehicle accepted MAVLink message on new link"
                                             << "vehicleId" << _vehicle->id()
                                             << "msgid" << static_cast<int>(message.msgid)
                                             << "sysid" << static_cast<int>(message.sysid)
                                             << "compid" << static_cast<int>(message.compid)
                                             << "link" << _vehicleLinkLogName(link)
                                             << _vehicleLinkLogPtr(link)
                                             << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
        } else if (fromAutopilot) {
            LinkInfo_t& linkInfo = _rgLinkInfo[linkIndex];
            linkInfo.autopilotSeen = true;
            linkInfo.heartbeatElapsedTimer.restart();
            if (!linkInfo.commLost) {
                _totalCommLossElapsedTimer.invalidate();
            }
            if (_rgLinkInfo[linkIndex].commLost) {
                _commRegainedOnLink(link);
            }
        }

        if (_communicationLost && linkIndex != -1 && !_rgLinkInfo[linkIndex].commLost) {
            _communicationLost = false;
            _communicationLostElapsed.invalidate();
            _totalCommLossElapsedTimer.invalidate();
            qCWarning(VehicleLinkManagerLog) << "Total vehicle communication regained on active link"
                                             << _vehicleLinkLogName(link)
                                             << _vehicleLinkLogPtr(link)
                                             << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
            emit communicationLostChanged(false);
        }
    }
}

void VehicleLinkManager::_commRegainedOnLink(LinkInterface* link)
{
    QString commRegainedMessage;
    QString primarySwitchMessage;

    int linkIndex = _containsLinkIndex(link);
    if (linkIndex == -1) {
        return;
    }

    _rgLinkInfo[linkIndex].commLost = false;
    _totalCommLossElapsedTimer.invalidate();
    qCWarning(VehicleLinkManagerLog) << "Communication regained on link"
                                     << _vehicleLinkLogName(link)
                                     << _vehicleLinkLogPtr(link)
                                     << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());

    // Notify the user of communication regained
    bool isPrimaryLink = link == _primaryLink.lock().get();
    if (_rgLinkInfo.count() > 1) {
        commRegainedMessage = tr("%1Communication regained on %2 link").arg(_vehicle->_vehicleIdSpeech()).arg(isPrimaryLink ? tr("primary") : tr("secondary"));
    } else {
        commRegainedMessage = tr("%1Communication regained").arg(_vehicle->_vehicleIdSpeech());
    }

    // Try to switch to another link
    if (_updatePrimaryLink()) {
        QString primarySwitchMessage = tr("%1Switching communication to new primary link").arg(_vehicle->_vehicleIdSpeech());
    }

    if (!commRegainedMessage.isEmpty()) {
        _vehicle->_say(commRegainedMessage);
    }
    if (!primarySwitchMessage.isEmpty()) {
        _vehicle->_say(primarySwitchMessage);
        qgcApp()->showAppMessage(primarySwitchMessage);
    }

    emit linkStatusesChanged();

    // Check recovery from total communication loss
    if (_communicationLost) {
        bool activeCommunicationAvailable = false;
        for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
            if (!linkInfo.commLost) {
                activeCommunicationAvailable = true;
                break;
            }
        }
        if (activeCommunicationAvailable) {
            _communicationLost = false;
            _communicationLostElapsed.invalidate();
            _totalCommLossElapsedTimer.invalidate();
            qCWarning(VehicleLinkManagerLog) << "Total vehicle communication regained"
                                             << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
            emit communicationLostChanged(false);
        }
    }
}

void VehicleLinkManager::_commLostCheck(void)
{
    QString switchingPrimaryLinkMessage;

    if (!_communicationLostEnabled) {
        return;
    }

    bool linkStatusChange = false;
    for (LinkInfo_t& linkInfo: _rgLinkInfo) {
        if (!linkInfo.commLost && !linkInfo.link->linkConfiguration()->isHighLatency() && linkInfo.heartbeatElapsedTimer.elapsed() > _heartbeatMaxElpasedMSecs) {
            linkInfo.commLost = true;
            linkStatusChange = true;
            qCWarning(VehicleLinkManagerLog) << "Communication lost on link due to heartbeat timeout"
                                             << _vehicleLinkLogName(linkInfo.link.get())
                                             << _vehicleLinkLogPtr(linkInfo.link.get())
                                             << "elapsedMs" << linkInfo.heartbeatElapsedTimer.elapsed()
                                             << "thresholdMs" << _heartbeatMaxElpasedMSecs
                                             << "isPrimary" << (linkInfo.link.get() == _primaryLink.lock().get())
                                             << "autoDisconnect" << _autoDisconnect
                                             << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());

            // Notify the user of individual link communication loss
            bool isPrimaryLink = linkInfo.link.get() == _primaryLink.lock().get();
            if (_rgLinkInfo.count() > 1 && linkInfo.autopilotSeen) {
                QString msg = tr("%1Communication lost on %2 link.").arg(_vehicle->_vehicleIdSpeech()).arg(isPrimaryLink ? tr("primary") : tr("secondary"));
                _vehicle->_say(msg);
            }
        }
    }
    if (linkStatusChange) {
        emit linkStatusesChanged();
    }

    // Switch to better primary link if needed
    if (_updatePrimaryLink()) {
        QString msg = tr("%1Switching communication to secondary link.").arg(_vehicle->_vehicleIdSpeech());
        _vehicle->_say(msg);
        qgcApp()->showLinkMessage(msg);
    }

    // Check for total communication loss
    if (!_communicationLost) {
        bool totalCommunicationLoss = true;
        for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
            if (!linkInfo.commLost) {
                totalCommunicationLoss = false;
                break;
            }
        }
        if (totalCommunicationLoss) {
            // The handover grace is only for a second link that has carried the autopilot: a camera link with the
            // vehicle's system id (autopilotSeen = false) cannot take over, and counting it delayed "Communication
            // lost" by the full grace (code review max finding 15)
            int autopilotLinks = 0;
            for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
                if (linkInfo.autopilotSeen) {
                    autopilotLinks++;
                }
            }
            if (autopilotLinks > 1) {
                if (!_totalCommLossElapsedTimer.isValid()) {
                    _totalCommLossElapsedTimer.start();
                    qCWarning(VehicleLinkManagerLog) << "Total vehicle communication loss pending during multi-link handover"
                                                     << "graceMs" << _multiLinkTotalCommLossGraceMSecs
                                                     << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
                    return;
                }
                if (_totalCommLossElapsedTimer.elapsed() < _multiLinkTotalCommLossGraceMSecs) {
                    qCWarning(VehicleLinkManagerLog) << "Total vehicle communication loss still within multi-link handover grace"
                                                     << "elapsedMs" << _totalCommLossElapsedTimer.elapsed()
                                                     << "graceMs" << _multiLinkTotalCommLossGraceMSecs
                                                     << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
                    return;
                }
            }
            if (_autoDisconnect) {
                // There is only one link to the vehicle and we want to auto disconnect from it
                qCWarning(VehicleLinkManagerLog) << "Closing vehicle after total communication loss because autoDisconnect is enabled"
                                                 << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
                closeVehicle();
                return;
            }
            qCWarning(VehicleLinkManagerLog) << "Total vehicle communication lost"
                                             << "autoDisconnect" << _autoDisconnect
                                             << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
            _vehicle->_say(tr("%1Communication lost").arg(_vehicle->_vehicleIdSpeech()));

            _communicationLost = true;
            _communicationLostElapsed.start();
            emit communicationLostChanged(true);
        } else {
            _totalCommLossElapsedTimer.invalidate();
        }
    } else if (_communicationLostElapsed.isValid()) {
        // A drone lost on the ground (powered off, swapped) is closed after a while when the plugin says so, so that
        // the next drone connects like the first one: with one drone at a time a lost Vehicle that is never removed
        // refused every other drone, and its signing state hid one with the same id, until the app restarted (code
        // review 10 #22). Never one whose last known state is armed or flying, or more than 3 m above or below home (a
        // drone disarmed in the air by an emergency stop or a crash, also below a rooftop home: its last position stays
        // on the map; user 2026-12-11 / 2026-12-12; a drone landed 3 m lower than home is not closed either):
        // it keeps its Vehicle, its failsafe display and its link-lost warnings. The links stay connected (a manual
        // TCP / UDP link is not made again by itself; code review of #22).
        const int closeAfterMSecs = qgcApp()->toolbox()->corePlugin()->options()->closeLostVehicleMSecs();
        const double relAlt = _vehicle->altitudeRelative()->rawValue().toDouble();
        const bool high = !qIsNaN(relAlt) && qAbs(relAlt) > 3.0;
        if (closeAfterMSecs > 0 && _communicationLostElapsed.elapsed() >= closeAfterMSecs && !_vehicle->armed() && !_vehicle->flying() && !high) {
            qCWarning(VehicleLinkManagerLog) << "Closing vehicle lost on the ground" << _vehicle->id()
                                             << "elapsedMs" << _communicationLostElapsed.elapsed()
                                             << "allLinks:" << _logLinkSummary(_primaryLink.lock().get());
            _communicationLostElapsed.invalidate();
            closeVehicle(true);
        }
    }
}

int VehicleLinkManager::_containsLinkIndex(LinkInterface* link)
{
    for (int i=0; i<_rgLinkInfo.count(); i++) {
        if (_rgLinkInfo[i].link.get() == link) {
            return i;
        }
    }
    return -1;
}

void VehicleLinkManager::_addLink(LinkInterface* link, bool fromAutopilot)
{
    if (_containsLinkIndex(link) != -1) {
        qCWarning(VehicleLinkManagerLog) << "_addLink call with link which is already in the list";
        return;
    } else {
        SharedLinkInterfacePtr sharedLink = _linkMgr->sharedLinkInterfacePointerForLink(link);
        if (!sharedLink) {
            qCDebug(VehicleLinkManagerLog) << "_addLink stale link" << (void*)link;
            return;
        }
        qCDebug(VehicleLinkManagerLog) << "_addLink:" << link->linkConfiguration()->name() << QString("%1").arg((qulonglong)link, 0, 16);

        link->addVehicleReference();

        LinkInfo_t linkInfo;
        linkInfo.link = sharedLink;
        if (!link->linkConfiguration()->isHighLatency()) {
            linkInfo.heartbeatElapsedTimer.start();
        }
        if (!fromAutopilot) {
            // Marked before the primary link is chosen: a camera link heard first while the flight controller link is
            // lost must never become primary, or sticks and controller-button commands go to the camera only (code
            // review round 5, cut V05: the marking came after _updatePrimaryLink, which had already picked it)
            linkInfo.commLost       = true;
            linkInfo.autopilotSeen  = false;
        }
        _rgLinkInfo.append(linkInfo);

        _updatePrimaryLink();

        connect(link, &LinkInterface::disconnected, this, &VehicleLinkManager::_linkDisconnected);

        emit linkNamesChanged();

        if (_rgLinkInfo.count() == 1) {
            _commLostCheckTimer.start();
        }
    }
}

void VehicleLinkManager::_removeLink(LinkInterface* link, bool keepConnected)
{
    int linkIndex = _containsLinkIndex(link);

    if (linkIndex == -1) {
        qCWarning(VehicleLinkManagerLog) << "_removeLink call with link which is already in the list";
        return;
    } else {
        qCDebug(VehicleLinkManagerLog) << "_removeLink:" << QString("%1").arg((qulonglong)link, 0, 16);

        if (link == _primaryLink.lock().get()) {
            _primaryLink.reset();
            emit primaryLinkChanged();
        }

        disconnect(link, &LinkInterface::disconnected, this, &VehicleLinkManager::_linkDisconnected);
        link->removeVehicleReference(keepConnected);
        emit linkNamesChanged();
        _rgLinkInfo.removeAt(linkIndex); // Remove the link last since it may cause the link itself to be deleted

        if (_rgLinkInfo.count() == 0) {
            _commLostCheckTimer.stop();
        }
    }
}

void VehicleLinkManager::_linkDisconnected(void)
{
    qCDebug(VehicleLog) << "_linkDisconnected linkCount" << _rgLinkInfo.count();

    LinkInterface* link = qobject_cast<LinkInterface*>(sender());
    if (link) {
        _removeLink(link);
        _updatePrimaryLink();
        if (_rgLinkInfo.count() == 0) {
            qCDebug(VehicleLog) << "All links removed. Closing down Vehicle.";
            emit allLinksRemoved(_vehicle);
        }
    }
}

SharedLinkInterfacePtr VehicleLinkManager::_bestActivePrimaryLink(void)
{
#ifndef NO_SERIAL_LINK
    // Best choice is a USB connection
    for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
        if (!linkInfo.commLost) {
            SharedLinkInterfacePtr  link        = linkInfo.link;
            SerialLink*             serialLink  = qobject_cast<SerialLink*>(link.get());
            if (serialLink) {
                SharedLinkConfigurationPtr config = serialLink->linkConfiguration();
                if (config) {
                    SerialConfiguration* serialConfig = qobject_cast<SerialConfiguration*>(config.get());
                    if (serialConfig && serialConfig->usbDirect()) {
                        return link;
                    }
                }
            }
        }
    }
#endif

    // Next best is normal latency link
    for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
        if (!linkInfo.commLost) {
            SharedLinkInterfacePtr      link    = linkInfo.link;
            SharedLinkConfigurationPtr  config  = link->linkConfiguration();
            if (config && !config->isHighLatency()) {
                return link;
            }
        }
    }

    // Last possible choice is a high latency link
    SharedLinkInterfacePtr link = _primaryLink.lock();
    if (link && link->linkConfiguration()->isHighLatency()) {
        // Best choice continues to be the current high latency link
        return link;
    } else {
        // Pick any high latency link if one exists
        for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
            if (!linkInfo.commLost) {
                SharedLinkInterfacePtr      link    = linkInfo.link;
                SharedLinkConfigurationPtr  config  = link->linkConfiguration();
                if (config && config->isHighLatency()) {
                    return link;
                }
            }
        }
    }

    return {};
}

bool VehicleLinkManager::_updatePrimaryLink(void)
{
    SharedLinkInterfacePtr primaryLink = _primaryLink.lock();
    int linkIndex = _containsLinkIndex(primaryLink.get());
    if (linkIndex != -1 && !_rgLinkInfo[linkIndex].commLost && !primaryLink->linkConfiguration()->isHighLatency()) {
        // Current priority link is still valid
        return false;
    }

    SharedLinkInterfacePtr bestActivePrimaryLink = _bestActivePrimaryLink();

    if (linkIndex != -1 && !bestActivePrimaryLink) {
        // Nothing better available, leave things set to current primary link
        return false;
    } else {
        if (bestActivePrimaryLink != primaryLink) {
            if (primaryLink && primaryLink->linkConfiguration()->isHighLatency()) {
                _vehicle->sendMavCommand(MAV_COMP_ID_AUTOPILOT1,
                               MAV_CMD_CONTROL_HIGH_LATENCY,
                               true,
                               0); // Stop transmission on this link
            }

            _primaryLink = bestActivePrimaryLink;
            emit primaryLinkChanged();
            qCWarning(VehicleLinkManagerLog) << "Primary link changed"
                                             << "from" << _vehicleLinkLogName(primaryLink.get()) << _vehicleLinkLogPtr(primaryLink.get())
                                             << "to" << _vehicleLinkLogName(bestActivePrimaryLink.get()) << _vehicleLinkLogPtr(bestActivePrimaryLink.get())
                                             << "allLinks:" << _logLinkSummary(bestActivePrimaryLink.get());

            if (bestActivePrimaryLink && bestActivePrimaryLink->linkConfiguration()->isHighLatency()) {
                _vehicle->sendMavCommand(MAV_COMP_ID_AUTOPILOT1,
                               MAV_CMD_CONTROL_HIGH_LATENCY,
                               true,
                               1); // Start transmission on this link
            }
            return true;
        } else {
            return false;
        }
    }
}

void VehicleLinkManager::closeVehicle(bool keepLinks)
{
    // Vehicle is no longer communicating with us. Remove all link references

    QList<LinkInfo_t> rgLinkInfoCopy = _rgLinkInfo;
    for (const LinkInfo_t& linkInfo: rgLinkInfoCopy) {
        _removeLink(linkInfo.link.get(), keepLinks);
    }

    _rgLinkInfo.clear();

    emit allLinksRemoved(_vehicle);
}

void VehicleLinkManager::setCommunicationLostEnabled(bool communicationLostEnabled)
{
    if (_communicationLostEnabled != communicationLostEnabled) {
        _communicationLostEnabled = communicationLostEnabled;
        emit communicationLostEnabledChanged(communicationLostEnabled);
    }
}

bool VehicleLinkManager::containsLink(LinkInterface* link)
{
    return _containsLinkIndex(link) != -1;
}

QString VehicleLinkManager::_logLinkSummary(LinkInterface* primaryLink) const
{
    QStringList links;
    for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
        LinkInterface* link = linkInfo.link.get();
        links << QStringLiteral("%1(%2, elapsed=%3ms, commLost=%4%5)")
                     .arg(_vehicleLinkLogName(link))
                     .arg(_vehicleLinkLogPtr(link))
                     .arg(linkInfo.heartbeatElapsedTimer.isValid() ? linkInfo.heartbeatElapsedTimer.elapsed() : -1)
                     .arg(linkInfo.commLost)
                     .arg(link == primaryLink ? QStringLiteral(", primary") : QString());
    }
    return links.join(QStringLiteral("; "));
}

QString VehicleLinkManager::primaryLinkName() const
{
    if (!_primaryLink.expired()) {
        return _primaryLink.lock()->linkConfiguration()->name();
    }

    return QString();
}

WeakLinkInterfacePtr VehicleLinkManager::linkByUdpPort(quint16 localPort) const
{
    for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
        const SharedLinkInterfacePtr& link = linkInfo.link;
        if (!link || !link->linkConfiguration()
                || link->linkConfiguration()->type() != LinkConfiguration::TypeUdp) {
            continue;
        }

        UDPConfiguration* udpConfig = qobject_cast<UDPConfiguration*>(link->linkConfiguration().get());
        if (udpConfig && udpConfig->localPort() == localPort) {
            return link;
        }
    }

    return {};
}

void VehicleLinkManager::setPrimaryLinkByName(const QString& name)
{
    for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
        if (linkInfo.link->linkConfiguration()->name() == name) {
            _primaryLink = linkInfo.link;
            emit primaryLinkChanged();
        }
    }
}

QStringList VehicleLinkManager::linkNames(void) const
{
    QStringList rgNames;

    for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
        rgNames.append(linkInfo.link->linkConfiguration()->name());
    }

    return rgNames;
}

QStringList VehicleLinkManager::linkStatuses(void) const
{
    QStringList rgStatuses;

    for (const LinkInfo_t& linkInfo: _rgLinkInfo) {
        rgStatuses.append(linkInfo.commLost ? tr("Comm Lost") : "");
    }

    return rgStatuses;
}

bool VehicleLinkManager::primaryLinkIsPX4Flow(void) const
{
    SharedLinkInterfacePtr sharedLink = _primaryLink.lock();
    if (!sharedLink) {
        return false;
    } else {
        return sharedLink->isPX4Flow();
    }
}
