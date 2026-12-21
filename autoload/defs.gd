extends Node
## Catálogo central de definições do jogo (autoload "Defs").
## Aqui ficam os IDs numéricos de terrenos, minérios, objetos e biomas.
## Usamos IDs inteiros pequenos porque os chunks guardam tudo em PackedByteArray
## (1 byte por tile), o que é leve na memória e fácil de mandar pela rede.
## IMPORTANTE: só acrescente valores NO FINAL dos enums, para não mudar IDs antigos.

# Projeção ISOMÉTRICA 2:1. A lógica do jogo continua numa grade quadrada
# (tile x,y); só o desenho é "losango". Um tile ocupa 32x16 px na tela.
const TILE_W := 32 ## largura do losango em pixels
const TILE_H := 16 ## altura do losango em pixels
const LEVEL_HEIGHT := 8 ## pixels que cada "nível" de altura sobe na tela
const CHUNK_SIZE := 32 ## tiles por lado de um chunk

# --- Biomas ---------------------------------------------------------------
## MASMORRA: o "andar de baixo", onde ficam os interiores das masmorras
## (longe do mapa normal; ver DungeonSites.PLANE_Y).
enum Biome { PLANALTO, CAVERNAS, PANTANO, MASMORRA, DESERTO, FLORESTA, TUNDRA }

const BIOME_NAMES := {
	Biome.PLANALTO: "Planalto",
	Biome.CAVERNAS: "Cavernas Escuras",
	Biome.PANTANO: "Pântano",
	Biome.MASMORRA: "Masmorra",
	Biome.DESERTO: "Deserto",
	Biome.FLORESTA: "Floresta Antiga",
	Biome.TUNDRA: "Tundra"
}

# --- Terreno (chão / paredes) ---------------------------------------------
# 0 é reservado para "vazio" (nunca aparece num chunk gerado).
enum Ground {
	NONE,
	PLANALTO_ROCHA,   # chão comum do planalto
	PLANALTO_TERRA,   # variação de terra
	PLANALTO_PAREDE,  # rochedo baixo (sólido, 1 nível)
	CAVERNA_CHAO,     # chão escuro de caverna (também nos túneis das montanhas)
	CAVERNA_PAREDE,   # parede das cavernas (sólido, 5 níveis: paredão alto)
	PANTANO_LAMA,     # chão do pântano
	PANTANO_AGUA,     # água rasa (não dá para construir)
	MONTANHA,         # encosta de montanha (sólido, 2 níveis)
	MONTANHA_ALTA,    # montanha alta (sólido, 3 níveis)
	PLANALTO_GRAMA,   # chão gramado (onde nascem os bosques)
	PICO_NEVADO,      # pico com neve (sólido, 4 níveis)
	# --- Masmorras (interiores; ver world/dungeon_layouts.gd) ---
	DG_VAZIO,         # breu fora das salas (não dá para pisar)
	CRIPTA_CHAO, CRIPTA_PAREDE,
	MINA_CHAO, MINA_PAREDE,
	TEMPLO_CHAO, TEMPLO_PAREDE,
	GELO_CHAO, GELO_PAREDE,
	FORJA_CHAO, FORJA_PAREDE,
	CASTELO_CHAO, CASTELO_PAREDE,
	AGUA_FUNDA,       # rio/fosso (não dá para pisar)
	LAVA,             # rio de lava (não dá para pisar, brilha)
	ABISMO,           # fenda sem fundo (não dá para pisar)
	PONTE,            # ponte de madeira por cima de água/lava/abismo
	# --- Biomas distantes ---
	AREIA,            # deserto
	ARENITO,          # mesa de arenito (sólido, 1 nível)
	FLORESTA_CHAO,    # chão musgoso da floresta antiga
	NEVE,             # tundra
	GELO,             # lago congelado (anda, não constrói)
	ROCHA_GELADA,     # rochedo com neve (sólido, 1 nível)
}

## "height": quantos níveis o bloco sobe (0 = chão plano).
## "climbable": dá para andar POR CIMA (montanhas em degraus). Paredes de
## caverna não são escaláveis. "solid" continua valendo para construção.
## "color": placeholder usado até termos arte de verdade.
const GROUND_INFO := {
	Ground.PLANALTO_ROCHA: {"name": "Rocha do planalto", "color": Color("6f7a5c"), "solid": false, "buildable": true, "height": 0},
	Ground.PLANALTO_TERRA: {"name": "Terra do planalto", "color": Color("7d7350"), "solid": false, "buildable": true, "height": 0},
	Ground.PLANALTO_GRAMA: {"name": "Grama", "color": Color("5b7f3e"), "solid": false, "buildable": true, "height": 0},
	Ground.PLANALTO_PAREDE: {"name": "Rochedo", "color": Color("6b6a5e"), "solid": true, "buildable": false, "climbable": true, "height": 1},
	Ground.MONTANHA: {"name": "Montanha", "color": Color("77726a"), "solid": true, "buildable": false, "climbable": true, "height": 2},
	Ground.MONTANHA_ALTA: {"name": "Montanha alta", "color": Color("837d74"), "solid": true, "buildable": false, "climbable": true, "height": 3},
	Ground.PICO_NEVADO: {"name": "Pico nevado", "color": Color("8e8880"), "solid": true, "buildable": false, "climbable": true, "height": 4, "snow": true},
	Ground.CAVERNA_CHAO: {"name": "Chão da caverna", "color": Color("3b3346"), "solid": false, "buildable": true, "height": 0},
	Ground.CAVERNA_PAREDE: {"name": "Parede da caverna", "color": Color("4a4058"), "solid": true, "buildable": false, "height": 5},
	Ground.PANTANO_LAMA: {"name": "Lama", "color": Color("4a5233"), "solid": false, "buildable": true, "height": 0},
	Ground.PANTANO_AGUA: {"name": "Água rasa", "color": Color("2c4a4a"), "solid": false, "buildable": false, "height": 0},
	# Masmorras. "style" diz como desenhar: chão "lajes"/"terra"/"gelo";
	# parede "tijolos"/"rocha"/"gelo"/"basalto". "liquid": chão plano onde não se pisa.
	Ground.DG_VAZIO: {"name": "Breu", "color": Color("07060b"), "solid": true, "buildable": false, "height": 0, "liquid": true},
	Ground.CRIPTA_CHAO: {"name": "Lajes da cripta", "color": Color("6a6c70"), "solid": false, "buildable": false, "height": 0, "style": "lajes", "texture": "cripta_piso"},
	Ground.CRIPTA_PAREDE: {"name": "Parede da cripta", "color": Color("5d6066"), "solid": true, "buildable": false, "height": 3, "style": "tijolos", "texture": "cripta_parede"},
	Ground.MINA_CHAO: {"name": "Chão da mina", "color": Color("6e5a48"), "solid": false, "buildable": false, "height": 0, "style": "terra"},
	Ground.MINA_PAREDE: {"name": "Rocha da mina", "color": Color("4e4552"), "solid": true, "buildable": false, "height": 3, "style": "rocha", "crystals": true},
	Ground.TEMPLO_CHAO: {"name": "Lajes do templo", "color": Color("7d8064"), "solid": false, "buildable": false, "height": 0, "style": "lajes", "moss": true},
	Ground.TEMPLO_PAREDE: {"name": "Muro do templo", "color": Color("8a8a6c"), "solid": true, "buildable": false, "height": 3, "style": "tijolos", "moss": true},
	Ground.GELO_CHAO: {"name": "Neve compacta", "color": Color("7c93a8"), "solid": false, "buildable": false, "height": 0, "style": "gelo"},
	Ground.GELO_PAREDE: {"name": "Paredão de gelo", "color": Color("6f9cc0"), "solid": true, "buildable": false, "height": 3, "style": "gelo"},
	Ground.FORJA_CHAO: {"name": "Lajes de basalto", "color": Color("4a4040"), "solid": false, "buildable": false, "height": 0, "style": "lajes"},
	Ground.FORJA_PAREDE: {"name": "Rocha vulcânica", "color": Color("3c3232"), "solid": true, "buildable": false, "height": 3, "style": "basalto"},
	Ground.CASTELO_CHAO: {"name": "Piso do castelo", "color": Color("5c5468"), "solid": false, "buildable": false, "height": 0, "style": "lajes"},
	Ground.CASTELO_PAREDE: {"name": "Muralha sombria", "color": Color("4e4758"), "solid": true, "buildable": false, "height": 3, "style": "tijolos"},
	Ground.AGUA_FUNDA: {"name": "Água funda", "color": Color("1f4a66"), "solid": true, "buildable": false, "height": 0, "liquid": true},
	Ground.LAVA: {"name": "Lava", "color": Color("e0601c"), "solid": true, "buildable": false, "height": 0, "liquid": true},
	Ground.ABISMO: {"name": "Abismo", "color": Color("0c0f18"), "solid": true, "buildable": false, "height": 0, "liquid": true},
	Ground.PONTE: {"name": "Ponte", "color": Color("8a6440"), "solid": false, "buildable": false, "height": 0},
	Ground.AREIA: {"name": "Areia", "color": Color("c9a66b"), "solid": false, "buildable": true, "height": 0},
	Ground.ARENITO: {"name": "Arenito", "color": Color("a8794a"), "solid": true, "buildable": false, "climbable": true, "height": 1},
	Ground.FLORESTA_CHAO: {"name": "Chão da floresta", "color": Color("3d5228"), "solid": false, "buildable": true, "height": 0},
	Ground.NEVE: {"name": "Neve", "color": Color("c9d6e2"), "solid": false, "buildable": true, "height": 0},
	Ground.GELO: {"name": "Gelo", "color": Color("8fbcd8"), "solid": false, "buildable": false, "height": 0},
	Ground.ROCHA_GELADA: {"name": "Rocha gelada", "color": Color("7d8898"), "solid": true, "buildable": false, "climbable": true, "height": 1, "snow": true},
}

# --- Itens (o que vai para inventários, esteiras e máquinas) ---------------
enum Item { NONE, MINERIO_FERRO, MINERIO_COBRE, CARVAO, CRISTAL_PULSANTE, METAL_VIVO, ESPADA, ARCO, CAJADO, MACHADO,
	# materiais processados e drops
	BARRA_FERRO, BARRA_COBRE, LIGA_VIVA, ESSENCIA, OSSO,
	# consumíveis
	POCAO_VIDA, POCAO_MANA,
	# armas melhores (mesmo jeito de atacar, mais dano)
	ESPADA_2, ARCO_2, CAJADO_2, MACHADO_2, ESPADA_3, ARCO_3, CAJADO_3, MACHADO_3,
	# armas novas
	LANCA, ADAGAS, BESTA,
	# armaduras e acessórios
	ARMADURA_1, ARMADURA_2, ARMADURA_3, ANEL_VIDA, AMULETO_MANA, BOTAS_VENTO,
	# troféus dos chefes
	COROA_REI, NUCLEO_GOLEM, CORACAO_ENT, PELE_YETI, CHIFRE_DEMONIO, FILACTERIO,
	# itens das construções novas
	MUNICAO, CAMA,
	# coleta (árvores e pedras) e ferramentas
	MADEIRA, PEDRA, PICARETA_1, PICARETA_2, PICARETA_3, PICARETA_4,
	# armas fabricáveis com elemento
	CLAVA, MARTELO, CAJADO_FOGO, CAJADO_GELO, ARCO_FOGO, ESPADA_SAGRADA, LANCA_GELO }

# --- Minérios (desenhados por cima do chão) --------------------------------
enum Ore { NONE, FERRO, COBRE, CARVAO, CRISTAL_PULSANTE, METAL_VIVO }

