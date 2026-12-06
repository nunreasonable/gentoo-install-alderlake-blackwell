# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# mpvpaper no commit fc5ed28 (= 1.9 + #138 + flag -a). Dois motivos para nao
# usar o do ::guru (1.8):
#  - 1.8 faz eglSwapBuffers sem mpv_render_context_report_swap, e o libmpv antigo
#    nunca apaga as glFenceSync: ~1 GB/h de heap com video no fundo;
#  - o end4-pC chama "mpvpaper -a max", flag que so existe do 1.9 em diante.
#
# NAO TESTADO num Gentoo real. O hash curto vai direto em EGIT_COMMIT; se o
# git-r3 reclamar, troque pelo hash inteiro.

EAPI=8

inherit git-r3 meson

DESCRIPTION="Video wallpaper program for wlroots-style Wayland compositors, using mpv"
HOMEPAGE="https://github.com/GhostNaN/mpvpaper"
EGIT_REPO_URI="https://github.com/GhostNaN/mpvpaper.git"
EGIT_COMMIT="fc5ed28"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="
	media-video/mpv[libmpv]
	dev-libs/wayland
	media-libs/libglvnd
	media-libs/mesa[egl(+)]
"
RDEPEND="${DEPEND}"
BDEPEND="
	dev-libs/wayland-protocols
	dev-util/wayland-scanner
	virtual/pkgconfig
"
