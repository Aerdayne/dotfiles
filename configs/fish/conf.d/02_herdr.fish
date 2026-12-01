function herdr --description 'Open the herdr window from tmux; with arguments, run herdr itself'
    if test (count $argv) -eq 0; and set --query TMUX; and not set --query HERDR_PANE_ID
        ~/.config/herdr/open-window.sh
    else
        command herdr $argv
    end
end
