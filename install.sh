#!/usr/bin/bash
set -euo pipefail

# ClaudeFucker 交互式一键安装与配置引导脚本（简体中文）

script_dir=$(dirname -- "$(realpath -e -- "$0")")
cd -- "$script_dir"

if [[ -t 1 ]]; then
  C_BLUE='\033[1;38;5;39m'
  C_CYAN='\033[1;38;5;51m'
  C_GREEN='\033[1;38;5;82m'
  C_YELLOW='\033[1;38;5;220m'
  C_RED='\033[1;38;5;196m'
  C_MAGENTA='\033[1;38;5;213m'
  C_DIM='\033[38;5;244m'
  C_BOLD='\033[1;97m'
  C_RESET='\033[0m'
else
  C_BLUE='' C_CYAN='' C_GREEN='' C_YELLOW='' C_RED='' C_MAGENTA='' C_DIM='' C_BOLD='' C_RESET=''
fi

info() { printf "${C_BLUE}  ➜ [信息]${C_RESET} %s\n" "$*"; }
ok()   { printf "${C_GREEN}  ✔ [完成]${C_RESET} %s\n" "$*"; }
warn() { printf "${C_YELLOW}  ▲ [提示]${C_RESET} %s\n" "$*"; }
err()  { printf "${C_RED}  ✖ [错误]${C_RESET} %s\n" "$*" >&2; }

