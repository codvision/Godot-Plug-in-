# Nightmare Toolkit para Godot 4

Plugin para Godot 4.2+ (testado com a API do 4.4) que acelera a criação de jogos 3D de **terror e plataforma com câmera lateral**, com personagem pequeno, cenários em diorama, inimigos que veem e ouvem, esconderijos, objetos para empurrar, checkpoints e sustos roteirizados.

A ideia é que você monte uma fase **sem escrever código** para as mecânicas básicas e escreva scripts só para o que for único do seu jogo.

---

## Instalação

1. Copie a pasta `addons/nightmare_toolkit` para o seu projeto.
2. Vá em **Projeto → Configurações do Projeto → Plugins** e ative **Nightmare Toolkit**.
3. Ao ativar, o plugin:
   - registra os autoloads `NTGame` (morte, respawn, flags, save) e `NTNoise` (ruído);
   - cria as ações de input `nt_*` (teclado + controle);
   - adiciona configurações em **Configurações do Projeto → nightmare_toolkit/**;
   - abre o dock **Nightmare** no lado direito do editor.

> Este repositório também é um projeto Godot pronto: abra a pasta no Godot e rode `demo/demo_level.tscn`.

---

## O dock "Nightmare"

| Seção | O que faz |
|---|---|
| **Criar na cena** | Um clique cria blocos prontos, já com colisão, mesh provisório e as referências ligadas (com Ctrl+Z): Jogador + Câmera, Inimigo + Patrulha, Zona de Câmera, Esconderijo, Checkpoint, Zona Mortal, Gatilho, Interagível, Caixa (arrastar), Objeto (carregar), Objeto barulhento. Os nós aparecem onde a câmera do editor está olhando. |
| **Level design** | *Encostar no chão*: coloca os nós selecionados em cima da superfície abaixo deles. *Alinhar profundidade*: põe os selecionados no mesmo Z do jogador (útil em fases laterais). |
| **Validação** | Procura erros comuns: autoloads ou inputs faltando, cena sem jogador ou câmera, inimigo sem rota, inimigo usando navegação sem `NavigationRegion3D`, áreas sem `CollisionShape3D`, *collision mask* que não detecta o jogador, `checkpoint_id` duplicado e mais. Dê **clique duplo** num item para selecionar o nó. |
| **Molde de Personagem** | Cria uma cena de personagem completa e reutilizável, ou adiciona um Comportamento (lógica visual) ao nó selecionado. |
| **Projeto** | Reinstala as ações de input padrão. |

**Gizmos no viewport:** o inimigo mostra o **cone de visão** (vermelho), o raio de **percepção próxima** e o alcance de **audição** (amarelo). A zona de câmera mostra **onde a câmera vai ficar**.

---

## O nó Personagem e o Configurador

### 1. Adicionar o nó
Na cena, clique em **+** (Adicionar Nó), pesquise **`CharacterSystem`** e clique em **Criar**. Também dá para usar o botão **"Character System"** do dock Nightmare.

O nó **se monta sozinho** com colisão, visual provisório, ponto de segurar, animações, câmera (só se a cena ainda não tiver uma) e Comportamento.

### 2. Abrir o Configurador
**Clique 2 vezes no nó `CharacterSystem` no painel Cena.** Também dá para selecionar o nó e clicar em **"⚙ Abrir Configurador do Personagem"**, no topo do Inspetor.

A janela tem três áreas:

| Esquerda: **Componentes** | Centro: **Visualização / Comportamento** | Direita: **Detalhes** |
|---|---|---|
| Lista das peças do personagem (clique 2x para selecionar no editor) | **Visualização**: o personagem em 3D, que dá para girar com o mouse | Velocidades, pulo, agachar, bordas, alcance, barulho |
| Botões **+** para repor peças que faltam | **Comportamento**: o editor de blocos (lógica sem código) | **Sons** de passo, pulo, aterrissar e morte |
| **Trocar Modelo 3D**: escolha seu .glb/.fbx/.blend e ele entra no lugar da cápsula. Se o modelo tiver animações, elas são conectadas sozinhas | | **Animações por estado**: escolha qual animação toca parado, andando, correndo, agachado... |
| | | **Câmera**: distância, campo de visão, suavidade |

**Detalhes por componente:** clique num item da lista **Componentes** e o painel **Detalhes** mostra só as opções daquele item:

| Componente | O que aparece em Detalhes |
|---|---|
| **Personagem** (raiz) | Habilidades, movimento, pulo, agachar, bordas, interação, barulho, controles, sons e atalhos para os outros componentes |
| **Colisão** | Altura e largura do corpo, posição, desativar |
| **Visual / Modelo** | Tamanho, rotação e altura do modelo, botão para trocar o modelo |
| **Animações** | Qual animação toca em cada situação, loop e velocidade |
| **Ponto de Segurar** | Posição |
| **Câmera** | Distância, alvo, campo de visão, suavidade, balanço, tremor e limites |
| **Comportamento** | Ligar/desligar, log de depuração, abrir o grafo e editar variáveis |
| Outros nós | Posição, rotação, escala e as propriedades do script |

Em todos eles dá para **renomear** (pelo campo do nome), **Selecionar no editor** e **Remover**.

**O que dá para editar na janela** (tudo vale de verdade no jogo e pode ser desfeito):
- **Habilidades** liga/desliga: correr, pular, agachar, agarrar bordas, pegar objetos, usar alavancas, andar em profundidade e fazer barulho.
- **Tamanho e colisão**: altura e largura do corpo. A cápsula verde na Visualização mostra o tamanho.
- **Ajuste do modelo**: tamanho, rotação (aponte o rosto para a seta azul) e altura (pés no chão).
- **Movimento, Pulo e queda, Agachar, Bordas, Interação, Barulho e Controles**: passe o mouse no ⓘ para ver a explicação de cada item.
- **Sons**: arraste arquivos de áudio. Também há volume e variação de tom.
- **Animações por estado**: escolha a animação de cada situação. A opção "Repetir em loop" corrige modelos importados sem loop.
- **Câmera**: distância, para onde olha, campo de visão, suavidade e tremor.

Na barra de cima ficam os botões **Desfazer/Refazer**, **Salvar cena** e **▶ Testar cena**.

---

## Molde de Personagem + Grafo de Comportamento (lógica visual sem código)

### Molde de Personagem
No dock **Nightmare → "Novo Molde de Personagem..."**, escolha onde salvar (ex.: `personagens/heroi.tscn`). O plugin cria e abre uma **cena de personagem completa e reutilizável**, com esta estrutura:

```
Heroi (NTPlayer)            ← movimento, pulo, agachar, bordas, segurar...
├── CollisionShape3D        ← cápsula de colisão
├── Visual                  ← troque o mesh provisório pelo seu modelo 3D aqui
│   ├── Mesh / FacingMarker
│   └── HoldPoint           ← onde objetos carregados ficam
├── AnimationPlayer         ← suas animações (ligadas em "state_animations")
├── Camera (CSCamera)       ← câmera própria que segue o personagem
└── Comportamento (NTBehaviorRunner) ← a lógica visual (Grafo)
```

Para usar, **arraste o `.tscn` do Sistema de Arquivos para a sua fase**. Para mudar todos os personagens de uma vez, edite o molde e as cópias nas fases se atualizam sozinhas.

> Se a fase já tiver uma câmera CSCamera, apague uma das duas. O "Validar cena" avisa quando houver duas.

### Grafo de Comportamento
Selecione o nó **Comportamento** e o painel **"Comportamento"** abre na parte de baixo do editor. Ali você monta a lógica com **blocos ligados por fios**:

- 🟥 **Eventos** (vermelho): *quando* algo acontece. Exemplos: Ao Iniciar, Ao Apertar Botão, Ao Pular, Ao Aterrissar, Ao Dar Passo, Ao Se Esconder, Ao Morrer, Ao Renascer, Ao Mudar Estado, A Cada X Segundos, A Cada Quadro, Ao Receber Evento.
- ⬜ **Fluxo** (cinza): *decisões*. Os blocos são **Se** (no chão, agachado, escondido, correndo, segurando objeto, flag ligada, variável, chance %), **Esperar**, **Sequência**, **Só Uma Vez** e **Aleatório**.
- 🟦 **Ações** (azul): *o que fazer*. Exemplos: Fazer Pular, Definir Velocidades, Ligar/Desligar Controles, Tocar Animação, Tocar Som, Criar Cena (partículas), Fazer Barulho, Tremer Câmera, Mostrar Mensagem, Definir Flag, Definir/Somar Variável, Enviar Evento, Definir Propriedade, Chamar Função, Mostrar/Esconder Nó, Matar Personagem.

**Como usar o painel:**
- **Clique direito** no fundo cinza para adicionar um bloco (ou use **+ Adicionar Bloco**).
- **Arraste** da bolinha da direita de um bloco até a bolinha da esquerda de outro para ligar.
- Clique direito na bolinha de entrada para desligar.
- **Delete** apaga o bloco e **Ctrl+D** duplica.
- Os campos dentro dos blocos são editados ali mesmo. Tudo é salvo automaticamente: salve a cena com Ctrl+S.
- **Salvar como arquivo...** grava o grafo num `.tres` para reutilizar em outros personagens.

**Recursos do editor de blocos:**
- **Busca de blocos:** clique direito ou **+ Adicionar Bloco** e digite (ex.: "som", "pular"). Use ↑/↓ e Enter para escolher.
- **Arraste um fio até o vazio** e escolha o bloco: ele já aparece ligado.
- **Ctrl+C / Ctrl+V** copiam e colam (inclusive entre personagens), e **Ctrl+D** duplica.
- **Ctrl+Z** desfaz qualquer mudança no grafo.
- **⚠ Avisos:** blocos soltos, que nunca vão rodar, ganham ⚠ no título. Passe o mouse para ver o motivo.
- **Descrição** de cada bloco ao passar o mouse.
- **Variáveis:** o botão no topo abre uma lista para criar e editar.
- **Nota:** bloco amarelo para escrever anotações e organizar o grafo.
- **Ver tudo:** enquadra o grafo na tela, e o minimapa fica no canto.
- **● AO VIVO:** rode o jogo pelo Godot (F5) com o grafo aberto. Cada bloco **acende** quando executa, e os fios brilham.
- **Tocar Animação:** escolha a animação numa lista com as animações do personagem.

**Exemplo:** `Ao Apertar Botão [nt_run]` → `Se [está agachado]` → *Verdadeiro* → `Mostrar Mensagem "Não dá pra correr agachado!"`

**Variáveis:** clique no grafo no Inspetor e preencha **variables** (ex.: `vida = 3`). Em textos, use `{vida}` para mostrar o valor.

**Integração com a fase:** `NTTrigger` e `NTInteractable` têm o campo **behavior_event**. Preencha com um nome (ex.: `porta_aberta`) e use o bloco **Ao Receber Evento** com o mesmo nome em qualquer grafo.

**Depurar:** marque `debug_log` no nó Comportamento para ver no Output cada bloco executado.

---

## Componentes

### `NTPlayer` (CharacterBody3D)
- Andar, correr, **agachar** (diminui a colisão e quase não faz barulho) e andar em **profundidade**.
- Pulo com **coyote time** e **jump buffer**, gravidade maior na queda (dá peso ao personagem).
- **Agarrar bordas** automaticamente ao pular contra uma parede, e subir com *Pular*. *Agachar* solta a borda.
- **Segurar** (`nt_interact` pressionado) um `NTGrabbable`: arrastar caixas ou carregar objetos leves.
- Interagir com `NTInteractable`.
- Emite **ruído** nos passos (andar < correr; agachado = silencioso) e ao aterrissar de quedas altas.
- Opcional: morte por queda (`lethal_fall_speed`).
- Animações sem código: preencha `animation_player` e `state_animations`, por exemplo `{"IDLE": "idle", "WALK": "walk", "RUN": "run", "CROUCH": "crouch_walk", "AIR": "fall", "HANG": "hang", "GRAB": "push"}`.
- Sinais: `state_changed`, `footstep`, `jumped`, `landed`, `hidden_changed`, `interaction_target_changed`, `died` e `respawned`. Use-os para áudio, partículas e interface.

### `CSCamera` (Camera3D) + `NTCameraZone` (Area3D)
- A câmera segue o jogador com atraso suave (igual em qualquer FPS), olha um pouco **à frente** do movimento e **balança** levemente, como se estivesse na mão de alguém.
- **Não pula junto:** fica firme durante os pulos e só sobe ou desce quando o chão muda de altura ou o personagem escala (`follow_jumps`).
- **Zona morta** opcional: o personagem anda um pouco no meio da tela antes de a câmera se mover.
- **Reage ao personagem:** chega mais perto quando ele agacha ou se esconde, e abre a visão ao correr.
- **Desvia de paredes:** se algo ficar entre a câmera e o personagem, a câmera se aproxima.
- **Foco:** `focus_on(no, segundos)` faz a câmera olhar para algo (ex.: um inimigo aparecendo), e `release_focus()` volta ao normal.
- **Tremor**:
  - Para tremer: `get_tree().call_group("nt_camera", "shake", 0.5)`.
  - Para desligar numa câmera: `shake_enabled = false`, ou `shake_intensity` para enfraquecer.
  - Para desligar em todas as câmeras: `CSCamera.set_shake_globally(false)` (bom para uma opção de acessibilidade no menu) ou a configuração do projeto `nightmare_toolkit/camera/shake_enabled`.
- **Blocos no grafo:** Focar Câmera, Câmera Voltar ao Normal, Ligar/Desligar Tremor e Parar Tremor.
- Zonas de câmera mudam `offset`, `fov` e `look_offset` enquanto o jogador está dentro, com transição suave. Também oferecem **plano fixo** (`fixed_position`), alvo alternativo (`look_at_node`) e **limites**. Quando zonas se sobrepõem, vale a de maior `zone_priority`.

### `NTEnemy` (CharacterBody3D)
Estados: `IDLE → PATROL → INVESTIGATE → CHASE → SEARCH → RETURN` e `CATCH`.
- **Visão**: cone, alcance e linha de visão bloqueada por paredes (`sight_mask`), além de percepção bem de perto (`proximity_radius`).
- **Medidor de suspeita**: o inimigo não te pega no primeiro frame. A suspeita sobe mais rápido quando você está perto ou correndo, e ele primeiro vem investigar.
- **Audição**: reage a qualquer `NTNoise.emit_noise()` dentro do raio do som × `hearing_multiplier`.
- Ignora o jogador escondido, **a menos que** ele tenha se escondido na frente do inimigo durante a perseguição (`sees_hiding_when_chasing`).
- Patrulha por `Path3D` (em loop ou ida e volta), com `NavigationAgent3D` opcional.
- Ao alcançar o jogador, chama `NTGame.kill_player()`.
- Debug: `debug_label` mostra o estado e a suspeita em cima da cabeça.

### Mundo
| Script | Base | Uso |
|---|---|---|
| `NTHidingSpot` | Area3D | Embaixo de mesas, em armários. Por padrão exige estar agachado. |
| `NTGrabbable` | RigidBody3D | `DRAG` (caixas pesadas, fazem barulho ao arrastar) ou `CARRY` (objetos leves). Volta à posição inicial quando o jogador renasce. |
| `NTInteractable` | Area3D | Alavancas e portas. Pode exigir uma flag (ex.: `has_key`), ligar uma flag, tocar uma animação ou chamar um método. Também pode ser estendido. |
| `NTTrigger` | Area3D | Sustos e eventos: toca animação, chama método, liga flag, emite ruído, chacoalha a câmera, toca áudio. Tem atraso e opção de disparar uma vez só. |
| `NTCheckpoint` | Area3D | Ponto de respawn, com `spawn_point` e save automático opcional. |
| `NTKillZone` | Area3D | Buracos, armadilhas, fogo. |
| `NTNoiseOnImpact` | Node (filho de RigidBody3D) | Garrafas e panelas que fazem barulho ao cair. |

### Autoloads
```gdscript
NTNoise.emit_noise(global_position, 6.0)   # qualquer coisa pode fazer barulho
NTGame.kill_player(&"trap")
NTGame.set_flag(&"has_key")
if NTGame.get_flag(&"has_key"): ...
NTGame.save_game(0)  /  NTGame.load_game(0)
NTGame.checkpoint_reached.connect(func(id): print(id))
```

### Configurações do projeto (`nightmare_toolkit/`)
- `gameplay/reload_scene_on_death`: recarrega a cena inteira ao morrer. Se estiver desligado, só reposiciona o jogador e reseta os inimigos e objetos.
- `gameplay/death_delay` e `gameplay/fade_time`.
- `debug/draw_noise`: desenha esferas mostrando cada ruído emitido.
- `debug/show_enemy_state`: mostra o estado de todos os inimigos.

---

## Controles padrão

| Ação | Teclado | Controle |
|---|---|---|
| Mover | A/D (ou ←/→) | Analógico esquerdo / D-pad |
| Profundidade | W/S (ou ↑/↓) | Analógico esquerdo |
| Pular / subir borda | Espaço | A |
| Correr | Shift | RT |
| Agachar / soltar borda | Ctrl ou C | B |
| Segurar / interagir | E (mantenha pressionado para segurar) | LT ou RB |

---

## Camadas de colisão recomendadas

| Layer | Uso |
|---|---|
| 1 | Mundo (chão, paredes, móveis): bloqueia visão e é usada para bordas |
| 2 | Jogador |
| 3 | Inimigos |
| 4 | Objetos físicos |

Se mudar a layer do jogador, ajuste a *collision mask* das áreas. O botão **Validar cena** avisa quando uma área não consegue detectar o jogador.

---

## Próximos passos sugeridos
- Isqueiro/lanterna com `NTLightable` (velas que acendem e criam checkpoints).
- Sistema de cutscene com `AnimationPlayer` + bloqueio de input.
- Superfícies com sons de passo diferentes (madeira, metal, água).
- Inimigos cegos que só ouvem.
