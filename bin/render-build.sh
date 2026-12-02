#!/usr/bin/env bash
set -o errexit

bundle install
bin/rails assets:precompile
bin/rails assets:clean
bin/rails db:prepare
if ! bin/rails maestro:portal:vincular_alunos; then
  echo "Aviso: o vínculo do portal falhou. O deploy segue sem ele." >&2
fi
