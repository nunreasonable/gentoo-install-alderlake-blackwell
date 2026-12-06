# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# matugen 3.1.0, fixo de proposito. O end4-pC foi ajustado para este ramo (a
# flag --source-color-index saiu no 3.1 e o shell parou de usa-la); o ::guru so
# tem 4.x. A versao menor so ganha porque o GURU fica mascarado em
# desktop/hyprland/package.mask.
#
# NAO TESTADO num Gentoo real (esta maquina e Fedora). Duas escolhas simples:
#  - sem lista de crates: o cargo baixa tudo no src_unpack, entao precisa de rede
#    (RESTRICT=network-sandbox). Um ebuild "de verdade" teria CRATES, mas ele
#    seria um arquivo de milhares de linhas para um pacote que so este projeto usa;
#  - --locked: usa o Cargo.lock do upstream, nada de dependencia mais nova.

EAPI=8

inherit cargo

DESCRIPTION="Material You color generator (matugen), ramo 3.1"
HOMEPAGE="https://github.com/InioX/matugen"
SRC_URI="https://github.com/InioX/matugen/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64"
RESTRICT="network-sandbox"

BDEPEND="virtual/rust"

src_unpack() {
	default
	cd "${S}" || die
	export CARGO_HOME="${WORKDIR}/cargo_home"
	cargo fetch --locked || die "cargo fetch falhou (sem rede?)"
}

src_compile() {
	export CARGO_HOME="${WORKDIR}/cargo_home"
	cargo build --release --locked || die "cargo build falhou"
}

src_install() {
	dobin target/release/matugen
	dodoc README.md
}
