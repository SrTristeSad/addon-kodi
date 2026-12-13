# Genesis Colony — protótipo 0.21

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

O script extrai 63 modelos originais e gera dois trajes animados, textura e licenças. Os assets ficam em `assets/`, ignorado pelo Git. Sem eles, o projeto tenta usar formas geométricas provisórias; recomenda-se o pacote completo para testar a arte.

## Controles

- WASD/setas: mover a câmera; Q/E: girar; roda do mouse: zoom.
- Clique em um colono para consultar necessidades, idade, geração, filhos, parceiro, gravidez, afinidade, carga e definir sua prioridade profissional (não é uma ordem obrigatória). Abra **Registro genealógico** para consultar pais, avós, filhos, netos e casais anteriores, inclusive de colonos falecidos. Clique numa construção para consultar ocupação e estoque mineral. Clique em animais para consultar espécie, sexo, idade, estado, saúde, fome, gestação e confiança. A vegetação exibe biomassa restante.
- Clique num botão de construção e depois em uma célula livre. Verde = permitido; vermelho = bloqueado ou sem metal. Mineradoras devem estar perto de cristais.
- Esc/clique direito: cancelar construção. II/1x/2x/4x: controlar o tempo.

## Salvamento local

Abra **Partida** no HUD para salvar manualmente, carregar o save manual ou automático, recuperar a versão anterior de cada slot ou ligar/desligar o salvamento automático. Por padrão, uma nova colônia salva automaticamente a cada 24 horas simuladas. Se já houver uma partida no computador, a abertura começa pausada e o autosave fica desligado até carregar uma partida ou habilitá-lo explicitamente, evitando que o cenário novo sobrescreva o progresso existente. Carregar exige confirmação e deixa a simulação pausada.

Os arquivos ficam em `user://genesis_manual.gcs` e `user://genesis_auto.gcs` (no Windows, normalmente `%APPDATA%/Godot/app_userdata/Genesis Colony/`). Cada slot pode ter uma versão anterior `.bak`. O formato binário versionado preserva tipos Godot como `Vector2i`, IDs inteiros e estado do RNG; não serializa objetos. O cabeçalho, tamanho, SHA-256 e estrutura são verificados antes de reconstruir o mundo. O arquivo temporário é verificado antes de substituir o principal. O hash verifica integridade, não autenticidade. Nenhum servidor ou conta é necessário.

São salvos o tempo (inclusive a fração da hora), terreno e obstáculos, construções, jazidas restantes, estoques, colonos e necessidades, rotas, cargas e reservas de trabalho, gestações, genética e genealogia de vivos e mortos, vegetação, animais, domesticação, ovos, contadores, câmera e registro de eventos. A seleção atual, a fase exata das animações e a velocidade não são recuperadas; a partida volta pausada. O formato é novo na versão 0.5, portanto as versões anteriores não possuem saves compatíveis.

## O primeiro cenário

Cinco colonos adultos, um centro de comando, habitação, painel solar, água, oxigênio e estufa. Extraia minério para aumentar a capacidade habitacional, alimentar a população e construir a colônia. O mapa, a distribuição de jazidas e a aparência dos colonos variam a cada partida.

## Sistemas implementados no código

