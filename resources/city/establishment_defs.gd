extends RefCounted
class_name EstablishmentDefs
## Catálogo dos estabelecimentos comerciais e regras de afinidade.
##
## Cada categoria declara a meta de distribuição e em quais regiões ela faz
## sentido. O posicionador usa essa afinidade para distribuir as lojas de
## forma coerente com o bairro, em vez de espalhá-las aleatoriamente.

## Ordem estável (usada em índices e no save futuro).
const CATEGORIES: Array[String] = [
	"fuel", "restaurant", "gym", "clothing", "convenience", "supermarket",
	"grocery", "bar", "gun_shop", "accessories", "barber", "mall",
]

const LABEL := {
	"fuel": "Posto de Gasolina",
	"restaurant": "Restaurante",
	"gym": "Academia",
	"clothing": "Loja de Roupas",
	"convenience": "Loja de Conveniência",
	"supermarket": "Supermercado",
	"grocery": "Mercearia",
	"bar": "Bar",
	"gun_shop": "Loja de Armas",
	"accessories": "Loja de Acessórios",
	"barber": "Cabeleireiro",
	"mall": "Shopping",
}

## Cor do ícone no minimapa (todos os POIs são azul-claro por padrão; a cor
## só diferencia o marcador quando o jogador chega perto).
const ICON_COLOR := {
	"fuel": Color(0.62, 0.86, 1.00),
	"restaurant": Color(0.62, 0.86, 1.00),
	"gym": Color(0.62, 0.86, 1.00),
	"clothing": Color(0.62, 0.86, 1.00),
	"convenience": Color(0.62, 0.86, 1.00),
	"supermarket": Color(0.62, 0.86, 1.00),
	"grocery": Color(0.62, 0.86, 1.00),
	"bar": Color(0.62, 0.86, 1.00),
	"gun_shop": Color(0.62, 0.86, 1.00),
	"accessories": Color(0.62, 0.86, 1.00),
	"barber": Color(0.62, 0.86, 1.00),
	"mall": Color(0.62, 0.86, 1.00),
}

## Afinidade categoria -> regiões preferidas (peso maior = mais provável).
const AFFINITY := {
	"fuel": {
		CityTypes.DistrictKind.SUBURBAN: 5,
		CityTypes.DistrictKind.EXPANSION: 5,
		CityTypes.DistrictKind.INDUSTRIAL: 4,
		CityTypes.DistrictKind.COMMERCIAL: 3,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 1,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 2,
	},
	"restaurant": {
		CityTypes.DistrictKind.CBD: 4,
		CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.LEISURE: 5,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 2,
	},
	"gym": {
		CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
		CityTypes.DistrictKind.CBD: 2,
	},
	"clothing": {
		CityTypes.DistrictKind.CBD: 5,
		CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 2,
	},
	"convenience": {
		CityTypes.DistrictKind.CBD: 3,
		CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 4,
		CityTypes.DistrictKind.SUBURBAN: 3,
		CityTypes.DistrictKind.EXPANSION: 3,
		CityTypes.DistrictKind.INDUSTRIAL: 2,
	},
	"supermarket": {
		CityTypes.DistrictKind.RESIDENTIAL_MID: 5,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5,
		CityTypes.DistrictKind.SUBURBAN: 4,
		CityTypes.DistrictKind.COMMERCIAL: 3,
	},
	"grocery": {
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5,
		CityTypes.DistrictKind.SUBURBAN: 5,
		CityTypes.DistrictKind.EXPANSION: 4,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 3,
	},
	"bar": {
		CityTypes.DistrictKind.COMMERCIAL: 4,
		CityTypes.DistrictKind.LEISURE: 5,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 3,
		CityTypes.DistrictKind.CBD: 2,
	},
	"gun_shop": {
		CityTypes.DistrictKind.INDUSTRIAL: 5,
		CityTypes.DistrictKind.COMMERCIAL: 3,
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 3,
		CityTypes.DistrictKind.EXPANSION: 2,
	},
	"accessories": {
		CityTypes.DistrictKind.CBD: 4,
		CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.LEISURE: 3,
	},
	"barber": {
		CityTypes.DistrictKind.RESIDENTIAL_LOW: 5,
		CityTypes.DistrictKind.RESIDENTIAL_MID: 4,
		CityTypes.DistrictKind.COMMERCIAL: 3,
		CityTypes.DistrictKind.SUBURBAN: 2,
	},
	"mall": {
		CityTypes.DistrictKind.CBD: 5,
		CityTypes.DistrictKind.COMMERCIAL: 5,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: 3,
	},
}

