extends RefCounted
class_name EstablishmentDefs
## Catálogo dos pontos de interesse da cidade (marcadores, não comércio).
##
## Cada categoria declara: rótulo, meta de distribuição, em quais regiões faz
## sentido (afinidade) e se é "fixa" (praia, aeroporto, marina...) — ou seja,
## posicionada por regra geográfica em vez de sobre um prédio.
##
## Nesta etapa os estabelecimentos são APENAS pontos identificáveis no mapa e
## selecionáveis no GPS. Não há compra, venda, estoque, NPC ou interior.

## Ordem estável (usada em índices e no save futuro).
const CATEGORIES: Array[String] = [
	# Comércio e vestuário
	"clothing_casual", "clothing_sports", "luxury", "thrift", "beachwear",
	"pawnshop", "accessories",
	# Segurança e serviços
	"gun_shop", "gun_shop_premium", "hunting", "barber", "salon", "tattoo",
	"pharmacy",
	# Alimentação e conveniência
	"restaurant", "snack", "drive_thru", "bar", "pub", "liquor",
	"convenience", "supermarket", "grocery", "fuel",
	# Serviços automotivos
	"dealership", "mechanic",
	# Entretenimento e atividades
	"gym", "fight_center", "nightclub", "adult_club", "amusement_park",
	"cinema",
	# Infraestrutura urbana
	"airport", "heliport", "marina", "dock", "subway", "train_station",
	"bus_stop", "bank", "jewelry", "hospital", "police",
	# Áreas naturais
	"beach", "waterfront_leisure", "swim_test_area", "park",
]

const LABEL := {
	"clothing_casual": "Roupas Casuais",
	"clothing_sports": "Roupas Esportivas",
	"luxury": "Loja de Luxo",
	"thrift": "Brechó",
	"beachwear": "Moda Praia",
	"pawnshop": "Casa de Penhores",
	"accessories": "Acessórios",
	"gun_shop": "Loja de Armas",
	"gun_shop_premium": "Armas Premium",
	"hunting": "Loja de Caça",
	"barber": "Barbearia",
	"salon": "Salão de Beleza",
	"tattoo": "Estúdio de Tatuagem",
	"pharmacy": "Farmácia",
	"restaurant": "Restaurante",
	"snack": "Lanchonete",
	"drive_thru": "Drive-thru",
	"bar": "Bar",
	"pub": "Pub",
	"liquor": "Loja de Bebidas",
	"convenience": "Conveniência",
	"supermarket": "Supermercado",
	"grocery": "Mercearia",
	"fuel": "Posto de Gasolina",
	"dealership": "Concessionária",
	"mechanic": "Oficina Mecânica",
	"gym": "Academia",
	"fight_center": "Centro de Luta",
	"nightclub": "Boate",
	"adult_club": "Clube Adulto",
	"amusement_park": "Parque de Diversões",
	"cinema": "Cinema",
	"airport": "Aeroporto",
	"heliport": "Heliporto",
	"marina": "Marina",
	"dock": "Doca",
	"subway": "Estação de Metrô",
	"train_station": "Estação de Trem",
	"bus_stop": "Ponto de Ônibus",
	"bank": "Banco",
	"jewelry": "Joalheria",
	"hospital": "Hospital",
	"police": "Delegacia",
	"beach": "Praia",
	"waterfront_leisure": "Lazer à Beira-mar",
	"swim_test_area": "Área de Natação",
	"park": "Parque",
}

## Categorias "fixas": posicionadas por regra geográfica, não sobre um prédio.
const FIXED_CATEGORIES: Array[String] = [
	"airport", "marina", "dock", "bus_stop", "beach",
	"waterfront_leisure", "swim_test_area", "park", "subway", "train_station",
]

## Meta das categorias fixas (quantas unidades criar).
const FIXED_TARGET := {
	"airport": 1, "marina": 2, "dock": 2, "bus_stop": 14,
	"beach": 2, "waterfront_leisure": 3, "swim_test_area": 1, "park": 6,
	"subway": 5, "train_station": 4,
}

## Ícones do mapa: cada GRUPO de categoria tem uma cor própria, para
## identificação visual imediata na legenda e no mapa. A diferenciação fina
## dentro do grupo continua sendo feita pela FORMA do ícone (ver PoiIcons).
const ICON_COLOR := Color(0.62, 0.86, 1.00)