- Grade de construção 25x25 com bloqueios, terreno procedural plano e rota AStarGrid2D.
- Recursos abstratos, consumo, energia solar e ciclo dia/noite. Máquinas precisam de um colono adulto no posto, exceto painéis solares.
- Escalonador de tarefas (`scripts/labor.gd`): prioriza estoques baixos, distância e preferência profissional; reserva um operador por máquina e até seis camas por habitação. Só produz após chegar ao posto. Água, comida e metal são transportados em lotes ao comando; O2 entra diretamente na rede de suporte vital. Necessidades urgentes interrompem trabalho sem perder a carga; entrega retomada após beber/comer/descansar. Crianças não trabalham.
- População (`scripts/population.gd`): 48 horas de simulação equivalem a um ano biológico; bebês (0–2), crianças (3–11), adolescentes (12–17), adultos (18+) e idosos (65+). Fundadores entre 22 e 36 anos. Crescimento proporcional, morte por velhice (74–92 anos) ou falta de recursos, e registro genealógico persistente. Somente adultos trabalham. Bebês permanecem no local e consomem recursos através de cuidado abstrato; crianças maiores se movimentam autonomamente.
- Vínculos dependem de proximidade, personalidade, necessidades atendidas e afinidade mútua. Casais reprodutivos adultos se formam sem ordens do jogador; parentes diretos, irmãos, tios/sobrinhos e primos de primeiro grau são excluídos. A gravidez dura 36 horas de simulação (nove meses biológicos), aumenta o consumo e reserva capacidade habitacional; o nascimento ocorre mesmo se os recursos caírem após a concepção. Recuperação de 72 horas. Dados dos pais continuam disponíveis mesmo após a morte.
- Genética: altura, metabolismo, resistência física e sociabilidade derivam da média dos pais, com pequenas variações e limites; variante visual herdada de um dos pais. A altura modifica o modelo, metabolismo modifica consumo e resistência modifica dano por escassez. A aparência infantil continua sendo uma versão reduzida dos modelos adultos, não um novo modelo.
- Ecossistema (`scripts/ecology.gd`): duas espécies provisoriamente chamadas Flutuante (herbívoro voador) e Rastejador (predador terrestre), oito e dois adultos iniciais. Até 34 pontos de vegetação com biomassa renovável, consumida por pastagem. As presas fogem somente ao detectar um predador no alcance de percepção; predadores caçam quando famintos, usam a grade AStar para contornar obstáculos e só atacam em contato próximo. Crescimento, fome, saúde, reprodução por proximidade, gestação, intervalo entre nascimentos e velhice. Limite de desempenho de 36 flutuantes e 8 rastejadores (44 indivíduos); não há reposição automática após extinção.
- Domesticação: selecione um flutuante a até 20 unidades do centro de comando e ofereça alimento (2 unidades de comida, intervalo de 8 horas). Três ofertas completam a confiança, desde que a criatura não esteja fugindo. Animais domésticos preferem a base, pastam em plantas próximas e os filhotes herdam condição doméstica da mãe. Fêmeas adultas saudáveis e alimentadas geram ovos não fertilizados; recolha os ovos pelo botão do inspetor para receber comida. Alimentação e coleta são ações abstratas do jogador, não tarefas físicas de colonos. A fauna não ataca humanos nesta versão.
- HUD em português, seleção de colonos, registro de eventos e controle de velocidade.

## Limitações / próxima etapa

Ainda falta validar a execução e o visual no Godot real. O ambiente de autoria não tem o executável do Godot e não consegue baixá-lo. O importador foi executado e a integridade dos arquivos/modelos foi verificada estaticamente. O teste headless ampliado está em `tests/smoke.gd` e precisa ser executado no computador com Godot: `godot --headless --path . --script tests/smoke.gd`. Verifica construção, reserva, chegada, extração, transporte, preempção por sede, produção sem trabalhadores, saldo não negativo e progressão da simulação. O balanceamento, encaixe visual das caixas e animações ainda precisam de teste real. O teste adicional `godot --headless --path . --script tests/population_smoke.gd` cobre afinidade, gestação, herança, parentesco, fases da vida e genealogia após morte. O teste `godot --headless --path . --script tests/ecology_smoke.gd` cobre alimentação, regeneração, gestação, maturidade, confiança, custos, ovos, detecção de predador, fuga, caça, fome e extinção. Os testes aguardam execução real. O teste adicional `godot --headless --path . --script tests/save_smoke.gd` cobre gravação e leitura, relógio, RNG, reconstrução de mapa, carga, gravidez, parentes falecidos, vínculos familiares após carregar, animais, câmera, backup e recusa de arquivo corrompido. Ainda precisa ser executado dentro do Godot. Os interiores são modulares em grade; ainda não há cuidadores físicos para bebês, modelos infantis próprios, trajes espaciais adaptados, construção/demolição avançada, separações ou relacionamentos não reprodutivos completos. A simulação de casais nesta versão é limitada a pares reprodutivos; escala temporal e limites de idade são escolhas provisórias de balanceamento. Os parâmetros da ecologia e nomes das espécies também são provisórios. Os animais não têm cercas, colisões físicas completas ou tarefas de manejo. A percepção por distância não considera linha de visão ou altura dos obstáculos, e criaturas voadoras podem cruzar construções. Não há garantia de estabilidade populacional a longo prazo sem teste real na engine.

## Testes automatizados

A branch `genesis-colony` inclui `.github/workflows/godot-tests.yml`, configurado para executar dezesseis testes headless no Godot 4.3 após pushes nessa branch. O repositório público não contém os pacotes de arte, então o CI testa a lógica usando as formas geométricas de fallback, não a aparência dos modelos reais. A execução e seu resultado devem ser consultados na aba Actions.

## Créditos

- Kenney — Mini Characters 2.0 e Space Kit 2.0 (CC0).
- Quaternius — Ultimate Space Kit (CC0).

Licenças originais acompanham cada pasta de assets. A licença CC0 cobre os assets, não declara licença para o código original do jogo.

## Atualização 0.6 — pesquisa e indústria

