# Expedição: projeto (o que dá pra fazer e o que melhorar)

Este documento é um levantamento de **onde o jogo está**, do **que falta para ele virar um jogo completo** e do **que vale melhorar no que já existe**. Cada item tem uma estimativa de tamanho:

- 🟢 pequeno (uma conversa)
- 🟡 médio (2 a 3 conversas)
- 🔴 grande (várias etapas)

O que o jogo já tem está em [JOGO.md](JOGO.md).

---

## 1. Retrato de hoje

| Área | Situação |
|---|---|
| Mundo, biomas, cavernas, névoa | ✅ sólido, agora com **deserto, floresta antiga e tundra** longe da base e **ruínas com relicário** |
| Mineração e automação | ✅ brocas, esteiras (normal e rápida), divisor, filtro, túnel, braço, baú, fornalha, gerador, torreta, pedra de teleporte |
| Fabricação e pesquisa | ✅ bancada com 21 receitas; 7 pesquisas liberam as máquinas |
| Combate | ✅ 4+ armas, especiais, esquiva, poções, bichos com nível, arqueiros, chefes com fases |
| Masmorras | ✅ monstros por tema, chefe com barra de vida, baús, portal que abre ao vencer, tudo volta depois de um tempo |
| Despertar e ataques | ✅ máquinas acordam o mundo; ondas atacam o acampamento e roubam estoque |
| Dia e noite | ✅ ciclo de 10 min, noite azulada com a tocha acesa |
| Mascate | ✅ trocas diferentes a cada dia |
| Salvar | ✅ 3 espaços, salva a cada 5 min e ao fechar |
| Som e música | ✅ efeitos e músicas por lugar (feitos em código) |
| Menus | ✅ inicial, pausa (Esc), opções |
| **Multiplayer** | ✅ por IP (ENet), até 4, com conversa |
| Git | ✅ repositório local com histórico |
| Testes automáticos | ✅ 80 verificações (`tests/`) |

O código tem uns **8.900 linhas de GDScript**, bem organizado em `autoload/`, `world/`, `entities/`, `simulation/` e `ui/`, com todos os dados centralizados em `defs.gd`.

---

## 2. Prioridade alta: proteger o que já existe

| # | O que | Por quê | Tamanho |
|---|---|---|---|
| 1.1 | **Colocar o projeto no git** (e no GitHub, se quiser) | Hoje, se um arquivo quebrar ou for apagado, não tem como voltar. Com git, cada etapa vira um "ponto de salvamento" do código. | 🟢 |
| 1.2 | **Salvar e carregar o jogo** | Sem isso ninguém joga mais que uma sessão. Salvaria a seed, a névoa revelada, as construções, o estoque, o inventário, o nível e a vida, e o que foi minerado. Salvamento automático a cada X minutos e ao sair. | 🟡 |
| 1.3 | **Menu inicial** | Novo jogo (com seed), continuar, opções e sair. Também uma tela de pausa (Esc). | 🟢 |

---

## 3. Terminar o que já foi começado

### Masmorras (parte 2)
| # | O que | Tamanho |
|---|---|---|
| 2.1 | **Inimigos pelo caminho:** 2 ou 3 tipos por tema (esqueletos na Cripta, golens pequenos na Mina...) que voltam depois de um tempo | 🟡 |
| 2.2 | **Luta com o chefe:** padrões de ataque usando os 4 quadros das folhas, barra de vida grande na tela e fases (mais rápido com menos vida) | 🔴 |
| 2.3 | **Baús com recompensa:** abrir com E; o que sai depende do nível da masmorra | 🟢 |
| 2.4 | **Portal só abre depois do chefe;** o chefe volta depois de um tempo (para farmar) | 🟢 |
| 2.5 | **Kits de arte das outras 5 masmorras** (piso, parede e objetos do Gemini) | 🟢 cada |
| 2.6 | **Escada, portal e baú com arte do Gemini** (hoje são desenhados em código e destoam) | 🟢 |

### RPG
| # | O que | Tamanho |
|---|---|---|
| 2.7 | **Morte deixa os itens no chão** (uma "mochila caída" que você ou um amigo busca) | 🟢 |
| 2.8 | **"Home" definível:** renascer na última cama ou fogueira, não só no acampamento | 🟢 |
| 2.9 | **XP liberando áreas:** masmorras com nível mínimo e aviso na entrada | 🟢 |
| 2.10 | **Ganhar nível dá algo:** mais vida, mana ou dano, ou pontos para distribuir | 🟢 |

### Etapas do MVP que faltam
| # | O que | Tamanho |
|---|---|---|
| 2.11 | **Etapa 4: Cristal pulsante** como recurso especial (alimenta máquinas e pesquisa) | 🟡 |
| 2.12 | **Etapa 5: Despertar:** medidor que sobe com a mineração e chama criaturas que atacam a base, além de torretas para defender | 🔴 |
| 2.13 | **Etapa 6: Multiplayer:** host e clientes pela rede | 🔴 |

---

## 4. Ideias novas (o que dá pra fazer)

### Progressão e fabricação
- **Fornalha:** transforma minério em barra (ferro, cobre). Primeira "fábrica" de verdade. 🟢
- **Bancada / ferreiro:** fabricar armas e armaduras com barras e drops dos chefes, em níveis (ferro → cristal → metal vivo). 🟡
- **Armaduras e acessórios** nos 3 slots de equipamento, que já existem no inventário. 🟡
- **Árvore de pesquisa:** gastar Cristal pulsante para liberar construções novas (broca nv2, esteira rápida, torreta). 🟡

