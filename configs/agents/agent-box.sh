#!/bin/sh
set -eu

repository=${DOTFILES_REPOSITORY:-https://github.com/Aerdayne/dotfiles.git}
checkout=${DOTFILES_CHECKOUT:-$HOME/dotfiles}
gitleaks_version=8.30.1
gitleaks_x64=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
gitleaks_arm64=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080

if [ "$(id -u)" -eq 0 ]; then as_root=""; else as_root=sudo; fi
apt_install() {
  $as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -q "$@" >/dev/null
}

. /etc/os-release
case $ID in
  ubuntu | debian) ;;
  *)
    echo "This script supports Debian and Ubuntu; this machine runs $ID." >&2
    exit 1
    ;;
esac
architecture=$(dpkg --print-architecture)

echo "Installing system packages"
$as_root apt-get update -q >/dev/null
apt_install ca-certificates curl gnupg
$as_root install -dm 755 /etc/apt/keyrings
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
  | $as_root tee /etc/apt/keyrings/github-cli.gpg >/dev/null
echo "deb [arch=$architecture signed-by=/etc/apt/keyrings/github-cli.gpg] https://cli.github.com/packages stable main" \
  | $as_root tee /etc/apt/sources.list.d/github-cli.list >/dev/null
curl -fsSL https://mise.jdx.dev/gpg-key.pub | gpg --dearmor \
  | $as_root tee /etc/apt/keyrings/mise.gpg >/dev/null
echo "deb [arch=$architecture signed-by=/etc/apt/keyrings/mise.gpg] https://mise.jdx.dev/deb stable main" \
  | $as_root tee /etc/apt/sources.list.d/mise.list >/dev/null
curl -fsSL "https://download.docker.com/linux/$ID/gpg" | $as_root tee /etc/apt/keyrings/docker.asc >/dev/null
echo "deb [arch=$architecture signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$ID $VERSION_CODENAME stable" \
  | $as_root tee /etc/apt/sources.list.d/docker.list >/dev/null
$as_root apt-get update -q >/dev/null
apt_install git jq libatomic1 python3 tmux unzip xz-utils gh mise \
  docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

if [ -d /run/systemd/system ]; then
  $as_root systemctl enable --now docker >/dev/null 2>&1
fi
if [ -n "$as_root" ] && ! id -nG | tr ' ' '\n' | grep -qx docker; then
  $as_root usermod -aG docker "$(id -un)"
  docker_note="Log out and back in once so docker works without sudo."
fi

if [ "$(gitleaks version 2>/dev/null || true)" != "$gitleaks_version" ]; then
  echo "Installing gitleaks $gitleaks_version"
  case $(uname -m) in
    x86_64) asset=linux_x64 checksum=$gitleaks_x64 ;;
    aarch64 | arm64) asset=linux_arm64 checksum=$gitleaks_arm64 ;;
    *) echo "No gitleaks build for $(uname -m)" >&2; exit 1 ;;
  esac
  download=$(mktemp -d)
  curl -fsSL -o "$download/gitleaks.tar.gz" \
    "https://github.com/gitleaks/gitleaks/releases/download/v$gitleaks_version/gitleaks_${gitleaks_version}_$asset.tar.gz"
  echo "$checksum  $download/gitleaks.tar.gz" | sha256sum -c --quiet
  tar -xzf "$download/gitleaks.tar.gz" -C "$download" gitleaks
  $as_root install -m 755 "$download/gitleaks" /usr/local/bin/gitleaks
  rm -rf "$download"
fi

echo "Installing Node and Codex with mise"
mise use -g -q node@lts
mise use -g -q npm:@openai/codex

if [ ! -x "$HOME/.local/bin/claude" ]; then
  echo "Installing Claude Code"
  curl -fsSL https://claude.ai/install.sh | bash >/dev/null
fi

if ! grep -q 'mise activate bash' "$HOME/.bashrc" 2>/dev/null; then
  printf '%s\n' 'export PATH="$HOME/.local/bin:$PATH"' 'eval "$(mise activate bash)"' >>"$HOME/.bashrc"
fi

if [ -d "$checkout/.git" ]; then
  echo "Using the existing checkout in $checkout"
else
  git clone -q "$repository" "$checkout"
fi
sh "$checkout/configs/agents/install.sh"

echo
echo "Agent box ready. Open a new shell, then sign in: claude, codex login, gh auth login."
[ -n "${docker_note:-}" ] && echo "$docker_note"
exit 0
