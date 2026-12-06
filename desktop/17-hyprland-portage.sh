#!/usr/bin/env bash
# 17-hyprland-portage.sh — deixa o PORTAGE capaz de resolver o stack Hyprland.
#
# Equivale a etapa 10 do niri, mas para o Hyprland. Nao instala o compositor;
# so prepara repos, make.conf, keywords, USE e prova que todo atom resolve.
#
# POR QUE ESTA ETAPA EXISTE: o ::gentoo nao tem gui-wm/hyprland. Os pacotes do
# Hyprland vivem no overlay hyproverlay (todos ~amd64) e o quickshell fixado no
# mesmo commit do Fedora de origem vive no overlay ii-dots, que e copiado do
# upstream end-4/dots-hyprland. Sem os dois overlays o primeiro emerge morre
# com "no ebuilds to satisfy" — e o portao desta etapa mostra isso em segundos.
#
# Sub-etapas (run_step):
#   17-repos             -> habilita guru e hyproverlay
#   17-ii-dots           -> copia o overlay do upstream (commit fixo)
#   17-local-overlay     -> instala desktop/overlay (matugen 3.1, mpvpaper, claude)
#   17-cpu-flags         -> CPU_FLAGS_X86 da maquina real
#   17-makeconf          -> USE global, binhost e jobs no make.conf (bloco gerenciado)
#   17-accept-keywords   -> ~amd64 do stack, gerado de desktop/hyprland/atoms
#   17-package-use       -> USE do stack, cada flag conferida contra o IUSE real
#   17-package-mask      -> mascara matugen/mpvpaper do GURU
#   17-atoms-resolvable  -> PORTAO: todo atom da lista resolve
#
# REGRA 1: nada do instalador base e editado. O make.conf do ALVO e escrito pelo
# 02 em tempo de instalacao; aqui so se acrescenta um bloco delimitado, que e
# reescrito inteiro se mudar e nunca toca no resto do arquivo.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"
# shellcheck source=lib-hyprland.sh
source "$SCRIPT_DIR/lib-hyprland.sh"

init_logging_desktop 17-hyprland-portage
require_booted_system
require_root

dry_run_guard 17-repos 17-ii-dots 17-local-overlay 17-cpu-flags 17-makeconf \
              17-accept-keywords 17-package-use 17-package-mask 17-atoms-resolvable

PORTAGE_DIR="/etc/portage"
MAKE_CONF="$PORTAGE_DIR/make.conf"
KEYWORDS_FILE="$PORTAGE_DIR/package.accept_keywords/desktop-hyprland"
PKGUSE_FILE="$PORTAGE_DIR/package.use/desktop-hyprland"
PKGMASK_FILE="$PORTAGE_DIR/package.mask/desktop-hyprland"
CPUFLAGS_FILE="$PORTAGE_DIR/package.use/00cpu-flags"
II_NAME=ii-dots
II_DEST="/var/db/repos/$II_NAME"
LOCAL_NAME=gentoo-install-local
LOCAL_DEST="/var/db/repos/$LOCAL_NAME"

# repo_synced <nome>: o repo existe E esta sincronizado em disco (profiles/repo_name).
# So portageq dizer o caminho nao basta: "eselect repository enable" sem sync deixa
# o caminho configurado e o diretorio vazio, que e o erro que esta etapa evita.
repo_synced() {
    local path
    path="$(portageq get_repo_path / "$1" 2>/dev/null)" || return 1
    [[ -n "$path" && -s "$path/profiles/repo_name" ]]
}

# ---------------------------------------------------------------------------
# 17-repos
# ---------------------------------------------------------------------------
probe_repos() {
    repo_synced guru && repo_synced "$DESKTOP_HYPROVERLAY_NAME"
}

do_repos() {
    pkg_installed app-eselect/eselect-repository || {
        log_info "instalando app-eselect/eselect-repository"
        emerge --noreplace app-eselect/eselect-repository \
            || die "falha ao instalar app-eselect/eselect-repository; sem ela nao da para habilitar overlay."
    }
    # git e preciso para o sync dos dois overlays e para copiar o ii-dots.
    command -v git > /dev/null 2>&1 \
        || emerge --noreplace dev-vcs/git \
        || die "git nao esta instalado e o emerge dele falhou."
    local r
    for r in guru "$DESKTOP_HYPROVERLAY_NAME"; do
        eselect repository enable "$r" \
            || die "'eselect repository enable $r' falhou. Confira se o nome existe: eselect repository list | grep $r"
    done
    emaint sync -r guru -r "$DESKTOP_HYPROVERLAY_NAME" \
        || die "emaint sync falhou para guru/$DESKTOP_HYPROVERLAY_NAME (rede?). Rode de novo: a etapa retoma."
}
run_step 17-repos probe_repos do_repos