## Cor por grupo semântico de categoria.
const CATEGORY_GROUP_COLOR := {
	# Vestuário / moda — roxo
	"clothing_casual": Color(0.55, 0.40, 0.85),
	"clothing_sports": Color(0.55, 0.40, 0.85),
	"luxury": Color(0.55, 0.40, 0.85),
	"thrift": Color(0.55, 0.40, 0.85),
	"beachwear": Color(0.55, 0.40, 0.85),
	"pawnshop": Color(0.55, 0.40, 0.85),
	"accessories": Color(0.55, 0.40, 0.85),
	# Armas / segurança privada — grafite
	"gun_shop": Color(0.35, 0.38, 0.45),
	"gun_shop_premium": Color(0.35, 0.38, 0.45),
	"hunting": Color(0.35, 0.38, 0.45),
	# Beleza — rosa
	"barber": Color(0.90, 0.45, 0.65),
	"salon": Color(0.90, 0.45, 0.65),
	"tattoo": Color(0.90, 0.45, 0.65),
	# Saúde — vermelho
	"pharmacy": Color(0.88, 0.25, 0.28),
	"hospital": Color(0.88, 0.25, 0.28),
	# Alimentação — laranja
	"restaurant": Color(0.95, 0.55, 0.15),
	"snack": Color(0.95, 0.55, 0.15),
	"drive_thru": Color(0.95, 0.55, 0.15),
	"bar": Color(0.95, 0.55, 0.15),
	"pub": Color(0.95, 0.55, 0.15),
	"liquor": Color(0.95, 0.55, 0.15),
	# Mercado / conveniência — verde
	"convenience": Color(0.25, 0.65, 0.40),
	"supermarket": Color(0.25, 0.65, 0.40),
	"grocery": Color(0.25, 0.65, 0.40),
	# Combustível / automotivo — âmbar escuro
	"fuel": Color(0.80, 0.60, 0.10),
	"dealership": Color(0.80, 0.60, 0.10),
	"mechanic": Color(0.80, 0.60, 0.10),
	# Entretenimento / esporte — magenta
	"gym": Color(0.85, 0.30, 0.60),
	"fight_center": Color(0.85, 0.30, 0.60),
	"nightclub": Color(0.85, 0.30, 0.60),
	"adult_club": Color(0.85, 0.30, 0.60),
	"amusement_park": Color(0.85, 0.30, 0.60),
	"cinema": Color(0.85, 0.30, 0.60),
	# Transporte / infraestrutura — azul
	"airport": Color(0.20, 0.50, 0.90),
	"heliport": Color(0.20, 0.50, 0.90),
	"marina": Color(0.20, 0.50, 0.90),
	"dock": Color(0.20, 0.50, 0.90),
	"subway": Color(0.20, 0.50, 0.90),
	"train_station": Color(0.20, 0.50, 0.90),
	"bus_stop": Color(0.20, 0.50, 0.90),
	# Serviços civis — azul-escuro
	"bank": Color(0.15, 0.35, 0.70),
	"jewelry": Color(0.15, 0.35, 0.70),
	"police": Color(0.15, 0.35, 0.70),
	# Natureza / lazer — verde-água
	"beach": Color(0.15, 0.70, 0.70),
	"waterfront_leisure": Color(0.15, 0.70, 0.70),
	"swim_test_area": Color(0.15, 0.70, 0.70),
	"park": Color(0.30, 0.70, 0.35),
}

