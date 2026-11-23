# Guia do Aluno — Racers Studio (Godot Engine)

Bem-vindo ao seu projeto de jogo de corrida e drift!  
Tudo aqui foi preparado para você **montar o seu próprio jogo** direto no Editor da Godot — adicionando seus carros favoritos, ajustando a física e construindo suas próprias pistas.

---

## Painel **Racers Studio** (Barra Lateral Direita)

Ao abrir o projeto na Godot, procure a aba **Racers Studio** no painel lateral direito (se não estiver visível, verifique em *Project → Project Settings → Plugins* se `Racers Studio` está ativado).

### 1. Como Adicionar um Novo Carro (em 3 passos!)
1. Baixe qualquer carro 3D gratuito em formato **`.glb`**, **`.gltf`** ou **`.fbx`** (dica: [Kenney Car Kit](https://kenney.nl/assets/car-kit), [Poly Pizza](https://poly.pizza), ou [Sketchfab](https://sketchfab.com) com filtro *Downloadable*).
2. Arraste o arquivo do carro para dentro da pasta `assets/` no **FileSystem** da Godot.
3. No painel **Racers Studio → aba Carros**:
   - Clique em **Escolher...** e selecione seu arquivo `.glb` / `.gltf`.
   - Dê um **Nome**, escolha um **Estilo de Física (Preset)** (ex: *Drift Balanceado*, *Superesportivo*, *Pickup Rally*) e clique em **Criar Carro & Adicionar ao Jogo**.
   - Pronto! Ele já aparece automaticamente na **Garagem** do jogo!

#### Ajustando o Carro ao Vivo (Oficina 3D)
- Clique em **Abrir Oficina de Preview 3D** (`scenes/tools/car_workshop.tscn`).
- Selecione o nó `DriftCar` e arraste o arquivo `.tres` do seu carro (em `content/cars/`) para o campo **Car Data** no Inspector.
- **Dica da Seta Azul**: A frente do seu carro deve apontar para a **seta azul** no viewport! Se estiver virado para o lado errado, mude `Model Rotation Y Deg` (`0`, `90`, `180` ou `-90`) no `CarData`.
- Aperte **`F6`** para testar o carro dirigindo imediatamente!

---

### 2. Como Montar Sua Pista por Linha (Estilo Curvas do Blender!)
O projeto começa sem pistas prontas para **você desenhar e montar as suas**!
1. No painel **Racers Studio → aba Pistas**, digite o **Nome da Pista**, escolha um **Traçado Inicial** (*Oval Simples*, *Circuito em 8 com Ponte*, *Curvas Técnicas em S* ou *Ponto a Ponto*) e um **Tema Visual** (*Cyber Neon*, *Clássico Corrida* ou *Terra / Rally*).
2. Clique em **Criar & Abrir Nova Pista**.
3. O nó `TrackSpline` já abre selecionado! Use os botões da barra no **topo do viewport 3D** (igual às curvas Bezier do Blender):
   - **Selecionar / Mover Pontos**: arraste os pontos no 3D (pode puxar para cima no eixo `Y` para fazer **subidas, descidas e pontes**!).
   - **Alças Bezier**: puxe as alças verdes/vermelhas para suavizar ou fechar as curvas.
   - **Adicionar Ponto**: clique na linha ou no espaço para criar novas curvas.
   - **Inclinação (Tilt)**: incline as curvas para fazer curvas inclinadas (banking)!
4. No **Inspector** do `TrackSpline`, ajuste ao vivo: largura da pista (`Road Width`), espessura da ponte (`Road Thickness`), guardrails, postes de luz neon e tema.
5. Aperte **`F6`** para testar sua pista na hora — ou **`F5`** para jogar a partir do Menu Principal (sua pista já aparece lá automaticamente!).

#### Componentes de Corrida (Arrastar e Soltar)
Na aba **Pistas** do *Racers Studio*, você pode inserir com 1 clique na cena aberta:
- **Linha de Largada (`StartLine`)**: define onde o carro nasce e conta as voltas!
- **Checkpoint (`TrackCheckpoint`)**: garante que o jogador deu a volta completa e salva o ponto de respawn (tecla `R`).
- **Placa de Nitro (`BoostPad`)**: dá um impulso de velocidade quando o carro passa por cima!

---

## Controles no Jogo
- **`W A S D` / Setas**: Dirigir
- **`Espaço`**: Freio de mão (Drift)
- **`Shift`**: Clutch Kick (Impulso para iniciar/manter drift)
- **`Q` / `E`**: Trocar marchas manualmente
- **`C`**: Trocar câmera (4 modos cinematográficos!)
- **`R`**: Voltar para o último Checkpoint / Largada
- **`T`** (segurar): Acelerar o ciclo de Dia e Noite
- **`ESC`**: Voltar ao Menu / Garagem
