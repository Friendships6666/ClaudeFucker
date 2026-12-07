#!/usr/bin/env python3
"""Verify a disposable Debian VM over its serial console."""
import os
import pty
import select
import sys
import time
from pathlib import Path


def run(mode, password_file, admin_file=None):
    pid, tty = pty.fork()
    if pid == 0:
        os.execl('./build/claudefucker', 'claudefucker', 'console')
    data = b''

    def send(line):
        os.write(tty, line + b'\r')

    def expect(marker, seconds=20, wake=False):
        nonlocal data
        end = time.monotonic() + seconds
        while marker not in data:
            left = end - time.monotonic()
            if left <= 0:
                raise TimeoutError(f'console timed out: {marker!r}')
            if select.select([tty], [], [], min(left, 2) if wake else left)[0]:
                data = data[-65536:] + os.read(tty, 8192)
            elif wake:
                send(b'')
        before, data = data.split(marker, 1)
        return before

    def check(label, command):
        send(b'( ' + command.encode() + b" ); printf '\\nCF_CHECK_%s\\n' \"$?\"")
        output = expect(b'\r\nCF_CHECK_', 35)
        status = expect(b'\r\n', 5).strip()
        if status != b'0':
            raise RuntimeError(f'guest check failed: {label} ({status!r}): {output[-1000:]!r}')
        print(f'validated: {label}', flush=True)

    def gate(label):
        print(f'ready: {label}', flush=True)
        if sys.stdin.readline().strip() != 'continue':
            raise RuntimeError(f'host did not acknowledge {label}')

    def login(account, secret):
        expect(b'login:', 75, wake=True)
        send(account)
        expect(b'Password:')
        send(secret)
        expect(account + b'@debian')

    def logout():
        send(b'exit')

    try:
        expect(b'Escape character')
        login(b'dev', Path(password_file).read_bytes().strip())
        check('Debian developer account', "test \"$(id -un)\" = dev && grep -qx 'VERSION_ID=\"12\"' /etc/os-release && test \"$(systemctl get-default)\" = multi-user.target")
        check('developer cannot sudo or reconfigure NICs', '! sudo -n true && ! id -nG | grep -qw sudo && ! ip link add cf-test-dummy type dummy')
        check('exchange input and output', 'cloud-init status --wait; test "$(cat /exchange/host.txt)" = host-to-guest && printf guest-to-host > /exchange/guest.txt && sync')
        check('exchange mount policy', 'findmnt -n -o OPTIONS /exchange | grep -E "nosuid,nodev,noexec"')
        check('developer cannot read seed or administrator data', 'test -b /dev/sr0 && test ! -r /dev/sr0 && ! findmnt -rn -S /dev/sr0 && test ! -x /root && test ! -x /home/vmadmin && test "$(stat -c %a /home/dev)" = 700')
        check('single virtual CPU socket', "test \"$(cat /sys/devices/system/cpu/cpu*/topology/physical_package_id | sort -u | wc -l)\" = 1")
        if os.environ.get('CF_SMOKE_HARDWARE') == 'optiplex':
            check('configured hardware metadata', 'test "$(cat /sys/class/dmi/id/sys_vendor)" = "Dell Inc." && test "$(cat /sys/class/dmi/id/product_name)" = "OptiPlex 9020" && grep -qw avx2 /proc/cpuinfo')
        else:
            check('default hardware metadata',
                  'test "$(cat /sys/class/dmi/id/sys_vendor)" = "Dell Inc." && '
                  'test "$(cat /sys/class/dmi/id/product_name)" = "OptiPlex 9020"')
        clocksource = '/sys/devices/system/clocksource/clocksource0/available_clocksource'
        check('hypervisor flag and kvm-clock absent',
              'grep -qw hypervisor /proc/cpuinfo; test "$?" = 1 && '
              f'{{ grep -qw kvm-clock {clocksource}; test "$?" = 1; }}')
        check('no guest PS/2 serial input ports',
              "! compgen -G '/sys/bus/serio/devices/serio*' >/dev/null")
        check('ACPI PCIe root and virtio disks',
              "compgen -G '/sys/bus/acpi/devices/PNP0A08:*' >/dev/null && "
              'test "$(basename "$(readlink /sys/block/vda/device/driver)")" = virtio_blk && '
              'test "$(basename "$(readlink /sys/block/vdb/device/driver)")" = virtio_blk')
        check('no guest PCI display device',
              'for class in /sys/bus/pci/devices/*/class; do '
              'case "$(cat "$class")" in 0x03*) exit 1;; esac; done')
        if mode == 'offline':
            check('offline with no administrator', 'test "$(ls /sys/class/net)" = lo && ! getent passwd vmadmin')
        elif mode == 'online':
            if admin_file is None:
                raise ValueError('online test requires administrator password file')
            logout()
            admin = Path(admin_file).read_bytes().strip()
            login(b'vmadmin', admin)
            send(b'sudo -kS /bin/bash')
            expect(b'[sudo] password')
            send(admin)
            expect(b'root@debian')
            check('separate administrator and locked root password', "test \"$(id -u)\" = 0 && passwd -S root | grep -q '^root L '")
            v4 = "timeout 4 bash -c ': >/dev/tcp/203.0.113.9/18081'"
            v6 = "timeout 4 bash -c ': >/dev/tcp/2001:db8:cf::9/18081'"
            check('one NIC, no Wi-Fi', "test \"$(ls /sys/class/net | xargs)\" = 'eth0 lo' && test -z \"$(find /sys/class/ieee80211 -mindepth 1 -maxdepth 1 -print 2>/dev/null)\"")
            check('IPv4 and IPv6 through tunnel', v4 + ' && ' + v6)
            check('private IPv4 and IPv6 blocked', "! timeout 2 bash -c ': >/dev/tcp/192.168.55.1/18081' && ! timeout 2 bash -c ': >/dev/tcp/fd42::1/18081'")
            check('guest Web service', 'guest_ip=$(ip -4 -o addr show dev eth0 | awk \'{split($4,a,"/"); print a[1]}\' | head -n1) && systemd-run --quiet --unit=cf-smoke-web /usr/bin/python3 -m http.server 18080 --bind "$guest_ip"')
            gate('web')
            check('spoofed MAC blocked in both families', 'mac=$(cat /sys/class/net/eth0/address) && ip link set eth0 address 02:00:00:00:00:99 && ! ' + v4 + ' && ! ' + v6 + ' && ip link set eth0 address "$mac" && ' + v4 + ' && ' + v6)
            gate('down')
            check('no IPv4 or IPv6 fallback after tunnel shutdown', '! ' + v4 + ' && ! ' + v6)
            logout()
            expect(b'vmadmin@debian')
        else:
            raise ValueError(mode)
        logout()
        expect(b'login:')
        os.write(tty, b'\x1d')
    finally:
        os.close(tty)
        os.waitpid(pid, 0)


if __name__ == '__main__':
    run(*sys.argv[1:])
