# ❄️ WillOS (Base Pública)

Configuração declarativa, moderna e 100% reproduzível do **WillOS** (NixOS com Flakes, Hyprland, Caelestia Shell e Home Manager).

Esta é a **Camada Base Pública** do sistema. Ela foi projetada como uma **plataforma universal plug-and-play**, permitindo instalar um desktop visualmente completo com Hyprland, Caelestia Shell, fontes, atalhos e ferramentas em qualquer computador sem acoplamento de hardware.

---

## ⚡ Regra Fundamental: Base Única + Configuração Local

> [!IMPORTANT]
> **O WillOS não possui perfis por máquina.** Não crie alvos como `casa`, `notebook` ou nomes de computadores. Existe somente `nixosConfigurations.willos`; hardware, hostname e qualquer personalização da máquina entram em arquivos locais ignorados pelo Git.

- **O que É sincronizado no Git (Configurações Universais)**:
  - Ambiente gráfico (Hyprland, Caelestia Shell, Waybar, temas visuais, esquemas de cores e fontes).
  - Shell Fish, aliases, autocompletes, atalhos de teclado e utilitários do terminal.
  - Programas e associações de arquivos comuns (Home Manager).
  - Scripts genéricos de comportamento do desktop e display virtual.
  - Módulos do sistema (GPU modular: `intel`, `nvidia`, `amd`, `hybrid-intel-nvidia`).

- **O que fica LOCALMENTE e nunca é sincronizado pelo Git**:
  - `hardware-configuration.nix` *(ignorado no Git)*: Gerado pelo `nixos-generate-config` na própria máquina com os UUIDs das partições e módulos de boot daquela placa-mãe.
  - `local-config.nix` *(ignorado no Git)*: Hostname, GPU, usuário, nome/e-mail do Git, diretórios home/repositório, locale, fuso horário, teclado, monitores, workspaces e demais opções particulares desta instalação (veja `local-config.example.nix`).
  - `willos-center.json` *(ignorado no Git, opcional)*: Preferências gravadas pelo **WillOS Center**. Vence o `local-config.nix` (prioridade 90) e some quando todos os campos voltam ao padrão.
  - `~/.config/hypr/monitors.conf`: Configuração editável de monitores, inicializada uma única vez a partir de `local-config.nix`. Abra **Monitores** (`nwg-displays`) no menu para ajustar e salvar posição, resolução, escala e orientação das telas. Os próximos rebuilds preservam esse arquivo e os ajustes salvos pelo aplicativo.

As regras são intencionais:

1. Não existem diretórios, módulos ou outputs por computador.
2. O template público contém apenas valores genéricos; nunca edite o template com dados reais.
3. O `rebuild` usa sempre `.#willos` e recusa `--host` e `--profile`.
4. O `rebuild` é interrompido se os arquivos locais (`hardware-configuration.nix`, `local-config.nix`, `willos-center.json`) deixarem de estar ignorados ou aparecerem no índice do Git.

> [!WARNING]
> Ignorar um arquivo no Git impede a sincronização, mas não transforma segredos em opções Nix seguras: valores usados durante o build podem aparecer na Nix Store. Senhas, tokens e chaves devem ficar fora deste repositório e fora das expressões Nix, em um gerenciador de segredos apropriado.

---

## 📁 Estrutura do Repositório

