# Genesis Colony — protótipo 0.2

Nome provisório. Jogo offline de gerenciamento de uma colônia espacial em 3D. Projeto Godot 4.3+ (GDScript, renderizador Compatibility), pensado para PC. Não requer servidor ou dependências de terceiros.

## Executar

1. Extraia o ZIP do projeto (se estiver usando a versão com assets).
2. Abra o Godot 4.3 ou superior, clique em **Importar** e selecione `project.godot`.
3. Aguarde a importação dos modelos e pressione F6/F5 (preferencialmente F5 para iniciar a cena principal).

### Versão GitHub / assets locais

Se clonou a branch, coloque os três ZIPs originais em uma pasta: `kenney_mini-characters.zip`, `kenney_space-kit.zip` e o ZIP `Ultimate Space Kit - March 2023...zip`. Execute, com Python 3:

```
python import_assets.py caminho/para/os/zips
```

O script extrai somente os 25 modelos usados/reservados pelo protótipo, textura e licenças. Os assets ficam em `assets/`, ignorado pelo Git. Sem eles, o projeto tenta usar formas geométricas provisórias; recomenda-se o pacote completo para testar a arte.

## Controles

- WASD/setas: mover a câmera; Q/E: girar; roda do mouse: zoom.
- Clique em um colono para consultar necessidades, parceiro, carga e definir sua prioridade profissional (não é uma ordem obrigatória). Clique numa construção para consultar ocupação e estoque mineral.
- Clique num botão de construção e depois em uma célula livre. Verde = permitido; vermelho = bloqueado ou sem metal. Mineradoras devem estar perto de cristais.
- Esc/clique direito: cancelar construção. II/1x/2x/4x: controlar o tempo.

## O primeiro cenário

Cinco colonos adultos, um centro de comando, habitação, painel solar, água, oxigênio e estufa. Extraia minério para aumentar a capacidade habitacional, alimentar a população e construir a colônia. O mapa, a distribuição de jazidas e a aparência dos colonos variam a cada partida.

## Sistemas implementados no código

- Grade de construção 25x25 com bloqueios, terreno procedural plano e rota AStarGrid2D.
- Recursos abstratos, consumo, energia solar e ciclo dia/noite. Máquinas precisam de um colono adulto no posto, exceto painéis solares.
- Escalonador de tarefas (`scripts/labor.gd`): prioriza estoques baixos, distância e preferência profissional; reserva um operador por máquina e até seis camas por habitação. Só produz após chegar ao posto. Água, comida e metal são transportados em lotes ao comando; O2 entra diretamente na rede de suporte vital. Necessidades urgentes interrompem trabalho sem perder a carga; entrega retomada após beber/comer/descansar. Crianças não trabalham.
- Formação simplificada de casais adultos, vínculos, nascimento quando os recursos e moradia permitem, crescimento acelerado e variante visual herdada de um dos pais. A aparência infantil é uma versão reduzida do adulto. Não há genética contínua, gravidez simulada ou velhice nesta versão.
- Fauna alienígena voadora com deslocamento e reprodução básica limitada a 20 indivíduos. Ainda não há cadeia alimentar, combate ou domesticação.
- HUD em português, seleção de colonos, registro de eventos e controle de velocidade.

## Limitações / próxima etapa

Ainda falta validar a execução e o visual no Godot real. O ambiente de autoria não tem o executável do Godot e não consegue baixá-lo. O importador foi executado e a integridade dos arquivos/modelos foi verificada estaticamente. O teste headless ampliado está em `tests/smoke.gd` e precisa ser executado no computador com Godot: `godot --headless --path . --script tests/smoke.gd`. Verifica construção, reserva, chegada, extração, transporte, preempção por sede, produção sem trabalhadores, saldo não negativo e progressão da simulação. O balanceamento, encaixe visual das caixas e animações ainda precisam de teste real. Não há save/load, interiores, animações de trabalho especializadas (usa interagir/sentar/andar), trajes espaciais adaptados, construção/demolição avançada ou IA social profunda.

## Créditos

- Kenney — Mini Characters 2.0 e Space Kit 2.0 (CC0).
- Quaternius — Ultimate Space Kit (CC0).

Licenças originais acompanham cada pasta de assets. A licença CC0 cobre os assets, não declara licença para o código original do jogo.
