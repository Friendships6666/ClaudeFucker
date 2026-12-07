<p align="center">
  <img src="assets/开心的达里奥.jpg" alt="开心的达里奥" width="320" />
  <br />
  <sub>开心的达里奥</sub>
</p>

# ClaudeFucker

面向 Arch / CachyOS 等 Linux 宿主的 **C++20 Debian 12 (Bookworm) 无头虚拟机管理器**，基于 QEMU/KVM 与 libvirt。无桌面环境、无宿主机目录共享、无 guest agent，支持完全离线运行，或通过单一双栈 WireGuard 出口联网，用于将客体内的开发/AI 工具与物理宿主机严格隔离。

## 核心特性

- **物理机信息隔离**：无 `virtiofs`/9p 宿主目录挂载、无剪贴板/USB 透传、无宿主机网卡或磁盘序列号暴露，仅提供串口控制台（`ttyS0`）与独立 FAT32 交换盘 `/exchange`。
- **虚拟化特征抑制**：强制启用 KVM 隐藏（`kvm=off`）、清除 CPU `hypervisor` 标志位、关闭 `vmport` 与 `ps2`（`i8042`），禁用虚拟显卡和内存气球；存储采用 Intel AHCI SATA（`sda`/`sdb`）、网卡采用 Intel `e1000e`、USB 采用 `ich9-ehci1`，并完整填充 SMBIOS Type 0/1/2/3 字段（避免暴露默认的 `SeaBIOS`、`pc-q35-*`、`QEMU` 与 `virtio` 标识）。
- **单一网络出口隔离**：在线模式通过宿主网桥 `cf12br` 连接独立网络命名空间 `cf12gw`，所有流量强制经由单一 WireGuard 接口 `cf12exit` 出网，并由 `nftables` 屏蔽私网、ULA 与链路本地地址；支持 `--offline` 完全断网启动。
- **快照、基线与分支**：支持独立（无 backing file）快照、`initial` 基线、`fork` 克隆与基于 `mv --exchange` 的原子 `rollback`。

## 构建与运行

### 一键交互式安装向导（支持单文件安装，推荐）