## "biomes": onde a jazida aparece. "freq"/"threshold": controlam tamanho e
## raridade das manchas de minério no ruído (threshold maior = mais raro).
## "item": o que sai ao minerar. "hardness": segundos para tirar 1 item na mão.
## "amount": quantos itens cada tile de jazida tem antes de se esgotar.
const ORE_INFO := {
	Ore.FERRO: {"name": "Ferro", "color": Color("b8b2a8"), "biomes": [Biome.PLANALTO, Biome.DESERTO, Biome.TUNDRA], "freq": 0.09, "threshold": 0.62, "tier": 1, "item": Item.MINERIO_FERRO, "hardness": 0.7, "amount": 60},
	Ore.COBRE: {"name": "Cobre", "color": Color("d0844a"), "biomes": [Biome.PLANALTO, Biome.PANTANO, Biome.DESERTO], "freq": 0.09, "threshold": 0.64, "tier": 1, "item": Item.MINERIO_COBRE, "hardness": 0.6, "amount": 60},
	Ore.CARVAO: {"name": "Carvão", "color": Color("2a2a2a"), "biomes": [Biome.PLANALTO, Biome.CAVERNAS, Biome.FLORESTA], "freq": 0.1, "threshold": 0.65, "tier": 1, "item": Item.CARVAO, "hardness": 0.5, "amount": 80},
	Ore.CRISTAL_PULSANTE: {"name": "Cristal pulsante", "color": Color("c46cff"), "biomes": [Biome.CAVERNAS, Biome.TUNDRA], "freq": 0.12, "threshold": 0.6, "tier": 2, "item": Item.CRISTAL_PULSANTE, "hardness": 1.2, "amount": 40},
	Ore.METAL_VIVO: {"name": "Metal vivo", "color": Color("5fd38a"), "biomes": [Biome.PANTANO, Biome.FLORESTA], "freq": 0.1, "threshold": 0.63, "tier": 3, "item": Item.METAL_VIVO, "hardness": 1.0, "amount": 40},
}

## Nome e cor (placeholder) de cada item.

## "stack": quanto cabe num slot. "equip": em que slot de equipamento o item
## pode ir ("arma", "armadura", "acessorio"); ausente = não é equipável.
const ITEM_INFO := {
	Item.MINERIO_FERRO: {"name": "Minério de ferro", "color": Color("b8b2a8"), "stack": 100,
		"desc": "Metal comum do planalto. Base de quase toda a construção."},
	Item.MINERIO_COBRE: {"name": "Minério de cobre", "color": Color("d0844a"), "stack": 100,
		"desc": "Bom condutor. Usado em fios, esteiras e circuitos."},
	Item.CARVAO: {"name": "Carvão", "color": Color("3a3a3a"), "stack": 100,
		"desc": "Combustível para fornalhas e geradores."},
	Item.CRISTAL_PULSANTE: {"name": "Cristal pulsante", "color": Color("c46cff"), "stack": 50,
		"desc": "Gera energia... mas explode se ficar parado muito tempo."},
	Item.METAL_VIVO: {"name": "Metal vivo", "color": Color("5fd38a"), "stack": 50,
		"desc": "Se regenera depois de minerado. Atrai criaturas."},
	Item.ESPADA: {"name": "Espada de ferro", "color": Color("c8ccd4"), "stack": 1, "equip": "arma", "art": 0,
		"desc": "Golpe em arco na frente. Especial: investida."},
	Item.ARCO: {"name": "Arco de madeira", "color": Color("a8743a"), "stack": 1, "equip": "arma", "art": 1,
		"desc": "Flecha na direção do mouse. Especial: segure para carregar um tiro que atravessa."},
	Item.CAJADO: {"name": "Cajado de cristal", "color": Color("b07ae8"), "stack": 1, "equip": "arma", "art": 2,
		"desc": "Orbe mágico que explode (gasta mana). Especial: anel de gelo que deixa lento."},
	Item.MACHADO: {"name": "Machado pesado", "color": Color("9a8a7a"), "stack": 1, "equip": "arma", "art": 3,
		"desc": "Pancada lenta e forte que empurra. Especial: golpe no chão que atordoa."},
	# --- materiais ---
	Item.BARRA_FERRO: {"name": "Barra de ferro", "color": Color("d4d8de"), "stack": 100,
		"desc": "Ferro derretido na fornalha. Base das armas e armaduras."},
	Item.BARRA_COBRE: {"name": "Barra de cobre", "color": Color("e8955a"), "stack": 100,
		"desc": "Cobre derretido na fornalha. Usado em máquinas."},
	Item.LIGA_VIVA: {"name": "Liga viva", "color": Color("6ae0c0"), "stack": 50,
		"desc": "Metal vivo fundido com cristal pulsante. O melhor material que existe."},
	Item.ESSENCIA: {"name": "Essência sombria", "color": Color("9a6ad8"), "stack": 100,
		"desc": "Resto das criaturas das masmorras. Usada em poções e encantamentos."},
	Item.OSSO: {"name": "Osso", "color": Color("e8e0c8"), "stack": 100,
		"desc": "Dos bichos e esqueletos. Vira cola e reforço de equipamento."},
	# --- consumíveis (botão direito ou F com o item na mão) ---
	Item.POCAO_VIDA: {"name": "Poção de vida", "color": Color("e04a5a"), "stack": 10, "use": {"hp": 50},
		"desc": "Recupera 50 de vida. Use com F (com a poção na mão)."},
	Item.POCAO_MANA: {"name": "Poção de mana", "color": Color("4a7ae0"), "stack": 10, "use": {"mana": 40},
		"desc": "Recupera 40 de mana. Use com F (com a poção na mão)."},
	# --- armas de nível 2 e 3 ("weapon" = como ataca; "power" = multiplica o dano) ---
	Item.ESPADA_2: {"name": "Espada de aço", "color": Color("e0e4ec"), "stack": 1, "equip": "arma", "art": 0, "weapon": Item.ESPADA, "power": 1.6,
		"desc": "Espada forjada com barras de ferro. +60% de dano."},
	Item.ARCO_2: {"name": "Arco reforçado", "color": Color("c08a4a"), "stack": 1, "equip": "arma", "art": 1, "weapon": Item.ARCO, "power": 1.6,
		"desc": "Arco com reforço de metal. +60% de dano."},
	Item.CAJADO_2: {"name": "Cajado rúnico", "color": Color("c08af0"), "stack": 1, "equip": "arma", "art": 2, "weapon": Item.CAJADO, "power": 1.6,
		"desc": "Runas de essência aumentam o poder. +60% de dano."},
	Item.MACHADO_2: {"name": "Machado de aço", "color": Color("b8a898"), "stack": 1, "equip": "arma", "art": 3, "weapon": Item.MACHADO, "power": 1.6,
		"desc": "Lâmina de aço. +60% de dano."},
	Item.ESPADA_3: {"name": "Espada viva", "color": Color("6ae0c0"), "stack": 1, "equip": "arma", "art": 0, "weapon": Item.ESPADA, "power": 2.5, "tint": Color("7af0d0"),
		"desc": "Lâmina de liga viva. +150% de dano."},
	Item.ARCO_3: {"name": "Arco vivo", "color": Color("6ae0c0"), "stack": 1, "equip": "arma", "art": 1, "weapon": Item.ARCO, "power": 2.5, "tint": Color("7af0d0"),
		"desc": "Arco de liga viva. +150% de dano."},
	Item.CAJADO_3: {"name": "Cajado do lich", "color": Color("d07aff"), "stack": 1, "equip": "arma", "art": 2, "weapon": Item.CAJADO, "power": 2.5, "tint": Color("e09aff"),
		"desc": "Cajado com o filactério do Lich. +150% de dano."},
	Item.MACHADO_3: {"name": "Machado infernal", "color": Color("ff7a3a"), "stack": 1, "equip": "arma", "art": 3, "weapon": Item.MACHADO, "power": 2.5, "tint": Color("ff9a5a"),
		"desc": "Forjado com o chifre do Demônio. +150% de dano."},
	# --- armas novas ---
	Item.LANCA: {"name": "Lança", "color": Color("c8b890"), "stack": 1, "equip": "arma",
		"desc": "Estocada longa e estreita. Especial: giro que acerta tudo em volta."},
	Item.ADAGAS: {"name": "Adagas gêmeas", "color": Color("d8dce8"), "stack": 1, "equip": "arma",
		"desc": "Golpes muito rápidos de perto. Especial: corte venenoso."},
	Item.BESTA: {"name": "Besta", "color": Color("8a6a4a"), "stack": 1, "equip": "arma",
		"desc": "Virote lento e forte. Especial: rajada de 5 virotes em leque."},
	# --- armaduras ("defense": % de dano a menos) e acessórios ---
	Item.ARMADURA_1: {"name": "Armadura de couro e osso", "color": Color("a88a5a"), "stack": 1, "equip": "armadura", "defense": 0.12,
		"desc": "Reduz 12% do dano recebido."},
	Item.ARMADURA_2: {"name": "Armadura de aço", "color": Color("c8ccd4"), "stack": 1, "equip": "armadura", "defense": 0.25,
		"desc": "Reduz 25% do dano recebido."},
	Item.ARMADURA_3: {"name": "Armadura viva", "color": Color("6ae0c0"), "stack": 1, "equip": "armadura", "defense": 0.4, "regen": 1.0,
		"desc": "Reduz 40% do dano e regenera 1 de vida por segundo."},
	Item.ANEL_VIDA: {"name": "Anel da vida", "color": Color("e05a6a"), "stack": 1, "equip": "acessorio", "max_hp": 50,
		"desc": "+50 de vida máxima."},
	Item.AMULETO_MANA: {"name": "Amuleto arcano", "color": Color("6a8ae8"), "stack": 1, "equip": "acessorio", "max_mana": 50, "mana_regen": 3.0,
		"desc": "+50 de mana máxima e regenera mana mais rápido."},
	Item.BOTAS_VENTO: {"name": "Botas do vento", "color": Color("8ad8c8"), "stack": 1, "equip": "acessorio", "speed": 0.25,
		"desc": "Anda 25% mais rápido."},
	# --- troféus dos chefes ---
	Item.COROA_REI: {"name": "Coroa do Rei Esqueleto", "color": Color("e8c040"), "stack": 10,
		"desc": "Troféu da Cripta Antiga. Usado nas melhores receitas."},
	Item.NUCLEO_GOLEM: {"name": "Núcleo do Golem", "color": Color("b06af0"), "stack": 10,
		"desc": "Troféu da Mina de Cristal."},
	Item.CORACAO_ENT: {"name": "Coração do Ent", "color": Color("6ab04a"), "stack": 10,
		"desc": "Troféu do Templo Esquecido."},
	Item.PELE_YETI: {"name": "Pele do Yeti", "color": Color("e0f0ff"), "stack": 10,
		"desc": "Troféu da Caverna Congelada."},
	Item.CHIFRE_DEMONIO: {"name": "Chifre do Demônio", "color": Color("e0502a"), "stack": 10,
		"desc": "Troféu da Forja Infernal."},
	Item.FILACTERIO: {"name": "Filactério do Lich", "color": Color("9a4ae0"), "stack": 10,
		"desc": "Troféu do Castelo Sombrio."},
	Item.MUNICAO: {"name": "Munição", "color": Color("b8a070"), "stack": 200,
		"desc": "Para as torretas. Feita na bancada com barras de ferro."},
	Item.CAMA: {"name": "Saco de dormir", "color": Color("8a5a4a"), "stack": 5,
		"desc": "Coloque no chão (F) para virar sua nova 'casa': é onde você renasce."},
	# --- coleta ---
	Item.MADEIRA: {"name": "Madeira", "color": Color("9a6a3a"), "stack": 100,
		"desc": "Das árvores (corte com o machado na mão). Usada em ferramentas, armas e no acampamento."},
	Item.PEDRA: {"name": "Pedra", "color": Color("8a8a90"), "stack": 100,
		"desc": "Das rochas (quebre com a picareta na mão). Usada em ferramentas, armas e no acampamento."},
	# --- picaretas ("pick": nível; "speed": rapidez) ---
	Item.PICARETA_1: {"name": "Picareta de pedra", "color": Color("8a8a90"), "stack": 1, "pick": 1, "speed": 1.0,
		"desc": "Minera ferro, cobre e carvão, e quebra rochas."},
	Item.PICARETA_2: {"name": "Picareta de ferro", "color": Color("c8ccd4"), "stack": 1, "pick": 2, "speed": 1.3,
		"desc": "Minera também o cristal pulsante. 30% mais rápida."},
	Item.PICARETA_3: {"name": "Picareta de aço", "color": Color("e0e4ec"), "stack": 1, "pick": 3, "speed": 1.7,
		"desc": "Minera também o metal vivo. 70% mais rápida."},
	Item.PICARETA_4: {"name": "Picareta viva", "color": Color("6ae0c0"), "stack": 1, "pick": 4, "speed": 2.4,
		"desc": "Minera tudo, muito rápido."},
	# --- armas fabricáveis ("element": tipo de dano; ver DAMAGE_VS) ---
	Item.CLAVA: {"name": "Clava de pedra", "color": Color("8a8a90"), "stack": 1, "equip": "arma", "art": 3, "weapon": Item.MACHADO, "power": 0.8, "element": "impacto", "tint": Color("b0b0b8"),
		"desc": "Madeira e pedra. Esmaga: forte contra pedra, cristal e ossos."},
	Item.MARTELO: {"name": "Martelo de guerra", "color": Color("a8a8b0"), "stack": 1, "equip": "arma", "art": 3, "weapon": Item.MACHADO, "power": 1.5, "element": "impacto", "tint": Color("d0d4dc"),
		"desc": "Ferro pesado. Esmaga golens, esqueletos e cristais."},
	Item.CAJADO_FOGO: {"name": "Cajado de fogo", "color": Color("ff7a3a"), "stack": 1, "equip": "arma", "art": 2, "weapon": Item.CAJADO, "power": 1.4, "element": "fogo", "tint": Color("ff9a5a"),
		"desc": "Orbes de fogo. Forte contra madeira (plantas, Ent), gelo e carne."},
	Item.CAJADO_GELO: {"name": "Cajado de gelo", "color": Color("7ad0ff"), "stack": 1, "equip": "arma", "art": 2, "weapon": Item.CAJADO, "power": 1.4, "element": "gelo", "tint": Color("9ae0ff"),
		"desc": "Orbes de gelo. Forte contra criaturas de fogo (diabretes, Demônio da Forja)."},
	Item.ARCO_FOGO: {"name": "Arco flamejante", "color": Color("ff8a4a"), "stack": 1, "equip": "arma", "art": 1, "weapon": Item.ARCO, "power": 1.4, "element": "fogo", "tint": Color("ffa060"),
		"desc": "Flechas em chamas. Forte contra madeira, gelo e carne."},
	Item.ESPADA_SAGRADA: {"name": "Espada sagrada", "color": Color("fff0a0"), "stack": 1, "equip": "arma", "art": 0, "weapon": Item.ESPADA, "power": 1.5, "element": "sagrado", "tint": Color("fff4c0"),
		"desc": "Lâmina abençoada. Muito forte contra esqueletos, espíritos e o Lich."},
	Item.LANCA_GELO: {"name": "Lança de gelo", "color": Color("8ad8ff"), "stack": 1, "equip": "arma", "weapon": Item.LANCA, "power": 1.4, "element": "gelo",
		"desc": "Ponta de gelo eterno. Forte contra fogo."},
}