### Automação
- **Mais construções:** divisor de esteira, esteira subterrânea (passa por baixo), baú/depósito, filtro por item. 🟡
- **Esteira rápida** e **braço mecânico** (pega de um lugar e põe em outro). 🟡
- **Energia** (carvão → gerador → máquinas). 🔴

### Mundo
- **Biomas novos:** deserto, floresta densa e região gelada, cada um com minério e bichos próprios. 🟡 cada
- **Ciclo de dia e noite:** de noite fica escuro como na caverna, com mais bichos. 🟡
- **Pontos de interesse:** ruínas, acampamentos abandonados com baú, NPC comerciante. 🟡
- **Transporte:** trilho com carrinho ou teleporte entre "homes". 🟡

### Combate
- **Mais armas:** lança, adagas, besta, e efeitos como veneno, fogo e gelo. 🟡
- **Esquiva / rolamento** em uma tecla (Espaço). 🟢
- **Números de dano e feedback** (tela treme de leve, inimigo pisca). 🟢

### Social / co-op
- **Ping no mapa** ("vem aqui"), chat rápido e estoque compartilhado já existente. 🟢 (depois do multiplayer)

---

## 5. Melhorias no que já existe

### Visual
| O que | Tamanho |
|---|---|
| Escada e pilares das outras masmorras com tom claro demais na luz | 🟢 |
| Rachaduras de lava no basalto (Forja) quase invisíveis | 🟢 |
| Partículas: poeira ao minerar, faíscas nas brocas, fumaça na broca a vapor | 🟢 |
| Animação de andar para todas as armas (hoje é montada com pernas + pose) | 🟢 (arte do Gemini) |
| Ícones de minério e itens com arte própria | 🟢 (arte do Gemini) |
| Água animada no pântano e nos rios das masmorras | 🟢 |

### Interface
| O que | Tamanho |
|---|---|
| Dica de tecla quando algo é interagível (já existe nas masmorras; estender para baús e construções) | 🟢 |
| Tooltip nos itens do inventário (nome, dano, descrição) | 🟢 |
| Mapa (M) com marcadores: acampamento, masmorras visitadas e concluídas, onde você morreu | 🟢 |
| Tela de opções: volume, tela cheia, teclas | 🟢 |

### Som (tudo do zero)
| O que | Tamanho |
|---|---|
| Efeitos: passos, minerar, golpes de cada arma, dano, construir | 🟡 |
| Música ambiente por bioma e uma música de chefe | 🟡 |

### Técnico
| O que | Por quê | Tamanho |
|---|---|---|
| Testes automáticos dentro do projeto (`tests/`) | Hoje eu testo com scripts temporários que somem; com testes fixos, cada mudança é conferida sozinha | 🟡 |
| Tela de carregamento na primeira abertura | Na primeira vez (ou após mudar a arte), o jogo gera a arte dos tiles e demora alguns segundos sem mostrar nada | 🟢 |
| Exportar o jogo (.exe) | Para mandar para amigos testarem sem o Godot | 🟢 |
| Revisar desempenho com muitas esteiras e brocas | Para bases grandes não travarem | 🟢 |

---

## 6. Ordem sugerida

Pensando em **ter algo jogável de ponta a ponta o quanto antes**:

1. **Git** (1.1): rápido e protege tudo.
2. **Salvar e carregar** (1.2) e **menu inicial** (1.3).
3. **Masmorras, parte 2** (2.1 a 2.4): fecha o ciclo "explorar → lutar → ganhar recompensa".
4. **Morte deixa itens** (2.7) e **nível dá bônus** (2.10).
5. **Fornalha e ferreiro**: as recompensas e os minérios passam a ter uso (armas e armaduras melhores).
6. **Som básico**: muda muito a sensação do jogo.
7. **Kits de arte** das masmorras, em paralelo, conforme você gerar as imagens.
8. **Despertar e torretas** (Etapa 5).
9. **Multiplayer** (Etapa 6), por último, com tudo estável.

> Depois do passo 5 o jogo já tem um **ciclo completo**: minerar → automatizar → fabricar equipamento → enfrentar masmorras mais difíceis → conseguir materiais melhores.

---

## 6b. O que foi feito (dezembro de 2026)

Tudo das seções 2 a 5 foi feito, com estas escolhas: **3 espaços de save**, **ao morrer cai tudo o que carrega numa sacola** (o equipamento vestido fica), **multiplayer por IP** e **foco equilibrado**.

Ainda fica para depois:

- **Gerar o .exe**: o preset "Windows" já existe (`export_presets.cfg`); falta baixar os *export templates* do Godot 4.8 (Editor → Gerenciar modelos de exportação) e exportar para `build/`.
- **Bichos sincronizados na rede**: hoje cada jogador enfrenta os bichos na própria tela; construções, minério, estoque, tempo e progresso são compartilhados.
- **Arte**: sprites dos monstros novos e kits das outras 5 masmorras (os prompts estão na conversa); por enquanto são desenhados em código.

## 7. Decisões que dependem de você

- **Salvamento:** um mundo por vez, ou vários mundos salvos (como em jogos de sobrevivência)?
- **Dificuldade da morte:** perder tudo o que carrega, ou só parte?
- **Multiplayer:** jogar na mesma rede (LAN) já basta, ou precisa funcionar pela internet?
- **Foco:** o jogo é mais **automação** (bases grandes) ou mais **RPG** (masmorras e chefes)? Isso decide o que vem depois do passo 5.
