# Manunteção do Sistema
> O fluxo ocorre em 3 etapas para manter um sistema saudável, limpo e previsível: automações em segundo plano, diagnóstico preventivo, e uma atualização + limpeza segura.

[![Distro](https://img.shields.io/badge/distro-CachyOS-4274D9)]()

---

## Visão geral

Esta documentação organiza a manutenção do Arch Linux em três camadas complementares:

| Etapa | Tipo | Frequência | Objetivo |
|---|---|---|---|
| **Infraestrutura** | Configuração única (systemd + hooks) | Roda sozinha, sempre | Evitar acúmulo de logs, versões antigas de pacotes e órfãos silenciosos |
| **Diagnóstico** | Script manual (`arch-check.sh`) | Antes de cada atualização | Garantir que o sistema está saudável *antes* de aplicar mudanças |
| **Atualização** | Script manual (`arch-update.sh`) | A cada atualização | Atualizar (oficial + AUR) e limpar resíduos com segurança |

> **Por que separar diagnóstico de atualização?** Rodar tudo em um único script esconde problemas: se o sistema já tinha um serviço quebrado ou um `.pacnew` pendente, você quer saber *antes* de empilhar pacotes novos em cima disso — não descobrir depois que algo parou de funcionar.

---

Pré-requisitos

- Arch Linux (ou derivados compatível com o Pacman) atualizado com acesso a `sudo`.
- [`yay`](https://aur.archlinux.org/packages/yay/) instalado, para gerenciar pacotes oficiais e do AUR em conjunto.
- `pacman-contrib` para os utilitários `paccache` e `checkupdates`.

```bash
# Se ainda não tiver o yay instalado:
sudo pacman -S --needed base-devel git
git clone https://aur.archlinux.org/yay.git
cd yay && makepkg -si
```

---

## Etapa 1: Automações de Infraestrutura (Configuração Única)

Configurações nativas que rodam em segundo plano via **Systemd** e **Hooks do Pacman**. Configure uma vez e o sistema se mantém sozinho.

### 1.1 Limpeza automática de logs (journald)

Evita o crescimento infinito dos logs do sistema, retendo apenas as últimas duas semanas de histórico.

```bash
sudo nano /etc/systemd/journald.conf
```

Descomente (remova o `#`) e ajuste a linha `MaxRetentionSec`:

```ini
MaxRetentionSec=2week
```

Salve (`Ctrl+O`, `Enter`, `Ctrl+X`) e aplique a alteração:

```bash
sudo systemctl restart systemd-journald
```

### 1.2 Controle do cache do gerenciador de pacotes (paccache)

Vamos ativar o timer do `pacman-contrib`. Ele roda semanalmente e mantém as **3 versões mais recentes** de cada pacote — o suficiente para permitir *downgrade* caso alguma atualização quebre algo.

```bash
# Instala o pacote de utilitários oficiais
sudo pacman -S pacman-contrib --needed

# Ativa e inicia o timer
sudo systemctl enable --now paccache.timer
```

Verifique quando será a próxima execução:

```bash
systemctl list-timers paccache.timer
```

### 1.3 Alerta automático de pacotes órfãos pós-transação

Cria um *hook* do Pacman que varre o sistema em busca de pacotes órfãos logo após qualquer instalação ou remoção — sem precisar lembrar de rodar isso manualmente.

```bash
sudo mkdir -p /etc/pacman.d/hooks
sudo nano /etc/pacman.d/hooks/orphans-check.hook
```

Conteúdo do arquivo:

```ini
[Trigger]
Operation = Upgrade
Operation = Remove
Type = Package
Target = *

[Action]
Description = Verificando a base de dados por pacotes órfãos...
When = PostTransaction
Exec = /usr/bin/bash -c "/usr/bin/pacman -Qdt || true"
```

>  O `|| true` garante que o hook nunca falhe uma transação do Pacman, mesmo que não existam órfãos — ele apenas informa.

---

## Etapa 2: Antes do Update (Diagnóstico Preventivo)

Antes de disparar a atualização, este script audita a saúde do sistema para garantir que os pacotes novos não sejam aplicados sobre falhas já existentes.

**O que ele verifica:**

| Passo | Verificação | Ação em caso de problema |
|---|---|---|
| 1 | Serviços `systemd` com falha | Lista os serviços afetados |
| 2 | Erros críticos no journal do boot atual | Mostra as 20 primeiras ocorrências |
| 3 | Arquivos `.pacnew` / `.pacsave` pendentes | Recomenda rodar `pacdiff` |
| 4 | Snapshot da lista de pacotes instalados | Salva backup em `~/.cache/arch-backups/` |

### Script: `arch-check.sh`

Salve em `~/scripts/arch-check.sh`:

```bash
#!/usr/bin/env bash
# arch-check.sh - Diagnóstico de Saúde do Sistema

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}=== PASSO 1: VERIFICANDO SERVIÇOS FALHADOS ===${NC}"
if systemctl --failed --quiet | grep -q "0 loaded units listed"; then
    echo -e "${GREEN}[✓] Nenhum serviço do systemd falhou.${NC}"
else
    echo -e "${RED}[!] Serviços com falha encontrados:${NC}"
    systemctl --failed --no-pager
fi

echo -e "\n${BLUE}=== PASSO 2: BUSCANDO ERROS GRAVES NOS LOGS ===${NC}"
# Exibe apenas erros críticos (Priority 3 ou menor) do boot atual
sudo journalctl -p 3 -xb --no-pager | head -n 20

echo -e "\n${BLUE}=== PASSO 3: CONFLITOS DE CONFIGURAÇÃO (.PACNEW/.PACSAVE) ===${NC}"
PACFILES=$(find /etc -regextype posix-extended -regex ".*\.pac(new|save)" 2>/dev/null || true)
if [ -n "$PACFILES" ]; then
    echo -e "${RED}[!] Arquivos de configuração pendentes encontrados:${NC}"
    echo "$PACFILES"
    echo -e "${YELLOW}[i] Recomenda-se rodar 'pacdiff' para mesclá-los antes de atualizar.${NC}"
else
    echo -e "${GREEN}[✓] Nenhum conflito de configuração pendente.${NC}"
fi

echo -e "\n${BLUE}=== PASSO 4: SNAPSHOT DE SEGURANÇA DA LISTA DE PACOTES ===${NC}"
BACKUP_DIR="$HOME/.cache/arch-backups"
mkdir -p "$BACKUP_DIR"
pacman -Qqe > "$BACKUP_DIR/pkglist-official.txt"
pacman -Qqm > "$BACKUP_DIR/pkglist-aur.txt"
echo -e "${GREEN}[✓] Backup das listas de pacotes salvo em ~/.cache/arch-backups/${NC}"
```

**Uso:**

```bash
chmod +x arch-check.sh
./arch-check.sh
```

---

## Etapa 3: A Atualização e Limpeza (Execução Profunda)

Depois que a Etapa 2 confirma que o sistema está estável, este script atualiza tudo (oficiais + AUR) e faz uma limpeza cirúrgica dos resíduos temporários acumulados.

**O que ele faz:**

1. Atualiza pacotes oficiais e do AUR via `yay -Syu`.
2. Remove dependências de compilação que não são mais necessárias (`yay -Yc`).
3. Remove pacotes órfãos do sistema.
4. Limpa o cache de build antigo do AUR (`yay -Sc`).
5. Limpa `~/.cache`, preservando os backups gerados na Etapa 2.

### Script: `arch-update.sh`

Salve em `~/scripts/arch-update.sh`:

```bash
#!/usr/bin/env bash
# arch-atualizar.sh - Atualização Completa e Faxina Segura

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

echo -e "${YELLOW}[*] Atualizando sistema completo (Oficiais + AUR via Yay)...${NC}"
# 'yay' nativamente gerencia tanto a sincronização do pacman quanto o AUR com segurança
yay -Syu

echo -e "\n${YELLOW}[*] Removendo dependências de compilação desnecessárias do Yay...${NC}"
yay -Yc --noconfirm

echo -e "\n${YELLOW}[*] Removendo pacotes órfãos do sistema...${NC}"
if pacman -Qtdq > /dev/null 2>&1; then
    sudo pacman -Rns $(pacman -Qtdq) --noconfirm
else
    echo -e "${GREEN}[✓] Nenhum pacote órfão detectado para remoção.${NC}"
fi

echo -e "\n${YELLOW}[*] Limpando arquivos temporários de build do Yay...${NC}"
# Limpa caches de compilação antigos do AUR sem remover pacotes baixados válidos
yay -Sc --noconfirm

echo -e "\n${YELLOW}[*] Limpando cache local de usuário (~/.cache)...${NC}"
# Preserva o diretório de backups criado na etapa anterior e limpa o restante do lixo temporário
find "$HOME/.cache" -mindepth 1 -maxdepth 1 -not -name "arch-backups" -exec rm -rf {} + 2>/dev/null || true

echo -e "\n${GREEN}=== SISTEMA ATUALIZADO E LIMPO COM SUCESSO! ===${NC}"
```

**Uso:**

```bash
chmod +x arch-update.sh
./arch-update.sh
```

---

## 🚀 Instalação rápida

Resumo de tudo o que precisa ser feito uma única vez:

```bash
# 1. Etapa 1 — infraestrutura
sudo sed -i 's/^#MaxRetentionSec=.*/MaxRetentionSec=2week/' /etc/systemd/journald.conf
sudo systemctl restart systemd-journald

sudo pacman -S pacman-contrib --needed
sudo systemctl enable --now paccache.timer

sudo mkdir -p /etc/pacman.d/hooks
sudo tee /etc/pacman.d/hooks/orphans-check.hook > /dev/null << 'EOF'
[Trigger]
Operation = Upgrade
Operation = Remove
Type = Package
Target = *

[Action]
Description = Verificando a base de dados por pacotes órfãos...
When = PostTransaction
Exec = /usr/bin/bash -c "/usr/bin/pacman -Qdt || true"
EOF

# 2. Scripts das Etapas 2 e 3
mkdir -p ~/scripts
# baixe e copie arch-check.sh e arch-update.sh para ~/scripts/
chmod +x ~/scripts/arch-check.sh ~/scripts/arch-atualizar.sh
```

Recomendação no dia a dia: rode `arch-check.sh` → resolva qualquer alerta (serviços falhos, `.pacnew`) → só então rode `arch-update.sh`.
