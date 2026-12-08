#!/usr/bin/bash
set -euo pipefail
umask 077
script_dir=$(dirname -- "$(realpath -e -- "$0")")
usage() { echo 'Usage: prepare-image.sh TRUSTED_BOOKWORM_BASE.qcow2 NEW_VM_DIRECTORY [--offline] [--with-admin] [--with-browser]' >&2; exit 2; }
[[ $# -ge 2 ]] || usage
base=$(realpath -e -- "$1")
dest=$2
shift 2
online=true
network_mode=
admin=false
browser=false
for option in "$@"; do
  case $option in
    --online|--offline) [[ -z $network_mode ]] || usage; network_mode=$option
      if [[ $option == --offline ]]; then online=false; fi ;;
    --with-admin) [[ $admin == false ]] || usage; admin=true ;;
    --with-browser) [[ $browser == false ]] || usage; browser=true ;;
    *) usage ;;
  esac
done
! $browser || $online || { echo '--with-browser requires online mode' >&2; exit 2; }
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
if command -v setfacl >/dev/null 2>&1; then
  for q in libvirt-qemu qemu; do
    if id -u "$q" >/dev/null 2>&1; then
      setfacl -m "u:$q:--x" "$dest" 2>/dev/null || true
      break
    fi
  done
fi
cd -- "$dest"
work=$(mktemp -d -p . .seed.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
qemu-img convert -f qcow2 -O qcow2 "$base" debian.qcow2
qemu-img resize -f qcow2 debian.qcow2 32G
truncate -s 1G exchange.raw
mkfs.fat -F 32 -n DATA exchange.raw >/dev/null
uuid=$(< /proc/sys/kernel/random/uuid)
printf '%s\n' "$uuid" > identity.uuid
mac=02
for ((i=26; i<36; i+=2)); do mac+=:${uuid:i:2}; done
hex=${uuid//-/}
ex_serial=${hex:8:16}
hostname=debian-${hex:0:4}
octet3=$(( 1 + 16#${hex:0:2} % 250 ))
host=$(( 10 + 16#${hex:2:2} % 230 ))
ipv4_gw=192.168.$octet3.1
ipv4_guest=192.168.$octet3.$host
ipv6_prefix=fd${hex:4:2}:${hex:6:4}:${hex:10:4}
ipv6_gw=${ipv6_prefix}::1
ipv6_guest=${ipv6_prefix}::1${hex:14:3}
printf 'instance-id: %s\nlocal-hostname: %s\ndsmode: local\n' "$uuid" "$hostname" > "$work/meta-data"
{
  printf '%s\n' '#cloud-config' 'timezone: Etc/UTC' 'locale: C.UTF-8' 'disable_root: true' 'ssh_pwauth: false' 'users:' \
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
    "    printf 'LANG=C.UTF-8\\nLC_ALL=C.UTF-8\\nTZ=UTC\\n' >> /etc/environment" \
    '  - |' \
    '    install -d -m 0755 /exchange' \
    "    printf 'LABEL=DATA /exchange vfat rw,nosuid,nodev,noexec,nofail,x-systemd.device-timeout=2s,uid=%s,gid=%s,umask=077 0 0\\n' \"\$(id -u dev)\" \"\$(id -g dev)\" >> /etc/fstab" \
    "    if [ -e /dev/disk/by-label/DATA ]; then mount /exchange; fi"
  if $browser; then
    printf '%s\n' \
      '  - [apt-get, update]' \
      '  - [env, DEBIAN_FRONTEND=noninteractive, apt-get, install, -y, --no-install-recommends, xserver-xorg-core, xserver-xorg-legacy, xserver-xorg-input-libinput, xserver-xorg-video-fbdev, xserver-xorg-video-vesa, xinit, x11-xserver-utils, openbox, curl, gnupg, ca-certificates, build-essential, clang, lld, cmake, ninja-build, meson, pkg-config, gdb, git, ripgrep, fd-find, jq, vim, tree, htop, unzip, zip, xz-utils, rsync, wget, openssh-client, python3, python3-pip, python3-venv, python3-dev, sqlite3, libsqlite3-dev, libssl-dev, zlib1g-dev]' \
      '  - |' \
      '    node_tar=$(curl -fsSL https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt | awk "/linux-x64\\.tar\\.xz$/{print \$2; exit}")' \
      '    curl -fsSL "https://nodejs.org/dist/latest-v24.x/$node_tar" | tar -xJ -C /usr/local --strip-components=1' \
      '    go_ver=$(curl -fsSL "https://go.dev/VERSION?m=text" | head -n1)' \
      '    rm -rf /usr/local/go' \
      '    curl -fsSL "https://go.dev/dl/${go_ver}.linux-amd64.tar.gz" | tar -xz -C /usr/local' \
      '    su - dev -c '\''curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal'\''' \
      '    su - dev -c '\''curl -fsSL https://astral.sh/uv/install.sh | sh'\''' \
      '    su - dev -c '\''mkdir -p ~/.npm-global ~/.local/bin ~/go ~/.cargo'\''' \
      "    printf '\\nexport NPM_CONFIG_PREFIX=\"\$HOME/.npm-global\"\\nexport GOPATH=\"\$HOME/go\"\\nexport CARGO_HOME=\"\$HOME/.cargo\"\\nexport PATH=\"/usr/local/go/bin:\$HOME/.npm-global/bin:\$HOME/.local/bin:\$HOME/go/bin:\$HOME/.cargo/bin:\$PATH\"\\n' >> /home/dev/.bashrc" \
      '  - |' \
      '    install -d -m 0755 /etc/apt/keyrings' \
      '    curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | gpg --dearmor -o /etc/apt/keyrings/google-chrome.gpg' \
      "    printf 'deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main\\n' > /etc/apt/sources.list.d/google-chrome.list" \
      '    apt-get update' \
      '    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends google-chrome-stable' \
      '  - |' \
      '    install -d -m 0755 /etc/X11' \
      "    printf 'allowed_users=anybody\\nneeds_root_rights=yes\\n' > /etc/X11/Xwrapper.config" \
      "    cat <<'EOF' > /usr/local/bin/start-display" \
      '    #!/usr/bin/bash' \
      '    set -euo pipefail' \
      '    url=${1:-about:blank}' \
      '    pkill -9 -u "$(id -u)" -x xinit || true' \
      '    pkill -9 -u "$(id -u)" -x Xorg || true' \
      '    pkill -9 -u "$(id -u)" -x openbox || true' \
      "    cat <<'XINIT' > /tmp/.cf-xinitrc" \
      '    #!/usr/bin/bash' \
      '    xrandr --output Virtual-1 --mode 1280x800 2>/dev/null || xrandr -s 1280x800 2>/dev/null || true' \
      '    openbox >/tmp/openbox.log 2>&1 &' \
      '    exec google-chrome --no-first-run --no-default-browser-check --disable-gpu --window-size=1280,800 "${CF_START_URL:-about:blank}" >/tmp/chrome.log 2>&1' \
      '    XINIT' \
      '    chmod 0700 /tmp/.cf-xinitrc' \
      '    exec env CF_START_URL="$url" xinit /tmp/.cf-xinitrc -- :0 vt7 -nolisten tcp >/tmp/xorg.log 2>&1' \
      '    EOF' \
      '    chmod 0755 /usr/local/bin/start-display'
  fi
  printf '%s\n' '  - [sh, -c, "chmod 0600 /var/log/cloud-init*.log 2>/dev/null || true"]'
} > "$work/user-data"
unset dev_hash admin_hash
if $online; then
  printf '%s\n' 'version: 2' 'ethernets:' '  eth0:' '    match:' "      macaddress: '$mac'" \
    '    set-name: eth0' '    mtu: 1500' "    addresses: [$ipv4_guest/24, \"$ipv6_guest/64\"]" '    routes:' \
    '      - to: 0.0.0.0/0' "        via: $ipv4_gw" '      - to: "::/0"' "        via: \"$ipv6_gw\"" \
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
