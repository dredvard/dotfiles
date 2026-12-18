#!/usr/bin/env bash
set -euo pipefail

# Optional extras, off by default:
#   --font    install a Nerd Font into ~/.fonts (only useful where a GUI
#             terminal reads the machine's font list -- pointless on a
#             headless VM you SSH into, where the *client* needs the font)
#   --nvim    install neovim from upstream tarball (needs sudo; the distro
#             package is usually too old for lazy.nvim + treesitter)
INSTALL_FONT=0
INSTALL_NVIM=0
for arg in "$@"; do
  case "$arg" in
    --font) INSTALL_FONT=1 ;;
    --nvim) INSTALL_NVIM=1 ;;
    --all)  INSTALL_FONT=1; INSTALL_NVIM=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

have_sudo() {
  command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null
}

install_packages() {
  # zsh/git/vim/curl        -- the shell and editor configs
  # ripgrep                 -- .vimrc <leader>fg/fs, telescope live_grep
  # tmux                    -- .tmux.conf
  # gcc                     -- treesitter compiles parsers on install
  # sshfs                   -- remote-sshfs.nvim
  # unzip fontconfig wget   -- the Nerd Font install
  local packages=(zsh git vim curl ripgrep tmux gcc sshfs unzip fontconfig wget)

  if ! have_sudo; then
    echo "sudo is unavailable; skipping system package installation."
    return
  fi

  if command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update
    sudo apt-get install -y "${packages[@]}"
  elif command -v dnf >/dev/null 2>&1; then
    sudo dnf install -y "${packages[@]}"
  elif command -v brew >/dev/null 2>&1; then
    brew install "${packages[@]}"
  else
    echo "Install these with this system's package manager: ${packages[*]}"
  fi
}

require_commands() {
  local missing=()

  for command_name in "$@"; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
      missing+=("$command_name")
    fi
  done

  if ((${#missing[@]})); then
    echo "Missing required commands: ${missing[*]}" >&2
    echo "Install them with your system package manager or ask an administrator." >&2
    exit 1
  fi
}

clone_if_missing() {
  local repo="$1"
  local dest="$2"

  if [[ ! -d "$dest/.git" ]]; then
    git clone --depth=1 "$repo" "$dest"
  fi
}

install_neovim() {
  if ! have_sudo; then
    echo "sudo is unavailable; skipping neovim install."
    return
  fi

  local arch
  case "$(uname -m)" in
    x86_64)         arch=x86_64 ;;
    aarch64|arm64)  arch=arm64 ;;
    *) echo "No upstream neovim build for $(uname -m); skipping."; return ;;
  esac

  echo "Installing neovim (linux-$arch) into /usr..."
  curl -sL "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${arch}.tar.gz" \
    | sudo tar -xzf - --strip-components=1 --overwrite -C /usr
}

install_nerd_font() {
  local font_dir="$HOME/.fonts"
  if [[ -n "$(find "$font_dir" -name 'Cousine*.ttf' -print -quit 2>/dev/null)" ]]; then
    echo "Nerd Font already installed; skipping."
    return
  fi

  require_commands wget unzip fc-cache

  local tmp
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' RETURN

  wget -q -O "$tmp/Cousine.zip" \
    https://github.com/ryanoasis/nerd-fonts/releases/download/v3.3.0/Cousine.zip
  unzip -q "$tmp/Cousine.zip" -d "$tmp/Cousine"
  mkdir -p "$font_dir"
  cp "$tmp"/Cousine/*.ttf "$font_dir"
  fc-cache -f >/dev/null

  echo "Cousine Nerd Font installed. Set your terminal's font to it so"
  echo "powerlevel10k, lualine and devicons render glyphs instead of boxes."
}

install_packages
require_commands zsh git vim curl

if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
    "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi

clone_if_missing https://github.com/romkatv/powerlevel10k.git \
  "$HOME/.oh-my-zsh/custom/themes/powerlevel10k"
clone_if_missing https://github.com/zsh-users/zsh-syntax-highlighting.git \
  "$HOME/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting"
clone_if_missing https://github.com/zsh-users/zsh-autosuggestions.git \
  "$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions"
clone_if_missing https://github.com/MichaelAquilina/zsh-you-should-use.git \
  "$HOME/.oh-my-zsh/custom/plugins/you-should-use"

# tmux plugin manager -- .tmux.conf ends with `run '~/.tmux/plugins/tpm/tpm'`
clone_if_missing https://github.com/tmux-plugins/tpm \
  "$HOME/.tmux/plugins/tpm"

if [[ ! -d "$HOME/.nvm" ]]; then
  git clone https://github.com/nvm-sh/nvm.git "$HOME/.nvm"
  git -C "$HOME/.nvm" checkout "$(git -C "$HOME/.nvm" describe --abbrev=0 --tags)"
fi

mkdir -p "$HOME/.vim/autoload"
if [[ ! -f "$HOME/.vim/autoload/plug.vim" ]]; then
  curl -fLo "$HOME/.vim/autoload/plug.vim" \
    https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi

# Silent Ex mode, so this also runs where nobody is at a terminal (Ansible, cron, ssh -T). Plain
# `vim +PlugInstall` stops at a "Press ENTER" prompt when .vimrc's colorscheme isn't installed yet,
# and waits forever. Ex mode reports harmless .vimrc errors (no buffer is open) and exits 1, so
# success is judged by the plugins being there, not by vim's exit code.
vim -Es -u "$HOME/.vimrc" -i NONE +'PlugInstall --sync' +qa </dev/null || true
if [[ ! -d "$HOME/.vim/plugged/vim-colorschemes" ]]; then
  echo "vim plugins did not install; run: vim +PlugInstall" >&2
  exit 1
fi

if ((INSTALL_NVIM)); then install_neovim; fi
if ((INSTALL_FONT)); then install_nerd_font; fi

if [[ "$SHELL" != */zsh ]] && command -v chsh >/dev/null 2>&1; then
  chsh -s "$(command -v zsh)"
fi

cat <<'EOF'

Bootstrap complete. Remaining manual steps:

  tmux    start tmux, then press C-a I (capital i) to install tpm plugins
  nvim    if installed, launch it once -- lazy.nvim bootstraps and installs
          plugins on first run
  font    set your *terminal client's* font to a Nerd Font
EOF
