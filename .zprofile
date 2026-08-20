# ~/.zprofile: executed by zsh login shells.
#
# zsh does not read ~/.profile, so the PATH setup there has to be repeated here.

if [[ -d "$HOME/bin" ]]; then
  PATH="$HOME/bin:$PATH"
fi
if [[ -d "$HOME/.local/bin" ]]; then
  PATH="$HOME/.local/bin:$PATH"
fi
export PATH
