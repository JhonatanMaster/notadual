# NotaDual, frontend

SPA em React, TypeScript e Vite. Visão geral do projeto no [README principal](../README.md) e detalhes
técnicos no [README técnico](../docs/README-TECNICO.md).

## Comandos

```bash
npm ci            # instala as dependências exatas do package-lock.json
npm run dev       # servidor de desenvolvimento em http://localhost:5173
npm run lint      # oxlint, falha com qualquer aviso
npm test          # vitest com Testing Library
npm run build     # checagem de tipos e build de produção em dist/
```

Requer Node 22 e npm 10.

## Organização

| Pasta | Conteúdo |
|---|---|
| `src/ambiente/` | `EnvProvider` (ambiente pela rota), faixa de homologação e chave de troca com confirmação |
| `src/components/layout/` | App shell: menu lateral recolhível, topo com trilha, busca e chave de ambiente |
| `src/components/status/` | `StatusBadge` e o mapa único de status de documento |
| `src/components/ui/` | Componentes do shadcn/ui (copiados para o repositório, editáveis) |
| `src/lib/` | Regras de ambiente pela rota e cliente HTTP que envia o header `X-NotaDual-Ambiente` |
| `src/paginas/` | Páginas. Nesta fase, estados vazios de cada item do menu e a página 404 |
| `src/rotas/` | Menu e rotas, gerados da mesma lista para nunca divergirem |
| `src/tema/` | Tema claro e escuro, seguindo o sistema com troca manual |

## Ambiente pela rota

- Rotas normais são **produção**. O prefixo `/h/` é **homologação**.
- O prefixo diferencia maiúsculas: `/H/eventos` não abre homologação, cai como página inexistente de
  produção. Assim a tela e o header enviado à API nunca ficam em ambientes diferentes.
- Em homologação o `<html>` recebe `data-env="homolog"`, o título da aba ganha `[HOMOLOG]`, aparece a
  faixa magenta fixa de 32px (sem botão de fechar) e uma borda de 4px em volta da tela.
- Trocar de ambiente sempre pede confirmação.
- O cliente HTTP (`src/lib/http.ts`) envia o ambiente no header `X-NotaDual-Ambiente`. O backend confere,
  mas quem decide o `tpAmb` é sempre o servidor.
- Resposta sem corpo (204, `Content-Length: 0` ou texto vazio) devolve `undefined` em vez de quebrar na
  leitura do JSON.

## Tokens de design

Todas as cores ficam em CSS variables em `src/index.css` (`--primary`, `--bg`, `--surface`, `--text`,
`--muted`, `--border`, `--status-*` e `--env-homolog`), com um conjunto para o modo claro e outro para o
escuro. Componente não usa cor fixa. O magenta é exclusivo da homologação.

Fontes Inter e JetBrains Mono vêm de pacotes `@fontsource-variable`, empacotadas no build, sem CDN.
