#!/usr/bin/env bash
# 19-hyprland-stack.sh — instala o stack Hyprland + ii (quickshell) e os apps.
#
# Fonte unica: desktop/hyprland/atoms. O que tem papel "i" vira emerge; o papel
# "k" so recebeu keyword na etapa 17. Os apps de Flatpak vem de
# desktop/hyprland/flatpaks. Nada aqui escolhe pacote por conta propria.
#
# Sub-etapas (run_step):
#   19-manifests  -> gera Manifest dos ebuilds do overlay local (precisa de rede)
#   19-emerge     -> emerge --noreplace de todos os atoms "i" (entram no @world)
#   19-flatpak    -> remote flathub + apps de desktop/hyprland/flatpaks
#   19-fonts      -> fc-cache
#
# Cada sub-etapa pergunta ao sistema (probe), nao a um marcador.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"
# shellcheck source=lib-hyprland.sh
source "$SCRIPT_DIR/lib-hyprland.sh"

init_logging_desktop 19-hyprland-stack
require_booted_system
require_root

dry_run_guard 19-manifests 19-emerge 19-flatpak 19-fonts

LOCAL_DEST="/var/db/repos/gentoo-install-local"

# Atoms de papel "i", sem duplicata, na ordem do arquivo.
install_atoms() {
    hypr_atoms | awk '$3 == "i" { print $4 }' | awk '!seen[$0]++'
}

# ---------------------------------------------------------------------------
# 19-manifests
# ---------------------------------------------------------------------------
local_ebuilds() {
    find "$LOCAL_DEST" -name '*.ebuild' \
        \( -path '*/x11-misc/matugen/*' -o -path '*/gui-apps/mpvpaper/*' -o -path '*/app-misc/claude-desktop-bin/*' \) \
        2>/dev/null
}

probe_manifests() {
    local e dir
    while IFS= read -r e; do
        dir="$(dirname "$e")"
        [[ -s "$dir/Manifest" ]] || return 1
    done < <(local_ebuilds)
    [[ -n "$(local_ebuilds)" ]]
}

do_manifests() {
    local e
    [[ -n "$(local_ebuilds)" ]] \
        || die "os ebuilds locais nao estao em $LOCAL_DEST. Rode a etapa 17 (17-local-overlay) antes."
    while IFS= read -r e; do
        log_info "gerando Manifest: $e"
        ebuild "$e" manifest \
            || die "ebuild manifest falhou para $e. Causa comum: sem rede ou a URL de origem mudou (SRC_URI). Veja $LOGFILE."
    done < <(local_ebuilds)
}

# ---------------------------------------------------------------------------
# 19-emerge
# ---------------------------------------------------------------------------
probe_emerge() {
    local atom
    while IFS= read -r atom; do
        # Atom com slot ou versao: pkg_installed so entende cat/nome.
        pkg_installed "$(hypr_bare_atom "$atom" | sed -E 's/^[<>=~!]+//')" || return 1
    done < <(install_atoms)
}

do_emerge() {
    local atoms=()
    mapfile -t atoms < <(install_atoms)
    (( ${#atoms[@]} > 0 )) || die "a lista de atoms veio vazia: confira $DESKTOP_HYPR_DIR/atoms."

    require_atoms "${atoms[@]}"

    confirm_expensive "Instalar o stack Hyprland + ii" \
"${#atoms[@]} atoms do arquivo desktop/hyprland/atoms (Hyprland, quickshell, apps, fontes).
Com binhost ativo, o que existir pre-compilado e baixado; o resto compila
(quickshell, Hyprland e dependencias do overlay compilam sempre)." \
        --noreplace "${atoms[@]}" \
        || die "recusado pelo usuario. Nada foi instalado por esta etapa."

    # --noreplace: poe no @world sem reconstruir o que ja existe.
    # NAO usar --autounmask-write: reescreveria a config do Portage as cegas.
    emerge --noreplace "${atoms[@]}" \
        || die "falha no emerge do stack Hyprland. O erro real esta acima (conflito de USE, keyword, REQUIRED_USE ou compilacao). Veja $LOGFILE."
}

# ---------------------------------------------------------------------------
# 19-flatpak
# ---------------------------------------------------------------------------
flatpak_ids() {
    local f="$DESKTOP_HYPR_DIR/flatpaks"
    [[ -r "$f" ]] || return 0
    hypr_clean_lines "$f"
}

probe_flatpak() {
    [[ "$DESKTOP_FLATPAKS" == "yes" ]] || return 0
    command -v flatpak >/dev/null || return 1
    flatpak remotes --system --columns=name 2>/dev/null | grep -qx flathub || return 1
    local id installed
    installed="$(flatpak list --system --app --columns=application 2>/dev/null || true)"
    while IFS= read -r id; do
        grep -qx "$id" <<<"$installed" || return 1
    done < <(flatpak_ids)
}

do_flatpak() {
    command -v flatpak >/dev/null \
        || die "flatpak nao esta instalado (sys-apps/flatpak deveria vir da etapa 19-emerge)."
    flatpak remote-add --system --if-not-exists flathub \
        https://dl.flathub.org/repo/flathub.flatpakrepo \
        || die "nao foi possivel adicionar o remote flathub. Sem rede?"
    local id
    while IFS= read -r id; do
        flatpak info --system "$id" >/dev/null 2>&1 && continue
        log_info "flatpak install: $id"
        # Um ID errado nao deve derrubar o resto: avisa e segue.
        flatpak install --system -y --noninteractive flathub "$id" \
            || log_warn "nao instalou $id (ID mudou no Flathub, ou rede). Confira em flathub.org."
    done < <(flatpak_ids)
}

# ---------------------------------------------------------------------------
# 19-fonts
# ---------------------------------------------------------------------------
probe_fonts() {
    # fc-cache atualiza o mtime do diretorio de cache; basta o cache existir
    # e ter sido gerado depois da instalacao das fontes.
    local newest
    newest="$(find /usr/share/fonts -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -1)"
    [[ -n "$newest" ]] || return 0
    [[ -d /var/cache/fontconfig ]] || return 1
    local cache
    cache="$(find /var/cache/fontconfig -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -1)"
    [[ -n "$cache" ]] || return 1
    awk -v a="$cache" -v b="$newest" 'BEGIN { exit !(a >= b) }'
}

do_fonts() {
    fc-cache -f \
        || log_warn "fc-cache retornou erro; as fontes novas podem so aparecer apos relogin."
}

run_step 19-manifests probe_manifests do_manifests
run_step 19-emerge    probe_emerge    do_emerge
run_step 19-flatpak   probe_flatpak   do_flatpak
run_step 19-fonts     probe_fonts     do_fonts
