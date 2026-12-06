#!/usr/bin/env bash
# 18-kernel-extra.sh — acrescenta ao kernel do base os simbolos do desktop
# (uinput, i2c, tun, bridge, nftables, bluetooth, fuse, zswap).
#
# POR QUE AQUI E NAO NO kernel-fragment.config: o instalador base e intocavel.
# Esta etapa parte do .config FINAL que o 04-kernel.sh deixou em
# /usr/src/linux/.config, aplica desktop/kernel-extra.config por cima
# (merge_config.sh -m + olddefconfig) e recompila. Nao refaz o defconfig.
#
# ATENCAO, consequencia conhecida: se o 04-kernel.sh for rodado de novo, ele
# parte do defconfig outra vez e o .config perde estes simbolos. O probe abaixo
# le o .config REAL, entao detecta isso e a etapa 18 recompila na proxima
# execucao. Nao mexemos na sentinela do base em /boot (e arquivo dele): o efeito
# e o base achar que o vmlinuz mudou e refazer o build; as duas etapas se acertam.
#
# Requer REBOOT para valer. Esta etapa nunca reinicia a maquina.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

init_logging_desktop 18-kernel-extra
require_booted_system
require_root

dry_run_guard 18-kernel-extra-build

FRAG="$SCRIPT_DIR/kernel-extra.config"
KCONFIG=/usr/src/linux/.config
# Simbolos do gate duro: faltar um destes no .config final e erro.
GATE=(INPUT_UINPUT I2C_CHARDEV TUN BRIDGE NF_TABLES BT BT_HCIBTUSB FUSE_FS ZSWAP)

# kconfig_has <arquivo> <SIMBOLO>: 0 se o simbolo esta y ou m.
kconfig_has() {
    grep -qE "^CONFIG_${2}=(y|m)\$" "$1"
}

kernel_release_here() {
    make -s -C /usr/src/linux kernelrelease 2>/dev/null
}

sentinel_path() {
    printf '/boot/.desktop-kernel-extra-%s\n' "$1"
}

probe_kernel_extra() {
    [[ -r "$KCONFIG" ]] || return 1
    local s
    for s in "${GATE[@]}"; do
        kconfig_has "$KCONFIG" "$s" || return 1
    done
    # O .config diz o que FOI pedido; a sentinela diz que o vmlinuz instalado
    # em /boot veio desse build (hash do fragmento + hash do vmlinuz).
    local kver sent frag_hash vm_hash
    kver="$(kernel_release_here)" || return 1
    sent="$(sentinel_path "$kver")"
    [[ -r "$sent" && -f "/boot/vmlinuz-$kver" ]] || return 1
    frag_hash="$(sha256sum "$FRAG" | awk '{print $1}')"
    vm_hash="$(sha256sum "/boot/vmlinuz-$kver" | awk '{print $1}')"
    [[ "$(cat "$sent")" == "$frag_hash $vm_hash" ]]
}

do_kernel_extra() {
    [[ -f "$FRAG" ]] || die "fragmento $FRAG nao encontrado."
    [[ -r "$KCONFIG" ]] \
        || die "$KCONFIG nao existe: o kernel do base ainda nao foi configurado. Rode o instalador base (04) primeiro."
    [[ -x /usr/src/linux/scripts/kconfig/merge_config.sh ]] \
        || die "merge_config.sh ausente em /usr/src/linux: /usr/src/linux aponta para uma arvore valida?"

    cp -a "$KCONFIG" "$KCONFIG.bak-desktop"
    (
        cd /usr/src/linux
        ./scripts/kconfig/merge_config.sh -m .config "$FRAG"
        make olddefconfig

        local s missing=()
        for s in "${GATE[@]}"; do
            kconfig_has .config "$s" || missing+=("CONFIG_$s")
        done
        (( ${#missing[@]} == 0 )) \
            || die "o .config final nao tem: ${missing[*]}. O simbolo foi renomeado ou falta dependencia; ajuste desktop/kernel-extra.config. Copia do .config anterior: $KCONFIG.bak-desktop"

        # Os que so avisam: conforto, nao requisito.
        local line sym
        while IFS= read -r line; do
            sym="${line%%=*}"; sym="${sym#CONFIG_}"
            kconfig_has .config "$sym" || log_warn "simbolo opcional nao ficou ativo: CONFIG_$sym"
        done < <(grep -E '^CONFIG_[A-Z0-9_]+=' "$FRAG")

        # MAKEOPTS sem aspas de proposito (word splitting, igual ao 04).
        # shellcheck disable=SC2086
        make $MAKEOPTS
        make modules_install
        make install
    )

    local kver frag_hash vm_hash
    kver="$(kernel_release_here)" || die "nao foi possivel ler a release do kernel recompilado."
    [[ -f "/boot/vmlinuz-$kver" ]] \
        || die "make install terminou mas /boot/vmlinuz-$kver nao existe (sys-kernel/installkernel instalado?)."
    # Sem initramfs: o projeto boota sem. Se um backend do installkernel gerou um, para aqui.
    local stray
    stray="$(find /boot -maxdepth 1 \( -name 'initramfs-*' -o -name 'initrd-*' \) -printf '%f ' 2>/dev/null || true)"
    [[ -z "$stray" ]] || die "initramfs em /boot ($stray): este sistema boota SEM initramfs. Remova o backend do installkernel que o gerou."

    frag_hash="$(sha256sum "$FRAG" | awk '{print $1}')"
    vm_hash="$(sha256sum "/boot/vmlinuz-$kver" | awk '{print $1}')"
    printf '%s %s\n' "$frag_hash" "$vm_hash" > "$(sentinel_path "$kver")"
    log_warn "kernel recompilado com os simbolos extras. REINICIE para valer (esta etapa nunca reinicia)."
}

run_step 18-kernel-extra-build probe_kernel_extra do_kernel_extra
