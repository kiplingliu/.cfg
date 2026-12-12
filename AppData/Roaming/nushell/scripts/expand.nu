export def expand-last-word [] {
  let words = commandline | split row ' '
  let last = $words | last
  if ($last | str starts-with '$env.') {
    # Do expansion
    let expanded = $env | get -o ($last | str replace '$env.' '')
    if $expanded != null {
      commandline edit --replace ($words | drop 1 | append $expanded | str join ' ')
    }
  }
}
