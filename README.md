# Gap.AI-Toolkit

[![CI](https://github.com/Gustavo-Piccoli/Gap.AI-Toolkit/actions/workflows/ci.yml/badge.svg)](https://github.com/Gustavo-Piccoli/Gap.AI-Toolkit/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](./LICENSE)

> **Idioma / Language:** **Português (PT-BR)** | [English](./README.en.md)

**O que é:** um toolkit de engenharia com agentes de IA: regras de trabalho num `AGENTS.md` universal e 13 skills `gap-*`.
**Para quem:** quem usa **Claude Code** e/ou **Google Antigravity** no **Windows** e quer as mesmas regras e skills nos dois clientes, sem copiar arquivos.
**Em 2 minutos:** clone o repositório, rode `scripts\Setup-Environment.ps1` e, no Claude Code, digite `/gap-create-plan <o que você quer construir>`.

---

## O que tem aqui

### Regras universais: [`rules/AGENTS.md`](./rules/AGENTS.md)

Um único arquivo de regras, lido pelo Claude Code (via `@import` no `~/.claude/CLAUDE.md`) e pelo Antigravity (via plugin `user-preferences`). Cobre:

- perguntar antes de assumir requisitos e apresentar trade-offs antes de recomendar;
- hierarquia rasa de subagentes (um nível), nomes padronizados e encerramento de agentes ociosos;
- delegar leituras longas a subagentes que devolvem resumos curtos com `arquivo:linha`;
- debate entre agentes limitado a 3 rodadas, com escalonamento para o humano;
- consultar um grafo de conhecimento do repositório (graphify) antes de `grep`;
- higiene de Git, documentação que descreve só o estado atual e cuidados com encoding no PowerShell 5.1.

### Ciclo de planejamento adversarial (`gap-*-plan`)

```mermaid
flowchart LR
    Create["1. gap-create-plan<br/>(entrevista e plano)"] --> Review["2. gap-review-plan<br/>(auditoria paralela)"]
    Review -->|"findings abertos"| Fix["3. gap-fix-plan<br/>(resolução interativa)"]
    Fix --> Review
    Review -->|"aprovado"| Execute["4. gap-execute-plan<br/>(execução por subagentes)"]
    Execute --> Finish["5. gap-finish-plan<br/>(code review + testes)"]
```

| Skill | Papel |
| :--- | :--- |
| [`gap-create-plan`](./skills/gap-create-plan/SKILL.md) | Investiga o código, entrevista o usuário com perguntas numeradas e gera um plano autocontido a partir de um [template](./skills/gap-create-plan/references/plan-template.md). |
| [`gap-review-plan`](./skills/gap-review-plan/SKILL.md) | Revisa o plano com subagentes em paralelo e rastreia problemas com IDs estáveis (`F1`, `F2`...) entre ciclos. |
| [`gap-fix-plan`](./skills/gap-fix-plan/SKILL.md) | Discute cada finding aberto com o usuário e aplica as correções aprovadas no plano. |
| [`gap-execute-plan`](./skills/gap-execute-plan/SKILL.md) | Executa um plano aprovado despachando subagentes por tarefa e atualizando o checklist. |
| [`gap-finish-plan`](./skills/gap-finish-plan/SKILL.md) | Revisa a implementação contra o plano, roda os testes e gera um relatório de findings. |

Exemplo fictício completo em [`examples/todo-api-rate-limit/`](./examples/todo-api-rate-limit/): o [plano](./examples/todo-api-rate-limit/plano-todo-api-rate-limit.md) e o [relatório de revisão](./examples/todo-api-rate-limit/revisao-todo-api-rate-limit-v1.md).

### Outras skills

| Skill | Descrição |
| :--- | :--- |
| [`gap-fluxo`](./skills/gap-fluxo/SKILL.md) | Orquestra um pedido de ponta a ponta com spec-kit e decide, tarefa a tarefa, entre subagente nativo e Antigravity CLI (`agy`) via agentchattr. |
| [`gap-commit`](./skills/gap-commit/SKILL.md) | Stage, commit e push com checagem de segredos, `pull --rebase` e contorno de proxy. |
| [`gap-pr`](./skills/gap-pr/SKILL.md) | Gera título e descrição de PR a partir do histórico da branch e cria a PR no GitHub (`gh`) ou no Azure DevOps (REST). |
| [`gap-explain`](./skills/gap-explain/SKILL.md) | Modo de explicação técnica em blocos curtos, pensado para reduzir fadiga cognitiva (TDAH). |
| [`gap-create-skill`](./skills/gap-create-skill/SKILL.md) | Entrevista guiada para criar uma nova skill `gap-*`. |
| [`gap-create-subagent`](./skills/gap-create-subagent/SKILL.md) | Cria subagentes com privilégio mínimo de tools e escolha de modelo. |
| [`gap-switch-claude`](./skills/gap-switch-claude/SKILL.md) | Troca a conta ativa do Claude Code via `cswap`. |
| [`gap-organize-claude`](./skills/gap-organize-claude/SKILL.md) | Organiza as conversas do claude.ai: põe cada conversa no projeto adequado (pelas descrições, com blocos "Filhos" e "Desempate"), etiqueta o título como `[Pai] - assunto` ou `[Pai/Filho] - assunto` e move para a seção com o nome da etiqueta. Pergunta quando há dúvida entre dois destinos, mostra o plano antes e faz backup. |

---

## O que é autoral e o que é de terceiros

| Autoral (este repositório) | De terceiros (usado ou integrado, não incluído aqui) |
| :--- | :--- |
| `rules/AGENTS.md` | [superpowers](https://github.com/obra/superpowers) (plugin do Claude Code) |
| As 13 skills `gap-*` | [mattpocock/skills](https://github.com/mattpocock/skills) |
| `scripts/` (bootstrap, vínculo de workspaces, scanner de dados sensíveis, hook) | `skill-creator` e `modern-web-guidance`, de [anthropics/claude-plugins-official](https://github.com/anthropics/claude-plugins-official) |
| `adapters/` (templates de configuração) | graphify (pacote `graphifyy` no PyPI), usado pela regra "Graphify First" |
| | [spec-kit](https://github.com/github/spec-kit) e agentchattr, usados pela `gap-fluxo` |
| | caveman (skill de saída comprimida) e `cswap` (troca de contas), usado pela `gap-switch-claude` |

O catálogo do que o bootstrap espera encontrar está em [`adapters/extensions.json`](./adapters/extensions.json). As descrições lá são das próprias ferramentas.

---

## Requisitos

O toolkit é **Windows-first**: o bootstrap usa *Directory Junctions* e caminhos do Windows. O scanner roda em qualquer sistema.

- Windows 10/11 com **Windows PowerShell 5.1** ou **PowerShell 7+**
- **Git for Windows** (o hook `pre-commit` roda no `sh` dele)
- **Claude Code** e/ou **Google Antigravity** (`agy`)
- Opcional: os plugins e ferramentas de terceiros da tabela acima, para as skills que dependem deles (graphify e agentchattr precisam de Python)

## Instalação

```powershell
git clone https://github.com/Gustavo-Piccoli/Gap.AI-Toolkit.git
cd Gap.AI-Toolkit
powershell -ExecutionPolicy Bypass -File .\scripts\Setup-Environment.ps1
```

O `Setup-Environment.ps1` pode ser rodado de novo sempre que algo mudar. Ele:

1. instala o hook `pre-commit` neste repositório;
2. cria Junctions das skills `gap-*` em `~/.claude/skills`, `~/.gemini/config/skills` e `~/.agents/skills` (sem exigir administrador) e remove Junctions órfãs; com `-RemoveLegacyGustavoSkills $true`, também retira as skills legadas `gustavo-*` (pastas reais são movidas para `skills-legacy-backup\<data-hora>`, ao lado da pasta de skills, em vez de apagadas);
3. gera o `~/.claude/CLAUDE.md` importando `rules/AGENTS.md` e, se existirem, overlays locais como `~/.claude/CLAUDE.local.md` (o arquivo é **reescrito**: se você já tem instruções no seu `~/.claude/CLAUDE.md`, mova-as para um overlay antes de rodar);
4. sincroniza o plugin `user-preferences` do Antigravity.

Para que o Antigravity também leia o `CLAUDE.md` de cada repositório de uma pasta de projetos:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Link-WorkspaceAgents.ps1 -WorkspacePath "C:\caminho\dos\repositorios"
```

---

## Proteção contra vazamento de dados

O repositório convive em máquinas que também acessam ambientes de empresa, então há duas camadas de proteção:

- **[`scripts/Test-SensitiveData.ps1`](./scripts/Test-SensitiveData.ps1)** varre os arquivos versionados e os novos. As regras genéricas (tokens do GitHub, Anthropic, OpenAI, AWS e chaves privadas) ficam no script. Os padrões da sua organização ficam **fora do repositório**, num arquivo local:
  - `-PatternsFile <caminho>`, ou a variável `GAP_SENSITIVE_PATTERNS_FILE`, ou `%USERPROFILE%\.config\gap-toolkit\sensitive-patterns.txt`;
  - formato `Categoria<TAB>Regex`, como no [`sensitive-patterns.example.txt`](./scripts/sensitive-patterns.example.txt) (valores fictícios).

  O scanner nunca imprime o valor encontrado, só arquivo, linha e categoria, e também detecta literais quebrados por concatenação (`'ab' + 'cd'`).
- **[`scripts/hooks/pre-commit`](./scripts/hooks/pre-commit)** roda o scanner antes de cada commit e bloqueia o commit se o `git user.email` casar com algum padrão local (por exemplo, o domínio da empresa).

---

## Estrutura

```text
Gap.AI-Toolkit/
├── rules/AGENTS.md                  # regras universais para os agentes
├── skills/gap-*/                    # 13 skills (Claude Code e Antigravity)
├── adapters/                        # templates de configuração e catálogo de extensões
├── scripts/                         # bootstrap, vínculo de workspaces, scanner e hook
├── examples/todo-api-rate-limit/    # plano e revisão fictícios
└── .github/workflows/ci.yml         # PSScriptAnalyzer e varredura de segredos
```

## Desenvolvimento

```powershell
Invoke-ScriptAnalyzer -Path .\scripts -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
.\scripts\Test-SensitiveData.ps1 -PatternsFile .\scripts\sensitive-patterns.example.txt -RequirePatternsFile
```

O histórico de versões está no [CHANGELOG](./CHANGELOG.md).

## Licença

[MIT](./LICENSE) © Gustavo Auad Piccoli
