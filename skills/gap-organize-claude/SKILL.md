---
name: gap-organize-claude
description: Organiza as conversas do claude.ai do usuário — põe cada conversa fora de projeto no projeto mais adequado (guiado pelas descrições dos projetos), move-a para a seção da barra lateral equivalente ao projeto e a renomeia como "<projeto> - <assunto principal>". Agnóstica a quais projetos existem. Use quando o usuário pedir para organizar, arrumar, classificar ou limpar as conversas do Claude, esvaziar o "Recents" da barra lateral, ou rodar a gap-organize-claude.
---

# gap-organize-claude

Você organiza as conversas do claude.ai do usuário em três dimensões:

1. **Projeto**: toda conversa fora de projeto vai para o projeto que melhor descreve o assunto.
2. **Seção da barra lateral**: toda conversa (exceto as fixadas) fica na seção equivalente ao seu projeto, e assim sai de "Recents".
3. **Nome**: toda conversa que você organiza recebe o nome `<nome exato do projeto> - <assunto principal>`.

Não existe API pública para projetos e seções. Tudo roda como o próprio usuário, numa aba logada do claude.ai, pelo script [`scripts/claude-org.js`](./scripts/claude-org.js). Ele chama os mesmos endpoints internos que o app web usa. Esses endpoints não são documentados e podem mudar, então siga as checagens e o backup à risca.

## Regras invioláveis

- **Nunca apague** conversas, projetos ou seções.
- **Nunca crie projetos.** Se nenhum projeto servir, sugira um ao usuário e deixe a conversa como está.
- **Conversas fixadas continuam fixadas.** Elas podem ganhar projeto e nome novo, mas nunca recebem seção, porque isso as tira de "Fixados".
- **Nada é alterado antes da aprovação do usuário** para o plano completo. Se ninguém puder aprovar (execução agendada ou sem usuário presente), pare no plano.
- **Backup antes de qualquer escrita.**
- Se o script lançar um erro de formato ("unexpected ... shape", "has no ... entry"), **pare** e reporte. Não tente adaptar a estrutura por conta própria.

## 1. Preparar o navegador

1. Use qualquer ferramenta de navegador com execução de JavaScript que esteja disponível (Claude in Chrome, o navegador embutido do app Claude, ou outra). Se houver uma skill própria para essa ferramenta, leia-a antes.
2. Abra `https://claude.ai/recents` numa aba. Se a página pedir login, peça ao usuário para entrar e espere. Você nunca digita credenciais.
3. Leia o arquivo `scripts/claude-org.js` desta skill e execute o conteúdo inteiro na aba. Ele deve retornar `gapOrg ready`.
4. O script some quando a página recarrega. Antes de cada chamada, se `window.gapOrg` não existir, injete-o de novo.
5. As chamadas de JavaScript costumam ter limite de ~45 s. Processe em lotes de no máximo ~15 conversas por chamada.

## 2. Backup e levantamento

1. Rode `JSON.stringify(await gapOrg.snapshot())` e salve o resultado em `claude-org-backup-<AAAA-MM-DD-HHmm>.json`, no diretório de trabalho. O backup tem nome, projeto, seção e fixação de cada conversa, além da configuração bruta da barra lateral. Diga ao usuário onde o arquivo ficou.
2. Rode `gapOrg.pending(snap)` sobre o snapshot. O resultado tem três listas:
   - `noProject`: conversas sem projeto, a classificar;
   - `wrongSection`: conversas em projeto mas fora da seção equivalente;
   - `noPrefix`: conversas cujo nome não começa com `<projeto> - `.
3. Se as três listas estiverem vazias, diga que está tudo organizado e pare.

## 3. Conhecer os projetos

1. Use `snap.projects` (`name`, `description`, `archived`). Projetos arquivados nunca recebem conversas novas, mas as conversas que já estão neles também ganham seção e prefixo.
2. As descrições dos projetos são o critério de classificação. Se um projeto ativo estiver sem descrição:
   - leia o começo de algumas conversas dele com `gapOrg.readStarts([...uuids])`;
   - proponha ao usuário uma descrição curta com "Entra:" e, se fizer sentido, "Não entra:";
   - grave com `gapOrg.setProjectDescription(uuid, texto)` só depois que ele aprovar o texto exato.