# ---------------------------------------------------------------------------
# 17-ii-dots — overlay do upstream, em commit fixo
# ---------------------------------------------------------------------------
# Nao embutimos os ebuilds do upstream aqui: a licenca e a manutencao sao dele.
# O commit fixo (DESKTOP_II_REF) garante que o quickshell seja o mesmo que o
# Fedora de origem rodava; "main" mudaria o pin sem aviso.
gen_ii_conf() {
    printf '%s\n' "[$II_NAME]" "location = $II_DEST" "masters = gentoo" "auto-sync = no"
}

probe_ii_dots() {
    repo_synced "$II_NAME" || return 1
    # O marcador grava o ref copiado; ref diferente = copiar de novo.
    [[ "$(cat "$II_DEST/.ii-ref" 2>/dev/null)" == "$DESKTOP_II_REF" ]]
}

do_ii_dots() {
    mkdir -p "$(dirname "$DESKTOP_II_CACHE")"
    if [[ ! -d "$DESKTOP_II_CACHE/.git" ]]; then
        git clone --filter=blob:none --no-checkout "$DESKTOP_II_REPO" "$DESKTOP_II_CACHE" \
            || die "git clone de $DESKTOP_II_REPO falhou (rede?)."
    fi
    git -C "$DESKTOP_II_CACHE" fetch --quiet origin \
        || die "git fetch no cache do ii-dots falhou."
    git -C "$DESKTOP_II_CACHE" checkout --quiet "$DESKTOP_II_REF" \
        || die "o commit $DESKTOP_II_REF nao existe no upstream; ajuste DESKTOP_II_REF."
    [[ -d "$DESKTOP_II_CACHE/sdata/dist-gentoo/overlay" ]] \
        || die "o upstream em $DESKTOP_II_REF nao tem sdata/dist-gentoo/overlay (a pasta mudou de lugar?)."
    mkdir -p "$II_DEST"
    # cp -a sem --delete: o destino guarda tambem os Manifests gerados na maquina.
    cp -a "$DESKTOP_II_CACHE/sdata/dist-gentoo/overlay/." "$II_DEST/" \
        || die "falha ao copiar o overlay ii-dots para $II_DEST."
    printf '%s\n' "$DESKTOP_II_REF" > "$II_DEST/.ii-ref"
    write_managed_file "/etc/portage/repos.conf/$II_NAME.conf" "$(gen_ii_conf)" "17-hyprland-portage.sh"
}
run_step 17-ii-dots probe_ii_dots do_ii_dots

# ---------------------------------------------------------------------------
# 17-local-overlay — desktop/overlay do instalador (mesmo da etapa 16)
# ---------------------------------------------------------------------------
gen_local_conf() {
    printf '%s\n' "[$LOCAL_NAME]" "location = $LOCAL_DEST" "masters = gentoo" "priority = 50" "auto-sync = no"
}

probe_local_overlay() {
    repo_synced "$LOCAL_NAME" || return 1
    # Todo ebuild do overlay do instalador precisa estar no destino.
    local eb rel
    while IFS= read -r eb; do
        rel="${eb#"$SCRIPT_DIR/overlay/"}"
        [[ -f "$LOCAL_DEST/$rel" ]] || return 1
    done < <(find "$SCRIPT_DIR/overlay" -name '*.ebuild')
}

do_local_overlay() {
    mkdir -p "$LOCAL_DEST"
    cp -a "$SCRIPT_DIR/overlay/." "$LOCAL_DEST/" \
        || die "falha ao copiar o overlay local para $LOCAL_DEST."
    write_managed_file "/etc/portage/repos.conf/$LOCAL_NAME.conf" "$(gen_local_conf)" "17-hyprland-portage.sh"
}
run_step 17-local-overlay probe_local_overlay do_local_overlay

# ---------------------------------------------------------------------------
# 17-cpu-flags
# ---------------------------------------------------------------------------
probe_cpu_flags() {
    [[ -s "$CPUFLAGS_FILE" ]] && grep -q 'CPU_FLAGS_X86' "$CPUFLAGS_FILE"
}

