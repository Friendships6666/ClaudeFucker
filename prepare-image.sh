#!/usr/bin/bash
set -euo pipefail
umask 077
script_dir=$(dirname -- "$(realpath -e -- "$0")")
usage() { echo 'Usage: prepare-image.sh TRUSTED_BOOKWORM_BASE.qcow2 NEW_VM_DIRECTORY [--offline] [--with-admin]' >&2; exit 2; }
[[ $# -ge 2 ]] || usage
base=$(realpath -e -- "$1")
dest=$2
shift 2
online=true
network_mode=
admin=false
for option in "$@"; do
  case $option in
    --online|--offline) [[ -z $network_mode ]] || usage; network_mode=$option
      if [[ $option == --offline ]]; then online=false; fi ;;
    --with-admin) [[ $admin == false ]] || usage; admin=true ;;
    *) usage ;;
  esac
done
[[ -f $base && ! -e $dest && ! -L $dest && ! -e ${dest%/}.snapshots && ! -L ${dest%/}.snapshots ]] || { echo 'Need a local base image and a new destination directory' >&2; exit 1; }
[[ -t 0 ]] || { echo 'A terminal is required to set guest passwords' >&2; exit 1; }
ask_password() {
  local repeat
  printf 'New %s password (at least 12 characters): ' "$1" >&2
  IFS= read -rs password
  printf '\nRepeat %s password: ' "$1" >&2
  IFS= read -rs repeat
  printf '\n' >&2
  [[ ${#password} -ge 12 && $password == "$repeat" ]] || { echo 'Password too short or mismatch' >&2; exit 1; }
}
ask_password dev
dev_password=$password
dev_hash=$(printf '%s\n' "$password" | openssl passwd -6 -stdin)
if $admin; then
  ask_password vmadmin
  [[ $password != "$dev_password" ]] || { echo 'Developer and administrator passwords must be different' >&2; exit 1; }
  admin_hash=$(printf '%s\n' "$password" | openssl passwd -6 -stdin)
fi
unset password dev_password
mkdir -m 0700 -- "$dest"
cd -- "$dest"
work=$(mktemp -d -p . .seed.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
qemu-img convert -f qcow2 -O qcow2 "$base" debian.qcow2
qemu-img resize -f qcow2 debian.qcow2 32G
truncate -s 1G exchange.raw
mkfs.fat -F 32 -n CFEXCHANGE exchange.raw >/dev/null
uuid=$(< /proc/sys/kernel/random/uuid)
printf '%s\n' "$uuid" > identity.uuid
mac=02
for ((i=26; i<36; i+=2)); do mac+=:${uuid:i:2}; done
serial=${uuid:0:22}
serial=${serial//-/}
printf 'instance-id: %s\nlocal-hostname: bookworm\ndsmode: local\n' "$uuid" > "$work/meta-data"
{
  printf '%s\n' '#cloud-config' 'timezone: Etc/UTC' 'locale: en_US.UTF-8' 'disable_root: true' 'ssh_pwauth: false' 'users:' \
    '  - name: dev' '    groups: [video, render]' '    sudo: false' '    shell: /bin/bash' \
    '    lock_passwd: false' "    passwd: '$dev_hash'"
  if $admin; then
    printf '%s\n' '  - name: vmadmin' '    groups: [sudo]' "    sudo: ['ALL=(ALL) ALL']" \
      '    shell: /bin/bash' '    lock_passwd: false' "    passwd: '$admin_hash'"
  fi
  printf '%s\n' 'growpart:' '  mode: auto' '  devices: [/]' 'resize_rootfs: true' 'runcmd:' \
    '  - [passwd, -l, root]' \
    '  - |' \
    '    chmod 0700 /home/dev' \
    '    if [ -d /home/vmadmin ]; then chmod 0700 /home/vmadmin; fi' \
    '  - [systemctl, set-default, multi-user.target]' \
    '  - [systemctl, enable, --now, serial-getty@ttyS0.service]' \
    '  - [systemctl, mask, --now, ssh.service, ssh.socket]' \
    '  - |' \
    '    ln -sf /usr/share/zoneinfo/Etc/UTC /etc/localtime' \
    "    printf 'Etc/UTC\\n' > /etc/timezone" \
    "    printf 'LANG=en_US.UTF-8\\nLC_ALL=en_US.UTF-8\\nTZ=UTC\\n' >> /etc/environment" \
    '  - |' \
    '    install -d -m 0755 /exchange' \
    "    printf '/dev/disk/by-id/virtio-E$serial /exchange vfat rw,nosuid,nodev,noexec,nofail,x-systemd.device-timeout=2s,uid=%s,gid=%s,umask=077 0 0\\n' \"\$(id -u dev)\" \"\$(id -g dev)\" >> /etc/fstab" \
    "    if [ -b /dev/disk/by-id/virtio-E$serial ]; then mount /exchange; fi"
} > "$work/user-data"
unset dev_hash admin_hash
if $online; then
  printf '%s\n' 'version: 2' 'ethernets:' '  cf0:' '    match:' "      macaddress: '$mac'" \
    '    set-name: cf0' '    mtu: 1280' '    addresses: [172.30.242.2/30, "fdc1:12::2/64"]' '    routes:' \
    '      - to: 0.0.0.0/0' '        via: 172.30.242.1' '      - to: "::/0"' '        via: "fdc1:12::1"' \
    '    nameservers:' '      addresses: [1.1.1.1, "2606:4700:4700::1111"]' '    dhcp4: false' \
    '    dhcp6: false' '    accept-ra: false' > "$work/network-config"
else
  printf 'version: 2\nethernets: {}\n' > "$work/network-config"
  printf '%s\n' 'bootcmd:' '  - [systemctl, mask, systemd-networkd-wait-online.service]' \
    '  - [systemctl, stop, --no-block, systemd-networkd-wait-online.service]' >> "$work/user-data"
fi
mkisofs -quiet -output seed.iso -volid cidata -joliet -rock "$work"
/usr/bin/bash -p "$script_dir/versions.sh" init-baseline "$PWD"
printf 'Created %s/{debian.qcow2,exchange.raw,identity.uuid,seed.iso}\n' "$PWD"
printf 'Guest MAC: %s\n' "$mac"
