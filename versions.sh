#!/usr/bin/bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin
umask 077
fail() { printf 'versions: %s\n' "$*" >&2; exit 1; }
usage() { fail 'snapshot INSTANCE NAME | snapshots INSTANCE | baseline INSTANCE SNAPSHOT --developer-modify-initial | fork INSTANCE SNAPSHOT NEW_INSTANCE | rollback INSTANCE SNAPSHOT --yes'; }
[[ $# -ge 2 ]] || usage
operation=$1
[[ -d $2 && ! -L $2 ]] || fail 'expected an instance directory'
instance=$(realpath -e -- "$2")
[[ $instance != / && $instance != *.snapshots ]] || fail 'invalid instance directory'
parent=$(dirname -- "$instance")
store=$instance.snapshots
stage=
cleanup() { if [[ -n $stage ]]; then rm -rf -- "$stage"; fi; }
trap cleanup EXIT
valid_name() { [[ $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$ ]]; }
check_file() { [[ -f $1 && ! -L $1 && $(stat -c %h -- "$1") == 1 ]] || fail "expected a private regular file: $1"; }
check_layout() {
    local f
    for f in debian.qcow2 exchange.raw seed.iso identity.uuid; do check_file "$1/$f"; done
    for f in domain.uuid hardware.conf; do
        if [[ -e $1/$f || -L $1/$f ]]; then check_file "$1/$f"; fi
    done
}
empty_target() { [[ ! -e $1 && ! -L $1 ]] || fail "destination already exists: $1"; }
copy_state() {
    local src=$1 dst=$2 f
    check_layout "$src"
    qemu-img info -f qcow2 --output=json -- "$src/debian.qcow2" |
        jq -e '((has("backing-filename") | not) and (.["format-specific"].data | has("data-file") | not))' >/dev/null ||
        fail 'backing and external data files are not supported'
    # QEMU takes normal image locks; the output has no backing file.
    qemu-img convert -q -f qcow2 -O qcow2 -- "$src/debian.qcow2" "$dst/debian.qcow2"
    qemu-img convert -q -f raw -O raw -- "$src/exchange.raw" "$dst/exchange.raw"
    for f in seed.iso identity.uuid domain.uuid hardware.conf; do
        if [[ -f $src/$f ]]; then cp --reflink=auto -- "$src/$f" "$dst/$f"; fi
    done
    if [[ $EUID == 0 ]]; then chown -R --reference="$instance" -- "$dst"; fi
    sync -f -- "$dst"
}
ensure_store() {
    if [[ ! -e $store && ! -L $store ]]; then
        mkdir -m 0700 -- "$store"
        if [[ $EUID == 0 ]]; then chown --reference="$instance" -- "$store"; fi
    fi
    [[ -d $store && ! -L $store ]] || fail 'invalid snapshot store'
}
resolve_snapshot() {
    local label=$1
    valid_name "$label" || fail 'invalid snapshot name'
    [[ -d $store && ! -L $store && -d $store/$label && ! -L $store/$label ]] || fail "snapshot not found: $label"
    source=$store/$label
}
# init-baseline is called by prepare-image, before the new image is published for use.
if [[ $operation != init-baseline && $operation != snapshots ]]; then
    [[ $EUID == 0 ]] || fail 'run mutation commands as a trusted host administrator'
    exec 9>/run/claudefucker-version.lock
    flock -x 9
    active=$(virsh -c qemu:///system list --name) || fail 'cannot check VM state'
    if grep -Fxq claudefucker <<< "$active"; then fail 'stop the running ClaudeFucker VM first'; fi
fi
case $operation in
    init-baseline|snapshot)
        if [[ $operation == init-baseline ]]; then [[ $# == 2 ]] || usage; label=initial
        else [[ $# == 3 ]] || usage; label=$3; fi
        valid_name "$label" || fail 'invalid snapshot name'
        ensure_store
        empty_target "$store/$label"
        stage=$(mktemp -d -p "$store" .stage.XXXXXXXX)
        copy_state "$instance" "$stage"
        chmod 0400 -- "$stage"/*
        sync -f -- "$stage"
        mv -T --no-clobber -- "$stage" "$store/$label"
        [[ ! -e $stage ]] || fail 'snapshot destination appeared during commit'
        stage=
        sync -f -- "$store"
        printf 'Snapshot: %s\n' "$label"
        ;;
    baseline)
        [[ ($# == 3 || $# == 4) && $3 != initial ]] || usage
        cat >&2 <<'WARN'
[警告] ========================================================================
[警告] initial 为经过特定调制的默认基准净室快照（已锁定英文/UTC、去特征、预装 Chrome 与开发环境）！
[警告] 此基准默认不可修改！正常使用请通过 `fork <实例> initial <新实例>` 从 initial 实例化。
[警告] 随意修改 initial 可能破坏防指纹隔离、网络策略或预装环境一致性！
[警告] ========================================================================
WARN
        if [[ $# != 4 || $4 != --developer-modify-initial ]]; then
            fail '仅限项目开发者才允许修改 initial；如确需修改，请显式附加 --developer-modify-initial'
        fi
        resolve_snapshot "$3"
        stage=$(mktemp -d -p "$store" .baseline.XXXXXXXX)
        copy_state "$source" "$stage"
        chmod 0400 -- "$stage"/*
        sync -f -- "$stage"
        if [[ -d $store/initial && ! -L $store/initial ]]; then
            mv -T --no-copy --exchange -- "$stage" "$store/initial"
            rm -rf -- "$stage"
        else
            mv -T --no-clobber -- "$stage" "$store/initial"
        fi
        stage=
        sync -f -- "$store"
        printf 'Baseline: initial <- %s\n' "$3"
        ;;
    snapshots)
        [[ $# == 2 ]] || usage
        if [[ -d $store && ! -L $store ]]; then
            for directory in "$store"/*; do
                if [[ -d $directory && ! -L $directory ]]; then printf '%s\n' "${directory##*/}"; fi
            done
        fi
        ;;
    fork)
        [[ $# == 4 ]] || usage
        resolve_snapshot "$3"
        target_parent=$(realpath -e -- "$(dirname -- "$4")")
        target_leaf=$(basename -- "$4")
        valid_name "$target_leaf" && [[ $target_leaf != *.snapshots ]] || fail 'invalid destination directory name'
        target=$target_parent/$target_leaf
        [[ $target_parent != "$instance" && $target_parent != "$instance/"* && $target_parent != "$store" && $target_parent != "$store/"* ]] || fail 'destination must be outside source instance and its snapshots'
        empty_target "$target"
        empty_target "$target.snapshots"
        stage=$(mktemp -d -p "$target_parent" .cf-fork.XXXXXXXX)
        copy_state "$source" "$stage"
        # Existing guest provisioning may depend on the original disk serial and MAC.
        # Replace only the independent domain/DMI UUID.
        rm -f -- "$stage/domain.uuid"
        printf '%s\n' "$(< /proc/sys/kernel/random/uuid)" > "$stage/domain.uuid"
        chmod 0600 -- "$stage"/*
        if [[ $EUID == 0 ]]; then chown --reference="$instance" -- "$stage/domain.uuid"; fi
        chmod --reference="$instance" -- "$stage"
        getfacl -cp -- "$instance" | setfacl --set-file=- -- "$stage" 2>/dev/null || true
        for q in libvirt-qemu qemu; do
            if id -u "$q" >/dev/null 2>&1; then
                setfacl -m "u:$q:--x" "$stage" 2>/dev/null || true
                break
            fi
        done
        sync -f -- "$stage"
        mv -T --no-clobber -- "$stage" "$target"
        [[ ! -e $stage ]] || fail 'fork destination appeared during commit'
        stage=
        sync -f -- "$target_parent"
        printf 'Fork: %s\n' "$target"
        ;;
    rollback)
        [[ $# == 4 && $4 == --yes ]] || usage
        resolve_snapshot "$3"
        check_layout "$instance"
        shopt -s dotglob nullglob
        for f in "$instance"/*; do
            case ${f##*/} in debian.qcow2|exchange.raw|seed.iso|identity.uuid|domain.uuid|hardware.conf) ;; *) fail "unexpected instance entry: ${f##*/}" ;; esac
        done
        stage=$(mktemp -d -p "$store" .restore.XXXXXXXX)
        copy_state "$source" "$stage"
        chmod 0600 -- "$stage"/*
        chmod --reference="$instance" -- "$stage"
        getfacl -cp -- "$instance" | setfacl --set-file=- -- "$stage"
        sync -f -- "$stage"
        previous=$stage
        stage= # Never delete the exchanged directory, even if interrupted.
        if ! mv -T --no-copy --exchange -- "$previous" "$instance"; then
            stage=$previous
            fail 'atomic rollback failed; check filesystem support and mount layout'
        fi
        recovery=$store/recovery-$(< /proc/sys/kernel/random/uuid)
        mv -T --no-copy -- "$previous" "$recovery" || fail "rollback applied; previous state remains at $previous"
        sync -f -- "$store"
        printf 'Restored %s; previous state: %s\n' "$3" "${recovery##*/}"
        ;;
    *) usage ;;
esac
