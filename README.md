# Nightmare Toolkit para Godot 4

Plugin para Godot 4.2+ (pensado para o 4.4) focado em três peças para jogos 3D de terror e plataforma com câmera lateral:

| Nó | O que é |
|---|---|
| **`CharacterSystem`** | O personagem jogável completo, com janela de configuração (2 cliques) |
| **`CSCamera`** | A câmera que segue o personagem |
| **`NTEnemy`** | O inimigo que vê, ouve, patrulha e persegue |

Os demais recursos do plugin existem para **complementar** esses três: lógica em blocos, morte e renascimento, barulho, ferramentas do editor.

---

## Instalação

1. Copie a pasta `addons/nightmare_toolkit` para o seu projeto. Ao atualizar, **cole por cima** da pasta antiga, substituindo os arquivos.
2. Vá em **Projeto → Configurações do Projeto → Plugins** e ative **Nightmare Toolkit**.
3. Ao ativar, o plugin:
   - registra os autoloads `NTGame` (morte, renascimento, flags, save) e `NTNoise` (barulho);
   - cria os controles `nt_*` (teclado + controle);
   - adiciona configurações em **nightmare_toolkit/**;
   - abre o dock **Nightmare** e o painel inferior **Comportamento**.

> Este repositório também é um projeto Godot pronto: rode `demo/demo_level.tscn`.

---

## 🧍 CharacterSystem

### Adicionar
No **+** (Adicionar Nó), pesquise **`CharacterSystem`**. Também dá para usar o botão **"Character System"** do dock. O nó **se monta sozinho** com colisão, visual provisório, animações, câmera (se a cena não tiver uma) e Comportamento.

### O que ele faz
- Anda, corre, agacha (silencioso) e anda em profundidade (W/S).
- Pula com tolerância na beirada e pulo antecipado, e a queda é mais pesada.
- **Agarra bordas** e sobe.
- Faz **barulho** nos passos e quedas, e o `NTEnemy` ouve.
- Pode ficar **escondido**: `set_hide_source(fonte, true)`. Enquanto isso, os inimigos não o veem.
- Morte por queda (opcional).
- Sons de passo, pulo, aterrissar e morte.
- Animação para cada estado.
- **Habilidades liga/desliga:** correr, pular, agachar, agarrar bordas, fazer barulho.

### Configurador (clique 2 vezes no nó)
- **Componentes** (esquerda): clique num item para ver os **detalhes dele**. Há botões **+** para repor peças e **Trocar Modelo 3D** (.glb/.fbx/.blend), que conecta as animações do modelo sozinho.
- **Visualização 3D** (centro): gire com o mouse. A cápsula verde é a colisão e a seta azul é a frente.
- **Comportamento** (centro): o editor de blocos.
- **Detalhes** (direita): opções de cada componente, com dica ⓘ em português.

| Componente | Detalhes |
|---|---|
| Personagem | Habilidades, movimento, pulo, agachar, bordas, barulho, controles, sons |
| Colisão | Altura e largura do corpo |
| Visual / Modelo | Tamanho, rotação e altura do modelo |
| Animações | Animação de cada situação, loop, velocidade |
| Câmera | Todas as opções da CSCamera |
| Comportamento | Ligar/desligar, abrir grafo, variáveis |

Na barra de cima ficam Desfazer/Refazer, Salvar cena e ▶ Testar cena.

### 🎞 Editor de Animações (estados e sockets)
Abra pelo Configurador: botão **"🎞 Animações e Sockets"** na barra de cima, ou clique no componente **Animações**.

**Estados de Animação:** crie quantos estados quiser. Cada estado tem:
- **Nome** (ex.: "Puxar objeto", "Virado para o lado", "Acenar");
- **Animação** a tocar;
- **Quando tocar**: Parado, Andando, Correndo, Andando em profundidade, Virando de lado, Agachado parado/andando, Pulando (subindo), Caindo, Aterrissando, Pendurado, Subindo a borda, Escondido, Morto, Sempre, ou **Manual** (pelo grafo ou código);
- **Loop**, **velocidade**, **transição** e **tocar até o fim**.

A **ordem da lista é a preferência**: o primeiro estado cuja condição for verdadeira é o que toca. Por isso, coloque estados especiais (Manual, Morto, Pendurado) no topo e "Parado" no fim.

- **"Criar estados padrão"** monta a lista básica e tenta achar sozinho a animação certa pelo nome (idle, walk, run, jump, fall...).
- A visualização 3D toca a animação selecionada, com play/pause e linha do tempo.
- Estados **Manuais** são ligados pelo bloco **"Tocar Estado de Animação"** e desligados por **"Parar Estado de Animação"**. Em código: `personagem.play_anim_state("Puxar objeto")` e `stop_anim_state(...)`.
- Há também o evento **"Ao Mudar Animação"** e a condição **"animação atual é"** no grafo.

**📥 Importar Animações (Mixamo e outros arquivos):** use quando as animações estão em arquivos separados, cada uma com o **próprio esqueleto** (ex.: Mixamo baixado como FBX *Without Skin*). No Editor de Animações, aba Estados, clique em **"📥 Importar Animações"**:
1. A janela pergunta **a quem pertencem as animações** e mostra o personagem e o esqueleto que vão recebê-las.
2. Adicione **arquivos** ou uma **pasta inteira**. Também dá para incluir as animações que vieram no próprio modelo.
3. A coluna **"Ossos compatíveis"** mostra quantos ossos batem (ex.: `65/65 ✔`). Nomes como `mixamorig:Hips`, `mixamorig_Hips` e `Hips` são reconhecidos como o mesmo osso.
4. Renomeie, marque o loop e clique em **Importar e vincular**.

O que a importação faz:
- Os caminhos dos ossos são **religados ao esqueleto do personagem**.
- As animações vão para um AnimationPlayer próprio do personagem (`Animacoes`) e ficam salvas em `<nome>_animacoes.res`, ao lado da cena.
- Opções:
  - **No lugar:** o quadril não anda sozinho.
  - **Só rotações:** bom para animações de outro personagem.
  - **Manter sobe/desce do quadril.**
  - **Criar estados automaticamente:** acha "Idle", "Walking", "Running", "Jump"... pelo nome.
- Reimportar com o mesmo nome **substitui** a animação.

**Sockets (objetos presos em ossos):** na aba **Sockets**:
1. Clique em **"+ Novo socket"**. O plugin tenta achar a mão direita sozinho.
2. Escolha o **osso**.
3. Escolha o **objeto** (.tscn, .glb, .fbx, .obj).
4. Ajuste a posição, a rotação e o tamanho.

O objeto acompanha a animação no editor e no jogo.

- **No jogo:** use os blocos **"Colocar Objeto no Socket"** e **"Tirar Objeto do Socket"**. Em código: `personagem.attach_to_socket("Mao", cena)` e `detach_from_socket("Mao")`.
- **Depois de trocar o modelo 3D:** clique em **"Reconectar ao esqueleto"**. No jogo, isso também é feito automaticamente.
- Sockets precisam de um modelo **com esqueleto** (Skeleton3D).

---

## 🎥 CSCamera

- Segue com suavidade, igual em qualquer FPS, e olha à frente do movimento.
- **Não pula junto:** só acompanha quando o chão muda de altura ou o personagem escala.
- **Reage ao personagem:** aproxima quando ele agacha ou se esconde, e abre a visão quando corre.
- **Zona morta** opcional, **limites de área** e balanço de câmera na mão.
- **Desviar de paredes** (desligado por padrão, por causa de paredes invisíveis).
- **Enquadramento** trocável durante o jogo: `set_framing(distancia, olhar, fov)` e `reset_framing()`.
- **Foco:** `focus_on(no, segundos)` e `release_focus()`.
- **Tremor:**
  - Para tremer: `shake(0.5)` ou `get_tree().call_group("nt_camera", "shake", 0.5)`.
  - Para desligar numa câmera: `shake_enabled = false`, ou `shake_intensity` para enfraquecer.
  - Para desligar em todas as câmeras: `CSCamera.set_shake_globally(false)` ou a configuração `nightmare_toolkit/camera/shake_enabled`.

---

## 👹 NTEnemy

Estados: `IDLE → PATROL → INVESTIGATE → CHASE → SEARCH → RETURN` e `CATCH`.

- **Visão:** cone, alcance e linha de visão bloqueada por paredes, além de percepção de perto.
- **Medidor de suspeita:** primeiro investiga, depois persegue. Correr ou estar perto enche o medidor mais rápido.
- **Audição:** ouve os passos e quedas do CharacterSystem e qualquer `NTNoise.emit_noise()`.
- Não vê o personagem escondido, a não ser que ele se esconda na frente do inimigo durante a perseguição.
- Patrulha por `Path3D` (em loop ou ida e volta), com `NavigationAgent3D` opcional.
- Ao alcançar o personagem, chama `NTGame.kill_player()`, que faz fade e renascimento.
- **No editor:** o cone de visão e o raio de audição aparecem desenhados no viewport.
- `debug_label` mostra o estado e a suspeita em cima da cabeça.

---

## 🧩 Grafo de Comportamento (lógica sem código)

Fica no painel inferior **Comportamento** ou na aba do Configurador.

**Blocos:**
- **Eventos:** Ao Iniciar, A Cada Quadro, A Cada X Segundos, Ao Apertar/Soltar Botão, Ao Pular, Ao Aterrissar, Ao Dar Passo, Ao Mudar Estado, Ao Se Esconder/Sair, Ao Morrer, Ao Renascer, Ao Receber Evento.
- **Fluxo:** Se (no chão, agachado, escondido, correndo, estado é, flag, variável, chance), Esperar, Sequência, Só Uma Vez, Aleatório.
- **Personagem:** Fazer Pular, Definir Velocidades, Ligar/Desligar Controles, Tocar Animação, **Salvar Ponto de Renascimento**, Matar Personagem.
- **Câmera:** Tremer, Ligar/Desligar Tremor, Parar Tremor, Focar, Voltar ao Normal, **Mudar Enquadramento**, Enquadramento Padrão.
- **Efeitos:** Fazer Barulho, Tocar Som, Criar Cena, Mostrar Mensagem.
- **Dados:** Definir Flag, Definir/Somar Variável, Enviar Evento.
- **Avançado:** Definir Propriedade, Chamar Função, Mostrar/Esconder Nó.
- **Organização:** Nota.

**Editor de blocos:**
- Busca de blocos pelo clique direito.
- Arrastar um fio até o vazio cria o bloco já ligado.
- Ctrl+C/V/D, Ctrl+Z.
- Avisos ⚠ em blocos soltos.
- Variáveis, "Ver tudo" e minimapa.
- Salvar o grafo como `.tres` reutilizável.
- **● AO VIVO:** com o jogo rodando (F5), os blocos acendem quando executam.

---

## ⚙️ Sistemas de apoio

**`NTGame`:**
- morte com fade;
- renascimento no ponto salvo (`set_respawn_point()` ou o bloco "Salvar Ponto de Renascimento");
- flags de progresso;
- `save_game()` / `load_game()`.

**`NTNoise`:** `NTNoise.emit_noise(posição, raio)`. Qualquer coisa pode fazer barulho para o NTEnemy ouvir.

**Configurações** (`nightmare_toolkit/`):
- recarregar a cena ao morrer;
- tempos de morte e de fade;
- tremor global;
- depuração: ver barulhos, ver estado dos inimigos.

O plugin também **conserta sozinho** os autoloads quando a pasta é trocada.

## 🛠️ Dock "Nightmare"

- **Criar:** Character System, Inimigo + Patrulha, Câmera (CSCamera).
- **Molde de Personagem:** salva um CharacterSystem completo como `.tscn` reutilizável, ou adiciona Comportamento ao nó selecionado.
- **Level design:** encostar no chão, alinhar profundidade.
- **Validar cena:** avisa sobre personagem duplicado, câmera duplicada, inimigo sem rota ou sem navmesh, Comportamento sem grafo, autoloads ou controles faltando.

## Controles padrão

| Ação | Teclado | Controle |
|---|---|---|
| Mover | A/D (ou ←/→) | Analógico esquerdo / D-pad |
| Profundidade | W/S (ou ↑/↓) | Analógico esquerdo |
| Pular / subir borda | Espaço | A |
| Correr | Shift | RT |
| Agachar / soltar borda | Ctrl ou C | B |
| Interagir (livre para usar no grafo) | E | LT ou RB |