- Corrige o identificador reservado `trait` que impedia a compilação de scripts no Godot 4.3.
- Construa um laboratório (18 metal) e selecione uma pesquisa no menu Pesquisa e fabricação. Colonos adultos precisam chegar ao laboratório e ter energia para produzir pontos.
- Engenharia industrial (12 pontos) libera oficina (20 metal). Autorize a fabricação no menu: dois metais são convertidos em um componente, com estoque-alvo de 12 unidades, incluindo cargas em trânsito.
- Suporte vital eficiente (20 pontos) aumenta a produção de oxigênio em 25%. Energia solar avançada (30 pontos) libera uma construção de 25 metal + 4 componentes, com geração de 26 durante o dia e 9 à noite.
- Pausar ou trocar a pesquisa preserva o progresso. O custo em componentes é cobrado no momento da construção.
- Salvamentos agora usam o esquema 2; os arquivos do esquema 1 recebem os novos campos com valores iniciais.
- Testes de integração: `tests/technology_smoke.gd`. O fluxo CI reprova também erros de script presentes no log, mesmo quando o executável termina com código zero.

Os valores de custo e produção são provisórios. A oficina e o solar avançado reutilizam modelos já presentes no pacote.

## 0.7 — Sobrevivência ambiental

- O2 individual em unidades de reserva (6 unidades por traje; consumo de 0,23/h por adulto). A recarga ocorre somente em pontos de acesso de estruturas pressurizadas e transfere O2 do estoque, sem criar recursos. Crianças consomem menos. Bebês permanecem sob cuidados abstratos.
- O2 baixo e alerta de tempestade podem interromper o trabalho e transporte para buscar abrigo, mantendo as cargas. As áreas de acesso de comando, habitação, estufa, laboratório e oficina são a abstração temporária de interiores pressurizados.
- Tempestades previsíveis pela semente e hora a partir do sexto dia completo, alerta de três horas, sete horas de tempestade. Energia solar reduzida a 45%, movimento exterior a 70%, exposição ao frio acumulada. Os valores são de balanceamento provisório.
- Capacete e mochila provisórios em geometria 3D, visíveis durante EVA; não são trajes rigados. Interiores caminháveis ainda não existem.
- Salvamento versão 3 migra versões 1 e 2, preserva reservas e exposição.
- Mineração seleciona a jazida mais próxima com desempate determinístico, corrigindo a provável causa do teste Ore conservation em mapas aleatórios.
- Novo teste: `godot --headless --path . --script tests/environment_smoke.gd`. CI da versão 0.6 compilou, quatro testes passaram e o teste geral falhou em Ore conservation. A validação da versão 0.7 depende da execução do Godot.

## 0.8 — Interiores modulares

- Centro de comando, habitação, estufa, laboratório e oficina agora são células internas caminháveis. O botão **Mostrar interiores** alterna a visualização em corte (piso, paredes, portas deslizantes e mobiliário provisório) com os modelos externos originais. As tarefas nesses módulos terminam dentro deles; máquinas externas mantêm acesso lateral.
- Corredor (6 metal): construa junto a um módulo habitável ou outro corredor. Conecta células adjacentes em uma passagem contínua. Adicionado o modelo CC0 `corridor_cross.glb` do Space Kit da Kenney.
- A grade humana permite atravessar interiores; a grade dos animais continua bloqueando estruturas para predadores terrestres. Herbívoros voadores continuam podendo sobrevoar a base. As portas são visuais/automáticas; não há ciclo temporizado de eclusa nem simulação de descompressão por sala.
- Oxigênio e abrigo agora dependem de estar dentro do módulo, não simplesmente ao lado da construção. Bebês continuam sob cuidado abstrato, mas nascem no módulo habitacional mais próximo. Crianças brincam preferencialmente na habitação. A reserva de oxigênio permanece compartilhada; mobiliário e ocupação individual de camas são aproximados.
- Salvamentos versão 4 migram versões 1–3, convertendo destinos externos antigos em destinos internos quando aplicável. A navegação e os elementos visuais são reconstruídos a partir das construções salvas.
- Teste `godot --headless --path . --script tests/habitat_smoke.gd`: valida construção, custo, caminhos humanos e animais, oxigênio, migração e restauração. Todos os seis testes da versão 0.7 passaram no GitHub Actions (run 48981545672). Os sete testes da versão 0.8 passaram no GitHub Actions (run 48981921096). A aparência com os assets reais ainda requer validação gráfica.

## 0.9 — Automação robótica

A Engenharia industrial libera uma estação robótica (22 metal), com capacidade global de dois robôs por estação e um posto de recarga por estação. Selecione a estação para montar um robô por 12 metal e 4 componentes, quando houver energia. A montagem é imediata nesta versão. O modelo animado `character-robot.glb` já pertence ao pacote Kenney Mini Characters.