本项目提供全简体中文交互式引导脚本 [install.sh](file:///home/friendships666/ClaudeFucker/install.sh)，支持 **Arch/CachyOS、Debian/Ubuntu、Fedora/RHEL、openSUSE** 等主流 Linux。所有编译产物、磁盘与快照**仅保存在当前项目文件夹内，绝不污染系统全局状态**（不用时删掉项目文件夹即可卸载）。

即使空目录里**只下载这一个 `install.sh` 文件**，它也会自动拉取源码并完成全套安装与配置：

```sh
mkdir ClaudeFucker && cd ClaudeFucker
curl -fsSL https://raw.githubusercontent.com/Friendships6666/ClaudeFucker/main/install.sh -o install.sh
chmod +x install.sh && ./install.sh
```

### 手动安装步骤

#### 1. 安装依赖并启动 libvirt

```sh
sudo pacman -S --needed gcc cmake pkgconf libvirt libxml2 qemu-desktop cdrtools openssl acl dosfstools mtools tigervnc
sudo systemctl start virtqemud.socket
```

### 2. 编译与基础测试

```sh
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
sudo ./build/claudefucker doctor
```

### 3. 准备镜像并启动

使用前请先校验官方 [Debian Bookworm generic 云镜像](https://cloud.debian.org/images/cloud/bookworm/latest/) 的 `SHA512SUMS`。`prepare-image.sh` 会生成独立的 32 GiB 稀疏系统盘 `debian.qcow2`、1 GiB FAT32 交换盘 `exchange.raw`、实例标识 `identity.uuid` 以及只读 cloud-init 种子盘 `seed.iso`（含密码哈希，请妥善保管）。

```sh
./prepare-image.sh images/debian-12-generic-amd64.qcow2 images/local
sudo ./build/claudefucker start --disk images/local/debian.qcow2 \
  --seed images/local/seed.iso --exchange images/local/exchange.raw \
  --cpus 8 --memory 8192 --cpu-model Haswell-noTSX
sudo ./build/claudefucker console
sudo ./build/claudefucker stop
```

- 默认 CPU 基线为 `qemu64`；若宿主机支持 AVX2，可选 `--cpu-model Haswell-noTSX`。支持 1–128 个 vCPU（单插槽单线程多核拓扑）。
- libvirt/QEMU 需要对实例所在父目录拥有遍历权限，建议仅对 `libvirt-qemu` 添加最小执行权限：`setfacl -m u:libvirt-qemu:--x DIRECTORY`（不要将家目录设为全局可读）。
- 域为瞬态（transient）且不会自启动；`stop` 发送 ACPI 关机信号，`destroy` 强制断电但不会删除磁盘。

## 账户与文件交换

- 默认仅创建无 `sudo` 权限的 `dev` 账户；初始化时传入 `--with-admin` 可额外创建带 `sudo` 权限的 `vmadmin` 账户。两种模式下 `root` 密码登录均被锁定，且屏蔽 `ssh` 服务。
- 进入 `console` 后若未出现登录提示可按回车；退出登录输入 `exit`，按 `Ctrl+]` 脱离串口控制台（不会关闭虚拟机）。
- `--exchange` 挂载为客体的 `/exchange`（`nosuid,nodev,noexec`，仅 `dev` 可读写）。请仅在 `claudefucker status` 为 `stopped` 时在宿主机通过 `mtools` 读写交换盘，切勿在虚拟机运行期间并发修改或直接挂载到宿主机内核：

```sh
mcopy -i images/local/exchange.raw ./input.txt ::input.txt
mcopy -i images/local/exchange.raw ::output.txt ./output.txt
```

## 单一网络出口（WireGuard）

默认以联网模式启动（客体固定使用唯一 Intel `e1000e` 网卡 `eth0`）。首次联网前需安装 `nftables`、`wireguard-tools`、`iproute2`、`jq`（如需暴露客体 Web 服务另需 `socat`），并配置宿主机 WireGuard 出口：

```sh
sudo install -d -o root -g root -m 0700 /etc/claudefucker
sudo install -o root -g root -m 0600 /absolute/path/to/exit.conf /etc/claudefucker/exit.conf
sudoedit /etc/claudefucker/exit.params
sudo chmod 0600 /etc/claudefucker/exit.params
```

- `exit.conf` 为原生 `wg setconf` 配置文件，仅允许配置一个 Peer 且 `AllowedIPs = 0.0.0.0/0, ::/0`。
- `exit.params` 为单行配置：`IPV4/CIDR IPV6/CIDR WEB_PORT`（例如 `10.20.30.2/32 fdc1:30::2/128 8080`）。可通过 `start --wg-dir ABSOLUTE_DIRECTORY` 指定其他目录。
- 若无需联网，直接传入 `start --offline`（不挂载任何虚拟网卡）。如需清理已有网络命名空间/网桥，先停止虚拟机，再执行 `sudo ./network.sh down`。
- **禁止外部端口打开客体 Web 服务**：宿主机与命名空间侧已彻底禁止入站访问客体 Web 端口（`network.sh web` 已禁用），避免物理机浏览器直接打开页面泄露指纹。
- **实时像素流浏览器交互（VNC over Unix Socket）**：初始化镜像时可传入 `--with-browser`（需在线模式），首次启动会自动在客体内预装 `google-chrome-stable`、`xvfb`、`x11vnc` 与 `openbox` 并生成 `/usr/local/bin/start-display`（安装完成后可 `stop` → `snapshot` → `baseline` 固化为 `initial`）。使用时在客体串口执行 `start-display http://127.0.0.1:8080`，宿主机直接运行一条命令 **`sudo ./build/claudefucker display`** 即可自动拉起 `tigervnc` 窗口进行实时交互（关闭窗口自动清理临时连接），全程不暴露宿主机浏览器指纹。

## 硬件档案

可在 `profiles/` 中参考或新建档案（每行 `key=value`，包含 `manufacturer`、`product`、`cpu_model`），放入 `INSTANCE/hardware.conf` 即作为该实例的持久配置，或通过 `--hardware-profile FILE` 临时指定：

```sh
cp profiles/optiplex-9020.conf images/local/hardware.conf
./build/claudefucker xml --disk images/local/debian.qcow2 --hardware-profile profiles/generic.conf
```

## 快照、分支与回滚

实例初始化时会自动创建 `initial` 基准快照。**`initial` 默认不可修改**，日常请通过 `fork` 从 `initial` 实例化新虚拟机使用；仅项目开发者在显式确认风险后才可使用 `--developer-modify-initial` 覆盖 `initial`：

```sh
./build/claudefucker snapshots images/local
sudo ./build/claudefucker fork images/local initial images/work1
sudo ./build/claudefucker snapshot images/local dev-v2
sudo ./build/claudefucker rollback images/local initial --yes
```

- **注意**：`fork` 仅会为新实例生成新的 `domain.uuid`，但会保留原磁盘内容（包括已启动实例的 `/etc/machine-id`）、MAC 地址与磁盘序列号。若需要完全独立不可关联的新环境，请使用 `prepare-image.sh` 重新制作实例并搭配独立的 WireGuard 出口。

## 身份边界与 GPU 直通

- **非直通模式**：客体无法看到宿主机物理硬盘、网卡 MAC、GPU 或宿主目录，且已隐藏 KVM CPUID 与 `hypervisor` 标志位；但 Q35/PCIe/ACPI、virtio 设备以及实际执行时序仍客观存在，隐藏虚拟化标识并不等同于绝对无法检测虚拟化。
- **GPU 直通**：先运行 `sudo ./build/claudefucker doctor` 查看设备与 IOMMU 组，将完整 IOMMU 组内预绑定至 `vfio-pci` 的 NVIDIA 设备通过 `--pci DDDD:BB:SS.F` 传入（程序不会主动解绑宿主机正在使用的显示驱动）。注意直通物理 GPU 会直接向客体暴露真实 GPU 型号与硬件标识。客体内可通过 `nvcc -O2 cuda-smoke.cu -o cuda-smoke && ./cuda-smoke` 验证 CUDA。

## 本地集成测试

在没有 `claudefucker` 域运行的情况下，可执行完整端到端测试（启动临时 Debian 客体并校验串口、隔离网络与双栈 WireGuard 策略）：

```sh
sudo bash test-integration.sh
```