## Nomes fictícios (originais) por categoria, usados no GPS/minimapa.
const NAME_POOL := {
	"fuel": ["Posto Avenida", "Posto Central", "Posto Bandeirante", "Posto Rodovia",
		"Posto Horizonte", "Posto Ipê", "Posto Norte", "Posto Sul",
		"Posto Vale", "Posto Serra", "Posto Litoral", "Posto Planalto",
		"Posto Alvorada", "Posto Primavera", "Posto Aurora", "Posto Cruzeiro"],
	"restaurant": ["Cantina do Bairro", "Churrascaria Brasa", "Restaurante Sabor",
		"Bistrô da Praça", "Cozinha Mineira", "Peixaria do Porto",
		"Trattoria Bella", "Tempero Caseiro", "Lanchonete Estrela"],
	"gym": ["Academia Corpo Ativo", "Academia Ferro Forte", "Studio Movimento",
		"Academia Central", "Fit Zone", "Academia Energia", "Box Treino"],
	"clothing": ["Moda Urbana", "Boutique Elegance", "Loja Estilo",
		"Vestir Bem", "Casa da Moda", "Trend Store", "Alfaiataria Real"],
	"convenience": ["Conveniência 24h", "Loja da Esquina", "Mercadinho Rápido",
		"Prático Store", "Conveniência Central", "Mini Market", "Express 24"],
	"supermarket": ["Supermercado Bom Preço", "Hiper Central", "Mercado Grande",
		"Super Vale", "Compre Bem", "Super Família", "Atacadão Popular"],
	"grocery": ["Mercearia da Vila", "Empório do Bairro", "Armazém São José",
		"Mercearia Dois Irmãos", "Casa de Secos e Molhados", "Quitanda Verde"],
	"bar": ["Bar do Zé", "Boteco da Praça", "Bar Relíquia", "Cervejaria do Bairro",
		"Bar Estação", "Pé de Cana", "Bar do Porto", "Boteco Central"],
	"gun_shop": ["Armeria Central", "Casa do Tiro", "Loja do Caçador",
		"Arsenal Esportivo", "Armeria Norte", "Tiro Certo"],
	"accessories": ["Acessórios Prime", "Loja do Som", "Tech Store",
		"Relojoaria Central", "Ótica Visão", "Gadget House"],
	"barber": ["Barbearia Clássica", "Salão Beleza", "Corte Nobre",
		"Barbearia do Zé", "Studio Cabelo", "Navalha de Ouro"],
	"mall": ["Shopping Central Plaza", "Shopping Norte", "Shopping Sul",
		"Galeria Comercial", "Shopping das Palmeiras", "Center Mall"],
}


static func label(category: String) -> String:
	return String(LABEL.get(category, category))


static func icon_color(category: String) -> Color:
	return ICON_COLOR.get(category, Color(0.62, 0.86, 1.0))


static func affinity(category: String, district: int) -> int:
	var table: Dictionary = AFFINITY.get(category, {})
	return int(table.get(district, 0))


static func display_name(category: String, index: int) -> String:
	var pool: Array = NAME_POOL.get(category, [])
	if pool.is_empty():
		return label(category)
	var base := String(pool[index % pool.size()])
	# Quando há mais unidades que nomes, diferencia com sufixo numérico para
	# nunca repetir o nome de um estabelecimento.
	var cycle := int(index / pool.size())
	if cycle == 0:
		return base
	return "%s %s" % [base, _roman(cycle + 1)]


static func _roman(value: int) -> String:
	const NUMERALS: Array[String] = ["", "II", "III", "IV", "V", "VI", "VII", "VIII"]
	if value < NUMERALS.size():
		return NUMERALS[value]
	return str(value)


## Meta de distribuição por categoria.
static func target(category: String, config: CityConfig) -> int:
	if category == "fuel":
		return config.target_fuel_stations
	return config.target_per_other_category