- Os robôs operam mineradoras, extratores de água, geradores de oxigênio e oficinas; não fazem pesquisa nem entram na genealogia. Compartilham as reservas de máquinas, rotas e entregas com os humanos.
- Bateria de 0–100, consumo durante deslocamento e operação, retorno preventivo e desgaste de 0,65 ponto por hora de operação energizada. A recarga utiliza a eficiência da rede; a estação adiciona 3 unidades de demanda. A manutenção consome 2 metal e recupera até 25 pontos de integridade.
- Selecione um robô para consultar estado, bateria, integridade, carga e prioridade. Uma bateria auxiliar (1 componente) recupera unidades sem carga, sem teleportá-las. Não há ataque de fauna a robôs nesta versão.
- Salvamento no formato 5 com migração dos formatos 1–4; as unidades robóticas mantêm ID, carga, bateria, desgaste e rota. O teste `tests/robots_smoke.gd` verifica custos, reservas, entrega, recarga e persistência. O GitHub Actions executa os oito testes.
- Valores são provisórios; recarga, montagem e resgate são abstrações, não animações de encaixe ou transporte físico de baterias. A estação reutiliza um modelo de máquina existente.

## 0.10 — Medicina da colônia

- Hospital pressurizado (24 metal), três vagas de atendimento e um operador adulto.
- Colonos procuram atendimento por saúde baixa, ferimentos, síndrome fictícia de exaustão ou consulta pré-natal pendente. A IA prioriza alimento, água e segurança ambiental; cargas são preservadas.
- Um atendimento presencial com energia consome um kit médico e melhora saúde, doença e ferimentos. Médico prepara kits localmente com comida e água (receita abstrata provisória). Estoque inicial: 4 kits.
- Medicina como prioridade profissional. Inspeção mostra doença, ferimentos, pré-natal e vagas. Crianças que já caminham recebem atendimento; cuidado de bebês continua abstrato.
- Salvamento versão 6 preserva estado clínico; migração de versões 1–5.
- Corrigida a inicialização do caminho dos robôs recém-criados (erro de execução observado no CI da 0.9).
- Teste adicional: `godot --headless --path . --script tests/medicine_smoke.gd`.

O hospital reutiliza o modelo de estufa, com interior provisório. Doenças não são contagiosas; consultas não simulam procedimentos reais nem garantem parto seguro. O balanceamento e a aparência precisam de teste.


## 0.11 — Comércio espacial

- Construa uma plataforma de pouso (20 metal, 1 demanda de energia). O primeiro mercador pode chegar a partir da hora 24; fica 12 horas, depois retorna em 48 horas. Tempestade ou ausência de acesso adiam o pouso. A nave usa o modelo CC0 de carga da Kenney, pousado no novo modelo de plataforma.
- Abra **Comércio espacial**. Créditos iniciais: 120. Compre ou venda lotes de 5 metal/comida/água/oxigênio ou de 1 componente/kit médico. Preços variam por visita e a nave tem estoque e demanda finitos. As transações são locais e não exigem conexão.
- Recrute adultos por 35 créditos cada, se houver vaga (incluindo gestações) e reservas de 30 unidades de comida, água e oxigênio. Novos colonos são integrados à genealogia como fundadores, não como nascimentos.
- Salvamento v7 guarda créditos, cotações, estoque mercante, passageiros, horários e plataforma; a migração de v6 preserva as condições médicas e inicializa apenas o comércio.
- Os nove testes da versão 0.10 passaram no GitHub Actions (run 48983731487). O novo teste `trade_smoke.gd` verifica os limites da negociação, recrutamento, recuperação de partidas e partida da nave. A nave aparece/desaparece sem animação de pouso; transferência de recursos é instantânea, e os valores são provisórios.


## 0.12 — Sociedade, profissões e educação