## Slots de equipamento do personagem (ordem em que aparecem no menu).
const EQUIP_SLOTS := ["arma", "armadura", "acessorio"]
const EQUIP_SLOT_NAMES := {"arma": "Arma", "armadura": "Armadura", "acessorio": "Acessório"}
## Versão curta, escrita dentro do slot vazio.
const EQUIP_SLOT_SHORT := {"arma": "Arma", "armadura": "Armad.", "acessorio": "Acess."}

## Ordem de prioridade na geração: se duas manchas se sobrepõem, a primeira vence.
const ORE_ORDER := [Ore.CRISTAL_PULSANTE, Ore.METAL_VIVO, Ore.FERRO, Ore.COBRE, Ore.CARVAO]

# --- Objetos naturais (árvores, pedras...) ---------------------------------
# Ficam numa camada própria. "solid" = bloqueia a passagem (vale a partir da
# Etapa 2). Mais tarde poderão ser cortados/quebrados para dar recursos.
enum Feature {
	NONE,
	ARVORE,          # árvore de copa redonda (planalto)
	PINHEIRO,        # pinheiro (planalto, perto das montanhas)
	ARBUSTO,         # arbusto baixo
	PEDRA,           # rocha grande
	PEDRINHAS,       # pedrinhas soltas no chão
	ARVORE_PANTANO,  # árvore retorcida com cipós
	JUNCO,           # juncos na água/lama
	ESTALAGMITE,     # ponta de pedra das cavernas
	COGUMELO,        # cogumelos luminosos das cavernas
	# --- Enfeites das masmorras ---
	PILAR,           # coluna de pedra
	BRASEIRO,        # braseiro com fogo (ilumina)
	OSSOS,           # ossos espalhados
	BARRIL,          # barril/caixote
	CRISTAL_GRANDE,  # cristal roxo grande (ilumina)
	CRISTAL_GELO,    # ponta de gelo azul (ilumina)
	VASO,            # vaso de barro
	BRASEIRO_ROXO,   # braseiro de fogo roxo (ilumina)
	# Cripta: arte do usuário (assets/dungeons/cripta_objetos.png, na ordem da folha)
	CR_TOCHA, CR_BRASEIRO, CR_PILAR, CR_PILAR_QUEBRADO,
	CR_BARRIL, CR_CAIXOTE, CR_VASO, CR_OSSOS,
	CR_SARCOFAGO, CR_ESTATUA, CR_MESA, CR_ARMAS,
	CR_TEIA, CR_ENTULHO, CR_GRADE, CR_CANDELABRO,
	# biomas distantes e ruínas
	CACTO, CRANIO, ARVORE_GRANDE, TOCO, PINHEIRO_NEVE, RUINA_PILAR, RUINA_MURO, RELICARIO, RELICARIO_ABERTO,
	# enfeites baixos do chão (não bloqueiam; somem embaixo de construções)
	FLORES, GRAMA_ALTA,
}

const FEATURE_INFO := {
	Feature.ARVORE: {"name": "Árvore", "solid": true, "trunk": 0.2},
	Feature.PINHEIRO: {"name": "Pinheiro", "solid": true, "trunk": 0.18},
	Feature.ARBUSTO: {"name": "Arbusto", "solid": false},
	Feature.PEDRA: {"name": "Rocha", "solid": true, "trunk": 0.34},
	Feature.PEDRINHAS: {"name": "Pedrinhas", "solid": false},
	Feature.ARVORE_PANTANO: {"name": "Árvore do pântano", "solid": true, "trunk": 0.2},
	Feature.JUNCO: {"name": "Juncos", "solid": false},
	Feature.ESTALAGMITE: {"name": "Estalagmite", "solid": true, "trunk": 0.24},
	Feature.COGUMELO: {"name": "Cogumelos luminosos", "solid": false},
	Feature.PILAR: {"name": "Pilar", "solid": true},
	Feature.BRASEIRO: {"name": "Braseiro", "solid": true},
	Feature.OSSOS: {"name": "Ossos", "solid": false},
	Feature.BARRIL: {"name": "Barril", "solid": true},
	Feature.CRISTAL_GRANDE: {"name": "Cristal", "solid": true, "trunk": 0.3},
	Feature.CRISTAL_GELO: {"name": "Ponta de gelo", "solid": true, "trunk": 0.24},
	Feature.VASO: {"name": "Vaso", "solid": true},
	Feature.BRASEIRO_ROXO: {"name": "Braseiro sombrio", "solid": true},
	# sprite: [folha, quadro, escala do quadro, subida em px]
	Feature.CR_TOCHA: {"name": "Tocha", "solid": true, "sprite": ["cripta_objetos", 0, 0.4, 6.0]},
	Feature.CR_BRASEIRO: {"name": "Braseiro", "solid": true, "sprite": ["cripta_objetos", 1, 0.4, 0.0]},
	Feature.CR_PILAR: {"name": "Pilar", "solid": true, "sprite": ["cripta_objetos", 2, 0.5, 0.0]},
	Feature.CR_PILAR_QUEBRADO: {"name": "Pilar quebrado", "solid": true, "sprite": ["cripta_objetos", 3, 0.48, 0.0]},
	Feature.CR_BARRIL: {"name": "Barril", "solid": true, "sprite": ["cripta_objetos", 4, 0.36, 0.0]},
	Feature.CR_CAIXOTE: {"name": "Caixote", "solid": true, "sprite": ["cripta_objetos", 5, 0.36, 0.0]},
	Feature.CR_VASO: {"name": "Vaso", "solid": true, "sprite": ["cripta_objetos", 6, 0.34, 0.0]},
	Feature.CR_OSSOS: {"name": "Ossos", "solid": false, "sprite": ["cripta_objetos", 7, 0.36, 0.0]},
	Feature.CR_SARCOFAGO: {"name": "Sarcófago", "solid": true, "sprite": ["cripta_objetos", 8, 0.5, 0.0]},
	Feature.CR_ESTATUA: {"name": "Estátua", "solid": true, "sprite": ["cripta_objetos", 9, 0.5, 0.0]},
	Feature.CR_MESA: {"name": "Mesa", "solid": true, "sprite": ["cripta_objetos", 10, 0.46, 0.0]},
	Feature.CR_ARMAS: {"name": "Armas", "solid": true, "sprite": ["cripta_objetos", 11, 0.46, 0.0]},
	Feature.CR_TEIA: {"name": "Teia", "solid": false, "sprite": ["cripta_objetos", 12, 0.36, 0.0]},
	Feature.CR_ENTULHO: {"name": "Entulho", "solid": false, "sprite": ["cripta_objetos", 13, 0.34, 0.0]},
	Feature.CR_GRADE: {"name": "Grade", "solid": false, "sprite": ["cripta_objetos", 14, 0.44, 0.0]},
	Feature.CR_CANDELABRO: {"name": "Candelabro", "solid": true, "sprite": ["cripta_objetos", 15, 0.46, 0.0]},
	Feature.CACTO: {"name": "Cacto", "solid": true, "trunk": 0.16},
	Feature.CRANIO: {"name": "Ossada", "solid": false},
	Feature.ARVORE_GRANDE: {"name": "Árvore anciã", "solid": true, "trunk": 0.3},
	Feature.TOCO: {"name": "Toco", "solid": false},
	Feature.PINHEIRO_NEVE: {"name": "Pinheiro nevado", "solid": true, "trunk": 0.18},
	Feature.RUINA_PILAR: {"name": "Pilar antigo", "solid": true},
	Feature.RUINA_MURO: {"name": "Muro em ruínas", "solid": true},
	Feature.RELICARIO: {"name": "Relicário", "solid": true},
	Feature.RELICARIO_ABERTO: {"name": "Relicário aberto", "solid": true},
	Feature.FLORES: {"name": "Flores", "solid": false},
	Feature.GRAMA_ALTA: {"name": "Capim", "solid": false},
}


func ground_name(id: int) -> String:
	return GROUND_INFO[id]["name"] if GROUND_INFO.has(id) else "?"


func ore_name(id: int) -> String:
	return ORE_INFO[id]["name"] if ORE_INFO.has(id) else "—"


func feature_name(id: int) -> String:
	return FEATURE_INFO[id]["name"] if FEATURE_INFO.has(id) else "—"


func is_solid(ground_id: int) -> bool:
	return GROUND_INFO.has(ground_id) and GROUND_INFO[ground_id]["solid"]


