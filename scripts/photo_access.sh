#!/bin/bash
# Lets Barq see and add all photos on a simulated iPhone. Usage: photo_access.sh <device>
ID=com.mustafanabil.barq; D="$1"
perl -e 'alarm shift; exec @ARGV' 300 xcrun simctl privacy "$D" grant photos-add $ID
perl -e 'alarm shift; exec @ARGV' 300 xcrun simctl privacy "$D" grant photos $ID
# simctl writes the old kind of permission, which PhotoKit takes for "not asked yet". Version 2 means all photos.
TCC="$HOME/Library/Developer/CoreSimulator/Devices/$D/data/Library/TCC/TCC.db"
sqlite3 "$TCC" "DELETE FROM access WHERE service='kTCCServicePhotos' AND client='$ID'; INSERT INTO access (service, client, client_type, auth_value, auth_reason, auth_version, flags) VALUES ('kTCCServicePhotos', '$ID', 0, 2, 2, 2, 0);"
sqlite3 "$TCC" "SELECT service, auth_value, auth_version FROM access WHERE client='$ID'" | tr '\n' ' '; echo
