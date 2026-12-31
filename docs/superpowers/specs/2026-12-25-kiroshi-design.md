# Kiroshi: design

> Status: aprovado em 25/12/2026. Plano: [2026-12-25-kiroshi.md](../plans/2026-12-25-kiroshi.md).
> Revisão proposta junto com o plano: o status do Claude Code vem do aviso padrão de terminal (OSC 7501), sem servidor local. Ver "De onde vem cada informação".
> Referência visual: [protótipo clicável](../../prototipo.html), também em https://claude.ai/artifact/DRWdYzxXTJ9kWXUXv5t35D (privado).

## Intenção

Quem desenvolve mais de uma coisa ao mesmo tempo acaba com várias sessões de IA abertas, mais o front, o back, os testes e um terminal solto. Em abas, isso some de vista: você perde o que estava fazendo, qual terminal é de qual tarefa e quem está esperando resposta.

O Kiroshi é um app de macOS que põe todos esses terminais numa mesa com zoom, juntos por feature. De longe você vê o estado de tudo; de perto, trabalha normalmente.

## Objetivos

- Terminais reais, livres numa mesa com zoom, que podem ser movidos e redimensionados.
- Grupos por feature, que juntam terminais de repositórios diferentes.
- Servir para qualquer CLI. O Claude Code tem status mais detalhado, mas nada na interface é exclusivo dele.
- Saber quem precisa de você sem abrir terminal por terminal, inclusive com o app em segundo plano.
- Fechar e reabrir o app sem remontar a mesa.
- Visual mínimo: tons neutros e uma única cor de destaque, que sempre quer dizer "precisa de você".

## Fora do escopo da primeira versão

- Linux. A lógica nasce separada da tela para facilitar, mas a interface terá que ser refeita.
- Worktrees, painel de git, editor de código e navegador embutido.
- Processos que continuam vivos com o app fechado.
- Sincronização entre máquinas, mais de uma mesa e mais de uma janela.
- Notarização da Apple e Mac App Store.

## Anti-objetivos

- Virar uma IDE ou um painel cheio de números.
- Usar a cor de destaque para enfeite. Se tudo é laranja, nada chama atenção.
- Rodar comando sem o usuário pedir, principalmente ao reabrir o app.
- Responder permissões no lugar do usuário ou alterar a configuração global de alguma ferramenta.
- Copiar código do Claude Code Manager. Ele é inspiração e, em 25/12/2026, não tinha licença.

## Abordagens consideradas

| Tema | Opções | Escolha |
|---|---|---|
| Ponto de partida | Do zero, fork do Claude Code Manager, contribuir com o Horizon | **Do zero** (decisão do autor) |
| Tecnologia | Tauri + Svelte, Electron, Swift nativo | **Swift nativo** (decisão do autor): o uso é no Mac. Custo aceito: refazer a interface para o Linux |
| Terminal | SwiftTerm, motor do Ghostty (libghostty) | **SwiftTerm** (proposta): MIT, ativo, já traz a view para AppKit e o processo local. A API do Ghostty para embutir o terminal completo ainda não parece estável |
| Status dos agentes | Servidor local que recebe hooks HTTP, aviso padrão de terminal (OSC 7501) | **OSC 7501** (proposta, revisada no plano): o Claude Code já envia sem configurar nada, o SwiftTerm já entende e serve para qualquer CLI. Evita porta aberta, token e lista de hooks |
| Tela | Só SwiftUI, só AppKit, os dois | **Os dois** (proposta): AppKit na mesa e nos terminais, que exigem controle fino de mouse e desenho; SwiftUI na lateral, menus e formulários |

## Comportamento

### Mesa

