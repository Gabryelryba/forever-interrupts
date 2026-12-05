#!/bin/sh
# Roda os testes e confere a sintaxe de todos os arquivos Lua do addon.
# Uso, na raiz do repositório (WSL ou Linux): sh tests/run.sh
# LUA e LUAC podem apontar para outro Lua 5.1 (padrão: lua5.1 e luac5.1 no PATH).
LUA=${LUA:-lua5.1}
LUAC=${LUAC:-luac5.1}
status=0
for f in ForeverInterrupts/*.lua tests/*.lua; do
    "$LUAC" -p "$f" || { echo "sintaxe inválida: $f"; status=1; }
done
"$LUA" tests/run.lua || status=1
exit $status
