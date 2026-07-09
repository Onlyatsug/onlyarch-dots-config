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

Baixe manualmente em scripts e salve em `~/scripts/arch-check.sh` ou rode `git clone https://github.com/onlyatsug/onlyarch-dots-config` na sua pasta de preferência.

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

Baixe manualmente em scripts e salve em `~/scripts/arch-update.sh` ou rode `git clone https://github.com/onlyatsug/onlyarch-dots-config` na sua pasta de preferência.

**Uso:**

```bash
chmod +x arch-update.sh
./arch-update.sh
```

---

## 🚀 Instalação rápida

Resumo de tudo o que precisa ser feito uma única vez:

```bash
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

mkdir -p ~/scripts

# baixe e copie arch-check.sh e arch-update.sh para ~/scripts/
chmod +x ~/scripts/arch-check.sh ~/scripts/arch-atualizar.sh
```

Recomendação de uso no dia a dia: rode `arch-check.sh` → resolva qualquer alerta (serviços falhos, `.pacnew`) → só então rode `arch-update.sh`.
