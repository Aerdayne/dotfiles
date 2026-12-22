function __agent_account --description 'The git account of the repository here, or personal'
    set -l origin (git config --show-origin --get user.email 2>/dev/null | string split -f1 \t | string replace -r '^file:' '')
    if string match -q -- "$HOME/.config/git/accounts/*" "$origin"
        set -l name (path basename -- $origin)
        if test "$name" != default; and test "$name" != "$agent_main_account"
            echo $name
            return
        end
    end
    echo personal
end

function __agent_prepare --argument-names account --description 'Link the agent setup into the account folders'
    if test -L $HOME/.claude-$account/settings.json; and test -L $HOME/.codex-$account/AGENTS.md
        return
    end
    mkdir -p $HOME/.claude-$account $HOME/.codex-$account
    sh (path dirname (path resolve $HOME/.claude/CLAUDE.md))/install.sh
end

function claude --description 'Claude Code as the git account of the repository here'
    set -l account (__agent_account)
    if test $account = personal; or set --query CLAUDE_CONFIG_DIR
        command claude $argv
        return
    end
    __agent_prepare $account; or return
    CLAUDE_CONFIG_DIR=$HOME/.claude-$account command claude $argv
end

function codex --description 'Codex as the git account of the repository here'
    set -l account (__agent_account)
    if test $account = personal; or set --query CODEX_HOME
        command codex $argv
        return
    end
    __agent_prepare $account; or return
    CODEX_HOME=$HOME/.codex-$account command codex $argv
end