- Arrastar o fundo move a mesa. A pinça ou ⌘ + rolagem dá zoom, de 15% a 160%.
- **Duplo clique no fundo** abre um terminal no ponto clicado. No fundo de um grupo, abre dentro dele. Só vale se os dois cliques forem no fundo, e não faz nada com um terminal ampliado.
- A rolagem move a mesa, exceto sobre o terminal em foco, onde rola o histórico dele.
- **Abaixo de 70% de zoom**, cada terminal vira um cartão com nome, pasta, status e a última linha. Clicar no cartão leva até ele.
- "Ver tudo" enquadra a mesa inteira.
- Temas claro e escuro, com troca em um clique. Sem escolha, segue o sistema.

### Terminais

- Um terminal novo tem 80 colunas por 24 linhas. O zoom não muda colunas nem linhas; só o tamanho da janela muda.
- Redimensiona por qualquer borda ou canto, que também se pega um pouco por fora. Os vizinhos abrem espaço e voltam se você encolher no mesmo gesto. A borda gruda onde um vizinho termina, ou no espaço normal até ele; longe disso, anda de 10 em 10.
- **Um sobre o outro:** usar, arrastar ou redimensionar um terminal o traz para a frente, também de longe. Quando dois se sobrepõem, o menu oferece "Trazer para a frente" e "Enviar para trás". A ordem fica salva, e não entra no desfazer. Se o menu deixa o terminal em uso atrás de outro, ele perde o foco, e ao reabrir o app continua atrás e sem foco: ninguém digita num terminal escondido.
- **Duplo clique no título amplia** o terminal para ocupar a mesa toda. Outro duplo clique, ou ⌘↩, devolve ao lugar. Esc não serve para isso no app real, porque é tecla de uso do Claude, do vim e de outros.
- **Duplo clique no canto inferior direito**, o mesmo que redimensiona, aumenta o terminal no lugar, dentro do grupo, e os vizinhos abrem espaço. Outro duplo clique volta ao tamanho anterior e devolve os vizinhos, menos os que você moveu nesse meio-tempo. O tamanho maior é 1,6 vez o atual, com mínimo de 640 × 420. Redimensionar à mão passa a valer como o novo tamanho normal.
- Ao lado do nome aparece a pasta atual, relativa à pasta de projetos: `loja-api`, `painel/src`.
- Fecha com ⌘W, com o `×` do título ou saindo do shell (`exit` ou Ctrl+D). Com comando rodando, ⌘W e o `×` pedem confirmação. Se era o terminal em uso, o foco vai para o último usado do mesmo grupo.

### Botão +

- Abre "Terminal", os atalhos do usuário, "Criar atalho" e "Reabrir o último fechado".
- Um atalho tem **nome e comando**. O comando roda dentro do shell: quando termina, o terminal continua aberto.
- O terminal abre na última pasta usada no grupo atual. Fora de grupo, na última pasta usada na mesa.
- Pasta fixa vai no comando: `cd ~/Projetos/loja-web && npm run dev`.
- Na primeira abertura, a lista traz Claude e Codex se estiverem instalados.

### Grupos

- Botão direito no terminal, ou `⋯`: ampliar, pausar ou retomar, pausar ou retomar todos do grupo, criar grupo, mover para outro, tirar do grupo, renomear, duplicar e fechar.
- Shift + clique seleciona vários para agrupar de uma vez.
- Arrastar para dentro ou para fora do grupo também funciona. Solto sobre outro do grupo, o terminal fica onde está e os outros abrem espaço; um que estava bem embaixo vai para o lugar que ele deixou, ou o mais perto possível. Fora de grupo, os terminais podem ficar um sobre o outro.
- No grupo: novo terminal, renomear, pausar tudo, retomar tudo e desagrupar.
- Um grupo sem terminais deixa de existir.
- Desfazer vale para posição, tamanho, grupo e nome. Não vale para processos: um terminal fechado volta por "Reabrir o último fechado", com shell novo na mesma pasta.

### Status