```text
.
├── flake.nix                  # Único alvo público: nixosConfigurations.willos
├── flake.lock                 # Travamento de versões dos pacotes e flakes
├── configuration.nix          # Configuração compartilhada do sistema (serviços, áudio, boot, etc.)
├── home.nix                   # Home Manager (pacotes de usuário, temas GTK/Qt, dotfiles)
├── local-config.example.nix   # Template público genérico; não recebe valores reais
│
├── hardware-configuration.nix # [Local / .gitignore] Gerado automaticamente no hardware local
├── local-config.nix           # [Local / .gitignore] Identidade, preferências e hardware
├── willos-center.json         # [Local / .gitignore] Ajustes feitos pelo WillOS Center
│
├── scripts/
│   ├── setup.sh               # Instalador universal e autônomo
│   └── rebuild.sh             # Auditoria, rebuild e sincronização da base pública
│
├── modules/                   # Módulos opcionais do sistema
│   ├── local-settings.nix     # Contrato genérico das opções locais
│   ├── gpu.nix                # Gerenciador dinâmico de drivers gráficos (Intel / AMD / Nvidia)
│   ├── auto-sync.nix          # Sincronização e rebuild automáticos
│   ├── sunshine.nix           # Servidor opcional de streaming Sunshine
│   └── willos-center.nix      # Aplica o willos-center.json (campos, GPU, serviços, pacotes)
├── pkgs/
│   ├── willosctl/             # Backend JSON do WillOS Center (fila, rebuild, gerações, pacotes)
│   └── willos-center/         # Empacota a interface, o lançador e o askpass gráfico
└── dotfiles/                  # Arquivos de configuração dos utilitários
    ├── hypr/
    │   ├── hyprland.lua       # Configuração do compositor Hyprland (API Lua, Hyprland >= 0.57)
    │   ├── scheme/            # Esquema de cores e tema
    │   └── scripts/           # Scripts de display virtual automático e workspaces por monitor
    ├── willos-center/         # Interface QML (Quickshell) da central de controle
    ├── kitty/                 # Emulador de terminal Kitty
    ├── caelestia/             # Shell Caelestia, CLI e scripts de integração com KDE
    ├── fish/                  # Shell Fish e aliases
    ├── fastfetch/             # Informações do sistema Fastfetch
    ├── fuzzel/                # Launcher de aplicativos
    ├── cava/                  # Visualizador de áudio no terminal
    └── htop/                  # Gerenciador de processos
```

---

## 🎛️ WillOS Center

Central de controle nativa, feita em Quickshell com o mesmo tema Material You do Caelestia. Abra com **Super + I** ou pelo menu (**WillOS Center**).

| Página | O que faz |
|---|---|
| **Início** | Host, geração, estado do Git e do auto-sync, idade dos inputs do flake (com atualização) e updates dos apps de `pkgs/`. |
| **Sistema** | Rebuild (*ativar agora*, *só testar* ou *no próximo boot*) com log ao vivo, e a lista de gerações com **Restaurar** (rollback via polkit). |
| **Pacotes** | Busca no nixpkgs fixado pelo flake e instala pacotes extras só nesta máquina, para o usuário ou para o sistema. |
| **Máquina** | Nome, Git, fuso, locale, teclado, GPU, Sunshine e auto-sync. Também abre o editor de monitores. |

Nada muda no sistema enquanto você edita: as alterações entram numa **fila de mudanças** (barra inferior, com diff). **Aplicar** grava o `willos-center.json` e roda o mesmo `scripts/rebuild.sh` (modo `--gui`), pedindo a senha num diálogo próprio. Se o rebuild falhar ou for cancelado, o arquivo anterior é restaurado e a fila continua lá.

Tudo também funciona pelo terminal com o `willosctl`:

```bash
willosctl status                              # visão geral (JSON)
willosctl pending set local.timeZone Europe/Lisbon
willosctl pkg add btop --scope user
willosctl pending diff                        # o que vai mudar
willosctl apply --mode test                   # aplica (eventos JSON-lines)
willosctl rollback 73                         # volta para a geração 73
```

Para desenvolver a interface direto do checkout: `WILLOS_CENTER_CONFIG=~/willos/dotfiles/willos-center willos-center`.

---

## 🌐 Como Instalar em Qualquer Máquina Nova (Zero Auth)

### Opção 1: Script Automatizado (`setup.sh`) *(Recomendado)*

O instalador clona o repositório, gera o `hardware-configuration.nix` da máquina, auto-detecta a GPU (Nvidia, Intel ou AMD) e ativa o sistema:

```bash
bash <(curl -sL https://raw.githubusercontent.com/typedbywill/WillOS/main/scripts/setup.sh)
```

> [!NOTE]
> O `setup.sh` possui fallback automático via `nix-shell` e funcionará perfeitamente mesmo se a máquina ainda não tiver o `git` instalado.

---

### Opção 2: Instalação Manual

```bash
git clone https://github.com/typedbywill/WillOS.git ~/WillOS
cd ~/WillOS

# Copiar ou gerar o hardware-configuration da máquina:
cp /etc/nixos/hardware-configuration.nix ./hardware-configuration.nix

# Criar a configuração exclusivamente local:
cp local-config.example.nix local-config.nix

# Editar somente a cópia ignorada:
$EDITOR local-config.nix

# Aplicar o sistema:
sudo env "FLAKE_DIR=$PWD" nixos-rebuild switch --impure --flake .#willos
```

