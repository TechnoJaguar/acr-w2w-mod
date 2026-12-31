#!/bin/bash
# The host is gone and the race goes on: three players on this one machine, through the Worker under "wrangler dev" and libjuice. No routers; lab.sh has those.
#   local.sh NAME SECONDS [HOSTENV]     HOSTENV: W2W_DIE=20 (the host's program is killed after 20 s) or W2W_QUIT=20 (the host leaves). Without: freeze it by hand with kill -STOP / -CONT.
# Needs: mono, build/drive.exe (see check.bat for its files), JUICE=folder of libjuice.so, and the Worker on port 8787 with TURN_OFF=1.
cd "$(dirname "$0")/../.."; L=${LAB:-/tmp/w2wlocal}; mkdir -p $L; n=$1; t=$2; rm -f $L/$n.*; U=${URL:-http://127.0.0.1:8787}
D="env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY LD_LIBRARY_PATH=${JUICE:?folder of libjuice.so} mono build/drive.exe"
env $3 $D host $U $L/$n.code $t > $L/$n.host 2>&1 & sleep 3; $D guest $U $L/$n.code $((t-4)) > $L/$n.b 2>&1 & sleep 2; $D guest $U $L/$n.code $((t-6)) > $L/$n.c 2>&1 & wait
for f in host b c; do echo "[$n $f] $(grep -E '^up|^RESULT|rror|xception|NOW|DIES|LEAVES|asked' $L/$n.$f | tr '\n' ';')"; done
