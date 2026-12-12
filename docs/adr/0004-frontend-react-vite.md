# ADR 0004. Frontend em React e Vite

- **Situação:** aceita
- **Data:** 11/12/2026
- **Fase:** 0

## Contexto

Toda a regra fiscal fica no backend Java. O frontend é uma aplicação autenticada (não precisa de SEO),
com formulários longos (nova NFe), tabelas com filtro (lista de documentos) e uma tela de PDV rápida
para a NFCe. Precisa ser acessível (WCAG 2.2 AA) e barata de hospedar.

## Opções consideradas

1. **Next.js.** Renderização no servidor e rotas de API, mas isso duplica o papel do backend Java e
   exige um servidor Node para o SSR.
2. **Angular.** Completo e opinativo, porém mais pesado para um time pequeno e com menos componentes
   prontos no estilo desejado.
3. **React com TypeScript e Vite (SPA).** Build estático servido por CDN, ecossistema amplo, e
   componentes shadcn/ui copiados para dentro do repositório.

## Decisão

Opção 3. React, TypeScript e Vite, com shadcn/ui, Tailwind, Radix, TanStack Table, React Hook Form,
Zod e cmdk.

## Consequências

- Hospedagem estática, sem servidor Node.
- Componentes ficam no repositório, sem lock-in de biblioteca visual, e o Radix entrega acessibilidade.
- Sem SSR, a primeira carga depende do bundle. Divisão de código por rota resolve.
- Verificação de acessibilidade com axe entra no CI.