3. **Subprojetos** são projetos cujo nome repete o prefixo de outro, por exemplo `[Estudos] - Disciplina X` e `[Estudos]`. A seção deles é a do projeto principal (`gapOrg.sectionFor(nome)`).

## 4. Classificar e nomear

Para as conversas de `noProject`, e para as de `noPrefix` que precisarem de nome:

1. Leia o começo com `gapOrg.readStarts(uuids)`. Esse comando traz até 3 mensagens, com 600 caracteres cada. Não leia conversas inteiras, porque o começo basta e custa bem menos.
2. Escolha o projeto pela descrição:
   - Coloque num subprojeto **só se o assunto for obviamente dele**. Senão, use o projeto principal.
   - Marque a confiança como **alta** ou **baixa**. É baixa quando dois projetos servem igualmente, quando nenhum serve bem ou quando a conversa está vazia.
3. Monte o nome:
   - Formato: `<nome exato do projeto> - <assunto principal>`. O prefixo é o **nome do projeto, sem nada acrescentado**. Em subprojeto, o prefixo é o nome completo do subprojeto (`[Estudos] - Disciplina X - Resumo do capítulo 3`).
   - O assunto diz o ponto principal que a conversa abordou, de forma específica. Use o idioma das conversas, maiúscula só na primeira palavra e em nomes próprios ou siglas, e sem ponto final. Mire em até ~60 caracteres.
   - Mantenha a numeração de séries (`Parte 1`, `PT2`, `0/1/2`) no fim do nome.
   - Não exponha no título detalhes pessoais sensíveis (saúde, terapia, relacionamentos, finanças, notas e classificações) além do que o nome antigo já mostrava. Prefira um termo neutro.
   - Se o nome atual já tem o prefixo certo e descreve bem o assunto, mantenha-o.
4. Para `wrongSection`, o destino é `gapOrg.sectionFor(projeto)`. Não precisa ler a conversa.

## 5. Mostrar o plano e pedir aprovação

Mostre ao usuário uma tabela: **nome atual → projeto → seção → nome novo**. Separe:

- **Confiança alta**: o que será aplicado.
- **Confiança baixa**: cada conversa com 2 opções de projeto e o motivo da dúvida. Pergunte qual usar ou se deve ficar de fora.
- **Sem projeto adequado**: conversas que ficam como estão, com sugestão de projeto novo, se houver.
- **Fixadas**: diga que ganham projeto e nome, mas continuam em "Fixados".

Peça aprovação explícita. Ajuste o plano conforme a resposta e mostre de novo só o que mudou.

## 6. Executar

Na ordem abaixo, em lotes, conferindo o retorno de cada chamada:

1. **Projeto e nome:** `await gapOrg.applyChatOps([{uuid, projectUuid, name}, ...])`. Cada item pode trazer só `projectUuid`, só `name` ou os dois.
2. **Seções:** `await gapOrg.assignSections([{uuid, section}, ...])`, **só com conversas não fixadas**. Essa chamada cria as seções que faltarem, marca cada conversa e grava a barra lateral numa única escrita.
3. Itens com `ok: false` ou em `failed`: espere alguns segundos e tente de novo **uma vez**. Se falhar de novo, reporte.

## 7. Verificar e reportar

1. Tire um novo `snapshot()` e rode `pending()`. As listas devem estar vazias, salvo o que o usuário decidiu deixar de fora.
2. Confira que as conversas fixadas antes continuam com `pinned: true`.
3. Recarregue `https://claude.ai/recents` para a barra lateral refletir as mudanças. As seções mostram uma conversa só depois que a lista de recentes a carrega; rolar a lista até o fim resolve.
4. Reporte em poucas linhas: quantas conversas foram para cada projeto e seção, quantas foram renomeadas, o que ficou de fora e por quê, e o caminho do backup.

## Desfazer

Com o arquivo de backup:

- **Barra lateral:** `await gapOrg.restoreSidebarStore(backup.rawSidebarStore)`.
- **Nomes e projetos:** `await gapOrg.restoreChats(backup.chats)`, em lotes de ~15. Esse comando devolve os nomes e os projetos de origem. Uma conversa que estava sem projeto não volta a ficar sem projeto; mova-a pela interface, se for preciso.
