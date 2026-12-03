extends RefCounted
class_name DistrictProfile
## Perfil visual e volumétrico de cada tipo de região.
##
## Define faixa de altura, recuo frontal, densidade de ocupação, paleta de
## fachada e estilo de cobertura. O gerador de prédios consulta apenas este
## perfil, então adicionar um bairro novo é adicionar uma entrada aqui.

## Retorna o dicionário de parâmetros de uma região.
##   min_height / max_height: faixa de altura (m)
##   setback: recuo frontal em relação à calçada (m)
##   fill: fração da testada ocupada por lotes (0..1)
##   colors: paleta de fachada
##   roof: 0 = laje plana, 1 = telhado inclinado, 2 = cobertura técnica
##   glass: 0..1 quanto a fachada é envidraçada (afeta o shader)
static func for_kind(kind: int, config: CityConfig) -> Dictionary:
	match kind:
		CityTypes.DistrictKind.CBD:
			return {
					"min_height": 16.0,
				"max_height": config.cbd_max_height,
				"setback": 0.0,
				"fill": 0.94,
				"colors": [
					Color(0.42, 0.46, 0.52), Color(0.36, 0.40, 0.47),
					Color(0.52, 0.55, 0.60), Color(0.30, 0.35, 0.42),
					Color(0.58, 0.60, 0.62),
				],
				"roof": 2,
				"glass": 0.78,
					"lot_width": 9.0,
					"height_curve": 0.55,
					"lot_depth": 9.0,
			}
		CityTypes.DistrictKind.COMMERCIAL:
			return {
					"min_height": 7.0,
					"max_height": 18.0,
				"setback": 0.0,
				"fill": 0.92,
				"colors": [
					Color(0.66, 0.58, 0.48), Color(0.58, 0.54, 0.50),
					Color(0.72, 0.66, 0.56), Color(0.48, 0.50, 0.54),
					Color(0.62, 0.48, 0.42),
				],
				"roof": 0,
				"glass": 0.46,
					"lot_width": 8.0,
					"height_curve": 1.1,
					"lot_depth": 8.0,
			}
		CityTypes.DistrictKind.RESIDENTIAL_HIGH:
			return {
					"min_height": 10.0,
					"max_height": config.high_end_max_height,
					"setback": 2.0,
				"fill": 0.62,
				"colors": [
					Color(0.78, 0.74, 0.68), Color(0.70, 0.66, 0.60),
					Color(0.84, 0.82, 0.78), Color(0.60, 0.58, 0.56),
					Color(0.74, 0.68, 0.58),
				],
				"roof": 0,
				"glass": 0.34,
					"lot_width": 9.0,
					"height_curve": 1.4,
					"lot_depth": 9.0,
			}
		CityTypes.DistrictKind.RESIDENTIAL_MID:
			return {
					"min_height": 5.0,
					"max_height": config.mid_max_height,
					"setback": 1.6,
				"fill": 0.74,
				"colors": [
					Color(0.76, 0.70, 0.62), Color(0.68, 0.62, 0.56),
					Color(0.82, 0.78, 0.70), Color(0.64, 0.66, 0.64),
					Color(0.72, 0.60, 0.52),
				],
				"roof": 1,
				"glass": 0.18,
					"lot_width": 8.0,
					"height_curve": 1.8,
					"lot_depth": 8.0,
			}
		CityTypes.DistrictKind.RESIDENTIAL_LOW:
			return {
					"min_height": 3.2,
					"max_height": config.low_max_height,
					"setback": 1.4,
				"fill": 0.70,
				"colors": [
					Color(0.74, 0.68, 0.56), Color(0.66, 0.58, 0.50),
					Color(0.80, 0.74, 0.62), Color(0.60, 0.62, 0.58),
					Color(0.70, 0.54, 0.46), Color(0.56, 0.60, 0.64),
				],
				"roof": 1,
				"glass": 0.10,
					"lot_width": 7.0,
					"height_curve": 2.2,
					"lot_depth": 7.0,
			}
		CityTypes.DistrictKind.INDUSTRIAL:
			return {
					"min_height": 4.5,
					"max_height": 13.0,
					"setback": 2.5,
				"fill": 0.55,
				"colors": [
					Color(0.50, 0.52, 0.55), Color(0.44, 0.46, 0.48),
					Color(0.58, 0.56, 0.52), Color(0.40, 0.44, 0.46),
				],
				"roof": 0,
				"glass": 0.12,
					"lot_width": 12.0,
					"height_curve": 1.6,
					"lot_depth": 10.0,
			}
		CityTypes.DistrictKind.LEISURE:
			return {
					"min_height": 3.5,
					"max_height": 10.0,
					"setback": 3.0,
				"fill": 0.22,
				"colors": [
					Color(0.80, 0.72, 0.60), Color(0.70, 0.68, 0.64),
					Color(0.62, 0.56, 0.50),
				],
				"roof": 0,
				"glass": 0.30,
					"lot_width": 10.0,
					"height_curve": 2.0,
					"lot_depth": 10.0,
			}
		CityTypes.DistrictKind.SUBURBAN:
			return {
					"min_height": 3.2,
					"max_height": 8.0,
					"setback": 2.5,
				"fill": 0.42,
				"colors": [
					Color(0.78, 0.72, 0.60), Color(0.70, 0.62, 0.52),
					Color(0.82, 0.78, 0.70), Color(0.64, 0.66, 0.60),
				],
				"roof": 1,
				"glass": 0.08,
					"lot_width": 8.0,
					"height_curve": 2.2,
					"lot_depth": 8.0,
			}
		_:
			# EXPANSION
			return {
					"min_height": 3.2,
					"max_height": 10.0,
					"setback": 3.0,
				"fill": 0.30,
				"colors": [
					Color(0.76, 0.70, 0.62), Color(0.68, 0.64, 0.58),
					Color(0.80, 0.76, 0.68),
				],
				"roof": 1,
				"glass": 0.08,
					"lot_width": 9.0,
					"height_curve": 2.2,
					"lot_depth": 9.0,
			}