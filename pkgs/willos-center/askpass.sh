# SUDO_ASKPASS gráfico do WillOS Center.
# Abre askpass.qml e lê a senha de um FIFO privado (modo 600, em
# $XDG_RUNTIME_DIR). A senha só vai para o stdout, que é o que o sudo espera.
set -u

runtime="${XDG_RUNTIME_DIR:-/tmp}"
fifo="$(mktemp -u "$runtime/willos-askpass.XXXXXXXX")"
mkfifo -m 600 "$fifo" || exit 1
trap 'rm -f "$fifo"' EXIT

WILLOS_ASKPASS_FIFO="$fifo" WILLOS_ASKPASS_PROMPT="${1:-}" \
    qs -p "@CONFIG@/askpass.qml" >/dev/null 2>&1 &
qs_pid=$!

# Se o diálogo morrer sem responder, abre e fecha o FIFO para liberar a leitura.
( while kill -0 "$qs_pid" 2>/dev/null; do sleep 0.5; done
  exec 3<>"$fifo"; exec 3>&- ) &
watch_pid=$!

IFS= read -r password < "$fifo" || password=""
kill "$watch_pid" 2>/dev/null
wait "$qs_pid" 2>/dev/null

[ -n "$password" ] || exit 1
printf '%s\n' "$password"
