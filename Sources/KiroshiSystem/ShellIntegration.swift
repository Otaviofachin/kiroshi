import Foundation

/// Writes the files that let zsh and Claude Code report to the app. None of the user's own files are touched.
public func installShellIntegration(in support: SupportDirectory) throws {
    let manager = FileManager.default
    try manager.createDirectory(at: support.shell, withIntermediateDirectories: true)
    try manager.createDirectory(at: support.conversations, withIntermediateDirectories: true)
    try manager.createDirectory(at: support.programs, withIntermediateDirectories: true)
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
typeset -g _kiroshi_token=$KIROSHI_TOKEN _kiroshi_home=$ZDOTDIR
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

  # Entre parênteses ou em `$( )`, a pasta do terminal não muda. Fora deles, a saída pode estar indo para um arquivo,
  # que não pode receber o aviso nem a senha: por isso ele vai direto ao terminal.
  _kiroshi_folder() {
    emulate -L zsh
    (( ZSH_SUBSHELL )) && return
    _kiroshi_encode "$PWD"
    printf '\e]7;file://%s%s?kiroshi=%s\a' "$HOST" "$REPLY" "$_kiroshi_token" > /dev/tty
  }

  # `exec zsh` põe um shell novo no lugar deste, que sem isto viria sem os avisos.
  _kiroshi_hand_over() {
    emulate -L zsh
    setopt extended_glob
    local command=${1//(\"|)\$(\{|)SHELL(\}|)(\"|)/$SHELL}
    [[ $command == [[:space:]]#exec[[:space:]]##(-l[[:space:]]##|)([^[:space:]]#/|)zsh([[:space:]]##-[il]##|)[[:space:]]# ]] || return 1
    (( ${+ZDOTDIR} )) && export KIROSHI_USER_ZDOTDIR=$ZDOTDIR
    export ZDOTDIR=$_kiroshi_home KIROSHI_TOKEN=$_kiroshi_token
  }

  _kiroshi_preexec() {
    emulate -L zsh
    _kiroshi_hand_over "$3" && return
    typeset -g _kiroshi_running=1
    # Um alias esconde do app que o comando abre uma conversa.
    local expanded=
    if [[ $3 != "$1" && $3 == *claude* ]]; then
      _kiroshi_encode "${3[1,2000]}"
      expanded=";expanded_url=$REPLY"
    fi
    _kiroshi_encode "${1[1,2000]}"
    printf '\e]133;C;kiroshi=%s;cmdline_url=%s%s\a' "$_kiroshi_token" "$REPLY" "$expanded"
  }

  _kiroshi_finish() {
    emulate -L zsh
    [[ -n $_kiroshi_running ]] || return 0
    typeset -g _kiroshi_running=
    printf '\e]133;D;%d;kiroshi=%s\a' $1 "$_kiroshi_token"
  }

  _kiroshi_precmd() {
    _kiroshi_finish $?
    _kiroshi_folder
  }

  # Volta com o programa que pediu para ser retomado. Os argumentos chegam como dados, sem que o shell os interprete,
  # e o `command` impede que uma função ou um comando interno de mesmo nome rode no lugar.
  \#(resumeProgramCommand)() {
    emulate -L zsh
    local item
    local -a items
    if [[ ! -r $KIROSHI_PROGRAM_FILE ]]; then
      print 'Nada para retomar.'
      return 1
    fi
    while IFS= read -r -d '' item; do items+=("$item"); done < "$KIROSHI_PROGRAM_FILE"
    command rm -f -- "$KIROSHI_PROGRAM_FILE"
    ( builtin cd -q -- "$items[1]" && command "${(@)items[2,-1]}" )
  }

  _kiroshi_prepare() {
    emulate -L zsh
    _kiroshi_folder
    add-zle-hook-widget line-init _kiroshi_line_init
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

  # A cada prompt, porque um `source ~/.zshrc` pode esvaziar as listas de ganchos.
  _kiroshi_line_init() {
    emulate -L zsh
    [[ $CONTEXT == start ]] || return 0
    add-zsh-hook precmd _kiroshi_precmd
    add-zsh-hook preexec _kiroshi_preexec
    add-zsh-hook chpwd _kiroshi_folder
    if [[ -n $_kiroshi_running ]]; then
      _kiroshi_finish 0
      _kiroshi_folder
    fi
    [[ -n $_kiroshi_announced ]] && return
    typeset -g _kiroshi_announced=1
    printf '\e]133;B;kiroshi=%s\a' "$_kiroshi_token"
  }

  # Roda no primeiro prompt, com a configuração do usuário já carregada, e não depende dos ganchos dela.
  zmodload zsh/sched
  sched +0 _kiroshi_prepare
fi
"""#
