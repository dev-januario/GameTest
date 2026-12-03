extends Resource
class_name CityConfig
## Configuração central do módulo urbano.
##
## Tudo que é ajustável vive aqui: extensão da área jogável, tamanho dos
## chunks de streaming, faixas de altura por região, litoral, rio e metas de
## distribuição dos estabelecimentos. Nenhum número mágico deve ficar
## espalhado pelos geradores.

@export_group("Identidade")
## Nome provisório da cidade fictícia (definido pelo jogador depois).
@export var city_name: String = "Cidade Modelo"
## Semente do gerador. A mesma semente produz exatamente a mesma cidade.
@export var seed_value: int = 20261202

@export_group("Escala")
## Extensão em X (leste-oeste), em metros.
##
## ESCALA ATUAL: 5.000 x 5.000 m = 25 km². É uma metrópole de mundo aberto:
## os sistemas (litoral, rio, 9 tipos de bairro, viaduto, rotatória, trevos,
## tráfego, pedestres, mobiliário, GPS, minimapa e mapa completo) operam na
## escala real. Ampliar ou reduzir o mapa é alterar estes dois valores e o
## espaçamento da malha (`street_spacing`); o resto é derivado.
@export var extent_x: float = 5000.0
## Extensão em Z (norte-sul), em metros.
@export var extent_z: float = 5000.0
## Tamanho do chunk de streaming (m). 250 m => 20x20 = 400 chunks.
@export var chunk_size: float = 250.0
## Raio (em chunks) carregado ao redor do jogador. 1 => 3x3 chunks.
@export var load_radius_chunks: int = 1
## Margem (em chunks) antes de descarregar, para evitar vai-e-vem na borda.
@export var unload_margin_chunks: int = 1
## Distância (m) em que o chunk detalhado passa a ser simplificado.
@export var hlod_distance: float = 900.0

@export_group("Litoral")
## Largura total da faixa litorânea (praia + mar), em metros.
@export var coast_strip_width: float = 800.0
## Largura da praia de areia (m), medida a partir da linha da costa.
@export var beach_width: float = 80.0
## Profundidade do mar (m) — o restante da faixa litorânea.
## 800 - 80 = 720 m, mantendo a proporção 9:1 entre mar e praia.
@export var sea_depth: float = 720.0
## Lado do mapa em que fica o litoral: "east" (leste/direita), "west",
## "north" ou "south".
@export var coast_side: String = "east"
## Altura da parede/limite invisível no fim do mar (m).
@export var sea_wall_height: float = 60.0
## Altura média das ondas/espuma desenhadas (m) — apenas visual.
@export var surf_height: float = 0.12

@export_group("Rio")
## Liga/desliga o rio que corta a cidade.
@export var river_enabled: bool = true
## Largura do rio (m).
@export var river_width: float = 60.0
## Profundidade do leito do rio em relação ao nível da rua (m).
@export var river_depth: float = 4.0
## Posição do rio em X (fração de extent_x, 0..1).
@export var river_x_fraction: float = 0.40
## Quantidade de curvas do rio no percurso.
@export var river_bends: int = 7
## Amplitude das curvas do rio (m).
@export var river_meander: float = 120.0

@export_group("Vias")
## Espaçamento da malha viária (m). Define o tamanho das quadras.
##
## ESCALA URBANA: 150 m produz quadras de ~140 m (medianas), o padrão de uma
## cidade real caminhável — o jogador atravessa uma quadra em poucos segundos.
## Valores altos (250 m+) deixavam a cidade com poucas ruas e deslocamento
## arrastado. As avenidas estruturais seguem a cada 4 ruas (~600 m) e as
## arteriais a cada 3 avenidas (~1.800 m).
@export var street_spacing: float = 150.0
## Espaçamento médio entre vias estruturais (m) — reservado.
@export var avenue_spacing: float = 1000.0
## Profundidade máxima de lote (m).
@export var lot_depth_max: float = 26.0
## Largura mínima de lote (m).
@export var lot_width_min: float = 14.0

@export_group("Construções")
@export var cbd_max_height: float = 180.0
@export var high_end_max_height: float = 110.0
@export var mid_max_height: float = 45.0
@export var low_max_height: float = 22.0
## Máximo de construções por quadra (controle de desempenho).
@export var max_buildings_per_block: int = 40

@export_group("Estabelecimentos")
## Meta de postos de gasolina.
@export var target_fuel_stations: int = 14
## Meta para cada uma das demais categorias comerciais.
@export var target_per_other_category: int = 2
## Distância (m) do chão em que o marcador do POI é ancorado.
@export var poi_marker_height: float = 4.0

@export_group("Desempenho")
## Máximo de nós criados por frame durante o streaming.
@export var streaming_budget_nodes_per_frame: int = 900
## Máximo de chunks ativos simultaneamente (trava de segurança).
@export var max_active_chunks: int = 16
## Ativa colisão apenas nos chunks a esta distância (em chunks) do jogador.
@export var collision_radius_chunks: int = 1
## Altura (m) das barreiras físicas invisíveis nas bordas do mapa.
@export var boundary_height: float = 120.0


## Fábrica com os valores padrão.
static func default() -> CityConfig:
	return CityConfig.new()


func extent_vec() -> Vector2:
	return Vector2(extent_x, extent_z)


## Retorna a área total do mapa em m².
func area_m2() -> float:
	return extent_x * extent_z


## Área da faixa litorânea (praia + mar) em m².
func coast_area_m2() -> float:
	return coast_strip_width * extent_z


func beach_area_m2() -> float:
	return beach_width * extent_z


func sea_area_m2() -> float:
	return sea_depth * extent_z


## Fração da largura ocupada pela faixa litorânea (0..1).
func coast_fraction() -> float:
	return clampf(coast_strip_width / maxf(1.0, extent_x), 0.0, 1.0)