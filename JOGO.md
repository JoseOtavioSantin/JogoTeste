# Expedição

Jogo cooperativo 2D em visão isométrica, feito em **Godot 4.8 (GDScript)**. Mistura três coisas:

- **Mineração e automação:** extrair minério, montar brocas e esteiras que levam tudo até o acampamento.
- **Exploração:** mundo infinito gerado pela seed, com névoa que some conforme você anda, biomas e cavernas.
- **RPG:** combate por tipo de arma, XP e nível, masmorras com chefes.

> Inspirado no gênero de automação, mas com mundo, arte e regras próprios.

---

## Como jogar

### Controles

| Tecla | Ação |
|---|---|
| **W A S D** / setas | Andar |
| **Espaço** | Rolamento (esquiva, fica invulnerável por um instante) |
| **Clique esquerdo** | Atacar com a arma da mão; com a **picareta** na mão, minerar jazidas e quebrar rochas; com o **machado**, cortar árvores |
| **Clique esquerdo / Clique direito ou Q / R** | Os 3 poderes da arma na mão (escolhidos na tecla K) |
| **K** | Escolher os poderes de cada arma (até 3) |
| **1 a 8** | Escolher o slot da barra rápida |
| **F** | Usar o item da mão (poção, saco de dormir) |
| **I** / **Tab** | Inventário (passe o mouse num item para ver dano, defesa e bônus) |
| **E** | Interagir: guardar no acampamento, bancada, baú, filtro, teleporte, mascate, relicário, masmorras |
| **T** | Pesquisa (árvore com o que cada pesquisa libera e diagramas do que muda) |
| **P** | Tela de construção (abas por tipo, recentes, detalhes com quantas dá para construir) |
| **R** | Girar a construção (ou a cópia, ao colar); com arma na mão, 3º poder |
| **Shift + clique** (com esteira) | Traça sozinho as esteiras da última até o ponto clicado, desviando do que estiver no caminho (clicando numa máquina, a esteira entra nela) |
| **Clique da rodinha** numa construção | Pega a mesma construção (tipo e direção) para construir igual |
| **Ctrl+Z** | Desfazer (construir, remover, girar; um arrasto inteiro volta de uma vez) |
| **Ctrl+C** / **Ctrl+V** | Copiar: arraste um retângulo sobre as construções e clique para colar (filtros levam o item escolhido). Ctrl+V cola de novo |
| **M** | Mapa (botão direito põe/tira uma marca) |
| **Enter** | Conversa (no multijogador) |
| **Esc** | Pausa: salvar, opções, abrir para a rede, sair |

### Teclas de teste

| Tecla | Ação |
|---|---|
| **F1** | Painel de depuração |
| **F2** | Câmera livre |
| **F3** | Bordas dos chunks |
| **F4** | Liga/desliga a névoa (revela o mapa todo) |
| **F6** | Mundo novo (outra seed) |
| **F7** | Revela um círculo grande em volta |
| **F8** | Zoológico: traz todos os bichos para perto, andando no lugar e virando para os 4 lados (para ver a arte). F8 de novo tira |
| **F9** | **Modo criativo:** tudo liberado para construir, sem custo e sem limite de alcance |

---

## Menus, save e multijogador

- **Menu inicial:** continuar, novo jogo (nome, explorador ou exploradora, cor da roupa, seed, modo criativo), carregar, entrar no jogo de um amigo, opções.
- **Save:** 3 espaços. Salva sozinho a cada 5 minutos e ao fechar a janela.
- **Aparência:** dá para trocar personagem e cor da roupa a qualquer hora em **Esc → Aparência do personagem**.
- **Multijogador (até 4, por IP):** quem tem o mundo aperta **Esc → Abrir para a rede** e passa o IP que aparece. O amigo vai em **Entrar no jogo de um amigo** e digita o IP (porta 24680; pela internet, é preciso abrir essa porta no roteador ou usar um programa de rede virtual como Radmin VPN ou ZeroTier). Construções, minério, estoque, pesquisa, tempo e masmorras são compartilhados. Os bichos, chefes e itens no chão também: o host controla e todos veem os mesmos. Os ataques e poderes de cada um (flechas, bolas de fogo, meteoros, golpes, raios) aparecem na tela de todos; o dano é contado uma vez só, por quem atacou.

---

## O mundo

