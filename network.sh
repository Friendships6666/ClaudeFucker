#!/usr/bin/bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin
umask 077
[[ $EUID == 0 ]] || { echo 'network: requires root' >&2; exit 1; }

br=cf12br
state=/run/claudefucker-net
table_id=112
pref_lookup=10112
pref_blackhole=10113

exit_iface=
mac=
ipv4_guest=
ipv4_gw=
ipv6_guest=
ipv6_gw=
ipv6_ok=false

fail() { echo "network: $*" >&2; exit 1; }
exec 9>/run/claudefucker-net.lock
flock -x 9

link_exists() { ip link show dev "$1" >/dev/null 2>&1; }
link_is_up() {
  ip -j link show dev "$1" 2>/dev/null | jq -e '.[0].flags | index("UP") != null' >/dev/null 2>&1
}

bridge_rules() {
  nft -f - <<NFT
table bridge claudefucker {
    chain input {
        type filter hook input priority -300; policy accept;
        iifname "cf12vm" ether saddr $mac ether type { arp, ip, ip6 } accept
        meta ibrname "$br" drop
    }
    chain forward {
        type filter hook forward priority -300; policy accept;
        meta ibrname "$br" drop
        meta obrname "$br" drop
    }
}
NFT
}

inet_rules() {
  local v6_forward_rules v6_nat_rule
  if $ipv6_ok; then
    v6_forward_rules="        iifname \"$br\" oifname \"$exit_iface\" meta l4proto { tcp, udp } ip6 saddr $ipv6_guest ip6 daddr 2000::/3 ip6 daddr != @forbidden6 ct state { new, established, related } accept
        iifname \"$exit_iface\" oifname \"$br\" ip6 daddr $ipv6_guest ct state { established, related } accept"
    v6_nat_rule="        oifname \"$exit_iface\" ip6 saddr $ipv6_guest masquerade"
  else
    v6_forward_rules="        iifname \"$br\" meta nfproto ipv6 reject with icmpv6 type no-route"
    v6_nat_rule=""
  fi
  nft -f - <<NFT
table inet claudefucker {
    set forbidden4 {
        type ipv4_addr; flags interval;
        elements = { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.0.0.0/24, 192.0.2.0/24, 192.88.99.0/24, 192.168.0.0/16, 198.51.100.0/24, 203.0.113.0/24, 224.0.0.0/3 }
    }
    set forbidden6 {
        type ipv6_addr; flags interval;
        elements = { 2001::/32, 2001:db8::/32, 2002::/16 }
    }
    chain input {
        type filter hook input priority -10; policy accept;
        iifname "$br" ip6 hoplimit 255 icmpv6 type { nd-neighbor-solicit, nd-neighbor-advert } accept
        iifname "$br" ip saddr $ipv4_guest ct state established tcp sport 5900 accept
        iifname "$br" drop
    }
    chain forward {
        type filter hook forward priority -10; policy accept;
        iifname "$br" oifname "$exit_iface" meta l4proto { tcp, udp } ip saddr $ipv4_guest ip daddr != @forbidden4 ct state { new, established, related } accept
        iifname "$exit_iface" oifname "$br" ip daddr $ipv4_guest ct state { established, related } accept
$v6_forward_rules
        iifname "$br" drop
        oifname "$br" drop
    }
    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        oifname "$exit_iface" ip saddr $ipv4_guest masquerade
$v6_nat_rule
    }
}
NFT
}

cleanup() {
  ip -4 rule del pref "$pref_lookup" 2>/dev/null || :
  ip -4 rule del pref "$pref_blackhole" 2>/dev/null || :
  ip -6 rule del pref "$pref_lookup" 2>/dev/null || :
  ip -6 rule del pref "$pref_blackhole" 2>/dev/null || :
  ip -4 route flush table "$table_id" 2>/dev/null || :
  ip -6 route flush table "$table_id" 2>/dev/null || :
  ip link del dev "$br" 2>/dev/null || :
  # Also clean up legacy namespace if upgrading from older WireGuard mode
  ip link del dev cf12peer 2>/dev/null || :
  ip netns del cf12gw 2>/dev/null || :
  nft delete table bridge claudefucker 2>/dev/null || :
  nft delete table inet claudefucker 2>/dev/null || :
  rm -f -- "$state"/{bridge.nft,inet.nft,exit.iface,mac,ipv4.guest,managed}
  rmdir -- "$state" 2>/dev/null || :
}