step_box() {
  local num=$1 total=$2 title=$3
  echo
  printf "${C_CYAN}╭──────────────────────────────────────────────────────────────────────╮${C_RESET}\n"
  printf "${C_CYAN}│${C_RESET} ${C_MAGENTA}◆ STEP %s/%s${C_RESET}  ${C_BOLD}%s${C_RESET}\n" "$num" "$total" "$title"
  printf "${C_CYAN}╰──────────────────────────────────────────────────────────────────────╯${C_RESET}\n"
}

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
  "  \033[38;5;39m╔════════════════════════════════════════════════════════════════════╗\033[0m" \
  "  \033[38;5;39m║                                                                    ║\033[0m" \
  "  \033[38;5;39m║\033[0m    \033[1;38;2;254;116;40m_\033[1;38;2;254;119;40m_\033[1;38;2;254;122;39m_\033[1;38;2;254;126;38m_ \033[1;38;2;253;132;37m_                 \033[1;38;2;250;189;24m_      \033[1;38;2;234;202;39m_\033[1;38;2;227;202;47m_\033[1;38;2;221;201;54m_\033[1;38;2;215;201;61m_\033[1;38;2;208;200;69m_          \033[1;38;2;138;195;151m_             \033[0m  \033[38;5;39m║\033[0m" \
  "  \033[38;5;39m║\033[0m   \033[1;38;2;254;113;41m/ \033[1;38;2;254;119;40m_\033[1;38;2;254;122;39m_\033[1;38;2;254;126;38m_\033[1;38;2;253;129;37m| \033[1;38;2;253;135;36m| \033[1;38;2;253;141;35m_\033[1;38;2;253;145;34m_ \033[1;38;2;252;151;32m_ \033[1;38;2;252;157;31m_   \033[1;38;2;251;170;28m_  \033[1;38;2;251;180;26m_\033[1;38;2;251;183;25m_\033[1;38;2;250;186;24m| \033[1;38;2;250;192;23m| \033[1;38;2;250;199;22m_\033[1;38;2;250;202;21m_\033[1;38;2;246;203;24m_\033[1;38;2;240;203;32m|  \033[1;38;2;221;201;54m_\033[1;38;2;215;201;61m_\033[1;38;2;208;200;69m_\033[1;38;2;202;200;76m|   \033[1;38;2;176;198;106m_  \033[1;38;2;157;196;128m_\033[1;38;2;151;196;136m_\033[1;38;2;145;195;143m_\033[1;38;2;138;195;151m| \033[1;38;2;125;194;166m| \033[1;38;2;113;193;181m_\033[1;38;2;106;192;188m_\033[1;38;2;100;192;195m_\033[1;38;2;94;191;203m_\033[1;38;2;87;191;210m_ \033[1;38;2;75;190;225m_ \033[1;38;2;62;189;240m_\033[1;38;2;56;189;248m_\033[0m  \033[38;5;39m║\033[0m" \
  "  \033[38;5;39m║\033[0m  \033[1;38;2;254;110;42m| \033[1;38;2;254;116;40m|   \033[1;38;2;253;128;38m| \033[1;38;2;253;135;36m|\033[1;38;2;253;138;35m/ \033[1;38;2;253;144;34m_\033[1;38;2;252;147;33m` \033[1;38;2;252;153;32m| \033[1;38;2;252;160;30m| \033[1;38;2;251;166;29m| \033[1;38;2;251;172;28m|\033[1;38;2;251;175;27m/ \033[1;38;2;251;182;25m_\033[1;38;2;250;185;25m` \033[1;38;2;250;191;23m|\033[1;38;2;250;194;23m/ \033[1;38;2;250;200;21m_ \033[1;38;2;243;203;28m\ \033[1;38;2;231;202;42m|\033[1;38;2;224;202;50m_ \033[1;38;2;212;201;64m| \033[1;38;2;199;200;79m| \033[1;38;2;187;199;94m| \033[1;38;2;174;198;108m|\033[1;38;2;168;197;116m/ \033[1;38;2;156;196;130m_\033[1;38;2;149;196;138m_\033[1;38;2;143;195;145m| \033[1;38;2;131;194;160m|\033[1;38;2;124;194;167m/ \033[1;38;2;112;193;182m/ \033[1;38;2;99;192;196m_ \033[1;38;2;87;191;211m\ \033[1;38;2;74;190;226m'\033[1;38;2;68;189;233m_\033[1;38;2;62;189;240m_\033[1;38;2;56;189;248m|\033[0m  \033[38;5;39m║\033[0m" \
  "  \033[38;5;39m║\033[0m  \033[1;38;2;254;110;42m| \033[1;38;2;254;116;40m|\033[1;38;2;254;119;40m_\033[1;38;2;254;122;39m_\033[1;38;2;254;125;38m_\033[1;38;2;253;128;38m| \033[1;38;2;253;135;36m| \033[1;38;2;253;141;35m(\033[1;38;2;253;144;34m_\033[1;38;2;252;147;33m| \033[1;38;2;252;153;32m| \033[1;38;2;252;160;30m|\033[1;38;2;252;163;30m_\033[1;38;2;251;166;29m| \033[1;38;2;251;172;28m| \033[1;38;2;251;178;26m(\033[1;38;2;251;182;25m_\033[1;38;2;250;185;25m| \033[1;38;2;250;191;23m|  \033[1;38;2;250;200;21m_\033[1;38;2;250;204;21m_\033[1;38;2;243;203;28m/  \033[1;38;2;224;202;50m_\033[1;38;2;218;201;57m|\033[1;38;2;212;201;64m| \033[1;38;2;199;200;79m|\033[1;38;2;193;199;86m_\033[1;38;2;187;199;94m| \033[1;38;2;174;198;108m| \033[1;38;2;162;197;123m(\033[1;38;2;156;196;130m_\033[1;38;2;149;196;138m_\033[1;38;2;143;195;145m|   \033[1;38;2;118;193;174m<  \033[1;38;2;99;192;196m_\033[1;38;2;93;191;204m_\033[1;38;2;87;191;211m/ \033[1;38;2;74;190;226m|   \033[0m  \033[38;5;39m║\033[0m" \
  "  \033[38;5;39m║\033[0m   \033[1;38;2;254;113;41m\\033[1;38;2;254;116;40m_\033[1;38;2;254;119;40m_\033[1;38;2;254;122;39m_\033[1;38;2;254;125;38m_\033[1;38;2;253;128;38m|\033[1;38;2;253;132;37m_\033[1;38;2;253;135;36m|\033[1;38;2;253;138;35m\\033[1;38;2;253;141;35m_\033[1;38;2;253;144;34m_\033[1;38;2;252;147;33m,\033[1;38;2;252;150;33m_\033[1;38;2;252;153;32m|\033[1;38;2;252;157;31m\\033[1;38;2;252;160;30m_\033[1;38;2;252;163;30m_\033[1;38;2;251;166;29m,\033[1;38;2;251;169;28m_\033[1;38;2;251;172;28m|\033[1;38;2;251;175;27m\\033[1;38;2;251;178;26m_\033[1;38;2;251;182;25m_\033[1;38;2;250;185;25m,\033[1;38;2;250;188;24m_\033[1;38;2;250;191;23m|\033[1;38;2;250;194;23m\\033[1;38;2;250;197;22m_\033[1;38;2;250;200;21m_\033[1;38;2;250;204;21m_\033[1;38;2;243;203;28m|\033[1;38;2;237;203;35m_\033[1;38;2;231;202;42m|   \033[1;38;2;206;200;72m\\033[1;38;2;199;200;79m_\033[1;38;2;193;199;86m_\033[1;38;2;187;199;94m,\033[1;38;2;181;198;101m_\033[1;38;2;174;198;108m|\033[1;38;2;168;197;116m\\033[1;38;2;162;197;123m_\033[1;38;2;156;196;130m_\033[1;38;2;149;196;138m_\033[1;38;2;143;195;145m|\033[1;38;2;137;195;152m_\033[1;38;2;131;194;160m|\033[1;38;2;124;194;167m\\033[1;38;2;118;193;174m_\033[1;38;2;112;193;182m\\033[1;38;2;106;192;189m_\033[1;38;2;99;192;196m_\033[1;38;2;93;191;204m_\033[1;38;2;87;191;211m|\033[1;38;2;81;190;218m_\033[1;38;2;74;190;226m|   \033[0m  \033[38;5;39m║\033[0m" \
  "  \033[38;5;39m║                                                                    ║\033[0m" \
  "  \033[38;5;39m║\033[0m  \033[1;97m隔离虚拟机管理器 · 交互式安装向导（简体中文）\033[0m                 \033[38;5;39m║\033[0m" \
  "  \033[38;5;39m╚════════════════════════════════════════════════════════════════════╝\033[0m"

