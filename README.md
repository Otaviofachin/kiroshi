# Kiroshi

Todos os seus terminais numa mesa com zoom, agrupados por tarefa. App nativo para macOS, em Swift.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/imagens/mesa-escura.png">
  <img alt="Três terminais reais no grupo &quot;Zoom da mesa&quot;: código no vim, histórico do git e um servidor local" src="docs/imagens/mesa-clara.png">
</picture>

Quem desenvolve mais de uma coisa ao mesmo tempo conhece a cena: várias sessões de IA, front, back, testes e um monte de abas iguais. O Kiroshi coloca tudo numa mesa só. De longe, você vê o que está aberto e em qual tarefa. De perto, trabalha normalmente.

Funciona com Claude Code, Codex, `vim`, `npm run dev` ou qualquer outro comando: cada janela é um terminal de verdade.

## Como usar

Precisa de macOS 14 ou mais novo e do Xcode instalado.

```bash
git clone https://github.com/Otaviofachin/kiroshi.git
cd kiroshi
./build.sh && open build/Kiroshi.app
```

| Para | Faça |
|---|---|
| Abrir um terminal | ⌘T, ou o **+**, que também guarda seus atalhos (nome e comando) |
| Andar pela mesa | Arraste o fundo; pinça ou ⌘ + rolagem dá zoom; ⌘0 mostra tudo |
| Ocupar a janela toda | Duplo clique no título, ou ⌘↩ |
| Aumentar no lugar | Duplo clique no canto inferior direito |
| Agrupar | Botão direito no terminal, ou Shift + clique em vários |
| Entrar ou sair de um grupo | Arraste o terminal para perto ou para longe dele |
| Desfazer | ⌘Z, para posição, tamanho, nome e grupo |
| Voltar ao que estava fazendo | Abra o app: a mesa volta igual, e um botão roda de novo o que estava rodando |
| Liberar memória | Botão direito no grupo, **Pausar tudo**. **Retomar tudo** traz de volta |

## Situação

Em desenvolvimento, por etapas.

- [x] Mesa com terminais reais, zoom e redimensionamento
- [x] Grupos, atalhos e lista lateral
- [x] Reabrir a mesa como estava
- [x] Mostrar quem está trabalhando e quem espera você
- [x] Notificações do macOS
- [ ] App pronto para baixar e arrastar para Aplicativos, com ícone próprio

O [documento do projeto](docs/superpowers/specs/2026-12-25-kiroshi-design.md) explica as decisões. O terminal é o [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## O que fica guardado

A mesa fica em `~/Library/Application Support/Kiroshi/state.json`, que só o seu usuário lê: posições, nomes, pastas, atalhos e o último comando de cada terminal. O texto da tela nunca é salvo. Um comando digitado com espaço na frente também não, como no histórico do zsh. Nada sai do seu computador.

## Desenvolvimento

```bash
swift test --parallel
```

`KiroshiCore` tem as regras da mesa, sem depender do macOS. `KiroshiSystem` cuida do shell e dos processos. `Kiroshi` é o app.