verify() {
  [[ $# -le 1 && -d $state && -f $state/exit.iface ]] || fail 'no configured exit'
  if [[ $# == 1 ]]; then [[ $1 == "$(< "$state/mac")" ]] || fail 'MAC differs from the configured instance'; fi
  local iface
  iface=$(< "$state/exit.iface")
  link_is_up "$iface" || fail "bound exit interface '$iface' is missing or down"
  diff -q "$state/bridge.nft" <(nft -s list table bridge claudefucker) >/dev/null || fail 'bridge rules differ'
  diff -q "$state/inet.nft" <(nft -s list table inet claudefucker) >/dev/null || fail 'inet rules differ'
  [[ -d /sys/class/net/$br/bridge ]] || fail 'missing isolated bridge'
  local port
  for port in /sys/class/net/"$br"/brif/*; do
    [[ ! -e $port || ${port##*/} == cf12vm ]] || fail 'unexpected bridge port'
  done
  ip -4 rule show pref "$pref_lookup" | grep -q "iif $br lookup $table_id" || fail 'missing IPv4 policy rule'
  ip -4 rule show pref "$pref_blackhole" | grep -q "iif $br blackhole" || fail 'missing IPv4 fail-closed blackhole rule'
  ip -4 route show table "$table_id" default | grep -q "default dev $iface" || fail 'missing pinned IPv4 route'
}

private_file() {
  [[ ! -L $1 && -f $1 && $(stat -c '%u:%a' -- "$1") =~ ^0:(400|600)$ ]]
}

assert_unused() {
  if link_exists cf12vm; then fail 'stop the VM before removing its network'; fi
}

valid_iface_name() {
  [[ $1 =~ ^[a-zA-Z0-9._-]+$ && $1 != lo && $1 != cf12* ]]
}

managed=false
if [[ ${1:-} == ensure ]]; then
  [[ $# == 7 && $2 == /* && $3 =~ ^02(:[0-9a-f]{2}){5}$ ]] || fail 'invalid automatic network arguments'
  dir=$2 mac=$3 ipv4_guest=$4 ipv4_gw=$5 ipv6_guest=$6 ipv6_gw=$7
  [[ $ipv4_guest =~ ^192\.168\.[0-9]{1,3}\.[0-9]{1,3}$ && $ipv4_gw =~ ^192\.168\.[0-9]{1,3}\.1$ ]] || fail 'invalid guest IPv4'
  [[ $ipv6_guest =~ ^fd[0-9a-f]{2}:[0-9a-f]{4}:[0-9a-f]{4}::1[0-9a-f]{3}$ && $ipv6_gw =~ ^fd[0-9a-f]{2}:[0-9a-f]{4}:[0-9a-f]{4}::1$ ]] || fail 'invalid guest IPv6'
  [[ ! -L $dir && -d $dir && $(stat -c '%u:%a' -- "$dir") == 0:700 ]] ||
    fail "configure a root-owned mode 700 directory at $dir (run ./install.sh), or launch with --offline"
  private_file "$dir/exit.iface" ||
    fail "exit.iface in $dir must be a root-owned regular file (mode 400 or 600)"
  exit_iface=$(< "$dir/exit.iface")
  valid_iface_name "$exit_iface" || fail "invalid exit interface name: $exit_iface"
  link_is_up "$exit_iface" || fail "bound exit interface '$exit_iface' is not UP; refusing to start"
  marker="$dir $exit_iface $ipv4_guest $ipv6_guest"
  if [[ -d $state ]]; then
    [[ -f $state/managed ]] || fail 'manual exit exists; stop the VM and remove it with network.sh down'
    if [[ $(< "$state/managed") == "$marker" && $(< "$state/mac") == "$mac" ]]; then
      verify "$mac"
      exit 0
    fi
    assert_unused
    cleanup
  fi
  managed=true
  set -- up "$exit_iface"
fi

case ${1:-} in
  up)
    if ! $managed; then
      [[ $# == 3 ]] || fail 'usage: network.sh up EXIT_INTERFACE IDENTITY_UUID_FILE'
      exit_iface=$2
      valid_iface_name "$exit_iface" || fail "invalid exit interface name: $exit_iface"
      link_is_up "$exit_iface" || fail "bound exit interface '$exit_iface' is not UP"
      [[ -f $3 ]] || fail 'identity file required'
      uuid=$(< "$3")
      [[ $uuid =~ ^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$ ]] || fail 'invalid instance UUIDv4'
      mac=02
      for ((i=26; i<36; i+=2)); do mac+=:${uuid:i:2}; done
      hex=${uuid//-/}
      octet3=$(( 1 + 16#${hex:0:2} % 250 ))
      host=$(( 10 + 16#${hex:2:2} % 230 ))
      ipv4_gw=192.168.$octet3.1
      ipv4_guest=192.168.$octet3.$host
      ipv6_prefix=fd${hex:4:2}:${hex:6:4}:${hex:10:4}
      ipv6_gw=${ipv6_prefix}::1
      ipv6_guest=${ipv6_prefix}::1${hex:14:3}
    fi
    [[ ! -e $state ]] && ! link_exists "$br" && ! link_exists cf12vm && ! nft list table bridge claudefucker >/dev/null 2>&1 ||
      fail 'resources already exist; run network.sh down first'
    mkdir -m 0700 "$state"
    trap cleanup EXIT

    sysctl -qw net.ipv4.ip_forward=1 net.ipv6.conf.all.forwarding=1
    ip link add "$br" type bridge stp_state 0 mcast_snooping 0
    ip link set "$br" mtu 1500
    ip -4 addr add "$ipv4_gw/24" dev "$br"
    ip -6 addr add "$ipv6_gw/64" dev "$br" nodad
    ip link set "$br" up

    ip -4 route replace default dev "$exit_iface" table "$table_id"
    ip -4 rule add iif "$br" lookup "$table_id" pref "$pref_lookup"
    ip -4 rule add iif "$br" blackhole pref "$pref_blackhole"

    # Probe end-to-end IPv6 on the bound exit interface across two independent
    # global anycast endpoints (no DNS dependency). Many TUN/VPN/ISP exits have
    # local IPv6 routes but drop or EOF IPv6 upstream, breaking Happy Eyeballs
    # in guest browsers (ERR_CONNECTION_CLOSED).
    probe_ipv6() {
      command -v curl >/dev/null 2>&1 || return 1
      curl -6 -fsS --interface "$exit_iface" --max-time 2 https://[2606:4700:4700::1111]/ -o /dev/null 2>/dev/null ||
        curl -6 -fsS --interface "$exit_iface" --max-time 2 https://[2001:4860:4860::8888]/ -o /dev/null 2>/dev/null
    }
    if probe_ipv6; then
      ipv6_ok=true
      ip -6 route replace default dev "$exit_iface" table "$table_id" 2>/dev/null || :
      ip -6 rule add iif "$br" lookup "$table_id" pref "$pref_lookup"
      ip -6 rule add iif "$br" blackhole pref "$pref_blackhole"
    else
      ipv6_ok=false
      ip -6 rule add iif "$br" unreachable pref "$pref_blackhole"
    fi

    bridge_rules
    inet_rules

    nft -s list table bridge claudefucker > "$state/bridge.nft"
    nft -s list table inet claudefucker > "$state/inet.nft"
    printf '%s\n' "$exit_iface" > "$state/exit.iface"
    printf '%s\n' "$mac" > "$state/mac"
    printf '%s\n' "$ipv4_guest" > "$state/ipv4.guest"
    verify "$mac"
    if $managed; then printf '%s\n' "$marker" > "$state/managed"; fi
    trap - EXIT
    ;;
  verify) shift; verify "$@" ;;
  web) fail 'web ingress is disabled; use display for VNC pixel streaming' ;;
  display)
    [[ $# == 2 && $2 == /* && ! -e $2 && ! -L $2 && $2 != *,* ]] || fail 'usage: network.sh display /absolute/new/display.sock'
    verify
    ipv4_guest=$(<"$state/ipv4.guest")
    exec 9>&-
    exec socat "UNIX-LISTEN:$2,fork,mode=0600" "TCP4:$ipv4_guest:5900,connect-timeout=5"
    ;;
  paste)
    [[ $# == 1 ]] || fail 'usage: network.sh paste < text'
    verify
    ipv4_guest=$(<"$state/ipv4.guest")
    exec 9>&-
    exec python3 -c '
import socket, struct, sys

host = sys.argv[1]
text = sys.stdin.buffer.read(1048576)
if not text:
    sys.exit(0)
with socket.create_connection((host, 5900), timeout=5) as s:
    ver = s.recv(12)
    if not ver.startswith(b"RFB "):
        raise SystemExit("paste: guest VNC server not ready (run start-display first)")
    s.sendall(b"RFB 003.008\n")
    n_types = s.recv(1)[0]
    types = s.recv(n_types)
    if 1 not in types:
        raise SystemExit("paste: VNC server requires unsupported auth")
    s.sendall(b"\x01")
    if struct.unpack("!I", s.recv(4))[0] != 0:
        raise SystemExit("paste: VNC auth failed")
    s.sendall(b"\x01")
    hdr = s.recv(24)
    name_len = struct.unpack("!I", hdr[20:24])[0]
    if name_len:
        s.recv(name_len)
    s.sendall(struct.pack("!BBBBI", 6, 0, 0, 0, len(text)) + text)
    # Trigger one tiny update request so x11vnc flushes the X11 clipboard event loop
    s.sendall(struct.pack("!BBHHHH", 3, 1, 0, 0, 1, 1))
    s.settimeout(0.5)
    try:
        s.recv(64)
    except TimeoutError:
        pass
' "$ipv4_guest"
    ;;
  down)
    [[ $# == 1 && -d $state ]] || fail 'no project network state to clean up'
    assert_unused
    cleanup
    ;;
  *) fail 'commands: up EXIT_INTERFACE IDENTITY_UUID_FILE | verify [MAC] | display SOCKET | down' ;;
esac
