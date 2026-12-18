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
| **Clique esquerdo** | Atacar com a arma da mão, ou minerar uma jazida ao alcance |
| **Clique direito** / **Q** | Especial da arma |
| **1 a 8** | Escolher o slot da barra rápida (a arma usada é a do slot escolhido; slot vazio = mão livre) |
| **I** / **Tab** | Inventário |
| **E** | Interagir: guardar itens no acampamento, entrar e sair de masmorras |
| **P** | Tela de construção |
| **R** | Girar a construção (esteiras) |
| **M** | Mapa do que já foi explorado |
| **Esc** | Fechar telas / cancelar a construção |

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

## O mundo

- **Tiles isométricos 2:1** (32x16), com alturas (paredes, montanhas). O mundo é carregado em **chunks de 32x32** conforme você anda.
- **Névoa de guerra:** o que você já viu continua revelado.
- **Biomas:**

| Bioma | Como é | Minérios | Bichos |
|---|---|---|---|
| **Planalto** | grama, terra, rocha, árvores, montanhas | Ferro, Cobre, Carvão | Lebre-folha, Javali-de-pedra |
| **Cavernas Escuras** | paredões altos, teto, escuridão com cogumelos e cristais que brilham | Carvão, Cristal pulsante | Aranha-de-cristal, Besouro-cogumelo |
| **Pântano** | lama, juncos, árvores do pântano | Cobre, Metal vivo | Sapo-de-lodo |
| **Masmorra** | interior das masmorras (ver abaixo) | — | (parte 2) |

- **Cavernas:** ao entrar, o teto some, o mundo escurece e só ficam a luz em volta do jogador e os brilhos. As paredes na frente do jogador ficam transparentes (efeito "raio-x").
- Nenhum bicho aparece perto do acampamento (menos de 14 tiles).

---

## Acampamento e automação

- **Acampamento (5x5):** a casa da equipe. Guarda os recursos de todos, recebe o que as esteiras trazem e é onde você renasce. Com **E** perto dele você guarda os itens da mochila.
- **Construções:**
  - **Broca de madeira, a vapor e de cristal** (2x2): extraem a jazida embaixo delas. Cada nível é uma evolução feita no próprio lugar. Quando a broca está trabalhando, aparece um operário.
  - **Esteira:** leva os itens adiante e faz curvas e emendas.
- **Custo:** sai do estoque do acampamento (compartilhado pela equipe).
- **Itens:** Minério de ferro, Minério de cobre, Carvão, Cristal pulsante, Metal vivo, e as armas.
- **Inventário:** 8 slots na barra rápida, 24 na mochila e 3 de equipamento.

---

## Combate

Mire com o mouse e ataque. Cada arma tem um ataque e um especial:

| Arma | Ataque | Especial |
|---|---|---|
| **Espada** | corte de perto, preciso | **Investida:** avança e acerta no caminho |
| **Arco** | flecha de longe | **Tiro carregado:** segure para um disparo forte |
| **Cajado** | bola mágica com dano em área (gasta mana) | **Gelo:** área que causa dano e deixa os inimigos lentos |
| **Machado** | golpe pesado e lento, empurra forte | **Pancada no chão:** atordoa em volta |

- **Kit inicial:** espada, arco, cajado e machado nas teclas 1 a 4.
- **Vida e mana:** aparecem no painel de status.
- **Morte:** você renasce no acampamento. Ainda falta deixar os itens no lugar onde morreu.

---

## Masmorras

- **Onde ficam:** cada região de 150x150 tiles tem uma masmorra, sempre a mais de 45 tiles do acampamento. Elas aparecem no mapa (**M**).
- **Nível:** cresce com a distância do acampamento (nível = 1 + distância / 110). O nível define o tema:

| Nível | Masmorra | Chefe |
|---|---|---|
| 1 | Cripta Antiga | Rei Esqueleto |
| 2 | Mina de Cristal | Golem de Cristal |
| 3 | Templo Esquecido | Ent Ancião |
| 4 | Caverna Congelada | Yeti das Geleiras |
| 5 | Forja Infernal | Demônio da Forja |
| 6+ | Castelo Sombrio | Lich Coroado |

- **Entrar:** **E** na entrada, depois **Entrar**. Você surge ao lado da escada.
- **Sair:** **E** perto da escada ou do portal no fundo da sala do chefe.
- **Planta:** cada masmorra segue a imagem desenhada para ela (`Personagem/Massmorra1..6.jpeg`), com sala de entrada, salas com baús, corredores, rios com pontes e a sala do chefe.
- **Visual:** é escuro lá dentro. Tochas, braseiros e cristais iluminam em volta.

---

## Arte

Toda a arte vem do **Gemini**, com fundo magenta e no estilo do personagem (`Personagem/inicial.jpeg`), e é processada para o jogo:

- **Personagem, bichos, chefes, prédios, armas:** viram folhas de sprites em `assets/` (ferramenta `tools/process_sprite.gd`).
- **Mapa:** o terreno é desenhado em código em alta resolução (`world/tile_art.gd`).
- **Masmorras:** usam um kit de 3 imagens por tema:
  - `<tema>_piso.jpeg`: textura do chão, vista de cima e sem emenda.
  - `<tema>_parede.jpeg`: textura da parede, de frente e sem emenda.
  - `<tema>_objetos.jpeg`: 16 enfeites em grade 4x4.

---

## Andamento

### Feito
- [x] Mundo infinito com chunks, névoa, biomas, cavernas e visual isométrico em alta resolução
- [x] Jogador com sprite, animações, mineração, inventário e HUD (status, minimapa, barra rápida)
- [x] Construção: acampamento, brocas (3 níveis) e esteiras
- [x] Bichos por bioma
- [x] Combate com 4 armas e animações de ataque
- [x] Modo criativo (F9)
- [x] Masmorras, parte 1: 6 plantas, entrar e sair, chefes parados na sala
- [x] Kit de arte da Cripta Antiga

### Próximos passos
- [ ] Kits de arte das outras 5 masmorras
- [ ] Masmorras, parte 2: inimigos pelo caminho, luta com o chefe, baús com recompensa e portal só depois do chefe
- [ ] Morte deixa os itens no lugar; renascer na última "home"
- [ ] Cristal pulsante (etapa 4 do MVP)
- [ ] Despertar, criatura e torreta (etapa 5)
- [ ] Multiplayer cooperativo pela rede (etapa 6)
- [ ] XP liberando áreas (nível mínimo para certas masmorras e cavernas)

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