- **Tiles isométricos 2:1** (32x16), com alturas. O mundo carrega em **chunks de 32x32** conforme você anda.
- **Névoa de guerra:** o que você já viu continua revelado.
- **Dia e noite:** um dia dura 10 minutos. À noite tudo fica azulado, a tocha acende e os ataques são mais prováveis.
- **Clima:** de vez em quando chove (céu cinza, chão molhado); na tundra vira nevasca e no deserto não chove. É igual para todos no multijogador. Cada bioma tem algo no ar: folhas na floresta, poeira no deserto, neve na tundra, névoa no pântano e vagalumes à noite. Árvores, capim e flores balançam com o vento. (No "modo leve" das opções, sem partículas.)

| Bioma | Onde | Minérios | Bichos |
|---|---|---|---|
| **Planalto** | perto da base | Ferro, Cobre, Carvão | Lebre-folha, Javali-de-pedra |
| **Cavernas Escuras** | em todo lugar | Carvão, Cristal pulsante | Aranha-de-cristal, Besouro-cogumelo |
| **Pântano** | perto da base | Cobre, Metal vivo | Sapo-de-lodo |
| **Deserto** | longe (clima quente) | Cobre, Ferro, Cristal | Escorpião |
| **Floresta Antiga** | longe | Ferro, Carvão, Metal vivo | Urso, Cervo |
| **Tundra** | longe (clima frio) | Ferro, Cristal | Lobo-da-neve |

- **Ruínas:** espalhadas pelo mundo (longe da base), com pilares, muros e um **relicário** no meio. **E** abre o relicário e solta tesouro, melhor quanto mais longe.
- **Mascate:** fica ao lado do acampamento. **E** perto dele mostra 6 trocas, que mudam a cada dia.
- Os bichos têm **nível** (mais fortes longe da base) e deixam itens ao morrer.

---

## Acampamento e automação

- **Acampamento (5x5):** guarda os recursos de todos e recebe o que as esteiras trazem. **E** perto dele guarda os materiais da mochila (armas, ferramentas e armaduras ficam com você).
- **Nível do acampamento** (melhore na tela de pesquisa, **T**): cada item tem um limite no estoque e o acampamento tem vida. Cheio, as esteiras continuam andando, mas o que passa do limite se perde e aparece um aviso (melhore o acampamento ou use filtros para desviar).

| Nível | Estoque por item | Vida | Custo |
|---|---|---|---|
| 1 | 300 | 400 | — |
| 2 | 800 | 800 | 60 madeira, 60 pedra |
| 3 | 2000 | 1500 | 120 madeira, 150 pedra, 100 ferro |
| 4 | 5000 | 2500 | 200 madeira, 250 pedra, 80 barras de ferro, 50 barras de cobre |
| 5 | 12000 | 4000 | 400 pedra, 200 barras de ferro, 20 ligas vivas |

- **Coleta:** com o **machado** na mão, segure o clique numa árvore, toco ou cacto (dá **madeira**). Com a **picareta**, quebre rochas, estalagmites e ruínas (dá **pedra**). Arbustos, juncos, pedrinhas e ossadas saem com qualquer coisa na mão.
- **Picaretas:** sem picareta não se minera. Cada minério pede um nível:

| Picareta | Minera | Rapidez | Receita (bancada) |
|---|---|---|---|
| De pedra (começo) | ferro, cobre, carvão | 1x | 5 madeira, 8 pedra |
| De ferro | + cristal pulsante | 1,3x | 8 madeira, 20 minério de ferro |
| De aço | + metal vivo | 1,7x | 10 madeira, 15 barras de ferro (fundição) |
| Viva | tudo | 2,4x | 10 barras de ferro, 6 ligas vivas (vida) |
- **Construções** (algumas precisam de pesquisa, tecla **T**):