## Afinidade categoria -> regiões preferidas (peso maior = mais provável).
## Só categorias baseadas em prédio aparecem aqui.
const AFFINITY := {
	"clothing_casual": {
		CityTypes.DistrictKind.COMMERCIAL: 5, CityTypes.DistrictKind.CBD: 4,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 2,
	},
	"clothing_sports": {
		CityTypes.DistrictKind.COMMERCIAL: 5, CityTypes.DistrictKind.LEISURE: 3,
		CityTypes.DistrictKind.CBD: 3,
	},
	"luxury": {
		CityTypes.DistrictKind.CBD: 5, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 4,
		CityTypes.DistrictKind.LEISURE: 3,
	},
	"thrift": {
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5, CityTypes.DistrictKind.SUBURBAN: 4,
		CityTypes.DistrictKind.COMMERCIAL: 2,
	},
	"beachwear": {
		CityTypes.DistrictKind.LEISURE: 5, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"pawnshop": {
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5, CityTypes.DistrictKind.INDUSTRIAL: 3,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"accessories": {
		CityTypes.DistrictKind.COMMERCIAL: 5, CityTypes.DistrictKind.CBD: 4,
		CityTypes.DistrictKind.LEISURE: 3,
	},
	"gun_shop": {
		CityTypes.DistrictKind.INDUSTRIAL: 5, CityTypes.DistrictKind.COMMERCIAL: 3,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 3,
	},
	"gun_shop_premium": {
		CityTypes.DistrictKind.CBD: 4, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
	},
	"hunting": {
		CityTypes.DistrictKind.EXPANSION: 5, CityTypes.DistrictKind.SUBURBAN: 4,
		CityTypes.DistrictKind.INDUSTRIAL: 3,
	},
	"barber": {
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5, CityTypes.DistrictKind.RESIDENTIAL_MID: 4,
		CityTypes.DistrictKind.COMMERCIAL: 3, CityTypes.DistrictKind.SUBURBAN: 2,
	},
	"salon": {
		CityTypes.DistrictKind.RESIDENTIAL_MID: 5, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 4,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"tattoo": {
		CityTypes.DistrictKind.LEISURE: 5, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 3,
	},
	"pharmacy": {
		CityTypes.DistrictKind.RESIDENTIAL_MID: 5, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 4, CityTypes.DistrictKind.CBD: 3,
	},
	"restaurant": {
		CityTypes.DistrictKind.CBD: 4, CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.LEISURE: 5, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 2,
	},
	"snack": {
		CityTypes.DistrictKind.COMMERCIAL: 5, CityTypes.DistrictKind.RESIDENTIAL_MID: 4,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 3,
	},
	"drive_thru": {
		CityTypes.DistrictKind.SUBURBAN: 5, CityTypes.DistrictKind.EXPANSION: 4,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"bar": {
		CityTypes.DistrictKind.COMMERCIAL: 4, CityTypes.DistrictKind.LEISURE: 5,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4, CityTypes.DistrictKind.RESIDENTIAL_LOW: 3,
	},
	"pub": {
		CityTypes.DistrictKind.LEISURE: 5, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
		CityTypes.DistrictKind.COMMERCIAL: 4,
	},
	"liquor": {
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5, CityTypes.DistrictKind.SUBURBAN: 4,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"convenience": {
		CityTypes.DistrictKind.CBD: 3, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4, CityTypes.DistrictKind.RESIDENTIAL_LOW: 4,
		CityTypes.DistrictKind.SUBURBAN: 3, CityTypes.DistrictKind.EXPANSION: 3,
		CityTypes.DistrictKind.INDUSTRIAL: 2,
	},
	"supermarket": {
		CityTypes.DistrictKind.RESIDENTIAL_MID: 5, CityTypes.DistrictKind.RESIDENTIAL_LOW: 5,
		CityTypes.DistrictKind.SUBURBAN: 4, CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"grocery": {
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5, CityTypes.DistrictKind.SUBURBAN: 5,
		CityTypes.DistrictKind.EXPANSION: 4, CityTypes.DistrictKind.RESIDENTIAL_MID: 3,
	},
	"fuel": {
		CityTypes.DistrictKind.SUBURBAN: 5, CityTypes.DistrictKind.EXPANSION: 5,
		CityTypes.DistrictKind.INDUSTRIAL: 4, CityTypes.DistrictKind.COMMERCIAL: 3,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 1, CityTypes.DistrictKind.RESIDENTIAL_LOW: 2,
	},
	"dealership": {
		CityTypes.DistrictKind.INDUSTRIAL: 4, CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.EXPANSION: 4, CityTypes.DistrictKind.SUBURBAN: 3,
	},
	"mechanic": {
		CityTypes.DistrictKind.INDUSTRIAL: 5, CityTypes.DistrictKind.RESIDENTIAL_LOW: 4,
		CityTypes.DistrictKind.SUBURBAN: 3, CityTypes.DistrictKind.EXPANSION: 3,
	},
	"gym": {
		CityTypes.DistrictKind.COMMERCIAL: 5, CityTypes.DistrictKind.RESIDENTIAL_MID: 4,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3, CityTypes.DistrictKind.CBD: 2,
	},
	"fight_center": {
		CityTypes.DistrictKind.INDUSTRIAL: 4, CityTypes.DistrictKind.RESIDENTIAL_LOW: 5,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"nightclub": {
		CityTypes.DistrictKind.LEISURE: 5, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.CBD: 3,
	},
	"adult_club": {
		CityTypes.DistrictKind.INDUSTRIAL: 4, CityTypes.DistrictKind.LEISURE: 4,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 3,
	},
	"amusement_park": {
		CityTypes.DistrictKind.LEISURE: 5, CityTypes.DistrictKind.EXPANSION: 4,
		CityTypes.DistrictKind.SUBURBAN: 3,
	},
	"cinema": {
		CityTypes.DistrictKind.CBD: 5, CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.LEISURE: 4,
	},
	"heliport": {
		CityTypes.DistrictKind.CBD: 5, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"subway": {
		CityTypes.DistrictKind.CBD: 5, CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
	},
	"train_station": {
		CityTypes.DistrictKind.CBD: 4, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.SUBURBAN: 4, CityTypes.DistrictKind.EXPANSION: 3,
	},
	"bank": {
		CityTypes.DistrictKind.CBD: 5, CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3, CityTypes.DistrictKind.RESIDENTIAL_MID: 3,
	},
	"jewelry": {
		CityTypes.DistrictKind.CBD: 5, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
	},
	"hospital": {
		CityTypes.DistrictKind.RESIDENTIAL_MID: 5, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.CBD: 4, CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
	},
	"police": {
		CityTypes.DistrictKind.CBD: 4, CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4, CityTypes.DistrictKind.INDUSTRIAL: 3,
	},
}

## Nomes fictícios (originais) por categoria. Onde não há pool, o nome é
## derivado do rótulo + numeral (ver display_name), garantindo unicidade.
const NAME_POOL := {
	"fuel": ["Posto Avenida", "Posto Central", "Posto Bandeirante", "Posto Rodovia",
		"Posto Horizonte", "Posto Ipê", "Posto Norte", "Posto Sul", "Posto Vale",
		"Posto Serra", "Posto Litoral", "Posto Planalto", "Posto Alvorada",
		"Posto Primavera", "Posto Aurora", "Posto Cruzeiro"],
	"restaurant": ["Cantina do Bairro", "Churrascaria Brasa", "Restaurante Sabor",
		"Bistrô da Praça", "Cozinha Mineira", "Peixaria do Porto", "Trattoria Bella"],
	"bar": ["Bar do Zé", "Boteco da Praça", "Bar Relíquia", "Cervejaria do Bairro",
		"Bar Estação", "Pé de Cana", "Bar do Porto"],
	"supermarket": ["Supermercado Bom Preço", "Hiper Central", "Mercado Grande",
		"Super Vale", "Compre Bem", "Atacadão Popular"],
	"grocery": ["Mercearia da Vila", "Empório do Bairro", "Armazém São José",
		"Mercearia Dois Irmãos", "Quitanda Verde"],
	"pharmacy": ["Farmácia Popular", "Drogaria Central", "Farmácia Vida",
		"Farma Bem", "Drogaria Saúde"],
	"gym": ["Academia Corpo Ativo", "Academia Ferro Forte", "Studio Movimento",
		"Fit Zone", "Academia Energia"],
	"cinema": ["Cine Plaza", "Cine Estrela", "Cine Arte", "Multiplex Central"],
	"bank": ["Banco do Povo", "Banco Central Plaza", "Banco Horizonte",
		"Caixa Popular", "Banco União"],
	"hospital": ["Hospital Central", "Hospital São Lucas", "Pronto-Socorro Norte",
		"Hospital Vida Plena"],
	"police": ["Delegacia Central", "Delegacia Norte", "Delegacia Sul",
		"Posto Policial Leste"],
	"luxury": ["Maison Elegance", "Boutique Real", "Casa de Luxo"],
	"jewelry": ["Joalheria Ouro Fino", "Relojoaria Prime", "Gemas & Cia"],
	"nightclub": ["Boate Neon", "Club Vibe", "Disco Aurora"],
	"marina": ["Marina Azul", "Marina do Porto"],
	"dock": ["Doca Central", "Doca Sul"],
	"park": ["Parque das Palmeiras", "Parque Central", "Parque do Lago",
		"Parque Verde", "Parque das Acácias", "Parque Municipal"],
	"beach": ["Praia do Sol", "Praia das Conchas"],
	"waterfront_leisure": ["Orla do Porto", "Calçadão Beira-Mar", "Mirante da Praia"],
	"airport": ["Aeroporto Internacional"],
	"swim_test_area": ["Área de Testes Aquáticos"],
}


static func label(category: String) -> String:
	return String(LABEL.get(category, category))


## Descrição curta para a legenda do mapa (o que é / para que serve).
## Quando não houver entrada específica, devolve string vazia (a legenda então
## mostra apenas o nome da categoria).
const DESCRIPTION := {
	"clothing_casual": "Roupas do dia a dia",
	"clothing_sports": "Artigos esportivos",
	"luxury": "Moda de alto padrão",
	"thrift": "Roupas usadas",
	"beachwear": "Moda praia",
	"pawnshop": "Penhores",
	"accessories": "Bolsas e acessórios",
	"gun_shop": "Armas e munição",
	"gun_shop_premium": "Armas de elite",
	"hunting": "Equipamento de caça",
	"barber": "Corte e barba",
	"salon": "Cabelo e estética",
	"tattoo": "Tatuagem e piercing",
	"pharmacy": "Medicamentos",
	"restaurant": "Refeições",
	"snack": "Comida rápida",
	"drive_thru": "Comida sem descer",
	"bar": "Bebidas e petiscos",
	"pub": "Cerveja e petiscos",
	"liquor": "Bebidas alcoólicas",
	"convenience": "Loja de conveniência",
	"supermarket": "Compras do mês",
	"grocery": "Mercearia",
	"fuel": "Combustível",
	"dealership": "Venda de veículos",
	"mechanic": "Reparos automotivos",
	"gym": "Treino e musculação",
	"fight_center": "Artes marciais",
	"nightclub": "Vida noturna",
	"adult_club": "Clube adulto",
	"amusement_park": "Parque de diversões",
	"cinema": "Filmes",
	"airport": "Voo comercial",
	"heliport": "Pouso de helicópteros",
	"marina": "Atracação de barcos",
	"dock": "Operações portuárias",
	"subway": "Transporte subterrâneo",
	"train_station": "Trem de passageiros",
	"bus_stop": "Parada de ônibus",
	"bank": "Serviços bancários",
	"jewelry": "Joias e relógios",
	"hospital": "Atendimento médico",
	"police": "Segurança pública",
	"beach": "Orla e banho de mar",
	"waterfront_leisure": "Lazer beira-mar",
	"swim_test_area": "Área de natação",
	"park": "Área verde",
}


static func description(category: String) -> String:
	return String(DESCRIPTION.get(category, ""))


static func icon_color(category: String) -> Color:
	return CATEGORY_GROUP_COLOR.get(category, ICON_COLOR)


static func is_fixed(category: String) -> bool:
	return FIXED_CATEGORIES.has(category)


static func affinity(category: String, district: int) -> int:
	var table: Dictionary = AFFINITY.get(category, {})
	return int(table.get(district, 0))


static func display_name(category: String, index: int) -> String:
	var pool: Array = NAME_POOL.get(category, [])
	if pool.is_empty():
		var base := label(category)
		if index == 0:
			return base
		return "%s %s" % [base, _roman(index + 1)]
	var name := String(pool[index % pool.size()])
	var cycle := int(index / pool.size())
	if cycle == 0:
		return name
	return "%s %s" % [name, _roman(cycle + 1)]


static func _roman(value: int) -> String:
	const NUMERALS: Array[String] = ["", "II", "III", "IV", "V", "VI", "VII",
		"VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI"]
	if value < NUMERALS.size():
		return NUMERALS[value]
	return str(value)


## Meta de distribuição por categoria.
static func target(category: String, config: CityConfig) -> int:
	if is_fixed(category):
		return int(FIXED_TARGET.get(category, 1))
	if category == "fuel":
		return config.target_fuel_stations
	return config.target_per_other_category
