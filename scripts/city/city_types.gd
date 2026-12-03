extends RefCounted
class_name CityTypes
## Constantes e enums compartilhados por todo o módulo urbano.
##
## Ponto único de verdade para classificações de via e de região. Evita que
## cada sistema (gerador, streaming, minimapa, GPS) invente sua própria
## numeração e quebre a integração entre eles.

enum RoadClass {
	HIGHWAY,      # rodovia / anel viário
	ARTERIAL,     # via arterial (eixo estrutural da cidade)
	AVENUE,       # avenida larga de mão dupla
	COMMERCIAL,   # via comercial com estacionamento
	STREET,       # rua de bairro
	RESIDENTIAL,  # rua residencial estreita
	ACCESS,       # alça de acesso / retorno
}

enum DistrictKind {
	CBD,               # centro comercial e financeiro
	COMMERCIAL,        # corredor comercial
	RESIDENTIAL_HIGH,  # alto padrão
	RESIDENTIAL_MID,   # classe média
	RESIDENTIAL_LOW,   # popular
	INDUSTRIAL,        # região industrial
	LEISURE,           # lazer e entretenimento
	SUBURBAN,          # suburbano
	EXPANSION,         # expansão urbana
}

## Largura total do leito carroçável (m). Numa malha de 300 m as vias
## precisam ser estreitas: a soma das larguras não pode engolir a quadra.
const ROAD_WIDTH := {
	RoadClass.HIGHWAY: 14.0,
	RoadClass.ARTERIAL: 12.0,
	RoadClass.AVENUE: 10.0,
	RoadClass.COMMERCIAL: 9.0,
	RoadClass.STREET: 7.0,
	RoadClass.RESIDENTIAL: 6.0,
	RoadClass.ACCESS: 5.0,
}

## Número de faixas por sentido (usado pelo futuro sistema de tráfego).
const ROAD_LANES_PER_DIRECTION := {
	RoadClass.HIGHWAY: 2,
	RoadClass.ARTERIAL: 2,
	RoadClass.AVENUE: 2,
	RoadClass.COMMERCIAL: 1,
	RoadClass.STREET: 1,
	RoadClass.RESIDENTIAL: 1,
	RoadClass.ACCESS: 1,
}

## Velocidade de projeto (m/s). Usada como custo-base do GPS: a rota prefere
## avenidas e rodovias, não apenas o caminho mais curto.
const ROAD_SPEED := {
	RoadClass.HIGHWAY: 27.0,
	RoadClass.ARTERIAL: 21.0,
	RoadClass.AVENUE: 15.0,
	RoadClass.COMMERCIAL: 12.0,
	RoadClass.STREET: 10.0,
	RoadClass.RESIDENTIAL: 8.0,
	RoadClass.ACCESS: 9.0,
}

## Largura da calçada (m).
const SIDEWALK_WIDTH := 1.6
## Altura do meio-fio (m).
const CURB_HEIGHT := 0.15

const DISTRICT_LABEL := {
	DistrictKind.CBD: "Centro Financeiro",
	DistrictKind.COMMERCIAL: "Corredor Comercial",
	DistrictKind.RESIDENTIAL_HIGH: "Alto Padrão",
	DistrictKind.RESIDENTIAL_MID: "Classe Média",
	DistrictKind.RESIDENTIAL_LOW: "Bairro Popular",
	DistrictKind.INDUSTRIAL: "Distrito Industrial",
	DistrictKind.LEISURE: "Lazer e Entretenimento",
	DistrictKind.SUBURBAN: "Subúrbio",
	DistrictKind.EXPANSION: "Expansão Urbana",
}

const ROAD_LABEL := {
	RoadClass.HIGHWAY: "Rodovia",
	RoadClass.ARTERIAL: "Via Arterial",
	RoadClass.AVENUE: "Avenida",
	RoadClass.COMMERCIAL: "Via Comercial",
	RoadClass.STREET: "Rua",
	RoadClass.RESIDENTIAL: "Rua Residencial",
	RoadClass.ACCESS: "Alça de Acesso",
}


static func road_width(road_class: int) -> float:
	return float(ROAD_WIDTH.get(road_class, 12.0))


static func road_speed(road_class: int) -> float:
	return float(ROAD_SPEED.get(road_class, 10.0))


static func district_label(kind: int) -> String:
	return String(DISTRICT_LABEL.get(kind, "Região"))


static func road_label(road_class: int) -> String:
	return String(ROAD_LABEL.get(road_class, "Via"))