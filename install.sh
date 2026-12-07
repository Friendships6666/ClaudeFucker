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
  '  \033[38;5;244m引导流程：1.安装依赖  2.编译测试  3.目录ACL  4.探测并绑定出口网卡  5.基础镜像\033[0m' \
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
  - nftables / iproute2 / jq / socat：实现策略路由与网络隔离（不依赖任何第三方 VPN）
  - gcc / cmake / pkgconf / libxml2：编译 C++20 管理器
  - cdrtools / openssl / acl / dosfstools / mtools：生成 cloud-init 种子与 FAT32 交换盘
MSG

if command -v pacman >/dev/null 2>&1; then
  info "检测到 Arch / CachyOS 系发行版（pacman）"
  pkgs=(
    gcc cmake pkgconf libvirt libxml2 qemu-desktop cdrtools
    openssl acl dosfstools mtools tigervnc
    nftables iproute2 jq socat curl tar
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
    dosfstools mtools tigervnc-viewer nftables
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
    tigervnc nftables iproute jq socat curl tar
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
    tigervnc nftables iproute2 jq socat curl tar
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
# 第 4 步：探测宿主机各网卡出口位置并绑死唯一出口网卡（零第三方 VPN）
# ----------------------------------------------------------------------
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╭────────────────────────────────────────────────────────────────────────╮\033[0m' \
  '  \033[1;38;2;56;189;248m│\033[0m\033[1;38;2;192;132;252m  [STEP 4/5] \033[0m\033[1;97m探测各网卡出口位置并绑定唯一出口网卡\033[0m                       \033[1;38;2;56;189;248m│\033[0m' \
  '  \033[1;38;2;56;189;248m╰────────────────────────────────────────────────────────────────────────╯\033[0m'
cat <<'MSG'
说明：
  本项目不使用 WireGuard 或任何第三方 VPN 服务，必须直接绑定到你宿主机自己的一张网卡
  （例如你自己的代理 TUN 网卡、或某张指定网卡）。
  绑定后，虚拟机所有公网流量都将被策略路由与 nftables 死锁在这张网卡上：
    * 依然严禁虚拟机访问宿主机本机及局域网私网段；
    * 一旦你绑定的这张网卡断开或代理进程退出，虚拟机立即触发黑洞断网，绝不回退到其他网卡！
  下面将逐张探测各网卡的真实公网出口位置（本向导不会替你自动选择，请根据探测结果自行决定）：
MSG

probe_exit_loc() {
  local nic=$1 raw ip country city
  raw=$(curl --interface "$nic" -4 -fsS --max-time 4 https://ipinfo.io/json 2>/dev/null || true)
  if [[ -n $raw ]] && ip=$(jq -r '.ip // empty' <<< "$raw" 2>/dev/null) && [[ -n $ip ]]; then
    country=$(jq -r '.country // "?"' <<< "$raw" 2>/dev/null)
    city=$(jq -r '.city // "?"' <<< "$raw" 2>/dev/null)
    printf '%s (%s, %s)' "$ip" "$country" "$city"
    return 0
  fi
  raw=$(curl --interface "$nic" -4 -fsS --max-time 4 http://ip-api.com/json 2>/dev/null || true)
  if [[ -n $raw ]] && ip=$(jq -r '.query // empty' <<< "$raw" 2>/dev/null) && [[ -n $ip ]]; then
    country=$(jq -r '.countryCode // "?"' <<< "$raw" 2>/dev/null)
    city=$(jq -r '.city // "?"' <<< "$raw" 2>/dev/null)
    printf '%s (%s, %s)' "$ip" "$country" "$city"
    return 0
  fi
  printf '无法连通外网或超时'
}

mapfile -t ifaces < <(ip -o link show up | awk -F': ' '{print $2}' | cut -d@ -f1 | grep -vE '^(lo|cf12.*|virbr.*|docker.*|br-.*|veth.*)$' || true)
if [[ ${#ifaces[@]} == 0 ]]; then
  err "未检测到任何处于 UP 状态的宿主机网卡，请先联网或启动你的 TUN 代理后再运行 ./install.sh。"
  exit 1
fi

info "正在逐张网卡探测出口 IP 与地理位置（每张最多等待 4 秒）..."
echo
idx=1
for nic in "${ifaces[@]}"; do
  v4=$(ip -4 -o addr show dev "$nic" 2>/dev/null | awk '{print $4}' | paste -sd, -)
  if [[ -z $v4 ]]; then
    loc="无本地 IPv4（未连网）"
  else
    loc=$(probe_exit_loc "$nic")
  fi
  printf "  %d) %-14s | 本地IP: %-18s | 出口位置: %s\n" "$idx" "$nic" "${v4:-无}" "$loc"
  ((idx++))
done
echo

if [[ -f /etc/claudefucker/exit.iface ]]; then
  info "当前已绑定的出口网卡为：$(< /etc/claudefucker/exit.iface)"
fi

while true; do
  read -rp "请手动输入要绑死的网卡编号（1-${#ifaces[@]}，无默认项，不可跳过）: " nic_choice
  if [[ $nic_choice =~ ^[0-9]+$ ]] && (( nic_choice >= 1 && nic_choice <= ${#ifaces[@]} )); then
    selected_nic=${ifaces[$((nic_choice - 1))]}
    run_sudo install -d -o root -g root -m 0700 /etc/claudefucker
    printf '%s\n' "$selected_nic" | run_sudo tee /etc/claudefucker/exit.iface >/dev/null
    run_sudo chmod 0600 /etc/claudefucker/exit.iface
    run_sudo chown root:root /etc/claudefucker/exit.iface
    ok "已将虚拟机唯一出口永久绑死到网卡：$selected_nic（配置位于 /etc/claudefucker/exit.iface）。"
    break
  else
    err "输入无效！必须明确输入 1 到 ${#ifaces[@]} 之间的数字（按 Ctrl+C 可退出）。"
  fi
done

# ----------------------------------------------------------------------
# 第 5 步：检查/准备基础镜像与 initial 基准
# ----------------------------------------------------------------------
echo
printf '%b\n' \
  '  \033[1;38;2;56;189;248m╭────────────────────────────────────────────────────────────────────────╮\033[0m' \
  '  \033[1;38;2;56;189;248m│\033[0m\033[1;38;2;192;132;252m  [STEP 5/5] \033[0m\033[1;97m准备 Debian 12 基础镜像与 initial 基准实例\033[0m                 \033[1;38;2;56;189;248m│\033[0m' \
  '  \033[1;38;2;56;189;248m╰────────────────────────────────────────────────────────────────────────╯\033[0m'
verify_debian_sha512() {
  local file=$1 expected actual
  info "正在获取 Debian 官方 SHA512SUMS 并校验镜像完整性..."
  expected=$(curl -fsSL --max-time 15 "https://cloud.debian.org/images/cloud/bookworm/latest/SHA512SUMS" 2>/dev/null | awk '$2=="debian-12-generic-amd64.qcow2"{print $1}')
  if [[ -z $expected ]]; then
    err "无法获取 Debian 官方 SHA512SUMS，请检查网络后重试。"
    return 1
  fi
  actual=$(sha512sum -- "$file" | awk '{print $1}')
  if [[ $actual != "$expected" ]]; then
    err "SHA512 校验不通过！"
    err "  本地文件: ${actual:0:32}..."
    err "  官方最新: ${expected:0:32}..."
    return 1
  fi
  ok "SHA512 哈希校验通过（与 Debian 官方 latest 完全一致）。"
  return 0
}

mkdir -p "$script_dir/images"
base_img="$script_dir/images/debian-12-generic-amd64.qcow2"
if [[ ! -f $base_img ]]; then
  warn "未在 images/ 下找到 debian-12-generic-amd64.qcow2。"
  while [[ ! -f $base_img ]]; do
    echo "请选择基础镜像获取方式："
    echo "  1) 联网从 Debian 官方源下载（约 420 MB，自动校验 SHA512）"
    echo "  2) 使用本地已有镜像文件（校验 SHA512 通过后直接复制，避免反复下载）"
    read -rp "请输入选项 [1/2]: " img_mode
    case $img_mode in
      1)
        info "开始下载 Debian 12 官方云镜像..."
        if curl -fL --progress-bar -o "$base_img.part" "https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-generic-amd64.qcow2" &&
           verify_debian_sha512 "$base_img.part"; then
          mv -f -- "$base_img.part" "$base_img"
          ok "基础镜像下载并校验完成：$base_img"
        else
          rm -f -- "$base_img.part"
          err "下载或哈希校验失败，请重试。"
        fi
        ;;
      2)
        while true; do
          read -rp "请输入本地 debian-12-generic-amd64.qcow2 路径（输入 1 返回上一级）: " local_img
          if [[ $local_img == 1 ]]; then
            break
          fi
          local_img=${local_img/#\~/$HOME}
          if [[ -z $local_img || ! -f $local_img ]]; then
            err "找不到本地文件：${local_img:-<空>}，请重新输入（输入 1 返回）。"
            continue
          fi
          if verify_debian_sha512 "$local_img"; then
            info "校验通过，正在复制镜像到 $base_img ..."
            cp --reflink=auto -- "$local_img" "$base_img"
            ok "本地镜像已复制就绪：$base_img"
            break
          else
            err "该文件未通过官方 SHA512 校验，已拒绝复制；请更换文件或输入 1 返回选择联网下载。"
          fi
        done
        ;;
      *)
        err "无效输入，请输入 1 或 2。"
        ;;
    esac
  done
else
  ok "已存在基础镜像：$base_img"
fi

if [[ -d "$script_dir/images/local" ]]; then
  ok "已存在基准实例目录 images/local（可通过 ./build/claudefucker snapshots images/local 查看）。"
elif [[ -f $base_img ]]; then
  if ask_yn "是否现在初始化基准实例 images/local（建议启用 Chrome 像素流支持）？" Y; then
    if [[ -f /etc/claudefucker/exit.iface ]] && ask_yn "初始化时是否附加 --with-browser（首次开机自动安装 Chrome 与像素流）？" Y; then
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
