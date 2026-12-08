# Class "flight state from any component" check (code review 10, group 4a): send GPS_RAW_INT (no fix, 0 sats) and
# ALTITUDE (relative 50 m) as system 1 / component 100 (a camera) to the app's UDP 14550, 5 Hz.
# usage: python compinject.py [seconds] [sysid] [compid]
import sys, time, socket
from pymavlink.dialects.v20 import ardupilotmega as ml
secs = int(sys.argv[1]) if len(sys.argv) > 1 else 12
sysid = int(sys.argv[2]) if len(sys.argv) > 2 else 1
compid = int(sys.argv[3]) if len(sys.argv) > 3 else 100
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
class W:
    def write(self, b): s.sendto(b, ('127.0.0.1', 14550))
mv = ml.MAVLink(W(), srcSystem=sysid, srcComponent=compid)
end = time.time() + secs
while time.time() < end:
    us = int(time.time() * 1e6)
    mv.gps_raw_int_send(us, 0, 0, 0, 0, 65535, 65535, 0, 65535, 0)
    mv.altitude_send(us, 50.0, 50.0, 50.0, 50.0, 50.0, 0.0)
    time.sleep(0.2)
print("sent", sysid, compid)
