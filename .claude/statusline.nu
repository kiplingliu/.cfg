# Git segment: branch name, then `*` (unstaged or untracked changes) and `+` (staged changes).
# Returns "" outside a git repository.
def git-info [dir: string] {
    let r =  ^git -C $dir --no-optional-locks status --porcelain=v2 --branch | complete
    if $r.exit_code != 0 { return "" }

    let lines = $r.stdout | lines
    let head = $lines | where ($it | str starts-with "# branch.head ") | first | str replace "# branch.head " ""
    let branch = if $head == "(detached)" {
        # Detached HEAD: show the short commit hash instead
        $lines | where ($it | str starts-with "# branch.oid ") | first | str replace "# branch.oid " "" | str substring 0..6
    } else { $head }

    # porcelain v2 entries: "1 XY ..." / "2 XY ..." (X = staged, Y = unstaged, "." = no change),
    # "u ..." (unmerged), "? path" (untracked)
    let entries = $lines | where not ($it | str starts-with "#")
    let changed = $entries | where (($it | str starts-with "1 ") or ($it | str starts-with "2 "))
    let staged = $changed | any {|l| ($l | str substring 2..2) != "." }
    let unstaged = ($changed | any {|l| ($l | str substring 3..3) != "." }) or ($entries | any {|l| ($l | str starts-with "u ") or ($l | str starts-with "? ") })

    let flags = (if $unstaged { "*" } else { "" }) + (if $staged { "+" } else { "" })
    $"($branch)($flags)"
}

export def main [] {
    let input = $in | from json
    let model = $input | get model.display_name
    let dir = $input | get workspace.current_dir
    let input_tokens = $input | get context_window.total_input_tokens
    # Latest response
    let output_tokens = $input | get context_window.total_output_tokens
    let total_tokens = $input_tokens + $output_tokens
    # Share of input not read from cache (uncached input + cache writes)
    let cache_read = $input
    | get -o context_window.current_usage.cache_read_input_tokens
    | default 0
    let miss_pct = if $input_tokens == 0 { 0 } else { 100 - $cache_read * 100 / $input_tokens | math round }

    let folder = $dir | path basename
    let git = git-info $dir
    let location = if $git == "" { $folder } else { $"($folder) ($git)" }

    $"($model) | ($location) | ctx ($total_tokens | into string --group-digits) | miss ($miss_pct)%"
}
