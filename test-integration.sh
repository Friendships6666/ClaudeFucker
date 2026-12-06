#!/usr/bin/bash
# Disposable VM and loopback WireGuard peer. Run as root on a test host.
set -euo pipefail
umask 077
[[ $EUID == 0 && $(./build/claudefucker status) == stopped ]]
[[ ! -e /run/claudefucker-net && ! -e /run/netns/cf12gw ]]
base=${1:-images/debian-12-generic-amd64.qcow2}
work=$(mktemp -d -p "$PWD" .verify-dual.XXXXXXXX)
acl_changed=false
vm=false
net=false
peer=false
pids=()
cleanup() {
    for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || :; done
    for pid in "${pids[@]}"; do wait "$pid" 2>/dev/null || :; done
    if $vm && [[ $(./build/claudefucker status) != stopped ]]; then ./build/claudefucker destroy || return; fi
    if $net && [[ -d /run/claudefucker-net ]]; then ./network.sh down || return; fi
    if $peer; then ip link del cf12test || return; fi
    if $acl_changed; then setfacl -P --restore="$work/parent.acl"; fi
    rm -rf -- "$work"
}
trap cleanup EXIT
parent=$(realpath ..)
if ! runuser -u libvirt-qemu -- test -x "$parent"; then
    getfacl -p "$parent" > "$work/parent.acl"
    setfacl -m u:libvirt-qemu:--x "$parent"
    acl_changed=true
fi
setfacl -m u:libvirt-qemu:--x "$work"
openssl rand -hex 18 > "$work/dev.pass"
openssl rand -hex 18 > "$work/admin.pass"
printf host-to-guest > "$work/host.txt"
prepare() {
    local mode=$1 instance=$work/$1 cmd
    local -a args=(./prepare-image.sh "$base" "$instance")
    if [[ $mode == online ]]; then args+=(--with-admin); else args+=(--offline); fi
    printf -v cmd '%q ' "${args[@]}"
    { sleep 1; sed -n '1p;1p' "$work/dev.pass"; if [[ $mode == online ]]; then sed -n '1p;1p' "$work/admin.pass"; fi; } |
        script -qe -c "$cmd" /dev/null >/dev/null
    setfacl -m u:libvirt-qemu:--x "$instance"
    mcopy -i "$instance/exchange.raw" "$work/host.txt" ::host.txt
}
start() {
    local instance=$work/$1 extra=()
    if [[ $1 == online ]]; then extra=(--wg-dir "$work/exit"); else extra=(--offline); fi
    ./build/claudefucker start --disk "$instance/debian.qcow2" --seed "$instance/seed.iso" \
        --exchange "$instance/exchange.raw" --cpus 8 --memory 2048 "${extra[@]}"
    vm=true
    virsh -c qemu:///system qemu-monitor-command claudefucker '{"execute":"query-kvm"}' |
        jq -e '.return | .present and .enabled' >/dev/null
    printf 'validated: KVM acceleration active\n'
    virsh -c qemu:///system qemu-monitor-command claudefucker \
        '{"execute":"human-monitor-command","arguments":{"command-line":"info qtree"}}' |
        jq -e '.return | type == "string" and startswith("bus:") and (test("dev: (vmport|vmmouse|i8042),") | not)' >/dev/null
    printf 'validated: no VMware-compatible port, virtual mouse, or PS/2 controller\n'
}
stop() {
    ./build/claudefucker stop
    for i in {1..20}; do
        [[ $(./build/claudefucker status) != stopped ]] || { vm=false; return; }
        sleep 1
    done
    return 1
}
prepare offline
cp profiles/optiplex-9020.conf "$work/offline/hardware.conf"
start offline
if ./build/claudefucker snapshot "$work/offline" running; then exit 1; fi
timeout 120 env CF_SMOKE_HARDWARE=optiplex python3 -u console-smoke.py offline "$work/dev.pass"
stop
[[ $(mtype -i "$work/offline/exchange.raw" ::guest.txt) == guest-to-host ]]
printf 'validated: host can export from the stopped exchange image\n'
./build/claudefucker snapshot "$work/offline" installed
./build/claudefucker baseline "$work/offline" installed
./build/claudefucker fork "$work/offline" 净室 "$work/forked"
setfacl -m u:libvirt-qemu:--x "$work/forked"
start forked
timeout 120 env CF_SMOKE_HARDWARE=optiplex python3 -u console-smoke.py offline "$work/dev.pass"
stop
./build/claudefucker rollback "$work/offline" initial --yes
[[ ! -e $work/offline/hardware.conf ]]
if mdir -i "$work/offline/exchange.raw" ::guest.txt >/dev/null 2>&1; then exit 1; fi
prepare online
if ./build/claudefucker start --disk "$work/online/debian.qcow2" --wg-dir "$work/missing"; then
    vm=true
    exit 1