| Status | Quando | Precisa de você |
|---|---|---|
| Parado | Shell esperando comando | Não |
| Rodando | Há um comando em execução | Não |
| Trabalhando | Um agente está respondendo | Não |
| Pede permissão | O agente precisa de autorização | **Sim**, até ser respondido |
| Esperando você | O agente terminou ou chamou sua atenção | **Sim**, até você abrir o terminal |
| Falhou | O comando terminou com erro | **Sim**, até você abrir o terminal |
| Pausado | O processo foi encerrado e pode voltar | Não |

"Falhou" só vale para comando que veio de atalho ou durou mais de 10 segundos, e nunca quando você mesmo interrompeu com Ctrl+C. Sem essa regra, um `grep` sem resultado acenderia o laranja.

O botão "N esperando você" leva ao próximo da fila.

### Reabrir como estava

- Voltam grupos, posições, tamanhos, nomes, pastas, zoom e tema.
- Cada terminal abre um shell na pasta onde estava. **Nenhum comando roda sozinho.**
- Onde havia comando rodando, aparece o botão "Rodar `npm run dev`". Um `cd pasta` no começo do comando, seguido de `&&` ou `;`, não entra no botão, porque o terminal já abre na pasta certa. Um comando entre parênteses volta inteiro, porque o `cd` de dentro não muda a pasta do terminal. Comando digitado com espaço na frente não é salvo, como no histórico do zsh. No Claude Code, "Retomar conversa".
- Se o próprio programa disser como voltar, o botão vira "Retomar `codex`" e segue o que ele pediu. Parar o mouse sobre o botão mostra o comando inteiro.
- O texto que estava na tela não é salvo, porque pode conter senhas e tokens.
- "Retomar tudo" no grupo aciona os botões daquele grupo.
- Pausar, um terminal ou o grupo inteiro, usa o mesmo mecanismo: encerra os processos e deixa o botão.

### Notificações

- Só com o app em segundo plano e só quando um terminal **passa a** precisar de você.
- Mostra o nome do terminal, o status e o grupo, por exemplo "Claude pede permissão · Exportar pedidos em CSV". Não mostra o conteúdo do terminal.
- Clicar traz o app para a frente e vai direto ao terminal.
- A permissão é pedida ao macOS no primeiro aviso, não ao abrir o app. Se for negada, o resto funciona igual.

### Teclado

| Atalho | Ação |
|---|---|
| ⌘T | Novo terminal |
| ⇧⌘T | Reabrir o último fechado |
| ⌘W | Fechar terminal |
| ⌘↩ | Ampliar ou voltar |
| ⌘0 | Ver tudo |
| ⇧⌘A | Próximo que espera você |

## Arquitetura

Pacote SwiftPM com um `build.sh` que monta o `.app`, como no Scouter para macOS. Mínimo: macOS 14.

```
kiroshi/
├─ Package.swift
├─ build.sh
├─ Sources/
│  ├─ KiroshiCore/     # lógica pura, sem AppKit
│  ├─ KiroshiSystem/   # shell, processos e arquivos
│  └─ Kiroshi/         # telas (AppKit + SwiftUI)
└─ Tests/
```

| Parte | Responsabilidade | Depende de |
|---|---|---|
| `KiroshiCore` | Mesa, grupos, atalhos, geometria do redimensionamento, câmera, regras de status, escolha da pasta, desfazer | Só Foundation |
| `KiroshiSystem` | Iniciar e encerrar shells, integração com o zsh, salvar e ler o estado, guardar o id da conversa do Claude Code | `KiroshiCore` |
| `Kiroshi` | Desenhar e tratar mouse e teclado | Os dois e SwiftTerm |

O SwiftTerm fica atrás de um protocolo próprio (`TerminalSurface`), usado em um único lugar. Trocar de motor depois não deve mexer no resto.

### De onde vem cada informação

**Shell.** Cada terminal roda o shell de login do usuário. No zsh, o app aponta `ZDOTDIR` para um arquivo seu, que carrega a configuração normal do usuário e acrescenta quatro coisas:

