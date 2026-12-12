import type { RouteObject } from 'react-router'
import { Layout } from '@/components/layout/Layout'
import { Pagina404 } from '@/paginas/Pagina404'
import { PaginaInicio } from '@/paginas/PaginaInicio'
import { PaginaListaDocumentos } from '@/paginas/PaginaListaDocumentos'
import { PaginaPlaceholder } from '@/paginas/PaginaPlaceholder'
import { PAGINAS } from '@/rotas/navegacao'
import { PREFIXO_HOMOLOGACAO } from '@/lib/ambiente'

function rotasFilhas(): RouteObject[] {
  return [
    { index: true, element: <PaginaInicio /> },
    ...PAGINAS.filter((item) => item.caminho !== '/').map((item) => ({
      path: item.caminho.slice(1),
      element: item.caminho.startsWith('/documentos/') ? <PaginaListaDocumentos item={item} /> : <PaginaPlaceholder item={item} />,
    })),
    { path: '*', element: <Pagina404 /> },
  ]
}

/**
 * As mesmas telas existem duas vezes, nas rotas normais para producao e sob o prefixo de homologacao.
 *
 * O React Router escolhe a rota pela especificidade e nao pela ordem, mas compara caminhos sem
 * diferenciar maiusculas. Sem caseSensitive, /H/eventos entraria na arvore de homologacao enquanto
 * ambienteDaRota, que diferencia maiusculas, diria producao, e tela e header da API ficariam em
 * ambientes diferentes. Com a rota sensivel, /H cai em producao como pagina inexistente.
 */
export const ROTAS: RouteObject[] = [
  { path: PREFIXO_HOMOLOGACAO, caseSensitive: true, element: <Layout />, children: rotasFilhas() },
  { path: '/', element: <Layout />, children: rotasFilhas() },
]
