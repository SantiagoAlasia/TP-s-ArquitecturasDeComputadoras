#!/usr/bin/env bash
# Corre los testbenches con Icarus Verilog (sin abrir Vivado).
#   ./run_tests.sh                    -> todos los test_*.v
#   ./run_tests.sh test_ALU_Core ...  -> solo los indicados
# Cada test deja su dump.vcd en build/<test>/ (se puede abrir con gtkwave).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SOURCES="$ROOT/TP3/TP3.srcs/sources_1/new"
TESTS="$ROOT/TP3/TP3.srcs/sim_1/new"
BUILD="$ROOT/build"

selected=("$@")
if [ ${#selected[@]} -eq 0 ]; then
    mapfile -t selected < <(cd "$TESTS" && ls test_*.v | sed 's/\.v$//')
fi

failures=0
for test in "${selected[@]}"; do
    mkdir -p "$BUILD/$test"
    if ! iverilog -g2012 -Wall -Wno-timescale -s "$test" -o "$BUILD/$test/sim" \
        "$SOURCES"/*.v "$TESTS/$test.v"; then
        echo "FAIL $test (compilacion)"
        failures=$((failures + 1))
        continue
    fi
    if ! (cd "$BUILD/$test" && vvp -N sim +PROGRAMS="$TESTS/programs/" | grep -vE '^VCD info|\$finish called|Not enough words in the file'); then
        failures=$((failures + 1))
    fi
done

if [ "$failures" -eq 0 ]; then
    echo "TODOS LOS TESTS PASARON"
else
    echo "$failures test(s) fallaron"
    exit 1
fi
