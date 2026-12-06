#!/usr/bin/bash
# Disposable fixtures. This test requires an idle libvirt system connection.
set -euo pipefail
umask 077
cli=$PWD/build/claudefucker
[[ $EUID == 0 && $($cli status) == stopped ]]
root=$(mktemp -d -p "$PWD" .verify-versions.XXXXXXXX)
trap 'rm -rf -- "$root"' EXIT
live=$root/instance
mkdir -- "$live"
qemu-img create -q -f qcow2 "$live/debian.qcow2" 2M
truncate -s 2M "$live/exchange.raw"
printf fixture > "$live/seed.iso"
printf '%s\n' 73fde729-3685-4cc2-b45e-fe9d5ee20cc0 > "$live/identity.uuid"
cp profiles/generic.conf "$live/hardware.conf"
bash versions.sh init-baseline "$live"
"$cli" snapshots "$live" | grep -Fx '净室 -> initial'
qemu-io -f qcow2 -c 'write -P 0x39 0 4k' "$live/debian.qcow2"
printf updated | dd of="$live/exchange.raw" conv=notrunc status=none
cp profiles/optiplex-9020.conf "$live/hardware.conf"
"$cli" snapshot "$live" upgraded
if "$cli" snapshot "$live" upgraded; then exit 1; fi
if "$cli" snapshot "$live" ../outside; then exit 1; fi
"$cli" baseline "$live" upgraded
"$cli" snapshots "$live" | grep -Fx '净室 -> upgraded'
"$cli" fork "$live" 净室 "$root/experiment"
branch=$root/experiment
cmp "$live/identity.uuid" "$branch/identity.uuid"
[[ $(<"$branch/domain.uuid") != "$(<"$live/identity.uuid")" ]]
"$cli" xml --disk "$branch/debian.qcow2" > "$root/rendered.xml"
[[ $(xmllint --xpath 'string(/domain/sysinfo/system/entry[@name="product"])' "$root/rendered.xml") == 'OptiPlex 9020' ]]
qemu-img compare -q -f qcow2 -F qcow2 "$live/debian.qcow2" "$branch/debian.qcow2"
cmp "$live/exchange.raw" "$branch/exchange.raw"
if "$cli" rollback "$live" initial; then exit 1; fi
"$cli" rollback "$live" initial --yes
cmp "$live/hardware.conf" profiles/generic.conf
qemu-img compare -q -f qcow2 -F qcow2 "$live/debian.qcow2" "$live.snapshots/initial/debian.qcow2"
cmp "$live/exchange.raw" "$live.snapshots/initial/exchange.raw"
recovery=("$live.snapshots"/recovery-*)
[[ ${#recovery[@]} == 1 ]]
qemu-img compare -q -f qcow2 -F qcow2 "${recovery[0]}/debian.qcow2" "$branch/debian.qcow2"
cmp "${recovery[0]}/exchange.raw" "$branch/exchange.raw"
"$cli" rollback "$live" 净室 --yes
cmp "$live/hardware.conf" "$branch/hardware.conf"
printf 'validated: initial baseline, promotion, independent fork, atomic rollback and recovery\n'
