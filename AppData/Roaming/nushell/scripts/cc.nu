use std/formats *

const self = (path self)

def truncate []: string -> string {
  let input = $in
  let paragraphs = $input | split row "\n\n"
  if ($paragraphs | length) == 1 {
    $input
  } else {
    [($paragraphs | first) "..." ($paragraphs | last)] | str join "\n\n"
  }
}

def message-text [] {
  let input = $in
  if ($input | describe) == "string" {
    $input
  } else {
    # If content is a list, everything but the last el is probably injected
    # (e.g. by VS Code Claude extension)
    $input | get text? | compact | last | default ""
  }
}

# Get user and assistant messages from a Claude Code session
export def msgs [
  file: path # Session file
  --truncate (-t) # Truncate assistant messages
  --preview (-p) # Output a string for fzf preview
] {
  let messages = open --raw $file
  | from jsonl
  | each {|l|
    let content = $l.message?.content?
    if $content == null {
      return
    }
    let text = $content | message-text
    if $l.type == "user" and $l.turnOrigin? == "human" {
      { type: "user", text: $text }
    } else if $l.type == "assistant" {
      if $text != "" {
        { type: "assistant", text: (if $truncate { $text | truncate } else { $text }) }
      }
    }
  }
  if $preview {
    $messages
    | each {|m|
      let color = if $m.type == "user" { ansi green } else { ansi red }
      $"($color)($m.type):(ansi reset)\n\n($m.text)\n"
    }
    | str join "\n"
  } else {
    $messages
  }
}

# Entry points when run as a script
def main [] {}
def "main msgs" [file: path, --truncate (-t), --preview (-p)] {
  msgs $file --truncate=$truncate --preview=$preview
}

# Returns ls records, not list of paths
export def list [
  --filter (-f): string = ".*"
  --project-path (-p): string
] {
  glob $"~/.claude/projects/*/*.jsonl"
  | where {|x|
    let b = $x =~ $filter
    if $project_path != null {
      mut path_filter = $project_path | path split | skip 1 | str join '-'
      $path_filter = $'($path_filter)\(char path_sep).*\.jsonl$'
      $b and $x =~ $path_filter
    } else {
      $b
    }
  }
  | ls ...$in
}

# Takes list of paths
export def pick []: [nothing -> list<string>, list<string> -> list<string>] {
  let input = $in | default { list | sort-by modified | reverse | get name }
  let prefix = if $nu.os-info.name == 'windows' { $env.USERPROFILE } else { $env.HOME }
  let prefix = $prefix | str replace -a -r '[^A-Za-z0-9]' '-'
  let display = $input | str replace -r $'.*($prefix)-?' ''
  let combined = $display | zip $input | each { str join "\t" }

  # fzf default shell on windows is cmd, which doesn't interpret single quotes
  # properly. Always use with-shell
  $combined
  | to text
  | (fzf
    --multi --reverse
    --delimiter "\t" --with-nth 1 --accept-nth 2
    --preview $"nu ($self) msgs -tp {2}"
    --preview-window=wrap-word
    --preview-wrap-sign ""
    --bind 'ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up'
    --with-shell 'nu -c'
    --bind 'enter:transform:if $env.FZF_SELECT_COUNT == "0" { "ignore" } else { "accept" }'
  )
  | lines
}

def trash-session-files []: [list<string> -> nothing, string -> nothing] {
  for file in ([$in] | flatten) {
    let session_dir = $file | path parse | update extension "" | path join
    if ($session_dir | path type) == "dir" {
      rm -tr $session_dir
    }
    rm -t $file
  }
}

export def trash []: [nothing -> nothing, list<string> -> nothing] {
  let input = $in | default {
    # Default to picking sessions in cwd
    list -p (pwd) | sort-by modified | reverse | get name
  }
  $input | pick | trash-session-files
}

# Could have multiple assistant msgs in a row, separated by tool calls
def merge-consecutive [] {
  reduce --fold [] {|m, acc|
    if ($acc | is-not-empty) and ($acc | last | get type) == $m.type {
      $acc | update (($acc | length) - 1) {|l| $l | update text $"($l.text)\n\n($m.text)" }
    } else {
      $acc | append $m
    }
  }
}

export def render [] {
  let file = $in
  if not ($file | path exists) {
    # Immediately after creating new session, file doesn't exist
    return
  }
  let out = $env.CC_LIVE_FILE? | default ($nu.home-dir | path join .claude live-session.md)

  msgs $file
  | merge-consecutive
  | each {|m|
    let heading = if $m.type == "user" { "## User" } else { "## Assistant" }
    $"($heading)\n\n($m.text)\n"
  }
  | str join "\n"
  | save --force $out
}
