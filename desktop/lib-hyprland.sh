#!/usr/bin/env bash
# lib-hyprland.sh — helpers das etapas 17 a 20 (Hyprland). So e sourced.
#
# Fica separado do lib-desktop.sh de proposito: aquele e compartilhado com o
# niri e nao deve crescer com coisa de um compositor so. Quem faz source daqui
# ja fez source do lib-desktop.sh (precisa de log_*, die, have_atom...).

# hypr_atoms [repo]: imprime "repo kw papel atom" de desktop/hyprland/atoms,
# sem comentarios nem linhas vazias. Com [repo], so as linhas daquele repo.
#
# Comentario de fim de linha (" # ...") e removido; o "#" colado em atom nao
# existe. Um parser so evita que 17, 19 e o ./setup leiam o arquivo cada um do
# seu jeito e divirjam.
hypr_atoms() {
    local want="${1:-}" repo kw role atom rest
    local file="$DESKTOP_HYPR_DIR/atoms"
    [[ -r "$file" ]] || die "lista de pacotes nao encontrada: $file — o repositorio do instalador esta incompleto."
    while read -r repo kw role atom rest; do
        [[ -z "$repo" || "$repo" == \#* ]] && continue
        [[ -n "$want" && "$repo" != "$want" ]] && continue
        printf '%s %s %s %s\n' "$repo" "$kw" "$role" "$atom"
    done < "$file"
}

# hypr_clean_lines <arquivo>: o arquivo sem comentarios e sem linhas vazias.
hypr_clean_lines() {
    sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' "$1"
}

# hypr_bare_atom <atom>: tira o :SLOT, para keyword e package.mask (que aceitam
# slot, mas o upstream nao precisa dele e um atom sem slot cobre todos).
hypr_bare_atom() {
    printf '%s\n' "${1%%:*}"
}

# hypr_user_home: home de DESKTOP_USER. Alias legivel de user_home.
hypr_user_home() {
    user_home
}