fi
[[ $(./build/claudefucker status) == stopped && ! -e /run/claudefucker-net ]]
printf 'validated: missing exit prevents default online start\n'
mkdir -m 700 "$work/exit"
wg genkey > "$work/client.key"
wg genkey > "$work/server.key"
{
    printf '[Interface]\nPrivateKey = %s\n[Peer]\nPublicKey = %s\n' "$(< "$work/client.key")" "$(wg pubkey < "$work/server.key")"
    printf 'AllowedIPs = 0.0.0.0/0, ::/0\nEndpoint = 127.0.0.1:51862\n'
} > "$work/exit/exit.conf"
printf '%s\n' '10.236.88.2/30 fdc1:88::2/64 18080' > "$work/exit/exit.params"
ip link add cf12test type wireguard
peer=true
wg set cf12test listen-port 51862 private-key "$work/server.key" peer "$(wg pubkey < "$work/client.key")" allowed-ips 10.236.88.2/32,fdc1:88::2/128
ip addr add 10.236.88.1/30 dev cf12test
ip addr add 203.0.113.9/32 dev cf12test
ip -6 addr add fdc1:88::1/64 dev cf12test nodad
ip -6 addr add 2001:db8:cf::9/128 dev cf12test nodad
ip link set cf12test up
net=true
! ./network.sh verify 02:00:00:00:00:00 || exit 1
socat TCP4-LISTEN:18081,bind=203.0.113.9,reuseaddr,fork OPEN:/dev/null & pids+=("$!")
start online
[[ -f /run/claudefucker-net/managed ]]
printf 'validated: start set up the isolated exit automatically\n'
socat 'TCP6-LISTEN:18081,bind=[2001:db8:cf::9],ipv6only=1,reuseaddr,fork' OPEN:/dev/null & pids+=("$!")
./network.sh web "$work/web.sock" & pids+=("$!")
coproc PROBE { timeout 120 python3 -u console-smoke.py online "$work/dev.pass" "$work/admin.pass"; }
probe=$PROBE_PID
pids+=("$probe")
exec {input}>&"${PROBE[1]}" {output}<&"${PROBE[0]}"
while IFS= read -r line <&"$output"; do
    printf '%s\n' "$line"
    case $line in
        'ready: web')
            curl --retry 6 --retry-all-errors --retry-delay 1 --max-time 5 -fsS -o /dev/null -w 'Web HTTP %{http_code}\n' --unix-socket "$work/web.sock" http://localhost/
            printf 'continue\n' >&"$input" ;;
        'ready: down')
            ip -n cf12gw link set cf12exit down
            ip -j link show up | jq -e 'any(.[]; .ifname != "lo" and .ifname != "cf12test" and .ifname != "cf12br" and .ifname != "cf12peer" and .ifname != "cf12vm")' >/dev/null
            printf 'continue\n' >&"$input" ;;
    esac
done
wait "$probe"
stop
