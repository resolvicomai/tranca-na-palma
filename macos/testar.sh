#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
trabalho="$(mktemp -d)"
trap 'rm -rf -- "$trabalho"' EXIT
xcrun swiftc -module-name TesteDasPalmas Port.swift Session.swift testes/main.swift -o "$trabalho/teste"
"$trabalho/teste"
