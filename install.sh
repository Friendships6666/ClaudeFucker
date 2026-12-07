#!/usr/bin/bash
set -euo pipefail

# ClaudeFucker 交互式一键安装与配置引导脚本（简体中文）

script_dir=$(dirname -- "$(realpath -e -- "$0")")
cd -- "$script_dir"

if [[ -t 1 ]]; then
  C_BLUE='\033[1;38;2;56;189;248m'
  C_GREEN='\033[1;38;2;74;222;128m'
  C_YELLOW='\033[1;38;2;250;204;21m'
  C_RED='\033[1;38;2;255;45;55m'
  C_DIM='\033[38;5;244m'
  C_BOLD='\033[1;97m'
  C_RESET='\033[0m'
else
  C_BLUE='' C_GREEN='' C_YELLOW='' C_RED='' C_DIM='' C_BOLD='' C_RESET=''
fi

info() { printf "${C_BLUE}  >> [信息]${C_RESET} %s\n" "$*"; }
ok()   { printf "${C_GREEN}  [OK]${C_RESET} %s\n" "$*"; }
warn() { printf "${C_YELLOW}  [!]${C_RESET} %s\n" "$*"; }
err()  { printf "${C_RED}  [X]${C_RESET} %s\n" "$*" >&2; }

ask_yn() {
  local prompt=$1 default=${2:-Y} ans
  while true; do
    if [[ $default == Y ]]; then
      printf "${C_BOLD}  ? %s${C_RESET} ${C_DIM}[Y/n]${C_RESET}: " "$prompt"
      read -r ans
      ans=${ans:-Y}
    else
      printf "${C_BOLD}  ? %s${C_RESET} ${C_DIM}[y/N]${C_RESET}: " "$prompt"
      read -r ans
      ans=${ans:-N}
    fi
    case $ans in
      [Yy]|[Yy][Ee][Ss]) return 0 ;;
      [Nn]|[Nn][Oo]) return 1 ;;
      *) warn "请输入 y 或 n。" ;;
    esac
  done
}

