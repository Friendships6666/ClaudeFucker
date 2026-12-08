#!/usr/bin/bash
set -euo pipefail
cli=$1
cd "$2"
touch 'disk&fixture.qcow2' seed-fixture.iso exchange-fixture.raw
printf '%s\n' 73fde729-3685-4cc2-b45e-fe9d5ee20cc0 > identity.uuid
printf '%s\n' 96550742-a66b-4124-a844-11aaccddffff > alternate.uuid
"$cli" xml --offline --disk 'disk&fixture.qcow2' --seed seed-fixture.iso --exchange exchange-fixture.raw --cpus 12 > offline.xml
"$cli" xml --disk 'disk&fixture.qcow2' --pci 0000:02:00.0 > online.xml
"$cli" xml --disk 'disk&fixture.qcow2' --identity alternate.uuid --cpu-model Haswell-noTSX > alternate.xml
if "$cli" xml --offline --online --disk 'disk&fixture.qcow2'; then exit 1; fi
if "$cli" xml --offline --wg-dir /unused --disk 'disk&fixture.qcow2'; then exit 1; fi
virt-xml-validate offline.xml domain
virt-xml-validate online.xml domain
virt-xml-validate alternate.xml domain
get() { xmllint --xpath "$2" "$1.xml"; }
check_kvm_policy() {
    [[ $(get "$1" 'string(/domain/@type)') == kvm &&
       $(get "$1" 'string(/domain/features/kvm/hidden/@state)') == on &&
       $(get "$1" 'string(/domain/features/vmport/@state)') == off &&
       $(get "$1" 'string(/domain/features/ps2/@state)') == off &&
       $(get "$1" 'string(/domain/cpu/feature[@name="hypervisor"]/@policy)') == disable ]]
}
for fixture in offline online alternate; do check_kvm_policy "$fixture"; done
[[ $(get offline 'count(/domain/devices/interface | /domain/devices/filesystem | /domain/devices/channel | /domain/devices/hostdev)') == 0 ]]
[[ $(get offline 'count(/domain/devices/graphics)') == 1 ]]
[[ $(get offline 'string(/domain/devices/graphics/@type)') == vnc ]]
[[ $(get offline 'string(/domain/devices/graphics/@socket)') == /run/claudefucker-vnc/vnc.sock ]]
[[ $(get offline 'string(/domain/devices/graphics/@port)') == '' ]]
[[ $(get offline 'string(/domain/devices/input[@type="tablet"]/@bus)') == usb ]]
[[ $(get offline 'string(/domain/devices/input[@type="keyboard"]/@bus)') == usb ]]
[[ $(get online 'count(/domain/devices/interface)') == 1 ]]
[[ $(get online 'string(/domain/devices/interface/source/@bridge)') == cf12br ]]
[[ $(get online 'string(/domain/devices/hostdev/@managed)') == no ]]
[[ $(get offline 'string(/domain/devices/console/target/@type)') == serial ]]
[[ $(get offline 'string(/domain/devices/video/model/@type)') == vga ]]
[[ $(get offline 'string(/domain/devices/disk[target/@dev="sda"]/source/@file)') == "$PWD/disk&fixture.qcow2" ]]
[[ $(get offline 'count(/domain/devices/disk)') == 3 ]]
[[ $(get offline 'string(/domain/devices/disk[target/@dev="sdb"]/driver/@type)') == raw ]]
[[ $(get offline 'string(/domain/devices/disk[target/@dev="sdb"]/serial)') == 36854cc2b45efe9d ]]
[[ $(get offline 'string(/domain/devices/disk[target/@dev="sda"]/serial)') == e72936854cc2b45e ]]
[[ $(get offline 'string(/domain/devices/disk[target/@dev="sda"]/product)') == 'WDC WD5000AAKX' ]]
[[ $(get offline 'string(/domain/devices/disk[@device="cdrom"]/product)') == 'HL-DT-ST DVD-ROM' ]]
[[ $(get offline 'string(/domain/sysinfo/system/entry[@name="serial"])') == 73fde7293685 ]]
[[ $(get offline 'string(/domain/sysinfo/baseBoard/entry[@name="serial"])') == 4cc2b45efe9d ]]
[[ $(get offline 'string(/domain/sysinfo/chassis/entry[@name="serial"])') == fe9d5ee20cc0 ]]
[[ $(get offline 'count(/domain/devices/disk[@device="cdrom"]/readonly)') == 1 ]]
[[ $(get offline 'string(/domain/cpu/topology/@sockets)') == 1 ]]
[[ $(get offline 'string(/domain/cpu/topology/@cores)') == 12 ]]
[[ $(get alternate 'string(/domain/cpu/model)') == Haswell-noTSX ]]
[[ $(get offline 'string(/domain/@type)') == kvm ]]
[[ $(get offline 'string(/domain/clock/@offset)') == utc ]]
[[ $(get offline 'string(/domain/os/type/@machine)') == q35 ]]
[[ $(get offline 'string(/domain/cpu/@mode)') == custom ]]
[[ $(get offline 'string(/domain/cpu/model/@fallback)') == forbid ]]
[[ $(get offline 'string(/domain/cpu/model)') == Haswell-noTSX ]]
[[ $(get alternate 'count(/domain/devices/hostdev)') == 0 ]]
[[ $(get alternate 'string(/domain/devices/interface/model/@type)') == e1000e ]]
[[ $(get offline 'string(/domain/os/smbios/@mode)') == sysinfo ]]
[[ $(get offline 'string(/domain/sysinfo/system/entry[@name="uuid"])') == "$(<identity.uuid)" ]]
[[ $(get offline 'string(/domain/uuid)') == "$(get online 'string(/domain/uuid)')" ]]
[[ $(get online 'string(/domain/devices/interface/mac/@address)') == 02:9d:5e:e2:0c:c0 ]]
[[ $(get alternate 'string(/domain/devices/interface/mac/@address)') == 02:aa:cc:dd:ff:ff ]]
! "$cli" xml --disk 'disk&fixture.qcow2' --cpus 0
! "$cli" xml --disk 'disk&fixture.qcow2' --cpu-model host-passthrough
! "$cli" xml --disk 'disk&fixture.qcow2' --pci '0000:02:00.8'
! "$cli" xml --disk 'disk&fixture.qcow2' --nic unrestricted
! "$cli" xml --disk 'disk&fixture.qcow2' --exchange 'disk&fixture.qcow2'
profiles=$(dirname "$(realpath "$0")")/profiles
"$cli" xml --disk 'disk&fixture.qcow2' --hardware-profile "$profiles/generic.conf" > generic.xml
virt-xml-validate generic.xml domain
for fixture in offline online alternate; do
    [[ $(get "$fixture" 'string(/domain/sysinfo/bios/entry[@name="vendor"])') == 'Dell Inc.' ]]
    [[ $(get "$fixture" 'string(/domain/sysinfo/bios/entry[@name="version"])') == A25 ]]
    [[ $(get "$fixture" 'string(/domain/sysinfo/bios/entry[@name="date"])') == '10/24/2018' ]]
    [[ $(get "$fixture" 'string(/domain/sysinfo/system/entry[@name="manufacturer"])') == 'Dell Inc.' ]]
    [[ $(get "$fixture" 'string(/domain/sysinfo/system/entry[@name="product"])') == 'OptiPlex 9020' ]]
    [[ $(get "$fixture" 'string(/domain/sysinfo/system/entry[@name="version"])') == 01 ]]
    [[ $(get "$fixture" 'string(/domain/sysinfo/baseBoard/entry[@name="manufacturer"])') == 'Dell Inc.' ]]
    [[ $(get "$fixture" 'string(/domain/sysinfo/chassis/entry[@name="manufacturer"])') == 'Dell Inc.' ]]