1. Aviso da pasta atual sempre que ela muda (OSC 7), menos dentro de `( )` e `$( )`, onde a pasta do terminal continua a mesma. Vai direto ao terminal, para não cair no arquivo de um comando com a saída redirecionada.
2. Aviso de início e fim de comando, com código de saída (OSC 133). Se o comando usa um alias que cita `claude`, vai junto a versão expandida, que só serve para reconhecer a conversa e nunca é salva.
3. Uma função `claude` que chama o `claude` de verdade com `--settings <arquivo do app>`. Ela não é criada se o usuário já tiver uma função com esse nome, e não interfere se ele passar o próprio `--settings`.
4. Uma função `_kiroshi_resume`, que o botão digita para trazer de volta um programa que pediu isso.

Cada aviso leva uma senha sorteada para aquele terminal, que só o shell conhece. Sem ela, um texto na tela ou um servidor acessado por `ssh` poderia se passar pelo shell e trocar o comando que o botão oferece para rodar.

Nenhum arquivo do usuário é alterado. Em outros shells o terminal funciona, mas o app só distingue "Parado" de "Rodando", pelo processo em primeiro plano.

**Agentes.** O status vem do Program Status Protocol (OSC 7501), um aviso que o próprio programa escreve no terminal. O Claude Code envia desde a versão 2.1.295, sem configuração. Qualquer CLI que use o mesmo aviso ganha o mesmo tratamento.

| Aviso | Efeito |
|---|---|
| `working` | Trabalhando |
| `blocked` com `kind=permission` | Pede permissão |
| `blocked` de outro tipo, `done`, `error` | Esperando você |
| `idle` | Parado |
| `clear`, ou o comando terminou | Volta ao status do shell |

O app só observa e nunca decide uma permissão. Os botões "Permitir" e "Negar" do protótipo representam a pergunta que o próprio Claude Code mostra no terminal.

**Retomar conversa.** O arquivo passado em `--settings` tem um único hook, `SessionStart`, que grava o id da conversa em um arquivo do Kiroshi. Ele dispara ao abrir, retomar e limpar a conversa, então o id está sempre atual. O botão roda `claude --resume <id>`; sem id conhecido, roda `claude --continue`. As opções digitadas não são repetidas: o Claude Code já restaura o modelo da conversa, mas não opções como `--mcp-config`, `--add-dir` e `--dangerously-skip-permissions`. Os hooks do próprio usuário continuam valendo.

**Retomar qualquer programa.** Um programa diz como voltar pelo Program Resume Protocol (OSC 7577, revisão 0.6), sem que o app precise conhecê-lo. O pedido vale mais que o comando digitado, e some quando o programa retira o pedido ou termina. O Claude Code ainda não usa esse aviso, por isso "Retomar conversa" continua existindo.

- **Quem pode pedir.** O pedido vem assinado com uma segunda senha, em `OSC7577_TOKEN`. Ela é separada da senha do shell porque os programas precisam ler esta. Além da assinatura, o pedido tem de ser recente e vir de um processo daquele terminal.
- **Vários programas abertos.** Há um pedido por processo, guardado enquanto ele estiver aberto, mesmo suspenso com Ctrl+Z ou em segundo plano. O botão usa o de quem está com o teclado, e isso quem diz é o sistema, não o texto digitado: `fg`, `%1` e um alias dão no mesmo. Se um programa roda dentro de outro, vale o de fora. Dentro do Claude Code nenhum pedido vale, porque o app já sabe retomar a conversa. Ao pausar, o app encerra também os suspensos que oferece retomar, para não abrir a mesma sessão duas vezes.
- **Como volta.** Os argumentos nunca são digitados, porque o shell os leria como código. O app grava pasta e argumentos em `programs/<terminal>`, que só o usuário lê, e digita `_kiroshi_resume`. A função lê o arquivo, apaga e roda o programa. Os itens são separados pelo caractere nulo, o único que o nome de uma pasta não pode ter. Até o programa falar de novo, só ele pode mudar o que estava salvo. Se foi aberto por um script, o app o reconhece pelo nome.
- **Quando não oferece.** Se a pasta pedida não existe mais, o app avisa e volta a oferecer o comando digitado. Quando o programa não pediu pasta, a que ele usava é só uma preferência. Fora do zsh não há `OSC7577_TOKEN`, então os programas nem pedem. O que foi aberto por um comando com espaço na frente nunca é salvo, nem depois de um `fg`.
- **O que fica no arquivo da mesa.** Um campo opcional por terminal. Mesas antigas abrem sem mudança, e uma versão antiga do app ignora o campo.

