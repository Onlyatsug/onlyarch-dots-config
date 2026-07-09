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