func is_feature_solid(feature_id: int) -> bool:
	return FEATURE_INFO.has(feature_id) and FEATURE_INFO[feature_id]["solid"]


## Árvores, cactos, pedras e cristais: só um círculo no meio do tile bloqueia
## (o tronco, ou a pedra do tamanho do desenho; raio em tiles).
## 0 = não é tronco (bloqueia o tile inteiro, se for sólido).
func trunk_radius(feature_id: int) -> float:
	return FEATURE_INFO[feature_id].get("trunk", 0.0) if FEATURE_INFO.has(feature_id) else 0.0


## Altura em que se ANDA neste tile (0 = chão, 1..4 = em cima da montanha),
## ou -1 se não dá para pisar (parede de caverna, árvore, rocha...).
func walk_level(ground_id: int, feature_id: int) -> int:
	if not GROUND_INFO.has(ground_id) or is_feature_solid(feature_id):
		return -1
	var info: Dictionary = GROUND_INFO[ground_id]
	if info["solid"] and not info.get("climbable", false):
		return -1
	return info["height"]


func item_name(id: int) -> String:
	return ITEM_INFO[id]["name"] if ITEM_INFO.has(id) else "?"


func item_stack(id: int) -> int:
	return ITEM_INFO[id].get("stack", 100) if ITEM_INFO.has(id) else 1


## Em que slot de equipamento o item vai ("" = não é equipável).
func item_equip_slot(id: int) -> String:
	return ITEM_INFO[id].get("equip", "") if ITEM_INFO.has(id) else ""


# =============================================================================
#  Construções (Etapa 3)
# =============================================================================

# --- Bichos (criaturas espalhadas pelo mapa) --------------------------------
# Novos tipos sempre no fim. "biome" + "grounds": onde nascem; "weight": chance
# relativa; "pack": quantos nascem juntos (mín, máx); "speed": tiles/s andando;
# "hostile": persegue o jogador dentro de "aggro" tiles (o combate vem depois);
# os pacíficos fogem quando o jogador chega a menos de "flee" tiles.
# "height": altura aproximada em pixels do mundo (o personagem tem 28).
enum Creature { NONE, LEBRE, JAVALI, ARANHA, BESOURO, SAPO,
	# masmorras (só nascem no chão do tema; "shape" = desenho provisório)
	ESQUELETO, ESQUELETO_ARQUEIRO, MORCEGO, GOLEM_PEDRA, SLIME_CRISTAL, PLANTA, ESPIRITO,
	LOBO_GELO, ELEMENTAL_GELO, DIABRETE, CAO_INFERNAL, CAVALEIRO, ESPECTRO,
	# biomas distantes
	ESCORPIAO, URSO, CERVO, LOBO_NEVE }

const CREATURE_INFO := {
	Creature.LEBRE: {"name": "Lebre-folha", "biome": Biome.PLANALTO, "grounds": [Ground.PLANALTO_GRAMA, Ground.PLANALTO_ROCHA, Ground.PLANALTO_TERRA], "weight": 3.0, "pack": Vector2i(1, 3), "hostile": false, "hp": 10, "speed": 1.6, "run_speed": 4.2, "xp": 4, "flee": 4.5, "height": 14, "sprite": "lebre", "color": Color("a8875a"), "drops": {Item.OSSO: [0.3, 1, 1]}},
	Creature.JAVALI: {"name": "Javali-de-pedra", "biome": Biome.PLANALTO, "grounds": [Ground.PLANALTO_ROCHA, Ground.PLANALTO_TERRA, Ground.PLANALTO_GRAMA], "weight": 1.2, "pack": Vector2i(1, 2), "hostile": true, "hp": 40, "speed": 1.2, "run_speed": 3.0, "damage": 9, "attack_cd": 1.2, "xp": 16, "aggro": 6.0, "height": 22, "sprite": "javali", "color": Color("6e5546"), "drops": {Item.OSSO: [0.6, 1, 2]}},
	Creature.ARANHA: {"name": "Aranha-de-cristal", "biome": Biome.CAVERNAS, "grounds": [Ground.CAVERNA_CHAO], "weight": 2.0, "pack": Vector2i(1, 2), "hostile": true, "hp": 30, "speed": 1.4, "run_speed": 3.4, "damage": 6, "attack_cd": 0.9, "xp": 12, "aggro": 7.0, "height": 18, "sprite": "aranha", "color": Color("4a3a5e"), "drops": {Item.CRISTAL_PULSANTE: [0.25, 1, 1], Item.ESSENCIA: [0.15, 1, 1]}},
	Creature.BESOURO: {"name": "Besouro-cogumelo", "biome": Biome.CAVERNAS, "grounds": [Ground.CAVERNA_CHAO], "weight": 1.5, "pack": Vector2i(1, 3), "hostile": false, "hp": 15, "speed": 0.8, "run_speed": 2.2, "xp": 6, "flee": 3.0, "height": 14, "sprite": "besouro", "color": Color("3d5a6e")},
	Creature.SAPO: {"name": "Sapo-de-lodo", "biome": Biome.PANTANO, "grounds": [Ground.PANTANO_LAMA], "weight": 2.0, "pack": Vector2i(1, 2), "hostile": true, "hp": 35, "speed": 1.0, "run_speed": 2.6, "damage": 8, "attack_cd": 1.3, "xp": 13, "aggro": 5.0, "height": 18, "sprite": "sapo", "color": Color("4f6b3a"), "drops": {Item.METAL_VIVO: [0.2, 1, 1], Item.OSSO: [0.3, 1, 1]}},
	# --- Masmorras ---
	Creature.ESQUELETO: {"name": "Esqueleto", "biome": Biome.MASMORRA, "grounds": [Ground.CRIPTA_CHAO, Ground.CASTELO_CHAO], "weight": 3.0, "pack": Vector2i(2, 3), "hostile": true, "hp": 34, "speed": 1.3, "run_speed": 2.8, "damage": 8, "attack_cd": 1.1, "xp": 14, "aggro": 7.0, "height": 26, "sprite": "esqueleto", "color": Color("e8e0c8"), "shape": "skeleton",
		"drops": {Item.OSSO: [0.7, 1, 3], Item.ESSENCIA: [0.35, 1, 2]}},
	Creature.ESQUELETO_ARQUEIRO: {"name": "Esqueleto arqueiro", "biome": Biome.MASMORRA, "grounds": [Ground.CRIPTA_CHAO, Ground.CASTELO_CHAO], "weight": 1.6, "pack": Vector2i(1, 2), "hostile": true, "hp": 24, "speed": 1.2, "run_speed": 2.4, "damage": 5, "attack_cd": 1.4, "xp": 16, "aggro": 9.0, "height": 26, "sprite": "esqueleto_arqueiro", "color": Color("d8d0b8"), "shape": "skeleton", "bow": true,
		"ranged": {"range": 8.0, "cooldown": 1.8, "damage": 7, "speed": 9.0, "keep": 3.5, "color": Color("c8b890")},
		"drops": {Item.OSSO: [0.7, 1, 2], Item.ESSENCIA: [0.4, 1, 2]}},
	Creature.MORCEGO: {"name": "Morcego das sombras", "biome": Biome.MASMORRA, "grounds": [Ground.CRIPTA_CHAO, Ground.MINA_CHAO, Ground.CASTELO_CHAO], "weight": 1.5, "pack": Vector2i(2, 4), "hostile": true, "hp": 14, "speed": 2.2, "run_speed": 4.6, "damage": 4, "attack_cd": 0.8, "xp": 8, "aggro": 8.0, "height": 14, "sprite": "morcego", "color": Color("4a3a5a"), "shape": "bat", "flying": true,
		"drops": {Item.ESSENCIA: [0.3, 1, 1]}},
	Creature.GOLEM_PEDRA: {"name": "Golem de pedra", "biome": Biome.MASMORRA, "grounds": [Ground.MINA_CHAO], "weight": 1.5, "pack": Vector2i(1, 1), "hostile": true, "hp": 90, "speed": 0.8, "run_speed": 1.7, "damage": 16, "attack_cd": 1.8, "xp": 30, "aggro": 6.0, "height": 30, "sprite": "golem_pedra", "color": Color("7a6a8a"), "shape": "golem",
		"drops": {Item.CRISTAL_PULSANTE: [0.6, 1, 3], Item.MINERIO_FERRO: [0.8, 3, 8], Item.ESSENCIA: [0.4, 1, 2]}},
	Creature.SLIME_CRISTAL: {"name": "Gosma de cristal", "biome": Biome.MASMORRA, "grounds": [Ground.MINA_CHAO], "weight": 2.5, "pack": Vector2i(2, 3), "hostile": true, "hp": 26, "speed": 1.0, "run_speed": 2.2, "damage": 6, "attack_cd": 1.0, "xp": 12, "aggro": 7.0, "height": 16, "sprite": "slime_cristal", "color": Color("b07ae8"), "shape": "slime",
		"ranged": {"range": 6.0, "cooldown": 2.4, "damage": 8, "speed": 6.0, "orb": true, "area": 0.9, "color": Color("c98cff")},
		"drops": {Item.CRISTAL_PULSANTE: [0.4, 1, 2], Item.ESSENCIA: [0.3, 1, 1]}},
	Creature.PLANTA: {"name": "Planta carnívora", "biome": Biome.MASMORRA, "grounds": [Ground.TEMPLO_CHAO], "weight": 2.0, "pack": Vector2i(1, 2), "hostile": true, "hp": 40, "speed": 0.0, "run_speed": 0.0, "damage": 12, "attack_cd": 1.2, "xp": 18, "aggro": 8.0, "height": 24, "sprite": "planta", "color": Color("4a8a3a"), "shape": "plant",
		"ranged": {"range": 7.0, "cooldown": 2.0, "damage": 9, "speed": 7.0, "count": 3, "spread": 30.0, "color": Color("9ad84a")},
		"drops": {Item.ESSENCIA: [0.5, 1, 2], Item.METAL_VIVO: [0.2, 1, 2]}},
	Creature.ESPIRITO: {"name": "Espírito da floresta", "biome": Biome.MASMORRA, "grounds": [Ground.TEMPLO_CHAO], "weight": 2.5, "pack": Vector2i(2, 3), "hostile": true, "hp": 30, "speed": 1.8, "run_speed": 3.8, "damage": 10, "attack_cd": 1.0, "xp": 16, "aggro": 8.0, "height": 22, "sprite": "espirito", "color": Color("8ae0a0"), "shape": "spirit", "flying": true,
		"drops": {Item.ESSENCIA: [0.6, 1, 2]}},
	Creature.LOBO_GELO: {"name": "Lobo de gelo", "biome": Biome.MASMORRA, "grounds": [Ground.GELO_CHAO], "weight": 3.0, "pack": Vector2i(2, 4), "hostile": true, "hp": 44, "speed": 1.6, "run_speed": 4.4, "damage": 12, "attack_cd": 1.0, "xp": 20, "aggro": 9.0, "height": 20, "sprite": "lobo_gelo", "color": Color("c8dcec"), "shape": "wolf",
		"drops": {Item.OSSO: [0.5, 1, 2], Item.ESSENCIA: [0.4, 1, 2]}},
	Creature.ELEMENTAL_GELO: {"name": "Elemental de gelo", "biome": Biome.MASMORRA, "grounds": [Ground.GELO_CHAO], "weight": 1.5, "pack": Vector2i(1, 2), "hostile": true, "hp": 50, "speed": 1.0, "run_speed": 2.0, "damage": 10, "attack_cd": 1.4, "xp": 24, "aggro": 9.0, "height": 28, "sprite": "elemental_gelo", "color": Color("8ad0f0"), "shape": "elemental", "flying": true,
		"ranged": {"range": 8.0, "cooldown": 2.2, "damage": 12, "speed": 6.5, "orb": true, "area": 1.2, "keep": 4.0, "color": Color("aee8ff")},
		"drops": {Item.CRISTAL_PULSANTE: [0.5, 1, 2], Item.ESSENCIA: [0.5, 1, 2]}},
	Creature.DIABRETE: {"name": "Diabrete", "biome": Biome.MASMORRA, "grounds": [Ground.FORJA_CHAO], "weight": 2.5, "pack": Vector2i(2, 3), "hostile": true, "hp": 38, "speed": 1.6, "run_speed": 3.4, "damage": 10, "attack_cd": 1.1, "xp": 22, "aggro": 9.0, "height": 20, "sprite": "diabrete", "color": Color("d0502a"), "shape": "imp",
		"ranged": {"range": 7.5, "cooldown": 1.6, "damage": 11, "speed": 8.0, "orb": true, "area": 0.8, "keep": 3.0, "color": Color("ff8a3a")},
		"drops": {Item.CARVAO: [0.8, 2, 5], Item.ESSENCIA: [0.5, 1, 2]}},
	Creature.CAO_INFERNAL: {"name": "Cão infernal", "biome": Biome.MASMORRA, "grounds": [Ground.FORJA_CHAO], "weight": 2.0, "pack": Vector2i(1, 3), "hostile": true, "hp": 60, "speed": 1.6, "run_speed": 4.8, "damage": 16, "attack_cd": 1.0, "xp": 26, "aggro": 9.0, "height": 22, "sprite": "cao_infernal", "color": Color("5a2a22"), "shape": "wolf", "fire": true,
		"drops": {Item.OSSO: [0.5, 1, 3], Item.ESSENCIA: [0.5, 1, 2]}},
	Creature.CAVALEIRO: {"name": "Cavaleiro sombrio", "biome": Biome.MASMORRA, "grounds": [Ground.CASTELO_CHAO], "weight": 2.0, "pack": Vector2i(1, 2), "hostile": true, "hp": 110, "speed": 1.1, "run_speed": 2.6, "damage": 22, "attack_cd": 1.5, "xp": 40, "aggro": 8.0, "height": 30, "sprite": "cavaleiro", "color": Color("3a3448"), "shape": "knight",
		"drops": {Item.BARRA_FERRO: [0.6, 1, 3], Item.ESSENCIA: [0.6, 2, 3]}},
	Creature.ESPECTRO: {"name": "Espectro", "biome": Biome.MASMORRA, "grounds": [Ground.CASTELO_CHAO], "weight": 2.0, "pack": Vector2i(1, 2), "hostile": true, "hp": 50, "speed": 1.4, "run_speed": 2.8, "damage": 12, "attack_cd": 1.2, "xp": 30, "aggro": 10.0, "height": 26, "sprite": "espectro", "color": Color("9a7ad8"), "shape": "specter", "flying": true,
		"ranged": {"range": 9.0, "cooldown": 2.0, "damage": 14, "speed": 7.5, "orb": true, "area": 1.0, "keep": 4.5, "color": Color("c08aff")},
		"drops": {Item.ESSENCIA: [0.8, 2, 3]}},
	# --- Biomas distantes ---
	Creature.ESCORPIAO: {"name": "Escorpião gigante", "biome": Biome.DESERTO, "grounds": [Ground.AREIA], "weight": 2.0, "pack": Vector2i(1, 3), "hostile": true, "hp": 40, "speed": 1.4, "run_speed": 3.4, "damage": 9, "attack_cd": 1.0, "xp": 16, "aggro": 6.0, "height": 14, "sprite": "escorpiao", "color": Color("b8863a"), "shape": "scorpion",
		"drops": {Item.OSSO: [0.4, 1, 2], Item.ESSENCIA: [0.3, 1, 1]}},
	Creature.URSO: {"name": "Urso pardo", "biome": Biome.FLORESTA, "grounds": [Ground.FLORESTA_CHAO], "weight": 1.2, "pack": Vector2i(1, 1), "hostile": true, "hp": 80, "speed": 1.1, "run_speed": 3.6, "damage": 15, "attack_cd": 1.4, "xp": 26, "aggro": 5.0, "height": 24, "sprite": "urso", "color": Color("6a4a32"), "shape": "wolf",
		"drops": {Item.OSSO: [0.8, 2, 4], Item.METAL_VIVO: [0.15, 1, 1]}},
	Creature.CERVO: {"name": "Cervo", "biome": Biome.FLORESTA, "grounds": [Ground.FLORESTA_CHAO], "weight": 2.0, "pack": Vector2i(2, 4), "hostile": false, "flee": 6.0, "hp": 22, "speed": 1.2, "run_speed": 4.6, "xp": 6, "height": 20, "sprite": "cervo", "color": Color("a8784a"), "shape": "wolf", "antlers": true,
		"drops": {Item.OSSO: [0.6, 1, 2]}},
	Creature.LOBO_NEVE: {"name": "Lobo das neves", "biome": Biome.TUNDRA, "grounds": [Ground.NEVE], "weight": 2.5, "pack": Vector2i(2, 4), "hostile": true, "hp": 36, "speed": 1.5, "run_speed": 4.2, "damage": 9, "attack_cd": 1.0, "xp": 15, "aggro": 8.0, "height": 18, "sprite": "lobo_neve", "color": Color("e0e8f0"), "shape": "wolf",
		"drops": {Item.OSSO: [0.5, 1, 2], Item.CRISTAL_PULSANTE: [0.15, 1, 1]}},
}