done
[[ $(get generic 'string(/domain/sysinfo/bios/entry[@name="vendor"])') == Generic ]]
[[ $(get generic 'string(/domain/sysinfo/bios/entry[@name="version"])') == A01 ]]
[[ $(get generic 'string(/domain/sysinfo/system/entry[@name="product"])') == 'Development System' ]]
[[ $(get generic 'string(/domain/cpu/model)') == qemu64 ]]
"$cli" xml --disk 'disk&fixture.qcow2' --hardware-profile "$profiles/optiplex-9020.conf" > hardware.xml
virt-xml-validate hardware.xml domain
[[ $(get hardware 'string(/domain/sysinfo/bios/entry[@name="vendor"])') == 'Dell Inc.' ]]
[[ $(get hardware 'string(/domain/sysinfo/system/entry[@name="product"])') == 'OptiPlex 9020' ]]
[[ $(get hardware 'string(/domain/sysinfo/baseBoard/entry[@name="product"])') == 'OptiPlex 9020' ]]
[[ $(get hardware 'string(/domain/cpu/model)') == Haswell-noTSX ]]
if "$cli" xml --disk 'disk&fixture.qcow2' --hardware-profile "$profiles/optiplex-9020.conf" --cpu-model qemu64; then exit 1; fi
if "$cli" xml --disk 'disk&fixture.qcow2' --hardware-profile /nonexistent; then exit 1; fi
