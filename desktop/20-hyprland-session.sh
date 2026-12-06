#!/usr/bin/env bash
# 20-hyprland-session.sh — deixa a sessao Hyprland subir sozinha e o hardware
# de entrada acessivel (uinput, i2c). Equivale, em OpenRC, ao que o Fedora de
# origem fazia com systemd (getty@tty1 autologin, modules-load, regras udev).
#
# Sub-etapas (run_step):
#   20-modules   -> /etc/modules-load.d: uinput e i2c-dev carregam no boot
#   20-udev      -> /dev/uinput e /dev/i2c-* acessiveis ao usuario (grupos)
#   20-groups    -> usuario em input e i2c (aditivo, nunca usermod -G)
#   20-autologin -> agetty --autologin na tty1 (/etc/inittab)
#
# O launcher da sessao (hyprland-session) e o .zprofile que o chama NAO vem
# daqui: sao dotfiles do usuario e chegam pelo ./setup do repositorio de dots.
# Esta etapa so prepara o sistema.
#
# Sem autologin (DESKTOP_AUTOLOGIN_TTY=none) a sessao sobe pelo login normal na
# tty1: o mesmo launcher serve.
#
# Efeitos de grupo, modulo e inittab so valem apos REBOOT (ou logout/login).

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"
# shellcheck source=lib-hyprland.sh
source "$SCRIPT_DIR/lib-hyprland.sh"

init_logging_desktop 20-hyprland-session
require_booted_system
require_root

dry_run_guard 20-modules 20-udev 20-groups 20-autologin

MODULES_FILE=/etc/modules-load.d/desktop-hyprland.conf
UDEV_FILE=/etc/udev/rules.d/70-desktop-hyprland.rules
INITTAB=/etc/inittab

MODULES_CONTENT=$'uinput\ni2c-dev'
UDEV_CONTENT=$'KERNEL=="uinput", MODE="0660", GROUP="input", OPTIONS+="static_node=uinput"\nSUBSYSTEM=="i2c-dev", GROUP="i2c", MODE="0660"'

file_has_content() {
    local file="$1" content="$2"
    [[ -f "$file" ]] && [[ "$(cat "$file")" == "$(_managed_header 20-hyprland-session.sh; printf '%s\n' "$content")" ]]
}

# --- 20-modules -------------------------------------------------------------
probe_modules() { file_has_content "$MODULES_FILE" "$MODULES_CONTENT"; }
do_modules() {
    write_managed_file "$MODULES_FILE" "$MODULES_CONTENT" 20-hyprland-session.sh
    # Carrega agora, sem esperar reboot. Falha so avisa: o kernel pode ainda
    # nao ter os modulos (etapa 18 pede reboot).
    modprobe uinput  2>/dev/null || log_warn "modulo uinput indisponivel ate o reboot (kernel da etapa 18)."
    modprobe i2c-dev 2>/dev/null || log_warn "modulo i2c-dev indisponivel ate o reboot (kernel da etapa 18)."
}

# --- 20-udev ----------------------------------------------------------------
probe_udev() { file_has_content "$UDEV_FILE" "$UDEV_CONTENT"; }
do_udev() {
    write_managed_file "$UDEV_FILE" "$UDEV_CONTENT" 20-hyprland-session.sh
    udevadm control --reload 2>/dev/null || log_warn "udevadm control --reload falhou; vale no proximo boot."
    udevadm trigger --subsystem-match=misc --subsystem-match=i2c-dev 2>/dev/null || true
}

# --- 20-groups --------------------------------------------------------------
GROUPS_WANTED=(input i2c video)
probe_groups() {
    local g
    for g in "${GROUPS_WANTED[@]}"; do
        getent group "$g" >/dev/null || return 1
        id -nG "$DESKTOP_USER" | tr ' ' '\n' | grep -qx "$g" || return 1
    done
}
do_groups() {
    local g
    for g in "${GROUPS_WANTED[@]}"; do
        # i2c nao e criado pelo baselayout; as outras sim.
        if ! getent group "$g" >/dev/null; then
            [[ "$g" == i2c ]] || die "o grupo '$g' nao existe: baselayout incompleto?"
            groupadd -r i2c || die "nao foi possivel criar o grupo i2c."
        fi
        id -nG "$DESKTOP_USER" | tr ' ' '\n' | grep -qx "$g" && continue
        gpasswd -a "$DESKTOP_USER" "$g" || die "gpasswd -a $DESKTOP_USER $g falhou."
    done
    log_warn "grupos novos so valem em sessao NOVA: reinicie ou faca logout/login."
}

# --- 20-autologin -----------------------------------------------------------
autologin_line() {
    printf 'c%s:12345:respawn:/sbin/agetty --autologin %s --noclear 38400 %s linux\n' \
        "${DESKTOP_AUTOLOGIN_TTY#tty}" "$DESKTOP_USER" "$DESKTOP_AUTOLOGIN_TTY"
}
probe_autologin() {
    [[ "$DESKTOP_AUTOLOGIN_TTY" == none ]] && return 0
    grep -qxF -- "$(autologin_line)" "$INITTAB"
}
do_autologin() {
    [[ "$DESKTOP_AUTOLOGIN_TTY" =~ ^tty[1-6]$ ]] \
        || die "DESKTOP_AUTOLOGIN_TTY='$DESKTOP_AUTOLOGIN_TTY' invalido: use tty1..tty6 ou none."
    [[ -f "$INITTAB" ]] || die "$INITTAB nao existe: este sistema nao usa sysvinit/OpenRC como esperado."
    local n="${DESKTOP_AUTOLOGIN_TTY#tty}" new
    new="$(autologin_line)"
    cp -a "$INITTAB" "$INITTAB.bak-desktop-hyprland"
    if grep -qE "^c${n}:" "$INITTAB"; then
        # Troca SO a linha desta tty; as outras ficam como estao.
        sed -i -E "s|^c${n}:.*\$|${new%$'\n'}|" "$INITTAB"
    else
        printf '%s\n' "$new" >> "$INITTAB"
    fi
    grep -qxF -- "$new" "$INITTAB" || die "a linha de autologin nao ficou no $INITTAB; copia: $INITTAB.bak-desktop-hyprland"
    log_warn "autologin na $DESKTOP_AUTOLOGIN_TTY de '$DESKTOP_USER' (sem senha nessa tty). Vale no proximo boot ou com 'telinit q'. Para desfazer: restaure $INITTAB.bak-desktop-hyprland."
}

run_step 20-modules   probe_modules   do_modules
run_step 20-udev      probe_udev      do_udev
run_step 20-groups    probe_groups    do_groups
run_step 20-autologin probe_autologin do_autologin
