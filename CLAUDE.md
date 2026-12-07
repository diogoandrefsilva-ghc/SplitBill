# SplitBill — guia para o assistente

App pessoal de divisão de contas ("dia de jogo").
**Sem build, sem npm, sem dependências.** É servida estática no GitHub Pages e usa **Supabase (REST)** como backend. PWA (funciona offline / instalável).

## Ficheiros — edita só o que for preciso
- `index.html` — só markup + referências (`<link>`/`<script>`) e o ecrã de splash. ~850 linhas. É aqui que vês os **ids** dos elementos.
- `app.js` — **toda a lógica** (~3700 linhas). É aqui que está quase tudo.
- `style.css` — **todo o CSS** (~1400 linhas). Cores, tamanhos, espaçamento, layout.
- `sw.js` — service worker (cache offline).
- `teclado.js` — põe o que é fixo onde se vê no iPhone: as folhas por cima do teclado e tudo no sítio quando o iOS 26 deixa o ecrã desviado. Não depende da app (é o mesmo ficheiro que se leva para as outras); as regras que o usam estão no fim do `style.css` (secção "O ecrã que se vê"). Ver a secção com o mesmo nome aqui em baixo.
- `db/` — migrações SQL para correr à mão no SQL Editor do Supabase. São idempotentes e a app é tolerante à falta delas (degrada, não rebenta). A do calendário (`jogo-id.sql`) tem uma irmã no outro repo: `Goals/db/jogos-leitura-partilhada.sql`.
- `logos-competicoes/` — os 5 PNG dos símbolos das competições, cópia dos do
  Goals. Estão cá (e não a apontar para o outro site) para o cartão dos
  Próximos Jogos funcionar offline, como o resto da PWA.
- `logos-equipas/` — escudos de adversários que faltam no `logos.json` do
  AppDataJSON (ver `LOGOS_ADV_LOCAIS` no `app.js`).
- Não mexer: `manifest.json`.

## Como NÃO gastar tokens à toa (importante)
- **Não leias o `app.js` inteiro.** Está dividido em secções com comentários `/* ── título ── */`. Para achar algo, faz `grep` pelo título e lê só esse troço. Secções:
  Custom confirm modal · **Pagador & Contas (dívidas)** · Page switching · FAB · **Core: cálculo de saldos** (dívidas + pagamentos) · Render · **Ecrã do evento** (quadrantes, folhas, o + em dois passos) · Payment form · Edit Ordem inline · **Importar Fatura** (foto/PDF → Gemini → conferência artigo a artigo) · **Calendário do Sporting** (ler `goals.jogos`, guardar o mínimo cá) · **Jogo aberto & presenças** (abrir o jogo, vou/não vou, hora do Sá, saída de Alcochete e mesa) · **Rodadas oferecidas** (consulta por pessoa) · Configs · **Supabase** (+ Sessão/refresh do token, Permissões, **Arranque sem rede**, **Refresco** do evento no ecrã, Agregação global, IDs únicos, Equivalências amigo↔conta)
