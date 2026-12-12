import { EnvProvider } from '@/ambiente/EnvProvider'
import { AppShell } from '@/components/layout/AppShell'

/** Raiz de cada arvore de rotas. O EnvProvider precisa ficar dentro do roteador para ler a rota. */
export function Layout() {
  return (
    <EnvProvider>
      <AppShell />
    </EnvProvider>
  )
}