## (Novos tipos sempre no FIM: o número de cada tipo vai em comandos de rede.)
enum Building { NONE, NUCLEO, BROCA, ESTEIRA, BROCA_2, BROCA_3,
	FORNALHA, BANCADA, DIVISOR, TUNEL, BAU, FILTRO, BRACO, ESTEIRA_RAPIDA, GERADOR, TORRE, TELEPORTE, MONTADORA }

## Direções na GRADE (rot 0..3). Na tela isométrica:
##   0 = +x (desce para a direita), 1 = +y (desce para a esquerda),
##   2 = -x (sobe para a esquerda), 3 = -y (sobe para a direita).
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

## "size": lado em tiles (quadrado). "cost": Item -> quantidade (sai do núcleo).
## "solid": o jogador não atravessa. "menu": aparece no menu de construção.
## "rotates": tem direção (R gira).
const BUILDING_INFO := {
	Building.NUCLEO: {"name": "Acampamento", "size": 5, "cost": {}, "solid": true, "menu": false, "rotates": false, "sprite": "nucleo",
		"desc": "A casa do expedicionário: guarda os recursos da equipe, recebe o que as esteiras trazem e é onde você renasce."},
	Building.BROCA: {"name": "Broca de madeira", "size": 2, "cost": {Item.MINERIO_COBRE: 10, Item.MINERIO_FERRO: 5}, "solid": true, "menu": true, "rotates": false,
		"tier": 1, "speed": 1.0, "sprite": "broca1",
		"desc": "Nível 1. Extrai sozinha o minério embaixo dela (mais minério embaixo = mais rápida) e solta os itens em esteiras encostadas."},
	Building.BROCA_2: {"name": "Broca a vapor", "size": 2, "cost": {Item.MINERIO_FERRO: 20, Item.MINERIO_COBRE: 10, Item.CARVAO: 10}, "solid": true, "menu": true, "rotates": false,
		"tier": 2, "speed": 2.0, "sprite": "broca2",
		"desc": "Nível 2. Duas vezes mais rápida. Construa em cima de uma broca de madeira para evoluir (a antiga é devolvida)."},
	Building.BROCA_3: {"name": "Broca de cristal", "size": 2, "cost": {Item.MINERIO_FERRO: 30, Item.MINERIO_COBRE: 15, Item.CRISTAL_PULSANTE: 10}, "solid": true, "menu": true, "rotates": false,
		"tier": 3, "speed": 3.5, "sprite": "broca3",
		"desc": "Nível 3. Movida a Cristal Pulsante: a mais rápida. Construa em cima de uma broca menor para evoluir."},
	Building.ESTEIRA: {"name": "Esteira", "size": 1, "cost": {Item.MINERIO_COBRE: 1}, "solid": false, "menu": true, "rotates": true,
		"desc": "Leva itens na direção da seta. R gira; arraste para fazer uma linha."},
	Building.FORNALHA: {"name": "Fornalha", "size": 2, "sprite": "fornalha", "art_scale": 0.85, "cost": {Item.MINERIO_FERRO: 20, Item.CARVAO: 10}, "solid": true, "menu": true, "rotates": false, "tech": "fundicao",
		"desc": "Derrete minério em barras queimando carvão. Esteiras trazem minério e carvão; as barras saem por esteiras encostadas."},
	Building.BANCADA: {"name": "Bancada do ferreiro", "size": 2, "sprite": "bancada", "art_scale": 0.85, "cost": {Item.MINERIO_FERRO: 15, Item.MINERIO_COBRE: 10}, "solid": true, "menu": true, "rotates": false,
		"desc": "Faça armas, armaduras, poções e munição. Chegue perto e aperte E. Usa o que está na mochila e no acampamento."},
	Building.DIVISOR: {"name": "Divisor", "size": 1, "sprite": "divisor", "art_scale": 0.75, "cost": {Item.BARRA_FERRO: 2, Item.BARRA_COBRE: 2}, "solid": false, "menu": true, "rotates": true, "tech": "logistica",
		"desc": "Reparte os itens entre a frente e os dois lados, um para cada."},
	Building.TUNEL: {"name": "Esteira subterrânea", "size": 1, "sprite": "tunel", "art_scale": 0.75, "cost": {Item.BARRA_FERRO: 4}, "solid": false, "menu": true, "rotates": true, "tech": "logistica",
		"desc": "Passa por baixo de até 5 tiles. Ponha uma entrada e, mais à frente, outra virada para o mesmo lado (a saída)."},
	Building.BAU: {"name": "Baú", "size": 1, "sprite": "bau", "art_scale": 0.75, "cost": {Item.MINERIO_FERRO: 8}, "solid": true, "menu": true, "rotates": false,
		"desc": "Depósito: E perto abre o baú para guardar e pegar itens da mochila (até 1000 itens)."},
	Building.FILTRO: {"name": "Filtro", "size": 1, "sprite": "filtro", "art_scale": 0.75, "cost": {Item.BARRA_COBRE: 4, Item.CRISTAL_PULSANTE: 1}, "solid": false, "menu": true, "rotates": true, "tech": "logistica",
		"desc": "O item escolhido segue em frente; o resto sai pelos lados. E com um item na mão escolhe o filtro."},
	Building.BRACO: {"name": "Braço mecânico", "size": 1, "sprite": "braco", "art_scale": 0.75, "cost": {Item.BARRA_FERRO: 3, Item.BARRA_COBRE: 3}, "solid": false, "menu": true, "rotates": true, "tech": "automacao",
		"desc": "Pega itens de trás (baú, fornalha, broca, esteira) e põe na frente."},
	Building.ESTEIRA_RAPIDA: {"name": "Esteira rápida", "size": 1, "cost": {Item.BARRA_FERRO: 1, Item.BARRA_COBRE: 1}, "solid": false, "menu": true, "rotates": true, "tech": "automacao",
		"desc": "Igual à esteira, com o dobro da velocidade."},
	Building.GERADOR: {"name": "Gerador a carvão", "size": 2, "sprite": "gerador", "art_scale": 0.85, "cost": {Item.BARRA_FERRO: 15, Item.BARRA_COBRE: 10}, "solid": true, "menu": true, "rotates": false, "tech": "energia",
		"desc": "Queima carvão e dá energia num raio de 10 tiles: brocas e fornalhas trabalham 60% mais rápido."},
	Building.TORRE: {"name": "Torre de defesa", "size": 2, "sprite": "torre", "art_scale": 0.85, "cost": {Item.BARRA_FERRO: 20, Item.BARRA_COBRE: 10, Item.CRISTAL_PULSANTE: 5}, "solid": true, "menu": true, "rotates": false, "tech": "defesa",
		"desc": "Atira em monstros num raio de 9 tiles. Precisa de munição (por esteira ou do acampamento)."},
	Building.TELEPORTE: {"name": "Pedra de teleporte", "size": 2, "cost": {Item.BARRA_FERRO: 10, Item.CRISTAL_PULSANTE: 15, Item.ESSENCIA: 10}, "solid": true, "menu": true, "rotates": false, "tech": "energia", "sprite": "teleporte",
		"desc": "E perto: viaja na hora para qualquer outra pedra de teleporte. Ponha uma em casa e outra longe."},
	Building.MONTADORA: {"name": "Montadora", "size": 2, "cost": {Item.BARRA_FERRO: 20, Item.BARRA_COBRE: 15}, "solid": true, "menu": true, "rotates": false, "tech": "automacao",
		"desc": "Faz sozinha uma receita da bancada (E escolhe). Puxa os ingredientes do acampamento ou de esteiras; o pronto sai por esteira (ou vai para o acampamento)."},
}

