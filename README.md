# Kiroshi

Todos os seus terminais numa mesa com zoom, agrupados por tarefa. App nativo para macOS, em Swift.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/imagens/mesa-escura.png">
  <img alt="Três terminais reais no grupo &quot;Zoom da mesa&quot;: código no vim, histórico do git e um servidor local" src="docs/imagens/mesa-clara.png">
</picture>

Quem desenvolve mais de uma coisa ao mesmo tempo conhece a cena: várias sessões de IA, front, back, testes e um monte de abas iguais. O Kiroshi coloca tudo numa mesa só. De longe, você vê o que está aberto e em qual tarefa. De perto, trabalha normalmente.

Funciona com Claude Code, Codex, `vim`, `npm run dev` ou qualquer outro comando: cada janela é um terminal de verdade.

## Instalar

Precisa de macOS 14 ou mais novo. Funciona em Macs com Apple Silicon e Intel.

1. Baixe o `Kiroshi.dmg` na [última versão](https://github.com/Otaviofachin/kiroshi/releases/latest).
2. Abra o arquivo e arraste o Kiroshi para **Aplicativos**.
3. Abra pela pasta Aplicativos ou pelo Spotlight.

**Na primeira vez o macOS bloqueia a abertura**, porque o app não tem a assinatura paga da Apple. Tente abrir uma vez, vá em **Ajustes do Sistema → Privacidade e Segurança** e clique em **Abrir Mesmo Assim**. Se preferir não confiar num arquivo pronto, [compile você mesmo](#desenvolvimento).

## Como usar

| Para | Faça |
|---|---|
| Abrir um terminal | ⌘T, ou o **+**, que também guarda seus atalhos (nome e comando) |
| Andar pela mesa | Arraste o fundo; pinça ou ⌘ + rolagem dá zoom; ⌘0 mostra tudo |
| Ocupar a janela toda | Duplo clique no título, ou ⌘↩ |
| Aumentar no lugar | Duplo clique no canto inferior direito |
| Agrupar | Botão direito no terminal, ou Shift + clique em vários |
| Entrar ou sair de um grupo | Arraste o terminal para perto ou para longe dele |
| Desfazer | ⌘Z, para posição, tamanho, nome e grupo |
| Ir ao próximo que espera você | ⇧⌘A, ou um clique em "2 esperando você" na barra |
| Voltar ao que estava fazendo | Abra o app: a mesa volta igual, e um botão roda de novo o que estava rodando |
| Liberar memória | Botão direito no grupo, **Pausar tudo**. **Retomar tudo** traz de volta |

## Quem está esperando você

Cada terminal mostra o que está fazendo. A cor de destaque só aparece em quem precisa de você.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/imagens/status-escuro.png">
  <img alt="A mesa vista de longe, com dois grupos: um terminal pede permissão, outro espera você e os demais trabalham" src="docs/imagens/status-claro.png">
</picture>

| Status | Quer dizer |
|---|---|
| Parado | Nada rodando, ou um agente que você já viu |
| Rodando | Um comando qualquer em andamento |
| Trabalhando | O agente está trabalhando |
| **Pede permissão** | O agente só continua com a sua resposta |
| **Esperando você** | O agente terminou, ou o terminal tocou o sinal sonoro |
| **Falhou** | Um atalho falhou, ou um comando de mais de 10 segundos |
| Pausado | O processo foi encerrado; um botão traz de volta |

Com o app em segundo plano, quem passa a precisar de você gera um aviso do macOS. O aviso leva o nome do terminal e do grupo, nunca o conteúdo.

O Claude Code informa o próprio status ao terminal, sem configuração. Ele aparece só como "Rodando" se for anterior à versão 2.1.295, se estiver dentro do tmux ou com `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1`. Outras ferramentas chamam pelo sinal sonoro ou pelas notificações padrão de terminal (OSC 9 e 777).

## O que fica guardado

A mesa fica em `~/Library/Application Support/Kiroshi/state.json`, que só o seu usuário lê: posições, nomes, pastas, atalhos e o último comando de cada terminal. O texto da tela nunca é salvo. Um comando digitado com espaço na frente também não, como no histórico do zsh. Nada sai do seu computador.

## Se algo der errado com o seu zsh

Para saber a pasta e o comando de cada terminal, o Kiroshi carrega um pequeno complemento junto com o seu zsh, sem alterar nenhum arquivo seu. Se ele conflitar com a sua configuração, desligue e reabra o app:

```bash
defaults write io.github.otaviofachin.kiroshi shellIntegration -bool false
```

Os terminais continuam funcionando, sem o botão de rodar de novo e sem o status "Falhou".

## Desenvolvimento

Precisa do Xcode 26 ou mais novo.

```bash
git clone https://github.com/Otaviofachin/kiroshi.git
cd kiroshi
./build.sh && open build/Kiroshi.app   # só para este Mac
./build.sh --dmg                       # instalador para qualquer Mac
swift test --parallel
```

`KiroshiCore` tem as regras da mesa, sem depender do macOS. `KiroshiSystem` cuida do shell e dos processos. `Kiroshi` é o app. O [documento do projeto](docs/superpowers/specs/2026-12-25-kiroshi-design.md) explica as decisões.

Para trocar o ícone, edite `Resources/AppIcon.svg` e `Resources/AppIconSmall.svg` (o desenho simples, usado até 32 pixels) e rode `swift Resources/make-icon.swift`.

## Créditos

- O terminal é o [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), de Miguel de Icaza.
- A ideia de juntar sessões por tarefa veio do [Claude Code Manager](https://github.com/Pedro-B-Siqueira/claude-code-manager).
- O nome é uma referência aos olhos cibernéticos de Cyberpunk 2077. O projeto não tem ligação com a CD Projekt Red e não usa nada do jogo.

Licença [MIT](LICENSE).
