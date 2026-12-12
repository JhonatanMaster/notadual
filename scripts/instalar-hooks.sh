#!/usr/bin/env bash
# Aponta os hooks do Git para a pasta versionada scripts/hooks.
# Precisa ser rodado uma vez em cada clone, pois o Git nao versiona a pasta .git/hooks.
# Tambem marca o hook e os scripts como executaveis na pasta local, porque sem isso o
# Git ignora o hook em Linux e macOS sem avisar.

set -euo pipefail

raiz="$(git rev-parse --show-toplevel)"
cd "$raiz"

git config core.hooksPath scripts/hooks
chmod +x scripts/hooks/* scripts/*.sh

echo "Hooks instalados. core.hooksPath = $(git config core.hooksPath)"
