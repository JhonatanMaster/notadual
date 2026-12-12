import { createBrowserRouter } from 'react-router'
import { RouterProvider } from 'react-router/dom'
import { ROTAS } from '@/rotas/rotas'
import { TemaProvider } from '@/tema/TemaProvider'

const roteador = createBrowserRouter(ROTAS)

export default function App() {
  return (
    <TemaProvider>
      <RouterProvider router={roteador} />
    </TemaProvider>
  )
}
