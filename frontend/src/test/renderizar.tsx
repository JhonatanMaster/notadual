import { render } from '@testing-library/react'
import { createMemoryRouter, RouterProvider } from 'react-router'
import { ROTAS } from '@/rotas/rotas'
import { TemaProvider } from '@/tema/TemaProvider'

/** Renderiza a aplicacao inteira numa rota, com o roteador em memoria para o teste ler o caminho. */
export function renderizarNaRota(caminho: string) {
  const roteador = createMemoryRouter(ROTAS, { initialEntries: [caminho] })
  const resultado = render(
    <TemaProvider>
      <RouterProvider router={roteador} />
    </TemaProvider>,
  )
  return { ...resultado, roteador }
}