| Construção | O que faz |
|---|---|
| Broca (madeira, vapor, cristal) | extrai a jazida embaixo; com energia, +60% |
| Esteira / Esteira rápida | leva os itens (a rápida, 2x) |
| Divisor | reparte os itens entre as saídas |
| Filtro | só deixa passar o item escolhido (**E** com o item na mão) |
| Túnel | passa itens por baixo de outras coisas |
| Braço | pega de uma construção e põe na seguinte |
| Baú | depósito: **E** abre; clique na mochila para guardar e no baú para pegar (até 1000 itens). Não recebe de esteira |
| Fornalha | derrete minério em barras (com carvão) |
| Bancada | fabrica armas, armaduras, poções e peças (**E**) |
| Gerador | queima carvão e dá energia num raio de 10 |
| Torreta | atira nos bichos; recebe munição por esteira (ex.: direto da montadora) ou puxa munição pronta do acampamento, de qualquer distância |
| Montadora | **fabrica sozinha** uma receita da bancada (**E** escolhe). Os ingredientes têm que **chegar nela** por esteira ou braço (ex.: barra de ferro da fornalha + carvão da broca); o pronto sai por uma esteira encostada — leve até a torre ou até o acampamento. Sem saída, guarda até 40 e para. A dica (perto dela) mostra o que está faltando. Pesquisa: Automação |
| Pedra de teleporte | **E** viaja para outra pedra |
| Cama / saco de dormir | **F** muda o lugar onde você renasce |

- **Pesquisa (T):** fundição, logística, automação, energia, defesa, aço e vida. Cada uma custa recursos do estoque.
- **Despertar:** quanto mais máquinas, mais rápido a barra enche (e mais rápido à noite). Em 100%, uma **onda de bichos** ataca o acampamento: cada um que chega tira vida dele, e só depois que a vida acaba eles roubam parte do estoque. A vida volta devagar quando a onda acaba. Torretas ajudam.

---

## Combate

Mire com o mouse e ataque. Cada arma tem um ataque e um especial:

| Arma | Ataque | Especial |
|---|---|---|
| **Espada** | corte de perto, preciso | **Investida:** avança e acerta no caminho |
| **Arco** | flecha de longe | **Tiro carregado:** segure para um disparo forte |
| **Cajado** | bola mágica com dano em área (gasta mana) | **Gelo:** área que causa dano e deixa os inimigos lentos |
| **Machado** | golpe pesado e lento, empurra forte | **Pancada no chão:** atordoa em volta |

### Poderes (tecla K)

Como no Albion: cada tipo de arma tem uma lista de poderes e você escolhe **3** para usar,
um em cada botão — **clique esquerdo**, **clique direito / Q** e **R**. Na tecla **K** abre a
tela: clique num dos 3 espaços e depois no poder que quer pôr ali. A escolha fica salva e
vale para todas as armas do mesmo tipo (Cajado e Cajado de fogo, por exemplo). Com arma na
mão, os 3 poderes aparecem em cima da barra rápida, com a recarga girando.

| Arma | Poderes para escolher (além do ataque e do especial) |
|---|---|
| **Espada** | Giro, Onda cortante (lâmina que atravessa) |
| **Arco** | Chuva de flechas (caem do céu no mouse), Flecha incendiária (chão pega fogo), Rajada (3 flechas) |
| **Cajado** | **Meteoro** (cai do céu no mouse e deixa o chão queimando), **Chão em chamas**, Raio em cadeia |
| **Machado** | Giro, Fenda (abre o chão em linha: dano e atordoa) |
| **Lança** | Investida, Arremesso (atravessa todos) |
| **Adagas** | Investida, Leque de facas |
| **Besta** | Chuva de flechas, Virote explosivo |

- Com o **cajado de gelo**, o meteoro vira **bloco de gelo** e o chão em chamas vira **chão congelado** (deixa lento).
- O orbe do **cajado de fogo** (e de gelo) deixa um pouco de fogo (ou gelo) no chão onde explode.
- **Mirar** (meteoro, chuva de flechas, chão em chamas, raio): **segure** a tecla para ver o
  círculo do **alcance** em volta de você e a **área** no mouse; **solte** para lançar. O
  personagem **para** por um instante enquanto conjura (barrinha amarela em cima dele).
- Com arma na mão, o cursor vira uma **espada** em cima de um bicho que dá para atacar.
- Tiros (flecha, orbe, magia) **acompanham o terreno**: de cima de um morro acertam lá
  embaixo, e de baixo sobem um nível. Só param em árvore, parede ou paredão alto.

- Armas e armaduras melhores saem da bancada, dos baús e dos chefes.
- **Elementos:** cada arma tem um tipo de dano e cada bicho é feito de algo (carne, madeira, pedra, cristal, osso, gelo, fogo, espírito, metal). Dano forte aparece **laranja com "!"**, fraco aparece cinza. A dica do item mostra contra o que ele é forte.

