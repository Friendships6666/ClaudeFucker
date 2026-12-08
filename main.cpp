#include <libvirt/libvirt.h>
#include <libvirt/virterror.h>
#include <libxml/tree.h>
#include <fcntl.h>
#include <pwd.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#include <cerrno>
#include <charconv>
#include <csignal>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <memory>
#include <regex>
#include <set>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace fs = std::filesystem;
namespace {
constexpr auto name = "claudefucker";
constexpr auto uri = "qemu:///system";
constexpr auto devices = "/sys/bus/pci/devices";
constexpr auto vnc_dir = "/run/claudefucker-vnc";
constexpr auto vnc_sock = "/run/claudefucker-vnc/vnc.sock";

void require(bool condition, std::string message) {
    if (!condition) throw std::runtime_error(std::move(message));
}
void virt_check(bool condition, const char* action) {
    if (condition) return;
    auto* error = virGetLastError();
    throw std::runtime_error(std::string(action) + ": " + (error && error->message ? error->message : "libvirt error"));
}
std::string read_word(const fs::path& path) {
    std::ifstream file(path);
    std::string word;
    file >> word;
    return word;
}
unsigned number(std::string_view s, unsigned low, unsigned high) {
    unsigned n{};
    auto [end, error] = std::from_chars(s.data(), s.data() + s.size(), n);
    require(error == std::errc{} && end == s.data() + s.size() && n >= low && n <= high,
            "number out of range: " + std::string(s));
    return n;
}
struct VersionLock {
    int fd = -1;
    ~VersionLock() { if (fd >= 0) close(fd); }
    void acquire() {
        require(geteuid() == 0, "start requires a trusted host administrator");
        fd = open("/run/claudefucker-version.lock", O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_RDWR, 0600);
        require(fd >= 0, "cannot open VM version lock");
        int result;
        do { result = flock(fd, LOCK_EX); } while (result < 0 && errno == EINTR);
        require(result == 0, "cannot acquire VM version lock");
    }
};
struct Config {
    fs::path disk, seed, exchange, identity, hardware;
    fs::path wg_dir = "/etc/claudefucker";
    std::string uuid, mac, serial, board_serial, chassis_serial, disk_serial, exchange_serial;
    std::string ipv4_guest, ipv4_gw, ipv6_guest, ipv6_gw;
    std::string cpu_model = "Haswell-noTSX";
    std::string manufacturer = "Dell Inc.", product = "OptiPlex 9020";
    unsigned memory = 4096, cpus = 4;
    bool online = true;
    std::set<std::string> pci;
};
bool fixed_cpu_model(const std::string& value) {
    return value == "qemu64" || value == "Haswell-noTSX";
}
void load_hardware(Config& c) {
    require(fs::is_regular_file(c.hardware) && fs::file_size(c.hardware) <= 4096,
            "expected a regular hardware profile (up to 4096 bytes)");
    std::ifstream input(c.hardware);
    require(bool(input), "cannot open hardware profile");
    std::set<std::string> keys;
    for (std::string line; std::getline(input, line);) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        if (line.empty() || line.front() == '#') continue;
        const auto split = line.find('=');
        require(split != std::string::npos, "hardware profile requires key=value");
        const auto key = line.substr(0, split), value = line.substr(split + 1);
        require(keys.insert(key).second && !value.empty() && value.size() <= 64 &&
                value.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .,_-()") == std::string::npos,
                "invalid hardware profile entry: " + key);
        if (key == "manufacturer") c.manufacturer = value;
        else if (key == "product") c.product = value;
        else if (key == "cpu_model" && fixed_cpu_model(value)) c.cpu_model = value;
        else throw std::runtime_error("unsupported hardware profile entry: " + key);
    }
    require(input.eof() && keys.size() == 3, "hardware profile requires manufacturer, product and cpu_model");
}
Config parse(int argc, char** argv) {
    Config c;
    std::set<std::string> seen;
    for (int i = 2; i < argc; ++i) {
        std::string key = argv[i];
        require(key == "--pci" || seen.insert(key).second, "duplicate option: " + key);
        if (key == "--online") { c.online = true; continue; }
        if (key == "--offline") { c.online = false; continue; }
        require(key == "--disk" || key == "--seed" || key == "--memory" || key == "--cpus" || key == "--pci" || key == "--identity" || key == "--exchange" || key == "--cpu-model" || key == "--hardware-profile" || key == "--net-dir" || key == "--wg-dir",
                "unknown option: " + key);
        require(++i < argc, "missing value for " + key);
        std::string val = argv[i];
        if (key == "--disk") c.disk = val;
        if (key == "--seed") c.seed = val;
        if (key == "--exchange") c.exchange = val;
        if (key == "--identity") c.identity = val;
        if (key == "--hardware-profile") c.hardware = val;
        if (key == "--net-dir" || key == "--wg-dir") c.wg_dir = val;
        if (key == "--cpu-model") {
            require(fixed_cpu_model(val), "unsupported CPU model: " + val);
            c.cpu_model = val;
        }
        if (key == "--memory") c.memory = number(val, 512, 1048576);
        if (key == "--cpus") c.cpus = number(val, 1, 128);
        if (key == "--pci") {
            static const std::regex bdf(R"([0-9a-f]{4}:[0-9a-f]{2}:[0-1][0-9a-f]\.[0-7])");
            require(std::regex_match(val, bdf) && c.pci.insert(val).second, "invalid or duplicate PCI BDF: " + val);
        }
    }
    require(!seen.contains("--offline") || (!seen.contains("--online") && !seen.contains("--net-dir") && !seen.contains("--wg-dir")),
            "--offline conflicts with --online or --net-dir");
    require(!c.online || c.wg_dir.is_absolute(), "--net-dir must be an absolute path");
    require(!c.disk.empty(), "--disk FILE is required");
    if (c.identity.empty()) c.identity = c.disk.parent_path() / "identity.uuid";
    for (auto* p : {&c.disk, &c.seed, &c.exchange, &c.identity}) {
        if (p->empty()) continue;
        require(fs::is_regular_file(*p), "not a regular file: " + p->string());
        *p = fs::canonical(*p);
    }
    const std::vector<fs::path> files{c.disk, c.seed, c.exchange, c.identity};
    for (std::size_t i = 0; i < files.size(); ++i)
        for (std::size_t j = i + 1; j < files.size(); ++j)
            require(files[i].empty() || files[j].empty() || !fs::equivalent(files[i], files[j]),
                    "disk, seed, exchange and identity must be different files");
    std::ifstream identity(c.identity);
    std::string extra;
    std::getline(identity, c.uuid);
    static const std::regex uuid(R"([0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12})");
    require(std::regex_match(c.uuid, uuid) && !std::getline(identity, extra), "invalid instance identity (expected one UUIDv4)");
    c.mac = "02";
    for (std::size_t i = 26; i < 36; i += 2) c.mac += ":" + c.uuid.substr(i, 2);
    std::string hex;
    for (const char ch : c.uuid) if (ch != '-') hex += ch;
    c.serial = hex.substr(0, 12);
    c.board_serial = hex.substr(12, 12);
    c.chassis_serial = hex.substr(20, 12);
    c.disk_serial = hex.substr(4, 16);
    c.exchange_serial = hex.substr(8, 16);
    const auto octet3 = 1U + (static_cast<unsigned>(std::stoul(hex.substr(0, 2), nullptr, 16)) % 250U);
    const auto host = 10U + (static_cast<unsigned>(std::stoul(hex.substr(2, 2), nullptr, 16)) % 230U);
    c.ipv4_gw = "192.168." + std::to_string(octet3) + ".1";
    c.ipv4_guest = "192.168." + std::to_string(octet3) + "." + std::to_string(host);
    const std::string p6 = "fd" + hex.substr(4, 2) + ":" + hex.substr(6, 4) + ":" + hex.substr(10, 4);
    c.ipv6_gw = p6 + "::1";
    c.ipv6_guest = p6 + "::1" + hex.substr(14, 3);
    if (!seen.contains("--hardware-profile")) {
        const auto local = c.disk.parent_path() / "hardware.conf";
        if (fs::exists(local) || fs::is_symlink(local)) c.hardware = local;
    }
    if (!c.hardware.empty() || seen.contains("--hardware-profile")) {
        const auto requested_cpu = c.cpu_model;
        load_hardware(c);
        require(!seen.contains("--cpu-model") || requested_cpu == c.cpu_model,
                "--cpu-model conflicts with the hardware profile");
    }
    const auto domain_id = c.disk.parent_path() / "domain.uuid";
    if (fs::exists(domain_id) || fs::is_symlink(domain_id)) {
        require(fs::is_regular_file(fs::symlink_status(domain_id)), "invalid domain.uuid file");
        std::ifstream input(domain_id);
        std::getline(input, c.uuid);
        require(std::regex_match(c.uuid, uuid) && !std::getline(input, extra), "invalid domain UUIDv4");
    }
    return c;
}
void check_pci(const std::set<std::string>& pci) {
    bool nvidia = false;
    for (const auto& addr : pci) {
        const auto dev = fs::path(devices) / addr;
        require(read_word(dev / "vendor") == "0x10de", addr + ": only NVIDIA functions are permitted");
        const auto cls = read_word(dev / "class");
        nvidia |= cls.starts_with("0x03");
        require(cls.starts_with("0x03") || cls.starts_with("0x0403"), addr + ": only GPU/display and HDMI audio functions are permitted");
        require(fs::is_directory(dev / "iommu_group" / "devices"), addr + ": no IOMMU group");
        for (const auto& member : fs::directory_iterator(dev / "iommu_group" / "devices")) {
            auto bdf = member.path().filename().string();
            require(pci.contains(bdf), addr + ": missing IOMMU group member " + bdf);
        }
        std::error_code ec;
        require(fs::read_symlink(dev / "driver", ec).filename() == "vfio-pci",
                addr + ": not prebound to vfio-pci; refusing to detach a host driver");
    }
    require(pci.empty() || nvidia, "at least one NVIDIA display function is required with --pci");
}
using Node = xmlNode*;
Node elem(Node parent, const char* tag, const std::string& value = {}) {
    auto* node = xmlNewTextChild(parent, nullptr, BAD_CAST tag, value.empty() ? nullptr : BAD_CAST value.c_str());
    require(node != nullptr, "cannot allocate XML element");
    return node;
}
void attr(Node node, const char* key, const std::string& value) {
    require(xmlNewProp(node, BAD_CAST key, BAD_CAST value.c_str()) != nullptr, "cannot allocate XML attribute");
}
std::string xml(const Config& c) {
    std::unique_ptr<xmlDoc, decltype(&xmlFreeDoc)> doc(xmlNewDoc(BAD_CAST "1.0"), xmlFreeDoc);
    require(bool(doc), "cannot allocate XML document");
    auto* root = xmlNewNode(nullptr, BAD_CAST "domain");
    require(root != nullptr, "cannot allocate XML root");
    xmlDocSetRootElement(doc.get(), root);
    auto* qemu_ns = xmlNewNs(root, BAD_CAST "http://libvirt.org/schemas/domain/qemu/1.0", BAD_CAST "qemu");
    require(qemu_ns != nullptr, "cannot allocate XML namespace");
    attr(root, "type", "kvm");
    elem(root, "name", name);
    elem(root, "uuid", c.uuid);
    auto info = elem(root, "sysinfo");
    attr(info, "type", "smbios");
    auto entry = [](Node parent, const char* key, const std::string& value) {
        attr(elem(parent, "entry", value), "name", key);
    };
    auto bios = elem(info, "bios");
    entry(bios, "vendor", c.manufacturer);
    const bool dell_optiplex = (c.manufacturer == "Dell Inc." && c.product == "OptiPlex 9020");
    entry(bios, "version", dell_optiplex ? "A25" : "A01");
    entry(bios, "date", dell_optiplex ? "10/24/2018" : "06/15/2021");
    auto system = elem(info, "system");
    entry(system, "manufacturer", c.manufacturer);
    entry(system, "product", c.product);
    entry(system, "version", dell_optiplex ? "01" : "1.0");
    entry(system, "serial", c.serial);
    entry(system, "uuid", c.uuid);
    entry(system, "family", dell_optiplex ? "OptiPlex" : "Desktop");
    auto board = elem(info, "baseBoard");
    entry(board, "manufacturer", c.manufacturer);
    entry(board, "product", c.product);
    entry(board, "version", dell_optiplex ? "A00" : "1.0");
    entry(board, "serial", c.board_serial);
    auto chassis = elem(info, "chassis");
    entry(chassis, "manufacturer", c.manufacturer);
    entry(chassis, "version", dell_optiplex ? "00" : "1.0");
    entry(chassis, "serial", c.chassis_serial);
    attr(elem(root, "memory", std::to_string(c.memory)), "unit", "MiB");
    elem(root, "vcpu", std::to_string(c.cpus));
    auto os = elem(root, "os");
    auto type = elem(os, "type", "hvm");
    attr(type, "arch", "x86_64");
    attr(type, "machine", "q35");
    attr(elem(os, "boot"), "dev", "hd");
    attr(elem(os, "smbios"), "mode", "sysinfo");
    auto features = elem(root, "features");
    elem(features, "acpi");
    elem(features, "apic");
    attr(elem(features, "vmport"), "state", "off");
    attr(elem(features, "ps2"), "state", "off");
    // Suppress guest-facing KVM CPUID leaves without changing domain type.
    attr(elem(elem(features, "kvm"), "hidden"), "state", "on");
    auto cpu = elem(root, "cpu");
    attr(cpu, "mode", "custom");
    attr(elem(cpu, "model", c.cpu_model), "fallback", "forbid");
    auto topology = elem(cpu, "topology");
    attr(topology, "sockets", "1");
    attr(topology, "cores", std::to_string(c.cpus));
    attr(topology, "threads", "1");
    auto hypervisor = elem(cpu, "feature");
    attr(hypervisor, "policy", "disable");
    attr(hypervisor, "name", "hypervisor");
    attr(elem(root, "clock"), "offset", "utc");
    elem(root, "on_reboot", "restart");
    elem(root, "on_crash", "destroy");
    auto dev = elem(root, "devices");
    auto disk = [&](const fs::path& path, bool cd, bool exchange = false) {
        auto d = elem(dev, "disk");
        attr(d, "type", "file");
        attr(d, "device", cd ? "cdrom" : "disk");
        auto driver = elem(d, "driver");
        attr(driver, "name", "qemu");
        attr(driver, "type", (cd || exchange) ? "raw" : "qcow2");
        attr(elem(d, "source"), "file", path.string());
        auto target = elem(d, "target");
        attr(target, "dev", cd ? "sdc" : exchange ? "sdb" : "sda");
        attr(target, "bus", "sata");
        if (cd) {
            elem(d, "readonly");
            elem(d, "product", "HL-DT-ST DVD-ROM");
        } else {
            elem(d, "serial", exchange ? c.exchange_serial : c.disk_serial);
            elem(d, "product", exchange ? "Samsung SSD 860" : "WDC WD5000AAKX");
        }
    };
    disk(c.disk, false);
    if (!c.exchange.empty()) disk(c.exchange, false, true);
    if (!c.seed.empty()) disk(c.seed, true);
    auto serial = elem(dev, "serial");
    attr(serial, "type", "pty");
    auto target = elem(serial, "target");
    attr(target, "type", "isa-serial");
    attr(target, "port", "0");
    auto console = elem(dev, "console");
    attr(console, "type", "pty");
    attr(elem(console, "target"), "type", "serial");
    auto graphics = elem(dev, "graphics");
    attr(graphics, "type", "vnc");
    attr(graphics, "socket", vnc_sock);
    auto video_model = elem(elem(dev, "video"), "model");
    attr(video_model, "type", "vga");
    attr(video_model, "vram", "65536");
    attr(video_model, "heads", "1");
    attr(video_model, "primary", "yes");
    auto tablet = elem(dev, "input");
    attr(tablet, "type", "tablet");
    attr(tablet, "bus", "usb");
    auto keyboard = elem(dev, "input");
    attr(keyboard, "type", "keyboard");
    attr(keyboard, "bus", "usb");
    attr(elem(dev, "memballoon"), "model", "none");
    attr(elem(dev, "controller"), "type", "usb");
    auto usb = xmlLastElementChild(dev);
    attr(usb, "model", "ich9-ehci1");
    auto usb_addr = elem(usb, "address");
    attr(usb_addr, "type", "pci");
    attr(usb_addr, "domain", "0x0000");
    attr(usb_addr, "bus", "0x00");
    attr(usb_addr, "slot", "0x04");
    attr(usb_addr, "function", "0x0");
    if (c.online) {
        auto nic = elem(dev, "interface");
        attr(nic, "type", "bridge");
        attr(elem(nic, "mac"), "address", c.mac);
        attr(elem(nic, "source"), "bridge", "cf12br");
        attr(elem(nic, "target"), "dev", "cf12vm");
        attr(elem(nic, "model"), "type", "e1000e");
        auto nic_addr = elem(nic, "address");
        attr(nic_addr, "type", "pci");
        attr(nic_addr, "domain", "0x0000");
        attr(nic_addr, "bus", "0x00");
        attr(nic_addr, "slot", "0x03");
        attr(nic_addr, "function", "0x0");
    }
    for (const auto& addr : c.pci) {
        auto host = elem(dev, "hostdev");
        attr(host, "mode", "subsystem");
        attr(host, "type", "pci");
        attr(host, "managed", "no");
        auto p = elem(elem(host, "source"), "address");
        attr(p, "domain", "0x" + addr.substr(0, 4));
        attr(p, "bus", "0x" + addr.substr(5, 2));
        attr(p, "slot", "0x" + addr.substr(8, 2));
        attr(p, "function", "0x" + addr.substr(11, 1));
    }
    if (c.cpu_model == "Haswell-noTSX") {
        auto* qcmd = xmlNewChild(root, qemu_ns, BAD_CAST "commandline", nullptr);
        require(qcmd != nullptr, "cannot allocate qemu:commandline");
        auto qarg = [&](const char* v) {
            auto* a = xmlNewChild(qcmd, qemu_ns, BAD_CAST "arg", nullptr);
            require(a != nullptr, "cannot allocate qemu:arg");
            attr(a, "value", v);
        };
        qarg("-global");
        qarg("Haswell-noTSX-x86_64-cpu.model-id=Intel(R) Core(TM) i5-4570 CPU @ 3.20GHz");
        qarg("-global");
        qarg("Haswell-noTSX-x86_64-cpu.legacy-cache=off");
    }
    xmlChar* bytes = nullptr;
    int size = 0;
    xmlDocDumpFormatMemoryEnc(doc.get(), &bytes, &size, "UTF-8", 1);
    std::unique_ptr<xmlChar, decltype(xmlFree)> rendered(bytes, xmlFree);
    require(bytes && size > 0, "cannot serialize XML");
    return {reinterpret_cast<const char*>(bytes), static_cast<std::size_t>(size)};
}
void prepare_vnc_dir() {
    std::error_code ec;
    fs::create_directories(vnc_dir, ec);
    require(!ec, "cannot create VNC socket directory");
    fs::remove(vnc_sock, ec);
    require(chmod(vnc_dir, 0700) == 0, "cannot set permissions on VNC socket directory");
    for (const char* user : {"libvirt-qemu", "qemu"}) {
        if (auto* pw = getpwnam(user)) {
            require(chown(vnc_dir, pw->pw_uid, pw->pw_gid) == 0, "cannot chown VNC socket directory");
            break;
        }
    }
}
void network_ensure(const Config& c) {
    const pid_t child = fork();
    require(child >= 0, "fork failed");
    if (child == 0) {
        execl("/usr/bin/bash", "bash", "-p", CF_NET_SCRIPT, "ensure", c.wg_dir.c_str(), c.mac.c_str(),
              c.ipv4_guest.c_str(), c.ipv4_gw.c_str(), c.ipv6_guest.c_str(), c.ipv6_gw.c_str(),
              static_cast<char*>(nullptr));
        _exit(127);
    }
    int status = 0;
    pid_t done;
    do { done = waitpid(child, &status, 0); } while (done == -1 && errno == EINTR);
    require(done == child && WIFEXITED(status) && WEXITSTATUS(status) == 0,
            "isolated network is not ready; start refused");
}
void usage() {
    std::cout << "Usage: claudefucker {doctor|status|console|display|paste|stop|destroy}\n"
                 "       claudefucker {xml|start} --disk FILE [--seed FILE] [--offline]\n"
                 "                    [--net-dir ABSOLUTE_DIRECTORY (default /etc/claudefucker)]\n"
                 "                    [--identity FILE] [--exchange RAW] [--memory MiB] [--cpus N]\n"
                 "                    [--hardware-profile FILE] [--cpu-model MODEL] [--pci DDDD:BB:SS.F ...]\n"
                 "       claudefucker snapshots INSTANCE | snapshot INSTANCE NAME\n"
                 "       claudefucker baseline INSTANCE SNAPSHOT | fork INSTANCE SNAPSHOT NEW_INSTANCE\n"
                 "       claudefucker rollback INSTANCE SNAPSHOT --yes\n";
}
}
int main(int argc, char** argv) try {
    if (argc == 1 || std::string_view(argv[1]) == "--help") { usage(); return argc == 1 ? 2 : 0; }
    std::string_view cmd = argv[1];
    if (cmd == "snapshot" || cmd == "snapshots" || cmd == "baseline" || cmd == "fork" || cmd == "rollback") {
        std::vector<char*> args{const_cast<char*>("bash"), const_cast<char*>("-p"),
                                const_cast<char*>(CF_VERSIONS_SCRIPT)};
        for (int i = 1; i < argc; ++i) args.push_back(argv[i]);
        args.push_back(nullptr);
        execv("/usr/bin/bash", args.data());
        throw std::runtime_error("cannot execute version manager");
    }
    VersionLock version_lock;
    if (cmd == "start") version_lock.acquire();
    Config c;
    if (cmd == "xml" || cmd == "start") c = parse(argc, argv);
    else require(argc == 2, "unexpected arguments");
    if (cmd == "xml") { std::cout << xml(c); return 0; }
    if (cmd == "console") {
        execl("/usr/bin/virsh", "virsh", "--connect", uri, "console", name, static_cast<char*>(nullptr));
        throw std::runtime_error("cannot execute virsh");
    }
    require(cmd == "doctor" || cmd == "status" || cmd == "display" || cmd == "paste" || cmd == "stop" || cmd == "destroy" || cmd == "start", "unknown command");
    if (cmd == "start") check_pci(c.pci);
    virSetErrorFunc(nullptr, [](void*, virErrorPtr) {});
    std::unique_ptr<virConnect, decltype(&virConnectClose)> connection(virConnectOpen(uri), virConnectClose);
    virt_check(bool(connection), "connect qemu:///system");
    if (cmd == "doctor") {
        require(access("/dev/kvm", R_OK | W_OK) == 0, "cannot access /dev/kvm");
        std::cout << "KVM device and qemu:///system available\n";
        if (fs::is_directory(devices)) for (const auto& dev : fs::directory_iterator(devices)) {
            if (read_word(dev.path() / "vendor") != "0x10de") continue;
            std::error_code error;
            auto driver = fs::read_symlink(dev.path() / "driver", error).filename();
            auto group = fs::read_symlink(dev.path() / "iommu_group", error).filename();
            std::cout << dev.path().filename().string() << " class=" << read_word(dev.path() / "class")
                      << " driver=" << driver.string() << " group=" << group.string() << '\n';
            if (read_word(dev.path() / "boot_vga") == "1") {
                std::cout << "  firmware boot VGA; verify an independent host console before prebinding\n";
            }
            const auto drm = dev.path() / "drm";
            if (!fs::is_directory(drm)) continue;
            for (const auto& card : fs::directory_iterator(drm)) {
                if (!card.path().filename().string().starts_with("card")) continue;
                for (const auto& output : fs::directory_iterator(card.path())) {
                    if (read_word(output.path() / "status") == "connected") {
                        std::cout << "  connected host DRM output: " << output.path().filename().string() << '\n';
                    }
                }
            }
        }
        return 0;
    }
    using Domain = std::unique_ptr<virDomain, decltype(&virDomainFree)>;
    if (cmd == "start") {
        Domain existing(virDomainLookupByName(connection.get(), name), virDomainFree);
        require(!existing, "VM already exists; stop it before starting another instance");
        virt_check(virGetLastError() && virGetLastError()->code == VIR_ERR_NO_DOMAIN,
                   "check existing VM before network setup");
        if (c.online) network_ensure(c);
        prepare_vnc_dir();
        const auto spec = xml(c);
        Domain domain(virDomainCreateXML(connection.get(), spec.c_str(), VIR_DOMAIN_START_VALIDATE), virDomainFree);
        virt_check(bool(domain), "start VM");
        std::cout << "claudefucker started (" << (c.online ? "isolated exit" : "no NIC") << ")\n";
        return 0;
    }
    Domain dom(virDomainLookupByName(connection.get(), name), virDomainFree);
    if (!dom && cmd == "status" && virGetLastError() && virGetLastError()->code == VIR_ERR_NO_DOMAIN) {
        std::cout << "stopped\n";
        return 0;
    }
    virt_check(bool(dom), "lookup VM");
    if (cmd == "stop") virt_check(virDomainShutdownFlags(dom.get(), VIR_DOMAIN_SHUTDOWN_ACPI_POWER_BTN) == 0, "send ACPI shutdown");
    if (cmd == "destroy") virt_check(virDomainDestroy(dom.get()) == 0, "force stop VM");
    if (cmd == "paste") {
        require(geteuid() == 0, "paste requires root to reach the host VNC socket");
        std::error_code ec;
        require(fs::exists(vnc_sock, ec), "VNC socket not found; is the VM running?");
        static constexpr const char* paste_py =
            "import socket, struct, sys, time\n"
            "sock_path = sys.argv[1]\n"
            "data = sys.stdin.buffer.read(65536).decode('utf-8', errors='ignore')\n"
            "if not data:\n"
            "    sys.exit(0)\n"
            "s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)\n"
            "s.settimeout(5)\n"
            "s.connect(sock_path)\n"
            "with s:\n"
            "    ver = s.recv(12)\n"
            "    if not ver.startswith(b'RFB '):\n"
            "        raise SystemExit('paste: VNC server not ready')\n"
            "    s.sendall(b'RFB 003.008\\n')\n"
            "    n_types = s.recv(1)[0]\n"
            "    types = s.recv(n_types)\n"
            "    if 1 not in types:\n"
            "        raise SystemExit('paste: VNC auth unsupported')\n"
            "    s.sendall(b'\\x01')\n"
            "    if struct.unpack('!I', s.recv(4))[0] != 0:\n"
            "        raise SystemExit('paste: VNC auth failed')\n"
            "    s.sendall(b'\\x01')\n"
            "    hdr = s.recv(24)\n"
            "    name_len = struct.unpack('!I', hdr[20:24])[0]\n"
            "    if name_len:\n"
            "        s.recv(name_len)\n"
            "    for ch in data:\n"
            "        o = ord(ch)\n"
            "        if ch == '\\r':\n"
            "            continue\n"
            "        elif ch == '\\n':\n"
            "            ks = 0xff0d\n"
            "        elif ch == '\\t':\n"
            "            ks = 0xff09\n"
            "        elif 0x20 <= o <= 0x7e:\n"
            "            ks = o\n"
            "        else:\n"
            "            continue\n"
            "        s.sendall(struct.pack('!BBHI', 4, 1, 0, ks))\n"
            "        s.sendall(struct.pack('!BBHI', 4, 0, 0, ks))\n"
            "        time.sleep(0.008)\n";
        execl("/usr/bin/python3", "python3", "-c", paste_py, vnc_sock, static_cast<char*>(nullptr));
        throw std::runtime_error("cannot execute python3 for paste");
    }
    if (cmd == "display") {
        require(geteuid() == 0, "display requires root to bridge the private host VNC socket");
        std::error_code ec;
        require(fs::exists(vnc_sock, ec), "VNC socket not found; start the VM first");
        require(access("/usr/bin/vncviewer", X_OK) == 0, "vncviewer not found; install tigervnc");
        require(access("/usr/bin/socat", X_OK) == 0, "socat not found; install socat");
        constexpr auto sock = "/run/claudefucker-display.sock";
        fs::remove(sock, ec);
        const std::string listen_arg = std::string("UNIX-LISTEN:") + sock + ",fork,mode=0600";
        const std::string connect_arg = std::string("UNIX-CONNECT:") + vnc_sock;
        const pid_t bridge = fork();
        require(bridge >= 0, "fork failed");
        if (bridge == 0) {
            execl("/usr/bin/socat", "socat", listen_arg.c_str(), connect_arg.c_str(), static_cast<char*>(nullptr));
            _exit(127);
        }
        bool ready = false;
        for (int i = 0; i < 40; ++i) {
            int st = 0;
            if (waitpid(bridge, &st, WNOHANG) == bridge) break;
            if (fs::exists(sock, ec)) { ready = true; break; }
            usleep(50000);
        }
        if (!ready) {
            kill(bridge, SIGTERM);
            waitpid(bridge, nullptr, 0);
            throw std::runtime_error("display socket did not become ready");
        }
        const char* sudo_uid = std::getenv("SUDO_UID");
        const char* sudo_gid = std::getenv("SUDO_GID");
        uid_t uid = sudo_uid ? static_cast<uid_t>(std::strtoul(sudo_uid, nullptr, 10)) : 0;
        gid_t gid = sudo_gid ? static_cast<gid_t>(std::strtoul(sudo_gid, nullptr, 10)) : 0;
        if (uid != 0) (void)chown(sock, uid, gid);
        const pid_t viewer = fork();
        if (viewer == 0) {
            if (uid != 0) {
                if (setgid(gid) != 0 || setuid(uid) != 0) _exit(126);
            }
            execl("/usr/bin/vncviewer", "vncviewer",
                  "SendClipboard=0", "SendPrimary=0", "SetPrimary=0", "AcceptClipboard=0",
                  sock, static_cast<char*>(nullptr));
            _exit(127);
        }
        int viewer_status = 0;
        if (viewer > 0) {
            pid_t done;
            do { done = waitpid(viewer, &viewer_status, 0); } while (done == -1 && errno == EINTR);
        }
        kill(bridge, SIGTERM);
        waitpid(bridge, nullptr, 0);
        fs::remove(sock, ec);
        require(viewer > 0 && WIFEXITED(viewer_status) && WEXITSTATUS(viewer_status) == 0, "vncviewer failed");
        return 0;
    }
    if (cmd == "status") {
        int state = 0, reason = 0;
        const int result = virDomainGetState(dom.get(), &state, &reason, 0);
        if (result < 0 && virGetLastError() && virGetLastError()->code == VIR_ERR_NO_DOMAIN) {
            std::cout << "stopped\n";
            return 0;
        }
        virt_check(result == 0, "get VM state");
        std::cout << (state == VIR_DOMAIN_RUNNING ? "running" : "state=" + std::to_string(state)) << '\n';
    }
    return 0;
} catch (const std::exception& error) {
    std::cerr << "claudefucker: " << error.what() << '\n';
    return 1;
}
