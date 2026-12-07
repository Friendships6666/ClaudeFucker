#!/usr/bin/bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin
umask 077
[[ $EUID == 0 ]] || { echo 'network: requires root' >&2; exit 1; }
ns=cf12gw
br=cf12br
peer=cf12peer
lan=cf12lan
wgdev=cf12exit
state=/run/claudefucker-net
ipv4_guest=
ipv4_gw=
ipv6_guest=
ipv6_gw=
fail() { echo "network: $*" >&2; exit 1; }
exec 9>/run/claudefucker-net.lock
flock -x 9
gw() { ip netns exec "$ns" "$@"; }
ns_exists() { [[ -e /run/netns/$ns ]]; }
link_exists() { ip link show dev "$1" >/dev/null 2>&1; }
bridge_rules() {
  nft -f - <<NFT
table bridge claudefucker {
    chain input {
        type filter hook input priority -300; policy accept;
        meta ibrname "$br" drop
    }
    chain output {
        type filter hook output priority -300; policy accept;
        meta obrname "$br" drop
    }
    chain forward {
        type filter hook forward priority -300; policy accept;
        iifname "cf12vm" oifname "$peer" ether saddr $mac ether type { arp, ip, ip6 } accept
        iifname "$peer" oifname "cf12vm" ether type { arp, ip, ip6 } accept
        meta ibrname "$br" drop
        meta obrname "$br" drop
    }
}
NFT
}
namespace_rules() {
  gw nft -f - <<NFT
table inet claudefucker {
    set forbidden4 {
        type ipv4_addr; flags interval;
        elements = { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.0.0.0/24, 192.168.0.0/16, 198.18.0.0/15, 224.0.0.0/3 }
    }
    set forbidden6 {
        type ipv6_addr; flags interval;
        elements = { 2001::/32, 2002::/16 }
    }
    chain input {
        type filter hook input priority 0; policy drop;
        iifname "lo" accept
        iifname "$lan" ip6 hoplimit 255 icmpv6 type { nd-neighbor-solicit, nd-neighbor-advert } accept
        iifname "$lan" ip saddr $ipv4_guest ct state established tcp sport $web_port accept
    }
    chain output {
        type filter hook output priority 0; policy drop;
        oifname "lo" accept
        oifname "$lan" ip6 hoplimit 255 icmpv6 type { nd-neighbor-solicit, nd-neighbor-advert } accept
        oifname "$lan" ip daddr $ipv4_guest icmp type { destination-unreachable, time-exceeded, parameter-problem } accept
        oifname "$lan" ip6 daddr $ipv6_guest icmpv6 type { destination-unreachable, packet-too-big, time-exceeded, parameter-problem } accept
        oifname "$lan" ip daddr $ipv4_guest tcp dport $web_port ct state { new, established } accept
    }
    chain forward {
        type filter hook forward priority 0; policy drop;
        iifname "$lan" oifname "$wgdev" ip saddr $ipv4_guest ip daddr != @forbidden4 ct state { new, established, related } accept
        iifname "$lan" oifname "$wgdev" ip6 saddr $ipv6_guest ip6 daddr 2000::/3 ip6 daddr != @forbidden6 ct state { new, established, related } accept
        iifname "$wgdev" oifname "$lan" ip daddr $ipv4_guest ct state { established, related } accept
        iifname "$wgdev" oifname "$lan" ip6 daddr $ipv6_guest ct state { established, related } accept
    }
    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        oifname "$wgdev" ip saddr $ipv4_guest masquerade
        oifname "$wgdev" ip6 saddr $ipv6_guest masquerade
    }
}
NFT
}
cleanup() {
  ip link del dev "$br" 2>/dev/null || :
  ip link del dev "$peer" 2>/dev/null || :
  ip netns del "$ns" 2>/dev/null || :
  ip link del dev "$wgdev" 2>/dev/null || :
  nft delete table bridge claudefucker 2>/dev/null || :
  rm -f -- "$state"/{host.nft,namespace.nft,peer.conf,web.port,mac,ipv4.guest,managed}
  rmdir -- "$state" 2>/dev/null || :
}
peer_policy() {
  local row key first second extra
  row=$(gw wg show "$wgdev" allowed-ips) || return 1
  [[ $row != *$'\n'* ]] || return 1
  read -r key first second extra <<< "$row"
  [[ -n $key && -z $extra ]] || return 1
  [[ "$first $second" == '0.0.0.0/0 ::/0' || "$first $second" == '::/0 0.0.0.0/0' ]] || return 1
  printf '%s\n' "$key"
}
verify() {
  [[ $# -le 1 && -d $state ]] || fail 'no configured exit'
  if [[ $# == 1 ]]; then [[ $1 == "$(< "$state/mac")" ]] || fail 'MAC differs from the configured instance'; fi
  ns_exists || fail 'missing isolated namespace'
  diff -q "$state/host.nft" <(nft -s list table bridge claudefucker) >/dev/null || fail 'host bridge rules differ'
  diff -q "$state/namespace.nft" <(gw nft -s list table inet claudefucker) >/dev/null || fail 'namespace rules differ'
  [[ -d /sys/class/net/$br/bridge && -e /sys/class/net/$br/brif/$peer ]] || fail 'missing isolated bridge or peer'
  local port
  for port in /sys/class/net/"$br"/brif/*; do
    [[ ${port##*/} == "$peer" || ${port##*/} == cf12vm ]] || fail 'unexpected bridge port'
  done
  [[ -z $(ip -o addr show dev "$br") && -z $(ip -o addr show dev "$peer") ]] || fail 'host bridge and peer must not have IP addresses'
  [[ $(ip -n "$ns" -j link show | jq -r '.[].ifname' | sort) == "$(printf '%s\n' lo "$lan" "$wgdev" | sort)" ]] || fail 'unexpected interface in gateway namespace'
  [[ $(peer_policy) == "$(< "$state/peer.conf")" ]] || fail 'unexpected WireGuard peer policy'
  [[ $(ip -n "$ns" -4 route show default) == "default dev $wgdev "* ]] || fail 'missing pinned IPv4 default route'
  [[ $(ip -n "$ns" -6 route show default) == "default dev $wgdev "* ]] || fail 'missing pinned IPv6 default route'
  [[ $(ip -n "$ns" -j link show dev "$wgdev" | jq -r '.[0].flags | index("UP")') != null ]] || fail 'WireGuard interface is down'
}
private_file() {
  [[ ! -L $1 && -f $1 && $(stat -c '%u:%a' -- "$1") =~ ^0:(400|600)$ ]]
}
assert_unused() {
  if link_exists cf12vm; then fail 'stop the VM before removing its network'; fi
  if ns_exists && [[ -n $(ip netns pids "$ns") ]]; then fail 'stop the Web bridge or other namespace processes first'; fi
}
managed=false
if [[ ${1:-} == ensure ]]; then
  [[ $# == 7 && $2 == /* && $3 =~ ^02(:[0-9a-f]{2}){5}$ ]] || fail 'invalid automatic network arguments'
  dir=$2 mac=$3 ipv4_guest=$4 ipv4_gw=$5 ipv6_guest=$6 ipv6_gw=$7
  [[ $ipv4_guest =~ ^192\.168\.[0-9]{1,3}\.[0-9]{1,3}$ && $ipv4_gw =~ ^192\.168\.[0-9]{1,3}\.1$ ]] || fail 'invalid guest IPv4'
  [[ $ipv6_guest =~ ^fd[0-9a-f]{2}:[0-9a-f]{4}:[0-9a-f]{4}::1[0-9a-f]{3}$ && $ipv6_gw =~ ^fd[0-9a-f]{2}:[0-9a-f]{4}:[0-9a-f]{4}::1$ ]] || fail 'invalid guest IPv6'
  [[ ! -L $dir && -d $dir && $(stat -c '%u:%a' -- "$dir") == 0:700 ]] ||
    fail "configure a root-owned mode 700 directory at $dir (see README), or launch with --offline"
  private_file "$dir/exit.conf" && private_file "$dir/exit.params" ||
    fail "exit.conf and exit.params in $dir must be root-owned regular files (mode 400 or 600)"
  mapfile -t params < "$dir/exit.params"
  [[ ${#params[@]} == 1 ]] || fail 'exit.params needs one line: IPV4/CIDR IPV6/CIDR WEB_PORT'
  read -r ipv4 ipv6 port extra <<< "${params[0]}"
  [[ -n $ipv4 && -n $ipv6 && -n $port && -z $extra ]] || fail 'invalid exit.params'
  # Compare configurations without copying the private key into runtime state.
  config_digest=$(sha256sum < "$dir/exit.conf")
  settings_digest=$(sha256sum < "$dir/exit.params")
  marker="$dir $config_digest $settings_digest $ipv4_guest $ipv6_guest"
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
  set -- up "$dir/exit.conf" "$ipv4" "$ipv6" "$port"
fi
case ${1:-} in
  up)
    { $managed && [[ $# == 5 ]]; } || [[ $# == 6 ]] || fail 'usage: network.sh up WG_SETCONF IPV4/CIDR IPV6/CIDR WEB_PORT IDENTITY_UUID_FILE'
    [[ -f $2 ]] || fail 'WG_SETCONF file required'
    [[ $(stat -Lc %u "$2") == 0 && $(stat -Lc %a "$2") =~ ^(400|600)$ ]] || fail 'WireGuard config must be root-owned mode 400 or 600'
    [[ $3 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]|[12][0-9]|3[0-2])$ ]] || fail 'invalid tunnel IPv4/CIDR'
    [[ $4 =~ ^[a-fA-F0-9:]+/[0-9]{1,3}$ && $4 == *:* ]] || fail 'invalid tunnel IPv6/CIDR'
    [[ $5 =~ ^[1-9][0-9]{0,4}$ ]] && (( $5 <= 65535 )) || fail 'invalid guest web port'
    web_port=$5
    if ! $managed; then
      [[ -f $6 ]] || fail 'identity file required'
      uuid=$(< "$6")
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
    [[ ! -e $state ]] && ! ns_exists && ! link_exists "$br" && ! link_exists "$peer" && ! link_exists "$wgdev" && ! link_exists cf12vm && ! nft list table bridge claudefucker >/dev/null 2>&1 || fail 'resources already exist; refusing to replace them'
    mkdir -m 0700 "$state"
    trap cleanup EXIT
    ip netns add "$ns"
    gw sysctl -qw net.ipv4.ip_forward=1 net.ipv4.conf.all.send_redirects=0 net.ipv4.conf.default.send_redirects=0 net.ipv6.conf.all.disable_ipv6=0 net.ipv6.conf.default.disable_ipv6=0 net.ipv6.conf.all.forwarding=1 net.ipv6.conf.all.accept_ra=0 net.ipv6.conf.default.accept_ra=0
    bridge_rules
    namespace_rules
    ip link add "$br" type bridge stp_state 0 mcast_snooping 0
    sysctl -qw "net.ipv6.conf.$br.disable_ipv6=1"
    ip link add "$peer" mtu 1280 type veth peer name "$lan" netns "$ns"
    sysctl -qw "net.ipv6.conf.$peer.disable_ipv6=1"
    ip link set "$peer" master "$br"
    ip link add "$wgdev" type wireguard
    ip link set "$wgdev" netns "$ns"
    gw wg setconf "$wgdev" "$2"
    peer_policy > "$state/peer.conf" || fail 'require exactly one WireGuard peer with both default prefixes'
    ip -n "$ns" link set "$wgdev" mtu 1280
    ip -n "$ns" link set "$lan" mtu 1280
    ip -n "$ns" -4 addr add "$3" dev "$wgdev"
    ip -n "$ns" -6 addr add "$4" dev "$wgdev" nodad
    ip -n "$ns" addr add "$ipv4_gw/24" dev "$lan"
    ip -n "$ns" addr add "$ipv6_gw/64" dev "$lan" nodad
    ip -n "$ns" link set lo up
    ip -n "$ns" link set "$lan" up
    ip -n "$ns" link set "$wgdev" up
    ip -n "$ns" -4 route add default dev "$wgdev"
    ip -n "$ns" -6 route add default dev "$wgdev"
    ip link set "$br" up
    ip link set "$peer" up
    nft -s list table bridge claudefucker > "$state/host.nft"
    gw nft -s list table inet claudefucker > "$state/namespace.nft"
    printf '%s\n' "$web_port" > "$state/web.port"
    printf '%s\n' "$mac" > "$state/mac"
    printf '%s\n' "$ipv4_guest" > "$state/ipv4.guest"
    verify "$mac"
    if $managed; then printf '%s\n' "$marker" > "$state/managed"; fi
    trap - EXIT
    ;;
  verify) shift; verify "$@" ;;
  web)
    [[ $# == 2 && $2 == /* && ! -e $2 && ! -L $2 && $2 != *,* ]] || fail 'usage: network.sh web /absolute/new/private.sock'
    verify
    ipv4_guest=$(<"$state/ipv4.guest")
    web_port=$(<"$state/web.port")
    [[ $web_port =~ ^[1-9][0-9]{0,4}$ ]] && (( web_port <= 65535 )) || fail 'invalid web port state'
    exec 9>&-
    exec ip netns exec "$ns" socat "UNIX-LISTEN:$2,fork,mode=0600" "TCP4:$ipv4_guest:$web_port,connect-timeout=5"
    ;;
  down)
    [[ $# == 1 && -d $state ]] || fail 'no project network state to clean up'
    assert_unused
    cleanup
    ;;
  *) fail 'commands: up WG_SETCONF IPV4/CIDR IPV6/CIDR WEB_PORT IDENTITY_UUID_FILE | verify [MAC] | web SOCKET | down' ;;
esac
