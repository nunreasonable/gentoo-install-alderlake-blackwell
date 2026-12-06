# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# Claude Desktop: o .deb OFICIAL da Anthropic, reempacotado. Nao existe Flatpak
# oficial, por isso ebuild local. O conteudo e proprietario: este arquivo guarda
# so a receita, nunca o binario. O layout (/usr/lib/claude-desktop) segue o .deb
# sem mexer; mover para lib64 quebraria o symlink em /usr/bin e o servico D-Bus.
#
# NAO TESTADO num Gentoo real. As dependencias vem da linha Depends do .deb,
# traduzidas a olho; se faltar uma .so, o ldd no chrome-sandbox mostra qual.

EAPI=8

inherit unpacker

DESCRIPTION="Claude Desktop (pacote oficial .deb)"
HOMEPAGE="https://claude.com/download/"
SRC_URI="https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${PV}_amd64.deb"
S="${WORKDIR}"

LICENSE="all-rights-reserved"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="bindist mirror strip"

RDEPEND="
	x11-libs/gtk+:3
	x11-libs/libnotify
	dev-libs/nss
	app-accessibility/at-spi2-core
	x11-libs/libdrm
	media-libs/mesa
	x11-libs/libxcb
	app-crypt/libsecret
	x11-libs/libXtst
	sys-apps/util-linux
	x11-misc/xdg-utils
	sys-apps/xdg-desktop-portal
	media-video/pipewire
	media-libs/alsa-lib
	net-print/cups
	sys-apps/dbus
"

QA_PREBUILT="*"

src_install() {
	cp -a usr "${ED}/" || die
	# O Electron precisa do chrome-sandbox setuid, ou cai no modo sem sandbox.
	fperms 4755 /usr/lib/claude-desktop/chrome-sandbox
}
