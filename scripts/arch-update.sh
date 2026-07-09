#!/usr/bin/env bash
# arch-update.sh - Atualização Completa e Faxina Segura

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
