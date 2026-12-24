# Segurança

Achou uma falha de segurança? Não abra uma issue pública. Use **Security > Report a vulnerability** nesta página: só o criador do projeto vê.

Vale para a versão mais recente.

## Como o app se protege

- A janela roda sem administrador. Só a parte que muda o Windows pede permissão, uma vez por operação.
- O aviso de versão nova é assinado (ECDSA P-256). O app confere a assinatura, o tamanho e o SHA-256 antes de trocar o arquivo, e recusa versão igual ou mais antiga.
- Nenhuma atualização é instalada sem clique.
- O registro para desfazer fica em `C:\Program Files\SXTh3us`, onde só administrador grava.
