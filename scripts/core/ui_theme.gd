extends RefCounted
class_name UiTheme
## Tema ÚNICO da interface do jogo (change `unify-ui-theme`).
##
## Mistura de preto e claro: a HUD sobre o jogo e a tela de carregamento são
## pretas; o MAPA (desenho e menu) é claro, com verde nos parques e vias claras.
## Três cores de detalhe com papel fixo:
##   ROXO        = rota, caminho e navegação;
##   LARANJA     = ação e destaque (dicas de clique, seleção, destino);
##   AZUL CLARO  = informação (títulos, filtros, distâncias, jogador no mapa).
##
## HUD do jogo, tela de carregamento, minimapa, mapa completo e a HUD do mapa
## leem as cores DAQUI (o MapStyle deriva deste arquivo). Nenhuma tela guarda
## cores próprias de interface.

# --- Fundos e linhas ----------------------------------------------------------
const BLACK := Color("#07070B")
const PANEL := Color("#101018")
const ELEVATED := Color("#181824")
const LINE := Color("#2A2A3C")
## Painéis sobre a cena 3D (HUD do jogo): preto translúcido.
const PANEL_OVERLAY := Color(0.027, 0.027, 0.043, 0.82)

# --- Superfícies claras (mapa e menu do mapa) -----------------------------------
const PAPER := Color("#FFFFFF")
const INK := Color("#14141C")
const INK_MUTED := Color("#5B6472")
const PAPER_LINE := Color("#C3CBD8")
const PAPER_HOVER := Color("#EEF0F5")

# --- Texto -----------------------------------------------------------------------
const TEXT := Color("#F2F2F7")
const TEXT_MUTED := Color("#9A9AB0")

# --- Acentos ---------------------------------------------------------------------
const PURPLE := Color("#A06BFF")
const PURPLE_DEEP := Color("#6D3CF0")
const ORANGE := Color("#FF8A1F")
const SKY := Color("#6EC8FF")
## Versões para fundo CLARO (contraste ≥ 4,5:1 sobre o branco): roxo da rota,
## azul das informações. O laranja serve como preenchimento (nunca texto fino).
const PURPLE_STRONG := Color("#7B2FF7")
const PURPLE_STRONG_DEEP := Color("#5A1BC4")
const SKY_STRONG := Color("#0B74C9")
## Vermelho: SÓ o destino (pino de GPS e o ícone do painel DESTINO).
const RED := Color("#FF3B3B")

# --- Mapa escuro (change `restyle-map-gta-dark`) --------------------------------
## Painéis da coluna lateral do mapa: escuro translúcido com borda discreta.
const MAP_PANEL := Color(0.071, 0.078, 0.102, 0.88)
const MAP_PANEL_BORDER := Color(1.0, 1.0, 1.0, 0.10)
## Chip das teclas na lista de comandos e a barrinha vertical ao lado.
const CHIP := Color("#2B2E37")
const CHIP_BAR := Color("#8A90A0")
## Chão do mapa (terra escura). A coluna lateral usa a mesma cor: sem degrau.
const MAP_LAND := Color("#1D2024")


## Luminância relativa (WCAG) de uma cor sRGB.
static func luminance(c: Color) -> float:
	var f := func(v: float) -> float:
		return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)


## Razão de contraste (WCAG) entre duas cores: 1 (igual) a 21 (preto × branco).
static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## Caixa de painel: fundo escuro, cantos arredondados e, opcionalmente, uma
## borda de destaque de um lado.
static func panel_style(bg: Color = PANEL, margin_h: float = 14.0, margin_v: float = 10.0,
		radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


## Painel com uma faixa de acento (`side`: "left", "top" ou "bottom").
static func accent_panel(accent: Color, side: String = "left", bg: Color = PANEL,
		margin_h: float = 14.0, margin_v: float = 10.0, width: int = 3) -> StyleBoxFlat:
	var sb := panel_style(bg, margin_h, margin_v, 0)
	sb.border_color = accent
	match side:
		"left":
			sb.border_width_left = width
		"top":
			sb.border_width_top = width
		"bottom":
			sb.border_width_bottom = width
	return sb


## Tema de Controls do jogo: painéis, rótulos e botões na paleta.
static func make_theme() -> Theme:
	var t := Theme.new()
	t.set_stylebox("panel", "PanelContainer", panel_style(PANEL_OVERLAY))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.6))
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var bg := ELEVATED if st == "hover" else PANEL
		var sb := panel_style(bg, 12.0, 6.0, 4)
		sb.border_width_bottom = 2 if st == "pressed" or st == "hover" else 0
		sb.border_color = ORANGE
		t.set_stylebox(st, "Button", sb)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", ORANGE)
	t.set_color("font_pressed_color", "Button", ORANGE)
	t.set_color("font_disabled_color", "Button", TEXT_MUTED)
	return t
