# dotfiles

Portable shell / editor / git config, managed as a **bare git repo whose work tree is `$HOME`**.

There are no symlinks and no install step that copies files around. The repo *is* your home
directory. A file at the root of this repo named `.zshrc` is literally `~/.zshrc` on every
machine that checks it out.

The whole thing is driven by one alias, defined in [`.zshrc`](.zshrc):

```sh
alias dot='/usr/bin/git --git-dir=$HOME/dotfiles/ --work-tree=$HOME'
```

`dot` is `git`, pointed at this repo's history but operating on `$HOME`. Anywhere you would
type `git`, type `dot`.

---

## Setting up a new VM

### 1. Get an SSH key onto the box first

`.ssh/` is deliberately **not** tracked (see [`.gitignore`](.gitignore)) — keys never travel in
this repo. So on a brand-new VM either generate a key and add it to GitHub, or just clone over
HTTPS for the initial bootstrap:

```sh
git clone --bare https://github.com/dredvard/dotfiles.git "$HOME/dotfiles"
```

(If you already have a key on the box, use `git@github.com:dredvard/dotfiles.git` instead.)

### 2. Define the alias for this shell

The alias lives in `.zshrc`, which you haven't checked out yet — so define it by hand once:

```sh
alias dot='/usr/bin/git --git-dir=$HOME/dotfiles/ --work-tree=$HOME'
```

### 3. Configure the bare repo

Without the first line, `dot status` lists every file in your home directory.

The second and third exist because `git clone --bare` sets up **no fetch refspec and no
remote-tracking branches** — so out of the box `dot pull` fails with
`origin/master - not something we can merge`. Fix it once, here:

```sh
dot config --local status.showUntrackedFiles no
dot config --local remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
dot fetch origin
dot branch --set-upstream-to=origin/master master
```

### 4. Write the machine-local files *before* checking out

