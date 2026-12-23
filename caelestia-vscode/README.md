# Caelestia Dynamic Theme

Deixa o VS Code com as cores do Caelestia Shell e acompanha as trocas ao vivo, sem recarregar a janela.

## Instalar

```bash
code --install-extension caelestia-dynamic-theme-0.1.0.vsix
```

Depois, na paleta de comandos (Ctrl+Shift+P): **Caelestia: Ativar tema dinâmico**.

## Como funciona

1. O Caelestia grava a paleta em `~/.local/state/caelestia/scheme.json`.
2. A extensão confere esse arquivo a cada meio segundo e, se mudou, regrava o próprio tema.
3. O VS Code recarrega o tema sozinho (`_watch` no `package.json`).

Seu `settings.json` só é alterado ao ativar o tema e quando o Caelestia alterna entre claro e escuro.
A pasta da extensão precisa ter permissão de escrita, então instale pelo `code`, não pelo Nix.

## Ajustes

- `caelestia.followMode`: alternar entre claro e escuro junto com o Caelestia (ligado por padrão).
- `caelestia.schemePath`: outro caminho para o `scheme.json`.

O mapeamento das cores fica em `src/theme.js`. Para testar e empacotar: `npm test` e `npm run package`.