- `fatura-restaurante.ts` — Edge Function (Deno) que lê a fatura com o Gemini. **Não corre no site**: vive no Supabase, faz-se deploy à parte (`supabase functions deploy fatura-restaurante`). É irmã da `fatura-ocr` da FestasBV — mesmo projeto Supabase, schema e prompt diferentes.
- `push-notificar.ts` — a outra Edge Function, a das notificações Web Push. Também **não corre no site** (`supabase functions deploy push-notificar`): se mexeres nos `tipo` daqui, o texto novo só aparece depois desse deploy. O corpo da notificação é escolhido **lá**, nunca vem livre do cliente — só nomes, valores, as horas (a que cada um pode sair, a da mesa e a de cada carro, validadas `HH:MM` dos dois lados) e o nº de pessoas da mesa (validado inteiro 1–99 dos dois lados, opcional) são interpolados. **`tipo` novo = a app pergunta antes** (`_pushConhece`, um pedido `{tipo:'tipos'}` sem destinatários): a versão desta função anterior à saída de Alcochete mandava um tipo que não conhecesse para o texto da **dívida** — um aviso novo, chegado antes do deploy, aparecia ao grupo todo como "ficaste a dever €0.00". Agora um tipo desconhecido leva 400, e só a versão nova responde à pergunta com a lista; sem a lista, a app fica sem esse aviso em vez de o dar errado.
- **Fatura guardada:** o detalhe lido fica em `estado.fatura` e persiste na coluna `eventos.fatura` (jsonb, `db/fatura-detalhe.sql`). A correspondência linha-da-fatura ↔ artigo do menu **não** se guarda — é recalculada a cada render (`faturaConferir()`), de propósito: se o menu do evento mudar, a conferência acompanha. Sem a migração, `FATURA_COL=false` e a fatura fica só no localStorage.
- **Equivalência de nomes sugerida** (`_frSugestoesEquiv`): quando o talão escreve
  um nome que não se parece com nada ("Lacrau Moscat" para o que na app é "Villa
  Platanus Branco"), o emparelhamento por nome falha e a conferência parte o
  artigo em duas linhas — um `extra` e uma `falta`. A pista que sobra é a
  **quantidade**: X un a mais de um lado e X a menos do outro. A app **propõe** o
  par e quem lê o talão é que aprova; aprovar escreve o mesmo
  `estado.fatura.overrides` que o `<select>` de reatribuição já escrevia, e o
  "não é" fica em `estado.fatura.semEquiv` (mesmo jsonb, **sem migração**), preso
  a esta leitura. O emparelhamento é **ganancioso e por rondas**: de cada vez sai
  o par com melhor semelhança de nome entre os que a quantidade permite, e só se
  nenhum outro candidato disputar esse extra ou essa falta com a mesma pontuação
  — é isso que resolve primeiro os nomes truncados pelo talão ("Lagartos Grel") e
  deixa o que não se parece com nada sozinho e já proponível. Tudo empatado a
  disputar os mesmos lados = não se propõe nada, e faz-se à mão no `<select>` da
  linha, que agora também aparece nas linhas `extra` sem par (antes só havia
  select quando já existia um emparelhamento para desfazer).
- **Convocados e menu do evento:** persistem nas colunas `eventos.amigos` / `eventos.menu` (jsonb, `db/convocados-menu.sql`). `ev.amigos` é a lista de **candidatos** (quem foi convocado); quem **consumiu** está em `ordem_amigos`/`oferta_para` — não confundir (`presentesNoEvento()` usa o segundo). Ao carregar da BD faz-se a união das duas (`convocadosDoEvento()`), para os eventos anteriores à migração não ficarem vazios. Sem a migração, `AMIGOS_COL`/`MENU_COL=false` e ficam só no localStorage.
- Excepção conhecida: o **ecrã inicial** (hub) tem o CSS todo num
  `<style id="sbi-css">` dentro do `index.html`, junto do `renderInicio` que o
  desenha — é o único bloco que não vive no `style.css`.
- Mudança **só visual** → `style.css`. Mudança de **lógica/dados** → `app.js`. Para localizar um botão/campo: procura o `id` no `index.html` e salta para o handler no `app.js`.
- Faz **edições cirúrgicas** (diffs pequenos). **Nunca reescrevas o ficheiro inteiro.**

## Calendário: quem manda é o Goals; aqui só se lê (`goals.jogos`)
Esta app **já não pergunta o calendário à IA**. Quem chama a Edge Function
`calendario-sporting`, quem confere sugestão a sugestão e quem grava é a app
**Goals** — o resultado fica em `goals.jogos`, no MESMO projeto Supabase, e é
de lá que esta app lê. **Não há botão de sincronizar no SplitBill.**
- **Porquê:** durante algum tempo as duas apps perguntaram o mesmo à mesma
  função e guardaram a resposta cada uma para seu lado. Bastava sincronizar só
  uma para as listas ficarem diferentes — a mesma pergunta, duas respostas, e
  nenhuma obviamente a certa. Um calendário, um dono.
- **O que fica deste lado:** um **evento** por jogo em Alvalade
  (`splitbill.eventos`), porque é nele que vivem as coisas que só existem aqui —
  convocados, menu, tesoureiro, quem vai ao jogo, quem vai ao Sá, ordens e
  fatura. Da ficha do jogo (hora, competição, jornada, adversário, estádio) não
  se guarda cópia: lê-se a cada render.
- Secção **`CALENDÁRIO DO SPORTING`** no `app.js`, em três blocos:
  helpers de nome/data · **LER `goals.jogos`** · **GUARDAR O MÍNIMO CÁ**.

### Ler (`carregarCalendarioGoals`, `fichaJogoEvento`)
- `GET /rest/v1/jogos` com `Accept-Profile: goals` (é o header que aponta para o
  outro schema, nunca o URL), `por_definir=is.false` e `data>=hoje-45d`. **Só
  SELECT** — escrever em `goals.jogos` é do admin do Goals.
- **Migração:** `Goals/db/jogos-leitura-partilhada.sql` (o schema `goals` tem a
  fonte de verdade nesse repo) — policy de SELECT para qualquer conta
  autenticada. Sem ela só quem está em `goals.allowed_users` veria a ficha.
  `goals.jogos` não tem colunas de dinheiro e já era legível pelo role `anon`
  (acesso de convidado do Goals), por isso não abre nada de novo.
- **TOLERANTE:** sem a migração, sem rede ou com o calendário por sincronizar,
  `GOALS_JOGOS` fica vazio e `fichaJogoEvento()` tira o adversário e a
  competição da **descrição do evento** ("Sporting vs Adversário [(Competição)]",
  `_calDescricao`). Perde-se a hora e o escudo, mais nada.
- **Escudos dos adversários:** o mesmo `logos.json` do repo público AppDataJSON
  que o Goals já lê. Não passa pelo Supabase e não é dado de utilizador. Os que
  lá faltam (o União da Serra) estão cá em `logos-equipas/`, no mapa
  `LOGOS_ADV_LOCAIS` (chave normalizada por `_gjNormNome`) — só entram quando o
  `logos.json` não tem o clube.
- As duas leituras arrancam **sem `await`**: não podem atrasar a app, e
  re-renderizam o ecrã inicial quando chegam.

### Guardar o mínimo (`sincronizarJogosDoGoals`, `db/jogo-id.sql`)
- **`eventos.jogo_id`** é a ligação evento ↔ jogo. Exacta, e por isso sobrevive
  a remarcações e a mudanças de nome dos dois lados. O emparelhamento por
  nome+data (`_calPontuarEv`: mesmo dia decide sozinho; fora disso a descrição
  tem de nomear o adversário e a data andar a ≤21 dias) **só** serve os eventos
  SEM ligação — os criados à mão e os anteriores à migração.
- Corre **sozinha** na carga e no sincronizar, **só para o admin** (é quem tem
  INSERT/UPDATE em `eventos`). **Sem confirmação linha a linha**, ao contrário
  da sincronização por IA que substituiu — e de propósito: o que aqui chega já
  foi confirmado à mão do lado do Goals; repetir era pedir a mesma decisão duas
  vezes. **Idempotente** (a chave é o `jogo_id`), com um índice único parcial na
  BD como última rede contra duas sessões a arrancar ao mesmo tempo.
- **O que NUNCA faz:** criar eventos de jogos que já passaram; tocar num jogo já
  aberto ou já fechado (a data desses é o que aconteceu); adoptar um evento que
  não esteja em agenda; **apagar** seja o que for — um jogo que desapareça do
  Goals deixa cá o evento, que o admin apaga à mão, porque apagá-lo levava com
  ele as presenças e o consumo.
- Os eventos criados nascem sem tesoureiro; convocados e menu vêm dos de sempre,
  calculados **uma vez** antes do ciclo (ver comentário em
  `sincronizarJogosDoGoals`).
- **Nome do evento: `Sporting vs Adversário`** (`_calDescricao`), o mesmo formato
  dos criados à mão desde sempre. Já esteve com traço e o resultado foi a lista
  com dois formatos ao mesmo tempo — se mexeres no separador, mexe nos eventos
  que já lá estão.
- Só diz alguma coisa ao utilizador quando **fez** alguma coisa
  (`_jogoSincResumo`): avisar "0 novidades" a cada arranque era só ruído. O
  detalhe vai sempre para a consola.

## Jogos futuros no ecrã: o calendário da época não pode encher a lista
Com o calendário criado de uma vez, "eventos em aberto" passou a incluir meia
época de jogos por acontecer. Por isso:
- **Ecrã inicial** (`renderInicio`, no `index.html`): "Em aberto" só leva os
  jogos **abertos** (ver secção seguinte). Os que estão por abrir vivem em
  **"Próximos Jogos em Alvalade"** (`proximosAlvalade()`), no **fim do ecrã, a
  seguir ao Consumo** — é agenda, não é trabalho por fazer, e não deve empurrar
  para baixo o que precisa de atenção hoje. (Esteve uns dias no topo e voltou,
  a pedido, depois de a linha "Sem evento" e as Rodadas irem para o Histórico.)
  `FUTUROS_A_MOSTRAR` (2) à vista, o
  resto atrás de "mais N jogos". A secção aparece **sempre**, mesmo sem jogos: é
  lá que há onde dizer que não há nenhum. Os jogos entram aqui **sozinhos**, a
  partir do calendário do Goals — esta app já não tem botão de sincronizar.
  O **desenho do cartão** (`cardFuturo`, classe `.sbj` por cima do `.sbi-fut`) é
  o da lista de jogos do Goals — data · hora/dia da semana · escudo ·
  adversário/competição · presenças · símbolo da competição —, porque é o mesmo
  calendário nas duas apps. Três diferenças de propósito: **sem** ícone
  casa/fora (aqui é sempre Alvalade), **sem** resultado (é sempre jogo por
  acontecer) e as contagens de presenças ficam **antes** do símbolo da
  competição, por serem matéria só desta app. As caixas de largura fixa são o
  que mantém as linhas todas alinhadas quando falta a hora ou o símbolo.
- **Atalho "Histórico" do ecrã inicial** (`sbiHistorico` → painel
  `#page-histjogos`, desenhado por `sbiRenderHistorico`/`cardHistorico` no
  `index.html`; dados em `jogosDoHistoricoLista()`, secção `HISTÓRICO DE JOGOS`
  no `app.js`): abre primeiro a **lista** dos jogos que já passaram, em fichas
  com o mesmo interior `.sbj` dos Próximos Jogos (`fichaMeio`/`fichaCico`,
  partilhadas), por época, e só tocando numa se entra no evento. Antes saltava
  direito para o último jogo fechado. As fichas são brancas com barra verde
  (`.sbi-past`) — o creme/dourado é da agenda — e à direita levam o total da
  mesa e quantos comeram (🍽). Os jogos em Alvalade marcados **"Sem evento"**
  (o grupo não foi ao Sá) e já passados também entram, **apagados**
  (`.sbi-past.semsa`, pílula "sem Sá") — ver a secção **"Sem Sá"** abaixo:
  desde que a marca deixou de apagar o evento, a ficha (`.semsa.comev`, com
  🚗 N carros) abre a **página do jogo** para toda a gente, com quem foi e em
  que carro, e o admin repõe lá dentro ("↩️ Afinal há Sá"). Só os marcados
  **antes** disso (evento apagado, a ficha vem do Goals) continuam a repor-se
  tocando na ficha (`reporSemEventoConfirmar`, só admin). Repor um jogo que
  **já passou** abre-o (ou cria-o já **aberto**, se não houver evento); um por
  acontecer só perde a marca.
  No **topo** do painel fica o atalho das **Rodadas oferecidas** (saiu do ecrã
  inicial, onde só ficam Histórico · Pagamentos); fechar as rodadas abertas daí
  volta ao Histórico (`_rodDoHistorico`). Como `GOALS_JOGOS` só traz hoje-45d em diante, ao abrir o
  painel lê-se **uma vez** a lista dos jogos já passados
  (`carregarDadosHistorico` → `GOALS_JOGOS_PASSADOS`, só SELECT, tolerante),
  que dá também a hora/jornada aos eventos antigos (`fichaJogoHistorico`).
- **Painel do histórico** dentro do evento (`renderHistoricoDropdown` + `eventosDoHistorico()`):
  ordenado por **data** e já não por ordem de criação, e **só leva o que já
  aconteceu** — jogos abertos ou fechados. Os que estão por abrir não entram:
  "histórico" com jogos futuros não quer dizer nada, e vivem no ecrã inicial.
  Como esta era a única porta para a página de um jogo por abrir, a página do
  jogo tem o botão **Preparar** (`_podeGerirJogo`, só admin/substituto): leva à
  página do evento **sem o abrir**, para acertar menu, convocados e tesoureiro
  antes do dia.
- `eventoPorDefeito()` substituiu o "último do histórico" no arranque e nos
  fallbacks: o último a ser CRIADO passou a ser o último jogo da época. Agora
  abre-se o evento mais próximo de hoje, com preferência pelo passado.
- `amigosPorDefeito()` devolve a lista fixa de `splitbill.config` quando existe
  (ver abaixo); sem ela cai na heurística antiga, que olha para os últimos 10
  eventos **com consumo** e não para as últimas 10 linhas — senão os jogos
  futuros vazios zeravam a contagem.

## O jogo abre-se à mão + vou/não vou (`db/jogo-aberto.sql`)
A data deixou de ser o que decide se um jogo está "em aberto": com a época
inteira criada de uma vez, bastava a data chegar para o jogo aparecer como conta
por fechar, tivesse lá ido alguém ou não. Agora o jogo nasce em **agenda** e só
passa a aberto quando **o admin (ou o substituto do evento)** o abre.
- Vive na coluna `eventos.aberto`. `NULL` = evento anterior à migração, e aí
  `jogoAberto()` cai no critério antigo (a data). Sem a migração, `ABERTO_COL`
  fica false, o botão "Abrir jogo" esconde-se e tudo se comporta como antes.
  O retroactivo da migração abre tudo o que já foi jogado ou é de hoje/passado —
  é o que mantém o jogo a decorrer em "Em aberto".
- Secção **`JOGO ABERTO & PRESENÇAS`** no `app.js`: `jogoAberto()`,
  `jogosPorAbrir()` (ordenados por data), `podeAbrirJogo()` — **só o primeiro**
  da lista se pode abrir, abrir o de daqui a dois meses seria sempre engano —,
  `abrirJogo()` e a página que se abre ao tocar no cartão (`abrirFolhaJogo`).
  Tocar no cartão abre a **página do jogo** (`#page-jogo` no `index.html`,
  `abrirFolhaJogo`/`fecharPaginaJogo`): página inteira por cima do ecrã
  inicial, a entrar da direita, com cabeçalho verde ("‹ Voltar" e o nome do
  jogo) e o corpo a deslizar por dentro (a página de baixo fica trancada,
  `html.jp-aberta`). **Foi um modal**, e um modal tinha de caber num ecrã:
  cada coisa nova obrigava a tirar outra, e as horas, os carros e os votos já
  não cabiam. Fecha-se de três maneiras, todas pelo mesmo `fecharPaginaJogo`:
  o "Voltar"; o **gesto de deslizar** da margem esquerda (`sbSetupSwipeBack` →
  `sbVoltar()`, que fecha a página antes de tudo o resto — só na app
  instalada, como os outros painéis); e o **"para trás" do browser/Android**,
  porque abrir faz `history.pushState({sbJogo})` e o `popstate` fecha-a (e
  fechar pelo botão ou pelo gesto faz `history.back()`, para não ficar uma
  entrada sem página). Com um diálogo aberto por cima, o gesto não fecha a
  página (o `sbVoltar` não mexe com o modal aberto). Por ordem, três secções
  (`.jp-sec`): **Plano do dia** · **As tuas respostas** · **Quem vai** (a
  tabela já aberta, `_jfFold.quem = true`). No fim, as **ações** (`.jp-acoes`,
  eram os botões do fundo do modal): **Abrir jogo** (só no primeiro, e só para
  admin/substituto) · **Preparar o evento** (abre a página do evento sem abrir
  o jogo) · **Sem evento** (admin). Os diálogos das horas continuam a ser
  modais por cima da página (o modal a 99999, a página a **9997** — a dos
  painéis, e vem a seguir ao `#page-histjogos` no DOM para abrir por cima
  dele; a 9990 ficava escondida atrás do Histórico —, o `.ev-toast`
  a 99998 para se ver), e quando fecham a página redesenha-se
  (`_jpRedesenhar`, que não faz nada se a página já não estiver aberta).
  Qualquer resposta (`jogoSheetPresenca` & cª) também só redesenha a página.
- **Ordem e leitura da página** (`_jogoSheetHTML`): primeiro o que está
  combinado, depois o que falta a cada um, depois quem vai. A data numa linha
  de leitura com um lápis (`jogoSheetMostrarData`), a hora do jogo no plano e
  não no cabeçalho, as perguntas como linhas de um cartão (`_jfLinha`/
  `_jfSeg`), e as que só interessam a parte do grupo (a hora de saída, o carro,
  a gamebox) só a essa parte. Quem vai numa **tabela só** — nome · Sá · pode (a hora a que pode sair) ·
  jogo · box (`_jfTabelaHTML`), dobrável (`_jfFoldHTML`, estado em `_jfFold`
  para não fechar a cada resposta) — em vez das duas listas de antes, que
  obrigavam a cruzar nomes de cabeça. Ser página não é licença para crescer:
  quem a abre vem ver as horas e os carros e responder, e isso tem de estar no
  primeiro ecrã. Rede de segurança dos **modais** (para os diálogos): o
  `.modal-box` tem `max-height` e o `.modal-body` desliza por dentro com os
  botões sempre à vista.
- Um evento criado à mão nasce aberto se a data for de hoje/passado; marcado para
  a frente nasce em agenda. Os do calendário nascem sempre em agenda.
- **Vou / Não vou ao Sá:** na mesma folha, qualquer convocado marca se vai à
  refeição a seguir ao jogo ("Vais ao Sá?") — e isso mexe na lista de
  convocados do evento (`ev.amigos`), que é a mesma que depois aparece na
  grelha de amigos e conta para o consumo. Quem pode editar o evento grava
  pelo caminho normal (PATCH); os outros vão pela função `marcar_presenca` do
  servidor (`sbMarcarPresenca`), SECURITY DEFINER, que **só** acrescenta ou
  tira dessa lista os nomes da conta autenticada — dar UPDATE em `eventos` a
  um convocado deixava-o mexer na fatura, no pagador e no substituto.
- **Vou / Não vou ao jogo** (`db/vai-jogo.sql`, coluna `eventos.vai_jogo`,
  jsonb `{"Nome": true|false}`): pergunta **separada** da anterior — ir ao
  jogo sem ir ao Sá acontece com frequência, e o que interessa aqui é gerir
  lugares, não o consumo. Por **defeito** segue a resposta ao Sá
  (`vaiAoJogoPessoa()`: só olha para `ev.jogo` se houver entrada explícita
  para o nome, senão cai em `ev.amigos`) — por isso só se grava o que é
  **explícito**, nunca o defeito calculado, senão o defeito parava de seguir o
  Sá para quem nunca tocou nesta pergunta. Mesmo padrão de permissões que o
  Sá: PATCH normal para quem edita o evento, `marcar_presenca_jogo`
  (`sbMarcarPresencaJogo`) SECURITY DEFINER para os outros. `VAI_JOGO_COL`
  degrada como as outras colunas opcionais — sem a migração, some-se a
  segunda pergunta e fica só a de sempre.
  A resposta "não vou" **já não notifica ninguém** — quem avisa o grupo é a
  pergunta da gamebox, a seguir.
- **Gamebox disponível?** (`db/gamebox.sql`, coluna `eventos.gamebox`, jsonb
  `{"Nome": true|false}`): quarta pergunta da folha, e **só aparece a quem já
  disse que NÃO vai ao jogo** — quem lá vai ocupa a própria box, e por isso
  passar a "vou" **apaga** a resposta (`marcarPresencaJogo`), como desmarcar a
  ida ao Sá apaga a hora. Ao contrário do "vais ao jogo?", aqui o silêncio
  **nunca** vale por resposta: sem um sim explícito não há box livre
  (`gameboxDisponivelPessoa`). Ninguém dá a box sem o dizer — e quem a dá pode
  fazê-lo só até certa hora, ou até alguém a pedir.
  **É esta resposta que notifica o grupo todo** (`sbNotificarGamebox`, tipo
  `gamebox` na `push-notificar.ts`), e já não o "não vou ao jogo": não ir ao
  jogo e a box ficar livre são coisas diferentes, e o grupo era chamado por
  lugares que muitas vezes não existiam — um aviso que costuma não dar em nada
  deixa de se ler. Só na **mudança** para disponível; retirar a box não toca em
  telemóvel nenhum. Mesmo padrão de permissões e de degradação das outras:
  PATCH normal para quem edita o evento, `marcar_gamebox` (`sbMarcarGamebox`)
  SECURITY DEFINER para os outros — e essa **volta a confirmar no servidor**
  que quem vai ao jogo não a pode disponibilizar. Sem a migração,
  `GAMEBOX_COL=false`, a pergunta some-se e a tabela perde a coluna da box.
  As boxes livres contam-se na linha dobrada da folha e numa **pílula própria**
  no cartão dos Próximos Jogos (`.sbi-box`), que só aparece quando há alguma.
  **A quem foi dada** (`db/gamebox-para.sql`, coluna `eventos.gamebox_para`,
  jsonb `{"Dono": "Quem a recebeu"}`): com a box disponível, a folha pergunta
  **"A quem a deste?"** (`_jfBoxParaSelectHTML`) — "Ainda a ninguém" · os
  amigos (`_gameboxParaOpcoes`, o mesmo grupo dos avisos) · "✎ Outra pessoa…",
  que pede o nome num diálogo (`jogoSheetBoxParaOutra`). O nome é **texto
  livre** (até 40, limpo em `_gameboxParaLimpo` e outra vez no servidor) e
  escapa-se sempre ao desenhar; **não vai para notificação nenhuma**, e dar a
  box não avisa ninguém. Dada, a box **deixa de contar como livre**
  (`gameboxDisponiveis` só conta as não dadas — resumo e pílula) e na tabela
  leva "Diogo → Rui" e uma seta dourada na coluna da box. Só conta enquanto a
  box estiver disponível (`gameboxDadaA`); retirar a box ou passar a ir ao
  jogo apaga-a (`marcarGamebox`, `marcarPresencaJogo`) — voltar a dar a box é
  uma box livre outra vez. Mesmo padrão de permissões: PATCH para quem edita o
  evento, `marcar_gamebox_para` (`sbMarcarGameboxPara`) SECURITY DEFINER para
  os outros. Sem a migração, `GAMEBOX_PARA_COL=false`: a pergunta some-se e a
  box disponível conta como livre, como antes.
- **O plano do dia** (`_jfPlanoHTML`, no topo da página): uma agenda — a hora
  à esquerda, o símbolo, o nome — pela ordem do dia: **🚗 Saída de Alcochete ·
  🍽️ Mesa no Sá · ⚽ Jogo** (`_jfParagem`; a do jogo vem do calendário do
  Goals, `horaDoJogo`). Era o que confundia: três horas soltas (a de cada um, a
  da mesa, a do jogo) em três sítios, sem se perceber qual era qual nem por que
  ordem vinham. A que falta fica "--:--" no lugar dela. Os círculos ligam-se
  por um ponteado (`.jf-hors::before`, à altura do centro deles: 46px da hora +
  8 + 13); só a saída tem mais de uma linha, e é a primeira. **A saída não é
  uma hora só — cada carro sai à sua** (ver os carros, abaixo): debaixo dela,
  um carro por linha, por ordem de saída (`_jfCarrosHTML`: hora · condutor ·
  quem vai com ele · quantos são), e a dourado quem vai ao jogo **sem carro**;
  a hora da linha é a do primeiro carro a sair (sem carros, meia hora antes da
  mesa). Enquanto a mesa está por marcar: a quem a pode marcar, o botão verde
  **"Marcar mesa"** com a sugestão por baixo (`mesaSugerida`); e a toda a gente
  os votos ("17:00 (3p) · 17:15 · 2 sem responder"). Com a mesa marcada, a
  linha da mesa leva "Mudar" para quem a pode marcar, e os votos saem do plano
  (estão no diálogo e, nome a nome, na coluna "Pode" da tabela).
- **A que horas podes SAIR** (`db/sa-hora.sql`, coluna `eventos.sa_hora`,
  jsonb `{"Nome": "HH:MM"}` — **o nome ficou** de quando a pergunta era "a que
  horas podes estar no Sá"; o significado mudou, a coluna não): pergunta do
  cartão só para quem **vai** ao Sá, porque é daqui que sai a hora da mesa —
  **a mesa é a saída mais meia hora** (`MESA_DEPOIS_SAIDA`, o caminho de
  Alcochete ao Sá). Responde-se numa **grelha de quartos de hora**
  (`jogoSheetEscolherHora`, `_jfGrelhaHTML`): 16 horas de 5h a 1h15 antes do
  jogo (`_quartosSaida`), a de **3h antes marcada como sugestão**
  (`saidaSugerida`, `SAIDA_ANTES_JOGO`, tracejado dourado) e em cada hora um
  crachá com quantos já a escolheram. Um toque grava. Era um `<input
  type="time">`, que no telemóvel abria numa hora qualquer, deixava escolher
  17:23 e disparava o `change` a cada roda (por isso gravava `onblur`). Quem
  **desmarca** a ida ao Sá perde a hora (`marcarPresenca`). Cada resposta
  notifica **só** o `GESTOR_MESA_SA` (o Barrona) — tipo `hora_sa` na
  `push-notificar.ts`, agora "X pode sair a partir das 17:00". Mesmo padrão de
  permissões: PATCH para quem edita o evento, `marcar_hora_sa`
  (`sbMarcarHoraSa`) SECURITY DEFINER para os outros; sem a migração
  `SA_HORA_COL=false` esconde a pergunta. **Votos de antes da mudança:** no
  jogo de 25/11/2026 (o único por fechar na altura) os três dados à pergunta
  antiga (Filipe, Rogélio, João Hélder) foram **já convertidos** à mão para
  hora de saída (−30 min); os do Mestre, Barrona e Diogo foram dados depois
  da mudança e ficaram como estavam. **Não voltar a converter.** Os eventos
  já fechados ficaram com as horas de chegada de então — são histórico.
- **Marcar a mesa** (`db/mesa-hora.sql` + `db/mesa-pessoas.sql`:
  `eventos.mesa_hora`, `mesa_pessoas`): as horas acima são as que cada um
  **pode**; esta é a que ficou **combinada** com o Sá. Quem a põe é quem trata
  da marcação (`GESTOR_MESA_SA`), o admin ou o substituto do evento
  (`_podeOrganizarDia`, `podeMarcarMesa`; do lado do servidor a
  `marcar_mesa_hora` confirma o mesmo). O diálogo (`jogoSheetMarcarMesa`,
  estado em `_mm`) escolhe **a hora a que se sai** na mesma grelha das
  respostas, com os votos em cada hora e **a mais votada já escolhida**
  (`saidaMaisVotada`; num empate ganha a mais tarde — quem pode às 17:00
  também pode às 17:30; sem votos, 3h antes do jogo); a **mesa** vem sozinha
  meia hora depois e o **nº de pessoas** começa em quantos vão ao Sá — os dois
  com − e + (`jfMmPasso`), porque o Sá nem sempre tem mesa à hora pedida.
  **Grava-se só a mesa** (e o nº de pessoas): a hora escolhida na grelha é o
  caminho para lá chegar, não uma hora de saída do grupo — cada carro sai à
  sua. `Guardar` explícito (avisa o grupo todo, `mesa_marcada`) e
  `Desmarcar`. Quem grava é a `marcarHorarios(id, novo)`, com **só o que
  mudou**. **Se a mesa passar a ser de outra pessoa muda-se em dois sítios:**
  `GESTOR_MESA_SA` no `app.js` e a chave `gestor_mesa` em `splitbill.config`.
  Só a **mudança** para uma hora nova avisa: desmarcar não toca em telemóvel
  nenhum, nem mudar só o nº de pessoas. As horas são `HH:MM` validadas nos
  **dois** lados: são o único texto escolhido pelo utilizador que chega a uma
  notificação.
  **A `saida_hora` (`db/saida-hora.sql`) ficou sem uso**: foi a hora de saída
  do grupo, marcada neste diálogo, antes de cada carro ter a sua. A app já
  não a mostra nem a grava (só a mostra se não houver carros na BD,
  `carrosAtivos()` falso), e o aviso `saida_marcada` da `push-notificar.ts`
  fica para as versões antigas da app; a coluna e a `marcar_saida_hora`
  ficam na BD, inofensivas.
- **Em que carro vais?** (`db/leva-carro.sql` + `db/boleia.sql`:
  `eventos.leva_carro` `{"Nome": true}` e `eventos.boleia`
  `{"Passageiro": "Condutor"}`): pergunta do cartão só a quem **vai ao jogo**,
  num `<select>` (`_jfCarroSelectHTML`, `.jf-sel`): "Ainda não sei" · "🚗 Levo
  o meu carro" · "Com Barrona (3)" por cada carro que já vai — o número é
  quantos já lá vão, com o condutor. Grava ao escolher
  (`jogoSheetCarroEscolha`): trocar de lado são duas gravações, porque o carro
  e a boleia vivem em colunas diferentes (`marcarCarro` + `marcarBoleia`);
  quem deixa de conduzir fica a saber quantos ficaram sem lugar. É isto que dá
  o **preenchimento dos carros** do plano do dia. Regras: uma boleia **só
  conta** enquanto bate certo (`boleiaDe`: o condutor ainda leva carro, o
  passageiro ainda vai ao jogo e não conduz ele próprio) — a que deixou de
  bater certo **não se apaga** (não é de quem a vê) e a pessoa volta a
  aparecer "sem carro", que é o que interessa saber; quem passa a **não ir ao
  jogo** perde o carro e a boleia (`marcarPresencaJogo`, que só manda estas
  colunas no PATCH quando mudaram, para não apagar a resposta que outro
  acabou de gravar); o silêncio não leva carro. **Passar a levar carro avisa o
  grupo** (`sbNotificarLevaCarro`, tipo `leva_carro`, depois de
  `_pushConhece`): todos menos o condutor e quem já disse que não vai ao jogo,
  com a hora a que o carro sai quando já se sabe ("Barrona leva carro (sai às
  17:00) — quem quiser boleia, escolhe na app"). Só na mudança: escolher outra
  vez "Levo o meu carro" não repete o aviso, e deixar de levar não avisa (quem
  ia nele vê-se "sem carro"). Escolher ir no carro de alguém não avisa
  ninguém.
  Mesmo padrão de permissões: PATCH para quem edita o evento, `marcar_carro` e
  `marcar_boleia` (`sbMarcarCarro`, `sbMarcarBoleia`) SECURITY DEFINER para os
  outros, que voltam a recusar no servidor o que a folha não deixa (carro a
  quem não vai ao jogo, boleia num carro que não vai, condutor no carro de
  outro). Na tabela dobrada, quem conduz leva 🚗 na coluna do jogo. Só existe
  com a saída (`carrosAtivos()` = `LEVA_CARRO_COL && SAIDA_HORA_COL`); sem
  `db/boleia.sql`, `BOLEIA_COL=false` e o seletor fica só com "Levo o meu
  carro".
  **Cada carro sai à sua hora** (`horaCarro`, coluna `eventos.carro_hora`
  `{"Condutor": "HH:MM"}`, na mesma `db/boleia.sql`): vale a que o condutor
  escolheu; sem ela, a hora a que **ele disse que podia sair**; e se nem isso,
  **meia hora antes da mesa** (`horaCarroDefeito`) — por isso a hora por
  defeito acompanha as respostas do condutor e a mesa até ele a fixar. Quem
  leva carro tem no cartão **"O teu carro sai às"** (`jogoSheetHoraCarro`): a
  grelha de quartos de hora, com a por defeito como sugestão e os votos de
  quem vai com ele, e "Usar a automática" para voltar a ela (`marcarCarroHora`
  com `''`). Mudar a hora **avisa só quem vai nesse carro**
  (`sbNotificarCarroHora`, tipo `carro_hora`, depois de `_pushConhece`). A
  hora de cada carro aparece no plano e na lista "Em que carro vais?" ("Com
  Diogo · 17:45 (2)"), para se escolher o carro também pela hora. PATCH para
  quem edita o evento, `marcar_carro_hora` (`sbMarcarCarroHora`) SECURITY
  DEFINER para os outros, que só aceita horas de quem leva carro. Sem a
  coluna, `CARRO_HORA_COL=false`: os carros ficam com a hora por defeito.
- O cartão do jogo por abrir tem cor própria (`.sbi-fut`, dourado/creme). O verde
  (`.sbi-open`) é do jogo em aberto: são coisas diferentes e não se podem
  confundir.

## Sem Sá: o evento fica, com o jogo e os carros (`eventoSemSa`)
"Sem evento" **apagava** o evento — e com ele quem ia ao jogo e em que carro,
que interessa haja Sá ou não. Agora a marca (`splitbill.config`, chave
`jogos_sem_evento`, pelo `jogo_id`, **sem migração**) só diz que **não há Sá**,
e o evento fica. `eventoSemSa(ev)` é a regra; `jogoJaPassou(ev)` diz se o dia
já passou (hoje não conta).
- **Não há conta:** `jogoAberto()` é sempre false, `jogosPorAbrir()` deixa-o de
  fora (senão travava a abertura do seguinte), `eventoPorDefeito()` só cai nele
  se não houver mais nada, `mesaHoraEvento()` dá `''` e `podeMarcarMesa()` é
  false (a mesa que lá estivesse volta com o repor).
- **Página do jogo:** sem "Vais ao Sá?", sem a hora de sair, sem a mesa e sem
  "Preparar"; fica o jogo, o carro, a hora do carro e a box. A tabela perde as
  colunas Sá/Pode (`.jf-tab.sem-sa`) e o resumo conta os carros. O carro sem
  hora escolhida fica "--:--" (sem mesa não há defeito).
- **Ecrã inicial:** fica nos Próximos Jogos com "sem Sá" no lugar do 🍽 até ao
  dia; depois sai de lá e vai para o Histórico (`jogosDoHistoricoLista`).
- **Sincronização:** os marcados também se criam (nascem já sem Sá). Os que
  foram marcados antes desta mudança e ainda estão por jogar voltam assim; os
  já passados ficaram sem evento — nada a recuperar.

## Depois do dia: a página do jogo como registo (Relatórios › Jogo e carros)
A página do jogo (`abrirFolhaJogo`) serve também jogos abertos, fechados e
passados — é onde se vê, no histórico de um evento, **os carros que foram**.
Entra-se pelo **Relatórios › Jogo e carros** do evento (`evAbrirJogoECarros`)
ou pela ficha sem Sá do Histórico.
- Aberto o jogo, as perguntas do Sá calam-se (quem lá está é quem consome);
  depois do dia as perguntas passam ao passado ("Foste ao jogo?", "Em que carro
  foste?") para se poder **registar** quem foi e em que carro; com a conta
  **fechada** não há perguntas (o servidor também recusa: `total_fatura IS
  NULL` nas `marcar_*`). Os títulos passam a "Como foi o dia" e "Quem foi".
- Nada de marcar mesa, mudar a data nem dar a box depois do dia, e os avisos
  de carro (`sbNotificarLevaCarro`, `sbNotificarCarroHora`) **não saem** num
  jogo que já passou — é só registo, não se acorda ninguém.

## Convocados por defeito (Definições › Convocados por defeito, só admin)
Quem entra por omissão num evento novo. Antes era **adivinhado** (quem tivesse
aparecido em ≥3 dos últimos 10 eventos com consumo): funcionava, mas mudava
sozinho conforme quem faltasse e ninguém percebia porquê.
- Vive em `splitbill.config`, chave `convocados_default`
  (`{"amigos":[...]}`, migração `db/config-convocados.sql`). Tabela genérica de
  chave/valor de propósito — a próxima definição global entra lá sem migração.
- `CONVOCADOS_DEFAULT` guarda a lista; `null` = migração por correr, e aí a app
  comporta-se exactamente como antes (`amigosPorDefeito()` cai na heurística).
- O painel (`abrirConvocados`) relê do servidor **antes** de desenhar: gravar
  por cima de memória velha apagaria o que tivesse sido mudado noutro
  dispositivo. A edição vive em `_convSel` até se carregar em Guardar.

## O menu vive no admin (Definições › Menu do Sá)
Os artigos deixaram de ser só o que alguém escreveu à mão em cada evento: há um
**catálogo** — nome, símbolo, categoria e preço — que o admin trata sozinho, sem
ninguém ter de mexer nos padrões do `_EV_ICO` para juntar um artigo novo.
- Vive em `splitbill.config`, chave `menu_artigos`
  (`{"artigos":[{nome,cat,ico,emoji,preco}]}`) — a mesma tabela genérica dos
  convocados, por isso **não há migração nova**. `MENU_CATALOGO = null` = chave
  ainda não existe, e aí a app comporta-se exactamente como antes (o menu vem do
  evento, ou do agregado de todos). `CONFIG_TABELA=false` = nem a tabela existe
  (falta `db/config-convocados.sql`) e o painel diz isso em vez de rebentar.
- **`cat`** e **`ico`** são escolhas à mão; vazios = automático, isto é, o que os
  padrões do nome derem (`_evIcoAuto`). O `ico` é o **id** de um dos símbolos
  que já existem (`_EV_SIMBOLOS`, tirados do próprio `_EV_ICO` — uma lista só,
  para não haver dois sítios a desenhar a mesma caneca); em alternativa, um
  **emoji** escrito à mão (`emoji`, cortado por ponto de código em
  `_evEmojiLimpo`, senão um `slice` parte o desenho ao meio). Escolher símbolo
  limpa o emoji e vice-versa: é a mesma pergunta com duas respostas.
- **O preço só vale para os jogos que ainda não aconteceram**
  (`eventoPorOcorrer`: em agenda e sem conta fechada). `menuDoEvento()` é a
  regra toda: por ocorrer → o catálogo, sempre fresco; já aberto ou fechado → a
  fotografia guardada em `ev.menu`. A fotografia tira-se em **`abrirJogo()`** —
  abrir o jogo é o momento em que a mesa fica com os preços do dia, e mexer no
  catálogo depois disso já não lhe toca. As ordens já lançadas nunca se tocam:
  têm o `precoUnitario` congelado desde que foram registadas.
- Por isso o **Gerir › Menu** de um jogo por acontecer traz uma nota: o que se
  mexer ali vale só até sair do evento, porque a próxima carga volta a buscar o
  catálogo. Editar a sério faz-se no painel.
- O painel (`abrirMenuArtigos`, `page-menu-artigos`) relê do servidor **antes**
  de desenhar, como o dos convocados. A lista em edição vive em `_mcatLista` até
  se carregar em Guardar (sair com alterações por gravar pede confirmação), e
  `_mcatEdit` diz se se está a ver a lista (`null`) ou a ficha de um artigo
  (índice, ou `-1` para um artigo novo). Na primeira vez o catálogo **arranca**
  com os artigos que já andam pelos eventos (`menuAgregadoGlobal`), para não se
  começar de uma folha em branco.
- A lista e a ficha usam a mesma ordem da grelha do + (categorias, e dentro de
  cada uma o mais consumido primeiro): quem procura um artigo procura-o no mesmo
  sítio onde o vê no evento.
- **Armadilha já mordida:** nos `onclick` destes botões vão aspas **simples** —
  um `JSON.stringify` fecharia o atributo a meio (é a mesma razão da nota sobre
  o "Zé" nas ofertas). E a **cor** das placas de símbolo vem da categoria
  (`.ev-c-*`): as regras `.mcat-ic`/`.mcat-simic` no fim do `style.css` não
  podem trazer cor nenhuma, senão ganhavam por serem as últimas e os pratos
  saíam todos verdes.

## Quanto é que cada pessoa paga: uma só fonte de cêntimos
Havia três contas diferentes a responder à mesma pergunta e o mesmo David
aparecia a **17.50 no PDF e a 17.51 nas dívidas**: a divisão Hamilton gravada na
BD, um arredondamento simples que a `ensureDividasExist` fazia por sua conta, e o
rácio da fatura recalculado a cada ecrã (que arredonda cada pessoa isolada e
portanto não tem de somar a fatura). Agora quem quiser saber quanto é que alguém
paga chama **`divisaoDoEvento(ev)`** — e mais nada.
- **Prioridade:** `divisoes[ev.id]` (fixada no fecho, tabela `eventos_divisao`) →
  `ev.dividas` (legado local de antes dessa tabela) → recalcular pelo **mesmo**
  `calcularDivisaoHamilton` do fecho. Nunca um arredondamento novo.
- **Cuidado:** ao carregar do Supabase o `ev.dividas` vem **sempre vazio**
  (`evDividas = {}`), por isso quem só olhasse para aí caía no rácio e ficava a um
  cêntimo. É `divisoes` que sobrevive à recarga.
- **Quem pergunta é sempre a divisão, nunca o `estado`** (`eventoParaDivisao`):
  a linha do histórico e o `estado` são duas cópias do mesmo evento e há
  instantes em que discordam — o fecho mexe primeiro no `estado`, e o refresco
  com uma folha aberta troca a linha do histórico sem tocar no `estado`. A
  `contaFinalFixada()` perguntava ao `estado` e ao histórico ao mesmo tempo
  (e com `===` num `id` que pode vir da BD ou do localStorage): bastava um dos
  lados não ter ainda a fatura para devolver `null` — e `null` aqui **não** quer
  dizer "conta aberta", quer dizer que o ecrã cai no rácio. Era assim que o
  mesmo Diogo aparecia a **€24.70 na notificação e no zoom e a €24.69 no
  quadrante**, com a coluna a somar €147.08 em vez dos €147.10 da fatura.
  Agora os dois lados juntam-se antes de perguntar, e a resposta é uma só.
- No **ecrã do evento** é a `contaFinalFixada()` que a embrulha, e o **pagador**
  (que não tem dívida) fica com o **resto da fatura** — é ele que absorve o
  cêntimo da sobra, como no fecho, e é isso que faz a soma das pessoas dar
  exactamente a fatura. Os cinco sítios que mostram o valor (quadrante Por
  pessoa, o seu zoom, a folha da pessoa, o PDF da divisão, a lista do
  `atualizarAjuste()` dentro da Conta) passam todos pela mesma divisão.
  **Sítio novo que mostre o que alguém paga = passa por aqui**, senão volta a
  haver dois números para a mesma pessoa.
- O `atualizarAjuste()` é a excepção com regra: enquanto se **escreve** uma
  fatura nova, a divisão fixada ainda é a da anterior e não serve de previsão,
  por isso aí (e só aí) mostra-se o proporcional — o mesmo que o fecho vai
  usar. Com a fatura já fechada nesse valor, manda a divisão.
- A folha da pessoa lista o **consumo** e, num cartão à parte, os **dois
  totais**: `Consumo` (aos preços do menu) · `Acerto da fatura` · `Total final`.
  Com um só total o número do cabeçalho não se explicava a partir das linhas de
  cima. O acerto tira-se do **consumo já arredondado** (`Math.round(bruto*100)/100`)
  e não do valor cru — senão um consumo de 10.375, mostrado 10.38, deixava os
  três números a um cêntimo de fechar.

## O ecrã do evento: quatro quadrantes, sem scroll de página
O evento era uma página comprida: adicionar ordem, ordens registadas, ofertas,
resumo da conta, configurações. Para saber quanto ia a mesa e quem devia o quê
andava-se para baixo e para cima. Agora cabe tudo num ecrã.
- **Total da mesa** em cima, e por baixo a grelha: **Ordens · Ofertas · Por item
  · Por pessoa**. As Ordens ocupam a **linha de cima inteira** e a coluna das
  **Ofertas só nasce quando existe alguma** (`ev-g4` no `#ev-grid`) — na maior
  parte dos jogos não há ofertas, e um quadrante permanentemente vazio é pior do
  que não o ter. Sem ofertas, a linha inteira dá para pôr cada ordem numa linha
  só (`.ev-wide`: item · quem · valor) em vez de duas.
- **O cabeçalho do evento é uma linha só** (`.evh-line`): nome · data · chip do
  histórico. Eram três (nome centrado, data/época por baixo, botão de largura
  inteira) e a altura que comiam saía toda à grelha. Tudo ali é **curto de
  propósito**, porque o que sobra vai para o nome do adversário: a data é
  `22/set` (`_dataCurta`, sem ano — quem arruma o jogo na época é a etiqueta ao
  lado, não o "2025"), a época é só `25/26` (sem a palavra "Época") e o chip é
  `⚽ 20 ▼`. O nome não leva picotado por baixo: é um título, e o traço só
  aparece com o campo em foco. O que cede primeiro em ecrãs estreitos é o
  **nome** (encolhe e trunca; por extenso no painel do histórico), depois a
  **contagem** do chip (≤360px, fica no `title`) e só num 320px a **época**;
  a data e o botão nunca encolhem.
- **Por baixo da grelha só há a barra e uma folga**: `#page-eventos` com
  `padding-bottom:88px` (78 da `.ev-bar` + 10) e o do `body` a zero enquanto a
  página está trancada — são estes que mandam na altura da grelha, porque a
  correcção do `excesso` no `evAjustarAltura()` desfaz tudo o que transborde. Se
  mexeres num, mexe no `barra` do `evAjustarAltura()` e no `min-height` da
  `.ev-grid`, que tem de acompanhar o piso do JS (com 380 contra 320 o CSS
  ganhava ao JS e o fundo dos quadrantes ia parar atrás da barra).
- **O scroll vive DENTRO de cada quadrante** (`.ev-rows`), nunca na página: a
  altura da grelha é calculada em `evAjustarAltura()` a partir do que sobra do
  ecrã, e depois corrigida pelo que ainda estiver a transbordar (o padding de
  baixo muda com o safe-area). E a página fica **trancada** enquanto se está no
  evento (`html.ev-lock`, posta e tirada no `mudarPagina`): não chega o conteúdo
  caber, porque bastava um pixel a mais — ou o bounce do iOS — para o dedo que
  queria deslizar as ordens mexer a página. Por isso `evAjustarAltura()` corre
  também no `evSyncPermissoes()`: se aparecer o banner de leitura ou a barra do
  "ver como", a grelha encolhe, senão o que transbordasse ficava sem forma de lá
  chegar. As folhas e os painéis são `position:fixed` com scroll próprio, e
  continuam a deslizar por dentro com a página trancada. **Coisa nova por cima da grelha = a grelha encolhe
  sozinha**, não é preciso mexer em contas. A tranca tem uma excepção: num ecrã
  curto de mais para o piso de 320px (um SE no Safari com as barras todas) o
  `evAjustarAltura()` **destranca** a página — quadrantes pequenos ainda se
  lêem, escondidos atrás da barra não.
- **Toca-se na LINHA para o detalhe, no CABEÇALHO para o zoom.** A linha abre
  uma folha pequena (`#ev-sheet-linha`): quem consumiu e quanto lhe calha, com
  Apagar/Editar nas ordens. O Editar reaproveita o `toggleEditOrdem()` de sempre
  — a folha cria o `#ordem-<id>` onde o painel de edição se desenha.
  O cabeçalho de cada quadrante (`.ev-qhead`, um botão com o glifo ⤢) abre a
  **mesma lista em zoom** (`#ev-sheet-zoom`, `evAbrirZoom`/`evRenderZoom`), com
  o espaço que o quadrante não tem: nomes por extenso, hora e valor por cabeça
  em cada ordem, quem levou cada artigo, o que cada pessoa comeu, e um rodapé
  com o total. É a **única** folha que aceita outra por cima: tocar numa linha
  do zoom abre a `#ev-sheet-linha` sobre ele (`evAbrirSheet` deixa o zoom
  aberto e põe-lhe `.ev-dim`), e fechá-la volta ao zoom em vez de sair
  (`evFecharSheet`). O zoom redesenha-se a cada `atualizarUI()`, para apagar ou
  editar uma ordem a partir dele deixar a lista certa. Nos zooms **nunca** se
  mostram fracções de unidade ("0.33×"): o que foi partilhado aparece como
  "Costeletão ÷3" (Por pessoa) ou só com o nome de quem partilhou (Por item).
- **O + abre em dois passos**: artigo (grelha de símbolos) → quem consome. O
  artigo escolhido **avança sozinho** para o passo 2, onde estão a quantidade,
  as pessoas e o total antes de registar. Só serve para **consumo**: a oferta
  tem caminho próprio (a seguir).
- **A oferta não entra pelo +.** O + lança consumo; uma oferta **não acrescenta
  nada à mesa — atua sobre o que lá está**, e misturar as duas coisas no mesmo
  botão confundia. Tem botão próprio (`#ev-fab-of`, dourado e mais pequeno, ao
  lado do +, e só aparece com ordens já lançadas), que abre a lista do que foi
  pedido **por pessoa**: escolhe-se quem oferece e **pica-se** o que essa pessoa
  assume. Tocar outra vez devolve a linha.
  Cada linha picada é UM registo em `estado.ofertas` com **`ordemId`** e **um só
  nome** em `para` — assim o valor deduzido é exatamente a quota daquela pessoa
  naquela ordem, e não uma média. As ofertas **antigas** (sem `ordemId`, com
  vários nomes em `para`) continuam a valer: o `calcularSaldoOfertas()` é o
  mesmo para as duas, e na lista as linhas que elas cobrem aparecem bloqueadas.
  **`_evRepararOfertas()`** corre a seguir a apagar e a editar uma ordem: uma
  oferta que aponte para uma ordem que desapareceu, ou de que a pessoa saiu, vai
  atrás dela; se a ordem mudou de preço ou de gente, o valor é refeito. Sem isso
  ficava a deduzir um valor que já não existe. O quadrante mostra **uma linha
  por artigo oferecido** (`1× Bifana · Barrona → Nuno`) — as ofertas nunca são
  muitas, e "2 artigos a 2 pessoas" obrigava a abrir para saber o quê e a quem.
  Tocar abre a folha de quem oferece, que é **só de leitura**: mexer (juntar,
  tirar, devolver tudo) faz-se num sítio só — o "Editar oferta" leva ao ecrã de
  picar, onde se vê a lista inteira e não apenas o que já foi assumido.
- **Na folha de uma pessoa, "a dividir por N" só aparece quando ela NÃO levou
  unidades inteiras**: 3 canecas para 3 é uma caneca dela e mais nada; 1
  costeletão para 3 mostra-se pelo que foi pedido (`1× Costeletão`) com a
  divisão por baixo — "0.3× Costeletão" não é coisa que alguém tenha comido. As
  rodadas dessa pessoa agrupam-se **por artigo** e vão a dourado (`.ev-of`).
- **A folha de uma pessoa abre por artigo** (os totais de cada coisa: três
  canecas em três ordens são `3× Caneca` e um valor só), com um seletor
  `Por artigo | Por ordem` (`evPessoaVista`, `.ev-seg-mini`) para a lista
  corrida de sempre. O partilhado junta-se pelo nº de pessoas (`2× Costeletão`
  · a dividir por 3) e a oferta da casa fica num grupo à parte. O seletor **só
  aparece quando as duas vistas diferem** — com uma ordem por artigo são a mesma
  lista. A escolha fica em memória (`_evPessoaVista`), não no localStorage: ao
  recarregar volta a abrir por artigo.
- **No Por pessoa há duas coisas por linha, e não uma:** à esquerda o que a
  oferta faz (`🎁 oferece +€6.00` / `🎁 recebe −€3.50`) — essa vale, não se
  rasura; à direita, **por baixo do total oficial**, o que essa pessoa pagaria
  se não houvesse oferta nenhuma (`.ev-row-vs`, rasurado). É a quarta célula da
  grelha da linha (`grid-template-areas: "t v" "s x"`).
  **O botão da barra abre sempre em branco**: é para uma oferta NOVA. Reabrir
  com a pessoa da vez anterior fazia parecer que estava a editar a primeira.
  Mexer nas que já existem faz-se pelo quadrante (`evPicarMais`) — e o nome vai
  por ÍNDICE no `onclick`, nunca por `JSON.stringify`, que mete aspas duplas
  dentro de um atributo delimitado por aspas duplas e parte o clique num "Zé".
- **Símbolos e categorias dos artigos** (`evCatArtigo` → `{cat, svg}`,
  `evIconeArtigo` devolve só o svg): quem manda é o **catálogo** (ver secção
  própria, mais abaixo) — o artigo que lá esteja com categoria e símbolo
  escolhidos à mão é assim em todo o lado. Só o que não está no catálogo é que
  passa pelos padrões do NOME (`_EV_ICO`, uma lista de padrões com `cat`, o que
  sempre foi e é o que vale para os artigos dos eventos antigos); o que nem aí
  é reconhecido fica com as **iniciais** e em "Outros" — melhor do que um ícone
  errado. O `_evIcoAuto()` é essa leitura só-pelo-nome, sem o catálogo pelo
  meio, e é o que a ficha do artigo mostra na opção "Automático". A **ordem** dos padrões conta: os específicos
  antes dos genéricos (vinho e "prato" são os últimos, senão "Chá verde" era
  vinho e "Arroz doce" era arroz). Atenção ao `\b` do JS, que é ASCII: a seguir
  a um "á" não há fronteira, por isso as palavras acentuadas levam
  `(?!\p{L})` com a flag `u` — sem isso o "Chamuça" apanhava a chávena do chá.
  **Nunca** uses lookbehind (`(?<!…)`) nestes regex: um Safari antigo rebenta
  ao *ler* o ficheiro e a app inteira deixa de arrancar.
  O passo 1 do + (`evRenderIgrid`) agrupa a grelha por categoria (Bebidas ·
  **Pratos** · Petiscos · Doces · Outros, `_EV_CAT_ORDEM` — os pratos antes dos
  petiscos porque é essa a ordem por que se pede), pinta a placa do
  símbolo com a cor da categoria (`.ev-c-*`, as mesmas classes no artigo
  escolhido do passo 2 e nas linhas do zoom) e põe uma pílula "3×" nos artigos
  já pedidos nesta mesa. Com uma categoria só, o título do grupo não aparece.
  Dentro de cada categoria manda o **consumo** (`_evOrdenarArtigos` sobre
  `_evPopularidade`, unidades de todas as mesas de sempre) e só depois, para os
  que empatam a zero por nunca terem sido pedidos, a ordem alfabética: por
  ordem alfabética, a imperial andava a meio da lista atrás de coisas que
  ninguém pede.
- **Barra inferior** (`.ev-bar`, fixa, só na página do evento): cinco lugares —
  `Gerir · Relatórios · + · Oferecer · Conta` — todos com nome por baixo do
  ícone, e o + ao centro. O "Relatórios" está por dentro de propósito: é a
  palavra mais comprida e à ponta encostava à margem do ecrã. Já foram três círculos de tamanhos e desenhos
  diferentes com dois rótulos só nos de fora; ficava desarrumado e os do meio
  não se percebiam. Agora só o + é cheio (um quadrado de cantos redondos, da
  mesma família dos cartões) e **assenta na barra em vez de a romper** — não
  precisa de subir para se ver que é o principal. O único que foge ao cinzento é
  o **Oferecer**, a dourado, por ser o que mexe na conta dos outros.
  Cada botão tem **`grid-column` fixo pela posição** (`:nth-child`): esconder um
  (o Oferecer sem ordens, o + em modo leitura) deixa a célula vazia em vez de
  arrastar os outros — sem isso o + saía do centro. Os lugares são separados por
  um fio de `rgba(11,59,43,.13)` — o do **+** leva `left:-9px` porque esse botão
  não enche a coluna e a `left:0` o fio caía por cima do verde —, e o
  `padding-bottom` da barra sobe os botões
  dentro do mesmo branco: com `border-box` e altura fixa, o padding encolhe a
  caixa de conteúdo em vez de engordar a barra.
  O que se acerta antes do jogo (convocados, menu, substituto) está no
  **Gerir**; a fatura na **Conta**; os dois PDFs em **Relatórios**.
- **O cartão do total da mesa** é uma linha só, com o valor à direita: as
  contagens de pessoas e de registos que lá estavam já vivem nas pílulas de cada
  quadrante, e o que se ganha em altura vai todo para a grelha. Com a conta
  **fechada num valor diferente do lançado**, o que vai em grande é a **fatura**
  e o lançado fica rasurado ao lado (`.ev-mesa-vs`); por baixo do rótulo,
  `fatura do Sá · −€3.00` (`#total-mesa-sub`, verde a menos, vermelho a mais).
  Só o lançado, com o Por pessoa a somar a fatura, não se percebia (25/11/2026:
  €134 lançados, €131 na fatura). Os zooms de Ordens e Por item continuam a
  somar o lançado — é a soma das linhas deles.
- **O que NÃO mudou, e é o que segura isto tudo:** os formulários antigos
  continuam no DOM, dentro das folhas, com os **mesmos ids**
  (`section-adicionar`, `section-ofertas`, `#item`, `#quantidade`,
  `#amigos-grid`, `fatura-section`, `section-config`…). Quem grava continua a
  ser o `adicionarOrdem()`/`adicionarOferta()`, e as permissões
  (`aplicarPermissoesEdicao`, `atualizarReadOnly`) continuam a apanhar as mesmas
  secções. **Não trocar esses ids** por uns mais bonitos: era reescrever as
  permissões e a escrita no Supabase de graça.
- `evToast()`: o `#mensagem` de sempre vive agora dentro da folha do +. Com a
  folha fechada a mensagem não se via, por isso o `mostrarMensagem()` passa a
  um aviso flutuante quando o `#mensagem` está escondido.

## A oferta da casa: regista-se na mesma, mas não custa nada
O Sá oferece o prato à mesa. A ordem tem de ser lançada à mesma — é preciso
saber **quem consumiu**, e quando a fatura chega o artigo pode muito bem lá
estar cobrado — mas não pode entrar para a conta de ninguém.
- **Não tem flag própria nem coluna nova** (`ordemOfertaCasa`, no `app.js`): o
  `precoUnitario` continua a ser o que o artigo custaria e o `precoTotal` é
  **zero**. É só isso que a distingue, e é de propósito — as colunas `ordens`
  já existem (sobrevive à recarga da BD **sem migração nenhuma**) e as contas
  que já somavam `precoTotal` (total da mesa, por item, por pessoa, divisão,
  rácio da fatura, PDFs) ficam todas certas sem um segundo sítio a decidir
  quanto é que a ordem vale. Um artigo a €0.00 no menu **não** é oferta da
  casa: aí o `precoUnitario` também é zero.
- **Não confundir com a rodada** (`estado.ofertas`): a rodada muda a conta
  **entre amigos** — quem oferece paga mais, quem recebe paga menos, o total da
  mesa fica igual. A oferta da casa **tira o artigo da mesa**: ninguém o paga.
  Por isso não entra pelo botão dourado do Oferecer, entra pelo **+**, que é
  por onde se lança consumo. As duas partilham a cor (dourado) mas não o
  símbolo: a rodada é 🎁, a casa é 🏠.
- **Onde se marca:** segmento "Quem paga isto? · A mesa | 🏠 A casa" no passo 2
  do + (a escolha vive na checkbox escondida `#ordem-casa`, como o item e a
  quantidade vivem nos selects escondidos — é ela que o `adicionarOrdem()` lê,
  para não haver um segundo sítio a guardar a mesma resposta; ver `evCasaNova`).
- **Onde se desfaz:** botão **"Pôr na conta"** na folha da linha da ordem
  (`evCasaOrdem`), ao lado do Apagar e do Editar. É o caminho que interessa
  quando a fatura chega e lá está o que o Sá disse que oferecia: a ordem volta
  à conta pelo `precoUnitario` que tinha quando foi registada. As **rodadas**
  picadas nessa ordem vão-se embora quando ela passa a grátis — não há nada
  para assumir numa oferta da casa — e o ecrã de picar bloqueia essas linhas.
- **A conferência da fatura conta-as à parte** (`faturaConferir`): as unidades
  oferecidas ficam fora do que se compara com a fatura (é isso que se espera
  delas, não serem cobradas) e contam-se em `gratis`. Se a fatura as trouxer, a
  linha aparece como diferença de quantidade com a nota "🏠 N un. marcadas como
  oferta da casa" — é o aviso para ir pôr a ordem de volta na conta. Se não as
  trouxer, não há linha nenhuma em falta. E o 🔄 de corrigir preço pela fatura
  **nunca** ressuscita uma oferta: atualiza o unitário e deixa o total a zero,
  porque pôr de volta na conta é decisão de quem lê a fatura, não do preço.

## Rodadas oferecidas: a consulta (secção `RODADAS OFERECIDAS`)
Quanto é que cada um já ofereceu aos outros, em que jogos, o quê e a quem.
**Só de leitura** e para toda a gente: abre-se pelo atalho dourado "Rodadas
oferecidas" no topo do painel do **Histórico** (`rodadasLinha` no `index.html`;
já viveu no ecrã inicial, por baixo de Histórico · Pagamentos), num painel
`#page-rodadas`.
- Lê as `ofertas` de todos os eventos do `historico`, **sem pedido nenhum ao
  servidor e sem migração**. As ofertas da casa (🏠) não entram: não são de
  ninguém para ninguém, são ordens a zero.
- Uma rodada nova são **vários** registos (um por quem recebe), por isso nunca
  se contam registos: junta-se por jogo e por artigo e somam-se as quantidades
  (3 canecas a 3 pessoas = `3× Caneca → A, B, C`). Quantidade fraccionada (a
  parte de um prato partilhado) mostra-se `Costeletão (parte)`, nunca "0.33×".
- Período: **Por época** (corte a 15/jul, setas como nos cartões do consumo) ou
  **Sempre**. Abre na época actual; se essa estiver vazia e houver rodadas
  noutras, abre em Sempre. Ranking pelo total oferecido, com os jogos por
  baixo (`7/nov Moreirense · 5/out Braga · +N`, só o adversário: o "Sporting
  vs" é igual em todos); tocar numa pessoa abre o detalhe, tocar num jogo leva
  ao evento. Já mostrou o "recebeu" — saiu porque ninguém percebia o que era.
- **Armadilha já mordida:** o layout das linhas (`display`/`align-items`) fica
  fora da regra partilhada com `:hover`. Lá dentro, o `.rod-jogo:hover` ganhava
  ao `.rod-jogo` e, com o :hover colado do telemóvel, o detalhe "mexia-se".
- Os `onclick` vão por **índice** (`_rodLista`), nunca pelo nome.

## O que os outros lançam aparece sozinho (secção `REFRESCO`)
A mesa é escrita por várias pessoas ao mesmo tempo, mas a app só lia o servidor
no arranque: quem estivesse no ecrã do evento ficava com a lista de quando lá
entrou, e nem o refresh à página a trazia — recarregava a app, mas o GET ao
PostgREST era o mesmo URL de sempre e vinha da **cache do browser**. Daí o
`cache:'no-store'` em todas as leituras do `sbFetch()`: uma leitura nunca pode
vir da cache.
- **Só o evento que está no ecrã** (`refrescarEventoAtual`): três pedidos
  pequenos (a linha do evento, as ordens, as ofertas) e não a carga toda, que
  puxa pagamentos, divisões e configurações que não mudam a meio de um jogo.
- **Quando:** de 30 em 30s (`REFRESCO_MS`), quando a app volta à frente, quando
  a rede volta e ao entrar na página do evento (`mudarPagina`). O `refrescoTick`
  ignora um pedido se acabou de ler (5s), para os gatilhos não caírem uns em
  cima dos outros.
- **Nunca apanha ninguém a meio** (`_refrescoLivre`): com uma folha aberta, um
  painel/modal por cima, o cursor num campo ou uma gravação a caminho do
  servidor (`_sbEscritas`, contadas no `sbFetch`), o tick não corre. Recarregar
  o evento troca `amigos`, `menu`, `estado.ordens` e fecha a conferência da
  fatura — a meio de uma edição era deitar fora o que a pessoa estava a fazer.
- **Silencioso**, e só redesenha quando alguma coisa mudou mesmo
  (`_evAssinatura`, que deixa de fora as `dividas` e o que só existe deste lado).
- **`eventoDaBD()`** é o mapa linha-da-BD → evento, partilhado pela carga toda
  (`sbCarregarDados`) e pelo refresco: dois sítios a reconstruir o mesmo evento
  davam dois eventos diferentes à primeira coluna que faltasse.
- **`evRedesenharTudo()`** é a sequência de renders que o `navegarHistorico()` e
  o `sbiAbrirEvento()` já faziam à mão — é por passar por ela que sair e entrar
  no evento mostrava o que havia de novo. Carregar o evento só mexe na memória:
  **quem carrega um evento fora do arranque redesenha a seguir**, senão fica
  outra vez o ecrã de antes.

## Gravar: só o que mudou, e nunca num evento fechado (secção `GRAVAR SÓ O QUE MUDOU`)
**Caso que o pagou (25/11/2026):** o Mestre fechou a conta às 20:51:46 (divisão
gravada, notificações enviadas) e 16s depois o puxar-para-atualizar do admin
regravou o evento inteiro com a cópia que tinha de antes do fecho —
`total_fatura`, `pagador` e `fatura` voltaram a NULL. O telemóvel do Mestre
refrescou, viu a conta aberta, e ele fechou outra vez: segundo aviso a toda a
gente. O `sbGuardarEvento` mandava **tudo** o que o telemóvel tinha — todas as
colunas, todas as ordens e ofertas, e um *prune* que apagava no servidor as que
a cópia não conhecesse: com o admin e o substituto a lançar ao mesmo tempo, a
ordem de um apagava-se com a gravação do outro.
- **A fotografia** (`ev._srv`, `_sbFotografia`): uma versão (hash) de cada
  coluna e de cada ordem/oferta, tal como estão no servidor. Tira-se no
  `eventoDaBD()` (carga e refresco) e põe-se em dia peça a peça à medida que
  cada gravação passa. Gravar é mandar a **diferença**: só as colunas que
  mudaram; as ordens/ofertas novas ou alteradas (upsert) e as que **esta
  cópia** apagou (DELETE pelo id). O que outro telemóvel lançou não está nem na
  fotografia nem na cópia — não se lhe toca. Nada mudou = nenhum pedido. O
  prune por ausência acabou (o `sbSyncFilhos` ficou só para o diagnóstico).
- **A fotografia anda com a cópia de trabalho** (`estado._srv`, posto no
  `carregarEvento` e devolvido ao histórico no `salvarNoLocalStorage`). Se o
  refresco trocar a linha do histórico com uma folha aberta, a edição que sair
  dela compara-se com a fotografia de onde veio — com a nova, as ordens que os
  outros lançaram entretanto pareciam apagadas cá e iam-se.
- **Conta fechada = evento parado.** Fechada na fotografia → nem se tenta
  (`'fechada'`; o que mudou cá — ler a fatura para consulta — fica só neste
  telemóvel, sem aviso). Aberta cá → cada gravação leva
  `&total_fatura=is.null` (ou, se só mudam ordens, um GET a confirmar antes,
  `_sbContaAberta`); fechada no servidor → `_sbSemLinha()` confirma que o
  evento existe, relê-o (`refrescarEventoAtual({id, forcar})`), avisa e **não
  grava mais nada**. Sem essa confirmação, zero linhas era lido como "evento
  apagado" e a cópia local ia para o lixo; e se o evento existe aberto e mesmo
  assim não houve linha, é a RLS — erro, não purga.
- **Fechar vai em último:** primeiro o pagador e as ordens corrigidas pela
  fatura, por fim o `total_fatura` — também com a guarda, para não fechar por
  cima de quem fechou entretanto. Se alguém fechou primeiro, o
  `fecharComFatura` não grava a divisão nem avisa ninguém, e relê a divisão de
  quem fechou (`sbLerDivisao`).
- O `sbGuardarEvento` devolve `'ok'`, `'fechada'` ou `'apagado'`. As respostas
  da folha (`apenas`) só contam como gravadas com `'ok'`, senão revertem.
- **O refresco não troca o evento com uma gravação por sair ou a meio**
  (`_sbAutoSaveTimer`, `_sbGuardandoEvento`, também verificados quando a
  leitura chega): a resposta seria de antes da edição, e o auto-save a seguir
  compararia o servidor consigo próprio — a edição perdia-se.
- **Só reabrir pode pôr a conta a NULL**: `sbGravarReabertura()` (Reabrir,
  Desbloquear, Limpar evento) grava já, com `{reabrir:true}`, sem guarda. Um
  caminho novo que reabra a conta tem de passar por ela — o auto-save seria
  recusado e a conta voltava fechada no refresco seguinte.
- **O que disparava as gravações de cópias velhas** (e já não dispara):
  o puxar-para-atualizar gravava **sempre** antes de ler (o `_sbAutoSaveTimer`
  nunca voltava a null depois de disparar — foi este o de 25/11); e o
  `salvarPagamentos()` no fim do `sbCarregarDados()` e na migração do `init()`
  (que corre em qualquer arranque com uma conta fechada, porque as `dividas`
  vêm vazias do servidor) agendava o auto-save do evento inteiro 2s depois de
  cada carga. Esses dois passaram a `salvarPagamentosLocal()`: o auto-save nunca
  gravou pagamentos, só o evento.
- **O fecho só avisa quando ficou no servidor** (`fecharComFatura`): se o PATCH
  falha, a conta volta a aberta no ecrã (valor e pagador nos campos, basta
  carregar em Fechar outra vez) e **ninguém é notificado**; a notificação só sai
  com o evento e a divisão gravados. Antes avisava sempre — com a rede do
  estádio, "ficaste a dever" de uma conta que não tinha fechado.
- **O que continua possível:** duas pessoas a mexer na MESMA coisa (a mesma
  ordem, a mesma coluna) ao mesmo tempo — ganha a última. A conta fechada só é
  garantida por esta app: o servidor não recusa escritas a um evento fechado
  (só as `marcar_*`); uma versão antiga da app em cache ainda o podia fazer.

## Arranque sem rede: a cópia deste telemóvel, só de leitura
No estádio a app abria **vazia** (o `init()` só corria depois de TODOS os dados
chegarem, e o splash saía aos 6s por cima de uma página por desenhar) ou, sem
rede nenhuma, **no login** — a validação da sessão falhava e a sessão era
apagada. Secção `ARRANQUE SEM REDE` no `app.js`:
- Sem rede, ou sem resposta em `SB_ESPERA_ARRANQUE_MS` (3,5s), arranca com o
  localStorage (`sbArrancarComCopia` → `init()`), com a pílula `#sb-copia` no
  topo. Com rede boa não se vê nada disto: a carga chega antes.
- **`_sbCopiaLocal` = só leitura:** `podeEditarEvento()` e
  `podeAdicionarOrdemPropria()` dão false e o `sbFetch` corta as escritas (como
  no "ver como"). A cópia pode ter horas: gravá-la era o erro da secção acima.
  Passa a false dentro do `sbCarregarDados()`, no instante em que a memória
  deixa de ser a cópia — por isso **não pode haver `await` depois da
  reconstrução do histórico** lá dentro (o `init()` da cópia relê o
  localStorage e punha a cópia por cima do que acabou de chegar).
- A sessão só se apaga com um **4xx** do servidor (`sbValidarSessao`); sem
  resposta ou 5xx é falta de rede. O mesmo no `allowed_users`: sem resposta já
  não mostra "esta conta não tem acesso".
- Volta a tentar sozinha (`sbReligar`): rede de volta, app à frente, de 20 em
  20s, tocar na pílula e puxar-para-atualizar. Quando a carga chega,
  `sbRedesenharAposCarga()` — o `init()` não corre segunda vez (mudava a pessoa
  de página).
- `amigoUsers` fica em cache (`sb_amigo_users`) para a cópia saber quem é "tu".

## Armadilhas do CSS (já mordidas)
- **`input, select { appearance: none }`** (para os campos de texto) apaga o
  desenho nativo das **checkboxes**: elas mudam de estado mas ficam visualmente
  iguais — carrega-se e "não acontece nada". Qualquer checkbox nova precisa de
  `appearance: checkbox` e de desfazer padding/borda/fundo/cantos herdados (ver
  `.conv-row input`).
- **Texto pequeno dentro de um `button` herda o peso e a família do botão.**
  Uma legenda cinzenta debaixo de um título, dentro de um botão de lista, saía a
  600 e em Barlow Condensed como o título (ver `.ev-lrow-i span`, que repõe as
  duas). O mesmo vale para as classes: `.grow-row`/`.grow-ic` só existiam no
  mockup — usá-las na app deixou os botões a cair no `button` global, verdes,
  em maiúsculas e com os SVG sem tamanho (ícones gigantes).
- **O `button` global é UPPERCASE com `letter-spacing`.** Qualquer botão novo
  herda-o: as linhas dos quadrantes (que são botões) saíam em maiúsculas e os
  nomes dos artigos truncavam a meio. Botão que mostre um NOME (de artigo, de
  pessoa) precisa de `text-transform:none; letter-spacing:normal` — a mesma
  razão pela qual o `.sbi-tap` do ecrã inicial já os desfaz.
- **`hidden` não colapsa nada** dentro do ecrã inicial: `.sbi-list{display:flex}`
  é regra de autor e ganha ao `[hidden]` do browser — o bloco "mais N jogos"
  aparecia todo na mesma. Resolve-se com `.sbi-list[hidden]{display:none}` (já lá
  está); qualquer lista nova com `display` próprio precisa do mesmo par.
- **`display:grid` + `place-items:center` numa caixa de imagem parte o
  `max-height:100%`.** A linha do grid é dimensionada PELO item, por isso a
  percentagem fica cíclica e o browser ignora-a — o `object-fit` nunca chega a
  entrar. Um escudo alto (o Marítimo, com a faixa "Madeira") desenhava-se a
  30x75 numa caixa de 30x30, a transbordar e a parecer 22px descaído; um SVG
  com tamanho intrínseco pequeno ficava pequeno em vez de encher a caixa. Numa
  caixa de imagem usa **`display:flex`** e dá à `img` **`width:100%;
  height:100%;object-fit:contain`** — assim a caixa manda sempre, seja qual for
  o ficheiro (ver `.sbj-logo`/`.sbj-cico`, que recebem SVG de terceiros).
- **`button:disabled:hover { background:#0E7A4F }`** é o mesmo caso mas pior:
  com dois pseudo-classes (0,2,1) ganha até ao teu `.a-tua-classe:hover` (0,2,0),
  por isso um botão **trancado** acendia a verde ao ser tocado — e no telemóvel
  o `:hover` fica lá colado. O que resolve de vez é `pointer-events:none` no
  estado desativado (ver `.ev-barbtn:disabled`): sem ponteiro não há `:hover`,
  `:active` nem realce de toque, e ao carregar não acontece mesmo nada.
- **`button:hover { background:#0B6340 }`** ganha em especificidade a qualquer
  classe de botão que definas, e no telemóvel o `:hover` fica colado depois do
  toque — o botão fica verde escuro com o texto ilegível. Neutraliza sempre com
  uma regra `.a-tua-classe, .a-tua-classe:hover { … }`. No ecrã inicial há um
  bloco só para isto (`.sbi-tap:hover` e uma linha por cartão, logo a seguir):
  **cartão novo = linha nova lá**, e a ordem conta — `.sbi-tap:hover` e
  `.sbi-open:hover` têm a mesma especificidade e ganha a última.

## O registo central de acessos ao Gemini (schema `ia_uso`)
Esta app chama o Gemini numa função só, mas não é a única: são **seis** no
mesmo projeto Supabase, por nove Edge Functions. O schema **`ia_uso`** é
uma linha por chamada (app, função, modelo, tokens, custo estimado,
duração, quem, erro), para a pergunta *"quanto é que isto custa ao todo?"*
ter onde ser respondida.

**A secção canónica é a do `CLAUDE.md` da WineCatalog** — a fonte de
verdade do schema é o `db/ia_uso.sql` desse repo. Aqui fica só o que é
preciso saber para não partir nada:

- **Um 200 com o corpo VAZIO não é resposta, e não pode passar por
  sucesso.** O modelo gasta o orçamento a pensar e não escreve uma letra —
  HTTP 200, `candidatesTokenCount: 0`. Aqui já dava erro — o que faltava era dizer PORQUÊ: chamava-se "resposta ilegível" a um caso em que não houve texto nenhum. Agora o corpo lê-se DENTRO do
  ciclo dos modelos (um vazio passa ao seguinte) e, se nenhum escrever,
  fecha em **erro** com o `finishReason` à frente. A lição inteira, com o
  caso que a pagou, está no `CLAUDE.md` da WineCatalog ("O 200 vazio").
- **Daqui escreve a `fatura-restaurante.ts`** (`app: "splitbill"`), e é a
  ÚNICA coisa que a `fatura-restaurante` regista: ao contrário das funções
  das apps de vinhos, esta nunca teve um `sync_log` próprio. É este o único
  rasto do que gasta — e do que falha.
- Por isso a `registarIaUso()` é chamada em **seis** sítios (sobrecarga,
  erro do Gemini, resposta ilegível, sucesso, timeout, exceção) em vez de
  um só, e o `emailAutorizado()` passou a devolver também o email, para o
  registo saber quem chamou.

- **Cada linha grava a `funcionalidade`** (11/10/2026) — a chave curta da
  coisa que a pessoa fez, para o painel da AI-API-Control dar o custo médio
  por funcionalidade dentro de cada app. Um pedido recusado antes de se
  saber o que era grava `entrada`; nada de linhas `pedido` no `ia_uso`. O
  contrato inteiro está no `db/README.md` da AI-API-Control. **O SQL de lá
  (`db/funcionalidades.sql`) corre ANTES do deploy**: sem a coluna, o
  INSERT é recusado e o `try/catch` engole a linha em silêncio.
- **Nunca deita abaixo o trabalho que estava a ser feito**: vive num
  `try/catch` que engole tudo — é registo, não é o trabalho.
- **E é essa mesma regra que o faz falhar em SILÊNCIO quando está mal
  configurado.** Já aconteceu: sem os GRANTs do `db/ia_uso.sql`, os INSERTs
  levavam 403 e a tabela ficava a zero linhas sem um erro em lado nenhum.
  Se `ia_uso.registos` estiver vazia, confere **(1)** se `ia_uso` está nos
  *Exposed schemas* do painel e **(2)** se o bloco de GRANTs correu — só
  depois desconfia do código.
- **Não há migração a correr deste lado** e nada aqui depende disto: se o
  schema `ia_uso` não existir, estas funções comportam-se exatamente como
  antes.

## O ecrã que se vê: o teclado e o iOS 26 (`teclado.js`)
No iPhone (Safari, Chrome ou a app instalada — todos usam o WebKit) o teclado
fica por cima da página em vez de a encolher, e o que é `position:fixed`
arruma-se pelo ecrã inteiro: uma folha colada ao fundo ficava por trás do
teclado, com o campo onde se escreve. Depois de o teclado fechar, o iOS 26
às vezes deixa ainda o ecrã desviado (`visualViewport.offsetTop` não volta a 0).
O `teclado.js` segue a parte visível e liga no `<html>` as classes `vv-segue`
(as duas discordam), `teclado-aberto` e `ecra-desviado` (sem teclado, há mais
de 300 ms), com `--vv-top`, `--vv-h` e `--vv-bottom` (a altura do teclado). O
fim do `style.css` usa-as para cada superfície fixa.
- **Folha nova que sobe de baixo** (um `<div id="page-…" style="position:fixed;inset:0;…">`
  com o painel lá dentro) → leva `class="pg-folha"`, como as outras sete; o
  painel é o primeiro `div` lá dentro. Sem isso fica atrás do teclado.
- **Outra coisa fixa nova** (janela, barra, botão a boiar) → uma linha na secção
  "O ecrã que se vê" do `style.css`: as janelas em `html.vv-segue`, as barras e
  botões só em `html.ecra-desviado`.
- Testado no Chromium com o `visualViewport` a fingir o teclado e o desvio; num
  iPhone a sério, ainda não. A Garrafeira tem a mesma correção, escrita à parte.

## Regras técnicas (não partir a app)
- `app.js` carrega como `<script src>` **normal, NÃO module** — há `onclick="…"` no HTML, logo as funções têm de ser **globais**. Não converter para módulo.
- **PWA/cache:** se mexeres em `app.js`, `style.css` ou `index.html`, **sobe `CACHE_VERSION` no `sw.js`** (ex.: `v5` → `v6`). Estes três já são *network-first* (atualizam sozinhos), mas o bump garante que ninguém fica com versão velha.
- **Supabase:** schema `splitbill`. A chave no topo do `app.js` é a **`anon` (pública, por design)**, protegida por RLS + login Google. **Não é bug nem risco — não a "corrijas" nem a escondas.** Acesso controlado por funções `is_allowed()`/`is_admin()`/`pode_editar_*()` no servidor.

## Deploy
GitHub Pages a partir de `main`. Um push para `main` publica (caminho do site: `/SplitBill/`).

## Fluxo de branches (importante)
**Antes de QUALQUER pedido que vá gerar commits** (não só no início da sessão — sempre, a cada novo pedido), corre primeiro esta verificação, antes de editar ficheiros:
- `git fetch origin main` e vê se os commits do branch de trabalho atual já estão na main (`git branch --merged origin/main` / `git log origin/main..HEAD`).
- **Se já foi merged →** cria um **branch novo** com sufixo incrementado (ex.: `…-v2` → `…-v3`) a partir da `origin/main`. O utilizador não consegue voltar a fazer merge de um PR já merged.
- **Se ainda NÃO foi merged →** continua a trabalhar **no mesmo branch**.

**Isto aplica-se mesmo quando o branch vem fixado pelo harness/tarefa.** Se o branch indicado já estiver merged, cria à mesma o branch incrementado e avisa o utilizador — a regra "não fazer push para outro branch" não impede criar o branch sancionado pelo fluxo (incrementado). Em caso de dúvida, pergunta.