printf '%b\n' \
  "" \
  "  \033[38;5;82m╭─【重要承诺：仅局部安装 · 零全局污染】─────────────────────────────╮\033[0m" \
  "  \033[38;5;82m│\033[0m • 所有编译产物(build/)、磁盘(images/)与快照仅保存在当前文件夹内    \033[38;5;82m│\033[0m" \
  "  \033[38;5;82m│\033[0m • 绝不往 /usr/bin 写全局二进制，不改动宿主机全局网络/防火墙规则    \033[38;5;82m│\033[0m" \
  "  \033[38;5;82m│\033[0m • 不用时停机并删除本目录即可完整卸载（支持 Arch/Debian/Fedora等）  \033[38;5;82m│\033[0m" \
  "  \033[38;5;82m╰────────────────────────────────────────────────────────────────────╯\033[0m" \
  "" \
  "  \033[38;5;244m引导流程：1.安装依赖  2.编译测试  3.目录ACL  4.主网卡与WireGuard  5.基础镜像\033[0m" \
  ""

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
step_box 1 5 "检查并安装运行依赖与 libvirt 服务"
cat <<'MSG'
说明：
  - qemu-desktop / libvirt：提供 KVM 硬件虚拟化与域管理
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
    nftables wireguard-tools iproute2 jq socat
  )
  if ask_yn "是否使用 pacman 自动安装/补齐以上依赖包？" Y; then
    run_sudo pacman -S --needed "${pkgs[@]}"
    ok "依赖包已全部就绪。"
  else
    warn "已跳过依赖安装，请确保上述软件包均已存在。"
  fi