- O novo painel **Sociedade e habilidades** mostra temperamento, humor, aptidão, educação, níveis de experiência e vínculos de amizade/rivalidade. Esses vínculos não substituem a afinidade amorosa do sistema de população.
- O humor reage à saúde, às necessidades, ao convívio próximo e à exposição ambiental. Colonos muito desanimados podem procurar lazer no comando se os estoques vitais estiverem seguros; essa mecânica não representa diagnóstico médico.
- O trabalho efetivo concede experiência em oito áreas (agricultura, água, oxigênio, mineração, pesquisa, indústria, medicina e educação). Cada 12 XP libera um nível, até nível 5. Produção de recursos/pesquisa pode receber +5% por nível, e aptidões aceleram o ganho de XP em 25%. Robôs mantêm o comportamento anterior.
- A escola custa 18 metais, consome 2 unidades de energia e aceita quatro alunos de 6 a 17 anos. Aulas entre 07:00 e 18:00 exigem um professor adulto e alunos presentes; a prioridade Educação pode ser escolhida pelo jogador. Estudo aumenta a educação e treina a aptidão da criança; não conta como trabalho produtivo infantil.
- O formato de partida passa para 8. A migração dos formatos anteriores inicializa os atributos sociais sem alterar créditos, mercado ou condições médicas já existentes na versão 7.
- Os dez testes da versão 0.11 passaram no GitHub Actions (run 48985088938). O novo `tests/society_smoke.gd` cobre experiência, amizade/rivalidade, capacidade escolar, ensino presencial, lazer e migração de salvamentos. A execução da versão 0.12 e a aparência dos modelos continuam pendentes. Valores provisórios para balanceamento; a escola reutiliza o hangar e mobiliário geométrico. Conflitos são sociais e não incluem agressão física.

## 0.13 — Segurança e defesa

- Predadores famintos (fome abaixo de 35% e sem herbívoros visíveis) podem perseguir colonos expostos e causar ferimentos. A defesa ocorre em passos horários; interiores protegem civis. Evacuação para o módulo acessível mais próximo preserva a carga.
- Engenharia industrial desbloqueia posto de guarda (16 metal; 1 energia) e torre (24 metal + 3 componentes; 2 energia). Selecione prioridade Defesa em um adulto. O guarda recebe equipamento ao trabalhar (3 metal + 1 componente), treina até 60 XP, e cada disparo abstrato consome 1 metal. A torre usa o modelo CC0 turret_single da Kenney e atua com eficiência energética de pelo menos 50%. Nenhuma unidade ataca herbívoros.
- O equipamento não tem ainda animação própria; alcance e consumo são abstrações de jogo, sem simulação de projéteis, obstáculos balísticos ou patrulhas. Não há equipamento para crianças ou robôs.
- Salvamento v9 preserva equipamentos e treino, migrando v8 sem reiniciar humor, amizades ou habilidades. A suíte agora inclui defense_smoke; a versão 0.12 teve sucesso no GitHub Actions (run 48987507312).


## 0.14 — Exploração regional

Os doze testes da 0.13 passaram no GitHub Actions (run 48988173777).

- Pesquise Engenharia industrial e construa Controle de rover (22 metal; 3 energia).
- No painel Exploração planetária, monte um rover remoto (12 metal + 3 componentes).
- Selecione Mapear em uma das três regiões. Mapeamento e transporte custam 2 metal; instalar um posto custa 16 metal + 2 componentes.
- Um operador adulto deve estar presente no controle; prioridade de exploração disponível. A missão pausa sem energia, sem operador ou durante alerta/tempestade.
- Planície basáltica: 6h de trabalho; 140 metal e 20 água. Vale glacial: 10h, 40 metal e 160 água. Cânion cristalino: 14h, 220 metal e 10 água. Postos exigem 4h adicionais. Carga por viagem: até 20 unidades, metal primeiro.
- O rover entrega a carga apenas ao completar a viagem; as reservas remotas diminuem na mesma quantidade. Uma missão por vez.
- Salvamento formato 10: rover, regiões, postos, missão, progresso e contadores; migração preserva equipamento e experiência dos guardas da 0.13.
- Limite deliberado: regiões remotas são dados de simulação, não cenas 3D adicionais. Não há controle manual do veículo, animação de viagem, danos ao rover ou segunda base habitável. Temperaturas regionais são descritivas nesta etapa.
- Teste adicional: `godot --headless --path . --script tests/exploration_smoke.gd`. A suíte passa a ter 13 testes; execução desta versão ainda pendente.

## 0.15 — Regiões 3D e transporte seletivo

Os treze testes da 0.14 passaram (GitHub Actions 48989325989). Após mapear uma região, clique em **Ver 3D**. As três cenas têm terreno e decoração distintos, gerados deterministicamente sem consumir o RNG da colônia. WASD, Q/E e zoom funcionam normalmente. Esc ou Voltar à colônia retorna à câmera original. A colônia continua simulando em segundo plano. O posto remoto aparece após a instalação; os marcadores representam até 20 recursos e desaparecem conforme a reserva diminui. O rover acompanha visualmente o progresso da missão, sem física ou navegação regional. No mapa e na cena, priorize metal ou água; a carga restante pode ser preenchida com o outro recurso. Salvamento formato 11 preserva o progresso da exploração anterior e a câmera da colônia, mesmo quando se salva observando uma região. O carregamento retorna à colônia. Não há ainda colonos residentes, construção livre nem ecossistemas próprios nas regiões. Novo teste `region_view_smoke.gd`; 14 testes previstos, execução pendente.