## Ordem dos botões no menu de construção.
const BUILD_MENU_ORDER := [Building.ESTEIRA, Building.ESTEIRA_RAPIDA, Building.DIVISOR, Building.FILTRO, Building.TUNEL, Building.BRACO, Building.BAU,
	Building.BROCA, Building.BROCA_2, Building.BROCA_3, Building.FORNALHA, Building.BANCADA, Building.MONTADORA, Building.GERADOR, Building.TORRE, Building.TELEPORTE]

## Fornalha: o que derrete em quê. "fuel": carvões por fornada; "ticks": tempo.
const SMELT := {
	Item.MINERIO_FERRO: {"out": Item.BARRA_FERRO, "ticks": 60},
	Item.MINERIO_COBRE: {"out": Item.BARRA_COBRE, "ticks": 50},
	Item.METAL_VIVO: {"out": Item.LIGA_VIVA, "ticks": 120},
}

## Pesquisa (tecla T): gasta do acampamento e libera construções e receitas.
const TECHS := {
	"fundicao": {"name": "Fundição", "cost": {Item.MINERIO_FERRO: 40, Item.CARVAO: 20}, "needs": [],
		"desc": "Fornalha: minério vira barra."},
	"logistica": {"name": "Logística", "cost": {Item.BARRA_FERRO: 30, Item.BARRA_COBRE: 30}, "needs": ["fundicao"],
		"desc": "Divisor, filtro e esteira subterrânea."},
	"automacao": {"name": "Automação", "cost": {Item.BARRA_FERRO: 60, Item.BARRA_COBRE: 40, Item.CRISTAL_PULSANTE: 10}, "needs": ["logistica"],
		"desc": "Braço mecânico, esteira rápida e montadora (fabrica sozinha)."},
	"energia": {"name": "Energia", "cost": {Item.BARRA_FERRO: 60, Item.CARVAO: 60, Item.CRISTAL_PULSANTE: 15}, "needs": ["fundicao"],
		"desc": "Gerador a carvão: máquinas mais rápidas."},
	"defesa": {"name": "Defesa", "cost": {Item.BARRA_FERRO: 50, Item.BARRA_COBRE: 30, Item.ESSENCIA: 10}, "needs": ["fundicao"],
		"desc": "Torre de defesa e munição: proteja a base dos ataques."},
	"aco": {"name": "Aço", "cost": {Item.BARRA_FERRO: 80, Item.CARVAO: 40, Item.ESSENCIA: 15}, "needs": ["fundicao"],
		"desc": "Armas e armadura de aço na bancada."},
	"vida": {"name": "Metal vivo", "cost": {Item.LIGA_VIVA: 10, Item.CRISTAL_PULSANTE: 30, Item.ESSENCIA: 40}, "needs": ["aco", "energia"],
		"desc": "Armas e armadura vivas, as melhores."},
}

## Bancada: receitas. "tech": precisa da pesquisa. Custo sai da mochila e do acampamento.
const RECIPES := [
	{"out": Item.POCAO_VIDA, "n": 2, "cost": {Item.ESSENCIA: 2, Item.METAL_VIVO: 1}},
	{"out": Item.POCAO_MANA, "n": 2, "cost": {Item.ESSENCIA: 2, Item.CRISTAL_PULSANTE: 1}},
	{"out": Item.CAMA, "n": 1, "cost": {Item.OSSO: 4, Item.MINERIO_COBRE: 10}},
	{"out": Item.MUNICAO, "n": 20, "cost": {Item.BARRA_FERRO: 1, Item.CARVAO: 1}, "tech": "defesa"},
	{"out": Item.LANCA, "n": 1, "cost": {Item.MINERIO_FERRO: 20, Item.OSSO: 4}},
	{"out": Item.ADAGAS, "n": 1, "cost": {Item.MINERIO_FERRO: 16, Item.MINERIO_COBRE: 8}},
	{"out": Item.BESTA, "n": 1, "cost": {Item.BARRA_FERRO: 10, Item.OSSO: 6}, "tech": "fundicao"},
	{"out": Item.ARMADURA_1, "n": 1, "cost": {Item.OSSO: 12, Item.MINERIO_COBRE: 20}},
	{"out": Item.BOTAS_VENTO, "n": 1, "cost": {Item.ESSENCIA: 12, Item.OSSO: 6}},
	{"out": Item.ANEL_VIDA, "n": 1, "cost": {Item.BARRA_COBRE: 10, Item.ESSENCIA: 15, Item.CRISTAL_PULSANTE: 5}, "tech": "fundicao"},
	{"out": Item.AMULETO_MANA, "n": 1, "cost": {Item.BARRA_COBRE: 10, Item.ESSENCIA: 15, Item.CRISTAL_PULSANTE: 8}, "tech": "fundicao"},
	{"out": Item.ESPADA_2, "n": 1, "cost": {Item.ESPADA: 1, Item.BARRA_FERRO: 20}, "tech": "aco"},
	{"out": Item.ARCO_2, "n": 1, "cost": {Item.ARCO: 1, Item.BARRA_FERRO: 12, Item.OSSO: 6}, "tech": "aco"},
	{"out": Item.CAJADO_2, "n": 1, "cost": {Item.CAJADO: 1, Item.BARRA_COBRE: 15, Item.CRISTAL_PULSANTE: 10}, "tech": "aco"},
	{"out": Item.MACHADO_2, "n": 1, "cost": {Item.MACHADO: 1, Item.BARRA_FERRO: 25}, "tech": "aco"},
	{"out": Item.ARMADURA_2, "n": 1, "cost": {Item.BARRA_FERRO: 30, Item.ESSENCIA: 10}, "tech": "aco"},
	{"out": Item.ESPADA_3, "n": 1, "cost": {Item.ESPADA_2: 1, Item.LIGA_VIVA: 10, Item.COROA_REI: 1}, "tech": "vida"},
	{"out": Item.ARCO_3, "n": 1, "cost": {Item.ARCO_2: 1, Item.LIGA_VIVA: 8, Item.CORACAO_ENT: 1}, "tech": "vida"},
	{"out": Item.CAJADO_3, "n": 1, "cost": {Item.CAJADO_2: 1, Item.LIGA_VIVA: 8, Item.FILACTERIO: 1}, "tech": "vida"},
	{"out": Item.MACHADO_3, "n": 1, "cost": {Item.MACHADO_2: 1, Item.LIGA_VIVA: 10, Item.CHIFRE_DEMONIO: 1}, "tech": "vida"},
	{"out": Item.ARMADURA_3, "n": 1, "cost": {Item.ARMADURA_2: 1, Item.LIGA_VIVA: 15, Item.NUCLEO_GOLEM: 1, Item.PELE_YETI: 1}, "tech": "vida"},
	# ferramentas (madeira e pedra vêm das árvores e rochas)
	{"out": Item.PICARETA_1, "n": 1, "cost": {Item.MADEIRA: 5, Item.PEDRA: 8}},
	{"out": Item.PICARETA_2, "n": 1, "cost": {Item.MADEIRA: 8, Item.MINERIO_FERRO: 20}},
	{"out": Item.PICARETA_3, "n": 1, "cost": {Item.MADEIRA: 10, Item.BARRA_FERRO: 15}, "tech": "fundicao"},
	{"out": Item.PICARETA_4, "n": 1, "cost": {Item.BARRA_FERRO: 10, Item.LIGA_VIVA: 6}, "tech": "vida"},
	# armas básicas (para refazer as perdidas)
	{"out": Item.ESPADA, "n": 1, "cost": {Item.MADEIRA: 4, Item.MINERIO_FERRO: 12}},
	{"out": Item.ARCO, "n": 1, "cost": {Item.MADEIRA: 12, Item.OSSO: 2}},
	{"out": Item.CAJADO, "n": 1, "cost": {Item.MADEIRA: 8, Item.CRISTAL_PULSANTE: 4}},
	{"out": Item.MACHADO, "n": 1, "cost": {Item.MADEIRA: 6, Item.MINERIO_FERRO: 10}},
	# armas com elemento
	{"out": Item.CLAVA, "n": 1, "cost": {Item.MADEIRA: 8, Item.PEDRA: 12}},
	{"out": Item.MARTELO, "n": 1, "cost": {Item.MADEIRA: 10, Item.PEDRA: 20, Item.BARRA_FERRO: 12}, "tech": "fundicao"},
	{"out": Item.CAJADO_FOGO, "n": 1, "cost": {Item.CAJADO: 1, Item.MADEIRA: 10, Item.CARVAO: 25, Item.ESSENCIA: 5}},
	{"out": Item.ARCO_FOGO, "n": 1, "cost": {Item.ARCO: 1, Item.MADEIRA: 10, Item.CARVAO: 20}},
	{"out": Item.CAJADO_GELO, "n": 1, "cost": {Item.CAJADO: 1, Item.CRISTAL_PULSANTE: 12, Item.PEDRA: 10, Item.ESSENCIA: 5}},
	{"out": Item.LANCA_GELO, "n": 1, "cost": {Item.LANCA: 1, Item.CRISTAL_PULSANTE: 10, Item.OSSO: 4}},
	{"out": Item.ESPADA_SAGRADA, "n": 1, "cost": {Item.ESPADA: 1, Item.BARRA_COBRE: 12, Item.ESSENCIA: 12, Item.OSSO: 8}, "tech": "fundicao"},
]


## Pesquisa feita? (criativo: tudo liberado)
func has_tech(tech: String) -> bool:
	if tech == "" or Game.creative:
		return true
	return Game.world_state.get("research", {}).has(tech)


## Construção liberada pela pesquisa?
func building_unlocked(type: int) -> bool:
	return has_tech(BUILDING_INFO[type].get("tech", ""))


func building_name(id: int) -> String:
	return BUILDING_INFO[id]["name"] if BUILDING_INFO.has(id) else "?"


## É uma broca (qualquer nível)?
func is_drill(type: int) -> bool:
	return type == Building.BROCA or type == Building.BROCA_2 or type == Building.BROCA_3


# =============================================================================
#  Armas e combate
# =============================================================================