do_cpu_flags() {
    pkg_installed app-portage/cpuid2cpuflags \
        || emerge --noreplace app-portage/cpuid2cpuflags \
        || die "falha ao instalar app-portage/cpuid2cpuflags."
    local flags
    flags="$(cpuid2cpuflags)" || die "cpuid2cpuflags falhou."
    [[ "$flags" == CPU_FLAGS_X86:* ]] || die "saida inesperada do cpuid2cpuflags: '$flags'"
    write_managed_file "$CPUFLAGS_FILE" "*/* $flags" "17-hyprland-portage.sh"
}
run_step 17-cpu-flags probe_cpu_flags do_cpu_flags

# ---------------------------------------------------------------------------
# 17-makeconf — USE global, binhost e jobs
# ---------------------------------------------------------------------------
# Referencia do que o make.conf deve ter (o -march e o MAKEOPTS vem do base,
# 02-portage-config.sh, e aqui so se CONFERE; o resto este bloco acrescenta):
#   COMMON_FLAGS="-march=native -O2 -pipe"   # native = alderlake no 12600K
#   MAKEOPTS="-j17"                          # 16 threads + 1, de vars.sh
#   USE="${USE} <DESKTOP_GLOBAL_USE>"        # bloco abaixo
#   EMERGE_DEFAULT_OPTS="... --getbinpkg --binpkg-respect-use=y"
# --binpkg-respect-use=y e o que faz o binhost so servir o pacote cujo USE bate:
# o que voce customiza compila, e o pesado de USE padrao (llvm, rust, qt...) baixa.
MC_BEGIN="# >>> desktop-hyprland (gerado pela etapa 17; nao edite dentro do bloco) >>>"
MC_END="# <<< desktop-hyprland <<<"

gen_makeconf_block() {
    printf '%s\n' "$MC_BEGIN"
    printf 'USE="${USE} %s"\n' "$DESKTOP_GLOBAL_USE"
    if [[ "$DESKTOP_BINHOST" == "yes" ]]; then
        printf 'EMERGE_DEFAULT_OPTS="${EMERGE_DEFAULT_OPTS} --jobs=%s --load-average=%s --getbinpkg --binpkg-respect-use=y"\n' \
            "$DESKTOP_EMERGE_JOBS" "$DESKTOP_THREADS"
    else
        printf 'EMERGE_DEFAULT_OPTS="${EMERGE_DEFAULT_OPTS} --jobs=%s --load-average=%s"\n' \
            "$DESKTOP_EMERGE_JOBS" "$DESKTOP_THREADS"
    fi
    printf '%s\n' "$MC_END"
}

gen_binrepos() {
    printf '%s\n' "[gentoobinhost]" "priority = 1" "sync-uri = $DESKTOP_BINHOST_URI"
}

current_makeconf_block() {
    sed -n "\|^${MC_BEGIN}\$|,\|^${MC_END}\$|p" "$MAKE_CONF" 2>/dev/null
}

probe_makeconf() {
    [[ -f "$MAKE_CONF" ]] || return 1
    [[ "$(current_makeconf_block)" == "$(gen_makeconf_block)" ]] || return 1
    [[ "$DESKTOP_BINHOST" != "yes" ]] || [[ -s /etc/portage/binrepos.conf/gentoobinhost.conf ]]
}

do_makeconf() {
    [[ -f "$MAKE_CONF" ]] \
        || die "$MAKE_CONF nao existe: o instalador base (02) deveria te-lo escrito. Este sistema foi instalado por ele?"
    # Confere o que e do base, sem mexer.
    if ! grep -E '^COMMON_FLAGS=' "$MAKE_CONF" | grep -qE -- '-march=(native|alderlake)'; then
        log_warn "COMMON_FLAGS em $MAKE_CONF nao tem -march=native nem -march=alderlake. Para o i5-12600K era o esperado."
    fi
    local mk
    mk="$(portageq envvar MAKEOPTS 2>/dev/null || true)"
    log_info "MAKEOPTS em vigor: '${mk}' (esperado ~ -j$((DESKTOP_THREADS + 1)) ou -j$DESKTOP_THREADS para $DESKTOP_THREADS threads)"

    cp -a "$MAKE_CONF" "$MAKE_CONF.bak-desktop-hyprland" 2>/dev/null || true
    local tmp
    tmp="$(mktemp)"
    # Tira o bloco antigo (se houver) e poe o novo no fim.
    sed "\|^${MC_BEGIN}\$|,\|^${MC_END}\$|d" "$MAKE_CONF" > "$tmp"
    gen_makeconf_block >> "$tmp"
    cat "$tmp" > "$MAKE_CONF" || die "falha ao escrever $MAKE_CONF"
    rm -f "$tmp"
    log_info "bloco desktop-hyprland gravado em $MAKE_CONF (copia em $MAKE_CONF.bak-desktop-hyprland)"

    if [[ "$DESKTOP_BINHOST" == "yes" ]]; then
        write_managed_file /etc/portage/binrepos.conf/gentoobinhost.conf "$(gen_binrepos)" "17-hyprland-portage.sh"
    fi
}
run_step 17-makeconf probe_makeconf do_makeconf

