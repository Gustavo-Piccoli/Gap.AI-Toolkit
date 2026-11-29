---
name: gap-organize-claude
description: Organiza as conversas do claude.ai do usuário — põe cada conversa fora de projeto no projeto mais adequado (guiado pelas descrições dos projetos, incluindo os blocos "Filhos" e "Desempate"), dá a ela a etiqueta "[Pai]" ou "[Pai/Filho]" no título e a move para a seção da barra lateral com o nome da etiqueta. Agnóstica a quais projetos existem. Use quando o usuário pedir para organizar, arrumar, classificar ou limpar as conversas do Claude, esvaziar o "Recents" da barra lateral, ou rodar a gap-organize-claude.
---

# gap-organize-claude

Você organiza as conversas do claude.ai do usuário em três dimensões:

1. **Projeto**: toda conversa fora de projeto vai para o projeto que melhor descreve o assunto.
2. **Etiqueta no título**: `[Pai] - assunto` ou `[Pai/Filho] - assunto`. `Pai` é o nome do projeto sem colchetes. `Filho` é uma das etiquetas listadas no bloco "Filhos" da descrição desse projeto. Filhos são etiquetas, não projetos separados.
3. **Seção da barra lateral**: o nome da seção é igual à etiqueta, sem colchetes (`Claude`, `Claude/Assistentes`). A exceção são as conversas fixadas.

Não existe API pública para projetos e seções. Tudo roda como o próprio usuário, numa aba logada do claude.ai, pelo script [`scripts/claude-org.js`](./scripts/claude-org.js). Ele chama os mesmos endpoints internos que o app web usa. Esses endpoints não são documentados e podem mudar, então siga as checagens e o backup à risca.

## Regras invioláveis

- **Nunca apague** conversas, projetos ou seções.
- **Nunca crie projetos.** Se nenhum projeto servir, sugira um ao usuário e deixe a conversa como está.
- **Conversas fixadas continuam fixadas.** Elas podem ganhar projeto e título novo, mas nunca recebem seção, porque isso as tira de "Fixados".
- **Seções escolhidas à mão são respeitadas.** Uma conversa na seção `Arquivo` fica lá.
- **Em dúvida entre dois destinos, pergunte.** Nunca escolha sozinho quando a conversa servir para dois projetos ou duas etiquetas e o "Desempate" não decidir.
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
2. Rode `const guide = await gapOrg.projectGuide()`. Para cada projeto ativo, o resultado traz:
   - `tag`, o nome sem colchetes;
   - `summary`, `includes` ("Entra") e `excludes` ("Não entra");
   - `children`, os filhos, cada um com seu `tag`, `includes` e `excludes`;
   - `tieBreak`, o bloco "Desempate";
   - `tags`, as etiquetas válidas daquele projeto.
3. Rode `gapOrg.pending(snap, guide)`. O resultado tem três listas:
   - `noProject`: conversas sem projeto, a classificar;
   - `badTag`: título sem etiqueta ou com uma etiqueta que não é válida para o projeto da conversa;
   - `wrongSection`: conversas não fixadas fora da seção da sua etiqueta (`expectedSection`).
4. Se as três listas estiverem vazias, diga que está tudo organizado e pare.

## 3. Conferir as descrições

1. As descrições dos projetos são o único critério de classificação. Projetos arquivados não aparecem no `guide` e nunca recebem conversas.
2. Se um projeto ativo não tiver "Entra:" e "Não entra:", avise o usuário antes de classificar:
   - leia o começo de algumas conversas dele com `gapOrg.readStarts([...uuids])`;
   - proponha uma descrição no formato abaixo;
   - grave com `gapOrg.setProjectDescription(uuid, texto)` só depois que ele aprovar o texto exato.
3. Formato esperado de uma descrição, com um item por linha:

```
<resumo do projeto>
Entra: ...
Não entra: ... (→ [Outro])
Filhos:
- [Pai/Filho]. Entra: ... Não entra: ... (→ [Pai])
Desempate: ...
```

## 4. Classificar e nomear

Para as conversas de `noProject`, e para as de `badTag` que precisarem de etiqueta:

1. Leia o começo com `gapOrg.readStarts(uuids)`. Esse comando traz até 3 mensagens, com 600 caracteres cada. Não leia conversas inteiras, porque o começo basta e custa bem menos.
2. Escolha o **projeto**:
   - compare o assunto com o "Entra" e o "Não entra" de cada projeto;
   - um "Não entra" que aponta para outro projeto (`→ [Outro]`) manda a conversa para lá;
   - quando dois projetos servirem, aplique o "Desempate" dos dois.
3. Escolha a **etiqueta** dentro do projeto:
   - use um filho **só quando ele for óbvio** pelo "Entra" do filho;
   - sem contexto claro, use o pai.
4. Marque a confiança como **alta** ou **baixa**. É baixa quando o "Desempate" não resolve entre dois destinos, quando nenhum projeto serve bem ou quando a conversa está vazia. **Toda conversa de confiança baixa vira pergunta ao usuário**, com os dois destinos e o motivo da dúvida.
5. Monte o título `[Etiqueta] - assunto`:
   - A etiqueta vem entre colchetes, sem espaços em volta da barra e com no máximo um nível de filho.
   - O assunto começa pela palavra que o usuário digitaria na busca: o nome da ferramenta, do sistema, da disciplina ou da pessoa.
   - Não repita a etiqueta no assunto.
   - Use o idioma das conversas, maiúscula só na primeira palavra e em nomes próprios ou siglas, e sem ponto final. Mire em até ~60 caracteres.
   - Séries seguem `Nome N - parte`, com a numeração preservada.
   - Não exponha no título detalhes pessoais sensíveis (saúde, terapia, relacionamentos, finanças, notas e classificações) além do que o título antigo já mostrava. Prefira um termo neutro.
   - Se o título atual já tem a etiqueta certa e descreve bem o assunto, mantenha-o.
6. A **seção de destino** é sempre a etiqueta sem colchetes (`Pessoal/Tecnologia`). Para `wrongSection`, use `expectedSection`. Não precisa ler a conversa.

## 5. Mostrar o plano e pedir aprovação

Mostre ao usuário uma tabela: **título atual → projeto → etiqueta/seção → título novo**. Separe:

- **Confiança alta**: o que será aplicado.
- **Perguntas**: cada conversa de confiança baixa, com as duas opções e o motivo da dúvida.
- **Sem projeto adequado**: conversas que ficam como estão, com sugestão de projeto novo, se houver.
- **Fixadas**: diga que ganham projeto e título, mas continuam em "Fixados".

Peça aprovação explícita. Ajuste o plano conforme a resposta e mostre de novo só o que mudou.

## 6. Executar

Na ordem abaixo, em lotes, conferindo o retorno de cada chamada:

1. **Projeto e título:** `await gapOrg.applyChatOps([{uuid, projectUuid, name}, ...])`. Cada item pode trazer só `projectUuid`, só `name` ou os dois.
2. **Seções:** `await gapOrg.assignSections([{uuid, section}, ...])`, **só com conversas não fixadas**, com `section` igual à etiqueta. Essa chamada cria as seções que faltarem, marca cada conversa e grava a barra lateral numa única escrita.
3. Itens com `ok: false` ou em `failed`: espere alguns segundos e tente de novo **uma vez**. Se falhar de novo, reporte.

## 7. Verificar e reportar

1. Tire um novo `snapshot()` e rode `pending(snap, guide)`. As listas devem estar vazias, salvo o que o usuário decidiu deixar de fora.
2. Confira que as conversas fixadas antes continuam com `pinned: true`.
3. Recarregue `https://claude.ai/recents` para a barra lateral refletir as mudanças. As seções mostram uma conversa só depois que a lista de recentes a carrega; rolar a lista até o fim resolve.
4. Reporte em poucas linhas: quantas conversas foram para cada etiqueta, quantas foram renomeadas, o que ficou de fora e por quê, e o caminho do backup.

## Desfazer

Com o arquivo de backup:

- **Barra lateral:** `await gapOrg.restoreSidebarStore(backup.rawSidebarStore)`.
- **Títulos e projetos:** `await gapOrg.restoreChats(backup.chats)`, em lotes de ~15. Esse comando devolve os títulos e os projetos de origem. Uma conversa que estava sem projeto não volta a ficar sem projeto; mova-a pela interface, se for preciso.