---

## 🚀 Como Aplicar Alterações Locais

Após editar qualquer arquivo de configuração ou dotfile neste repositório:

```bash
rebuild
```

### 🛡️ Recursos de Segurança & Auditoria Integrados:
- **Auditoria de Hardware & Discos**: Antes de executar o rebuild, o script inspeciona e valida se as partições e discos mapeados no hardware local estão ativos.
- **Barreira contra vazamento**: `local-config.nix` e `hardware-configuration.nix` precisam estar ignorados e não rastreados; caso contrário, o rebuild acusa o problema e para.
- **Alvo único**: Toda máquina aplica a mesma base com `.#willos`; identidade, hardware, localização e monitores são lidos somente dos arquivos locais.
- **Confirmação Interativa**: Exibe um resumo completo da geração atual, discos, GPU e alterações antes de aplicar.

Para conferir manualmente a separação:

```bash
git check-ignore -v hardware-configuration.nix local-config.nix
git ls-files --error-unmatch hardware-configuration.nix local-config.nix
```

O primeiro comando deve listar as regras do `.gitignore`; o segundo deve falhar, confirmando que nenhum dos arquivos está rastreado.

### ⚙️ Opções Úteis do Comando:
- `rebuild --info`: Apenas exibe o painel de auditoria de hardware e discos sem aplicar nada.
- `rebuild -u` / `--upgrade`: Atualiza todos os inputs do Flake (`nix flake update`) antes do rebuild.
- `rebuild -y` / `--yes`: Pula a confirmação interativa para automações.
- `rebuild --no-app-update-check`: Desativa a consulta de versões upstream de apps dedicados.
- `rebuild --fast`: Pula a sincronização remota do Git (modo offline/rápido).

O BetterKeePass acompanha a release estável mais recente do GitHub no rebuild
e no timer de sincronização. O checker fixa localmente a versão e os hashes
SHA-256 do desktop e da CLI para Linux amd64. O Nix verifica os dois arquivos
ao montar o pacote. `rebuild --info` apenas consulta e exibe o resultado.

O Caeluna Desktop vem instalado por padrão no WillOS. O rebuild e o timer de
sincronização consultam o manifesto SHA-256 de caeluna.org e selecionam
automaticamente a versão mais recente do AppImage Linux amd64. O Nix verifica
o SHA-256 do arquivo ao montar o pacote.

O wacli oferece quatro escolhas no terminal após a confirmação do rebuild.
Pode-se atualizar, pular, dispensar essa versão ou ignorar o app. Ao atualizar,
o checker valida o asset Linux amd64 e atualiza o pin em `pkgs/wacli.nix`.
As preferências ficam em `~/.local/state/willos/app-update-checker.json`.
Em modo não interativo, as revisões novas do wacli são apenas reportadas.
`--upgrade` continua atualizando os inputs do Flake como um todo.
- `rebuild --boot`: Adiciona a nova geração ao bootloader sem ativar imediatamente.
- `rebuild --test`: Testa a configuração temporariamente sem alterar o bootloader.

### Sincronização e rebuild automáticos

Para uma máquina acompanhar a branch `main` automaticamente, habilite no seu
`local-config.nix`:

```nix
willos.autoSync = {
  enable = true;
  interval = "15min";
  randomizedDelay = "2min";
  action = "switch";
};
```

Depois, execute `rebuild` uma vez para instalar o timer. A cada rodada ele:

- consulta o remoto sem alterar a URL de push;
- consulta a release estável do BetterKeePass e aplica uma nova geração quando
  muda a revisão do WillOS ou a release do BetterKeePass;
- adia a sincronização se houver arquivos locais modificados ou não rastreados;
- aceita somente atualização por fast-forward e recusa históricos divergentes;
- repete um rebuild que tenha falhado na próxima rodada.

Use `action = "boot"` se preferir apenas preparar a nova geração para o próximo
boot. O estado pode ser consultado com `systemctl list-timers willos-auto-sync.timer`
e os logs com `journalctl -u willos-auto-sync.service`.
