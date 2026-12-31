# Kiroshi

Todos os seus terminais numa mesa com zoom, agrupados por tarefa. App nativo para macOS.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/imagens/mesa-escura.png">
  <img alt="Três terminais reais no grupo &quot;Zoom da mesa&quot;: código no vim, histórico do git e um servidor local" src="docs/imagens/mesa-clara.png">
</picture>

Várias sessões de IA, front, back e testes, sem um monte de abas iguais. De longe, você vê o que está aberto e quem precisa de você. De perto, trabalha normalmente.

Funciona com Claude Code, Codex, `vim`, `npm run dev` ou qualquer outro comando.

## Quem está esperando você

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/imagens/status-escuro.png">
  <img alt="A mesa vista de longe, com dois grupos: um terminal pede permissão, outro espera você e os demais trabalham" src="docs/imagens/status-claro.png">
</picture>

O laranja só aparece em quem precisa de você: um agente que pede permissão ou terminou, ou um comando longo que falhou. Com o app em segundo plano, chega um aviso do macOS.

O Claude Code (2.1.295 ou mais novo) informa o próprio status, sem configuração. Outras ferramentas chamam pelo sinal sonoro ou pelas notificações do terminal.

## Instalar

Precisa de macOS 14 ou mais novo, em Apple Silicon ou Intel.

Baixe o `Kiroshi.dmg` na [última versão](https://github.com/Otaviofachin/kiroshi/releases/latest) e arraste o app para **Aplicativos**. O app não tem a assinatura paga da Apple, então o macOS bloqueia a primeira abertura: libere em **Ajustes do Sistema → Privacidade e Segurança → Abrir Mesmo Assim**.

Se preferir compilar, com o Xcode 26 ou mais novo:

```bash
git clone https://github.com/Otaviofachin/kiroshi.git
cd kiroshi
./build.sh && open build/Kiroshi.app
```

## Usar

| Para | Faça |
|---|---|
| Abrir um terminal | ⌘T, duplo clique no fundo da mesa, ou o **+**, que também guarda seus atalhos |
| Dar zoom | Pinça ou ⌘ + rolagem; ⌘0 mostra tudo |
| Ocupar a janela toda | Duplo clique no título |
| Agrupar | Botão direito no terminal |
| Fechar um terminal | ⌘W, ou o **×** no título |
| Ir ao próximo que espera você | ⇧⌘A |
| Desfazer | ⌘Z |

Ao reabrir, a mesa volta igual, e um botão roda de novo o que estava rodando.

## Privacidade

Nada sai do seu computador. O app guarda a mesa, o último comando de cada terminal e, quando o programa informa, como voltar para ele. Nunca guarda o texto da tela nem um comando digitado com espaço na frente.

Licença [MIT](LICENSE).
