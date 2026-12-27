import Foundation

/// Writes the files that let zsh and Claude Code report to the app. None of the user's own files are touched.
public func installShellIntegration(in support: SupportDirectory) throws {
    let manager = FileManager.default
    try manager.createDirectory(at: support.shell, withIntermediateDirectories: true)
    try manager.createDirectory(at: support.conversations, withIntermediateDirectories: true)
    try zshIntegration.write(to: support.shell.appending(path: ".zshenv"), atomically: true, encoding: .utf8)
    try claudeSettings.write(to: support.claudeSettings, atomically: true, encoding: .utf8)
}

/// Saves which conversation each terminal is in. Runs when a conversation starts, resumes or is cleared.
private let claudeSettings = #"""
{
  "hooks": {
    "SessionStart": [
      { "hooks": [{ "type": "command", "command": "cat > \"$KIROSHI_CONVERSATION_FILE\"" }] }
    ]
  }
}
"""#

/// zsh reads `.zshenv` first. Putting `ZDOTDIR` back right away makes it load everything else from the usual place.
private let zshIntegration = #"""
# Gerado pelo Kiroshi a cada abertura. Alterações aqui são perdidas.
# Prova ao app que o aviso veio deste shell. Nenhum programa aberto daqui pode recebê-la.
typeset -g _kiroshi_token=$KIROSHI_TOKEN
unset KIROSHI_TOKEN
if [[ -n ${KIROSHI_USER_ZDOTDIR+x} ]]; then
  export ZDOTDIR=$KIROSHI_USER_ZDOTDIR
  unset KIROSHI_USER_ZDOTDIR
else
  unset ZDOTDIR
fi
[[ -r ${ZDOTDIR:-$HOME}/.zshenv ]] && source "${ZDOTDIR:-$HOME}/.zshenv"

if [[ -o interactive ]]; then
  autoload -Uz add-zsh-hook add-zle-hook-widget

  # O `emulate` protege cada função das opções que o usuário tiver ligado.
  _kiroshi_encode() {
    emulate -L zsh
    local LC_ALL=C text=$1 encoded= byte code
    local -i position
    for ((position = 1; position <= ${#text}; position++)); do
      byte=$text[position]
      if [[ $byte == [A-Za-z0-9/._~-] ]]; then
        encoded+=$byte
      else
        printf -v code '%%%02X' "'$byte"
        encoded+=$code
      fi
    done
    typeset -g REPLY=$encoded
  }

  _kiroshi_folder() {
    emulate -L zsh
    _kiroshi_encode "$PWD"
    printf '\e]7;file://%s%s?kiroshi=%s\a' "$HOST" "$REPLY" "$_kiroshi_token"
  }

  _kiroshi_preexec() {
    emulate -L zsh
    typeset -g _kiroshi_running=1
    _kiroshi_encode "${1[1,2000]}"
    printf '\e]133;C;kiroshi=%s;cmdline_url=%s\a' "$_kiroshi_token" "$REPLY"
  }

  _kiroshi_precmd() {
    local exit_code=$?
    emulate -L zsh
    [[ -n $_kiroshi_running ]] && printf '\e]133;D;%d;kiroshi=%s\a' $exit_code "$_kiroshi_token"
    typeset -g _kiroshi_running=
    _kiroshi_folder
    [[ -z $_kiroshi_prepared ]] && _kiroshi_prepare
  }

  # Runs at the first prompt, when the user's configuration is already loaded.
  _kiroshi_prepare() {
    emulate -L zsh
    typeset -g _kiroshi_prepared=1
    add-zle-hook-widget line-init _kiroshi_ready
    if (( $+commands[claude] && ! $+functions[claude] )); then
      # Com `function`, um alias de mesmo nome não estraga a leitura deste arquivo.
      function claude {
        emulate -L zsh
        # Aberto por outro Claude, que copia as funções do usuário: a conversa do terminal é a de fora.
        if [[ -n $CLAUDECODE ]]; then
          command claude "$@"
          return
        fi
        command rm -f -- "$KIROSHI_CONVERSATION_FILE"
        if (( ${argv[(I)--settings(|=*)]} )); then
          command claude "$@"
        else
          command claude --settings "$KIROSHI_CLAUDE_SETTINGS" "$@"
        fi
      }
    fi
  }

  _kiroshi_ready() {
    emulate -L zsh
    [[ -n $_kiroshi_announced ]] && return
    typeset -g _kiroshi_announced=1
    printf '\e]133;B;kiroshi=%s\a' "$_kiroshi_token"
  }

  add-zsh-hook precmd _kiroshi_precmd
  add-zsh-hook preexec _kiroshi_preexec
  add-zsh-hook chpwd _kiroshi_folder
fi
"""#
