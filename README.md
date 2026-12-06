# ClaudeFucker

C++20 Debian 12 Bookworm VM manager for CachyOS/Linux. Uses QEMU/KVM, libvirt and a trusted Debian cloud image. No desktop, host directory mounts, or guest agent. The VM can run offline or use one fixed WireGuard peer for both IP families.

## Build and boot

```sh
sudo pacman -S --needed gcc cmake pkgconf libvirt libxml2 qemu-desktop cdrtools openssl acl dosfstools mtools
sudo systemctl start virtqemud.socket
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
sudo ./build/claudefucker doctor
```

Verify the trusted [Debian Bookworm generic image](https://cloud.debian.org/images/cloud/bookworm/latest/) against Debian's `SHA512SUMS` before use. `prepare-image.sh` makes a standalone 32 GiB sparse system disk, a 1 GiB FAT32 exchange disk, a per-instance `identity.uuid`, and a read-only cloud-init seed. Keep the seed private: it contains password hashes. Do not supply untrusted host disk images. For instances created with the old script, build a fresh instance rather than mixing the old seed with the new MAC and account policies.

```sh
./prepare-image.sh images/debian-12-generic-amd64.qcow2 images/local
sudo ./build/claudefucker start --disk images/local/debian.qcow2 \
  --seed images/local/seed.iso --exchange images/local/exchange.raw \
  --cpus 8 --memory 8192 --cpu-model Haswell-noTSX
sudo ./build/claudefucker console
sudo ./build/claudefucker stop
```

Use `qemu64` (the default) if the host cannot run `Haswell-noTSX`. The latter exposes a named baseline with AVX2 on compatible hosts. The CLI supports 1 to 128 vCPUs, configured as one virtual socket with one thread per core. Pick a count that leaves enough CPU and memory for the host. These settings do not guarantee workload performance.

Libvirt/QEMU needs traverse access on private parent directories and access to the selected images. On CachyOS use a traverse-only ACL for `libvirt-qemu` on the necessary parents (`setfacl -m u:libvirt-qemu:--x DIRECTORY`); do not make your home world-readable. Run privileged commands only from a trusted checkout. The domain is transient and does not autostart. `destroy` forcibly powers it off; it does not delete its disks.

## Accounts and Exchange

The default account is `dev`, with no sudo. Pass `--with-admin` at image creation to add a separate `vmadmin` account with a different password and sudo access. Direct root password login stays locked in both modes. The administrator can take control of the entire guest; do not give out this credential to users who must remain unprivileged. Compiling and running C++/Rust or regular CUDA workloads does not require root once the system dependencies, GPU drivers and device permissions are in place. Use `vmadmin` for system installation and driver maintenance; log out of its session before handing over the serial console.

Press Enter in `console` if there is no login prompt. Use `exit` to log out, then `Ctrl+]` to detach without powering off the VM. The serial console is shared. It does not expose SSH or remote desktop. Do not grant general host libvirt access just to share a guest login.

`--exchange` attaches a single raw image to the guest. `/exchange` is mounted with `nosuid,nodev,noexec` and developer-only access (guest root can still access it). Keep source and executable build artifacts on the guest system disk. The startup seed is a separate read-only provisioning medium, not a file exchange channel. On the host, use `mtools` as your regular user only when `claudefucker status` reports `stopped`; do not mount a guest-written filesystem in the host kernel or edit the image while the VM is running. For example:

```sh
mcopy -i images/local/exchange.raw ./input.txt ::input.txt
mcopy -i images/local/exchange.raw ::output.txt ./output.txt
```

Consider files produced by the guest untrusted. `noexec` prevents direct execution on that mount but does not prevent interpreting a copied or readable script. The exchange volume is the only host-shared data disk; it is not data-loss prevention for content sent over the serial console, Web service or enabled network.

## Single Network Exit

Networking is enabled by default. New images configure the guest's only virtio NIC (`cf0`); no guest-side setup or manual `network.sh up` is needed. Before the first online launch, install `nftables`, `wireguard-tools`, `iproute2` and `jq`; for optional Web access add `socat`. Set up the host's WireGuard exit once:

```sh
sudo install -d -o root -g root -m 0700 /etc/claudefucker
sudo install -o root -g root -m 0600 /absolute/path/to/exit.conf /etc/claudefucker/exit.conf
sudoedit /etc/claudefucker/exit.params
sudo chmod 0600 /etc/claudefucker/exit.params
```

`exit.conf` is a native `wg setconf` file with exactly one peer, its endpoint, and `AllowedIPs = 0.0.0.0/0, ::/0`. `exit.params` contains one line: `IPV4/CIDR IPV6/CIDR WEB_PORT` (for example, `10.20.30.2/32 fdc1:30::2/128 8080`). Use the addresses provisioned by your actual gateway, which must route both families to the Internet. Keep keys outside source control. For an alternate administrator-controlled directory, use `start --wg-dir ABSOLUTE_DIRECTORY`.

Use the regular `start` command above for each launch. It creates or verifies the isolated exit before attaching the NIC. Without valid configuration it refuses to start; if the peer stops responding after launch, traffic fails without a direct fallback. `start --offline` attaches no NIC and does not need WireGuard settings. Images provisioned by the previous offline default lack the `cf0` configuration; use a freshly provisioned image for automatic networking. When replacing the old manual network, stop the VM and any Web bridge, then run `sudo ./network.sh down` once before using automatic networking. If verification of an existing automatic exit fails, stop the VM and Web bridge, tear down the exit with the same command, and retry `start`.

The host namespace exposes no Wi-Fi radio or physical LAN NIC to the guest. The VM has one virtio link on an isolated bridge. Its traffic must pass MAC and IP source filters and the gateway policy before entering the single WireGuard interface, even if a guest administrator runs a userspace network stack. RFC1918, IPv6 ULA, link-local and other non-public destinations are not forwarded. The remote gateway must block its own LAN, including any globally routable LAN addresses. Traffic allowed to arbitrary public addresses can still use another application proxy over the designated tunnel. Only the encrypted outer WireGuard traffic uses host routing; the peer can see that transport's source IP. A working remote peer is required to verify what public websites see. Local tests do not prove anonymity or isolate traffic timing.

For Web ingress, bind the guest service to `172.30.242.2:8080`. Run `sudo ./network.sh web /absolute/private/path/web.sock` and test with `sudo curl --unix-socket /absolute/private/path/web.sock http://localhost/`. Use a trusted reverse proxy with scoped socket access, authentication and TLS for external users. Use a remote ingress endpoint if visitors must not see the host IP. Stop the VM and Web bridge before `sudo ./network.sh down`.

## Hardware Profiles

Edit a file in `profiles/` or create another using `manufacturer`, `product`, and `cpu_model` (one `key=value` per line). To make it the instance's persistent choice, place it at `INSTANCE/hardware.conf` while the VM is stopped. `--hardware-profile FILE` overrides it for a launch or an `xml` preview. A conflicting `--cpu-model` is rejected. Supported CPU baselines are `qemu64` and `Haswell-noTSX`; the latter requires a compatible host.

```sh
cp profiles/optiplex-9020.conf images/local/hardware.conf
./build/claudefucker xml --disk images/local/debian.qcow2 --hardware-profile profiles/generic.conf
```

The OptiPlex example uses public product metadata, not a real unit's serial number or the host's identifiers. It does not reproduce the physical PCI devices, firmware, or timing and cannot make virtualization undetectable.

## Snapshots, Fork and Rollback

New instances start with a `净室` baseline pointing at the `initial` snapshot made before the first boot. To advance it, stop the VM after updating it, save a named snapshot, and promote that snapshot. Earlier snapshots remain available.

```sh
./build/claudefucker snapshots images/local
sudo ./build/claudefucker snapshot images/local dev-v2
sudo ./build/claudefucker baseline images/local dev-v2
sudo ./build/claudefucker fork images/local 净室 images/experiment
sudo ./build/claudefucker rollback images/local initial --yes
```

Snapshots contain the system disk, exchange disk, provisioner seed, instance IDs and any instance-local `hardware.conf`. They omit RAM, runtime flags, the external `--hardware-profile` override and network state. Mutation commands require host administration and a stopped VM. Do not modify the exchange image concurrently. Rollback requires GNU `mv --exchange` on a filesystem supporting atomic directory exchange; it saves the old state as a `recovery-*` snapshot. Use `jq` for image validation and keep the private sibling `INSTANCE.snapshots` directory separate from the live instance.

A fork is a separate disk copy with a fresh domain/DMI UUID. It preserves the guest's provisioned MAC, disk serials, files and credentials to keep existing networking and mounts working. It is not a fresh privacy identity. The launcher runs one instance at a time. A fork has its own snapshot history; use `snapshot` then `baseline` to establish its `净室`.

## Identity and GPU

### What the guest can see without PCI passthrough

See [VM Fingerprint Inventory](VM-FINGERPRINTS.md) for the cumulative list of suppressed signals, removed devices, and signals that remain visible. This policy is mandatory: there is no launch flag or hardware-profile override. Host-side KVM acceleration remains enabled. Existing running guests need a full stop and a new manager launch to pick up the policy.

Detecting virtualization is not the same as identifying the physical host. Even the unprivileged `dev` account can observe many of the following signals:

| Signal | Where it comes from | Configuration and trade-offs |
| --- | --- | --- |
| CPU model, CPUID flags, topology, RAM | The named virtual CPU and configured memory and vCPU count, not host CPU passthrough. Host CPU capabilities and the KVM stack still affect what can run and how it behaves. | Choose `qemu64` or `Haswell-noTSX` and size CPU/RAM for the workload. A narrower CPU baseline limits usable instructions; it does not equalize timing or mitigation behavior. |
| PCI/PCIe, firmware and ACPI | QEMU's Q35 machine, emulated chipset, firmware and ACPI tables, not the host PCI inventory, firmware or ACPI tables. The installed stack may influence the signatures: the audit host resolved `q35` to `pc-q35-11.1`. Guest observations can hint at the stack or machine revision, but the host-side QEMU/libvirt version is not handed to the guest as a field. | No machine-version override in this launcher. Pinning a supported machine revision for reproducibility would require boot and upgrade testing; it would not make Q35 a physical machine. |
| DMI manufacturer/product, UUID and serial | The profile supplies the public manufacturer/product strings. Instance data supplies the domain/DMI UUID and synthetic serial; other DMI fields may still identify virtual firmware. Guest access to individual fields depends on permissions. | Switch profiles while stopped. Do not copy a physical system's identifiers. Values persist across reboot; see the fork policy above for identifiers that a clone retains. |
| Virtual disks, serial console and optional NIC | Virtio system/exchange disks and their virtual serials; emulated SATA seed CD-ROM and ISA serial; one virtio NIC with a locally administered instance MAC when online. The guest does not get the host's storage devices, physical NIC/MAC or GPU through these interfaces. | Keep the serial console for access and virtio for performance. Offline guests have no virtual NIC. Seed and exchange content can still convey whatever a provisioner or user puts there. |
| Time and performance | Guest RTC initialized from host time using UTC in the audited QEMU invocation. Guest workloads can measure CPU, scheduler and I/O effects; these are indirect signals, not hardware serial numbers. | No RTC or time-source override. Suppressing KVM identification is not a substitute for controlling timing side channels. |
| Online endpoint and application data | A destination can observe the WireGuard exit address, request content and traffic timing; the WireGuard peer can see the tunnel transport source IP. The Debian hostname and app state are guest-side and can be disclosed by applications. | Use `--offline` when networking is not needed. Online isolation controls routing, not what applications disclose; a public exit and application fingerprints are not covered by the local test. |

The no-passthrough integration test verifies active KVM acceleration from the host and checks what `dev` can see in Debian (`/proc/cpuinfo`, PCI/ACPI and DMI sysfs, virtio and clocksource). The XML and `virsh -c qemu:///system domxml-to-native qemu-argv FILE.xml` describe the virtual platform from the host side; they are not themselves guest-visible.

For GPU, run `doctor` and add `--pci DDDD:BB:SS.F` for every supported NVIDIA function in the complete IOMMU group. Functions must already be bound to `vfio-pci`; the project never detaches a host display driver. Check boot VGA and connected DRM outputs; verify an independent console before changing GPU ownership. In the guest, install the appropriate driver and toolkit, and verify `nvidia-smi` plus `nvcc -O2 cuda-smoke.cu -o cuda-smoke && ./cuda-smoke` from the regular developer account. Run it again after a shutdown and restart. Hardware passthrough may expose the actual GPU identity and has not been verified on the host's display GPU.

## Local Integration Test

With no `claudefucker` domain running, run `sudo bash test-integration.sh`. It boots disposable Debian guests and uses a local dual-stack WireGuard peer. It does not use a public gateway or touch GPU bindings.