# ---------------------------------------------------------------------------
# 17-accept-keywords — gerado da lista unica
# ---------------------------------------------------------------------------
gen_keywords() {
    local repo kw role atom
    printf '%s\n' "# ~amd64 do stack Hyprland. Vem de desktop/hyprland/atoms (fonte unica)."
    printf '%s\n' "# hyproverlay, ii-dots e o overlay local sao ~arch por natureza."
    while read -r repo kw role atom; do
        case "$kw" in
            testing) printf '%s ~amd64\n' "$(hypr_bare_atom "$atom")" ;;
            live)    printf '%s **\n' "$(hypr_bare_atom "$atom")" ;;
        esac
    done < <(hypr_atoms)
}

probe_keywords() {
    [[ -f "$KEYWORDS_FILE" ]] || return 1
    local desired
    desired="$(_managed_header 17-hyprland-portage.sh; gen_keywords)" || return 1
    [[ "$(cat "$KEYWORDS_FILE")" == "$desired" ]]
}
do_keywords() { write_managed_file "$KEYWORDS_FILE" "$(gen_keywords)" "17-hyprland-portage.sh"; }
run_step 17-accept-keywords probe_keywords do_keywords

# ---------------------------------------------------------------------------
# 17-package-use — cada flag conferida contra o IUSE
# ---------------------------------------------------------------------------
# have_use_flag precisa do atom VISIVEL; por isso esta sub-etapa vem depois das
# keywords. Atom que ainda nao resolve aqui e erro de verdade, nao de ordem.
gen_package_use() {
    local line atom flag bare
    printf '%s\n' "# USE do stack Hyprland. Vem de desktop/hyprland/package.use (fonte unica)."
    while IFS= read -r line; do
        read -r atom _ <<< "$line"
        for flag in ${line#"$atom"}; do
            bare="${flag#-}"
            have_atom "$atom" > /dev/null \
                || die "o atom '$atom' (package.use) nao e visivel. Quase sempre e keyword ou overlay faltando."
            have_use_flag "$atom" "$bare" \
                || die "a flag '$bare' nao existe no IUSE de '$atom' nesta arvore. Corrija desktop/hyprland/package.use."
        done
        printf '%s\n' "$line"
    done < <(hypr_clean_lines "$DESKTOP_HYPR_DIR/package.use")
}

probe_package_use() {
    [[ -f "$PKGUSE_FILE" ]] || return 1
    local desired
    desired="$(_managed_header 17-hyprland-portage.sh; gen_package_use)" || return 1
    [[ "$(cat "$PKGUSE_FILE")" == "$desired" ]]
}
do_package_use() { write_managed_file "$PKGUSE_FILE" "$(gen_package_use)" "17-hyprland-portage.sh"; }
run_step 17-package-use probe_package_use do_package_use

# ---------------------------------------------------------------------------
# 17-package-mask
# ---------------------------------------------------------------------------
probe_package_mask() {
    [[ -f "$PKGMASK_FILE" ]] || return 1
    [[ "$(cat "$PKGMASK_FILE")" == "$(_managed_header 17-hyprland-portage.sh; hypr_clean_lines "$DESKTOP_HYPR_DIR/package.mask")" ]]
}
do_package_mask() {
    write_managed_file "$PKGMASK_FILE" "$(hypr_clean_lines "$DESKTOP_HYPR_DIR/package.mask")" "17-hyprland-portage.sh"
}
run_step 17-package-mask probe_package_mask do_package_mask

# ---------------------------------------------------------------------------
# 17-atoms-resolvable — PORTAO
# ---------------------------------------------------------------------------
probe_atoms_resolvable() {
    local repo kw role atom
    while read -r repo kw role atom; do
        have_atom "$atom" > /dev/null || return 1
    done < <(hypr_atoms)
}
do_atoms_resolvable() {
    local -a all=()
    local repo kw role atom
    while read -r repo kw role atom; do all+=("$atom"); done < <(hypr_atoms)
    require_atoms "${all[@]}"
}
run_step 17-atoms-resolvable probe_atoms_resolvable do_atoms_resolvable

log_info "etapa 17 concluida: repos, make.conf, keywords e USE prontos; todo atom resolve."
log_info "proxima: 11-nvidia-wayland, depois 18-kernel-extra."