## Como cada arma ataca. Clique esquerdo = "attack", clique direito = "special".
##  kind: "melee" (golpe em arco na frente) ou "shot" (projétil).
##  damage, cooldown (s), range (tiles), arc (graus, melee), knock (tiles de empurrão),
##  speed (tiles/s, projétil), area (raio da explosão), mana (custo).
## Especiais:
##  dash   -> avança "dist" tiles, ferindo quem estiver no caminho
##  charge -> segura o botão até "charge_time" s; solta um tiro forte que atravessa
##  frost  -> anel em volta: dano + lentidão por "slow_time" s
##  slam   -> golpe no chão em volta: dano + atordoa por "stun_time" s
const WEAPON_INFO := {
	Item.ESPADA: {
		"attack": {"kind": "melee", "damage": 12, "cooldown": 0.42, "range": 1.7, "arc": 110.0, "knock": 0.35},
		"special": {"type": "dash", "damage": 10, "cooldown": 3.0, "dist": 3.2},
	},
	Item.ARCO: {
		"attack": {"kind": "shot", "damage": 10, "cooldown": 0.55, "range": 11.0, "speed": 15.0, "knock": 0.15},
		"special": {"type": "charge", "damage": 30, "cooldown": 1.5, "charge_time": 0.9, "range": 14.0, "speed": 22.0},
	},
	Item.CAJADO: {
		"attack": {"kind": "shot", "damage": 9, "cooldown": 0.6, "range": 9.0, "speed": 9.0, "area": 1.4, "mana": 6, "knock": 0.25},
		"special": {"type": "frost", "damage": 6, "cooldown": 6.0, "radius": 3.2, "slow_time": 2.5, "mana": 25},
	},
	Item.MACHADO: {
		"attack": {"kind": "melee", "damage": 22, "cooldown": 0.85, "range": 1.6, "arc": 90.0, "knock": 1.1},
		"special": {"type": "slam", "damage": 15, "cooldown": 5.0, "radius": 2.4, "stun_time": 1.5},
	},
	Item.LANCA: {
		"attack": {"kind": "melee", "damage": 15, "cooldown": 0.55, "range": 2.6, "arc": 40.0, "knock": 0.5},
		"special": {"type": "spin", "damage": 18, "cooldown": 4.0, "radius": 2.6},
	},
	Item.ADAGAS: {
		"attack": {"kind": "melee", "damage": 7, "cooldown": 0.22, "range": 1.4, "arc": 100.0, "knock": 0.1},
		"special": {"type": "poison", "damage": 8, "cooldown": 5.0, "range": 1.8, "arc": 140.0, "poison_dps": 6.0, "poison_time": 4.0},
	},
	Item.BESTA: {
		"attack": {"kind": "shot", "damage": 24, "cooldown": 1.1, "range": 13.0, "speed": 20.0, "knock": 0.5},
		"special": {"type": "volley", "damage": 14, "cooldown": 4.5, "count": 5, "spread": 50.0, "range": 11.0, "speed": 18.0},
	},
}


func is_weapon(item: int) -> bool:
	return WEAPON_INFO.has(weapon_base(item))


## Como a arma ataca: armas de nível 2/3 atacam igual à básica ("weapon").
func weapon_base(item: int) -> int:
	if WEAPON_INFO.has(item):
		return item
	return ITEM_INFO.get(item, {}).get("weapon", Item.NONE)


## Ataque/especial da arma com o dano já multiplicado pelo nível ("power").
func weapon_stats(item: int) -> Dictionary:
	var base := weapon_base(item)
	if base == Item.NONE:
		return {}
	var power: float = ITEM_INFO.get(item, {}).get("power", 1.0)
	var out: Dictionary = WEAPON_INFO[base].duplicate(true)
	if power != 1.0:
		for part in ["attack", "special"]:
			if out[part].has("damage"):
				out[part]["damage"] = int(round(out[part]["damage"] * power))
	return out


## Poderes das armas (estilo Albion): cada tipo de arma tem uma lista e o
## jogador escolhe 3 (tecla K): clique esquerdo, clique direito/Q e R.
## "ataque" e "especial" são o ataque e o especial de WEAPON_INFO; os outros
## vêm de POWERS. O dano é multiplicado pelo "power" da arma (nível 2/3).
const WEAPON_POWERS := {
	Item.ESPADA: ["ataque", "especial", "giro", "onda"],
	Item.ARCO: ["ataque", "especial", "chuva_flechas", "flecha_fogo", "rajada"],
	Item.CAJADO: ["ataque", "especial", "meteoro", "chao_fogo", "raio"],
	Item.MACHADO: ["ataque", "especial", "giro", "fenda"],
	Item.LANCA: ["ataque", "especial", "investida", "arremesso"],
	Item.ADAGAS: ["ataque", "especial", "investida", "leque_facas"],
	Item.BESTA: ["ataque", "especial", "chuva_flechas", "virote_explosivo"],
}

## Nome e descrição do ataque e do especial de cada arma.
const ATTACK_TEXT := {
	Item.ESPADA: ["Golpe", "Corte em arco na frente."],
	Item.ARCO: ["Flecha", "Tiro rápido de longe."],
	Item.CAJADO: ["Orbe", "Bola mágica que explode em área."],
	Item.MACHADO: ["Machadada", "Golpe pesado que empurra longe."],
	Item.LANCA: ["Estocada", "Golpe longo e estreito."],
	Item.ADAGAS: ["Cortes rápidos", "Muitos cortes seguidos."],
	Item.BESTA: ["Virote", "Tiro forte e lento."],
}
const SPECIAL_TEXT := {
	Item.ESPADA: ["Investida", "Avança ferindo quem estiver no caminho."],
	Item.ARCO: ["Tiro carregado", "Segure para carregar; cheio, atravessa todos."],
	Item.CAJADO: ["Anel de gelo", "Onda em volta que machuca e deixa lento."],
	Item.MACHADO: ["Pancada no chão", "Golpe em volta que atordoa."],
	Item.LANCA: ["Giro da lança", "Gira acertando todos em volta."],
	Item.ADAGAS: ["Lâmina venenosa", "Corte largo que envenena."],
	Item.BESTA: ["Leque de virotes", "Cinco virotes abertos em leque."],
}

const POWERS := {
	"giro": {"name": "Giro", "desc": "Gira a arma acertando todos em volta.",
		"type": "spin", "damage": 16, "cooldown": 4.5, "radius": 2.4},
	"onda": {"name": "Onda cortante", "desc": "Lança uma lâmina de energia que atravessa os inimigos.",
		"type": "wave", "damage": 14, "cooldown": 3.5, "range": 7.0, "speed": 12.0},
	"chuva_flechas": {"name": "Chuva de flechas", "desc": "Flechas caem do céu onde o mouse está.",
		"type": "rain", "damage": 7, "cooldown": 7.0, "radius": 2.2, "count": 16, "duration": 1.4, "range": 10.0},
	"flecha_fogo": {"name": "Flecha incendiária", "desc": "Onde acerta, o chão pega fogo por uns segundos.",
		"type": "fire_arrow", "damage": 12, "cooldown": 3.0, "range": 11.0, "speed": 15.0,
		"field_time": 3.0, "field_radius": 1.2, "dps": 7},
	"rajada": {"name": "Rajada", "desc": "Três flechas seguidas, bem rápido.",
		"type": "burst_shot", "damage": 8, "cooldown": 3.5, "count": 3, "interval": 0.11, "range": 11.0, "speed": 17.0},
	"meteoro": {"name": "Meteoro", "desc": "Uma bola de fogo cai do céu onde o mouse está e deixa o chão queimando.",
		"type": "meteor", "damage": 36, "cooldown": 6.0, "radius": 1.9, "delay": 0.85, "range": 9.0, "mana": 22,
		"field_time": 3.0, "dps": 6},
	"chao_fogo": {"name": "Chão em chamas", "desc": "O chão onde o mouse está pega fogo e queima quem passar.",
		"type": "field", "dps": 11, "cooldown": 7.0, "radius": 1.9, "duration": 4.5, "range": 8.0, "mana": 18},
	"raio": {"name": "Raio em cadeia", "desc": "Um raio acerta o inimigo mais perto do mouse e pula para outros 3.",
		"type": "chain", "damage": 15, "cooldown": 3.0, "range": 8.0, "jumps": 3, "jump_range": 3.5, "mana": 12},
	"fenda": {"name": "Fenda", "desc": "Abre o chão em linha reta: dano e atordoa.",
		"type": "fissure", "damage": 18, "cooldown": 5.5, "length": 5.5, "stun_time": 1.0},
	"investida": {"name": "Investida", "desc": "Avança ferindo quem estiver no caminho.",
		"type": "dash", "damage": 10, "cooldown": 3.5, "dist": 3.0},
	"arremesso": {"name": "Arremesso", "desc": "Joga a arma longe: atravessa todos na linha.",
		"type": "throw", "damage": 22, "cooldown": 3.0, "range": 10.0, "speed": 16.0},
	"leque_facas": {"name": "Leque de facas", "desc": "Joga cinco facas abertas em leque.",
		"type": "knives", "damage": 8, "cooldown": 3.5, "count": 5, "spread": 60.0, "range": 7.0, "speed": 16.0},
	"virote_explosivo": {"name": "Virote explosivo", "desc": "Explode onde acerta, ferindo em volta.",
		"type": "explosive", "damage": 20, "cooldown": 4.0, "range": 12.0, "speed": 18.0, "area": 1.6},
}

## Teclas dos 3 espaços de poder (para mostrar na tela).
const POWER_KEYS := ["Clique esq.", "Clique dir. / Q", "R"]


## Poderes que esta arma pode usar.
func power_pool(item: int) -> Array:
	return WEAPON_POWERS.get(weapon_base(item), [])


## Os 3 poderes padrão: ataque, especial e o primeiro novo.
func default_powers(item: int) -> Array:
	var pool := power_pool(item)
	return pool.slice(0, 3)


## Dados completos de um poder para esta arma (nome, descrição, tipo, números
## já com o "power" da arma). "element": fogo/gelo/... (cor e efeito).
func power_info(item: int, id: String) -> Dictionary:
	var base := weapon_base(item)
	if base == Item.NONE:
		return {}
	var stats := weapon_stats(item)
	var out: Dictionary
	if id == "ataque":
		out = stats["attack"].duplicate()
		out["type"] = "attack"
		out["name"] = ATTACK_TEXT[base][0]
		out["desc"] = ATTACK_TEXT[base][1]
	elif id == "especial":
		out = stats["special"].duplicate()
		out["name"] = SPECIAL_TEXT[base][0]
		out["desc"] = SPECIAL_TEXT[base][1]
	elif POWERS.has(id):
		out = POWERS[id].duplicate()
		var power: float = ITEM_INFO.get(item, {}).get("power", 1.0)
		for k in ["damage", "dps"]:
			if out.has(k):
				out[k] = int(round(out[k] * power))
	else:
		return {}
	out["id"] = id
	var el := weapon_element(item)
	out["element"] = el
	# O chão "em chamas" de um cajado de gelo vira chão congelado.
	if id == "chao_fogo" and el == "gelo":
		out["name"] = "Chão congelado"
		out["desc"] = "O chão onde o mouse está congela: machuca e deixa lento."
	elif id == "meteoro" and el == "gelo":
		out["name"] = "Bloco de gelo"
		out["desc"] = "Um bloco de gelo cai do céu onde o mouse está e congela o chão."
	return out


## Cor dos efeitos de um elemento.
func element_color(el: String, fallback: Color) -> Color:
	match el:
		"fogo": return Color("ff7a2a")
		"gelo": return Color("8ad8ff")
		"sagrado": return Color("fff0a0")
		"veneno": return Color("8ad84a")
	return fallback