clear 2>/dev/null || true
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╔════════════════════════════════════════════════════════════════════════╗\033[0m' \
  '  \033[1;38;2;56;189;248m║                                                                        ║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;125;35m ██████╗██╗      █████╗ ██╗   ██╗██████╗ ███████╗\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;125;35m██╔════╝██║     ██╔══██╗██║   ██║██╔══██╗██╔════╝\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;125;35m██║     ██║     ███████║██║   ██║██║  ██║█████╗  \033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;125;35m██║     ██║     ██╔══██║██║   ██║██║  ██║██╔══╝  \033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;125;35m╚██████╗███████╗██║  ██║╚██████╔╝██████╔╝███████╗\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;125;35m ╚═════╝╚══════╝╚═╝  ╚═╝ ╚═════╝ ╚═════╝ ╚══════╝\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;45;55m███████╗██╗   ██╗ ██████╗██╗  ██╗███████╗██████╗ \033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;45;55m██╔════╝██║   ██║██╔════╝██║ ██╔╝██╔════╝██╔══██╗\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;45;55m█████╗  ██║   ██║██║     █████╔╝ █████╗  ██████╔╝\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;45;55m██╔══╝  ██║   ██║██║     ██╔═██╗ ██╔══╝  ██╔══██╗\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;45;55m██║     ╚██████╔╝╚██████╗██║  ██╗███████╗██║  ██║\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m           \033[1;38;2;255;45;55m╚═╝      ╚═════╝  ╚═════╝╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝\033[0m            \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m║                                                                        ║\033[0m' \
  '  \033[1;38;2;56;189;248m║\033[0m       \033[1;97m强隔离 Debian 12 虚拟机管理器 | 交互式安装向导（简体中文）\033[0m       \033[1;38;2;56;189;248m║\033[0m' \
  '  \033[1;38;2;56;189;248m╚════════════════════════════════════════════════════════════════════════╝\033[0m'

echo
printf '%b\n' \
  '  \033[1;38;2;74;222;128m╭─【透明说明：项目文件局部存放 / 宿主机最小改动】────────────────────────╮\033[0m' \
  '  \033[1;38;2;74;222;128m│\033[0m\033[1;97m  * 编译产物(build/)、磁盘(images/)与快照仅保存在当前项目文件夹内\033[0m       \033[1;38;2;74;222;128m│\033[0m' \
  '  \033[1;38;2;74;222;128m│\033[0m\033[1;97m  * 宿主机仅涉及：依赖包、libvirt服务、父目录--x与/etc/claudefucker\033[0m     \033[1;38;2;74;222;128m│\033[0m' \
  '  \033[1;38;2;74;222;128m│\033[0m\033[1;97m  * 绝不往 /usr/bin 写程序，不改动宿主机原有网络与防火墙规则\033[0m            \033[1;38;2;74;222;128m│\033[0m' \
  '  \033[1;38;2;74;222;128m╰────────────────────────────────────────────────────────────────────────╯\033[0m'

printf '%b\n' \
  '' \
  '  \033[38;5;244m引导流程：1.安装依赖  2.编译测试  3.目录ACL  4.主网卡与WireGuard  5.基础镜像\033[0m' \
  ''

[[ -t 0 ]] || { err "请在交互式终端中运行此安装脚本。"; exit 1; }

if [[ $EUID == 0 ]]; then
  warn "检测到你直接以 root 运行本脚本。建议用普通用户运行（需要权限时会自动调用 sudo）。"
fi

run_sudo() {
  if [[ $EUID == 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

# ----------------------------------------------------------------------
# 第 1 步：依赖安装与 libvirt 服务
# ----------------------------------------------------------------------
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╭────────────────────────────────────────────────────────────────────────╮\033[0m' \
  '  \033[1;38;2;56;189;248m│\033[0m\033[1;38;2;192;132;252m  [STEP 1/5] \033[0m\033[1;97m检查并安装运行依赖与 libvirt 服务\033[0m                          \033[1;38;2;56;189;248m│\033[0m' \
  '  \033[1;38;2;56;189;248m╰────────────────────────────────────────────────────────────────────────╯\033[0m'
cat <<'MSG'
说明：
  - qemu / libvirt：提供 KVM 硬件虚拟化与域管理
  - tigervnc：用于在宿主机以纯像素流打开虚拟机内 Chrome，不泄露宿主机浏览器指纹
  - wireguard-tools / nftables / iproute2 / jq / socat：实现严格网络命名空间隔离
  - gcc / cmake / pkgconf / libxml2：编译 C++20 管理器
  - cdrtools / openssl / acl / dosfstools / mtools：生成 cloud-init 种子与 FAT32 交换盘
MSG

if command -v pacman >/dev/null 2>&1; then
  info "检测到 Arch / CachyOS 系发行版（pacman）"
  pkgs=(
    gcc cmake pkgconf libvirt libxml2 qemu-desktop cdrtools
    openssl acl dosfstools mtools tigervnc
    nftables wireguard-tools iproute2 jq socat curl tar
  )
  missing=()
  for p in "${pkgs[@]}"; do
    if [[ $p == qemu-desktop ]] && command -v qemu-system-x86_64 >/dev/null 2>&1; then
      continue
    fi
    if ! pacman -Qi "$p" >/dev/null 2>&1; then
      missing+=("$p")
    fi
  done
  if [[ ${#missing[@]} == 0 ]]; then
    ok "所有运行依赖均已安装（含 qemu-system-x86_64），无需重复安装。"
  else
    warn "检测到缺失依赖：${missing[*]}"
    if ask_yn "是否使用 pacman -Syu --needed 自动同步并安装缺失依赖？" Y; then
      run_sudo pacman -Syu --needed "${missing[@]}"
      ok "缺失依赖包已全部安装。"
    else
      warn "已跳过依赖安装，请确保上述软件包均已存在。"
    fi
  fi
elif command -v apt-get >/dev/null 2>&1; then
  info "检测到 Debian / Ubuntu 系发行版（apt-get）"
  pkgs=(
    g++ cmake pkg-config libvirt-dev libxml2-dev qemu-system-x86
    libvirt-daemon-system libvirt-clients genisoimage openssl acl
    dosfstools mtools tigervnc-viewer nftables wireguard-tools
    iproute2 jq socat curl tar
  )
  if ask_yn "是否使用 apt-get 自动安装/补齐以上依赖包？" Y; then
    run_sudo apt-get update
    run_sudo apt-get install -y --no-install-recommends "${pkgs[@]}"
    ok "依赖包已全部就绪。"
  else
    warn "已跳过依赖安装，请确保上述软件包均已存在。"
  fi
elif command -v dnf >/dev/null 2>&1; then
  info "检测到 Fedora / RHEL 系发行版（dnf）"
  pkgs=(
    gcc-c++ cmake pkgconf-pkg-config libvirt-devel libxml2-devel
    qemu-kvm libvirt genisoimage openssl acl dosfstools mtools
    tigervnc nftables wireguard-tools iproute jq socat curl tar
  )
  if ask_yn "是否使用 dnf 自动安装/补齐以上依赖包？" Y; then
    run_sudo dnf install -y "${pkgs[@]}"
    ok "依赖包已全部就绪。"
  else
    warn "已跳过依赖安装，请确保上述软件包均已存在。"
  fi
elif command -v zypper >/dev/null 2>&1; then
  info "检测到 openSUSE 系发行版（zypper）"
  pkgs=(
    gcc-c++ cmake pkg-config libvirt-devel libxml2-devel
    qemu-x86 libvirt mkisofs openssl acl dosfstools mtools
    tigervnc nftables wireguard-tools iproute2 jq socat curl tar
  )
  if ask_yn "是否使用 zypper 自动安装/补齐以上依赖包？" Y; then
    run_sudo zypper install -y "${pkgs[@]}"
    ok "依赖包已全部就绪。"
  else
    warn "已跳过依赖安装，请确保上述软件包均已存在。"
  fi
else
  warn "未识别到 pacman / apt-get / dnf / zypper，请手动安装等价依赖包后继续。"
  ask_yn "确认已手动安装所需依赖并继续？" Y || exit 1
fi

info "正在确保 libvirt 服务已启动..."
if command -v systemctl >/dev/null 2>&1; then
  if systemctl list-unit-files virtqemud.socket >/dev/null 2>&1; then
    run_sudo systemctl enable --now virtqemud.socket
    ok "virtqemud.socket 已运行。"
  elif systemctl list-unit-files libvirtd.socket >/dev/null 2>&1; then
    run_sudo systemctl enable --now libvirtd.socket
    ok "libvirtd.socket 已运行。"
  elif systemctl list-unit-files libvirtd.service >/dev/null 2>&1; then
    run_sudo systemctl enable --now libvirtd.service
    ok "libvirtd.service 已运行。"
  else
    warn "未找到 virtqemud/libvirtd systemd 单元，请确认 libvirt 服务已启动。"
  fi
else
  warn "未检测到 systemctl，请确保 libvirtd/virtqemud 已手动启动。"
fi

# ----------------------------------------------------------------------
# 第 2 步：编译与策略测试
# ----------------------------------------------------------------------
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╭────────────────────────────────────────────────────────────────────────╮\033[0m' \
  '  \033[1;38;2;56;189;248m│\033[0m\033[1;38;2;192;132;252m  [STEP 2/5] \033[0m\033[1;97m编译主程序并执行策略自检\033[0m                                   \033[1;38;2;56;189;248m│\033[0m' \
  '  \033[1;38;2;56;189;248m╰────────────────────────────────────────────────────────────────────────╯\033[0m'
if [[ ! -f "$script_dir/CMakeLists.txt" ]]; then
  info "当前目录未检测到源码，正在从 GitHub 自动拉取 ClaudeFucker 最新源码..."
  tmp_tar=$(mktemp)
  curl -fL --progress-bar -o "$tmp_tar" "https://github.com/Friendships6666/ClaudeFucker/archive/refs/heads/main.tar.gz"
  tar -xzf "$tmp_tar" -C "$script_dir" --strip-components=1 --exclude='*/install.sh'
  rm -f "$tmp_tar"
  chmod +x "$script_dir"/*.sh 2>/dev/null || true
  ok "源码已拉取到当前目录：$script_dir"
fi

cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
ok "编译与域策略测试全部通过。"

if [[ -e /dev/kvm ]]; then
  run_sudo ./build/claudefucker doctor
else
  warn "未检测到 /dev/kvm，请确认已在 BIOS 中开启虚拟化（VT-x / AMD-V）。"
fi

# ----------------------------------------------------------------------
# 第 3 步：目录最小遍历权限（ACL）
# ----------------------------------------------------------------------
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╭────────────────────────────────────────────────────────────────────────╮\033[0m' \
  '  \033[1;38;2;56;189;248m│\033[0m\033[1;38;2;192;132;252m  [STEP 3/5] \033[0m\033[1;97m配置 QEMU 最小目录遍历权限 (ACL)\033[0m                           \033[1;38;2;56;189;248m│\033[0m' \
  '  \033[1;38;2;56;189;248m╰────────────────────────────────────────────────────────────────────────╯\033[0m'
cat <<'MSG'
说明：
  QEMU 进程以 libvirt-qemu/qemu 用户运行，需要穿过项目父目录才能读取磁盘镜像。
  我们仅授予最精简的遍历权限（--x，不可列出目录内容），绝不把家目录设为全局可读。
MSG
qemu_user=""
for candidate in libvirt-qemu qemu; do
  if id -u "$candidate" >/dev/null 2>&1; then
    qemu_user=$candidate
    break
  fi
done
if [[ -n $qemu_user ]]; then
  acl_targets=()
  cur="$script_dir"
  while [[ $cur != / ]]; do
    acl_targets+=("$cur")
    cur=$(dirname -- "$cur")
  done
  for ((i=${#acl_targets[@]}-1; i>=0; i--)); do
    run_sudo setfacl -m "u:$qemu_user:--x" "${acl_targets[$i]}"
  done
  if [[ -d "$script_dir/images" ]]; then
    run_sudo setfacl -m "u:$qemu_user:--x" "$script_dir/images"
  fi
  ok "已为父目录与项目目录配置 $qemu_user:--x 遍历权限。"
else
  warn "系统中暂无 libvirt-qemu/qemu 用户，已跳过 ACL 设置。"
fi

# ----------------------------------------------------------------------
# 第 4 步：宿主机主网卡识别与 WireGuard 出口配置
# ----------------------------------------------------------------------
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╭────────────────────────────────────────────────────────────────────────╮\033[0m' \
  '  \033[1;38;2;56;189;248m│\033[0m\033[1;38;2;192;132;252m  [STEP 4/5] \033[0m\033[1;97m识别宿主机主网卡并配置 WireGuard 单一出口\033[0m                  \033[1;38;2;56;189;248m│\033[0m' \
  '  \033[1;38;2;56;189;248m╰────────────────────────────────────────────────────────────────────────╯\033[0m'
cat <<'MSG'
说明：
  虚拟机默认联网（不联网请用 --offline）。为了防止客体内程序扫描物理机内网或暴露真实 IP，
  本项目强制把虚拟机流量关进独立网络命名空间，并经由单一 WireGuard 出口出网。
  下面先识别宿主机当前主要使用的物理网卡，以便确认外层出网路径：
MSG

default_iface=$(ip -4 route show default 2>/dev/null | awk 'NR==1{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}')
mapfile -t ifaces < <(ip -o link show up | awk -F': ' '{print $2}' | cut -d@ -f1 | grep -vE '^(lo|cf12.*|virbr.*|docker.*|br-.*|veth.*)$' || true)

if [[ ${#ifaces[@]} -gt 0 ]]; then
  echo "检测到以下可用宿主机网卡："
  idx=1
  for nic in "${ifaces[@]}"; do
    v4=$(ip -4 -o addr show dev "$nic" 2>/dev/null | awk '{print $4}' | paste -sd, -)
    mark=""
    [[ $nic == "$default_iface" ]] && mark=" [当前默认主出口]"
    printf "  %d) %-14s (IPv4: %s)%s\n" "$idx" "$nic" "${v4:-无}" "$mark"
    ((idx++))
  done
  read -rp "请选择主要使用的物理网卡编号 [默认 1]: " nic_choice
  nic_choice=${nic_choice:-1}
  if [[ $nic_choice =~ ^[0-9]+$ ]] && (( nic_choice >= 1 && nic_choice <= ${#ifaces[@]} )); then
    selected_nic=${ifaces[$((nic_choice - 1))]}
    ok "已选定宿主机主要出网网卡：$selected_nic（WireGuard 外层加密流量将通过宿主机路由经此网卡发出）。"
  else
    warn "输入编号无效，将使用宿主机默认路由网卡：${default_iface:-自动}"
  fi
else
  warn "未检测到常规 UP 状态物理网卡，请确保宿主机网络已连接。"
fi
echo

configure_wg=false
if [[ -f /etc/claudefucker/exit.conf && -f /etc/claudefucker/exit.params ]]; then
  ok "检测到 /etc/claudefucker/exit.conf 与 exit.params 已存在。"
  if ask_yn "是否需要重新覆盖配置 WireGuard 出口？" N; then
    configure_wg=true
  fi
else
  warn "未检测到 /etc/claudefucker/exit.conf 与 exit.params。"
  warn "为防止虚拟机流量泄露物理机真实 IP 或扫描内网，本向导【强制要求】配置 WireGuard 出口！"
  configure_wg=true
fi

if $configure_wg; then
  cat <<'WG_HELP'

什么是 WireGuard？为什么必须配置？
  - WireGuard 是 Linux 内核原生的轻量级加密隧道（VPN）。
  - 本项目会把虚拟机所有 IPv4/IPv6 流量强制锁死进这条加密隧道，发往你的海外节点再访问公网；
    即使外部突然断网，流量也会直接阻断，绝不会回退到物理机直连。

配置要求（不可跳过）：
  1. 准备一份由你的 WireGuard 服务端生成的客户端配置文件（支持直接导入 wg-quick 配置，
     脚本会自动剥离 Address/DNS 等字段），其中 [Peer] 只能有一个节点且包含：
     AllowedIPs = 0.0.0.0/0, ::/0
  2. 准备好服务端分配的隧道 IPv4/CIDR 与 IPv6/CIDR（例如 10.20.30.2/32 与 fdc1:30::2/128）。
  （如暂时还没有 WireGuard 配置文件，请按 Ctrl+C 退出，准备好后再重新运行 ./install.sh）
WG_HELP
  while true; do
    read -rp "请输入 WireGuard 客户端配置文件路径（支持绝对或相对路径）: " wg_src
    if [[ -z $wg_src || ! -f $wg_src ]]; then
      err "找不到文件：${wg_src:-<空>}，请重新输入（按 Ctrl+C 可中止安装）。"
      continue
    fi
    if ! grep -qi '\[Interface\]' "$wg_src" || ! grep -qi '\[Peer\]' "$wg_src"; then
      err "文件格式不正确：缺少 [Interface] 或 [Peer] 段。"
      continue
    fi
    if ! grep -q '0\.0\.0\.0/0' "$wg_src" || ! grep -q '::/0' "$wg_src"; then
      err "安全策略拒绝：配置文件中的 AllowedIPs 必须同时包含 0.0.0.0/0 和 ::/0（双栈全局锁死）。"
      continue
    fi
    if grep -qiE '^\s*(Address|DNS|MTU|PostUp|PostDown|Table|SaveConfig)\s*=' "$wg_src"; then
      warn "检测到 wg-quick 字段（如 Address/DNS），将自动剥离生成原生 wg setconf 格式。"
    fi
    read -rp "请输入服务端分配的隧道 IPv4/CIDR（例如 10.20.30.2/32）: " wg_v4
    read -rp "请输入服务端分配的隧道 IPv6/CIDR（例如 fdc1:30::2/128）: " wg_v6
    if [[ ! $wg_v4 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ || ! $wg_v6 == *:*/* ]]; then
      err "IPv4 或 IPv6 CIDR 格式不正确，请重试。"
      continue
    fi
    tmp_conf=$(mktemp)
    grep -viE '^\s*(Address|DNS|MTU|PostUp|PostDown|Table|SaveConfig)\s*=' "$wg_src" > "$tmp_conf"
    run_sudo install -d -o root -g root -m 0700 /etc/claudefucker
    run_sudo install -o root -g root -m 0600 "$tmp_conf" /etc/claudefucker/exit.conf
    rm -f "$tmp_conf"
    printf '%s %s 8080\n' "$wg_v4" "$wg_v6" | run_sudo tee /etc/claudefucker/exit.params >/dev/null
    run_sudo chmod 0600 /etc/claudefucker/exit.params
    run_sudo chown root:root /etc/claudefucker/exit.params
    ok "已安全写入 /etc/claudefucker/exit.conf 与 exit.params（权限 0600）。"
    break
  done
fi

# ----------------------------------------------------------------------
# 第 5 步：检查/准备基础镜像与 initial 基准
# ----------------------------------------------------------------------
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╭────────────────────────────────────────────────────────────────────────╮\033[0m' \
  '  \033[1;38;2;56;189;248m│\033[0m\033[1;38;2;192;132;252m  [STEP 5/5] \033[0m\033[1;97m准备 Debian 12 基础镜像与 initial 基准实例\033[0m                 \033[1;38;2;56;189;248m│\033[0m' \
  '  \033[1;38;2;56;189;248m╰────────────────────────────────────────────────────────────────────────╯\033[0m'
mkdir -p "$script_dir/images"
base_img="$script_dir/images/debian-12-generic-amd64.qcow2"
if [[ ! -f $base_img ]]; then
  warn "未在 images/ 下找到 debian-12-generic-amd64.qcow2。"
  if ask_yn "是否立即从 Debian 官方源下载 debian-12-generic-amd64.qcow2（约 420 MB）？" Y; then
    curl -fL --progress-bar -o "$base_img" "https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-generic-amd64.qcow2"
    ok "基础镜像下载完成：$base_img"
  else
    warn "已跳过下载，请稍后自行下载放入 $base_img。"
  fi
else
  ok "已存在基础镜像：$base_img"
fi

if [[ -d "$script_dir/images/local" ]]; then
  ok "已存在基准实例目录 images/local（可通过 ./build/claudefucker snapshots images/local 查看）。"
elif [[ -f $base_img ]]; then
  if ask_yn "是否现在初始化基准实例 images/local（建议启用 Chrome 像素流支持）？" Y; then
    if [[ -f /etc/claudefucker/exit.conf ]] && ask_yn "初始化时是否附加 --with-browser（首次开机自动安装 Chrome 与像素流）？" Y; then
      ./prepare-image.sh "$base_img" "$script_dir/images/local" --with-browser
    else
      ./prepare-image.sh "$base_img" "$script_dir/images/local"
    fi
    if [[ -n ${qemu_user:-} ]]; then
      run_sudo setfacl -m "u:$qemu_user:--x" "$script_dir/images/local"
    fi
    ok "基准实例 images/local 初始化完成！"
  fi
fi

echo
printf '%b\n' \
  '  \033[1;38;2;74;222;128m╔════════════════════════════════════════════════════════════════════════╗\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;38;2;74;222;128m  [OK] 安装与引导全部完成！日常使用只需记住以下 5 条命令：\033[0m              \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m╠════════════════════════════════════════════════════════════════════════╣\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;38;2;56;189;248m  1. 从不可变 initial 克隆新工作实例（推荐）：\033[0m                          \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;97m     sudo ./build/claudefucker fork images/local initial images/work1\033[0m   \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;38;2;56;189;248m  2. 启动虚拟机（默认自动联网；离线请加 --offline）：\033[0m                   \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;97m     sudo ./build/claudefucker start --disk images/work1/debian.qcow2 \\\033[0m \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;97m       --seed images/work1/seed.iso --cpus 4 --memory 4096\033[0m              \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;38;2;56;189;248m  3. 进入串口控制台（退出输 exit，脱离窗口按 Ctrl+]）：\033[0m                 \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;97m     sudo ./build/claudefucker console\033[0m                                  \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;38;2;56;189;248m  4. 一键打开像素流浏览器（先在串口跑 start-display URL）：\033[0m             \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;97m     sudo ./build/claudefucker display\033[0m                                  \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;38;2;56;189;248m  5. 安全关机与状态查看：\033[0m                                               \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m║\033[0m\033[1;97m     sudo ./build/claudefucker stop && ./build/claudefucker status\033[0m      \033[1;38;2;74;222;128m║\033[0m' \
  '  \033[1;38;2;74;222;128m╚════════════════════════════════════════════════════════════════════════╝\033[0m'
echo