## 0.16 — Colônias secundárias habitáveis

No mapa regional, instale um posto e use o botão **Colônia** (também disponível na vista 3D). Envie suprimentos pelo rover: 8 metal, 4 comida, 4 água e 4 O2, mais 2 metal de viagem. O custo sai no lançamento; a carga chega ao final da missão. Construa módulos com o metal **local**: habitação (8, duas vagas, máximo 3), estufa (10) e suporte vital (10). Transfira adultos saudáveis sem parceiro, gravidez ou carga, deixando pelo menos um adulto na base principal. A transferência/retorno é instantânea e custa 2 metal na base principal; requer rover disponível, tempo estável e energia. O retorno precisa de vaga na base principal.

Moradores regionais são os mesmos colonos, com ID e genealogia preservados, separados do escalonador principal. Necessidades, envelhecimento, saúde e produção regional são calculados por hora; o suporte vital usa água da reserva finita, e a estufa consome água local. Cada instalação produtiva exige um trabalhador apto; até dois postos de trabalho distintos. Os módulos e avatares são exibidos na vista 3D; não há navegação individual, reprodução, medicina ativa, ciclo energético ou fauna regional nesta etapa. Suprimentos podem faltar e moradores podem morrer. Valores provisórios. O salvamento de esquema 12 mantém estoques, moradores e expedições; esquema 11 migra para regiões inicialmente vazias. Teste `settlement_smoke.gd` incluído. Os 14 testes da versão 0.15 passaram no GitHub Actions; a 0.16 requer nova execução.

## 0.17 — Autonomia regional

Os 15 testes da versão 0.16 passaram (GitHub Actions 48991635916). Residentes podem formar casais e ter filhos na própria região, com a mesma genealogia, genética, gestação e envelhecimento da base principal. Cada gravidez reserva uma vaga; exige 12 unidades locais de cada recurso vital. Bebês consomem exclusivamente os estoques locais; menores nunca trabalham. Transferências individuais não separam parceiros ou responsáveis de filhos menores que vivem juntos.

Nova mineradora regional (10 metal local) usa um trabalhador adulto e extrai uma unidade de metal por hora da mesma reserva finita das missões de carga. Prioridade de trabalho: suporte vital, estufa, mineração. O painel regional permite ativar abastecimento automático por posto habitado; o rover compartilhado prioriza a menor proporção de reservas vitais em relação à meta (8 ou 4 por morador, o maior). Mantém 30 unidades de cada recurso no estoque principal após debitar a carga e o custo da viagem. Não há prioridade sobre missão em curso. O painel exibe os estoques de todas as bases.

Salvamento de esquema 13 migra o esquema 12 preservando moradores, estoques e missões. A simulação regional permanece agregada por hora; sem navegação individual, escola/hospital locais, viagens de famílias ou novos ecossistemas. Custos e taxas provisórios. Teste regional_autonomy_smoke incluído; execução da versão 0.17 ainda pendente.

## 0.18 — Correções de interface e início de partida

A versão 0.17 passou nos 16 testes do GitHub Actions. A captura do usuário mostrou a interface cortada na janela de 924×578. A barra de recursos agora tem linha própria, a lateral tem três abas roláveis e o menu de construção mostra apenas uma categoria de até seis botões por vez. O registro pode ser aberto/fechado; Centralizar retorna a câmera à base. Esc cancela a construção. Botões indisponíveis informam a causa e o cursor mostra a razão de posicionamento inválido.

Se houver menos de 18 metais, nenhuma mineradora acessível com minério e nenhum transporte suficiente em curso, um adulto pode coletar 2 metais por hora manualmente de uma jazida, sem energia. A entrega continua física, e necessidades vitais e riscos interrompem a tarefa. Não há criação de metal gratuito. Salvamento de esquema 14 migra o esquema 13. Teste interface_smoke verifica agrupamento e conservação de minério. Aparência gráfica ainda requer teste no editor.

## 0.19 — Direção artística e trajes EVA

