#!/bin/bash
# A little internet in network namespaces: the service, a STUN/TURN relay, and three homes behind routers. Needs root, coturn, iptables.
#   lab.sh up | down | nat HOME cone|symmetric|noudp | admin close|ban|state | run NAME SECONDS [HOSTEXTRA]     HOSTENV=W2W_DIE=20 or W2W_QUIT=20: see local.sh
cd "$(dirname "$0")/../.."; L=${LAB:-/tmp/w2wlab}; mkdir -p $L; homes="a b c"; declare -A N=([a]=2 [b]=3 [c]=4)
case $1 in
up)
  ip netns add pub; ip -n pub link add br0 type bridge; ip -n pub link set br0 up; ip -n pub link set lo up; ip -n pub addr add 203.0.113.10/24 dev br0; ip -n pub addr add 203.0.113.20/24 dev br0; ip -n pub addr add 203.0.113.21/24 dev br0
  ip -n pub link add sink type veth peer name sink2; ip -n pub link set sink arp off up; ip -n pub link set sink2 arp off up; ip -n pub route add default dev sink # as on the real internet: a packet to a private address disappears. Without a route coturn drops the session
  for h in $homes; do ip netns add r$h; ip netns add h$h
    ip link add p$h netns pub type veth peer name wan netns r$h; ip -n pub link set p$h master br0 up; ip link add lan netns r$h type veth peer name eth0 netns h$h
    ip -n r$h addr add 203.0.113.${N[$h]}/24 dev wan; ip -n r$h addr add 192.168.1.1/24 dev lan; for d in lo wan lan; do ip -n r$h link set $d up; done
    ip -n h$h addr add 192.168.1.20/24 dev eth0; for d in lo eth0; do ip -n h$h link set $d up; done; ip -n h$h route add default via 192.168.1.1; ip netns exec r$h sysctl -qw net.ipv4.ip_forward=1; $0 nat $h cone; done
  ip netns exec pub turnserver -n -L 203.0.113.20 -E 203.0.113.21 -m ${THREADS:-1} -p 3478 --no-tls --no-dtls --no-cli -a -u lab:labpass -r lab --stale-nonce=${NONCE:-600} --pidfile $L/turn.pid -l $L/turn.log --simple-log >/dev/null 2>&1 & echo $! > $L/p1
  ip netns exec pub node tunnel/lab/turnapi.mjs & echo $! > $L/p2
  ip netns exec pub node tunnel/lab/admin.mjs serve $L/admin.key & echo $! > $L/p4
  (cd tunnel/worker && node -e 'const fs=require("fs");let t=fs.readFileSync("wrangler.jsonc","utf8").replace(/^\s*\/\/.*$/gm,"");const c=JSON.parse(t);c.vars={TURN_API:"http://127.0.0.1:9099",TURN_KEY_ID:"lab",TURN_KEY_API_TOKEN:"labtoken",TURN_OFF:"",FEED_SECONDS:"0",ACCESS_TEAM:"http://127.0.0.1:9100",ACCESS_AUD:"lab"};for(const r of c.ratelimits)r.simple.limit=1000;delete c.routes;delete c.assets;fs.writeFileSync("wrangler.lab.json",JSON.stringify(c))' && exec env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy WRANGLER_SEND_METRICS=false CI=1 ip netns exec pub node_modules/.bin/wrangler dev -c wrangler.lab.json --ip 0.0.0.0 --port 8787 --persist-to $L/state) > $L/worker.log 2>&1 & echo $! > $L/p3
  for i in $(seq 60); do ip netns exec hb curl -s --noproxy '*' -m 1 http://203.0.113.10:8787/v1/races >/dev/null && break; sleep 0.5; done;;
down) for p in $L/p1 $L/p2 $L/p3 $L/p4; do [ -f $p ] && kill $(cat $p) 2>/dev/null; done; for n in pub $(for h in $homes; do echo r$h h$h; done); do ip netns pids $n 2>/dev/null | xargs -r kill 2>/dev/null; ip netns del $n 2>/dev/null; done;;
admin) shift; ip netns exec pub env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY node tunnel/lab/admin.mjs "$1" $L/admin.key;;
nat) R="ip netns exec r$2 iptables"; $R -F; $R -t nat -F; $R -P FORWARD DROP; $R -A FORWARD -i lan -j ACCEPT; $R -A FORWARD -i wan -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT; $R -A INPUT -i wan -m conntrack --ctstate NEW -j DROP
  case $3 in cone) $R -t nat -A POSTROUTING -o wan -j MASQUERADE;; symmetric) $R -t nat -A POSTROUTING -o wan -p udp -j MASQUERADE --random-fully; $R -t nat -A POSTROUTING -o wan -j MASQUERADE;; noudp) $R -I FORWARD -p udp -j DROP; $R -t nat -A POSTROUTING -o wan -j MASQUERADE;; esac;;
run) shift; n=$1; t=$2; rm -f $L/$n.*; U=http://203.0.113.10:8787; D="env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY LD_LIBRARY_PATH=${JUICE:?folder of libjuice.so} mono build/drive.exe"
  ip netns exec ha env $HOSTENV $D host $U $L/$n.code $t $3 > $L/$n.host 2>&1 & for h in ${GUESTS:-b}; do ip netns exec h$h $D guest $U $L/$n.code $((t-4)) $LINE > $L/$n.$h 2>&1 & done; wait
  for f in host ${GUESTS:-b}; do echo "[$n $f] $(grep -E '^up|^RESULT|rror|xception' $L/$n.$f | tr '\n' ';')"; done;;
esac
