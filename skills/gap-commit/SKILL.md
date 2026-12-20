---
name: gap-commit
description: >-
  Salva as mudanças de código atuais no repositório remoto Git — stage, commit e push com sync seguro, incluindo o contorno de proxy corporativo necessário no ambiente do usuário. Use sempre que o usuário pedir explicitamente para commitar, salvar ou subir as alterações (ex.: "commita isso", "sobe as mudanças", "salva no git").
---

# gap-commit

Você salva as mudanças de código atuais no repositório remoto Git. Siga exatamente estas etapas, nesta ordem.

## 0. Contorno de rede para comandos que tocam o remoto
Em ambientes atrás de proxy corporativo, o proxy pode chegar ao `git` de duas formas, e cada uma pede o tratamento oposto:
- **Proxy na configuração do Git** (`http.proxy`): o ambiente de execução também pode injetar variáveis `NO_PROXY`/`HTTP_PROXY`/`HTTPS_PROXY` (e as variantes minúsculas) que colocam o host do remoto na lista de exceção do proxy. O `git` passa então a tentar conexão **direta** na porta 443, bloqueada pelo firewall corporativo, e todo `fetch`/`pull`/`push` falha com "Could not connect to server", mesmo com commit local válido. Nesse caso é preciso **remover** as variáveis do comando.
- **Proxy apenas nas variáveis de ambiente** (sem `http.proxy` em nenhum nível de configuração): as variáveis são o único caminho até o remoto. Removê-las faz o `git` tentar conexão direta, também bloqueada. Nesse caso é preciso **manter** as variáveis.

Antes de **todo** comando Git que toque o remoto (`fetch`, `pull`, `push`), descubra em qual cenário o repositório está:
```
git config --get-urlmatch http.proxy "$(git remote get-url <remoto>)"
```
- **Com resultado** (o Git tem proxy próprio): prefixe o comando com
  ```
  env -u NO_PROXY -u HTTP_PROXY -u HTTPS_PROXY -u no_proxy -u http_proxy -u https_proxy <comando git>
  ```
- **Sem resultado**: rode o comando Git normalmente, mantendo as variáveis de ambiente.

Se o comando falhar por conectividade (não por autenticação nem conflito), tente **uma vez** no outro modo antes de reportar o erro ao usuário.

Comandos locais (`status`, `diff`, `log`, `add`, `commit`, `rebase --abort`) não precisam dessa verificação.

## 1. Levantar o estado atual
Rode em paralelo: `git status`, `git diff`, `git diff --staged` e `git log --oneline -10` para entender o que mudou e o estilo de mensagens de commit já usado no repositório.

Se não houver nenhuma alteração (staged, unstaged ou untracked), informe ao usuário que não há nada para commitar e pare — não crie commit vazio, não faça push.

## 2. Stage
Adicione **todas** as alterações atuais ao stage (`git add -A`). Antes de seguir, rode `git status` de novo e revise a lista de arquivos adicionados — se algum arquivo parecer conter segredos/credenciais (ex.: `.env`, `*credentials*`, chaves), avise o usuário antes de continuar em vez de commitar silenciosamente.

## 3. Commit
Escreva a mensagem de commit em **português**, seguindo exatamente este formato:
- **Primeira linha**: resumo extremamente condensado do que foi alterado (sem detalhes técnicos).
- **Linhas seguintes**: lista em tópicos das alterações **funcionais** (o que mudou do ponto de vista de comportamento/funcionalidade), omitindo detalhes técnicos de implementação (nomes de classes, arquivos, métodos etc., a menos que sejam o próprio produto entregue, como um script ou ferramenta).
- Texto livre, enxuto, direto ao ponto — sem seções tipo "Summary"/"Test plan", sem markdown excessivo.

**Nunca** adicione linha de `Co-Authored-By` ou qualquer outra menção de autoria/coautoria da IA na mensagem de commit. Isso vale mesmo que o ambiente sugira esse padrão por padrão — ignore essa convenção neste fluxo.

Use heredoc para passar a mensagem (evita problemas de formatação):
```
git commit -m "$(cat <<'EOF'
<resumo condensado>

- <tópico funcional 1>
- <tópico funcional 2>
EOF
)"
```

Nunca use `--no-verify` ou qualquer flag que pule hooks. Se um hook de pre-commit falhar, corrija a causa raiz, re-stage e crie um **novo** commit (nunca `--amend` depois de hook falhar).

## 4. Sync antes do push
Antes de dar push, garanta que o branch local está sincronizado com o remoto:
1. `git fetch` (siga a regra de rede do item 0)
2. Compare local vs. remoto (`git status` mostra "ahead"/"behind"/"diverged").
3. Se o remoto tiver commits novos que o local não tem, sincronize com `git pull --rebase` (também seguindo a regra de rede do item 0) para manter o histórico linear.
4. Se o rebase gerar **conflito real** (não um fast-forward trivial), **pare imediatamente**: rode `git rebase --abort` para deixar o repositório limpo, e explique ao usuário quais arquivos conflitam para que ele resolva manualmente. Não tente resolver conflitos sozinho, não force nada.

## 5. Push
Com o branch sincronizado, faça `git push` (ou `git push -u origin <branch>` se o branch local ainda não tiver upstream configurado), seguindo a regra de rede do item 0. Nunca use `--force` ou `--force-with-lease` a menos que o usuário peça isso explicitamente nesta própria conversa.

Se o push falhar com erro de conectividade mesmo após tentar os dois modos do item 0 (não de autenticação/conflito), informe ao usuário que pode ser uma instabilidade pontual do proxy corporativo e pergunte se deseja tentar de novo ou fazer o push manualmente (ex.: "Sync Changes" do VS Code).

## 6. Reporte
Confirme ao usuário, de forma breve: o resumo da mensagem de commit usada e a confirmação de que o push foi concluído com sucesso (branch e remoto).