## Mascate (perto do acampamento): trocas do dia, sorteadas pelo número do dia.
const TRADE_POOL := [
	{"out": Item.CRISTAL_PULSANTE, "n": 5, "cost": {Item.MINERIO_FERRO: 40}},
	{"out": Item.METAL_VIVO, "n": 5, "cost": {Item.MINERIO_COBRE: 40}},
	{"out": Item.CARVAO, "n": 30, "cost": {Item.MINERIO_FERRO: 20}},
	{"out": Item.BARRA_FERRO, "n": 10, "cost": {Item.MINERIO_COBRE: 25, Item.CARVAO: 10}},
	{"out": Item.POCAO_VIDA, "n": 3, "cost": {Item.OSSO: 6, Item.MINERIO_COBRE: 15}},
	{"out": Item.POCAO_MANA, "n": 3, "cost": {Item.OSSO: 6, Item.MINERIO_FERRO: 15}},
	{"out": Item.ESSENCIA, "n": 10, "cost": {Item.CRISTAL_PULSANTE: 6}},
	{"out": Item.LIGA_VIVA, "n": 2, "cost": {Item.ESSENCIA: 20, Item.METAL_VIVO: 10}},
	{"out": Item.MUNICAO, "n": 40, "cost": {Item.MINERIO_FERRO: 15, Item.CARVAO: 5}},
	{"out": Item.BOTAS_VENTO, "n": 1, "cost": {Item.ESSENCIA: 25, Item.OSSO: 10}},
	{"out": Item.ANEL_VIDA, "n": 1, "cost": {Item.ESSENCIA: 30, Item.BARRA_COBRE: 10}},
	{"out": Item.CAMA, "n": 1, "cost": {Item.OSSO: 3}},
	{"out": Item.BESTA, "n": 1, "cost": {Item.BARRA_FERRO: 12, Item.ESSENCIA: 8}},
	{"out": Item.ESSENCIA, "n": 15, "cost": {Item.COROA_REI: 1}},
	{"out": Item.LIGA_VIVA, "n": 6, "cost": {Item.NUCLEO_GOLEM: 1}},
]
const TRADES_PER_DAY := 6


## Trocas de hoje (índices em TRADE_POOL).
func trades_today() -> Array:
	var idx: Array = range(TRADE_POOL.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([Game.world_seed, Game.day_number(), "mascate"])
	for i in range(idx.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = idx[i]
		idx[i] = idx[j]
		idx[j] = tmp
	return idx.slice(0, TRADES_PER_DAY)


## Linhas de atributos para a dica do item (dano, defesa, bônus, uso).
func item_stats_text(item: int) -> String:
	var info: Dictionary = ITEM_INFO.get(item, {})
	var out: Array[String] = []
	if is_weapon(item):
		var w := weapon_stats(item)
		var a: Dictionary = w.get("attack", {})
		if a.has("damage"):
			out.append("Dano: %d  ·  Recarga: %.2fs" % [a["damage"], a.get("cooldown", 0.0)])
		var sp: Dictionary = w.get("special", {})
		const NAMES := {"dash": "investida", "charge": "tiro carregado", "frost": "nova de gelo", "slam": "pancada no chão",
			"spin": "giro", "poison": "corte venenoso", "volley": "rajada de virotes"}
		if sp.has("type"):
			out.append("Especial (Q ou botão direito): %s" % NAMES.get(sp["type"], sp["type"]))
		var el := weapon_element(item)
		var strong := strong_against(item)
		out.append("Dano de %s" % ELEMENT_NAMES.get(el, el) + ("  ·  forte contra: %s" % ", ".join(strong) if not strong.is_empty() else ""))
	if info.has("pick"):
		out.append("Picareta nível %d  ·  rapidez x%.1f" % [info["pick"], info.get("speed", 1.0)])
	if info.has("defense"):
		out.append("Defesa: %d%%" % int(info["defense"] * 100))
	if info.has("regen"):
		out.append("Regenera %.1f de vida/s" % info["regen"])
	if info.has("max_hp"):
		out.append("+%d de vida máxima" % info["max_hp"])
	if info.has("max_mana"):
		out.append("+%d de mana máxima" % info["max_mana"])
	if info.has("mana_regen"):
		out.append("+%.0f de mana/s" % info["mana_regen"])
	if info.has("speed"):
		out.append("+%d%% de velocidade" % int(info["speed"] * 100))
	if info.has("use"):
		var u: Dictionary = info["use"]
		out.append("F: usar (" + ("+%d vida" % u["hp"] if u.has("hp") else "+%d mana" % u["mana"]) + ")")
	return "\n".join(out)


# =============================================================================
#  Coleta: árvores, rochas e outros obstáculos do mapa
# =============================================================================
## O que cada enfeite dá ao ser quebrado. "tool": "machado" (arma tipo
## machado na mão), "picareta" (qualquer picareta) ou "mao" (qualquer coisa).
## "time": segundos para quebrar (a picareta mais forte é mais rápida).
const HARVEST := {
	Feature.ARVORE: {"item": Item.MADEIRA, "n": 4, "tool": "machado", "time": 1.2},
	Feature.PINHEIRO: {"item": Item.MADEIRA, "n": 4, "tool": "machado", "time": 1.2},
	Feature.ARVORE_PANTANO: {"item": Item.MADEIRA, "n": 4, "tool": "machado", "time": 1.3},
	Feature.ARVORE_GRANDE: {"item": Item.MADEIRA, "n": 9, "tool": "machado", "time": 2.6},
	Feature.PINHEIRO_NEVE: {"item": Item.MADEIRA, "n": 4, "tool": "machado", "time": 1.3},
	Feature.TOCO: {"item": Item.MADEIRA, "n": 2, "tool": "machado", "time": 0.7},
	Feature.CACTO: {"item": Item.MADEIRA, "n": 2, "tool": "machado", "time": 0.7},
	Feature.ARBUSTO: {"item": Item.MADEIRA, "n": 1, "tool": "mao", "time": 0.5},
	Feature.JUNCO: {"item": Item.MADEIRA, "n": 1, "tool": "mao", "time": 0.4},
	Feature.PEDRA: {"item": Item.PEDRA, "n": 5, "tool": "picareta", "time": 1.6},
	Feature.PEDRINHAS: {"item": Item.PEDRA, "n": 1, "tool": "mao", "time": 0.4},
	Feature.ESTALAGMITE: {"item": Item.PEDRA, "n": 3, "tool": "picareta", "time": 1.4},
	Feature.RUINA_PILAR: {"item": Item.PEDRA, "n": 4, "tool": "picareta", "time": 1.8},
	Feature.RUINA_MURO: {"item": Item.PEDRA, "n": 6, "tool": "picareta", "time": 2.2},
	Feature.CRANIO: {"item": Item.OSSO, "n": 2, "tool": "mao", "time": 0.5},
}


## Nível da picareta (0 = não é picareta).
func pick_tier(item: int) -> int:
	return int(ITEM_INFO.get(item, {}).get("pick", 0))


## O item na mão serve para quebrar este enfeite?
func tool_ok(item: int, tool: String) -> bool:
	match tool:
		"machado": return weapon_base(item) == Item.MACHADO
		"picareta": return pick_tier(item) > 0
	return true


# =============================================================================
#  Elementos: armas fortes ou fracas conforme o bicho
# =============================================================================
## Tipo de dano de cada arma básica (as variantes podem ter "element").
const WEAPON_ELEMENT := {
	Item.ESPADA: "corte", Item.ADAGAS: "corte", Item.MACHADO: "corte",
	Item.ARCO: "perfurante", Item.BESTA: "perfurante", Item.LANCA: "perfurante",
	Item.CAJADO: "arcano",
}
const ELEMENT_NAMES := {"corte": "corte", "perfurante": "perfuração", "impacto": "impacto",
	"arcano": "arcano", "fogo": "fogo", "gelo": "gelo", "sagrado": "sagrado"}
## De que é feito cada bicho.
const CREATURE_MATERIAL := {
	Creature.LEBRE: "carne", Creature.JAVALI: "pedra", Creature.ARANHA: "cristal",
	Creature.BESOURO: "madeira", Creature.SAPO: "carne",
	Creature.ESQUELETO: "osso", Creature.ESQUELETO_ARQUEIRO: "osso", Creature.MORCEGO: "carne",
	Creature.GOLEM_PEDRA: "pedra", Creature.SLIME_CRISTAL: "cristal", Creature.PLANTA: "madeira",
	Creature.ESPIRITO: "espirito", Creature.LOBO_GELO: "gelo", Creature.ELEMENTAL_GELO: "gelo",
	Creature.DIABRETE: "fogo", Creature.CAO_INFERNAL: "fogo", Creature.CAVALEIRO: "metal",
	Creature.ESPECTRO: "espirito", Creature.ESCORPIAO: "carne", Creature.URSO: "carne",
	Creature.CERVO: "carne", Creature.LOBO_NEVE: "carne",
}
const MATERIAL_NAMES := {"carne": "carne", "madeira": "madeira", "pedra": "pedra", "cristal": "cristal",
	"osso": "osso", "gelo": "gelo", "fogo": "fogo", "espirito": "espírito", "metal": "metal"}
## Multiplicador de dano: DAMAGE_VS[elemento][material] (ausente = 1.0).
const DAMAGE_VS := {
	"corte": {"carne": 1.3, "pedra": 0.6, "cristal": 0.7, "osso": 0.8, "espirito": 0.6, "metal": 0.7},
	"perfurante": {"carne": 1.3, "madeira": 0.8, "pedra": 0.5, "cristal": 0.6, "osso": 0.7, "espirito": 0.5, "metal": 0.8},
	"impacto": {"pedra": 1.7, "cristal": 1.7, "osso": 1.6, "gelo": 1.3, "metal": 1.4, "espirito": 0.6},
	"arcano": {"espirito": 1.3},
	"fogo": {"carne": 1.3, "madeira": 2.0, "pedra": 0.7, "cristal": 0.8, "gelo": 1.8, "fogo": 0.3},
	"gelo": {"carne": 1.2, "pedra": 0.8, "cristal": 0.8, "gelo": 0.3, "fogo": 2.0},
	"sagrado": {"pedra": 0.8, "osso": 2.0, "espirito": 2.0, "fogo": 1.3},
}
## Bônus extra da própria arma (machado corta madeira muito bem).
const WEAPON_BONUS := {Item.MACHADO: {"madeira": 1.6}}


func weapon_element(item: int) -> String:
	var e = ITEM_INFO.get(item, {}).get("element", "")
	if e != "":
		return e
	return WEAPON_ELEMENT.get(weapon_base(item), "corte")


## Multiplicador do dano desta arma contra este material.
func damage_vs(item: int, material: String) -> float:
	if material == "" or not is_weapon(item):
		return 1.0
	var m: float = DAMAGE_VS.get(weapon_element(item), {}).get(material, 1.0)
	m *= float(WEAPON_BONUS.get(weapon_base(item), {}).get(material, 1.0))
	return m


## Contra o que a arma é forte (para a dica do item).
func strong_against(item: int) -> Array[String]:
	var out: Array[String] = []
	for mat in MATERIAL_NAMES:
		if damage_vs(item, mat) >= 1.5:
			out.append(MATERIAL_NAMES[mat])
	return out


# =============================================================================
#  Acampamento: nível, estoque máximo por item e vida
# =============================================================================
const CORE_LEVELS := [
	{"cap": 300, "hp": 400, "cost": {}},
	{"cap": 800, "hp": 800, "cost": {Item.MADEIRA: 60, Item.PEDRA: 60}},
	{"cap": 2000, "hp": 1500, "cost": {Item.MADEIRA: 120, Item.PEDRA: 150, Item.MINERIO_FERRO: 100}},
	{"cap": 5000, "hp": 2500, "cost": {Item.MADEIRA: 200, Item.PEDRA: 250, Item.BARRA_FERRO: 80, Item.BARRA_COBRE: 50}},
	{"cap": 12000, "hp": 4000, "cost": {Item.PEDRA: 400, Item.BARRA_FERRO: 200, Item.LIGA_VIVA: 20}},
]


func core_level() -> int:
	return clampi(int(Game.world_state.get("core_level", 1)), 1, CORE_LEVELS.size())


## Quanto cabe de CADA item no estoque (criativo: sem limite).
func core_cap() -> int:
	return 1 << 30 if Game.creative else int(CORE_LEVELS[core_level() - 1]["cap"])


func core_max_hp() -> int:
	return int(CORE_LEVELS[core_level() - 1]["hp"])