- Dois trajes espaciais completos derivados dos astronautas multipartes do Kenney Space Kit. `build_eva.py` adapta as seis partes ao esqueleto Kenney Mini Characters, mantendo 32 animações. Os originais permanecem intactos.
- Troca automática entre roupa civil e EVA, sem alterar a identidade nem os dados biológicos. Capacete com visor, braços, pernas e mochila integrados à malha animada. Regionalmente, os avatares externos usam EVA.
- 13 aparências civis, com variantes válidas por sexo. Os saves anteriores são aceitos pelo esquema 15; a versão 0.18 não deve carregar saves novos.
- Edifícios com modelos distintos, nomes flutuantes, interiores com cores e mobiliário por função. Exteriores visíveis inicialmente; marque Mostrar interiores na aba Gestão para alternar.
- Superfície contínua com cores interpoladas, sem quadrados separados; mais variedade de pedras, crateras e plantas decorativas. O chão navegável continua plano para preservar as rotas e as partidas.
- Teste visual headless verifica alternância dos modelos, reutilização e compatibilidade; não substitui a inspeção gráfica no jogo com os assets importados.

## 0.20 — Atividade visível e animações profissionais

Os 18 testes da versão 0.19 passaram (GitHub Actions 48995886014).

- As máquinas recebem indicadores físicos de estado: verde quando há operador presente, cinza quando aguardam operador e âmbar sem energia. Painéis solares refletem a geração disponível. Efeitos animados diferenciados para mineração, indústria, fluidos, cultivo e consoles aparecem enquanto há atividade no posto. Tempestades exibem poeira deslocada pelo vento. Os indicadores informam presença operacional, não garantem produção por hora (por exemplo, uma máquina pode estar sem insumos).
- A opção **Indicadores de atividade** na aba Gestão desliga esses elementos. Eles respeitam a pausa, a troca de região e a reconstrução do mapa ao carregar.
- Animações diferenciadas para mineração manual e mecanizada, coleta, pesquisa, medicina, educação, recarga robótica e evacuação. A troca entre roupa civil e EVA usa os mesmos nomes de animação.
- Nenhuma mudança na economia, nas rotas, na genética ou no formato de salvamento.
- Teste activity_smoke cobre estados, duplicação, alternância, animação e reconstrução sem modificar a simulação. Testes da 0.20 e validação visual ainda pendentes. Ferramentas de mão com encaixe no esqueleto, animações exclusivas e efeitos atmosféricos mais complexos ficam para outra etapa.

## 0.21 — Ferramentas e iluminação

- Ferramentas low-poly procedurais distintas para mineração, cultivo, manutenção, pesquisa e medicina. As malhas são presas ao braço direito animado por BoneAttachment3D; offsets específicos do corpo civil e EVA. O encaixe precisa de validação visual com os GLB reais.
- Lâmpadas nas construções, acesas à noite e em tempestades quando há energia; até oito luzes dinâmicas próximas da câmera, sem sombras extras.
- Mecanismos auxiliares animados em mineradoras, extratores, geradores, oficinas e controle de rover, vinculados ao estado operacional existente. Não modificam os modelos importados.
- O controle de efeitos visuais também desativa ferramentas, luzes e mecanismos. Não há alteração da economia, navegação, RNG ou esquema de salvamento.
- Novo teste detail_visual_smoke: encaixe em esqueleto sintético, troca EVA, atividade, iluminação, ausência de efeitos no estado salvo e limpeza após recarregar. Os 19 testes da 0.20 passaram no GitHub Actions (48996241610); a 0.21 necessita validação de execução e gráfica.


## 0.22 — Relevo planetário

- Nova malha de terreno determinística, gerada pela semente e com alturas reais: planalto de pouso, colinas, bacia de impacto com borda elevada e montanhas distantes. A malha e a interpolação triangular são compartilhadas por colonos, robôs, fauna e seleção com o mouse. A poeira também acompanha a superfície.
- Construções novas exigem uma superfície aproximadamente nivelada; módulos contíguos não podem ter desnível acima de 0,12 m. O planalto central permanece plano e contém todos os edifícios iniciais e a jazida garantida. Não há terraplanagem nem rampas ainda.
- Vegetação decorativa distribuída em agrupamentos de ruído, dois modelos de jazida cristalina e coloração de acordo com elevação. As reservas, custos e regras econômicas não mudaram.
- Formato de save 16: novas partidas têm relevo completo. Partidas anteriores preservam sua área jogável plana, com montanhas somente ao redor, evitando alterar posições, caminhos e módulos construídos. Não é necessário reiniciar para carregar uma partida antiga; para experimentar o relevo completo, inicie uma nova.
- O terreno continua sendo uma grade lógica para navegação (não uma simulação física de inclinação). A velocidade horizontal e consumo de bateria são preservados. As regiões secundárias ainda usam o terreno anterior.
- Teste `terrain_smoke.gd`: determinismo, planalto, bacia e elevação, restrições de construção, seleção, locomoção, conservação de RNG e migração.

## 0.23 — Terraplanagem e caminhos

