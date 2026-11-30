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
| **Projeto** | Reinstala as ações de input padrão. |

**Gizmos no viewport:** o inimigo mostra o **cone de visão** (vermelho), o raio de **percepção próxima** e o alcance de **audição** (amarelo). A zona de câmera mostra **onde a câmera vai ficar**.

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

### `NTCamera` (Camera3D) + `NTCameraZone` (Area3D)
- A câmera segue o jogador com atraso suave, olha um pouco **à frente** do movimento e **balança** levemente, como se estivesse na mão de alguém.
- **Shake por trauma**: `get_tree().call_group("nt_camera", "shake", 0.5)`.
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