| Tipo | Forte contra | Fraco contra |
|---|---|---|
| Corte (espada, adagas, machado) | carne (machado: madeira) | pedra, cristal, espírito |
| Perfuração (arco, besta, lança) | carne | pedra, espírito |
| Impacto (clava, martelo) | pedra, cristal, osso, metal | espírito |
| Fogo (cajado de fogo, arco flamejante) | madeira (Ent), gelo (Yeti), carne; **queima** | fogo |
| Gelo (cajado e lança de gelo) | fogo (diabretes, Demônio da Forja); **deixa lento** | gelo |
| Sagrado (espada sagrada) | osso e espírito (esqueletos, espectros, Lich) | — |

- **Armas fabricáveis** (bancada): espada, arco, cajado e machado (para refazer), clava de pedra, martelo de guerra, cajado de fogo, cajado de gelo, arco flamejante, lança de gelo e espada sagrada.
- **Nível:** cada nível dá mais vida, mana e dano.
- **Morte:** tudo o que você carrega cai numa **sacola** onde você morreu (aparece no mapa); o equipamento vestido fica. Você renasce na cama ou no acampamento.

---

## Masmorras

- **Onde ficam:** cada região de 150x150 tiles tem uma, a mais de 45 tiles do acampamento. Aparecem no mapa (**M**).
- **Nível:** cresce com a distância. Para entrar é preciso ter nível 1 + (nível da masmorra − 1) × 2.

| Nível | Masmorra | Chefe |
|---|---|---|
| 1 | Cripta Antiga | Rei Esqueleto |
| 2 | Mina de Cristal | Golem de Cristal |
| 3 | Templo Esquecido | Ent Ancião |
| 4 | Caverna Congelada | Yeti das Geleiras |
| 5 | Forja Infernal | Demônio da Forja |
| 6+ | Castelo Sombrio | Lich Coroado |

- **Dentro:** monstros do tema pelo caminho (esqueletos, arqueiros, morcegos, golens, espíritos, diabretes, cavaleiros...), baús (**E**) e o chefe, que tem barra de vida, ataques avisados no chão e fica furioso com metade da vida.
- **Portal de volta:** só acende depois que o chefe cai. O chefe volta em 10 minutos e os monstros em 5.

---

## Arte

Toda a arte vem do **Gemini**, com fundo magenta e no estilo do personagem (`Personagem/inicial.jpeg`), e é processada para o jogo:

- **Personagem, bichos, chefes, prédios, armas:** viram folhas de sprites em `assets/` (ferramenta `tools/process_sprite.gd`).
- **Mapa:** o terreno é desenhado em código (`world/tile_art.gd`); a água e a lava se mexem.
- **Masmorras:** kit de 3 imagens por tema (`<tema>_piso.jpeg`, `<tema>_parede.jpeg`, `<tema>_objetos.jpeg`). Só a Cripta tem o kit; as outras usam o desenho em código.
- **Monstros novos** (masmorras e biomas distantes) ainda são desenhados em código.

---

## Andamento

Feito: tudo do [PROJETO.md](PROJETO.md) (save, menus, som, masmorras completas, fabricação, automação, pesquisa, Despertar, dia e noite, biomas distantes, ruínas, mascate, teleporte, multijogador).

Próximos passos:
- [ ] Sprites dos monstros novos e kits das outras 5 masmorras
- [x] Bichos sincronizados na rede
- [ ] Gerar o .exe (falta baixar os export templates do Godot)

---

## Estrutura do projeto

| Pasta | O que tem |
|---|---|
| `autoload/` | `defs.gd` (todos os dados: terrenos, itens, armas, bichos, prédios) e `game.gd` (estado do jogo e teclas) |
| `world/` | geração do mundo, chunks, névoa, arte dos tiles, cavernas, masmorras |
| `entities/` | jogador, combate, bichos, projéteis |
| `simulation/` | regras do jogo e comandos (tudo passa pelo `CommandProcessor`, já pronto para o multiplayer) |
| `buildings/` | brocas, esteiras e acampamento |
| `ui/` | HUD, inventário, construção, mapa, câmera |
| `network/` | comandos de rede |
| `tools/` | processador de sprites |
| `Personagem/` | imagens originais do Gemini |
| `assets/` | arte já processada para o jogo |