No menu de construção, escolha **Terreno e caminhos**. O nivelamento custa 4 metais e coloca os nove pontos do terreno de uma célula no nível zero do planalto. O terreno real e a seleção do mouse passam a usar a nova altura. Células com objetos, atores ou caminhos na área de influência são protegidas; não há demolição automática. O caminho custa 2 metais, segue o relevo e continua transitável. Segmentos entre duas células pavimentadas aumentam em 30% a velocidade horizontal de humanos e robôs; a bateria dos robôs continua sendo debitada por distância. Remover um caminho é gratuito e não devolve metal. Edifícios não podem sobrepor caminhos. A seleção de rotas continua usando a navegação existente (ainda não otimiza pelo tempo de viagem). As operações são instantâneas, sem equipe de obra; rampas, pontes e veículos dirigíveis ainda não estão implementados.

Salvamento versão 17: armazena as células niveladas e pavimentadas, reconstruindo o relevo a partir da semente antes de restaurar objetos e atores. Salvamentos anteriores recebem conjuntos vazios. `tests/landworks_smoke.gd` cobre custos, proteção de células, movimento, reconstrução e migração.

### 0.24 — Logística terrestre

- Garagem com um rover incluso: 28 metais e 3 componentes, após Engenharia industrial.
- Mineradores adultos podem reservar um rover próximo (até duas células de caminhada), embarcar no local e dirigir até o acesso externo da mineradora ou do centro de comando.
- A velocidade do rover é 1,65 vezes a velocidade a pé; a pavimentação continua dando bônus entre células pavimentadas. As rotas humanas, robóticas e veiculares atribuem peso menor às células pavimentadas.
- Com o rover, o minerador coleta por até quatro horas (normalmente duas), reduzindo viagens; transporta apenas o minério efetivamente extraído, sem criação ou duplicação de recursos. Veículos não entram nos módulos; necessidades vitais e alertas interrompem a tarefa e liberam o veículo no local.
- Salvamento 18 registra as garagens, as vagas de estacionamento e as reservas de condutor. Salvamentos anteriores começam sem frota.
- Limitações: rover de mineração de uma célula, sem física, combustível, manutenção, assentos animados ou limite físico de carga. A entrega no centro de comando é feita pelo acesso externo. O estacionamento usa a célula mais próxima ao interromper uma viagem.
- Teste: `ground_transport_smoke.gd` (embarque, reserva, rota, conservação de carga e restauração).

## 0.25 - Obras progressivas

Na interface, selecionar uma construção e clicar no mapa cria uma obra, não um edifício instantâneo. O metal e os componentes são reservados na encomenda. Um adulto busca materiais no centro de comando e leva lotes de até 12 unidades (metal e componentes combinados) até o local. Após a entrega, monta a estrutura durante 2 a 6 horas simuladas, conforme seu custo. Há um construtor ativo por vez; necessidades, tratamento e abrigo podem interromper o trabalho. O edifício não produz nem abriga até a conclusão. Clique na obra na aba Seleção para ver o progresso ou cancelá-la com reembolso integral. O estado da obra e a tarefa são salvos (schema 19, migração do 18). A API de construção imediata continua para inicialização, restauração e testes anteriores. Terraplanagem e pavimentação permanecem instantâneas. O transporte dos lotes é representado pela rota e animação do trabalhador; não há estoque de carga separado nem equipe múltipla nesta versão.
## 0.26 - Equipes e prioridades de obra

A equipe de construção cresce com a população adulta da base principal: um trabalhador para 1–5 adultos, dois para 6–8, três para 9–11 e quatro a partir de 12. Até dois trabalham em uma mesma obra; a montagem acumula uma hora de trabalho por construtor que chega ao local. Em **Seleção**, escolha uma obra e defina prioridade Baixa, Normal ou Alta. Novas tarefas dão preferência a maior prioridade, depois menor distância e coordenadas estáveis. Tarefas já em curso não são interrompidas pela troca de prioridade. Reservas de lote são inferidas das tarefas ativas, sem duplicar materiais; ao interromper uma viagem, a reserva volta ao conjunto disponível. A caixa de transporte é exibida somente após a coleta e durante a entrega, e reconstruída ao carregar o save. A conclusão ou cancelamento libera todos os trabalhadores da obra. O limite da equipe é aplicado na atribuição de novas tarefas, sem interromper trabalhadores se a população diminuir. Schema 20: ordens anteriores recebem prioridade Normal. O teste `construction_team_smoke.gd` cobre equipe, seleção de prioridade, reservas concorrentes, interrupção, caixa, restauração, progresso conjunto e conservação dos recursos. As obras ainda usam lotes abstratos de materiais reservados e não possuem depósitos independentes; não há colisão entre trabalhadores na mesma célula de acesso.