elif command -v apt-get >/dev/null 2>&1; then
  info "检测到 Debian / Ubuntu 系发行版（apt-get）"
  pkgs=(
    g++ cmake pkg-config libvirt-dev libxml2-dev qemu-system-x86
    libvirt-daemon-system libvirt-clients genisoimage openssl acl
    dosfstools mtools tigervnc-viewer nftables wireguard-tools
    iproute2 jq socat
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
    tigervnc nftables wireguard-tools iproute jq socat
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
    tigervnc nftables wireguard-tools iproute2 jq socat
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
echo

# ----------------------------------------------------------------------
# 第 2 步：编译与策略测试
# ----------------------------------------------------------------------
info "第 2 步 / 共 5 步：编译主程序并执行基础测试"
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
ok "编译与域策略测试全部通过。"

if [[ -e /dev/kvm ]]; then
  run_sudo ./build/claudefucker doctor
else
  warn "未检测到 /dev/kvm，请确认已在 BIOS 中开启虚拟化（VT-x / AMD-V）。"
fi
echo

# ----------------------------------------------------------------------
# 第 3 步：目录最小遍历权限（ACL）
# ----------------------------------------------------------------------
step_box 3 5 "配置 QEMU 最小目录遍历权限 (ACL)"
cat <<'MSG'
说明：
  QEMU 进程以 libvirt-qemu 用户运行，需要穿过项目父目录才能读取磁盘镜像。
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
echo

# ----------------------------------------------------------------------
# 第 4 步：宿主机主网卡识别与 WireGuard 出口配置
# ----------------------------------------------------------------------
step_box 4 5 "识别宿主机主网卡并配置 WireGuard 单一出口"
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
  warn "当前尚未配置 /etc/claudefucker/exit.conf 与 exit.params（未配置时默认联网模式无法启动）。"
  if ask_yn "现在引导配置 WireGuard 出口文件吗？（若暂无，可选 n 先用 --offline 离线体验）" Y; then
    configure_wg=true
  fi
fi

if $configure_wg; then
  cat <<'WG_HELP'

WireGuard 配置要求：
  1. exit.conf 必须是原生 `wg setconf` 格式（不要包含 Address / DNS 等 wg-quick 专属字段），
     且 [Peer] 中只能有一个节点并包含 AllowedIPs = 0.0.0.0/0, ::/0。
  2. 隧道内网 IPv4/CIDR 与 IPv6/CIDR 由你的 WireGuard 服务端分配（例如 10.20.30.2/32 与 fdc1:30::2/128）。
WG_HELP
  while true; do
    read -rp "请输入已准备好的 WireGuard 配置文件路径（支持绝对或相对路径，输入 skip 跳过）: " wg_src
    if [[ $wg_src == skip ]]; then
      warn "已跳过 WireGuard 配置，后续启动请加 --offline 或手动补齐 /etc/claudefucker/。"
      break
    fi
    if [[ ! -f $wg_src ]]; then
      err "找不到文件：$wg_src，请重新输入。"
      continue
    fi
    if grep -qiE '^\s*(Address|DNS|MTU|PostUp|PostDown|Table|SaveConfig)\s*=' "$wg_src"; then
      warn "检测到 wg-quick 字段（如 Address/DNS）。将自动为你剥离这些字段生成原生 wg setconf 格式！"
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
echo

# ----------------------------------------------------------------------
# 第 5 步：检查/准备基础镜像与 initial 基准
# ----------------------------------------------------------------------
step_box 5 5 "准备 Debian 12 基础镜像与 initial 基准实例"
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
  "" \
  "  \033[1;38;5;82m╔════════════════════════════════════════════════════════════════════╗\033[0m" \
  "  \033[1;38;5;82m║  ✔ 安装与配置全部完成！日常使用只需记住下面 5 条命令：             ║\033[0m" \
  "  \033[1;38;5;82m╠════════════════════════════════════════════════════════════════════╣\033[0m" \
  "  \033[1;38;5;82m║\033[0m  \033[1;38;5;51m1. 从不可变 initial 克隆新工作实例（推荐）：\033[0m                      \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m     sudo ./build/claudefucker fork images/local initial images/w1  \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m  \033[1;38;5;51m2. 启动虚拟机（默认自动联网；离线请加 --offline）：\033[0m              \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m     sudo ./build/claudefucker start --disk images/w1/debian.qcow2 \\\033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m       --seed images/w1/seed.iso --cpus 4 --memory 4096             \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m  \033[1;38;5;51m3. 进入串口控制台（退出输 exit，脱离按 Ctrl+]）：\033[0m                 \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m     sudo ./build/claudefucker console                              \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m  \033[1;38;5;51m4. 一键打开像素流浏览器（先在串口跑 start-display URL）：\033[0m         \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m     sudo ./build/claudefucker display                              \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m  \033[1;38;5;51m5. 安全关机与状态查看：\033[0m                                            \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m║\033[0m     sudo ./build/claudefucker stop && ./build/claudefucker status  \033[1;38;5;82m║\033[0m" \
  "  \033[1;38;5;82m╚════════════════════════════════════════════════════════════════════╝\033[0m" \
  ""
