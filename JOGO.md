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
| **Clique esquerdo** | Atacar com a arma da mão, ou minerar uma jazida ao alcance |
| **Clique direito** / **Q** | Especial da arma |
| **1 a 8** | Escolher o slot da barra rápida |
| **F** | Usar o item da mão (poção, saco de dormir) |
| **I** / **Tab** | Inventário (passe o mouse num item para ver dano, defesa e bônus) |
| **E** | Interagir: guardar no acampamento, bancada, baú, filtro, teleporte, mascate, relicário, masmorras |
| **T** | Pesquisa |
| **P** | Tela de construção |
| **R** | Girar a construção |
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
| **F9** | **Modo criativo:** tudo liberado para construir, sem custo e sem limite de alcance |

---

## Menus, save e multijogador

- **Menu inicial:** continuar, novo jogo (nome, seed, modo criativo), carregar, entrar no jogo de um amigo, opções.
- **Save:** 3 espaços. Salva sozinho a cada 5 minutos e ao fechar a janela.
- **Multijogador (até 4, por IP):** quem tem o mundo aperta **Esc → Abrir para a rede** e passa o IP que aparece. O amigo vai em **Entrar no jogo de um amigo** e digita o IP (porta 24680; pela internet, é preciso abrir essa porta no roteador ou usar um programa de rede virtual como Radmin VPN ou ZeroTier). Construções, minério, estoque, pesquisa, tempo e masmorras são compartilhados. Os bichos, chefes e itens no chão também: o host controla e todos veem os mesmos.

---

## O mundo

- **Tiles isométricos 2:1** (32x16), com alturas. O mundo carrega em **chunks de 32x32** conforme você anda.
- **Névoa de guerra:** o que você já viu continua revelado.
- **Dia e noite:** um dia dura 10 minutos. À noite tudo fica azulado, a tocha acende e os ataques são mais prováveis.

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

- **Acampamento (5x5):** guarda os recursos de todos e recebe o que as esteiras trazem. **E** perto dele guarda os itens da mochila.
- **Construções** (algumas precisam de pesquisa, tecla **T**):

| Construção | O que faz |
|---|---|
| Broca (madeira, vapor, cristal) | extrai a jazida embaixo; com energia, +60% |
| Esteira / Esteira rápida | leva os itens (a rápida, 2x) |
| Divisor | reparte os itens entre as saídas |
| Filtro | só deixa passar o item escolhido (**E** com o item na mão) |
| Túnel | passa itens por baixo de outras coisas |
| Braço | pega de uma construção e põe na seguinte |
| Baú | guarda até 200 itens (**E** pega tudo) |
| Fornalha | derrete minério em barras (com carvão) |
| Bancada | fabrica armas, armaduras, poções e peças (**E**) |
| Gerador | queima carvão e dá energia num raio de 10 |
| Torreta | atira nos bichos; usa munição do acampamento |
| Pedra de teleporte | **E** viaja para outra pedra |
| Cama / saco de dormir | **F** muda o lugar onde você renasce |

- **Pesquisa (T):** fundição, logística, automação, energia, defesa, aço e vida. Cada uma custa recursos do estoque.
- **Despertar:** quanto mais máquinas, mais rápido a barra enche (e mais rápido à noite). Em 100%, uma **onda de bichos** ataca o acampamento; quem chega rouba parte do estoque. Torretas ajudam.

---

## Combate

Mire com o mouse e ataque. Cada arma tem um ataque e um especial:

| Arma | Ataque | Especial |
|---|---|---|
| **Espada** | corte de perto, preciso | **Investida:** avança e acerta no caminho |
| **Arco** | flecha de longe | **Tiro carregado:** segure para um disparo forte |
| **Cajado** | bola mágica com dano em área (gasta mana) | **Gelo:** área que causa dano e deixa os inimigos lentos |
| **Machado** | golpe pesado e lento, empurra forte | **Pancada no chão:** atordoa em volta |

- Armas e armaduras melhores saem da bancada, dos baús e dos chefes.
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