**Outras CLIs.** Sinal sonoro do terminal (bell) ou notificação por sequência de escape (OSC 9 e 777) viram "Esperando você" quando o terminal não está em foco. São ignorados em terminais que já usam o OSC 7501. Também são ignorados os avisos internos do plugin do Warp (`warp://`) e as barras de progresso (OSC 9;4), que não pedem atenção. "Pede permissão" só existe para ferramentas que avisem isso.

### Dados

- `~/Library/Application Support/Kiroshi/state.json`, com número de versão e gravação atômica, salvo pouco depois de cada mudança e ao sair.
- Se o arquivo estiver corrompido, ele é renomeado e guardado, e o app abre com a mesa vazia e um aviso.
- Uma cópia do app por vez, garantida por uma trava em `desk.lock`. A segunda avisa, traz a primeira para a frente e fecha, sem tocar em nenhum arquivo. Se você fechar a primeira com o aviso na tela, a segunda abre.
- Nada sai da máquina. Sem telemetria e sem chamadas a modelos.

### Encerramento

Sair com algo rodando pede confirmação e lista o que será encerrado. Cada terminal recebe SIGHUP no grupo de processos e, se ainda existir depois de 3 segundos, SIGKILL. O que encerrar é anotado com o terminal ainda aberto, porque o número dele passa para o próximo que abrir.

## Riscos

| Risco | Como tratar |
|---|---|
| Vários terminais reais com zoom ficarem lentos ou borrados | Entrega 0, antes de qualquer código do app |
| Claude Code antigo, dentro do tmux ou com `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` não informar status | O terminal mostra "Rodando" e ainda aceita o sinal sonoro. O README explica |
| Configuração de zsh incomum conflitar com a integração | Opção para desligar a integração; o terminal segue funcionando |
| Sem assinatura da Apple, o macOS bloquear a primeira abertura ou pedir a permissão de notificação de novo a cada build | Instruções no README. Avaliar assinatura paga só se houver usuários |
| Mudanças no SwiftTerm | Versão fixada e uso isolado atrás de `TerminalSurface` |

## Entregas

A primeira versão é a soma das entregas 1 a 6. Cada uma termina com o app utilizável.

### 0. Teste descartável

Uma janela com 10 terminais reais, 3 deles com saída contínua, e zoom por pinça. Este código é jogado fora.

Passa se:
- o zoom e o arraste não tiverem engasgo visível, com medição no Instruments;
- o texto estiver nítido em 100%;
- selecionar texto com o mouse funcionar fora de 100%;
- `claude`, `vim` e `top` funcionarem normalmente.

**Resultado (26/12/2026, MacBook Air, tela de 60 Hz):** aprovado. 10 terminais de 81 × 26, zoom e arraste por 10 s.

| Técnica | Quadros acima de 33 ms | Percentil 95 | CPU do app |
|---|---|---|---|
| Câmera por `bounds`, CoreGraphics | 0,18% | 22,0 ms | 62% |
| **Câmera por `bounds`, Metal** | **0%** | **16,7 ms** | **23%** |
| `NSScrollView` com ampliação, Metal | 0% | 16,7 ms | 20% |