Do this first, so your git identity never lapses between overwriting `~/.gitconfig` and
recreating it. See [Git identity](#git-identity-the-gitconfiglocal-from-step-4) and
[Machine-local and secret settings](#machine-local-and-secret-settings) below for what goes in each:

```sh
$EDITOR ~/.gitconfig.local      # [user] name / email for this box
$EDITOR ~/.local_secrets.zsh    # machine-specific aliases and exports
```

### 5. Back up what the checkout will clobber, then check out

A fresh VM ships its own `~/.bashrc`, `~/.profile`, and often `~/.zshrc`, so `dot checkout`
will refuse with `error: The following untracked working tree files would be overwritten`.
Back them up first:

```sh
backup=~/.dotfiles-backup/$(date +%Y%m%d)
mkdir -p "$backup"

dot ls-tree -r --name-only --full-tree HEAD | while IFS= read -r f; do
  [ -e "$HOME/$f" ] || continue
  mkdir -p "$backup/$(dirname "$f")"
  cp -a "$HOME/$f" "$backup/$f"
  echo "backed up $f"
done

dot checkout -f
```

**`--full-tree` is load-bearing.** Because `--work-tree` is set, `git ls-tree` otherwise scopes
its output to the current directory — run the loop from anywhere but `$HOME` and it silently
lists nothing, backs up nothing, and `checkout -f` then overwrites your files unbacked. Check
that the loop actually printed `backed up ...` lines before running the checkout.

### 6. Install the tooling the configs depend on

```sh
~/bootstrap-dotfiles.sh
```

This is idempotent — safe to re-run. It installs system packages via apt/dnf/brew (and skips
silently if you have no sudo), then:

- oh-my-zsh
- powerlevel10k theme
- zsh-syntax-highlighting, zsh-autosuggestions, you-should-use
- tpm (tmux plugin manager)
- nvm (checked out at its latest tag)
- vim-plug, then runs `vim +PlugInstall`
- `chsh -s $(which zsh)`

Two extras are **off by default**, because they need sudo and aren't wanted on every box:

```sh
~/bootstrap-dotfiles.sh --nvim    # neovim from the upstream tarball
~/bootstrap-dotfiles.sh --font    # Cousine Nerd Font into ~/.fonts
~/bootstrap-dotfiles.sh --all     # both
```

`--nvim` installs from GitHub releases rather than the distro package, because `.config/nvim/init.lua`
uses lazy.nvim and treesitter, which need a newer neovim than apt usually ships. It detects x86_64
vs arm64.

`--font` is only useful where a GUI terminal reads *this machine's* font list. If you SSH into this
VM from elsewhere, install the Nerd Font on the **client** instead — the remote box never renders
glyphs.

### 7. Finish the plugin managers

`bootstrap` installs the plugin *managers*; two of them install their plugins on first launch:

```sh
tmux            # then press C-a I  (capital i) to install tpm plugins
nvim            # lazy.nvim bootstraps and installs on first run
```

### 8. Restart your shell

```sh
exec zsh
```

---

## Git identity (the `~/.gitconfig.local` from step 4)

[`.gitconfig`](.gitconfig) is tracked, so it carries **no identity** — this repo is public, and it
lands on work and personal boxes alike. It ends with:

```
[include]
    path = ~/.gitconfig.local
```

`~/.gitconfig.local` is gitignored. Create it per machine:

```sh
cat > ~/.gitconfig.local <<'EOF'
[user]
	name = Your Name
	email = you@wherever.com
EOF
```

Git silently ignores a missing include, so a fresh VM still works — you just get the usual
"please tell me who you are" prompt on your first commit.

Never put identity in `~/.gitconfig` itself: it's tracked, so `dot commit` would publish your
work email to a public repo.

---

## Daily use

```sh
dot status                  # what's changed in your home dir
dot diff                    # review before committing
dot add ~/.zshrc            # stage a change
dot commit -m "zshrc: add foo alias"
dot push
```

Pulling another machine's changes down:

```sh
dot pull
exec zsh                    # reload if shell config changed
```

## Adding a new dotfile

There is no manifest to update — just add the file. Because untracked files are hidden
(`status.showUntrackedFiles no`), you must name the path explicitly; `dot add .` will not find it.

```sh
dot add ~/.tmux.conf
dot commit -m "Add tmux config"
dot push
```

For a file in a subdirectory, the same applies — the path is relative to `$HOME`:

```sh
dot add ~/.config/nvim/init.lua
dot commit -m "Add neovim config"
dot push
```

## Keeping something *out* of the repo

Add it to [`.gitignore`](.gitignore) — which, remember, is `~/.gitignore`, so its patterns are
relative to your home directory. That file is the deny-list for home-directory noise: caches,
histories, `.ssh/`, agent state (`.claude/`, `.codex/`, `.cursor/`), `.local/`, `.npm/`, `.nvm/`,
and `dotfiles/` (the bare repo itself).

## Machine-local and secret settings

Anything that differs per machine — API keys, work-specific paths, host-specific aliases — goes in:

```
~/.local_secrets.zsh
```

`.zshrc` sources it if present, and `.gitignore` excludes it. It is never committed. Use this
instead of editing `.zshrc` with machine-specific values.

---

## What's tracked

| Path | Purpose |
|---|---|
| `.zshrc` | oh-my-zsh + powerlevel10k, plugins, aliases, the `dot` alias, nvm loader |
| `.zprofile` | zsh login shell PATH additions |
| `.p10k.zsh` | powerlevel10k prompt configuration (generated by `p10k configure`) |
| `.bashrc` | bash fallback: git-branch prompt with success/fail indicator |
| `.profile` | POSIX login shell; sources `.bashrc` under bash |
| `.vimrc` | vim-plug plugin set, keymaps, molokai/airline, auto session save via vim-obsession |
| `.config/nvim/init.lua` | neovim: lazy.nvim, telescope, treesitter, neo-tree, gitsigns, remote-sshfs |
| `.tmux.conf` | `C-a` prefix, vi copy-mode with custom text objects, tpm + kanagawa theme |
| `.inputrc` | bash readline: arrow keys do history *prefix* search |
| `.gitconfig` | shared git settings; identity comes from untracked `~/.gitconfig.local` |
| `.gitignore` | `~/.gitignore` — the home-directory deny-list |
| `.config/git/ignore` | global git excludes for *all* repos (`**/.claude/settings.local.json`) |
| `.vscode/settings.json` | ansible python interpreter path |
| `bootstrap-dotfiles.sh` | installs the tools the above configs depend on |

## Machine-local files at a glance

Three untracked files hold everything that must differ per machine. None are ever committed:

| File | Holds |
|---|---|
| `~/.gitconfig.local` | git `user.name` / `user.email` |
| `~/.local_secrets.zsh` | API keys, host-specific aliases and exports |
| `~/.config/nvim/lazy-lock.json` | *(optional to track — see below)* |

## Known rough edges

- Everything in step 3 is per-clone local config, not stored in the repo — it has to be re-run on
  every new VM. That's inherent to the bare-repo pattern: the repo can't configure its own clone.
- The remote also carries a stray `main` branch (a single "Initial commit", unrelated to
  `master`). The default branch is `master`; `main` is vestigial.
- `.p10k.zsh`, lualine, and nvim-web-devicons all require a Nerd Font installed on the machine
  running the *terminal emulator*, not the machine the config lives on. `--font` only helps when
  you sit at the box directly.
- `.config/nvim/lazy-lock.json` is deliberately **not** ignored. Once you've launched nvim on a
  machine you're happy with, `dot add ~/.config/nvim/lazy-lock.json` to pin the same plugin
  versions everywhere.
- Two vim configs coexist: `.vimrc` (vim-plug) and `.config/nvim/init.lua` (lazy.nvim). Neovim
  ignores `.vimrc` here, so they don't conflict — but a keymap changed in one won't appear in
  the other.