Escolha: câmera por `bounds` com Metal, porque a mesa não tem tamanho fixo. O CPU é praticamente igual ao do `NSScrollView`. Com `metalScaleFactorOverride` acompanhando o zoom, o texto fica nítido em 70%, 100% e 160%, e a seleção com o mouse acerta nos três. Se o Metal não estiver disponível, o app usa CoreGraphics.

### 1. Terminais na mesa

Mesa, zoom, cartões, `+` com "Terminal", mover, redimensionar empurrando os vizinhos, **ampliar com duplo clique no título**, **aumentar no lugar com duplo clique no canto**, pasta visível, temas.

- Dado um terminal em `painel`, quando abro outro, então ele abre em `painel`.
- Dado um terminal ampliado, quando dou duplo clique no título, então ele volta à mesma posição e tamanho.
- Dado um terminal num grupo, quando dou duplo clique no canto, então ele cresce sem cobrir os vizinhos nem sair do grupo; com outro duplo clique, tudo volta às posições de antes.
- Dado que aumentei um terminal sobre o vizinho, então nenhum fica por baixo do outro.

### 2. Grupos e atalhos

Botão direito, seleção múltipla, arrastar para dentro e para fora, lista lateral, criar, editar e remover atalhos, desfazer.

- Dado um atalho `claude`, quando o escolho no `+`, então abre um terminal já com o Claude Code iniciado.
- Dado que o comando do atalho terminou, então o terminal continua aberto no shell.

### 3. Reabrir como estava

Salvar e restaurar a mesa, botões de rodar de novo, pausar e retomar.

- Dado um grupo com front e back rodando, quando fecho e abro o app, então os dois estão no lugar, na pasta certa e **sem nada rodando**, com o botão para rodar.
- Dado um programa que disse como voltar, quando fecho e abro o app e clico em "Retomar", então ele abre com os argumentos que pediu, sem que o shell os interprete.
- Dado um `state.json` corrompido, quando abro o app, então ele abre vazio, avisa e preserva o arquivo antigo.

### 4. Status

Integração com o zsh, OSC 7501 dos agentes, bell das outras CLIs, botão "N esperando você" e "Retomar conversa".

- Dado o Claude pedindo permissão, então o terminal, a lista e o contador ficam laranja.
- Dado que interrompi um comando com Ctrl+C, então ele não aparece como "Falhou".
- Dado um terminal "Esperando você", quando o abro, então ele sai da fila.

### 5. Notificações

- Dado o app em segundo plano, quando um terminal passa a esperar, então chega uma notificação; ao clicar, vou direto a ele.
- Dado o app em primeiro plano, então nenhuma notificação aparece.

### 6. Publicação

Ícone, instalador `.dmg` para arrastar o app para Aplicativos, README em português com imagens, licença MIT, CI com build e testes no macOS e uma Release com o instalador.

O README informa que o nome é uma referência a Cyberpunk 2077, sem ligação com a CD Projekt Red, e não usa arte nem logotipo do jogo. Também credita o Claude Code Manager como inspiração.

## Testes

- `KiroshiCore`: testes unitários da geometria, grupos, pasta, status, desfazer e leitura do estado salvo.
- `KiroshiSystem`: shells reais em pasta temporária e um `claude` falso que envia os avisos. Os testes nunca rodam o Claude de verdade nem leem `~/.claude`.
- Interface: roteiro manual por entrega, com os critérios acima.

## Decisões que tomei e você pode mudar

1. Os seis atalhos de teclado.
2. "Falhou" só para atalhos ou comandos com mais de 10 segundos.
3. O texto da tela não é salvo ao fechar.
4. Os processos morrem com o app. Mantê-los vivos pediria um serviço em segundo plano, bem mais complexo.
5. Uma janela e uma mesa só.
6. macOS 14 como mínimo e licença MIT, como nos seus outros projetos.
7. Interface só em português na primeira versão.
